-- Owns a clipped viewport, its scroll position, and a screen-layer thumb grip.
local attachment = require("src/ui/components/attachment")
local dragCapture = require("src/ui/components/dragCapture")

local scrollView = {}
scrollView.__index = scrollView

local barWidth, arrowHeight, minimumThumbHeight = 14, 13, 14
local wheelHook = "scrollView"
local segmentCapHeight = 4
local wheelEasePerTick = 0.45
scrollView.barWidth = barWidth

-- Create scrollbar artwork that leaves hit handling to the owning control.
local function scrollbarSprite(parent, spriteId)
    local sprite = ui.Sprite.new(parent)
    sprite.spriteID = spriteId
    sprite.clickthrough = true
    return sprite
end

-- Anchor the endcaps and resize only the middle sprite.
local function addSegments(parent, minimumHeight, topId, middleId, bottomId)
    local capHeight = math.min(segmentCapHeight, (minimumHeight - 1) // 2)
    local middle = scrollbarSprite(parent, middleId)
    middle:SetPos(0, capHeight)
    middle:SetSize(barWidth, -capHeight * 2, 0, 1)
    if capHeight == 0 then return end
    scrollbarSprite(parent, topId):SetSize(barWidth, capHeight)
    local bottom = scrollbarSprite(parent, bottomId)
    bottom:SetPos(0, -capHeight, 0, 1)
    bottom:SetSize(barWidth, capHeight)
end

-- Prevent scrolling behind a popup or on a hidden view.
local function canScroll(view)
    return view.isAttached() and view.root.visibleGlobal and view.contentHeight > view.root.height
        and (not view.isCaptureAttached or view.isCaptureAttached())
        and not (view.isBlocked and view.isBlocked())
end

-- A draggable thumb also needs a visible scrollbar.
local function canGrab(view)
    return canScroll(view) and not view.bar.hidden and view.thumbTravel > 0
end

-- Keep the capture-layer grip over the rendered thumb and cancel invalid drags.
function scrollView:updateGrip()
    if not self.grip then return end
    if not self.hasGrip() then
        dragCapture.cancel(self.grip)
        return
    end
    local visible = canGrab(self)
    if dragCapture.isActive(self.grip) then
        if visible then return end
        dragCapture.cancel(self.grip)
    end
    if self.grip.hidden == visible then self.grip.hidden = not visible end
    if not visible then return end

    local thumbPos, parentPos = self.thumb.xyGlobal, self.captureLayer.xyGlobal
    local x = math.floor(thumbPos.x - parentPos.x)
    local y = math.floor(thumbPos.y - parentPos.y)
    if self.grip.x ~= x or self.grip.y ~= y then self.grip:SetPos(x, y) end
    if self.grip.width ~= barWidth or self.grip.height ~= self.thumb.height then
        self.grip:SetSize(barWidth, self.thumb.height)
    end
end

-- Keep offsets in whole pixels within the scrollable distance.
local function clampPosition(view, y)
    local limit = math.max(0, view.contentHeight - view.root.height)
    return math.max(0, math.min(limit, math.floor(y + 0.5)))
end

-- Move both the content and scrollbar to the current offset.
local function applyPosition(view, y)
    local limit = view.contentHeight - view.root.height
    local position = clampPosition(view, y)
    local changed = position ~= view.scrollY
    view.scrollY = position
    -- Virtual lists mount visible rows at their own offsets within the viewport.
    if not view.virtual then view.content:SetPos(0, -position) end
    local thumbY = limit > 0 and math.floor(view.thumbTravel * view.scrollY / limit + 0.5) or 0
    view.thumb:SetPos(0, arrowHeight + thumbY)
    view:updateGrip()
    if changed and view.onScroll then view.onScroll() end
end

-- Direct jumps and drags cancel wheel motion. Rebuilds can restore a saved target.
function scrollView:SetScrollPosition(y, wheelTarget)
    self.wheelTarget = wheelTarget and clampPosition(self, wheelTarget)
    applyPosition(self, y)
end

-- Ease toward the accumulated wheel target on Logic and keep the grip aligned.
function scrollView:updateInput()
    local target = self.wheelTarget
    if target and target ~= self.scrollY and canScroll(self) then
        local remaining = target - self.scrollY
        local step = math.ceil(math.abs(remaining) * wheelEasePerTick)
        local nextY = self.scrollY + (remaining < 0 and -step or step)
        if nextY == target then self.wheelTarget = nil end
        applyPosition(self, nextY)
        return
    end
    self.wheelTarget = nil
    self:updateGrip()
end

-- Scroll by a relative distance in interface units.
function scrollView:ScrollBy(delta)
    if delta ~= 0 then self:SetScrollPosition(self.scrollY + delta) end
end

-- Recompute the viewport width and thumb size after content height changes.
function scrollView:SetContentHeight(height)
    local width, viewportHeight = self.root.width, self.root.height
    self.contentHeight = math.max(viewportHeight, math.ceil(height))
    local overflow = self.contentHeight > viewportHeight
    local barHeight = math.max(0, viewportHeight - self.barBottomInset)
    local showBar = overflow and width > barWidth and barHeight > 2 * arrowHeight
    self.contentWidth = math.max(1, width - (showBar and barWidth or 0))
    self.viewport:SetSize(self.contentWidth, viewportHeight)
    self.content:SetSize(self.contentWidth, self.virtual and viewportHeight or self.contentHeight)
    self.bar.hidden = not showBar
    self.bar:SetSize(barWidth, barHeight)
    local trackHeight = math.max(1, barHeight - 2 * arrowHeight)
    self.track:SetSize(barWidth, trackHeight)
    local proportionalHeight = math.floor(trackHeight * viewportHeight / math.max(1, self.contentHeight))
    local thumbHeight = math.min(math.max(1, trackHeight - 1), math.max(minimumThumbHeight, proportionalHeight))
    self.thumbTravel = trackHeight - thumbHeight
    self.thumb:SetSize(barWidth, thumbHeight)
    -- Keep a pending wheel target across resource row refreshes.
    if self.wheelTarget then self.wheelTarget = clampPosition(self, self.wheelTarget) end
    applyPosition(self, self.scrollY)
end

-- Bind a single control, or all eligible descendants after a redraw.
function scrollView:BindWheel(component)
    if component then
        component:Subscribe(ui.Hook.ONSCROLLWHEEL, wheelHook, self.onWheel)
        return
    end
    local function bind(parent)
        -- Attach the wheel handler to eligible controls and visit their descendants.
        parent:IterateDynamicComponents(function(child)
            -- Leave multiline CSV fields free to scroll their own text.
            local multilineInput = child.type == ui.ComponentType.INPUTFIELD and child.text.maxLines == 0
            if not child.clickthrough and not multilineInput then
                self:BindWheel(child)
            end
            if child.type == ui.ComponentType.LAYER then bind(child) end
            return false
        end)
    end
    bind(self.content)
end

-- Cancel input against a moving or repopulated list.
function scrollView:cancelDrag()
    dragCapture.cancel(self.grip)
end

-- Release the separate capture grip. The caller owns the viewport's parent.
function scrollView:destroy()
    dragCapture.cancel(self.grip)
    if self.grip and self.hasGrip() then self.grip:Destroy() end
    self.grip, self.hasGrip = nil, nil
end

-- Create a viewport with an optional thumb capture layer. isCaptureAttached gates
-- input when the owner is replaced. barBottomInset shortens only the scrollbar.
-- virtual leaves row placement to the caller. onScroll runs after the offset changes.
-- immediateWheel skips easing, and fullTrackPage moves a viewport height on track clicks.
-- interceptInput disables clickthrough on the root. raiseCaptureOnDrag raises the capture layer.
function scrollView.new(parent, options, captureLayer, isCaptureAttached)
    local root = ui.Layer.new(parent)
    root:SetPos(options.x or 0, options.y or 0)
    root:SetSize(options.width, options.height)
    if options.interceptInput then root.clickthrough = false end
    local viewport = ui.Layer.new(root)
    local content = ui.Layer.new(viewport, 0)
    local bar = ui.Layer.new(root)
    bar:SetPos(-barWidth, 0, 1, 0)
    local track = ui.Layer.new(bar)
    track:SetPos(0, arrowHeight)
    track.clickthrough = false

    local barBottomInset = options.barBottomInset or 0
    local trackHeight = math.max(1, options.height - barBottomInset - arrowHeight * 2)
    addSegments(track, trackHeight,
        id.Sprite.RS3_CHARACTER_INTERFACE_ARROW_SCROLL_2,
        id.Sprite.RS3_CHARACTER_INTERFACE_ARROW_SCROLL_3,
        id.Sprite.RS3_CHARACTER_INTERFACE_ARROW_SCROLL_4)
    local thumb = ui.Layer.new(bar)
    thumb.clickthrough = true
    -- The separate grip receives drags over the entire thumb.
    local thumbMinHeight = math.min(minimumThumbHeight, math.max(1, trackHeight - 1))
    addSegments(thumb, thumbMinHeight,
        id.Sprite.RS3_CHARACTER_INTERFACE_ARROW_SCROLL_5,
        id.Sprite.RS3_CHARACTER_INTERFACE_ARROW_SCROLL_6,
        id.Sprite.RS3_CHARACTER_INTERFACE_ARROW_SCROLL_7)

    local view = setmetatable({
        root = root, viewport = viewport, content = content, bar = bar, track = track, thumb = thumb,
        captureLayer = captureLayer, scrollY = 0, virtual = options.virtual,
        barBottomInset = barBottomInset, onScroll = options.onScroll, isBlocked = options.isBlocked,
        isAttached = attachment.track(root), isCaptureAttached = isCaptureAttached,
    }, scrollView)
    local step = options.scrollStep or 32
    -- Accumulate wheel movement and let Logic move smoothly toward the target.
    view.onWheel = function(_, delta)
        if delta == 0 or not canScroll(view) then
            return true
        end
        if not dragCapture.isActive(view.grip) then
            local position = (view.wheelTarget or view.scrollY) + delta * step
            if options.immediateWheel then
                view:SetScrollPosition(position)
            else
                view.wheelTarget = clampPosition(view, position)
            end
        end
        return false
    end
    view:BindWheel(root)
    view:BindWheel(viewport)
    view:BindWheel(content)
    view:BindWheel(bar)
    view:BindWheel(track)

    -- Place an arrow with a fixed direction and scroll step.
    local function addArrow(spriteId, y, yAnchor, delta)
        local arrow = scrollbarSprite(bar, spriteId)
        arrow:SetPos(0, y, 0, yAnchor)
        arrow:SetSize(barWidth, arrowHeight)
        arrow.clickthrough = false
        view:BindWheel(arrow)
        -- Scroll one step and consume the click on the arrow.
        arrow:Subscribe(ui.Hook.ONCLICK, function()
            if canScroll(view) then view:ScrollBy(delta) end
            return false
        end)
    end
    addArrow(id.Sprite.RS3_CHARACTER_INTERFACE_ARROW_SCROLL_0, 0, 0, -step)
    addArrow(id.Sprite.RS3_CHARACTER_INTERFACE_ARROW_SCROLL_1, -arrowHeight, 1, step)

    -- Scroll by a page in the direction of the track click.
    track:Subscribe(ui.Hook.ONCLICK, function(_, _, y)
        if canScroll(view) then
            local page = options.fullTrackPage and root.height or math.max(step, root.height - step)
            view:ScrollBy(y + arrowHeight < thumb.y and -page or page)
        end
        return false
    end)
    -- The screen-layer grip keeps receiving input when the pointer leaves the bar.
    if captureLayer then
        local grip = ui.Layer.new(captureLayer, captureLayer.categoryID < 0 and 0 or nil)
        grip.hidden = true
        view.grip, view.hasGrip = grip, attachment.track(grip)
        view:BindWheel(grip)
        dragCapture.bind(grip, view.hasGrip, function()
            if not canGrab(view) then return end
            view.wheelTarget = nil
            if options.raiseCaptureOnDrag then captureLayer:MoveToFront() end
            local start = view.scrollY
            local ratio = (view.contentHeight - root.height) / view.thumbTravel
            return function(_, dy)
                if canGrab(view) then view:SetScrollPosition(start + dy * ratio) end
            end
        end)
    end
    view:SetContentHeight(options.height)
    return view
end

return scrollView

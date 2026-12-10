-- Owns a clipped viewport, its scroll position, and a screen-layer thumb grip.
local dragCapture = require("src/ui/components/dragCapture")

local scrollView = {}
scrollView.__index = scrollView

local barWidth, arrowHeight, minimumThumbHeight = 14, 13, 14
local wheelHook = "resourceTrackerScroll"
local segmentCapHeight = 4
local wheelEasePerTick = 0.45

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
    local top = scrollbarSprite(parent, topId)
    top:SetSize(barWidth, capHeight)
    local middle = scrollbarSprite(parent, middleId)
    middle:SetPos(0, capHeight)
    middle:SetSize(barWidth, -capHeight * 2, 0, 1)
    local bottom = scrollbarSprite(parent, bottomId)
    bottom:SetPos(0, -capHeight, 0, 1)
    bottom:SetSize(barWidth, capHeight)
end

-- Prevent scrolling behind a popup or on a hidden view.
local function canScroll(view)
    return view.isVisible() and not (view.isBlocked and view.isBlocked())
end

-- A draggable thumb also needs a visible scrollbar.
local function canGrab(view)
    return not view.bar.hidden and canScroll(view)
end

-- Keep the capture-layer grip over the rendered thumb and cancel invalid drags.
function scrollView:updateGrip()
    if not self.isAttached() then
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
    if self.grip.height ~= self.thumb.height then self.grip:SetSize(barWidth, self.thumb.height) end
end

-- Keep offsets in whole pixels within the scrollable distance.
local function clampPosition(view, y)
    local limit = math.max(0, view.contentHeight - view.root.height)
    return math.max(0, math.min(limit, math.floor(y + 0.5)))
end

-- Move both the content and scrollbar to the current offset.
local function applyPosition(view, y)
    local limit = view.contentHeight - view.root.height
    view.scrollY = clampPosition(view, y)
    view.content:SetPos(0, -view.scrollY)
    local thumbY = limit > 0 and math.floor(view.thumbTravel * view.scrollY / limit + 0.5) or 0
    view.thumb:SetPos(0, arrowHeight + thumbY)
    view:updateGrip()
end

-- Apply a direct jump or drag and cancel any pending wheel movement.
function scrollView:SetScrollPosition(y)
    self.wheelTarget = nil
    applyPosition(self, y)
end

-- Ease toward the accumulated wheel target on Logic and keep the grip aligned.
function scrollView:updateInput()
    local target = self.wheelTarget
    if target and self.isAttached() and canScroll(self) then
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
    local showBar = overflow and width > barWidth and viewportHeight > 2 * arrowHeight
    self.contentWidth = width - (showBar and barWidth or 0)
    self.viewport:SetSize(self.contentWidth, viewportHeight)
    self.content:SetSize(self.contentWidth, self.contentHeight)
    self.bar.hidden = not showBar
    local trackHeight = math.max(1, viewportHeight - 2 * arrowHeight)
    local proportionalHeight = math.floor(trackHeight * viewportHeight / math.max(1, self.contentHeight))
    local thumbHeight = math.min(math.max(1, trackHeight - 1), math.max(minimumThumbHeight, proportionalHeight))
    self.thumbTravel = trackHeight - thumbHeight
    self.thumb:SetSize(barWidth, thumbHeight)
    -- Keep a pending wheel target across resource row refreshes.
    if self.wheelTarget then self.wheelTarget = clampPosition(self, self.wheelTarget) end
    applyPosition(self, self.scrollY)
end

-- Interactive children can intercept the wheel. Bind the new rows after a redraw.
function scrollView:BindWheel()
    -- Walk nested layers to find controls that can intercept the wheel.
    local function bind(parent)
        -- Attach the wheel handler to eligible controls and visit their descendants.
        parent:IterateDynamicComponents(function(child)
            -- Leave multiline CSV fields free to scroll their own text.
            local multilineInput = child.type == ui.ComponentType.INPUTFIELD and child.text.maxLines == 0
            if not child.clickthrough and not multilineInput then
                child:Subscribe(ui.Hook.ONSCROLLWHEEL, wheelHook, self.onWheel)
            end
            if child.type == ui.ComponentType.LAYER then bind(child) end
            return false
        end)
    end
    bind(self.content)
end

-- Cancel the thumb drag and release its separate capture-layer grip.
function scrollView:destroy()
    dragCapture.cancel(self.grip)
    if self.isAttached() then self.grip:Destroy() end
end

-- Build the scroll viewport and bind its wheel, arrows, track, and thumb.
function scrollView.new(parent, options, captureLayer, isAttached)
    local root = ui.Layer.new(parent)
    root:SetPos(options.x, options.y)
    root:SetSize(options.width, options.height)
    local viewport = ui.Layer.new(root)
    local content = ui.Layer.new(viewport, 0)
    local bar = ui.Layer.new(root)
    bar:SetPos(-barWidth, 0, 1, 0)
    bar:SetSize(barWidth, 0, 0, 1)
    local track = ui.Layer.new(bar)
    track:SetPos(0, arrowHeight)
    track:SetSize(barWidth, -arrowHeight * 2, 0, 1)
    track.clickthrough = false

    local trackHeight = math.max(1, options.height - arrowHeight * 2)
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

    local grip = ui.Layer.new(captureLayer)
    grip.hidden = true
    local interfaceId, staticId = root.interfaceID, root.staticID
    local categoryId, dynamicId = root.categoryID, root.dynamicID
    -- Verify the native client still owns this exact viewport before handling input.
    local function isVisible()
        return ui.Interfaces:GetComponent(interfaceId, staticId, categoryId, dynamicId) == root
            and root.visibleGlobal
    end
    local view = setmetatable({
        root = root, viewport = viewport, content = content, bar = bar, thumb = thumb,
        grip = grip, captureLayer = captureLayer, scrollY = 0,
        isAttached = isAttached, isVisible = isVisible, isBlocked = options.isBlocked,
    }, scrollView)
    local step = options.scrollStep or 32
    -- Accumulate wheel movement and let Logic move smoothly toward the target.
    view.onWheel = function(_, delta)
        if delta == 0 or not isAttached() or not canScroll(view) or view.contentHeight <= root.height then
            return true
        end
        if not dragCapture.isActive(grip) then
            view.wheelTarget = clampPosition(view, (view.wheelTarget or view.scrollY) + delta * step)
        end
        return false
    end
    root:Subscribe(ui.Hook.ONSCROLLWHEEL, wheelHook, view.onWheel)
    viewport:Subscribe(ui.Hook.ONSCROLLWHEEL, wheelHook, view.onWheel)
    content:Subscribe(ui.Hook.ONSCROLLWHEEL, wheelHook, view.onWheel)
    bar:Subscribe(ui.Hook.ONSCROLLWHEEL, wheelHook, view.onWheel)
    grip:Subscribe(ui.Hook.ONSCROLLWHEEL, wheelHook, view.onWheel)
    track:Subscribe(ui.Hook.ONSCROLLWHEEL, wheelHook, view.onWheel)

    -- Place an arrow with a fixed direction and scroll step.
    local function addArrow(spriteId, y, yAnchor, delta)
        local arrow = scrollbarSprite(bar, spriteId)
        arrow:SetPos(0, y, 0, yAnchor)
        arrow:SetSize(barWidth, arrowHeight)
        arrow.clickthrough = false
        arrow:Subscribe(ui.Hook.ONSCROLLWHEEL, wheelHook, view.onWheel)
        -- Scroll one step and consume the click on the arrow.
        arrow:Subscribe(ui.Hook.ONCLICK, function()
            view:ScrollBy(delta)
            return false
        end)
    end
    addArrow(id.Sprite.RS3_CHARACTER_INTERFACE_ARROW_SCROLL_0, 0, 0, -step)
    addArrow(id.Sprite.RS3_CHARACTER_INTERFACE_ARROW_SCROLL_1, -arrowHeight, 1, step)

    -- Scroll by a page in the direction of the track click.
    track:Subscribe(ui.Hook.ONCLICK, function(_, _, y)
        local page = math.max(step, root.height - step)
        view:ScrollBy(y + arrowHeight < thumb.y and -page or page)
        return false
    end)
    -- Capture the starting offset and scroll ratio for the thumb drag.
    dragCapture.bind(grip, isAttached, function()
        if not canGrab(view) or view.thumbTravel <= 0 then return end
        view.wheelTarget = nil
        local start = view.scrollY
        local ratio = (view.contentHeight - root.height) / view.thumbTravel
        -- Convert vertical pointer movement to content movement while the thumb is usable.
        return function(_, dy)
            if canGrab(view) then view:SetScrollPosition(start + dy * ratio) end
        end
    end)
    view:SetContentHeight(options.height)
    return view
end

return scrollView

-- Owns a clipped viewport, its scroll position, and a screen-layer thumb grip.
local dragCapture = require("ui/dragCapture")

local scrollView = {}
scrollView.__index = scrollView

local barWidth, arrowHeight, thumbHeight = 14, 13, 24
local wheelHook = "resourceTrackerScroll"
local gutterCapHeight = 4

local function scrollbarSprite(parent, spriteId)
    local sprite = ui.Sprite.new(parent)
    sprite.spriteID = spriteId
    sprite.clickthrough = true
    return sprite
end

local function canGrab(view)
    return view.isVisible() and not view.bar.hidden and not (view.isBlocked and view.isBlocked())
end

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

function scrollView:SetScrollPosition(y)
    local limit = math.max(0, self.contentHeight - self.root.height)
    self.scrollY = math.max(0, math.min(limit, math.floor(y + 0.5)))
    self.content:SetPos(0, -self.scrollY)
    local thumbY = limit > 0 and math.floor(self.thumbTravel * self.scrollY / limit + 0.5) or 0
    self.thumb:SetPos(0, arrowHeight + thumbY)
    self:updateGrip()
end

function scrollView:ScrollBy(delta)
    if delta ~= 0 then self:SetScrollPosition(self.scrollY + delta) end
end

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
    -- Keep the thumb fixed as rows change. Fit it only when the track is unusually short.
    local fittedHeight = math.min(thumbHeight, math.max(1, trackHeight - 1))
    self.thumbTravel = trackHeight - fittedHeight
    self.thumb:SetSize(barWidth, fittedHeight)
    self:SetScrollPosition(self.scrollY)
end

-- Interactive children can intercept the wheel. Bind the new rows after a redraw.
function scrollView:BindWheel()
    local function bind(parent)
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

function scrollView:destroy()
    dragCapture.cancel(self.grip)
    if self.isAttached() then self.grip:Destroy() end
end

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

    -- Keep both gutter caps at a fixed height and stretch the middle between them.
    local trackHeight = math.max(1, options.height - arrowHeight * 2)
    local capHeight = math.min(gutterCapHeight, (trackHeight - 1) // 2)
    local top = scrollbarSprite(track, id.Sprite.RS3_CHARACTER_INTERFACE_ARROW_SCROLL_2)
    top:SetSize(barWidth, capHeight)
    local middle = scrollbarSprite(track, id.Sprite.RS3_CHARACTER_INTERFACE_ARROW_SCROLL_3)
    middle:SetPos(0, capHeight)
    middle:SetSize(barWidth, -capHeight * 2, 0, 1)
    local bottom = scrollbarSprite(track, id.Sprite.RS3_CHARACTER_INTERFACE_ARROW_SCROLL_4)
    bottom:SetPos(0, -capHeight, 0, 1)
    bottom:SetSize(barWidth, capHeight)
    local thumb = scrollbarSprite(bar, id.Sprite.SCROLL_HANDLE)

    local grip = ui.Layer.new(captureLayer)
    grip.hidden = true
    local interfaceId, staticId = root.interfaceID, root.staticID
    local categoryId, dynamicId = root.categoryID, root.dynamicID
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
    view.onWheel = function(_, delta)
        if delta == 0 or not isVisible() or view.contentHeight <= root.height then return true end
        view:ScrollBy(delta * step)
        return false
    end
    root:Subscribe(ui.Hook.ONSCROLLWHEEL, wheelHook, view.onWheel)
    viewport:Subscribe(ui.Hook.ONSCROLLWHEEL, wheelHook, view.onWheel)
    content:Subscribe(ui.Hook.ONSCROLLWHEEL, wheelHook, view.onWheel)
    bar:Subscribe(ui.Hook.ONSCROLLWHEEL, wheelHook, view.onWheel)
    grip:Subscribe(ui.Hook.ONSCROLLWHEEL, wheelHook, view.onWheel)
    track:Subscribe(ui.Hook.ONSCROLLWHEEL, wheelHook, view.onWheel)

    local function addArrow(spriteId, y, yAnchor, delta)
        local arrow = scrollbarSprite(bar, spriteId)
        arrow:SetPos(0, y, 0, yAnchor)
        arrow:SetSize(barWidth, arrowHeight)
        arrow.clickthrough = false
        arrow:Subscribe(ui.Hook.ONSCROLLWHEEL, wheelHook, view.onWheel)
        arrow:Subscribe(ui.Hook.ONCLICK, function()
            view:ScrollBy(delta)
            return false
        end)
    end
    addArrow(id.Sprite.RS3_CHARACTER_INTERFACE_ARROW_SCROLL_0, 0, 0, -step)
    addArrow(id.Sprite.RS3_CHARACTER_INTERFACE_ARROW_SCROLL_1, -arrowHeight, 1, step)

    track:Subscribe(ui.Hook.ONCLICK, function(_, _, y)
        local page = math.max(step, root.height - step)
        view:ScrollBy(y + arrowHeight < thumb.y and -page or page)
        return false
    end)
    dragCapture.bind(grip, isAttached, function()
        if not canGrab(view) or view.thumbTravel <= 0 then return end
        local start = view.scrollY
        local ratio = (view.contentHeight - root.height) / view.thumbTravel
        return function(_, dy)
            if canGrab(view) then view:SetScrollPosition(start + dy * ratio) end
        end
    end)
    view:SetContentHeight(options.height)
    return view
end

return scrollView

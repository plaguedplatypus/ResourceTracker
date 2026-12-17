-- Draws one reusable tooltip in a screen-sized layer for each view.
local compactTooltip = {}
compactTooltip.__index = compactTooltip

local hoverGraceTicks = 3
local logicTick = 0
local hoverExpires = {}

-- Create a tooltip for an owner that can detect replacement by the client.
-- Set dismissWhenTargetUnavailable to hide immediately when the target becomes hidden or the layer detaches.
function compactTooltip.new(parent, isAttached, options)
    local layer = ui.Layer.new(parent, parent.categoryID < 0 and 0 or nil)
    layer.hidden = true
    layer.clickthrough = true
    local backdrop = ui.Rectangle.new(layer)
    backdrop:SetSize(0, 0, 1, 1)
    backdrop.rgba = 0x201811FA
    backdrop.fill = true
    backdrop.clickthrough = true
    local rim = ui.Rectangle.new(layer)
    rim:SetSize(0, 0, 1, 1)
    rim.fill = false
    rim.rgba = 0x80613AFF
    rim.clickthrough = true
    local bevel = ui.Rectangle.new(layer)
    bevel:SetPos(1, 1)
    bevel:SetSize(-2, -2, 1, 1)
    bevel.fill = false
    bevel.rgba = 0x4B3825FF
    bevel.clickthrough = true

    local label = ui.Text.new(layer)
    label:SetPos(7, 3)
    label:SetSize(-14, -6, 1, 1)
    label.font = id.Font.MUSEO_SANS_11PT_REGULAR
    label.rgba = 0xF4E7D0FF
    label.alignVertical = ui.AlignMode.CENTRE
    label.clickthrough = true
    return setmetatable({
        parent = parent, layer = layer, label = label, isAttached = isAttached,
        dismissWhenTargetUnavailable = options and options.dismissWhenTargetUnavailable,
    }, compactTooltip)
end

-- Clear the active hover and its expiry before hiding the attached layer.
function compactTooltip:hide()
    hoverExpires[self] = nil
    self.target = nil
    if self.layer and self.isAttached() then self.layer.hidden = true end
end

-- An explicit anchor returns absolute x, y, width, and height on every hover.
-- Without one, use the target bounds and the optional horizontal offsets.
local function place(self, target, width, height, options)
    local x, y, anchorWidth, anchorHeight
    if options.anchor then
        x, y, anchorWidth, anchorHeight = options.anchor()
    else
        local position = target.xyGlobal
        x, y = position.x + (options.offsetX or 0), position.y
        anchorWidth, anchorHeight = options.anchorWidth or target.width, target.height
    end
    local parentPos, gap = self.parent.xyGlobal, options.gap or 0
    local left = x - parentPos.x + (anchorWidth - width) / 2
    local above = y - parentPos.y - height - gap
    local below = y - parentPos.y + anchorHeight + gap
    local top = above
    if options.preferBelow then
        top = below + height <= self.parent.height and below or above
    elseif above < 0 then
        top = below
    end
    left = math.floor(math.max(0, math.min(left, self.parent.width - width)))
    top = math.floor(math.max(0, math.min(top, self.parent.height - height)))
    local layer = self.layer
    if layer.width ~= width or layer.height ~= height then layer:SetSize(width, height) end
    if layer.x ~= left or layer.y ~= top then layer:SetPos(left, top) end
    if layer.hidden then
        layer.hidden = false
        layer:MoveToFront()
    end
    self.target = target
    hoverExpires[self] = logicTick + hoverGraceTicks
end

-- Show tooltips only while the layer is attached and the target is visible.
local function canShow(self, target)
    return self.layer and self.isAttached() and target.visibleGlobal
end

-- Measure and position a text tooltip, reusing its size until the content or width limit changes.
local function showText(self, target, text, options)
    if not canShow(self, target) then return end
    local maxWidth = options.maxWidth
    if self.text ~= text or self.maxWidth ~= maxWidth then
        local font = config.Font.MUSEO_SANS_11PT_REGULAR
        local textWidth
        if maxWidth then
            textWidth = font:GetStringWidthMultiline(text, maxWidth - 14, false, false, false)
        else
            textWidth = font:GetStringWidth(text, false)
        end
        local width = math.max(21, math.min(maxWidth or 260, textWidth + 16))
        local height = font:GetStringHeightAndLineCount(text, width - 14,
            font.baseline, false, false, false) + 8
        self.width, self.height, self.text, self.maxWidth = width, height, text, maxWidth
        self.label.content = text
    end
    if self.label.hidden then
        if self.contentLayer then self.contentLayer.hidden = true end
        self.label.hidden = false
    end
    local alignment = options.centerText and ui.AlignMode.CENTRE or ui.AlignMode.TOPLEFT
    if self.label.alignHorizontal ~= alignment then self.label.alignHorizontal = alignment end
    place(self, target, self.width, self.height, options)
end

-- Show text immediately with an optional horizontal offset and anchor width.
function compactTooltip:show(target, text, offsetX, anchorWidth)
    showText(self, target, text, { offsetX = offsetX, anchorWidth = anchorWidth })
end

-- Renew the current tooltip on hover repeat and only hide it for its own target.
local function bindHover(self, target, show)
    target:Subscribe(ui.Hook.ONMOUSEOVER, "compactTooltip", show)
    target:Subscribe(ui.Hook.ONMOUSEREPEAT, "compactTooltip", show)
    target:Subscribe(ui.Hook.ONMOUSELEAVE, "compactTooltip", function()
        if self.target == target then self:hide() end
    end)
end

-- Show text on hover with an optional horizontal offset and anchor width.
function compactTooltip:bind(target, text, offsetX, anchorWidth)
    self:bindText(target, text, { offsetX = offsetX, anchorWidth = anchorWidth })
end

-- Bind text to hover with optional anchor, maximum width, gap, and alignment.
function compactTooltip:bindText(target, text, options)
    bindHover(self, target, function()
        showText(self, target, text, options)
    end)
end

-- Bind custom content to hover. build(layer) creates click-through children and returns an updater for value.
-- The options provide the tooltip size and optional anchor and placement.
function compactTooltip:bindContent(target, options, build, value)
    bindHover(self, target, function()
        if not canShow(self, target) then return end
        local builderChanged = self.contentBuilder ~= build
        if builderChanged then
            if self.contentLayer then self.contentLayer:Destroy() end
            local content = ui.Layer.new(self.layer)
            content:SetSize(0, 0, 1, 1)
            content.clickthrough = true
            self.contentLayer, self.contentBuilder, self.updateContent = content, build, build(content)
        end
        if builderChanged or self.target ~= target or self.contentValue ~= value or not self.label.hidden then
            self.updateContent(value)
            self.contentValue = value
            self.contentLayer.hidden, self.label.hidden = false, true
        end
        place(self, target, options.width, options.height, options)
    end)
end

-- The client can miss a leave event when a row is clipped, moved, or removed.
-- Hover repeats renew the tooltip, so a missed leave cannot leave it on screen.
function compactTooltip.update()
    logicTick = logicTick + 1
    for tooltip, expires in pairs(hoverExpires) do
        if logicTick >= expires or (tooltip.dismissWhenTargetUnavailable
            and (not tooltip.isAttached() or not tooltip.target.visibleGlobal)) then
            tooltip:hide()
        end
    end
end

-- Dismiss every active tooltip, such as when the client loses focus.
function compactTooltip.hideAll()
    for tooltip in pairs(hoverExpires) do tooltip:hide() end
end

-- Remove the expiry and destroy the layer if its owner still exists.
function compactTooltip:destroy()
    hoverExpires[self] = nil
    if self.layer and self.isAttached() then self.layer:Destroy() end
    self.layer, self.target = nil, nil
    self.contentLayer, self.contentBuilder, self.updateContent, self.contentValue = nil, nil, nil, nil
end

return compactTooltip

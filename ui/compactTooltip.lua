-- Draws one reusable tooltip in a screen-sized layer for each view.
local compactTooltip = {}
compactTooltip.__index = compactTooltip

local hoverGraceTicks = 3
local logicTick = 0
local hoverExpires = {}

-- The owner supplies attachment checks because the client can replace its UI.
function compactTooltip.new(parent, isAttached)
    local layer = ui.Layer.new(parent)
    layer.hidden = true
    layer.clickthrough = true
    local backdrop = ui.Rectangle.new(layer)
    backdrop:SetSize(0, 0, 1, 1)
    backdrop.rgba = 0x241B13F5
    backdrop.fill = true
    backdrop.clickthrough = true
    local border = ui.Rectangle.new(layer)
    border:SetSize(0, 0, 1, 1)
    border.fill = false
    border.rgba = 0x8E734DFF
    border.clickthrough = true
    local label = ui.Text.new(layer)
    label:SetPos(7, 3)
    label:SetSize(-14, -6, 1, 1)
    label.font = id.Font.MUSEO_SANS_11PT_REGULAR
    label.rgba = 0xF4E7D0FF
    label.alignVertical = ui.AlignMode.CENTRE
    label.clickthrough = true
    return setmetatable({
        parent = parent, layer = layer, label = label, isAttached = isAttached
    }, compactTooltip)
end

function compactTooltip:hide()
    hoverExpires[self] = nil
    self.target = nil
    if self.layer and self.isAttached() then self.layer.hidden = true end
end

function compactTooltip:show(target, text, offsetX, anchorWidth)
    if not self.layer or not self.isAttached() or not target.visibleGlobal then return end
    if self.text ~= text then
        local font = config.Font.MUSEO_SANS_11PT_REGULAR
        local width = math.max(21, math.min(260, font:GetStringWidth(text, false) + 16))
        local height = font:GetStringHeightAndLineCount(text, width - 14,
            font.baseline, false, false, false) + 8
        self.width, self.height, self.text = width, height, text
        self.layer:SetSize(width, height)
        self.label.content = text
    end

    local position, parentPos = target.xyGlobal, self.parent.xyGlobal
    local x = position.x - parentPos.x + (offsetX or 0) + ((anchorWidth or target.width) - self.width) / 2
    local y = position.y - parentPos.y - self.height
    if y < 0 then y = position.y - parentPos.y + target.height end
    x = math.floor(math.max(0, math.min(x, self.parent.width - self.width)))
    y = math.floor(math.max(0, math.min(y, self.parent.height - self.height)))
    if self.layer.x ~= x or self.layer.y ~= y then self.layer:SetPos(x, y) end
    if self.layer.hidden then
        self.layer.hidden = false
        self.layer:MoveToFront()
    end
    self.target = target
    hoverExpires[self] = logicTick + hoverGraceTicks
end

function compactTooltip:bind(target, text, offsetX, anchorWidth)
    local function show()
        self:show(target, text, offsetX, anchorWidth)
    end
    target:Subscribe(ui.Hook.ONMOUSEOVER, "resourceTrackerTooltip", show)
    target:Subscribe(ui.Hook.ONMOUSEREPEAT, "resourceTrackerTooltip", show)
    target:Subscribe(ui.Hook.ONMOUSELEAVE, "resourceTrackerTooltip", function()
        if self.target == target then self:hide() end
    end)
end

-- The client can miss a leave event when a row is clipped, moved, or removed.
-- Hover repeats renew the tooltip, so a missed leave cannot leave it on screen.
function compactTooltip.update()
    logicTick = logicTick + 1
    for tooltip, expires in pairs(hoverExpires) do
        if logicTick >= expires then tooltip:hide() end
    end
end

function compactTooltip:destroy()
    hoverExpires[self] = nil
    if self.layer and self.isAttached() then self.layer:Destroy() end
    self.layer, self.target = nil, nil
end

return compactTooltip

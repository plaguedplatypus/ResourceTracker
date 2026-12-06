-- Owns the shared expanded row layout, controls, and unsaved inputs.
local compactTooltip = require("ui/compactTooltip")

local itemEditor = { height = 47, ownedHeight = 24, countButtonWidth = 20 }
local countFieldHeight = 24
-- Keep drafts when a live count update recreates the expanded row. Nil closes the count field.
local goalDraft, countDraft, armed = "", nil, nil
local controls, tooltipContexts = {}, {}

-- The editor is rebuilt when a row changes; release its PrettyUI controls and
-- tooltip context before the scroll content is deleted.
function itemEditor.clear()
    for _, layer in ipairs(tooltipContexts) do
        prettyui.Tooltip.unregisterContext(layer)
    end
    tooltipContexts = {}
    for _, control in ipairs(controls) do control:Destroy() end
    controls = {}
end

function itemEditor.reset()
    goalDraft, countDraft, armed = "", nil, nil
end

-- The game may remove the dock before PrettyUI releases the old page.
function itemEditor.forget()
    itemEditor.reset()
    controls, tooltipContexts = {}, {}
end

local function amountFrom(text, minimum)
    local amount = tonumber(text)
    if amount and amount % 1 == 0 and amount >= minimum then
        return amount
    end
end

-- Ordinary resource editors add a count field only while the pencil is active.
function itemEditor.getHeight()
    return itemEditor.height + (countDraft ~= nil and countFieldHeight or 0)
end

function itemEditor.drawBackground(layer, width, height)
    local background = ui.Rectangle.new(layer)
    background:SetSize(width, height)
    background.fill = true
    background.colour = Vector4.new(0.10, 0.085, 0.06, 0.7)
    background.clickthrough = true
end

local function registerTooltipContext(layer, context)
    -- PrettyUI cannot mount a tooltip container on the resource row's nonzero category.
    -- Mount on the dock overlay and use the row or editor layer only for positioning.
    -- Scroll offsets are absent from xyGlobal, so place tooltips using the
    -- current viewport position. Ignore callbacks from a released dock page.
    local root, list, overlay = context.root, context.list, context.tooltipLayer
    local tips = {}
    prettyui.Tooltip.registerContext(layer, overlay, function(target)
        if not context.isCurrent(root, list) then return 0, 0 end
        local ok, x, y = pcall(function()
            local listPos, overlayPos = list.root.xyGlobal, overlay.xyGlobal
            return listPos.x + (layer.x or 0) + (target.x or 0) - overlayPos.x,
                listPos.y + (layer.y or 0) + (target.y or 0) - list.scrollY - overlayPos.y
        end)
        if not ok then return 0, 0 end
        local tip = tips[target]
        if tip then
            x = x + (target.width - tip.width) / 2
            x = math.max(0, math.min(x, overlay.width - tip.width))
            y = y + 3
        end
        return x, y
    end, prettyui.Tooltip.getContext(list.content))
    tooltipContexts[#tooltipContexts + 1] = layer

    return function(button, text)
        tips[button] = compactTooltip.attach(button, layer, text)
    end
end

function itemEditor.drawCountButton(row, width, context, isSelected)
    local button = prettyui.SpriteButton.new(row, "PENCIL", function()
        context.queue(function()
            if not isSelected() then return end
            countDraft = countDraft == nil and "" or nil
            armed = nil
            context.redraw()
        end)
    end, {
        categoryID = "auto", x = width - itemEditor.countButtonWidth, y = 3, size = 16
    })
    controls[#controls + 1] = button
    local attachTip = registerTooltipContext(row, context)
    attachTip(button.root, countDraft == nil and "Edit count" or "Close count input")
end

local function drawControls(owner, y, width, context, options)
    local showCount = options.setCount and countDraft ~= nil
    local goalY = showCount and countFieldHeight or 0
    local height = itemEditor.height + goalY
    local layer = ui.Layer.new(owner)
    layer:SetPos(2, y)
    layer:SetSize(width, height)
    itemEditor.drawBackground(layer, width, height)
    local attachTip = registerTooltipContext(layer, context)
    -- PrettyUI's default top inset pushes text down in these compact fields.
    local fieldMargin = ui.Margin.new(8, 0, 8, 0)

    if showCount then
        local function setCount(text)
            local amount = amountFrom(text, 0)
            if not amount then return end
            context.queue(function()
                if not options.isSelected() or countDraft == nil then return end
                countDraft, armed = nil, nil
                options.setCount(amount)
                context.redraw()
            end)
        end
        local setWidth = 42
        local countField = prettyui.TextField.new(layer, {
            categoryID = "auto",
            x = 4, y = 3, width = width - setWidth - 12, height = 21,
            contentMargin = fieldMargin,
            text = countDraft, placeholder = "Count",
            filterMode = ui.InputFieldFilterMode.NUMBERS_AS_TEXT, maxLength = 12,
            onChange = function(_, reason, value)
                if reason == ui.InputFieldActionResult.CONTENT_CHANGE then countDraft = value end
            end,
            onSubmit = function(_, value) setCount(value) end
        })
        countField.root.text.alignVertical = ui.AlignMode.CENTRE
        controls[#controls + 1] = countField
        controls[#controls + 1] = prettyui.SimpleButton.new(layer, "Set", function()
            setCount(countField:GetText())
        end, {
            categoryID = "auto", x = width - setWidth - 4, y = 3, width = setWidth, height = 21
        })
    end

    local function setGoal(text)
        local amount = amountFrom(text, 1)
        if not amount then return end
        context.queue(function()
            options.setGoal(amount)
            goalDraft, armed = "", nil
        end)
    end

    local goalField = prettyui.TextField.new(layer, {
        categoryID = "auto",
        x = 4, y = goalY + 3, width = width - 8, height = 21,
        contentMargin = fieldMargin,
        text = goalDraft, placeholder = "Goal",
        filterMode = ui.InputFieldFilterMode.NUMBERS_AS_TEXT, maxLength = 12,
        onChange = function(_, _, value) goalDraft = value end,
        onSubmit = function(_, value) setGoal(value) end
    })
    goalField.root.text.alignVertical = ui.AlignMode.CENTRE
    controls[#controls + 1] = goalField

    local function addIcon(sprite, tip, action, x, disabled, size)
        size = size or 16
        local button = prettyui.SpriteButton.new(layer, sprite, action, {
            categoryID = "auto",
            x = x, y = goalY + 35 - size / 2, size = size, disabled = disabled
        })
        controls[#controls + 1] = button
        attachTip(button.root, tip)
        return button
    end

    addIcon("STAR", "Set goal (or press Enter in the Goal field)", function()
        setGoal(goalField:GetText())
    end, 4)
    addIcon("ERASER", "Clear goal", function()
        context.queue(function()
            options.setGoal(nil)
            armed = nil
        end)
    end, 24, options.goal == nil)

    if options.pin then
        local pin = ui.Sprite.new(layer)
        pin:SetPos(44, goalY + 27)
        pin:SetSize(16, 16)
        pin.spriteID = id.Sprite.ACHIEVEMENT_ICON_PIN_14PX_0
        pin:Subscribe(ui.Hook.ONCLICK, function()
            context.queue(options.pin)
            return true
        end)
        controls[#controls + 1] = pin
        attachTip(pin, options.pinned and "Unpin resource" or "Pin resource to top")
    end

    local resetX = options.remove and width - 42 or width - 22
    local resetTip = options.setCount and "Reset count (click twice)"
        or "Reset gains (click twice)"
    local reset = addIcon("REFRESH", resetTip, function()
        if armed == "reset" then
            context.queue(function()
                options.reset()
                options.close()
                itemEditor.reset()
            end)
        else
            context.queue(function()
                armed = "reset"
                context.redraw()
            end)
        end
    end, resetX, false, 20)
    if armed == "reset" then reset.root.colour = Vector4.new(1, 0.18, 0.12, 1) end

    if options.remove then
        local remove = addIcon("TRASH", "Remove resource (click twice)", function()
            if armed == "remove" then
                context.queue(function()
                    options.remove()
                    options.close()
                    itemEditor.reset()
                end)
            else
                context.queue(function()
                    armed = "remove"
                    context.redraw()
                end)
            end
        end, width - 22, false, 20)
        if armed == "remove" then remove.root.colour = Vector4.new(1, 0.18, 0.12, 1) end
    end
    return layer, height
end

-- Stock and Invention material balances sit below the editable controls.
local function drawOwned(owner, y, width, value, onClick)
    local detail = ui.Layer.new(owner)
    detail:SetPos(2, y)
    detail:SetSize(width, itemEditor.ownedHeight)
    itemEditor.drawBackground(detail, width, itemEditor.ownedHeight)
    if onClick then detail:Subscribe(ui.Hook.ONCLICK, onClick) end
    local label = ui.Text.new(detail)
    label:SetPos(6, 1)
    label:SetSize(width - 12, 20)
    label.content = value
    label.font = id.Font.MUSEO_SANS_15PT_REGULAR
    label.colour = Vector4.new(0.96, 0.88, 0.72, 1)
    label.maxLines = 1
    label.clickthrough = true
    return detail
end

local function outlineEdge(owner, colour, x, y, width, height)
    local edge = ui.Rectangle.new(owner)
    edge:SetPos(x, y)
    edge:SetSize(width, height)
    edge.fill = true
    edge.colour = colour
    edge.clickthrough = true
end

-- Each tab supplies its edit actions and optional Owned text. Return the
-- bottom of the full selection so the list can scroll it into view.
function itemEditor.drawExpanded(row, y, width, rowHeight, context, options)
    local owner = context.list.content
    local editor, editorHeight = drawControls(owner, y + rowHeight, width, context, options)
    local bottom = y + rowHeight + editorHeight
    local colour = options.outlineColour

    -- Draw each edge on its own layer so the raised row cannot cover it.
    outlineEdge(row, colour, 0, 0, width, 1)
    outlineEdge(row, colour, 0, 0, 1, rowHeight)
    outlineEdge(row, colour, width - 1, 0, 1, rowHeight)
    outlineEdge(editor, colour, 0, 0, 1, editorHeight)
    outlineEdge(editor, colour, width - 1, 0, 1, editorHeight)
    if options.owned then
        local height = itemEditor.ownedHeight
        local detail = drawOwned(owner, bottom, width, options.owned, options.toggle)
        outlineEdge(detail, colour, 0, 0, 1, height)
        outlineEdge(detail, colour, width - 1, 0, 1, height)
        outlineEdge(detail, colour, 0, height - 1, width, 1)
        return bottom + height
    end
    outlineEdge(editor, colour, 0, editorHeight - 1, width, 1)
    return bottom
end

-- Keep the previous position unless an editor action asks to reveal its bottom.
function itemEditor.restoreScroll(view, scroll, revealBottom)
    local height = view.root.height
    if revealBottom and revealBottom > scroll + height then
        scroll = revealBottom - height + 3
    end
    view:SetScrollPosition(scroll)
end

return itemEditor

-- Owns the shared expanded row layout, controls, and unsaved inputs.
local buttonToggles = require("src/ui/components/controls/buttonToggles")
local textFields = require("src/ui/components/controls/textFields")

local itemEditor = { height = 47, ownedHeight = 24, countButtonWidth = 20 }
local countFieldHeight = 24
-- Keep drafts when a live count update recreates the expanded row. Nil closes the count field.
local goalDraft, countDraft, armed = "", nil, nil
local rowControls = {}

-- Destroy controls before the tracker replaces the expanded row.
function itemEditor.clear()
    for _, control in ipairs(rowControls) do control:Destroy() end
    rowControls = {}
end

-- Clear input drafts and confirmation when the selection changes.
function itemEditor.reset()
    goalDraft, countDraft, armed = "", nil, nil
end

-- The game may clear the Hub before the plugin releases the old page.
function itemEditor.forget()
    itemEditor.reset()
    rowControls = {}
end

-- Accept only whole values at or above the field's minimum.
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

-- Draw the shared backdrop without intercepting clicks.
function itemEditor.drawBackground(layer, width, height)
    local background = ui.Rectangle.new(layer)
    background:SetSize(width, height)
    background.fill = true
    background.colour = Vector4.new(0.10, 0.085, 0.06, 0.7)
    background.clickthrough = true
end

-- Draw standard game sprites for the compact row actions.
local function spriteButton(parent, spriteId, action, x, y, size, disabled, highlighted)
    local icon = ui.Sprite.new(parent)
    icon:SetPos(x, y)
    icon:SetSize(size, size)
    icon.spriteID = spriteId
    local tint = highlighted and 0xFF453AFF or (disabled and 0x807970FF or 0xFFFFFFFF)
    icon.rgba = tint
    icon.clickthrough = not action
    if action and not disabled then
        -- Run the icon action without passing the click to the resource row.
        icon:Subscribe(ui.Hook.ONCLICK, function()
            action()
            return false
        end)
    end
    if not disabled then
        -- Show an enabled icon's hover tint while retaining its confirmation colour.
        icon:Subscribe(ui.Hook.ONMOUSEOVER, function()
            icon.rgba = highlighted and tint or 0xFFE6AFFF
        end)
        -- Restore the normal tint when the pointer leaves.
        icon:Subscribe(ui.Hook.ONMOUSELEAVE, function() icon.rgba = tint end)
    end
    return icon
end

-- Draw the edit icon and tooltip while leaving its hit test to the row.
function itemEditor.drawCountButton(row, width, context)
    local icon = spriteButton(row, id.Sprite.RS3_ICON_EDIT_23PX_0, nil,
        width - itemEditor.countButtonWidth, 3, 16)
    rowControls[#rowControls + 1] = icon
    context.tooltip:bind(icon, countDraft == nil and "Edit count" or "Close count input")
    return icon
end

-- Open or close the count field while keeping the resource selected.
function itemEditor.toggleCount(context)
    countDraft = countDraft == nil and "" or nil
    armed = nil
    context.redraw()
end

-- Draw the active fields and actions and return their combined height.
local function drawControls(owner, y, width, context, options)
    local showCount = options.setCount and countDraft ~= nil
    local goalY = showCount and countFieldHeight or 0
    local height = itemEditor.height + goalY
    local layer = ui.Layer.new(owner)
    layer:SetPos(2, y)
    layer:SetSize(width, height)
    itemEditor.drawBackground(layer, width, height)
    local fieldMargin = ui.Margin.new(8, 0, 8, 0)

    if showCount then
        -- Validate a submitted count before queuing the edit.
        local function setCount(text)
            local amount = amountFrom(text, 0)
            if not amount then return end
            -- Ignore stale count edits if the selected row or open field changed.
            context.queue(function()
                if not options.isSelected() or countDraft == nil then return end
                countDraft, armed = nil, nil
                options.setCount(amount)
                context.redraw()
            end)
        end
        local setWidth = 42
        local countField = textFields.input(layer, {
            x = 4, y = 3, width = width - setWidth - 12, height = 21,
            contentMargin = fieldMargin,
            text = countDraft, placeholder = "Count",
            filterMode = ui.InputFieldFilterMode.NUMBERS_AS_TEXT, maxLength = 12,
            -- Keep the unsaved count when a refresh rebuilds the field.
            onChange = function(value) countDraft = value end,
            onSubmit = setCount
        })
        rowControls[#rowControls + 1] = countField
        -- Submit the current field value using the same path as Enter.
        rowControls[#rowControls + 1] = buttonToggles.button(layer, "Set", function()
            setCount(countField.content)
        end, {
            x = width - setWidth - 4, y = 3, width = setWidth, height = 21
        })
    end

    -- Validate a positive whole goal before queuing it.
    local function setGoal(text)
        local amount = amountFrom(text, 1)
        if not amount then return end
        -- Save the validated goal and clear the draft and pending confirmation.
        context.queue(function()
            options.setGoal(amount)
            goalDraft, armed = "", nil
        end)
    end

    local goalField = textFields.input(layer, {
        x = 4, y = goalY + 3, width = width - 8, height = 21,
        contentMargin = fieldMargin,
        text = goalDraft, placeholder = "Goal",
        filterMode = ui.InputFieldFilterMode.NUMBERS_AS_TEXT, maxLength = 12,
        -- Keep the unsaved goal when a refresh rebuilds the field.
        onChange = function(value) goalDraft = value end,
        onSubmit = setGoal
    })
    rowControls[#rowControls + 1] = goalField

    -- Place an action icon and register its hover help.
    local function addIcon(spriteId, tip, action, x, disabled, size, highlighted)
        size = size or 16
        local button = spriteButton(layer, spriteId, action, x, goalY + 35 - size / 2, size,
            disabled, highlighted)
        rowControls[#rowControls + 1] = button
        context.tooltip:bind(button, tip)
    end

    -- Submit the current goal field through the shared validation path.
    addIcon(id.Sprite.RS3_BONDS_ICONS_MEDIUM_3, "Set goal (or press Enter in the Goal field)", function()
        setGoal(goalField.content)
    end, 4)
    -- Queue removal of the selected resource's goal.
    addIcon(id.Sprite.RS3_ICON_CLEAR_16PX_0, "Clear goal", function()
        -- Clear the saved goal and cancel any armed action.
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
        -- Defer the pin toggle until the action queue runs.
        pin:Subscribe(ui.Hook.ONCLICK, function()
            context.queue(options.pin)
            return true
        end)
        rowControls[#rowControls + 1] = pin
        context.tooltip:bind(pin, options.pinned and "Unpin resource" or "Pin resource to top")
    end

    local resetX = options.remove and width - 42 or width - 22
    local resetTip = options.setCount and "Reset count (click twice)"
        or "Reset gains (click twice)"
    -- Require confirmation before resetting a count or observed gains.
    addIcon(id.Sprite.RS3_ICON_STOPWATCH_RESET_0, resetTip, function()
        if armed == "reset" then
            -- Apply the confirmed reset and close the editor.
            context.queue(function()
                options.reset()
                options.close()
                itemEditor.reset()
            end)
        else
            -- Arm reset and redraw the button with its confirmation tint.
            context.queue(function()
                armed = "reset"
                context.redraw()
            end)
        end
    end, resetX, false, 20, armed == "reset")

    if options.remove then
        -- Offer the same two-click confirmation before removing a resource.
        addIcon(id.Sprite.RS3_ICON_CHAT_CLEAR_HISTORY_0, "Remove resource (click twice)", function()
            if armed == "remove" then
                -- Remove the selected resource after the second click and clear its editor.
                context.queue(function()
                    options.remove()
                    options.close()
                    itemEditor.reset()
                end)
            else
                -- Arm removal and refresh the editor to show its confirmation tint.
                context.queue(function()
                    armed = "remove"
                    context.redraw()
                end)
            end
        end, width - 22, false, 20, armed == "remove")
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

-- Add a non-interactive edge to the expanded selection outline.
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

-- Scroll past the preserved position only when the expanded editor needs room.
function itemEditor.restoreScroll(view, scroll, revealBottom)
    local height = view.root.height
    if revealBottom and revealBottom > scroll + height then
        view:SetScrollPosition(revealBottom - height + 3)
    end
end

return itemEditor

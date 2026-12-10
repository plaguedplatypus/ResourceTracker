-- Builds the native controls shared by the Hub, Settings, and Session History.
local controls = {}

-- Create a native button with a centred, single-line label and optional press handler.
function controls.button(parent, label, onPress, options)
    local button = ui.Button.new(parent)
    button.stylesheetID = id.StyleSheet.BUTTON_DEFAULT
    button.clickthrough = false
    button:SetPos(options.x, options.y)
    button:SetSize(options.width, options.height)
    button.label = label
    button.text.font = id.Font.MUSEO_SANS_11PT_REGULAR
    button.text:AlignTo(ui.AlignMode.CENTRE)
    button.text.maxLines = 1
    button.enabled = onPress ~= nil and not options.disabled
    local colour = options.disabled and options.disabledColour or options.colour
    if colour then button.text.rgba = colour end
    if onPress then button:Subscribe(ui.Hook.ONBUTTONPRESSED, onPress) end
    return button
end

-- Lay out a column of checkboxes with one stable value per choice.
function controls.checks(parent, choices, options)
    local rowHeight = 22
    for index, choice in ipairs(choices) do
        local check = ui.Check.new(parent)
        check.stylesheetID = id.StyleSheet.CHECKBOX_DEFAULT_LEFT_ALIGNED
        check.clickthrough = false
        check:SetPos(options.x, options.y + (index - 1) * rowHeight)
        check:SetSize(options.width, rowHeight)
        check.label = choice.text
        check.text.font = id.Font.MUSEO_SANS_11PT_REGULAR
        check.buttonSize = 16
        check.value = choice.selected == true
        check.enabled = not choice.disabled
        -- Report the checkbox's new value for its associated choice.
        check:Subscribe(ui.Hook.ONBUTTONPRESSED, function()
            options.onChange(choice.value, check.value)
        end)
    end
end

-- Populate a native dropdown and apply its initial selection before subscribing.
function controls.combo(parent, options)
    local combo = ui.ComboField.new(parent)
    combo.stylesheetID = id.StyleSheet.COMBO_DEFAULT
    combo.clickthrough = false
    combo:SetPos(options.x, options.y)
    combo:SetSize(options.width, options.height)
    combo.entryHeight = options.height
    combo.entryText.font = id.Font.MUSEO_SANS_11PT_REGULAR
    combo.dropdownMaxVisibleEntries = options.maxVisibleEntries
    for _, entry in ipairs(options.entries) do
        combo:Add(entry.text, entry.id)
    end
    if options.selectedID then combo:Select(options.selectedID) end
    -- Forward only a selected entry to the caller.
    combo:Subscribe(ui.Hook.ONSELECTIONCHANGED, function(_, entryId, reason)
        if reason == ui.SelectionChangeEvent.SELECTED then options.onChange(entryId) end
    end)
end

-- Configure the native field, including its input filter and optional handlers.
function controls.input(parent, options)
    local input = ui.InputField.new(parent)
    input.stylesheetID = id.StyleSheet.INPUT_DEFAULT
    input.clickthrough = false
    input:SetPos(options.x, options.y)
    input:SetSize(options.width, options.height)
    input:Setup(ui.TextContentVisibilityMode.VISIBLE,
        options.filterMode or ui.InputFieldFilterMode.NONE, options.maxLength)
    input.text.font = id.Font.MUSEO_SANS_11PT_REGULAR
    input.text.alignVertical = ui.AlignMode.CENTRE
    if options.contentMargin then
        local margin = input.contentMargin
        margin.left, margin.top = options.contentMargin.left, options.contentMargin.top
        margin.right, margin.bottom = options.contentMargin.right, options.contentMargin.bottom
    end
    if options.placeholder then input.emptyText = options.placeholder end
    input.content = options.text
    if options.onChange or options.onSubmit then
        -- Route draft edits and submitted values to the appropriate handlers.
        input:Subscribe(ui.Hook.ONCONTENTCHANGED, function(_, reason, text)
            if reason == ui.InputFieldActionResult.CONTENT_CHANGE and options.onChange then
                options.onChange(text)
            elseif reason == ui.InputFieldActionResult.SUBMIT and options.onSubmit then
                options.onSubmit(input.content)
            end
        end)
    end
    return input
end

return controls

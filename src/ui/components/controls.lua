-- Builds native controls and provides consistent text and toggle styling.
local controls = {
    gold = 0xF3C971FF,
    textColour = 0xE8DDC7FF,
    labelFont = id.Font.NOTOSANS_15,
}
local buttonColour = 0xF5F5F5FF

-- Create a native button with a centred, single-line label and optional press handler.
function controls.button(parent, label, onPress, options)
    local button = ui.Button.new(parent)
    button.stylesheetID = id.StyleSheet.BUTTON_DEFAULT
    button.clickthrough = false
    button:SetPos(options.x, options.y)
    button:SetSize(options.width, options.height)
    button.label = label
    button.enabled = onPress ~= nil and not options.disabled
    if not options.keepNativeLabel then
        button.text.font = controls.labelFont
        button.text:AlignTo(ui.AlignMode.CENTRE)
        button.text.maxLines = 1
        local colour = options.disabled and options.disabledColour or options.colour
        if button.enabled or colour then button.text.rgba = colour or buttonColour end
    end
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
        check.text.font = controls.labelFont
        check.buttonSize = 16
        check.value = choice.selected == true
        check.enabled = not choice.disabled
        -- Report the checkbox's new value for its associated choice.
        check:Subscribe(ui.Hook.ONBUTTONPRESSED, function()
            options.onChange(choice.value, check.value)
        end)
    end
end

-- Create a field with an optional stylesheet, filter, length limit, and edit handlers.
-- A filter override keeps the stylesheet's maximum length unless a limit is supplied.
-- Without either option, keep the stylesheet's native input setup.
function controls.input(parent, options)
    local input = ui.InputField.new(parent)
    input.stylesheetID = options.stylesheetId or id.StyleSheet.INPUT_DEFAULT
    input.clickthrough = false
    input:SetPos(options.x, options.y)
    input:SetSize(options.width, options.height or 24)
    if options.maxLength or options.filterMode then
        input:Setup(ui.TextContentVisibilityMode.VISIBLE,
            options.filterMode or ui.InputFieldFilterMode.NONE, options.maxLength or input.maxLength)
    end
    input.text.font = id.Font.MUSEO_SANS_11PT_REGULAR
    input.text.alignVertical = ui.AlignMode.CENTRE
    if options.contentMargin then
        local margin = input.contentMargin
        margin.left, margin.top = options.contentMargin.left, options.contentMargin.top
        margin.right, margin.bottom = options.contentMargin.right, options.contentMargin.bottom
    end
    if options.placeholder then input.emptyText = options.placeholder end
    input.content = options.text or ""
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

-- Keep a generated value selectable for copying. The setter takes a string
-- or nil to clear and disable the field. The second return is the field for layout.
function controls.copyField(parent, options)
    local value, field
    options.onChange = function(edited)
        local content = value or ""
        if edited ~= content then field.content = content end
    end
    field = controls.input(parent, options)
    field.enabled = false
    local function setValue(nextValue)
        if nextValue == value then return end
        value = nextValue
        field.content = value or ""
        field.enabled = value ~= nil
    end
    return setValue, field
end

-- Place a button with its native label styling and a default height of 30 interface units.
function controls.positionedButton(parent, caption, x, y, width, onPress, height)
    return controls.button(parent, caption, onPress, {
        x = x, y = y, width = width, height = height or 30, keepNativeLabel = true,
    })
end

-- Draw click-through text with optional colour and height.
function controls.text(parent, caption, x, y, width, colour, height)
    local text = ui.Text.new(parent)
    text:SetPos(x, y)
    text:SetSize(width, height or 22)
    text.font = id.Font.MUSEO_SANS_15PT_REGULAR
    text.rgba = colour or controls.textColour
    text.content = caption
    text.clickthrough = true
    return text
end

-- Draw a vertically centred, single-line label.
function controls.label(parent, caption, x, y, width, colour)
    local text = controls.text(parent, caption, x, y, width, colour)
    text.alignVertical = ui.AlignMode.CENTRE
    text.maxLines = 1
    return text
end

-- Set a button label colour to reflect its active state.
function controls.mark(button, active)
    button.text.rgba = active and controls.gold or controls.textColour
end

-- Keep the active state visible, and let callers resync shared settings on tab changes.
function controls.toggle(parent, caption, x, y, width, active, onChange)
    local function draw(button)
        button.label = caption .. (button.isToggled and " on" or " off")
        controls.mark(button, button.isToggled)
    end
    local button = controls.positionedButton(parent, caption, x, y, width, function(pressed)
        draw(pressed)
        onChange(pressed.isToggled)
    end, 28)
    button.canToggle = true
    local function setActive(value)
        button.isToggled = value
        draw(button)
    end
    setActive(active)
    return button, setActive
end

-- Draw a solid, click-through rectangle.
function controls.fill(parent, colour, x, y, width, height)
    local rectangle = ui.Rectangle.new(parent)
    rectangle:SetPos(x, y)
    rectangle:SetSize(width, height)
    rectangle.fill = true
    rectangle.rgba = colour
    rectangle.clickthrough = true
    return rectangle
end

return controls

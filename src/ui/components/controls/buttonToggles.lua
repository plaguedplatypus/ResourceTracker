-- Builds native buttons, toggle buttons, and checkbox groups.
local buttonToggles = {
    gold = 0xF3C971FF,
    textColour = 0xE8DDC7FF,
    labelFont = id.Font.NOTOSANS_15,
}
local buttonColour = 0xF5F5F5FF

-- Create a native button with a centred, single-line label and optional press handler.
function buttonToggles.button(parent, label, onPress, options)
    local button = ui.Button.new(parent)
    button.stylesheetID = id.StyleSheet.BUTTON_DEFAULT
    button.clickthrough = false
    button:SetPos(options.x, options.y)
    button:SetSize(options.width, options.height)
    button.label = label
    button.enabled = onPress ~= nil and not options.disabled
    if not options.keepNativeLabel then
        button.text.font = buttonToggles.labelFont
        button.text:AlignTo(ui.AlignMode.CENTRE)
        button.text.maxLines = 1
        local colour = options.disabled and options.disabledColour or options.colour
        if button.enabled or colour then button.text.rgba = colour or buttonColour end
    end
    if onPress then button:Subscribe(ui.Hook.ONBUTTONPRESSED, onPress) end
    return button
end

-- Lay out a column of checkboxes with one stable value per choice.
function buttonToggles.checks(parent, choices, options)
    local rowHeight = 22
    for index, choice in ipairs(choices) do
        local check = ui.Check.new(parent)
        check.stylesheetID = id.StyleSheet.CHECKBOX_DEFAULT_LEFT_ALIGNED
        check.clickthrough = false
        check:SetPos(options.x, options.y + (index - 1) * rowHeight)
        check:SetSize(options.width, rowHeight)
        check.label = choice.text
        check.text.font = buttonToggles.labelFont
        check.buttonSize = 16
        check.value = choice.selected == true
        check.enabled = not choice.disabled
        -- Report the checkbox's new value for its associated choice.
        check:Subscribe(ui.Hook.ONBUTTONPRESSED, function()
            options.onChange(choice.value, check.value)
        end)
    end
end

-- Place a button with its native label styling and a default height of 30 interface units.
function buttonToggles.positionedButton(parent, caption, x, y, width, onPress, height)
    return buttonToggles.button(parent, caption, onPress, {
        x = x, y = y, width = width, height = height or 30, keepNativeLabel = true,
    })
end

-- Set a button label colour to reflect its active state.
function buttonToggles.mark(button, active)
    button.text.rgba = active and buttonToggles.gold or buttonToggles.textColour
end

-- Keep the active state visible, and let callers resync shared settings on tab changes.
function buttonToggles.toggle(parent, caption, x, y, width, active, onChange)
    local function draw(button)
        button.label = caption .. (button.isToggled and " on" or " off")
        buttonToggles.mark(button, button.isToggled)
    end
    local button = buttonToggles.positionedButton(parent, caption, x, y, width, function(pressed)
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

return buttonToggles

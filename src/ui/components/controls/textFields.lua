-- Builds native text fields for editing and copying values.
local textFields = {}

-- Create a field with an optional stylesheet, filter, length limit, and edit handlers.
-- A filter override keeps the stylesheet's maximum length unless a limit is supplied.
-- Without either option, keep the stylesheet's native input setup.
function textFields.input(parent, options)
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
function textFields.copyField(parent, options)
    local value, field
    options.onChange = function(edited)
        local content = value or ""
        if edited ~= content then field.content = content end
    end
    field = textFields.input(parent, options)
    field.enabled = false
    local function setValue(nextValue)
        if nextValue == value then return end
        value = nextValue
        field.content = value or ""
        field.enabled = value ~= nil
    end
    return setValue, field
end

return textFields

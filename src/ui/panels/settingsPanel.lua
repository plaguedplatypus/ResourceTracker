-- Presents display and overlay settings, skill controls, and saved profile actions.
local catalog = require("src/catalog/resourceCatalog")
local decisions = require("src/tracking/counting")
local persistence = require("src/storage/persistence")
local state = require("src/tracking/trackerState")
local windows = require("src/ui/panels/panelWindow")
local scrollView = require("src/ui/components/scrollView")
local buttonToggles = require("src/ui/components/controls/buttonToggles")
local picker = require("src/ui/components/picker")
local compactTooltip = require("src/ui/components/compactTooltip")

local settingsPanel = {}
-- Owns the settings window opened from the Hub footer.
local window
local root, view, queue
local tooltip, profilePicker, overlayPicker
local armedSkill, profileAction, selectedAccount, profileError, needsBuild
local shownGeneration = -1

local titleColour = Vector4.new(0.95, 0.75, 0.38, 1)
local confirmColour = 0xFF6254FF
local scrollStep = 32 -- Pixels per wheel delta.

-- Keep settings section headings consistent with the tracker theme.
local function title(owner, content, x, y, width)
    local value = ui.Text.new(owner)
    value:SetPos(x, y)
    value:SetSize(width, 18)
    value.content = content
    value.font = id.Font.CINZEL_13PT_BOLD
    value.colour = titleColour
    value.alignVertical = ui.AlignMode.CENTRE
    value.maxLines = 1
    value.clickthrough = true
end

-- Draw a section heading with an adjacent help icon.
local function titleWithInfo(owner, content, x, y, width, help)
    title(owner, content, x, y, width)
    local icon = ui.Sprite.new(owner)
    local iconX = x + utils.CalcTextWidth(id.Font.CINZEL_13PT_BOLD, content) + 7
    icon:SetPos(iconX, y + 1)
    icon:SetSize(14, 14)
    icon.spriteID = id.Sprite.RS3_ICON_INFO
    tooltip:bind(icon, help)
    return iconX
end

-- Add a short note and return its label for further alignment or updates.
local function note(owner, content, x, y, width)
    local value = ui.Text.new(owner)
    value:SetPos(x, y)
    value:SetSize(width, 18)
    value.content = content
    value.font = buttonToggles.labelFont
    value.colour = Vector4.new(0.85, 0.78, 0.67, 1)
    value.alignVertical = ui.AlignMode.CENTRE
    value.maxLines = 1
    value.clickthrough = true
    return value
end

-- Invalidate the Settings pickers before replacing their parent layers.
local function destroyPickers()
    if profilePicker then profilePicker:destroy(); profilePicker = nil end
    if overlayPicker then overlayPicker:destroy(); overlayPicker = nil end
end

-- Lay out visible skill tabs and display settings in the available panel size.
local function build()
    destroyPickers()
    needsBuild = false
    local scrollY = view and view.scrollY or 0
    local generation = state.getGeneration()
    if shownGeneration ~= generation then
        profileAction, selectedAccount, profileError = nil, nil, nil
        shownGeneration = generation
    end
    if tooltip then tooltip:destroy() end
    local width, height
    root, width, height = windows.rebuildContent(window, root, view)
    local surface = window.surface
    -- Reject scroll and tooltip operations if this Settings surface was replaced.
    local function isAttached()
        return windows.isAttached(window) and window.surface == surface
    end
    local bottomY = height - 85
    view = scrollView.new(root, {
        x = 2, y = 2, width = width - 4, height = math.max(1, bottomY - 6),
        scrollStep = scrollStep,
        -- Block Settings scrolling while one of its dropdown menus is open.
        isBlocked = function()
            return (profilePicker and profilePicker:isOpen()) or (overlayPicker and overlayPicker:isOpen())
        end
    }, surface, isAttached)
    tooltip = compactTooltip.new(surface, isAttached)

    local settings = state.getSettings()
    local choices = {}
    local hidden = settings.hiddenSkills or {}
    for _, category in ipairs(catalog.getCategories()) do
        if category.id ~= "all" then
            choices[#choices + 1] = {
                text = category.label, value = category.id, selected = not hidden[category.id]
            }
        end
    end
    local showGoals = settings.showGoals ~= false
    local showGoalBars = settings.showGoalBars == true
    local displayChoices = {
        { text = "Show item icons", value = "showIcons", selected = settings.showIcons ~= false },
        { text = "Show goals", value = "showGoals", selected = showGoals },
        { text = "Show goal progress bars", value = "showGoalBars",
            selected = showGoalBars, disabled = not showGoals },
        { text = "Hide goal progress text", value = "hideGoalText",
            selected = settings.hideGoalText == true, disabled = not showGoals or not showGoalBars },
        -- RuneScape text tags tint only the sign, matching the resource rows.
        { text = "Show <col=66D97A>+</col> on gains", value = "showGainPlus",
            selected = settings.showGainPlus ~= false },
        { text = "Show Artefacts", value = "showArtefacts",
            selected = settings.showArtefacts ~= false }
    }
    local hubChoices = {
        { text = "Hide Plugin Hub ribbon", value = "hidePluginHubRibbon",
            selected = settings.hidePluginHubRibbon == true }
    }
    local controlsY = 24
    local overlayTitleY = controlsY + #displayChoices * 22 + 6
    local overlayControlsY = overlayTitleY + 20
    local hintY = overlayControlsY + 22
    local rowsY = hintY + 22
    local overlayModeY = rowsY + 24
    local backdropY = overlayModeY + 24
    local opacityY = backdropY + 22 + 4
    local sliderY = opacityY + 20
    local sliderHeight = 22
    local hubTitleY = math.max(controlsY + #choices * 22, sliderY + sliderHeight + 4) + 6
    local hubControlsY = hubTitleY + 20
    -- Reserve the scrollbar gutter before sizing either column.
    view:SetContentHeight(hubControlsY + #hubChoices * 22 + 4)
    local leftX, gap = 6, 16
    local columnWidth = math.floor((view.contentWidth - leftX * 2 - gap) / 2)
    local rightX = leftX + columnWidth + gap

    local clearWidth = 100
    local choiceWidth = columnWidth - clearWidth - 6
    local divider = ui.Rectangle.new(view.content)
    divider:SetPos(leftX + columnWidth + gap // 2, 4)
    divider:SetSize(1, controlsY + #choices * 22 - 4)
    divider.fill = true
    divider.colour = Vector4.new(0.72, 0.48, 0.18, 0.55)
    divider.clickthrough = true

    title(view.content, "VISIBLE TABS", leftX, 4, columnWidth)
    buttonToggles.checks(view.content, choices, {
        x = leftX, y = controlsY, width = choiceWidth,
        -- Hiding the active skill selects All while keeping saved group filters.
        onChange = function(skill, selected)
            -- Copy the hidden-skill set so other settings retain their values.
            queue(function()
                local nextHidden = {}
                for name, value in pairs(state.getSettings().hiddenSkills or {}) do
                    nextHidden[name] = value
                end
                if selected then
                    nextHidden[skill] = nil
                else
                    nextHidden[skill] = true
                end
                state.setSetting("hiddenSkills", nextHidden)
                if not selected and state.getSettings().category == skill then
                    state.setSetting("category", "all")
                end
                armedSkill, profileAction, needsBuild = nil, nil, true
            end)
        end
    })
    for index, choice in ipairs(choices) do
        local skill = choice.value
        buttonToggles.button(view.content,
            armedSkill == skill and "Confirm"
                -- Use the first press to arm this skill's action and the next press to confirm it.
                or (skill == "ports" and "Reset gains" or "Clear"), function()
                -- Ports stock comes from the game, so its action resets only
                -- observed gains; other skills remove their tracked rows.
                queue(function()
                    if armedSkill == skill then
                        state.clearSkill(skill)
                        armedSkill = nil
                    else
                        armedSkill = skill
                    end
                    profileAction = nil
                    needsBuild = true
                end)
            end, { x = leftX + choiceWidth + 6,
                y = controlsY + (index - 1) * 22, width = clearWidth, height = 20 })
    end

    -- Apply persistent changes during Logic.
    local function changeDisplay(name, selected)
        -- Ignore an edit queued for another character and rebuild after saving.
        queue(function()
            if state.getGeneration() ~= generation then return end
            state.setSetting(name, selected)
            armedSkill, profileAction, needsBuild = nil, nil, true
        end)
    end

    title(view.content, "DISPLAY", rightX, 4, columnWidth)
    buttonToggles.checks(view.content, displayChoices, {
        x = rightX, y = controlsY, width = columnWidth,
        onChange = changeDisplay
    })

    title(view.content, "OVERLAY", rightX, overlayTitleY, columnWidth)
    buttonToggles.checks(view.content, {
        { text = "Show items overlay", value = "showOverlay", selected = settings.showOverlay == true }
    }, { x = rightX, y = overlayControlsY, width = columnWidth, onChange = changeDisplay })
    local hintInset = 22
    note(view.content, "Shift+drag to move Overlay.", rightX + hintInset, hintY, columnWidth - hintInset)

    local rowLimits = persistence.overlayRows
    local rows = settings.overlayRows or rowLimits.default
    -- Change the maximum overlay row count by one control step.
    local function adjustRows(step)
        -- Clamp against the latest saved value in case several presses were queued.
        queue(function()
            local current = state.getSettings().overlayRows or rowLimits.default
            local nextRows = math.max(rowLimits.min, math.min(rowLimits.max, current + step))
            state.setSetting("overlayRows", nextRows)
            armedSkill, profileAction, needsBuild = nil, nil, true
        end)
    end
    note(view.content, "Overlay rows", rightX, rowsY + 1, 96)
    -- Decrease the visible overlay row limit.
    buttonToggles.button(view.content, "-", function() adjustRows(-1) end,
        { x = rightX + 97, y = rowsY, width = 28, height = 20,
            disabled = rows == rowLimits.min })
    local rowCount = note(view.content, tostring(rows), rightX + 127, rowsY + 1, 26)
    rowCount.alignHorizontal = ui.AlignMode.CENTRE
    -- Increase the visible overlay row limit.
    buttonToggles.button(view.content, "+", function() adjustRows(1) end,
        { x = rightX + 155, y = rowsY, width = 28, height = 20,
            disabled = rows == rowLimits.max })

    local overlayLabelWidth = 100
    note(view.content, "Overlay items", rightX, overlayModeY + 2, overlayLabelWidth)
    overlayPicker = picker.new(view.content, surface, queue, {
        x = rightX + overlayLabelWidth, y = overlayModeY, width = columnWidth - overlayLabelWidth, height = 22,
        entries = {
            { text = "Recent Items", value = "recent" },
            { text = "Pinned Items", value = "pinned" }
        },
        selectedIndex = settings.overlayMode == "pinned" and 2 or 1,
        isAttached = isAttached, extendBelowWindow = true, dismissArea = root,
        -- Save the mode for the character whose Settings view opened the list.
        onSelect = function(mode)
            if state.getGeneration() ~= generation then return end
            state.setSetting("overlayMode", mode)
            armedSkill, profileAction, needsBuild = nil, nil, true
        end
    })
    buttonToggles.checks(view.content, {
        { text = "Show overlay background", value = "showOverlayBackdrop",
            selected = settings.showOverlayBackdrop == true }
    }, { x = rightX, y = backdropY, width = columnWidth, onChange = changeDisplay })

    local opacityLimits = persistence.overlayBackdropOpacity
    local opacity = settings.overlayBackdropOpacity or opacityLimits.default
    note(view.content, "Background opacity", rightX, opacityY, columnWidth - 42)
    local opacityValue = note(view.content, opacity .. "%", rightX + columnWidth - 42, opacityY, 42)
    opacityValue.alignHorizontal = ui.AlignMode.BOTTOMRIGHT
    local pendingOpacity
    local opacitySlider = ui.Slider.new(view.content)
    opacitySlider.stylesheetID = id.StyleSheet.SLIDER_DEFAULT
    opacitySlider.clickthrough = false
    opacitySlider:SetPos(rightX, sliderY)
    opacitySlider:SetSize(columnWidth, sliderHeight)
    opacitySlider:Setup(opacityLimits.min, opacityLimits.max, opacity, 1, 1)
    opacitySlider.enabled = settings.showOverlayBackdrop == true
    opacitySlider.labelsText.font = buttonToggles.labelFont
    opacitySlider.labelsText.colour = opacityValue.colour
    -- Update the percentage live and coalesce slider changes into one queued save.
    opacitySlider:Subscribe(ui.Hook.ONSELECTIONCHANGED, function(_, value)
        opacityValue.content = value .. "%"
        local queued = pendingOpacity ~= nil
        pendingOpacity = value
        if queued then return end
        -- Save the latest slider value only for the character that started the edit.
        queue(function()
            local latest = pendingOpacity
            pendingOpacity = nil
            if state.getGeneration() == generation then
                state.setSetting("overlayBackdropOpacity", latest)
            end
        end)
    end)

    titleWithInfo(view.content, "PLUGIN HUB", leftX, hubTitleY, columnWidth,
        "Turn on *Hide Plugin Hub ribbon* to give the tracker more room. "
        .. "The ribbon returns when you leave the tracker's page.")
    buttonToggles.checks(view.content, hubChoices, {
        x = leftX, y = hubControlsY, width = view.contentWidth - leftX * 2,
        onChange = changeDisplay
    })
    view:BindWheel()

    local separator = ui.Rectangle.new(root)
    separator:SetPos(8, bottomY - 5)
    separator:SetSize(width - 16, 1)
    separator.fill = true
    separator.colour = Vector4.new(0.72, 0.48, 0.18, 0.55)
    separator.clickthrough = true

    local ready = state.isReady()
    local target = state.getAccount()
    local profiles = persistence.profiles()
    local characterName = state.getCharacterName()
    local entries = { {
        text = not ready and "Loading profile..." or characterName and ("Current: " .. characterName) or "Current",
        value = target
    } }
    local selectedIndex = 1
    for _, profile in ipairs(profiles) do
        if profile.account ~= target then
            local index = #entries + 1
            -- Show names and counts while keeping the account key for selection.
            entries[index] = {
                text = string.format("%s - %.0f items", profile.name, profile.count),
                value = profile.account
            }
            if selectedAccount == profile.account then selectedIndex = index end
        end
    end
    local account = entries[selectedIndex].value
    local isCurrent = account == target
    if selectedAccount ~= account and profileAction ~= "deleteAll" then
        profileAction = nil
    end
    selectedAccount = account

    local infoX = titleWithInfo(root, "SAVED PROFILES", 8, bottomY + 2, width - 16,
        "Saved Profiles - are shared by characters on this device.<br><br>"
        .. "*Current* is this character's active save.<br><br>"
        .. "*Copy Profile* replaces this character's save with a copy of the selected profile.<br><br>"
        .. "*Delete Profile* permanently removes the selected save.")
    local actionWidth, actionGap = 120, 8
    local deleteX = width - 8 - actionWidth
    local copyX = deleteX - actionGap - actionWidth
    local pickerY = bottomY + 23
    local pickerWidth = copyX - actionGap - 8
    if ready and #entries > 1 then
        profilePicker = picker.new(root, surface, queue, {
            x = 8, y = pickerY, width = pickerWidth, height = 22,
            entries = entries, selectedIndex = selectedIndex, maxVisibleEntries = 8, isAttached = isAttached,
            extendBelowWindow = true,
            -- Change the target only if the active character is still the same.
            onSelect = function(accountKey)
                if state.getGeneration() ~= generation then return end
                selectedAccount = accountKey
                profileAction, profileError, needsBuild = nil, nil, true
            end
        })
    else
        -- Keep the profile visible while loading or when there is no other choice.
        local profileDisplay = buttonToggles.button(root, entries[1].text, nil, {
            x = 8, y = pickerY, width = pickerWidth, height = 22,
            disabled = true, disabledColour = 0xD9C7ABFF
        })
        profileDisplay.text.alignHorizontal = ui.AlignMode.TOPLEFT
    end

    -- Create a guarded copy or delete action for the selected profile.
    local function addProfileAction(action, label, confirmLabel, x, apply)
        local enabled = ready and (action == "delete" or not isCurrent)
        local confirming = profileAction == action
        -- Arm the requested action on the first press and verify confirmation on the second.
        buttonToggles.button(root, confirming and confirmLabel or label, function()
            if not enabled or selectedAccount ~= account then return end
            profileError = nil
            if confirming then
                if profileAction ~= action then return end
                profileAction = nil
                -- Apply only to the originally selected profile and invalidate pending gains after a current-profile delete.
                queue(function()
                    if state.getGeneration() ~= generation or selectedAccount ~= account then return end
                    if apply(account, target) then
                        if action == "delete" and isCurrent then decisions.discardPending() end
                        selectedAccount = nil
                    else
                        profileError = "Could not " .. action .. " the selected profile."
                    end
                    needsBuild = true
                end)
            else
                armedSkill, profileAction, needsBuild = nil, action, true
            end
        end, { x = x, y = pickerY, width = actionWidth, height = 22,
            colour = confirming and confirmColour or nil, disabled = not enabled })
    end
    addProfileAction("copy", "Copy Profile", "Confirm Copy", copyX, state.restoreProfile)
    addProfileAction("delete", "Delete Profile", "Confirm Delete", deleteX, state.deleteProfile)

    local allWidth = 154
    local allX = width - 8 - allWidth
    local allY = pickerY + 30
    local confirmingAll = profileAction == "deleteAll"
    local profileNote = profileError
        or profileAction == "copy" and "Replace this character's save with a copy."
        or profileAction == "delete" and (isCurrent and "Reset this character's save."
            or "Permanently delete the selected save.")
    if profileNote then
        local noteX = infoX + 24
        note(root, profileNote, noteX, bottomY + 2, width - noteX - 8)
    end

    note(root, "Delete every saved profile on this device.", 8, allY + 2, allX - actionGap - 8)
    buttonToggles.button(root,
        -- Require a second press before deleting all saved profiles.
        confirmingAll and "Confirm Delete All" or "Delete All Data", function()
            if confirmingAll then
                if profileAction ~= "deleteAll" then return end
                profileAction = nil
                -- Clear the records and discard pending gains so old observations cannot refill them.
                queue(function()
                    if state.clearAllData() then
                        decisions.discardPending()
                        selectedAccount = nil
                    end
                    armedSkill, needsBuild = nil, true
                end)
            else
                armedSkill, profileAction, profileError, needsBuild = nil, "deleteAll", nil, true
            end
        end, { x = allX, y = allY, width = allWidth, height = 22,
            colour = confirmingAll and confirmColour or nil })

    -- Restore the position after the new view has its full content height.
    view:SetScrollPosition(scrollY)
end

-- Reopen the same movable window so its position and size survive closing it.
function settingsPanel.open(actionQueue)
    if window and not windows.isAttached(window) then settingsPanel.destroy() end
    queue = actionQueue
    window = windows.open(window, {
        title = "Resource Tracker settings", style = "stone",
        x = -305, y = -200, width = 600, height = 510, resizable = false
    -- Dismiss open dropdown menus when the Settings window closes.
    }, function()
        if profilePicker then profilePicker:close() end
        if overlayPicker then overlayPicker:close() end
    end)
    if not window then return end
    armedSkill, profileAction, selectedAccount, profileError = nil, nil, nil, nil
    needsBuild = true
    settingsPanel.refresh()
end

-- Reflow the form after settings edits or a window resize.
function settingsPanel.refresh()
    if not window or not window.isOpen then return end
    if not windows.isAttached(window) then
        settingsPanel.destroy()
        return
    end
    if needsBuild or not view or shownGeneration ~= state.getGeneration()
        or root.width ~= window.viewport.width or root.height ~= window.viewport.height then build() end
end

-- Keep the Settings window and its scroll grip aligned during input.
function settingsPanel.updateInput()
    windows.update(window, view)
    if profilePicker then profilePicker:updateInput() end
    if overlayPicker then overlayPicker:updateInput() end
end

-- Destroy the form before its window when the plugin unloads.
function settingsPanel.destroy()
    destroyPickers()
    if tooltip then tooltip:destroy(); tooltip = nil end
    windows.destroy(window, view)
    window = nil
    root, view, queue, armedSkill, profileAction, selectedAccount,
        profileError, needsBuild = nil, nil, nil, nil, nil, nil, nil, nil
    shownGeneration = -1
end

return settingsPanel

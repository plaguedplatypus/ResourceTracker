-- Mounts the tracker on its native Plugin Hub page.
local catalog = require("src/catalog/resourceCatalog")
local state = require("src/tracking/trackerState")
local materialBalances = require("src/tracking/materialBalances")
local trackerRows = require("src/ui/panels/trackerRows")
local countText = require("src/ui/components/countText")
local session = require("src/ui/panels/sessionPanel")
local settingsPanel = require("src/ui/panels/settingsPanel")
local manageSettings = require("src/ui/hub/manageSettings")
local ribbonToggle = require("src/ui/hub/ribbonToggle")
local ports = require("src/ui/panels/portsPanel")
local itemEditor = require("src/ui/panels/itemEditor")
local resourceRow = require("src/ui/components/resourceRow")
local compactTooltip = require("src/ui/components/compactTooltip")
local controls = require("src/ui/components/controls")
local scrollView = require("src/ui/components/scrollView")

local panel = {}
local categories = catalog.getCategories()
local sorts = { "recent", "name", "count" }
local sortLabels = { recent = "Recent", name = "A-Z", count = "Count" }
local icons = resourceRow.skillIcons
local label = resourceRow.label
local selectedOutline = Vector4.new(0.82, 0.61, 0.25, 0.95)
local warningColour = Vector4.new(1, 0.76, 0.36, 1)
local rowOptions = { showPin = true }
local selectedRowOptions = { showPin = true, countInset = itemEditor.countButtonWidth }
local hubContent, hubPage
local hubInterfaceId, hubPageCategory, hubPageId
local root, list, selected
local requestedTabOffset, shownCategory = 0, nil
local pending = {}
local tooltip, captureLayer, captureAttached
local groupMenu, menuCover
local shownRevision, shownLayout, shownWidth, shownHeight = -1, "", 0, 0
local shownGeneration = -1
local shownOwned

-- The Hub clears its shared content when another plugin opens.
local function hasHubPage()
    return hubPage and ui.Interfaces:GetInterface(hubInterfaceId)
        and hubContent:GetChild(hubPageCategory, hubPageId) == hubPage
end

-- Check whether the mounted Resource Tracker page is visible.
local function hasVisibleHubPage()
    return hasHubPage() and hubPage.visibleGlobal
end

-- Verify that the current Hub page still owns both the tracker root and scroll view.
local function hasUi()
    return root and list and list.root and hasHubPage()
        and hubPage:GetChild(root.categoryID, root.dynamicID) == root
        and root:GetChild(list.root.categoryID, list.root.dynamicID) == list.root
end

-- Queue UI actions that update saved state or rebuild the current page.
function panel.queue(action)
    pending[#pending + 1] = action
end

-- Apply queued actions during Logic, where saved state can be changed.
function panel.flushActions()
    if #pending == 0 then return false end
    local actions = pending
    pending = {}
    for _, action in ipairs(actions) do action() end
    return true
end

-- The skill and Ports lists use the same hover treatment for clipped names.
local function attachNameTip(row, name, nameX, nameWidth)
    if utils.CalcTextWidth(id.Font.MUSEO_SANS_15PT_REGULAR, name) <= nameWidth then
        return
    end
    tooltip:bind(row, name, nameX, nameWidth)
end

local drawRows

-- Reuse the viewport so resource gains do not interrupt scrolling.
drawRows = function(settings, revealSelected)
    if not hasUi() then return end
    itemEditor.clear()
    tooltip:hide()
    shownOwned = nil
    local current, activeGroup, _, hasVisibleTabs = trackerRows.selection(settings)
    if not hasVisibleTabs then
        if selected then itemEditor.reset() end
        ports.clearSelection()
        list.content:DeleteAll()
        local warningHeight = 54
        list:SetContentHeight(warningHeight + 12)
        local warning = label(list.content, "All tabs are hidden.<br>Enable a tab in Settings.",
            6, 6, math.max(1, list.contentWidth - 12), warningHeight, warningColour)
        warning.maxLines = 0
        list:BindWheel()
        list:SetScrollPosition(0)
        return
    end
    local editContext = {
        list = list, tooltip = tooltip,
        queue = panel.queue,
        -- Rebuild rows after an edit and bring the expanded controls into view.
        redraw = function() drawRows(state.getSettings(), true) end
    }
    if current == "ports" then
        if selected then itemEditor.reset() end
        selected = nil
        ports.draw(list, activeGroup, settings, attachNameTip, editContext,
            revealSelected)
        list:BindWheel()
        return
    end
    ports.clearSelection()
    local scroll = list.scrollY
    list.content:DeleteAll()
    local entries = trackerRows.itemsFor(state.getItems(), settings, current, activeGroup)
    local showArtefactSection = current == "archaeology"
    local editorHeight = itemEditor.getHeight()
    local generation = state.getGeneration()
    local contentHeight = 4
    local artefactHeaderAdded = false
    for _, entry in ipairs(entries) do
        if showArtefactSection and entry.artefact and not entry.item.pinned
            and not artefactHeaderAdded then
            contentHeight = contentHeight + 18
            artefactHeaderAdded = true
        end
        contentHeight = contentHeight + resourceRow.getHeight(entry.item.goal, settings)
        if selected == entry.itemKey then
            contentHeight = contentHeight + editorHeight
                + (entry.item.skill == "invention" and itemEditor.ownedHeight or 0)
        end
    end
    list:SetContentHeight(contentHeight)
    local rowWidth, rowY = list.contentWidth - 4, 2
    if #entries == 0 then
        label(list.content, state.isReady() and "No resources to display."
            or "Waiting for account data...", 6, 6, rowWidth - 8, 20)
    end
    local selectedBottom
    artefactHeaderAdded = false
    for index, entry in ipairs(entries) do
        if showArtefactSection and entry.artefact
            and not entry.item.pinned and not artefactHeaderAdded then
            local header = ui.Rectangle.new(list.content)
            header:SetPos(2, rowY)
            header:SetSize(rowWidth, 17)
            header.fill = true
            header.colour = Vector4.new(0, 0, 0, 0.35)
            header.clickthrough = true
            local border = ui.Rectangle.new(list.content)
            border:SetPos(2, rowY + 16)
            border:SetSize(rowWidth, 1)
            border.fill = true
            border.colour = Vector4.new(0.72, 0.48, 0.18, 1)
            border.clickthrough = true
            local title = label(list.content, "ARTEFACTS", 6, rowY, rowWidth - 10, 16,
                Vector4.new(0.95, 0.78, 0.43, 1))
            title.font = id.Font.CINZEL_13PT_BOLD
            rowY = rowY + 18
            artefactHeaderAdded = true
        end
        local itemKey, item = entry.itemKey, entry.item
        local isExpanded = selected == itemKey
        local rowHeight = resourceRow.getHeight(item.goal, settings)
        -- Nonzero categories have a small ID range. Spread large saved
        -- lists across categories so row labels cannot exhaust the Hub's component IDs.
        local row = ui.Layer.new(list.content, 200 + (index - 1) % 32)
        row:SetPos(2, rowY)
        row:SetSize(rowWidth, rowHeight)
        if isExpanded then itemEditor.drawBackground(row, rowWidth, rowHeight) end
        local name, nameX, nameWidth = resourceRow.draw(row, item, settings,
            rowWidth, isExpanded and selectedRowOptions or rowOptions, entry.definition)
        attachNameTip(row, name, nameX, nameWidth)
        -- Select or collapse the resource's inline count and goal editor.
        local function toggle()
            -- Redraw the rows after the selection state changes.
            panel.queue(function()
                if selected == itemKey then
                    selected = nil
                else
                    selected = itemKey
                end
                itemEditor.reset()
                if list then drawRows(state.getSettings(), true) end
            end)
            return true
        end
        if isExpanded then
            -- Check that deferred editor actions still target the same row and character.
            local function isSelected()
                return selected == itemKey and generation == state.getGeneration()
                    and list == editContext.list and hasUi()
            end
            -- Route the edit icon and row body through one click handler.
            local icon = itemEditor.drawCountButton(row, rowWidth, editContext)
            local left, top = icon.x, icon.y
            local right, bottom = left + icon.width, top + icon.height
            -- Route clicks inside the edit icon to the count field and other clicks to selection.
            row:Subscribe(ui.Hook.ONCLICK, function(_, x, y)
                if x >= left and x < right and y >= top and y < bottom then
                    -- Toggle the count field only if the expanded row is still current.
                    panel.queue(function()
                        if isSelected() then itemEditor.toggleCount(editContext) end
                    end)
                    return false
                end
                return toggle()
            end)
            local ownedText
            if item.skill == "invention" then
                shownOwned = materialBalances.read(item.name)
                ownedText = "Owned: " .. (shownOwned and countText.grouped(shownOwned) or "-")
            end
            selectedBottom = itemEditor.drawExpanded(row, rowY, rowWidth, rowHeight, editContext, {
                outlineColour = selectedOutline, owned = ownedText, toggle = toggle,
                goal = item.goal, pinned = item.pinned, isSelected = isSelected,
                -- Apply a manual count correction to this row.
                setCount = function(amount) state.setCount(itemKey, amount) end,
                -- Update or clear the goal for this resource.
                setGoal = function(goal) state.setGoal(itemKey, goal) end,
                -- Toggle whether the resource appears above unpinned rows.
                pin = function() state.setPinned(itemKey, not item.pinned) end,
                -- Zero the count while retaining the resource row.
                reset = function() state.setCount(itemKey, 0) end,
                -- Remove the resource from the tracker.
                remove = function() state.remove(itemKey) end,
                -- Clear the expanded selection after a destructive action.
                close = function() selected = nil end
            })
            rowY = selectedBottom
        else
            row:Subscribe(ui.Hook.ONCLICK, toggle)
            rowY = rowY + rowHeight
        end
    end
    list:BindWheel()
    itemEditor.restoreScroll(list, scroll, revealSelected and selectedBottom)
end

-- The overlay belongs to the plugin layer and can outlive the Hub content.
local function releaseCapture()
    if list then list:destroy() end
    if tooltip then tooltip:destroy() end
    if captureAttached and captureAttached() then captureLayer:Destroy() end
    list, tooltip, captureLayer, captureAttached = nil, nil, nil, nil
end

-- Drop stale Hub references when the client has already removed the page.
local function forgetUi()
    releaseCapture()
    selected, shownOwned = nil, nil
    itemEditor.forget()
    groupMenu, menuCover, root = nil, nil, nil
end

-- Remove the picker before the Hub page is rebuilt or destroyed.
local function closeGroupMenu()
    if groupMenu then groupMenu:Destroy(); groupMenu = nil end
    if menuCover then menuCover:Destroy(); menuCover = nil end
end

-- Destroy the mounted tracker controls before rebuilding or releasing the page.
local function destroyUi()
    closeGroupMenu()
    itemEditor.clear()
    releaseCapture()
    if root then root:Destroy(); root = nil end
end

-- Create the menu after the resource view so it covers that view's scrollbar.
-- The existing button remains the visible picker; the list supplies scrolling.
local function openGroupMenu(groups, current, activeGroup, x, y, width)
    local panelRoot = root
    local panelWidth, panelHeight = root.width, root.height
    local menuWidth = math.min(panelWidth - 8, math.max(width, 180))
    -- Catch outside clicks without letting the covered tracker rows act on them.
    menuCover = ui.Layer.new(root)
    menuCover:SetSize(panelWidth, panelHeight)
    menuCover.clickthrough = false
    local outside = ui.Rectangle.new(menuCover)
    outside:SetSize(panelWidth, panelHeight)
    outside.clickthrough = false
    outside.fill = true
    outside.colour = Vector4.new(0, 0, 0, 0.001)
    -- Queue dismissal without passing the click to the underlying resource rows.
    outside:Subscribe(ui.Hook.ONCLICK, function()
        -- Close the menu only if the click came from the current tracker root.
        panel.queue(function()
            if root == panelRoot then closeGroupMenu() end
        end)
        return false
    end)
    groupMenu = ui.List.new(menuCover)
    groupMenu.stylesheetID = id.StyleSheet.DROPDOWN_DEFAULT
    groupMenu.clickthrough = false
    groupMenu.entryHeight = 22
    groupMenu.dropdownMaxVisibleEntries = 0
    -- Include the native style's padding so the last row fits at full height.
    local margin = groupMenu.contentMargin
    local fullHeight = #groups * groupMenu.entryHeight + margin.top + margin.bottom
    local menuHeight = math.min(fullHeight, math.max(46, panelHeight - y - 4))
    groupMenu.scrollbar.visible = menuHeight < fullHeight
    groupMenu:SetPos(math.min(x, panelWidth - menuWidth - 4), y)
    groupMenu:SetSize(menuWidth, menuHeight)
    -- Each click is a picker choice. A highlighted entry must still be clickable.
    groupMenu.maxSelected = #groups
    groupMenu.entryText.font = id.Font.MUSEO_SANS_11PT_REGULAR
    for index, group in ipairs(groups) do
        groupMenu:Add(trackerRows.groupLabel(group), index)
        if group == activeGroup then groupMenu:SetEntrySelected(index, true) end
    end
    -- Treat a click on the selected entry like a click on any other group.
    groupMenu:Subscribe(ui.Hook.ONSELECTIONCHANGED, function(_, index, reason)
        if reason ~= ui.SelectionChangeEvent.SELECTED and reason ~= ui.SelectionChangeEvent.DESELECTED then return end
        local group = groups[index]
        if not group then return end
        local menu = groupMenu
        -- Ignore choices from replaced menus and save the filter for its original skill.
        panel.queue(function()
            if root ~= panelRoot or groupMenu ~= menu or not hasUi() then return end
            closeGroupMenu()
            if state.getSettings().category ~= current then
                state.setSetting("category", current)
            end
            state.setGroup(current, group)
        end)
    end)
    menuCover:MoveToFront()
end

-- Add bank-tab artwork and keep the hover effect limited to unselected tabs.
local function addTabBackground(tab, selected)
    -- Offset the transparent top margin in the bank artwork while keeping the bottom aligned.
    local artworkTopInset = 2
    local background = ui.Sprite.new(tab)
    background:SetPos(0, -artworkTopInset)
    background:SetSize(0, artworkTopInset, 1, 1)
    background.spriteID = selected and id.Sprite.BANK_TABS_1 or id.Sprite.BANK_TABS_0
    background.clickthrough = true
    if not selected then
        -- Apply the hover alpha to an unselected tab.
        tab:Subscribe(ui.Hook.ONMOUSEOVER, function()
            background.alpha = 0.85
        end)
        -- Restore the tab alpha when the pointer leaves.
        tab:Subscribe(ui.Hook.ONMOUSELEAVE, function()
            background.alpha = 1
        end)
    end
end

-- Rebuild when the Hub page changes size or a setting affects the layout.
-- Ordinary count changes redraw only the rows in panel.refresh.
local function build()
    local width, height = hubPage.width, hubPage.height
    if width <= 4 or height <= 0 then return end
    destroyUi()
    root = ui.Layer.new(hubPage, 0)
    root:SetSize(width, height)
    -- A separate layer keeps hover tips and thumb dragging outside the clipped content.
    local hostId = id.Component.TOPLEVEL_V2__PLUGIN_BUILD_LAYER_TOP
    local host = ui.Interfaces:GetComponent(hostId)
    if not host then
        hostId = id.Component.TOPLEVEL_V2__GAME_AREA
        host = ui.Interfaces:GetComponent(hostId)
    end
    host = host or root
    local layer = ui.Layer.new(host, 0)
    layer:SetSize(0, 0, 1, 1)
    layer.clickthrough = true
    captureLayer = layer
    local categoryId, dynamicId = layer.categoryID, layer.dynamicID
    local contextRoot = root
    local localCapture = host == root
    -- Verify that the tooltip and drag layer still belong to its native host.
    captureAttached = function()
        if localCapture then
            return root == contextRoot and hasHubPage()
                and hubPage:GetChild(contextRoot.categoryID, contextRoot.dynamicID) == contextRoot
                and contextRoot:GetChild(categoryId, dynamicId) == layer
        end
        local currentHost = ui.Interfaces:GetComponent(hostId)
        return currentHost and currentHost:GetChild(categoryId, dynamicId) == layer
    end
    tooltip = compactTooltip.new(layer, captureAttached)
    local settings = state.getSettings()
    local hidden = settings.hiddenSkills or {}
    local current, activeGroup, singleSkill, hasVisibleTabs = trackerRows.selection(settings)
    local visible = {}
    if hasVisibleTabs then
        for _, entry in ipairs(categories) do
            if (entry.id == "all" and not singleSkill)
                or (entry.id ~= "all" and not hidden[entry.id]) then
                visible[#visible + 1] = entry
            end
        end
    else
        visible[1] = { id = "easterEgg" }
    end
    local tabWidth, tabHeight, arrowWidth = 34, 38, 14
    local sessionX, tabY = 1, 0
    -- The paging arrows and Session shortcut sit above the skill icon baseline.
    local shortcutBottom = tabHeight - 5
    local skillIconBottom = tabHeight - 2
    -- Continue the tabs' lower edge across unused space in a wide Hub page.
    local tabEdge = ui.Rectangle.new(root)
    tabEdge:SetPos(0, tabY + tabHeight)
    tabEdge:SetSize(width, 1)
    tabEdge.fill = true
    tabEdge.colour = Vector4.new(0.49, 0.39, 0.22, 1)
    tabEdge.clickthrough = true
    local tabLeft = sessionX + tabWidth + arrowWidth + 1
    local tabRight = width - arrowWidth - 1
    -- Keep one pixel clear of the right arrow while fitting as many tabs as possible.
    local slots = math.max(1, math.floor((tabRight - tabLeft - 1) / tabWidth))
    local maxOffset = math.max(0, #visible - slots)
    -- A wider panel can show earlier tabs without losing the player's scroll position.
    local tabOffset = math.min(requestedTabOffset, maxOffset)
    -- Bring a newly selected skill into view. Resizing keeps the current scroll position.
    if current ~= shownCategory then
        for index, entry in ipairs(visible) do
            if entry.id == current then
                tabOffset = math.min(math.max(tabOffset, index - slots), index - 1)
                requestedTabOffset = tabOffset
                break
            end
        end
    end
    shownCategory = current
    -- Show tab paging arrows only when the skill tabs exceed the available width.
    local function addArrow(name, x, step)
        local arrowHeight = 20
        local arrowY = shortcutBottom - arrowHeight
        local button = ui.Layer.new(root)
        button:SetPos(x, tabY)
        button:SetSize(arrowWidth, tabHeight)
        local image = Plugin.resources and
            (Plugin.resources[name] or Plugin.resources[name .. ".png"])
        if image and not image.loaded then image:Load() end
        if image and image.loaded then
            local arrow = ui.Sprite.new(button)
            arrow:SetPos(1, arrowY)
            arrow:SetSize(12, arrowHeight)
            arrow.sprite = image
            arrow.clickthrough = true
        else
            -- Use text while an optional arrow image has not loaded yet.
            local arrow = label(button, step < 0 and "<" or ">", 0, arrowY, arrowWidth, arrowHeight)
            arrow.alignHorizontal = ui.AlignMode.CENTRE
            arrow.alignVertical = ui.AlignMode.CENTRE
        end
        -- Page the skill strip within the current visible-tab bounds.
        button:Subscribe(ui.Hook.ONCLICK, function()
            if (step < 0 and tabOffset > 0) or (step > 0 and tabOffset < maxOffset) then
                -- Rebuild tab positions after a page step.
                panel.queue(function()
                    if root ~= contextRoot or not hasUi() then return end
                    requestedTabOffset = tabOffset + step
                    build()
                end)
            end
            return true
        end)
    end
    -- Only show an arrow when tabs are available beyond that edge.
    if tabOffset > 0 then addArrow("left", tabLeft - arrowWidth, -1) end
    if tabOffset < maxOffset then addArrow("right", tabRight, 1) end
    do
        local tab = ui.Layer.new(root)
        tab:SetPos(sessionX, tabY)
        tab:SetSize(tabWidth, tabHeight)
        -- Queue opening Session History from the shortcut.
        tab:Subscribe(ui.Hook.ONCLICK, function()
            -- Open the window only if the shortcut's Hub page is still current.
            panel.queue(function()
                -- The Hub can replace the page before this click reaches Logic.
                if root == contextRoot and hasUi() then session.open(panel.queue) end
            end)
            return true
        end)
        tooltip:bind(tab, "Session and Daily History")
        local icon = ui.Sprite.new(tab)
        icon:SetPos(5, shortcutBottom - 24)
        icon:SetSize(24, 24)
        icon.spriteID = id.Sprite.STONEMENUSIDEICONS_15
        icon.clickthrough = true
    end
    -- Keep the arrow gap on wide pages. Centre the tabs when paging.
    local tabStart = tabLeft
    if maxOffset > 0 then
        tabStart = tabLeft + math.floor((tabRight - tabLeft - slots * tabWidth) / 2)
    end
    for index = tabOffset + 1, math.min(#visible, tabOffset + slots) do
        local entry = visible[index]
        local skill = entry.id
        local isEasterEgg = skill == "easterEgg"
        local x = tabStart + (index - tabOffset - 1) * tabWidth
        -- Sprite components cannot own children; the layer holds the tab
        -- background, skill icon, and optional text.
        local tab = ui.Layer.new(root)
        tab:SetPos(x, tabY)
        tab:SetSize(tabWidth, tabHeight)
        addTabBackground(tab, current == skill)
        if isEasterEgg then
            tab.clickthrough = true
        else
            -- Queue the selected skill without changing any saved group filters.
            tab:Subscribe(ui.Hook.ONCLICK, function()
                -- Ignore clicks from a stale page before changing the active skill.
                panel.queue(function()
                    if root ~= contextRoot or not hasUi() then return end
                    state.setSetting("category", skill)
                end)
                return true
            end)
            tooltip:bind(tab, entry.label)
        end
        local sprite = isEasterEgg and id.Sprite.EASTER24_EGG_HUNT_RIBBON_ICON or icons[skill]
        if sprite then
            local icon = ui.Sprite.new(tab)
            icon:SetPos(4, skillIconBottom - 27)
            icon:SetSize(25, 27)
            icon.spriteID = sprite
            icon.clickthrough = true
        elseif skill == "seren" then
            local image = Plugin.resources and
                (Plugin.resources.seren or Plugin.resources["seren.png"])
            if image then
                local icon = ui.Sprite.new(tab)
                icon:SetPos(7, skillIconBottom - 24)
                icon:SetSize(19, 24)
                icon.sprite = image
                icon.clickthrough = true
            else
                local star = label(tab, "✦", 0, skillIconBottom - 24, tabWidth, 24)
                star.alignHorizontal = ui.AlignMode.CENTRE
                star.alignVertical = ui.AlignMode.CENTRE
            end
        elseif skill == "ports" then
            local icon = label(tab, "P", 0, skillIconBottom - 24, tabWidth, 24)
            icon.alignHorizontal = ui.AlignMode.CENTRE
            icon.alignVertical = ui.AlignMode.CENTRE
        end
    end
    local controlY = tabY + tabHeight + 3
    local sortWidth = 68
    local sort = settings.sort or "recent"
    if hasVisibleTabs and current ~= "ports" then
        -- Ports follows the game's fixed resource order, so it has no sort button.
        controls.button(root, sortLabels[sort], function()
            -- Advance to the next sort mode while this Hub page remains current.
            panel.queue(function()
                if root ~= contextRoot or not hasUi() then return end
                for index, name in ipairs(sorts) do
                    if name == sort then
                        state.setSetting("sort", sorts[index % #sorts + 1])
                        break
                    end
                end
            end)
        end, { x = 4, y = controlY, width = sortWidth, height = 22 })
    end
    local groups = catalog.getGroups(current)
    if hasVisibleTabs and #groups > 1 then
        local group = activeGroup
        local groupX = current == "ports" and 4 or sortWidth + 8
        local groupWidth = width - groupX - 4
        local panelRoot = root
        controls.button(root, trackerRows.groupLabel(group),
            -- Queue a toggle for the group menu below this button.
            function()
                -- Toggle the group menu if the expected tracker root is still attached.
                panel.queue(function()
                    if root ~= panelRoot or not hasUi() then return end
                    if groupMenu then
                        closeGroupMenu()
                    else
                        openGroupMenu(groups, current, group, groupX,
                            controlY + 22, groupWidth)
                    end
                end)
            end, { x = groupX, y = controlY, height = 22,
                width = groupWidth })
    end
    local listY = hasVisibleTabs and controlY + 25 or controlY
    list = scrollView.new(root, {
        x = 2, y = listY, width = width - 4, height = math.max(1, height - listY - 2),
        -- Disable the list's thumb grab while the group picker covers it.
        scrollStep = 24, isBlocked = function() return menuCover ~= nil end
    }, captureLayer, captureAttached)
    drawRows(settings)
    shownWidth, shownHeight = width, height
    shownLayout, shownRevision = trackerRows.layoutSignature(settings), state.getRevision()
    shownGeneration = state.getGeneration()
end

-- Restore shared Hub controls and release the current plugin page.
local function releaseHubPage()
    ribbonToggle.restore()
    manageSettings.detach()
    if not hubPage then return end

    local mounted = hasHubPage()
    if mounted and hasUi() then destroyUi() else forgetUi() end
    selected = nil
    ports.clearSelection()
    itemEditor.reset()

    if mounted then hubPage:Destroy() end
    hubContent, hubPage = nil, nil
    hubInterfaceId, hubPageCategory, hubPageId = nil, nil, nil
end

-- Reconcile the current Hub mount, Settings shortcut, and ribbon visibility.
local function updateHost()
    if hubPage and (not Player.IsAvailable() or not hasHubPage()) then releaseHubPage() end

    local visible = hasVisibleHubPage()
    if visible then
        manageSettings.sync(panel.queue, hasVisibleHubPage, settingsPanel.open)
    else
        manageSettings.detach()
    end
    if visible and state.getSettings().hidePluginHubRibbon == true then
        ribbonToggle.hide(hubContent)
    else
        ribbonToggle.restore()
    end
end

-- Replace the old page with a tracker layer on the supplied native Hub content.
function panel.onHubReady(event)
    releaseHubPage()
    hubContent = event.component
    hubInterfaceId = hubContent.interfaceID
    hubPage = ui.Layer.new(hubContent)
    hubPageCategory, hubPageId = hubPage.categoryID, hubPage.dynamicID
    hubPage:SetSize(0, 0, 1, 1)
    panel.refresh()
end

-- Rebuild for layout changes and redraw rows for ordinary count updates.
function panel.refresh()
    -- A tab can be cleared while this panel is closed; discard its old editor selection.
    if selected and not state.getItems()[selected] then
        selected = nil
        itemEditor.reset()
    end
    updateHost()
    if not hubPage then return end
    if not hasUi() then
        if root then forgetUi() end
        build()
        return
    end
    -- A new account or game state replaces the full data set and clears selection.
    if shownGeneration ~= state.getGeneration() then
        selected = nil
        itemEditor.reset()
        build()
        return
    end
    if not captureAttached() or hubPage.width ~= shownWidth or hubPage.height ~= shownHeight then
        build()
        return
    end
    local revision = state.getRevision()
    if revision == shownRevision then
        local item = selected and state.getItems()[selected]
        if item and item.skill == "invention"
            and materialBalances.read(item.name) ~= shownOwned then
            drawRows(state.getSettings())
        end
        return
    end
    local settings = state.getSettings()
    if trackerRows.layoutSignature(settings) ~= shownLayout then
        build()
    else
        drawRows(settings)
        shownRevision = revision
    end
end

-- Release detached pages or keep an attached page's grip and tooltip in sync.
function panel.updateInput()
    if hubPage and not hasHubPage() then
        releaseHubPage()
    elseif list and captureAttached() then
        list:updateGrip()
        if not hasVisibleHubPage() then tooltip:hide() end
    end
end

-- Release the Hub page and pending actions when the plugin unloads.
function panel.destroy()
    pending = {}
    releaseHubPage()
end

return panel

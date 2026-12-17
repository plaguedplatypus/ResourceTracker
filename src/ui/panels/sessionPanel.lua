-- Presents session and daily reports with timing, history navigation, and CSV export.
local countText = require("src/ui/countText")
local state = require("src/tracking/trackerState")
local stats = require("src/session/sessionStats")
local sessionCsv = require("src/session/sessionCsv")
local windows = require("src/ui/panels/panelWindow")
local scrollView = require("src/ui/components/scrollView")
local buttonToggles = require("src/ui/components/controls/buttonToggles")
local textFields = require("src/ui/components/controls/textFields")
local picker = require("src/ui/components/picker")
local compactTooltip = require("src/ui/components/compactTooltip")

local session = {}
-- Owns the current session and daily history reports in a resizable window.
-- Their live clock and rates can update independently of the item rows.
local window
local root, view, tooltip
local queue
local page = "session"
local historyDay
local historyPicker
local historyClearArmed = false
local exportText
local shownGeneration = -1
local shownRevision = -1
local shownPage
local shownHistoryDay, shownActiveSeconds
local rebuild = false
local shownWidth, shownHeight = 0, 0
local startedLabel, statusLabel, activeLabel, totalLabel
local rows = {}

local textColour = Vector4.new(0.22, 0.16, 0.10, 1)
local titleColour = Vector4.new(0.38, 0.22, 0.10, 1)

-- Give report headings and values consistent text styling.
local function label(owner, content, x, y, width, align, colour)
    local value = ui.Text.new(owner)
    value:SetPos(x, y)
    value:SetSize(width, 18)
    value.content = content
    value.font = id.Font.MUSEO_SANS_15PT_REGULAR
    value.colour = colour or textColour
    value.alignVertical = ui.AlignMode.CENTRE
    value.alignHorizontal = align or ui.AlignMode.TOPLEFT
    value.maxLines = 1
    value.clickthrough = true
    return value
end

-- Report active gathering time in hours, minutes, and seconds.
local function duration(seconds)
    seconds = math.max(0, math.floor(seconds))
    return string.format("%02d:%02d:%02d", seconds // 3600, (seconds // 60) % 60, seconds % 60)
end

-- Every item uses the report's shared active time, including time spent
-- gathering other resources. Show no rate before activity starts.
local function rate(count, activeSeconds)
    local itemsPerHour = stats.itemsPerHour(count, activeSeconds)
    return itemsPerHour and string.format("%.0f", itemsPerHour) or "-"
end

local formatCount = countText.plain

-- Add an export action tied to the current report page and character.
local function addExportButton(owner, text, x, y, width, enabled, getReport)
    local buttonRoot = root
    local buttonPage = page
    local generation = state.getGeneration()
    -- Defer CSV generation until the action queue runs.
    buttonToggles.button(owner, text, function()
        -- Ignore stale export requests and format the report as it exists at execution time.
        queue(function()
            if not window or not window.isOpen or root ~= buttonRoot or page ~= buttonPage
                or state.getGeneration() ~= generation then return end
            local period, report = getReport()
            if not report or #report.items == 0 then return end
            exportText = sessionCsv.format(period, report)
            historyClearArmed = false
            rebuild = true
        end)
    end, { x = x, y = y, width = width, height = 22,
        disabled = not enabled })
end

-- Show the current CSV in a copyable field and return the next content position.
local function drawExport(y)
    if not exportText then return y end
    local width = view.contentWidth
    local closeWidth, fieldHeight = 60, 70
    local hint = label(view.content, "Ctrl+A, Ctrl+C to copy", 5, y,
        width - closeWidth - 32)
    -- Close the export field while leaving the report page open.
    buttonToggles.button(view.content, "Close", function()
        exportText, rebuild = nil, true
    end, { x = width - closeWidth - 22, y = y,
        width = closeWidth, height = 20 })
    local fieldY = y + 23
    local field = textFields.input(view.content, {
        x = 5, y = fieldY, width = width - 27, height = fieldHeight,
        maxLength = #exportText, text = exportText
    })
    field.text.maxLines = 0
    field.text.alignVertical = ui.AlignMode.TOPLEFT
    -- Accept Windows line endings while checking that the field kept every row.
    if field.content:gsub("\r\n", "\n") ~= exportText then
        field:Destroy()
        hint.content = "Could not display full CSV."
        return fieldY
    end
    return fieldY + fieldHeight + 5
end

-- Add a help icon and bind its tooltip to the report.
local function addInfo(x, y, size, text)
    local icon = ui.Sprite.new(view.content)
    icon:SetPos(x, y)
    icon:SetSize(size, size)
    icon.spriteID = id.Sprite.RS3_ICON_INFO
    tooltip:bind(icon, text)
end

-- Split the available width between the resource name and the two numeric
-- columns. This avoids squeezing counts into a narrow right-hand strip.
local function drawTable(report, y)
    shownActiveSeconds = report.activeSeconds
    local width = view.contentWidth
    local itemWidth = math.floor((width - 10) / 2)
    local countWidth = math.floor((width - 10 - itemWidth) / 2)
    local rateWidth = width - 10 - itemWidth - countWidth
    local countX = 5 + itemWidth
    local rateX = countX + countWidth
    local rateTextWidth = utils.CalcTextWidth(id.Font.MUSEO_SANS_15PT_REGULAR, "Per/hr")
    label(view.content, "Item", 5, y, itemWidth, nil, titleColour)
    label(view.content, "Count", countX, y, countWidth, ui.AlignMode.CENTRE, titleColour)
    label(view.content, "Per/hr", rateX + 5, y, rateTextWidth, nil, titleColour)
    addInfo(rateX + 7 + rateTextWidth, y + 1, 14,
        "Items per active hour. <br>Active time includes all gathering sources.")
    y = y + 20
    for index, item in ipairs(report.items) do
        local background = ui.Rectangle.new(view.content)
        background:SetPos(2, y)
        background:SetSize(width - 4, 20)
        background.fill = true
        background.colour = index % 2 == 0 and Vector4.new(0.35, 0.22, 0.10, 0.06)
            or Vector4.new(0.35, 0.22, 0.10, 0.12)
        background.clickthrough = true
        label(view.content, item.name, 7, y + 1, itemWidth - 2)
        rows[index] = {
            name = item.name,
            amount = item.count,
            count = label(view.content, formatCount(item.count), countX, y + 1,
                countWidth, ui.AlignMode.CENTRE),
            rate = label(view.content, rate(item.count, report.activeSeconds), rateX, y + 1,
                rateWidth, ui.AlignMode.CENTRE)
        }
        y = y + 20
    end
    return y
end

-- Reports include the current active interval without persisting every tick.
local function buildSession(report)
    local y = 4
    label(view.content, "THIS SESSION", 5, y, view.contentWidth - 10, nil, titleColour)
    -- A new session can also be started manually without clearing daily history.
    local infoX = 10 + utils.CalcTextWidth(id.Font.MUSEO_SANS_15PT_REGULAR, "THIS SESSION")
    addInfo(infoX, y + 1, 16,
        "A session starts with the first tracked resource after login or after New session. "
        .. "<br><br>It ends at logout or when you start another session. <br>Daily history keeps all gains.")
    -- Leave room for the button's text and padding.
    local buttonWidth = math.ceil(utils.CalcTextWidth(buttonToggles.labelFont, "Export Session")) + 45
    -- Reserve room for the scrollbar and move the button below the heading at narrow widths.
    local buttonX = view.contentWidth - buttonWidth - 22
    local buttonY = y
    if buttonX < infoX + 21 then
        buttonY = y + 23
    end
    -- Queue the reset for Logic, where tracker state and PersistentDB are updated.
    buttonToggles.button(view.content, "New session", function()
        -- Reset the current session and discard any open export text.
        queue(function()
            state.newSession()
            exportText = nil
            rebuild = true
        end)
    end, { x = buttonX, y = buttonY, width = buttonWidth, height = 20 })
    addExportButton(view.content, "Export Session", buttonX, buttonY + 23, buttonWidth,
        -- Read the latest session and use its start label for the export period.
        #report.items > 0, function()
            local current = state.getSession()
            return current.started or "This session", current
        end)
    y = drawExport(buttonY + 48)
    startedLabel = label(view.content, "Started: " .. (report.started or "-"),
        5, y, view.contentWidth - 10)
    y = y + 19
    statusLabel = label(view.content, "Status: " .. report.status, 5, y, view.contentWidth - 10)
    y = y + 19
    activeLabel = label(view.content, "Active time: " .. duration(report.activeSeconds),
        5, y, view.contentWidth - 10)
    -- Only active time stops after an idle interval; the session remains open.
    local activeInfoX = 10 + utils.CalcTextWidth(id.Font.MUSEO_SANS_15PT_REGULAR, "Active time: 00:00:00")
    addInfo(activeInfoX, y + 1, 16,
        "Active time pauses after one minute without a tracked resource gain and resumes on the next gain.")
    y = y + 25
    totalLabel = label(view.content, "Total items: " .. formatCount(report.total), 5, y,
        view.contentWidth - 10, nil, titleColour)
    y = drawTable(report, y + 22)
    view:SetContentHeight(math.max(view.root.height, y + 4))
end

-- Build the date picker and the report for the same selected day.
local function buildHistory(surface, isAttached)
    local days = state.getSessionDays()
    local hasHistory = #days > 0
    -- Keep the selected date when new history changes the order of the entries.
    local selectedIndex = 1
    local entries = {}
    for index, day in ipairs(days) do
        entries[index] = { text = day, value = day }
        if day == historyDay then selectedIndex = index end
    end
    local day = days[selectedIndex]
    historyDay = day
    local pickerX, pickerY, pickerHeight = 20, 45, 22
    local pickerWidth = math.min(root.width - 184, 220)
    if hasHistory then
        historyPicker = picker.new(root, surface, queue, {
            x = pickerX, y = pickerY, width = pickerWidth, height = pickerHeight,
            entries = entries, selectedIndex = selectedIndex, maxVisibleEntries = 8, isAttached = isAttached,
            -- Rebuild the report for the clicked date and discard the old export.
            onSelect = function(selectedDay)
                historyDay = selectedDay
                exportText = nil
                rebuild = true
            end
        })
    else
        buttonToggles.button(root, "No saved days", nil, {
            x = pickerX, y = pickerY, width = pickerWidth, height = pickerHeight
        })
    end
    -- Require a second click before clearing all saved daily summaries.
    buttonToggles.button(root, historyClearArmed and "Confirm" or "Clear history", function()
        if not hasHistory then return end
        if historyClearArmed then
            -- Persistent edits run during Logic, after this click callback.
            queue(function()
                state.clearHistory()
                historyDay = nil
                historyClearArmed = false
                exportText = nil
                rebuild = true
            end)
        else
            historyClearArmed = true
            rebuild = true
        end
    end, { x = pickerWidth + 28, y = 45, width = 130, height = 22 })
    -- Export the day shown in the picker even if newer history has since arrived.
    addExportButton(root, "Export Day", pickerWidth + 28, 71, 130, hasHistory, function()
        if day then return day, state.getSessionDay(day) end
    end)
    if not hasHistory then
        historyClearArmed = false
        label(view.content, "No daily history yet.", 5, 55, view.contentWidth - 10)
        view:SetContentHeight(view.root.height)
        return
    end
    shownHistoryDay = day
    local report = state.getSessionDay(shownHistoryDay)
    local y = drawExport(55)
    label(view.content, "DAILY SUMMARY", 5, y, view.contentWidth - 10, nil, titleColour)
    y = y + 23
    label(view.content, "Total items: " .. formatCount(report.total), 5, y,
        view.contentWidth - 10)
    y = y + 19
    activeLabel = label(view.content, "Active time: " .. duration(report.activeSeconds),
        5, y, view.contentWidth - 10)
    y = drawTable(report, y + 24)
    view:SetContentHeight(math.max(view.root.height, y + 4))
end

-- Invalidate the previous picker before its parent layer is removed.
local function destroyHistoryPicker()
    if historyPicker then historyPicker:destroy(); historyPicker = nil end
end

-- Rebuild the report and keep its scroll position when the same page refreshes.
local function build(sessionReport)
    destroyHistoryPicker()
    local scroll = not exportText and view and page == shownPage and view.scrollY or 0
    startedLabel, statusLabel, activeLabel, totalLabel = nil, nil, nil, nil
    shownHistoryDay, shownActiveSeconds = nil, nil
    rows = {}
    if tooltip then tooltip:destroy() end
    local width, height
    root, width, height = windows.rebuildContent(window, root, view)
    local tabInset, tabGap, maxTabWidth = 22, 8, 180
    local tabWidth = math.max(1, math.min(maxTabWidth, (width - 2 * tabInset - tabGap) // 2))
    local tabsX = (width - 2 * tabWidth - tabGap) // 2
    local pages = {
        { id = "session", text = "This session" },
        { id = "history", text = "Daily history" }
    }
    for index, entry in ipairs(pages) do
        -- Switching pages rebuilds the report in the same movable window.
        buttonToggles.button(root, entry.text, function()
            page = entry.id
            historyClearArmed = false
            exportText = nil
            rebuild = true
        end, { x = tabsX + (index - 1) * (tabWidth + tabGap), y = 9, width = tabWidth, height = 24 })
    end
    local surface = window.surface
    -- Tie scrollbar and tooltip attachment checks to this window surface.
    local function isAttached()
        return windows.isAttached(window) and window.surface == surface
    end
    view = scrollView.new(root, {
        x = 18, y = 43, width = width - 36, height = math.max(1, height - 61),
        -- Block the report's scrollbar grip while the date menu covers it.
        isBlocked = function() return historyPicker and historyPicker:isOpen() end
    }, surface, isAttached)
    tooltip = compactTooltip.new(surface, isAttached)
    if page == "session" then
        buildSession(sessionReport or state.getSession())
        shownRevision = state.getSessionRevision()
    else
        buildHistory(surface, isAttached)
        shownRevision = state.getSessionHistoryRevision()
    end
    shownGeneration = state.getGeneration()
    shownPage = page
    shownWidth, shownHeight = width, height
    view:BindWheel()
    view:SetScrollPosition(scroll)
    rebuild = false
end

-- Reopen the same draggable window so its player-chosen position is retained.
function session.open(actionQueue)
    if window and not windows.isAttached(window) then session.destroy() end
    queue = actionQueue
    window = windows.open(window, {
        title = "Resource Tracker Session", style = "stone",
        parchment = true,
        x = -215, y = -185, width = 430, height = 370,
        resizable = true, minWidth = 330, minHeight = 240
    -- Hide transient help and clear the export field when the window closes.
    }, function()
        if historyPicker then historyPicker:close() end
        if tooltip then tooltip:hide() end
        if exportText then exportText, rebuild = nil, true end
    end)
    if not window then return end
    session.refresh()
end

-- Refresh rates when active time or a displayed count changes.
local function updateActiveTime(activeSeconds)
    if shownActiveSeconds == activeSeconds then return end
    shownActiveSeconds = activeSeconds
    activeLabel.content = "Active time: " .. duration(activeSeconds)
    for _, row in ipairs(rows) do
        row.rate.content = rate(row.amount, activeSeconds)
    end
end

-- Update live values without replacing the report on every resource gain.
function session.refresh()
    if not window or not window.isOpen then return end
    if not windows.isAttached(window) then
        session.destroy()
        return
    end
    local generationChanged = shownGeneration ~= state.getGeneration()
    if generationChanged then exportText = nil end
    if rebuild or not view or generationChanged
        or shownWidth ~= window.viewport.width or shownHeight ~= window.viewport.height then
        build()
        return
    end
    -- Keep the CSV field selected while gathering updates the underlying reports.
    if exportText then return end
    if page == "history" then
        if shownRevision ~= state.getSessionHistoryRevision() and not (historyPicker and historyPicker:isOpen()) then
            build()
        elseif shownHistoryDay then
            updateActiveTime(state.getSessionDayActiveSeconds(shownHistoryDay))
        end
        return
    end

    local revision = state.getSessionRevision()
    local timing
    if shownRevision == revision then
        timing = state.getSessionTiming()
    else
        -- Update counts in place unless the sorted resource names change.
        local report = state.getSession()
        if #report.items ~= #rows then build(report); return end
        for index, item in ipairs(report.items) do
            local row = rows[index]
            if row.name ~= item.name then build(report); return end
            row.amount = item.count
            row.count.content = formatCount(item.count)
        end
        totalLabel.content = "Total items: " .. formatCount(report.total)
        shownActiveSeconds = nil
        shownRevision = revision
        timing = report
    end
    startedLabel.content = "Started: " .. (timing.started or "-")
    statusLabel.content = "Status: " .. timing.status
    updateActiveTime(timing.activeSeconds)
end

-- Keep the window and scroll grip aligned while the player moves or resizes it.
function session.updateInput()
    windows.update(window, view)
    if historyPicker then historyPicker:updateInput() end
end

-- Release the report and window when the plugin unloads.
function session.destroy()
    destroyHistoryPicker()
    if tooltip then tooltip:destroy(); tooltip = nil end
    windows.destroy(window, view)
    window = nil
    root, view = nil, nil
    historyDay, exportText = nil, nil
end

return session

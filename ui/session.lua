local state = require("ui/trackerState")
local stats = require("Core/sessionStats")
local sessionCsv = require("Core/sessionCsv")
local scrollCapture = require("ui/scrollCapture")

local session = {}
-- Owns the current session and daily history reports in a resizable window.
-- Their live clock and rates can update independently of the item rows.
local window, root, view, parchment
local capture
local queue
local isOpen = false
local page = "session"
local historyIndex = 1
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

-- Display whole resource quantities in session and day reports.
local function formatCount(value)
    return string.format("%.0f", value)
end

local function addExportButton(owner, text, x, y, width, enabled, getReport)
    local buttonRoot = root
    local buttonPage = page
    local generation = state.getGeneration()
    prettyui.SimpleButton.new(owner, text, function()
        queue(function()
            if not isOpen or root ~= buttonRoot or page ~= buttonPage
                or state.getGeneration() ~= generation then return end
            local period, report = getReport()
            if not report or #report.items == 0 then return end
            exportText = sessionCsv.format(period, report)
            historyClearArmed = false
            rebuild = true
        end)
    end, { categoryID = "auto", x = x, y = y, width = width, height = 22,
        disabled = not enabled })
end

local function drawExport(y)
    if not exportText then return y end
    local width = view.contentWidth
    local closeWidth, fieldHeight = 60, 70
    local hint = label(view.content, "Ctrl+A, Ctrl+C to copy", 5, y,
        width - closeWidth - 32)
    prettyui.SimpleButton.new(view.content, "Close", function()
        exportText, rebuild = nil, true
    end, { categoryID = "auto", x = width - closeWidth - 22, y = y,
        width = closeWidth, height = 20 })
    local fieldY = y + 23
    local field = view:AddTextField({
        categoryID = "auto", absolute = true, x = 5, y = fieldY,
        width = width - 27, height = fieldHeight, maxLength = #exportText
    })
    field.root.text.maxLines = 0
    field.root.text.alignVertical = ui.AlignMode.TOPLEFT
    field:SetText(exportText)
    -- Accept Windows line endings while checking that the field kept every row.
    if field:GetText():gsub("\r\n", "\n") ~= exportText then
        field:Destroy()
        hint.content = "Could not display full CSV."
        return fieldY
    end
    return fieldY + fieldHeight + 5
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
    view:AddSprite(id.Sprite.RS3_ICON_INFO, {
        categoryID = "auto",
        x = rateX + 7 + rateTextWidth, y = y + 1, size = 14, absolute = true,
        tooltip = { text = "Items per active hour. <br>Active time includes all gathering sources.",
            maxWidth = 260 }
    })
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
    view:AddSprite(id.Sprite.RS3_ICON_INFO, {
        categoryID = "auto",
        x = infoX,
        y = y + 1, size = 16, absolute = true,
        tooltip = { text = "A session starts with the first tracked resource after login or after New session. <br><br>It ends at logout or when you start another session. <br>Daily history keeps all gains.",
            maxWidth = 260 }
    })
    -- Leave room for PrettyUI's button padding so the label stays readable.
    local buttonWidth = math.ceil(utils.CalcTextWidth(id.Font.MUSEO_SANS_15PT_REGULAR, "Export Session")) + 45
    -- SimpleView's scrollbar overlays its content. Move the button below the
    -- heading at narrow widths instead of letting the two controls collide.
    local buttonX = view.contentWidth - buttonWidth - 22
    local buttonY = y
    if buttonX < infoX + 21 then
        buttonY = y + 23
    end
    -- Queue the reset for Logic, where tracker state and PersistentDB are updated.
    prettyui.SimpleButton.new(view.content, "New session", function()
        queue(function()
            state.newSession()
            exportText = nil
            rebuild = true
        end)
    end, { categoryID = "auto", x = buttonX, y = buttonY, width = buttonWidth, height = 20 })
    addExportButton(view.content, "Export Session", buttonX, buttonY + 23, buttonWidth,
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
    view:AddSprite(id.Sprite.RS3_ICON_INFO, {
        categoryID = "auto",
        x = 5 + utils.CalcTextWidth(id.Font.MUSEO_SANS_15PT_REGULAR, "Active time: 00:00:00") + 5,
        y = y + 1, size = 16, absolute = true,
        tooltip = { text = "Active time pauses after one minute without a tracked resource gain and resumes on the next gain.",
            maxWidth = 260 }
    })
    y = y + 25
    totalLabel = label(view.content, "Total items: " .. formatCount(report.total), 5, y,
        view.contentWidth - 10, nil, titleColour)
    y = drawTable(report, y + 22)
    view:SetContentHeight(math.max(view.root.height, y + 4))
end

-- The picker keeps every saved day directly reachable, even after months of
-- gathering history. Its own scroll view avoids making the report taller.
local function buildHistory()
    local days = state.getSessionDays()
    local hasHistory = #days > 0
    if not hasHistory then days = { "No saved days" } end
    if historyIndex > #days then historyIndex = 1 end
    -- Keep the picker outside the report view so its popup is not clipped.
    -- PrettyUI's ComboBox also handles client builds that interpret selected
    -- entry IDs as sorted positions rather than their explicit values.
    local pickerWidth = root.width - 184
    if pickerWidth > 220 then pickerWidth = 220 end
    local choices = {}
    for index, day in ipairs(days) do
        choices[#choices + 1] = { text = day, id = index }
    end
    prettyui.ComboBox.new(root, {
        categoryID = "auto",
        x = 20, y = 45, width = pickerWidth, height = 22,
        entries = choices, selectedID = historyIndex,
        maxVisibleEntries = 8, disabled = not hasHistory,
        -- Switch the history report to the chosen saved day.
        onChange = function(_, entryId)
            historyIndex = entryId
            exportText = nil
            rebuild = true
        end
    })
    -- Require a second click before clearing all saved daily summaries.
    prettyui.SimpleButton.new(root, historyClearArmed and "Confirm" or "Clear history", function()
        if not hasHistory then return end
        if historyClearArmed then
            -- Persistent edits run during Logic, after this click callback.
            queue(function()
                state.clearHistory()
                historyIndex = 1
                historyClearArmed = false
                exportText = nil
                rebuild = true
            end)
        else
            historyClearArmed = true
            rebuild = true
        end
    end, { categoryID = "auto", x = pickerWidth + 28, y = 45, width = 130, height = 22 })
    addExportButton(root, "Export Day", pickerWidth + 28, 71, 130, hasHistory, function()
        local day = state.getSessionDays()[historyIndex]
        if day then return day, state.getSessionDay(day) end
    end)
    if not hasHistory then
        historyClearArmed = false
        label(view.content, "No daily history yet.", 5, 55, view.contentWidth - 10)
        view:SetContentHeight(view.root.height)
        return
    end
    shownHistoryDay = days[historyIndex]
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

-- SimpleView owns scrolling children, so destroy it before replacing its
-- parent layer during a page change, resize, or data refresh. Keep the
-- same page's scroll position when new tracking data refreshes its report.
local function build(sessionReport)
    local scroll = not exportText and view and page == shownPage and view.scrollY or 0
    startedLabel, statusLabel, activeLabel, totalLabel = nil, nil, nil, nil
    shownHistoryDay, shownActiveSeconds = nil, nil
    rows = {}
    scrollCapture.destroy(capture, view)
    if root then root:Destroy() end
    parchment = nil
    local width, height = window.viewport.width, window.viewport.height
    root = ui.Layer.new(window.content)
    root:SetSize(width, height)
    capture = scrollCapture.attach(root)
    -- The in-game parchment sprite stays behind the report as the PrettyUI
    -- viewport changes size; the view keeps its own scrolling and clipping.
    parchment = ui.Sprite.new(root)
    parchment:SetPos(2, 27)
    parchment:SetSize(width - 4, height - 29)
    parchment.spriteID = id.Sprite.RS3_PARCHMENT_SCROLL_BACKGROUND
    parchment.clickthrough = true
    local tabWidth = math.floor((width - 6) / 2)
    local pages = {
        { id = "session", text = "This session" },
        { id = "history", text = "Daily history" }
    }
    for index, entry in ipairs(pages) do
        -- Switching pages rebuilds the report in the same movable window.
        prettyui.SimpleButton.new(root, entry.text, function()
            page = entry.id
            historyClearArmed = false
            exportText = nil
            rebuild = true
        end, { categoryID = "auto", x = 2 + (index - 1) * (tabWidth + 2), y = 2, width = tabWidth, height = 22 })
    end
    view = prettyui.SimpleView.new(root, {
        categoryID = "auto",
        x = 18, y = 43, width = width - 36, height = math.max(1, height - 61)
    })
    if page == "session" then
        buildSession(sessionReport or state.getSession())
        shownRevision = state.getSessionRevision()
    else
        buildHistory()
        shownRevision = state.getSessionHistoryRevision()
    end
    shownGeneration = state.getGeneration()
    shownPage = page
    shownWidth, shownHeight = width, height
    view:SetScrollPosition(scroll)
    rebuild = false
end

-- Follow PrettyUI's live viewport while dragging a window edge. The report
-- keeps its slower redraw schedule; only the background changes each tick.
function session.resize()
    if not isOpen or not window or not root or not parchment then return end
    if not ui.Interfaces:GetInterface(window.interfaceID) then return end
    local width, height = window.viewport.width, window.viewport.height
    if root.width == width and root.height == height then return end
    root:SetSize(width, height)
    parchment:SetSize(width - 4, height - 29)
end

-- Reopen the same draggable window so its player-chosen position is retained.
function session.open(actionQueue)
    queue = actionQueue
    if not window then
        -- The plugin layer has its own ID namespace, avoiding game-area collisions.
        local parent = ui.Interfaces:GetComponent(id.Component.TOPLEVEL_V2__PLUGIN_BUILD_LAYER_TOP)
        if not parent then return end
        window = prettyui.Window.new(parent, {
            categoryID = "auto",
            title = "Resource Tracker session",
            x = -215, y = -185, xAnchor = 0.5, yAnchor = 0.5,
            width = 430, height = 370,
            resizable = true, minWidth = 330, minHeight = 240,
            -- Let players move the Session window in the fixed Classic layout.
            respectInterfaceLock = false,
            scrollable = false,
            -- Closing hides the report while keeping the window for later use.
            onClose = function()
                isOpen = false
                scrollCapture.setVisible(capture, false)
                if exportText then exportText, rebuild = nil, true end
            end
        })
        rebuild = true
    end
    isOpen = true
    window:Show()
    scrollCapture.setVisible(capture, true)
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
    if not isOpen or not window then return end
    if not ui.Interfaces:GetInterface(window.interfaceID) then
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
        if shownRevision ~= state.getSessionHistoryRevision() then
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

function session.raiseScrollCapture()
    if isOpen then scrollCapture.raise(capture, view) end
end

-- Release the report and window when the plugin unloads.
function session.destroy()
    scrollCapture.destroy(capture, view)
    capture = nil
    if root and window and ui.Interfaces:GetInterface(window.interfaceID) then root:Destroy() end
    if window then window:Destroy() end
    window, root, view, parchment = nil, nil, nil, nil
    exportText = nil
    isOpen = false
end

return session

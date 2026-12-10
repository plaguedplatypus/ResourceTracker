-- Owns the active character record and coordinates saves, revisions, and login transitions.
local catalog = require("src/catalog/resourceCatalog")
local sessionStats = require("src/session/sessionStats")
local sessionClock = require("src/session/sessionClock")
local persistence = require("src/storage/persistence")

local trackerState = {}
-- This module is the single owner of saved tracker state. UI and event modules
-- call its functions instead of changing counts or settings directly.
local data = { items = {}, ports = {}, order = 0, settings = {}, session = { days = {} } }
local accountId
local characterName
local ready = false
local trackedId
local linkedName
local waitingSettings = {}
-- A revision redraws changed data; a generation means login or logout has
-- replaced the whole record, so panels must also clear their selection.
local revision = 0
local generation = 0
-- Session reports use separate revisions so tracker edits can skip report rebuilds.
local sessionRevision = 0
local sessionHistoryRevision = 0
local portsObserved = {}

-- A revision tells tracker views to redraw after persisted state changes.
local function save()
    persistence.save(data, accountId)
    revision = revision + 1
end

-- Link both identifiers to one record. Gaining tracking permission while a
-- name-only session is open keeps that same record and its active session.
function trackerState.open(id, displayName)
    local name = displayName:lower()
    local idText = id and tostring(id)
    if ready and trackedId == idText and linkedName == name then return end
    local account, linked = persistence.resolve(idText, name)
    if not account then return end
    characterName = displayName
    if ready and accountId == account then
        trackedId, linkedName = idText, linked and name or nil
        return
    end
    if ready then
        sessionStats.close(data.session)
        persistence.save(data, accountId)
    end
    local loaded = persistence.load(account)
    for name, value in pairs(waitingSettings) do
        if name == "groupsBySkill" then
            -- A choice made during login only replaces the filter for that skill.
            for skill, group in pairs(value) do loaded.settings.groupsBySkill[skill] = group end
        else
            loaded.settings[name] = value
        end
    end
    data, accountId, trackedId, linkedName, ready = loaded, account, idText,
        linked and name or nil, true
    portsObserved = {}
    -- A gain recorded before the first chat timestamp uses the temporary
    -- Today key. If the timestamp arrived before this record opened, move the
    -- temporary data into the dated entry now.
    local day = sessionClock.currentDay()
    local movedToday = day ~= "Today" and sessionStats.moveDay(data.session, "Today", day)
    -- A saved open session belongs to the previous login. The first tracked
    -- gain after this login establishes the new session's start time.
    sessionStats.close(data.session)
    generation = generation + 1
    local changed = next(waitingSettings) ~= nil or movedToday
    waitingSettings = {}
    if changed then
        save()
    else
        revision = revision + 1
    end
end

-- Drop the active record and session clock and invalidate cached views.
local function resetData()
    data = { items = {}, ports = {}, order = 0, settings = {}, session = { days = {} } }
    portsObserved = {}
    sessionClock.reset()
    generation = generation + 1
    revision = revision + 1
end

-- End the login session and clear account data when leaving the game.
function trackerState.unload()
    if ready then
        -- Persist completed daily totals without carrying this login's session
        -- into the next game-state transition.
        sessionStats.close(data.session)
        persistence.save(data, accountId)
    end
    accountId, ready, trackedId, linkedName, waitingSettings = nil, false, nil, nil, {}
    characterName = nil
    resetData()
end

-- Counting waits for the character record before writing gathered resources.
function trackerState.isReady()
    return ready
end

-- Return the resolved save key for the active character, or nil before load.
function trackerState.getAccount()
    return accountId
end

-- Return the active character's display name, preserving its capitalization.
function trackerState.getCharacterName()
    return characterName
end

-- Restore a copy for this character; the source profile keeps its own record.
function trackerState.restoreProfile(account, target)
    if not ready or accountId ~= target or account == accountId
        or not persistence.exists(account) then return false end
    local loaded = persistence.load(account)
    sessionStats.close(loaded.session)
    if not persistence.save(loaded, accountId) then return false end
    data = loaded
    portsObserved = {}
    generation = generation + 1
    revision = revision + 1
    return true
end

-- Keep the active character linked so subsequent gains start a fresh save under the same account.
function trackerState.deleteProfile(account, target)
    if not ready or accountId ~= target or account == nil then return false end
    local deletingCurrent = account == accountId
    if not persistence.deleteProfile(account, { keepLinks = deletingCurrent }) then return false end
    if deletingCurrent then resetData() end
    return true
end

-- Clear every character's records and links before the current session can
-- save its old in-memory state back into the database.
function trackerState.clearAllData()
    if not persistence.clearAll() then return false end
    accountId, ready, trackedId, linkedName, waitingSettings = nil, false, nil, nil, {}
    characterName = nil
    resetData()
    return true
end

-- Chat rewards and backpack observations share one row when they identify
-- the same resource and source.
local function ensure(definition, source)
    local itemKey = catalog.makeKey(definition.skill, definition.name, source)
    local item = data.items[itemKey]
    if not item then
        item = {
            name = definition.name,
            skill = definition.skill,
            source = source,
            count = 0,
            order = 0
        }
        data.items[itemKey] = item
    end
    return item
end

-- Ship rewards have fixed Ports rows, including before the first inventory gain.
function trackerState.ensureShipReward(name)
    if not ready then return end
    local definition = catalog.find(name, "ports")
    local itemKey = catalog.makeKey("ports", definition.name)
    if not data.items[itemKey] then
        ensure(definition)
        save()
    end
    return data.items[itemKey]
end

-- Automatic gains advance both persistent counts and session history.
function trackerState.recordAuto(updates)
    if not ready then return end
    local changed = false
    for _, update in ipairs(updates) do
        if update.amount > 0 then
            local item = ensure(update, update.source)
            item.count = item.count + update.amount
            if update.itemId then
                item.itemId = update.itemId
            end
            data.order = data.order + 1
            item.order = data.order
            changed = true
        end
    end
    if changed then
        -- Manual corrections only update an item count. Session totals represent
        -- automatic gathering events, so they are recorded only on this path.
        sessionStats.record(data.session, updates, sessionClock.elapsed(), sessionClock.currentDay())
        sessionRevision = sessionRevision + 1
        sessionHistoryRevision = sessionHistoryRevision + 1
        save()
    end
end

-- Manual count corrections affect the resource row, but not gathered totals.
function trackerState.setCount(itemKey, value)
    local item = data.items[itemKey]
    if item and item.count ~= value then
        item.count = value
        data.order = data.order + 1
        item.order = data.order
        save()
    end
end

-- A cleared goal is stored as nil so the row returns to count-only display.
function trackerState.setGoal(itemKey, goal)
    local item = data.items[itemKey]
    if item and item.goal ~= goal then
        item.goal = goal
        save()
    end
end

-- A pin changes display order without changing the resource's recent order.
function trackerState.setPinned(itemKey, pinned)
    local item = data.items[itemKey]
    if item and item.pinned ~= pinned then
        item.pinned = pinned or nil
        save()
    end
end

-- Remove a tracked row without changing the recorded session or daily gains.
function trackerState.remove(itemKey)
    if not data.items[itemKey] then return end
    data.items[itemKey] = nil
    save()
end

-- Clear one skill's tracker rows. Ports keeps game-owned stock and resets its
-- resource and ship-reward gains while leaving other saved item fields intact.
-- Session and daily history stay intact in either case.
function trackerState.clearSkill(skill)
    if not ready then return end
    if skill == "ports" then
        local changed = false
        for _, item in pairs(data.ports) do
            if item.gained ~= 0 then
                item.gained = 0
                changed = true
            end
        end
        for _, item in pairs(data.items) do
            if item.skill == "ports" and item.count ~= 0 then
                item.count = 0
                changed = true
            end
        end
        if changed then save() end
        return
    end
    local changed = false
    for itemKey, item in pairs(data.items) do
        if item.skill == skill then
            data.items[itemKey] = nil
            changed = true
        end
    end
    if changed then save() end
end

-- Expose the live resource rows for reading. Make edits through tracker state.
function trackerState.getItems()
    return data.items
end

-- Ports displays its current stock separately from gathered item counts.
-- Each resource starts counting gains after its first valid read this visit.
-- This prevents a late value from counting against a balance saved earlier.
-- Spending and the daily Chimes drop to
-- 200,000 never subtract from gains. Hard-capped stock can hide rewards that
-- produce no visible increase (999,999 resources; 250 trade goods).
function trackerState.observePorts(amounts)
    if not ready then return false end
    local changed = false
    for name, amount in pairs(amounts) do
        local item = data.ports[name]
        if not item then
            item = { owned = amount, gained = 0 }
            data.ports[name] = item
            changed = true
        elseif item.owned ~= amount then
            if portsObserved[name] and item.owned and amount > item.owned then
                item.gained = item.gained + amount - item.owned
            end
            item.owned = amount
            changed = true
        end
        portsObserved[name] = true
    end
    if changed then save() end
    return changed
end

-- Keep the last owned balances for display, and start fresh baselines next visit.
function trackerState.endPortsVisit()
    portsObserved = {}
end

-- Expose the live Ports rows for reading. Make edits through tracker state.
function trackerState.getPorts()
    return data.ports
end

-- A stock goal tracks observed gains, not the game's owned stock. It may be
-- chosen before the first valid stock reading arrives from the client.
function trackerState.setPortGoal(name, goal)
    if not ready then return end
    local item = data.ports[name]
    if not item then
        if not goal then return end
        data.ports[name] = { gained = 0, goal = goal }
        save()
    elseif item.goal ~= goal then
        item.goal = goal
        save()
    end
end

-- Reset gains while preserving the game's last observed stock and the player's goal.
function trackerState.resetPort(name)
    local item = data.ports[name]
    if item and item.gained ~= 0 then
        item.gained = 0
        save()
    end
end

-- Expose the saved preferences for reading. Use setting setters to change them.
function trackerState.getSettings()
    return data.settings
end

-- Add a live active interval and a UTC start time to the current report.
function trackerState.getSession()
    return sessionClock.withSessionStart(sessionStats.current(data.session, sessionClock.elapsed()))
end

-- Refresh the clock and rates without reading or sorting the session's items.
function trackerState.getSessionTiming()
    return sessionClock.withSessionStart(sessionStats.timing(data.session, sessionClock.elapsed()))
end

-- A manual boundary clears only this session. The next tracked gain starts
-- another report, while daily history and the main tracker keep their totals.
function trackerState.newSession()
    if not ready then return end
    if sessionStats.reset(data.session, sessionClock.elapsed()) then
        sessionRevision = sessionRevision + 1
        -- Reset settles the open interval into the day before clearing it.
        sessionHistoryRevision = sessionHistoryRevision + 1
        save()
    end
end

-- Supply newest-first day labels for the history picker.
function trackerState.getSessionDays()
    return sessionStats.days(data.session)
end

-- Keep a saved temporary Today record addressable. It is normally moved to
-- its UTC date when chat provides a timestamp, but the picker must still
-- display it if a prior client session left one behind.
function trackerState.getSessionDay(key)
    return sessionStats.day(data.session, key, sessionClock.elapsed(), sessionClock.currentDay())
end

-- Read daily active time without sorting or rebuilding the report rows.
function trackerState.getSessionDayActiveSeconds(key)
    return sessionStats.dayActiveSeconds(data.session, key, sessionClock.elapsed(), sessionClock.currentDay())
end

-- Clearing day summaries leaves the current login session running.
function trackerState.clearHistory()
    if not ready then return end
    sessionStats.clearDays(data.session)
    sessionHistoryRevision = sessionHistoryRevision + 1
    save()
end

-- Logic ticks provide elapsed time when Lua's standard clock is unavailable.
function trackerState.tick()
    if ready then sessionClock.tick() end
end

-- Anchor elapsed ticks to the chat timestamp and date any temporary Today data.
function trackerState.observeTime(timestamp)
    if type(timestamp) ~= "number" or timestamp <= 0 then return end
    local firstTimestamp = sessionClock.observeTimestamp(timestamp)
    -- Only the undated bucket can be reassigned. A dated bucket is history,
    -- even when a new chat timestamp crosses midnight.
    if ready and firstTimestamp and sessionStats.moveDay(data.session, "Today", sessionClock.currentDay()) then
        sessionHistoryRevision = sessionHistoryRevision + 1
        save()
    end
end

-- Keep edits made before a character record opens, then persist them on open.
function trackerState.setSetting(name, value)
    if data.settings[name] == value then return end
    data.settings[name] = value
    if not ready then
        waitingSettings[name] = value
        revision = revision + 1
        return
    end
    save()
end

-- Save the picker choice independently for each skill and character.
function trackerState.setGroup(skill, group)
    local groups = data.settings.groupsBySkill
    if groups and groups[skill] == group then return end
    local nextGroups = {}
    for name, value in pairs(groups or {}) do nextGroups[name] = value end
    nextGroups[skill] = group
    trackerState.setSetting("groupsBySkill", nextGroups)
end

-- The UI compares revisions to redraw changed data without rebuilding every tick.
function trackerState.getRevision()
    return revision
end

-- Return the revision of the current session report.
function trackerState.getSessionRevision()
    return sessionRevision
end

-- Return the revision of saved daily history, independent of the current report.
function trackerState.getSessionHistoryRevision()
    return sessionHistoryRevision
end

-- A generation change tells panels to discard selections from another login.
function trackerState.getGeneration()
    return generation
end

return trackerState

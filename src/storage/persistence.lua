-- Resolves character profiles and validates their saved data at the database boundary.
local catalog = require("src/catalog/resourceCatalog")

local persistence = {}
persistence.overlayRows = { min = 1, max = 10, default = 7 }
persistence.overlayBackdropOpacity = { min = 0, max = 100, default = 25 }
-- Keep one local record per character, reachable by ID or linked name.
local storageName = "resourceTrackerV1"
local idPrefix = storageName .. ":lookup:id:"
local namePrefix = storageName .. ":lookup:name:"

-- Namespace saved data per account so characters do not share tracker totals.
local function storageKey(accountId)
    return storageName .. ":" .. tostring(accountId)
end

-- An ID is the preferred lookup. If this character started with no tracking
-- permission, link that name-only record to the ID without moving its data.
function persistence.resolve(id, name)
    if id then
        local idAlias = idPrefix .. id
        local linked = PersistentDB:GetStructuredData(idAlias)
        if type(linked) ~= "table" or type(linked.account) ~= "string" then linked = nil end
        local account = linked and linked.account
        if not account then
            account = "id:" .. id
            if name and PersistentDB:CheckExists(storageKey("name:" .. name)) then
                account = "name:" .. name
            end
        end
        local nameAlias = namePrefix .. name
        local nameLinked = PersistentDB:SetString(nameAlias, account)
        local idLinked = PersistentDB:SetStructuredData(idAlias,
            { account = account, name = name })
        -- A renamed character must not leave its old name pointing at this save.
        if nameLinked and idLinked and linked and type(linked.name) == "string"
            and linked.name ~= name then
            local oldAlias = namePrefix .. linked.name
            if PersistentDB:GetString(oldAlias) == account then
                PersistentDB:Delete(oldAlias)
            end
        end
        return account, nameLinked and idLinked
    end
    if name then
        return PersistentDB:GetString(namePrefix .. name) or "name:" .. name, true
    end
end

-- List saved records, not lookup links, so the settings picker shows each
-- character profile once even when it has both a name and tracking ID.
function persistence.profiles()
    local profiles, names = {}, {}
    local recordPrefix = storageName .. ":"
    -- Collect character names and saved records in a single pass through the database.
    PersistentDB:IterateEntries(function(key, value)
        if key:sub(1, #idPrefix) == idPrefix and type(value) == "table"
            and type(value.account) == "string" and type(value.name) == "string" then
            names[value.account] = value.name
            names[key:sub(#idPrefix + 1)] = value.name
        elseif key:sub(1, #recordPrefix) == recordPrefix and type(value) == "table"
            and type(value.items) == "table" then
            local account = key:sub(#recordPrefix + 1)
            -- Older saves used the bare numeric tracking ID as their key.
            if account:sub(1, 3) == "id:" or account:sub(1, 5) == "name:"
                or account:match("^%-?%d+$") then
                local count = 0
                for _, item in pairs(value.items) do
                    if type(item) == "table" and type(item.count) == "number" then
                        count = count + item.count
                    end
                end
                profiles[#profiles + 1] = { account = account, count = count }
            end
        end
        return false
    end)
    for _, profile in ipairs(profiles) do
        profile.name = names[profile.account]
            or profile.account:match("^name:(.+)$") or "Unknown character"
    end
    -- Sort profiles by display name, with the account key as a stable tie-breaker.
    table.sort(profiles, function(a, b)
        if a.name ~= b.name then return a.name < b.name end
        return a.account < b.account
    end)
    return profiles
end

-- Check for a saved record under the resolved account key.
function persistence.exists(accountId)
    return PersistentDB:CheckExists(storageKey(accountId))
end

-- Recognize both string name aliases and structured ID aliases for this account.
local function linksToProfile(key, value, account)
    if key:sub(1, #namePrefix) == namePrefix then return value == account end
    return key:sub(1, #idPrefix) == idPrefix and type(value) == "table" and value.account == account
end

-- Delete the record before unlinking it so a failed delete leaves the save reachable.
-- keepLinks lets an active character start a fresh save under the same account.
function persistence.deleteProfile(account, options)
    local key = storageKey(account)
    if PersistentDB:CheckExists(key) then
        local saved = PersistentDB:GetStructuredData(key)
        if type(saved) ~= "table" or type(saved.items) ~= "table"
            or not PersistentDB:Delete(key) then return false end
    end
    if options and options.keepLinks then return true end

    local aliases = {}
    -- Collect matching links before deleting anything from the iterator.
    PersistentDB:IterateEntries(function(alias, value)
        if linksToProfile(alias, value, account) then aliases[#aliases + 1] = alias end
        return false
    end)
    for _, alias in ipairs(aliases) do
        if linksToProfile(alias, PersistentDB:Get(alias), account) then
            PersistentDB:Delete(alias)
        end
    end
    return true
end

-- Delete all records and aliases in the plugin's local database.
function persistence.clearAll()
    return PersistentDB:Clear()
end

-- Persistent data is an external boundary, so reject malformed counts,
-- goals, item IDs, and ordering values before using them in the UI.
local function nonNegativeInteger(value)
    return type(value) == "number" and value >= 0 and value % 1 == 0
end

-- Load each day's totals independently. A saved open session belongs to an earlier login.
local function loadSessionDays(savedSession, days)
    if type(savedSession) ~= "table" or type(savedSession.days) ~= "table" then return end
    for dayKey, savedDay in pairs(savedSession.days) do
        if type(dayKey) == "string" and (dayKey == "Today" or dayKey:match("^%d%d%d%d%-%d%d%-%d%d$"))
            and type(savedDay) == "table" then
            local seconds = savedDay.activeSeconds
            -- Reports format whole seconds as an integer, but the clock records fractions.
            local hasValidTime = type(seconds) == "number" and seconds >= 0
                and math.tointeger(math.floor(seconds)) ~= nil
            local hasItemTable = type(savedDay.items) == "table"
            if hasValidTime or hasItemTable then
                local items = {}
                if hasItemTable then
                    for itemKey, item in pairs(savedDay.items) do
                        if type(itemKey) == "string" and type(item) == "table"
                            and type(item.name) == "string" and type(item.skill) == "string"
                            and nonNegativeInteger(item.count) then
                            items[itemKey] = { name = item.name, skill = item.skill, count = item.count }
                        end
                    end
                end
                days[dayKey] = { activeSeconds = hasValidTime and seconds or 0, items = items }
            end
        end
    end
end

-- Older profiles stored one group for the active skill. Keep it when loading them.
local function loadSkillGroups(settings, category, groupsBySkill)
    local savedGroups = settings.groupsBySkill
    for _, tab in ipairs(catalog.getCategories()) do
        local group
        if type(savedGroups) == "table" then
            group = savedGroups[tab.id]
        elseif tab.id == category then
            group = settings.group
        end
        if type(group) == "string" then
            for _, candidate in ipairs(catalog.getGroups(tab.id)) do
                if group == candidate then
                    groupsBySkill[tab.id] = group
                    break
                end
            end
        end
    end
end

-- Start from a complete empty shape. Saved fields are copied in only after
-- validation so an invalid record cannot prevent the tracker from loading.
function persistence.load(accountId)
    local saved = PersistentDB:GetStructuredData(storageKey(accountId))
    local data = { items = {}, ports = {}, order = 0, settings = { groupsBySkill = {} }, session = { days = {} } }
    if type(saved) ~= "table" then
        return data
    end

    if nonNegativeInteger(saved.order) then
        data.order = saved.order
    end
    if type(saved.settings) == "table" then
        local settings = saved.settings
        data.settings.category = type(settings.category) == "string" and settings.category or "all"
        loadSkillGroups(settings, data.settings.category, data.settings.groupsBySkill)
        data.settings.sort = (settings.sort == "name" or settings.sort == "count")
            and settings.sort or "recent"
        data.settings.showIcons = settings.showIcons ~= false
        data.settings.showGoals = settings.showGoals ~= false
        data.settings.showGoalBars = settings.showGoalBars == true
        data.settings.hideGoalText = settings.hideGoalText == true
        data.settings.showGainPlus = settings.showGainPlus ~= false
        data.settings.showArtefacts = settings.showArtefacts ~= false
        data.settings.hidePluginHubRibbon = settings.hidePluginHubRibbon == true
        data.settings.showOverlay = settings.showOverlay == true
        data.settings.overlayMode = settings.overlayMode == "pinned" and "pinned" or "recent"
        data.settings.showOverlayBackdrop = settings.showOverlayBackdrop == true
        local opacity, opacityLimits = settings.overlayBackdropOpacity, persistence.overlayBackdropOpacity
        if nonNegativeInteger(opacity) and opacity >= opacityLimits.min and opacity <= opacityLimits.max then
            data.settings.overlayBackdropOpacity = opacity
        end
        local rows = settings.overlayRows
        if nonNegativeInteger(rows)
            and rows >= persistence.overlayRows.min and rows <= persistence.overlayRows.max then
            data.settings.overlayRows = rows
        end
        local position = settings.overlayPosition
        if type(position) == "table" and nonNegativeInteger(position.x)
            and nonNegativeInteger(position.y) then
            data.settings.overlayPosition = { x = position.x, y = position.y }
        end
        if type(settings.hiddenSkills) == "table" then
            data.settings.hiddenSkills = {}
            for skill, hidden in pairs(settings.hiddenSkills) do
                if type(skill) == "string" and hidden == true then
                    data.settings.hiddenSkills[skill] = true
                end
            end
        end
    end
    loadSessionDays(saved.session, data.session.days)

    if type(saved.items) == "table" then
        -- Item records are checked field by field because they are displayed
        -- directly in the docked tracker and can be manually edited by players.
        for itemKey, item in pairs(saved.items) do
            if type(itemKey) == "string" and type(item) == "table"
                and type(item.name) == "string" and type(item.skill) == "string"
                and nonNegativeInteger(item.count) then
                data.items[itemKey] = {
                    name = item.name,
                    skill = item.skill,
                    source = type(item.source) == "string" and item.source or nil,
                    itemId = nonNegativeInteger(item.itemId) and item.itemId or nil,
                    count = item.count,
                    goal = nonNegativeInteger(item.goal) and item.goal > 0 and item.goal or nil,
                    pinned = item.pinned == true or nil,
                    order = nonNegativeInteger(item.order) and item.order or 0
                }
            end
        end
    end
    if type(saved.ports) == "table" then
        -- Ports stock is read from game variables; saved values are the last
        -- complete observation and the positive changes seen by this plugin.
        for name, item in pairs(saved.ports) do
            if type(name) == "string" and type(item) == "table"
                and (item.owned == nil or nonNegativeInteger(item.owned))
                and nonNegativeInteger(item.gained) then
                data.ports[name] = {
                    owned = item.owned,
                    gained = item.gained,
                    goal = nonNegativeInteger(item.goal) and item.goal > 0
                        and item.goal or nil
                }
            end
        end
    end
    if type(saved.ids) == "table" then
        -- Older records stored a second ID-to-item map. 
        -- Keep any ID missing from its item row, then save only the row on the next data change.
        for id, itemKey in pairs(saved.ids) do
            local itemId = tonumber(id)
            local item = type(itemKey) == "string" and data.items[itemKey]
            if item and not item.itemId and nonNegativeInteger(itemId) then
                item.itemId = itemId
            end
        end
    end
    return data
end

-- Save the complete state together so counts, settings, and history stay in sync.
function persistence.save(data, accountId)
    return PersistentDB:SetStructuredData(storageKey(accountId), data)
end

return persistence

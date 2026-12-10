-- Resolves the tracker tabs and projects saved resource data into sorted display rows.
local catalog = require("src/catalog/resourceCatalog")
local resourceRow = require("src/ui/components/resourceRow")

local trackerRows = {}
local categories = catalog.getCategories()

-- Turn catalog group IDs into readable picker labels.
function trackerRows.groupLabel(group)
    if group == "all" then return "All groups" end
    if group == "resources" then return "Ports Resources" end
    if group == "trade" then return "Trade Goods" end
    if group == "ships" then return "Ship Rewards" end
    return (group:gsub("(%l)(%u)", "%1 %2"):gsub("^%l", string.upper))
end

-- A sole visible skill becomes the selected tab, with no redundant All tab.
function trackerRows.selection(settings)
    local hidden = settings.hiddenSkills or {}
    local onlySkill
    local multiple = false
    for _, entry in ipairs(categories) do
        if entry.id ~= "all" and not hidden[entry.id] then
            if onlySkill then multiple = true; break end
            onlySkill = entry.id
        end
    end
    -- With one visible skill, All would show the same resources. Show that
    -- skill as the active tab without changing the player's saved selection.
    local category = not multiple and onlySkill or (settings.category or "all")
    if hidden[category] then category = "all" end
    local group = settings.groupsBySkill and settings.groupsBySkill[category] or "all"
    local hasVisibleTabs = onlySkill ~= nil
    return category, group, hasVisibleTabs and not multiple, hasVisibleTabs
end

-- Apply player visibility, skill, and group choices before sorting rows.
function trackerRows.itemsFor(trackedItems, settings, category, group)
    local items = {}
    local hidden = settings.hiddenSkills or {}
    for itemKey, item in pairs(trackedItems) do
        local definition = catalog.find(item.name, item.skill)
        if resourceRow.isVisible(item, definition, hidden, settings.showArtefacts)
            and (category == "all" or item.skill == category)
            and (group == "all" or (definition and definition.groups[group])) then
            items[#items + 1] = {
                itemKey = itemKey,
                item = item,
                definition = definition,
                artefact = definition and definition.artefact == true
            }
        end
    end
    -- Preserve a predictable row order when counts or names tie.
    table.sort(items, function(a, b)
        if (a.item.pinned == true) ~= (b.item.pinned == true) then
            return a.item.pinned == true
        end
        if category == "archaeology" and a.artefact ~= b.artefact then
            return not a.artefact
        end
        if settings.sort == "count" then
            local aCount, bCount = a.item.count, b.item.count
            if aCount ~= bCount then return aCount > bCount end
        elseif settings.sort ~= "name" and a.item.order ~= b.item.order then
            return a.item.order > b.item.order
        end
        return a.item.name:lower() < b.item.name:lower()
    end)
    return items
end

-- Tabs and their controls need a rebuild when their layout or labels change.
function trackerRows.layoutSignature(settings)
    local hidden = settings.hiddenSkills or {}
    local category, group = trackerRows.selection(settings)
    local parts = { category, group, settings.sort or "recent" }
    for _, category in ipairs(categories) do
        parts[#parts + 1] = tostring(hidden[category.id] == true)
    end
    return table.concat(parts, "\0")
end

return trackerRows

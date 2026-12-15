-- Draws Resource Tracker rows for the Hub and items overlay, and goal displays for Ports.
local countText = require("src/ui/countText")
local catalog = require("src/catalog/resourceCatalog")

local resourceRow = {}
resourceRow.skillIcons = {
    all = id.Sprite.RS3_ICON_POH_TRUNK_ALL,
    mining = id.Sprite.STATICONS_HIGH_RES_CLEAN_12,
    woodcutting = id.Sprite.STATICONS_HIGH_RES_CLEAN_17,
    fishing = id.Sprite.STATICONS_HIGH_RES_CLEAN_14,
    archaeology = id.Sprite.SKILL_ICON_ARCHAEOLOGY_52PX_0,
    farming = id.Sprite.STATICONS_HIGH_RES2_CLEAN_2,
    invention = id.Sprite.SKILL_ICON_INVENTION_52PX_0,
    divination = id.Sprite.STATICONS_HIGH_RES2_CLEAN_14,
    hunter = id.Sprite.STATICONS_HIGH_RES2_CLEAN_5,
    ports = id.Sprite.AIF_POP_ANCHOR_ICON_0
}
local colour = {
    normal = Vector4.new(0.96, 0.88, 0.72, 1),
    count = Vector4.new(1, 1, 1, 1),
    goal = Vector4.new(0.40, 0.85, 0.48, 1),
    goalTrack = Vector4.new(0, 0, 0, 0.65),
    goalComplete = Vector4.new(0.95, 0.75, 0.38, 1),
    rare = Vector4.new(0.88, 0.42, 0.38, 1),
    uncommon = Vector4.new(0.90, 0.63, 0.23, 1),
    ancient = Vector4.new(0.34, 0.78, 0.77, 1),
    seren = Vector4.new(0.47, 0.90, 0.97, 1)
}
resourceRow.goalColour = colour.goal
local iconIds = {}

-- Use the same font and alignment for tracker labels.
function resourceRow.label(owner, value, x, y, width, height, tint, right)
    local component = ui.Text.new(owner)
    component:SetPos(x, y)
    component:SetSize(width, height)
    component.content = value
    component.font = id.Font.MUSEO_SANS_15PT_REGULAR
    component.colour = tint or colour.normal
    component.maxLines = 1
    if right then component.alignHorizontal = ui.AlignMode.BOTTOMRIGHT end
    component.clickthrough = true
    return component
end

local label = resourceRow.label

-- Keep item names readable after catalog normalization.
local function capitalize(name)
    return name:gsub("^%l", string.upper)
end

-- Confirm the config object name before using its ID for a chat-only reward.
local function configId(configName, name)
    -- The config may not define every item name seen in chat.
    local ok, obj = pcall(function() return config.Obj[configName] end)
    if ok and obj and catalog.normalize(obj.name) == name then return obj.id end
end

-- Backpack gains provide an object ID.
-- Chat rewards use a catalogued ID or a cached exact-name config lookup.
local function iconId(item, definition)
    if item.itemId then return item.itemId end
    if definition and definition.itemId then return definition.itemId end
    local name = catalog.normalize(item.name)
    if iconIds[name] == nil then
        local configName = item.name:upper():gsub("[^A-Z0-9]+", "_")
        local found = configId(configName, name)
        if not found then
            -- Salvage configs put the type first and the size last.
            -- Look up the config name because salvage IDs are scattered.
            local size, shape, metal = name:match("^(%a+) (%a+) (%a+) salvage$")
            if size then
                configName = shape:upper() .. "_SALVAGE_" .. metal:upper()
                    .. "_" .. size:upper()
                found = configId(configName, name)
            end
        end
        -- Config names often match item names, but only an exact display-name
        -- match is safe for a chat reward that supplies no object ID.
        iconIds[name] = found or false
    end
    return iconIds[name] or nil
end

-- Highlight special reward sources without changing their displayed names.
local function nameColour(item, definition)
    if item.skill == "seren" then
        return colour.seren
    end
    if item.skill == "invention" and definition then
        local groups = definition.groups
        if groups.ancient then return colour.ancient end
        if groups.rare then return colour.rare end
        if groups.uncommon then return colour.uncommon end
    end
    return colour.normal
end

-- Apply the visibility settings shared by the dock and overlay.
function resourceRow.isVisible(item, definition, hiddenSkills, showArtefacts)
    return item.skill ~= "ports" and not hiddenSkills[item.skill]
        and (showArtefacts ~= false or not (definition and definition.artefact))
end

-- Draw a known sprite, object model, or source-specific icon in the row.
local function addIcon(row, item, definition)
    local spriteId = item.skill == "invention" and definition and definition.spriteId
    local objectId
    if not spriteId then objectId = iconId(item, definition) end
    if spriteId or objectId then
        local icon = ui.Sprite.new(row)
        icon:SetPos(2, 2)
        icon:SetSize(18, 18)
        if spriteId then
            icon.spriteID = spriteId
        else
            icon:SetAssociatedObject(objectId)
            icon.associatedObjectQuantityMode = ui.ObjectQuantityDisplayMode.NEVER
        end
        icon.clickthrough = true
    else
        -- Some chat rewards have neither an object ID nor a material sprite.
        local skillIcon = resourceRow.skillIcons[item.skill]
        local serenImage
        if item.skill == "seren" and Plugin.resources then
            serenImage = Plugin.resources.seren or Plugin.resources["seren.png"]
        end
        if skillIcon or serenImage then
            local icon = ui.Sprite.new(row)
            if skillIcon then
                icon:SetPos(3, 3)
                icon:SetSize(16, 16)
                icon.spriteID = skillIcon
            else
                icon:SetPos(4, 2)
                icon:SetSize(14, 18)
                icon.sprite = serenImage
            end
            icon.clickthrough = true
        else
            label(row, "•", 3, 0, 16, 20)
        end
    end
end

-- Draw the goal below the name and keep a gap before the next row.
local goalLayouts = {
    text = { height = 39, textY = 20 },
    bar = { height = 31, barY = 22 },
    both = { height = 45, textY = 20, barY = 36 }
}
local goalBarHeight = 4

-- Decide which goal elements are visible before measuring or drawing a row.
local function goalLayout(goal, settings)
    if not goal or settings.showGoals == false then return nil end
    if settings.showGoalBars ~= true then return goalLayouts.text end
    return settings.hideGoalText == true and goalLayouts.bar or goalLayouts.both
end

-- Reserve vertical space for the resource line and any visible goal display.
function resourceRow.getHeight(goal, settings)
    local layout = goalLayout(goal, settings)
    return layout and layout.height or 23
end

-- Draw a non-interactive rectangle for the goal track or its fill.
local function barSegment(row, x, y, width, tint)
    local segment = ui.Rectangle.new(row)
    segment:SetPos(x, y)
    segment:SetSize(width, goalBarHeight)
    segment.fill = true
    segment.colour = tint
    segment.clickthrough = true
end

-- A nil goal takes no space. Ports can supply its grouped count formatter.
-- Return the optional text label so the overlay can apply its text shadow.
function resourceRow.drawGoal(row, count, goal, settings, x, width, formatCount)
    local layout = goalLayout(goal, settings)
    if not layout or width <= 0 then return nil end
    local progress = math.min(1, count / goal)
    if layout.barY then
        barSegment(row, x, layout.barY, width, colour.goalTrack)
        local fillWidth = math.floor(width * progress)
        if fillWidth > 0 then
            local tint = progress == 1 and colour.goalComplete or colour.goal
            barSegment(row, x, layout.barY, fillWidth, tint)
        end
    end
    if layout.textY then
        formatCount = formatCount or countText.plain
        local text = string.format("%s / %s (%.0f%%)", formatCount(count),
            formatCount(goal), progress * 100)
        return label(row, text, x, layout.textY, width, 14, colour.goal)
    end
end

-- Draw the name, count and optional goal. Return the name bounds for the dock tooltip.
-- Callers pass the definition used for filtering, or nil for an uncatalogued item.
function resourceRow.draw(row, item, settings, rowWidth, options, definition)
    local iconWidth = settings.showIcons == false and 2 or 20
    local count = item.count
    if settings.showIcons ~= false then addIcon(row, item, definition) end
    local showGain = settings.showGainPlus ~= false and count > 0
    local countText = countText.plain(count)
    local numberWidth = utils.CalcTextWidth(id.Font.MUSEO_SANS_15PT_REGULAR, countText)
    local plusWidth = showGain
        and utils.CalcTextWidth(id.Font.MUSEO_SANS_15PT_REGULAR, "+") + 2 or 0
    local countWidth = math.max(49,
        numberWidth + plusWidth + 2)
    local name = capitalize(item.name)
    local pinned = options.showPin and item.pinned
    local pinWidth = pinned and 16 or 0
    local countRight = rowWidth - (options.countInset or 0)
    local nameWidth = math.max(1, countRight - iconWidth - countWidth - pinWidth - 8)
    local nameX = iconWidth + 3
    local nameLabel = label(row, name, nameX, 1, nameWidth, 21, nameColour(item, definition))
    if pinned then
        local pin = ui.Sprite.new(row)
        pin:SetPos(countRight - countWidth - 19, 4)
        pin:SetSize(14, 14)
        pin.spriteID = id.Sprite.ACHIEVEMENT_ICON_PINNED_14PX_0
        pin.clickthrough = true
    end
    local countLabel = label(row, countText, countRight - countWidth - 3, 1,
        countWidth, 21, colour.count, true)
    local plusLabel
    if showGain then
        plusLabel = label(row, "+", countRight - numberWidth - plusWidth - 3, 1,
            plusWidth, 21, colour.goal, true)
    end
    local goalLabel = resourceRow.drawGoal(row, count, item.goal, settings,
        nameX, rowWidth - nameX - 5)
    if options.shadow then
        -- Client 951-1 supports the default text shadow but lacks the shadowRGBA setter.
        nameLabel.isShadowed = true
        countLabel.isShadowed = true
        if plusLabel then plusLabel.isShadowed = true end
        if goalLabel then goalLabel.isShadowed = true end
    end
    return name, nameX, nameWidth
end

return resourceRow

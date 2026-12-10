-- Presents Ports stock, gains, goals, and ship rewards in the tracker.
local countText = require("src/ui/components/countText")
local catalog = require("src/catalog/resourceCatalog")
local state = require("src/tracking/trackerState")
local groups = require("src/ports/portGroups")
local itemEditor = require("src/ui/panels/itemEditor")
local resourceRow = require("src/ui/components/resourceRow")

local ports = {}
-- Ports uses its own cargo sprites rather than backpack object icons.
local sprites = {
    ["Chimes"] = id.Sprite.AIF_POP_CARGO_ICONS_34X34_0,
    ["Bamboo"] = id.Sprite.AIF_POP_CARGO_ICONS_34X34_1,
    ["Black slate"] = id.Sprite.AIF_POP_CARGO_ICONS_34X34_2,
    ["Stainless Steel"] = id.Sprite.AIF_POP_CARGO_ICONS_34X34_3,
    ["Gunpowder"] = id.Sprite.AIF_POP_CARGO_ICONS_34X34_4,
    ["Cherrywood"] = id.Sprite.AIF_POP_CARGO_ICONS_34X34_5,
    ["Jade"] = id.Sprite.AIF_POP_CARGO_ICONS_34X34_6,
    ["Ancient Bones"] = id.Sprite.AIF_POP_CARGO_ICONS_34X34_7,
    ["Plate"] = id.Sprite.AIF_POP_CARGO_ICONS_34X34_8,
    ["Spices"] = id.Sprite.AIF_POP_CARGO_ICONS_34X34_9,
    ["Lacquer"] = id.Sprite.AIF_POP_CARGO_ICONS_34X34_10,
    ["Chi"] = id.Sprite.AIF_POP_CARGO_ICONS_34X34_11,
    ["Koi Scales"] = id.Sprite.AIF_POP_EXP_CARGO_ICONS_34X34_35,
    ["Eastern Pearls"] = id.Sprite.AIF_POP_EXP_CARGO_ICONS_34X34_36,
    ["Terracotta"] = id.Sprite.AIF_POP_EXP_CARGO_ICONS_34X34_37,
    ["Azure"] = id.Sprite.AIF_POP_EXP_CARGO_ICONS_34X34_38
}
local label = resourceRow.label
local countColour = Vector4.new(1, 1, 1, 1)
local titleColour = Vector4.new(0.95, 0.78, 0.43, 1)
local selectedOutline = Vector4.new(0.82, 0.61, 0.25, 1)
local selected, shownGeneration

local formatCount = countText.grouped

-- Release the expanded Ports row when switching tabs or characters.
function ports.clearSelection()
    selected = nil
end

-- Draw the selected Ports group using the active record's stock, gains, and ship rewards.
function ports.draw(view, group, settings, attachNameTip, editContext, revealSelected)
    local generation = state.getGeneration()
    if shownGeneration ~= generation then
        ports.clearSelection()
        shownGeneration = generation
    end
    if group ~= "resources" and group ~= "trade" and group ~= "ships" then
        group = "all"
    end
    local showIcons = settings.showIcons ~= false
    local queue, redraw = editContext.queue, editContext.redraw
    local items = state.getItems()
    local stock = state.getPorts()
    local visible = {}
    for _, section in ipairs(groups) do
        if group == "all" or group == section.id then
            visible[#visible + 1] = section
        end
    end
    local height = 4 + #visible * 18
    local selectedVisible = false
    for _, section in ipairs(visible) do
        for _, name in ipairs(section.names) do
            local item = section.id == "ships"
                and items[catalog.makeKey("ports", name)] or stock[name]
            height = height + resourceRow.getHeight(item and item.goal, settings)
            if name == selected then
                selectedVisible = true
                height = height + itemEditor.height
                    + (section.id == "ships" and 0 or itemEditor.ownedHeight)
            end
        end
    end
    if not selectedVisible then ports.clearSelection() end
    local scroll = view.scrollY
    view.content:DeleteAll()
    view:SetContentHeight(height)
    local width = view.contentWidth - 4
    local y = 2
    local selectedBottom
    for _, section in ipairs(visible) do
        -- Match the Artefacts section heading used by the other tracker tabs.
        local header = ui.Rectangle.new(view.content)
        header:SetPos(2, y)
        header:SetSize(width, 17)
        header.fill = true
        header.colour = Vector4.new(0, 0, 0, 0.35)
        header.clickthrough = true
        local border = ui.Rectangle.new(view.content)
        border:SetPos(2, y + 16)
        border:SetSize(width, 1)
        border.fill = true
        border.colour = Vector4.new(0.72, 0.48, 0.18, 1)
        border.clickthrough = true
        local heading = label(view.content, section.title, 6, y, width - 10, 16, titleColour)
        heading.font = id.Font.CINZEL_13PT_BOLD
        y = y + 18
        for index, name in ipairs(section.names) do
            local shipReward = section.id == "ships"
            local itemKey = shipReward and catalog.makeKey("ports", name)
            local item = shipReward and items[itemKey] or stock[name]
            local goal = item and item.goal
            local rowHeight = resourceRow.getHeight(goal, settings)
            local expanded = selected == name
            local row = ui.Layer.new(view.content, 200 + (index - 1) % 32)
            row:SetPos(2, y)
            row:SetSize(width, rowHeight)
            if expanded then itemEditor.drawBackground(row, width, rowHeight) end
            local objectId = shipReward and (item and item.itemId
                or catalog.find(name, "ports").itemId)
            local spriteId = showIcons and (sprites[name]
                or (shipReward and id.Sprite.AIF_POP_ANCHOR_ICON_0))
            local hasIcon = showIcons and (spriteId or objectId)
            local nameX = hasIcon and 23 or 5
            if hasIcon then
                local icon = ui.Sprite.new(row)
                icon:SetPos(2, 2)
                icon:SetSize(18, 18)
                if objectId then
                    icon:SetAssociatedObject(objectId)
                    icon.associatedObjectQuantityMode = ui.ObjectQuantityDisplayMode.NEVER
                else
                    icon.spriteID = spriteId
                end
                icon.clickthrough = true
            end
            local count = item and (shipReward and item.count or item.gained)
            local gained = count and formatCount(count) or (shipReward and "0" or "-")
            local showGain = settings.showGainPlus ~= false and count and count > 0
            local numberWidth = utils.CalcTextWidth(id.Font.MUSEO_SANS_15PT_REGULAR, gained)
            local plusWidth = showGain
                and utils.CalcTextWidth(id.Font.MUSEO_SANS_15PT_REGULAR, "+") + 2 or 0
            local countWidth = math.max(49,
                numberWidth + plusWidth + 2)
            local nameWidth = math.max(1, width - nameX - countWidth - 8)
            label(row, name, nameX, 1, nameWidth, 21)
            attachNameTip(row, name, nameX, nameWidth)
            label(row, gained, width - countWidth - 3, 1,
                countWidth, 21, countColour, true)
            if showGain then
                label(row, "+", width - numberWidth - plusWidth - 3, 1,
                    plusWidth, 21, resourceRow.goalColour, true)
            end
            resourceRow.drawGoal(row, count, goal, settings, nameX, width - nameX - 5, formatCount)
            -- Defer a row selection change until the Hub action queue runs.
            local function toggle()
                -- Toggle the row and ensure a ship-reward record exists before editing it.
                queue(function()
                    if selected == name then
                        selected = nil
                    else
                        if shipReward then state.ensureShipReward(name) end
                        selected = name
                    end
                    itemEditor.reset()
                    redraw()
                end)
                return true
            end
            row:Subscribe(ui.Hook.ONCLICK, toggle)
            if expanded then
                local ownedText
                if not shipReward then
                    -- The game-owned amount sits below the goal and reset controls.
                    local owned = item and item.owned
                    local cap = section.id == "trade" and 250
                        or (name == "Chimes" and 200000 or 999999)
                    ownedText = "Owned: " .. (owned and formatCount(owned) or "-")
                    if owned == cap then ownedText = ownedText .. " (MAX)" end
                end
                selectedBottom = itemEditor.drawExpanded(row, y, width, rowHeight, editContext, {
                    outlineColour = selectedOutline, owned = ownedText, toggle = toggle,
                    goal = goal,
                    -- Route ship goals to item storage and stock goals to Ports storage.
                    setGoal = function(goal)
                        if shipReward then
                            state.setGoal(itemKey, goal)
                        else
                            state.setPortGoal(name, goal)
                        end
                    end,
                    -- Reset the tracked count or observed gains for this row's resource type.
                    reset = function()
                        if shipReward then
                            state.setCount(itemKey, 0)
                        else
                            state.resetPort(name)
                        end
                    end,
                    close = ports.clearSelection
                })
                y = selectedBottom
            else
                y = y + rowHeight
            end
        end
    end
    itemEditor.restoreScroll(view, scroll, revealSelected and selectedBottom)
end

return ports

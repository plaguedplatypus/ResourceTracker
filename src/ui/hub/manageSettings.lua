-- Mounts Resource Tracker's Settings cog in the native Plugin Hub footer.
local compactTooltip = require("src/ui/components/compactTooltip")

local manageSettings = {}
local buttonRoot, buttonCategory, buttonId, tipLayer, tipAttached

-- Find the shared native footer that hosts the Settings shortcut.
local function getFooter()
    return ui.Interfaces:GetComponent(id.Component.TOPLEVEL_V2_PLUGIN_CONTENT__BUTTON_LAYER)
end

-- Check that the current footer still contains the shortcut created by this module.
local function isMounted(footer)
    return buttonRoot and footer and footer:GetChild(buttonCategory, buttonId) == buttonRoot
end

-- The shared footer can outlive our page or be replaced independently of it.
function manageSettings.detach()
    if not buttonRoot then return end
    if isMounted(getFooter()) then buttonRoot:Destroy() end
    if tipAttached and tipAttached() then tipLayer:Destroy() end
    buttonRoot, buttonCategory, buttonId, tipLayer, tipAttached = nil, nil, nil, nil, nil
end

-- Mount the shortcut and its tooltip once for the current footer.
function manageSettings.sync(queue, active, openSettings)
    local footer = getFooter()
    if isMounted(footer) then return end
    manageSettings.detach()
    if not footer then return end

    local owner = ui.Layer.new(footer)
    if not owner then return end
    buttonRoot = owner
    buttonCategory, buttonId = owner.categoryID, owner.dynamicID
    owner:SetPos(-28, 0, 1, 0)
    owner:SetSize(24, 24)

    local backgroundSprite = id.Sprite.BUTTON_30PX_ON
    if backgroundSprite then
        -- Draw the frame behind the cog so clicks and tooltips still target the cog.
        local background = ui.Sprite.new(owner)
        background:SetSize(0, 0, 1, 1)
        background.spriteID = backgroundSprite
        background.clickthrough = true
    end

    local button = ui.Sprite.new(owner)
    button:SetSize(24, 24)
    button.spriteID = id.Sprite.RS3_ICON_GROUPING_SYSTEM_RANK_1
    -- Defer opening Settings to the Hub action queue.
    button:Subscribe(ui.Hook.ONCLICK, function()
        -- Ignore the click if the shortcut or its active Hub page was replaced.
        queue(function()
            if buttonRoot == owner and isMounted(getFooter()) and active() then openSettings(queue) end
        end)
        return false
    end)

    local topId = id.Component.TOPLEVEL_V2__PLUGIN_BUILD_LAYER_TOP
    local top = ui.Interfaces:GetComponent(topId)
    if not top then
        topId = id.Component.TOPLEVEL_V2__GAME_AREA
        top = ui.Interfaces:GetComponent(topId)
    end
    if not top then return end
    local overlay = ui.Layer.new(top, 0)
    overlay:SetSize(0, 0, 1, 1)
    overlay.clickthrough = true
    local categoryId, dynamicId = overlay.categoryID, overlay.dynamicID
    tipLayer = overlay
    -- Verify that the tooltip layer is still attached to its original host.
    tipAttached = function()
        local host = ui.Interfaces:GetComponent(topId)
        return host and host:GetChild(categoryId, dynamicId) == overlay
    end
    local tooltip = compactTooltip.new(overlay, tipAttached)
    tooltip:bind(button, "Open Settings")
end

return manageSettings

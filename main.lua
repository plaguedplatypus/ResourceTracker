-- Registers client events and coordinates tracking, saved profiles, and view lifecycles.
local inventoryTracker = require("src/tracking/inventoryTracker")
local chatTracker = require("src/tracking/chatTracker")
local decisions = require("src/tracking/counting")
local trackerState = require("src/tracking/trackerState")
local panel = require("src/ui/panels/trackerPanel")
local dragCapture = require("src/ui/components/dragCapture")
local compactTooltip = require("src/ui/components/compactTooltip")
local settingsPanel = require("src/ui/panels/settingsPanel")
local session = require("src/ui/panels/sessionPanel")
local portsTracker = require("src/ports/portsTracker")
local overlay = require("src/ui/overlays/recentOverlay")
local inGame = Player.IsAvailable()

-- A granted ID can arrive after login. Wait for it so a renamed character
-- cannot start a second save under the new name before its ID arrives.
local function openData()
    if not Player.IsAvailable() then return end
    local id = Player.GetTrackingID()
    if id == nil and (trackerState.isReady()
        or Plugin.HasPermission(PluginPermissions.trackingAccess)) then return end
    local player = Player.GetEntity()
    -- Wait for the name too, so an existing name-only save can be linked when
    -- tracking access is first granted.
    if not player or not player.isValid or player.displayName == "" then return end
    trackerState.open(id, player.displayName)
end

-- Tear down mounted views when leaving the world or disabling the plugin.
local function releaseUi()
    panel.destroy()
    settingsPanel.destroy()
    session.destroy()
    overlay.destroy()
end

-- The client calls this when the plugin is disabled or reloaded.
function PluginShutdown()
    Event.InventoryAdded.Unsubscribe("resourceTrackerInventoryAdded")
    Event.InventoryUpdated.Unsubscribe("resourceTrackerInventoryUpdated")
    Event.InventoryRemoved.Unsubscribe("resourceTrackerInventoryRemoved")
    Event.ChatMessage.Unsubscribe("resourceTrackerChatMessage")
    Event.ServerLogic.Unsubscribe("resourceTrackerServerLogic")
    Event.GameStateChanged.Unsubscribe("resourceTrackerGameStateChanged")
    Event.ContentLayerReady.Unsubscribe("resourceTrackerContentLayerReady")
    Event.Logic.Unsubscribe("resourceTrackerUiLogic")
    releaseUi()
    decisions.discardPending()
    trackerState.unload()
end

-- Inventory and chat handlers collect observations from a server packet.
-- ServerLogic reconciles them before the panels read the saved tracker state.
Event.InventoryAdded.Subscribe("resourceTrackerInventoryAdded", inventoryTracker.onAdded)
Event.InventoryUpdated.Subscribe("resourceTrackerInventoryUpdated", inventoryTracker.onUpdated)
Event.InventoryRemoved.Subscribe("resourceTrackerInventoryRemoved", inventoryTracker.onRemoved)
Event.ChatMessage.Subscribe("resourceTrackerChatMessage", chatTracker.onMessage)
-- Complete each server packet before refreshing the visible totals.
Event.ServerLogic.Subscribe("resourceTrackerServerLogic", function()
    if not inGame then return end
    openData()
    decisions.finishPacket()
    -- Refresh after a server packet so porter rewards appear promptly.
    panel.refresh()
    settingsPanel.refresh()
    session.refresh()
    overlay.refresh()
end)
-- A world transition resets snapshots and opens the account for the new game.
Event.GameStateChanged.Subscribe("resourceTrackerGameStateChanged", function(event)
    -- Inventory snapshots from a previous world can be stale after a transition.
    inventoryTracker.onGameStateChanged(event)
    if event.newState ~= GameState.GAME then
        -- Stop refreshing before clearing state. Native layers can still
        -- be visible while the client is leaving the world.
        if inGame then
            inGame = false
            trackerState.unload()
            releaseUi()
        end
        return
    end
    inGame = true
    openData()
    panel.refresh()
    settingsPanel.refresh()
    session.refresh()
    overlay.refresh()
end)
-- Mount the tracker only when the client supplies a Hub page in game.
Event.ContentLayerReady.Subscribe("resourceTrackerContentLayerReady", function(event)
    if inGame then panel.onHubReady(event) end
end)

local uiTicks = 0
-- Apply queued UI actions, then update live tracking and drag gestures.
Event.Logic.Subscribe("resourceTrackerUiLogic", function()
    if not inGame then return end
    -- Queue UI clicks for the Logic event so state changes happen in one place.
    trackerState.tick()
    local changed = panel.flushActions()
    uiTicks = uiTicks + 1
    if not trackerState.isReady() and uiTicks % 20 == 0 then openData() end
    if uiTicks % 20 == 0 then portsTracker.poll() end
    if changed or uiTicks % 20 == 0 then
        panel.refresh()
        settingsPanel.refresh()
        session.refresh()
        overlay.refresh()
    end
    dragCapture.update()
    panel.updateInput()
    settingsPanel.updateInput()
    session.updateInput()
    compactTooltip.update()
    overlay.updateInput()
end)

-- Enabling while already in game may not emit InventoryAdded for visible containers.
if inGame then
    inventoryTracker.seedContainers()
    openData()
    panel.refresh()
    overlay.refresh()
end

log("Resource Tracker v1.2.2 enabled.")

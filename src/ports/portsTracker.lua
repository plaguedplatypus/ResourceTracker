-- Reads native Ports stock during visits and sends observations to the active character record.
local groups = require("src/ports/portGroups")
local state = require("src/tracking/trackerState")

local portsTracker = {}
local portMapSquareX, portMapSquareZ = 69, 117
local visitingPort = false

-- Read balances after confirming the player is in the port. POP_OWNED can
-- be zero while the client exposes valid stock in the Ports resources panel.
local function readStock()
    local stock = {}
    for _, section in ipairs(groups) do
        if section.varPrefix then
            for index, name in ipairs(section.names) do
                local config = var.VarPlayer[section.varPrefix .. index]
                local amount = config and config.value
                if type(amount) == "number" and amount >= 0 and amount % 1 == 0 then
                    stock[name] = amount
                end
            end
        end
    end
    return stock
end

-- Match the source region so another instanced area cannot trigger a Ports read.
local function isInPort()
    if not World.IsRegion() then return false end
    local player = Player.GetEntity()
    if not player or not player.isValid then return false end
    -- Each visit can use a different instance coordinate. Match the port's source map square.
    local source = World.GetRegionSourceForCoordGrid(player.coordGrid)
    return source and source.mapSquareX == portMapSquareX and source.mapSquareZ == portMapSquareZ
end

-- End the previous visit on exit and sample stock only for a loaded character.
function portsTracker.poll()
    if not isInPort() then
        if visitingPort then state.endPortsVisit() end
        visitingPort = false
        return
    end
    visitingPort = true
    if not state.isReady() then return end
    state.observePorts(readStock())
end

return portsTracker

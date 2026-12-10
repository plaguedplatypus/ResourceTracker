-- Reads Invention material balances exposed by the native client.
local catalog = require("src/catalog/resourceCatalog")

local materialBalances = {}

-- Invention materials are stored as VarPlayers rather than in a container.
-- Third-age components retain their older Ancient config name in the game.
function materialBalances.read(name)
    local normalized = catalog.normalize(name)
    local varName = normalized == "third-age components"
        and "INVENT_MATERIAL_ANCIENT_COMPONENTS"
        or "INVENT_MATERIAL_" .. normalized:upper():gsub("[^A-Z0-9]+", "_")
    local config = var.VarPlayer[varName]
    local amount = config and config.value
    if type(amount) == "number" and amount >= 0 and amount % 1 == 0 then
        return amount
    end
end

return materialBalances

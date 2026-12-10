-- These are the resource labels in the game's Ports panel, reading each row
-- from left to right as shown by the two-column Resources display.
return {
    { id = "resources", title = "PORTS RESOURCES", names = {
        "Chimes", "Bamboo", "Gunpowder", "Black slate", "Cherrywood",
        "Jade", "Stainless Steel", "Terracotta", "Azure"
    }, varPrefix = "POP_PORT_RESOURCE_" },
    { id = "trade", title = "TRADE GOODS", names = {
        "Ancient Bones", "Plate", "Spices", "Lacquer", "Chi",
        "Eastern Pearls", "Koi Scales"
    }, varPrefix = "POP_REWARD_RESOURCE_" },
    { id = "ships", title = "SHIP REWARDS", names = {
        "Gemstone kaseki", "Tengu tsuba"
    } }
}

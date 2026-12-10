-- Tracks UI attachment across interface reloads and Hub page switches.
local attachment = {}

-- Export a table for the client loader. Each callback checks the original
-- component using IDs captured before the client can remove it.
function attachment.track(component)
    local interfaceID, staticID = component.interfaceID, component.staticID
    local categoryID, dynamicID = component.categoryID, component.dynamicID
    if categoryID < 0 then
        -- Static components use their interface and static IDs.
        return function()
            return ui.Interfaces:GetComponent(interfaceID, staticID) == component
        end
    end
    -- Dynamic children also need their category and dynamic IDs.
    return function()
        return ui.Interfaces:GetComponent(interfaceID, staticID, categoryID, dynamicID) == component
    end
end

return attachment

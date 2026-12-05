-- Gives floating PrettyUI views a screen-wide target for scrollbar drags.
local scrollCapture = {}

local function getHost()
    return ui.Interfaces:GetComponent(id.Component.TOPLEVEL_V2__PLUGIN_BUILD_LAYER_TOP)
end

local function isAttached(capture)
    local host = getHost()
    return host and host:GetChild(capture.categoryId, capture.dynamicId) == capture.layer
end

-- Register before creating the SimpleView so it uses this layer for drag capture.
function scrollCapture.attach(owner)
    local host = getHost()
    if not host then return nil end
    local layer = ui.Layer.new(host)
    if not layer then return nil end
    layer:SetSize(0, 0, 1, 1)
    layer.clickthrough = true
    layer:MoveToFront()
    local capture = { owner = owner, layer = layer, categoryId = layer.categoryID,
        dynamicId = layer.dynamicID }
    prettyui.Tooltip.registerContext(owner, layer, function(target)
        if not isAttached(capture) then return 0, 0 end
        -- A queued callback can arrive after the game removes the window.
        local ok, x, y = pcall(function()
            local origin, overlayOrigin = owner.xyGlobal, layer.xyGlobal
            return origin.x - overlayOrigin.x + (target.x or 0),
                origin.y - overlayOrigin.y + (target.y or 0)
        end)
        if ok then return x, y end
        return 0, 0
    end, prettyui.Tooltip.getContext(owner.parent))
    return capture
end

-- The capture layer is outside the window, so it needs its own visibility.
function scrollCapture.setVisible(capture, visible)
    if not capture or not isAttached(capture) then return end
    capture.layer.hidden = not visible
    if visible then capture.layer:MoveToFront() end
end

-- Floating windows and the Classic sidebar can move above the capture layer.
function scrollCapture.raise(capture, view)
    if capture and view and view.scrollbarVisible and isAttached(capture) then
        capture.layer:MoveToFront()
    end
end

-- Release PrettyUI's capture with the view before destroying the screen layer.
function scrollCapture.destroy(capture, view)
    if capture then
        -- The window can be retired before its separate capture layer.
        pcall(prettyui.Tooltip.unregisterContext, capture.owner)
    end
    if view then view:Destroy() end
    if capture and isAttached(capture) then capture.layer:Destroy() end
end

return scrollCapture

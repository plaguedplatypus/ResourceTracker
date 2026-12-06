-- Hosts floating PrettyUI windows and their screen-wide scrollbar drag targets.
local scrollCapture = {}

local function getHost()
    return ui.Interfaces:GetComponent(id.Component.TOPLEVEL_V2__PLUGIN_BUILD_LAYER_TOP)
end

local function isAttached(capture)
    local host = getHost()
    return host and host:GetChild(capture.categoryId, capture.dynamicId) == capture.layer
end

-- Register before creating the SimpleView so it uses this layer for drag capture.
local function attach(owner)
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
local function setVisible(capture, visible)
    if not capture or not isAttached(capture) then return end
    capture.layer.hidden = not visible
    if visible then capture.layer:MoveToFront() end
end

-- Floating windows and the Classic sidebar can move above the capture layer.
function scrollCapture.raise(window, view)
    local capture = window.capture
    if window.isOpen and capture and view and view.scrollbarVisible and isAttached(capture) then
        capture.layer:MoveToFront()
    end
end

-- Release PrettyUI's capture with the view before destroying the screen layer.
local function destroyContent(capture, view)
    if capture then
        -- The window can be retired before its separate capture layer.
        pcall(prettyui.Tooltip.unregisterContext, capture.owner)
    end
    if view then view:Destroy() end
    if capture and isAttached(capture) then capture.layer:Destroy() end
end

-- The plugin layer has its own ID namespace. Both windows can move in Classic mode.
function scrollCapture.open(window, options, onClose)
    if not window.frame then
        local host = getHost()
        if not host then return false end
        options.categoryID = "auto"
        options.xAnchor, options.yAnchor = 0.5, 0.5
        options.respectInterfaceLock = false
        options.scrollable = false
        options.onClose = function()
            window.isOpen = false
            setVisible(window.capture, false)
            if onClose then onClose() end
        end
        window.frame = prettyui.Window.new(host, options)
        if not window.frame then return false end
    end
    window.isOpen = true
    window.frame:Show()
    setVisible(window.capture, true)
    return true
end

-- Keep the window itself so rebuilding content preserves its position.
function scrollCapture.rebuildContent(window, root, view)
    destroyContent(window.capture, view)
    if root then root:Destroy() end
    local frame = window.frame
    local width, height = frame.viewport.width, frame.viewport.height
    -- Inherit category zero for PrettyUI's allocator.
    root = ui.Layer.new(frame.content)
    root:SetSize(width, height)
    window.capture = attach(root)
    return root, width, height
end

function scrollCapture.destroyWindow(window, root, view)
    destroyContent(window.capture, view)
    window.capture = nil
    local frame = window.frame
    if root and frame and ui.Interfaces:GetInterface(frame.interfaceID) then root:Destroy() end
    if frame then frame:Destroy() end
    window.frame, window.isOpen = nil, false
end

return scrollCapture

-- Owns the shared floating Settings and parchment windows on the plugin UI layer.
local controls = require("src/ui/components/controls")
local dragCapture = require("src/ui/components/dragCapture")

local windows = {}
local headerHeight, edge, resizeSize = 21, 3, 12

-- Find the native layer that hosts floating plugin windows.
local function getHost()
    return ui.Interfaces:GetComponent(id.Component.TOPLEVEL_V2__PLUGIN_BUILD_LAYER_TOP)
end

-- Verify that the current game layer still contains this window's surface.
function windows.isAttached(window)
    local host = getHost()
    return window.surface and host and host:GetChild(window.categoryId, window.dynamicId) == window.surface
end

-- Sync the grip geometry when it is free to move.
local function positionGrip(handle, x, y, width, height)
    if not handle or dragCapture.isActive(handle) then return end
    if handle.x ~= x or handle.y ~= y then handle:SetPos(x, y) end
    if handle.width ~= width or handle.height ~= height then handle:SetSize(width, height) end
end

-- Align the drag and resize grips with the window frame.
local function positionGrips(window)
    local frame = window.frame
    positionGrip(window.moveHandle, frame.x, frame.y, math.max(1, frame.width - 26), headerHeight)
    positionGrip(window.resizeHandle, frame.x + frame.width - resizeSize, frame.y + frame.height - resizeSize,
        resizeSize, resizeSize)
end

-- Keep the window inside the game layer and reposition its grips.
local function place(window, x, y)
    local surface, frame = window.surface, window.frame
    frame:SetPos(math.max(0, math.min(x, surface.width - frame.width)),
        math.max(0, math.min(y, surface.height - frame.height)))
    positionGrips(window)
end

-- Draw the window background, title bar, and optional border.
local function addBackground(frame, options)
    if options.parchment then
        local parchment = ui.Sprite.new(frame)
        -- Let the frame clip the bottom of the parchment as the window resizes.
        local parchmentHeightScale = 1.03
        parchment:SetSize(0, 0, 1, parchmentHeightScale)
        parchment.spriteID = id.Sprite.RS3_PARCHMENT_SCROLL_BACKGROUND
        parchment.clickthrough = false
    else
        local background = ui.Rectangle.new(frame)
        background:SetSize(0, 0, 1, 1)
        background.fill = true
        background.rgba = 0x241C14FF
        background.clickthrough = false

        -- Tile at the original scale and keep the solid backdrop under transparency.
        local texture = ui.Sprite.new(frame)
        texture:SetSize(0, 0, 1, 1)
        texture.spriteID = id.Sprite.BACKGROUND_TEXTURE
        texture.isTiling = true
        texture.clickthrough = true
    end

    -- Paint the shared title bar and border over either background.
    local header = ui.Rectangle.new(frame)
    header:SetSize(0, headerHeight, 1, 0)
    header.fill = true
    header.rgba = 0x31251AFF
    header.clickthrough = true

    local accent = ui.Rectangle.new(frame)
    accent:SetPos(2, headerHeight - 1)
    accent:SetSize(-4, 1, 1, 0)
    accent.fill = true
    accent.rgba = 0x9C7846FF
    accent.clickthrough = true

    local rim = ui.Rectangle.new(frame)
    rim:SetSize(0, 0, 1, 1)
    rim.fill = false
    rim.rgba = 0x80613AFF
    rim.clickthrough = true

    local bevel = ui.Rectangle.new(frame)
    bevel:SetPos(1, 1)
    bevel:SetSize(-2, -2, 1, 1)
    bevel.fill = false
    bevel.rgba = 0x4B3825FF
    bevel.clickthrough = true

    local title = ui.Text.new(frame)
    title:SetPos(6, 2)
    title:SetSize(-32, headerHeight - 2, 1, 0)
    title.content = options.title
    title.font = id.Font.CINZEL_13PT_BOLD
    title.rgba = 0xF2CC79FF
    title.alignHorizontal = ui.AlignMode.CENTRE
    title.alignVertical = ui.AlignMode.CENTRE
    title.clickthrough = true
end

-- Reuse an attached window or mount a new one with move and close controls.
function windows.open(window, options, onClose)
    if windows.isAttached(window) then
        window.isOpen = true
        window.surface.hidden = false
        window.surface:MoveToFront()
        return true
    end

    local host = getHost()
    if not host or host.width <= 0 or host.height <= 0 then return false end
    local surface = ui.Layer.new(host, 0)
    if not surface then return false end
    surface:SetSize(0, 0, 1, 1)
    surface.clickthrough = true
    window.surface = surface
    window.categoryId, window.dynamicId = surface.categoryID, surface.dynamicID

    -- The screen layer leaves outside clicks alone. The popup blocks its own bounds.
    local frame = ui.Layer.new(surface)
    frame.clickthrough = false
    frame:SetSize(math.min(options.width, host.width), math.min(options.height, host.height))
    window.frame = frame
    addBackground(frame, options)
    local viewport = ui.Layer.new(frame)
    viewport:SetPos(edge, headerHeight)
    viewport:SetSize(-edge * 2, -headerHeight - edge, 1, 1)
    window.viewport = viewport

    -- Bind input to this surface so callbacks cannot affect a replacement window.
    local function isAttached()
        return window.surface == surface and windows.isAttached(window)
    end
    local move = ui.Layer.new(surface)
    window.moveHandle = move
    -- Bring the window forward and capture its position at the start of a move.
    dragCapture.bind(move, isAttached, function()
        local x, y = frame.x, frame.y
        surface:MoveToFront()
        -- Move relative to the original frame position using the pointer displacement.
        return function(dx, dy) place(window, x + dx, y + dy) end
    end)

    window.resizeHandle = nil
    if options.resizable then
        local resize = ui.Layer.new(surface)
        window.resizeHandle = resize
        local marker = ui.Text.new(frame)
        marker:SetPos(-resizeSize, -resizeSize, 1, 1)
        marker:SetSize(resizeSize, resizeSize)
        marker.content = "/"
        marker.font = id.Font.MUSEO_SANS_11PT_REGULAR
        marker.rgba = 0x59412BFF
        marker.clickthrough = true
        -- Bring the window forward and capture its size at the start of a resize.
        dragCapture.bind(resize, isAttached, function()
            local width, height = frame.width, frame.height
            surface:MoveToFront()
            -- Clamp resizing to the available game area and configured minimum dimensions.
            return function(dx, dy)
                local availableWidth, availableHeight = surface.width - frame.x, surface.height - frame.y
                local minWidth = math.min(options.minWidth, availableWidth)
                local minHeight = math.min(options.minHeight, availableHeight)
                frame:SetSize(math.max(minWidth, math.min(width + dx, availableWidth)),
                    math.max(minHeight, math.min(height + dy, availableHeight)))
            end
        end)
    end

    -- The native button handles presses while the separate sprite supplies its artwork.
    local closeSize, closeX, closeY = 20, -23, 1
    local closeSprite = id.Sprite.LEGACY_BTN_CLOSE_24PX_0
    local closeIcon = ui.Sprite.new(frame)
    closeIcon:SetPos(closeX, closeY, 1, 0)
    closeIcon:SetSize(closeSize, closeSize)
    closeIcon.spriteID = closeSprite
    closeIcon.clickthrough = true
    -- Hide the window, cancel its drags, and notify the panel.
    local close = controls.button(frame, "", function()
        if not isAttached() then return end
        dragCapture.cancel(window.moveHandle)
        dragCapture.cancel(window.resizeHandle)
        closeIcon.spriteID = closeSprite
        window.isOpen = false
        surface.hidden = true
        if onClose then onClose() end
    end, { x = 0, y = closeY, width = closeSize, height = closeSize })
    close:SetPos(closeX, closeY, 1, 0)
    close.sprite.alpha = 0
    closeIcon:MoveToFront()
    -- Swap to the hover sprite while the pointer is over the button.
    close:Subscribe(ui.Hook.ONMOUSEOVER, function()
        closeIcon.spriteID = id.Sprite.LEGACY_BTN_CLOSE_24PX_1
    end)
    -- Restore the standard close sprite as the pointer leaves.
    close:Subscribe(ui.Hook.ONMOUSELEAVE, function()
        closeIcon.spriteID = closeSprite
    end)

    place(window, surface.width // 2 + options.x, surface.height // 2 + options.y)
    window.isOpen = true
    surface:MoveToFront()
    return true
end

-- Release the old content and return a fresh layer with its available dimensions.
function windows.rebuildContent(window, root, view)
    if view then view:destroy() end
    if root then root:Destroy() end
    local viewport = window.viewport
    root = ui.Layer.new(viewport)
    root:SetSize(0, 0, 1, 1)
    return root, viewport.width, viewport.height
end

-- Keep the frame reachable and its input grips aligned after a client resize.
function windows.update(window, view)
    if not window.isOpen or not windows.isAttached(window) then return end
    local frame, surface = window.frame, window.surface
    if frame.x + frame.width > surface.width or frame.y + frame.height > surface.height then
        place(window, frame.x, frame.y)
    else
        positionGrips(window)
    end
    if view then view:updateInput() end
end

-- Cancel input and release the window surface and any attached scroll grip.
function windows.destroy(window, view)
    if window.moveHandle then dragCapture.cancel(window.moveHandle) end
    if window.resizeHandle then dragCapture.cancel(window.resizeHandle) end
    if view then view:destroy() end
    if windows.isAttached(window) then window.surface:Destroy() end
    window.surface, window.frame, window.viewport, window.isOpen = nil, nil, nil, false
    window.moveHandle, window.resizeHandle = nil, nil
end

return windows

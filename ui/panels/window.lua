-- Owns the shared floating Settings and parchment windows on the plugin UI layer.
local controls = require("ui/controls")
local dragCapture = require("ui/dragCapture")

local windows = {}
local headerHeight, edge, resizeSize = 21, 3, 12

local function getHost()
    return ui.Interfaces:GetComponent(id.Component.TOPLEVEL_V2__PLUGIN_BUILD_LAYER_TOP)
end

function windows.isAttached(window)
    local host = getHost()
    return window.surface and host and host:GetChild(window.categoryId, window.dynamicId) == window.surface
end

local function positionGrip(handle, x, y, width, height)
    if not handle or dragCapture.isActive(handle) then return end
    if handle.x ~= x or handle.y ~= y then handle:SetPos(x, y) end
    if handle.width ~= width or handle.height ~= height then handle:SetSize(width, height) end
end

local function positionGrips(window)
    local frame = window.frame
    positionGrip(window.moveHandle, frame.x, frame.y, math.max(1, frame.width - 26), headerHeight)
    positionGrip(window.resizeHandle, frame.x + frame.width - resizeSize, frame.y + frame.height - resizeSize,
        resizeSize, resizeSize)
end

local function place(window, x, y)
    local surface, frame = window.surface, window.frame
    frame:SetPos(math.max(0, math.min(x, surface.width - frame.width)),
        math.max(0, math.min(y, surface.height - frame.height)))
    positionGrips(window)
end

local function addBackground(frame, options)
    if options.parchment then
        local parchment = ui.Sprite.new(frame)
        parchment:SetSize(0, 0, 1, 1)
        parchment.spriteID = id.Sprite.RS3_PARCHMENT_SCROLL_BACKGROUND
        parchment.clickthrough = false
    end

    local background = ui.Rectangle.new(frame)
    if options.parchment then
        -- Cover the top of the parchment with the draggable title bar.
        background:SetSize(0, headerHeight, 1, 0)
    else
        background:SetSize(0, 0, 1, 1)
    end
    background.fill = true
    background.rgba = 0x241C14FF
    background.clickthrough = false
    if not options.parchment then
        local border = ui.Rectangle.new(frame)
        border:SetSize(0, 0, 1, 1)
        border.fill = false
        border.rgba = 0x90744CFF
        border.clickthrough = true
    end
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

    local function isAttached()
        return window.surface == surface and windows.isAttached(window)
    end
    local move = ui.Layer.new(surface)
    window.moveHandle = move
    dragCapture.bind(move, isAttached, function()
        local x, y = frame.x, frame.y
        surface:MoveToFront()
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
        dragCapture.bind(resize, isAttached, function()
            local width, height = frame.width, frame.height
            surface:MoveToFront()
            return function(dx, dy)
                local availableWidth, availableHeight = surface.width - frame.x, surface.height - frame.y
                local minWidth = math.min(options.minWidth, availableWidth)
                local minHeight = math.min(options.minHeight, availableHeight)
                frame:SetSize(math.max(minWidth, math.min(width + dx, availableWidth)),
                    math.max(minHeight, math.min(height + dy, availableHeight)))
            end
        end)
    end

    local close = controls.button(frame, "X", function()
        if not isAttached() then return end
        dragCapture.cancel(window.moveHandle)
        dragCapture.cancel(window.resizeHandle)
        window.isOpen = false
        surface.hidden = true
        if onClose then onClose() end
    end, { x = 0, y = 2, width = 20, height = 17 })
    close:SetPos(-23, 2, 1, 0)

    place(window, surface.width // 2 + options.x, surface.height // 2 + options.y)
    window.isOpen = true
    surface:MoveToFront()
    return true
end

function windows.rebuildContent(window, root, view)
    if view then view:destroy() end
    if root then root:Destroy() end
    local viewport = window.viewport
    root = ui.Layer.new(viewport)
    root:SetSize(0, 0, 1, 1)
    return root, viewport.width, viewport.height
end

function windows.update(window, view)
    if not window.isOpen or not windows.isAttached(window) then return end
    local frame, surface = window.frame, window.surface
    if frame.x + frame.width > surface.width or frame.y + frame.height > surface.height then
        place(window, frame.x, frame.y)
    else
        positionGrips(window)
    end
    if view then view:updateGrip() end
end

function windows.destroy(window, view)
    if window.moveHandle then dragCapture.cancel(window.moveHandle) end
    if window.resizeHandle then dragCapture.cancel(window.resizeHandle) end
    if view then view:destroy() end
    if windows.isAttached(window) then window.surface:Destroy() end
    window.surface, window.frame, window.viewport, window.isOpen = nil, nil, nil, false
    window.moveHandle, window.resizeHandle = nil, nil
end

return windows

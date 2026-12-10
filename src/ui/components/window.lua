-- Adapts the shared modal to Resource Tracker's Settings and Session History views.
local modal = require("src/ui/components/modal")

local windows = {}

-- Find the native layer that hosts floating plugin windows.
local function getHost()
    return ui.Interfaces:GetComponent(id.Component.TOPLEVEL_V2__PLUGIN_BUILD_LAYER_TOP)
end

-- Verify that the native client still owns the modal surface.
function windows.isAttached(window)
    return window and window.isAttached()
end

-- Keep the Settings texture tiled at its original scale inside the frame.
local function drawSettingsBackdrop(frame, inset)
    local fill = ui.Rectangle.new(frame)
    fill:SetPos(inset, inset)
    fill:SetSize(-2 * inset, -2 * inset, 1, 1)
    fill.fill = true
    fill.rgba = 0x241C14FF
    fill.clickthrough = true

    local texture = ui.Sprite.new(frame)
    texture:SetPos(inset, inset)
    texture:SetSize(-2 * inset, -2 * inset, 1, 1)
    texture.spriteID = id.Sprite.BACKGROUND_TEXTURE
    texture.isTiling = true
    texture.clickthrough = true
end

-- Fit the full parchment between the title artwork and the bottom rim.
local function drawParchment(frame, inset, titleHeight)
    local parchment = ui.Sprite.new(frame)
    parchment:SetPos(inset, titleHeight)
    parchment:SetSize(-2 * inset, -titleHeight - inset, 1, 1)
    parchment.spriteID = id.Sprite.RS3_PARCHMENT_SCROLL_BACKGROUND
    parchment.clickthrough = true
end

-- Reuse an attached modal or mount one with an inset content viewport.
function windows.open(window, options, onClose)
    if windows.isAttached(window) then
        window:show()
        return window
    end

    local host = getHost()
    if not host then return nil end
    window = modal.new(host, {
        title = options.title, style = options.style,
        x = host.width // 2 + options.x,
        y = host.height // 2 + options.y,
        width = options.width, height = options.height,
        resizable = options.resizable, minWidth = options.minWidth, minHeight = options.minHeight,
        drawBackdrop = options.parchment and drawParchment or drawSettingsBackdrop,
        onClose = onClose
    })
    if not window then return nil end

    local viewport = ui.Layer.new(window.frame)
    local edge, headerHeight = modal.borderWidth, modal.headerHeight
    viewport:SetPos(edge, headerHeight)
    viewport:SetSize(-edge * 2, -headerHeight - edge, 1, 1)
    window.viewport = viewport
    window:show()
    return window
end

-- Release old content and return a fresh layer with its available dimensions.
function windows.rebuildContent(window, root, view)
    if view then view:destroy() end
    if root then root:Destroy() end
    local viewport = window.viewport
    root = ui.Layer.new(viewport)
    root:SetSize(0, 0, 1, 1)
    return root, viewport.width, viewport.height
end

-- Realign the modal and update scrolling only while it is open and attached.
function windows.update(window, view)
    if not window or not window.isOpen or not windows.isAttached(window) then return end
    window:update()
    if view then view:updateInput() end
end

-- Release the scrollbar while its capture layer still exists, then destroy the modal.
function windows.destroy(window, view)
    if view then view:destroy() end
    if window then window:destroy() end
end

return windows

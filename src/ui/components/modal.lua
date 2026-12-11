-- Owns native floating windows, their bounds, and their move and resize grips.
local attachment = require("src/ui/components/attachment")
local dragCapture = require("src/ui/components/dragCapture")
local modal = {}
modal.__index = modal

local headerHeight, borderWidth = 32, 8
local bottomCornerSize = 16
local titleCornerWidth, rightCornerWidth = 28, 64
local resizeGripSize = 24
local closeButtonSize = 24
modal.headerHeight = headerHeight
modal.borderWidth = borderWidth
modal.resizeGripSize = resizeGripSize

local borderStyles = {
    legacy = {
        backgroundSprite = "RS3_MODAL_WINDOW_CONTENT_TILE",
        topLeft = "RS3_MODAL_WINDOW_1_TITLE_CORNER",
        top = "RS3_MODAL_WINDOW_1_TOP_TILE",
        topRight = "RS3_MODAL_WINDOW_1_BASIC_CORNER",
        side = "RS3_MODAL_WINDOW_1_SIDE_TILE",
        bottomCorner = "RS3_MODAL_WINDOW_1_BOTTOM_CORNER",
        bottom = "RS3_MODAL_WINDOW_1_BOTTOM_TILE",
    },
    stone = {
        borderTint = 0xFFBE87FF,
        backgroundSprite = "BACKGROUND_TEXTURE",
        backgroundFill = 0x241C14FF,
        closeIconTop = 3,
        closeIconRight = 4,
        -- Native dimensions from the sprite assets. Keep the viewport's
        -- header and border insets independent of these decorative sizes.
        headerTileHeight = 29,
        leftCornerWidth = 56,
        rightCornerWidth = 56,
        bottomCornerWidth = 64,
        bottomCornerHeight = 53,
        bottomTileHeight = 7,
        sideCapHeight = 29,
        topLeft = "AIF_WINDOW_STONE_LEFT_CORNER_1",
        top = "AIF_WINDOW_STONE_HEADER_FILL",
        topRight = "AIF_WINDOW_STONE_CLOSE_CORNER_1",
        leftSideCap = "AIF_WINDOW_STONE_LEFT_CORNER_2",
        rightSideCap = "AIF_WINDOW_STONE_CLOSE_CORNER_2",
        side = "AIF_WINDOW_STONE_SIDE_BRDR_SMALL",
        bottomCorner = "AIF_WINDOW_STONE_BOT_CORN",
        bottom = "AIF_WINDOW_STONE_BOT_BRDR_MIDDLE",
    },
}

-- The tiles have transparent margins. Start the backdrop inside the artwork
-- with a small overlap so no flat fill extends beyond the visible rim.
local function addBackdrop(frame, style)
    local inset = borderWidth - 2
    local fill = ui.Rectangle.new(frame)
    fill:SetPos(inset, inset)
    fill:SetSize(-2 * inset, -2 * inset, 1, 1)
    fill.fill = true
    fill.rgba = style.backgroundFill or 0x2E2825FF
    fill.clickthrough = true

    local texture = ui.Sprite.new(frame)
    texture:SetPos(inset, inset)
    texture:SetSize(-2 * inset, -2 * inset, 1, 1)
    texture.spriteID = id.Sprite[style.backgroundSprite]
    texture.rgba = 0xFFFFFFFF
    texture.isTiling = true
    texture.clickthrough = true
end

-- Fixed-size corners and side caps meet the repeating tiles at the rim.
local function addBorder(frame, style)
    -- Make a non-interactive border piece using the current style tint.
    local function sprite(spriteName)
        local part = ui.Sprite.new(frame)
        part.spriteID = id.Sprite[spriteName]
        if style.borderTint then part.rgba = style.borderTint end
        part.clickthrough = true
        return part
    end

    local leftWidth = style.leftCornerWidth or titleCornerWidth
    local rightWidth = style.rightCornerWidth or rightCornerWidth
    local topHeight = style.headerTileHeight or headerHeight
    local bottomWidth = style.bottomCornerWidth or bottomCornerSize
    local bottomHeight = style.bottomCornerHeight or bottomCornerSize
    local bottomTileHeight = style.bottomTileHeight or borderWidth
    local capHeight = style.sideCapHeight or 0
    local capWidth = capHeight > 0 and borderWidth or 0
    local sideStart = math.max(topHeight, capHeight)

    -- The caps flank the header and continue down to the repeating side tiles.
    local top = sprite(style.top)
    top:SetPos(capWidth + leftWidth, 0)
    top:SetSize(-2 * capWidth - leftWidth - rightWidth, topHeight, 1, 0)
    top.isTiling = true
    local topLeft = sprite(style.topLeft)
    topLeft:SetPos(capWidth, 0)
    topLeft:SetSize(leftWidth, topHeight)
    local topRight = sprite(style.topRight)
    topRight:SetPos(-capWidth - rightWidth, 0, 1, 0)
    topRight:SetSize(rightWidth, topHeight)

    if capHeight > 0 then
        local leftCap = sprite(style.leftSideCap)
        leftCap:SetSize(capWidth, capHeight)
        local rightCap = sprite(style.rightSideCap)
        rightCap:SetPos(-capWidth, 0, 1, 0)
        rightCap:SetSize(capWidth, capHeight)
    end

    local left = sprite(style.side)
    left:SetPos(0, sideStart)
    left:SetSize(borderWidth, -sideStart - bottomHeight, 0, 1)
    left.isTiling = true
    local right = sprite(style.side)
    right:SetPos(-borderWidth, sideStart, 1, 0)
    right:SetSize(borderWidth, -sideStart - bottomHeight, 0, 1)
    right.isTiling = true
    right.isFlippedHorizontally = true

    local bottom = sprite(style.bottom)
    bottom:SetPos(bottomWidth, -bottomTileHeight, 0, 1)
    bottom:SetSize(-2 * bottomWidth, bottomTileHeight, 1, 0)
    bottom.isTiling = true
    local bottomLeft = sprite(style.bottomCorner)
    bottomLeft:SetPos(0, -bottomHeight, 0, 1)
    bottomLeft:SetSize(bottomWidth, bottomHeight)
    local bottomRight = sprite(style.bottomCorner)
    bottomRight:SetPos(-bottomWidth, -bottomHeight, 1, 1)
    bottomRight:SetSize(bottomWidth, bottomHeight)
    bottomRight.isFlippedHorizontally = true
end

-- Draw the backdrop first so the border and controls stay above it.
local function newFrame(parent, titleText, style, onClose, drawBackdrop)
    local frame = ui.Layer.new(parent)
    frame.clickthrough = false
    if drawBackdrop then
        drawBackdrop(frame, borderWidth - 2, style.headerTileHeight or headerHeight)
    else
        addBackdrop(frame, style)
    end
    addBorder(frame, style)

    local title = ui.Text.new(frame)
    title:SetPos(8, 0)
    title:SetSize(-headerHeight - 16, headerHeight, 1, 0)
    title.content = titleText
    title.font = id.Font.CINZEL_12PT_BOLD
    title.alignHorizontal = ui.AlignMode.CENTRE
    title.alignVertical = ui.AlignMode.CENTRE
    title.rgba = 0xF2CC79FF
    title.clickthrough = true

    -- Align the artwork with the corner and center the click target behind it.
    local closeIconSize = 20
    local closeIconInset = (closeButtonSize - closeIconSize) // 2
    local closeIconRight = style.closeIconRight or (borderWidth + closeIconInset)
    local closeIconX = -closeIconSize - closeIconRight
    local closeIconY = style.closeIconTop or ((headerHeight - closeIconSize) // 2)
    local close = ui.Button.new(frame)
    close:SetPos(closeIconX - closeIconInset, closeIconY - closeIconInset, 1, 0)
    close:SetSize(closeButtonSize, closeButtonSize)
    close.stylesheetID = id.StyleSheet.BUTTON_DEFAULT
    close.clickthrough = false
    close.sprite.alpha = 0

    local closeIcon = ui.Sprite.new(frame)
    closeIcon:SetPos(closeIconX, closeIconY, 1, 0)
    closeIcon:SetSize(closeIconSize, closeIconSize)
    closeIcon.spriteID = id.Sprite.LEGACY_BTN_CLOSE_24PX_0
    closeIcon.clickthrough = true
    -- Show the hovered close sprite over the native click target.
    close:Subscribe(ui.Hook.ONMOUSEOVER, function()
        closeIcon.spriteID = id.Sprite.LEGACY_BTN_CLOSE_24PX_1
    end)
    -- Restore the close icon when the pointer leaves it.
    close:Subscribe(ui.Hook.ONMOUSELEAVE, function()
        closeIcon.spriteID = id.Sprite.LEGACY_BTN_CLOSE_24PX_0
    end)
    close:Subscribe(ui.Hook.ONBUTTONPRESSED, onClose)

    return frame, closeIcon
end

-- Keep a coordinate or size inside the host bounds.
local function clamp(value, minimum, maximum)
    return math.max(minimum, math.min(value, maximum))
end

-- Active grips cover the host during a drag. Reposition them after release.
local function placeGrip(grip, x, y, width, height)
    if not grip or dragCapture.isActive(grip) then return end
    if grip.x ~= x or grip.y ~= y then grip:SetPos(x, y) end
    if grip.width ~= width or grip.height ~= height then grip:SetSize(width, height) end
end

-- Clamp the frame to the host and align its move and optional resize grips.
local function layout(window, x, y)
    local frame, surface = window.frame, window.surface
    local width = math.min(window.width, surface.width)
    local height = math.min(window.height, surface.height)
    x = clamp(x, 0, surface.width - width)
    y = clamp(y, 0, surface.height - height)
    if frame.x ~= x or frame.y ~= y then frame:SetPos(x, y) end
    if frame.width ~= width or frame.height ~= height then frame:SetSize(width, height) end
    placeGrip(window.moveGrip, x, y, math.max(1, width - headerHeight), headerHeight)
    placeGrip(window.resizeGrip, x + width - resizeGripSize, y + height - resizeGripSize,
        resizeGripSize, resizeGripSize)
end

-- Call on Logic to keep the window inside the host and realign released grips.
function modal:update()
    if not self.isAttached() or self.surface.width <= 0 or self.surface.height <= 0 then return end
    layout(self, self.frame.x, self.frame.y)
end

-- Show the attached window at its last location and bring it forward.
function modal:show()
    if not self.isAttached() then return end
    self.isOpen = true
    self.surface.hidden = false
    self.surface:MoveToFront()
    self:update()
end

-- Hide the surface and cancel any in-progress drag.
function modal:hide()
    self.isOpen = false
    dragCapture.cancel(self.moveGrip)
    dragCapture.cancel(self.resizeGrip)
    if self.isAttached() then
        self.closeIcon.spriteID = id.Sprite.LEGACY_BTN_CLOSE_24PX_0
        self.surface.hidden = true
    end
end

-- Release the native surface after stopping input.
function modal:destroy()
    self:hide()
    if self.isAttached() then self.surface:Destroy() end
end

-- Draw an arrow over the corner that has the resize grip.
local function addResizeMarker(frame)
    -- The sprite has transparent padding. Overlap its bounds with the rim
    -- so the visible arrow sits on the corner.
    local markerSize, cornerOverlap = 20, 2
    local marker = ui.Sprite.new(frame)
    marker:SetPos(cornerOverlap - markerSize, cornerOverlap - markerSize, 1, 1)
    marker:SetSize(markerSize, markerSize)
    marker.spriteID = id.Sprite.RUNEPASS_RIGHT_ARROW_OFF
    marker.rotationDegrees = 315
    marker.clickthrough = true
end

-- The host spans the drag area. Supply title, width, and height in interface
-- units. Optional x and y are host-relative. Minimum dimensions default to
-- the initial dimensions. Style defaults to "legacy" and can be "stone".
-- Set resizable to false for a fixed-size frame. An optional drawBackdrop
-- callback receives the frame, inner overlap inset, and header artwork height.
-- The close button hides the window before onClose.
-- Mount content on frame and use surface for screen-layer input grips.
function modal.new(host, options)
    if not host or host.width < 1 or host.height < 1 then return nil end
    local styleName = options.style or "legacy"
    local style = assert(borderStyles[styleName], "Unknown modal style: " .. tostring(styleName))
    local surface = ui.Layer.new(host, 0)
    if not surface then return nil end
    surface:SetSize(0, 0, 1, 1)
    surface.clickthrough = true
    local minWidth = options.minWidth or options.width
    local minHeight = options.minHeight or options.height
    local window = setmetatable({
        surface = surface, isAttached = attachment.track(surface), isOpen = false,
        width = math.max(options.width, minWidth), height = math.max(options.height, minHeight),
    }, modal)
    -- Ignore late clicks from a window whose native surface was replaced.
    local frame, closeIcon = newFrame(surface, options.title, style, function()
        if not window.isOpen or not window.isAttached() then return end
        window:hide()
        if options.onClose then options.onClose(window) end
    end, options.drawBackdrop)
    window.frame = frame
    window.closeIcon = closeIcon

    -- Keep the grips beside the frame so they can receive input outside it.
    local moveGrip = ui.Layer.new(surface)
    window.moveGrip = moveGrip
    -- Capture the initial frame position and bring the window forward.
    dragCapture.bind(moveGrip, window.isAttached, function()
        local x, y = frame.x, frame.y
        surface:MoveToFront()
        -- Move relative to the pointer's original position.
        return function(dx, dy)
            layout(window, x + dx, y + dy)
        end
    end)

    if options.resizable ~= false then
        addResizeMarker(frame)
        local resizeGrip = ui.Layer.new(surface)
        window.resizeGrip = resizeGrip
        -- Capture the initial size when a resize starts.
        dragCapture.bind(resizeGrip, window.isAttached, function()
            local width, height = frame.width, frame.height
            surface:MoveToFront()
            -- Respect the minimum dimensions and available space in the host.
            return function(dx, dy)
                local availableWidth, availableHeight = surface.width - frame.x, surface.height - frame.y
                window.width = clamp(width + dx, math.min(minWidth, availableWidth), availableWidth)
                window.height = clamp(height + dy, math.min(minHeight, availableHeight), availableHeight)
                window:update()
            end
        end)
    end
    layout(window, options.x or (surface.width - window.width) // 2,
        options.y or (surface.height - window.height) // 2)
    surface.hidden = true
    return window
end

return modal

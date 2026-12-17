-- Owns native floating windows, their bounds, and their move and resize grips.
local attachment = require("src/ui/components/attachment")
local dragCapture = require("src/ui/components/dragCapture")
local modal = {}
modal.__index = modal

local headerHeight, borderWidth = 32, 8
local bottomCornerSize = 16
local titleCornerWidth, rightCornerWidth = 28, 64
local resizeGripSize = 24
local closeButtonSize, closeIconSize = 24, 20
local closeIconInset = (closeButtonSize - closeIconSize) // 2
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

-- Titleless frames keep the style's tint and backdrop.
-- Native-size corners meet narrow edge tiles instead of the full-height title artwork.
local titlelessBorders = {
    legacy = {
        topLeft = "RS3_MODAL_WINDOW_1_NOHEADER_CORNER",
        topRight = "RS3_MODAL_WINDOW_1_NOHEADER_CORNER",
        flipTopRight = true,
        top = "RS3_MODAL_WINDOW_1_NOHEADER_TILE",
        -- The corner is 28x6 and the repeating tile is 64x6.
        topCornerHeight = 6,
        leftCornerWidth = titleCornerWidth,
        rightCornerWidth = titleCornerWidth,
        bottomCorner = "RS3_MODAL_WINDOW_1_BOTTOM_CORNER",
    },
    stone = {
        topLeft = "AIF_WINDOW_STONE_TOPL_CORN",
        topRight = "AIF_WINDOW_STONE_TOPL_CORN",
        flipTopRight = true,
        top = "AIF_WINDOW_STONE_BOT_BRDR_RIGHT",
        flipTopTile = true,
        topTileHeight = 7,
        topCornerHeight = 52,
        leftCornerWidth = 63,
        rightCornerWidth = 63,
        bottomSide = "AIF_WINDOW3_SIDEBOTTOM",
        bottomSideWidth = 21,
        bottomSideHeight = 77,
        bottomCorner = "AIF_WINDOW3_BOTTOMCORNER",
        bottom = "AIF_WINDOW_STONE_BOT_BRDR_RIGHT",
        bottomCornerWidth = 95,
        bottomCornerHeight = 21,
        bottomTileHeight = 7,
        -- These lower assets include a 5px shadow outside the solid rim.
        bottomOutset = 5,
    },
}

-- The tiles have transparent margins. Start the backdrop inside the artwork
-- with a small overlap so no flat fill extends beyond the visible rim.
local function addBackdrop(frame, style, backgroundSpriteId, decorations)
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
    texture.spriteID = backgroundSpriteId or id.Sprite[style.backgroundSprite]
    texture.rgba = 0xFFFFFFFF
    texture.isTiling = true
    texture.clickthrough = true
    decorations[#decorations + 1] = fill
    decorations[#decorations + 1] = texture
end

-- Fixed-size corners and side caps meet the repeating tiles at the rim.
local function addBorder(frame, style, border, decorations)
    -- Make a non-interactive border piece using the current style tint.
    local function sprite(spriteName, parent)
        local part = ui.Sprite.new(parent or frame)
        part.spriteID = id.Sprite[spriteName]
        if style.borderTint then part.rgba = style.borderTint end
        part.clickthrough = true
        decorations[#decorations + 1] = part
        return part
    end

    local leftWidth = border.leftCornerWidth or titleCornerWidth
    local rightWidth = border.rightCornerWidth or rightCornerWidth
    local topHeight = border.topCornerHeight or border.headerTileHeight or headerHeight
    local topTileHeight = border.topTileHeight or topHeight
    local bottomWidth = border.bottomCornerWidth or bottomCornerSize
    local bottomHeight = border.bottomCornerHeight or bottomCornerSize
    local bottomTileHeight = border.bottomTileHeight or borderWidth
    local bottomOutset = border.bottomOutset or 0
    local bottomJoin = bottomHeight - bottomOutset
    local capHeight = border.sideCapHeight or 0
    local capWidth = capHeight > 0 and borderWidth or 0
    local sideStart = math.max(topHeight, capHeight)

    -- The caps flank a titled header and continue down to the repeating side tiles.
    local top = sprite(border.top)
    top:SetPos(capWidth + leftWidth, 0)
    top:SetSize(-2 * capWidth - leftWidth - rightWidth, topTileHeight, 1, 0)
    top.isTiling = true
    if border.flipTopTile then top.isFlippedVertical = true end
    local topLeft = sprite(border.topLeft)
    topLeft:SetPos(capWidth, 0)
    topLeft:SetSize(leftWidth, topHeight)
    local topRight = sprite(border.topRight)
    topRight:SetPos(-capWidth - rightWidth, 0, 1, 0)
    topRight:SetSize(rightWidth, topHeight)
    if border.flipTopRight then topRight.isFlippedHorizontally = true end

    if capHeight > 0 then
        local leftCap = sprite(border.leftSideCap)
        leftCap:SetSize(capWidth, capHeight)
        local rightCap = sprite(border.rightSideCap)
        rightCap:SetPos(-capWidth, 0, 1, 0)
        rightCap:SetSize(capWidth, capHeight)
    end

    local left = sprite(style.side)
    left:SetPos(0, sideStart)
    left:SetSize(borderWidth, -sideStart - bottomJoin, 0, 1)
    left.isTiling = true
    local right = sprite(style.side)
    right:SetPos(-borderWidth, sideStart, 1, 0)
    right:SetSize(borderWidth, -sideStart - bottomJoin, 0, 1)
    right.isTiling = true
    right.isFlippedHorizontally = true

    if border.bottomSide then
        -- Clip the lower side caps at the upper corners when the window is short.
        local sides = ui.Layer.new(frame)
        sides:SetPos(0, sideStart)
        sides:SetSize(0, -sideStart - bottomJoin, 1, 1)
        sides.clickthrough = true
        local leftCap = sprite(border.bottomSide, sides)
        leftCap:SetPos(-bottomOutset, -border.bottomSideHeight, 0, 1)
        leftCap:SetSize(border.bottomSideWidth, border.bottomSideHeight)
        local rightCap = sprite(border.bottomSide, sides)
        rightCap:SetPos(bottomOutset - border.bottomSideWidth, -border.bottomSideHeight, 1, 1)
        rightCap:SetSize(border.bottomSideWidth, border.bottomSideHeight)
        rightCap.isFlippedHorizontally = true
    end

    local bottomStart = bottomWidth - bottomOutset
    local bottom = sprite(border.bottom or style.bottom)
    bottom:SetPos(bottomStart, -bottomTileHeight, 0, 1)
    bottom:SetSize(-2 * bottomStart, bottomTileHeight, 1, 0)
    bottom.isTiling = true
    local bottomLeft = sprite(border.bottomCorner)
    bottomLeft:SetPos(-bottomOutset, -bottomJoin, 0, 1)
    bottomLeft:SetSize(bottomWidth, bottomHeight)
    local bottomRight = sprite(border.bottomCorner)
    bottomRight:SetPos(bottomOutset - bottomWidth, -bottomJoin, 1, 1)
    bottomRight:SetSize(bottomWidth, bottomHeight)
    bottomRight.isFlippedHorizontally = true
end

-- Align the close artwork with its corner and center the click target behind it.
local function addClose(frame, style, closeIconY, onClose)
    local closeIconRight = style.closeIconRight or (borderWidth + closeIconInset)
    local closeIconX = -closeIconSize - closeIconRight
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

    return closeIcon
end

-- Draw the backdrop before the frame trim and controls.
local function newFrame(parent, options, style, border, onClose)
    local frame = ui.Layer.new(parent)
    frame.clickthrough = false
    local hasTitleBar = options.titleBar ~= false
    local topInset = hasTitleBar and headerHeight or borderWidth
    local decorations = {}
    if options.drawBackdrop then
        options.drawBackdrop(frame, borderWidth - 2, hasTitleBar and (style.headerTileHeight or headerHeight) or topInset)
    else
        addBackdrop(frame, style, options.backgroundSpriteId, decorations)
    end
    addBorder(frame, style, border, decorations)

    if hasTitleBar then
        local title = ui.Text.new(frame)
        title:SetPos(8, 0)
        title:SetSize(-(onClose and headerHeight or 0) - 16, headerHeight, 1, 0)
        title.content = options.title
        title.font = id.Font.CINZEL_12PT_BOLD
        title.alignHorizontal = ui.AlignMode.CENTRE
        title.alignVertical = ui.AlignMode.CENTRE
        title.rgba = 0xF2CC79FF
        title.clickthrough = true
    end

    local closeIcon
    if onClose then
        local closeY = hasTitleBar and (style.closeIconTop or ((headerHeight - closeIconSize) // 2)) or 3
        closeIcon = addClose(frame, style, closeY, onClose)
        topInset = math.max(topInset, closeY + closeIconSize + closeIconInset)
    end
    return frame, closeIcon, topInset, decorations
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
    local closeClearance = window.closeIcon and headerHeight or 0
    local dragHeight = window.dragAnywhere and height or window.dragHeight
    placeGrip(window.moveGrip, x, y, math.max(1, width - closeClearance), dragHeight)
    placeGrip(window.resizeGrip, x + width - resizeGripSize, y + height - resizeGripSize,
        resizeGripSize, resizeGripSize)
end

-- Call on Logic to keep the window inside the host and realign released grips.
function modal:update()
    if not self.isAttached() or self.surface.width <= 0 or self.surface.height <= 0 then return end
    layout(self, self.frame.x, self.frame.y)
end

-- Fade the built-in backdrop and trim of an attached window, from 0 to 1.
function modal:setDecorationOpacity(opacity)
    for _, part in ipairs(self.decorations) do
        part.alpha = opacity
    end
end

-- Raise the containing tool first when this window is an owned dialog.
function modal:raise()
    if self.raiseHost then self.raiseHost() end
    self.surface:MoveToFront()
end

-- Show the attached window at its last location and bring it forward.
function modal:show()
    if not self.isAttached() then return end
    self.isOpen = true
    self.surface.hidden = false
    self:raise()
    self:update()
end

-- Hide the surface and cancel any in-progress drag.
function modal:hide()
    self.isOpen = false
    dragCapture.cancel(self.moveGrip)
    dragCapture.cancel(self.resizeGrip)
    if self.isAttached() then
        if self.closeIcon then self.closeIcon.spriteID = id.Sprite.LEGACY_BTN_CLOSE_24PX_0 end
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
-- titleBar = false selects a titleless border with a drag strip on the top rim.
-- dragAnywhere = true covers the frame with the move grip for display-only windows.
-- closeButton = false hides the close control. It is shown by default and
-- hides the window before onClose. Set resizable = false for a fixed-size frame.
-- backgroundSpriteId overrides the built-in tile. drawBackdrop takes precedence and
-- receives the frame, inner overlap inset, and backdrop's top inset.
-- mountUnderlay(surface) can return an input layer behind the frame.
-- raiseHost() can bring the containing tool forward when the window is raised.
-- Mount content on frame at contentTop or below. Use surface for screen-layer input grips.
function modal.new(host, options)
    if not host or host.width < 1 or host.height < 1 then return nil end
    local styleName = options.style or "legacy"
    local style = assert(borderStyles[styleName], "Unknown modal style: " .. tostring(styleName))
    local hasTitleBar = options.titleBar ~= false
    local border = hasTitleBar and style or titlelessBorders[styleName]
    local surface = ui.Layer.new(host, host.categoryID < 0 and 0 or nil)
    if not surface then return nil end
    surface:SetSize(0, 0, 1, 1)
    surface.clickthrough = true
    local minWidth = options.minWidth or options.width
    local minHeight = options.minHeight or options.height
    local window = setmetatable({
        surface = surface, isAttached = attachment.track(surface), isOpen = false,
        dragHeight = hasTitleBar and headerHeight or borderWidth,
        dragAnywhere = options.dragAnywhere == true,
        width = math.max(options.width, minWidth), height = math.max(options.height, minHeight),
        raiseHost = options.raiseHost,
    }, modal)
    if options.mountUnderlay then window.underlay = options.mountUnderlay(surface) end
    local onClose
    if options.closeButton ~= false then
        -- Ignore late clicks from a window whose native surface was replaced.
        onClose = function()
            if not window.isOpen or not window.isAttached() then return end
            window:hide()
            if options.onClose then options.onClose(window) end
        end
    end
    local frame, closeIcon, contentTop, decorations = newFrame(surface, options, style, border, onClose)
    window.frame, window.closeIcon, window.contentTop = frame, closeIcon, contentTop
    window.decorations = decorations

    -- Keep the grips beside the frame so they can receive input outside it.
    local moveGrip = ui.Layer.new(surface)
    window.moveGrip = moveGrip
    -- Capture the initial frame position and bring the window forward.
    dragCapture.bind(moveGrip, window.isAttached, function()
        local x, y = frame.x, frame.y
        window:raise()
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
            window:raise()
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

-- Hides the native Hub ribbon and reclaims its space while the tracker page is visible.
local ribbonToggle = {}
local hiddenLayout

-- Find the native Plugin Hub ribbon in the current interface.
local function getRibbon()
    return ui.Interfaces:GetComponent(id.Component.TOPLEVEL_V2_PLUGIN_CONTENT__PLUGIN_BUTTONS_LAYER)
end

-- Identify the ribbon edge and thickness from the native component bounds.
local function getEdge(ribbon, content)
    local strip, page = ribbon.xyGlobal, content.xyGlobal
    local width, height = ribbon.width, ribbon.height
    local left, top = strip.x, strip.y
    local right, bottom = left + width, top + height
    local pageRight, pageBottom = page.x + content.width, page.y + content.height
    if left < pageRight and right > page.x and top + height / 2 <= page.y then
        return "top", height
    end
    if top < pageBottom and bottom > page.y then
        local middle = left + width / 2
        if middle <= page.x then return "left", width end
        if middle >= pageRight then return "right", width end
    end
end

-- Read the native offsets and layout percentages on the axis affected by the ribbon.
local function readAxis(content, edge)
    local position, size = content.position, content.size
    if edge == "top" then
        return position.y, position.yParentPc, position.ySelfPc, size.height, size.heightParentPc
    end
    return position.x, position.xParentPc, position.xSelfPc, size.width, size.widthParentPc
end

-- Restore only offsets that still match what we applied. The client can
-- rewrite its layout or recreate the shared layers while the ribbon is hidden.
function ribbonToggle.restore()
    local layout = hiddenLayout
    if not layout then return end
    hiddenLayout = nil

    local content
    if layout.categoryId == -1 then
        content = ui.Interfaces:GetComponent(layout.interfaceId, layout.staticId)
    else
        content = ui.Interfaces:GetComponent(layout.interfaceId, layout.staticId, layout.categoryId, layout.dynamicId)
    end
    if content == layout.content and layout.edge then
        local offset, parentPc, selfPc, size, sizePc = readAxis(content, layout.edge)
        if offset == layout.expandedOffset and parentPc == layout.parentPc and selfPc == layout.selfPc
            and offset ~= layout.originalOffset then
            layout.setOffset(content, layout.originalOffset, parentPc, selfPc)
        end
        if size == layout.expandedSize and sizePc == layout.sizePc then
            layout.setSize(content, layout.originalSize, sizePc)
        end
    end
    local ribbon = getRibbon()
    if ribbon == layout.ribbon then ribbon.hidden = false end
end

-- Check that the same components still have the geometry and offsets we applied.
local function isCurrent(layout, ribbon, content)
    if layout.content ~= content or layout.ribbon ~= ribbon or not ribbon.hidden
        or ribbon.x ~= layout.ribbonX or ribbon.y ~= layout.ribbonY
        or ribbon.width ~= layout.ribbonWidth or ribbon.height ~= layout.ribbonHeight then
        return false
    end
    if not layout.edge then return true end
    local offset, parentPc, selfPc, size, sizePc = readAxis(content, layout.edge)
    return offset == layout.expandedOffset and parentPc == layout.parentPc and selfPc == layout.selfPc
        and size == layout.expandedSize and sizePc == layout.sizePc
end

-- Hide the ribbon and reclaim its space when the native bounds identify its edge.
function ribbonToggle.hide(content)
    local ribbon = getRibbon()
    if hiddenLayout then
        if isCurrent(hiddenLayout, ribbon, content) then return end
        ribbonToggle.restore()
        ribbon = getRibbon()
    end
    if not ribbon or ribbon.hidden or ribbon.width <= 0 or ribbon.height <= 0
        or content.width <= 0 or content.height <= 0 then return end

    local edge, extent = getEdge(ribbon, content)
    local layout = {
        ribbon = ribbon, content = content, edge = edge,
        interfaceId = content.interfaceID, staticId = content.staticID,
        categoryId = content.categoryID, dynamicId = content.dynamicID
    }
    hiddenLayout = layout
    ribbon.hidden = true

    -- If the native bounds do not identify an edge, keep the page in its native bounds.
    if edge then
        local offset, parentPc, selfPc, size, sizePc = readAxis(content, edge)
        local shift = edge == "right" and 0 or -extent
        -- Growing a self-aligned layer also moves its origin. Compensate for that shift.
        local expandedOffset = offset + shift - math.floor(extent * selfPc)
        local expandedSize = size + extent
        local setOffset = edge == "top" and content.SetY or content.SetX
        local setSize = edge == "top" and content.SetHeight or content.SetWidth
        layout.originalOffset, layout.originalSize = offset, size
        layout.expandedOffset, layout.expandedSize = expandedOffset, expandedSize
        layout.parentPc, layout.selfPc, layout.sizePc = parentPc, selfPc, sizePc
        layout.setOffset, layout.setSize = setOffset, setSize
        if expandedOffset ~= offset then setOffset(content, expandedOffset, parentPc, selfPc) end
        setSize(content, expandedSize, sizePc)
    end
    layout.ribbonX, layout.ribbonY = ribbon.x, ribbon.y
    layout.ribbonWidth, layout.ribbonHeight = ribbon.width, ribbon.height
end

return ribbonToggle

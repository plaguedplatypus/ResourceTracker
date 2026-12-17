-- Owns a scrollable picker whose rows pass their values directly to the parent panel.
local buttonToggles = require("src/ui/components/controls/buttonToggles")
local scrollView = require("src/ui/components/scrollView")

local picker = {}
picker.__index = picker

-- Dismiss the menu and release its screen-layer scrollbar grip.
function picker:close()
    if self.menuView then self.menuView:destroy() end
    if self.menu and self.isAttached() then self.menu:Destroy() end
    self.menu, self.menuView, self.menuAnchor = nil, nil, nil
end

-- Report whether a menu is covering the parent panel's own controls.
function picker:isOpen()
    return self.menu ~= nil
end

-- Keep a window-contained menu aligned and dismiss a detached or displaced popup.
function picker:updateInput()
    if not self.menuView then return end
    if self.menuAnchor then
        if not self.isAttached() then
            self:close()
            return
        end
        local position = self.menuAnchor.xyGlobal
        if position.x ~= self.anchorX or position.y ~= self.anchorY
            or self.surface.height ~= self.menuSurfaceHeight then
            self:close()
            return
        end
    end
    self.menuView:updateInput()
end

-- Invalidate queued callbacks before the parent replaces this picker.
function picker:destroy()
    self:close()
    self.destroyed = true
end

-- Cover the parent while the list rows and scrollbar receive input.
local function openMenu(self, parent, surface, queue, options)
    local cover = ui.Layer.new(options.extendBelowWindow and surface or parent)
    local availableHeight = parent.height
    local anchorX, anchorY, dismissX, dismissY = 0, 0, 0, 0
    local dismissArea = options.dismissArea or parent
    cover:SetSize(0, 0, 1, 1)
    cover.clickthrough = options.extendBelowWindow == true
    if options.extendBelowWindow then
        -- Anchor the menu to its field, but limit outside-click capture to the panel.
        local position, surfacePosition = parent.xyGlobal, surface.xyGlobal
        local dismissPosition = dismissArea.xyGlobal
        self.menuAnchor = parent
        self.anchorX, self.anchorY = position.x, position.y
        self.menuSurfaceHeight = surface.height
        anchorX, anchorY = position.x - surfacePosition.x, position.y - surfacePosition.y
        dismissX, dismissY = dismissPosition.x - surfacePosition.x, dismissPosition.y - surfacePosition.y
        availableHeight = surface.height
    end
    self.menu = cover
    cover:MoveToFront()

    local outside = ui.Rectangle.new(cover)
    outside:SetPos(dismissX, dismissY)
    outside:SetSize(dismissArea.width, dismissArea.height)
    outside.colour = Vector4.new(0, 0, 0, 0.001)
    outside.fill = true
    outside.clickthrough = false
    -- Consume clicks outside the menu and dismiss it on Logic.
    outside:Subscribe(ui.Hook.ONCLICK, function()
        -- A queued dismissal can only close the menu that received the click.
        queue(function()
            if self.menu == cover then self:close() end
        end)
        return false
    end)

    local gap, padding = 2, 3
    local fieldY = anchorY + options.y
    local below = fieldY + options.height + gap
    local available = availableHeight - below - 4
    local rows = math.min(#options.entries, options.maxVisibleEntries or #options.entries)
    -- Near the game area's bottom, keep enough room for two rows and their scrollbar.
    local roomAbove = fieldY - gap
    local opensUp = options.extendBelowWindow and available < math.min(rows, 2) * options.height + 2 * padding
        and roomAbove > available
    if opensUp then available = roomAbove end
    local height = math.max(1, math.min(rows * options.height + 2 * padding, available))
    local contentHeight = math.max(1, height - 2 * padding)
    local y = opensUp and fieldY - gap - height or below
    local width = math.min(parent.width - 4, math.max(options.width, options.minMenuWidth or options.width))
    local x = anchorX + math.min(options.x, parent.width - width - 4)
    local background = ui.Rectangle.new(cover)
    background:SetPos(x, y)
    background:SetSize(width, height)
    background.rgba = 0x241C14FF
    background.fill = true
    background.clickthrough = false
    local texture = ui.Sprite.new(cover)
    texture:SetPos(x, y)
    texture:SetSize(width, height)
    texture.spriteID = id.Sprite.BACKGROUND_TEXTURE
    texture.isTiling = true
    texture.clickthrough = true
    local rim = ui.Rectangle.new(cover)
    rim:SetPos(x, y)
    rim:SetSize(width, height)
    rim.fill = false
    rim.rgba = 0x80613AFF
    rim.clickthrough = true

    local menuView = scrollView.new(cover, {
        x = x + padding, y = y + padding, width = width - 2 * padding,
        height = contentHeight, scrollStep = options.height
    }, surface, options.isCaptureAttached or self.isAttached)
    self.menuView = menuView
    menuView:SetContentHeight(#options.entries * options.height)
    for index, entry in ipairs(options.entries) do
        local row = ui.Layer.new(menuView.content)
        row:SetPos(0, (index - 1) * options.height)
        row:SetSize(menuView.contentWidth, options.height)
        row.clickthrough = false
        local selected = index == options.selectedIndex
        local highlight = ui.Rectangle.new(row)
        highlight:SetSize(0, 0, 1, 1)
        highlight.rgba = selected and 0x62503CFF or 0x514B42FF
        highlight.fill = true
        highlight.hidden = not selected
        highlight.clickthrough = true

        local label = ui.Text.new(row)
        label:SetPos(5, 0)
        label:SetSize(-10, 0, 1, 1)
        label.content = entry.text
        label.font = buttonToggles.labelFont
        label.rgba = 0xF5F5F5FF
        label.alignHorizontal = ui.AlignMode.TOPLEFT
        label.alignVertical = ui.AlignMode.CENTRE
        label.maxLines = 1
        label.clickthrough = true

        -- Highlight the hovered row without drawing a separate button frame.
        row:Subscribe(ui.Hook.ONMOUSEOVER, function() highlight.hidden = false end)
        -- Retain the highlight on the selected row when the mouse leaves it.
        row:Subscribe(ui.Hook.ONMOUSELEAVE, function() highlight.hidden = not selected end)
        -- Capture the clicked entry directly and consume the click.
        row:Subscribe(ui.Hook.ONCLICK, function()
            -- Ignore selections from an older menu or a hidden panel.
            queue(function()
                if self.menu ~= cover or not self.isAttached() or not parent.visibleGlobal then return end
                self:close()
                options.onSelect(entry.value)
            end)
            return false
        end)
    end
    menuView:BindWheel()
    menuView:SetScrollPosition(math.max(0, options.selectedIndex * options.height - contentHeight))
end

-- Build a picker from ordered text/value entries and the selected index.
-- The panel supplies its attachment check and, if separate, its scrollbar layer's check.
function picker.new(parent, surface, queue, options)
    local isAttached = options.isAttached
    local self = setmetatable({ surface = surface, isAttached = isAttached }, picker)
    -- Toggle the list only while this picker still belongs to a visible panel.
    local button = buttonToggles.button(parent, options.entries[options.selectedIndex].text, function()
        -- Mount or dismiss the menu after the native click callback finishes.
        queue(function()
            if self.destroyed or not isAttached() or not parent.visibleGlobal then return end
            if self.menu then
                self:close()
            elseif not options.isCaptureAttached or options.isCaptureAttached() then
                openMenu(self, parent, surface, queue, options)
            end
        end)
    end, { x = options.x, y = options.y, width = options.width, height = options.height })
    button.text.alignHorizontal = ui.AlignMode.TOPLEFT
    local arrow = ui.Sprite.new(parent)
    arrow:SetPos(options.x + options.width - 17, options.y + (options.height - 12) // 2)
    arrow:SetSize(12, 12)
    arrow.spriteID = id.Sprite.RS3_CHARACTER_INTERFACE_ARROW_SCROLL_1
    arrow.clickthrough = true
    return self
end

return picker

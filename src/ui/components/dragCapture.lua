-- Tracks one drag at a time on the plugin's screen-sized UI layers.
local dragCapture = {}
local active

-- Release the active drag and restore the original grip bounds if they still exist.
local function finish()
    local drag = active
    active = nil
    if drag.isAttached() then
        drag.handle:SetPos(drag.x, drag.y)
        drag.handle:SetSize(drag.width, drag.height)
    end
end

-- The handle's parent must span the screen. begin() returns a function
-- that receives the pointer's displacement in interface units.
function dragCapture.bind(handle, isAttached, begin)
    -- Block the initial press and keep blocking when the grip expands during the drag.
    handle.clickthrough = false
    -- Save the grip bounds and pointer origin when this handle acquires the drag.
    handle:Subscribe(ui.Hook.ONCLICK, function(_, x, y)
        if active or not isAttached() then return false end
        local move = begin()
        if not move then return false end
        active = {
            handle = handle, isAttached = isAttached, move = move,
            x = handle.x, y = handle.y, width = handle.width, height = handle.height,
            startX = handle.x + x, startY = handle.y + y,
        }
        return false
    end)
    -- Deliver pointer displacement once the grip covers the screen.
    handle:Subscribe(ui.Hook.ONHOLD, function(_, x, y)
        if active and active.handle == handle and active.expanded and not active.released then
            active.move(x - active.startX, y - active.startY)
        end
        return false
    end)
    -- Mark the drag for cleanup on Logic.
    handle:Subscribe(ui.Hook.ONRELEASE, function()
        if active and active.handle == handle then active.released = true end
        return false
    end)
end

-- Check whether this handle owns the single active drag.
function dragCapture.isActive(handle)
    return active and active.handle == handle
end

-- Stop a drag only if it belongs to the specified handle.
function dragCapture.cancel(handle)
    if dragCapture.isActive(handle) then finish() end
end

-- Expand a newly captured grip or finish a released, detached, or hidden drag.
function dragCapture.update()
    if not active then return end
    if active.released or not active.isAttached() or not active.handle.visibleGlobal then
        finish()
    elseif not active.expanded then
        -- Expand after click callbacks so queued coordinates still use the original grip.
        active.handle:SetPos(0, 0)
        active.handle:SetSize(0, 0, 1, 1)
        active.handle:MoveToFront()
        active.expanded = true
    end
end

return dragCapture

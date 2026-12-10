-- Owns the elapsed session clock and its chat-derived UTC calendar anchor.
local clock = {}

-- The client does not expose Lua's standard clock. Logic events run at 50 Hz,
-- providing the elapsed time used for sessions and items-per-hour calculations.
local elapsed = 0
-- Chat messages include a Unix timestamp. It anchors elapsed time to a UTC day
-- when chat access is available.
local epochOffset
local secondsPerDay = 86400
local cachedUtcDay, cachedUtcDate

-- Convert days since the Unix epoch to a Gregorian date without the unavailable
-- Lua os library. Daily history intentionally displays the UTC calendar day.
local function dayKey(days)
    local z = days + 719468
    local era = (z >= 0 and z or z - 146096) // 146097
    local doe = z - era * 146097
    local yoe = (doe - doe // 1460 + doe // 36524 - doe // 146096) // 365
    local year = yoe + era * 400
    local dayOfYear = doe - (365 * yoe + yoe // 4 - yoe // 100)
    local monthPart = (5 * dayOfYear + 2) // 153
    local day = dayOfYear - (153 * monthPart + 2) // 5 + 1
    local month = monthPart + (monthPart < 10 and 3 or -9)
    year = year + (month <= 2 and 1 or 0)
    return string.format("%04d-%02d-%02d", year, month, day)
end

-- Use a temporary Today bucket until chat supplies a UTC timestamp.
function clock.currentDay()
    if epochOffset then
        local utcDay = math.floor(epochOffset + elapsed) // secondsPerDay
        -- History refreshes can read the same date many times between gains.
        if utcDay ~= cachedUtcDay then
            cachedUtcDate = dayKey(utcDay)
            cachedUtcDay = utcDay
        end
        return cachedUtcDate
    end
    -- Inventory-only gains are held in this temporary bucket until a chat
    -- timestamp lets the tracker place them in the current calendar day.
    return "Today"
end

-- Show the session start in UTC, matching the calendar used by daily history.
local function formatTime(timestamp)
    local seconds = timestamp % secondsPerDay
    return string.format("%02d:%02d:%02d UTC", seconds // 3600,
        (seconds // 60) % 60, seconds % 60)
end

-- Return time since the last character reset in seconds.
function clock.elapsed()
    return elapsed
end

-- Advance the clock by one 50 Hz Logic tick.
function clock.tick()
    elapsed = elapsed + 0.02
end

-- Clear elapsed time and the chat anchor when the active record is reset.
function clock.reset()
    elapsed, epochOffset = 0, nil
end

-- Correct the UTC anchor while keeping session elapsed time monotonic.
-- Returns true for the first timestamp so the owner can date the Today bucket.
function clock.observeTimestamp(timestamp)
    local firstTimestamp = epochOffset == nil
    epochOffset = timestamp - elapsed
    return firstTimestamp
end

-- Add a UTC start label if both the report start and calendar anchor are available.
function clock.withSessionStart(report)
    if report.startedAt and epochOffset then
        report.started = formatTime(math.floor(epochOffset + report.startedAt))
    end
    return report
end

return clock

-- Formats whole resource quantities for tracker rows, Ports, and session reports.
local countText = {}

-- Round to a whole quantity without grouping separators.
function countText.plain(value)
    return string.format("%.0f", value)
end

-- Group whole quantities with commas for stock and owned balances.
function countText.grouped(value)
    local digits = countText.plain(value)
    return (digits:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", ""))
end

return countText

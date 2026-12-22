local _, addon = ...

local MAX_ENTRIES = 800
local PAGE_SIZE = 150
local log

local function safeText(value)
    if issecretvalue(value) then
        return "<restricted>"
    end
    local kind = type(value)
    if kind == "string" then
        return (value:gsub("[%c|]", " ")):sub(1, 1200)
    end
    if kind == "number" or kind == "boolean" or kind == "nil" then
        return tostring(value)
    end
    return "<" .. kind .. ">"
end

function addon.InitializeDebugLog(db)
    db.debugLog = db.debugLog or { entries = {}, next = 1 }
    log = db.debugLog
end

function addon.Log(message, ...)
    if not log then
        return
    end
    local parts = { date("%Y-%m-%d %H:%M:%S", GetServerTime()), message }
    for index = 1, select("#", ...), 2 do
        parts[#parts + 1] = select(index, ...) .. "=" .. safeText(select(index + 1, ...))
    end
    log.entries[log.next] = table.concat(parts, "  ")
    log.next = log.next % MAX_ENTRIES + 1
end

function addon.GetDebugLogPage(page)
    if not log or #log.entries == 0 then
        return "No diagnostic events recorded yet.", 1, 1
    end

    local count = #log.entries
    local pages = math.ceil(count / PAGE_SIZE)
    page = math.max(1, math.min(page, pages))
    local lines = {}
    local first = count == MAX_ENTRIES and log.next or 1
    local lastOffset = count - 1 - (page - 1) * PAGE_SIZE
    for offset = math.max(0, lastOffset - PAGE_SIZE + 1), lastOffset do
        lines[#lines + 1] = log.entries[(first + offset - 1) % MAX_ENTRIES + 1]
    end
    return table.concat(lines, "\n"), page, pages
end

function addon.RunLogged(context, callback)
    xpcall(callback, function(message)
        addon.Log("Lua error", "context", context, "message", message, "stack", debugstack(2, 8, 2))
        geterrorhandler()(message)
    end)
end

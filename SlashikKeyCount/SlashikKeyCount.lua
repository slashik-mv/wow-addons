local addonName, addon = ...
local challenge = C_ChallengeMode
local plain = addon.ReadPlain
local log = addon.Log

local db, character, characterClass
local meterRun, pendingMeter
local leftGroup
local lastCompletion
local inWorld

local function after(delay, context, callback)
    C_Timer.After(delay, function()
        addon.RunLogged(context, callback)
    end)
end

local function activeRun()
    return character and db.active[character]
end

local function instanceMap()
    return plain(select(8, GetInstanceInfo()), "number")
end

local function challengeMapFor(id)
    if not id then
        return nil
    end
    if plain(challenge.GetMapUIInfo(id), "string") then
        return id
    end
    for _, mapID in ipairs(challenge.GetMapTable()) do
        local _, _, _, _, _, expectedMap = challenge.GetMapUIInfo(mapID)
        if plain(expectedMap, "number") == id then
            return mapID
        end
    end
end

local function matchesMap(run, id)
    if not id then
        return false
    end
    if id == run.mapID or id == run.instanceMap then
        return true
    end
    local _, _, _, _, _, expectedMap = challenge.GetMapUIInfo(id)
    return run.mapID == run.instanceMap and plain(expectedMap, "number") == run.instanceMap
end

local function setChallengeMap(run, id)
    local name, _, timeLimit = challenge.GetMapUIInfo(id)
    run.mapID = id
    run.dungeon = plain(name, "string") or run.dungeon
    run.timeLimit = plain(timeLimit, "number") or run.timeLimit
end

local function mergeLegacyDuplicate()
    for index = #db.runs - 1, 1, -1 do
        local duplicate, finished = db.runs[index], db.runs[index + 1]
        if duplicate.result == "Abandoned"
            and (duplicate.reason == "Another key finished" or duplicate.reason == "Another key started")
            and duplicate.mapID ~= finished.mapID and duplicate.mapID == duplicate.instanceMap
            and duplicate.instanceMap == finished.instanceMap
            and duplicate.character == finished.character and duplicate.level == finished.level
            and (finished.result == "Timed" or finished.result == "Overtime")
            and (duplicate.elapsed or 0) <= 1 and duplicate.endedAt <= finished.endedAt
            and math.abs(duplicate.startedAt - finished.startedAt) <= 15 + (finished.deathPenalty or 0) then
            if not finished.affixes or #finished.affixes == 0 then
                finished.affixes = duplicate.affixes
            end
            log("Merged legacy duplicate", "instance", duplicate.instanceMap, "map", finished.mapID, "level", finished.level)
            table.remove(db.runs, index)
        end
    end
end

local function updateParty(run)
    local homeRealm = GetNormalizedRealmName()
    local function addUnit(unit)
        local name, realm = UnitFullName(unit)
        name = plain(name, "string")
        realm = plain(realm, "string")
        if not name or name == UNKNOWNOBJECT then
            return
        end
        if realm and realm ~= "" then
            name = name .. "-" .. realm
        elseif homeRealm ~= "" then
            name = name .. "-" .. homeRealm
        end

        local guid = plain(UnitGUID(unit), "string")
        local role = plain(UnitGroupRolesAssigned(unit), "string")
        local classFile = plain(select(2, UnitClass(unit)), "string")
        for _, member in ipairs(run.party) do
            if (guid and member.guid == guid) or member.name == name then
                member.guid = guid or member.guid
                member.classFile = classFile or member.classFile
                if role and role ~= "NONE" then
                    member.role = role
                end
                return
            end
        end

        table.insert(run.party, { name = name, guid = guid, role = role, classFile = classFile })
    end

    addUnit("player")
    for index = 1, 4 do
        addUnit("party" .. index)
    end
    log("Party snapshot", "map", run.mapID, "members", #run.party)
end

local function refreshKeystone(run)
    local level, affixes = challenge.GetActiveKeystoneInfo()
    if plain(level, "number") and level > 0 then
        run.level = level
    end
    if (not run.affixes or #run.affixes == 0) and plain(affixes, "table") then
        run.affixes = {}
        for _, id in ipairs(affixes) do
            if plain(id, "number") then
                local name = plain(challenge.GetAffixInfo(id), "string")
                table.insert(run.affixes, { id = id, name = name })
            end
        end
    end
    local ids = {}
    for index, affix in ipairs(run.affixes or {}) do
        ids[index] = affix.id
    end
    log("GetActiveKeystoneInfo", "map", run.mapID, "level", level,
        "affixIDs", table.concat(ids, ","), "rawAffixes", affixes)
end

local function challengeElapsed()
    for _, timerID in ipairs({ GetWorldElapsedTimers() }) do
        if plain(timerID, "number") then
            local _, seconds, timerType = GetWorldElapsedTime(timerID)
            if plain(timerType, "number") == Enum.WorldElapsedTimerTypes.ChallengeMode then
                if issecretvalue(seconds) then
                    log("Challenge timer restricted", "timerID", timerID, "elapsed", seconds)
                end
                return plain(seconds, "number")
            end
        end
    end
end

local function updateProgress(run)
    local rawMapID = challenge.GetActiveChallengeMapID()
    local mapID = plain(rawMapID, "number")
    local instance = instanceMap()
    local challengeActive = challenge.IsChallengeModeActive()
    if not inWorld or instance ~= run.instanceMap or not challengeActive
        or not matchesMap(run, mapID) then
        log("Progress skipped", "startedAt", run.startedAt, "savedMap", run.mapID, "activeMap", rawMapID,
            "savedInstance", run.instanceMap, "instance", instance, "inWorld", inWorld, "challengeActive", challengeActive)
        return false
    end
    if mapID ~= run.mapID then
        setChallengeMap(run, mapID)
    end
    if not run.level or not run.affixes or #run.affixes == 0 then
        refreshKeystone(run)
    end

    local deaths, penalty = challenge.GetDeathCount()
    run.deaths = plain(deaths, "number") or run.deaths
    run.deathPenalty = plain(penalty, "number") or run.deathPenalty

    local now = GetServerTime()
    local elapsed = challengeElapsed()
    run.elapsed = math.max(0, elapsed or ((run.elapsed or 0) + now - (run.lastSeenAt or run.startedAt)))
    run.lastSeenAt = now
    log("Progress checkpoint", "startedAt", run.startedAt, "map", run.mapID, "elapsed", run.elapsed,
        "worldTimer", elapsed, "deaths", deaths, "deathPenalty", penalty)
    return true
end

local function newRun(mapID)
    local run = {
        season = plain(C_MythicPlus.GetCurrentSeason(), "number"),
        character = character,
        characterClass = characterClass,
        startedAt = GetServerTime(),
        instanceMap = instanceMap(),
        party = {},
    }
    setChallengeMap(run, mapID)
    updateParty(run)
    return run
end

local function addCompletionParty(run, members)
    if not plain(members, "table") then
        return
    end
    for _, entry in ipairs(members) do
        if plain(entry, "table") then
            local guid = plain(entry.memberGUID, "string")
            local name = plain(entry.name, "string")
            if name then
                local known
                for _, member in ipairs(run.party) do
                    if (guid and member.guid == guid) or (not member.guid and member.name == name) then
                        member.guid = guid or member.guid
                        known = true
                        break
                    end
                end
                if not known then
                    table.insert(run.party, { guid = guid, name = name })
                end
            end
        end
    end
end

local function saveRun(run, result, reason, endedAt)
    run.result = result
    run.reason = reason
    run.endedAt = endedAt or GetServerTime()
    if activeRun() == run then
        db.active[character] = nil
    end
    if leftGroup == run then
        leftGroup = nil
    end
    table.insert(db.runs, run)
    log("Saved run", "map", run.mapID, "instance", run.instanceMap, "level", run.level,
        "startedAt", run.startedAt, "elapsed", run.elapsed, "result", result, "reason", reason,
        "deaths", run.deaths, "party", #run.party, "affixes", run.affixes and #run.affixes, "historyCount", #db.runs)
    addon.RefreshHistory()
end

local function captureMeter()
    local attempt = pendingMeter
    if not attempt or InCombatLockdown() then
        if attempt then
            log("Final meter read waiting for combat to end", "startedAt", attempt.run.startedAt)
        end
        return
    end
    if instanceMap() ~= attempt.run.instanceMap then
        log("Final meter read lost its instance", "startedAt", attempt.run.startedAt,
            "instance", instanceMap(), "expected", attempt.run.instanceMap)
        pendingMeter = nil
        return
    end
    local stats = addon.ReadRunMeter(attempt.run, attempt.baseline)
    if stats then
        pendingMeter = nil
        attempt.run.meter = stats
        attempt.run.meterMessage = nil
        log("Saved meter stats", "startedAt", attempt.run.startedAt, "damage", stats.damage, "dps", stats.dps, "hps", stats.hps)
        addon.RefreshHistory()
    end
end

local function queueMeter(run)
    if not meterRun or meterRun.run ~= run or instanceMap() ~= run.instanceMap then
        log("Final meter read skipped", "startedAt", run.startedAt, "tracked", meterRun and meterRun.run == run,
            "instance", instanceMap(), "expected", run.instanceMap)
        return
    end
    if not meterRun.baseline then
        run.meterMessage = meterRun.reason or "Damage Meter data was unavailable at key start"
        log("Final meter read skipped", "startedAt", run.startedAt, "reason", run.meterMessage)
        addon.RefreshHistory()
        return
    end
    local attempt = meterRun
    meterRun = nil
    pendingMeter = attempt
    run.meterMessage = "Waiting for final Damage Meter data"
    log("Queued final meter read", "startedAt", run.startedAt)
    addon.RefreshHistory()
    for _, delay in ipairs({ 0.8, 2, 4, 7 }) do
        after(delay, "read final meter", function()
            if pendingMeter == attempt then
                captureMeter()
            end
        end)
    end
    after(10, "final meter timeout", function()
        if pendingMeter == attempt then
            pendingMeter = nil
            run.meterMessage = "Full-run totals could not be read from Damage Meter"
            log("Final meter read timed out", "startedAt", run.startedAt)
            addon.RefreshHistory()
        end
    end)
end

local function stopMeterCapture(reason)
    if pendingMeter then
        log("Cancelled final meter read", "startedAt", pendingMeter.run.startedAt, "reason", reason)
        pendingMeter.run.meterMessage = reason
        pendingMeter = nil
        addon.RefreshHistory()
    end
end

local function abandon(reason, useLastSeen, canCaptureMeter)
    local run = activeRun()
    if not run then
        return
    end
    if not useLastSeen and not updateProgress(run) then
        local elapsed = challengeElapsed()
        local fallback = (run.elapsed or 0) + GetServerTime() - (run.lastSeenAt or run.startedAt)
        run.elapsed = math.max(0, elapsed or fallback)
    end
    saveRun(run, "Abandoned", reason, useLastSeen and run.lastSeenAt or nil)
    if canCaptureMeter then
        queueMeter(run)
    end
    meterRun = nil
end

local function startRun(eventMap)
    if not character or not plain(eventMap, "number") or eventMap <= 0 then
        log("Key start ignored", "eventMap", eventMap, "characterReady", character ~= nil)
        return
    end
    local mapID = challengeMapFor(eventMap) or eventMap
    stopMeterCapture("A new key started before the meter could be read")
    abandon("Another key started", true, false)
    local run = newRun(mapID)
    db.active[character] = run
    leftGroup = nil
    run.elapsed = 0
    run.lastSeenAt = run.startedAt
    refreshKeystone(run)
    updateProgress(run)
    log("Tracking new key", "eventMap", eventMap, "map", mapID, "instance", run.instanceMap, "startedAt", run.startedAt)
    local attempt = { run = run, baseline = addon.ReadMeterSnapshot("key start") }
    meterRun = attempt
    after(0.25, "retry meter baseline", function()
        if meterRun == attempt and not attempt.startedCombat and not attempt.baseline then
            attempt.baseline = addon.ReadMeterSnapshot("key start retry")
        end
    end)
end

local function completeRun()
    local rawInfo = challenge.GetChallengeCompletionInfo()
    local info = plain(rawInfo, "table")
    if not info or not character then
        log("Completion ignored", "completionInfo", rawInfo, "characterReady", character ~= nil)
        return
    end

    local mapID = plain(info.mapChallengeModeID, "number")
    local level = plain(info.level, "number")
    local onTime = plain(info.onTime, "boolean")
    log("GetChallengeCompletionInfo", "map", info.mapChallengeModeID, "level", info.level,
        "onTime", info.onTime, "timeMs", info.time)
    if not mapID or mapID <= 0 or not level or level <= 0 or onTime == nil then
        return
    end

    local now = GetServerTime()
    local run = activeRun()
    if not run and lastCompletion and now - lastCompletion < 5 then
        log("Duplicate completion ignored", "map", mapID, "level", level, "secondsSinceCompletion", now - lastCompletion)
        return
    end
    if run and not matchesMap(run, mapID) then
        abandon("Another key finished", true, false)
        run = nil
    end
    if not run then
        run = newRun(mapID)
    end
    setChallengeMap(run, mapID)

    local elapsed = plain(info.time, "number")
    if elapsed and elapsed > 0 then
        run.elapsed = elapsed / 1000
        if activeRun() ~= run then
            run.startedAt = now - math.floor(run.elapsed)
        end
    end
    run.level = level

    local deaths, penalty = challenge.GetDeathCount()
    -- Some clients clear the counter before firing the completion event.
    deaths = plain(deaths, "number")
    penalty = plain(penalty, "number")
    if deaths then
        run.deaths = math.max(run.deaths or 0, deaths)
    end
    if penalty then
        run.deathPenalty = math.max(run.deathPenalty or 0, penalty)
    end
    addCompletionParty(run, info.members)

    lastCompletion = now
    saveRun(run, onTime and "Timed" or "Overtime")
    queueMeter(run)
    meterRun = nil
end

local function reconcile()
    if not character or not inWorld then
        return
    end
    local run = activeRun()
    local mapID = challenge.IsChallengeModeActive() and plain(challenge.GetActiveChallengeMapID(), "number")
    log("Reconcile active key", "map", mapID, "savedMap", run and run.mapID,
        "instance", instanceMap(), "grouped", IsInGroup())
    if mapID and mapID > 0 then
        local _, _, _, _, _, expectedMap = challenge.GetMapUIInfo(mapID)
        if plain(expectedMap, "number") and instanceMap() ~= expectedMap then
            return
        end
        local elapsed = challengeElapsed()
        local level = plain(challenge.GetActiveKeystoneInfo(), "number")
        if run and (not matchesMap(run, mapID) or (run.level and level and level > 0 and run.level ~= level)
            or (elapsed and run.elapsed and elapsed + 10 < run.elapsed)) then
            abandon("Another key started", true, false)
            run = nil
        end
        if not run then
            if not elapsed or elapsed <= 0 or (lastCompletion and GetServerTime() - lastCompletion < 5) then
                return
            end
            run = newRun(mapID)
            run.elapsed = elapsed
            run.startedAt = run.startedAt - math.floor(elapsed)
            db.active[character] = run
        end
        refreshKeystone(run)
        updateProgress(run)
    elseif run and (leftGroup == run or not IsInGroup()) then
        abandon("Left the group", true, false)
    end
end

local events = CreateFrame("Frame")
for _, event in ipairs({
    "ADDON_LOADED", "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "PLAYER_LEAVING_WORLD",
    "CHALLENGE_MODE_START", "CHALLENGE_MODE_COMPLETED", "CHALLENGE_MODE_RESET",
    "CHALLENGE_MODE_DEATH_COUNT_UPDATED", "INSTANCE_ABANDON_VOTE_FINISHED",
    "GROUP_ROSTER_UPDATE", "GROUP_LEFT", "DAMAGE_METER_RESET",
    "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
}) do
    events:RegisterEvent(event)
end

local function toggleHistory()
    addon.RunLogged("toggle key history", function()
        addon.ToggleHistory(db.runs, db.historyWindow)
    end)
end

local function onEvent(event, argument)
    local run = activeRun()
    if run or pendingMeter or event == "CHALLENGE_MODE_START" or event == "CHALLENGE_MODE_COMPLETED"
        or event == "CHALLENGE_MODE_RESET" or event == "PLAYER_ENTERING_WORLD" then
        log(event, "argument", argument, "activeMap", run and run.mapID, "startedAt", run and run.startedAt)
    end
    if event == "ADDON_LOADED" and argument == addonName then
        SlashikKeyCountDB = SlashikKeyCountDB or {}
        db = SlashikKeyCountDB
        db.runs = db.runs or {}
        db.active = db.active or {}
        db.historyWindow = db.historyWindow or {}
        addon.InitializeDebugLog(db)
        local version, build, _, interface = GetBuildInfo()
        log("Addon loaded", "addonVersion", C_AddOns.GetAddOnMetadata(addonName, "Version"),
            "wow", version, "build", build, "interface", interface, "warbandRuns", #db.runs)
        mergeLegacyDuplicate()
        SLASH_SLASHIKKEYCOUNT1 = "/skc"
        SlashCmdList.SLASHIKKEYCOUNT = toggleHistory
    elseif event == "PLAYER_LOGIN" then
        character = UnitName("player") .. "-" .. GetNormalizedRealmName()
        characterClass = plain(select(2, UnitClass("player")), "string")
        log("Warband character login", "class", characterClass, "historyCount", #db.runs, "hasActiveRun", activeRun() ~= nil)
        for _, record in ipairs(db.runs) do
            if record.character == character and not record.characterClass then
                record.characterClass = characterClass
            end
        end
        local currentRun = activeRun()
        if currentRun and not currentRun.characterClass then
            currentRun.characterClass = characterClass
        end
        C_Timer.NewTicker(5, function()
            addon.RunLogged("progress ticker", function()
                local attempt = activeRun()
                if attempt and inWorld and instanceMap() == attempt.instanceMap then
                    updateProgress(attempt)
                end
            end)
        end)
        addon.CreateMinimapButton(toggleHistory)
    elseif event == "PLAYER_ENTERING_WORLD" then
        inWorld = true
        after(1, "reconcile active key", reconcile)
    elseif event == "PLAYER_LEAVING_WORLD" then
        if run then
            updateProgress(run)
        end
        inWorld = nil
        if meterRun then
            meterRun.baseline = nil
            meterRun.reason = "Left the dungeon while the meter was tracking"
        end
        stopMeterCapture("Left the dungeon before the meter could be read")
    elseif event == "CHALLENGE_MODE_START" then
        startRun(argument)
    elseif event == "CHALLENGE_MODE_COMPLETED" then
        completeRun()
    elseif event == "CHALLENGE_MODE_RESET" and run and matchesMap(run, plain(argument, "number")) then
        abandon("Dungeon reset", instanceMap() ~= run.instanceMap, true)
    elseif event == "INSTANCE_ABANDON_VOTE_FINISHED" and run and plain(argument, "boolean") == true then
        abandon("Abandon vote passed", false, true)
    elseif event == "CHALLENGE_MODE_DEATH_COUNT_UPDATED" and run then
        updateProgress(run)
    elseif event == "GROUP_ROSTER_UPDATE" and run and updateProgress(run) then
        if IsInGroup() then
            leftGroup = nil
        end
        updateParty(run)
    elseif event == "GROUP_LEFT" and run then
        leftGroup = run
        after(3, "confirm group departure", function()
            if activeRun() == run and not IsInGroup() then
                if not updateProgress(run) then
                    abandon("Left the group", true, false)
                end
            end
        end)
    elseif event == "DAMAGE_METER_RESET" then
        if meterRun then
            local attempt = meterRun
            attempt.baseline = nil
            if attempt.startedCombat then
                attempt.reason = "Damage Meter was reset after combat started"
            else
                after(0, "read meter after start reset", function()
                    if meterRun == attempt and not attempt.startedCombat then
                        attempt.baseline = addon.ReadMeterSnapshot("key start reset")
                    end
                end)
            end
        end
        stopMeterCapture("Damage Meter was reset before its final totals could be read")
    elseif event == "PLAYER_REGEN_DISABLED" then
        if meterRun then
            meterRun.startedCombat = true
        end
        stopMeterCapture("New combat started before the meter could be read")
    elseif event == "PLAYER_REGEN_ENABLED" and pendingMeter then
        local attempt = pendingMeter
        after(0.2, "read meter after combat", function()
            if pendingMeter == attempt then
                captureMeter()
            end
        end)
    end
end

events:SetScript("OnEvent", function(_, event, argument)
    addon.RunLogged(event, function()
        onEvent(event, argument)
    end)
end)

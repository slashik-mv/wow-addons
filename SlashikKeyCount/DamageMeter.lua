local _, addon = ...

function addon.ReadPlain(value, expectedType)
    if issecretvalue(value) or type(value) ~= expectedType then
        return nil
    end
    return value
end

local plain = addon.ReadPlain
local log = addon.Log

local function readOverall(meterType, phase)
    local ok, session = pcall(C_DamageMeter.GetCombatSessionFromType, Enum.DamageMeterSessionType.Overall, meterType)
    if not ok then
        log("GetCombatSessionFromType failed", "phase", phase, "type", meterType, "error", session)
        return nil
    end
    session = ok and plain(session, "table")
    local rawTotal, rawSources
    if session then
        rawTotal, rawSources = session.totalAmount, session.combatSources
    end
    local total = plain(rawTotal, "number")
    local sources = plain(rawSources, "table")
    log("GetCombatSessionFromType", "phase", phase, "type", meterType, "total", rawTotal,
        "duration", session and session.durationSeconds, "sourceCount", sources and #sources or rawSources)
    if meterType == Enum.DamageMeterType.Deaths then
        -- The Deaths meter lists one source per death, with zero damage amounts.
        total = sources and #sources
    end
    if not total or (total ~= 0 and not sources) then
        return nil
    end

    local snapshot = { total = total, duration = plain(session.durationSeconds, "number"), sources = {} }
    for index, source in ipairs(sources or {}) do
        if not plain(source, "table") then
            log("Meter source unreadable", "phase", phase, "type", meterType, "row", index, "value", source)
            return nil
        end
        local amount = plain(source.totalAmount, "number")
        local rate = plain(source.amountPerSecond, "number")
        if not rate and amount and snapshot.duration and snapshot.duration > 0 then
            rate = amount / snapshot.duration
        end
        table.insert(snapshot.sources, {
            guid = plain(source.sourceGUID, "string"),
            name = plain(source.name, "string"),
            isPlayer = plain(source.isLocalPlayer, "boolean"),
            amount = amount,
            rate = rate,
        })
    end
    return snapshot
end

function addon.ReadMeterSnapshot(phase)
    if not C_DamageMeter or InCombatLockdown() then
        log("Meter snapshot skipped", "phase", phase, "meterAPI", C_DamageMeter ~= nil, "inCombat", InCombatLockdown())
        return nil
    end
    local available, reason = C_DamageMeter.IsDamageMeterAvailable()
    if plain(available, "boolean") ~= true then
        log("IsDamageMeterAvailable", "phase", phase, "available", available, "reason", reason)
        return nil
    end
    local types = Enum.DamageMeterType
    local damage = readOverall(types.DamageDone, phase)
    local healing = readOverall(types.HealingDone, phase)
    if damage and healing then
        return {
            damage = damage,
            healing = healing,
            interrupts = types.Interrupts and readOverall(types.Interrupts, phase),
            dispels = types.Dispels and readOverall(types.Dispels, phase),
            deaths = types.Deaths and readOverall(types.Deaths, phase),
        }
    end
end

local function memberLookup(run)
    local members = {}
    local function addKey(key, index)
        if key and key ~= "" then
            if members[key] == nil then
                members[key] = index
            elseif members[key] ~= index then
                members[key] = false
            end
        end
    end
    for index, member in ipairs(run.party) do
        addKey(member.guid, index)
        addKey(member.name, index)
        addKey(member.name:match("^[^-]+"), index)
        if member.name == run.character then
            addKey("local player", index)
        end
    end
    return members
end

local function sourceMember(source, members)
    if source.isPlayer then
        return members["local player"]
    end
    return (source.guid and members[source.guid]) or (source.name and members[source.name])
end

local function countDeaths(run, before, after, members, stats)
    if not before or not after then
        log("Death meter unavailable", "baseline", before ~= nil, "final", after ~= nil)
        return nil
    end

    local function countRows(snapshot, phase)
        local counts = {}
        for index in ipairs(stats) do
            counts[index] = 0
        end
        local unmatched = 0
        for row, source in ipairs(snapshot.sources) do
            local index = sourceMember(source, members)
            if index then
                counts[index] = counts[index] + 1
            else
                unmatched = unmatched + 1
                log("Unmatched death entry", "phase", phase, "row", row, "name", source.name,
                    "guid", source.guid, "isPlayer", source.isPlayer)
            end
        end
        return counts, unmatched
    end

    local initial, unmatchedBefore = countRows(before, "baseline")
    local final, unmatchedAfter = countRows(after, "final")
    local valid = unmatchedBefore == 0 and unmatchedAfter == 0
    for index, member in ipairs(run.party) do
        local deaths = final[index] - initial[index]
        log("Meter deaths", "player", member.name, "baseline", initial[index],
            "final", final[index], "deaths", deaths)
        if deaths < 0 then
            valid = false
            log("Death count decreased", "player", member.name)
        end
    end
    if not valid then
        log("Death breakdown skipped", "unmatchedBaseline", unmatchedBefore, "unmatchedFinal", unmatchedAfter)
        return nil
    end
    for index, memberStats in ipairs(stats) do
        memberStats.deaths = final[index] - initial[index]
    end
    return after.total - before.total
end

local function compareMetric(before, after, members, stats, amountKey, rateKey, sampleSeconds)
    if not before or not after then
        return nil
    end
    local total = after.total - before.total
    if total < 0 then
        log("Meter total went backwards", "metric", amountKey, "baseline", before.total, "final", after.total)
        return nil
    end

    local prior = {}
    local canMatchPrior = true
    if before.total > 0 then
        for _, source in ipairs(before.sources) do
            local index = sourceMember(source, members)
            if index then
                if prior[index] or not source.amount then
                    canMatchPrior = false
                else
                    prior[index] = source.amount
                end
            elseif not source.guid and not source.name then
                canMatchPrior = false
            end
        end
    end

    local matched = {}
    local rateTotal, unmatched = 0, false
    for row, source in ipairs(after.sources) do
        local index = sourceMember(source, members)
        log("Meter source", "metric", amountKey, "row", row, "partySlot", index,
            "baseline", index and prior[index], "amount", source.amount, "rate", source.rate)
        if index and not matched[index] and canMatchPrior and source.amount then
            local amount = source.amount - (prior[index] or 0)
            if amount >= 0 then
                stats[index][amountKey] = amount
                if rateKey then
                    stats[index][rateKey] = sampleSeconds and amount / sampleSeconds or source.rate
                end
            end
        elseif index then
            stats[index][amountKey] = nil
            if rateKey then
                stats[index][rateKey] = nil
            end
        end
        if index then
            matched[index] = true
        end

        if source.rate then
            rateTotal = rateTotal + source.rate
        else
            unmatched = true
        end
    end

    if not rateKey then
        local knownTotal = 0
        for _, memberStats in ipairs(stats) do
            knownTotal = knownTotal + (memberStats[amountKey] or 0)
        end
        if canMatchPrior and knownTotal == total then
            -- A member without a source row has zero only if the captured rows explain the full change.
            for index, memberStats in ipairs(stats) do
                if not matched[index] and not prior[index] then
                    memberStats[amountKey] = 0
                end
            end
        end
        return total
    end

    if sampleSeconds then
        rateTotal = total / sampleSeconds
    elseif unmatched then
        rateTotal = after.duration and after.duration > 0 and total / after.duration or nil
    end
    return total, rateTotal
end

function addon.ReadRunMeter(run, baseline)
    local current = addon.ReadMeterSnapshot("final")
    if not current then
        return nil
    end

    local hadEarlierPulls = baseline.damage.total > 0 or baseline.healing.total > 0
    local sampleSeconds
    if hadEarlierPulls then
        sampleSeconds = run.endedAt - run.startedAt
        if sampleSeconds <= 0 then
            return nil
        end
    end

    local members = memberLookup(run)
    local stats = {}
    for index in ipairs(run.party) do
        stats[index] = {}
    end
    local damage, dps = compareMetric(baseline.damage, current.damage, members, stats, "damage", "dps", sampleSeconds)
    local healing, hps = compareMetric(baseline.healing, current.healing, members, stats, "healing", "hps", sampleSeconds)
    local interrupts = compareMetric(baseline.interrupts, current.interrupts, members, stats, "interrupts")
    local dispels = compareMetric(baseline.dispels, current.dispels, members, stats, "dispels")
    local deaths = countDeaths(run, baseline.deaths, current.deaths, members, stats)
    log("Meter comparison", "map", run.mapID, "startedAt", run.startedAt, "baselineDamage", baseline.damage.total,
        "baselineHealing", baseline.healing.total, "damage", damage, "healing", healing, "dps", dps, "hps", hps,
        "interrupts", interrupts, "dispels", dispels, "deaths", deaths, "deathRows", current.deaths and current.deaths.total,
        "baselineDeathRows", baseline.deaths and baseline.deaths.total, "partyDeaths", run.deaths, "runSeconds", sampleSeconds)
    if not damage or damage <= 0 or not healing then
        return nil
    end

    return { damage = damage, dps = dps, hps = hps, deaths = deaths, members = stats, runAverage = hadEarlierPulls }
end

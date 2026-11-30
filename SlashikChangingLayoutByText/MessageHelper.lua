local _, addon = ...

local function GetGroupMessageChannel()
    if IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then
        return "INSTANCE_CHAT"
    end
    return "PARTY"
end

local function SendRandomMessage(messages, channel)
    if messages and #messages > 0 then
        SendChatMessage(messages[math.random(#messages)], channel or GetGroupMessageChannel())
    end
end

local function MergeMessages(first, second)
    local messages = {}
    for _, message in ipairs(first or {}) do
        messages[#messages + 1] = message
    end
    for _, message in ipairs(second or {}) do
        messages[#messages + 1] = message
    end
    return messages
end

-- The source lists are loaded before this helper, so combine them only once.
local tankMessages = MergeMessages(addon.GeneralMessages, addon.TankMessages)
local healerMessages = MergeMessages(addon.GeneralMessages, addon.HealerMessages)

local function GetRoleMessages()
    local specialization = C_SpecializationInfo
    if not specialization or not specialization.IsInitialized
        or not specialization.GetSpecialization or not specialization.GetSpecializationInfo
        or not specialization.IsInitialized() then
        return addon.GeneralMessages
    end

    local index = specialization.GetSpecialization()
    if not index then return addon.GeneralMessages end

    local _, _, _, _, role = specialization.GetSpecializationInfo(index)
    if role == "TANK" then
        return tankMessages
    elseif role == "HEALER" then
        return healerMessages
    end
    return addon.GeneralMessages
end

local function SendRandomPullMessage(channel)
    SendRandomMessage(GetRoleMessages(), channel)
end

local function IsInMythicDungeonParty()
    if not IsInGroup() or IsInRaid() then
        return false
    end

    local inInstance, instanceType = IsInInstance()
    local _, _, difficultyID = GetInstanceInfo()
    -- Before a key starts, the dungeon uses Mythic difficulty (23).
    return inInstance and instanceType == "party" and difficultyID == 23
end

local function OnPlayerCountdownStarted()
    if addon.GetSettings().autoPullMessages and IsInMythicDungeonParty() then
        SendRandomPullMessage()
    end
end

local function StartPullCountdown(seconds)
    -- Preserve the explicit /l countdown greeting when automatic messages are off.
    -- Otherwise, let the Mythic dungeon event send it to avoid duplicates.
    if not addon.GetSettings().autoPullMessages or not IsInMythicDungeonParty() then
        SendRandomPullMessage()
    end
    C_PartyInfo.DoCountdown(seconds)
end

addon.SendRandomPullMessage = SendRandomPullMessage
addon.StartPullCountdown = StartPullCountdown
addon.OnPlayerCountdownStarted = OnPlayerCountdownStarted

addon.SendRandomMessage = SendRandomMessage

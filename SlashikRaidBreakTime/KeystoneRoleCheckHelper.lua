-- Follow the native LFD role-check confirmation path, only for premade Mythic+.
-- Unavailable APIs, unknown activities and rejected confirmations stay manual.
local events = CreateFrame("Frame")
local generation = 0

local function signupMessage(activity)
    local ok, name = pcall(function()
        local fullName = activity.fullName
        if issecretvalue and issecretvalue(fullName) then return end
        if type(fullName) == "string" and fullName ~= "" then return fullName end
    end)
    -- GetRoleCheckInfo identifies the activity, not the listing being applied to.
    -- Other pending applications cannot reliably supply this group's name.
    return string.format("▶ ▶ ▶ Signed up for: %s", ok and name or "Unknown")
end

local function acceptRoleCheck()
    if not isRaidBreakModuleEnabled("keystones")
        or getSettings().autoAcceptMythicPlusRoleCheck ~= true
        or not IsInGroup(LE_PARTY_CATEGORY_HOME) or IsInRaid(LE_PARTY_CATEGORY_HOME)
        or UnitIsGroupLeader("player", LE_PARTY_CATEGORY_HOME)
        or not LFDRoleCheckPopup or not LFDRoleCheckPopup:IsShown() then return end

    if not (C_LFGList and C_LFGList.GetRoleCheckInfo and C_LFGList.GetActivityInfoTable
        and GetLFGRoleUpdate and GetSpecialization and GetSpecializationRole
        and GetLFGInviteRoleAvailability and GetLFGRoles and SetLFGRoles
        and CompleteLFGRoleCheck and LFDPopupCheckRoleSelectionValid
        and StaticPopupSpecial_Hide) then return end

    local inProgress, _, _, _, _, isBG = GetLFGRoleUpdate()
    if not inProgress or isBG then return end
    local isLFGList, activityID = C_LFGList.GetRoleCheckInfo()
    if not isLFGList or not activityID then return end
    local activity = C_LFGList.GetActivityInfoTable(activityID)
    if not activity or activity.isMythicPlusActivity ~= true then return end

    local spec = GetSpecialization()
    local role = spec and GetSpecializationRole(spec)
    local button = role == "TANK" and LFDRoleCheckPopupRoleButtonTank
        or role == "HEALER" and LFDRoleCheckPopupRoleButtonHealer
        or role == "DAMAGER" and LFDRoleCheckPopupRoleButtonDPS
    if not button or not button:IsEnabled()
        or not GetLFGInviteRoleAvailability(button:GetID()) then return end
    local tank, healer, dps = role == "TANK", role == "HEALER", role == "DAMAGER"
    if not LFDPopupCheckRoleSelectionValid(tank, healer, dps) then return end

    local leader, oldTank, oldHealer, oldDps = GetLFGRoles()
    local notification = signupMessage(activity)
    local ok, accepted = pcall(function()
        SetLFGRoles(leader, tank, healer, dps)
        return CompleteLFGRoleCheck(true)
    end)
    if ok and accepted then
        StaticPopupSpecial_Hide(LFDRoleCheckPopup)
        pcall(print, notification)
    else
        -- Restore saved queue preferences; leave the native popup available.
        pcall(SetLFGRoles, leader, oldTank, oldHealer, oldDps)
    end
end

events:RegisterEvent("LFG_ROLE_CHECK_SHOW")
events:RegisterEvent("LFG_ROLE_CHECK_HIDE")
events:SetScript("OnEvent", function(_, event)
    generation = generation + 1
    if event ~= "LFG_ROLE_CHECK_SHOW" or not (C_Timer and C_Timer.After) then return end
    local pending = generation
    -- Blizzard's event handler must finish showing and initializing its popup.
    C_Timer.After(0, function()
        if pending == generation then pcall(acceptRoleCheck) end
    end)
end)

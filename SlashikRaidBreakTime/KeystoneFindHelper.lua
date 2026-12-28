local function message(text)
    print("SlashikRaidBreakTime: " .. text)
end

local findRequest = 0
local hookedFrame

function canFindKeystoneGroup()
    return isRaidBreakModuleEnabled("keystones") and not InCombatLockdown()
        and not IsInRaid() and (not IsInGroup() or UnitIsGroupLeader("player"))
        and C_LFGList and C_LFGList.HasActiveEntryInfo and not C_LFGList.HasActiveEntryInfo()
end

local function findActivity(mapID)
    local name, _, _, _, _, instanceID = C_ChallengeMode.GetMapUIInfo(mapID)
    if not name then return end
    local exact, named = {}, {}
    for _, id in ipairs(C_LFGList.GetAvailableActivities(2, nil, 0) or {}) do
        local info = C_LFGList.GetActivityInfoTable(id)
        if info and info.categoryID == 2 and info.isMythicPlusActivity then
            if instanceID and info.mapID == instanceID then exact[#exact + 1] = id end
            if info.fullName == name or info.shortName == name then named[#named + 1] = id end
        end
    end
    -- Ambiguous or unavailable activities remain a manual selection.
    local matches = #exact > 0 and exact or named
    if #matches == 1 then return matches[1] end
end

function findKeystoneGroup(mapID, level, owner)
    -- A later click supersedes any preparation still waiting for the UI to show.
    findRequest = findRequest + 1
    local request = findRequest
    if not canFindKeystoneGroup() then
        message("Find requires a party leader (or solo), outside combat, with no active listing.")
        return
    end
    if type(mapID) ~= "number" or mapID <= 0 or type(level) ~= "number" or level <= 0 then return end
    if not (C_LFGList.GetAvailableActivities and C_LFGList.GetActivityInfoTable) then
        message("Premade group activities are unavailable. Open Group Finder manually.")
        return
    end
    if C_AddOns and C_AddOns.LoadAddOn then C_AddOns.LoadAddOn("Blizzard_GroupFinder") end
    local relaxed = Enum and Enum.LFGEntryGeneralPlaystyle and Enum.LFGEntryGeneralPlaystyle.FunRelaxed
    if not (LFGListFrame and LFGListFrame.EntryCreation
        and PVEFrame_ShowFrame and LFGListEntryCreation_Show and LFGListEntryCreation_Select
        and LFGListEntryCreation_ClearAutoCreateMode
        and LFGListEntryCreation_OnPlayStyleSelectedInternal and relaxed
        and C_Timer and C_Timer.After) then
        message("Group Finder controls are unavailable. Open Start a Group manually.")
        return
    end
    -- Resolve guards again after loading Blizzard's UI; never edit a live listing.
    if not canFindKeystoneGroup() then return end
    local frame = LFGListFrame
    local panel = frame.EntryCreation
    if hookedFrame ~= frame then
        frame:HookScript("OnHide", function() findRequest = findRequest + 1 end)
        hookedFrame = frame
    end
    local ok = pcall(function()
        PVEFrame_ShowFrame("GroupFinderFrame", LFGListPVEStub)
    end)
    if not ok then
        message("Could not prepare the listing. Review Start a Group manually.")
        return
    end
    local stage = "activity lookup"
    local function prepare()
        return pcall(function()
            local activityID = findActivity(mapID)
            if not activityID then error("No unique Mythic+ activity") end
            local activityInfo = C_LFGList.GetActivityInfoTable(activityID)
            local groupID = activityInfo and activityInfo.groupFinderActivityGroupID
            if C_LFGList.GetOwnedKeystoneActivityAndGroupAndLevel then
                local ownedActivity, ownedGroup = C_LFGList.GetOwnedKeystoneActivityAndGroupAndLevel()
                if ownedActivity ~= activityID then
                    ownedActivity, ownedGroup = C_LFGList.GetOwnedKeystoneActivityAndGroupAndLevel(true)
                end
                if ownedActivity == activityID and ownedGroup then groupID = ownedGroup end
            end
            local function hasTitle()
                return panel.Name and panel.Name.GetText and (panel.Name:GetText() or ""):find("%S")
            end
            stage = "opening entry form"
            if type(frame.baseFilters) ~= "number" then error("Group Finder filters unavailable") end
            LFGListEntryCreation_ClearAutoCreateMode(panel)
            -- Open the form directly, even if the category button/handler is unavailable.
            -- Matching the parent's filters keeps Blizzard's validity check from closing it.
            local preserveTitle = panel.selectedActivity == activityID and panel.baseFilters == frame.baseFilters
                and hasTitle() and LFGListFrame_SetActivePanel
            if preserveTitle then
                -- Show/Select can replace an existing title, even for the same activity.
                LFGListFrame_SetActivePanel(frame, panel)
            else
                LFGListEntryCreation_Show(panel, frame.baseFilters, 2, 0)
                stage = "activity selection"
                -- Show already selects the owned key through Blizzard's SetEditMode flow.
                if panel.selectedActivity ~= activityID or panel.selectedGroup ~= groupID then
                    LFGListEntryCreation_Select(panel, 0, 2, groupID, activityID)
                end
            end
            if panel.selectedActivity ~= activityID then error("Activity selection failed") end
            stage = "Relaxed selection"
            LFGListEntryCreation_OnPlayStyleSelectedInternal(panel, relaxed)
            if not preserveTitle and LFGListEntryCreation_SetTitleFromActivityInfo then
                LFGListEntryCreation_SetTitleFromActivityInfo(panel)
            end
            local dropdown = panel.PlayStyleDropdown
            if not dropdown or not dropdown.GenerateMenu then error("Playstyle unavailable") end
            dropdown:GenerateMenu()
            if dropdown.Update then dropdown:Update() end

            -- Only presentation repair is deferred; native title generation stays in the click.
            C_Timer.After(0, function()
                if request ~= findRequest or not canFindKeystoneGroup() or not frame:IsVisible() then return end
                local verified = pcall(function()
                    if frame.activePanel ~= panel and LFGListFrame_SetActivePanel then
                        LFGListFrame_SetActivePanel(frame, panel)
                        dropdown:GenerateMenu()
                        if dropdown.Update then dropdown:Update() end
                    end
                    assert(frame.activePanel == panel and panel:IsVisible())
                    assert(panel.baseFilters == frame.baseFilters and panel.selectedActivity == activityID)
                    assert(panel.generalPlaystyle == relaxed and dropdown:IsVisible())
                    local _, _, selections = dropdown:CollectSelectionData()
                    assert(selections and #selections == 1)
                    assert(MenuUtil.GetElementText(selections[1]) == GetGeneralPlaystyleString(relaxed))
                    if dropdown.GetText then assert(dropdown:GetText() == GetGeneralPlaystyleString(relaxed)) end
                end)
                if not verified then
                    message("Could not verify the listing. Review Start a Group and select Relaxed manually.")
                elseif not hasTitle() then
                    message(string.format("Enter a title for the +%d key, then click List Group.", level))
                end
            end)
        end)
    end
    -- SetEntryTitle is restricted. Try Blizzard's normal flow during the hardware click,
    -- before a timer loses that context; defer preparation only when first-show data is missing.
    local prepared = prepare()
    if prepared then return end
    C_Timer.After(0, function()
        if request ~= findRequest or not canFindKeystoneGroup() or not frame:IsVisible() then return end
        prepared = prepare()
        if not prepared then
            message("Could not prepare the listing (" .. stage .. "). Review Start a Group manually.")
        end
    end)
end

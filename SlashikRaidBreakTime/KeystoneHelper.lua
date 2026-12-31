-- Shared keystone protocol used by DBM, BigWigs and this addon.
local addonName = ...
local function isKeyCountInstalled()
    if not C_AddOns then return false end
    if C_AddOns.DoesAddOnExist then
        local ok, exists = pcall(C_AddOns.DoesAddOnExist, "SlashikKeyCount")
        return ok and exists == true
    end
    if C_AddOns.GetAddOnInfo then
        local ok, name = pcall(C_AddOns.GetAddOnInfo, "SlashikKeyCount")
        return ok and name == "SlashikKeyCount"
    end
    return false
end

function createKeystoneHelper(openGuildKeys)
    local helper = {}
    local keyRoll = createKeystoneRollHelper()
    local libKeystone = LibStub("LibKeystone")
    local window
    local showAfterCombat = false
    local results = {}
    local nextRequestAt = 0
    local rosterSignature
    local refreshTimer

    local function cancelPendingRefresh()
        if refreshTimer then
            refreshTimer:Cancel()
            refreshTimer = nil
        end
    end

    local function fullName(unit)
        local name, realm = UnitFullName(unit)
        if not name then return nil end
        realm = (realm and realm ~= "") and realm or GetNormalizedRealmName()
        -- Realm information can be unavailable while loading or changing zones.
        if not realm or realm == "" then return nil end
        return name .. "-" .. realm
    end

    local function partyMembers()
        local members = {}
        local playerName = fullName("player")
        local complete = playerName ~= nil
        if playerName then members[1] = { unit = "player", name = playerName } end
        if not IsInRaid() then
            for i = 1, GetNumSubgroupMembers() do
                local unit = "party" .. i
                local name = fullName(unit)
                if name then members[#members + 1] = { unit = unit, name = name } end
                if not name then complete = false end
            end
        end
        return members, complete
    end

    local function groupChannel()
        if IsInRaid() then return nil end
        if IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then return "INSTANCE_CHAT" end
        if IsInGroup() then return "PARTY" end
    end

    local function updateRoster()
        local names, present = {}, {}
        local members, complete = partyMembers()
        -- Do not discard cached keys just because a unit's name is still loading.
        if not complete then return false end
        for _, member in ipairs(members) do
            if member.name then
                names[#names + 1] = member.name
                present[member.name] = true
            end
        end
        -- Unit order and leader changes do not change party membership.
        table.sort(names)
        local signature = (groupChannel() or "SOLO") .. ":" .. table.concat(names, ";")
        if signature == rosterSignature then return false end
        rosterSignature = signature
        keyRoll.cancel()
        -- Keep keys for remaining members while removing departed members' data.
        for name in pairs(results) do
            if not present[name] then results[name] = nil end
        end
        return true
    end

    local function scheduleRefresh()
        cancelPendingRefresh()
        refreshTimer = C_Timer.NewTimer(math.max(2, nextRequestAt - GetTime()), function()
            refreshTimer = nil
            if window and window:IsShown() then helper:refresh() end
        end)
    end

    local function ownKey()
        local mapID = C_MythicPlus.GetOwnedKeystoneChallengeMapID()
        local level = C_MythicPlus.GetOwnedKeystoneLevel()
        if mapID and level and mapID > 0 and level > 0 then return mapID, level end
        return 0, 0
    end

    local function render()
        if not isRaidBreakModuleEnabled("keystones") then return end
        if not window or not window.initialized or not window:IsShown() or InCombatLockdown() then return end
        local members = partyMembers()
        window.layout:apply(#members)
        for i, row in ipairs(window.rows) do
            local member = members[i]
            local memberKey = member and results[member.name]
            row.teleport:SetShown(member ~= nil and not window.compact)
            updateDungeonTeleportButton(row.teleport, memberKey and memberKey.mapID)
            row.member = member
            row.post:SetShown(member ~= nil and not window.compact)
            row.post:Disable()
            row.go:SetShown(member ~= nil and not window.compact)
            row.go:Disable()
            row.find:SetShown(member ~= nil and not window.compact)
            row.find:Disable()
            row.name:SetText(member and (window.compact and Ambiguate(member.name, "short") or member.name) or "")
            -- Reset reused rows before applying the current party member's class color.
            row.name:SetTextColor(1, 1, 1)
            if member then
                local _, className = UnitClass(member.unit)
                local color = className and RAID_CLASS_COLORS[className]
                if color then
                    row.name:SetTextColor(color.r, color.g, color.b)
                end
            end
            local text = ""
            if member then
                local key = results[member.name]
                if not UnitIsConnected(member.unit) then
                    text = "Offline"
                elseif not key then
                    text = "Unknown"
                elseif key.mapID == 0 then
                    text = "No keystone"
                else
                    local dungeon = C_ChallengeMode.GetMapUIInfo(key.mapID)
                    text = string.format("+%d  %s", key.level, dungeon or ("Dungeon " .. key.mapID))
                    if dungeon then
                        row.post:Enable()
                        if IsInGroup() and not IsInRaid() then row.go:Enable() end
                        if key.level > 0 and canFindKeystoneGroup() then row.find:Enable() end
                    end
                end
            end
            row.key:SetText(text)
        end
        window.hint:SetText(IsInRaid() and "Party only — showing your own key." or "Sharing: SRBT, DBM & BigWigs.")
    end

    -- Only display current party members. LibKeystone shortens same-realm names,
    -- so resolve its callbacks back to the full names used by our rows.
    libKeystone.Register(helper, function(level, mapID, _, sender, channel)
        if not isRaidBreakModuleEnabled("keystones") then return end
        if channel ~= "PARTY" or IsInRaid() then return end
        if type(level) ~= "number" or type(mapID) ~= "number" then return end
        if level < 0 or level > 1000 or mapID < 0 or mapID > 100000 then return end
        if (mapID == 0) ~= (level == 0) then return end
        for _, member in ipairs(partyMembers()) do
            if member.name and (sender == member.name or sender == Ambiguate(member.name, "none")) then
                results[member.name] = { mapID = mapID, level = level }
                render()
                return
            end
        end
    end)

    function helper:refresh()
        if not isRaidBreakModuleEnabled("keystones") then return end
        if GetTime() < nextRequestAt then
            if not refreshTimer then scheduleRefresh() end
            return
        end
        cancelPendingRefresh()
        updateRoster()
        nextRequestAt = GetTime() + 2
        local mapID, level = ownKey()
        local playerName = fullName("player")
        if playerName then results[playerName] = { mapID = mapID, level = level } end
        local _, complete = partyMembers()
        if not complete then scheduleRefresh() end
        render()
        -- LibKeystone handles requests, replies and network throttling itself.
        if not IsInRaid() then libKeystone.Request("PARTY") end
    end

    function helper:toggle()
        -- Reuse the deferred open path while secure controls are combat-locked.
        if InCombatLockdown() then self:show(); return end
        if window and window:IsShown() then
            showAfterCombat = false
            window:Hide()
        else
            self:show()
        end
    end

    function helper:show()
        if not isRaidBreakModuleEnabled("keystones") then return end
        if InCombatLockdown() then
            showAfterCombat = true
            print("SlashikRaidBreakTime: The keystone window will open after combat.")
            return
        end
        if not window then
            window = CreateFrame("Frame", "SlashikRaidBreakTimeKeystoneFrame", UIParent, "BackdropTemplate")
            window:Hide()
            window:SetSize(940, 255)
            -- Secure spell buttons protect their parent: hide it safely during combat.
            RegisterStateDriver(window, "visibility", "[combat] hide;")
            window:SetClampedToScreen(true)
            window.compact = SlashikRaidBreakTimeDB and SlashikRaidBreakTimeDB.compactKeystones == true or false
            window.layout = createKeystoneLayoutHelper(window)
            window.layout:restorePosition()
            window:SetFrameStrata("HIGH")
            window:SetBackdrop({ bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark" })
            window:SetBackdropColor(0, 0, 0, 0.95)
            window:SetMovable(true)
            window:EnableMouse(true)
            window:RegisterForDrag("LeftButton")
            window:SetScript("OnDragStart", function(self)
                if not InCombatLockdown() then self:StartMoving() end
            end)
            window:SetScript("OnDragStop", function(self)
                self:StopMovingOrSizing()
                window.layout:savePosition()
            end)
            window:SetScript("OnHide", cancelPendingRefresh)
            table.insert(UISpecialFrames, "SlashikRaidBreakTimeKeystoneFrame")
            local title = window:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
            title:SetPoint("TOPLEFT", 59, -8)
            title:SetText("Party Keystones")
            window.title = title
            local addonIcon = window:CreateTexture(nil, "ARTWORK")
            addonIcon:SetPoint("TOPLEFT", 17, -6)
            addonIcon:SetSize(33, 33)
            addonIcon:SetTexture("Interface\\AddOns\\" .. addonName .. "\\addonIcon")
            local versionLabel = window:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            versionLabel:SetPoint("TOPLEFT", 60, -29)
            versionLabel:SetFont(STANDARD_TEXT_FONT, 8, "")
            versionLabel:SetTextColor(0.7, 0.7, 0.7)
            versionLabel:SetText("Version:")
            local version = window:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            version:SetPoint("LEFT", versionLabel, "LEFT", versionLabel:GetStringWidth() + 4, 0)
            version:SetText(C_AddOns.GetAddOnMetadata(addonName, "Version") or "—")
            version:SetTextColor(0.7, 0.7, 0.7)
            if not version:SetFont("Fonts\\2002B.TTF", 8, "") then
                version:SetFont(STANDARD_TEXT_FONT, 8, "OUTLINE")
            end
            local guildKeys = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
            guildKeys:SetSize(100, 24)
            -- Anchor to the frame, keeping clear of secure buttons' anchor chains.
            guildKeys:SetPoint("TOPLEFT", 59 + title:GetStringWidth() + 16, -15)
            guildKeys:SetText("Guild Keys")
            guildKeys:SetScript("OnClick", function()
                if openGuildKeys then openGuildKeys() end
            end)
            local keyCount
            if isKeyCountInstalled() then
                keyCount = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
                keyCount:SetSize(110, 24)
                keyCount:SetPoint("TOPLEFT", 59 + title:GetStringWidth() + 16 + 100 + 8, -15)
                keyCount:SetText("Keys Statistics")
                keyCount:SetScript("OnClick", function()
                    local handler = SlashCmdList and SlashCmdList.SLASHIKKEYCOUNT
                    if type(handler) ~= "function" then
                        print("SlashikRaidBreakTime: SlashikKeyCount is disabled or unavailable. Enable it in AddOns and reload to use /skc.")
                        return
                    end
                    local ok = pcall(handler, "")
                    if not ok then
                        print("SlashikRaidBreakTime: SlashikKeyCount could not open. Check its addon errors and try /skc.")
                    end
                end)
            end
            local reminder = window:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            reminder:SetText("Don't forget: in a world where you can be anything, be kind.")
            -- Fit on the title line, ending at the Teleport column's right edge (726 + 82).
            local reminderLeft = 59 + title:GetStringWidth() + 16 + 100 + 12
            if keyCount then reminderLeft = reminderLeft + keyCount:GetWidth() + 8 end
            local reminderWidth = 808 - reminderLeft
            local font, fontSize, fontFlags = reminder:GetFont()
            local textWidth = reminder:GetStringWidth()
            if textWidth > reminderWidth then
                reminder:SetFont(font, fontSize * reminderWidth / textWidth, fontFlags)
            end
            reminder:SetPoint("LEFT", window, "TOPLEFT", reminderLeft, -27)
            reminder:SetSize(reminderWidth, 24)
            reminder:SetJustifyH("RIGHT")
            reminder:SetWordWrap(false)
            local close = CreateFrame("Button", nil, window, "UIPanelCloseButton")
            close:SetPoint("TOPRIGHT", -4, -4)
            window.rows = {}
            for i = 1, 5 do
                local row = {}
                row.name = window:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
                row.name:SetPoint("TOPLEFT", 18, -52 - (i - 1) * 28)
                row.name:SetSize(240, 24)
                row.name:SetJustifyH("LEFT")
                row.key = window:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
                row.key:SetPoint("TOPLEFT", 270, -52 - (i - 1) * 28)
                row.key:SetSize(200, 24)
                row.key:SetJustifyH("LEFT")
                row.post = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
                row.post:SetSize(90, 22)
                row.post:SetPoint("LEFT", row.key, "RIGHT", 8, 0)
                row.post:SetText("Guild Post")
                row.post:SetScript("OnClick", function()
                    -- Resolve the current row again so roster changes cannot post an old key.
                    local member = row.member
                    if not member or fullName(member.unit) ~= member.name or not UnitIsConnected(member.unit) then return end
                    local key = results[member.name]
                    if key then postKeystoneToGuild(key.mapID, key.level, member.name) end
                end)
                row.go = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
                row.go:SetSize(74, 22)
                row.go:SetPoint("LEFT", row.post, "RIGHT", 6, 0)
                row.go:SetText("Let's Go")
                row.go:SetScript("OnClick", function()
                    if keyRoll:isPending() then return end
                    local member = row.member
                    if not member or fullName(member.unit) ~= member.name then return end
                    local key = results[member.name]
                    if key then announceKeystoneToParty(member.name, key.mapID, key.level) end
                end)
                row.teleport = createDungeonTeleportButton(window, i)
                row.find = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
                row.find:SetSize(64, 22)
                -- Keep the secure teleport's anchor chain independent of this button.
                row.find:SetPoint("TOPLEFT", window, "TOPLEFT", 654, -53 - (i - 1) * 28)
                row.find:SetText("LFG")
                row.find:SetScript("OnClick", function()
                    local member = row.member
                    if not member or fullName(member.unit) ~= member.name or not UnitIsConnected(member.unit) then return end
                    local key = results[member.name]
                    if key then findKeystoneGroup(key.mapID, key.level, member.name) end
                end)
                window.rows[i] = row
            end
            window.hint = window:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
            window.hint:SetPoint("BOTTOMLEFT", 18, 26)
            window.hint:SetSize(250, 14)
            window.hint:SetJustifyV("MIDDLE")
            window.hint:SetJustifyH("LEFT")
            local refresh = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
            refresh:SetSize(100, 26)
            refresh:SetPoint("BOTTOMRIGHT", -18, 20)
            refresh:SetText("Refresh")
            refresh:SetScript("OnClick", function() helper:refresh() end)

            local roll = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
            roll:SetSize(100, 26)
            roll:SetPoint("RIGHT", refresh, "LEFT", -8, 0)
            roll:SetText("Roll")
            roll:SetScript("OnClick", function()
                if not IsInGroup() or IsInRaid() then
                    print("SlashikRaidBreakTime: Join a party to roll for the next key.")
                    return
                end
                local keys = {}
                if not canAnnounceKeystoneToParty() then
                    print("SlashikRaidBreakTime: Please wait a few seconds before rolling another key.")
                    return
                end
                for _, member in ipairs(partyMembers()) do
                    local key = results[member.name]
                    if key and key.mapID > 0 and key.level > 0 and UnitIsConnected(member.unit)
                        and C_ChallengeMode.GetMapUIInfo(key.mapID) then
                        keys[#keys + 1] = { owner = member.name, unit = member.unit, mapID = key.mapID, level = key.level }
                    end
                end
                keyRoll:start(keys, function(chosen)
                    local current = results[chosen.owner]
                    if fullName(chosen.unit) ~= chosen.owner or not current
                        or current.mapID ~= chosen.mapID or current.level ~= chosen.level then
                        print("SlashikRaidBreakTime: The selected key changed. Refresh and roll again.")
                        return
                    end
                    announceKeystoneToParty(chosen.owner, chosen.mapID, chosen.level)
                end)
            end)

            window.autoOpen = CreateFrame("CheckButton", nil, window, "UICheckButtonTemplate")
            window.autoOpen:SetSize(24, 24)
            window.autoOpen:SetPoint("RIGHT", roll, "LEFT", -210, 0)
            local autoOpenLabel = window:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            autoOpenLabel:SetPoint("LEFT", window.autoOpen, "RIGHT", 2, 0)
            autoOpenLabel:SetText("Open when Mythic+ finishes")
            window.autoOpen:SetScript("OnClick", function(self)
                -- Keep this window preference separate from the break-timer settings.
                SlashikRaidBreakTimeDB = SlashikRaidBreakTimeDB or {}
                SlashikRaidBreakTimeDB.autoOpenKeystones = self:GetChecked() == true
                refreshRaidBreakAddonSettings()
            end)

            window.autoAcceptRoles = CreateFrame("CheckButton", nil, window, "UICheckButtonTemplate")
            window.autoAcceptRoles:SetSize(24, 24)
            window.autoAcceptRoles:SetPoint("BOTTOMLEFT", 154, 21)
            local autoAcceptLabel = window:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            autoAcceptLabel:SetPoint("LEFT", window.autoAcceptRoles, "RIGHT", 2, 0)
            autoAcceptLabel:SetWidth(210)
            autoAcceptLabel:SetJustifyH("LEFT")
            autoAcceptLabel:SetText("Auto-accept Mythic+ roles")
            window.autoAcceptRoles.label = autoAcceptLabel
            window.autoAcceptRoles:SetScript("OnClick", function(self)
                if isRaidBreakModuleEnabled("keystones") then
                    getSettings().autoAcceptMythicPlusRoleCheck = self:GetChecked() == true
                end
                refreshRaidBreakAddonSettings()
            end)

            -- Keep the decorative keystone in its own column above Refresh.
            window.keystoneArt = window:CreateTexture(nil, "ARTWORK")
            window.keystoneArt:SetSize(96, 96)
            window.keystoneArt:SetPoint("BOTTOM", refresh, "TOP", 0, 12)
            window.keystoneArt:SetTexture("Interface\\AddOns\\SlashikRaidBreakTime\\keystoneIcon.tga")

            window.keystoneCaption = window:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            local fontPath, fontSize, fontFlags = window.keystoneCaption:GetFont()
            window.keystoneCaption:SetFont(fontPath, fontSize * 2, fontFlags)
            window.keystoneCaption:SetPoint("BOTTOM", window.keystoneArt, "TOP", 0, 6)
            window.keystoneCaption:SetWidth(100)
            window.keystoneCaption:SetJustifyH("CENTER")
            window.keystoneCaption:SetText("Never stop pushing!")
            window.refresh = refresh
            window.normalOnly = { guildKeys, reminder, roll, window.hint, window.autoOpen,
                autoOpenLabel, window.autoAcceptRoles, autoAcceptLabel, window.keystoneArt, window.keystoneCaption,
                addonIcon, versionLabel, version }
            if keyCount then table.insert(window.normalOnly, keyCount) end
            window.modeButton = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
            window.modeButton:SetSize(90, 26)
            window.modeButton:SetPoint("BOTTOMLEFT", 18, 20)
            -- Leave the existing footer controls untouched in normal mode.
            window.hint:ClearAllPoints()
            window.hint:SetPoint("BOTTOMLEFT", 18, 3)
            window.modeButton:SetScript("OnClick", function()
                if InCombatLockdown() then return end
                window:StopMovingOrSizing()
                window.layout:savePosition()
                window.compact = not window.compact
                SlashikRaidBreakTimeDB.compactKeystones = window.compact
                render()
                window.layout:restorePosition()
            end)
            window.initialized = true
        end
        window.layout:apply(#partyMembers())
        window.autoOpen:SetChecked(SlashikRaidBreakTimeDB and SlashikRaidBreakTimeDB.autoOpenKeystones == true)
        refreshRaidBreakAddonSettings()
        window:Show()
        self:refresh()
        render()
    end

    local events = CreateFrame("Frame")
    events:RegisterEvent("PLAYER_LOGIN")
    events:RegisterEvent("PLAYER_ENTERING_WORLD")
    events:RegisterEvent("UNIT_NAME_UPDATE")
    events:RegisterEvent("GROUP_ROSTER_UPDATE")
    events:RegisterEvent("BAG_UPDATE_DELAYED")
    events:RegisterEvent("CHALLENGE_MODE_COMPLETED")
    events:RegisterEvent("PLAYER_REGEN_ENABLED")
    events:RegisterEvent("SPELLS_CHANGED")
    events:RegisterEvent("SPELL_UPDATE_COOLDOWN")
    events:SetScript("OnEvent", function(_, event)
        if not isRaidBreakModuleEnabled("keystones") then return end
        if event == "PLAYER_LOGIN" then
            updateRoster()
        elseif event == "PLAYER_REGEN_ENABLED" then
            if showAfterCombat then
                showAfterCombat = false
                helper:show()
            else
                render()
            end
        elseif event == "SPELLS_CHANGED" or event == "SPELL_UPDATE_COOLDOWN" then
            render()
        elseif event == "CHALLENGE_MODE_COMPLETED" then
            if SlashikRaidBreakTimeDB and SlashikRaidBreakTimeDB.autoOpenKeystones == true then
                helper:show()
            end
        elseif event == "GROUP_ROSTER_UPDATE" or event == "PLAYER_ENTERING_WORLD" or event == "UNIT_NAME_UPDATE" then
            local changed = updateRoster()
            if (changed or event ~= "GROUP_ROSTER_UPDATE") and window and window:IsShown() then
                scheduleRefresh()
            end
            render()
        elseif event == "BAG_UPDATE_DELAYED" then
            local mapID, level = ownKey()
            local playerName = fullName("player")
            if playerName then results[playerName] = { mapID = mapID, level = level } end
            render()
        end
    end)

    registerRaidBreakModuleListener("keystones", function(enabled)
        cancelPendingRefresh()
        keyRoll.cancel()
        showAfterCombat = false
        if not enabled and window then window:Hide() end
        if enabled then updateRoster() end
    end)
    return helper
end

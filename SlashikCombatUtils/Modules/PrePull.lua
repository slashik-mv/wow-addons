local _, addon = ...
local module = { title = "Pre-pull", description = "Mythic+ countdown and clickable pre-pull macro." }
addon:RegisterModule("prePull", module)

local function eligible()
    local _, instance, difficulty = GetInstanceInfo()
    return instance == "party" and (difficulty == 23 or difficulty == 8)
        and C_ChallengeMode and C_ChallengeMode.IsChallengeModeActive() == false
end

function module:PlaySound(choice)
    if choice == "None" then return end
    local media = LibStub and LibStub("LibSharedMedia-3.0", true)
    local function play(name)
        local path = media and media:Fetch("sound", name, true)
        return path and PlaySoundFile(path, "Master")
    end
    if choice == "Alarm" then
        if play("Alarm") then return end
        if SOUNDKIT.ALARM_CLOCK_WARNING_3 and PlaySound(SOUNDKIT.ALARM_CLOCK_WARNING_3, "Master") then return end
    end
    if not play("Warning Siren") and SOUNDKIT.RAID_WARNING then
        PlaySound(SOUNDKIT.RAID_WARNING, "Master")
    end
end

function module:SyncButton()
    if InCombatLockdown() then return end
    if self.preview and self.preview:IsShown() then self:Layout(self.preview) end
    if not self.button then return end
    local button = self.button
    if not self.expires then
        button:Hide()
        button:SetAttribute("macro", nil)
        button:SetAttribute("type1", nil)
        return
    end
    local config = addon:GetSettings().prePull
    local index = GetMacroIndexByName(config.macro)
    local _, icon
    if index and index > 0 then _, icon = GetMacroInfo(index) end
    local valid = index and index > 0
    button:SetAttribute("macro", valid and index or nil)
    button:SetAttribute("type1", valid and "macro" or nil)
    self:Layout(button, icon)
    button:Show()
end

function module:Layout(frame, icon)
    local config = addon:GetSettings().prePull
    if frame == self.preview then
        local index = GetMacroIndexByName(config.macro)
        if index and index > 0 then icon = select(2, GetMacroInfo(index)) end
    end
    frame:ClearAllPoints()
    frame:SetPoint("TOP", UIParent, "CENTER", config.x, config.y)
    frame.icon:SetTexture(icon or 134400)
    frame.icon:SetSize(config.iconSize, config.iconSize)
    frame.icon:ClearAllPoints()
    frame.icon:SetPoint("TOP", frame.text, "BOTTOM", 0, -config.spacing)
    frame:SetSize(math.max(360, config.iconSize), 64 + config.spacing + config.iconSize)
end

function module:Stop()
    self:StopPreview()
    self.expires = nil
    self.events:SetScript("OnUpdate", nil)
    if self.text then self.text:Hide(); self.icon:Hide() end
    self:SyncButton()
end

function module:Tick()
    local remaining = self.expires - GetTime()
    if remaining <= 0 or not eligible() then self:Stop(); return end
    local value = math.max(0, math.ceil(remaining - 2))
    if value == self.lastValue then return end
    self.lastValue = value
    if self.text then self.text:SetText("Pre pull " .. value) end
    if value == 0 and not self.sounded then
        self.sounded = true
        self:PlaySound(addon:GetSettings().prePull.sound)
    end
end

function module:Start(seconds)
    self:Stop()
    if (issecretvalue and issecretvalue(seconds)) or type(seconds) ~= "number"
        or seconds <= 0 or not eligible() then return end
    self.expires = GetTime() + seconds
    self.lastValue, self.sounded = nil, false
    self:SyncButton()
    if self.text then self.text:Show(); self.icon:Show() end
    self.events:SetScript("OnUpdate", function() self:Tick() end)
    self:Tick()
end

function module:Enable()
    if self.enabled then return end
    self.enabled = true
    if not self.events then
        self.events = CreateFrame("Frame")
        self.events:SetScript("OnEvent", function(_, event, _, seconds)
            if event == "PLAYER_REGEN_ENABLED" then
                if not self.enabled then self:Disable(); return end
                self:CreateButton()
                self:SyncButton()
                if self.expires then
                    self.text:Show()
                    self.icon:Show()
                    self.lastValue = nil
                    self:Tick()
                end
            elseif event == "START_PLAYER_COUNTDOWN" then
                self:Start(seconds)
            elseif event == "PLAYER_REGEN_DISABLED" then
                self:StopPreview()
            elseif event == "UPDATE_MACROS" then
                self:SyncButton()
            else
                self:Stop()
            end
        end)
    end
    self:CreateButton()
    for _, event in ipairs({"START_PLAYER_COUNTDOWN", "CANCEL_PLAYER_COUNTDOWN", "CHALLENGE_MODE_START",
        "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "PLAYER_REGEN_DISABLED", "UPDATE_MACROS", "PLAYER_REGEN_ENABLED"}) do
        self.events:RegisterEvent(event)
    end
end

function module:Disable()
    self.enabled = false
    if not self.events then return end
    self.events:UnregisterAllEvents()
    self:Stop()
    if InCombatLockdown() then self.events:RegisterEvent("PLAYER_REGEN_ENABLED") end
end

function module:CreateButton()
    if not self.button and not InCombatLockdown() then
        local button = CreateFrame("Button", "SlashikCombatUtilsPrePull", UIParent, "SecureActionButtonTemplate")
        self.button = button
        button:SetFrameStrata("HIGH")
        button:RegisterForClicks("LeftButtonDown", "LeftButtonUp")
        button:Hide()
        self.text = button:CreateFontString(nil, "OVERLAY")
        self.text:SetFont(STANDARD_TEXT_FONT, 48, "OUTLINE")
        self.text:SetTextColor(1, 0.85, 0)
        self.text:SetPoint("TOP")
        self.text:SetHeight(64)
        self.icon = button:CreateTexture(nil, "ARTWORK")
        button.text, button.icon = self.text, self.icon
    end
end


function module:StopPreview()
    if not self.preview then return end
    self.preview:SetScript("OnUpdate", nil)
    self.preview.coordinates:Hide()
    self.preview:StopMovingOrSizing()
    self.preview:Hide()
end

function module:StartPreview()
    if not self.enabled or not addon:CanEdit() or self.expires then return end
    if not self.preview then
        local frame = CreateFrame("Frame", nil, UIParent)
        self.preview = frame
        frame:SetFrameStrata("HIGH")
        frame:SetMovable(true)
        frame:SetClampedToScreen(true)
        frame:EnableMouse(true)
        frame:RegisterForDrag("LeftButton")
        frame.text = frame:CreateFontString(nil, "OVERLAY")
        frame.text:SetFont(STANDARD_TEXT_FONT, 48, "OUTLINE")
        frame.text:SetTextColor(1, 0.85, 0)
        frame.text:SetPoint("TOP")
        frame.text:SetHeight(64)
        frame.text:SetText("Pre pull 8")
        frame.icon = frame:CreateTexture(nil, "ARTWORK")
        frame.coordinates = frame:CreateFontString(nil, "OVERLAY")
        frame.coordinates:SetFont(STANDARD_TEXT_FONT, 18, "OUTLINE")
        frame.coordinates:SetPoint("TOP", frame.icon, "BOTTOM", 0, -8)
        frame.coordinates:Hide()

        local function position()
            local x, y = frame:GetCenter()
            local cx, cy = UIParent:GetCenter()
            if not (x and y and cx and cy) then return end
            return math.floor(x - cx + 0.5), math.floor(y - cy + frame:GetHeight()/2 + 0.5)
        end
        local function showCoordinates()
            local x, y = position()
            if x then frame.coordinates:SetText(("X: %d    Y: %d"):format(x, y)) end
        end
        frame:SetScript("OnDragStart", function()
            frame:StartMoving()
            showCoordinates()
            frame.coordinates:Show()
            frame:SetScript("OnUpdate", showCoordinates)
        end)
        frame:SetScript("OnDragStop", function()
            frame:SetScript("OnUpdate", nil)
            frame.coordinates:Hide()
            frame:StopMovingOrSizing()
            local x, y = position()
            if x and addon:CanEdit() then
                local config = addon:GetSettings().prePull
                config.x, config.y = x, y
                self:Layout(frame)
                if self.RefreshCoordinates then self:RefreshCoordinates() end
            end
        end)
    end
    self:Layout(self.preview)
    self.preview:Show()
end

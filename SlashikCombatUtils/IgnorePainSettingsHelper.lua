local _, addon = ...
local module = addon.modules.ignorePain
addon:RegisterModuleSettings("ignorePain", function(panel)
    local note = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    note:SetPoint("TOPLEFT", 8, -94)
    note:SetWidth(510)
    note:SetJustifyH("LEFT")
    note:SetText("Left: Shield Block seconds. Middle: Ignore Pain native count.\nRight: Ignore Pain seconds remaining.\nThe native count may represent shield strength, not the number of casts.\nFor combat values, add both buffs to Blizzard's buff viewer.")
    local combatOnly = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
    combatOnly:SetSize(26,26); combatOnly:SetPoint("TOPLEFT",8,-370)
    combatOnly.label = panel:CreateFontString(nil,"OVERLAY","GameFontHighlight")
    combatOnly.label:SetPoint("LEFT",combatOnly,"RIGHT",4,0); combatOnly.label:SetText("Show only in combat")
    combatOnly.module="ignorePain"; combatOnly.read=function() return addon:GetSettings().ignorePain.combatOnly end
    addon:RegisterSettingsControl(combatOnly)
    combatOnly:SetScript("OnClick",function(self)
        if addon:CanEdit() and module.enabled then addon:GetSettings().ignorePain.combatOnly=self:GetChecked()==true; module:Update() end
        addon:RefreshSettingsWindow()
    end)
    local victory=CreateFrame("CheckButton",nil,panel,"UICheckButtonTemplate")
    victory:SetSize(26,26); victory:SetPoint("TOPLEFT",8,-410)
    victory.label=panel:CreateFontString(nil,"OVERLAY","GameFontHighlight")
    victory.label:SetPoint("LEFT",victory,"RIGHT",4,0)
    victory.label:SetText("Show Impending Victory when ready and usable")
    victory.module="ignorePain"; victory.read=function() return addon:GetSettings().ignorePain.showVictory end
    addon:RegisterSettingsControl(victory)
    victory:SetScript("OnClick",function(self)
        if addon:CanEdit() and module.enabled then addon:GetSettings().ignorePain.showVictory=self:GetChecked()==true; module:Update() end
        addon:RefreshSettingsWindow()
    end)
    local soundNote=panel:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
    soundNote:SetPoint("TOPLEFT",12,-444); soundNote:SetWidth(500); soundNote:SetJustifyH("LEFT")
    soundNote:SetText("Alarm plays when Impending Victory becomes ready and usable.\nRestricted combat readiness can show the icon but cannot trigger sound.")
    for i, field in ipairs({ {"x", "Horizontal position", -10000, 10000}, {"y", "Vertical position", -10000, 10000}, {"scale", "Scale (0.5 to 3)", 0.5, 3} }) do
        local key = field[1]
        local text = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        text:SetPoint("TOPLEFT", 12, -196 - (i - 1) * 36); text:SetText(field[2])
        local box = CreateFrame("EditBox", nil, panel, "InputBoxTemplate")
        box:SetSize(80, 24); box:SetPoint("TOPLEFT", 240, -190 - (i - 1) * 36)
        box:SetAutoFocus(false); box:SetMaxLetters(7)
        box:SetText(tostring(addon:GetSettings().ignorePain[key])); box.module = "ignorePain"
        addon:RegisterSettingsControl(box)
        box:SetScript("OnEnterPressed", function(self)
            local value = tonumber(self:GetText())
            if addon:CanEdit() and module.enabled and value and value >= field[3] and value <= field[4] then
                addon:GetSettings().ignorePain[key] = value; module.frame:ApplyPosition(); module:Update()
            end
            self:SetText(tostring(addon:GetSettings().ignorePain[key])); self:ClearFocus()
        end)
        box:SetScript("OnEscapePressed", function(self) self:SetText(tostring(addon:GetSettings().ignorePain[key])); self:ClearFocus() end)
    end
    for i, text in ipairs({"Preview / Move", "Stop preview"}) do
        local button=CreateFrame("Button",nil,panel,"UIPanelButtonTemplate")
        button:SetSize(150,26); button:SetPoint("TOPLEFT",8+(i-1)*165,-322)
        button:SetText(text); button.module="ignorePain"; addon:RegisterSettingsControl(button)
        button:SetScript("OnClick",function() if i==1 then module:StartPreview() else module:StopPreview() end end)
    end
end)

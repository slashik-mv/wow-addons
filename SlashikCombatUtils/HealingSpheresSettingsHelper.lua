local _, addon = ...
local module = addon.modules.healingSpheres
addon:RegisterModuleSettings("healingSpheres", function(panel)
    local note = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    note:SetPoint("TOPLEFT", 8, -94)
    note:SetWidth(510)
    note:SetJustifyH("LEFT")
    note:SetText("Middle: Healing Spheres, shown only while Expel Harm is ready and usable.\nRight: Expel Harm cooldown. Curves remain visible while it recharges.\nKeep Expel Harm on an action bar for its native sphere count.")
    local combatOnly = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
    combatOnly:SetSize(26,26); combatOnly:SetPoint("TOPLEFT",8,-370)
    combatOnly.label = panel:CreateFontString(nil,"OVERLAY","GameFontHighlight")
    combatOnly.label:SetPoint("LEFT",combatOnly,"RIGHT",4,0); combatOnly.label:SetText("Show only in combat")
    combatOnly.module="healingSpheres"; combatOnly.read=function() return addon:GetSettings().healingSpheres.combatOnly end
    addon:RegisterSettingsControl(combatOnly)
    combatOnly:SetScript("OnClick",function(self)
        if addon:CanEdit() and module.enabled then addon:GetSettings().healingSpheres.combatOnly=self:GetChecked()==true; module:Update() end
        addon:RefreshSettingsWindow()
    end)
    for i, field in ipairs({ {"x", "Horizontal position", -10000, 10000}, {"y", "Vertical position", -10000, 10000}, {"scale", "Scale (0.5 to 3)", 0.5, 3} }) do
        local key = field[1]
        local text = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        text:SetPoint("TOPLEFT", 12, -196 - (i - 1) * 36); text:SetText(field[2])
        local box = CreateFrame("EditBox", nil, panel, "InputBoxTemplate")
        box:SetSize(80, 24); box:SetPoint("TOPLEFT", 240, -190 - (i - 1) * 36)
        box:SetAutoFocus(false); box:SetMaxLetters(7)
        box:SetText(tostring(addon:GetSettings().healingSpheres[key])); box.module = "healingSpheres"
        addon:RegisterSettingsControl(box)
        box:SetScript("OnEnterPressed", function(self)
            local value = tonumber(self:GetText())
            if addon:CanEdit() and module.enabled and value and value >= field[3] and value <= field[4] then
                addon:GetSettings().healingSpheres[key] = value; module.frame:ApplyPosition(); module:Update()
            end
            self:SetText(tostring(addon:GetSettings().healingSpheres[key])); self:ClearFocus()
        end)
        box:SetScript("OnEscapePressed", function(self) self:SetText(tostring(addon:GetSettings().healingSpheres[key])); self:ClearFocus() end)
    end
    for i, text in ipairs({"Preview / Move", "Stop preview"}) do
        local button=CreateFrame("Button",nil,panel,"UIPanelButtonTemplate")
        button:SetSize(150,26); button:SetPoint("TOPLEFT",8+(i-1)*165,-322)
        button:SetText(text); button.module="healingSpheres"; addon:RegisterSettingsControl(button)
        button:SetScript("OnClick",function() if i==1 then module:StartPreview() else module:StopPreview() end end)
    end
end)

local _, addon = ...
local module = addon.modules.holyPaladinCursor
addon:RegisterModuleSettings("holyPaladinCursor", function(panel)
    local function label(value, x, y)
        local fs = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        fs:SetPoint("TOPLEFT", x, y); fs:SetWidth(500); fs:SetJustifyH("LEFT"); fs:SetText(value)
        return fs
    end
    label("Right: Holy Shock, Beacon of Virtue, then Divine Toll when ready and learned.\nReady abilities close gaps while earlier abilities recharge. Infusion, Hand of Divinity and Divine Purpose stay left.\nHorizontal distance keeps procs left and abilities right. Size affects both.", 8, -94)
    for i, option in ipairs({{"showProcs", "Show procs (left)"}, {"showAbilities", "Show abilities (right)"}}) do
        local key = option[1]
        local check = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
        check:SetSize(26, 26); check:SetPoint("TOPLEFT", 8, -150 - (i - 1) * 28)
        check.label = label(option[2], 40, -157 - (i - 1) * 28)
        check.module = "holyPaladinCursor"
        check.read = function() return addon:GetSettings().holyPaladinCursor[key] end
        addon:RegisterSettingsControl(check)
        check:SetScript("OnClick", function(self)
            if addon:CanEdit() and module.enabled then
                addon:GetSettings().holyPaladinCursor[key] = self:GetChecked() == true
                module:SyncInfusion(); module:Update()
            end
            addon:RefreshSettingsWindow()
        end)
    end
    local boxes = {}
    for i, field in ipairs({{"x", "Horizontal cursor distance", -500, 500}, {"y", "Vertical cursor offset", -500, 500}, {"size", "Icon size (20 to 100)", 20, 100}, {"padding", "Icon padding (0 to 100)", 0, 100}}) do
        local key = field[1]
        label(field[2], 12, -227 - (i - 1) * 40)
        local box = CreateFrame("EditBox", nil, panel, "InputBoxTemplate")
        box:SetPoint("TOPLEFT", 250, -220 - (i - 1) * 40); box:SetSize(80, 24); box:SetAutoFocus(false); box:SetMaxLetters(6)
        box.module = "holyPaladinCursor"; addon:RegisterSettingsControl(box); boxes[key] = box
        local function restore() box:SetText(tostring(addon:GetSettings().holyPaladinCursor[key])); box:ClearFocus() end
        box:SetScript("OnEnterPressed", function(self)
            local value = tonumber(self:GetText())
            if addon:CanEdit() and module.enabled and value and value >= field[3] and value <= field[4] then
                addon:GetSettings().holyPaladinCursor[key] = value; module:Update()
            end
            restore()
        end)
        box:SetScript("OnEscapePressed", restore)
    end
    for i, title in ipairs({"Preview", "Stop preview"}) do
        local button = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
        button:SetSize(140, 26); button:SetPoint("TOPLEFT", 12 + (i - 1) * 155, -394); button:SetText(title)
        button.module = "holyPaladinCursor"; addon:RegisterSettingsControl(button)
        button:SetScript("OnClick", function() if i == 1 then module:StartPreview() else module:StopPreview() end end)
    end
    label("Preview ends when settings close or combat starts.\nFor Hand of Divinity in combat, add the buff to Blizzard's buff viewer.", 12, -444)
    panel:SetScript("OnShow", function() for key, box in pairs(boxes) do box:SetText(tostring(addon:GetSettings().holyPaladinCursor[key])) end end)
    for key, box in pairs(boxes) do box:SetText(tostring(addon:GetSettings().holyPaladinCursor[key])) end
end)

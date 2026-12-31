local _, addon = ...
local module = addon.modules.prePull
addon:RegisterModuleSettings("prePull", function(panel)
    local function settings() return addon:GetSettings().prePull end
    local function editable() return module.enabled and addon:CanEdit() end
    local function control(frame)
        frame.module = "prePull"
        addon:RegisterSettingsControl(frame)
        return frame
    end
    local function label(text, x, y)
        local font = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        font:SetPoint("TOPLEFT", x, y)
        font:SetText(text)
        return font
    end
    label("Left-click the countdown or icon to run your saved macro.\nThe sound plays once, two seconds before the pull.", 8, -94)
    label("Macro name", 12, -158)
    local box = control(CreateFrame("EditBox", nil, panel, "InputBoxTemplate"))
    box:SetPoint("TOPLEFT", 160, -152)
    box:SetSize(190, 24)
    box:SetAutoFocus(false)
    box:SetMaxLetters(16)
    local status = label("", 12, -188)
    local function refreshMacro()
        local name = settings().macro
        box:SetText(name)
        local index = GetMacroIndexByName and GetMacroIndexByName(name)
        status:SetText(index and index > 0
            and "Macro found" or "Create this macro in /macro to enable clicking.")
    end
    box:SetScript("OnEnterPressed", function(self)
        local name = self:GetText():match("^%s*(.-)%s*$")
        if editable() and name ~= "" then settings().macro = name; module:SyncButton() end
        refreshMacro()
        self:ClearFocus()
    end)
    box:SetScript("OnEscapePressed", function(self) refreshMacro(); self:ClearFocus() end)
    local sliders = {}
    for i, field in ipairs({{"iconSize", "Icon size", 24, 200}, {"spacing", "Spacing", 0, 100}}) do
        local key = field[1]
        local top = -230 - (i-1)*52
        local caption = label("", 12, top)
        local slider = control(CreateFrame("Slider", nil, panel, "OptionsSliderTemplate"))
        slider:SetPoint("TOPLEFT", 160, top)
        slider:SetSize(240, 16)
        slider:SetMinMaxValues(field[3], field[4])
        slider:SetValueStep(1)
        slider:SetObeyStepOnDrag(true)
        slider:SetScript("OnValueChanged", function(_, value)
            if editable() and not slider.refreshing then
                settings()[key] = math.floor(value + 0.5)
                module:SyncButton()
            end
            caption:SetText(field[2] .. " (" .. settings()[key] .. " px)")
        end)
        sliders[key] = function()
            slider.refreshing = true
            slider:SetValue(settings()[key])
            slider.refreshing = false
            caption:SetText(field[2] .. " (" .. settings()[key] .. " px)")
        end
    end
    local selected = label("", 12, -338)
    local function refreshSound() selected:SetText("Sound: " .. settings().sound) end
    for i, name in ipairs({"Alarm", "Warning Siren", "None"}) do
        local button = control(CreateFrame("Button", nil, panel, "UIPanelButtonTemplate"))
        button:SetSize(135, 26)
        button:SetPoint("TOPLEFT", 12 + (i-1)*145, -365)
        button:SetText(name)
        button:SetScript("OnClick", function()
            if not editable() then return end
            settings().sound = name
            refreshSound()
            module:PlaySound(name)
        end)
    end
    local coords = label("", 12, -445)
    function module:RefreshCoordinates()
        local config = settings()
        coords:SetText(("X: %d    Y: %d"):format(config.x, config.y))
    end
    for i, name in ipairs({"Preview / Move", "Stop preview"}) do
        local button = control(CreateFrame("Button", nil, panel, "UIPanelButtonTemplate"))
        button:SetSize(135, 26)
        button:SetPoint("TOPLEFT", 12+(i-1)*145, -405)
        button:SetText(name)
        button:SetScript("OnClick", function()
            if i == 1 then module:StartPreview() else module:StopPreview() end
        end)
    end
    panel:SetScript("OnHide", function() module:StopPreview() end)
    local function refreshPanel()
        module:RefreshCoordinates()
        refreshMacro()
        refreshSound()
        for _, refresh in pairs(sliders) do refresh() end
    end
    panel:SetScript("OnShow", refreshPanel)
    refreshPanel()
end)

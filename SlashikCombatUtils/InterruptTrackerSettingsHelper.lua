local _, addon = ...
local tracker = addon.modules.interruptTracker
addon:RegisterModuleSettings("interruptTracker", function(panel)
    local function label(text, x, y)
        local font = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        font:SetPoint("TOPLEFT", x, y)
        font:SetWidth(500)
        font:SetJustifyH("LEFT")
        font:SetText(text)
    end
    label("Your icon shows the actual cooldown, ignoring the global cooldown.\nParty timers (~) use successful interrupts from WoW's damage meter.\nMissed kicks and unknown talents can make a party member look ready early.\nEnable before starting the key so the tracker can inspect party talents.\nHold the left mouse button anywhere on the tracker to move it.", 8, -94)
    local boxes = {}
    local function refresh()
        local settings = addon:GetSettings().interruptTracker
        for key, box in pairs(boxes) do box:SetText(tostring(settings[key])) end
    end
    for i, field in ipairs({{"x","Horizontal position"},{"y","Vertical position"},{"scale","Scale (0.5 to 3)"},{"fontSize","Text size (10 to 24)"}}) do
        local key = field[1]
        local top = -190 - (i-1)*36
        label(field[2], 12, top-6)
        local box = CreateFrame("EditBox", nil, panel, "InputBoxTemplate")
        box:SetSize(85, 24)
        box:SetPoint("TOPLEFT", 210, top)
        box:SetAutoFocus(false)
        box.module = "interruptTracker"
        addon:RegisterSettingsControl(box)
        boxes[key] = box
        box:SetScript("OnEnterPressed", function(self)
            local value = tonumber(self:GetText())
            if key == "fontSize" and value and (value < 10 or value > 24 or value % 1 ~= 0) then value = nil end
            if value and addon:CanEdit() and tracker.enabled then
                addon:GetSettings().interruptTracker[key] = value
                tracker:ApplyPosition()
            end
            refresh()
            self:ClearFocus()
        end)
        box:SetScript("OnEscapePressed", function(self) refresh(); self:ClearFocus() end)
    end
    for i, title in ipairs({"Preview / Move", "Stop preview"}) do
        local button = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
        button:SetSize(150, 26)
        button:SetPoint("TOPLEFT", 8+(i-1)*165, -336)
        button:SetText(title)
        button.module = "interruptTracker"
        addon:RegisterSettingsControl(button)
        button:SetScript("OnClick", function()
            if i == 1 then tracker:StartPreview() else tracker:StopPreview() end
        end)
    end
    panel:SetScript("OnShow", refresh)
    panel:SetScript("OnHide", function() tracker:StopPreview() end)
    refresh()
end)

local _,addon=...
local module=addon.modules.resourceOvercap
addon:RegisterModuleSettings("resourceOvercap",function(panel)
    local function settings() return addon:GetSettings().resourceOvercap end
    local function editable() return addon:CanEdit() and module.enabled end
    local function control(frame) frame.module="resourceOvercap"; addon:RegisterSettingsControl(frame); return frame end
    local function label(text,x,y,width)
        local fs=panel:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
        fs:SetPoint("TOPLEFT",x,y); fs:SetWidth(width or 500); fs:SetJustifyH("LEFT"); fs:SetText(text); return fs
    end
    label("Paladin: 5 Holy Power. Druid / Warrior: 100 Rage.\nDemon Hunter: 100 Fury. Death Knight: 100 Runic Power.",8,-94)
    for i,option in ipairs({{"showText","Show text"},{"playSound","Play sound"},{"bounce","Bounce text"}}) do
        local key=option[1]
        local check=control(CreateFrame("CheckButton",nil,panel,"UICheckButtonTemplate"))
        check:SetSize(26,26); check:SetPoint("TOPLEFT",8+(i-1)*165,-135)
        check.label=label(option[2],40+(i-1)*165,-142,120)
        check.read=function() return settings()[key] end
        check:SetScript("OnClick",function(self) if editable() then settings()[key]=self:GetChecked()==true; module:Update() end; addon:RefreshSettingsWindow() end)
    end
    label("Warning text",12,-181)
    local text=control(CreateFrame("EditBox",nil,panel,"InputBoxTemplate"))
    text:SetPoint("TOPLEFT",115,-174); text:SetSize(350,24); text:SetAutoFocus(false); text:SetMaxLetters(120)
    local function saveText(self)
        if editable() then
            local value=self:GetText():match("^%s*(.-)%s*$")
            settings().text=value~="" and value or "Overcapping resources"; module:Update()
        end
        self:SetText(settings().text)
    end
    text:SetScript("OnEnterPressed",function(self) saveText(self); self:ClearFocus() end)
    text:SetScript("OnEditFocusLost",saveText)
    text:SetScript("OnEscapePressed",function(self) self:SetText(settings().text); self:ClearFocus() end)
    local boxes={}
    for i,field in ipairs({{"x","X",-10000,10000},{"y","Y",-10000,10000},{"fontSize","Size",12,72}}) do
        local x=12+(i-1)*165; local key=field[1]
        label(field[2],x,-220,40)
        local box=control(CreateFrame("EditBox",nil,panel,"InputBoxTemplate")); boxes[key]=box
        box:SetPoint("TOPLEFT",x+38,-213); box:SetSize(85,24); box:SetAutoFocus(false); box:SetMaxLetters(7)
        box:SetScript("OnEnterPressed",function(self)
            local value=tonumber(self:GetText())
            if editable() and value and value>=field[3] and value<=field[4] then settings()[key]=value; module:Update() end
            self:SetText(tostring(settings()[key])); self:ClearFocus()
        end)
        box:SetScript("OnEscapePressed",function(self) self:SetText(tostring(settings()[key])); self:ClearFocus() end)
    end
    local sample=label("Color preview",350,-259,150)
    local function colorSample() sample:SetTextColor(settings().r,settings().g,settings().b) end
    local color=control(CreateFrame("Button",nil,panel,"UIPanelButtonTemplate"))
    color:SetPoint("TOPLEFT",12,-250); color:SetSize(110,25); color:SetText("Text color")
    color:SetScript("OnClick",function()
        if not editable() or not ColorPickerFrame or not ColorPickerFrame.SetupColorPickerAndShow then return end
        local s=settings(); local r,g,b=s.r,s.g,s.b
        local function change()
            if not editable() then return end
            local red,green,blue=ColorPickerFrame:GetColorRGB()
            local current=settings(); current.r,current.g,current.b=red,green,blue
            colorSample(); module:Update()
        end
        ColorPickerFrame:SetupColorPickerAndShow({r=r,g=g,b=b,hasOpacity=false,swatchFunc=change,
            cancelFunc=function() local current=settings(); current.r,current.g,current.b=r,g,b; colorSample(); module:Update() end})
    end)
    for i,title in ipairs({"Preview / Move","Stop preview"}) do
        local button=control(CreateFrame("Button",nil,panel,"UIPanelButtonTemplate"))
        button:SetPoint("TOPLEFT",132+(i-1)*105,-250); button:SetSize(100,25); button:SetText(title)
        button:SetScript("OnClick",function() if i==1 then module:StartPreview() else module:StopPreview() end end)
    end
    local chosen=label("",12,-294)
    local scroll=CreateFrame("ScrollFrame",nil,panel,"UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT",12,-315); scroll:SetSize(440,118)
    local content=CreateFrame("Frame",nil,scroll); content:SetWidth(430); scroll:SetScrollChild(content)
    local rows={}
    local function refreshSounds()
        chosen:SetText("Selected sound: |cffffd100"..settings().soundName.."|r")
        local sounds=module:GetSounds(); content:SetHeight(math.max(1,#sounds*25))
        for i,name in ipairs(sounds) do
            local row=rows[i]
            if not row then
                row=control(CreateFrame("Button",nil,content,"UIPanelButtonTemplate"))
                row:SetPoint("TOPLEFT",0,-(i-1)*25); row:SetSize(420,23)
                row.selection=row:CreateTexture(nil,"OVERLAY",nil,-1)
                row.selection:SetAllPoints(); row.selection:SetColorTexture(0.05,0.65,0.25,0.65)
                row.selectionMarker=row:CreateTexture(nil,"OVERLAY")
                row.selectionMarker:SetSize(5,23); row.selectionMarker:SetPoint("LEFT")
                row.selectionMarker:SetColorTexture(1,0.85,0,1)
                rows[i]=row
            end
            local selected=settings().soundName==name
            row.selection:SetShown(selected); row.selectionMarker:SetShown(selected)
            row:SetText(selected and ("|cffffffff>> SELECTED: "..name.." <<|r") or name); row:Show()
            row:SetScript("OnClick",function() if editable() then settings().soundName=name; refreshSounds(); module:PreviewSound(name) end end)
        end
        for i=#sounds+1,#rows do rows[i]:Hide() end
    end
    local test=control(CreateFrame("Button",nil,panel,"UIPanelButtonTemplate"))
    test:SetPoint("TOPLEFT",12,-445); test:SetSize(110,25); test:SetText("Test sound")
    test:SetScript("OnClick",function() module:PreviewSound() end)
    label("Combat sound works for readable resources such as Holy Power.\nWoW restricts Rage, Fury and Runic Power in combat:\ntext / bouncing still work, but automatic sound cannot trigger.\nPreview ignores the cap; Test sound always plays a sample.",135,-447,380)
    local function refresh()
        text:SetText(settings().text)
        for key,box in pairs(boxes) do box:SetText(tostring(settings()[key])) end
        colorSample(); refreshSounds()
    end
    panel:SetScript("OnShow",refresh)
    panel:SetScript("OnHide",function() text:ClearFocus(); module:StopPreview() end)
    refresh()
end)

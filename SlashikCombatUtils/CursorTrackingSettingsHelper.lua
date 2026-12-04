local _,addon=...
local module=addon.modules.cursorTracking
addon:RegisterModuleSettings("cursorTracking",function(panel)
    local function label(value,x,y,width)
        local fs=panel:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
        fs:SetPoint("TOPLEFT",x,y); fs:SetWidth(width or 510); fs:SetJustifyH("LEFT"); fs:SetText(value); return fs
    end
    local function editable() return addon:CanEdit() and module.enabled end
    local function control(frame) frame.module="cursorTracking"; addon:RegisterSettingsControl(frame); return frame end
    label("Drag icons into the tracking row; drag onto a slot to insert before it.\nClick a catalogue icon to add. Right-click a tracked icon to remove.",8,-90)
    local status=label("",8,-130)
    label("RIGHT OF CURSOR — nearest first (up to 6)",8,-155)
    local target=control(CreateFrame("Button",nil,panel,"BackdropTemplate"))
    target:SetPoint("TOPLEFT",8,-175); target:SetSize(500,55)
    target:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8",edgeFile="Interface\\Buttons\\WHITE8X8",edgeSize=1})
    target:SetBackdropColor(.03,.04,.05,.8); target:SetBackdropBorderColor(.5,.4,.15,1)
    local refresh
    local function drop(before)
        if editable() and module.dragKey then
            local key=module.dragKey; module.dragKey=nil; module:Select(key,before); refresh()
        end
    end
    target:SetScript("OnReceiveDrag",function() drop() end)
    target:SetScript("OnMouseUp",function() if module.dragKey then drop() end end)
    local search=control(CreateFrame("EditBox",nil,panel,"InputBoxTemplate"))
    search:SetPoint("TOPLEFT",15,-240); search:SetSize(220,22); search:SetAutoFocus(false)
    local filter="all"
    for i, choice in ipairs({{"all","All"},{"ability","Abilities"},{"buff","Buffs"}}) do
        local tab=control(CreateFrame("Button",nil,panel,"UIPanelButtonTemplate"))
        tab:SetSize(80,22); tab:SetPoint("TOPLEFT",245+(i-1)*85,-240); tab:SetText(choice[2])
        tab:SetScript("OnClick",function() filter=choice[1]; refresh() end)
    end
    local scroll=CreateFrame("ScrollFrame",nil,panel,"UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT",8,-270); scroll:SetSize(480,95)
    local content=CreateFrame("Frame",nil,scroll); content:SetWidth(470); scroll:SetScrollChild(content)
    local tiles,selected={},{}
    local function tile(parent)
        local button=control(CreateFrame("Button",nil,parent,"BackdropTemplate")); button:SetSize(44,44)
        button.icon=button:CreateTexture(nil,"ARTWORK"); button.icon:SetAllPoints()
        button.border=button:CreateTexture(nil,"OVERLAY"); button.border:SetAllPoints(); button.border:SetColorTexture(1,.8,0,.25); button.border:Hide()
        button:RegisterForDrag("LeftButton"); button:RegisterForClicks("LeftButtonUp","RightButtonUp")
        button:SetScript("OnDragStart",function(self) if editable() then module.dragKey=self.key end end)
        button:SetScript("OnDragStop",function()
            if not module.dragKey then return end
            if MouseIsOver then
                for i, slot in ipairs(selected) do
                    if slot:IsShown() and MouseIsOver(slot) then drop(i); return end
                end
                if MouseIsOver(target) then drop(); return end
            end
            module.dragKey=nil
        end)
        button:SetScript("OnEnter",function(self)
            if GameTooltip then GameTooltip:SetOwner(self,"ANCHOR_RIGHT"); GameTooltip:SetSpellByID(self.entry.spellID); GameTooltip:Show() end
        end)
        button:SetScript("OnLeave",function() if GameTooltip then GameTooltip:Hide() end end)
        return button
    end
    refresh=function()
        local chosen=addon:GetSettings().cursorTracking.selected; local chosenSet={}
        for i,key in ipairs(chosen) do
            chosenSet[key]=true
            local button=selected[i]
            if not button then button=tile(target); selected[i]=button end
            local entry=module:GetEntry(key)
            button.key=key; button.entry=entry or {spellID=0}
            button:SetPoint("TOPLEFT",6+(i-1)*52,-5); button.icon:SetTexture(entry and entry.icon or 134400); button:Show()
            button:SetScript("OnClick",function(_,mouse)
                if mouse=="RightButton" and editable() then module:Remove(i); refresh()
                elseif module.dragKey then drop(i) end
            end)
            button:SetScript("OnReceiveDrag",function() drop(i) end)
        end
        for i=#chosen+1,#selected do selected[i]:Hide() end
        local query=string.lower(search:GetText() or ""); local index=0
        for _,entry in ipairs(module.catalogue or {}) do
            if (filter=="all" or entry.kind==filter) and string.find(string.lower(entry.name),query,1,true) then
                index=index+1; local button=tiles[index]
                if not button then button=tile(content); tiles[index]=button end
                button.key=entry.key; button.entry=entry
                button:SetPoint("TOPLEFT",((index-1)%9)*52,-math.floor((index-1)/9)*52)
                button.icon:SetTexture(entry.icon); button.border:SetShown(chosenSet[entry.key]==true); button:Show()
                button:SetScript("OnClick",function() if module.dragKey then drop() elseif editable() then module:Select(entry.key); refresh() end end)
            end
        end
        for i=index+1,#tiles do tiles[i]:Hide() end
        content:SetHeight(math.max(1,math.ceil(index/9)*52))
        status:SetText(module.catalogueError or (#(module.catalogue or {}).." entries • "..#chosen.." / 6 selected"))
    end
    module.RefreshPage=function() refresh() end
    search:SetScript("OnTextChanged",refresh)
    search:SetScript("OnEscapePressed",function(self) self:ClearFocus() end)
    for i,field in ipairs({{"x","X",0,500},{"y","Y",-500,500},{"size","Size",20,100},{"padding","Gap",0,100}}) do
        local x=12+(i-1)*122
        label(field[2],x,-387,45)
        local box=control(CreateFrame("EditBox",nil,panel,"InputBoxTemplate")); box:SetSize(58,22); box:SetPoint("TOPLEFT",x+38,-380); box:SetAutoFocus(false)
        box:SetText(tostring(addon:GetSettings().cursorTracking[field[1]]))
        box:SetScript("OnEnterPressed",function(self)
            local value=tonumber(self:GetText())
            if editable() and value and value>=field[3] and value<=field[4] then addon:GetSettings().cursorTracking[field[1]]=value; module:Update() end
            self:SetText(tostring(addon:GetSettings().cursorTracking[field[1]])); self:ClearFocus()
        end)
        box:SetScript("OnEscapePressed",function(self) self:ClearFocus() end)
    end
    for i,title in ipairs({"Refresh","Preview","Stop preview"}) do
        local b=control(CreateFrame("Button",nil,panel,"UIPanelButtonTemplate")); b:SetSize(110,24); b:SetPoint("TOPLEFT",8+(i-1)*120,-417); b:SetText(title)
        b:SetScript("OnClick",function()
            if not editable() then return end
            if i==1 then module:RefreshCatalogue(); refresh() elseif i==2 then module:StartPreview() else module:StopPreview() end
        end)
    end
    local counts=control(CreateFrame("CheckButton",nil,panel,"UICheckButtonTemplate"))
    counts:SetSize(26,26); counts:SetPoint("TOPLEFT",375,-417)
    counts.read=function() return addon:GetSettings().cursorTracking.showCounts end
    label("Counts",405,-424,90)
    counts:SetScript("OnClick",function(self) if editable() then addon:GetSettings().cursorTracking.showCounts=self:GetChecked()==true; module:Update() end end)
    label("Abilities: available charges/cooldown (GCD ignored). Buffs: active only.\nFor combat buff tracking, add the buff to Blizzard's buff viewer.\nUnavailable entries stay saved and reappear when your spec supports them.",8,-455)
    panel:SetScript("OnShow",function() module:RefreshCatalogue(); refresh() end)
    panel:SetScript("OnHide",function() module.dragKey=nil; search:ClearFocus(); module:StopPreview() end)
    module:RefreshCatalogue(); refresh()
end)

local _, addon = ...
local module = {title="Cursor Tracking", description="Choose spells and buffs for one row to the right of your cursor."}
addon:RegisterModule("cursorTracking", module)
local function secret(v) return issecretvalue and issecretvalue(v) end
local function publicNumber(v) return not secret(v) and type(v)=="number" end
local function settings() return addon:GetSettings().cursorTracking end
local function alpha(frame, value, yes, no)
    if secret(value) then
        if frame.SetAlphaFromBoolean then frame:SetAlphaFromBoolean(value,yes,no) else frame:SetAlpha(0) end
    elseif type(value)=="boolean" then frame:SetAlpha(value and yes or no)
    else frame:SetAlpha(0) end
end
function module:RefreshCatalogue()
    if InCombatLockdown() then return end
    local catalogue, seen = {}, {}
    local api, categories = C_CooldownViewer, Enum and Enum.CooldownViewerCategory
    self.catalogueError = nil
    if not api or not api.GetCooldownViewerCategorySet or not api.GetCooldownViewerCooldownInfo or not categories then
        self.catalogueError="Cooldown Manager catalogue is unavailable. Enable Blizzard's Cooldown Manager and refresh."
        self.catalogue=self.catalogue or {}; return
    end
    local success=false
    for _, key in ipairs({"Essential","Utility","TrackedBuff","TrackedBar","HiddenActive","HiddenPassive","SpecAgnosticEssential","SpecAgnosticTracked"}) do
        local category=categories[key]
        if publicNumber(category) then
            local ok, ids=pcall(api.GetCooldownViewerCategorySet,category,false)
            if ok and type(ids)=="table" and not secret(ids) then
                success=true
                for _, id in ipairs(ids) do
                    if publicNumber(id) then
                        local good, info=pcall(api.GetCooldownViewerCooldownInfo,id)
                        if good and not secret(info) and type(info)=="table" and not secret(info.isKnown) and info.isKnown~=false and not secret(info.isInvisible) and not info.isInvisible then
                            local spell=info.overrideSpellID or info.spellID
                            if publicNumber(spell) then
                                local buff=key=="TrackedBuff" or key=="TrackedBar" or key=="HiddenPassive"
                                local kind=buff and "buff" or "ability"
                                local token=kind..":"..id
                                if not seen[token] then
                                    local name=C_Spell.GetSpellName and C_Spell.GetSpellName(spell) or tostring(spell)
                                    catalogue[#catalogue+1]={key=token,id=id,spellID=spell,kind=kind,name=name or tostring(spell),icon=C_Spell.GetSpellTexture(spell)}
                                    seen[token]=true
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    table.sort(catalogue,function(a,b) if a.kind~=b.kind then return a.kind<b.kind end; return a.name<b.name end)
    if success then self.catalogue=catalogue else self.catalogueError="Catalogue is not ready. Open Blizzard's Cooldown Manager, then Refresh." end
end
function module:GetEntry(key)
    for _, entry in ipairs(self.catalogue or {}) do if entry.key==key then return entry end end
end
function module:Select(key, before)
    if not addon:CanEdit() or not self.enabled or not self:GetEntry(key) then return end
    local selected=settings().selected
    local old
    for i, value in ipairs(selected) do if value==key then old=i; break end end
    if not old and #selected>=6 then addon:Print("Cursor Tracking supports up to six icons."); return end
    if old then table.remove(selected,old); if before and old<before then before=before-1 end end
    table.insert(selected,math.max(1,math.min(before or (#selected+1),#selected+1)),key)
    self:Rebuild()
end
function module:Remove(index)
    if not addon:CanEdit() or not self.enabled then return end
    table.remove(settings().selected,index); self:Rebuild()
end
function module:Rebuild()
    for _, variants in ipairs(self.variants or {}) do for _, frame in ipairs(variants) do frame:Hide() end end
    self.variants={}
    self.framePool=self.framePool or {}
    for index=1,#settings().selected do
        local variants={}; self.variants[index]=variants
        for mask=0,2^(index-1)-1 do
            local poolKey=index..":"..mask
            local frame=self.framePool[poolKey]
            if not frame then
                frame=CreateFrame("Frame",nil,UIParent)
                frame:SetFrameStrata("MEDIUM"); frame:SetFrameLevel(100); frame:EnableMouse(false)
                local parent=frame
                frame.gates={}; frame.slot=0
                for previous=1,index-1 do
                    local on=math.floor(mask/2^(previous-1))%2==1
                    local gate=CreateFrame("Frame",nil,parent); gate:SetAllPoints(); gate:EnableMouse(false)
                    frame.gates[#frame.gates+1]={frame=gate,on=on}; parent=gate
                    if on then frame.slot=frame.slot+1 end
                end
                frame.active=CreateFrame("Frame",nil,parent); frame.active:SetAllPoints(); frame.active:EnableMouse(false)
                frame.icon=frame.active:CreateTexture(nil,"ARTWORK"); frame.icon:SetAllPoints()
                frame.count=frame.active:CreateFontString(nil,"OVERLAY"); frame.count:SetFont(STANDARD_TEXT_FONT,16,"OUTLINE")
                frame.count:SetPoint("BOTTOMRIGHT",-2,2)
                self.framePool[poolKey]=frame
            end
            frame:Hide(); variants[#variants+1]=frame
        end
    end
    self:Update(); if self.RefreshPage then self:RefreshPage() end
end
function module:FindProcViewer(spellID)
    local display = addon.modules.boneShield
    if not display or not C_CooldownViewer or not C_CooldownViewer.GetCooldownViewerCooldownInfo then return end
    for _, name in ipairs({"BuffIconCooldownViewer", "BuffBarCooldownViewer"}) do
        local viewer = _G[name]
        local pool = viewer and viewer.itemFramePool
        if pool and pool.EnumerateActive then
            for item in pool:EnumerateActive() do
                local id, unit = item.cooldownID, item.auraDataUnit
                if not secret(id) and type(id) == "number" then
                    local ok, info = pcall(C_CooldownViewer.GetCooldownViewerCooldownInfo, id)
                    if ok and display:IsAuraEntry(info, spellID) and
                        ((not secret(unit) and unit == "player") or
                        (secret(unit) and not secret(info.selfAura) and info.selfAura == true)) then
                        return item
                    end
                end
            end
        end
    end
end
function module:ReadState(entry)
    if not entry then return false,"" end
    local spell=entry.spellID
    local ok, info=pcall(C_CooldownViewer.GetCooldownViewerCooldownInfo,entry.id)
    if ok and not secret(info) and type(info)=="table" then
        if not secret(info.isKnown) and info.isKnown==false then return false,"" end
        local override=info.overrideSpellID
        if publicNumber(override) then spell=override elseif publicNumber(info.spellID) then spell=info.spellID end
    else return false,"" end
    local texture=C_Spell.GetSpellTexture(spell)
    if entry.kind=="buff" then
        local item=self:FindProcViewer(spell)
        if item and item.IsActive then
            local active=item:IsActive()
            local found,count=addon.modules.boneShield:ReadViewerCount(item)
            if found then return active,count,texture end
            return active,"",texture
        end
        if not InCombatLockdown() and C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID then
            local good,aura=pcall(C_UnitAuras.GetPlayerAuraBySpellID,spell)
            if good and not secret(aura) then
                if type(aura)=="table" then return true,aura.applications,texture end
                return false,"",texture
            end
        end
        return false,"",texture
    end
    local duration=C_Spell.GetSpellCooldownDuration(spell,true)
    if not duration then return false,"",texture end
    -- Readiness is an opaque native Boolean. General usability is intentionally
    -- separate from cooldown availability; no target or range decisions are made.
    local ready=duration:IsZero()
    local count=""
    if C_Spell.GetSpellCharges then
        local good, charges=pcall(C_Spell.GetSpellCharges,spell)
        if good and not secret(charges) and type(charges)=="table" then
            local value=charges.currentCharges
            if secret(value) then count=value
            elseif type(value)=="number" then count=value; ready=value>0 end
        end
    end
    return ready,count,texture
end
function module:Position()
    local s=settings(); local x,y=GetCursorPosition(); local scale=UIParent:GetEffectiveScale()
    for _,variants in ipairs(self.variants or {}) do for _,frame in ipairs(variants) do
        frame:SetSize(s.size,s.size); frame:ClearAllPoints()
        frame:SetPoint("CENTER",UIParent,"BOTTOMLEFT",x/scale+s.x+frame.slot*(s.size+s.padding),y/scale+s.y)
    end end
end
function module:Update()
    if not self.enabled then return end
    if UnitIsDeadOrGhost("player") then
        for _,variants in ipairs(self.variants or {}) do for _,frame in ipairs(variants) do frame:Hide() end end
        return
    end
    if self.preview and InCombatLockdown() then self.preview=nil end
    local states={}
    for index,key in ipairs(settings().selected) do
        local entry=self:GetEntry(key)
        local ok,active,count,texture=pcall(self.ReadState,self,entry)
        if not ok then active,count=false,"" end
        if self.preview then active,count,texture=true,"2",entry and entry.icon end
        states[index]=active
        for _,frame in ipairs(self.variants[index] or {}) do
            frame:Show(); frame:SetAlpha(1)
            for previous,gate in ipairs(frame.gates) do alpha(gate.frame,states[previous],gate.on and 1 or 0,gate.on and 0 or 1) end
            alpha(frame.active,active,1,0)
            frame.icon:SetTexture(texture or (entry and entry.icon) or 134400)
            frame.count:SetFont(STANDARD_TEXT_FONT,math.max(10,math.floor(settings().size*.4)),"OUTLINE")
            if settings().showCounts then
                if not secret(count) and count==nil then count="" end
                frame.count:SetText(count)
            else frame.count:SetText("") end
        end
    end
    self:Position()
end
function module:StartPreview() if self.enabled and addon:CanEdit() then self.preview=true; self:Update() end end
function module:StopPreview() self.preview=nil; if self.enabled then self:Update() end end
function module:Enable()
    if self.enabled then return end
    self.enabled=true; self:RefreshCatalogue(); self:Rebuild()
    if not self.events then self.events=CreateFrame("Frame") end
    for _,event in ipairs({"PLAYER_ENTERING_WORLD","SPELLS_CHANGED","PLAYER_SPECIALIZATION_CHANGED","TRAIT_CONFIG_UPDATED","COOLDOWN_VIEWER_DATA_LOADED","COOLDOWN_VIEWER_TABLE_HOTFIXED","PLAYER_REGEN_ENABLED"}) do self.events:RegisterEvent(event) end
    self.events:SetScript("OnEvent",function()
        if not InCombatLockdown() then self:RefreshCatalogue(); if self.RefreshPage then self:RefreshPage() end end
        self:Update()
    end)
    self.elapsed=0
    self.events:SetScript("OnUpdate",function(_,elapsed)
        self:Position(); self.elapsed=self.elapsed+elapsed
        if self.elapsed>=.1 then self.elapsed=0; self:Update() end
    end)
end
function module:Disable()
    self.enabled=false; self.preview=nil; self.dragKey=nil
    if self.events then self.events:UnregisterAllEvents(); self.events:SetScript("OnUpdate",nil); self.events:SetScript("OnEvent",nil) end
    for _,variants in ipairs(self.variants or {}) do for _,frame in ipairs(variants) do frame:Hide(); frame.count:SetText("") end end
end

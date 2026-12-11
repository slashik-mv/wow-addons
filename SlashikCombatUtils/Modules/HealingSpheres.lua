local _, addon = ...
local module = {title="Healing Spheres", description="Brewmaster Monk: Healing Sphere count while Expel Harm is ready."}
addon:RegisterModule("healingSpheres", module)
local SPELL=322101 -- Brewmaster Expel Harm; its action display reports Gift of the Ox spheres.
local function secret(v) return issecretvalue and issecretvalue(v) end
local function settings() return addon:GetSettings().healingSpheres end
local function alpha(frame,value,invert)
    local on,off=invert and 0 or 1,invert and 1 or 0
    if secret(value) then
        if frame.SetAlphaFromBoolean then frame:SetAlphaFromBoolean(value,on,off) end
    elseif type(value)=="boolean" then frame:SetAlpha(value and on or off) end
end
function module:IsBrewmaster()
    local _,class=UnitClass("player")
    local spec=GetSpecialization()
    return class=="MONK" and spec and GetSpecializationInfo(spec)==268
end
function module:RefreshActionSlots()
    -- Never enumerate action-bar bindings in combat. Copy public slot IDs rather
    -- than retaining the API's table across secure action-bar updates.
    if InCombatLockdown() then return end
    self.actionSlots={}; self.actionsDirty=false
    if not self:IsBrewmaster() or not C_ActionBar or not C_ActionBar.FindSpellActionButtons then return end
    local ok,actions=pcall(C_ActionBar.FindSpellActionButtons,SPELL)
    if ok and not secret(actions) and type(actions)=="table" then
        for _,slot in ipairs(actions) do
            if not secret(slot) and type(slot)=="number" then self.actionSlots[#self.actionSlots+1]=slot end
        end
    end
end
function module:ReadCount()
    if not InCombatLockdown() and (self.actionsDirty or not self.actionSlots) then self:RefreshActionSlots() end
    -- Read only the native count from cached slots; never touch action buttons.
    if C_ActionBar and C_ActionBar.GetActionDisplayCount then
        for _,slot in ipairs(self.actionSlots or {}) do
            local good,count=pcall(C_ActionBar.GetActionDisplayCount,slot)
            if good then
                if secret(count) then return count end
                if type(count)=="number" then return count end
                if type(count)=="string" then return count=="" and "0" or count end
            end
        end
    end
    if C_Spell and C_Spell.GetSpellCastCount then
        local ok,count=pcall(C_Spell.GetSpellCastCount,SPELL)
        if ok and (secret(count) or type(count)=="number") then return count end
    end
    return ""
end
function module:AnchorCooldownText()
    local text=self.cooldown:GetCountdownFontString()
    if text then
        -- Anchor the text itself to the tracker, independent of the native
        -- Cooldown widget's internal countdown placement.
        text:ClearAllPoints()
        text:SetPoint("LEFT",self.frame,"CENTER",70,17)
        text:SetJustifyH("LEFT")
    end
end
function module:Update()
    if not self.frame then return end
    if not self.enabled or not self:IsBrewmaster() then
        self.preview=nil; self.frame:SetPreview(false); self.frame:Hide(); return
    end
    if self.preview and InCombatLockdown() then self.preview=nil; self.frame:SetPreview(false) end
    if UnitIsDeadOrGhost("player") or (settings().combatOnly and not InCombatLockdown() and not self.preview) then self.frame:Hide(); return end
    self.countGate:SetAlpha(0); self.usableGate:SetAlpha(0); self.cooldownGate:SetAlpha(0)
    self.cooldown:Clear()
    -- Curves are independent of readiness; only the number is alpha-gated.
    local count=self.preview and "3" or self:ReadCount()
    self.frame:Render("healthy",count,"",false,self.preview and "5" or "")
    self.frame.count:SetTextColor(1,1,1)
    if self.preview then self.countGate:SetAlpha(1); self.usableGate:SetAlpha(1); return end
    local ok=pcall(function()
        if not C_Spell or not C_Spell.GetSpellCooldownDuration or not C_Spell.IsSpellUsable then return end
        local duration=C_Spell.GetSpellCooldownDuration(SPELL,true)
        if not duration then return end
        local ready=duration:IsZero()
        alpha(self.countGate,ready)
        if self.cooldown.SetCooldownFromDurationObject then
            self.cooldown:SetCooldownFromDurationObject(duration,true)
            self:AnchorCooldownText()
            alpha(self.cooldownGate,ready,true)
        end
        alpha(self.usableGate,C_Spell.IsSpellUsable(SPELL))
    end)
    if not ok then self.countGate:SetAlpha(0); self.usableGate:SetAlpha(0); self.cooldownGate:SetAlpha(0); self.cooldown:Clear() end
end
function module:Initialize()
    if self.frame then return end
    self.frame=addon:CreateTrackerFrame("SlashikCombatUtilsHealingSpheresFrame",settings)
    self.frame.count:Hide()
    self.countGate=CreateFrame("Frame",nil,self.frame); self.countGate:SetAllPoints()
    self.usableGate=CreateFrame("Frame",nil,self.countGate); self.usableGate:SetAllPoints()
    self.frame.count=self.usableGate:CreateFontString(nil,"OVERLAY")
    self.frame.count:SetFont(STANDARD_TEXT_FONT,26,"OUTLINE"); self.frame.count:SetPoint("CENTER",self.frame,"CENTER",0,23)
    self.cooldownGate=CreateFrame("Frame",nil,self.frame); self.cooldownGate:SetAllPoints()
    self.cooldown=CreateFrame("Cooldown",nil,self.cooldownGate)
    self.cooldown:SetSize(40,30); self.cooldown:SetPoint("LEFT",self.frame,"CENTER",70,17)
    self.cooldown:SetDrawSwipe(false); self.cooldown:SetDrawEdge(false); self.cooldown:SetDrawBling(false)
    self.cooldown:SetHideCountdownNumbers(false)
    local text=self.cooldown:GetCountdownFontString()
    if text then
        text:SetFont(STANDARD_TEXT_FONT,14,"OUTLINE"); text:SetTextColor(1,1,1)
        self:AnchorCooldownText()
    end
    self.events=CreateFrame("Frame")
    self.events:SetScript("OnEvent",function(_,event)
        if event=="ACTIONBAR_SLOT_CHANGED" or event=="SPELLS_CHANGED" or event=="PLAYER_SPECIALIZATION_CHANGED" or event=="PLAYER_ENTERING_WORLD" then
            self.actionsDirty=true
            -- Do not keep reading a slot that may now hold another spell.
            self.actionSlots={}
        end
        if not InCombatLockdown() and (self.actionsDirty or event=="PLAYER_REGEN_ENABLED") then self:RefreshActionSlots() end
        self:Update()
    end)
end
function module:Enable()
    self:Initialize(); self.enabled=true; self:RefreshActionSlots()
    for _,event in ipairs({"PLAYER_ENTERING_WORLD","PLAYER_SPECIALIZATION_CHANGED","PLAYER_REGEN_DISABLED","PLAYER_REGEN_ENABLED","PLAYER_DEAD","PLAYER_ALIVE","PLAYER_UNGHOST","SPELL_UPDATE_COOLDOWN","SPELL_UPDATE_USES","SPELL_UPDATE_USABLE","ACTIONBAR_SLOT_CHANGED","SPELLS_CHANGED"}) do self.events:RegisterEvent(event) end
    self.elapsed=0
    self.events:SetScript("OnUpdate",function(_,elapsed)
        self.elapsed=self.elapsed+elapsed
        if self.elapsed>=.1 then self.elapsed=0; self:Update() end
    end)
    self.frame:ApplyPosition(); self:Update()
end
function module:Disable()
    self.enabled=false; self.preview=nil
    if self.events then self.events:UnregisterAllEvents(); self.events:SetScript("OnUpdate",nil) end
    if self.frame then self.frame:SetPreview(false); self.frame.count:SetText(""); self.cooldown:Clear(); self.cooldownGate:SetAlpha(0); self.frame:Hide() end
end
function module:StartPreview()
    if not addon:CanEdit() or not addon:IsModuleEnabled("healingSpheres") then return end
    if not self:IsBrewmaster() then addon:Print("Healing Spheres is available only for Brewmaster Monks."); return end
    self:Initialize(); self.preview=true; self.frame:SetPreview(true); self:Update()
end
function module:StopPreview()
    self.preview=nil
    if self.frame then self.frame:SetPreview(false); self:Update() end
end

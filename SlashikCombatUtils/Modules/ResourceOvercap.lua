local _,addon=...
local module={title="Resource Overcap",description="Paladin: text and sound warning at 5 Holy Power."}
addon:RegisterModule("resourceOvercap",module)
local function secret(v) return issecretvalue and issecretvalue(v) end
local function settings() return addon:GetSettings().resourceOvercap end
function module:GetSounds() return addon.modules.focusInterrupt:GetSounds() end
function module:PreviewSound(name)
    if self.enabled and addon:CanEdit() then addon:PlayAlertSound(name or settings().soundName) end
end
function module:IsPaladin() local _,class=UnitClass("player"); return class=="PALADIN" end
function module:ApplyPosition()
    if not self.frame then return end
    local s=settings()
    if not self.preview and self.frame.dragging then
        self.frame:StopMovingOrSizing(); self.frame.dragging=nil
    end
    self.frame:ClearAllPoints(); self.frame:SetPoint("CENTER",UIParent,"CENTER",s.x,s.y)
    self.frame.text:SetFont(STANDARD_TEXT_FONT,s.fontSize,"OUTLINE")
    self.frame.text:SetText(s.text); self.frame.text:SetTextColor(s.r,s.g,s.b)
    self.frame:EnableMouse(self.preview==true); self.frame.caption:SetShown(self.preview==true)
end
function module:RefreshBounce()
    if not self.frame then return end
    local on=self.enabled and settings().bounce and self.frame:IsShown()
    if on and not self.bouncing then
        self.bouncing=true; self.bounceElapsed=0
        self.frame:SetScript("OnUpdate",function(_,elapsed)
            if self.frame.dragging then return end
            self.bounceElapsed=(self.bounceElapsed+elapsed)%0.8
            local offset=8*(1-math.cos(self.bounceElapsed*2*math.pi/0.8))
            self.frame.text:ClearAllPoints()
            self.frame.text:SetPoint("CENTER",self.frame,"CENTER",0,offset)
        end)
    elseif not on then
        self.bouncing=false; self.bounceElapsed=0; self.frame:SetScript("OnUpdate",nil)
        self.frame.text:ClearAllPoints(); self.frame.text:SetPoint("CENTER",self.frame,"CENTER",0,0)
    end
end
function module:Initialize()
    if self.frame then return end
    local frame=CreateFrame("Frame",nil,UIParent); self.frame=frame
    frame:SetSize(450,90); frame:SetFrameStrata("LOW"); frame:SetClampedToScreen(true)
    frame:SetMovable(true); frame:RegisterForDrag("LeftButton"); frame:EnableMouse(false)
    frame.text=frame:CreateFontString(nil,"OVERLAY"); frame.text:SetFont(STANDARD_TEXT_FONT,28,"OUTLINE")
    frame.text:SetPoint("CENTER"); frame.text:SetWidth(900); frame.text:SetJustifyH("CENTER")
    frame.caption=frame:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
    frame.caption:SetPoint("TOP",frame,"BOTTOM",0,0); frame.caption:SetText("PREVIEW — drag to move"); frame.caption:Hide()
    frame:SetScript("OnDragStart",function(self) if module.preview and addon:CanEdit() then self.dragging=true; self:StartMoving() end end)
    frame:SetScript("OnDragStop",function(self)
        self:StopMovingOrSizing(); self.dragging=nil
        if addon:CanEdit() then
            local x,y=self:GetCenter(); local cx,cy=UIParent:GetCenter()
            if x and y and cx and cy then
                local ratio=self:GetEffectiveScale()/UIParent:GetEffectiveScale()
                settings().x,settings().y=x*ratio-cx,y*ratio-cy
            end
        end
        module:ApplyPosition()
    end)
    frame:SetScript("OnHide",function() module:RefreshBounce() end)
    frame:Hide()
    self.events=CreateFrame("Frame")
    self.events:SetScript("OnEvent",function() self:Update() end)
end
function module:Update()
    if not self.enabled or not self.frame then return end
    if self.preview and InCombatLockdown() then self.preview=nil; self:ApplyPosition() end
    if not self:IsPaladin() or UnitIsDeadOrGhost("player") then
        self.wasCapped=false; self.preview=nil; self:ApplyPosition(); self.frame:Hide(); return
    end
    self:ApplyPosition()
    if self.preview then self.frame:Show(); self:RefreshBounce(); return end
    local ok,power=pcall(UnitPower,"player",Enum and Enum.PowerType and Enum.PowerType.HolyPower or 9)
    -- Never compare restricted resource values or infer a new cap from unknown data.
    if not ok or secret(power) or type(power)~="number" then self.frame:Hide(); return end
    local capped=power>=5
    local s=settings()
    self.frame:SetShown(capped and s.showText)
    if capped and not self.wasCapped and s.playSound then addon:PlayAlertSound(s.soundName) end
    self.wasCapped=capped
    self:RefreshBounce()
end
function module:Enable()
    self:Initialize()
    if not self.enabled then
        self.enabled=true; self.wasCapped=false
        for _,event in ipairs({"UNIT_POWER_UPDATE","UNIT_POWER_FREQUENT","UNIT_MAXPOWER"}) do self.events:RegisterUnitEvent(event,"player") end
        for _,event in ipairs({"PLAYER_ENTERING_WORLD","PLAYER_SPECIALIZATION_CHANGED","PLAYER_REGEN_DISABLED","PLAYER_REGEN_ENABLED","PLAYER_DEAD","PLAYER_ALIVE","PLAYER_UNGHOST"}) do self.events:RegisterEvent(event) end
    end
    self:Update()
end
function module:StopPreview()
    self.preview=nil
    if self.frame then
        if self.frame.dragging then self.frame:StopMovingOrSizing(); self.frame.dragging=nil end
        self:ApplyPosition(); self:Update()
    end
end
function module:StartPreview()
    if not self.enabled or not addon:CanEdit() then return end
    if not self:IsPaladin() then addon:Print("Resource Overcap currently supports Paladins only."); return end
    self.preview=true; self:ApplyPosition(); self:Update()
end
function module:Disable()
    self.enabled=false; self.wasCapped=false; self:StopPreview()
    if self.events then self.events:UnregisterAllEvents() end
    if self.frame then self.frame:Hide() end
end

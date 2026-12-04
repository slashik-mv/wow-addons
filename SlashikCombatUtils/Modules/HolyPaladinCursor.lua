local _, addon = ...
local module = { title = "Paladin Holy Cursor", description = "Holy Paladin: Abilities and active Holy Paladin buffs beside your cursor." }
addon:RegisterModule("holyPaladinCursor", module)
local SPELL, INFUSION, BEACON, TOLL = 20473, 54149, 200025, 375576
local PROCS = {
    { key = "infusion", id = INFUSION, overlay = true, texture = 135913 },
    { key = "hand", id = 414273, texture = 135921 },
    { key = "purpose", id = 223819, overlay = true, texture = 135897 },
}
local function secret(value) return issecretvalue and issecretvalue(value) end
local function settings() return addon:GetSettings().holyPaladinCursor end
function module:IsHoly()
    local _, class = UnitClass("player")
    local spec = GetSpecialization()
    return class == "PALADIN" and spec and GetSpecializationInfo(spec) == 65
end
function module:Position()
    local s = settings()
    self.frame:SetSize(s.size, s.size)
    self.count:SetFont(STANDARD_TEXT_FONT, math.max(10, math.floor(s.size * 0.4)), "OUTLINE")
    local x, y = GetCursorPosition()
    local scale = self.frame:GetEffectiveScale()
    self.frame:ClearAllPoints()
    self.frame:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x / scale + math.abs(s.x), y / scale + s.y)
    for index, slot in ipairs(self.beaconSlots) do
        slot:SetSize(s.size, s.size); slot:ClearAllPoints()
        slot:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x / scale + math.abs(s.x) + (index - 1) * (s.size + s.padding), y / scale + s.y)
    end
    for _, slot in ipairs(self.tollSlots) do
        slot:SetSize(s.size, s.size); slot:ClearAllPoints()
        slot:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x / scale + math.abs(s.x) + slot.abilitySlot * (s.size + s.padding), y / scale + s.y)
    end
    -- Each fixed placement represents one combination of preceding active buffs.
    -- Native alpha picks the placement; restricted activity never drives Lua layout.
    local procX = s.x == 0 and -(s.size + s.padding) or -math.abs(s.x)
    for _, variants in pairs(self.procVariants) do
        for _, frame in ipairs(variants) do
            frame:SetSize(s.size, s.size)
            frame.count:SetFont(STANDARD_TEXT_FONT, math.max(10, math.floor(s.size * 0.4)), "OUTLINE")
            frame:ClearAllPoints()
            frame:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x / scale + procX - frame.procSlot * (s.size + s.padding), y / scale + s.y)
        end
    end
end
function module:Initialize()
    if self.frame then return end
    self.frame = CreateFrame("Frame", "SlashikCombatUtilsHolyPaladinCursor", UIParent)
    self.frame:SetFrameStrata("MEDIUM"); self.frame:SetFrameLevel(100)
    self.frame:EnableMouse(false)
    self.usableFrame = CreateFrame("Frame", nil, self.frame)
    self.usableFrame:SetAllPoints(); self.usableFrame:EnableMouse(false)
    self.icon = self.usableFrame:CreateTexture(nil, "ARTWORK")
    self.icon:SetAllPoints(); self.icon:SetTexture(135972)
    self.count = self.usableFrame:CreateFontString(nil, "OVERLAY")
    self.count:SetFont(STANDARD_TEXT_FONT, math.max(10, math.floor(settings().size * 0.4)), "OUTLINE")
    self.count:SetPoint("BOTTOMRIGHT", self.usableFrame, "BOTTOMRIGHT", -2, 2)
    self.count:SetTextColor(1, 1, 1)
    -- Both placements are fixed. Native alpha selects the visible placement
    -- without Lua inspecting restricted Holy Shock readiness or moving a frame.
    self.beaconSlots = {}
    for i = 1, 2 do
        local slot = CreateFrame("Frame", nil, UIParent)
        slot:SetFrameStrata("MEDIUM"); slot:SetFrameLevel(100); slot:EnableMouse(false)
        slot.readyFrame = CreateFrame("Frame", nil, slot)
        slot.readyFrame:SetAllPoints(); slot.readyFrame:EnableMouse(false)
        slot.usableFrame = CreateFrame("Frame", nil, slot.readyFrame)
        slot.usableFrame:SetAllPoints(); slot.usableFrame:EnableMouse(false)
        slot.icon = slot.usableFrame:CreateTexture(nil, "ARTWORK")
        slot.icon:SetAllPoints()
        local texture = C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(BEACON)
        slot.icon:SetTexture(texture or 1030094)
        slot:Hide(); self.beaconSlots[i] = slot
    end
    self.tollSlots = {}
    for mask = 0, 3 do
        local slot = CreateFrame("Frame", nil, UIParent)
        slot:SetFrameStrata("MEDIUM"); slot:SetFrameLevel(100); slot:EnableMouse(false)
        slot.gates, slot.abilitySlot = {}, 0
        local content = slot
        for previous = 1, 2 do
            local expectsReady = math.floor(mask / 2 ^ (previous - 1)) % 2 == 1
            local gate = CreateFrame("Frame", nil, content)
            gate:SetAllPoints(); gate:EnableMouse(false)
            slot.gates[previous] = { frame = gate, expectsReady = expectsReady }
            if expectsReady then slot.abilitySlot = slot.abilitySlot + 1 end
            content = gate
        end
        slot.readyFrame = CreateFrame("Frame", nil, content)
        slot.readyFrame:SetAllPoints(); slot.readyFrame:EnableMouse(false)
        slot.usableFrame = CreateFrame("Frame", nil, slot.readyFrame)
        slot.usableFrame:SetAllPoints(); slot.usableFrame:EnableMouse(false)
        slot.icon = slot.usableFrame:CreateTexture(nil, "ARTWORK"); slot.icon:SetAllPoints()
        local texture = C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(TOLL)
        slot.icon:SetTexture(texture or 3565448)
        slot:Hide(); self.tollSlots[#self.tollSlots + 1] = slot
    end
    self.procFrames, self.procActive, self.procVariants = {}, {}, {}
    for index, proc in ipairs(PROCS) do
        local variants = {}
        self.procVariants[proc.key] = variants
        for mask = 0, 2 ^ (index - 1) - 1 do
            local frame = CreateFrame("Frame", nil, UIParent)
            frame:SetFrameStrata("MEDIUM"); frame:SetFrameLevel(100); frame:EnableMouse(false)
            frame.gates, frame.procSlot = {}, 0
            local content = frame
            for previous = 1, index - 1 do
                local expectsActive = math.floor(mask / 2 ^ (previous - 1)) % 2 == 1
                local gate = CreateFrame("Frame", nil, content)
                gate:SetAllPoints(); gate:EnableMouse(false)
                frame.gates[previous] = { frame = gate, expectsActive = expectsActive }
                if expectsActive then frame.procSlot = frame.procSlot + 1 end
                content = gate
            end
            frame.icon = content:CreateTexture(nil, "ARTWORK"); frame.icon:SetAllPoints()
            local texture = C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(proc.id)
            frame.icon:SetTexture(texture or proc.texture)
            frame.count = content:CreateFontString(nil, "OVERLAY")
            frame.count:SetFont(STANDARD_TEXT_FONT, math.max(10, math.floor(settings().size * 0.4)), "OUTLINE")
            frame.count:SetPoint("BOTTOMRIGHT", content, "BOTTOMRIGHT", -2, 2)
            frame.count:SetTextColor(1, 1, 1); frame:Hide()
            variants[#variants + 1] = frame
        end
        self.procFrames[proc.key] = variants[1]
    end
    -- Keep the original display handles for existing module consumers.
    self.infusionFrame = self.procFrames.infusion
    self.infusionIcon, self.infusionCount = self.infusionFrame.icon, self.infusionFrame.count
    self.frame:Hide()
    self.events = CreateFrame("Frame")
    self.events:SetScript("OnEvent", function(_, event, spellID)
        if event == "SPELL_ACTIVATION_OVERLAY_SHOW" or event == "SPELL_ACTIVATION_OVERLAY_HIDE" then
            if secret(spellID) then return end
            if event == "SPELL_ACTIVATION_OVERLAY_HIDE" and spellID == nil then
                for _, proc in ipairs(PROCS) do
                    if proc.overlay then self.procActive[proc.key] = false end
                end
                self.infusionActive = false
            else
                local matched = false
                for _, proc in ipairs(PROCS) do
                    if proc.overlay and spellID == proc.id then
                        self.procActive[proc.key] = event == "SPELL_ACTIVATION_OVERLAY_SHOW"
                        if proc.id == INFUSION then self.infusionActive = self.procActive[proc.key] end
                        matched = true
                    end
                end
                if not matched then return end
            end
        elseif event == "UNIT_AURA" then
            if spellID ~= "player" then return end
            self:SyncInfusion()
        elseif event == "PLAYER_REGEN_DISABLED" then self.preview = nil
        elseif event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_SPECIALIZATION_CHANGED" then
            self:ClearProcs(); self:SyncInfusion()
        else self:SyncInfusion() end
        self:Update()
    end)
end
function module:ClearProcs()
    self.infusionActive = nil
    self.procActive = {}
    for _, variants in pairs(self.procVariants or {}) do
        for _, frame in ipairs(variants) do frame.count:SetText(""); frame:Hide() end
    end
end
function module:SyncInfusion()
    -- Screen-overlay state remains authoritative in combat; restricted lookups
    -- must never erase known Infusion or Divine Purpose events.
    if InCombatLockdown() or not C_UnitAuras or not C_UnitAuras.GetPlayerAuraBySpellID then return end
    for _, proc in ipairs(PROCS) do
        local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, proc.id)
        if ok and not secret(aura) then self.procActive[proc.key] = aura ~= nil end
    end
    self.infusionActive = self.procActive.infusion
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
function module:ReadProcCount(spellID)
    if C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID then
        local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, spellID)
        if ok and not secret(aura) and type(aura) == "table" then
            local value = aura.applications
            if secret(value) or type(value) == "number" then return value end
        end
    end
    local item = self:FindProcViewer(spellID)
    if item then
        local found, count = addon.modules.boneShield:ReadViewerCount(item)
        if found then return count end
    end
    return ""
end
function module:ReadInfusionCount() return self:ReadProcCount(INFUSION) end
function module:UpdateProcs()
    local s, states = settings(), {}
    -- Resolve each source once. Unknown or unsupported sources do not occupy a slot.
    for index, proc in ipairs(PROCS) do
        local active = proc.id == INFUSION and self.infusionActive == true or self.procActive[proc.key] == true
        local nativeActive, hasNativeActive
        if not proc.overlay and not self.preview and s.showProcs then
            active = false
            local ok, aura = false, nil
            if C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID then
                ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, proc.id)
            end
            if ok and not secret(aura) then active = aura ~= nil
            else
                local item = self:FindProcViewer(proc.id)
                if item and item.IsActive and self.procFrames[proc.key].SetAlphaFromBoolean then
                    local success, value = pcall(item.IsActive, item)
                    if success and (secret(value) or type(value) == "boolean") then nativeActive = value; hasNativeActive = true end
                end
            end
        end
        local visible = s.showProcs and (self.preview or active or hasNativeActive)
        local state = { visible = visible, active = false, count = "" }
        if visible then
            if self.preview then state.active = true; state.count = "2"
            else
                if hasNativeActive then state.active = nativeActive else state.active = active end
                state.count = self:ReadProcCount(proc.id)
            end
        end
        states[index] = state
    end
    for index, proc in ipairs(PROCS) do
        local state = states[index]
        for _, frame in ipairs(self.procVariants[proc.key]) do
            frame.count:SetText(""); frame:SetAlpha(1)
            if state.visible then
                frame:Show()
                if secret(state.active) then frame:SetAlphaFromBoolean(state.active, 1, 0)
                else frame:SetAlpha(state.active and 1 or 0) end
                for previous, gate in ipairs(frame.gates) do
                    local value = states[previous].active
                    local on, off = gate.expectsActive and 1 or 0, gate.expectsActive and 0 or 1
                    if secret(value) then gate.frame:SetAlphaFromBoolean(value, on, off)
                    else gate.frame:SetAlpha(value and on or off) end
                end
                frame.count:SetText(state.count)
            else frame:Hide() end
        end
    end
end
function module:ApplyAvailability()
    -- Reset first: missing/restricted APIs must never leave stale ready art.
    self.shockReady = nil
    self.frame:SetAlpha(0); self.usableFrame:SetAlpha(0); self.count:SetText("")
    for _, slot in ipairs(self.beaconSlots) do slot:SetAlpha(0) end
    if not C_Spell then return end
    local ok = pcall(function()
        local info = C_Spell.GetSpellCharges and C_Spell.GetSpellCharges(SPELL)
        local charges
        if not secret(info) and info then charges = info.currentCharges end
        -- Font strings can display an opaque charge count without inspecting it.
        if secret(charges) or type(charges) == "number" then self.count:SetText(charges) end
        local ready
        if not secret(charges) and type(charges) == "number" then
            ready = charges >= 1
            self.frame:SetAlpha(ready and 1 or 0)
        elseif C_Spell.GetSpellCooldownDuration and self.frame.SetAlphaFromBoolean then
            -- Addon code cannot evaluate a native numeric curve with secret charges.
            -- Use the cast cooldown (not the charge-recharge duration) and let the
            -- native display consume its opaque readiness boolean. Ignore the GCD.
            local duration = C_Spell.GetSpellCooldownDuration(SPELL, true)
            if not duration then return end
            ready = duration:IsZero()
            if not secret(ready) and type(ready) ~= "boolean" then return end
            self.frame:SetAlphaFromBoolean(ready, 1, 0)
        else return end
        self.shockReady = ready
        -- Selection depends on cooldown availability, independently of mana/target usability.
        for index, slot in ipairs(self.beaconSlots) do
            if secret(ready) then
                if slot.SetAlphaFromBoolean then slot:SetAlphaFromBoolean(ready, index == 1 and 0 or 1, index == 1 and 1 or 0) end
            else slot:SetAlpha((index == 1 and not ready or index == 2 and ready) and 1 or 0) end
        end
        if not C_Spell.IsSpellUsable then return end
        local usable = C_Spell.IsSpellUsable(SPELL)
        if secret(usable) then
            if self.usableFrame.SetAlphaFromBoolean then self.usableFrame:SetAlphaFromBoolean(usable, 1, 0) end
        elseif type(usable) == "boolean" then self.usableFrame:SetAlpha(usable and 1 or 0) end
    end)
    if not ok then
        self.shockReady = nil
        self.frame:SetAlpha(0); self.usableFrame:SetAlpha(0); self.count:SetText("")
        for _, slot in ipairs(self.beaconSlots) do slot:SetAlpha(0) end
    end
end
function module:IsAbilityKnown(spellID)
    local known = IsPlayerSpell and IsPlayerSpell(spellID)
    if not secret(known) and known == true then return true end
    local api = C_SpellBook and C_SpellBook.IsSpellKnown or IsSpellKnown
    if not api then return false end
    local ok, value = pcall(api, spellID)
    return ok and not secret(value) and value == true
end
function module:IsBeaconKnown() return self:IsAbilityKnown(BEACON) end
function module:UpdateBeacon()
    self.beaconReady = nil
    local show = settings().showAbilities and (self.preview or self:IsBeaconKnown())
    for _, slot in ipairs(self.beaconSlots) do
        slot:SetShown(show); slot.readyFrame:SetAlpha(0); slot.usableFrame:SetAlpha(0)
    end
    if not show then self.beaconReady = false; return end
    if self.preview then
        self.beaconReady = true
        for i, slot in ipairs(self.beaconSlots) do
            slot:SetAlpha(i == 2 and 1 or 0); slot.readyFrame:SetAlpha(1); slot.usableFrame:SetAlpha(1)
        end
        return
    end
    local ok = pcall(function()
        if not C_Spell or not C_Spell.GetSpellCooldownDuration or not C_Spell.IsSpellUsable then return end
        local duration = C_Spell.GetSpellCooldownDuration(BEACON, true)
        if not duration then return end
        local ready, usable = duration:IsZero(), C_Spell.IsSpellUsable(BEACON)
        if secret(ready) or type(ready) == "boolean" then self.beaconReady = ready end
        for _, slot in ipairs(self.beaconSlots) do
            if secret(ready) then
                if slot.readyFrame.SetAlphaFromBoolean then slot.readyFrame:SetAlphaFromBoolean(ready, 1, 0) end
            elseif type(ready) == "boolean" then slot.readyFrame:SetAlpha(ready and 1 or 0) end
            if secret(usable) then
                if slot.usableFrame.SetAlphaFromBoolean then slot.usableFrame:SetAlphaFromBoolean(usable, 1, 0) end
            elseif type(usable) == "boolean" then slot.usableFrame:SetAlpha(usable and 1 or 0) end
        end
    end)
    if not ok then
        self.beaconReady = nil
        for _, slot in ipairs(self.beaconSlots) do slot.readyFrame:SetAlpha(0); slot.usableFrame:SetAlpha(0) end
    end
end
-- Compaction uses cooldown readiness, independently of target/mana usability.
-- Fixed copies let native alpha consume restricted booleans without Lua layout decisions.
-- Resolve talent replacements (and Armaments' alternating spell) as public
-- spellbook metadata. Cooldown/usable values still use native display gates.
function module:GetTollSpell()
    local spellID = TOLL
    local resolve = C_SpellBook and C_SpellBook.FindSpellOverrideByID
    if resolve then
        local ok, override = pcall(resolve, spellID)
        if ok and not secret(override) and type(override) == "number" and override > 0 then spellID = override end
    end
    if spellID == TOLL and self:IsAbilityKnown(432459) then
        spellID = 432459 -- Holy Armaments / Holy Bulwark
        if resolve then
            local ok, override = pcall(resolve, spellID)
            if ok and not secret(override) and type(override) == "number" and override > 0 then spellID = override end
        end
    end
    return spellID
end
function module:UpdateToll()
    local spellID = self:GetTollSpell()
    local show = settings().showAbilities and (self.preview or self:IsAbilityKnown(spellID) or (spellID ~= TOLL and self:IsAbilityKnown(TOLL)))
    if C_Spell and C_Spell.GetSpellTexture then
        local ok, texture = pcall(C_Spell.GetSpellTexture, spellID)
        if ok and texture then for _, slot in ipairs(self.tollSlots) do slot.icon:SetTexture(texture) end end
    end
    for _, slot in ipairs(self.tollSlots) do
        slot:SetShown(show); slot:SetAlpha(0); slot.readyFrame:SetAlpha(0); slot.usableFrame:SetAlpha(0)
    end
    if not show then return end
    local function boolean(value) return secret(value) or type(value) == "boolean" end
    local function alpha(frame, value, on, off)
        if secret(value) then
            if frame.SetAlphaFromBoolean then frame:SetAlphaFromBoolean(value, on, off) end
        else frame:SetAlpha(value and on or off) end
    end
    local ok = pcall(function()
        local shock, beacon, ready, usable
        if self.preview then shock, beacon, ready, usable = true, true, true, true
        else
            shock, beacon = self.shockReady, self.beaconReady
            if not boolean(shock) or not boolean(beacon) then return end
            if not C_Spell or not C_Spell.GetSpellCooldownDuration or not C_Spell.IsSpellUsable then return end
            local duration = C_Spell.GetSpellCooldownDuration(spellID, true)
            if not duration then return end
            ready, usable = duration:IsZero(), C_Spell.IsSpellUsable(spellID)
        end
        if not boolean(ready) or not boolean(usable) then return end
        local preceding = {shock, beacon}
        for _, slot in ipairs(self.tollSlots) do
            for i, gate in ipairs(slot.gates) do
                alpha(gate.frame, preceding[i], gate.expectsReady and 1 or 0, gate.expectsReady and 0 or 1)
            end
            alpha(slot.readyFrame, ready, 1, 0); alpha(slot.usableFrame, usable, 1, 0)
            slot:SetAlpha(1)
        end
    end)
    if not ok then for _, slot in ipairs(self.tollSlots) do slot:SetAlpha(0) end end
end
function module:Update()
    if not self.frame then return end
    if not self.enabled or not self:IsHoly() or UnitIsDeadOrGhost("player") then
        self.preview = nil; self:ClearProcs(); self.frame:Hide(); for _, slot in ipairs(self.beaconSlots) do slot:Hide() end; for _, slot in ipairs(self.tollSlots) do slot:Hide() end; return
    end
    if self.preview and InCombatLockdown() then self.preview = nil end
    self:Position()
    local s = settings()
    if s.showAbilities then
        if self.preview then
            self.shockReady = true; self.frame:SetAlpha(1); self.usableFrame:SetAlpha(1); self.count:SetText("2")
        else self:ApplyAvailability() end
        self.frame:Show()
    else
        self.count:SetText(""); self.frame:Hide()
    end
    self:UpdateBeacon()
    self:UpdateToll()
    self:UpdateProcs()

end
function module:Enable()
    self:Initialize()
    if not self.enabled then
        self.enabled = true; self:ClearProcs(); self:SyncInfusion()
        for _, event in ipairs({"PLAYER_ENTERING_WORLD", "PLAYER_SPECIALIZATION_CHANGED", "SPELLS_CHANGED", "SPELL_UPDATE_CHARGES", "SPELL_UPDATE_COOLDOWN", "SPELL_UPDATE_USABLE", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST", "SPELL_ACTIVATION_OVERLAY_SHOW", "SPELL_ACTIVATION_OVERLAY_HIDE"}) do self.events:RegisterEvent(event) end
        self.events:RegisterUnitEvent("UNIT_AURA", "player")
        self.elapsed = 0
        self.events:SetScript("OnUpdate", function(_, elapsed)
            self:Position()
            self.elapsed = self.elapsed + elapsed
            if self.elapsed >= 0.05 then self.elapsed = 0; self:Update() end
        end)
    end
    self:Update()
end
function module:Disable()
    self.enabled = false; self.preview = nil; self:ClearProcs()
    if self.events then self.events:UnregisterAllEvents(); self.events:SetScript("OnUpdate", nil) end
    if self.frame then self.infusionCount:SetText(""); self.frame:Hide(); self.infusionFrame:Hide(); for _, slot in ipairs(self.beaconSlots) do slot:Hide() end; for _, slot in ipairs(self.tollSlots) do slot:Hide() end end
end
function module:StartPreview()
    if not addon:CanEdit() or not addon:IsModuleEnabled("holyPaladinCursor") then return end
    if not self:IsHoly() then addon:Print("Paladin Holy Cursor is available only for Holy Paladins."); return end
    self.preview = true; self:Update()
end
function module:StopPreview() self.preview = nil; self:Update() end

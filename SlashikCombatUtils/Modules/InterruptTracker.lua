local _, addon = ...
local tracker = { title = "Interrupt Tracker", description = "Mythic+ interrupts. Your cooldown is live. Party timers are estimates." }
addon:RegisterModule("interruptTracker", tracker)

local function settings() return addon:GetSettings().interruptTracker end
local function secret(value) return issecretvalue and issecretvalue(value) end
local function public(value) if not secret(value) then return value end end
local function activeKey()
    return C_ChallengeMode and C_ChallengeMode.IsChallengeModeActive
        and public(C_ChallengeMode.IsChallengeModeActive()) == true
end

-- Base seconds and talent adjustments from the installed Ellesmere 12.1.5 spell data.
local spells = {
    ROGUE = {1766, 15}, MAGE = {2139, 25}, WARRIOR = {6552, 15},
    PRIEST = {15487, 30}, WARLOCK = {19647, 24}, DEATHKNIGHT = {47528, 15},
    SHAMAN = {57994, 12}, DRUID = {106839, 15}, PALADIN = {96231, 15},
    MONK = {116705, 15}, HUNTER = {147362, 24}, DEMONHUNTER = {183752, 15},
    EVOKER = {351338, 20},
}
local specs = {
    [15487] = {[258]=true}, [106839] = {[103]=true,[104]=true},
    [96231] = {[66]=true,[70]=true}, [116705] = {[268]=true,[269]=true},
    [147362] = {[253]=true,[254]=true}, [351338] = {[1467]=true,[1473]=true},
}
local talentSpells = {[47528]=true,[57994]=true,[78675]=true,[106839]=true,
    [96231]=true,[116705]=true,[147362]=true,[187707]=true,[351338]=true}

local function resolve(member)
    local class, spec, talents = member.class, member.spec, member.talents
    local entry = spells[class]
    if not entry or (member.role == "HEALER" and class ~= "SHAMAN") then return end
    if not spec and member.role == "TANK" then
        if class == "DRUID" then spec = 104 end
        if class == "PALADIN" then spec = 66 end
    end
    local id, seconds = entry[1], entry[2]
    if class == "DRUID" and spec == 102 then id, seconds = 78675, 60 end
    if class == "HUNTER" and spec == 255 then id, seconds = 187707, 15 end
    if class == "SHAMAN" and (spec == 264 or member.role == "HEALER") then seconds = 30 end
    if class == "WARLOCK" then
        local npc = member.pet and tonumber(member.pet:match("^%a+%-%d+%-%d+%-%d+%-%d+%-(%d+)%-"))
        if npc == 17252 or npc == 58965 or npc == 110397 or (not npc and spec == 266) then
            id, seconds = 89766, 30
        elseif not npc and talents and talents[108503] then
            id = 132409
        end
    end
    if specs[id] and spec and not specs[id][spec] then return end
    if talents and talentSpells[id] and not talents[id] then return end
    if talents then
        if id == 2139 and talents[382297] then seconds = 20 end
        if id == 6552 and talents[391271] then seconds = 13.5 end
        if id == 47528 and talents[378848] then seconds = 12 end
        if id == 78675 and talents[202918] then seconds = 45 end
    end
    return id, seconds
end

local function inspectSpec(unit)
    local query = C_SpecializationInfo and C_SpecializationInfo.GetInspectSpecialization or GetInspectSpecialization
    if not query then return end
    local ok, spec = pcall(query, unit)
    if ok and not secret(spec) and type(spec) == "number" and spec > 0 then return spec end
end

local function readTalents()
    if not C_Traits.HasValidInspectData() then return end
    local config = Constants and Constants.TraitConsts and Constants.TraitConsts.INSPECT_TRAIT_CONFIG_ID or -1
    local info = C_Traits.GetConfigInfo(config)
    local talents = {}
    for _, tree in ipairs(info.treeIDs) do
        for _, node in ipairs(C_Traits.GetTreeNodes(tree)) do
            local data = C_Traits.GetNodeInfo(config, node)
            if data and data.activeEntry and data.activeRank > 0 then
                local entry = C_Traits.GetEntryInfo(config, data.activeEntry.entryID)
                local definition = entry and C_Traits.GetDefinitionInfo(entry.definitionID)
                if definition and definition.spellID then talents[definition.spellID] = true end
            end
        end
    end
    if next(talents) then return talents end
end

function tracker:Inspect(now)
    if activeKey() or InCombatLockdown() or (InspectFrame and InspectFrame:IsShown()) then return end
    if self.pending and now < self.nextInspect then return end
    self.pending = nil
    if now < self.nextInspect or not CanInspect then return end
    self.nextInspect = now + 2
    for guid, member in pairs(self.members) do
        if member.unit ~= "player" and now >= (member.inspectAfter or 0) and CanInspect(member.unit) then
            self.pending = guid
            member.inspectAfter = now + 60
            NotifyInspect(member.unit)
            return
        end
    end
end

function tracker:InspectReady(guid)
    if secret(guid) or not guid or guid ~= self.pending then return end
    self.pending = nil
    local member = self.members[guid]
    if not member or activeKey() or InCombatLockdown() or public(UnitGUID(member.unit)) ~= guid then return end
    local spec = inspectSpec(member.unit)
    if spec then member.spec = spec end
    if not spec then member.inspectAfter = GetTime() + 5 end
    local ok, talents = pcall(readTalents)
    if ok then member.talents = talents end
end

local function label(parent, point, x, size)
    local text = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetFont(STANDARD_TEXT_FONT, size, "OUTLINE")
    text:SetPoint(point, x, 0)
    return text
end

local function progressBar(parent)
    local bar = CreateFrame("StatusBar", nil, parent)
    bar:SetPoint("TOPLEFT", parent, "TOPLEFT", 30, 0)
    bar:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT")
    bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    bar:SetMinMaxValues(0, 1)
    return bar
end

local function colorRow(row, class)
    local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    local r, g, b = 0.3, 0.6, 0.9
    if color then r, g, b = color.r, color.g, color.b end
    row.color = {r, g, b, 0.8}
    row.progress:SetStatusBarColor(r, g, b, 0.8)
    if row.readyFill then row.readyFill:SetColorTexture(r, g, b, 0.8) end
    for _, layer in ipairs(row.layers) do
        layer.progress:SetStatusBarColor(r, g, b, 0.8)
    end
end

local function newRow(parent, index)
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(212, 30)
    row:SetPoint("TOPLEFT", 0, -(index - 1) * 32)
    row.progress = progressBar(row)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(30, 30)
    row.icon:SetPoint("LEFT")
    row.background = row:CreateTexture(nil, "BACKGROUND")
    row.background:SetAllPoints()
    row.background:SetColorTexture(0.06, 0.09, 0.12, 0.9)
    local size = settings().fontSize
    row.name = label(row.progress, "LEFT", 6, size)
    row.name:SetWidth(96)
    row.name:SetJustifyH("LEFT")
    row.status = label(row.progress, "RIGHT", -7, size)
    row.layers = {}
    if index == 1 then
        row.cooldown = CreateFrame("Cooldown", nil, row)
        row.cooldown:SetAllPoints(row.icon)
        row.cooldown:SetDrawEdge(false)
        row.cooldown:SetHideCountdownNumbers(false)
        row.ready = CreateFrame("Frame", nil, row.progress)
        row.ready:SetAllPoints()
        row.readyFill = row.ready:CreateTexture(nil, "BACKGROUND")
        row.readyFill:SetAllPoints(row.ready)
        row.readyText = label(row.ready, "RIGHT", -7, size)
        row.readyText:SetText("Ready")
    end
    return row
end

-- An opaque count can drive a native bar. Only a rise leaves space for the
-- clipped countdown. Never read the fill width or compare protected amounts.
local function addLayer(row, before, after, expiry)
    local layer
    for _, candidate in ipairs(row.layers) do
        if not candidate.expiry then layer = candidate; break end
    end
    if not layer then
        layer = CreateFrame("Frame", nil, row)
        layer:SetAllPoints()
        layer.bar = CreateFrame("StatusBar", nil, layer)
        layer.bar:SetSize(4096, 30)
        layer.bar:SetPoint("RIGHT")
        layer.bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
        layer.bar:SetAlpha(0)
        layer.clip = CreateFrame("Frame", nil, layer)
        layer.clip:SetClipsChildren(true)
        layer.clip:SetPoint("TOPRIGHT", layer.bar, "TOPRIGHT")
        layer.clip:SetPoint("BOTTOMRIGHT", layer.bar, "BOTTOMRIGHT")
        local fill = layer.bar:GetStatusBarTexture()
        layer.clip:SetPoint("TOPLEFT", fill, "TOPRIGHT")
        layer.clip:SetPoint("BOTTOMLEFT", fill, "BOTTOMRIGHT")
        local overlay = CreateFrame("Frame", nil, layer.clip)
        layer.overlay = overlay
        overlay:SetSize(row.width, 30)
        overlay:SetPoint("RIGHT", row, "RIGHT")
        local bg = overlay:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(0.06, 0.09, 0.12, 1)
        layer.progress = progressBar(overlay)
        layer.icon = overlay:CreateTexture(nil, "ARTWORK")
        layer.icon:SetSize(30, 30)
        layer.icon:SetPoint("LEFT")
        layer.name = label(layer.progress, "LEFT", 6, row.fontSize)
        layer.name:SetWidth(row.nameWidth)
        layer.name:SetJustifyH("LEFT")
        layer.timer = label(layer.progress, "RIGHT", -7, row.fontSize)
        row.layers[#row.layers+1] = layer
    end
    layer.icon:SetTexture(C_Spell.GetSpellTexture(row.id))
    layer.name:SetText(row.name:GetText())
    layer.progress:SetStatusBarColor(unpack(row.color))
    layer.progress:SetValue(0)
    layer.bar:SetMinMaxValues(0, after)
    layer.bar:SetValue(before)
    layer.expiry, layer.seconds = expiry, row.seconds
    layer:Show()
end

local function clearLayers(row)
    for _, layer in ipairs(row.layers) do
        layer.expiry = nil
        layer:Hide()
    end
end

local function ownCooldown(row, id)
    row.ready:SetAlpha(0)
    row.status:SetText("")
    if not id then row.cooldown:Clear(); row.status:SetText("—"); return end
    local duration = C_Spell.GetSpellCooldownDuration(id, true)
    if not duration then row.cooldown:Clear(); row.status:SetText("?"); return end
    row.cooldown:SetCooldownFromDurationObject(duration, true)
    row.progress:SetTimerDuration(duration, Enum.StatusBarInterpolation.Immediate, Enum.StatusBarTimerDirection.ElapsedTime)
    local ready = duration:IsZero()
    if secret(ready) then
        row.ready:SetAlphaFromBoolean(ready, 1, 0)
    else
        row.ready:SetAlpha(ready and 1 or 0)
    end
end

function tracker:RefreshRoster()
    local current = {}
    for i, row in ipairs(self.rows) do
        local unit = i == 1 and "player" or "party"..(i-1)
        local guid = public(UnitGUID(unit))
        if guid then
            local member = self.members[guid] or {}
            current[guid] = member
            member.unit = unit
            member.class = select(2, UnitClass(unit))
            member.role = UnitGroupRolesAssigned(unit)
            if i == 1 then
                local index = GetSpecialization()
                member.spec = index and GetSpecializationInfo(index)
            end
            local pet = i == 1 and "pet" or "partypet"..(i-1)
            member.pet = public(UnitGUID(pet))
            local id, seconds = resolve(member)
            if i == 1 and id then
                if member.class == "WARLOCK" then
                    if IsPlayerSpell(119914) then id = 119914
                    elseif IsPlayerSpell(119910) then id = 119910
                    elseif IsPlayerSpell(132409) then id = 132409 end
                elseif not IsPlayerSpell(id) then id = nil end
            end
            local source = guid
            if id == 19647 or id == 89766 then source = member.pet end
            if row.guid ~= guid or row.id ~= id or row.source ~= source then
                clearLayers(row)
                row.before, row.expiry = nil, nil
            end
            row.guid, row.id, row.source, row.seconds = guid, id, source, seconds
            colorRow(row, member.class)
            row.name:SetText(UnitName(unit))
            row.icon:SetTexture(id and C_Spell.GetSpellTexture(id) or nil)
            row:Show()
        else
            clearLayers(row)
            row.guid, row.id, row.before, row.expiry = nil, nil, nil, nil
            row:Hide()
        end
    end
    self.members = current
end

function tracker:ReadMeter(baseline)
    local meter = C_DamageMeter
    if not meter or not meter.GetCombatSessionSourceFromType or not Enum.DamageMeterSessionType or not Enum.DamageMeterType then return end
    local session, kind = Enum.DamageMeterSessionType.Current, Enum.DamageMeterType.Interrupts
    local now = GetTime()
    for i = 2, 5 do
        local row = self.rows[i]
        if row.id and row.source then
            local ok, data = pcall(meter.GetCombatSessionSourceFromType, session, kind, row.source)
            if ok and not secret(data) and data and not secret(data.combatSpells) and type(data.combatSpells) == "table" then
                local after, before = data.totalAmount, row.before
                local entries = #data.combatSpells
                if not baseline and entries > 0 and (secret(after) or type(after) == "number") then
                    if entries > (row.entries or 0) then
                        clearLayers(row)
                        row.expiry = now + row.seconds
                    elseif secret(before) or secret(after) then
                        addLayer(row, before, after, now + row.seconds)
                    elseif after > before then
                        clearLayers(row)
                        row.expiry = now + row.seconds
                    end
                end
                row.before, row.entries = after, entries
            elseif baseline then
                row.before, row.entries = nil, nil
            end
        end
    end
end

function tracker:Update()
    local now = GetTime()
    if self.preview and InCombatLockdown() then self:StopPreview(); return end
    if self.preview then return end
    self:Inspect(now)
    if not activeKey() then self.frame:Hide(); return end
    self.frame:Show()
    local own = self.rows[1]
    if own:IsShown() then
        local ok = pcall(ownCooldown, own, own.id)
        if not ok then own.status:SetText("?") end
        if not ok or not own.id then own.progress:SetValue(0) end
    end
    for i = 2, 5 do
        local row = self.rows[i]
        if row:IsShown() then
            local remaining = row.expiry and math.max(0, row.expiry - now) or 0
            row.progress:SetValue(row.id and math.max(0, 1 - remaining / row.seconds) or 0)
            row.status:SetText(not row.id and "—" or remaining > 0 and ("~"..math.ceil(remaining).."s") or "~Ready")
            for _, layer in ipairs(row.layers) do
                if layer.expiry then
                    if layer.expiry <= now then
                        layer:Hide()
                        layer.expiry = nil
                    else
                        layer.progress:SetValue(math.max(0, 1 - (layer.expiry - now) / layer.seconds))
                        layer.timer:SetText("~"..math.ceil(layer.expiry-now).."s")
                    end
                end
            end
        end
    end
end

function tracker:ApplyPosition()
    local s = settings()
    local extra = math.max(0, s.fontSize - 16)
    local width = 212 + extra * 10
    self.frame:SetWidth(width)
    for _, row in ipairs(self.rows) do
        row.width, row.fontSize, row.nameWidth = width, s.fontSize, 96 + extra * 5
        row:SetWidth(width)
        row.name:SetWidth(row.nameWidth)
        row.name:SetFont(STANDARD_TEXT_FONT, s.fontSize, "OUTLINE")
        row.status:SetFont(STANDARD_TEXT_FONT, s.fontSize, "OUTLINE")
        if row.readyText then row.readyText:SetFont(STANDARD_TEXT_FONT, s.fontSize, "OUTLINE") end
        for _, layer in ipairs(row.layers) do
            layer.overlay:SetWidth(width)
            layer.name:SetWidth(row.nameWidth)
            layer.name:SetFont(STANDARD_TEXT_FONT, s.fontSize, "OUTLINE")
            layer.timer:SetFont(STANDARD_TEXT_FONT, s.fontSize, "OUTLINE")
        end
    end
    self.frame:SetScale(s.scale)
    self.frame:ClearAllPoints()
    self.frame:SetPoint("CENTER", UIParent, "CENTER", s.x/s.scale, s.y/s.scale)
end

function tracker:StartPreview()
    if not self.enabled or not addon:CanEdit() then return end
    self.preview = true
    self.frame:Show()
    self.rows[1].cooldown:Clear()
    self.rows[1].ready:SetAlpha(1)
    for i, row in ipairs(self.rows) do
        clearLayers(row)
        colorRow(row, ({"ROGUE", "WARRIOR", "MAGE", "SHAMAN", "PALADIN"})[i])
        row.progress:SetValue(i <= 2 and 1 or (i-2)/4)
        row.icon:SetTexture(C_Spell.GetSpellTexture(({1766, 6552, 2139, 57994, 96231})[i]))
        row.name:SetText(i == 1 and "You" or "Party "..(i-1))
        row.status:SetText(i == 1 and "" or i == 2 and "~Ready" or "~"..i.."s")
        row:Show()
    end
end

function tracker:StopPreview()
    if not self.preview then return end
    self.preview = nil
    self.frame.dragging = nil
    self.frame:StopMovingOrSizing()
    self:ApplyPosition()
    self:RefreshRoster()
    self:Update()
end

function tracker:Enable()
    if not self.frame then
        local frame = CreateFrame("Frame", nil, UIParent)
        self.frame = frame
        frame:SetSize(212, 158)
        frame:SetFrameStrata("LOW")
        frame:SetMovable(true)
        frame:SetClampedToScreen(true)
        frame:RegisterForDrag("LeftButton")
        frame:EnableMouse(true)
        frame:SetScript("OnDragStart", function()
            frame.dragging = true
            frame:StartMoving()
        end)
        local function finishDrag()
            if not frame.dragging then return end
            frame.dragging = nil
            frame:StopMovingOrSizing()
            local x, y = frame:GetCenter()
            local cx, cy = UIParent:GetCenter()
            if x and y and cx and cy then
                local ratio = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
                local position = settings()
                position.x, position.y = x * ratio - cx, y * ratio - cy
            end
            self:ApplyPosition()
        end
        frame:SetScript("OnDragStop", finishDrag)
        frame:SetScript("OnHide", finishDrag)
        self.rows = {}
        for i = 1, 5 do self.rows[i] = newRow(frame, i) end
        self.events = CreateFrame("Frame")
    end
    if self.enabled then self:ApplyPosition(); return end
    self.enabled, self.members, self.nextInspect = true, {}, 0
    self:ApplyPosition()
    self:RefreshRoster()
    if activeKey() then self:ReadMeter(true) end
    local events = self.events
    for _, event in ipairs({"PLAYER_ENTERING_WORLD", "GROUP_ROSTER_UPDATE", "UNIT_PET",
        "PLAYER_SPECIALIZATION_CHANGED", "SPELLS_CHANGED", "INSPECT_READY", "PLAYER_REGEN_DISABLED",
        "CHALLENGE_MODE_START", "CHALLENGE_MODE_COMPLETED", "CHALLENGE_MODE_RESET",
        "DAMAGE_METER_COMBAT_SESSION_UPDATED", "DAMAGE_METER_CURRENT_SESSION_UPDATED", "DAMAGE_METER_RESET"}) do
        events:RegisterEvent(event)
    end
    events:SetScript("OnEvent", function(_, event, arg)
        if event == "INSPECT_READY" then
            self:InspectReady(arg)
        elseif event == "DAMAGE_METER_COMBAT_SESSION_UPDATED" then
            if activeKey() and not self.preview and Enum.DamageMeterType and public(arg) == Enum.DamageMeterType.Interrupts then
                self:ReadMeter(false)
            end
            return
        elseif event == "DAMAGE_METER_CURRENT_SESSION_UPDATED" or event == "DAMAGE_METER_RESET" then
            for _, row in ipairs(self.rows) do row.before, row.entries = nil, nil end
            return
        elseif event == "CHALLENGE_MODE_START" or event == "CHALLENGE_MODE_COMPLETED" or event == "CHALLENGE_MODE_RESET" then
            for _, row in ipairs(self.rows) do
                clearLayers(row)
                row.before, row.entries, row.expiry = nil, nil, nil
            end
        end
        if not self.preview then self:RefreshRoster() end
        self:Update()
    end)
    local elapsed = 0
    events:SetScript("OnUpdate", function(_, delta)
        elapsed = elapsed + delta
        if elapsed >= 0.1 then elapsed = 0; self:Update() end
    end)
    self:Update()
end

function tracker:Disable()
    self.enabled, self.preview, self.pending = false, nil, nil
    if not self.frame then return end
    self.events:UnregisterAllEvents()
    self.events:SetScript("OnUpdate", nil)
    self.frame.dragging = nil
    self.frame:StopMovingOrSizing()
    self.frame:Hide()
    for _, row in ipairs(self.rows) do
        clearLayers(row)
        row.guid, row.before, row.expiry = nil, nil, nil
    end
end

function IsPlayerSpell() return false end
function IsSpellKnown() return false end
-- Run from the addon directory with Lua 5.1+. No game files are modified.
unpack = unpack or table.unpack
local frames, addon = {}, {}
local combat, dead, spec, class = false, false, 250, "DEATHKNIGHT"
local dndAura, dndRestricted
local aura, restricted, failQuery, queries = nil, false, false, 0
local SECRET = setmetatable({}, { __lt = function() error("Secret compared") end,
    __le = function() error("Secret compared") end, __sub = function() error("Secret arithmetic") end })
local methods = {}
local function object(name)
    local o = setmetatable({ name = name, scripts = {}, events = {}, shown = true }, { __index = methods })
    if name then _G[name] = o end
    return o
end
for _, method in ipairs({ "EnableMouseWheel", "SetSize", "SetPoint", "SetFrameStrata", "SetClampedToScreen", "SetMovable",
    "SetHideCountdownNumbers", "RegisterForDrag", "SetFontObject", "SetFont", "SetTextColor", "SetAllPoints", "SetThickness", "SetStartPoint",
    "SetEndPoint", "SetLooping", "SetOffset", "SetDuration", "SetSmoothing", "SetBackdrop",
    "SetBackdropColor", "SetBackdropBorderColor", "ClearAllPoints", "StartMoving", "StopMovingOrSizing",
    "SetFrameLevel", "RegisterForClicks", "SetHighlightTexture", "SetHyperlinksEnabled", "SetWidth", "SetHeight", "SetScrollChild", "SetJustifyH", "SetAutoFocus", "SetNumeric", "SetMaxLetters", "ClearFocus", "SetAlpha" }) do
    methods[method] = function() end
end
function methods:SetStartPoint(point, relativeTo, x, y)
    assert(type(relativeTo) == "table" and type(x) == "number" and type(y) == "number", "Line needs explicit relative frame and offsets")
    self.startPoint = {point, relativeTo, x, y}
end
function methods:SetEndPoint(point, relativeTo, x, y)
    assert(type(relativeTo) == "table" and type(x) == "number" and type(y) == "number", "Line needs explicit relative frame and offsets")
    self.endPoint = {point, relativeTo, x, y}
end
function methods:SetScript(event, callback) self.scripts[event] = callback end
function methods:RegisterEvent(event) self.events[event] = true end
function methods:RegisterUnitEvent(event, unit) self.events[event] = unit end
function methods:UnregisterEvent(event) self.events[event] = nil end
function methods:UnregisterAllEvents() self.events = {} end
function methods:SetScale(value) self.scale = value end
function methods:GetEffectiveScale() return self.scale or 1 end
function methods:GetCenter() return 500, 400 end
function methods:SetHeight(value) self.height = value end
function methods:SetWidth(value) self.width = value end
function methods:SetAlpha(value) self.alpha = value end
function methods:GetStringHeight()
    local _, newlines = (self.text or ""):gsub("\n", "")
    return (newlines + 1) * 14
end
function methods:SetTexture(value) self.texture = value end
function methods:SetFont() self.hasFont = true end
function methods:SetFontObject() self.hasFont = true end
function methods:SetText(value)
    assert(not self.isFontString or self.hasFont, "FontString:SetText(): Font not set")
    self.text = value
end
function methods:HasFocus() return false end
function methods:GetText() return self.text end
function methods:EnableMouse(on) self.mouse = on end
function methods:SetEnabled(on) self.enabled = on end
function methods:SetChecked(on) self.checked = on end
function methods:GetChecked() return self.checked end
function methods:SetColorTexture(r, g, b) self.color = { r, g, b } end
function methods:CreateFontString(name, _, template)
    local region = object(name)
    region.isFontString, region.hasFont = true, template ~= nil
    return region
end
function methods:CreateLine() error("Native Line rendering must not be used") end
function methods:CreateTexture() return object() end
function methods:SetRotation(angle) assert(type(angle) == "number"); self.rotation = angle end
function methods:CreateAnimationGroup() return object() end
function methods:CreateAnimation() return object() end
function methods:Play() self.playing = true end
function methods:Stop() self.playing = false end
function methods:IsPlaying() return self.playing == true end
function methods:Show() self.shown = true end
function methods:IsShown() return self.shown end
function methods:Hide()
    local shown = self.shown
    self.shown = false
    if shown and self.scripts.OnHide then self.scripts.OnHide(self) end
end
function methods:SetShown(on) if on then self:Show() else self:Hide() end end
function CreateFrame(_, name)
    local f = object(name)
    f.TitleText = object()
    frames[#frames + 1] = f
    return f
end
UIParent, UISpecialFrames, SlashCmdList = object(), {}, {}
GameTooltip = object()
Minimap = object()
function methods:GetFrameLevel() return 1 end
function methods:GetWidth() return 140 end
function methods:GetHeight() return 140 end
STANDARD_TEXT_FONT = "test-font"
function InCombatLockdown() return combat end
function UnitClass() return "Death Knight", class end
function GetSpecialization() return 1 end
function GetSpecializationInfo() return spec end
function UnitIsDeadOrGhost() return dead end
function GetTime() return 100 end
function issecretvalue(value) return rawequal(value, SECRET) end
C_Secrets = { ShouldSpellAuraBeSecret = function(id) if id == 188290 then return dndRestricted end; assert(id == 195181); return restricted end }
C_UnitAuras = { GetPlayerAuraBySpellID = function(id)
    if id == 188290 then return dndAura end
    assert(id == 195181)
    queries = queries + 1
    if failQuery then error("Restricted API") end
    return aura
end }
Settings = { RegisterCanvasLayoutCategory = function(panel) return panel end, RegisterAddOnCategory = function() end }

local activeKey, bagCounts, bagQueries = false, {}, 0
C_ChallengeMode = { IsChallengeModeActive = function() return activeKey end }
C_Item = { GetItemIconByID = function(id) return id + 100000 end, GetItemCount = function(id, bank, uses, reagent, account)
    assert(not bank and not uses and not reagent and not account, "Only bag stock counts")
    bagQueries = bagQueries + 1
    return bagCounts[id] or 0
end }
C_Timer = { NewTimer = function(_, callback)
    return { callback = callback, Cancel = function(self) self.cancelled = true end }
end }

SOUNDKIT={RAID_WARNING=1,READY_CHECK=2,ALARM_CLOCK_WARNING_3=3,IG_QUEST_LOG_OPEN=4,MAP_PING=5,LEVEL_UP=6}
for _, file in ipairs({ "ModuleConfig.lua", "SettingsHelper.lua", "ModuleSettingsHelper.lua", "TrackerFrameHelper.lua",
    "Modules/BoneShield.lua", "Modules/DeathAndDecay.lua", "Modules/Consumables.lua", "Modules/Beacons.lua", "Modules/AutoHealthPot.lua", "Modules/DemonSpikes.lua", "Modules/Ironfur.lua", "Modules/IgnorePain.lua", "Modules/HealingSpheres.lua", "Modules/PrePull.lua", "Modules/InterruptTracker.lua", "Modules/FocusAlertInterrupt.lua", "Modules/ResourceOvercap.lua", "Modules/BattleResLust.lua", "Modules/CursorTracking.lua", "AddonSettingsFrameHelper.lua", "ConsumablesSettingsHelper.lua", "BeaconSettingsHelper.lua", "DemonSpikesSettingsHelper.lua", "IronfurSettingsHelper.lua", "IgnorePainSettingsHelper.lua", "HealingSpheresSettingsHelper.lua", "PrePullSettingsHelper.lua", "InterruptTrackerSettingsHelper.lua", "FocusInterruptSettingsHelper.lua", "ResourceOvercapSettingsHelper.lua", "BattleResLustSettingsHelper.lua", "AutoHealthPotSettingsHelper.lua", "CursorTrackingSettingsHelper.lua", "MinimapButtonHelper.lua", "SlashikCombatUtils.lua" }) do
    assert(loadfile(file))("SlashikCombatUtils", addon)
end
local startup = frames[#frames]
startup.scripts.OnEvent(startup, "ADDON_LOADED", "AnotherAddon")
assert(SlashikCombatUtilsDB == nil)
startup.scripts.OnEvent(startup, "ADDON_LOADED", "SlashikCombatUtils")
for key in pairs(addon.moduleConfig) do assert(not addon:IsModuleEnabled(key), "Fresh modules default off") end
addon:SetModuleEnabled("boneShield",true)
local module = addon.modules.boneShield
assert(module.enabled and module.frame:IsShown())
assert(module.events.events.UNIT_AURA == "player")
local checks = 0
local function state(expected, count, timer)
    local actual, stacks, seconds = module:ReadAura()
    assert(actual == expected, actual .. " ~= " .. expected)
    assert(stacks == count)
    if timer ~= nil then assert(seconds == timer) end
    checks = checks + 1
end
state("missing", 0, "")
for _, count in ipairs({ 1, 4, 5, 6, 10 }) do
    aura = { applications = count, expirationTime = 110.2 }
    state(count >= 5 and "healthy" or "low", count, 11)
end
aura.expirationTime = 99
state("healthy", 10, 0)
aura.expirationTime = SECRET
state("healthy", 10, "")
aura.applications = SECRET
state("unknown", SECRET, "")
module:Update()
assert(rawequal(module.frame.count.text, SECRET), "Secret count must reach SetText unchanged")
aura = SECRET
state("unknown", "?", "")
aura = nil
restricted = true
local before = queries
state("unknown", "?", "")
assert(queries == before, "Restricted query should not run")
local instanceCount, instanceID = SECRET, 42
C_UnitAuras.GetAuraApplicationDisplayCount = function(unit, id, minimum)
    assert(unit == "player" and minimum == 1)
    if not rawequal(id, instanceID) then error("Removed aura") end
    return instanceCount
end
restricted = false
aura = { applications = 6, expirationTime = 111, auraInstanceID = 42 }
state("healthy", 6, 11)
restricted = true
state("unknown", SECRET, "")
module:Update()
assert(rawequal(module.frame.count.text, SECRET) and not module.frame.arcs[1].bounce:IsPlaying())
instanceID = 43
state("unknown", "?", "") -- old aura removed
local item = { cooldownID = 7, auraDataUnit = "player", auraInstanceID = SECRET }
local timerText = SECRET
item.Cooldown = { GetCountdownFontString = function()
    return { GetText = function() return timerText end }
end }
local info = { spellID = 195181 }
BuffIconCooldownViewer = { itemFramePool = { EnumerateActive = function()
    return next, { [item] = true }, nil
end } }
C_CooldownViewer = { GetCooldownViewerCooldownInfo = function(id) assert(id == 7); return info end }
instanceID = SECRET
state("unknown", SECRET, SECRET) -- first applied in combat, secret instance ID
module:Update()
assert(rawequal(module.frame.count.text, SECRET))
assert(rawequal(module.frame.timer.text, SECRET), "Secret countdown must reach SetText unchanged")
addon:GetSettings().boneShield.showTimer = false
module:Update()
assert(module.frame.timer.text == "", "Timer setting must hide secret countdown")
addon:GetSettings().boneShield.showTimer = true
timerText = "22"
module:Update()
assert(module.frame.timer.text == "22")
timerText = "21"
module:Update()
assert(module.frame.timer.text == "21", "Countdown must refresh")
item.Cooldown = nil
item.GetDurationFontString = function() return { GetText = function() return SECRET end } end
module:Update()
assert(rawequal(module.frame.timer.text, SECRET), "Buff bar countdown must also work")
item.GetDurationFontString = nil
module:Update()
assert(module.frame.timer.text == "", "Missing source must clear previous countdown")
local displayCount = SECRET
item.GetApplicationsFontString = function()
    return { GetText = function() return displayCount end }
end
C_UnitAuras.GetAuraApplicationDisplayCount = function() error("Instance query forbidden in combat") end
state("unknown", SECRET, "")
module:Update()
assert(rawequal(module.frame.count.text, SECRET), "Mirror native stack text when instance API fails")
assert(module.countSource == "Blizzard stack text")
displayCount = "3"
state("unknown", "3", "")
displayCount = "4"
state("unknown", "4", "") -- label must update, not retain gain-time count
item.auraDataUnit = SECRET
info.selfAura = true
state("unknown", "4", "")
info.selfAura = false
state("unknown", "?", "")
item.auraDataUnit = "player"
displayCount = ""
item.auraDataCached = { applications = 1 }
state("unknown", 1, "")
item.auraDataCached = nil
state("unknown", "?", "")
displayCount = SECRET
info = { spellID = 123 }
state("unknown", "?", "") -- recycled viewer frame must not supply another buff
info = { spellID = SECRET }
state("unknown", "?", "")
info = { spellID = 195181 }
item.auraDataUnit = "target"
state("unknown", "?", "")
BuffIconCooldownViewer, C_CooldownViewer = nil, nil
module.knownInstanceID = nil
C_UnitAuras.GetAuraApplicationDisplayCount = nil
aura = nil
restricted, failQuery = false, true
state("unknown", "?", "")
failQuery = false
module:Update()
assert(module.frame.arcs[1].bounce:IsPlaying())
aura = { applications = 5, expirationTime = 111 }
module:Update()
assert(not module.frame.arcs[1].bounce:IsPlaying())
assert(module.frame.count.text == 5 and module.frame.timer.text == 11)
restricted = true
module:Update()
assert(module.frame.count.text == "?" and not module.frame.arcs[1].bounce:IsPlaying())
restricted = false
spec = 251
module:Update()
assert(not module.frame:IsShown())
module:StartPreview("missing")
assert(module.preview == nil and not module.frame:IsShown(), "Frost cannot preview")
spec = 250
module:StartPreview("missing")
assert(module.preview == "missing")
spec = 252
module:Update()
assert(module.preview == nil and not module.frame:IsShown(), "Spec change ends preview")
spec, class = 250, "MAGE"
module:StartPreview("healthy")
module:Update()
assert(module.preview == nil and not module.frame:IsShown(), "Other classes cannot preview")
class = "DEATHKNIGHT"
spec, dead = 250, true
module:Update()
assert(not module.frame:IsShown())
dead = false
local settings = addon:GetSettings().boneShield
settings.combatOnly = true
module:Update()
assert(not module.frame:IsShown())
combat = true
module:Update()
assert(module.frame:IsShown())
assert(addon:SetModuleEnabled("boneShield", false) == false)
assert(module.enabled)
combat = false
settings.combatOnly = false
addon:ShowSettings()
for _, name in ipairs({ "healthy", "low", "missing" }) do
    module:StartPreview(name)
    assert(module.preview == name and module.frame:IsShown())
    assert(module.frame.arcs[1].bounce:IsPlaying() == (name == "missing"))
end
combat = true
module.events.scripts.OnEvent(module.events, "PLAYER_REGEN_DISABLED")
assert(module.preview == nil and not module.frame.mouse)
combat = false
module:StartPreview("missing")
SlashikCombatUtilsSettingsFrame:Hide()
assert(module.preview == nil)
module:StartPreview("missing")
addon:SetModuleEnabled("boneShield", false)
assert(module.preview == nil and not module.enabled and not module.frame:IsShown())
assert(next(module.events.events) == nil and module.events.scripts.OnUpdate == nil)
assert(not module.frame.arcs[1].bounce:IsPlaying())
module:StopPreview()
assert(not module.frame:IsShown(), "Closing settings must not revive a disabled tracker")
settings.scale = 1.5
addon:SetModuleEnabled("boneShield", true)
assert(module.enabled and module.frame.scale == 1.5)
settings.scale, settings.x = 0 / 0, math.huge
addon:GetSettings()
assert(settings.scale == 1 and settings.x == 0)
SlashCmdList.SLASHIKCOMBATUTILS()
assert(SlashikCombatUtilsSettingsFrame:IsShown())
-- Exercise actual bounce callbacks across the peak and loop boundary.
local curve = module.frame.arcs[1]
curve.SetPoint = function(self, _, _, _, _, y) self.testOffset = y end
module.frame:Render("missing", 0, "", true)
local previous = 0
for tick = 1, 1120 do
    curve.scripts.OnUpdate(curve, 0.001)
    local offset = curve.testOffset
    assert(offset >= 0 and offset <= 13, "Bounce must stay within its travel range")
    assert(math.abs(offset - previous) < 0.074, "Bounce must not jump at turning points")
    if tick == 280 then assert(math.abs(offset - 13) < 0.00001) end
    if tick == 560 then assert(math.abs(offset) < 0.00001) end
    previous = offset
end
module.frame:Render("healthy", 6, "11", true)
assert(curve.scripts.OnUpdate == nil and curve.testOffset == 0, "Stopping must restore the anchor")
-- Right-side timer is independent of Bone Shield and never a spell cooldown.
dndAura = { expirationTime = 108.2 }
assert(module:ReadDeathAndDecayTimer() == 9)
module:StopPreview()
module:Update()
assert(module.frame.rightTimer.text == 9)
dndAura = nil
module:Update()
assert(module.frame.rightTimer.text == "")
dndRestricted = true
local dndInfo = { spellID = 43265, linkedSpellIDs = {188290}, selfAura = true }
local dndText = SECRET
local dndItem = { cooldownID = 8, auraDataUnit = SECRET,
    Cooldown = { GetCountdownFontString = function()
        return { GetText = function() return dndText end }
    end } }
BuffIconCooldownViewer = { itemFramePool = { EnumerateActive = function()
    return next, { [dndItem] = true }, nil
end } }
C_CooldownViewer = { GetCooldownViewerCooldownInfo = function() return dndInfo end }
assert(rawequal(module:ReadDeathAndDecayTimer(), SECRET))
module:Update()
assert(rawequal(module.frame.rightTimer.text, SECRET))
addon:GetSettings().boneShield.showDeathAndDecay = false
module:Update()
assert(module.frame.rightTimer.text == "")
addon:GetSettings().boneShield.showDeathAndDecay = true
dndInfo = { spellID = 195181 }
assert(module:ReadDeathAndDecayTimer() == "", "Do not mirror Bone Shield on the right")
dndInfo = { spellID = 188290 }
dndItem.auraDataUnit = "target"
assert(module:ReadDeathAndDecayTimer() == "", "Do not track target buffs")
BuffIconCooldownViewer = nil
assert(module:ReadDeathAndDecayTimer() == "", "No source must clear the timer")
local settingsWindow = SlashikCombatUtilsSettingsFrame
addon:RegisterModule("testModule", { title = "Test module", description = "Test settings page", Enable = function() end, Disable = function() end })
local builds = 0
addon:RegisterModuleSettings("testModule", function(panel) builds = builds + 1; panel.testBuilt = true end)
module:StartPreview("healthy")
addon:SelectSettingsModule("testModule")
assert(module.preview == nil, "Switching pages ends previous preview")
assert(settingsWindow.pages.testModule:IsShown() and not settingsWindow.pages.boneShield:IsShown())
assert(settingsWindow.pages.testModule.testBuilt)
addon:SelectSettingsModule("boneShield")
assert(settingsWindow.pages.boneShield:IsShown() and not settingsWindow.pages.testModule:IsShown())
addon:SelectSettingsModule("testModule")
assert(builds == 1, "Reuse page controls")
addon:SelectSettingsModule("boneShield")
addon:SetModuleEnabled("boneShield", false)
settingsWindow.rows.boneShield.scripts.OnClick()
assert(not addon:IsModuleEnabled("boneShield"), "Selection must not enable the module")
assert(settingsWindow.pages.boneShield:IsShown(), "Disabled settings remain inspectable")
addon:SetModuleEnabled("boneShield", true)
print("PASS: " .. checks .. " aura cases; startup, lifecycle, visibility, previews, animation, settings and secret guards")


-- Consumables: categories are OR groups and empty categories are ignored.
combat = false
local consumables = addon.modules.consumables
assert(not consumables.enabled and not consumables.timer, "Consumables must start disabled")
assert(not addon:IsModuleEnabled("consumables"))
addon:SetModuleEnabled("consumables", true)
assert(addon:GetSettings().modules.consumables == true, "Saved opt-in survives defaults")
assert(consumables.enabled)
local function flush()
    local timer = consumables.timer
    if timer and not timer.cancelled then timer.callback() end
end
flush()
assert(not consumables.warning)
consumables:SetSelected(241321, true)
consumables:SetSelected(241324, true)
consumables:SetSelected(241304, true)
flush()
assert(consumables.warning:IsShown())
local missing = consumables:GetMissing()
assert(#missing == 2 and #missing[1].choices == 2)
assert(consumables.warning.text.text:find("Silvermoon Health Potion", 1, true))
bagCounts[241326] = 5
assert(#consumables:GetMissing() == 2, "Unselected flasks must not satisfy selection")
bagCounts[241324] = 1
missing = consumables:GetMissing()
assert(#missing == 1 and missing[1].title == "Health Potions")
bagCounts[241304] = 2
consumables:Check()
assert(not consumables.warning:IsShown())
bagCounts[241304] = nil
consumables:OnEvent("BAG_UPDATE_DELAYED"); flush()
assert(consumables.warning:IsShown())
consumables.warning:Hide()
consumables:OnEvent("BAG_UPDATE_DELAYED"); flush()
assert(not consumables.warning:IsShown(), "Dismissed list must not spam on every bag event")
consumables:Check(true)
assert(consumables.warning:IsShown(), "Manual check reopens dismissed reminder")
consumables:Schedule()
local pending = consumables.timer
local before = bagQueries
combat = true
consumables:OnEvent("PLAYER_REGEN_DISABLED")
assert(pending.cancelled and not consumables.warning:IsShown())
consumables:Check(true)
assert(bagQueries == before, "No bag reads in combat")
combat = false
consumables:OnEvent("PLAYER_REGEN_ENABLED"); flush()
-- Start event protects the countdown even before the API reports an active key.
consumables:OnEvent("CHALLENGE_MODE_START")
before = bagQueries
consumables:Check(true)
consumables:OnEvent("BAG_UPDATE_DELAYED"); flush()
consumables:OnEvent("PLAYER_REGEN_ENABLED"); flush()
assert(bagQueries == before and not consumables.warning:IsShown())
activeKey = true
consumables:OnEvent("PLAYER_ENTERING_WORLD"); flush()
consumables:Check(true)
assert(bagQueries == before, "Reload/zone inside an active key stays suppressed")
consumables:Disable(); consumables:Enable(); flush()
assert(bagQueries == before, "Enabling inside a key stays suppressed")
activeKey = false
before = bagQueries
consumables:OnEvent("CHALLENGE_MODE_COMPLETED"); flush()
assert(bagQueries == before and not consumables.warning:IsShown(), "Key completion does not check")
consumables:OnEvent("READY_CHECK"); flush()
consumables:OnEvent("PLAYER_REGEN_ENABLED"); flush()
assert(bagQueries == before, "Ready checks and combat end do not check")
assert(not consumables.events.events.READY_CHECK and not consumables.events.events.PLAYER_REGEN_ENABLED)
consumables:OnEvent("BAG_UPDATE_DELAYED"); flush()
assert(consumables.warning:IsShown(), "Bag updates still check after a key")
consumables:OnEvent("CHALLENGE_MODE_START")
before = bagQueries
consumables:OnEvent("CHALLENGE_MODE_RESET"); flush()
assert(not consumables:IsSuppressed())
assert(bagQueries == before and not consumables.warning:IsShown(), "Key reset does not check")
bagCounts[241304] = SECRET
consumables:Check()
assert(not consumables.warning:IsShown(), "Unknown stock must not become a false missing alert")
bagCounts[241304] = nil
consumables:Schedule()
pending = consumables.timer
addon:SetModuleEnabled("consumables", false)
assert(pending.cancelled and not next(consumables.events.events))
before = bagQueries
pending.callback()
assert(bagQueries == before and not consumables.warning:IsShown())
assert(consumables:GetSelections()[241304], "Disabling preserves selections")
addon:SelectSettingsModule("consumables")
assert(settingsWindow.pages.consumables:IsShown())
assert(not settingsWindow.pages.boneShield:IsShown())
local itemChecks = 0
for _, frame in ipairs(frames) do
    if frame.module == "consumables" and frame.read then
        itemChecks = itemChecks + 1
        assert(not frame.enabled, "Disabled module controls are dimmed and disabled")
    end
end
assert(itemChecks == 11)
addon:SetModuleEnabled("consumables", true)
consumables:SetSelected(241308, true)
consumables:SetSelected(241288, true)
bagCounts[241288], bagCounts[241304] = 1, 1
assert(#consumables:GetMissing() == 0, "Any selected battle potion satisfies its category")
consumables:SetSelected(241304, false)
bagCounts[241304] = nil
assert(#consumables:GetMissing() == 0, "Deselected category is ignored")
print("PASS: consumables selection, bags-only counts, dismissal, combat/key suppression, lifecycle and settings")

consumables:SetSelected(243734, true)
consumables:SetSelected(243738, true)
consumables:SetSelected(242275, true)
consumables:SetSelected(255847, true)
missing = consumables:GetMissing()
assert(#missing == 2 and missing[1].title == "Enchanting" and missing[2].title == "Food")
bagCounts[243738] = 1
missing = consumables:GetMissing()
assert(#missing == 1 and missing[1].title == "Food")
bagCounts[255847] = 1
assert(#consumables:GetMissing() == 0)
bagCounts[243738], bagCounts[255847] = nil, nil
bagCounts[243734], bagCounts[242275] = 1, 1
assert(#consumables:GetMissing() == 0, "Either selected oil or food satisfies its own category")
print("PASS: Enchanting and Food alternatives")

-- Exact quality variants from the player's bag screenshots.
SlashikCombatUtilsCharDB.settings.consumables.selected = {
    [241322] = true, [241308] = true, [243734] = true,
}
bagCounts = {}
assert(#consumables:GetMissing() == 3)
consumables:Check(true)
assert(consumables.warning:IsShown())
bagCounts = { [241323] = 3, [241309] = 27, [243733] = 38 }
consumables:OnEvent("BAG_UPDATE_DELAYED"); flush()
assert(#consumables:GetMissing() == 0 and not consumables.warning:IsShown(), "Owned quality variants clear warning")
bagCounts[241323] = nil
missing = consumables:GetMissing()
assert(#missing == 1 and missing[1].title == "Flasks")
bagCounts = { [241322] = 1, [241308] = 1, [243734] = 1 }
assert(#consumables:GetMissing() == 0, "Original quality IDs remain supported")
print("PASS: screenshot quality variants and existing saved selections")

-- Each ranked consumable accepts either quality independently under one saved checkbox.
local ranked = 0
for _, group in ipairs(consumables.groups) do
    for _, item in ipairs(group.items) do
        if item.variants then
            ranked = ranked + 1
            assert(#item.variants == 2)
            SlashikCombatUtilsCharDB.settings.consumables.selected = { [item.id] = true }
            bagCounts = {}
            assert(#consumables:GetMissing() == 1)
            for _, variant in ipairs(item.variants) do
                bagCounts = { [variant] = 1 }
                assert(#consumables:GetMissing() == 0, "Quality variant missing: " .. variant)
            end
        end
    end
end
assert(ranked == 9, "All flasks, potions and weapon consumables have both qualities")
print("PASS: both quality variants for all nine ranked consumables")

SlashikCombatUtilsCharDB.settings.consumables.selected = { [241308] = true }
assert(consumables:GetMinimum(241308) == 1)
consumables:SetMinimum(241308, "20")
bagCounts = { [241308] = 9, [241309] = 10 }
assert(#consumables:GetMissing() == 1)
bagCounts[241309] = 11
assert(#consumables:GetMissing() == 0, "Combine qualities at the exact minimum")
consumables:SetMinimum(241308, "21")
assert(consumables:GetMissing()[1].choices[1]:find("minimum 21", 1, true))
for _, invalid in ipairs({ "", "abc", 0, -1, 1.5, 10000 }) do
    consumables:SetMinimum(241308, invalid)
    assert(consumables:GetMinimum(241308) == 21)
end
consumables:SetSelected(241288, true)
consumables:SetMinimum(241288, 5)
bagCounts = { [241308] = 20, [241288] = 4 }
assert(#consumables:GetMissing() == 1, "Different items cannot pool quantities")
bagCounts[241288] = 5
assert(#consumables:GetMissing() == 0, "Any selected item meeting its minimum suffices")
combat = true
consumables:SetMinimum(241288, 10)
assert(consumables:GetMinimum(241288) == 5)
combat = false
local boxes = 0
for _, frame in ipairs(frames) do
    if frame.module == "consumables" and frame.itemID then
        boxes = boxes + 1
        if frame.itemID == 241308 then
            frame:SetText("30")
            frame.scripts.OnEnterPressed(frame)
            assert(consumables:GetMinimum(241308) == 30)
            frame:SetText("0")
            frame.scripts.OnEditFocusLost(frame)
            assert(frame:GetText() == "30")
        end
    end
end
assert(boxes == 11)
consumables:Disable(); consumables:Enable()
assert(consumables:GetMinimum(241308) == 30, "Minimums persist through module toggles")
print("PASS: per-item minimums, mixed qualities, validation, combat guard and quantity controls")

local selectedPage = settingsWindow.selectedModule
local enabledBefore = addon:IsModuleEnabled("consumables")
settingsWindow.rows.consumables.up.scripts.OnClick()
assert(addon:GetModuleDisplayOrder()[1] == "consumables")
assert(addon:GetSettings().moduleOrder[1] == "consumables", "Order is saved")
assert(not settingsWindow.rows.consumables.up.enabled)
assert(settingsWindow.selectedModule == selectedPage)
assert(addon:IsModuleEnabled("consumables") == enabledBefore)
combat = true
addon:MoveModule("consumables", 1)
assert(addon:GetModuleDisplayOrder()[1] == "consumables")
combat = false
settingsWindow.rows.consumables.down.scripts.OnClick()
assert(addon:GetModuleDisplayOrder()[1] == "boneShield")
addon:GetSettings().moduleOrder = { "unknown", "consumables", "consumables" }
local cleanOrder = addon:GetModuleDisplayOrder()
assert(cleanOrder[1] == "consumables" and cleanOrder[2] == "boneShield" and #cleanOrder == #addon.moduleOrder)
assert(addon.moduleOrder[1] == "boneShield", "Display ordering does not change startup order")
print("PASS: saved module ordering, arrows, boundaries, stale entries and combat guard")

local modified, clicked, searched, inspected = false, nil, nil, nil
function IsModifiedClick() return modified end
function HandleModifiedItemClick(text) clicked = text end
function SetItemRef(link) inspected = link end
C_Item.GetItemNameByID = function() return "Localized potion name" end
AuctionHouseFrame = {
    IsShown = function() return true end,
    SetSearchText = function(_, text) searched = text; return true end,
}
local linkText = "|Hitem:241308|h[Light's Potential]|h"
consumables:ClickItem("item:241308", linkText, "LeftButton")
assert(searched == "Localized potion name" and not inspected)
modified = true
consumables:ClickItem("item:241308", linkText, "LeftButton")
assert(clicked == linkText)
modified = false
AuctionHouseFrame = nil
consumables:ClickItem("item:241308", linkText, "LeftButton")
assert(inspected == "item:241308")
print("PASS: item links fill native Auction House search, forward modified clicks and open item tooltips")

for _, frame in ipairs(frames) do
    if frame.events.PLAYER_LOGIN then frame.scripts.OnEvent(frame, "PLAYER_LOGIN") end
end
local minimapButton = SlashikCombatUtilsMinimapButton
assert(minimapButton, "Minimap button is created on login")
local previousShow, opened = addon.ShowSettings, 0
addon.ShowSettings = function() opened = opened + 1 end
minimapButton.scripts.OnClick(minimapButton, "LeftButton")
assert(opened == 1, "Left-click opens settings")
addon.ShowSettings = previousShow
minimapButton.scripts.OnDragStart(minimapButton)
assert(minimapButton.scripts.OnUpdate)
minimapButton.scripts.OnDragStop(minimapButton)
assert(not minimapButton.scripts.OnUpdate)
print("PASS: minimap button login, settings click and drag cleanup")

local beacon = addon.modules.beacons
class, spec, dead, combat = "PALADIN", 65, false, false
local talented, grouped, raid, restrictedBeacon = true, true, false, false
local visible, deaths, own = {}, {}, {}
C_SpellBook = { IsSpellKnown = function(id) assert(id == 156910); return talented end }
C_Spell = { GetSpellName = function(id) return tostring(id) end, GetSpellTexture = function(id) return id end }
C_Secrets.ShouldSpellAuraBeSecret = function() return restrictedBeacon end
function IsInGroup() return grouped end
function IsInRaid() return raid end
function GetNumGroupMembers() return 2 end
function GetNumSubgroupMembers() return 1 end
function UnitIsConnected() return true end
function UnitIsVisible(unit) return visible[unit] ~= false end
function UnitIsDeadOrGhost(unit) return deaths[unit] or false end
function UnitIsUnit(a, b) return a == b end
C_UnitAuras.GetAuraDataByIndex = function(unit, index, filter)
    assert(filter == "HELPFUL")
    if restrictedBeacon then return SECRET end
    local auras = {}
    for _, spellID in ipairs({53563, 156910}) do
        local value = own[unit .. spellID]
        if rawequal(value, SECRET) then return SECRET end
        if value then auras[#auras + 1] = { spellId = spellID, name = tostring(spellID), sourceUnit = "player" } end
    end
    return auras[index]
end
addon:SetModuleEnabled("beacons",true)
beacon:Update()
assert(beacon.frame:IsShown() and beacon.icons[1]:IsShown() and beacon.icons[2]:IsShown())
own.party153563, own.player156910 = {}, {}
beacon:Update()
assert(not beacon.frame:IsShown())
deaths.party1 = true
beacon:Update()
assert(beacon.icons[1]:IsShown() and not beacon.icons[2]:IsShown(), "Death removes coverage")
deaths.party1 = false
own.party153563 = nil
combat = true
beacon:Update()
assert(beacon.icons[1]:IsShown(), "Readable combat auras can trigger warnings")
restrictedBeacon = true
beacon:Update()
assert(not beacon.frame:IsShown() and beacon.status[1] == "unknown")
restrictedBeacon = false
own.party153563 = SECRET
beacon:Update()
assert(beacon.status[1] == "unknown" and not beacon.icons[1]:IsShown())
own.party153563 = nil
visible.party1 = false
beacon:Update()
assert(beacon.status[1] == "missing" and beacon.icons[1]:IsShown(), "Invisible members must not suppress local warning")
visible.party1 = true
combat = false
raid = true
own = { raid153563 = {}, raid2156910 = {} }
beacon:Update()
assert(not beacon.frame:IsShown(), "Raid unit tokens are supported")
talented = false
beacon:Update()
assert(beacon.status[1] == "inactive")
talented = true
grouped = false
beacon:Update()
assert(not beacon.frame:IsShown())
beacon:StartPreview()
assert(beacon.frame:IsShown())
combat = true
beacon:Update()
assert(not beacon.preview and not beacon.frame:IsShown())
combat = false
addon:SelectSettingsModule("beacons")
assert(settingsWindow.pages.beacons:IsShown())
beacon:Disable()
assert(not next(beacon.events.events) and not beacon.events.scripts.OnUpdate)
print("PASS: beacon ownership filter, death, party/raid, talent gate, combat, secret guards, preview and settings")

beacon.enabled = true
grouped, raid, talented, combat = true, false, true, false
local originalIndex = C_UnitAuras.GetAuraDataByIndex
C_Secrets.ShouldSpellAuraBeSecret = function() return true end
own = {}
beacon:Update()
assert(beacon.status[1] == "missing", "Potential secrecy must not block a readable dungeon scan")
C_UnitAuras.GetAuraDataByIndex = function(unit, index)
    if index == 1 then return {spellId = 53563, sourceUnit = "party1"} end
    if index == 2 then return {spellId = 53563, sourceUnit = "player"} end
end
assert(beacon:Scan(53563) == "present", "Find own beacon after another paladin's")
C_UnitAuras.GetAuraDataByIndex = function(unit, index)
    if index == 1 then return {spellId = 53563, sourceUnit = "party1"} end
end
assert(beacon:Scan(53563) == "missing", "Another paladin's beacon does not count")
C_UnitAuras.GetAuraDataByIndex = function(unit, index)
    if index == 1 then return {spellId = SECRET, name = "53563", sourceUnit = "player"} end
end
assert(beacon:Scan(53563) == "present", "Readable name can identify a beacon")
C_UnitAuras.GetAuraDataByIndex = function(unit, index)
    if index == 1 then return {spellId = 53563, sourceUnit = SECRET} end
end
assert(beacon:Scan(53563) == "unknown", "Restricted ownership cannot prove missing")
C_UnitAuras.GetAuraDataByIndex = function() error("restricted") end
assert(beacon:Scan(53563) == "unknown")
print("PASS: indexed beacon scanning, potential secrecy, other casters and readable-name fallback")

C_UnitAuras.GetAuraDataByIndex = function() return nil end
visible.party1 = false
assert(beacon:Scan(53563) == "missing")
local visibleAPI = UnitIsVisible
function UnitIsVisible(unit) if unit == "party1" then return nil end; return true end
assert(beacon:Scan(53563) == "missing", "Nil visibility means out of view")
function UnitIsVisible() return false end
assert(beacon:Scan(53563) == "unknown", "No checked members is not proof of missing")
function UnitIsVisible(unit) if unit == "party1" then return SECRET end; return true end
assert(beacon:Scan(53563) == "unknown", "Secret visibility remains unknown")
UnitIsVisible = visibleAPI
visible.party1 = true
local connectionAPI = UnitIsConnected
function UnitIsConnected(unit) return unit ~= "party1" end
assert(beacon:Scan(53563) == "missing", "Offline members are skipped")
UnitIsConnected = connectionAPI
print("PASS: out-of-view/offline members skipped; secret visibility and empty coverage guarded")

local health=addon.modules.autoHealthPot
assert(not health.enabled)
combat=false
local macroBody, writes, exists = nil, 0, false
function UnitGUID() return "test-player" end
function GetMacroIndexByName() return exists and 121 or 0 end
function GetMacroInfo() return "SCU Health Pot", 134400, macroBody end
function GetNumMacros() return 0, 0 end
function CreateMacro(name, icon, body, character)
    assert(not combat and character and name == "SCU Health Pot")
    macroBody=body; exists=true; writes=writes+1; return 121
end
function EditMacro(index,name,icon,body)
    assert(not combat and index == 121); macroBody=body; writes=writes+1; return index
end
C_Item.GetItemCount=function(id,bank,uses,reagent,account)
    assert(not bank and uses and not reagent and not account)
    return bagCounts[id] or 0
end
bagCounts={ [5512]=3, [271883]=5, [241304]=5, [258138]=5 }
addon:SetModuleEnabled("autoHealthPot",true)
health:Update()
assert(macroBody == "#showtooltip\n/stopcasting\n/castsequence [@player] reset=combat/60 item:5512, item:271883")
local previousWrites=writes
health:Update(); assert(writes == previousWrites, "Do not rewrite unchanged macros")
bagCounts[271884]=1; health:Update()
assert(macroBody:find("item:271884",1,true) and not macroBody:find("item:271883",1,true))
health:Move(271884,-1); health:Update()
assert(macroBody:find("item:271884, item:5512",1,true))
health:Settings().selected[271884]=false; health:Update()
assert(macroBody:find("item:241304",1,true))
combat=true; previousWrites=writes
bagCounts={ [258138]=1 }; health:Request()
assert(health.pending and writes == previousWrites)
combat=false; health.events.scripts.OnEvent(); health.timer.callback()
assert(macroBody:find("item:258138",1,true) and not macroBody:find("5512",1,true))
bagCounts={}; health:Update(); assert(macroBody == "#showtooltip")
macroBody="user edited macro"; health:Update()
assert(macroBody == "user edited macro", "Never overwrite manually edited macros")
exists=false
function GetNumMacros() return 0,18 end
previousWrites=writes; health:Update(); assert(writes == previousWrites)
addon:SelectSettingsModule("autoHealthPot")
assert(settingsWindow.pages.autoHealthPot:IsShown())
health:Request(); local timer=health.timer
health:Disable(); assert(timer.cancelled and not next(health.events.events))
timer.callback(); assert(writes == previousWrites)
print("PASS: auto health pot ordering, qualities, one potion, combat deferral, ownership, slots and lifecycle")

health:Settings().order={5512,271884,241305,258138}
health:Settings().selected={}
assert(health:Order()[1].id == 224464, "New stone becomes first in existing saved priorities")
bagCounts={ [224464]=3, [271884]=2 }
assert(health:Build():find("item:224464, item:271884",1,true))
health:Settings().selected[224464]=false
assert(not health:Build():find("224464",1,true))
health:Settings().selected[224464]=true
health.enabled=true
health:Move(224464,1)
assert(health:Order()[1].id == 5512 and health:Order()[2].id == 224464, "User can change new default priority")
print("PASS: Demonic Healthstone priority migration, sequence and checkbox")

-- Simulate reload text normalization while keeping the persisted ownership record.
exists=true
health:Settings().order={224464,5512,271884,241305,258138}
local oldBody="#showtooltip\n/stopcasting\n/castsequence [@player] reset=combat item:258138"
health:Settings().ownedBodies["test-player"]=oldBody
macroBody=oldBody:gsub("\n", "\r\n") .. "\r\n"
bagCounts={ [224464]=3, [258138]=67 }
local rawEdit=EditMacro
function EditMacro(index,name,icon,body)
    local result=rawEdit(index,name,icon,body)
    macroBody=macroBody .. "\n"
    return result
end
health:Update()
assert(macroBody:find("item:224464, item:258138",1,true), "Reload updates the owned potion macro with Demonic Healthstone")
assert(health.message:find("Macro ready",1,true), "Readback accepts the client's final newline")
previousWrites=writes
health:Update()
assert(writes == previousWrites, "Normalized text does not cause repeated edits")
macroBody=macroBody .. "/say manual change"
health:Update()
assert(writes == previousWrites, "Real command edits still prevent automatic replacement")
print("PASS: reloaded macro line endings, Demonic Healthstone update, readback and manual edit protection")

-- Existing ownership records keep the previous combat-only body during migration.
macroBody=oldBody
health:Settings().ownedBodies["test-player"]=oldBody
health:Update()
assert(macroBody:find("reset=combat/60 item:224464, item:258138",1,true), "Existing macro gains inactivity fallback without losing item order")
assert(health.message:find("Macro ready",1,true))
print("PASS: combat-only macro migrates to combat plus inactivity reset")

-- Simulate switching characters by loading separate per-character SavedVariables.
local legacy = {
    modules={consumables=true, autoHealthPot=true, beacons=false},
    consumables={selected={[241308]=true}, minimums={[241308]=12}},
    autoHealthPot={order={224464,258138}, selected={[5512]=false}, ownedBodies={ ["test-player"]=oldBody }},
    boneShield={x=42,y=80,scale=1.2}, beacons={x=100,bounce=false},
    moduleOrder={"autoHealthPot","consumables"}, minimapAngle=2,
}
SlashikCombatUtilsDB={settings=legacy}
SlashikCombatUtilsCharDB=nil
local first=addon:GetSettings()
local firstDB=SlashikCombatUtilsCharDB
assert(first ~= legacy and first.consumables ~= legacy.consumables)
assert(first.consumables.minimums[241308] == 12 and first.boneShield.x == 42)
assert(first.autoHealthPot.ownedBodies["test-player"] == oldBody)
first.modules.consumables=false
first.consumables.minimums[241308]=40
first.autoHealthPot.order[1]=258138
first.boneShield.x=-50
first.moduleOrder[1]="beacons"
first.minimapAngle=3
SlashikCombatUtilsCharDB=nil
local second=addon:GetSettings()
assert(second.modules.consumables and second.consumables.minimums[241308] == 12)
assert(second.autoHealthPot.order[1] == 224464 and second.boneShield.x == 42)
assert(second.moduleOrder[1] == "autoHealthPot" and second.minimapAngle == 2)
second.modules.beacons=true
assert(not first.modules.beacons and not legacy.modules.beacons)
SlashikCombatUtilsCharDB=firstDB
assert(addon:GetSettings() == first and first.consumables.minimums[241308] == 40, "Reload never migrates twice")
SlashikCombatUtilsDB=nil
SlashikCombatUtilsCharDB=nil
local fresh=addon:GetSettings()
assert(fresh.modules.consumables == false and fresh.modules.autoHealthPot == false)
assert(fresh.boneShield.x == 0)
print("PASS: per-character migration, nested isolation, reload persistence, macro ownership and fresh defaults")

function UnitIsDeadOrGhost() return dead end
local spikes=addon.modules.demonSpikes
class,spec,dead,combat="DEMONHUNTER",581,false,false
local spikesAura, spikesRestricted, furyValue, soulsValue = nil,false,75,4
C_Secrets.ShouldSpellAuraBeSecret=function(id) assert(id==203819); return spikesRestricted end
C_UnitAuras.GetPlayerAuraBySpellID=function(id) assert(id==203819); return spikesAura end
function UnitPower(unit,power) assert(unit=="player" and power==17); return furyValue end
C_Spell.GetSpellCastCount=function(id) assert(id==228477); return soulsValue end
BuffIconCooldownViewer=nil; BuffBarCooldownViewer=nil
assert(not addon:IsModuleEnabled("demonSpikes"), "New tracker defaults off")
assert(not addon:IsModuleEnabled("testModule"), "Unconfigured future modules default off")
addon:SetModuleEnabled("demonSpikes", true)
assert(addon:GetSettings().modules.demonSpikes == true, "Explicit enable persists")
assert(spikes.frame:IsShown() and spikes.frame.count.text==0)
assert(spikes.frame.timer.text==75 and spikes.frame.rightTimer.text==4)
assert(spikes.frame.arcs[1].bounce:IsPlaying())
spikesAura={expirationTime=108.2}; spikes:Update()
assert(spikes.frame.count.text==9 and not spikes.frame.arcs[1].bounce:IsPlaying())
assert(spikes.frame.arcs[1].lines[1].color[2]==1)
spikesAura=nil; addon:GetSettings().demonSpikes.bounce=false; spikes:Update()
assert(not spikes.frame.arcs[1].bounce:IsPlaying())
addon:GetSettings().demonSpikes.bounce=true
combat=true; spikesRestricted=true; furyValue=SECRET; soulsValue=SECRET
spikes:Update()
assert(rawequal(spikes.frame.timer.text,SECRET) and rawequal(spikes.frame.rightTimer.text,SECRET))
assert(not spikes.frame.arcs[1].bounce:IsPlaying(), "Restricted aura cannot trigger false missing warning")
local viewerItem={cooldownID=99,auraDataUnit="player", GetDurationFontString=function() return {GetText=function() return SECRET end} end}
BuffIconCooldownViewer={itemFramePool={EnumerateActive=function() local done=false; return function() if not done then done=true; return viewerItem end end end}}
C_CooldownViewer={GetCooldownViewerCooldownInfo=function() return {spellID=203819} end}
spikes:Update(); assert(rawequal(spikes.frame.count.text,SECRET), "Opaque countdown reaches center text")
C_CooldownViewer.GetCooldownViewerCooldownInfo=function() return {spellID=999} end
spikes:Update(); assert(spikes.frame.count.text=="", "Ignore recycled viewer entry")
spikesRestricted=false; spikesAura={expirationTime=SECRET}
spikes:Update(); assert(spikes.frame.arcs[1].lines[1].color[2]==1)
combat=false; spikesAura=nil; furyValue=0; soulsValue=0
addon:GetSettings().demonSpikes.combatOnly=true; spikes:Update(); assert(not spikes.frame:IsShown())
spikes:StartPreview("missing"); assert(spikes.frame:IsShown() and spikes.frame.arcs[1].bounce:IsPlaying())
combat=true; spikes.events.scripts.OnEvent(nil,"PLAYER_REGEN_DISABLED"); assert(not spikes.preview)
combat=false; addon:GetSettings().demonSpikes.combatOnly=false
spikes:StartPreview("healthy"); spec=577; spikes:Update(); assert(not spikes.preview and not spikes.frame:IsShown())
spec=581; dead=true; spikes:Update(); assert(not spikes.frame:IsShown())
dead=false; class="DEATHKNIGHT"; spikes:Update(); assert(not spikes.frame:IsShown())
class="DEMONHUNTER"; spikes:Update(); assert(spikes.frame:IsShown())
addon:SelectSettingsModule("demonSpikes"); assert(settingsWindow.pages.demonSpikes:IsShown())
spikes:Disable(); assert(not spikes.frame:IsShown() and not next(spikes.events.events) and not spikes.events.scripts.OnUpdate)
print("PASS: Vengeance gate, Fury/souls, buff duration, colors/bounce, secret display, viewer recycling, previews and lifecycle")

local focus=addon.modules.focusInterrupt
focus:Disable()
assert(not addon:IsModuleEnabled("focusInterrupt"))
assert(addon:GetSettings().focusInterrupt.ttsMode==false)
assert(addon:GetSettings().focusInterrupt.soundName=="Auction Window Close")
addon:GetSettings().focusInterrupt.ttsMode=true
class,spec,combat="DEATHKNIGHT",250,false
local now, enemy, cast, immune, spoken, sounded=100,true,nil,false,0,0
function GetTime() return now end
function UnitCanAttack() return enemy end
function UnitCastingInfo() return cast,nil,nil,nil,nil,nil,nil,immune end
function UnitChannelInfo() return nil end
function IsPlayerSpell(id) return id==47528 end
function IsSpellKnown() return false end
function GetSpellBaseCooldown() return 15000 end
C_Spell.GetSpellCooldown=function() return {startTime=0,duration=0} end
C_ClassTalents=nil; C_Traits=nil
Enum=Enum or {}; Enum.TtsVoiceType={Standard=0}
C_TTSSettings={GetVoiceOptionID=function() return 0 end}
C_VoiceChat={SpeakText=function(_,message) assert(message=="Interrupt"); spoken=spoken+1 end}
function PlaySound() sounded=sounded+1 end
function PlaySoundFile(file) assert(file==567499); sounded=sounded+1 end
addon:SetModuleEnabled("focusInterrupt",true)
focus:Check(); assert(spoken==0)
cast="Danger"; focus:Event("UNIT_SPELLCAST_START","focus"); focus:Check(); assert(spoken==1)
focus:Check(); assert(spoken==1, "No repeated alert every update")
now=102; focus:Event("UNIT_SPELLCAST_SUCCEEDED","player",nil,47528)
focus:Event("UNIT_SPELLCAST_START","focus"); focus:Check(); assert(spoken==1,"Cooldown suppresses alert")
now=117; focus:Check(); assert(spoken==2,"Ready mid-cast alerts")
now=120; enemy=false; focus:Event("UNIT_SPELLCAST_START","focus"); focus:Check(); assert(spoken==2)
enemy=true; immune=true; focus:Check(); assert(spoken==2,"Skip readable immune casts")
immune=false; now=122; focus:Event("PLAYER_FOCUS_CHANGED"); focus:Check(); assert(spoken==3)
addon:GetSettings().focusInterrupt.ttsMode=false; focus:TestAlert(); assert(sounded==1)
focus:Event("UNIT_SPELLCAST_START","focus"); focus:Disable(); now=130; focus:Check()
assert(spoken==3 and sounded==1 and not next(focus.events.events) and not focus.events.scripts.OnUpdate)
function IsPlayerSpell() return false end
focus:Enable(); focus:Check(); assert(sounded==1,"No known interrupt means no alerts")
focus:Disable(); function IsPlayerSpell(id) return id==47528 end
C_Spell.GetSpellCooldown=function() return {startTime=125,duration=15} end
focus:Enable(); focus:Check(); assert(sounded==1,"Reload with active cooldown does not report ready")
now=141; focus:Check(); assert(sounded==2)
C_Spell.GetSpellCooldown=function() return {startTime=SECRET,duration=SECRET} end
focus:Event("PLAYER_REGEN_ENABLED")
focus:Event("UNIT_SPELLCAST_SUCCEEDED","player",nil,SECRET)
addon:SelectSettingsModule("focusInterrupt"); assert(settingsWindow.pages.focusInterrupt:IsShown())
focus:Disable()
print("PASS: focus alerts, throttle, cooldown, focus changes, friendly/immune filtering, sound, disabled cleanup and secret guards")

-- Channel starts and cancellation use the same alert path as normal casts.
cast=nil; now=200
C_Spell.GetSpellCooldown=function() return {startTime=0,duration=0} end
function UnitChannelInfo() return "Channel",nil,nil,nil,nil,nil,false end
focus:Enable(); focus:Event("UNIT_SPELLCAST_CHANNEL_START","focus"); focus:Check()
assert(sounded==3,"Channel start alerts")
function UnitChannelInfo() return nil end
focus:Event("UNIT_SPELLCAST_CHANNEL_STOP","focus"); now=202; focus:Check()
assert(sounded==3,"Stopped channels do not alert")
focus:Event("UNIT_SPELLCAST_START","focus"); focus:Disable(); focus:TestAlert()
assert(sounded==3,"Pending and test alerts respect disabled module")
print("PASS: focus channel start/stop and disabled test alerts")

-- Battle Ress and Lust uses shared charges and the player's lockout only.
function methods:Clear() self.cooldown = nil end
function methods:SetCooldown(start, duration, rate) self.cooldown = {start, duration, rate} end
local battle=addon.modules.battleResLust
assert(not addon:IsModuleEnabled("battleResLust") and not battle.enabled)
local location, charges, lockout="party", {currentCharges=1,maxCharges=3,cooldownStartTime=190,cooldownDuration=600}, nil
function GetInstanceInfo() return "Test", location end
C_Spell.GetSpellCharges=function(id) assert(id==20484); return charges end
C_UnitAuras.GetPlayerAuraBySpellID=function(id) if id==57724 then return lockout end end
combat=false; now=200
addon:SetModuleEnabled("battleResLust",true)
assert(battle.frame.res.count.text==1 and battle.frame.res.timer.text=="9:50")
assert(battle.frame.lust.timer.text=="" and not battle.frame.lust.strip:IsShown())
lockout={expirationTime=772,duration=600,icon=123}
battle:SyncLust(); battle:Update()
assert(battle.frame.lust.timer.text=="9:32" and battle.frame.lust.icon.texture==123)
charges.currentCharges=0; battle:Update(); assert(battle.frame.res.count.text==0)
charges.currentCharges=3; battle:Update(); assert(battle.frame.res.timer.text=="Ready")
charges=nil; battle:Update()
assert(battle.frame.res.timer.text=="" and battle.frame.res.count.text=="" and not battle.frame.res.strip:IsShown() and battle.frame.res:IsShown())
charges={currentCharges=SECRET,maxCharges=SECRET,cooldownStartTime=SECRET,cooldownDuration=SECRET,chargeModRate=SECRET}
lockout={expirationTime=SECRET,duration=SECRET,icon=123}
battle:SyncLust(); battle:Update()
assert(battle.frame.res.strip:IsShown() and battle.frame.res.count.text==SECRET and battle.frame.res.timer.text=="?" and battle.frame.lust.timer.text=="?")
local bs=addon:GetSettings().battleResLust
assert(bs.layout=="compact" and battle.frame.width==56 and not battle.frame.res.label:IsShown())
bs.layout="normal"; battle:Update()
assert(battle.frame.width==180 and battle.frame.res.label:IsShown() and battle.frame.res.count.text==SECRET)
assert(battle.frame.res.strip.alpha==0 and battle.frame.lust.timer.text=="?")
charges=nil; battle:Update(); assert(not battle.frame.res.label:IsShown() and battle.frame.res.count.text=="")
lockout=nil; battle:SyncLust(); battle:Update(); assert(battle.frame.lust.timer.text=="")
bs.layout="compact"; battle:Update(); assert(battle.frame.width==56 and battle.frame.res.strip.alpha==1)
bs.layout="invalid"; assert(addon:GetSettings().battleResLust.layout=="compact")

bs.showRes=false; battle:Update(); assert(not battle.frame.res:IsShown() and battle.frame.lust:IsShown() and battle.frame.height==56)
bs.showLust=false; battle:Update(); assert(not battle.frame:IsShown())
bs.showRes=true; bs.showLust=true; bs.showInDungeon=false; battle:Update(); assert(not battle.frame:IsShown())
location="raid"; battle:Update(); assert(battle.frame:IsShown())
bs.showInRaid=false; battle:Update(); assert(not battle.frame:IsShown())
location="none"; battle:Update(); assert(battle.frame:IsShown())
bs.combatOnly=true; battle:Update(); assert(not battle.frame:IsShown())
battle:StartPreview(); assert(battle.frame:IsShown() and battle.frame.res.timer.text=="7:29")
combat=true; battle:Update(); assert(not battle.preview and not battle.frame.mouse)
combat=false; bs.combatOnly=false
lockout=nil; battle:SyncLust(); battle:Update(); assert(battle.frame.lust.timer.text=="" and not battle.frame.lust.strip:IsShown())
C_UnitAuras.GetPlayerAuraBySpellID=function() error("restricted") end
battle:SyncLust(); battle:Update(); assert(battle.frame.lust.timer.text=="?")
addon:SelectSettingsModule("battleResLust"); assert(settingsWindow.pages.battleResLust:IsShown())
for _, control in ipairs(frames) do
    if control.module=="battleResLust" and control.label and control.label.text=="Normal" then
        control.scripts.OnClick(control)
    end
end
assert(bs.layout=="normal" and battle.frame.width==180)
battle:StartPreview(); assert(battle.frame.res.label:IsShown() and battle.frame.res.timer.text=="7:29")
battle:StopPreview()

battle:Disable(); assert(not battle.frame:IsShown() and not next(battle.events.events) and not battle.events.scripts.OnUpdate)
print("PASS: battle res charges/recharge, lust lockout, restrictions, visibility choices, preview and cleanup")

-- Only Battle Ress and Lust shares settings; first character seeds migration.
SlashikCombatUtilsWarbandDB=nil
SlashikCombatUtilsCharDB={settings={modules={battleResLust=true,consumables=true},battleResLust={x=321,scale=1.5,showLust=false}}}
local firstCharacter=SlashikCombatUtilsCharDB
local first=addon:GetSettings()
assert(first.battleResLust.x==321 and first.battleResLust.layout=="compact" and addon:IsModuleEnabled("battleResLust"))
first.battleResLust.layout="normal"
SlashikCombatUtilsCharDB={settings={modules={battleResLust=false,consumables=false},battleResLust={x=999}}}
local second=addon:GetSettings()
assert(second.battleResLust.layout=="normal" and second.battleResLust.x==321 and second.battleResLust.scale==1.5 and not second.battleResLust.showLust)
assert(addon:IsModuleEnabled("battleResLust") and not addon:IsModuleEnabled("consumables"))
second.battleResLust.x=123
addon:SetModuleEnabled("battleResLust",false)
SlashikCombatUtilsCharDB=firstCharacter
assert(addon:GetSettings().battleResLust.x==123 and not addon:IsModuleEnabled("battleResLust"))
assert(addon:IsModuleEnabled("consumables"))
print("PASS: warband battle res migration, shared settings and enable switch, other module isolation")

-- A second shared module works solely by changing metadata, without name checks.
addon.moduleConfig.testModule={scope="warband",enabledByDefault=false}
addon:GetSettings()
addon:SetModuleEnabled("testModule",true)
addon:GetSettings().testModule.value=42
SlashikCombatUtilsCharDB={settings={modules={testModule=false},testModule={value=99}}}
assert(addon:IsModuleEnabled("testModule") and addon:GetSettings().testModule.value==42)
addon:SetModuleEnabled("testModule",false)
SlashikCombatUtilsCharDB=firstCharacter
assert(not addon:IsModuleEnabled("testModule") and not addon:IsModuleEnabled("battleResLust"))
assert(addon:IsModuleEnabled("consumables"))
print("PASS: metadata routes a second warband module without special-case names")

-- Guardian Ironfur: thresholds, independent resources and opaque combat displays.
local iron=addon.modules.ironfur
assert(not addon:IsModuleEnabled("ironfur") and addon.moduleConfig.ironfur.scope=="character")
class,spec,dead,combat="DRUID",104,false,false
now=300
local ironAura, ironRestricted, rageValue=nil,false,65
C_Secrets.ShouldSpellAuraBeSecret=function(id) assert(id==192081); return ironRestricted end
C_UnitAuras.GetPlayerAuraBySpellID=function(id) assert(id==192081); return ironAura end
function UnitPower(unit,power) assert(unit=="player" and power==1); return rageValue end
BuffIconCooldownViewer=nil; BuffBarCooldownViewer=nil
C_UnitAuras.GetAuraApplicationDisplayCount=nil
addon:SetModuleEnabled("ironfur",true)
assert(iron.frame:IsShown() and iron.frame.count.text==0 and iron.frame.rightTimer.text==65)
assert(iron.frame.arcs[1].bounce:IsPlaying())
for _,count in ipairs({1,2,5}) do
    ironAura={applications=count,expirationTime=307,auraInstanceID=55}; iron:Update()
    assert(iron.frame.count.text==count and iron.frame.timer.text==7)
    assert(not iron.frame.arcs[1].bounce:IsPlaying())
    assert(iron.frame.arcs[1].lines[1].color[2]==(count==1 and 0.5 or 1))
end
ironAura=nil; addon:GetSettings().ironfur.bounce=false; iron:Update()
assert(not iron.frame.arcs[1].bounce:IsPlaying())
addon:GetSettings().ironfur.bounce=true
ironRestricted=true; combat=true; rageValue=SECRET; iron:Update()
assert(iron.frame.count.text=="?" and rawequal(iron.frame.rightTimer.text,SECRET))
assert(not iron.frame.arcs[1].bounce:IsPlaying())
local ironItem={cooldownID=101,auraDataUnit="player",GetApplicationsFontString=function() return {GetText=function() return SECRET end} end,GetDurationFontString=function() return {GetText=function() return SECRET end} end}
BuffIconCooldownViewer={itemFramePool={EnumerateActive=function() local done=false; return function() if not done then done=true; return ironItem end end end}}
C_CooldownViewer.GetCooldownViewerCooldownInfo=function() return {spellID=192081} end
iron:Update(); assert(rawequal(iron.frame.count.text,SECRET) and rawequal(iron.frame.timer.text,SECRET))
C_CooldownViewer.GetCooldownViewerCooldownInfo=function() return {spellID=203819} end
iron:Update(); assert(iron.frame.count.text=="?", "Ignore recycled non-Ironfur viewer")
ironRestricted=false; ironAura={applications=SECRET,expirationTime=SECRET}; iron:Update()
assert(rawequal(iron.frame.count.text,SECRET) and not iron.frame.arcs[1].bounce:IsPlaying())
combat=false; rageValue=65; ironAura=nil
addon:GetSettings().ironfur.combatOnly=true; iron:Update(); assert(not iron.frame:IsShown())
iron:StartPreview("low"); assert(iron.frame:IsShown() and iron.frame.count.text==1)
combat=true; iron.events.scripts.OnEvent(nil,"PLAYER_REGEN_DISABLED"); assert(not iron.preview)
combat=false; addon:GetSettings().ironfur.combatOnly=false
iron:StartPreview("healthy"); spec=103; iron:Update(); assert(not iron.preview and not iron.frame:IsShown())
spec=104; dead=true; iron:Update(); assert(not iron.frame:IsShown())
dead=false; class="DEMONHUNTER"; iron:Update(); assert(not iron.frame:IsShown())
class="DRUID"; iron:Update(); assert(iron.frame:IsShown())
addon:SelectSettingsModule("ironfur"); assert(settingsWindow.pages.ironfur:IsShown())
iron:Disable(); assert(not iron.frame:IsShown() and not next(iron.events.events) and not iron.events.scripts.OnUpdate)
local charBefore=SlashikCombatUtilsCharDB
addon:GetSettings().ironfur.x=123
SlashikCombatUtilsCharDB=nil
assert(not addon:IsModuleEnabled("ironfur") and addon:GetSettings().ironfur.x==0)
SlashikCombatUtilsCharDB=charBefore
assert(addon:GetSettings().ironfur.x==123)
print("PASS: Guardian Ironfur thresholds, timer/Rage layout, restrictions, recycled viewers, previews and per-character settings")

-- Native display helpers shared by cursor and tracker regression cases.
function GetCursorPosition() return 600,400 end
function methods:SetAlphaFromBoolean(value,on,off)
    self.booleanAlpha=value
    if rawequal(value,SECRET) then self.alpha=SECRET else self.alpha=value and on or off end
end
assert(addon.modules.holyPaladinCursor==nil and addon.moduleConfig.holyPaladinCursor==nil)

-- Configurable cursor catalogue, native compaction, picker and character isolation.
do
    local tracker=addon.modules.cursorTracking
    combat,dead=false,false
    assert(not addon:IsModuleEnabled("cursorTracking"))
    local oldViewer,oldSpell,oldEnum=C_CooldownViewer,C_Spell,Enum.CooldownViewerCategory
    local oldUnit,oldFinder=C_UnitAuras.GetPlayerAuraBySpellID,tracker.FindProcViewer
    Enum.CooldownViewerCategory={Essential=0,Utility=1,TrackedBuff=2,TrackedBar=3}
    local info={
        [11]={spellID=101,isKnown=true},[12]={spellID=102,isKnown=true},
        [13]={spellID=103,isKnown=true,selfAura=true},[14]={spellID=104,isKnown=false},
    }
    C_CooldownViewer={GetCooldownViewerCategorySet=function(category)
        if category==0 then return {11,12,14} elseif category==2 then return {13} else return {} end
    end,GetCooldownViewerCooldownInfo=function(id) return info[id] end}
    local availability,active={[101]=true,[102]=true},true
    C_Spell={GetSpellName=function(id) return "Spell "..id end,GetSpellTexture=function(id) return id end,
        GetSpellCooldownDuration=function(id,ignore) assert(ignore); return {IsZero=function() return availability[id] end} end,
        GetSpellCharges=function() return nil end}
    local item={IsActive=function() return active end,GetApplicationsFontString=function() return {GetText=function() return "2" end} end}
    tracker.FindProcViewer=function(_,id) if id==103 then return item end end
    addon:SetModuleEnabled("cursorTracking",true)
    assert(#tracker.catalogue==3)
    tracker:Select("ability:11"); tracker:Select("ability:12"); tracker:Select("buff:13")
    assert(#addon:GetSettings().cursorTracking.selected==3)
    local function visible(index)
        local result={}
        for _,frame in ipairs(tracker.variants[index]) do
            local shown=frame:IsShown() and frame.alpha==1 and frame.active.alpha==1
            for _,gate in ipairs(frame.gates) do shown=shown and gate.frame.alpha==1 end
            if shown then result[#result+1]=frame.slot end
        end
        return result
    end
    for mask=0,7 do
        availability[101]=mask%2==1; availability[102]=math.floor(mask/2)%2==1; active=math.floor(mask/4)%2==1
        tracker:Update()
        for index,on in ipairs({availability[101],availability[102],active}) do
            local slots=visible(index)
            if on then
                local expected=0
                if index>1 and availability[101] then expected=expected+1 end
                if index>2 and availability[102] then expected=expected+1 end
                assert(#slots==1 and slots[1]==expected)
            else assert(#slots==0) end
        end
    end
    availability[101]=SECRET; active=SECRET; combat=true; tracker:Update()
    assert(tracker.variants[1][1].active.booleanAlpha==SECRET)
    assert(tracker.variants[3][1].active.booleanAlpha==SECRET)
    -- Unknown sources hide, without reusing stale visibility.
    info[12]=nil; tracker:Update(); assert(#visible(2)==0)
    combat=false; info[12]={spellID=102,isKnown=true}
    tracker:Select("buff:13",1)
    assert(addon:GetSettings().cursorTracking.selected[1]=="buff:13")
    local firstFrame=tracker.variants[1][1]; tracker:Rebuild(); assert(tracker.variants[1][1]==firstFrame)
    tracker:Remove(1); assert(addon:GetSettings().cursorTracking.selected[1]=="ability:11")
    tracker:StartPreview(); assert(tracker.preview and #visible(1)==1)
    combat=true; tracker:Update(); assert(not tracker.preview); combat=false
    addon:SelectSettingsModule("cursorTracking")
    assert(settingsWindow.pages.cursorTracking:IsShown())
    -- Real settings drag-stop fallback inserts before the target, no cursor payload required.
    local tiles={}
    for _,frame in ipairs(frames) do
        if frame.key and frame.scripts.OnDragStart and frame.scripts.OnDragStop then tiles[#tiles+1]=frame end
    end
    assert(#tiles>0)
    local from, onto
    for _,tile in ipairs(tiles) do
        if tile.key=="buff:13" then from=tile end
        if tile.key=="ability:11" and tile.scripts.OnReceiveDrag then onto=tile end
    end
    assert(from and onto)
    local oldMouse=MouseIsOver
    MouseIsOver=function(frame) return frame==onto end
    from.scripts.OnDragStart(from); from.scripts.OnDragStop(from)
    assert(addon:GetSettings().cursorTracking.selected[1]=="buff:13")
    MouseIsOver=oldMouse
    for id=15,18 do
        tracker.catalogue[#tracker.catalogue+1]={key="ability:"..id,id=id,spellID=id,name="Extra "..id,kind="ability",icon=id}
        tracker:Select("ability:"..id)
    end
    assert(#addon:GetSettings().cursorTracking.selected==6,"Selection is bounded to six")
    local previousCatalogue=tracker.catalogue
    C_CooldownViewer=nil; tracker:RefreshCatalogue()
    assert(tracker.catalogue==previousCatalogue and tracker.catalogueError)
    C_CooldownViewer={GetCooldownViewerCooldownInfo=function(id) return info[id] end}
    local savedCharacter=SlashikCombatUtilsCharDB
    SlashikCombatUtilsCharDB={settings={}}
    assert(#addon:GetSettings().cursorTracking.selected==0 and not addon:IsModuleEnabled("cursorTracking"))
    SlashikCombatUtilsCharDB=savedCharacter
    tracker:Disable()
    assert(not next(tracker.events.events) and not tracker.events.scripts.OnUpdate)
    for _,variants in ipairs(tracker.variants) do for _,frame in ipairs(variants) do assert(not frame:IsShown()) end end
    C_CooldownViewer,C_Spell,Enum.CooldownViewerCategory=oldViewer,oldSpell,oldEnum
    C_UnitAuras.GetPlayerAuraBySpellID=oldUnit
    tracker.FindProcViewer=oldFinder
end
print("PASS: configurable cursor catalogue, all active subsets, secret gates, drag/drop, pool reuse, preview, isolation and cleanup")

-- Native countdown presentation accepts an opaque duration object.
function methods:SetDrawSwipe() end
function methods:SetDrawEdge() end
function methods:SetDrawBling() end
function methods:GetCountdownFontString()
    if not self.countdownText then self.countdownText=self:CreateFontString(nil,"OVERLAY","GameFontNormal") end
    return self.countdownText
end
function methods:SetCooldownFromDurationObject(duration,clearIfZero) self.durationObject=duration; assert(clearIfZero) end
-- Brewmaster curves stay visible; only the count depends on Expel Harm readiness.
do
    local spheres=addon.modules.healingSpheres
    assert(not addon:IsModuleEnabled("healingSpheres"))
    local oldAction,oldSpell=C_ActionBar,C_Spell
    class,spec,dead,combat="MONK",268,false,false
    local count,ready,usable="4",true,true
    C_ActionBar={FindSpellActionButtons=function(id) assert(not combat,"Never discover action slots in combat"); assert(id==322101); return {7} end,
        GetActionDisplayCount=function(slot) assert(slot==7); return count end}
    C_Spell={GetSpellCooldownDuration=function(id,ignore) assert(id==322101 and ignore); return {IsZero=function() return ready end} end,
        IsSpellUsable=function(id) assert(id==322101); return usable end,
        GetSpellCastCount=function(id) assert(id==322101); return 2 end}
    addon:SetModuleEnabled("healingSpheres",true)
    assert(spheres.frame:IsShown() and spheres.frame.count.text=="4")
    assert(spheres.countGate.alpha==1 and spheres.usableGate.alpha==1)
    assert(spheres.frame.timer.text=="" and spheres.frame.rightTimer.text=="")
    ready=false; spheres:Update()
    assert(spheres.frame:IsShown() and spheres.countGate.alpha==0,"Cooldown hides only number")
    assert(spheres.cooldownGate.alpha==1 and spheres.cooldown.durationObject,"Right countdown uses native duration")
    for _,arc in ipairs(spheres.frame.arcs) do assert(not arc.bounce:IsPlaying()) end
    ready=true; usable=false; spheres:Update(); assert(spheres.usableGate.alpha==0)
    count,ready,usable=SECRET,SECRET,SECRET; combat=true; spheres:Update()
    assert(spheres.frame:IsShown() and spheres.frame.count.text==SECRET)
    assert(spheres.countGate.booleanAlpha==SECRET and spheres.usableGate.booleanAlpha==SECRET)
    assert(spheres.cooldownGate.booleanAlpha==SECRET and spheres.cooldown.durationObject)
    combat=false; count,ready,usable="",true,true; spheres:Update(); assert(spheres.frame.count.text=="0")
    C_ActionBar.FindSpellActionButtons=function() assert(not combat); return {} end
    spheres:RefreshActionSlots()
    spheres:Update(); assert(spheres.frame.count.text==2)
    C_Spell.GetSpellCastCount=function() error("unavailable") end
    spheres:Update(); assert(spheres.frame.count.text=="")
    C_Spell.GetSpellCooldownDuration=function() error("unavailable") end
    spheres:Update(); assert(spheres.frame:IsShown() and spheres.countGate.alpha==0)
    spheres:StartPreview(); assert(spheres.preview and spheres.frame.count.text=="3" and spheres.countGate.alpha==1)
    combat=true; spheres:Update(); assert(not spheres.preview and not spheres.frame.mouse)
    combat=false; spec=269; spheres:Update(); assert(not spheres.frame:IsShown())
    spec=268; dead=true; spheres:Update(); assert(not spheres.frame:IsShown())
    dead=false; spheres:Update(); assert(spheres.frame:IsShown())
    addon:SelectSettingsModule("healingSpheres"); assert(settingsWindow.pages.healingSpheres:IsShown())
    spheres:Disable(); assert(not spheres.frame:IsShown() and not next(spheres.events.events) and not spheres.events.scripts.OnUpdate)
    local character=SlashikCombatUtilsCharDB
    SlashikCombatUtilsCharDB={settings={}}
    assert(not addon:IsModuleEnabled("healingSpheres") and addon:GetSettings().healingSpheres.scale==1)
    SlashikCombatUtilsCharDB=character
    C_ActionBar,C_Spell=oldAction,oldSpell
end
print("PASS: Brewmaster sphere count, number-only readiness gates, secret forwarding, action fallback, preview, spec and cleanup")

-- Module list remains fixed-height with scrollable content and bounded wheel movement.
assert(settingsWindow.moduleScroll and settingsWindow.moduleList.height>=#addon.moduleOrder*40)
local scroll=settingsWindow.moduleScroll
local offset=0
function scroll:GetVerticalScroll() return offset end
function scroll:GetVerticalScrollRange() return 300 end
function scroll:SetVerticalScroll(value) offset=value end
scroll.scripts.OnMouseWheel(scroll,-1); assert(offset==40)
scroll.scripts.OnMouseWheel(scroll,-100); assert(offset==300)
scroll.scripts.OnMouseWheel(scroll,100); assert(offset==0)
print("PASS: module sidebar scrolling and wheel bounds")

do
    local spheres=addon.modules.healingSpheres
    local text=spheres.cooldown:GetCountdownFontString()
    local previous=text.SetPoint
    local anchored=false
    text.SetPoint=function(_,point,relative,relativePoint,x,y)
        assert(point=="LEFT" and relative==spheres.frame and relativePoint=="CENTER" and x==70 and y==17)
        anchored=true
    end
    spheres:AnchorCooldownText(); assert(anchored)
    text.SetPoint=previous
end
print("PASS: Expel Harm countdown text anchors directly on the tracker right")

-- Holy Power warning edges, output choices, customization and saved isolation.
do
    local warning=addon.modules.resourceOvercap
    assert(not addon:IsModuleEnabled("resourceOvercap"))
    local oldPower,oldSound,oldPicker=UnitPower,PlaySound,ColorPickerFrame
    local power,plays=4,0
    class,spec,dead,combat="PALADIN",65,false,false
    UnitPower=function(unit,powerType) assert(unit=="player" and powerType==9); return power end
    PlaySound=function() plays=plays+1 end
    addon:SetModuleEnabled("resourceOvercap",true)
    local s=addon:GetSettings().resourceOvercap
    assert(s.text=="Overcapping resources" and s.r==1 and s.g==0 and s.b==0)
    assert(not warning.frame:IsShown() and plays==0)
    power=5; warning:Update(); assert(warning.frame:IsShown() and plays==1)
    warning:Update(); warning:Update(); assert(plays==1,"No repeated sound while capped")
    power=4; warning:Update(); assert(not warning.frame:IsShown())
    power=5; warning:Update(); assert(plays==2,"Spending power rearms sound")
    s.showText=false; power=4; warning:Update(); power=5; warning:Update()
    assert(not warning.frame:IsShown() and plays==3,"Sound-only mode")
    s.playSound=false; s.showText=true; power=4; warning:Update(); power=5; warning:Update()
    assert(warning.frame:IsShown() and plays==3,"Text-only mode")
    s.showText=false; power=4; warning:Update(); power=5; warning:Update()
    assert(not warning.frame:IsShown() and plays==3,"Both outputs off")
    s.showText=true; s.playSound=true
    power=SECRET; warning:Update(); assert(not warning.frame:IsShown() and plays==3)
    power=5; warning:Update(); assert(plays==3,"Unknown data does not rearm the alert")
    UnitPower=function() error("restricted") end
    warning:Update(); assert(not warning.frame:IsShown() and plays==3)
    UnitPower=function() return power end
    class="MONK"; warning:Update(); assert(not warning.frame:IsShown())
    class="PALADIN"; dead=true; warning:Update(); assert(not warning.frame:IsShown())
    dead=false; power=0; warning:Update()
    s.text="Spend Holy Power!"; s.fontSize=42; s.x=150; s.y=-50
    warning:StartPreview(); assert(warning.frame:IsShown() and warning.frame.text.text=="Spend Holy Power!")
    warning.frame.scripts.OnDragStart(warning.frame); assert(warning.frame.dragging)
    combat=true; warning:Update(); assert(not warning.preview and not warning.frame.mouse and not warning.frame.dragging)
    combat=false
    addon:SelectSettingsModule("resourceOvercap"); assert(settingsWindow.pages.resourceOvercap:IsShown())
    local colorButton
    for _,frame in ipairs(frames) do if frame.module=="resourceOvercap" and frame.text=="Text color" then colorButton=frame end end
    assert(colorButton)
    local pickerInfo
    ColorPickerFrame={SetupColorPickerAndShow=function(_,info) pickerInfo=info end,GetColorRGB=function() return .2,.4,.6 end}
    colorButton.scripts.OnClick()
    pickerInfo.swatchFunc(); assert(s.r==.2 and s.g==.4 and s.b==.6)
    pickerInfo.cancelFunc(); assert(s.r==1 and s.g==0 and s.b==0)
    local before=plays; warning:PreviewSound("Raid Warning"); assert(plays==before+1,"Preview independent of focus module")
    warning:StartPreview(); addon:SelectSettingsModule("boneShield"); assert(not warning.preview)
    s.bounce=true; warning:StartPreview()
    assert(warning.bouncing and warning.frame.scripts.OnUpdate)
    local savedX,savedY=s.x,s.y
    local oldPoint=warning.frame.text.SetPoint
    local lastOffset
    warning.frame.text.SetPoint=function(_,_,_,_,x,y) assert(x==0); lastOffset=y end
    warning.frame.scripts.OnUpdate(warning.frame,.2); assert(math.abs(lastOffset-8)<.001)
    warning.frame.scripts.OnUpdate(warning.frame,.2); assert(math.abs(lastOffset-16)<.001)
    assert(s.x==savedX and s.y==savedY and plays==before+1,"Bounce does not move saved position or repeat sound")
    s.bounce=false; warning:Update(); assert(not warning.bouncing and not warning.frame.scripts.OnUpdate and lastOffset==0)
    warning.frame.text.SetPoint=oldPoint
    warning:Disable(); assert(not warning.frame:IsShown() and not next(warning.events.events))
    warning:PreviewSound("Raid Warning"); assert(plays==before+1)
    local character=SlashikCombatUtilsCharDB
    SlashikCombatUtilsCharDB={settings={resourceOvercap={fontSize=0,r=2,g=-1,text=" "}}}
    local fresh=addon:GetSettings().resourceOvercap
    assert(fresh.fontSize==28 and fresh.r==1 and fresh.g==0 and fresh.text=="Overcapping resources")
    assert(not addon:IsModuleEnabled("resourceOvercap"))
    SlashikCombatUtilsCharDB=character
    assert(addon:GetSettings().resourceOvercap.text=="Spend Holy Power!")
    UnitPower,PlaySound,ColorPickerFrame=oldPower,oldSound,oldPicker
end
print("PASS: resource overcap threshold, single sound per fill, output choices, secrets, preview, color and character settings")

-- Protection Ignore Pain: fixed brown curves, native count, right-only buff timer.
do
    local pain=addon.modules.ignorePain
    assert(not addon:IsModuleEnabled("ignorePain"))
    local oldAuras,oldSecrets,oldViewer,oldIcon=C_UnitAuras,C_Secrets,C_CooldownViewer,BuffIconCooldownViewer
    local oldTime=GetTime
    GetTime=function() return 500 end
    local data={applications=60,expirationTime=507,auraInstanceID=71}
    local restricted=false
    C_Secrets={ShouldSpellAuraBeSecret=function(id) assert(id==190456); return restricted end}
    C_UnitAuras={GetPlayerAuraBySpellID=function(id) assert(id==190456); return data end}
    class,spec,dead,combat="WARRIOR",73,false,false
    addon:SetModuleEnabled("ignorePain",true)
    assert(pain.frame:IsShown() and pain.frame.count.text==60 and pain.frame.timer.text=="" and pain.frame.rightTimer.text==7)
    local color=pain.frame.arcs[1].lines[1].color
    assert(color[1]==.65 and color[2]==.4 and color[3]==.2)
    data=nil; pain:Update(); assert(pain.frame.count.text==0 and pain.frame.rightTimer.text=="")
    data={applications=SECRET,expirationTime=SECRET}; pain:Update(); assert(pain.frame.count.text==SECRET)
    local item={cooldownID=81,auraDataUnit="player",GetApplicationsFontString=function() return {GetText=function() return SECRET end} end,
        GetDurationFontString=function() return {GetText=function() return SECRET end} end}
    BuffIconCooldownViewer={itemFramePool={EnumerateActive=function() local used=false; return function() if not used then used=true; return item end end end}}
    local matched=true
    C_CooldownViewer={GetCooldownViewerCooldownInfo=function(id) assert(id==81); return {spellID=matched and 190456 or 999} end}
    restricted=true; combat=true; pain:Update()
    assert(pain.frame.count.text==SECRET and pain.frame.rightTimer.text==SECRET and pain.frame.timer.text=="")
    matched=false; pain:Update(); assert(pain.frame.count.text=="?" and pain.frame.rightTimer.text=="")
    combat=false; pain:StartPreview(); assert(pain.frame.count.text=="50" and pain.frame.rightTimer.text=="7" and pain.frame.timer.text=="6")
    combat=true; pain.events.scripts.OnEvent(pain.events,"PLAYER_REGEN_DISABLED"); assert(not pain.preview)
    combat=false; spec=71; pain:Update(); assert(not pain.frame:IsShown())
    spec=73; dead=true; pain:Update(); assert(not pain.frame:IsShown())
    dead=false; pain:Update(); assert(pain.frame:IsShown())
    addon:SelectSettingsModule("ignorePain"); assert(settingsWindow.pages.ignorePain:IsShown())
    pain:Disable(); assert(not pain.frame:IsShown() and not next(pain.events.events) and not pain.events.scripts.OnUpdate)
    local character=SlashikCombatUtilsCharDB
    SlashikCombatUtilsCharDB={settings={}}
    assert(not addon:IsModuleEnabled("ignorePain") and addon:GetSettings().ignorePain.scale==1)
    SlashikCombatUtilsCharDB=character
    C_UnitAuras,C_Secrets,C_CooldownViewer,BuffIconCooldownViewer=oldAuras,oldSecrets,oldViewer,oldIcon
    GetTime=oldTime
end
print("PASS: Protection Ignore Pain brown curves, count/right timer, secret display, recycled viewers, gating, preview and cleanup")

-- Class-specific caps and active-form gating share the same warning settings.
do
    local warning=addon.modules.resourceOvercap
    local oldPower,oldType,oldSound=UnitPower,UnitPowerType,PlaySound
    local power,primary,plays,expected=0,1,0,1
    UnitPower=function(unit,kind) assert(unit=="player" and kind==expected); return power end
    UnitPowerType=function() return primary end
    PlaySound=function() plays=plays+1 end
    local s=addon:GetSettings().resourceOvercap
    s.showText,s.playSound,s.bounce=true,true,false; s.soundName="Raid Warning"
    combat,dead=false,false
    for _,entry in ipairs({{"WARRIOR",1},{"DRUID",1},{"DEMONHUNTER",17},{"DEATHKNIGHT",6}}) do
        class,expected,primary,power=entry[1],entry[2],entry[2],99
        warning:Enable(); warning:Update()
        local before=plays
        assert(not warning.frame:IsShown())
        power=100; warning:Update(); assert(warning.frame:IsShown() and plays==before+1)
        warning:Update(); assert(plays==before+1)
        power=99; warning:Update(); power=100; warning:Update(); assert(plays==before+2)
        power=SECRET; warning:Update(); assert(not warning.frame:IsShown() and plays==before+2)
        power=100; warning:Update(); assert(plays==before+2)
        warning:Disable()
    end
    class,expected,primary,power="DRUID",1,3,100
    warning:Enable(); local before=plays
    assert(not warning.frame:IsShown() and not warning.wasCapped)
    primary=1; warning:Update(); assert(warning.frame:IsShown() and plays==before+1)
    primary=0; warning:Update(); assert(not warning.frame:IsShown())
    primary=SECRET; warning:Update(); assert(not warning.frame:IsShown())
    class,primary="DEMONHUNTER",19; warning:Update(); assert(not warning.frame:IsShown())
    class="MAGE"; warning:Update(); assert(not warning.frame:IsShown())
    class,expected,power="PALADIN",9,4; warning:Update(); assert(not warning.frame:IsShown())
    power=5; warning:Update(); assert(warning.frame:IsShown())
    warning:Disable()
    UnitPower,UnitPowerType,PlaySound=oldPower,oldType,oldSound
end
print("PASS: Rage/Fury/Runic Power 100 thresholds, form gating, unknown resources, rearming and Holy Power preservation")

-- Restricted power is evaluated by the native percentage API, never addon Lua.
do
    local warning=addon.modules.resourceOvercap
    local oldPower,oldMax,oldPercent,oldCurve,oldTypes=UnitPower,UnitPowerMax,UnitPowerPercent,C_CurveUtil,Enum.LuaCurveType
    local maximum,nativePower,opaque=120,99,false
    Enum.LuaCurveType={Step=99}
    C_CurveUtil={CreateCurve=function()
        local curve={points={}}
        function curve:SetType(kind) assert(kind==99) end
        function curve:AddPoint(x,y) self.points[#self.points+1]={x,y} end
        function curve:Evaluate() error("Addon must not evaluate restricted power") end
        return curve
    end}
    UnitPower=function() return SECRET end
    UnitPowerMax=function() return maximum end
    UnitPowerPercent=function(unit,kind,raw,curve)
        assert(unit=="player" and kind==1 and raw==false)
        if opaque then return SECRET end
        local alpha=0
        for _,point in ipairs(curve.points) do
            if nativePower/maximum>=point[1] then alpha=point[2] end
        end
        return alpha
    end
    class,combat,dead="WARRIOR",true,false
    local s=addon:GetSettings().resourceOvercap
    s.showText,s.bounce=true,true
    warning:Enable()
    assert(warning.frame:IsShown() and warning.frame.alpha==0)
    nativePower=100; warning:Update(); assert(warning.frame.alpha==1)
    nativePower=120; warning:Update(); assert(warning.frame.alpha==1)
    nativePower=99; warning:Update(); assert(warning.frame.alpha==0)
    opaque=true; warning:Update(); assert(rawequal(warning.frame.alpha,SECRET))
    s.showText=false; warning:Update(); assert(not warning.frame:IsShown())
    s.showText=true; maximum=SECRET; warning:Update(); assert(not warning.frame:IsShown())
    maximum=100; opaque=false; nativePower=100; warning:Update(); assert(warning.frame.alpha==1)
    UnitPower=function() return 99 end; warning:Update(); assert(not warning.frame:IsShown() and warning.frame.alpha==1)
    combat=false; warning:StartPreview(); assert(warning.frame:IsShown() and warning.frame.alpha==1)
    warning:Disable()
    UnitPower,UnitPowerMax,UnitPowerPercent,C_CurveUtil,Enum.LuaCurveType=oldPower,oldMax,oldPercent,oldCurve,oldTypes
end
print("PASS: native combat resource visibility, absolute 100 threshold with 120 maximum, opaque alpha, fallback and preview")

-- Protection Warrior companion buff timer stays separate from Ignore Pain.
do
    local m=addon.modules.ignorePain
    assert(m.title=="Protection Warrior")
    local oldAuras,oldSecrets,oldViewer,oldIcon,oldTime=C_UnitAuras,C_Secrets,C_CooldownViewer,BuffIconCooldownViewer,GetTime
    GetTime=function() return 500 end
    C_Secrets=nil
    local aura={expirationTime=506}
    C_UnitAuras={GetPlayerAuraBySpellID=function(id) assert(id==132404); return aura end}
    assert(m:ReadShieldBlockTimer()==6)
    aura=nil; assert(m:ReadShieldBlockTimer()=="")
    aura={expirationTime=499}; assert(m:ReadShieldBlockTimer()==0)
    C_Secrets={ShouldSpellAuraBeSecret=function() return true end}
    local matched=true
    C_CooldownViewer={GetCooldownViewerCooldownInfo=function() return {spellID=matched and 132404 or 190456} end}
    local item={cooldownID=81,auraDataUnit="player",GetDurationFontString=function() return {GetText=function() return SECRET end} end}
    BuffIconCooldownViewer={itemFramePool={EnumerateActive=function() local used=false; return function() if not used then used=true; return item end end end}}
    assert(rawequal(m:ReadShieldBlockTimer(),SECRET))
    matched=false; assert(m:ReadShieldBlockTimer()=="")
    C_UnitAuras,C_Secrets,C_CooldownViewer,BuffIconCooldownViewer,GetTime=oldAuras,oldSecrets,oldViewer,oldIcon,oldTime
end
print("PASS: Protection Warrior rename and Shield Block left timer, missing/expired and restricted viewer handling")

do
    local m=addon.modules.ignorePain
    local oldKnown,oldSpell=IsPlayerSpell,C_Spell
    local ready,usable,known=true,true,true
    IsPlayerSpell=function(id) assert(id==202168); return known end
    C_Spell={GetSpellCooldownDuration=function(id,ignoreGCD)
        assert(id==202168 and ignoreGCD); return {IsZero=function() return ready end}
    end,IsSpellUsable=function(id) assert(id==202168); return usable end}
    local s=addon:GetSettings().ignorePain; s.showVictory=true
    m.preview=nil; m:UpdateVictory()
    assert(m.victory:IsShown() and m.victory.alpha==1 and m.victoryUsable.alpha==1)
    ready=false; m:UpdateVictory(); assert(m.victory.alpha==0)
    ready,usable=true,false; m:UpdateVictory(); assert(m.victoryUsable.alpha==0)
    ready,usable=SECRET,SECRET; m:UpdateVictory()
    assert(rawequal(m.victory.alpha,SECRET) and rawequal(m.victoryUsable.alpha,SECRET))
    known=false; m:UpdateVictory(); assert(not m.victory:IsShown())
    m.preview="healthy"; m:UpdateVictory(); assert(m.victory:IsShown() and m.victory.alpha==1)
    s.showVictory=false; m:UpdateVictory(); assert(not m.victory:IsShown())
    s.showVictory=true; m.preview=nil
    C_Spell.GetSpellCooldownDuration=function() error("unavailable") end
    known=true; m:UpdateVictory(); assert(not m.victory:IsShown())
    IsPlayerSpell,C_Spell=oldKnown,oldSpell
end
print("PASS: Impending Victory ready/usability, opaque combat alpha, unlearned, preview, toggle and API failure")

do
    local m=addon.modules.ignorePain
    local oldKnown,oldSpell,oldPlay=IsPlayerSpell,C_Spell,addon.PlayAlertSound
    local ready,usable,plays=true,true,0
    class,spec,dead,combat="WARRIOR",73,false,true
    local s=addon:GetSettings().ignorePain; s.showVictory=true
    IsPlayerSpell=function() return true end
    C_Spell={GetSpellCooldownDuration=function() return {IsZero=function() return ready end} end,
        IsSpellUsable=function() return usable end}
    addon.PlayAlertSound=function(_,name) assert(name=="Alarm"); plays=plays+1 end
    m.enabled=true; m.preview=nil; m.victoryWasAvailable=false
    m:UpdateVictory(); m:UpdateVictory(); assert(plays==1)
    ready=false; m:UpdateVictory(); ready=true; m:UpdateVictory(); assert(plays==2)
    ready,usable=SECRET,SECRET; m:UpdateVictory(); assert(plays==2)
    ready,usable=true,true; m:UpdateVictory(); assert(plays==2)
    usable=false; m:UpdateVictory(); usable=true; m:UpdateVictory(); assert(plays==3)
    m.preview="healthy"; m.victoryWasAvailable=false; m:UpdateVictory(); assert(plays==3)
    m.preview=nil; dead=true; m:UpdateVictory(); assert(plays==3)
    dead=false; m:Disable()
    IsPlayerSpell,C_Spell,addon.PlayAlertSound=oldKnown,oldSpell,oldPlay
end
print("PASS: Impending Victory Alarm once per readable availability, rearm, secret guard and silent preview/death")

-- Interrupt Tracker uses native personal cooldowns and party meter deltas.
do
    function methods:SetStatusBarColor(...) self.barColor = {...} end
    function methods:SetTimerDuration(duration, _, direction)
        self.timerDuration, self.direction = duration, direction
    end
    Enum.StatusBarInterpolation, Enum.StatusBarTimerDirection = {Immediate=0}, {ElapsedTime=0}
    function methods:SetStatusBarTexture() self.fill = self:CreateTexture() end
    function methods:SetMinMaxValues(_, maximum) self.maximum = maximum end
    function methods:SetValue(value) self.value = value end
    local tracker = addon.modules.interruptTracker
    assert(not addon:IsModuleEnabled("interruptTracker"))
    local elapsed, amount, ready = 100, 2, true
    local units = {player="ROGUE", party1="MAGE"}
    UnitGUID = function(unit) if units[unit] then return unit end end
    UnitName = function(unit) return unit end
    UnitClass = function(unit) return unit, units[unit] end
    UnitGroupRolesAssigned = function() return "DAMAGER" end
    IsPlayerSpell = function(id) return id == 1766 end
    GetTime = function() return elapsed end
    C_Spell = {
        GetSpellTexture = function(id) return id end,
        GetSpellCooldownDuration = function(id, ignore)
            assert(id == 1766 and ignore)
            return {IsZero=function() return ready end}
        end,
    }
    Enum.DamageMeterType, Enum.DamageMeterSessionType = {Interrupts=3}, {Current=1}
    C_DamageMeter = {GetCombatSessionSourceFromType=function(session, kind, guid)
        assert(session == 1 and kind == 3 and guid == "party1")
        return {totalAmount=amount, combatSpells={{}}}
    end}
    combat, activeKey = false, true
    addon:SetModuleEnabled("interruptTracker", true)
    local own, party = tracker.rows[1], tracker.rows[2]
    assert(own.ready.alpha == 1 and not party.expiry)
    ready = SECRET
    tracker:Update()
    assert(rawequal(own.ready.alpha, SECRET))
    amount = 3
    tracker.events.scripts.OnEvent(tracker.events, "DAMAGE_METER_COMBAT_SESSION_UPDATED", 3)
    tracker:Update()
    assert(party.status.text == "~25s" and party.progress.value == 0)
    assert(own.progress.timerDuration == own.cooldown.durationObject)
    elapsed = 105
    tracker:ReadMeter(false)
    tracker:Update()
    assert(party.expiry == 125 and math.abs(party.progress.value - 0.2) < 0.001)
    elapsed = 126
    tracker:Update()
    assert(party.status.text == "~Ready" and party.progress.value == 1)
    -- The protected repeat count must be handed to the native bar untouched.
    function methods:GetStatusBarTexture() return self.fill end
    function methods:SetClipsChildren() end
    amount = SECRET
    tracker:ReadMeter(false)
    local gate = party.layers[1].bar
    assert(gate.value == 3 and rawequal(gate.maximum, SECRET))
    tracker:ReadMeter(false)
    assert(rawequal(party.layers[2].bar.value, SECRET))
    activeKey = false
    tracker.events.scripts.OnEvent(tracker.events, "CHALLENGE_MODE_COMPLETED")
    assert(not party.layers[1]:IsShown())
    assert(not tracker.frame:IsShown() and not party.expiry)
    tracker:StartPreview()
    assert(tracker.frame:IsShown())
    tracker:StopPreview()
    assert(not tracker.frame:IsShown())
    tracker:Disable()
    assert(not next(tracker.events.events))
end
print("PASS: Interrupt Tracker live cooldown, party meter baseline, repeat interrupts, expiry, preview and cleanup")

do
    local pull = addon.modules.prePull
    assert(not addon:IsModuleEnabled("prePull"))
    local now, difficulty, sounds = 100, 23, 0
    combat, activeKey = false, false
    GetTime = function() return now end
    GetInstanceInfo = function() return "Dungeon", "party", difficulty end
    GetMacroIndexByName = function(name) return name == "Prepull" and 7 or 0 end
    GetMacroInfo = function() return "Prepull", 789 end
    PlaySound = function() sounds = sounds + 1; return true end
    LibStub = nil
    function methods:SetAttribute(key, value)
        assert(not combat)
        self[key] = value
    end
    addon:SetModuleEnabled("prePull", true)
    local function event(name, seconds)
        pull.events.scripts.OnEvent(pull.events, name, "leader", seconds)
    end
    event("START_PLAYER_COUNTDOWN", 10)
    assert(pull.text.text == "Pre pull 8" and pull.button.macro == 7 and pull.button.type1 == "macro")
    assert(pull.icon.texture == 789)
    now = 108; pull:Tick()
    now = 109; pull:Tick()
    assert(pull.text.text == "Pre pull 0" and sounds == 1)
    now = 110; pull:Tick()
    assert(not pull.button:IsShown())
    difficulty = 8
    event("START_PLAYER_COUNTDOWN", 5)
    combat = true
    event("CANCEL_PLAYER_COUNTDOWN")
    assert(not pull.text:IsShown() and pull.button:IsShown())
    combat = false
    event("PLAYER_REGEN_ENABLED")
    assert(not pull.button:IsShown() and not pull.button.type1)
    activeKey = true
    event("START_PLAYER_COUNTDOWN", 10)
    assert(not pull.expires)
    activeKey = false
    addon:GetSettings().prePull.sound = "None"
    event("START_PLAYER_COUNTDOWN", 2)
    assert(sounds == 1)
    event("CHALLENGE_MODE_START")
    assert(not pull.expires)
    pull:Disable()
end
print("PASS: Pre-pull countdown, secure macro, one-shot sound, mute, key and combat cleanup")

local _, addon = ...

-- Settings scope and initial enable state for every selectable module.
-- New modules default to character-specific and disabled when not listed here.
addon.moduleConfig = {
    boneShield     = { scope = "character", enabledByDefault = false },
    consumables    = { scope = "character", enabledByDefault = false },
    beacons        = { scope = "character", enabledByDefault = false },
    autoHealthPot  = { scope = "character", enabledByDefault = false },
    resourceOvercap = { scope = "character", enabledByDefault = false },
    healingSpheres = { scope = "character", enabledByDefault = false },
    ignorePain     = { scope = "character", enabledByDefault = false },
    ironfur        = { scope = "character", enabledByDefault = false },
    demonSpikes    = { scope = "character", enabledByDefault = false },
    prePull = { scope = "character", enabledByDefault = false },
    interruptTracker = { scope = "character", enabledByDefault = false },
    focusInterrupt = { scope = "character", enabledByDefault = false },
    cursorTracking = { scope = "character", enabledByDefault = false },
    battleResLust  = { scope = "warband",   enabledByDefault = false },
}

function addon:IsWarbandModule(key)
    local config = self.moduleConfig[key]
    return config ~= nil and config.scope == "warband"
end

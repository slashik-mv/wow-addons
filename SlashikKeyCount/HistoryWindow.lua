local addonName, addon = ...

local ICON_TEXTURE = "Interface\\AddOns\\" .. addonName .. "\\addonIcon"
local NOTE_TEXTURE = "Interface\\Icons\\INV_Misc_Note_01"
local HISTORY_WIDTH = 864
local HISTORY_ROW_WIDTH = HISTORY_WIDTH - 18
local HISTORY_ROW_HEIGHT = 28
local DETAIL_WIDTH = 578
local PARTY_ROW_TOP, PARTY_ROW_HEIGHT = 188, 17
local COMPACT_WIDTH, WINDOW_HEIGHT = HISTORY_WIDTH + 104, 478
local EXPANDED_WIDTH = COMPACT_WIDTH + DETAIL_WIDTH + 20
local MIN_CONTENT_HEIGHT = 450
local MIN_DETAILS_HEIGHT = 480
-- Keyed by WoW season ID. Dungeon values are Challenge Mode map IDs.
local SEASONS = {
    [18] = {
        name = "Midnight Season 2",
        dungeons = {
            { value = 588, text = "Altar of Fangs" },
            { value = 586, text = "Den of Nalorakk" },
            { value = 249, text = "Kings' Rest" },
            { value = 587, text = "Murder Row" },
            { value = 399, text = "Ruby Life Pools" },
            { value = 250, text = "Temple of Sethraliss" },
            { value = 584, text = "The Blinding Vale" },
            { value = 585, text = "Voidscar Arena" },
        },
    },
}
local RESULT_COLORS = {
    Timed = { 0.45, 0.90, 0.65 },
    Overtime = { 1, 0.76, 0.37 },
    Abandoned = { 1, 0.48, 0.48 },
}
local ROLES = { TANK = "Tank", HEALER = "Healer", DAMAGER = "DPS" }

local window, runs, selected, windowSettings
local historyEntries = {}
local rightPane
local historyFilters = {}
local currentSeason, seasonFilterChosen
local historySortField, historySortAscending = "date", false
local partySortField, partySortAscending = "dps", false
local seasonSortField, seasonSortAscending = "name", true

local function seasonLabel(season)
    return SEASONS[season] and SEASONS[season].name or ("Season " .. season)
end

local function duration(seconds)
    if seconds == nil then
        return "—"
    end
    return ("%d:%02d"):format(math.floor(seconds / 60), math.floor(seconds % 60))
end

local function amount(value)
    if value == nil then
        return "—"
    elseif value >= 1e9 then
        return ("%.2fB"):format(value / 1e9)
    elseif value >= 1e6 then
        return ("%.2fM"):format(value / 1e6)
    elseif value >= 1000 then
        return ("%.1fK"):format(value / 1000)
    end
    return ("%.0f"):format(value)
end

local function count(value)
    return value == nil and "—" or tostring(value)
end

local PLAYER_COLUMNS = {
    { title = "Party member", field = "name", x = 0, width = 170 },
    { title = "Role", field = "role", x = 174, width = 47 },
    { title = "Damage", field = "damage", x = 225, width = 58, format = amount },
    { title = "DPS", field = "dps", x = 287, width = 53, format = amount },
    { title = "HPS", field = "hps", x = 345, width = 55, format = amount },
    { title = "Interrupts", field = "interrupts", x = 403, width = 66, format = count },
    { title = "Dispels", field = "dispels", x = 473, width = 49, format = count },
    { title = "Deaths", field = "deaths", x = 526, width = 52, format = count },
}

local HISTORY_COLUMNS = {
    { title = "Date", field = "date", x = 24, width = 60 },
    { title = "Character", field = "character", x = 89, width = 201 },
    { title = "Dungeon", field = "dungeon", x = 295, width = 163 },
    { title = "Key", field = "level", x = 481, width = 36 },
    { title = "Result", field = "result", x = 522, width = 89 },
    { title = "Time", field = "elapsed", x = 617, width = 55 },
    { title = "Party deaths", field = "deaths", x = 676, width = 72 },
    { title = "DPS", field = "dps", x = 755, width = 54 },
    { title = "HPS", field = "hps", x = 816, width = 46 },
}

local function sortsBefore(left, right, ascending, firstOnTie)
    if left == right then
        return firstOnTie
    elseif left == nil then
        return false
    elseif right == nil then
        return true
    elseif ascending then
        return left < right
    end
    return left > right
end

local function label(parent, font, x, y, width, text, anchor)
    local field = parent:CreateFontString(nil, "OVERLAY", font)
    field:SetPoint(anchor or "TOPLEFT", x, y)
    field:SetWidth(width)
    field:SetJustifyH("LEFT")
    field:SetWordWrap(false)
    field:SetText(text or "")
    return field
end

local function setClassColor(field, classFile)
    local color = classFile and RAID_CLASS_COLORS[classFile]
    if color then
        field:SetTextColor(color.r, color.g, color.b)
    else
        field:SetTextColor(1, 1, 1)
    end
end

local function setCharacter(field, run)
    field:SetText(run.character or "—")
    setClassColor(field, run.characterClass)
end

local function partyClass(run, member)
    if not member.classFile then
        if member.name == run.character and run.characterClass then
            member.classFile = run.characterClass
        elseif member.guid then
            member.classFile = addon.ReadPlain(select(2, GetPlayerInfoByGUID(member.guid)), "string")
        end
    end
    return member.classFile
end

local function characterMeter(run)
    if not run.character or not run.meter or not run.meter.members then
        return nil
    end
    for index, member in ipairs(run.party) do
        if member.name == run.character then
            return run.meter.members[index]
        end
    end
end

local function sortedHistory()
    local entries = {}
    for index, run in ipairs(runs) do
        if (not historyFilters.character or historyFilters.character == run.character)
            and (not historyFilters.dungeon or historyFilters.dungeon == run.mapID)
            and (not historyFilters.result or historyFilters.result == run.result)
            and (not historyFilters.season or historyFilters.season == run.season) then
            local value = run[historySortField]
            if historySortField == "date" then
                value = run.endedAt
            elseif historySortField == "dungeon" then
                value = run.dungeon or ("Dungeon " .. run.mapID)
            elseif historySortField == "dps" or historySortField == "hps" then
                local stats = characterMeter(run)
                value = stats and stats[historySortField]
            end
            entries[#entries + 1] = { run = run, value = value, index = index }
        end
    end
    table.sort(entries, function(first, second)
        return sortsBefore(first.value, second.value, historySortAscending, first.index > second.index)
    end)
    return entries
end

local function fill(parent, layer, left, top, width, height, r, g, b, a)
    local texture = parent:CreateTexture(nil, layer)
    texture:SetPoint("TOPLEFT", left, top)
    texture:SetSize(width, height)
    texture:SetColorTexture(r, g, b, a)
    return texture
end

local function button(parent, text, x, y, width, action, anchor)
    local control = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    control:SetPoint(anchor or "TOPLEFT", x, y)
    control:SetSize(width, 24)
    control:SetText(text)
    control:SetScript("OnClick", action)
    return control
end

local function refreshDetails()
    local detail = window.detail
    local note = detail.noteEdit
    local detailsOpen = rightPane == "details"
    local run = detailsOpen and selected or nil
    if note.run ~= run then
        note:ClearFocus()
        note.run = run
        note:SetText(run and run.note or "")
        note:SetCursorPosition(0)
        detail.noteScroll:SetVerticalScroll(0)
    end
    detail:SetShown(run ~= nil)
    window.detailEmpty:SetShown(detailsOpen and selected == nil)
    if not run then
        return
    end

    detail.title:SetText((run.dungeon or ("Dungeon " .. run.mapID)) .. (run.level and (" +" .. run.level) or ""))
    detail.result:SetText(run.result .. "   •   " .. duration(run.elapsed)
        .. (run.timeLimit and (" / " .. duration(run.timeLimit)) or ""))
    detail.result:SetTextColor(unpack(RESULT_COLORS[run.result]))
    local dateText = date("%Y-%m-%d %H:%M", run.endedAt)
    if run.season and run.season > 0 then
        dateText = dateText .. "   •   " .. seasonLabel(run.season)
    end
    detail.date:SetText(dateText)
    setCharacter(detail.character, run)
    local stats = run.meter
    local meterDeaths = stats and stats.deaths
    local deathText = "Party deaths  " .. (run.deaths or "—")
    if meterDeaths and meterDeaths ~= run.deaths then
        deathText = deathText .. "   •   Meter deaths  " .. meterDeaths
    end
    detail.deaths:SetText(deathText
        .. (run.deathPenalty and ("   •   Time penalty  " .. duration(run.deathPenalty)) or ""))
    detail.reason:SetText(run.reason or "")
    local affixes = {}
    for _, affix in ipairs(run.affixes or {}) do
        affixes[#affixes + 1] = affix.name or C_ChallengeMode.GetAffixInfo(affix.id) or tostring(affix.id)
    end
    detail.affixes:SetText(#affixes > 0 and table.concat(affixes, ", ") or "—")

    detail.meterStatus:SetText(stats and "" or (run.meterMessage or "Full-run Damage Meter data unavailable"))

    local partyLines = {}
    for index, member in ipairs(run.party) do
        local statsForMember = (stats and stats.members[index]) or {}
        partyLines[index] = {
            name = member.name,
            classFile = partyClass(run, member),
            role = ROLES[member.role],
            damage = statsForMember.damage,
            dps = statsForMember.dps,
            hps = statsForMember.hps,
            interrupts = statsForMember.interrupts,
            dispels = statsForMember.dispels,
            deaths = meterDeaths and statsForMember.deaths or nil,
            partyIndex = index,
        }
    end
    table.sort(partyLines, function(first, second)
        return sortsBefore(first[partySortField], second[partySortField], partySortAscending, first.partyIndex < second.partyIndex)
    end)
    for index, row in ipairs(detail.members) do
        local line = partyLines[index]
        setClassColor(row[1], line and line.classFile)
        for columnIndex, column in ipairs(PLAYER_COLUMNS) do
            local text = ""
            if line then
                local value = line[column.field]
                text = column.format and column.format(value) or value or "—"
            end
            row[columnIndex]:SetText(text)
        end
    end
    local belowParty = PARTY_ROW_TOP + math.min(#partyLines, #detail.members) * PARTY_ROW_HEIGHT
    local extraMembers = #partyLines - #detail.members
    detail.more:SetShown(extraMembers > 0)
    if extraMembers > 0 then
        detail.more:SetText("+" .. extraMembers .. " more party members")
        detail.more:ClearAllPoints()
        detail.more:SetPoint("TOPLEFT", 0, -belowParty)
        belowParty = belowParty + 14
    end
    detail.meterStatus:SetShown(not stats)
    if not stats then
        detail.meterStatus:ClearAllPoints()
        detail.meterStatus:SetPoint("TOPLEFT", 0, -belowParty)
        belowParty = belowParty + 14
    end
    detail.notePanel:SetPoint("TOPLEFT", detail, "TOPLEFT", 0, -belowParty - 8)
end

local SEASON_COLUMNS = {
    { field = "total", title = "Attempts", x = 245, width = 63 },
    { field = "Timed", title = "Timed", x = 312, width = 55 },
    { field = "Overtime", title = "Overtime", x = 371, width = 65 },
    { field = "Abandoned", title = "Abandoned", x = 441, width = 81 },
}

local function updateSummaryTotals(panel, combined, elapsed)
    for _, column in ipairs(SEASON_COLUMNS) do
        panel.totalRow[column.field]:SetText(tostring(combined[column.field] or 0))
    end
    panel.totalTime:SetText(("Total time: %02d:%02d:%02d"):format(
        math.floor(elapsed / 3600), math.floor(elapsed / 60) % 60, math.floor(elapsed) % 60))
end

local WEEK_SECONDS = 7 * 24 * 60 * 60

local function summaryWeekStart(panel, refresh)
    local weekStart
    if panel.currentWeek then
        local now = GetServerTime()
        if not panel.nextReset or now >= panel.nextReset then
            local remaining = addon.ReadPlain(C_DateAndTime.GetSecondsUntilWeeklyReset(), "number")
            if remaining and remaining > 0 and remaining <= WEEK_SECONDS then
                panel.nextReset = now + remaining
                C_Timer.After(remaining + 1, refresh)
            else
                panel.nextReset = nil
            end
        end
        weekStart = panel.nextReset and panel.nextReset - WEEK_SECONDS
    end
    return weekStart
end

local function inSummaryPeriod(panel, weekStart, run)
    return not panel.currentWeek or (weekStart and run.endedAt
        and run.endedAt >= weekStart and run.endedAt < panel.nextReset)
end

local function refreshCharacterSummary()
    local panel = window.characterSummary
    panel:SetShown(rightPane == "character")
    if rightPane ~= "character" then
        return
    end

    local season = historyFilters.season
    panel.season:SetText(season and seasonLabel(season) or "All seasons")
    local weekStart = summaryWeekStart(panel, refreshCharacterSummary)
    local characters, byName, combined = {}, {}, {}
    local elapsed = 0
    for _, run in ipairs(runs) do
        if inSummaryPeriod(panel, weekStart, run) and (not season or run.season == season) and RESULT_COLORS[run.result] then
            local name = run.character or "—"
            local counts = byName[name]
            if not counts then
                counts = { name = name, total = 0, Timed = 0, Overtime = 0, Abandoned = 0 }
                byName[name] = counts
                characters[#characters + 1] = counts
            end
            elapsed = elapsed + (run.elapsed or 0)
            counts.class = counts.class or run.characterClass
            counts.total = counts.total + 1
            counts[run.result] = counts[run.result] + 1
        end
    end
    table.sort(characters, function(first, second)
        return sortsBefore(first[panel.sortField], second[panel.sortField], panel.ascending, first.name < second.name)
    end)
    panel.empty:SetText(panel.currentWeek and not weekStart and "Weekly reset time unavailable." or "No runs recorded.")
    panel.empty:SetShown(#characters == 0)
    panel.totalRow:SetShown(#characters > 0)
    panel.totalTime:SetShown(#characters > 0)
    for index, character in ipairs(characters) do
        local row = panel.rows[index] or panel:addRow(index)
        row:Show()
        row.name:SetText(character.name)
        setClassColor(row.name, character.class)
        for _, column in ipairs(SEASON_COLUMNS) do
            local field = column.field
            row[field]:SetText(tostring(character[field]))
            combined[field] = (combined[field] or 0) + character[field]
        end
    end
    for index = #characters + 1, #panel.rows do
        panel.rows[index]:Hide()
    end
    updateSummaryTotals(panel, combined, elapsed)
    local height = math.max(1, #characters * 34)
    panel.content:SetHeight(height)
    panel.scroll:SetHeight(math.min(height, window.layout:GetHeight() - 214))
    panel.scroll:UpdateScrollChildRect()
end

local function dungeonOptions(season)
    local config = SEASONS[season]
    if config then
        return config.dungeons
    end

    local options, seen = {}, {}
    if not season then
        for _, entry in pairs(SEASONS) do
            for _, dungeon in ipairs(entry.dungeons) do
                if not seen[dungeon.value] then
                    seen[dungeon.value] = true
                    options[#options + 1] = dungeon
                end
            end
        end
    end
    for _, run in ipairs(runs) do
        if (not season or run.season == season) and run.mapID and not seen[run.mapID] then
            seen[run.mapID] = true
            options[#options + 1] = { value = run.mapID, text = run.dungeon or ("Dungeon " .. run.mapID) }
        end
    end
    table.sort(options, function(first, second) return first.text < second.text end)
    return options
end

local function refreshSeasonSummary()
    local panel = window.seasonSummary
    local open = rightPane == "season"
    panel:SetShown(open)
    if not open then
        return
    end

    local weekStart = summaryWeekStart(panel, refreshSeasonSummary)
    local season = historyFilters.season or currentSeason
    local seasonText = season and seasonLabel(season) or "No active Mythic+ season"
    panel.season:SetText(panel.currentWeek and not weekStart and "Weekly reset time unavailable." or seasonText)
    local totals = {}
    local elapsed = 0
    local pool = season and dungeonOptions(season) or {}
    for _, dungeon in ipairs(pool) do
        totals[dungeon.value] = { total = 0, Timed = 0, Overtime = 0, Abandoned = 0 }
    end
    if season then
        for _, run in ipairs(runs) do
            local counts = totals[run.mapID]
            if counts and run.season == season and RESULT_COLORS[run.result]
                and inSummaryPeriod(panel, weekStart, run) then
                counts.total = counts.total + 1
                counts[run.result] = counts[run.result] + 1
                elapsed = elapsed + (run.elapsed or 0)
            end
        end
    end
    local ordered = { unpack(pool) }
    table.sort(ordered, function(first, second)
        local left, right = first.text, second.text
        if seasonSortField ~= "name" then
            left = totals[first.value][seasonSortField]
            right = totals[second.value][seasonSortField]
        end
        return sortsBefore(left, right, seasonSortAscending, first.text < second.text)
    end)
    local combined = {}
    for index, dungeon in ipairs(ordered) do
        local row = panel.rows[index] or panel:addRow(index)
        row:Show()
        row.name:SetText(dungeon.text)
        local _, _, _, icon, background = C_ChallengeMode.GetMapUIInfo(dungeon.value)
        row.icon:SetTexture(addon.ReadPlain(icon, "number") or addon.ReadPlain(background, "number") or ICON_TEXTURE)
        for _, column in ipairs(SEASON_COLUMNS) do
            local field = column.field
            local value = totals[dungeon.value][field]
            row[field]:SetText(tostring(value))
            combined[field] = (combined[field] or 0) + value
        end
    end
    for index = #ordered + 1, #panel.rows do
        panel.rows[index]:Hide()
    end
    panel.totalRow:ClearAllPoints()
    panel.totalRow:SetPoint("TOPLEFT", 0, -74 - #ordered * 34)
    updateSummaryTotals(panel, combined, elapsed)
end

local function refreshRightPane()
    window.detailsButton.selected:SetShown(rightPane == "details")
    window.seasonButton.selected:SetShown(rightPane == "season")
    window.characterButton.selected:SetShown(rightPane == "character")
    refreshDetails()
    refreshSeasonSummary()
    refreshCharacterSummary()
end

local function refreshHistoryRows()
    local offset = math.floor(window.scroll:GetVerticalScroll() / HISTORY_ROW_HEIGHT)
    local visibleRows = math.ceil(window.scroll:GetHeight() / HISTORY_ROW_HEIGHT) + 1
    for index, row in ipairs(window.rows) do
        local position = offset + index
        local entry = index <= visibleRows and historyEntries[position]
        local run = entry and entry.run
        if row.run ~= run and GameTooltip:IsOwned(row.noteIcon) then
            GameTooltip:Hide()
        end
        row.run = run
        row:SetShown(run ~= nil)
        if run then
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", 0, -(position - 1) * HISTORY_ROW_HEIGHT)
            row.background:SetColorTexture(0.12, 0.16, 0.22, position % 2 == 0 and 0.68 or 0.40)
            row.date:SetText(date("%y-%m-%d", run.endedAt))
            setCharacter(row.character, run)
            row.dungeon:SetText(run.dungeon or ("Dungeon " .. run.mapID))
            row.noteIcon:SetShown(run.note ~= nil and run.note ~= "")
            row.level:SetText(run.level and ("+" .. run.level) or "—")
            row.result:SetText(run.result)
            row.result:SetTextColor(unpack(RESULT_COLORS[run.result]))
            row.elapsed:SetText(duration(run.elapsed))
            row.deaths:SetText(count(run.deaths))
            local stats = characterMeter(run)
            row.dps:SetText(amount(stats and stats.dps))
            row.hps:SetText(amount(stats and stats.hps))
            row.selected:SetShown(run == selected)
        end
    end
end

local function resizeHistoryScroll(resetScroll)
    local scroll = window.scroll
    local viewHeight = scroll:GetHeight()
    local visibleRows = math.ceil(viewHeight / HISTORY_ROW_HEIGHT) + 1
    for index = #window.rows + 1, visibleRows do
        local row = CreateFrame("Button", nil, window.scrollContent)
        row:SetSize(HISTORY_ROW_WIDTH, HISTORY_ROW_HEIGHT - 2)
        row.background = fill(row, "BACKGROUND", 0, 0, HISTORY_ROW_WIDTH, HISTORY_ROW_HEIGHT - 2, 0.12, 0.16, 0.22, 0.40)
        row.selected = fill(row, "BORDER", 0, 0, HISTORY_ROW_WIDTH, HISTORY_ROW_HEIGHT - 2, 0.20, 0.37, 0.47, 0.8)
        row:SetHighlightTexture("Interface\\Buttons\\UI-Listbox-Highlight2", "ADD")
        for _, column in ipairs(HISTORY_COLUMNS) do
            row[column.field] = label(row, "GameFontHighlightSmall", column.x - 16, -7, column.width)
        end
        row.noteIcon = CreateFrame("Frame", nil, row)
        row.noteIcon:SetSize(12, 12)
        row.noteIcon:SetPoint("RIGHT", row.dungeon, "RIGHT", 15, 0)
        local iconTexture = row.noteIcon:CreateTexture(nil, "ARTWORK")
        iconTexture:SetAllPoints()
        iconTexture:SetTexture(NOTE_TEXTURE)
        row.noteIcon:SetScript("OnEnter", function(self)
            local note = row.run and row.run.note
            if note and note ~= "" then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText("Note")
                GameTooltip:AddLine((note:gsub("|", "||")), 1, 1, 1, true)
                GameTooltip:Show()
            end
        end)
        local function hideNoteTooltip(self)
            if GameTooltip:IsOwned(self) then
                GameTooltip:Hide()
            end
        end
        row.noteIcon:SetScript("OnLeave", hideNoteTooltip)
        row.noteIcon:SetScript("OnHide", hideNoteTooltip)
        row.noteIcon:SetMouseMotionEnabled(true)
        row.noteIcon:SetMouseClickEnabled(false)
        row.noteIcon:Hide()
        row:SetScript("OnClick", function(self)
            local showDetails = rightPane ~= "details" or selected ~= self.run
            selected = self.run
            window:SetRightPane(showDetails and "details" or nil)
        end)
        row:Hide()
        window.rows[index] = row
    end
    local height = math.max(viewHeight, #historyEntries * HISTORY_ROW_HEIGHT)
    local offset = resetScroll and 0 or math.min(scroll:GetVerticalScroll(), height - viewHeight)
    window.scrollContent:SetHeight(height)
    scroll:UpdateScrollChildRect()
    if scroll:GetVerticalScroll() ~= offset then
        scroll:SetVerticalScroll(offset)
    end
    refreshHistoryRows()
end

function addon.RefreshHistory(resetScroll)
    if not window or not window:IsShown() then
        return
    end

    historyEntries = sortedHistory()
    if resetScroll or not selected then
        selected = historyEntries[1] and historyEntries[1].run
    end
    resizeHistoryScroll(resetScroll)

    window.empty:SetText(#runs == 0 and "No Mythic+ attempts recorded yet." or "No runs match the selected filters.")
    window.empty:SetShown(#historyEntries == 0)
    refreshRightPane()
end

local FILTERS = {
    { field = "season", all = "All seasons", x = 0, width = 148 },
    { field = "character", all = "All characters", x = 156, width = 185 },
    { field = "dungeon", all = "All dungeons", x = 349, width = 197 },
    { field = "result", all = "All results", x = 554, width = 110 },
}

local function seasonOptions()
    local seasons = {}
    for season in pairs(SEASONS) do
        seasons[season] = true
    end
    if currentSeason then
        seasons[currentSeason] = true
    end
    if historyFilters.season then
        seasons[historyFilters.season] = true
    end
    for _, run in ipairs(runs or {}) do
        if run.season and run.season > 0 then
            seasons[run.season] = true
        end
    end

    local options = {}
    for season in pairs(seasons) do
        options[#options + 1] = { value = season, text = seasonLabel(season) }
    end
    table.sort(options, function(first, second)
        return first.value > second.value
    end)
    return options
end

local function filterOptions(field)
    if field == "dungeon" then
        return dungeonOptions(historyFilters.season)
    elseif field == "season" then
        return seasonOptions()
    elseif field == "result" then
        local options = {}
        for index, result in ipairs({ "Timed", "Overtime", "Abandoned" }) do
            local color = CreateColor(unpack(RESULT_COLORS[result]))
            options[index] = { value = result, text = result, colorCode = color:GenerateHexColor() }
        end
        return options
    end

    local options, seen = {}, {}
    for _, run in ipairs(runs or {}) do
        local value = run.character
        if value then
            local option = seen[value]
            if not option then
                option = { value = value, text = value }
                options[#options + 1] = option
                seen[value] = option
            end
            if not option.colorCode then
                local color = run.characterClass and RAID_CLASS_COLORS[run.characterClass]
                option.colorCode = color and color.colorStr
            end
        end
    end
    table.sort(options, function(first, second)
        return first.text < second.text
    end)
    return options
end

local function createHistoryFilters(parent)
    local bar = CreateFrame("Frame", nil, parent)
    bar:SetPoint("TOPLEFT", 222, -10)
    bar:SetSize(664, 26)
    for _, filter in ipairs(FILTERS) do
        local field = filter.field
        local dropdown = CreateFrame("DropdownButton", nil, bar, "WowStyle1DropdownTemplate")
        dropdown:SetPoint("TOPLEFT", filter.x, 0)
        dropdown:SetSize(filter.width, 26)
        dropdown:SetDefaultText(filter.all)
        if field == "dungeon" then
            bar.dungeon = dropdown
        end
        dropdown:SetupMenu(function(_, menu)
            local function isSelected(value)
                return (historyFilters[field] or false) == value
            end
            local function selectFilter(value)
                historyFilters[field] = value or nil
                if field == "season" then
                    seasonFilterChosen = true
                    historyFilters.dungeon = nil
                    bar.dungeon:GenerateMenu()
                end
                addon.RefreshHistory(true)
            end
            menu:CreateRadio(filter.all, isSelected, selectFilter, false)
            local options = filterOptions(field)
            if #options > 10 then
                menu:SetScrollMode(220)
            end
            for _, option in ipairs(options) do
                local text = option.colorCode and ("|c" .. option.colorCode .. option.text .. "|r") or option.text
                menu:CreateRadio(text, isSelected, selectFilter, option.value)
            end
        end)
    end
    return bar
end

local function createDebugPanel()
    local layout = window.layout
    local panel = CreateFrame("Frame", nil, layout, "BackdropTemplate")
    panel:SetPoint("TOPLEFT", 12, -54)
    panel:SetPoint("BOTTOMRIGHT", layout, "BOTTOMLEFT", HISTORY_WIDTH + 16, 12)
    panel:SetFrameLevel(layout:GetFrameLevel() + 10)
    panel:EnableMouse(true)
    panel:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8" })
    panel:SetBackdropColor(0.055, 0.073, 0.098, 1)
    panel:Hide()

    label(panel, "GameFontNormal", 8, -9, 130, "Debug Log")
    label(panel, "GameFontHighlightSmall", 8, -30, 620,
        "Use Select All, then Cmd+C (Mac) or Ctrl+C (Windows). Refresh to load new events.")

    local scroll = CreateFrame("ScrollFrame", "SlashikKeyCountDebugScrollFrame", panel, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 8, -53)
    scroll:SetPoint("BOTTOMRIGHT", -32, 46)
    local edit = CreateFrame("EditBox", nil, scroll)
    edit:SetMultiLine(true)
    edit:SetAutoFocus(false)
    edit:SetFontObject("ChatFontNormal")
    edit:SetWidth(HISTORY_WIDTH - 36)
    edit:SetHeight(300)
    edit:SetMaxLetters(0)
    scroll:SetScrollChild(edit)

    local pageNumber, snapshot = 1, "No diagnostic events recorded yet."
    edit:SetText(snapshot)
    local older, newer
    local status = label(panel, "GameFontHighlightSmall", 242, 22, 260, "", "BOTTOMLEFT")
    local function showLog(requestedPage)
        local pages
        snapshot, pageNumber, pages = addon.GetDebugLogPage(requestedPage)
        edit:ClearFocus()
        edit:SetText(snapshot)
        scroll:UpdateScrollChildRect()
        edit:SetCursorPosition(0)
        scroll:SetVerticalScroll(0)
        status:SetText(("Page %d of %d  •  Newest page first"):format(pageNumber, pages))
        older:SetEnabled(pageNumber < pages)
        newer:SetEnabled(pageNumber > 1)
    end
    edit:SetScript("OnTextChanged", function(self, userInput)
        if userInput then
            self:SetText(snapshot)
        end
    end)
    edit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    panel:SetScript("OnHide", function() edit:ClearFocus() end)

    older = button(panel, "Older", 8, 14, 108, function() showLog(pageNumber + 1) end, "BOTTOMLEFT")
    newer = button(panel, "Newer", 123, 14, 108, function() showLog(pageNumber - 1) end, "BOTTOMLEFT")
    button(panel, "Refresh", -137, 14, 104, function() showLog(1) end, "BOTTOMRIGHT")
    button(panel, "Select All", -21, 14, 108, function()
        edit:SetFocus()
        edit:HighlightText()
    end, "BOTTOMRIGHT")
    return panel, showLog
end

local function sortHeading(parent, column, y, onClick)
    local heading = CreateFrame("Button", nil, parent)
    heading:SetPoint("TOPLEFT", column.x, y)
    heading:SetSize(column.width, 19)
    heading.Text = label(heading, "GameFontNormalSmall", 0, -4, column.width, column.title)
    heading:SetHighlightTexture("Interface\\Buttons\\UI-Listbox-Highlight2", "ADD")
    heading:SetScript("OnClick", onClick)
    return heading
end

local function createSortArrow(parent)
    local arrow = parent:CreateTexture(nil, "OVERLAY", nil, 1)
    arrow:SetTexture("Interface\\Buttons\\UI-SortArrow")
    arrow:SetSize(9, 8)
    return arrow
end

local function createRunNote(detail, layout)
    local panel = CreateFrame("Frame", nil, detail)
    panel:SetPoint("TOPLEFT", 0, -285)
    panel:SetPoint("BOTTOMRIGHT", layout, "BOTTOMLEFT", COMPACT_WIDTH + 4 + DETAIL_WIDTH, 12)
    label(panel, "GameFontNormalSmall", 0, 0, DETAIL_WIDTH, "Note")

    local box = CreateFrame("Frame", nil, panel, "BackdropTemplate")
    box:SetPoint("TOPLEFT", 0, -16)
    box:SetPoint("BOTTOMRIGHT")
    box:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = 1,
    })
    box:SetBackdropColor(0.035, 0.045, 0.064, 0.95)
    box:SetBackdropBorderColor(0.23, 0.32, 0.43, 1)
    box:EnableMouse(true)

    local scroll = CreateFrame("ScrollFrame", "SlashikKeyCountRunNoteScrollFrame", box, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 6, -4)
    scroll:SetPoint("BOTTOMRIGHT", -24, 4)
    local edit = CreateFrame("EditBox", nil, scroll)
    edit:SetMultiLine(true)
    edit:SetAutoFocus(false)
    edit:EnableMouse(true)
    edit:SetFontObject("GameFontHighlightSmall")
    edit:SetSize(DETAIL_WIDTH - 30, 18)
    scroll:SetScrollChild(edit)

    box:SetScript("OnMouseDown", function() edit:SetFocus() end)
    edit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    edit:SetScript("OnTextChanged", function(self, userInput)
        if userInput and self.run then
            local text = addon.ReadPlain(self:GetText(), "string")
            if text then
                local hadNote = self.run.note ~= nil and self.run.note ~= ""
                self.run.note = text:find("%S") and text or nil
                if hadNote ~= (self.run.note ~= nil) then
                    refreshHistoryRows()
                end
            end
        end
        scroll:UpdateScrollChildRect()
    end)
    edit:SetScript("OnCursorChanged", function(_, _, y, _, cursorHeight)
        local height = scroll:GetHeight()
        if not height or height <= 0 then
            return
        end
        local offset = scroll:GetVerticalScroll()
        local cursorTop = -y
        local target = math.min(offset, cursorTop)
        target = math.max(target, cursorTop + cursorHeight - height)
        scroll:SetVerticalScroll(math.max(0, math.min(target, scroll:GetVerticalScrollRange())))
    end)
    panel:SetScript("OnHide", function() edit:ClearFocus() end)
    detail.notePanel, detail.noteScroll, detail.noteEdit = panel, scroll, edit
end

local function positionSortArrow(arrow, header, ascending)
    local heading = header.Text
    arrow:ClearAllPoints()
    arrow:SetPoint("TOPLEFT", heading, "TOPLEFT", heading:GetStringWidth() + 4, -2)
    if ascending then
        arrow:SetTexCoord(0, 0.5625, 1, 0)
    else
        arrow:SetTexCoord(0, 0.5625, 0, 1)
    end
end

local function layoutWidth()
    return rightPane and EXPANDED_WIDTH or COMPACT_WIDTH
end

local function updateWindowLayout()
    local width, height = window:GetSize()
    local minimumHeight = rightPane and MIN_DETAILS_HEIGHT or MIN_CONTENT_HEIGHT
    local scale = math.min(width / layoutWidth(), height / minimumHeight)
    local contentWidth, contentHeight = width / scale, height / scale
    window.layout:SetScale(scale)
    window.layout:SetSize(contentWidth, contentHeight)
    window.headerDivider:SetWidth(contentWidth - 32)
    window.leftDivider:SetHeight(contentHeight - 83)
    window.rightDivider:SetHeight(contentHeight - 83)
    window.scroll:SetHeight(contentHeight - 108)
    local characters = window.characterSummary
    characters.scroll:SetHeight(math.min(characters.content:GetHeight(), contentHeight - 214))
    resizeHistoryScroll()
end

local function saveWindowPosition()
    local left, top = window:GetLeft(), window:GetTop()
    if left and top then
        windowSettings.left = (left - UIParent:GetLeft()) / UIParent:GetWidth()
        windowSettings.top = (top - UIParent:GetBottom()) / UIParent:GetHeight()
    end
end

local function restoreWindowPosition()
    if not windowSettings.left or not windowSettings.top then
        return
    end
    local width, height = UIParent:GetWidth(), UIParent:GetHeight()
    local left = math.max(0, math.min(windowSettings.left * width, width - window:GetWidth()))
    local top = math.max(window:GetHeight(), math.min(windowSettings.top * height, height))
    window:ClearAllPoints()
    window:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
end

local function fitWindow()
    local width = layoutWidth()
    local maxWidth, maxHeight = UIParent:GetWidth() - 24, UIParent:GetHeight() - 24
    local height = windowSettings.designHeight or WINDOW_HEIGHT
    local scale = math.min(windowSettings.widthScale or 1, maxWidth / width, maxHeight / height)
    window:SetResizeBounds(math.min(width * 0.65, maxWidth), math.min(MIN_CONTENT_HEIGHT * 0.65, maxHeight), maxWidth, maxHeight)
    window:SetSize(width * scale, height * scale)
    restoreWindowPosition()
    updateWindowLayout()
end

local function featureButton(parent, text, texture, y, onClick, anchor)
    local control = CreateFrame("Button", nil, parent)
    control:SetPoint(anchor or "TOPLEFT", HISTORY_WIDTH + 32, y)
    control:SetSize(58, 53)
    control.selected = fill(control, "BACKGROUND", 0, 0, 58, 53, 0.20, 0.37, 0.47, 0.8)
    control.selected:Hide()
    control:SetHighlightTexture("Interface\\Buttons\\UI-Listbox-Highlight2", "ADD")
    local icon = control:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(texture)
    icon:SetPoint("TOP", 0, -5)
    icon:SetSize(23, 23)
    control.Text = label(control, "GameFontNormalSmall", 0, -30, 58, text)
    control.Text:SetJustifyH("CENTER")
    control.Text:SetWordWrap(true)
    control.Text:SetMaxLines(2)
    control:SetScript("OnClick", onClick)
    return control
end

local function createSummary(layout, isCharacter)
    local refresh = isCharacter and refreshCharacterSummary or refreshSeasonSummary
    local panel = CreateFrame("Frame", nil, layout)
    panel:SetPoint("TOPLEFT", COMPACT_WIDTH + 4, -63)
    panel:SetSize(DETAIL_WIDTH, 391)
    label(panel, "GameFontNormalLarge", 0, 0, DETAIL_WIDTH, isCharacter and "Characters Summary" or "Season Summary")
    panel.season = label(panel, "GameFontHighlightSmall", 0, -27, DETAIL_WIDTH)

    panel.sortField = isCharacter and "total" or seasonSortField
    panel.ascending = not isCharacter and seasonSortAscending
    panel.headers = {}
    local function addHeader(column)
        local field = column.field
        panel.headers[field] = sortHeading(panel, column, -48, function()
            panel.ascending = panel.sortField == field and not panel.ascending
            panel.sortField = field
            if not isCharacter then
                seasonSortField, seasonSortAscending = field, panel.ascending
            end
            positionSortArrow(panel.sortArrow, panel.headers[field], panel.ascending)
            refresh()
        end)
    end
    addHeader({ field = "name", title = isCharacter and "Character" or "Dungeon", x = 5, width = 232 })
    for _, column in ipairs(SEASON_COLUMNS) do
        addHeader(column)
    end
    panel.sortArrow = createSortArrow(panel)
    positionSortArrow(panel.sortArrow, panel.headers[panel.sortField], panel.ascending)

    panel.rows = {}
    local period = CreateFrame("DropdownButton", nil, panel, "WowStyle1DropdownTemplate")
    period:SetPoint("TOPRIGHT", 0, 0)
    period:SetSize(150, 26)
    period:SetDefaultText("All")
    panel.currentWeek = false
    period:SetupMenu(function(_, menu)
        local function selected(value)
            return panel.currentWeek == value
        end
        local function selectPeriod(value)
            panel.currentWeek = value
            if panel.scroll then
                panel.scroll:SetVerticalScroll(0)
            end
            refresh()
        end
        menu:CreateRadio("All", selected, selectPeriod, false)
        menu:CreateRadio("Current Week", selected, selectPeriod, true)
    end)
    if isCharacter then
        panel.empty = label(panel, "GameFontDisable", 5, -78, DETAIL_WIDTH, "No runs recorded.")
        panel.scroll = CreateFrame("ScrollFrame", "SlashikKeyCountCharacterScrollFrame", panel, "UIPanelScrollFrameTemplate")
        panel.scroll:SetPoint("TOPLEFT", 0, -70)
        panel.scroll:SetSize(DETAIL_WIDTH - 22, 321)
        panel.content = CreateFrame("Frame", nil, panel.scroll)
        panel.content:SetSize(DETAIL_WIDTH - 22, 1)
        panel.scroll:SetScrollChild(panel.content)
    end
    function panel:addRow(index)
        local row = CreateFrame("Frame", nil, self.content or self)
        local top = isCharacter and 0 or -70
        row:SetPoint("TOPLEFT", 0, top - (index - 1) * 34)
        row:SetSize(DETAIL_WIDTH, 32)
        fill(row, "BACKGROUND", 0, 0, DETAIL_WIDTH, 32, 0.12, 0.16, 0.22, index % 2 == 0 and 0.68 or 0.40)
        if isCharacter then
            row.name = label(row, "GameFontHighlightSmall", 5, -10, 232)
        else
            row.icon = row:CreateTexture(nil, "ARTWORK")
            row.icon:SetPoint("TOPLEFT", 5, -4)
            row.icon:SetSize(24, 24)
            row.name = label(row, "GameFontHighlightSmall", 36, -10, 204)
        end
        for _, column in ipairs(SEASON_COLUMNS) do
            local field = label(row, "GameFontHighlightSmall", column.x, -10, column.width)
            local color = RESULT_COLORS[column.field]
            if color then
                field:SetTextColor(unpack(color))
            end
            row[column.field] = field
        end
        self.rows[index] = row
        return row
    end
    local totalRow = CreateFrame("Frame", nil, panel)
    if isCharacter then
        totalRow:SetPoint("TOPLEFT", panel.scroll, "BOTTOMLEFT", 0, -4)
    end
    totalRow:SetSize(DETAIL_WIDTH, 32)
    fill(totalRow, "BACKGROUND", 0, 0, DETAIL_WIDTH, 32, 0.12, 0.16, 0.22, 0.95)
    fill(totalRow, "BORDER", 0, 0, DETAIL_WIDTH, 1, 0.23, 0.32, 0.43, 1)
    label(totalRow, "GameFontNormalSmall", 5, -10, 204, "Total")
    for _, column in ipairs(SEASON_COLUMNS) do
        totalRow[column.field] = label(totalRow, "GameFontNormalSmall", column.x, -10, column.width)
    end
    panel.totalRow = totalRow
    panel.totalTime = label(panel, "GameFontHighlightSmall", 0, 0, DETAIL_WIDTH)
    panel.totalTime:ClearAllPoints()
    panel.totalTime:SetPoint("TOPLEFT", totalRow, "BOTTOMLEFT", 5, -9)
    panel:Hide()
    return panel
end

local function createWindow()
    window = CreateFrame("Frame", "SlashikKeyCountHistory", UIParent, "BackdropTemplate")
    window:SetSize(COMPACT_WIDTH, WINDOW_HEIGHT)
    window:SetPoint("CENTER")
    window:SetFrameStrata("DIALOG")
    window:SetClampedToScreen(true)
    window:SetMovable(true)
    window:SetResizable(true)
    window:EnableMouse(true)
    window:Hide()
    window:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = 1,
    })
    window:SetBackdropColor(0.055, 0.073, 0.098, 0.98)
    window:SetBackdropBorderColor(0.23, 0.32, 0.43, 1)
    table.insert(UISpecialFrames, window:GetName())

    local layout = CreateFrame("Frame", nil, window)
    layout:SetPoint("TOPLEFT")
    window.layout = layout

    local titleBar = CreateFrame("Frame", nil, layout)
    titleBar:SetPoint("TOPLEFT")
    titleBar:SetSize(206, 44)
    titleBar:EnableMouse(true)
    titleBar:RegisterForDrag("LeftButton")
    local moving
    local function stopMoving()
        if moving then
            moving = nil
            window:StopMovingOrSizing()
            window:SetUserPlaced(false)
            saveWindowPosition()
        end
    end
    titleBar:SetScript("OnDragStart", function()
        moving = true
        window:StartMoving()
    end)
    titleBar:SetScript("OnDragStop", stopMoving)
    local addonIcon = titleBar:CreateTexture(nil, "ARTWORK")
    addonIcon:SetPoint("TOPLEFT", 17, -6)
    addonIcon:SetSize(33, 33)
    addonIcon:SetTexture(ICON_TEXTURE)
    label(titleBar, "GameFontNormalLarge", 59, -8, 150, "SlashikKeyCount")
    local versionLabel = label(titleBar, "GameFontHighlightSmall", 60, -29, 65, "Version:")
    versionLabel:SetFont(STANDARD_TEXT_FONT, 8, "")
    versionLabel:SetTextColor(0.7, 0.7, 0.7)
    local tocVersion = C_AddOns.GetAddOnMetadata(addonName, "Version")
    local displayVersion = tocVersion and tocVersion:match("^%s*(%d+%.%d+)")
    local version = label(titleBar, "GameFontHighlightSmall", 0, 0, 100, displayVersion or "—")
    if not version:SetFont("Fonts\\2002B.TTF", 8, "") then
        version:SetFont(STANDARD_TEXT_FONT, 8, "OUTLINE")
    end
    version:ClearAllPoints()
    version:SetPoint("LEFT", versionLabel, "LEFT", versionLabel:GetStringWidth() + 4, 0)
    local filters = createHistoryFilters(layout)
    window.filters = filters
    local close = CreateFrame("Button", nil, window, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -4, -4)

    window.headerDivider = fill(layout, "BORDER", 16, -50, COMPACT_WIDTH - 32, 1, 0.23, 0.32, 0.43, 1)
    window.leftDivider = fill(layout, "BORDER", HISTORY_WIDTH + 24, -62, 1, 395, 0.23, 0.32, 0.43, 1)
    window.rightDivider = fill(layout, "BORDER", COMPACT_WIDTH - 6, -62, 1, 395, 0.23, 0.32, 0.43, 1)

    window.headers = {}
    for _, column in ipairs(HISTORY_COLUMNS) do
        local field = column.field
        window.headers[field] = sortHeading(layout, column, -61, function()
            historySortAscending = historySortField == field and not historySortAscending
            historySortField = field
            positionSortArrow(window.sortArrow, window.headers[field], historySortAscending)
            addon.RefreshHistory(true)
        end)
    end
    window.sortArrow = createSortArrow(layout)
    positionSortArrow(window.sortArrow, window.headers[historySortField], historySortAscending)

    local scroll = CreateFrame("ScrollFrame", "SlashikKeyCountHistoryScrollFrame", layout, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 16, -86)
    scroll:SetSize(HISTORY_ROW_WIDTH, WINDOW_HEIGHT - 108)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(HISTORY_ROW_WIDTH, WINDOW_HEIGHT - 108)
    window.scroll, window.scrollContent = scroll, content

    window.rows = {}
    scroll:SetScrollChild(content)
    scroll:HookScript("OnVerticalScroll", refreshHistoryRows)

    window.empty = label(layout, "GameFontDisable", 24, -98, 420, "No Mythic+ attempts recorded yet.")

    function window:SetRightPane(pane)
        local wasExpanded = rightPane ~= nil
        rightPane = pane
        if wasExpanded ~= (pane ~= nil) then
            fitWindow()
        else
            refreshHistoryRows()
        end
        refreshRightPane()
    end
    window.detailsButton = featureButton(layout, "Details", NOTE_TEXTURE, -62, function()
        window:SetRightPane(rightPane ~= "details" and "details" or nil)
    end)
    window.seasonButton = featureButton(layout, "Season\nSummary", "Interface\\Icons\\INV_Misc_Map_01", -120, function()
        window:SetRightPane(rightPane ~= "season" and "season" or nil)
    end)
    window.seasonSummary = createSummary(layout, false)
    window.characterButton = featureButton(layout, "Characters\nSummary", "Interface\\Icons\\INV_Misc_GroupLooking", -178, function()
        window:SetRightPane(rightPane ~= "character" and "character" or nil)
    end)
    window.characterSummary = createSummary(layout, true)

    local detail = CreateFrame("Frame", nil, layout)
    detail:SetPoint("TOPLEFT", COMPACT_WIDTH + 4, -63)
    detail:SetSize(DETAIL_WIDTH, 391)
    window.detail = detail
    window.detailEmpty = label(layout, "GameFontDisable", COMPACT_WIDTH + 4, -67, DETAIL_WIDTH, "No run selected.")
    detail.title = label(detail, "GameFontNormalLarge", 0, 0, 400)
    detail.result = label(detail, "GameFontHighlight", 0, -26, 400)
    detail.date = label(detail, "GameFontHighlightSmall", 0, -47, 400)
    detail.deaths = label(detail, "GameFontHighlightSmall", 0, -66, 400)
    detail.character = label(detail, "GameFontHighlightSmall", 0, -85, 200)
    detail.reason = label(detail, "GameFontDisableSmall", 205, -85, 195)
    label(detail, "GameFontNormalSmall", 0, -111, 400, "Affixes")
    detail.affixes = label(detail, "GameFontHighlightSmall", 0, -129, 400)
    detail.affixes:SetWordWrap(true)
    detail.affixes:SetMaxLines(2)

    detail.headers = {}
    for _, column in ipairs(PLAYER_COLUMNS) do
        local field = column.field
        detail.headers[field] = sortHeading(detail, column, -163, function()
            partySortAscending = partySortField == field and not partySortAscending
            partySortField = field
            positionSortArrow(detail.sortArrow, detail.headers[field], partySortAscending)
            refreshDetails()
        end)
    end
    detail.sortArrow = createSortArrow(detail)
    positionSortArrow(detail.sortArrow, detail.headers[partySortField], partySortAscending)

    detail.members = {}
    for index = 1, 8 do
        local row = {}
        for columnIndex, column in ipairs(PLAYER_COLUMNS) do
            row[columnIndex] = label(detail, "GameFontHighlightSmall", column.x,
                -PARTY_ROW_TOP - (index - 1) * PARTY_ROW_HEIGHT, column.width)
        end
        detail.members[index] = row
    end
    detail.more = label(detail, "GameFontDisableSmall", 0, -346, 400)
    detail.meterStatus = label(detail, "GameFontDisableSmall", 0, -371, 400)
    createRunNote(detail, layout)

    local panel, showLog
    local debugButton = featureButton(layout, "Debug Log", "Interface\\Icons\\INV_Misc_Book_09", 21, function(self)
        addon.RunLogged("open debug log", function()
            if not panel then
                panel, showLog = createDebugPanel()
            end
            if panel:IsShown() then
                panel:Hide()
                filters:Show()
                self.selected:Hide()
            else
                filters:Hide()
                panel:Show()
                self.selected:Show()
                showLog(1)
            end
        end)
    end, "BOTTOMLEFT")
    local sizing
    local function stopSizing()
        if sizing then
            sizing = nil
            window:StopMovingOrSizing()
            window:SetUserPlaced(false)
            local scale = window:GetWidth() / layoutWidth()
            windowSettings.widthScale = scale
            windowSettings.designHeight = window:GetHeight() / scale
            saveWindowPosition()
        end
    end
    local grip = CreateFrame("Button", nil, window)
    grip:SetPoint("BOTTOMRIGHT", -3, 3)
    grip:SetFrameLevel(layout:GetFrameLevel() + 11)
    grip:SetSize(18, 18)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetScript("OnMouseDown", function(_, mouseButton)
        if mouseButton == "LeftButton" then
            sizing = true
            window:StartSizing("BOTTOMRIGHT")
        end
    end)
    grip:SetScript("OnMouseUp", stopSizing)
    window:SetScript("OnSizeChanged", updateWindowLayout)
    window:SetScript("OnHide", function()
        stopSizing()
        stopMoving()
        if panel then
            panel:Hide()
            filters:Show()
            debugButton.selected:Hide()
        end
    end)
end

function addon.ToggleHistory(history, settings)
    if window and window:IsShown() then
        window:Hide()
        return
    end

    runs = history
    windowSettings = settings or windowSettings or {}
    local season = addon.ReadPlain(C_MythicPlus.GetCurrentSeason(), "number")
    currentSeason = season and season > 0 and season or nil
    if not seasonFilterChosen then
        if historyFilters.season ~= currentSeason then
            historyFilters.dungeon = nil
        end
        historyFilters.season = currentSeason
    end
    if not window then
        createWindow()
    end
    window.filters.dungeon:GenerateMenu()
    rightPane = nil
    fitWindow()
    window:Show()
    addon.RefreshHistory(true)
end

function addon.CreateMinimapButton(onClick)
    if not Minimap then
        return
    end

    local control = CreateFrame("Button", "SlashikKeyCountMinimapButton", Minimap)
    control:SetSize(32, 32)
    control:SetFrameStrata("MEDIUM")
    control:SetFrameLevel(Minimap:GetFrameLevel() + 5)
    control:RegisterForClicks("LeftButtonUp")
    control:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local icon = control:CreateTexture(nil, "BACKGROUND")
    icon:SetTexture(ICON_TEXTURE)
    icon:SetSize(22, 22)
    icon:SetPoint("CENTER")
    local border = control:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(54, 54)
    border:SetPoint("TOPLEFT")

    local angle = math.rad(155)
    local function position()
        local radius = math.max(Minimap:GetWidth(), Minimap:GetHeight()) / 2 + 8
        control:ClearAllPoints()
        control:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
    end
    Minimap:HookScript("OnSizeChanged", position)
    position()

    control:SetScript("OnClick", onClick)
    control:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText(addonName)
        GameTooltip:AddLine("Click to open or close key history.", 1, 1, 1)
        GameTooltip:Show()
    end)
    control:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

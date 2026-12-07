-- Original profession provider. Reads learned professions without changing native UI state.
local defaultAtlas = "UI-HUD-MicroMenu-Professions-Up"

local function public(value)
    return type(issecretvalue) ~= "function" or not issecretvalue(value)
end

local function integer(value)
    return public(value) and type(value) == "number" and value >= 0
        and value < math.huge and value == math.floor(value)
end

local function text(value)
    return public(value) and type(value) == "string" and value ~= "" and value or nil
end

local function asset(value)
    if integer(value) and value > 0 then return value end
    -- Inline texture markup must not admit a second escape sequence.
    if text(value) and not value:find("[|:\r\n]") then return value end
end

-- Original palette, keyed by skill line rather than localized names or spell-tab indices.
local colors = {
    [171] = { 0.65, 0.35, 0.85, 1 }, -- Alchemy
    [164] = { 0.75, 0.45, 0.25, 1 }, -- Blacksmithing
    [333] = { 0.35, 0.55, 1, 1 },    -- Enchanting
    [202] = { 0.95, 0.65, 0.15, 1 }, -- Engineering
    [182] = { 0.25, 0.75, 0.35, 1 }, -- Herbalism
    [165] = { 0.65, 0.40, 0.20, 1 }, -- Leatherworking
    [186] = { 0.60, 0.65, 0.75, 1 }, -- Mining
    [393] = { 0.80, 0.65, 0.40, 1 }, -- Skinning
    [197] = { 0.85, 0.40, 0.65, 1 }, -- Tailoring
    [185] = { 0.95, 0.45, 0.20, 1 }, -- Cooking
    [129] = { 0.85, 0.80, 0.60, 1 }, -- First Aid
    [356] = { 0.20, 0.70, 0.85, 1 }, -- Fishing
}

-- The trained cap identifies the rank, even when skill is below that rank's cap.
-- Leave unfamiliar caps unnamed instead of guessing a tier from current skill.
local ranks = { [75] = "Apprentice", [150] = "Journeyman", [225] = "Expert", [300] = "Artisan" }

local function professions()
    if type(GetProfessions) ~= "function" or type(GetProfessionInfo) ~= "function" then return nil end
    local ok, first, second, firstAid, fishing, cooking = pcall(GetProfessions)
    if not ok then return nil end
    local indices = { first, second, firstAid, fishing, cooking }
    local result, seen = {}, {}
    -- Fixed slots: nil primary/secondary entries must not truncate the list.
    for slot = 1, 5 do
        local index = indices[slot]
        if not public(index) then return nil end
        if index ~= nil then
            if not integer(index) or index == 0 then return nil end
            local read, name, icon, rank, maximum, _, _, id = pcall(GetProfessionInfo, index)
            if not read or not public(name) or not public(rank) or not public(id) then return nil end
            if text(name) and integer(id) and id > 0 and integer(rank) and rank > 0 and not seen[id] then
                local entry = { id = id, name = name, icon = asset(icon), current = rank }
                if integer(maximum) and maximum > 0 and rank <= maximum then
                    entry.maximum, entry.rankName = maximum, ranks[maximum]
                end
                result[#result + 1], seen[id] = entry, true
            end
        end
    end
    table.sort(result, function(a, b)
        if a.name == b.name then return a.id < b.id end
        return a.name < b.name
    end)
    return result
end

local function options()
    local result = { { value = 0, label = "None" } }
    for _, entry in ipairs(professions() or {}) do
        result[#result + 1] = { value = entry.id, label = entry.name }
    end
    return result
end

local function state(settings)
    if settings.professionID == 0 then return { empty = true } end
    local entries = professions()
    if entries and integer(settings.professionID) then
        for _, entry in ipairs(entries) do
            if entry.id == settings.professionID then return entry end
        end
    end
    return { reason = entries and "The selected profession is no longer learned. Choose another profession."
        or "Profession information is currently unavailable." }
end

local function label(entry, settings, percent)
    if entry.empty then return "" end
    if not entry.id then return "Unavailable" end
    local parts = {}
    if settings.showName then parts[#parts + 1] = entry.name end
    if settings.showRank then parts[#parts + 1] = entry.rankName or "Rank unavailable" end
    if settings.showPercent then
        parts[#parts + 1] = percent or (entry.maximum and string.format("%.0f%%", entry.current / entry.maximum * 100) or "--")
    end
    return table.concat(parts, " ")
end

local function icon(entry, size)
    if entry.icon then return string.format("|T%s:%.1f:%.1f|t", entry.icon, size, size) end
    -- The native micro button is taller than it is wide. Prefer the atlas's
    -- dimensions so its tools retain their proportions at the bar's height.
    local aspect = 32 / 40
    if type(C_Texture) == "table" and type(C_Texture.GetAtlasInfo) == "function" then
        local ok, info = pcall(C_Texture.GetAtlasInfo, defaultAtlas)
        if ok and public(info) and type(info) == "table"
            and integer(info.width) and info.width > 0 and info.width <= 1000
            and integer(info.height) and info.height > 0 and info.height <= 1000 then
            aspect = info.width / info.height
        end
    end
    return string.format("|A:%s:%.1f:%.1f|a", defaultAtlas, size, size * aspect)
end

local function update(widget)
    local entry, settings = state(widget.settings), widget.settings
    if entry.id and settings.presentation == "gauge" then
        local width = settings.gaugeWidth
        if not integer(width) or width < 80 or width > 400 then width = 160 end
        widget:SetGauge(entry.maximum and entry.current or 0, entry.maximum or 1,
            colors[entry.id] or { 0.45, 0.65, 0.65, 1 }, label(entry, settings), width)
        return
    end
    widget:HideGauge()
    local path, fontSize, flags = widget.label:GetFont()
    local content = widget.content or widget.frame
    local size = math.max(1, math.min(20, (fontSize or 12) * 1.25, content:GetHeight()))
    local prefix, value = icon(entry, size), label(entry, settings)
    local rendered = prefix .. (value ~= "" and " " .. value or "")
    -- Reserve every rounded percentage with the active font to avoid moving neighbours.
    local sizing = widget.professionSizing
    local base = prefix .. " " .. label(entry, settings, "")
    if not sizing or sizing.path ~= path or sizing.fontSize ~= fontSize or sizing.flags ~= flags
        or sizing.base ~= base or sizing.percent ~= settings.showPercent then
        local measure = widget.professionMeasure
        if not measure then
            measure = widget.frame:CreateFontString(nil, "OVERLAY")
            widget.professionMeasure = measure
            measure:Hide(); measure:SetWordWrap(false)
        end
        if measure:SetFont(path, fontSize, flags) ~= true then error("Profession font measurement is unavailable", 0) end
        measure:SetText(rendered)
        local width = measure:GetStringWidth()
        if entry.id and settings.showPercent then
            for percent = 0, 100 do
                measure:SetText(prefix .. " " .. label(entry, settings, percent .. "%"))
                width = math.max(width, measure:GetStringWidth())
            end
            measure:SetText(prefix .. " " .. label(entry, settings, "--"))
            width = math.max(width, measure:GetStringWidth())
        end
        sizing = { path = path, fontSize = fontSize, flags = flags, base = base,
            percent = settings.showPercent, width = math.max(18, math.ceil(width) + 8) }
        widget.professionSizing = sizing
    end
    widget:SetWidth(sizing.width)
    widget:SetText(rendered)
end

local function tooltip(widget, tip)
    local entry = state(widget.settings)
    tip:AddLine(entry.name or "Professions")
    tip:AddLine("Practice makes perfect.", 1, 1, 1)
    if entry.id then
        tip:AddDoubleLine("Rank", entry.rankName or "Unavailable")
        tip:AddDoubleLine("Skill", string.format("%.0f / %s", entry.current,
            entry.maximum and string.format("%.0f", entry.maximum) or "--"))
        if entry.maximum then
            tip:AddDoubleLine("Progress", string.format("%.0f%%", entry.current / entry.maximum * 100))
        end
    else
        tip:AddLine(entry.reason or "Choose a learned profession to watch.", 0.65, 0.65, 0.65, true)
    end
end

Menubar:RegisterWidgetType({
    id = "profession", name = "Professions", clickHint = "Choose profession",
    retainOnDisable = true,
    defaults = { professionID = 0, presentation = "text", gaugeWidth = 160, gaugeStyle = "theme",
        showName = true, showPercent = true, showRank = false },
    defaultPlacement = { bar = "top", alignment = "left", order = 4, sidebarOrder = 14 },
    interval = 2,
    events = { "SKILL_LINES_CHANGED", "SPELLS_CHANGED", "PLAYER_ENTERING_WORLD" },
    settings = {
        { key = "professionID", label = "Watched profession", type = "select", options = options },
        { key = "presentation", label = "Profession display", type = "select", options = {
            { value = "text", label = "Icon and text" }, { value = "gauge", label = "Gauge" },
        } },
        { key = "gaugeWidth", label = "Gauge width", type = "number", min = 80, max = 400, integer = true,
            enabledBy = "presentation", enabledValue = "gauge" },
        { key = "gaugeStyle", label = "Gauge style", type = "select", enabledBy = "presentation", enabledValue = "gauge", options = {
            { value = "theme", label = "Theme default" },
            { value = "square", label = "Square" }, { value = "warcraft", label = "Warcraft" },
        } },
        { key = "showName", label = "Show profession name", type = "toggle" },
        { key = "showPercent", label = "Show percentage", type = "toggle" },
        { key = "showRank", label = "Show rank name", type = "toggle" },
    },
    update = update,
    click = function(widget) return widget:OpenChoiceMenu("professionID", "Watch profession") end,
    tooltip = tooltip,
})

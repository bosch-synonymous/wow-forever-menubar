-- Profession behavior through actual host settings, selection menus and gauge rendering.
-- Native icon appearance and the client's data still require an in-game check.
local root = REPO_ROOT or "."
local Stub = dofile(root .. "/tests/wow_stub.lua")
local passed = 0
local function equal(actual, expected)
    assert(actual == expected, "expected " .. tostring(expected) .. ", got " .. tostring(actual))
end
local function check(name, run)
    local ok, reason = pcall(run)
    if not ok then error(name .. ": " .. tostring(reason), 0) end
    passed = passed + 1; print("PASS " .. name)
end
local function fixture()
    Stub.Install(); MenubarDB = nil
    local f = { slots = { [1] = 4, [4] = 9, [5] = 10 }, data = {
        [4] = { "Alchemy", 136240, 50, 150, 1, 0, 171 },
        [9] = { "Fishing", 136245, 1, 75, 1, 0, 356 },
        [10] = { "Cooking", 133971, 0, 75, 1, 0, 185 },
    } }
    f.secret = setmetatable({}, { __tostring = function() error("restricted value formatted") end })
    issecretvalue = function(value) return rawequal(value, f.secret) end
    GetProfessions = function()
        if f.throw then error("temporary read failure") end
        return unpack(f.slots, 1, 5)
    end
    GetProfessionInfo = function(index) return unpack(f.data[index] or {}, 1, 7) end
    C_SkillInfo = {
        ExpandSkillHeader = function() error("must not expand Skills") end,
        CollapseSkillHeader = function() error("must not collapse Skills") end,
        SetSelectedSkill = function() error("must not change Skills selection") end,
    }
    local function loadAddon(directory, toc)
        for line in io.lines(directory .. "/" .. toc) do
            local file = line:match("^%s*(%S+%.lua)%s*$")
            if file then dofile(directory .. "/" .. file) end
        end
    end
    loadAddon(root .. "/src/menubar-core", "Menubar.toc")
    loadAddon(root .. "/src/menubar-profession", "Menubar_Profession.toc")
    Menubar:Start()
    Stub.EnableAllWidgets(Menubar)
    f.host = Menubar
    for _, widget in pairs(Menubar.runtime) do f.widget = widget end
    function f:refresh()
        self.host:RefreshWidget(self.widget.id); self.host:Layout()
        equal(self.widget.failed, nil)
    end
    function f:open()
        self.widget.frame:Click("LeftButton")
        return Stub.menus[#Stub.menus]
    end
    function f:choose(name) Stub.MenuItem(self:open(), name).callback() end
    function f:control(caption)
        for _, control in ipairs(self.host.UI.window.controls) do
            if control.caption == caption then return control end
        end
        error("missing setting " .. caption)
    end
    return f
end

check("Professions starts with the native menu icon and offers only nonzero learned skills across empty slots", function()
    local f = fixture(); local widget = f.widget
    equal(widget.settings.professionID, 0)
    assert(widget.text:find("|A:UI-HUD-MicroMenu-Professions-Up:", 1, true))
    assert(widget.text:match("^|A:.-|a$"))
    local menu = f:open()
    equal(menu.title, "Watch profession"); equal(#menu.children, 3)
    equal(Stub.MenuItem(menu, "None").selected(), true)
    assert(Stub.MenuItem(menu, "Alchemy") and Stub.MenuItem(menu, "Fishing"))
    f:choose("Fishing")
    equal(widget.settings.professionID, 356)
    assert(widget.text:find("|T136245:", 1, true)); assert(widget.text:find("Fishing 1%", 1, true))
end)

check("Professions uses stable IDs when spell tabs change and preserves an unlearned selection", function()
    local f = fixture(); f:choose("Alchemy")
    f.slots[1], f.data[7], f.data[4] = 7, f.data[4], nil
    f:refresh(); equal(f.widget.settings.professionID, 171)
    assert(f.widget.text:find("Alchemy 33%", 1, true))
    f.slots[1] = nil; f:refresh()
    equal(f.widget.settings.professionID, 171); assert(f.widget.text:find("Unavailable", 1, true))
    f.slots[1] = 7; f:refresh(); assert(f.widget.text:find("Alchemy 33%", 1, true))
    f:choose("None"); equal(f.widget.settings.professionID, 0)
end)

check("the default profession menu icon preserves native atlas proportions and tolerates missing metadata", function()
    local f = fixture()
    C_Texture = { GetAtlasInfo = function() return { width = 30, height = 40 } end }
    f:refresh()
    local height, width = f.widget.text:match("Up:([%d.]+):([%d.]+)|a")
    assert(math.abs(tonumber(width) / tonumber(height) - 0.75) < 0.01)
    C_Texture.GetAtlasInfo = function() return f.secret end
    f:refresh(); assert(f.widget.text:find("|A:", 1, true))
    C_Texture = nil
end)

check("a profession unlearned while its picker is open cannot be selected from a stale row", function()
    local f = fixture(); local choose = Stub.MenuItem(f:open(), "Alchemy").callback
    f.data[4][3] = 0
    choose(); equal(f.widget.settings.professionID, 0)
    f.data[4][3] = 1; choose(); equal(f.widget.settings.professionID, 0)
end)

check("Professions settings and left-click picker edit the same saved instance and keep duplicates independent", function()
    local f = fixture(); local first = f.widget
    local instance = f.host:AddWidget("profession"); local other = f.host.runtime[instance.id]
    f.host.UI:OpenWidget(first.id)
    f:choose("Alchemy")
    equal(f:control("Watched profession"):GetText(), "Alchemy")
    equal(first.instance.settings.professionID, 171); equal(other.settings.professionID, 0)
    f:control("Show rank name"):Click(); equal(first.settings.showRank, true)
    f:control("Show profession name"):Click(); equal(first.settings.showName, false)
    assert(first.text:find("Journeyman 33%", 1, true))
    f.host:Rebuild(); equal(f.host.runtime[first.id].settings.professionID, 171)
end)

check("Professions renders independent name percentage and trained rank options with or without a gauge", function()
    local f = fixture(); f:choose("Alchemy"); local widget = f.widget
    widget.settings.showRank = true
    for _, presentation in ipairs({ "gauge", "text" }) do
        widget.settings.presentation = presentation
        for mask = 0, 7 do
            widget.settings.showName = mask % 2 == 1
            widget.settings.showPercent = math.floor(mask / 2) % 2 == 1
            widget.settings.showRank = math.floor(mask / 4) % 2 == 1
            f:refresh()
            local value = presentation == "gauge" and widget.gaugeLabel:GetText() or widget.text
            equal(value:find("Alchemy", 1, true) ~= nil, widget.settings.showName)
            equal(value:find("33%", 1, true) ~= nil, widget.settings.showPercent)
            equal(value:find("Journeyman", 1, true) ~= nil, widget.settings.showRank)
            equal(value:find("|T", 1, true) ~= nil, presentation == "text")
            equal(widget.label:IsShown(), presentation == "text")
        end
    end
end)

check("Professions gauges follow theme and explicit styles and use different profession colours", function()
    local f = fixture(); f:choose("Alchemy"); local widget = f.widget
    widget.settings.presentation = "gauge"; widget.settings.gaugeWidth = 220
    for _, choice in ipairs({ { "system7", "square" }, { "macos8", "square" }, { "macosx", "square" },
        { "macos27", "square" }, { "warcraftBrown", "warcraft" }, { "warcraftBlack", "warcraft" }, { "warcraftRed", "warcraft" } }) do
        assert(MenubarModel.ApplyTheme(f.host:GetProfile(), choice[1]))
        f.host:Rebuild(); equal(widget.failed, nil)
        equal(widget.gaugeStyleUsed, choice[2]); equal(widget.width, 220)
        equal(widget.gauge:GetValue(), 50)
        local low, high = widget.gauge:GetMinMaxValues(); equal(low, 0); equal(high, 150)
    end
    for _, style in ipairs({ "square", "warcraft" }) do
        widget.settings.gaugeStyle = style; f:refresh(); equal(widget.gaugeStyleUsed, style)
    end
    local alchemy = { widget.gauge:GetStatusBarColor() }
    f:choose("Fishing"); local fishing = { widget.gauge:GetStatusBarColor() }
    assert(alchemy[1] ~= fishing[1] or alchemy[2] ~= fishing[2] or alchemy[3] ~= fishing[3])
    f:choose("None"); equal(widget.gaugeActive, false)
    assert(widget.text:find("UI-HUD-MicroMenu-Professions-Up", 1, true))
end)

check("profession progress keeps text width steady and reserves the capped percentage", function()
    local f = fixture(); f:choose("Alchemy"); local widget = f.widget
    local width, measure = widget.width, widget.professionMeasure
    for _, current in ipairs({ 1, 99, 149, 150 }) do
        f.data[4][3] = current; f:refresh()
        equal(widget.width, width); equal(widget.professionMeasure, measure)
        assert(widget.label:GetStringWidth() + 8 <= width)
    end
    assert(widget.text:find("100%", 1, true))
    widget.instance.enabled = false; f.host:Rebuild()
    widget.instance.enabled = true; f.host:Rebuild()
    equal(f.host.runtime[widget.id].settings.professionID, 171)
end)

check("restricted unavailable and malformed profession data recover without rewriting focus or inventing progress", function()
    local f = fixture(); f:choose("Alchemy"); local widget = f.widget
    for _, bad in ipairs({ f.secret, -1, math.huge, 0/0, "50" }) do
        f.data[4][3] = bad; f:refresh()
        equal(widget.settings.professionID, 171); assert(widget.text:find("Unavailable", 1, true))
    end
    f.data[4][3] = 50
    for _, bad in ipairs({ f.secret, 0, -1, 1, math.huge, "150" }) do
        f.data[4][4] = bad; f:refresh()
        assert(widget.text:find("--", 1, true)); equal(widget.settings.professionID, 171)
    end
    f.throw = true; f:refresh(); assert(widget.text:find("Unavailable", 1, true))
    f.throw = false; f.data[4][4] = 150; f:refresh(); assert(widget.text:find("33%", 1, true))
    f.data[4][2] = f.secret; f:refresh()
    assert(widget.text:find("UI-HUD-MicroMenu-Professions-Up", 1, true))
end)

check("profession tooltips report the trained rank and skill while unfamiliar caps stay unnamed", function()
    local f = fixture(); f:choose("Alchemy")
    local lines = {}
    local tip = {
        AddLine = function(_, value) lines[#lines + 1] = value end,
        AddDoubleLine = function(_, left, right) lines[#lines + 1] = left .. ": " .. right end,
    }
    f.widget.definition.tooltip(f.widget, tip)
    local value = table.concat(lines, "\n")
    assert(value:find("Rank: Journeyman", 1, true)); assert(value:find("Skill: 50 / 150", 1, true))
    f.data[4][4] = 999; f.widget.settings.showRank = true; f:refresh()
    assert(f.widget.text:find("Rank unavailable", 1, true))
    lines = {}; f.widget.definition.tooltip(f.widget, tip)
    assert(table.concat(lines, "\n"):find("Rank: Unavailable", 1, true))
end)

print(passed .. " profession host integration tests passed")

local root = REPO_ROOT or "."
local base = dofile(root .. "/tests/game_menu_fixture.lua")
local passed = 0
local function equal(actual, expected) assert(actual == expected, "expected " .. tostring(expected) .. ", got " .. tostring(actual)) end
local function check(title, run)
    local ok, reason = pcall(run); assert(ok, title .. ": " .. tostring(reason))
    passed = passed+1; print("PASS " .. title)
end
local function fixture()
    local f = base()
    dofile(root .. "/src/menubar-classic/Classic.lua")
    f.ids = {}
    for _, action in ipairs(f.host:GetGameMenuActions()) do f.ids[#f.ids+1] = "classic_" .. action.id end
    f.host:RegisterWidgetType({id="noise", name="Other widget", defaultPlacement=false, defaults={caption="Other"},
        update=function(widget) widget:SetText(widget.settings.caption) end})
    function f:group(bar)
        local record = self:menu()
        local add = self.Stub.MenuItem(self.Stub.MenuItem(record, "Menubar"), "Add widget")
        if bar == "bottom" then
            Menu.GetManager():CloseMenus()
            self.host.UI:BarMenu(self.host.bars.bottom.menu, "bottom")
            record = self.Stub.menus[#self.Stub.menus]
            add = self.Stub.MenuItem(self.Stub.MenuItem(record, "Menubar"), "Add widget")
        end
        return self.Stub.MenuItem(add, "Classic Buttons"), add
    end
    return f
end
local function assertBlock(f, ids, bar)
    local list = f.host:DisplayInstances(bar, "right")
    local offset = #list-#ids
    assert(offset >= 0)
    for index, typeID in ipairs(ids) do
        local item = list[offset+index]
        equal(item.type, typeID); equal(item.bar, bar); equal(item.alignment, "right")
    end
end

check("Classic Buttons is one Add widget submenu with individually addable destinations in WoW order", function()
    local f = fixture(); local group, add = f:group()
    equal(#add.children, 2); equal(#group.children, 14)
    equal(group.children[1].text, "Add all missing buttons")
    equal(group.children[2].text, "Arrange buttons together")
    equal(group.children[1]:IsEnabled(), true); equal(group.children[2]:IsEnabled(), false)
    for index, entry in ipairs(f.host:GetGameMenuActions()) do equal(group.children[index+2].text, entry.title) end
    equal(f.Stub.MenuItem(add, "Other widget").text, "Other widget")
    local opened
    f.host.UI.OpenWidget = function(_, id) opened = id end
    f.Stub.MenuItem(group, "Quest Log").callback()
    equal(#f.host:SidebarInstances(), 1)
    equal(f.host.runtime[opened].instance.type, "classic_quests")
end)

check("adding all creates one ordered block with one rebuild and no settings-window interruption", function()
    local f = fixture(); f.host:AddWidget("noise", "top", "right")
    local rebuild, native = 0, f.host.Rebuild
    f.host.Rebuild = function(host) rebuild = rebuild+1; return native(host) end
    f.host.UI.OpenWidget = function() error("bulk add must not open twelve settings pages") end
    local group = f:group(); local add = f.Stub.MenuItem(group, "Add all missing buttons").callback
    add(); equal(#f.host:SidebarInstances(), 13); equal(rebuild, 1)
    assertBlock(f, f.ids, "top")
    add(); equal(#f.host:SidebarInstances(), 13); equal(rebuild, 1)
    local current = f:group()
    equal(f.Stub.MenuItem(current, "Add all missing buttons"):IsEnabled(), false)
    equal(f.Stub.MenuItem(current, "Arrange buttons together"):IsEnabled(), true)
end)

check("missing counts include disabled and differently placed buttons without duplicating or enabling them", function()
    local f = fixture(); f.host:GetProfile().placement = "both"; f.host:Rebuild()
    local character = f.host:AddWidget(f.ids[1], "top", "left"); character.enabled = false
    character.settings.keep = "saved"
    local quests = f.host:AddWidget("classic_quests", "bottom", "center")
    local settings = character.settings
    local added = f.host:AddMissingWidgetGroup(f.ids, "bottom")
    equal(#added, 10); equal(#f.host:SidebarInstances(), 12)
    equal(character.enabled, false); equal(character.settings, settings); equal(character.settings.keep, "saved")
    equal(character.bar, "top"); equal(character.alignment, "left")
    equal(quests.bar, "bottom"); equal(quests.alignment, "center")
    local types = {}; for _, instance in ipairs(added) do types[#types+1] = instance.type end
    assertBlock(f, types, "bottom")
    equal(#f.host:AddMissingWidgetGroup(f.ids, "bottom"), 0)
end)

check("arrange gathers existing scattered buttons while preserving identities settings and unrelated placement", function()
    local f = fixture(); f.host:GetProfile().placement = "both"; f.host:Rebuild()
    local originals, instanceIDs, settings = {}, {}, {}
    local alignments = {"left", "center", "right"}
    for index = #f.ids, 1, -1 do
        local item = f.host:AddWidget(f.ids[index], index%2 == 0 and "top" or "bottom", alignments[index%3+1])
        item.settings.keep = index
        if index == 1 then item.enabled = false end
        originals[item.id], instanceIDs[#instanceIDs+1], settings[item.id] = item, item.id, item.settings
        f.host:AddWidget("noise", item.bar, item.alignment)
    end
    local other = {}
    for _, item in ipairs(f.host:SidebarInstances()) do if item.type == "noise" then other[item.id] = {item.bar, item.alignment} end end
    local group = f:group("bottom")
    f.Stub.MenuItem(group, "Arrange buttons together").callback()
    equal(#f.host:SidebarInstances(), 24); assertBlock(f, f.ids, "bottom")
    local seen = {}
    for _, item in ipairs(f.host:SidebarInstances()) do
        assert(not seen[item.id]); seen[item.id] = true
        if originals[item.id] then equal(item, originals[item.id]); equal(item.settings, settings[item.id])
        else equal(item.bar, other[item.id][1]); equal(item.alignment, other[item.id][2]) end
    end
    for _, id in ipairs(instanceIDs) do assert(seen[id]) end
    for _, item in pairs(originals) do if item.type == f.ids[1] then equal(item.enabled, false) end end
end)

check("single-bar placement cannot interleave the new block with old widgets from a hidden bar after reload", function()
    local f = fixture()
    f.host:AddWidget("noise", "top", "right"); f.host:AddWidget("noise", "bottom", "right")
    f.host:AddMissingWidgetGroup(f.ids, "top"); assertBlock(f, f.ids, "top")
    MenubarModel.Initialize(f.host.db, f.host.characterKey)
    f.host:Rebuild(); assertBlock(f, f.ids, "top")
    f.host:ArrangeWidgetGroup(f.ids, "top")
    MenubarModel.Initialize(f.host.db, f.host.characterKey)
    f.host:Rebuild(); assertBlock(f, f.ids, "top")
end)

check("bulk actions reject closed profile-switched and replaced-registration menu sessions", function()
    for _, invalidate in ipairs({
        function() Menu.GetManager():CloseMenus() end,
        function(f)
            f.host.db.profiles.Other = MenubarModel.DeepCopy(f.host:GetProfile())
            MenubarModel.SetProfile(f.host.db, f.host.characterKey, "Other")
        end,
        function(f) f.host.types[f.ids[1]] = {} end,
    }) do
        local f = fixture(); local group = f:group()
        local callback = f.Stub.MenuItem(group, "Add all missing buttons").callback
        invalidate(f); callback(); equal(#f.host:SidebarInstances(), 0)
    end
end)

check("a fresh bulk action rechecks live additions and leaves other characters and appearance unchanged", function()
    local f = fixture(); local group = f:group()
    local callback = f.Stub.MenuItem(group, "Add all missing buttons").callback
    MenubarModel.AddWidget(f.host.db, f.host.characterKey, f.ids[1], {}, {bar="top", alignment="left"})
    local other = MenubarModel.GetCharacter(f.host.db, "other-character")
    local profile, theme, spacing = f.host:GetProfile(), f.host:GetProfile().theme, f.host:GetProfile().spacing
    callback(); equal(#f.host:SidebarInstances(), 12); equal(#other.widgets, 0)
    equal(f.host:GetProfile(), profile); equal(profile.theme, theme); equal(profile.spacing, spacing)
    local count = 0; for _, instance in ipairs(f.host:SidebarInstances()) do if instance.type == f.ids[1] then count = count+1 end end
    equal(count, 1)
end)

check("group declarations are copied and invalid metadata is rejected before registration", function()
    local f = fixture()
    for _, declaration in ipairs({{addGroup=""}, {addGroup=true}, {addLabel=false}, {addOrder=0}, {addOrder=1.5}, {addOrder=math.huge}}) do
        declaration.id, declaration.name, declaration.defaultPlacement = "bad-group", "Bad", false
        equal(pcall(f.host.RegisterWidgetType, f.host, declaration), false)
        equal(f.host.types[declaration.id], nil)
    end
    local declaration = {id="copied-group", name="Copied", defaultPlacement=false, addGroup="Extra", addOrder=2, addLabel="Original"}
    f.host:RegisterWidgetType(declaration)
    declaration.addGroup, declaration.addOrder, declaration.addLabel = "Changed", 9, "Changed"
    equal(f.host.types[declaration.id].addGroup, "Extra")
    equal(f.host.types[declaration.id].addLabel, "Original")
end)

check("bulk input validation is atomic and duplicate type IDs cannot produce duplicate additions", function()
    local f = fixture()
    equal(pcall(f.host.AddMissingWidgetGroup, f.host, {f.ids[1], "missing-provider"}, "top"), false)
    equal(#f.host:SidebarInstances(), 0)
    equal(#f.host:AddMissingWidgetGroup({f.ids[1], f.ids[1]}, "top"), 1)
end)

check("group placement remains ordinary UI during combat and retains deliberately duplicated instances", function()
    local f = fixture()
    local first = f.host:AddWidget(f.ids[1], "top", "left")
    local second = f.host:AddWidget(f.ids[1], "top", "center")
    local widget = f.host.runtime[first.id]
    widget.frame:GetScript("OnEnter")(widget.frame)
    f:enterCombat()
    equal(#f.host:AddMissingWidgetGroup(f.ids, "top"), 11)
    equal(f.host:ArrangeWidgetGroup(f.ids, "top"), 13)
    equal(MenubarModel.GetWidget(f.host.db, f.host.characterKey, first.id), first)
    equal(MenubarModel.GetWidget(f.host.db, f.host.characterKey, second.id), second)
    equal(#f.calls, 0)
    for _, current in pairs(f.host.runtime) do assert(not current.failed) end
end)

check("the settings Add widget menu refreshes its sidebar once without changing the selected page", function()
    local f = fixture(); f.host.UI:OpenSettings()
    local window = assert(f.host.UI.window)
    local function open()
        f.host.UI:Context(window.add, function(menu)
            f.host.UI:AddWidgetMenu(menu, nil, function() return window:IsVisible() end)
        end)
        return f.Stub.MenuItem(f.Stub.menus[#f.Stub.menus], "Classic Buttons")
    end
    local group = open()
    f.host.UI.OpenWidget = function() error("bulk add changed the selected settings page") end
    f.Stub.MenuItem(group, "Add all missing buttons").callback()
    equal(#f.host:SidebarInstances(), 12); equal(window:IsVisible(), true)
    equal(f.host.UI.widgetID, nil)
    local arrange = f.Stub.MenuItem(open(), "Arrange buttons together").callback
    window:Hide(); arrange()
    equal(#f.host:SidebarInstances(), 12)
end)

print(passed .. " widget group tests passed")

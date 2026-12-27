-- Integration through the real host and native-click contract fixture.
local root = REPO_ROOT or "."
local base = dofile(root .. "/tests/game_menu_fixture.lua")
local passed = 0
local function equal(actual, expected) assert(actual == expected, "expected " .. tostring(expected) .. ", got " .. tostring(actual)) end
local function check(title, run)
    local ok, reason = pcall(run)
    assert(ok, title .. ": " .. tostring(reason))
    passed = passed+1; print("PASS " .. title)
end
local function fixture()
    local f = base()
    dofile(root .. "/src/menubar-classic/Classic.lua")
    function f:add(id, bar)
        local instance = assert(self.host:AddWidget("classic_" .. id, bar or "top"))
        local widget = assert(self.host.runtime[instance.id])
        assert(not widget.failed, tostring(widget.failed))
        return widget
    end
    function f:hover(widget) widget.frame:GetScript("OnEnter")(widget.frame); return self.game.nativeProxy end
    return f
end

check("each destination is a separate optional widget with no selection setting or automatic placement", function()
    local f = fixture(); local count = 0
    for id, definition in pairs(f.host.types) do
        if id:find("classic_", 1, true) == 1 then
            count = count+1; equal(#definition.settings, id == "classic_group" and 1 or 0); equal(definition.defaultPlacement, false)
        end
    end
    equal(count, 12)
    for _, widget in pairs(f.host.runtime) do assert(not widget.instance.type:find("classic_", 1, true)) end
    local list = f.host:GetGameMenuActions(); list[1].title = "foreign change"
    equal(f.host:GetGameMenuActions()[1].title, "Character")
end)

check("all twelve independent icons use native hardware clicks and retain readable overflow names", function()
    local f = fixture()
    for index, entry in ipairs(f.host:GetGameMenuActions()) do
        local widget = f:add(entry.id)
        equal(widget.text, entry.title); equal(widget.label:GetText(), ""); equal(widget.width, 24)
        equal(widget.frame:IsEnabled(), true)
        local proxy = f:hover(widget)
        equal(f.game.nativeLease.entry.id, entry.id); equal(proxy:GetParent(), UIParent)
        equal(proxy:GetScript("OnClick"), f.nativeOnClick)
        f:hardwareClick(proxy)
        equal(#f.calls, index); equal(f.calls[index].target, _G[f.game:Entry(entry.id).button])
        equal(f.game.nativeLease, nil); equal(proxy:IsShown(), false)
    end
    equal(f.proxyCreations, 12) -- Eleven fixed combat targets and one shared hover proxy.
end)

check("right click and Shift left click open standard settings and menu without a native game action", function()
    for _, button in ipairs({ "RightButton", "LeftButton" }) do
        local f = fixture(); local widget = f:add("character")
        local proxy = f:hover(widget)
        local opened
        f.host.UI.OpenWidget = function(_, id) opened = id end
        f.host.UI.WidgetMenu = function(_, owner, instance) opened = instance.id; equal(owner, widget.frame) end
        IsShiftKeyDown = function() return button == "LeftButton" end
        f:hardwareClick(proxy, button)
        equal(opened, widget.id); equal(#f.calls, 0); equal(f.game.nativeLease, nil)
    end
end)

check("native combat disablement preserves widget settings input and recovery", function()
    local f = fixture(); local widget = f:add("shop"); local proxy = f:hover(widget)
    f:enterCombat(); f:hardwareClick(proxy); equal(#f.calls, 0)
    StoreMicroButton:Disable()
    widget:Refresh(); equal(widget.gameMenuTexture:GetAlpha(), .45)
    equal(widget.frame:IsEnabled(), true)
    local opened
    f.host.UI.OpenWidget = function(_, id) opened = id end
    widget.frame:GetScript("OnClick")(widget.frame, "RightButton"); equal(opened, widget.id)
    f.combat = false; StoreMicroButton:Enable(); proxy:GetScript("OnEvent")(); widget:Refresh()
    equal(widget.gameMenuTexture:GetAlpha(), 1)
    f:hardwareClick(f:hover(widget)); equal(#f.calls, 1)
end)

check("remove hide rebuild and profile replacement cannot replay an armed widget click", function()
    for _, invalidate in ipairs({
        function(f, widget) f.host:RemoveWidget(widget.id) end,
        function(_, widget) widget.frame:Hide() end,
        function(f) f.host:Rebuild() end,
        function(f)
            f.host.db.profiles.Other = MenubarModel.DeepCopy(f.host:GetProfile())
            MenubarModel.SetProfile(f.host.db, f.host.characterKey, "Other")
        end,
    }) do
        local f = fixture(); local widget = f:add("character"); local proxy = f:hover(widget)
        invalidate(f, widget); f:hardwareClick(proxy); equal(#f.calls, 0)
        equal(f.game.nativeLease, nil)
    end
end)

check("two instances keep independent placement artwork settings and notifications", function()
    local f = fixture(); local profile = f.host:GetProfile(); profile.placement = "both"
    local character = f:add("character", "top"); local quests = f:add("quests", "bottom")
    equal(character.instance.bar, "top"); equal(quests.instance.bar, "bottom")
    assert(character.gameMenuTexture ~= quests.gameMenuTexture)
    for _, theme in ipairs({ "system7", "macos8", "macosx", "macos27", "warcraftBrown", "warcraftBlack", "warcraftRed" }) do
        MenubarModel.ApplyTheme(profile, theme); f.host:Rebuild()
        character, quests = f.host.runtime[character.id], f.host.runtime[quests.id]
        assert(not character.failed and not quests.failed)
        equal(character.gameMenuTexture:IsShown(), true)
        local row = character.gameMenuTexture.texCoords[3]
        if theme == "macos27" then equal(row, 3/8); equal(character.gameMenuTexture.vertexColor[1], profile.textColor[1]) end
    end
    f.notices = true; character:Refresh(); quests:Refresh()
    equal(character.gameMenuMark:IsShown(), true); equal(quests.gameMenuMark:IsShown(), true)
    f.host:RemoveWidget(character.id)
    equal(character.gameMenuTexture:IsShown(), false); equal(quests.gameMenuTexture:IsShown(), true)
end)

check("Group Finder owns a native eye and restarts its current animation after hide and show", function()
    local f = fixture(); local create = CreateFrame; local allocated = 0
    LFGEyeTemplateMixin = { OnUpdate = function() end }
    CreateFrame = function(kind, name, parent, template)
        if template ~= "LFGEyeTemplate" then return create(kind, name, parent, template) end
        allocated = allocated+1
        local eye = create(kind, name, parent)
        eye.texture = eye:CreateTexture()
        function eye:StopAnimating() self.animating = nil end
        function eye:SetStaticMode(value) self.static = value end
        function eye:StartInitialAnimation() self.animating = "searching" end
        function eye:StartFoundAnimationInit() self.animating = "found" end
        return eye
    end
    f.static = false
    local widget = f:add("group"); local eye = widget.gameMenuEye
    equal(eye.animating, "searching"); equal(eye:IsMouseEnabled(), false)
    equal(widget.gameMenuTexture:IsShown(), false)
    QueueStatusButton.Eye.currAnim = "FOUND_LOOP"; widget:Refresh(); equal(eye.animating, "found")
    widget.frame:Hide(); equal(eye.animating, nil)
    widget.frame:Show(); widget:Refresh(); equal(eye.animating, "found"); equal(allocated, 1)
    f.host:RemoveWidget(widget.id); equal(eye:IsShown(), false); equal(eye.animating, nil)
    equal(QueueStatusButton:GetParent(), UIParent)
end)

check("ordinary callbacks and older hosts cannot synthesize a protected game action", function()
    local f = fixture(); local widget = f:add("game")
    widget.frame:GetScript("OnClick")(widget.frame, "LeftButton"); equal(#f.calls, 0)
    f.host.CAPABILITIES.gameMenuWidgets = nil
    dofile(root .. "/src/menubar-classic/Classic.lua")
    assert(f.Stub.messages[#f.Stub.messages]:find("requires a newer Menubar"))
end)

check("disabled buttons reuse their frame and presentation without replaying stale native clicks", function()
    local f = fixture(); local widget = f:add("character"); local frame, icon = widget.frame, widget.gameMenuTexture
    for _ = 1, 4 do
        local proxy = f:hover(widget)
        widget.instance.enabled = false; f.host:Rebuild()
        f:hardwareClick(proxy); equal(#f.calls, 0)
        equal(widget.gameMenuAction, nil); equal(icon:IsShown(), false)
        widget.instance.enabled = true; f.host:Rebuild()
        equal(f.host.runtime[widget.id], widget); equal(widget.frame, frame); equal(widget.gameMenuTexture, icon)
    end
    local proxy = f:hover(widget)
    widget.frame:SetWidth(widget.width+10); f:hardwareClick(proxy); equal(#f.calls, 0)
    widget.frame:SetWidth(widget.width)
    f:hardwareClick(f:hover(widget)); equal(#f.calls, 1); equal(f.proxyCreations, 2)
end)

check("render failure clears native input and owned art and successful refresh restores the same button", function()
    local f = fixture(); local widget = f:add("character"); local proxy = f:hover(widget)
    local icon, setTexture = widget.gameMenuTexture, widget.gameMenuTexture.SetTexture
    icon.SetTexture = function() error("temporary icon failure") end
    widget:Refresh(); assert(widget.failed)
    equal(widget.gameMenuAction, nil); equal(icon:IsShown(), false)
    f:hardwareClick(proxy); equal(#f.calls, 0)
    icon.SetTexture = setTexture
    widget:Refresh(); equal(widget.failed, nil); equal(widget.gameMenuTexture, icon)
    equal(icon:IsShown(), true); equal(widget.label:GetText(), "")
    f:hardwareClick(f:hover(widget)); equal(#f.calls, 1)
end)

check("an unavailable native eye template has a static fallback without repeated allocation", function()
    local f = fixture(); local create = CreateFrame; local allocated = 0
    LFGEyeTemplateMixin = { OnUpdate = function() end }
    CreateFrame = function(kind, name, parent, template)
        if template == "LFGEyeTemplate" then allocated = allocated+1; return create(kind, name, parent) end
        return create(kind, name, parent, template)
    end
    local widget = f:add("group")
    for _ = 1, 5 do widget:Refresh(); assert(not widget.failed) end
    equal(allocated, 1); equal(widget.gameMenuTexture:IsShown(), true)
    equal(widget.gameMenuTexture:GetAtlas(), "groupfinder-eye-single")
    f.host:RemoveWidget(widget.id); equal(widget.gameMenuTexture:IsShown(), false)
end)

check("enabled independent icons retain native combat input without needing a prior hover", function()
    local f = fixture(); local widgets = {}
    for _, entry in ipairs(f.host:GetGameMenuActions()) do
        if entry.id ~= "game" then widgets[#widgets+1] = f:add(entry.id) end
    end
    local creations = f.proxyCreations
    f:enterCombat()
    for index, widget in ipairs(widgets) do
        local button = assert(widget.gameMenuCombatButton)
        assert(button:IsVisible()); equal(button:GetParent(), UIParent)
        equal(button:GetScript("OnClick"), f.nativeOnClick)
        equal(widget:GetGameMenuActionInfo().available, true)
        widget:Refresh(); equal(widget.gameMenuTexture:GetAlpha(), 1)
        f:hardwareClick(button)
        equal(#f.calls, index)
        equal(f.calls[index].target, _G[widget.gameMenuAction.button])
    end
    equal(f.proxyCreations, creations)
    f:leaveCombat()
    for _, widget in ipairs(widgets) do equal(widget.gameMenuCombatButton:IsVisible(), false) end
end)

check("locked Talents stays dim and quiet even if the native button is enabled", function()
    local f = fixture()
    f.level = 9
    C_ClassTalents.HasUnspentTalentPoints = function() return true end
    local widget = f:add("talents")
    assert(TalentMicroButton:IsEnabled())
    equal(widget.gameMenuTexture:GetAlpha(), .45)
    equal(widget.gameMenuMark:IsShown(), false)
    equal(widget:GetGameMenuActionInfo().reason, "Talents unlock at level 10.")
    f:hover(widget); equal(f.game.nativeLease, nil)
    local row, item = f:row("Talents")
    equal(row:IsEnabled(), false); equal(item:IsEnabled(), false)
    item.onEnter(row); equal(f.game.nativeLease, nil)
    f.level = 10; widget:Refresh()
    equal(widget.gameMenuTexture:GetAlpha(), 1)
    equal(widget.gameMenuMark:IsShown(), true)
    equal(item:IsEnabled(), true)
    local proxy = f:hover(widget)
    f.level = 9
    f:hardwareClick(proxy); equal(#f.calls, 0)
end)

check("Legacy unlock changes in combat use the same protected target and respect spent points", function()
    local f = fixture(); f.level = 6; f.unlockLevel = 7
    local widget = f:add("talents")
    equal(widget:GetGameMenuActionInfo().reason, "Talents unlock at level 7.")
    f:enterCombat()
    local button = widget.gameMenuCombatButton
    f:hardwareClick(button); equal(#f.calls, 0)
    f.unlockLevel = 6; widget:Refresh()
    assert(widget:GetGameMenuActionInfo().available)
    equal(widget.gameMenuMark:IsShown(), false)
    f:hardwareClick(button); equal(f.calls[1].target, TalentMicroButton)
    f.unlockLevel = 10; widget:Refresh()
    f:hardwareClick(button); equal(#f.calls, 1)
    f:leaveCombat(); assert(not button.inputCover:IsShown())
end)

check("earned point state takes priority over level, with fallback only for absent APIs", function()
    local f = fixture(); local widget = f:add("talents")
    local secret = {}
    issecretvalue = function(v) return v == secret end
    for _, read in ipairs({function() return false end, function() error("loading") end,
        function() return secret end, function() return 1 end}) do
        C_SpecializationInfo.HasPlayerEarnedATalentPoint = read
        equal(widget:GetGameMenuActionInfo().available, false)
    end
    C_SpecializationInfo = nil
    f.level = 8; f.unlockLevel = 8
    equal(widget:GetGameMenuActionInfo().available, true)
    TalentMicroButton.GetTalentUnlockLevel = nil
    equal(widget:GetGameMenuActionInfo().available, false)
    f.level = 10
    equal(widget:GetGameMenuActionInfo().available, true)
    TalentMicroButton.GetTalentUnlockLevel = function() return secret end
    equal(widget:GetGameMenuActionInfo().available, false)
end)

check("native disabled state blocks combat forwarding and recovers on the same fixed target", function()
    local f = fixture(); local widget = f:add("talents")
    f:enterCombat()
    local button = widget.gameMenuCombatButton
    TalentMicroButton:Disable(); widget:Refresh()
    equal(widget:GetGameMenuActionInfo().available, false)
    equal(widget.gameMenuTexture:GetAlpha(), .45)
    f:hardwareClick(button); equal(#f.calls, 0)
    TalentMicroButton:Enable(); widget:Refresh()
    equal(widget:GetGameMenuActionInfo().available, true)
    equal(widget.gameMenuTexture:GetAlpha(), 1)
    f:hardwareClick(button); equal(#f.calls, 1)
end)

check("combat modifiers and settings input never launch a native game window", function()
    local f = fixture(); local widget = f:add("character")
    local button = widget.gameMenuCombatButton
    f:enterCombat()
    local opened
    f.host.UI.OpenWidget = function(_, id) opened = id end
    f.host.UI.WidgetMenu = function(_, owner, instance) equal(owner, widget.frame); opened = instance.id end
    f:hardwareClick(button, "RightButton"); equal(opened, widget.id); equal(#f.calls, 0)
    opened = nil
    IsShiftKeyDown = function() return true end
    button:MouseDown("LeftButton"); f:hardwareClick(button)
    equal(opened, widget.id); equal(#f.calls, 0)
    IsShiftKeyDown = function() return false end
    IsControlKeyDown = function() return true end
    button:MouseDown("LeftButton")
    IsControlKeyDown = function() return false end
    f:hardwareClick(button); equal(#f.calls, 0) -- Ctrl released before the mouse.
    button:MouseDown("LeftButton"); f:hardwareClick(button); equal(#f.calls, 1)
end)

check("combat layout and rebuild changes wait until the fixed targets can be updated", function()
    local f = fixture(); local widget = f:add("character")
    local button = widget.gameMenuCombatButton
    local left, bottom = widget.frame:GetRect()
    local epoch = widget._menubarEpoch
    f:enterCombat()
    f.host:GetProfile().height = 36
    f.host:GetProfile().placement = "bottom"
    f.host:Rebuild(); f.host:Layout()
    assert(f.host.pendingRebuild)
    equal(widget._menubarEpoch, epoch)
    equal(widget.frame:GetRect(), left); equal(select(2, widget.frame:GetRect()), bottom)
    f:hardwareClick(button); equal(#f.calls, 1)
    f:leaveCombat()
    equal(f.host.pendingRebuild, nil)
    equal(widget.frame:GetParent(), f.host.bars.bottom)
    equal(widget.gameMenuCombatButton, button)
    equal(button:IsVisible(), false)
    equal(button:GetHeight(), 36)
    local bx, by, bw, bh = button:GetRect()
    local wx, wy, ww, wh = widget.frame:GetRect()
    equal(bx, wx); equal(by, wy); equal(bw, ww); equal(bh, wh)
end)

check("removed and overflowed widgets cannot reappear as invisible combat targets", function()
    local f = fixture(); local first = f:add("character"); local removed = first.gameMenuCombatButton
    f.host:RemoveWidget(first.id)
    f:enterCombat(); equal(removed:IsShown(), false); f:hardwareClick(removed); equal(#f.calls, 0)
    f:leaveCombat()
    local second = f:add("guild"); local button = second.gameMenuCombatButton
    f.host.bars.top:SetWidth(10); f.host:Layout()
    equal(second.frame:IsShown(), false)
    f:enterCombat(); equal(button:IsShown(), false)
    f:hardwareClick(button); equal(#f.calls, 0)
end)

check("queued combat removal keeps its visible snapshot until post-combat cleanup", function()
    local f = fixture(); local widget = f:add("character"); local button = widget.gameMenuCombatButton
    f:enterCombat()
    f.host:RemoveWidget(widget.id)
    assert(f.host.pendingRebuild); equal(widget.frame:IsVisible(), true)
    equal(button:IsVisible(), true)
    f:leaveCombat()
    equal(f.host.runtime[widget.id], nil); equal(button.bound, nil); equal(button:IsVisible(), false)
    f:enterCombat(); equal(button:IsVisible(), false)
end)

check("combat button preparation failures preserve ordinary widgets and retry the owned allocation", function()
    local f = fixture(); local create = CreateFrame
    local refused = true
    CreateFrame = function(kind, name, parent, template)
        if refused and type(template) == "string" and template:find("SecureHandlerMouseUpDownTemplate", 1, true) then
            error("temporary secure template failure")
        end
        return create(kind, name, parent, template)
    end
    local widget = f:add("character")
    assert(not widget.failed); equal(widget.gameMenuCombatButton, nil)
    f:enterCombat(); equal(widget:GetGameMenuActionInfo().available, false)
    f:leaveCombat(); refused = false; f.host:Layout()
    assert(widget.gameMenuCombatButton.ready)
    local button = widget.gameMenuCombatButton
    for _ = 1, 3 do f.host:Layout(); equal(widget.gameMenuCombatButton, button) end
    f:enterCombat(); f:hardwareClick(button); equal(#f.calls, 1)
end)

check("Game Menu and dynamically leased dropdown entries keep their combat restriction", function()
    local f = fixture(); local widget = f:add("game")
    equal(widget.gameMenuCombatButton, nil)
    f:enterCombat()
    widget:Refresh(); equal(widget.gameMenuTexture:GetAlpha(), .45)
    equal(widget:GetGameMenuActionInfo().available, false)
    local row, item = f:row("Character")
    equal(item:IsEnabled(), false); item.onEnter(row)
    equal(f.game.nativeLease, nil)
end)

check("fixed combat rectangles match both visible bars at different UI and widget scales", function()
    for _, scale in ipairs({ .75, 1.25 }) do
        local f = fixture()
        UIParent:SetScale(scale)
        f.host:GetProfile().placement = "both"; f.host:Rebuild()
        local top, bottom = f:add("character", "top"), f:add("quests", "bottom")
        top.frame:SetScale(1.2); f.host:Layout()
        f:enterCombat()
        for _, widget in ipairs({top, bottom}) do
            local button = widget.gameMenuCombatButton
            local x, y, w, h = widget.frame:GetRect()
            local ratio = widget.frame:GetEffectiveScale()/UIParent:GetEffectiveScale()
            local bx, by, bw, bh = button:GetRect()
            for i, expected in ipairs({x*ratio, y*ratio, w*ratio, h*ratio}) do
                assert(math.abs(({bx, by, bw, bh})[i]-expected) < .001)
            end
            f:hardwareClick(button)
        end
        equal(#f.calls, 2)
    end
end)

check("icons first added during combat prepare fixed input when lockdown ends", function()
    local f = fixture()
    f:enterCombat()
    local widget = f:add("character")
    equal(widget.gameMenuCombatButton, nil)
    equal(widget:GetGameMenuActionInfo().available, false)
    f:leaveCombat()
    assert(widget.gameMenuCombatButton.ready)
    f:enterCombat(); widget:Refresh()
    equal(widget:GetGameMenuActionInfo().available, true)
    f:hardwareClick(widget.gameMenuCombatButton); equal(#f.calls, 1)
end)

print(passed .. " Classic button tests passed")

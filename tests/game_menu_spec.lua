-- Native API contracts checked here were inspected in Forever's shipped UI.
-- These doubles verify ownership and call paths, not native rendering/taint.
local root = REPO_ROOT or "."
local passed = 0
local function equal(actual, expected)
    assert(actual == expected, "expected " .. tostring(expected) .. ", got " .. tostring(actual))
end
local function check(name, run)
    local ok, reason = pcall(run)
    if not ok then error(name .. ": " .. tostring(reason), 0) end
    passed = passed+1; print("PASS " .. name)
end
local fixture = dofile(root .. "/tests/game_menu_fixture.lua")

check("complete core menu retains Menubar configuration in its submenu", function()
    local f = fixture(); local menu = f:menu()
    equal(#menu.children, 13)
    for _, title in ipairs({ "Character", "Spellbook", "Professions", "Talents", "Legacy", "Quest Log",
        "Guild & Communities", "Group Finder", "Account Collections", "Shop", "Help", "Game Menu" }) do
        assert(f.Stub.MenuItem(menu, title):IsEnabled(), title)
    end
    local settings = f.Stub.MenuItem(menu, "Menubar")
    assert(f.Stub.MenuItem(settings, "Settings")); assert(f.Stub.MenuItem(settings, "Add widget"))
end)

check("every launcher forwards a hardware click to its corresponding original native button", function()
    local f = fixture()
    local expected = { { "Character", "CharacterMicroButton" }, { "Spellbook", "SpellbookMicroButton" },
        { "Talents", "TalentMicroButton" }, { "Professions", "ProfessionMicroButton" }, { "Legacy", "LegacyMicroButton" },
        { "Quest Log", "QuestLogMicroButton" }, { "Guild & Communities", "GuildMicroButton" },
        { "Group Finder", "LFDMicroButton" }, { "Account Collections", "CollectionsMicroButton" },
        { "Shop", "StoreMicroButton" }, { "Help", "HelpMicroButton" }, { "Game Menu", "MainMenuMicroButton" } }
    for index, pair in ipairs(expected) do
        local row, item = f:row(pair[1]); item.onEnter(row)
        f:hardwareClick(f.game.nativeProxy)
        equal(f.calls[index].target, _G[pair[2]])
        equal(Menu.GetManager():GetOpenMenu(), nil)
        item.callback(); equal(#f.calls, index)
    end
    equal(f.proxyCreations, 1)
end)

check("game responders and delayed painting reject released or rebuilt sessions", function()
    for _, kind in ipairs({ "close", "rebuild", "profile" }) do
        local f = fixture(); local row, item = f:row("Character")
        local ticker = f.Stub.tickers[#f.Stub.tickers]
        local alpha = row:GetAlpha()
        if kind == "close" then Menu.GetManager():CloseMenus()
        elseif kind == "rebuild" then f.host:Rebuild()
        else f.host.db.profiles.Other = MenubarModel.DeepCopy(f.host:GetProfile());
            MenubarModel.SetProfile(f.host.db, f.host.characterKey, "Other") end
        f.combat = true; ticker.callback(); item.callback()
        equal(#f.calls, 0); equal(row:GetAlpha(), alpha); equal(row:IsEnabled(), true)
    end
end)

check("actions recheck combat native availability and secure click support", function()
    for _, change in ipairs({ function(f) f.combat = true end,
        function() CharacterMicroButton:Disable() end, function() RegisterStateDriver = nil end,
        function() DISALLOW_FRAME_TOGGLING = true end,
        function() Enum.GameRule = { CharacterPanelDisabled = 42 }; C_GameRules = { IsGameRuleActive = function() return true end } end }) do
        local f = fixture(); local item = f.Stub.MenuItem(f:menu(), "Character")
        change(f); equal(item:IsEnabled(), false); item.callback(); equal(#f.calls, 0)
        assert(#f.Stub.messages > 0)
    end
end)

check("each family selects its own original artwork and Warcraft colour tint", function()
    local f = fixture(); local profile = f.host:GetProfile()
    for theme, row in pairs({ system7 = 0, macos8 = 1, macosx = 2, macos27 = 3,
        warcraftBrown = 4, warcraftBlack = 4, warcraftRed = 4 }) do
        MenubarModel.ApplyTheme(profile, theme)
        local texture = UIParent:CreateTexture()
        f.game:ApplyIcon(texture, "spellbook", profile)
        equal(texture.texCoords[3], row/8); equal(texture.texCoords[1], 1/16)
        if row <= 1 then equal(texture.vertexColor[1], 1)
        else equal(texture.vertexColor[1], profile.textColor[1]) end
        profile.gameMenuColourIcons = true; f.game:ApplyIcon(texture, "spellbook", profile)
        equal(texture.texCoords[3], (row == 4 and 5 or row)/8)
    end
end)

check("colour preference defaults off and is remembered separately per theme", function()
    local f = fixture(); local profile = f.host:GetProfile()
    equal(profile.gameMenuColourIcons, false); equal(profile.hideMicroMenu, false)
    profile.gameMenuColourIcons = true
    MenubarModel.ApplyTheme(profile, "warcraftRed"); equal(profile.gameMenuColourIcons, false)
    MenubarModel.ApplyTheme(profile, "macosx"); equal(profile.gameMenuColourIcons, false)
    MenubarModel.ApplyTheme(profile, "warcraftBrown"); equal(profile.gameMenuColourIcons, true)
    MenubarModel.NormalizeProfile(profile); equal(profile.gameMenuColourIcons, true)
end)

check("colour checkbox is disabled on Mac and cannot write through an old callback", function()
    local f = fixture(); local profile = f.host:GetProfile()
    local function control()
        f.host.UI:OpenSettings()
        for _, value in ipairs(f.host.UI.window.controls) do if value.caption == "Use colour icons" then return value end end
        error("missing colour control")
    end
    local checkbox = control(); assert(checkbox:IsEnabled())
    checkbox:Click(); equal(profile.gameMenuColourIcons, true)
    MenubarModel.ApplyTheme(profile, "macosx")
    local old = checkbox:GetScript("OnClick"); checkbox:SetChecked(true); old(checkbox)
    equal(profile.gameMenuColourIcons, false)
    checkbox = control(); equal(checkbox:IsEnabled(), false)
    MenubarModel.ApplyTheme(profile, "warcraftBrown"); checkbox = control()
    equal(checkbox:IsEnabled(), true); equal(checkbox:GetChecked(), true)
end)

check("hiding native micro menu preserves native visibility bags queue controls and restores live", function()
    local f = fixture(); local profile = f.host:GetProfile()
    local bags = CreateFrame("Button", nil, MicroMenuContainer)
    SpellbookMicroButton:EnableMouse(false)
    profile.hideMicroMenu = true; f.host:Rebuild()
    equal(MicroMenu:GetAlpha(), 0); equal(CharacterMicroButton:IsMouseEnabled(), false)
    equal(MicroMenu:IsShown(), true); equal(bags:IsMouseEnabled(), true)
    equal(QueueStatusButton:GetParent(), UIParent); equal(QueueStatusButton:GetPoint(), "CENTER")
    profile.hideMicroMenu = false; f.host:Rebuild()
    equal(MicroMenu:GetAlpha(), .75); equal(CharacterMicroButton:IsMouseEnabled(), true)
    equal(SpellbookMicroButton:IsMouseEnabled(), false); equal(next(f.game.masks), nil)
    for _ = 1, 10 do profile.hideMicroMenu = true; f.host:Rebuild(); profile.hideMicroMenu = false; f.host:Rebuild() end
    equal(MicroMenu:GetAlpha(), .75); equal(next(f.game.masks), nil)
end)

check("native visibility changes defer during combat and restore when the core bar disappears", function()
    local f = fixture(); local profile = f.host:GetProfile(); profile.hideMicroMenu = true
    f.combat = true; f.host:Rebuild(); equal(MicroMenu:GetAlpha(), .75)
    assert(f.game.status:find("combat"))
    f.combat = false; f.game.monitor:GetScript("OnEvent")(f.game.monitor, "PLAYER_REGEN_ENABLED")
    equal(MicroMenu:GetAlpha(), 0)
    f.host.bars.top:Hide(); f.game:UpdateNative(); equal(MicroMenu:GetAlpha(), .75)
    f.host.bars.top:Show(); f.game:UpdateNative(); equal(MicroMenu:GetAlpha(), 0)
    f.combat = true; profile.hideMicroMenu = false; f.game:UpdateNative(); equal(MicroMenu:GetAlpha(), 0)
    f.combat = false; f.game:UpdateNative(); equal(MicroMenu:GetAlpha(), .75)
end)

check("partial hide failure restores its acquired properties and preserves outside changes", function()
    local f = fixture(); local profile = f.host:GetProfile()
    local native = CharacterMicroButton.EnableMouse
    CharacterMicroButton.EnableMouse = function(_, enabled) if enabled == false then return false end end
    profile.hideMicroMenu = true; f.game:UpdateNative()
    equal(MicroMenu:GetAlpha(), .75); equal(next(f.game.masks), nil); assert(f.game.status)
    CharacterMicroButton.EnableMouse = native; f.game:UpdateNative(); equal(MicroMenu:GetAlpha(), 0)
    MicroMenu:SetAlpha(.4); profile.hideMicroMenu = false; f.game:UpdateNative()
    equal(MicroMenu:GetAlpha(), .4)
end)

check("native eye template restarts each lease follows queue state and never moves the queue button", function()
    local f = fixture(); f.static = false
    LFGEyeTemplateMixin = { OnUpdate = function() end }
    local allocated
    local function template(row, name)
        equal(name, "LFGEyeTemplate")
        allocated = allocated or CreateFrame("Frame", nil, row)
        allocated:SetParent(row)
        allocated.texture = allocated.texture or allocated:CreateTexture()
        function allocated:StopAnimating() self.animating = false; self.stops = (self.stops or 0)+1 end
        function allocated:SetStaticMode(value) self.static = value end
        function allocated:StartInitialAnimation() self.animating = "searching" end
        function allocated:StartFoundAnimationInit() self.animating = "found" end
        return allocated
    end
    local row = f:row("Group Finder", template)
    equal(allocated.animating, "searching"); equal(allocated:GetScript("OnUpdate"), LFGEyeTemplateMixin.OnUpdate)
    equal(allocated:GetScale(), 16/45); equal(allocated:IsMouseEnabled(), false)
    equal(QueueStatusButton:GetParent(), UIParent); equal(QueueStatusButton.Eye.currAnim, "SEARCHING_LOOP")
    local tick = f.Stub.tickers[#f.Stub.tickers]
    QueueStatusButton.Eye.currAnim = "FOUND_INIT"; tick.callback(); equal(allocated.animating, "found")
    f.static = true; tick.callback(); equal(allocated.static, true)
    Menu.GetManager():CloseMenus(); equal(allocated.animating, false); equal(allocated:IsShown(), false)
    f.static = false
    row = f:row("Group Finder", template); equal(allocated.animating, "found")
    equal(allocated.angerVal, 0); equal(allocated.hideTextureOnAnim, true)
end)

check("game row uses attached textures keybinding text and current native notification state", function()
    local f = fixture(); local row = f:row("Character")
    assert(row.menubarGameMenuPadding > 40)
    local tick = f.Stub.tickers[#f.Stub.tickers]
    local badge = f.Stub.textures[#f.Stub.textures]
    equal(badge:IsShown(), false); f.notices = true; tick.callback(); equal(badge:IsShown(), true)
    f.combat = true; tick.callback(); equal(row:IsEnabled(), false)
    f.combat = false; tick.callback(); equal(row:IsEnabled(), true)
end)

check("notifications remain visible on the closed core opener and clear without reallocating", function()
    local f = fixture(); local owner = f.host.bars.top.menu
    equal(owner.gameMenuBadge:IsShown(), false)
    local count = #f.Stub.textures
    f.notices = true; f.host.eventFrame:GetScript("OnUpdate")(f.host.eventFrame, .5)
    equal(owner.gameMenuBadge:IsShown(), true); equal(#f.Stub.textures, count)
    f.notices = false; f.game:Tick(.5); equal(owner.gameMenuBadge:IsShown(), false)
end)

check("Liquid Glass dropdown uses dark menu ink despite its white bar icons", function()
    local f = fixture(); MenubarModel.ApplyTheme(f.host:GetProfile(), "macos27")
    local row = f:row("Character")
    assert(row.menubarGameMenuIcon.vertexColor[1] < .1)
    equal(f.host:GetProfile().textColor[1], 1)
    equal(row.menubarGameMenuTint, true)
end)

check("permission rejection no-op setters and failed child discovery never leave an invisible input target", function()
    for _, change in ipairs({
        function() CharacterMicroButton.CanChangeProtectedState = function() return false end end,
        function() CharacterMicroButton.EnableMouse = function() end end,
        function() MicroMenu.GetChildren = function() error("temporarily unavailable") end end,
    }) do
        local f = fixture(); f.host:GetProfile().hideMicroMenu = true; change(); f.game:UpdateNative()
        equal(MicroMenu:GetAlpha(), .75); assert(f.game.status)
        equal(CharacterMicroButton:IsMouseEnabled(), true)
    end
end)

check("all popup skins preserve the icon gutter and monochrome hover contrast", function()
    for _, theme in ipairs({ "system7", "macos8", "macosx", "macos27", "warcraftBrown", "warcraftBlack", "warcraftRed" }) do
        local f = fixture(); MenubarModel.ApplyTheme(f.host:GetProfile(), theme)
        local native = MenuVariants.GetDefaultContextMenuMixin()
        native.Generate = function() end
        native.GetChildExtentPadding = function() return { width = 0, height = 0 } end
        local row, item = f:row("Character")
        equal(row.fontString.points[1][4], 30)
        local icon = row.menubarGameMenuIcon
        if theme == "macosx" or theme == "macos27" then
            assert(icon.vertexColor[1] < .15)
            row:OnEnter(item); assert(icon.vertexColor[1] > .9)
            row:OnLeave(item); assert(icon.vertexColor[1] < .15)
        elseif theme == "system7" or theme == "macos8" then
            row:OnEnter(item); equal(icon.vertexColor[1], 1)
        end
    end
end)

check("shortcut rectangles fit their text and retain a separate right column after native row widening", function()
    for _, theme in ipairs({ "system7", "macos8", "macosx", "macos27", "warcraftBrown", "warcraftBlack", "warcraftRed" }) do
        for _, fontSize in ipairs({ 8, 14, 24 }) do
            for _, key in ipairs({ "C", "Escape", "SHIFT-P", "CTRL-SHIFT-P", "CTRL-ALT-SHIFT-NUMPADPLUS" }) do
                local f = fixture(); local profile = f.host:GetProfile()
                MenubarModel.ApplyTheme(profile, theme); profile.popupText.fontSize = fontSize
                local native = MenuVariants.GetDefaultContextMenuMixin()
                native.Generate = function() end
                native.GetChildExtentPadding = function() return { width = 0, height = 0 } end
                GetBindingKey = function() return key end
                UIParent:SetScale(fontSize == 8 and .75 or 1.25)
                local row = f:row("Account Collections")
                local label, binding = row.fontString, row.menubarGameMenuBinding
                equal(binding:GetWidth(), math.ceil(binding:GetUnboundedStringWidth()))
                equal(binding:IsTruncated(), false)
                assert(binding:GetHeight() >= binding:GetStringHeight())
                equal(binding.justifyH, "RIGHT"); equal(binding.justifyV, "MIDDLE")
                for _, extraWidth in ipairs({ 0, 60 }) do
                    row:SetWidth(row:GetWidth()+extraWidth)
                    local textRight = label:GetLeft()+label:GetStringWidth()
                    assert(binding:GetLeft()-textRight >= 12, theme .. " " .. key .. " overlaps its label")
                    equal(binding:GetRight(), row:GetRight()-8)
                end
            end
        end
    end
end)

check("unbound shortcuts do not leave a visible compositor text rectangle", function()
    local f = fixture(); GetBindingKey = function() return nil end
    local row = f:row("Account Collections")
    equal(row.menubarGameMenuBinding:IsShown(), false)
    equal(row.menubarGameMenuPadding, 40)
end)

check("Character receives hardware clicks through the native template without an addon window call", function()
    local f = fixture()
    ToggleCharacter = function() error("addon must never enter the native Character show path") end
    local row, item = f:row("Character")
    item.onEnter(row)
    local proxy = assert(f.game.nativeProxy)
    equal(proxy:GetScript("OnClick"), f.nativeOnClick)
    equal(proxy:GetParent(), UIParent); equal(proxy:GetPoint(), "BOTTOMLEFT")
    equal(select(2, proxy:GetPoint()), UIParent)
    equal(proxy:GetAttribute("*clickbutton1"), CharacterMicroButton)
    equal(proxy:GetAttribute("useOnKeyDown"), false)
    assert(proxy:HandlesGlobalMouseEvent("LeftButton", "GLOBAL_MOUSE_DOWN"))
    equal(proxy:HandlesGlobalMouseEvent("RightButton", "GLOBAL_MOUSE_DOWN"), false)
    f:hardwareClick(proxy)
    equal(#f.calls, 1); equal(f.calls[1].name, "native-character-click")
    assert(f.calls[1].menu ~= nil); equal(Menu.GetManager():GetOpenMenu(), nil)
    equal(proxy:IsShown(), false); equal(proxy:GetAttribute("*type1"), nil)
    for _ = 1, 5 do row, item = f:row("Character"); item.onEnter(row); f:hardwareClick(proxy) end
    equal(f.proxyCreations, 1)
end)

check("Character's ordinary responder never substitutes a tainted call for a hardware click", function()
    local f = fixture(); ToggleCharacter = function() error("forbidden direct invocation") end
    f:invoke("Character"); equal(#f.calls, 0)
    assert(f.Stub.messages[#f.Stub.messages]:find("mouse click"))
    RegisterStateDriver = nil
    local item = f.Stub.MenuItem(f:menu(), "Character")
    equal(item:IsEnabled(), false); item.callback(); equal(#f.calls, 0)
end)

check("Character click ownership ends on dismissal and stale releases cannot clear its next lease", function()
    local f = fixture(); local row, item = f:row("Character")
    local old = f.Stub.menus[#f.Stub.menus]
    item.onEnter(row); local proxy = f.game.nativeProxy
    Menu.GetManager():CloseMenus(); equal(proxy:IsShown(), false)
    row, item = f:row("Character"); item.onEnter(row)
    for _, release in ipairs(old.released) do release(old.menuFrame) end
    equal(proxy:IsShown(), true); equal(proxy:GetAttribute("*type1"), "click")
    f.host:Rebuild(); equal(proxy:IsShown(), false); equal(f.game.nativeLease, nil)
end)

check("combat driver cancels Character clicks without protected menu parenting or automatic reappearance", function()
    local f = fixture(); local row, item = f:row("Character")
    item.onEnter(row); local proxy = f.game.nativeProxy
    f:enterCombat()
    equal(proxy:GetAttribute("*type1"), nil); equal(proxy:IsShown(), false)
    f.host:Rebuild(); f:hardwareClick(proxy); equal(#f.calls, 0)
    f.combat = false; proxy:GetScript("OnEvent")(proxy, "PLAYER_REGEN_ENABLED")
    equal(proxy:IsShown(), false); equal(proxy:GetAttribute("*clickbutton1"), nil)
    row, item = f:row("Character"); item.onEnter(row); f:hardwareClick(proxy)
    equal(#f.calls, 1); equal(f.proxyCreations, 1)
end)

check("Character rejects a moved hidden disabled or obsolete menu row at the actual click", function()
    for _, invalidate in ipairs({
        function(f, row) row:SetWidth(row:GetWidth()+20) end,
        function(f, row) row:Hide() end,
        function() CharacterMicroButton:Disable() end,
        function(f) f.host.db.profiles.Other = MenubarModel.DeepCopy(f.host:GetProfile());
            MenubarModel.SetProfile(f.host.db, f.host.characterKey, "Other") end,
    }) do
        local f = fixture(); local row, item = f:row("Character")
        item.onEnter(row); local proxy = f.game.nativeProxy
        invalidate(f, row); f:hardwareClick(proxy); equal(#f.calls, 0)
        equal(proxy:GetAttribute("*type1"), nil)
    end
end)

check("Character secure forwarding remains available when the original strip has no mouse input", function()
    local f = fixture(); f.host:GetProfile().hideMicroMenu = true; f.host:Rebuild()
    equal(CharacterMicroButton:IsMouseEnabled(), false)
    local row, item = f:row("Character"); item.onEnter(row)
    f:hardwareClick(f.game.nativeProxy)
    equal(#f.calls, 1); equal(MicroMenu:GetAlpha(), 0)
end)

check("Shop and Game Menu never invoke protected toggles from ordinary menu responses", function()
    local f = fixture()
    ToggleStoreUI = function() error("protected Shop toggle entered from addon Lua") end
    ToggleGameMenu = function() error("protected Escape handler entered from addon Lua") end
    SpellStopCasting = function() error("addon must not invoke SpellStopCasting") end
    for _, title in ipairs({ "Shop", "Game Menu" }) do
        local before = #f.calls
        f:invoke(title); equal(#f.calls, before)
        local row, item = f:row(title); item.onEnter(row)
        f:hardwareClick(f.game.nativeProxy)
    end
    equal(#f.calls, 2)
    equal(f.calls[1].target, StoreMicroButton); equal(f.calls[2].target, MainMenuMicroButton)
end)

check("Game Menu borrows only click-time geometry and restores across UI and native button scales", function()
    for _, scale in ipairs({ .6, 1, 1.4 }) do
        local f = fixture(); UIParent:SetScale(.8); MainMenuMicroButton:SetScale(scale)
        local point = { MainMenuMicroButton:GetPoint() }
        local row, item = f:row("Game Menu"); row:SetScale(1.2); item.onEnter(row)
        equal(MainMenuMicroButton:GetWidth(), 32); equal(MainMenuMicroButton:GetHeight(), 40)
        equal(select(2, MainMenuMicroButton:GetPoint()), MicroMenu)
        f.onNativeClick = function(target)
            equal(target:GetParent(), MicroMenu); equal(target:GetScale(), scale)
            equal(target:GetAlpha(), 1); equal(target:IsMouseEnabled(), true)
            -- Native CloseMenus may release the row before PostClick runs.
            Menu.GetManager():CloseMenus()
        end
        f:hardwareClick(f.game.nativeProxy)
        equal(#f.calls, 1); equal(MainMenuMicroButton:GetWidth(), 32); equal(MainMenuMicroButton:GetHeight(), 40)
        for i, value in ipairs(point) do equal(({ MainMenuMicroButton:GetPoint() })[i], value) end
        equal(f.game.gameButtonRestore, nil)
    end
end)

check("Game Menu refuses rejected native placement and preserves later native layout changes", function()
    for _, reject in ipairs({
        function() MainMenuMicroButton.CanChangeProtectedState = function() return false end end,
        function() MainMenuMicroButton.SetSize = function() end end,
        function() MainMenuMicroButton.SetPoint = function() end end,
    }) do
        local f = fixture(); local row, item = f:row("Game Menu")
        row:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 100, -100); item.onEnter(row)
        reject(); f:hardwareClick(f.game.nativeProxy); equal(#f.calls, 0)
        equal(MainMenuMicroButton:GetWidth(), 32); equal(MainMenuMicroButton:GetHeight(), 40)
    end
    local f = fixture(); local row, item = f:row("Game Menu"); item.onEnter(row)
    f.onNativeClick = function(target)
        target:SetSize(42, 48); target:ClearAllPoints(); target:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 7, -9)
    end
    f:hardwareClick(f.game.nativeProxy)
    equal(MainMenuMicroButton:GetWidth(), 42); equal(MainMenuMicroButton:GetHeight(), 48)
    equal(MainMenuMicroButton:GetPoint(), "TOPLEFT"); equal(f.game.gameButtonRestore, nil)
end)

check("Game Menu retains a failed restoration and retries it without allowing a second borrow", function()
    local f = fixture(); local row, item = f:row("Game Menu"); item.onEnter(row)
    local nativeWidth = MainMenuMicroButton.SetWidth
    f.onNativeClick = function(target) target.SetWidth = function() end end
    f:hardwareClick(f.game.nativeProxy)
    assert(f.game.gameButtonRestore)
    row, item = f:row("Game Menu"); item.onEnter(row)
    f:hardwareClick(f.game.nativeProxy); equal(#f.calls, 1)
    MainMenuMicroButton.SetWidth = nativeWidth
    f.game:Tick(.1)
    equal(MainMenuMicroButton:GetWidth(), 32); equal(MainMenuMicroButton:GetHeight(), 40)
    equal(select(2, MainMenuMicroButton:GetPoint()), MicroMenu); equal(f.game.gameButtonRestore, nil)
end)

check("Shop and Game Menu inherit combat cancellation and work with the masked native strip", function()
    for _, title in ipairs({ "Shop", "Game Menu" }) do
        local f = fixture(); f.host:GetProfile().hideMicroMenu = true; f.host:Rebuild()
        local row, item = f:row(title); item.onEnter(row); f:enterCombat()
        f:hardwareClick(f.game.nativeProxy); equal(#f.calls, 0)
        f.combat = false; f.game.nativeProxy:GetScript("OnEvent")()
        Menu.GetManager():CloseMenus()
        row, item = f:row(title); item.onEnter(row)
        assert(f.game.nativeLease, title .. " did not arm after combat")
        f:hardwareClick(f.game.nativeProxy)
        assert(#f.calls == 1, title .. " did not forward after combat")
        equal(MicroMenu:GetAlpha(), 0); equal(MainMenuMicroButton:IsMouseEnabled(), false)
    end
end)

check("shortcut typography and selected or disabled ink follow every popup theme", function()
    for _, theme in ipairs({ "system7", "macos8", "macosx", "macos27", "warcraftBrown", "warcraftBlack", "warcraftRed" }) do
        local f = fixture(); local profile = f.host:GetProfile()
        MenubarModel.ApplyTheme(profile, theme); profile.popupText.fontSize = 20
        local native = MenuVariants.GetDefaultContextMenuMixin()
        native.Generate = function() end
        native.GetChildExtentPadding = function() return { width = 0, height = 0 } end
        local row, item = f:row("Character")
        local hint = row.menubarGameMenuBinding
        equal(select(2, hint:GetFont()), 18)
        equal(hint:GetWidth(), math.ceil(hint:GetStringWidth()))
        local light = theme == "system7" or theme == "macos8" or theme == "macosx" or theme == "macos27"
        assert(light and hint:GetTextColor() < .5 or not light and hint:GetTextColor() > .5)
        row:OnEnter(item)
        for i, colour in ipairs({ row.fontString:GetTextColor() }) do equal(({hint:GetTextColor()})[i], colour) end
        f.combat = true; f.Stub.tickers[#f.Stub.tickers].callback()
        for i, colour in ipairs({ row.fontString:GetTextColor() }) do equal(({hint:GetTextColor()})[i], colour) end
        equal(row:IsEnabled(), false)
        f.combat = false; f.Stub.tickers[#f.Stub.tickers].callback(); row:OnLeave(item)
        equal(row:IsEnabled(), true)
        assert(light and hint:GetTextColor() < .5 or not light and hint:GetTextColor() > .5)
    end
end)

check("pooled game rows release presentation and cannot alter later ordinary menu rows", function()
    local f = fixture(); MenubarModel.ApplyTheme(f.host:GetProfile(), "system7")
    local native = MenuVariants.GetDefaultContextMenuMixin()
    native.Generate = function() end
    native.GetChildExtentPadding = function() return { width = 0, height = 0 } end
    local row, item = f:row("Character"); item.onEnter(row)
    local previous = f.Stub.tickers[#f.Stub.tickers]
    for _, resetter in ipairs(item.resetters) do resetter(row) end
    equal(f.game.nativeLease, nil)
    equal(row.menubarGameMenuIcon, nil); equal(row.menubarGameMenuBinding, nil)
    equal(row.menubarGameMenuPadding, nil); equal(row.menubarGameMenuTint, nil)
    local _, style = MenubarSkins.Popup.Menu(native)
    row.fontString:SetText("Settings")
    style(row, { IsEnabled = function() return true end })
    equal(row.fontString.points[1][4], 8)
    f.combat = true; previous.callback(); equal(row:IsEnabled(), true)
end)

check("reinitializing a game row for the native eye clears its old icon and ignores stale resetters", function()
    local f = fixture(); local row, character = f:row("Character")
    local menu = f.Stub.menus[#f.Stub.menus]
    local eye = f.Stub.MenuItem(menu, "Group Finder")
    for _, initializer in ipairs(eye.initializers) do initializer(row, eye) end
    equal(row.menubarGameMenuEntry, eye); equal(row.menubarGameMenuIcon, nil)
    equal(row.menubarGameMenuTint, nil)
    local binding = row.menubarGameMenuBinding
    for _, resetter in ipairs(character.resetters) do resetter(row) end
    equal(row.menubarGameMenuEntry, eye); equal(row.menubarGameMenuBinding, binding)
    for _, resetter in ipairs(eye.resetters) do resetter(row) end
    equal(row.menubarGameMenuEntry, nil)
end)

local function nativeAlerts()
    local active, alerts = {}, { switches = 0, hooks = 0, closes = 0 }
    MainMenuMicroButton_SetAlertsEnabled = function() alerts.switches = alerts.switches+1 end
    HelpTip = { framePool = { EnumerateActive = function() return pairs(active) end } }
    function HelpTip:Show(parent, info, frame)
        frame.info = info
        active[frame] = true
        frame:Show()
        return true
    end
    hooksecurefunc = function(owner, key, after)
        equal(owner, HelpTip); equal(key, "Show")
        alerts.hooks = alerts.hooks+1
        local original = owner[key]
        owner[key] = function(...)
            local result = original(...)
            after(...)
            return result
        end
    end
    function alerts:newTip(system)
        local frame = CreateFrame("Frame", nil, UIParent)
        frame.CloseButton = CreateFrame("Button", nil, frame)
        frame:SetAlpha(.8)
        frame:SetScript("OnHide", function()
            active[frame], frame.info = nil, nil
            self.closes = self.closes+1
        end)
        HelpTip:Show(UIParent, { system = system }, frame)
        return frame
    end
    alerts.talent = alerts:newTip("MicroButtons")
    alerts.other = alerts:newTip("Other")
    return alerts
end

local function checkTip(frame, masked)
    equal(frame:IsShown(), true)
    equal(frame:GetAlpha(), masked and 0 or .8)
    equal(frame:IsMouseEnabled(), not masked)
    equal(frame.CloseButton:IsMouseEnabled(), not masked)
end

check("masking level-up tips never changes shared alert state or closes native tips", function()
    local f = fixture(); local alerts = nativeAlerts()
    f.host:GetProfile().hideMicroMenu = true; f.host:Rebuild()
    equal(alerts.switches, 0); checkTip(alerts.talent, true); checkTip(alerts.other, false)
    f.notices = true; f.game:Tick(.5)
    equal(f.host.bars.top.menu.gameMenuBadge:IsShown(), true)
    for _ = 1, 4 do f.game:Tick(.5); f.host:Rebuild() end
    equal(alerts.hooks, 1); equal(alerts.closes, 0)
    for _, name in ipairs({"Talents", "Spellbook"}) do
        local row, item = f:row(name); item.onEnter(row)
        f:hardwareClick(f.game.nativeProxy)
    end
    equal(f.calls[1].target, TalentMicroButton); equal(f.calls[2].target, SpellbookMicroButton)
    f.host:GetProfile().hideMicroMenu = false; f.host:Rebuild()
    checkTip(alerts.talent, false); equal(alerts.switches, 0)
end)

check("a pooled tip restores immediately and can be reused before the next pulse", function()
    local f = fixture(); local alerts = nativeAlerts()
    f.host:GetProfile().hideMicroMenu = true; f.host:Rebuild()
    local frame = alerts.talent
    local handler = frame:GetScript("OnHide")
    for _ = 1, 3 do
        frame:Hide(); equal(frame:GetAlpha(), .8); equal(frame.CloseButton:IsMouseEnabled(), true)
        equal(HelpTip:Show(UIParent, { system = "EditMode" }, frame), true)
        checkTip(frame, false)
        frame:Hide(); HelpTip:Show(UIParent, { system = "MicroButtons" }, frame)
        checkTip(frame, true); equal(frame:GetScript("OnHide"), handler)
    end
    equal(alerts.closes, 6); equal(alerts.switches, 0)
end)

check("visible Talents widgets share suppression and retain their own notification marks", function()
    local f = fixture(); local alerts = nativeAlerts()
    dofile(root .. "/src/menubar-classic/Classic.lua")
    local first = f.host:AddWidget("classic_talents")
    local second = f.host:AddWidget("classic_talents")
    checkTip(alerts.talent, true)
    f.notices = true; f.host:RefreshWidget(first.id)
    equal(f.host.runtime[first.id].gameMenuMark:IsShown(), true)
    f.host:RemoveWidget(first.id); checkTip(alerts.talent, true)
    f.host:RemoveWidget(second.id); checkTip(alerts.talent, false)
    equal(alerts.switches, 0)
end)

check("callouts follow bar visibility and preserve outside alpha and disabled input", function()
    local f = fixture(); local alerts = nativeAlerts()
    alerts.talent.CloseButton:EnableMouse(false)
    f.host:GetProfile().hideMicroMenu = true; f.host:Rebuild()
    checkTip(alerts.talent, true)
    alerts.talent:SetAlpha(.3)
    f.host.bars.top:Hide(); f.game:UpdateNative(); f.game:Tick(.5)
    equal(alerts.talent:GetAlpha(), .3); equal(alerts.talent.CloseButton:IsMouseEnabled(), false)
    f.host.bars.top:Show(); f.game:UpdateNative(); f.game:Tick(.5)
    checkTip(alerts.talent, true)
    f.host:GetProfile().hideMicroMenu = false; f.host:Rebuild()
    equal(alerts.talent:GetAlpha(), .3); equal(alerts.switches, 0)
end)

check("late callouts require a dismissal observer and safe input before suppression", function()
    local f = fixture()
    f.host:GetProfile().hideMicroMenu = true; f.host:Rebuild()
    local alerts = nativeAlerts()
    local attempts = 0
    alerts.talent.HookScript = function() attempts = attempts+1; return false end
    hooksecurefunc = nil
    f.game:Tick(.5); f.game:Tick(.5)
    checkTip(alerts.talent, false); equal(attempts, 1)
    local frame = alerts:newTip("MicroButtons")
    frame.CloseButton.CanChangeProtectedState = function() return false end
    f.game:Tick(.5); checkTip(frame, false)
    frame.CloseButton.CanChangeProtectedState = function() return true end
    f.game:Tick(.5); checkTip(frame, true)
    frame.CloseButton.CanChangeProtectedState = function() return false end
    f.host:GetProfile().hideMicroMenu = false; f.host:Rebuild()
    equal(frame.CloseButton:IsMouseEnabled(), false)
    frame.CloseButton.CanChangeProtectedState = function() return true end
    f.game:Tick(.5); checkTip(frame, false)
    equal(alerts.switches, 0)
end)

check("new combat tips need readable ownership and permission to change input", function()
    local f = fixture(); local alerts = nativeAlerts()
    f.host:GetProfile().hideMicroMenu = true; f.host:Rebuild()
    f:enterCombat()
    local frame = alerts:newTip("MicroButtons")
    checkTip(frame, false)
    frame.CanChangeProtectedState = function() return false end
    f.game:Tick(.5); checkTip(frame, false)
    frame.CanChangeProtectedState = function() return true end
    frame.CloseButton.CanChangeProtectedState = function() return false end
    f.game:Tick(.5); checkTip(frame, false)
    frame.CloseButton.CanChangeProtectedState = function() return true end
    local secret = {}
    issecretvalue = function(value) return value == secret end
    frame.info.system = secret
    f.game:Tick(.5); checkTip(frame, false)
    frame.info.system = "MicroButtons"
    f.game:Tick(.5); checkTip(frame, true)
    f:leaveCombat()
end)

check("combat deferral keeps callouts masked until the native strip is actually restored", function()
    local f = fixture(); local alerts = nativeAlerts()
    f.host:GetProfile().hideMicroMenu = true; f.host:Rebuild()
    f:enterCombat(); f.host:GetProfile().hideMicroMenu = false; f.host:Rebuild(); f.game:Tick(.5)
    checkTip(alerts.talent, true)
    f:leaveCombat(); f.game:UpdateNative(); f.game:Tick(.5)
    checkTip(alerts.talent, false); equal(alerts.switches, 0)
end)

check("Shop automatic symbols use the OS region before game language", function()
    local f = fixture(); local profile = f.host:GetProfile()
    equal(profile.shopSymbol, "auto")
    GetLocale = function() return "deDE" end
    GetCurrentRegion = function() error("server region is not the player's locale") end
    for locale, expected in pairs({ enGB="pound", enUS="dollar", enAU="dollar", frCA="dollar",
        frFR="euro", deDE="euro", ptPT="euro", bgBG="euro", fiFI="euro", jaJP="yen",
        zhCN="yen", zhTW="dollar", enCH="dollar", ["en-IE"]="euro", ["zh_Hans_CN"]="yen" }) do
        GetOSLocale = function() return locale end
        equal(f.game:ShopSymbol(profile), expected)
    end
end)

check("Shop fallback distinguishes absent malformed failed and restricted OS locale reads", function()
    local f = fixture(); local profile = f.host:GetProfile()
    GetLocale = function() return "frFR" end
    for _, getter in ipairs({ function() end, function() return "bad" end,
        function() error("transient OS lookup failure") end }) do
        GetOSLocale = getter; equal(f.game:ShopSymbol(profile), "euro")
    end
    GetOSLocale = nil; equal(f.game:ShopSymbol(profile), "euro")
    GetLocale = function() return "?" end; equal(f.game:ShopSymbol(profile), "dollar")
    local secret = {}; issecretvalue = function(value) return rawequal(value, secret) end
    GetOSLocale = function() return secret end
    GetLocale = function() error("a restricted OS locale must not trigger a fallback read") end
    equal(f.game:ShopSymbol(profile), "dollar")
end)

check("Shop overrides persist through normalization profiles and all seven themes", function()
    local f = fixture(); local profile = f.host:GetProfile()
    GetOSLocale = function() error("manual override must not inspect locale") end
    GetLocale = GetOSLocale
    for _, choice in ipairs({ "dollar", "pound", "euro", "yen" }) do
        profile.shopSymbol = choice
        MenubarModel.NormalizeProfile(profile)
        for _, theme in ipairs({ "system7", "macos8", "macosx", "macos27", "warcraftBrown", "warcraftBlack", "warcraftRed" }) do
            MenubarModel.ApplyTheme(profile, theme)
            equal(profile.shopSymbol, choice); equal(f.game:ShopSymbol(profile), choice)
        end
        local copy = MenubarModel.CreateProfile(f.host.db, "Copy " .. choice, "Default")
        equal(copy.shopSymbol, choice)
    end
    profile.shopSymbol = "invalid"; MenubarModel.NormalizeProfile(profile); equal(profile.shopSymbol, "auto")
end)

check("Shop variants share font-independent artwork in the menu and independent button", function()
    local f = fixture(); local profile = f.host:GetProfile()
    dofile(root .. "/src/menubar-classic/Classic.lua")
    local instance = f.host:AddWidget("classic_shop")
    local widget = f.host.runtime[instance.id]
    for choice, column in pairs({ dollar=8, pound=12, euro=13, yen=14 }) do
        profile.shopSymbol = choice; widget:Refresh()
        equal(widget.gameMenuTexture.texCoords[1], column/16)
        local row = f:row("Shop")
        equal(row.menubarGameMenuIcon.texCoords[1], column/16)
        equal(row.menubarGameMenuTint, true)
    end
end)

check("Shop monochrome marks follow popup ink and selection in every theme", function()
    for _, theme in ipairs({ "system7", "macos8", "macosx", "macos27", "warcraftBrown", "warcraftBlack", "warcraftRed" }) do
        local f = fixture(); local profile = f.host:GetProfile(); MenubarModel.ApplyTheme(profile, theme)
        profile.gameMenuColourIcons = true; profile.shopSymbol = "pound"
        local texture = UIParent:CreateTexture()
        f.game:ApplyIcon(texture, "shop", profile, { .2, .3, .4, 1 })
        equal(texture.vertexColor[1], .2); equal(texture.vertexColor[2], .3)
        local native = MenuVariants.GetDefaultContextMenuMixin()
        native.Generate = function() end; native.GetChildExtentPadding = function() return { width=0, height=0 } end
        local row, item = f:row("Shop"); local icon = row.menubarGameMenuIcon
        row:OnEnter(item)
        local red, green, blue = row.fontString:GetTextColor()
        equal(icon.vertexColor[1], red); equal(icon.vertexColor[2], green); equal(icon.vertexColor[3], blue)
    end
end)

check("Shop symbol settings offer automatic and manual choices on Mac and Warcraft profiles", function()
    local f = fixture(); local profile = f.host:GetProfile()
    local function control()
        f.host.UI:OpenSettings()
        for _, item in ipairs(f.host.UI.window.controls) do if item.caption == "Shop symbol" then return item end end
        error("missing Shop symbol control")
    end
    for _, theme in ipairs({ "system7", "macos8", "warcraftBrown" }) do
        MenubarModel.ApplyTheme(profile, theme)
        local dropdown = control(); assert(dropdown:IsEnabled())
        dropdown:CloseMenu(); dropdown:OpenMenu()
        local item = f.Stub.MenuItem(f.Stub.menus[#f.Stub.menus], "£ (Pound)")
        assert(item); item.callback(); equal(profile.shopSymbol, "pound")
        dropdown = control(); dropdown:CloseMenu(); dropdown:OpenMenu()
        item = f.Stub.MenuItem(f.Stub.menus[#f.Stub.menus], "Automatic (OS locale)")
        assert(item); item.callback(); equal(profile.shopSymbol, "auto")
    end
end)

print(passed .. " game-menu tests passed")

local root = REPO_ROOT or "."
local passed = 0
local function check(name, callback)
    local ok, message = pcall(callback); assert(ok, name .. ": " .. tostring(message))
    passed = passed+1; print("PASS " .. name)
end
local function fixture()
    SettingsPanel, GameMenuFrame = nil, nil
    local f = dofile(root .. "/tests/game_menu_fixture.lua")()
    ContainerFrame_AllowedToOpenBags = function() return f.bagsAllowed ~= false end
    GetCursorInfo = function() if f.cursorType then return "item" end end
    f.combined = true
    ContainerFrameSettingsManager = { IsUsingCombinedBags = function(_, id)
        return f.combined and (id ~= 5 or f.gamepad == true)
    end }
    ContainerFrameCombinedBags = CreateFrame("Frame", "ContainerFrameCombinedBags", UIParent)
    ContainerFrameCombinedBags:Hide()
    for i = 1, 7 do _G["ContainerFrame" .. i] = nil end
    f.bagTargets = { MainMenuBarBackpackButton=true, KeyRingButton=true, CharacterReagentBag0Slot=true,
        CharacterBag0Slot=true, CharacterBag1Slot=true, CharacterBag2Slot=true, CharacterBag3Slot=true }
    MainMenuBarBackpackButton = CreateFrame("Button", "MainMenuBarBackpackButton", UIParent)
    BagsBar = CreateFrame("Frame", "BagsBar", UIParent); BagsBar:SetAlpha(.7)
    MainMenuBarBackpackButton:SetParent(BagsBar)
    local cluster = CreateFrame("Frame", nil, BagsBar)
    f.slot = CreateFrame("Button", nil, cluster)
    f.slot:EnableMouse(true)
    f.edit, EditModeManagerFrame = false, { IsEditModeActive = function() return f.edit end }
    NUM_TOTAL_EQUIPPED_BAG_SLOTS = 5
    Enum.InventoryType = { IndexBagType = 18, IndexQuiverType = 27 }
    local location = {}
    C_Cursor = { GetCursorItem = function() return f.cursorType and location end }
    C_Item = { GetItemInventoryType = function(item) assert(item == location); return f.cursorType end }
    f.bags = { [0] = {16, 4, 0}, {12, 2, 0}, {10, 3, 0}, {0, 0, 0}, {20, 11, 32}, {20, 5, 2048} }
    C_Container = {
        GetContainerNumSlots = function(id) return f.bags[id][1] end,
        GetContainerNumFreeSlots = function(id) return f.bags[id][2], f.bags[id][3] end,
        GetBagName = function(id) return id == 0 and "Backpack" or "Bag " .. id end,
    }
    ToggleAllBags = function() error("Addon Lua must never open bags") end
    ToggleBag = ToggleAllBags
    f.saved, f.writes, f.clears = "TOGGLEBACKPACK", 0, 0
    GetBindingAction = function(key, live)
        assert(key == "B")
        return live and (f.foreign or f.override) or f.saved
    end
    SetBinding = function() f.edited = true end
    SaveBindings = SetBinding
    SetOverrideBinding = function(owner, priority, key, action)
        f.writes = f.writes + 1
        assert(not f.combat and priority == false and key == "B" and action == "OPENALLBAGS")
        f.owner, f.override = owner, action
        owner:GetScript("OnEvent")(owner, "UPDATE_BINDINGS")
    end
    ClearOverrideBindings = function(owner)
        f.clears = f.clears + 1
        assert(not f.combat and owner == f.owner)
        f.override = nil
        owner:GetScript("OnEvent")(owner, "UPDATE_BINDINGS")
    end
    dofile(root .. "/src/menubar-bags/Bags.lua")
    local definition = f.host.types.bags
    for _, instance in ipairs(MenubarModel.GetCharacter(f.host.db, f.host.characterKey).widgets) do
        if instance.type == "bags" then f.instance = instance end
    end
    f.instance = f.instance or assert(f.host:AddWidget("bags"))
    f.widget = f.host.runtime[f.instance.id]
    assert(f.widget and not f.widget.failed)
    function f:refresh() self.widget:Refresh(); self.host:Layout() end
    function f:monitor()
        for _, frame in ipairs(self.Stub.frames) do
            if frame ~= self.host.eventFrame and frame ~= self.host.GameWindows.monitor and frame.events
                and frame.events.PLAYER_REGEN_ENABLED and frame:GetScript("OnUpdate") and frame:IsShown() then return frame end
        end
    end
    function f:cursor(kind)
        self.cursorType = kind
        local monitor = assert(self:monitor())
        monitor:GetScript("OnEvent")(monitor, "CURSOR_CHANGED")
    end
    return f
end
check("Bags is one themed icon with optional general free slots and specialty capacity kept separate", function()
    local f = fixture(); assert(f.widget.label:GetText() == "9")
    assert(f.widget.bagsState.total == 38 and f.widget.bagsState.specialFree == 16)
    assert(f.widget.gameMenuTexture:IsShown())
    assert(f.widget.gameMenuTexture:GetTexture() == "Interface\\AddOns\\Menubar\\Media\\GameMenu\\icons.tga")
    local width = f.widget.width
    f.bags[0][2] = 0; f:refresh(); assert(f.widget.width == width)
    f.widget.settings.showFreeSlots = false; f:refresh()
    assert(f.widget.label:GetText() == "" and f.widget.width < width)
    assert(#f.host:GetGameMenuActions() == 12)
end)
check("native bag-bar masking preserves native visibility geometry and child input restores on opt-out", function()
    local f = fixture()
    assert(BagsBar:GetAlpha() == 0 and BagsBar:IsShown())
    assert(not f.slot:IsMouseEnabled() and not MainMenuBarBackpackButton:IsMouseEnabled())
    f.widget.settings.hideBagBar = false; f:refresh()
    assert(BagsBar:GetAlpha() == .7 and f.slot:IsMouseEnabled())
end)
check("duplicates combine native hiding and removal of the last widget restores it", function()
    local f = fixture(); local second = f.host:AddWidget("bags")
    f.widget.settings.hideBagBar = false; f:refresh(); assert(BagsBar:GetAlpha() == 0)
    f.host:RemoveWidget(second.id)
    assert(BagsBar:GetAlpha() == .7 and f.slot:IsMouseEnabled())
end)
local backpack, reagent = "MainMenuBarBackpackButton", "CharacterReagentBag0Slot"
local both = backpack .. "," .. reagent
local function pressSack(f)
    f.widget.frame:GetScript("OnEnter")(f.widget.frame)
    f:hardwareClick(f.game.nativeProxy)
    assert(not f.game.nativeProxy:GetAttribute("*macrotext1") and not f.game.nativeProxy:GetAttribute("alt-macrotext1"))
    return f.calls[#f.calls].name
end
local function openBag(index, id)
    local frame = CreateFrame("Frame", "ContainerFrame" .. index, UIParent)
    frame.GetID = function() return id end
    return frame
end
check("the sack completes a partial set, skips empty slots and respects combined reagent storage", function()
    local f = fixture()
    ContainerFrameCombinedBags:Show()
    assert(pressSack(f) == reagent)
    local bag = openBag(6, 5)
    assert(pressSack(f) == both)
    ContainerFrameCombinedBags:Hide()
    assert(pressSack(f) == backpack)
    bag:Hide(); f.gamepad = true
    assert(pressSack(f) == backpack)
    f.gamepad = false; f.bags[5][1] = 0
    assert(pressSack(f) == backpack)
end)
check("individual bags use their native slots and the prepared action tracks layout mode", function()
    local f = fixture(); f:refresh()
    local button = assert(f.widget.gameMenuCombatButton)
    f.combined = false; f.widget:Refresh()
    assert(button:GetAttribute("*macrotext1"):find("CharacterBag0Slot", 1, true))
    assert(pressSack(f) == backpack .. ",CharacterBag0Slot,CharacterBag1Slot,CharacterBag3Slot," .. reagent)
    openBag(1, 0); openBag(2, 4); openBag(6, 5)
    assert(pressSack(f) == "CharacterBag0Slot,CharacterBag1Slot")
    openBag(3, 2); openBag(4, 1)
    assert(pressSack(f) == backpack)
    f.combined = true; f.widget:Refresh()
    assert(not button:GetAttribute("*macrotext1"):find("CharacterBag0Slot", 1, true))
end)
check("carrying an item blocks native drops on a leased or prepared bag action", function()
    local f = fixture(); f:refresh()
    f.widget.frame:GetScript("OnEnter")(f.widget.frame)
    f:cursor(13); f:hardwareClick(f.game.nativeProxy); assert(#f.calls == 0)
    local button = assert(f.widget.gameMenuCombatButton)
    f:setCombat(true)
    button:MouseDown("LeftButton"); f:hardwareClick(button); assert(#f.calls == 0)
    f:cursor(nil)
    button:MouseDown("LeftButton"); f:hardwareClick(button); assert(f.calls[1].name == both)
    GetCursorInfo = function() error("restricted") end
    button:MouseDown("LeftButton"); f:hardwareClick(button); assert(#f.calls == 1)
end)
check("B is opt-in, independent of hiding, and released without changing saved bindings", function()
    local f = fixture()
    assert(f.widget.settings.openAllWithB == false and f.writes == 0)
    f.widget.settings.hideBagBar = false
    f.widget.settings.openAllWithB = true; f:refresh(); f:refresh()
    assert(f.writes == 1 and f.override == "OPENALLBAGS" and BagsBar:IsMouseEnabled() ~= nil)
    f.widget.settings.openAllWithB = false; f:refresh()
    assert(f.clears == 1 and not f.override and not f.edited and not next(f.owner.events))
end)
check("B leaves other actions, an unbound key and competing overrides alone", function()
    local f = fixture()
    for _, action in ipairs({ "OPENALLBAGS", "TOGGLESPELLBOOK", "" }) do
        f.saved = action
        f.widget.settings.openAllWithB = true; f:refresh()
        f.widget.settings.openAllWithB = false; f:refresh()
    end
    f.saved, f.foreign = "TOGGLEBACKPACK", "CLICK OtherButton:LeftButton"
    f.widget.settings.openAllWithB = true; f:refresh()
    assert(f.writes == 0 and f.clears == 0 and not f.edited)
end)
check("changing bindings releases and restores only the temporary backpack override", function()
    local f = fixture()
    f.widget.settings.openAllWithB = true; f:refresh()
    local update = f.owner:GetScript("OnEvent")
    f.saved = "TOGGLECHARACTER0"; update(f.owner, "UPDATE_BINDINGS")
    assert(f.clears == 1 and not f.override)
    f.saved = "TOGGLEBACKPACK"; update(f.owner, "UPDATE_BINDINGS")
    assert(f.writes == 2 and f.override == "OPENALLBAGS")
    f.foreign = "OTHER"; update(f.owner, "UPDATE_BINDINGS")
    assert(f.clears == 2 and not f.override and not f.edited)
end)
check("duplicate B requests survive removal until the last release and wait out combat", function()
    local f = fixture()
    local second = f.host:AddWidget("bags")
    local widget = f.host.runtime[second.id]
    f:setCombat(true); f.widget.settings.openAllWithB = true; f.widget:Refresh()
    assert(f.writes == 0)
    f:setCombat(false)
    for _, frame in ipairs(f.Stub.frames) do
        if frame.events and frame.events.UPDATE_BINDINGS and frame.events.PLAYER_REGEN_ENABLED then
            frame:GetScript("OnEvent")(frame, "PLAYER_REGEN_ENABLED")
        end
    end
    assert(f.writes == 1 and f.override == "OPENALLBAGS")
    widget.settings.openAllWithB = true; widget:Refresh()
    f.host:RemoveWidget(f.instance.id)
    assert(f.writes == 1 and f.clears == 0)
    f:setCombat(true); widget.settings.openAllWithB = false; widget:Refresh()
    assert(f.clears == 0)
    f:setCombat(false); f.owner:GetScript("OnEvent")(f.owner, "PLAYER_REGEN_ENABLED")
    assert(f.clears == 1 and not f.override and not f.edited)
end)
check("hardware clicks use secure native bag commands without running Lua", function()
    local f = fixture()
    f.widget.frame:GetScript("OnEnter")(f.widget.frame)
    assert(f.game.nativeProxy:GetAttribute("*type1") == "macro")
    f:hardwareClick(f.game.nativeProxy)
    assert(f.calls[1].name == both)
    f.widget.definition.click(f.widget); assert(#f.calls == 1)
end)
check("bag opening remains prepared for combat and reserves Ctrl and Shift gestures", function()
    local f = fixture(); f.host:Layout(); local button = assert(f.widget.gameMenuCombatButton)
    f:setCombat(true)
    button:MouseDown("LeftButton"); f:hardwareClick(button)
    assert(f.calls[1].name == both)
    IsControlKeyDown = function() return true end
    button:MouseDown("LeftButton")
    IsControlKeyDown = function() return false end
    f:hardwareClick(button); assert(#f.calls == 1)
    button:MouseDown("LeftButton"); f:hardwareClick(button); assert(#f.calls == 2)
end)
check("visibility writes wait until combat ends and Edit Mode temporarily exposes the native bar", function()
    local f = fixture(); local monitor = assert(f:monitor())
    f:setCombat(true); f.widget.settings.hideBagBar = false; f:refresh(); assert(BagsBar:GetAlpha() == 0)
    f:setCombat(false); monitor:GetScript("OnEvent")(monitor, "PLAYER_REGEN_ENABLED")
    assert(BagsBar:GetAlpha() == .7)
    f.widget.settings.hideBagBar = true; f:refresh(); f.edit = true
    monitor:GetScript("OnUpdate")(monitor, 1)
    assert(BagsBar:GetAlpha() == .7 and f.slot:IsMouseEnabled())
end)
check("unavailable or restricted capacity remains unavailable rather than becoming free space", function()
    local f = fixture(); local secret = {}
    issecretvalue = function(value) return value == secret end
    f.bags[1][2] = secret; f:refresh(); assert(f.widget.label:GetText() == "--")
    f.bags[1][2] = 100; f:refresh(); assert(f.widget.label:GetText() == "--")
    f.bags[1][2] = 1; f:refresh(); assert(f.widget.label:GetText() == "8")
end)
check("reagent capacity is separate even when the client reports a zero bag-family mask", function()
    local f = fixture(); f.bags[5][3] = 0; f:refresh()
    assert(f.widget.bagsState.free == 9 and f.widget.bagsState.specialFree == 16)
end)
check("the single bag icon preserves keyring access without leaking its Alt action to other widgets", function()
    local f = fixture(); f.widget.frame:GetScript("OnEnter")(f.widget.frame)
    IsAltKeyDown = function() return true end
    f:hardwareClick(f.game.nativeProxy)
    assert(f.calls[1].name == "KeyRingButton")
    local row, item = f:row("Character"); item.onEnter(row)
    assert(f.game.nativeProxy:GetAttribute("alt-macrotext1") == nil)
end)
check("native polling and resource use stop after the final hiding widget is disabled", function()
    local f = fixture(); local monitor = assert(f:monitor())
    local count = #f.Stub.frames
    for _ = 1, 20 do f:refresh() end
    assert(#f.Stub.frames == count)
    f.instance.enabled = false; f.host:Rebuild()
    assert(BagsBar:GetAlpha() == .7 and f.slot:IsMouseEnabled())
    assert(not monitor:IsShown() and next(monitor.events) == nil)
end)
check("a partially rejected native mask restores the root and recovers on a later update", function()
    local f = fixture(); f.widget.settings.hideBagBar = false; f:refresh()
    local enable = f.slot.EnableMouse
    f.slot.EnableMouse = function(self, value) if value == false then return false end; return enable(self, value) end
    f.widget.settings.hideBagBar = true; f:refresh()
    assert(BagsBar:GetAlpha() == .7 and f.slot:IsMouseEnabled())
    f.slot.EnableMouse = enable; f:refresh()
    assert(BagsBar:GetAlpha() == 0 and not f.slot:IsMouseEnabled())
end)
check("Bags icon count and click availability follow Settings and Game Menu blocking", function()
    for _, name in ipairs({ "SettingsPanel", "GameMenuFrame" }) do
        local f = fixture()
        _G[name] = CreateFrame("Frame", name, UIParent)
        CharacterMicroButton:Disable(); f:refresh()
        assert(MainMenuBarBackpackButton:IsEnabled())
        assert(f.widget.gameMenuTexture:GetAlpha() == .45 and f.widget.label:GetAlpha() == .45)
        assert(not f.widget:GetGameMenuActionInfo().available)
        f.widget.frame:GetScript("OnEnter")(f.widget.frame)
        assert(not f.game.nativeLease)
        _G[name]:Hide(); CharacterMicroButton:Enable(); f:refresh()
        assert(f.widget.gameMenuTexture:GetAlpha() == 1 and f.widget.label:GetAlpha() == 1)
        f.widget.frame:GetScript("OnEnter")(f.widget.frame); f:hardwareClick(f.game.nativeProxy)
        assert(f.calls[1].name == both)
    end
end)
check("a blocking window appearing after hover cancels the leased bag action", function()
    local f = fixture(); f.widget.frame:GetScript("OnEnter")(f.widget.frame)
    SettingsPanel = CreateFrame("Frame", "SettingsPanel", UIParent)
    f:hardwareClick(f.game.nativeProxy); assert(#f.calls == 0)
end)
check("prepared combat bag and keyring actions obey the native blocking windows", function()
    local f = fixture(); f.host:Layout(); f:setCombat(true)
    local button = assert(f.widget.gameMenuCombatButton)
    SettingsPanel = CreateFrame("Frame", "SettingsPanel", UIParent)
    f:refresh(); button:MouseDown("LeftButton"); f:hardwareClick(button)
    assert(#f.calls == 0 and f.widget.label:GetAlpha() == .45)
    IsAltKeyDown = function() return true end
    button:MouseDown("LeftButton"); f:hardwareClick(button); assert(#f.calls == 0)
    SettingsPanel:Hide(); f:refresh()
    button:MouseDown("LeftButton"); f:hardwareClick(button)
    assert(f.calls[1].name == "KeyRingButton" and f.widget.label:GetAlpha() == 1)
end)
check("container eligibility can independently disable bag input and presentation", function()
    local f = fixture(); f.bagsAllowed = false; f:refresh()
    assert(not f.widget:GetGameMenuActionInfo().available and f.widget.gameMenuTexture:GetAlpha() == .45)
    f.bagsAllowed = true; f:refresh(); assert(f.widget:GetGameMenuActionInfo().available)
end)
check("picking up a bag reveals native slots until the replacement or cancellation finishes", function()
    local f = fixture()
    local receive, drag, click = function() end, function() end, function() end
    f.slot:SetScript("OnReceiveDrag", receive); f.slot:SetScript("OnDragStart", drag); f.slot:SetScript("OnClick", click)
    local parent = f.slot:GetParent()
    f:cursor(18)
    assert(BagsBar:GetAlpha() == .7 and f.slot:IsMouseEnabled())
    -- A swap may leave the old bag on the cursor until it is put away.
    f:cursor(18); assert(BagsBar:GetAlpha() == .7)
    f:cursor(nil); assert(BagsBar:GetAlpha() == 0 and not f.slot:IsMouseEnabled())
    f:cursor(18); f:cursor(nil); assert(BagsBar:GetAlpha() == 0)
    assert(f.slot:GetScript("OnReceiveDrag") == receive and f.slot:GetScript("OnDragStart") == drag)
    assert(f.slot:GetScript("OnClick") == click and f.slot:GetParent() == parent)
    assert(#f.calls == 0 and f.widget.settings.hideBagBar == true)
end)
check("quivers reveal bag slots while ordinary equipment and other cursor contents keep them hidden", function()
    local f = fixture(); f:cursor(27)
    assert(BagsBar:GetAlpha() == .7 and f.slot:IsMouseEnabled())
    for _, kind in ipairs({ 0, 1, 13, 24 }) do
        f:cursor(kind); assert(BagsBar:GetAlpha() == 0 and not f.slot:IsMouseEnabled())
    end
end)
check("temporary bag access combines duplicate claims without changing saved hiding preferences", function()
    local f = fixture(); local second = f.host:AddWidget("bags")
    f:cursor(18); assert(BagsBar:GetAlpha() == .7)
    f.host:RemoveWidget(second.id); assert(BagsBar:GetAlpha() == .7)
    f:cursor(nil); assert(BagsBar:GetAlpha() == 0)
    f:cursor(18); local monitor = assert(f:monitor())
    f.host:RemoveWidget(f.instance.id)
    assert(BagsBar:GetAlpha() == .7 and f.slot:IsMouseEnabled())
    assert(not monitor:IsShown() and next(monitor.events) == nil)
end)
check("cursor changes defer every visibility and input write during combat and recheck after combat", function()
    local f = fixture(); local monitor = assert(f:monitor())
    for _, target in ipairs({ BagsBar, f.slot, MainMenuBarBackpackButton }) do
        for _, method in ipairs({ "SetAlpha", "EnableMouse" }) do
            local native = target[method]
            target[method] = function(self, ...) assert(not f.combat, "native write during combat"); return native(self, ...) end
        end
    end
    f:setCombat(true); f:cursor(18); assert(BagsBar:GetAlpha() == 0)
    f:setCombat(false); monitor:GetScript("OnEvent")(monitor, "PLAYER_REGEN_ENABLED")
    assert(BagsBar:GetAlpha() == .7 and f.slot:IsMouseEnabled())
    f:setCombat(true); f:cursor(nil); assert(BagsBar:GetAlpha() == .7)
    f:setCombat(false); monitor:GetScript("OnEvent")(monitor, "PLAYER_REGEN_ENABLED")
    assert(BagsBar:GetAlpha() == 0 and not f.slot:IsMouseEnabled())
end)
check("missing failing malformed or restricted cursor reads do not unhide the bar", function()
    local f = fixture(); local secret = {}
    issecretvalue = function(value) return value == secret end
    for _, kind in ipairs({ secret, -1, "18", 0/0 }) do
        f:cursor(kind); assert(BagsBar:GetAlpha() == 0)
    end
    C_Item.GetItemInventoryType = function() error("unavailable") end
    f:cursor(18); assert(BagsBar:GetAlpha() == 0)
    C_Cursor.GetCursorItem = function() return secret end
    f:cursor(18); assert(BagsBar:GetAlpha() == 0)
    C_Cursor = nil; f:refresh(); assert(BagsBar:GetAlpha() == 0)
end)
check("temporary bag access preserves Edit Mode visibility and native disabled mouse input", function()
    local f = fixture(); f.widget.settings.hideBagBar = false; f:refresh()
    f.slot:EnableMouse(false)
    f.widget.settings.hideBagBar = true; f:refresh()
    f:cursor(18); assert(BagsBar:GetAlpha() == .7 and not f.slot:IsMouseEnabled())
    f.edit = true; f:cursor(nil); assert(BagsBar:GetAlpha() == .7)
    f.edit = false; f:refresh(); assert(BagsBar:GetAlpha() == 0)
end)
print("Passed " .. passed .. " Bags checks")

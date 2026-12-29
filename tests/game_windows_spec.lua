-- Native geometry/observers are modelled here; secure execution, title hit
-- regions and the real panel manager still need Forever client acceptance.
local root = REPO_ROOT or "."
local passed = 0
local names = { "CharacterFrame", "PlayerSpellsFrame", "ProfessionsFrame", "LegacySystemFrame", "WorldMapFrame",
    "CommunitiesFrame", "LFGParentFrame", "PVEFrame", "CollectionsJournal", "CatalogShopFrame", "StoreFrame", "HelpFrame",
    "GameMenuFrame", "FriendsFrame", "SettingsPanel" }
local function near(a, b) assert(math.abs(a-b) < .01, tostring(a) .. " ~= " .. tostring(b)) end
local function check(name, callback)
    local ok, message = pcall(callback)
    assert(ok, name .. ": " .. tostring(message))
    passed = passed + 1
    print("PASS " .. name)
end
local function fixture()
    local stub = dofile(root .. "/tests/wow_stub.lua"); stub.Install()
    for _, name in ipairs(names) do _G[name] = nil end
    UpdateContainerFrameAnchors, ForTheHoardDB, ContainerFrameCombinedBags = nil, nil, nil
    for i = 1, 7 do _G["ContainerFrame"..i] = nil end
    local f = { stub = stub, cursor = { 200, 300 }, combat = false, errors = {} }
    issecretvalue = nil
    InCombatLockdown = function() return f.combat end
    GetCursorPosition = function() return unpack(f.cursor) end
    IsMouseButtonDown = function() return f.mouseDown ~= false end
    geterrorhandler = function() return function(message) f.errors[#f.errors+1] = message end end
    -- This fixture verifies post-hook timing/ownership; it does not emulate
    -- the engine's secure execution context.
    hooksecurefunc = function(target, key, callback)
        if type(target) == "string" then target, key, callback = _G, target, key end
        local native = assert(target[key], key)
        target[key] = function(...)
            local results = { native(...) }
            callback(...)
            return unpack(results)
        end
    end
    UIPanelWindows = {}
    UpdateUIPanelPositions = function()
        f.nativeLayout = true
        for name in pairs(UIPanelWindows) do
            local frame = _G[name]
            if frame and frame:IsShown() then
                frame:ClearAllPoints(); frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 10, -50)
            end
        end
        f.nativeLayout = nil
    end
    Menubar = { ready = true }
    assert(loadfile(root .. "/src/menubar-core/GameWindows.lua"))()
    f.windows = Menubar.GameWindows
    function f:native(name, width, height)
        local frame = CreateFrame("Frame", name, UIParent)
        frame:SetSize(width or 600, height or 400)
        frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 10, -50)
        function frame:GetCenter()
            local x, y, w, h = self:GetRect()
            return x+w/2, y+h/2
        end
        frame.TitleContainer = CreateFrame("Frame", nil, frame)
        frame.TitleContainer:SetFrameLevel(510)
        frame.TitleContainer:SetPoint("TOPLEFT", frame, "TOPLEFT", 58, -1)
        frame.TitleContainer:SetSize(450, 20)
        function frame:IsMovable() return self.nativeMovable or false end
        function frame:IsForbidden() return self.forbidden or false end
        -- Our drag must not use native movement/layout-cache flags.
        function frame:SetMovable() error("native movable state changed") end
        function frame:StartMoving() error("native movement started") end
        function frame:SetUserPlaced() error("native layout cache changed") end
        local nativeClear, nativeSet = frame.ClearAllPoints, frame.SetPoint
        function frame:CanChangeProtectedState() return self.allowPlacement == true end
        function frame:IsProtected() return self.protected or false end
        function frame:IsAnchoringRestricted() return self.restricted or false end
        local function checkWrite()
            if f.nativeLayout then return end
            frame.writes = (frame.writes or 0) + 1
            assert(not f.combat or (frame.allowPlacement and not frame.protected and not frame.restricted),
                "forbidden native geometry write in combat")
        end
        function frame:ClearAllPoints() checkWrite(); nativeClear(self) end
        function frame:SetPoint(...) checkWrite(); nativeSet(self, ...) end
        frame:SetScript("OnShow", function() f.shows = (f.shows or 0)+1 end)
        frame:SetScript("OnHide", function() f.hides = (f.hides or 0)+1 end)
        frame:SetScript("OnMouseUp", function() f.mouseUps = (f.mouseUps or 0)+1 end)
        UIPanelWindows[name] = { area = "left", pushable = 1 }
        return frame
    end
    function f:tick()
        local update = self.windows.monitor:GetScript("OnUpdate")
        if update then update(self.windows.monitor, .016) end
    end
    function f:event(event)
        self.windows.monitor:GetScript("OnEvent")(self.windows.monitor, event)
    end
    function f:record(frame) return assert(self.windows.records[frame]) end
    function f:drag(frame, dx, dy, leaveRunning)
        local record = self:record(frame)
        record.handle:GetScript("OnDragStart")(record.handle, "LeftButton")
        assert(record.drag)
        self.cursor = { self.cursor[1]+dx, self.cursor[2]+dy }
        record.handle:GetScript("OnUpdate")(record.handle, .016)
        if not leaveRunning then record.handle:GetScript("OnDragStop")(record.handle) end
        return record
    end
    return f
end

check("Classic Buttons, Social and Settings gain a title handle without changing native panel registration", function()
    local f = fixture()
    local registrations = {}
    for _, name in ipairs(names) do
        local frame = f:native(name)
        if name == "WorldMapFrame" then
            frame.BorderFrame = CreateFrame("Frame", nil, frame)
            frame.IsMaximized = function() return false end
            frame.Maximize, frame.Minimize = function() end, function() end
        elseif name == "GameMenuFrame" then frame.Header = CreateFrame("Frame", nil, frame) end
        registrations[name] = UIPanelWindows[name]
    end
    f.windows:Start(); f:tick()
    for _, name in ipairs(names) do
        local record = f:record(_G[name])
        assert(record.ready and record.handle:IsVisible(), name)
        assert(record.handle.ignoreInLayout)
        assert(UIPanelWindows[name] == registrations[name])
        assert(_G[name]:GetParent() == UIParent)
        assert(_G[name]:GetScript("OnMouseUp"))
        local point = { record.handle:GetPoint(2) }
        assert(point[4] <= -24, "close controls need a clear hit region")
    end
    assert(#f.errors == 0)
end)

check("another mover can take over during drag, reset or restoration without losing its anchors", function()
    local f = fixture()
    local friends = f:native("FriendsFrame")
    local settings = f:native("SettingsPanel")
    local title = CreateFrame("Frame", nil, settings.TitleContainer)
    title:SetScript("OnDragStart", function() end)
    local claimed = f:native("CharacterFrame")
    function claimed:IsUserPlaced() return true end
    f.windows:Start(); f:tick()
    assert(not f.windows.records[settings] and not f.windows.records[claimed])
    local record = f:drag(friends, 80, -100, true)
    local handle = CreateFrame("Frame", nil, friends)
    handle:SetPoint("TOPLEFT", friends, "TOPLEFT", 50, -2)
    handle:SetScript("OnDragStart", function() end)
    friends:ClearAllPoints(); friends:SetPoint("LEFT", UIParent, "LEFT", 77, 0)
    record.handle:GetScript("OnUpdate")(record.handle, .016); f:tick()
    assert(not record.drag and not record.handle:IsShown())
    UIPanelWindows.FriendsFrame = nil
    f.windows:ResetPositions(); f:tick()
    assert(friends:GetPoint(1) == "LEFT")
    handle:Hide(); f.windows:Queue(); f:tick()
    assert(record.handle:IsShown())
end)

local function bagFixture()
    local f = fixture()
    local first = f:native("ContainerFrame1", 230, 210)
    local second = f:native("ContainerFrame7", 195, 180)
    local combined = f:native("ContainerFrameCombinedBags", 500, 350)
    combined:Hide()
    UIPanelWindows = {}
    UpdateContainerFrameAnchors = function()
        f.nativeLayout = true
        local root = combined:IsShown() and combined or first
        root:ClearAllPoints(); root:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -20, 40)
        second:ClearAllPoints(); second:SetPoint("BOTTOMRIGHT", root, "TOPRIGHT", 0, 5)
        f.nativeLayout = nil
    end
    UpdateContainerFrameAnchors()
    return f, first, second, combined
end

check("bag and keyring titles move the native stack, preserve items and recover after reflow and mode changes", function()
    local f, first, second, combined = bagFixture()
    local item = CreateFrame("Button", nil, first)
    item:SetPoint("BOTTOMRIGHT", first, "BOTTOMRIGHT", -7, 30)
    local handler = function() end
    item:SetScript("OnDragStart", handler)
    f.windows:Start(); f:tick()
    local right = first:GetRight()
    f:drag(second, -120, 70)
    near(first:GetRight(), right - 120); near(first:GetBottom(), 110)
    assert(({second:GetPoint(1)})[2] == first and item:GetScript("OnDragStart") == handler)
    UpdateContainerFrameAnchors(); f:tick()
    near(first:GetRight(), right - 120)
    first:Hide(); combined:Show(); UpdateContainerFrameAnchors(); f:tick()
    near(combined:GetRight(), right - 120); near(combined:GetBottom(), 110)
    f:drag(combined, -5000, 5000)
    near(combined:GetLeft(), 0); near(second:GetTop(), UIParent:GetHeight())
    f.windows:ResetPositions(); f:tick()
    near(combined:GetBottom(), 40); near(combined:GetRight(), right)
    assert(#f.errors == 0)
end)

check("a mover taking the root during a keyring drag halts movement without overwriting its position", function()
    local f, first, second = bagFixture()
    f.windows:Start(); f:tick()
    local record = f:drag(second, -60, 20, true)
    first:SetScript("OnDragStart", function() end)
    first:ClearAllPoints(); first:SetPoint("CENTER", UIParent, "BOTTOMLEFT", 450, 250)
    record.handle:GetScript("OnUpdate")(record.handle, .016); f:tick()
    assert(not record.drag and not record.handle:IsShown())
    first:SetScript("OnDragStart", nil)
    f.windows:Queue(); f:tick()
    local x, y = first:GetCenter(); near(x, 450); near(y, 250)
    assert(not record.handle:IsShown())
end)

check("For the Hoard or another bag mover keeps exclusive placement", function()
    local f, first, second = bagFixture()
    ForTheHoardDB = {movement = {enabled = true}}
    f.windows:Start(); f:tick()
    assert(not f.windows.records[first] and not f.windows.bagHook)
    ForTheHoardDB.movement.enabled = false
    f:event("ADDON_LOADED"); f:tick()
    f:drag(first, -80, 40)
    second.TitleContainer:SetScript("OnDragStart", function() end)
    UpdateContainerFrameAnchors(); f:tick()
    assert(not f:record(first).handle:IsShown() and not f:record(second).handle:IsShown())
    near(first:GetBottom(), 40)
    second.TitleContainer:SetScript("OnDragStart", nil)
    ForTheHoardDB.movement.enabled = true
    f.windows:Queue(); f:tick(); near(first:GetBottom(), 40)
    assert(not f:record(first).handle:IsShown())
end)

check("movement follows screen pixels at differing UI/window scales and stays on screen", function()
    local f = fixture(); local frame = f:native("CharacterFrame", 300, 200)
    UIParent:SetScale(.8); frame:SetScale(1.25)
    f.windows:Start(); f:tick()
    local x, y = frame:GetCenter(); local scale = frame:GetEffectiveScale()
    f:drag(frame, 100, -80)
    local movedX, movedY = frame:GetCenter()
    near(movedX*scale, x*scale+100); near(movedY*scale, y*scale-80)
    f:drag(frame, 5000, -5000)
    near(frame:GetRight()*1.25, UIParent:GetWidth()); near(frame:GetBottom(), 0)
    assert(not f:record(frame).handle:GetScript("OnUpdate"))
end)

check("only windows actually dragged retain their position through reopen and native sibling reflow", function()
    local f = fixture(); local frame = f:native("CharacterFrame"); local sibling = f:native("CollectionsJournal")
    f.windows:Start(); f:tick()
    f:drag(frame, 200, -60)
    local x, y = frame:GetCenter()
    frame:Hide(); frame:Show(); UpdateUIPanelPositions()
    f:tick()
    local nx, ny = frame:GetCenter(); near(nx, x); near(ny, y)
    local point = { sibling:GetPoint(1) }; assert(point[1] == "TOPLEFT")
    assert(f.hides == 1 and f.shows == 1)
    assert(UIPanelWindows.CharacterFrame.area == "left")
end)

check("native or addon title dragging is preserved including movable XML without input handlers", function()
    local f = fixture(); local native = f:native("CharacterFrame"); native.nativeMovable = true
    local down = function() end; native:SetScript("OnMouseDown", down)
    local title = f:native("CollectionsJournal"); title.TitleContainer:SetScript("OnDragStart", function() end)
    local flagOnly = f:native("CommunitiesFrame"); flagOnly.nativeMovable = true
    f.windows:Start(); f:tick()
    assert(not f.windows.records[native] and not f.windows.records[title])
    assert(f:record(flagOnly).handle:IsVisible())
    assert(native:GetScript("OnMouseDown") == down)
    flagOnly:SetScript("OnDragStart", function() end)
    f.windows:Queue(); f:tick()
    assert(not f:record(flagOnly).handle:IsShown())
end)

check("combat cancels an active drag without native writes and defers late-loaded setup", function()
    local f = fixture(); local frame = f:native("CharacterFrame")
    f.windows:Start(); f:tick(); local record = f:drag(frame, 30, 20, true)
    f.combat = true; f:event("PLAYER_REGEN_DISABLED")
    assert(not record.drag and not record.handle:GetScript("OnUpdate"))
    record.handle:GetScript("OnDragStart")(record.handle, "LeftButton"); assert(not record.drag)
    local late = CreateFrame("Frame", "LegacySystemFrame", UIParent)
    late:SetSize(600, 400)
    late:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    f:event("ADDON_LOADED"); f.windows:RestorePositions(); assert(not f.windows.records[late])
    f.combat = false; f:event("PLAYER_REGEN_ENABLED"); f:tick()
    assert(f:record(late).ready and not record.drag)
end)

check("Character and Talents restore permitted positions during combat without a second move on exit", function()
    local f = fixture()
    local frames = { f:native("CharacterFrame"), f:native("PlayerSpellsFrame") }
    f.windows:Start(); f:tick()
    for _, frame in ipairs(frames) do
        f:drag(frame, 180, -90)
        frame.x, frame.y = frame:GetCenter()
        frame.allowPlacement = true
        frame:Hide()
    end
    f.combat = true; f:event("PLAYER_REGEN_DISABLED")
    for _, frame in ipairs(frames) do frame:Show() end
    UpdateUIPanelPositions(); f:tick()
    for _, frame in ipairs(frames) do
        local x, y = frame:GetCenter(); near(x, frame.x); near(y, frame.y)
        frame.count = frame.writes
        f.windows:BeginDrag(f:record(frame), "LeftButton"); assert(not f:record(frame).drag)
    end
    f.combat = false; f:event("PLAYER_REGEN_ENABLED"); f:tick()
    for _, frame in ipairs(frames) do assert(frame.writes == frame.count) end
    assert(#f.errors == 0)
end)

check("denied, protected or unreadable windows keep native placement until reopened or dragged", function()
    for _, denial in ipairs({"denied", "protected", "restricted", "secret", "missing", "failure"}) do
        local f = fixture(); local frame = f:native("CharacterFrame")
        f.windows:Start(); f:tick()
        f:drag(frame, 180, -90)
        local x, y = frame:GetCenter()
        frame.allowPlacement = denial ~= "denied"
        frame.protected = denial == "protected"
        if denial == "restricted" then frame.restricted = true end
        if denial == "secret" then
            local secret = {}; issecretvalue = function(value) return value == secret end
            frame.CanChangeProtectedState = function() return secret end
        elseif denial == "missing" then frame.CanChangeProtectedState = nil
        elseif denial == "failure" then frame.CanChangeProtectedState = function() error("unavailable") end end
        frame:Hide(); f.combat = true; f:event("PLAYER_REGEN_DISABLED")
        local writes = frame.writes
        frame:Show(); UpdateUIPanelPositions(); f:tick()
        f.combat = false; f:event("PLAYER_REGEN_ENABLED"); f:tick()
        f:event("ADDON_LOADED"); f:tick()
        assert(frame.writes == writes and frame:GetPoint() == "TOPLEFT" and #f.errors == 0, denial)
        if denial == "protected" then
            f:drag(frame, 50, -20); x, y = frame:GetCenter()
        else
            frame:Hide(); frame:Show()
        end
        UpdateUIPanelPositions(); f:tick()
        local nx, ny = frame:GetCenter(); near(nx, x); near(ny, y)
    end
end)

check("a first Talents load in combat uses the saved position without installing handles", function()
    local f = fixture(); local model = dofile(root .. "/src/menubar-core/Model.lua")
    Menubar.db = model.Initialize(nil, "first"); Menubar.characterKey = "first"
    model.GetCharacter(Menubar.db, "first").windowPositions = { PlayerSpellsFrame = { x = .5, y = .5 } }
    f.windows:Start(); f.combat = true; f:event("PLAYER_REGEN_DISABLED")
    local frame = f:native("PlayerSpellsFrame"); frame.allowPlacement = true
    f:event("ADDON_LOADED"); UpdateUIPanelPositions(); f:tick()
    local x, y = frame:GetCenter(); near(x, UIParent:GetWidth()/2); near(y, UIParent:GetHeight()/2)
    assert(not f:record(frame).handle)
    f.combat = false; f:event("PLAYER_REGEN_ENABLED"); f:tick()
    assert(f:record(frame).ready and #f.errors == 0)
    f.windows:ResetPositions(); f:tick(); assert(frame:GetPoint() == "TOPLEFT")
end)

check("Menubar-managed bags respect combat permissions and keep the native chain", function()
    for _, blocked in ipairs({"neither", "root", "follower"}) do
        local allowed = blocked == "neither"
        local f, first, second = bagFixture()
        f.windows:Start(); f:tick(); f:drag(first, -120, 70)
        first.allowPlacement, second.allowPlacement = blocked ~= "root", blocked ~= "follower"
        first:Hide(); second:Hide(); f.combat = true; f:event("PLAYER_REGEN_DISABLED")
        first:Show(); second:Show(); UpdateContainerFrameAnchors(); f:tick()
        near(first:GetBottom(), allowed and 110 or 40)
        f.combat = false; f:event("PLAYER_REGEN_ENABLED"); f:tick()
        near(first:GetBottom(), allowed and 110 or 40)
        assert(({second:GetPoint()})[2] == first and #f.errors == 0)
        first:Hide(); second:Hide(); first:Show(); second:Show(); UpdateContainerFrameAnchors(); f:tick()
        near(first:GetBottom(), 110)
    end
end)

check("full-screen map keeps native geometry and returns to moved position when minimized", function()
    local f = fixture(); local frame = f:native("WorldMapFrame")
    frame.BorderFrame = CreateFrame("Frame", nil, frame)
    frame.BorderFrame.TitleContainer = CreateFrame("Frame", nil, frame.BorderFrame)
    frame.IsMaximized = function(self) return self.maximized or false end
    frame.Maximize = function(self) self.maximized = true; self:ClearAllPoints(); self:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 0, 0) end
    frame.Minimize = function(self) self.maximized = false; UpdateUIPanelPositions() end
    f.windows:Start(); f:tick(); local record = f:drag(frame, 200, -70)
    local x, y = frame:GetCenter()
    frame:Maximize(); f:tick()
    assert(not record.handle:IsShown()); assert(({ frame:GetPoint(1) })[1] == "TOPLEFT")
    frame:Minimize(); f:tick()
    assert(record.handle:IsVisible())
    local nx, ny = frame:GetCenter(); near(nx, x); near(ny, y)
end)

check("resize and screen-scale changes clamp moved windows while preserving an accessible title", function()
    local f = fixture(); local frame = f:native("PlayerSpellsFrame", 300, 200)
    f.windows:Start(); f:tick(); f:drag(frame, 700, -300)
    frame:SetSize(1000, 850); f:tick()
    near(frame:GetTop(), UIParent:GetHeight())
    UIParent:SetSize(800, 600); f:event("DISPLAY_SIZE_CHANGED"); f:tick()
    near(frame:GetTop(), 600); near(frame:GetLeft(), 0)
    assert(not f.windows.monitor:GetScript("OnUpdate"), "no idle movement polling")
end)

check("late addon loading is idempotent and hidden/stale handles cannot keep moving windows", function()
    local f = fixture(); f.windows:Start(); f:tick()
    local frame = f:native("LegacySystemFrame"); f:event("ADDON_LOADED"); f:tick()
    local record = f:drag(frame, 20, 20, true); local handle = record.handle
    frame:Hide(); assert(not record.drag)
    f:event("ADDON_LOADED"); f:tick(); assert(f:record(frame).handle == handle)
    _G.LegacySystemFrame = nil; f:event("ADDON_LOADED"); f:tick()
    assert(not handle:IsShown()); assert(not record.drag)
end)

check("restricted geometry and forbidden windows are ignored without invented coordinates", function()
    local f = fixture(); local frame = f:native("CharacterFrame")
    local forbidden = f:native("HelpFrame"); forbidden.forbidden = true
    f.windows:Start(); f:tick(); assert(not f.windows.records[forbidden])
    local secret = {}; issecretvalue = function(value) return value == secret end
    frame.GetCenter = function() return secret, 10 end
    local record = f:record(frame)
    record.handle:GetScript("OnDragStart")(record.handle, "LeftButton")
    assert(not record.drag and not record.position and #f.errors == 0)
end)

check("a failed drag stops its updater and cannot prevent other windows from moving", function()
    local f = fixture(); local frame = f:native("CharacterFrame"); local other = f:native("LegacySystemFrame")
    f.windows:Start(); f:tick()
    local nativeSet, rejected = frame.SetPoint, false
    frame.SetPoint = function(self, ...)
        if not rejected then rejected = true; error("simulated native placement failure") end
        nativeSet(self, ...)
    end
    local record = f:drag(frame, 10, 10, true)
    assert(not record.drag and not record.handle:GetScript("OnUpdate"))
    assert(#f.errors == 1)
    assert(({ frame:GetPoint(1) })[1] == "TOPLEFT", "rejected movement restores native anchor")
    f:drag(other, 20, 20); assert(f:record(other).position)
end)

check("mouse release ends movement even if native drag-stop delivery is lost", function()
    local f = fixture(); local frame = f:native("CharacterFrame")
    f.windows:Start(); f:tick(); local record = f:drag(frame, 10, 10, true)
    local x, y = frame:GetCenter()
    f.mouseDown = false; f.cursor = { 500, 500 }
    record.handle:GetScript("OnUpdate")(record.handle, .016)
    assert(not record.drag and not record.handle:GetScript("OnUpdate"))
    local nx, ny = frame:GetCenter(); near(nx, x); near(ny, y)
end)

check("window positions survive a new UI session and remain scoped to the character", function()
    local f = fixture()
    local model = dofile(root .. "/src/menubar-core/Model.lua")
    Menubar.db = model.Initialize(nil, "first"); Menubar.characterKey = "first"
    local frame = f:native("CharacterFrame")
    f.windows:Start(); f:tick(); f:drag(frame, 150, -90)
    local saved = model.GetCharacter(Menubar.db, "first").windowPositions.CharacterFrame
    assert(saved.x and saved.y and not saved.frame)
    local x, y = frame:GetCenter()
    -- A real reload discards the first session's native frames and handles.
    frame = f:native("CharacterFrame")
    dofile(root .. "/src/menubar-core/GameWindows.lua")
    f.windows = Menubar.GameWindows; f.windows:Start(); f:tick()
    local nx, ny = frame:GetCenter(); near(nx, x); near(ny, y)
    Menubar.characterKey = "second"
    frame = f:native("CharacterFrame")
    dofile(root .. "/src/menubar-core/GameWindows.lua")
    f.windows = Menubar.GameWindows; UpdateUIPanelPositions(); f.windows:Start(); f:tick()
    assert(not f:record(frame).position)
end)

check("position reset cancels stale drags and respects combat deferral", function()
    local f = fixture(); local model = dofile(root .. "/src/menubar-core/Model.lua")
    Menubar.db = model.Initialize(nil, "first"); Menubar.characterKey = "first"
    local frame = f:native("CharacterFrame")
    f.windows:Start(); f:tick(); local record = f:drag(frame, 150, -90, true)
    f.combat = true; f.windows:ResetPositions(); f:tick()
    assert(not record.drag and not record.position)
    assert(not next(model.GetCharacter(Menubar.db, "first").windowPositions))
    f.combat = false; f:event("PLAYER_REGEN_ENABLED"); f:tick()
    assert(({ frame:GetPoint() })[1] == "TOPLEFT")
end)

check("malformed stored positions never become native coordinates", function()
    local f = fixture(); local model = dofile(root .. "/src/menubar-core/Model.lua")
    Menubar.db = model.Initialize(nil, "first"); Menubar.characterKey = "first"
    model.GetCharacter(Menubar.db, "first").windowPositions = { CharacterFrame = { x = 0/0, y = .5 } }
    local frame = f:native("CharacterFrame"); f.windows:Start(); f:tick()
    assert(not f:record(frame).position)
    assert(({ frame:GetPoint() })[1] == "TOPLEFT")
end)

check("real core startup installs movement observers while game opening retains native secure forwarding", function()
    for _, name in ipairs(names) do _G[name] = nil end
    hooksecurefunc, UpdateUIPanelPositions = nil, nil
    local f = dofile(root .. "/tests/game_menu_fixture.lua")()
    assert(f.host.GameWindows.monitor)
    CharacterFrame = CreateFrame("Frame", "CharacterFrame", UIParent)
    CharacterFrame:SetSize(600, 400); CharacterFrame:Hide()
    local windows = f.host.GameWindows
    windows.monitor:GetScript("OnEvent")(windows.monitor, "ADDON_LOADED")
    local row, item = f:row("Character"); item.onEnter(row)
    f.onNativeClick = function(target)
        assert(target == CharacterMicroButton)
        CharacterFrame:Show()
    end
    f:hardwareClick(f.game.nativeProxy)
    assert(CharacterFrame:IsVisible() and windows.records[CharacterFrame].ready)
    assert(f.calls[1].name == "native-character-click")
end)

print("Passed " .. passed .. " game window checks")

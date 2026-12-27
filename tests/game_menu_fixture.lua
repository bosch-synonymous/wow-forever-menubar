local root = REPO_ROOT or "."
local names = { "CharacterMicroButton", "SpellbookMicroButton", "ProfessionMicroButton", "TalentMicroButton",
    "LegacyMicroButton", "QuestLogMicroButton", "GuildMicroButton", "LFDMicroButton", "CollectionsMicroButton",
    "StoreMicroButton", "HelpMicroButton", "MainMenuMicroButton" }
local function fixture()
    local Stub = dofile(root .. "/tests/wow_stub.lua"); Stub.Install()
    MenubarDB, issecretvalue, LFGEyeTemplateMixin, Kiosk, C_GameRules, DISALLOW_FRAME_TOGGLING = nil, nil, nil, nil, nil, nil
    MainMenuMicroButton_SetAlertsEnabled, HelpTip = nil, nil
    GetOSLocale, GetLocale = function() return "enUS" end, function() return "enUS" end
    Enum = {}
    IsShiftKeyDown = function() return false end
    IsControlKeyDown = function() return false end
    IsAltKeyDown = function() return false end
    local f = { Stub = Stub, calls = {}, combat = false, notices = false, drivers = {} }
    local nativeCreate = CreateFrame
    local nativeClick = function() error("native action requires a simulated hardware click") end
    CreateFrame = function(kind, name, parent, template)
        if type(template) ~= "string" or not template:find("SecureActionButtonTemplate", 1, true) then
            return nativeCreate(kind, name, parent, template)
        end
        local button = nativeCreate(kind, name, parent)
        f.proxyCreations = (f.proxyCreations or 0)+1
        button.attributes = {}
        function button:SetAttribute(key, value)
            assert(not f.combat, "addon cannot change protected attributes during combat")
            self.attributes[key] = value
        end
        function button:GetAttribute(key) return self.attributes[key] end
        for _, method in ipairs({"Show", "Hide", "SetPoint", "ClearAllPoints", "SetSize", "SetScale", "SetFrameStrata", "SetFrameLevel", "SetEnabled"}) do
            local nativeMethod = button[method]
            button[method] = function(self, ...)
                assert(not f.combat or f.secureTransition, "addon cannot mutate protected " .. method .. " during combat")
                return nativeMethod(self, ...)
            end
        end
        -- This marker represents the native template script. The production
        -- module must never replace it or call Click itself.
        button:SetScript("OnClick", nativeClick)
        if template:find("SecureHandlerMouseUpDownTemplate", 1, true) then
            button:SetScript("OnMouseDown", function(frame, mouseButton)
                local snippet = frame:GetAttribute("_onmousedown")
                if not snippet then return end
                local nativeSet = frame.SetAttribute
                frame.SetAttribute = function(self, key, value) self.attributes[key] = value end
                local run = assert(loadstring("return function(self, button) " .. snippet .. " end"))()
                run(frame, mouseButton)
                frame.SetAttribute = nativeSet
            end)
        end
        f.nativeOnClick = button:GetScript("OnClick")
        return button
    end
    RegisterStateDriver = function(frame, state, condition)
        f.driver = { frame = frame, state = state, condition = condition }
        f.drivers[frame] = f.driver
    end
    InCombatLockdown = function() return f.combat end
    MicroMenuContainer = CreateFrame("Frame", nil, UIParent)
    MicroMenu = CreateFrame("Frame", nil, MicroMenuContainer); MicroMenu:SetAlpha(.75)
    for _, name in ipairs(names) do
        _G[name] = CreateFrame("Button", name, MicroMenu)
        _G[name]:SetSize(32, 40)
        _G[name]:SetPoint("BOTTOMLEFT", MicroMenu, "BOTTOMLEFT", 3, 4)
        _G[name].HasNotification = function() return f.notices end
    end
    StoreMicroButton.GetButtonContext = function() return "MicroMenu" end
    UnitLevel = function() return f.level or 10 end
    TalentMicroButton.GetTalentUnlockLevel = function() return f.unlockLevel or 10 end
    C_SpecializationInfo = { HasPlayerEarnedATalentPoint = function()
        return UnitLevel("player") >= TalentMicroButton:GetTalentUnlockLevel()
    end }
    local function record(name)
        return function(...)
            f.calls[#f.calls+1] = { name = name, args = { ... }, menu = Menu.GetManager():GetOpenMenu() }
        end
    end
    for _, name in ipairs({ "ToggleCharacter", "ToggleProfessionsBook", "ToggleLegacySystemUI", "ToggleQuestLog",
        "ToggleGuildFrame", "ToggleGroupFinderFrame", "ToggleCollectionsJournal", "ToggleStoreUI", "ToggleHelpFrame", "ToggleGameMenu" }) do
        _G[name] = record(name)
    end
    PlayerSpellsUtil = { FrameTabs = { SpellBook = 3, ClassTalents = 2 }, TogglePlayerSpellsFrame = record("spells") }
    GetBindingKey = function(name) return name == "TOGGLECHARACTER0" and "C" or nil end
    GetBindingText = function(key) return key end
    C_ClassTalents = { HasUnspentTalentPoints = function() return false end }
    QueueStatusButton = CreateFrame("Button", nil, UIParent)
    QueueStatusButton:SetPoint("CENTER", UIParent, "CENTER", 3, 4)
    QueueStatusButton.Eye = { currAnim = "SEARCHING_LOOP", IsStaticMode = function() return f.static end }
    for line in io.lines(root .. "/src/menubar-core/Menubar.toc") do
        local file = line:match("^%s*(%S+%.lua)%s*$")
        if file then assert(loadfile(root .. "/src/menubar-core/" .. file))() end
    end
    Menubar:Start(); f.host, f.game = Menubar, Menubar.GameMenu
    function f:menu()
        self.host.UI:BarMenu(self.host.bars.top.menu, "top")
        return self.Stub.menus[#self.Stub.menus]
    end
    function f:invoke(title)
        local item = self.Stub.MenuItem(self:menu(), title)
        item.callback()
        return item
    end
    function f:hardwareClick(button, mouseButton)
        mouseButton = mouseButton or "LeftButton"
        if not button:IsVisible() then return end
        if button.inputCover then
            local update = button:GetScript("OnUpdate")
            if update then update(button, .016) end
            if button.inputCover:IsVisible() and button.inputCover:IsMouseEnabled()
                and button.inputCover:GetFrameLevel() > button:GetFrameLevel() then return end
        end
        local before = button:GetScript("PreClick")
        if before then before(button, mouseButton) end
        -- Model the documented secure type=click forwarding contract. Actual
        -- native execution taint still requires a client test.
        local prefix = (IsAltKeyDown and IsAltKeyDown() and "alt-" or "")
            .. (IsControlKeyDown() and "ctrl-" or "") .. (IsShiftKeyDown() and "shift-" or "")
        local kind = button:GetAttribute(prefix .. "type1") or button:GetAttribute("*type1")
        if mouseButton == "LeftButton" and kind == "macro" then
            local macro = button:GetAttribute(prefix .. "macrotext1") or button:GetAttribute("*macrotext1")
            local targets = {}
            for command in (macro .. "\n"):gmatch("([^\n]*)\n") do
                local name = command:match("^/click (%w+)$")
                assert(name and self.bagTargets[name], "unexpected bag command: " .. command)
                targets[#targets+1] = name
            end
            self.calls[#self.calls+1] = { name = table.concat(targets, ","), macro = macro }
        end
        if mouseButton == "LeftButton" and kind == "click" then
            local target = button:GetAttribute("*clickbutton1")
            if not target:IsEnabled() then return end
            if target == MainMenuMicroButton then
                -- Forever's native Game Menu checks the original button's
                -- mouse rectangle. It must cover this hardware-click row.
                local left, bottom, width, height = target:GetRect()
                local pl, pb, pw, ph = button:GetRect()
                local ratio = target:GetEffectiveScale()/button:GetEffectiveScale()
                left, bottom, width, height = left*ratio, bottom*ratio, width*ratio, height*ratio
                assert(math.abs(left-pl) < .01 and math.abs(bottom-pb) < .01)
                assert(math.abs(width-pw) < .01 and math.abs(height-ph) < .01)
            end
            self.calls[#self.calls+1] = { name = target == CharacterMicroButton and "native-character-click" or "native-click",
                target = target, menu = Menu.GetManager():GetOpenMenu() }
            if self.onNativeClick then self.onNativeClick(target) end
        end
        local after = button:GetScript("PostClick")
        if after then after(button, mouseButton) end
    end
    function f:setCombat(active)
        self.combat = active
        for _, driver in pairs(self.drivers) do
            -- Execute the verified restricted snippet to model the engine's
            -- state transition, not an addon mutation in combat.
            local proxy = driver.frame
            local snippet = assert(proxy:GetAttribute("_onstate-menubarcombat"))
            local nativeSet = proxy.SetAttribute
            proxy.SetAttribute = function(frame, key, value) frame.attributes[key] = value end
            local run = assert(loadstring("return function(self, newstate) " .. snippet .. " end"))()
            self.secureTransition = true
            run(proxy, active and "combat" or "idle")
            self.secureTransition = nil
            proxy.SetAttribute = nativeSet
        end
    end
    function f:enterCombat() self:setCombat(true) end
    function f:leaveCombat()
        self:setCombat(false)
        self.host.eventFrame:GetScript("OnEvent")(self.host.eventFrame, "PLAYER_REGEN_ENABLED")
    end
    function f:row(title, template)
        local description = self:menu()
        local item = self.Stub.MenuItem(description, title)
        local row = CreateFrame("Button", nil, UIParent)
        row:SetSize(240, 24)
        row.fontString = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        row.fontString:SetText(title)
        row.highlight = row:AttachTexture(); row.highlight:Hide()
        row.OnEnter = function(frame) frame.highlight:Show() end
        row.OnLeave = function(frame) frame.highlight:Hide() end
        if template then row.AttachTemplate = template end
        -- Native menu initialization applies the last returned extent, then
        -- PerformLayout widens all rows to the menu's common width.
        local width, height
        for _, initializer in ipairs(item.initializers) do
            local w, h = initializer(row, item)
            if w and h then width, height = w, h end
        end
        if width and height then row:SetSize(width, height) end
        return row, item
    end
    return f
end


return fixture

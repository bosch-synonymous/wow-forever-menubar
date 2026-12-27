-- Original game launchers and presentation. Blizzard's native eye/template and
-- native click actions are referenced at runtime; native controls stay owned by Blizzard.
-- Contracts inspected in Gethe/wow-ui-source Forever revision e52e9b10:
-- Blizzard_MicroMenu, Blizzard_LFGUtil/LFGEye, Blizzard_QueueStatusFrame and
-- Blizzard_Menu/Compositor and Blizzard_FrameXML/SecureTemplates. No Blizzard
-- implementation is copied into this module.
local Host = Menubar
local Game = { masks = {} }
Host.GameMenu = Game
local sheet = "Interface\\AddOns\\Menubar\\Media\\GameMenu\\icons.tga"
local rows = { system7 = 0, macos8 = 1, macosx = 2, macos27 = 3 }
local function public(value) return type(issecretvalue) ~= "function" or not issecretvalue(value) end
local function object(value) return public(value) and (type(value) == "table" or type(value) == "userdata") end
local function call(target, method, ...)
    if not object(target) or type(target[method]) ~= "function" then return nil, false end
    local ok, value = pcall(target[method], target, ...)
    return value, ok and public(value)
end
local function combat() return type(InCombatLockdown) == "function" and InCombatLockdown() == true end
local function boolean(value) return public(value) and type(value) == "boolean" end
local function finite(value)
    return public(value) and type(value) == "number" and value == value and math.abs(value) < math.huge
end
local function alpha(value) return public(value) and type(value) == "number" and value == value and value >= 0 and value <= 1 end
local function write(target, method, ...)
    if method == "EnableMouse" and object(target) and type(target.CanChangeProtectedState) == "function" then
        local allowed, read = call(target, "CanChangeProtectedState")
        if not read or allowed ~= true then return false end
    end
    local result, ok = call(target, method, ...)
    return ok and result ~= false
end
local actions = {
    { id = "character", title = "Character", button = "CharacterMicroButton", binding = "TOGGLECHARACTER0", rule = "CharacterPanelDisabled" },
    { id = "spellbook", title = "Spellbook", button = "SpellbookMicroButton", binding = "TOGGLESPELLBOOK" },
    { id = "professions", title = "Professions", button = "ProfessionMicroButton", binding = "TOGGLEPROFESSIONBOOK", rule = "ProfessionsPanelDisabled" },
    { id = "talents", title = "Talents", button = "TalentMicroButton", binding = "TOGGLETALENTS" },
    { id = "legacy", title = "Legacy", button = "LegacyMicroButton", binding = "TOGGLELEGACYSYSTEM" },
    { id = "quests", title = "Quest Log", button = "QuestLogMicroButton", binding = "TOGGLEQUESTLOG", rule = "QuestLogMicrobuttonDisabled" },
    { id = "guild", title = "Guild & Communities", button = "GuildMicroButton", binding = "TOGGLEGUILDTAB", rule = "CommunitiesPanelDisabled" },
    { id = "group", title = "Group Finder", button = "LFDMicroButton", binding = "TOGGLEGROUPFINDER", rule = "FinderPanelDisabled" },
    { id = "collections", title = "Account Collections", button = "CollectionsMicroButton", binding = "TOGGLECOLLECTIONS", rule = "CollectionsPanelDisabled" },
    { id = "shop", title = "Shop", button = "StoreMicroButton", rule = "StoreDisabled" },
    { id = "help", title = "Help", button = "HelpMicroButton", rule = "HelpPanelDisabled" },
    { id = "game", title = "Game Menu", button = "MainMenuMicroButton", binding = "TOGGLEGAMEMENU" },
}
-- Bags is a widget-only destination, outside the twelve micro-menu entries.
local bagsAction = { id = "bags", title = "Bags", button = "MainMenuBarBackpackButton", binding = "OPENALLBAGS" }
local columns = { character = 0, spellbook = 1, professions = 2, talents = 3, legacy = 4,
    quests = 5, guild = 6, collections = 7, shop = 8, help = 9, game = 10, bags = 11 }
local shopColumns = { dollar = 8, pound = 12, euro = 13, yen = 14 }
-- Icon preference estimate only: the locale does not establish billing currency.
-- Euro-area membership checked against ECB's 2026 country list (including BG).
-- https://www.ecb.europa.eu/euro/intro/html/index.en.html
local euroRegions = { AT=true, BE=true, BG=true, CY=true, DE=true, EE=true, ES=true, FI=true,
    FR=true, GR=true, HR=true, IE=true, IT=true, LT=true, LU=true, LV=true, MT=true,
    NL=true, PT=true, SI=true, SK=true }
local function localeRegion(getter)
    if type(getter) ~= "function" then return end
    local ok, value = pcall(getter)
    if not ok then return end
    if not public(value) then return nil, true end
    if type(value) ~= "string" or #value > 32 then return end
    value = value:gsub("_", "-")
    local language, region = value:match("^(%a%a)(%a%a)$")
    if not region then language, region = value:match("^(%a%a)%-(%a%a)$") end
    if not region then language, region = value:match("^(%a%a)%-%a%a%a%a%-(%a%a)$") end
    if language and region then return region:upper() end
end

function Game:ShopSymbol(profile)
    local preference = profile and profile.shopSymbol
    if public(preference) and type(preference) == "string" and shopColumns[preference] then return preference end
    local region, restricted = localeRegion(GetOSLocale)
    if not region and not restricted then region = localeRegion(GetLocale) end
    if region == "GB" then return "pound" end
    if euroRegions[region] then return "euro" end
    if region == "JP" or region == "CN" then return "yen" end
    return "dollar"
end

function Game:Entry(id)
    if id == "bags" then return bagsAction end
    for _, entry in ipairs(actions) do if entry.id == id then return entry end end
end

-- Forever 71619. Even from a secure button, /run taints the pooled bag
-- buttons. Only use Blizzard's secure /click command with fixed native names.
-- Closing the individual backpack also closes its siblings, so click it last.
local bagClicks = {
    [0] = "/click MainMenuBarBackpackButton",
    "/click CharacterBag0Slot", "/click CharacterBag1Slot",
    "/click CharacterBag2Slot", "/click CharacterBag3Slot",
    "/click CharacterReagentBag0Slot",
}

local allBags = table.concat(bagClicks, "\n") .. "\n" .. bagClicks[0]
local combinedBags = bagClicks[0] .. "\n" .. bagClicks[5]

local function shown(frame)
    local value, read = call(frame, "IsShown")
    return read and value == true
end

function Game:BagCommands(checkOpenBags)
    local combined, known = call(ContainerFrameSettingsManager, "IsUsingCombinedBags")
    if not known or not boolean(combined) then return bagClicks[0] end
    if combined then
        local includesReagent, read = call(ContainerFrameSettingsManager, "IsUsingCombinedBags", 5)
        if not read or not boolean(includesReagent) or includesReagent then return bagClicks[0] end
    end
    if not checkOpenBags then return combined and combinedBags or allBags end
    if type(C_Container) ~= "table" or type(C_Container.GetContainerNumSlots) ~= "function" then return bagClicks[0] end

    -- A bank or keybinding may have left only some windows open. Read the
    -- frames directly, without initializing Blizzard's shared bag enumerator.
    local open, missing = {}, {}
    if combined and shown(ContainerFrameCombinedBags) then open[0] = true end
    for i = 1, 7 do
        local frame = _G["ContainerFrame" .. i]
        if shown(frame) then
            local id, read = call(frame, "GetID")
            if read and finite(id) and (not combined or id == 5) then open[id] = true end
        end
    end
    if not open[0] then missing[1] = bagClicks[0] end
    for id = combined and 5 or 1, 5 do
        local ok, size = pcall(C_Container.GetContainerNumSlots, id)
        if ok and finite(size) and size > 0 and not open[id] then missing[#missing+1] = bagClicks[id] end
    end
    if #missing > 0 then return table.concat(missing, "\n") end
    if combined and open[5] then return combinedBags end
    return bagClicks[0]
end

function Game:BindNativeAction(button, entry)
    local bags = entry == bagsAction
    button:SetAttribute("*clickbutton1", not bags and _G[entry.button] or nil)
    button:SetAttribute("*macrotext1", bags and self:BagCommands(false) or nil)
    button:SetAttribute("alt-macrotext1", bags and "/click KeyRingButton" or nil)
    button:SetAttribute("menubar-type", bags and "macro" or "click")
    button:SetAttribute("*type1", bags and "macro" or "click")
end

function Game:ClearNativeAction(button)
    button:SetAttribute("*type1", nil)
    button:SetAttribute("*clickbutton1", nil)
    button:SetAttribute("*macrotext1", nil)
    button:SetAttribute("alt-macrotext1", nil)
    button:SetAttribute("menubar-type", nil)
end

function Game:BagInputBlocked()
    -- A native bag button can store the item on the cursor instead of opening.
    local ok, cursor = pcall(GetCursorInfo)
    return not ok or not public(cursor) or cursor ~= nil
        or shown(GameMenuFrame) or shown(SettingsPanel)
end

function Host:GetGameMenuActions()
    local result = {}
    for _, entry in ipairs(actions) do result[#result+1] = { id = entry.id, title = entry.title } end
    return result
end

-- Forever 71619 uses earned points for access, including points already spent.
-- The button's level getter accounts for active ranks in the Adventure tree.
local function talentAccess()
    local api = C_SpecializationInfo
    local hasPointCheck = object(api) and type(api.HasPlayerEarnedATalentPoint) == "function"
    if hasPointCheck then
        local ok, result = pcall(api.HasPlayerEarnedATalentPoint)
        if not ok or not boolean(result) then return false end
        if result then return true end
    end
    local threshold = 10
    if object(TalentMicroButton) and TalentMicroButton.GetTalentUnlockLevel ~= nil then
        local level, read = call(TalentMicroButton, "GetTalentUnlockLevel")
        if not read or not finite(level) or level < 1 or level % 1 ~= 0 then return false end
        threshold = level
    end
    local ok, level = pcall(UnitLevel, "player")
    if not ok or not finite(level) or level < 1 then return false end
    if level < threshold then return false, threshold end
    -- Only use level alone on clients without the native point check.
    return not hasPointCheck
end

function Game:Availability(entry, combatReady)
    if combat() and not combatReady then return false, "Available after combat." end
    if public(DISALLOW_FRAME_TOGGLING) and DISALLOW_FRAME_TOGGLING then return false, "Game windows are temporarily unavailable." end
    if type(Kiosk) == "table" and type(Kiosk.IsEnabled) == "function" and Kiosk.IsEnabled() then return false, "Unavailable in this game mode." end
    if entry.id == "talents" then
        local unlocked, level = talentAccess()
        if not unlocked then
            return false, level and ("Talents unlock at level " .. level .. ".") or "Talents are not available yet."
        end
    end
    if entry.id == "bags" then
        -- The backpack is outside DisableMicroButtons. Match the two native
        -- windows that lock the micro menu, and the container's own eligibility.
        if self:BagInputBlocked() then return false, "Close settings and clear the cursor to open bags." end
        if type(ContainerFrame_AllowedToOpenBags) == "function" then
            local ok, allowed = pcall(ContainerFrame_AllowedToOpenBags)
            if not ok or not boolean(allowed) or not allowed then return false, "Bags are temporarily unavailable." end
        end
    end
    local rules = type(Enum) == "table" and Enum.GameRule
    local rule = type(rules) == "table" and rules[entry.rule]
    if rule and type(C_GameRules) == "table" and type(C_GameRules.IsGameRuleActive) == "function" then
        local ok, disabled = pcall(C_GameRules.IsGameRuleActive, rule)
        if not ok or not boolean(disabled) or disabled then return false, "Unavailable in this game mode." end
    end
    local enabled, read = call(_G[entry.button], "IsEnabled")
    if read and enabled == false and entry.id ~= "game" then
        return false, combat() and "Blizzard has disabled this button during combat." or "This feature is not available yet."
    end
    if not object(_G[entry.button]) or type(RegisterStateDriver) ~= "function" or (self.nativeProxyFailed and not combatReady) then
        return false, "Use the original " .. entry.title .. " control to open this window."
    end
    return true
end

-- Window launchers can reach protected functions or native secret values.
-- Never call their Lua toggle functions, including a pcall/securecall fallback.
-- Forward the player's hardware click through the supported secure action.
local function nativeClickRect(row)
    if not object(row) or row:IsVisible() ~= true then return end
    local ok, left, bottom, width, height = pcall(row.GetRect, row)
    if not ok then return end
    local rowScale, parentScale = row:GetEffectiveScale(), UIParent:GetEffectiveScale()
    if not finite(rowScale) or not finite(parentScale) or parentScale <= 0 then return end
    local scale = rowScale/parentScale
    local values = { left, bottom, width, height, scale }
    for i = 1, 5 do
        local value = values[i]
        if not finite(value) then return end
    end
    if width <= 0 or height <= 0 or scale <= 0 then return end
    local rect = { left*scale, bottom*scale, width*scale, height*scale }
    for i = 1, 4 do if not finite(rect[i]) then return end end
    return rect
end
Game.NativeClickRect = nativeClickRect

local function framePoints(frame)
    local result = {}
    for i = 1, frame:GetNumPoints() do result[i] = { frame:GetPoint(i) } end
    return result
end

local function samePoint(left, right)
    if not left or not right then return false end
    for i = 1, 5 do
        if type(left[i]) == "number" and type(right[i]) == "number" then
            if math.abs(left[i]-right[i]) > .01 then return false end
        elseif left[i] ~= right[i] then return false end
    end
    return true
end

function Game:RestoreGameButton()
    local saved = self.gameButtonRestore
    if not saved or combat() then return end
    local target = saved.target
    local ok = pcall(function()
        -- Preserve a layout change made by another owner during the click.
        local points = framePoints(target)
        local ownsPoints = (#points == 0 and saved.cleared) or (#points == 1 and samePoint(points[1], saved.point))
        if math.abs(target:GetWidth()-saved.appliedWidth) <= .01 then
            target:SetWidth(saved.width)
            if math.abs(target:GetWidth()-saved.width) > .01 then error("Native button width was not restored") end
        end
        if math.abs(target:GetHeight()-saved.appliedHeight) <= .01 then
            target:SetHeight(saved.height)
            if math.abs(target:GetHeight()-saved.height) > .01 then error("Native button height was not restored") end
        end
        if ownsPoints then
            target:ClearAllPoints()
            for _, point in ipairs(saved.points) do target:SetPoint(unpack(point)) end
            local restored = framePoints(target)
            if #restored ~= #saved.points then error("Native button anchors were not restored") end
            for i, point in ipairs(saved.points) do
                if not samePoint(restored[i], point) then error("Native button anchor was not restored") end
            end
        end
    end)
    if ok then self.gameButtonRestore = nil end
end

function Game:PrepareGameButton(lease)
    if lease.entry.id ~= "game" then return true end
    local target = lease.target
    local allowed, read = call(target, "CanChangeProtectedState")
    if read and allowed ~= true then return false end
    if self.gameButtonRestore then return false end
    local targetScale, parentScale = target:GetEffectiveScale(), UIParent:GetEffectiveScale()
    if not finite(targetScale) or not finite(parentScale) or parentScale <= 0 then return false end
    local ratio = targetScale/parentScale
    if not finite(ratio) or ratio <= 0 then return false end
    local rect = lease.rect
    local saved = { target = target, width = target:GetWidth(), height = target:GetHeight(), points = framePoints(target),
        appliedWidth = rect[3]/ratio, appliedHeight = rect[4]/ratio,
        point = { "BOTTOMLEFT", UIParent, "BOTTOMLEFT", rect[1]/ratio, rect[2]/ratio } }
    if not finite(saved.width) or not finite(saved.height) or not finite(saved.appliedWidth)
        or not finite(saved.appliedHeight) or not finite(saved.point[4]) or not finite(saved.point[5]) then return false end
    self.gameButtonRestore = saved
    -- Forever's MainMenuMicroButton explicitly checks IsMouseOver. Match its
    -- hit rectangle to this real hardware click for the synchronous native
    -- action, then restore. Parent, handlers, alpha and input stay untouched.
    local ok = pcall(function()
        target:SetSize(saved.appliedWidth, saved.appliedHeight)
        saved.cleared = true
        target:ClearAllPoints(); target:SetPoint(unpack(saved.point))
        local applied = nativeClickRect(target)
        if not applied then error("Native Game Menu button has no usable rectangle") end
        for i = 1, 4 do
            if math.abs(applied[i]-rect[i]) > .01 then error("Native Game Menu button rejected placement") end
        end
    end)
    if not ok then self:RestoreGameButton(); return false end
    return true
end

function Game:ClearNativeClick()
    self:RestoreGameButton()
    local proxy = self.nativeProxy
    self.nativeLease = nil
    if proxy and not combat() then
        proxy:Hide()
        self:ClearNativeAction(proxy)
        proxy:ClearAllPoints()
    end
end

function Game:NativeClickButton()
    if combat() or self.nativeProxyFailed then return end
    if self.nativeProxyReady then return self.nativeProxy end
    local ok, proxy = pcall(CreateFrame, "Button", nil, UIParent, "SecureActionButtonTemplate,SecureHandlerStateTemplate")
    if not ok or not object(proxy) then self.nativeProxyFailed = true; return end
    self.nativeProxy = proxy
    proxy:Hide()
    proxy:RegisterForClicks("AnyUp")
    proxy:SetAttribute("useOnKeyDown", false)
    proxy:SetAttribute("_onstate-menubarcombat", [[
        if newstate == "combat" then
            self:SetAttribute("*type1", nil)
            self:Hide()
        end
    ]])
    -- Only an actual left click over the active row suppresses native menu
    -- dismissal. This never calls the protected button's Click from addon Lua.
    proxy.HandlesGlobalMouseEvent = function(_, button, event)
        local lease = self.nativeLease
        return button == "LeftButton" and event == "GLOBAL_MOUSE_DOWN"
            and lease ~= nil and lease.current() and not combat()
    end
    proxy:SetScript("OnEnter", function()
        local lease = self.nativeLease
        if not lease or not lease.current() then return end
        if lease.widget and Host.UI.IsWidgetDragHeld and Host.UI:IsWidgetDragHeld(lease.widget) then return end
        if lease.widget then Host.UI:ShowWidgetTooltip(lease.widget)
        elseif lease.row.OnEnter then lease.row:OnEnter(lease.item) end
    end)
    proxy:SetScript("OnLeave", function()
        local lease = self.nativeLease
        if lease and lease.widget and Host.UI.IsWidgetDragHeld and Host.UI:IsWidgetDragHeld(lease.widget) then return end
        if lease and lease.widget then Host.UI:HideWidgetTooltip(lease.row)
        elseif lease and lease.current() and lease.row.OnLeave then lease.row:OnLeave(lease.item) end
        self:ClearNativeClick()
    end)
    proxy:SetScript("PreClick", function(frame, button)
        if combat() then return end -- The secure state driver owns the combat change.
        local lease = self.nativeLease
        if button == "LeftButton" and lease and lease.widget and (lease.widget._menubarDragClick or (Host.UI.DragModifierDown and Host.UI:DragModifierDown())) then
            lease.dragClick = true
            frame:SetAttribute("*type1", nil)
            return
        end
        if lease and lease.widget and (button ~= "LeftButton" or (type(IsShiftKeyDown) == "function" and IsShiftKeyDown())) then
            lease.interfaceClick = true
            frame:SetAttribute("*type1", nil)
            return
        end
        local rect = lease and nativeClickRect(lease.row)
        local valid = lease and lease.current() and self:Availability(lease.entry) and lease.target == _G[lease.entry.button] and rect ~= nil
        if valid then
            for i = 1, 4 do if math.abs(rect[i]-lease.rect[i]) > .01 then valid = false; break end end
        end
        if valid and lease.entry == bagsAction then
            frame:SetAttribute("*macrotext1", self:BagCommands(true))
        end
        if valid then valid = self:PrepareGameButton(lease) end
        if not valid then frame:SetAttribute("*type1", nil) end
    end)
    proxy:SetScript("PostClick", function(_, button)
        if combat() then return end
        local lease = self.nativeLease
        if lease and lease.widget then
            local valid, widget, interface = lease.current(), lease.widget, lease.interfaceClick
            local dragged = button == "LeftButton" and (lease.dragClick or widget._menubarDragClick)
            self:ClearNativeClick()
            Host.UI:HideWidgetTooltip(widget.frame)
            if valid and interface and not dragged then
                if button == "RightButton" then Host.UI:OpenWidget(widget.id)
                elseif button == "LeftButton" then Host.UI:WidgetMenu(widget.frame, widget.instance) end
            end
            return
        end
        if button ~= "LeftButton" then return end
        if lease and lease.current() then Host.UI:CloseBarMenu() end
        self:ClearNativeClick()
    end)
    proxy:RegisterEvent("PLAYER_REGEN_ENABLED")
    proxy:SetScript("OnEvent", function() self:ClearNativeClick() end)
    if Host.UI.BindWidgetDragSource then
        Host.UI:BindWidgetDragSource(proxy, function() return self.nativeLease and self.nativeLease.widget end, true)
    end
    local registered, result = pcall(RegisterStateDriver, proxy, "menubarcombat", "[combat] combat; idle")
    if not registered or result == false then self.nativeProxyFailed = true; return end
    self.nativeProxyReady = true
    return proxy
end

function Game:ArmNativeClick(row, item, current, token, entry, widget)
    self:ClearNativeClick()
    if not current() or combat() then return end
    local available = self:Availability(entry)
    if not available then return end
    local proxy = self:NativeClickButton()
    if not proxy then return end
    local rect = nativeClickRect(row)
    if not rect then return end
    -- Absolute UIParent coordinates avoid parenting/anchoring a protected child
    -- to a pooled menu row and thereby protecting that menu's layout in combat.
    proxy:SetScale(1)
    proxy:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", rect[1], rect[2])
    proxy:SetSize(rect[3], rect[4])
    proxy:SetFrameStrata(row:GetFrameStrata()); proxy:SetFrameLevel(row:GetFrameLevel()+5)
    self:BindNativeAction(proxy, entry)
    if widget and Host.UI.BindWidgetDragSource then proxy:RegisterForDrag("LeftButton")
    else proxy:RegisterForDrag() end
    self.nativeLease = { row = row, item = item, current = current, token = token, rect = rect, entry = entry, target = _G[entry.button], widget = widget }
    proxy:Show()
end

function Game:ApplyIcon(texture, id, profile, ink)
    local column = id == "shop" and shopColumns[self:ShopSymbol(profile)] or columns[id]
    if not column then return false end
    local row = rows[profile.theme]
    local coloured = row == 0 or row == 1
    if not row then row = profile.gameMenuColourIcons == true and 5 or 4; coloured = row == 5 end
    texture:SetTexture(sheet)
    texture:SetTexCoord(column/16, (column+1)/16, row/8, (row+1)/8)
    if coloured and id ~= "shop" then texture:SetVertexColor(1, 1, 1, 1)
    else texture:SetVertexColor(unpack(ink or profile.textColor)) end
    return true
end

local function notified(entry)
    if entry.id == "talents" and not talentAccess() then return false end
    local value, ok = call(_G[entry.button], "HasNotification")
    if ok and boolean(value) and value then return true end
    if entry.id == "talents" and type(C_ClassTalents) == "table" and type(C_ClassTalents.HasUnspentTalentPoints) == "function" then
        local success, unspent = pcall(C_ClassTalents.HasUnspentTalentPoints)
        return success and public(unspent) and unspent == true
    end
    return false
end
Game.HasNotification = notified

function Game:StyleNotification(mark, pooled)
    local theme = Host:GetProfile().theme
    local light = theme == "system7" or theme == "macos8" or theme == "macosx"
    local style = light and "led" or "amber"
    if not pooled and mark.menubarNoticeStyle == style then return end
    mark.menubarNoticeStyle = style
    if light then
        mark:SetTexture("Interface\\AddOns\\Menubar\\Media\\GameMenu\\notification-led.tga")
        mark:SetTexCoord(0, 1, 0, 1)
        mark:SetSize(6, 6)
    else
        mark:SetColorTexture(1, .65, .12, 1)
        mark:SetSize(3, 3)
    end
    mark:SetVertexColor(1, 1, 1, 1)
end

function Game:UpdateBadge()
    local attention = false
    for _, entry in ipairs(actions) do
        if notified(entry) then attention = true; break end
    end
    for _, bar in pairs(Host.bars) do
        local owner = bar.menu
        if owner then
            if not owner.gameMenuBadge then
                owner.gameMenuBadge = owner:CreateTexture(nil, "OVERLAY")
                owner.gameMenuBadge:SetPoint("TOPRIGHT", owner, "TOPRIGHT", -1, -1)
            end
            self:StyleNotification(owner.gameMenuBadge)
            if owner.gameMenuBadge:IsShown() ~= attention then owner.gameMenuBadge:SetShown(attention) end
        end
    end
end

function Game:Tick(delta)
    if self.gameButtonRestore then self:RestoreGameButton() end
    if self.nativeLease and not self.nativeLease.current() then self:ClearNativeClick() end
    self.badgeElapsed = (self.badgeElapsed or 0)+delta
    if self.badgeElapsed >= .5 then
        self.badgeElapsed = 0
        self:UpdateBadge()
        self:UpdateAlerts()
    end
end

local function eyeState()
    local source = object(QueueStatusButton) and QueueStatusButton.Eye
    local shown = call(QueueStatusButton, "IsShown")
    local static, ok = call(source, "IsStaticMode")
    if shown ~= true or not ok or static ~= false then return "static" end
    local animation = source.currAnim
    if public(animation) and (animation == "FOUND_INIT" or animation == "FOUND_LOOP") then return "found" end
    return "searching"
end
Game.EyeState = eyeState

function Game:ConfigureEye(eye)
    if not object(eye) or type(eye.StopAnimating) ~= "function" or type(eye.SetStaticMode) ~= "function" then return false end
    if type(eye.currActiveAnims) == "table" then eye:StopAnimating() end
    eye.currAnim, eye.currActiveAnims, eye.angerVal, eye.hideTextureOnAnim = "NONE", {}, 0, true
    eye:SetScript("OnUpdate", LFGEyeTemplateMixin.OnUpdate)
    eye:SetScript("OnHide", function(frame) frame:StopAnimating() end)
    eye:SetStaticMode(true)
    eye:EnableMouse(false)
    return true
end

function Game:AttachEye(row, leases)
    -- AttachTemplate keeps the template's native animation scripts. Its pool
    -- does not reset arbitrary template state: initialize every lease explicitly.
    if type(row.AttachTemplate) ~= "function" or type(LFGEyeTemplateMixin) ~= "table" then return end
    local attached, eye = pcall(row.AttachTemplate, row, "LFGEyeTemplate")
    if not attached then return end
    if not self:ConfigureEye(eye) then return end
    eye:SetSize(45, 45); eye:SetScale(16/45)
    -- SetPoint offsets are in the eye's scaled units: 45 * (16/45) = 16 UI units.
    eye:ClearAllPoints(); eye:SetPoint("CENTER", row, "LEFT", 45, 0)
    eye:EnableMouse(false)
    local lease = {}
    eye.menubarMenuLease = lease
    if leases then leases[eye] = lease end
    local function layers(frame, level)
        frame:SetFrameStrata(row:GetFrameStrata()); frame:SetFrameLevel(level)
        if type(frame.GetChildren) == "function" then
            for _, child in ipairs({ frame:GetChildren() }) do layers(child, level+1) end
        end
    end
    layers(eye, row:GetFrameLevel()+1)
    eye:Show()
    local previous
    return function()
        local state = eyeState()
        if state == previous then return end
        previous = state
        eye:StopAnimating(); eye:SetStaticMode(state == "static")
        if state == "found" then eye:StartFoundAnimationInit()
        elseif state == "searching" then eye:StartInitialAnimation()
        elseif eye.texture then eye.texture:Show() end
    end
end

function Game:Shortcut(entry)
    if not entry.binding or type(GetBindingKey) ~= "function" then return "" end
    local ok, key = pcall(GetBindingKey, entry.binding)
    if not ok or not public(key) or type(key) ~= "string" then return "" end
    if type(GetBindingText) == "function" then
        local read, text = pcall(GetBindingText, key)
        if read and public(text) and type(text) == "string" then return text end
    end
    return key
end

local function clearRowPresentation(frame)
    frame.menubarGameMenuEntry, frame.menubarGameMenuIcon, frame.menubarGameMenuTint = nil, nil, nil
    frame.menubarGameMenuBinding, frame.menubarGameMenuPadding = nil, nil
end

function Game:Populate(root, current, wrap)
    local eyeLeases, menuFrame, clickToken = {}, nil, {}
    root:AddMenuAcquiredCallback(function(frame) menuFrame = menuFrame or frame end)
    root:AddMenuReleasedCallback(function(frame)
        if frame ~= menuFrame then return end
        if self.nativeLease and self.nativeLease.token == clickToken then self:ClearNativeClick() end
        for eye, lease in pairs(eyeLeases) do
            if eye.menubarMenuLease == lease then
                eye:StopAnimating(); eye:Hide(); eye.menubarMenuLease = nil
            end
        end
        menuFrame = nil
    end)
    root:CreateTitle("World of Warcraft")
    for _, entry in ipairs(actions) do
        local action = entry
        local item = root:CreateButton(action.title, wrap(current, function()
            local available, reason = self:Availability(action)
            if not available then Host.Print(reason); return end
            -- Programmatic menu responses cannot synthesize hardware input.
            Host.Print("Open " .. action.title .. " with a mouse click or its original game control.")
        end))
        item:SetEnabled(function()
            local available = self:Availability(action)
            return current() and available
        end)
        item:SetOnEnter(function(frame) self:ArmNativeClick(frame, item, current, clickToken, action) end)
        item:AddResetter(function(frame)
            if frame.menubarGameMenuEntry ~= item then return end
            if self.nativeLease and self.nativeLease.row == frame and self.nativeLease.token == clickToken then self:ClearNativeClick() end
            clearRowPresentation(frame)
        end)
        item:AddInitializer(function(frame)
            if self.nativeLease and self.nativeLease.row == frame then self:ClearNativeClick() end
            clearRowPresentation(frame)
            frame.menubarGameMenuEntry = item
            local label = frame.fontString
            if not label then return end
            local key = self:Shortcut(action)
            local binding = frame:AttachFontString()
            binding:SetFontObject("GameFontDisableSmall"); binding:SetText(key)
            -- Attached FontStrings start as 150-wide, left-aligned rectangles.
            -- Anchor the measured text box, not that compositor default.
            local keyWidth = math.ceil(binding:GetUnboundedStringWidth())
            binding:SetSize(math.max(1, keyWidth), math.max(1, math.ceil(binding:GetStringHeight())))
            binding:SetJustifyH("RIGHT"); binding:SetJustifyV("MIDDLE")
            binding:SetShown(key ~= "")
            binding:SetPoint("RIGHT", frame, "RIGHT", -8, 0)
            frame.menubarGameMenuBinding = binding
            local bindingWidth = key ~= "" and keyWidth+12 or 0
            frame.menubarGameMenuPadding = 40+bindingWidth
            label:ClearAllPoints(); label:SetPoint("LEFT", frame, "LEFT", 30, 0)
            local refreshEye
            if action.id == "group" then
                refreshEye = self:AttachEye(frame, eyeLeases)
                if not refreshEye then
                    local texture = frame:AttachTexture()
                    texture:SetAtlas("groupfinder-eye-single")
                    texture:SetSize(16, 16); texture:SetPoint("LEFT", frame, "LEFT", 8, 0)
                end
            else
                local texture = frame:AttachTexture()
                texture:SetSize(16, 16); texture:SetPoint("LEFT", frame, "LEFT", 8, 0)
                local profile = Host:GetProfile()
                local popup = MenubarSkins.Popup
                local ink = popup and popup.DefaultTextColor(profile) or profile.textColor
                self:ApplyIcon(texture, action.id, profile, ink)
                frame.menubarGameMenuIcon = texture
                local family = rows[profile.theme]
                frame.menubarGameMenuTint = action.id == "shop" or (family and family >= 2) or (not family and not profile.gameMenuColourIcons)
            end
            local dot = frame:AttachTexture()
            self:StyleNotification(dot, true) -- Managed textures can retain fields across native resets.
            dot:SetPoint("TOPLEFT", frame, "LEFT", 22, 7)
            local previousAvailable
            local function update()
                if not current() or frame.menubarGameMenuEntry ~= item then return end
                local available = self:Availability(action)
                if available ~= previousAvailable then
                    previousAvailable = available
                    frame:SetEnabled(available)
                    if frame.menubarGameMenuIcon then frame.menubarGameMenuIcon:SetAlpha(available and 1 or .45) end
                    local popup = MenubarSkins.Popup
                    if popup and popup.RefreshMenuRow and frame.menubarMenuStyle then popup.RefreshMenuRow(frame, item) end
                end
                dot:SetShown(notified(action))
                if refreshEye then refreshEye() end
            end
            update()
            -- Compositor-owned ticker is cancelled automatically on release,
            -- including scrolling/reinitializing an already-open menu.
            frame:NewTicker(.2, update)
            return math.ceil(label:GetStringWidth()+frame.menubarGameMenuPadding), math.max(22, label:GetHeight())
        end)
    end
end

-- Alpha masking keeps native OnShow/OnHide registrations and hotkeys alive.
-- Only the micro menu is masked: bag buttons and the independent queue-status
-- controls are never moved, hidden or restyled.
local function visibleCore()
    if not Host.ready then return false end
    for name, bar in pairs(Host.bars) do
        if Host:HasCoreMenu(name) and bar:IsVisible() then return true end
    end
    return false
end

local function maskInput(masks, target)
    local enabled, read = call(target, "IsMouseEnabled")
    if not read or not boolean(enabled) then return false end
    local saved = masks[target] or {}
    masks[target] = saved
    if saved.mouse == nil or enabled then saved.mouse = enabled end
    if not enabled then return true end
    if not write(target, "EnableMouse", false) then return false end
    enabled, read = call(target, "IsMouseEnabled")
    return read and enabled == false
end

local function maskAlpha(masks, target)
    local value, read = call(target, "GetAlpha")
    if not read or not alpha(value) then return false end
    local saved = masks[target] or {}
    masks[target] = saved
    if saved.alpha == nil or value ~= 0 then saved.alpha = value end
    if value == 0 then return true end
    if not write(target, "SetAlpha", 0) then return false end
    value, read = call(target, "GetAlpha")
    return read and value == 0
end

local function restoreMasks(masks)
    local complete = true
    for target, saved in pairs(masks) do
        local restored = true
        if saved.alpha ~= nil then
            local value, ok = call(target, "GetAlpha")
            if not ok or not alpha(value) then restored = false
            elseif value == 0 and saved.alpha ~= 0 then
                restored = write(target, "SetAlpha", saved.alpha)
                value, ok = call(target, "GetAlpha")
                restored = restored and ok and value == saved.alpha
            end
        end
        if saved.mouse ~= nil then
            local value, ok = call(target, "IsMouseEnabled")
            if not ok or not boolean(value) then restored = false
            elseif value == false and saved.mouse then
                restored = write(target, "EnableMouse", true) and restored
                value, ok = call(target, "IsMouseEnabled")
                restored = restored and ok and value == true
            end
        end
        if restored then masks[target] = nil else complete = false end
    end
    return complete
end

function Game:Restore()
    return restoreMasks(self.masks)
end

-- Forever's alert switch rewrites shared pulse state read by PlayerSpellsFrame
-- before it updates action bar grids. Leave that state and all close callbacks
-- to Blizzard. Only mask the rendered MicroButtons HelpTip and its close button.
local tips, observed = {}, {}
local function releaseTip(frame)
    if tips[frame] and restoreMasks(tips[frame]) then tips[frame] = nil end
end

local function microTip(frame)
    if not object(frame) or not object(frame.info) then return false end
    local system = frame.info.system
    if not public(system) or system ~= "MicroButtons" then return false end
    local shown, read = call(frame, "IsShown")
    return read and shown == true
end

local function maskTip(frame)
    if not object(frame.CloseButton) then return end
    if combat() then
        local allowed, read = call(frame, "CanChangeProtectedState")
        if not read or allowed ~= true then return end
    end
    -- These frames are pooled. Secure an immediate restore on native dismissal
    -- before borrowing one, even if another system reuses it in the same tick.
    if observed[frame] == nil then
        observed[frame] = write(frame, "HookScript", "OnHide", releaseTip)
    end
    if not observed[frame] then return end
    local masks = tips[frame] or {}
    tips[frame] = masks
    if not maskInput(masks, frame) or not maskInput(masks, frame.CloseButton)
        or not maskAlpha(masks, frame) then releaseTip(frame) end
end

local function syncTips(wanted)
    for frame in pairs(tips) do
        if not wanted or not microTip(frame) then releaseTip(frame) end
    end
    if not wanted or not object(HelpTip) then return end
    local pool = HelpTip.framePool
    if not object(pool) or type(pool.EnumerateActive) ~= "function" then return end
    for frame in pool:EnumerateActive() do
        if microTip(frame) then maskTip(frame) end
    end
end

local function updateTips()
    local ok, reason = pcall(syncTips, Game.alertsSuppressed)
    if ok then Game.alertsFailure = nil; return end
    if not public(reason) or type(reason) ~= "string" then reason = "details unavailable" end
    if Game.alertsFailure ~= reason then
        Game.alertsFailure = reason
        Host.Print("Micro-menu callout control failed: " .. reason .. ". It will retry.")
    end
end

function Game:UpdateAlerts()
    local wanted = Host.ready and ((Host:GetProfile().hideMicroMenu == true and visibleCore()) or next(self.masks) ~= nil)
    if not wanted and Host.ready then
        for _, widget in pairs(Host.runtime) do
            if widget.gameMenuAction and widget.gameMenuAction.id == "talents" and not widget.failed
                and Host:IsCurrentWidget(widget) and widget.frame:IsVisible() then wanted = true; break end
        end
    end
    self.alertsSuppressed = wanted == true
    if not wanted and not next(tips) then return end
    -- Catch level-up popups before the first paint. The existing pulse also
    -- handles late loading, failed post-hook registration and pending restores.
    if wanted and object(HelpTip) and self.alertsObserved ~= HelpTip
        and type(HelpTip.Show) == "function" and type(hooksecurefunc) == "function" then
        self.alertsObserved = HelpTip
        pcall(hooksecurefunc, HelpTip, "Show", function()
            if Game.alertsSuppressed or next(tips) then updateTips() end
        end)
    end
    updateTips()
end

function Game:UpdateNative()
    local visible = visibleCore()
    self:UpdateBadge()
    local wanted = Host.ready and Host:GetProfile().hideMicroMenu == true and visible
    if not wanted and not next(self.masks) then
        self.status = nil
        if self.monitor then self.monitor:Hide() end
        return
    end
    self:Monitor()
    if combat() then self.status = "Micro-menu visibility will update after combat."; return end
    if not wanted then
        self.status = self:Restore() and nil or "The Blizzard micro menu could not be fully restored yet."
        if not next(self.masks) then self.monitor:Hide() end
        return
    end
    local target = MicroMenu
    if not object(target) then self.status = "Blizzard's micro menu is not available yet."; return end
    if type(target.GetChildren) ~= "function" then self.status = "Blizzard's micro menu cannot be hidden safely."; return end
    local collected, children = pcall(function() return { target:GetChildren() } end)
    if not collected then self.status = "Blizzard's micro menu cannot be hidden safely."; return end
    local ok = maskAlpha(self.masks, target)
    children[#children+1] = target
    for _, child in ipairs(children) do
        ok = maskInput(self.masks, child) and ok
    end
    if not ok then
        self:Restore()
        self.status = "Blizzard's micro menu cannot be hidden safely."
    else self.status = nil end
end

function Game:Monitor()
    if not self.monitor then
        local frame = CreateFrame("Frame")
        self.monitor = frame
        local elapsed = 0
        frame:SetScript("OnEvent", function() self:UpdateNative() end)
        frame:SetScript("OnUpdate", function(_, delta)
            elapsed = elapsed+delta
            if elapsed >= .5 then elapsed = 0; self:UpdateNative() end
        end)
        for _, event in ipairs({ "ADDON_LOADED", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED" }) do
            frame:RegisterEvent(event)
        end
    end
    self.monitor:Show()
end

-- Original title-bar movement for native windows opened from widgets.
-- Blizzard retains panel registration, scripts, tabs and secure opening. The
-- Forever templates/panel manager were inspected at wow-ui-source e52e9b10.
local Host = Menubar
local Windows = { records = {} }
Host.GameWindows = Windows

local destinations = {
    { name = "CharacterFrame" },
    { name = "PlayerSpellsFrame" }, -- Spellbook and Talents share one window.
    { name = "ProfessionsFrame" },
    { name = "LegacySystemFrame" },
    { name = "WorldMapFrame", map = true },
    { name = "CommunitiesFrame" },
    { name = "FriendsFrame" }, -- Social
    { name = "SettingsPanel" }, -- Widget settings
    { name = "LFGParentFrame" },
    { name = "PVEFrame" }, -- Alternate group finder
    { name = "CollectionsJournal" },
    { name = "CatalogShopFrame" },
    { name = "StoreFrame" }, -- Client's alternative shop implementation.
    { name = "HelpFrame", left = 12 },
    { name = "GameMenuFrame", menu = true },
}
-- Forever 71619 ContainerFrame.xml includes the reagent bag and keyring.
local bags = { { name = "ContainerFrameCombinedBags", bag = true } }
for i = 1, 7 do bags[#bags+1] = { name = "ContainerFrame" .. i, bag = true } end
local bagGroup = { destination = { name = "ContainerFrameContainer" } }
local function combat() return type(InCombatLockdown) == "function" and InCombatLockdown() end
local function public(value)
    return (type(issecretvalue) ~= "function" or not issecretvalue(value))
        and (type(canaccessvalue) ~= "function" or canaccessvalue(value))
end
local function number(value)
    return public(value) and type(value) == "number" and value == value and math.abs(value) < math.huge
end
local function object(value)
    return public(value) and (type(value) == "table" or type(value) == "userdata")
end
local function accessible(frame)
    if not object(frame) then return false end
    if not frame.IsForbidden then return true end
    local ok, forbidden = pcall(frame.IsForbidden, frame)
    return ok and public(forbidden) and forbidden == false
end
local function current(record)
    return Host.ready and _G[record.destination.name] == record.frame and accessible(record.frame)
end
-- Forever 71619 exposes these as potentially secret booleans. A missing
-- answer is never permission to move a Blizzard window during lockdown.
local function confirmed(frame, method, expected)
    if type(frame[method]) ~= "function" then return false end
    local ok, value = pcall(frame[method], frame)
    return ok and public(value) and value == expected
end
local function canRestoreInCombat(frame)
    return confirmed(frame, "CanChangeProtectedState", true)
        and confirmed(frame, "IsProtected", false) and confirmed(frame, "IsAnchoringRestricted", false)
end
local function hasDrag(frame, movable)
    return accessible(frame) and type(frame.GetScript) == "function"
        and (frame:GetScript("OnDragStart") or (movable and frame:GetScript("OnMouseDown")))
end
local function titleMover(parent, own, title)
    if not accessible(parent) or type(parent.GetChildren) ~= "function" then return false end
    for _, child in ipairs({parent:GetChildren()}) do
        if accessible(child) and child ~= own and child:IsShown() and child:IsMouseEnabled()
            and hasDrag(child, title) then
            -- Anonymous addon handles can be children of the title or cover
            -- the top of the root. Ignore draggable content such as slots.
            if title then return true end
            local point, relative, edge, _, y = child:GetPoint(1)
            if public(relative) and relative == parent and public(point) and public(edge)
                and type(point) == "string" and point:match("^TOP")
                and type(edge) == "string" and edge:match("^TOP") and number(y) and math.abs(y) <= 24 then
                return true
            end
        end
    end
    return false
end
local dragKeys = { "TitleContainer", "TitleBar", "Header", "DragBar", "DragArea", "DragHandle", "Mover", "BorderFrame" }
local function nativeDragging(frame, own)
    if type(frame.IsUserPlaced) == "function" then
        local placed = frame:IsUserPlaced()
        if not public(placed) or placed then return true end
    end
    local movable = type(frame.IsMovable) == "function" and frame:IsMovable()
    if hasDrag(frame, movable) or titleMover(frame, own, false) then return true end
    for _, key in ipairs(dragKeys) do
        local child = frame[key]
        if accessible(child) then
            if hasDrag(child, true) or hasDrag(child.TitleContainer, true)
                or titleMover(child, own, key ~= "BorderFrame") or titleMover(child.TitleContainer, own, true) then return true end
        end
    end
    return false
end
local function geometry(frame)
    local scale, parentScale = frame:GetEffectiveScale(), UIParent:GetEffectiveScale()
    local width, height = UIParent:GetWidth(), UIParent:GetHeight()
    local fw, fh = frame:GetWidth(), frame:GetHeight()
    if not number(scale) or scale <= 0 or not number(parentScale) or parentScale <= 0
        or not number(width) or width <= 0 or not number(height) or height <= 0
        or not number(fw) or fw <= 0 or not number(fh) or fh <= 0 then return end
    local ratio = scale / parentScale
    fw, fh = fw * ratio, fh * ratio
    if number(ratio) and ratio > 0 and number(fw) and fw > 0 and number(fh) and fh > 0 then
        return width, height, ratio, fw, fh
    end
end
local function movable(record)
    if not current(record) then return false end
    if record.destination.bag and not bagGroup.root then return false end
    if nativeDragging(record.frame, record.handle) then return false end
    local frame = record.frame
    if record.destination.map then
        -- Full-screen map placement belongs to Blizzard's maximize flow.
        if type(frame.IsMaximized) ~= "function" or frame:IsMaximized() ~= false then return false end
    end
    return true
end

function Windows:Storage(create)
    if not Host.ready or not Host.db or not Host.characterKey then return end
    local character = MenubarModel.GetCharacter(Host.db, Host.characterKey)
    if character.windowPositions == nil and create then character.windowPositions = {} end
    if type(character.windowPositions) == "table" then return character.windowPositions end
end

local function validPosition(position)
    return type(position) == "table" and number(position.x) and number(position.y)
        and math.abs(position.x) <= 100 and math.abs(position.y) <= 100
end

local function otherBagMover()
    -- For the Hoard manages separate bags as well as the combined backpack.
    -- Its handles can be hidden while it still owns placement.
    if type(ForTheHoardDB) == "table" and type(ForTheHoardDB.movement) == "table" then
        return ForTheHoardDB.movement.enabled ~= false
    end
    return C_AddOns and type(C_AddOns.IsAddOnLoaded) == "function" and C_AddOns.IsAddOnLoaded("ForTheHoard")
end

-- Blizzard anchors each subsequent bag to another bag. Move only the first
-- anchor, preserving that chain, storage order, item layout and native scale.
-- The root changes when opening bags in a different order or switching mode.
function Windows:BagRoot(locked)
    if otherBagMover() then return end
    local root, left, top, right, bottom
    for _, destination in ipairs(bags) do
        local frame = _G[destination.name]
        if accessible(frame) and frame:IsShown() then
            if locked and not canRestoreInCombat(frame) then return end
            local record = self.records[frame]
            if not record or not record.ready or nativeDragging(frame, record.handle)
                or frame:GetNumPoints() ~= 1 then return end
            local point, relative, edge, x, y = frame:GetPoint(1)
            if not public(point) or not public(relative) or not public(edge) or not number(x) or not number(y) then return end
            local _, _, ratio = geometry(frame)
            local l, t = frame:GetLeft(), frame:GetTop()
            if not ratio or not number(l) or not number(t) then return end
            left = math.min(left or math.huge, l * ratio)
            top = math.max(top or -math.huge, t * ratio)
            if not root then
                if point == "BOTTOMRIGHT" and relative == frame:GetParent() and edge == "BOTTOMRIGHT" then
                    record.originalPoints = { { point, relative, edge, x, y } }
                    record.applied = nil
                elseif not (record.applied and point == "CENTER" and relative == UIParent and edge == "BOTTOMLEFT"
                    and math.abs(x - record.appliedX) < .01 and math.abs(y - record.appliedY) < .01) then
                    return
                end
                root = record
                local r, b = frame:GetRight(), frame:GetBottom()
                if not number(r) or not number(b) then return end
                right, bottom = r * ratio, b * ratio
            else
                local sibling = self.records[relative]
                if point ~= "BOTTOMRIGHT" or not sibling or not sibling.destination.bag
                    or not relative:IsShown() or (edge ~= "TOPRIGHT" and edge ~= "BOTTOMLEFT") then return end
            end
        end
    end
    if root then
        bagGroup.width, bagGroup.height = right - left, top - bottom
        if number(bagGroup.width) and number(bagGroup.height) and bagGroup.width > 0 and bagGroup.height > 0 then return root end
    end
end

function Windows:SavePosition(record, x, y)
    record.position = record.position or {}
    record.position.x, record.position.y = x, y
    local saved = self:Storage(true)
    if saved then
        local key = record.destination.name
        if type(saved[key]) ~= "table" then saved[key] = {} end
        saved[key].x, saved[key].y = x, y
    end
end

function Windows:ResetPositions()
    -- Cancel first so a retained mouse callback cannot repopulate the save.
    for _, record in pairs(self.records) do self:EndDrag(record); record.position = nil end
    bagGroup.position = nil
    local saved = self:Storage(false)
    if saved then for key in pairs(saved) do saved[key] = nil end end
    -- A live reset uses native panel placement; non-panel windows return to
    -- their original session anchors. Protected writes wait for combat to end.
    self.resetPending = true
    self:Queue()
end

function Windows:Guard(record, operation, callback)
    local ok, message = pcall(callback)
    record.failures = record.failures or {}
    if ok then record.failures[operation] = nil
    elseif record.failures[operation] ~= tostring(message) then
        record.failures[operation] = tostring(message)
        if type(geterrorhandler) == "function" then
            pcall(geterrorhandler(), "Menubar window movement (" .. record.destination.name .. ", " .. operation .. "): " .. tostring(message))
        end
    end
    return ok
end

function Windows:EndDrag(record)
    record.drag = nil
    if record.handle then record.handle:SetScript("OnUpdate", nil) end
end

function Windows:Place(record, x, y)
    if not current(record) or not record.frame:IsShown() then return end
    local frame = record.frame
    local locked = combat()
    if locked and not canRestoreInCombat(frame) then return end
    local width, height, ratio, fw, fh = geometry(frame)
    if not width or not number(x) or not number(y) then return end
    -- Keep the entire window on screen when it fits. For an oversized window,
    -- keep its title bar accessible instead of hiding it above the screen.
    local bag = record.destination.bag
    if bag then
        -- Bag positions use the lower right corner so opening more bags
        -- grows the group up and left without shifting the first window.
        x = math.min(width, math.max(bagGroup.width, x)) - fw / 2
        y = math.min(height - bagGroup.height, math.max(0, y)) + fh / 2
    else
        x = math.max(fw / 2, math.min(width - fw / 2, x))
        y = fh > height and height - fh / 2 or math.max(fh / 2, math.min(height - fh / 2, y))
    end
    local px, py = x / ratio, y / ratio
    if not number(px) or not number(py) then return end
    local point, relative, relativePoint, oldX, oldY = frame:GetPoint(1)
    if locked and (frame:GetNumPoints() ~= 1 or not public(point) or not public(relative)
        or not public(relativePoint) or not number(oldX) or not number(oldY)) then return end
    if frame:GetNumPoints() ~= 1 or point ~= "CENTER" or relative ~= UIParent or relativePoint ~= "BOTTOMLEFT"
        or not number(oldX) or not number(oldY) or math.abs(oldX-px) > .01 or math.abs(oldY-py) > .01 then
        local before = {}
        for index = 1, frame:GetNumPoints() do before[index] = { frame:GetPoint(index) } end
        -- A load-on-demand panel can open before its drag handle is installed.
        record.originalPoints = record.originalPoints or before
        frame:ClearAllPoints()
        local ok, message = pcall(frame.SetPoint, frame, "CENTER", UIParent, "BOTTOMLEFT", px, py)
        if not ok then
            -- Preserve a usable window after a partially rejected placement.
            pcall(function()
                frame:ClearAllPoints()
                for _, anchor in ipairs(before) do frame:SetPoint(unpack(anchor)) end
            end)
            error(message, 0)
        end
    end
    record.applied, record.appliedX, record.appliedY = true, px, py
    record.keepNative = nil
    if bag then return (x + fw / 2) / width, (y - fh / 2) / height end
    return x / width, y / height
end

function Windows:BeginDrag(record, button)
    if button ~= "LeftButton" or combat() or not record.frame:IsVisible() then return end
    if not movable(record) then record.handle:Hide(); return end
    local target = record
    if record.destination.bag then
        target = self:BagRoot()
        if not target or target ~= bagGroup.root then self:Queue(); return end
    end
    local width, height, ratio = geometry(target.frame)
    if not width then return end
    local cx, cy = GetCursorPosition()
    local x, y = target.frame:GetCenter()
    if record.destination.bag then x, y = target.frame:GetRight(), target.frame:GetBottom() end
    local parentScale = UIParent:GetEffectiveScale()
    if not number(cx) or not number(cy) or not number(x) or not number(y) then return end
    record.drag = { cursorX = cx / parentScale, cursorY = cy / parentScale, x = x * ratio, y = y * ratio }
    record.handle:SetScript("OnUpdate", function()
        local ok = self:Guard(record, "drag", function()
            if combat() or not record.frame:IsVisible() or not movable(record)
                or (target ~= record and not movable(target))
                or (record.destination.bag and (target ~= bagGroup.root or otherBagMover() or not target.frame:IsShown())) then
                self:EndDrag(record); self:Queue(); return
            end
            if type(IsMouseButtonDown) == "function" then
                local read, down = pcall(IsMouseButtonDown, "LeftButton")
                if read and public(down) and down == false then self:EndDrag(record); return end
            end
            local drag = record.drag
            local mx, my = GetCursorPosition()
            local scale = UIParent:GetEffectiveScale()
            if not drag or not number(mx) or not number(my) or not number(scale) or scale <= 0 then return end
            local nx, ny = self:Place(target, drag.x + mx / scale - drag.cursorX, drag.y + my / scale - drag.cursorY)
            if nx then self:SavePosition(record.destination.bag and bagGroup or record, nx, ny) end
        end)
        if not ok then self:EndDrag(record) end
    end)
end

function Windows:Queue()
    if not self.monitor or self.queued or not next(self.records) then return end
    self.queued = true
    self.monitor:SetScript("OnUpdate", function()
        self.monitor:SetScript("OnUpdate", nil)
        self.queued = nil
        self:RestorePositions()
    end)
end

function Windows:RestorePositions()
    local locked = combat()
    local resetting = not locked and self.resetPending
    local reflow = false
    if resetting then self.resetPending = nil end
    if self.bagHook then
        bagGroup.root = nil
        if not locked or bagGroup.position then
            self:Guard(bagGroup, "layout", function() bagGroup.root = self:BagRoot(locked) end)
        end
    end
    for _, record in pairs(self.records) do
        local ok = self:Guard(record, "restore", function()
            local bag = record.destination.bag
            local position = bag and bagGroup.position or record.position
            if locked then
                -- Only restore saved anchors. Handle setup, dragging and resets
                -- stay out of combat. If blocked, leave this opening alone even
                -- across later layout passes until the player closes or moves it.
                if not position or not current(record) or not record.frame:IsShown() then return end
                record.keepNative = true
                if (bag and record ~= bagGroup.root) or not canRestoreInCombat(record.frame)
                    or not movable(record) then return end
            elseif not record.ready then
                return
            elseif (bag and not record.frame:IsShown()) or not movable(record) then
                self:EndDrag(record)
                record.handle:Hide()
                return
            else
                record.handle:Show()
                if bag and record ~= bagGroup.root then return end
                if record.keepNative and not resetting then return end
            end
            if resetting and record.applied and record.originalPoints then
                record.frame:ClearAllPoints()
                for _, anchor in ipairs(record.originalPoints) do record.frame:SetPoint(unpack(anchor)) end
                record.applied = nil
                if UIPanelWindows and UIPanelWindows[record.destination.name] then reflow = true end
            end
            if position and not record.drag and record.frame:IsShown() then
                local width, height = geometry(record.frame)
                if width then self:Place(record, position.x * width, position.y * height) end
            end
        end)
        if not ok and not locked and record.handle then self:EndDrag(record); record.handle:Hide() end
    end
    if reflow and type(UpdateUIPanelPositions) == "function" then UpdateUIPanelPositions() end
end

function Windows:Attach(destination, frame, locked)
    local record = self.records[frame]
    if not record then
        if not accessible(frame) then return end
        record = { frame = frame, destination = destination }
        local saved = self:Storage(false)
        local position = saved and saved[destination.name]
        if not destination.bag and validPosition(position) then record.position = { x = position.x, y = position.y } end
        if locked and not record.position then return end
        self.records[frame] = record
    end
    if locked then return end
    if record.ready or record.hookFailed then return end
    self:Guard(record, "attach", function()
        if nativeDragging(frame, record.handle) then self.records[frame] = nil; return end
        local border = destination.map and frame.BorderFrame or frame
        if not accessible(border) then return end
        local title = destination.menu and frame.Header or border.TitleContainer
        if not accessible(title) then title = border end
        if not record.handle then record.handle = CreateFrame("Button", nil, title) end
        local handle = record.handle
        if not record.originalPoints then
            record.originalPoints = {}
            for index = 1, frame:GetNumPoints() do record.originalPoints[index] = { frame:GetPoint(index) } end
        end
        -- Ignore our extra child in native layout containers (Game Menu).
        handle.ignoreInLayout = true
        handle:EnableMouse(true)
        handle:SetFrameLevel(title:GetFrameLevel() + 1)
        handle:ClearAllPoints()
        if destination.bag then
            -- Leave the portrait, title menu, search box and close button
            -- accessible. Only the upper strip of the title starts a drag.
            handle:SetPoint("TOPLEFT", border, "TOPLEFT", 60, 0)
            handle:SetPoint("TOPRIGHT", border, "TOPRIGHT", -32, 0)
            handle:SetHeight(8)
            handle:Hide()
        elseif destination.menu then
            handle:SetPoint("TOPLEFT", frame, "TOPLEFT", 24, 8)
            handle:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -24, 8)
            handle:SetHeight(30)
        else
            -- Insets leave the portrait, minimize and close buttons untouched.
            handle:SetPoint("TOPLEFT", border, "TOPLEFT", destination.left or 64, -2)
            handle:SetPoint("TOPRIGHT", border, "TOPRIGHT", -80, -2)
            handle:SetHeight(18)
        end
        handle:RegisterForDrag("LeftButton")
        handle:SetScript("OnDragStart", function(_, button) self:Guard(record, "begin", function() self:BeginDrag(record, button) end) end)
        handle:SetScript("OnDragStop", function() self:EndDrag(record) end)
        handle:SetScript("OnMouseUp", function(_, button) if button == "LeftButton" then self:EndDrag(record) end end)
        handle:SetScript("OnHide", function() self:EndDrag(record) end)
        -- Permanent native observers are attempted only once: a failed hook
        -- may already have attached before raising an error.
        record.hookFailed = true
        frame:HookScript("OnShow", function()
            record.keepNative = combat() or nil
            self:Queue()
        end)
        frame:HookScript("OnHide", function() record.keepNative = nil; self:EndDrag(record) end)
        frame:HookScript("OnSizeChanged", function() self:Queue() end)
        if destination.map and type(hooksecurefunc) == "function" then
            hooksecurefunc(frame, "Maximize", function() self:EndDrag(record); self:Queue() end)
            hooksecurefunc(frame, "Minimize", function() self:Queue() end)
        end
        record.hookFailed, record.ready = nil, true
    end)
    if not record.ready and record.handle then record.handle:Hide() end
end

function Windows:Scan()
    if not Host.ready then return end
    local locked = combat()
    for _, destination in ipairs(destinations) do
        local frame = _G[destination.name]
        if accessible(frame) then self:Attach(destination, frame, locked) end
    end
    if locked then self:Queue(); return end
    if type(hooksecurefunc) == "function" and type(UpdateContainerFrameAnchors) == "function" and not otherBagMover() then
        if not self.bagHook then
            self.bagHook = true
            hooksecurefunc("UpdateContainerFrameAnchors", function() self:Queue() end)
            local saved = self:Storage(false)
            local position = saved and saved[bagGroup.destination.name]
            if validPosition(position) then bagGroup.position = { x = position.x, y = position.y } end
        end
        for _, destination in ipairs(bags) do
            local frame = _G[destination.name]
            if accessible(frame) and accessible(frame.TitleContainer) then self:Attach(destination, frame) end
        end
    end
    self:Queue()
end

function Windows:Start()
    if self.monitor then return end
    local monitor = CreateFrame("Frame")
    self.monitor = monitor
    monitor:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_REGEN_DISABLED" then
            -- Movement is our own cursor delta, not native StartMoving. Ending
            -- it needs no writes to a protected native frame during combat.
            for _, record in pairs(self.records) do self:EndDrag(record) end
        else self:Scan() end
    end)
    for _, event in ipairs({ "ADDON_LOADED", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED",
        "PLAYER_REGEN_DISABLED", "DISPLAY_SIZE_CHANGED", "UI_SCALE_CHANGED" }) do monitor:RegisterEvent(event) end
    if type(hooksecurefunc) == "function" and type(UpdateUIPanelPositions) == "function" then
        -- Let native placement complete, then restore only windows the player
        -- actually moved. Never detach a frame from UIPanelWindows or its slots.
        hooksecurefunc("UpdateUIPanelPositions", function() self:Queue() end)
    end
    -- Native panel reflow can bypass the global hook. In particular a panel
    -- loaded during combat has no OnShow observer until lockdown ends.
    if EventRegistry and type(EventRegistry.RegisterCallback) == "function" then
        for _, event in ipairs({ "UIParentPanelManager.ShowUIPanel", "UIParentPanelManager.HideUIPanel" }) do
            EventRegistry:RegisterCallback(event, function() self:Queue() end, self)
        end
    end
    self:Scan()
end

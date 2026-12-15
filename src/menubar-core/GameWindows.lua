-- Original title-bar movement for the native Classic Button destinations.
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
    { name = "LFGParentFrame" },
    { name = "CollectionsJournal" },
    { name = "CatalogShopFrame" },
    { name = "StoreFrame" }, -- Client's alternative shop implementation.
    { name = "HelpFrame", left = 12 },
    { name = "GameMenuFrame", menu = true },
}
local function combat() return type(InCombatLockdown) == "function" and InCombatLockdown() end
local function public(value) return type(issecretvalue) ~= "function" or not issecretvalue(value) end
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
local function hasDrag(frame, movable)
    return accessible(frame) and type(frame.GetScript) == "function"
        and (frame:GetScript("OnDragStart") or (movable and frame:GetScript("OnMouseDown")))
end
local function nativeDragging(frame)
    local movable = type(frame.IsMovable) == "function" and frame:IsMovable()
    if hasDrag(frame, movable) then return true end
    for _, key in ipairs({ "TitleContainer", "Header", "DragBar", "DragArea", "BorderFrame" }) do
        local child = frame[key]
        if hasDrag(child, movable) or (accessible(child) and hasDrag(child.TitleContainer, movable)) then return true end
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
    if not current(record) or record.foreignDrag then return false end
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
    if combat() or not movable(record) or not record.frame:IsShown() then return end
    local frame = record.frame
    local width, height, ratio, fw, fh = geometry(frame)
    if not width or not number(x) or not number(y) then return end
    -- Keep the entire window on screen when it fits. For an oversized window,
    -- keep its title bar accessible instead of hiding it above the screen.
    x = math.max(fw / 2, math.min(width - fw / 2, x))
    y = fh > height and height - fh / 2 or math.max(fh / 2, math.min(height - fh / 2, y))
    local px, py = x / ratio, y / ratio
    local point, relative, relativePoint, oldX, oldY = frame:GetPoint(1)
    if frame:GetNumPoints() ~= 1 or point ~= "CENTER" or relative ~= UIParent or relativePoint ~= "BOTTOMLEFT"
        or not number(oldX) or not number(oldY) or math.abs(oldX-px) > .01 or math.abs(oldY-py) > .01 then
        local before = {}
        for index = 1, frame:GetNumPoints() do before[index] = { frame:GetPoint(index) } end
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
    return x / width, y / height
end

function Windows:BeginDrag(record, button)
    if button ~= "LeftButton" or combat() or not movable(record) or not record.frame:IsVisible() then return end
    -- An addon may have supplied dragging after our initial attachment.
    if nativeDragging(record.frame) then
        record.foreignDrag = true
        record.handle:Hide()
        return
    end
    local width, height, ratio = geometry(record.frame)
    if not width then return end
    local cx, cy = GetCursorPosition()
    local x, y = record.frame:GetCenter()
    local parentScale = UIParent:GetEffectiveScale()
    if not number(cx) or not number(cy) or not number(x) or not number(y) then return end
    record.drag = { cursorX = cx / parentScale, cursorY = cy / parentScale, x = x * ratio, y = y * ratio }
    record.handle:SetScript("OnUpdate", function()
        local ok = self:Guard(record, "drag", function()
            if combat() or not movable(record) or not record.frame:IsVisible() then self:EndDrag(record); return end
            if type(IsMouseButtonDown) == "function" then
                local read, down = pcall(IsMouseButtonDown, "LeftButton")
                if read and public(down) and down == false then self:EndDrag(record); return end
            end
            local drag = record.drag
            local mx, my = GetCursorPosition()
            local scale = UIParent:GetEffectiveScale()
            if not drag or not number(mx) or not number(my) or not number(scale) or scale <= 0 then return end
            local nx, ny = self:Place(record, drag.x + mx / scale - drag.cursorX, drag.y + my / scale - drag.cursorY)
            if nx then self:SavePosition(record, nx, ny) end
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
    if combat() then return end
    local resetting = self.resetPending
    self.resetPending = nil
    for _, record in pairs(self.records) do
        self:Guard(record, "restore", function()
            if not record.ready then return end
            if not movable(record) or nativeDragging(record.frame) then
                if nativeDragging(record.frame) then record.foreignDrag = true end
                self:EndDrag(record)
                record.handle:Hide()
                return
            end
            record.handle:Show()
            if resetting and record.originalPoints then
                record.frame:ClearAllPoints()
                for _, anchor in ipairs(record.originalPoints) do record.frame:SetPoint(unpack(anchor)) end
            end
            if record.position and not record.drag and record.frame:IsShown() then
                local width, height = geometry(record.frame)
                if width then self:Place(record, record.position.x * width, record.position.y * height) end
            end
        end)
    end
    if resetting and type(UpdateUIPanelPositions) == "function" then UpdateUIPanelPositions() end
end

function Windows:Attach(destination, frame)
    local record = self.records[frame]
    if not record then
        if not accessible(frame) or nativeDragging(frame) then return end
        record = { frame = frame, destination = destination }
        local saved = self:Storage(false)
        local position = saved and saved[destination.name]
        if validPosition(position) then record.position = { x = position.x, y = position.y } end
        self.records[frame] = record
    end
    if record.ready or record.hookFailed then return end
    self:Guard(record, "attach", function()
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
        if destination.menu then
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
        frame:HookScript("OnShow", function() self:Queue() end)
        frame:HookScript("OnHide", function() self:EndDrag(record) end)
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
    if not Host.ready or combat() then return end
    for _, destination in ipairs(destinations) do
        local frame = _G[destination.name]
        if accessible(frame) then self:Attach(destination, frame) end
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
    self:Scan()
end

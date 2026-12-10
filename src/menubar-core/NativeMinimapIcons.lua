-- Shared ownership of native minimap icon presentation. Keep native visibility,
-- scripts, events, anchors and queue animations under Blizzard's control.
local Native = {}
_G.MenubarNativeMinimapIcons = Native
local requests = { mail = {}, groupFinder = {} }
local masks, messages = {}, {}
local monitor, ready, busy, elapsed, armed = nil, false, false, 0, false
local events = { "ADDON_LOADED", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED", "UPDATE_PENDING_MAIL", "LFG_UPDATE" }
local synchronize

local function public(value) return type(issecretvalue) ~= "function" or not issecretvalue(value) end
local function object(value) return public(value) and (type(value) == "table" or type(value) == "userdata") end
local function call(target, method, ...)
    if not object(target) or type(target[method]) ~= "function" then return nil, false end
    local ok, value = pcall(target[method], target, ...)
    return value, ok and public(value)
end
local function alpha(value)
    return public(value) and type(value) == "number" and value == value and value >= 0 and value <= 1
end
local function write(target, method, value)
    local result, ok = call(target, method, value)
    return ok and result ~= false
end
local function targetFor(kind)
    if kind == "groupFinder" then return QueueStatusButton end
    local cluster = MinimapCluster
    local indicators = object(cluster) and cluster.IndicatorFrame
    return object(indicators) and indicators.MailFrame or MiniMapMailFrame
end
local function restore(target, saved)
    local value, read = call(target, "GetAlpha")
    if not read or not alpha(value) then return false end
    if value == 0 and saved.alpha ~= 0 then
        if not write(target, "SetAlpha", saved.alpha) or call(target, "GetAlpha") ~= saved.alpha then return false end
    end
    local mouse, mouseRead = call(target, "IsMouseEnabled")
    if not mouseRead or type(mouse) ~= "boolean" then return false end
    if mouse == false and saved.mouse then
        if not write(target, "EnableMouse", true) or call(target, "IsMouseEnabled") ~= true then return false end
    end
    masks[target] = nil
    return true
end
local function suppress(target, kind)
    local value, read = call(target, "GetAlpha")
    local mouse, mouseRead = call(target, "IsMouseEnabled")
    if not read or not alpha(value) or not mouseRead or type(mouse) ~= "boolean" then return false end
    if type(target.CanChangeProtectedState) == "function" and call(target, "CanChangeProtectedState") ~= true then return false end
    local saved = masks[target]
    if not saved then saved = { alpha = value, mouse = mouse, kind = kind }; masks[target] = saved end
    -- A native/foreign non-masked value becomes the restoration baseline.
    if value ~= 0 then saved.alpha = value end
    if mouse then saved.mouse = true end
    if mouse and (not write(target, "EnableMouse", false) or call(target, "IsMouseEnabled") ~= false) then
        restore(target, saved); return false
    end
    if value ~= 0 and (not write(target, "SetAlpha", 0) or call(target, "GetAlpha") ~= 0) then
        restore(target, saved); return false
    end
    return true
end
local function requested()
    return next(requests.mail) ~= nil or next(requests.groupFinder) ~= nil
end
local function arm()
    if not monitor then
        monitor = CreateFrame("Frame")
        monitor:Hide()
    end
    if not ready then
        monitor:SetScript("OnEvent", function() synchronize() end)
        monitor:SetScript("OnUpdate", function(_, delta)
            if not public(delta) or type(delta) ~= "number" or delta ~= delta or delta < 0 or delta == math.huge then return end
            elapsed = elapsed + delta
            if elapsed >= .25 then elapsed = 0; synchronize() end
        end)
        ready = true
    end
    local active = requested() or next(masks) ~= nil
    if active and not armed then
        for _, event in ipairs(events) do pcall(monitor.RegisterEvent, monitor, event) end
        armed = true
    elseif not active and armed then
        for _, event in ipairs(events) do monitor:UnregisterEvent(event) end
        armed = false
    end
    if monitor:IsShown() ~= active then monitor:SetShown(active) end
end
local function reconcile()
    if type(InCombatLockdown) == "function" and InCombatLockdown() == true then
        for kind, owners in pairs(requests) do
            local target = targetFor(kind)
            messages[kind] = next(owners) and not masks[target] and "Minimap icon changes wait until combat ends." or nil
        end
    else
        local wanted = {}
        for kind, owners in pairs(requests) do
            messages[kind] = nil
            if next(owners) then
                local target = targetFor(kind)
                if object(target) then
                    wanted[target] = true
                    if not suppress(target, kind) then messages[kind] = "Minimap icon could not be hidden; it will retry." end
                else messages[kind] = "Blizzard's minimap icon is not available yet." end
            end
        end
        for target, saved in pairs(masks) do
            if not wanted[target] and not restore(target, saved) then
                messages[saved.kind] = "Minimap icon could not be restored; it will retry."
            end
        end
    end
end
synchronize = function()
    if busy then return end
    busy = true
    local ok, failure = pcall(reconcile)
    busy = false
    if not ok then
        for kind, owners in pairs(requests) do
            if next(owners) then
                local detail = public(failure) and type(failure) == "string" and (" " .. failure) or ""
                messages[kind] = "Minimap icon control failed; it will retry." .. detail
            end
        end
    end
    local armedOK = pcall(arm)
    return ok and armedOK
end
function Native:Request(kind, owner, hide)
    local owners = public(kind) and type(kind) == "string" and requests[kind]
    if not owners or not object(owner) or not public(hide) or type(hide) ~= "boolean" then return false end
    local before = owners[owner]
    owners[owner] = hide and true or nil
    if before ~= owners[owner] or (hide and (not monitor or not ready or not monitor:IsShown())) then synchronize() end
    return true
end
function Native:Release(kind, owner)
    self:Request(kind, owner, false)
end
function Native:GetMessage(kind)
    return public(kind) and type(kind) == "string" and messages[kind] or nil
end

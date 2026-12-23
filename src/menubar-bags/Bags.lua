-- Original Menubar Bags provider. Bag opening uses core-owned native secure
-- input. The optional B shortcut selects the native Open All Bags binding.
local Host = Menubar
if not Host.CAPABILITIES or not Host.CAPABILITIES.bagWidget then
    Host.Print("Bags requires a newer Menubar core. Update Menubar and restart the game.")
    return
end
local function public(value) return type(issecretvalue) ~= "function" or not issecretvalue(value) end
local function integer(value)
    return public(value) and type(value) == "number" and value >= 0 and value <= 10000 and value == math.floor(value)
end
local function object(value) return public(value) and (type(value) == "table" or type(value) == "userdata") end
local function combat() return type(InCombatLockdown) == "function" and InCombatLockdown() end
local function call(target, method, ...)
    if not object(target) or type(target[method]) ~= "function" then return nil, false end
    local ok, value = pcall(target[method], target, ...)
    return value, ok and public(value)
end
local function write(target, method, value)
    local result, ok = call(target, method, value)
    return ok and result ~= false
end

-- Requests combine across duplicates, and survive widget redraws. We change
-- neither native visibility, protected handlers, parents nor bag geometry.
local claims, masks, monitor, elapsed = {}, {}, nil, 0
local shortcuts, owner, active, busy, shortcutMessage = {}
local function binding(overrides)
    local ok, action = pcall(GetBindingAction, "B", overrides)
    if ok and public(action) and type(action) == "string" then return action end
end

-- Only borrow the plain backpack key. Keep the override on its own frame so
-- removing the last request can never clear another feature's bindings.
local function syncShortcut()
    if busy then return end
    local wanted = next(shortcuts) ~= nil
    if combat() then
        if wanted ~= (active == true) then shortcutMessage = "B will update after combat." end
        return
    end
    local saved, live = binding(false), binding(true)
    local eligible = wanted and saved == "TOGGLEBACKPACK"
    if active and (not eligible or live ~= "OPENALLBAGS") then
        busy = true
        local ok, result = pcall(ClearOverrideBindings, owner)
        busy = nil
        if not ok or not public(result) or result == false then
            shortcutMessage = "Unable to restore B yet."
            return
        end
        active, live = false, binding(true)
    end
    shortcutMessage = nil
    if not wanted then
        owner:UnregisterEvent("UPDATE_BINDINGS")
        owner:UnregisterEvent("PLAYER_REGEN_ENABLED")
    elseif live == "OPENALLBAGS" then
        return
    elseif not eligible or live ~= saved then
        shortcutMessage = "B is unchanged. This option only applies when B opens the backpack."
    elseif type(SetOverrideBinding) == "function" and type(ClearOverrideBindings) == "function" then
        busy = true
        local ok, result = pcall(SetOverrideBinding, owner, false, "B", "OPENALLBAGS")
        busy = nil
        active = ok and public(result) and result ~= false
        if not active or binding(true) ~= "OPENALLBAGS" then shortcutMessage = "Unable to override B." end
    else
        shortcutMessage = "The B shortcut is unavailable."
    end
end

local function requestShortcut(widget, enabled)
    if (shortcuts[widget] == true) == enabled then return end
    shortcuts[widget] = enabled or nil
    if not owner then
        owner = CreateFrame("Frame")
        owner:SetScript("OnEvent", syncShortcut)
    end
    owner:RegisterEvent("UPDATE_BINDINGS")
    owner:RegisterEvent("PLAYER_REGEN_ENABLED")
    syncShortcut()
end

local synchronize
local function restore(target, saved)
    if saved.alpha ~= nil then
        local value, read = call(target, "GetAlpha")
        if not read then return false end
        if value == 0 and saved.alpha ~= 0
            and (not write(target, "SetAlpha", saved.alpha) or call(target, "GetAlpha") ~= saved.alpha) then return false end
    end
    if saved.mouse ~= nil then
        local value, read = call(target, "IsMouseEnabled")
        if not read then return false end
        if value == false and saved.mouse
            and (not write(target, "EnableMouse", true) or call(target, "IsMouseEnabled") ~= true) then return false end
    end
    masks[target] = nil
    return true
end
local function mask(target, alpha)
    if not object(target) then return false end
    if type(target.IsForbidden) == "function" then
        local forbidden, read = call(target, "IsForbidden")
        if not read or forbidden ~= false then return false end
    end
    local canChange, checked = call(target, "CanChangeProtectedState")
    if checked and canChange == false then return false end
    local saved = masks[target] or {}; masks[target] = saved
    local mouse, read = call(target, "IsMouseEnabled")
    if not read or type(mouse) ~= "boolean" then return false end
    if saved.mouse == nil or mouse then saved.mouse = mouse end
    if alpha then
        local value, readable = call(target, "GetAlpha")
        if not readable or type(value) ~= "number" or value < 0 or value > 1 then return false end
        if saved.alpha == nil or value ~= 0 then saved.alpha = value end
        if value ~= 0 and (not write(target, "SetAlpha", 0) or call(target, "GetAlpha") ~= 0) then return false end
    end
    if mouse and (not write(target, "EnableMouse", false) or call(target, "IsMouseEnabled") ~= false) then return false end
    return true
end
local function targets(frame, result, depth)
    if depth > 5 or result[frame] then return end
    result[frame] = true
    if type(frame.GetChildren) == "function" then
        for _, child in ipairs({ frame:GetChildren() }) do if object(child) then targets(child, result, depth+1) end end
    end
end
local function cursorHasBag()
    local cursor, api = C_Cursor, C_Item
    local types = Enum and Enum.InventoryType
    if type(cursor) ~= "table" or type(cursor.GetCursorItem) ~= "function"
        or type(api) ~= "table" or type(api.GetItemInventoryType) ~= "function"
        or type(types) ~= "table" then return false end
    local ok, item = pcall(cursor.GetCursorItem)
    if not ok or not object(item) then return false end
    local read, kind = pcall(api.GetItemInventoryType, item)
    return read and integer(kind) and (kind == types.IndexBagType or kind == types.IndexQuiverType)
end
local nativeMessage
local events = { "ADDON_LOADED", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED", "CURSOR_CHANGED" }
local function arm()
    if not monitor then
        monitor = CreateFrame("Frame"); monitor:Hide()
        monitor:SetScript("OnEvent", function() synchronize() end)
        monitor:SetScript("OnUpdate", function(_, delta)
            elapsed = elapsed + delta
            if elapsed >= .5 then elapsed = 0; synchronize() end
        end)
    end
    local active = next(claims) ~= nil or next(masks) ~= nil
    if active and not monitor.armed then
        for _, event in ipairs(events) do monitor:RegisterEvent(event) end
        monitor.armed = true; monitor:Show()
    elseif not active and monitor.armed then
        for _, event in ipairs(events) do monitor:UnregisterEvent(event) end
        monitor.armed = nil; monitor:Hide()
    end
end
synchronize = function()
    if combat() then nativeMessage = "Bag-bar visibility will update after combat."; arm(); return end
    local root = BagsBar
    local wanted = next(claims) ~= nil
    local edit = object(EditModeManagerFrame) and call(EditModeManagerFrame, "IsEditModeActive") == true
    -- Expose the original slots for native drag/drop swaps. Never move items
    -- ourselves or replace the bag buttons' protected input handlers.
    local swapping = wanted and cursorHasBag()
    local selected = {}
    local complete = true
    if wanted and object(root) and not edit and not swapping then
        local ok = pcall(targets, root, selected, 0)
        if not ok then selected, complete = {}, false end
    end
    for target, saved in pairs(masks) do
        if not selected[target] and not restore(target, saved) then complete = false end
    end
    for target in pairs(selected) do if not mask(target, target == root) then complete = false end end
    if not complete then
        -- Roll back a partial mask, retaining any failed restoration for retry.
        for target, saved in pairs(masks) do restore(target, saved) end
        nativeMessage = "The original bag bar could not be fully updated yet."
    elseif wanted and not object(root) then nativeMessage = "The original bag bar is not available yet."
    elseif wanted and edit then nativeMessage = "The original bag bar is visible during Edit Mode."
    elseif swapping then nativeMessage = "Drop your bag onto an equipped bag slot on the original bag bar."
    else nativeMessage = nil end
    arm()
end
local function request(widget, hide)
    claims[widget] = hide and true or nil
    if hide or monitor or next(masks) then synchronize() end
end

local function snapshot()
    local api = C_Container
    local last = NUM_TOTAL_EQUIPPED_BAG_SLOTS
    if type(api) ~= "table" or type(api.GetContainerNumSlots) ~= "function"
        or type(api.GetContainerNumFreeSlots) ~= "function" or not integer(last) or last > 16 then return {} end
    local state = { free = 0, total = 0, specialFree = 0, specialTotal = 0, bags = {} }
    for id = 0, last do
        local read, slots = pcall(api.GetContainerNumSlots, id)
        if not read or not integer(slots) then return {} end
        if slots > 0 then
            local ok, free, family = pcall(api.GetContainerNumFreeSlots, id)
            if not ok or not integer(free) or free > slots or not integer(family) then return {} end
            -- Forever's held reagent bag is slot 5 even if its family mask is
            -- reported as zero; that space cannot accept arbitrary loot.
            local ordinary = family == 0 and id ~= 5
            if ordinary then state.free, state.total = state.free+free, state.total+slots
            else state.specialFree, state.specialTotal = state.specialFree+free, state.specialTotal+slots end
            local name = id == 0 and "Backpack" or ("Bag " .. id)
            if type(api.GetBagName) == "function" then
                local got, value = pcall(api.GetBagName, id)
                if got and public(value) and type(value) == "string" and value ~= "" then name = value end
            end
            state.bags[#state.bags+1] = { name = name, free = free, total = slots, ordinary = ordinary }
        end
    end
    return state
end
local function display(widget)
    widget:SetGameMenuAction("bags")
    requestShortcut(widget, widget.settings.openAllWithB == true)
    local state = snapshot()
    widget.bagsState = state
    local icon, content = widget.gameMenuTexture, widget.content or widget.frame
    if not icon then return end
    local show = widget.settings.showFreeSlots == true
    local text = state.free and tostring(state.free) or "--"
    local size = math.max(1, math.min(16, content:GetHeight()))
    if not widget.bagsMeasure then
        widget.bagsMeasure = content:CreateFontString(nil, "OVERLAY"); widget.bagsMeasure:Hide()
    end
    local path, fontSize, flags = widget.label:GetFont()
    local reserve = widget.bagsCountWidth or 0
    if show then
        local digits = state.total and #tostring(state.total) or 3
        local key = path .. ":" .. fontSize .. ":" .. (flags or "") .. ":" .. digits
        if widget.bagsCountKey ~= key and not combat() then
            reserve = 0
            widget.bagsMeasure:SetFont(path, fontSize, flags or "")
            for digit = 0, 9 do
                widget.bagsMeasure:SetText(string.rep(tostring(digit), digits))
                reserve = math.max(reserve, widget.bagsMeasure:GetStringWidth())
            end
            widget.bagsMeasure:SetText("--")
            reserve = math.max(reserve, widget.bagsMeasure:GetStringWidth())
            widget.bagsCountKey, widget.bagsCountWidth = key, reserve
        end
    end
    widget:SetWidth(size + 8 + (show and math.ceil(reserve)+3 or 0))
    icon:ClearAllPoints(); icon:SetPoint("LEFT", content, "LEFT", 4, 0)
    widget.label:ClearAllPoints(); widget.label:SetPoint("LEFT", content, "LEFT", size+7, 0)
    widget.label:SetJustifyH("LEFT"); widget.label:SetText(show and text or "")
    local action = widget:GetGameMenuActionInfo()
    widget.label:SetAlpha(action and action.available and 1 or .45)
    request(widget, widget.settings.hideBagBar == true)
end
local function clear(widget)
    requestShortcut(widget, false)
    request(widget, false)
    widget:SetGameMenuAction(nil)
    widget.label:SetAlpha(1)
    widget.bagsState = nil
end
Host:RegisterWidgetType({
    id = "bags", name = "Bags", retainOnDisable = true,
    defaults = { showFreeSlots = true, hideBagBar = true, openAllWithB = false },
    settings = {
        { key = "showFreeSlots", label = "Show free bag slots", type = "toggle" },
        { key = "hideBagBar", label = "Hide Blizzard bag bar", type = "toggle" },
        { key = "openAllWithB", label = "Open all bags with B", type = "toggle" },
    },
    defaultPlacement = { bar = "top", alignment = "right", sidebarOrder = 16 },
    interval = .25, events = { "BAG_UPDATE_DELAYED", "PLAYER_ENTERING_WORLD", "PLAYER_EQUIPMENT_CHANGED" },
    update = display, reset = clear, deactivate = clear, destroy = clear,
    clickHint = "open or close bags",
    click = function() Host.Print("Open Bags with a mouse click or your bag keybinding.") end,
    tooltip = function(widget, tip)
        tip:AddLine("Bags"); tip:AddLine("Keep your belongings close.", 1, 1, 1)
        tip:AddLine("Alt-left-click: open or close the keyring.", .65, .65, .65, true)
        if widget.settings.openAllWithB then
            tip:AddLine(shortcutMessage or "B opens all bags, including the reagent bag.", .65, .65, .65, true)
        end
        if widget.settings.hideBagBar then
            tip:AddLine("Pick up a bag to reveal the original bag bar for swapping.", .65, .65, .65, true)
        end
        local action = widget:GetGameMenuActionInfo()
        if action and not action.available then tip:AddLine(action.reason, 1, .65, .3, true) end
        local state = snapshot()
        if state.free ~= nil then
            tip:AddDoubleLine("Free general slots", state.free .. " / " .. state.total)
            if state.specialTotal > 0 then tip:AddDoubleLine("Free specialty slots", state.specialFree .. " / " .. state.specialTotal) end
            for _, bag in ipairs(state.bags) do tip:AddDoubleLine(bag.name, bag.free .. " / " .. bag.total) end
        else tip:AddLine("Bag space is unavailable.", .65, .65, .65) end
        if widget.settings.hideBagBar and nativeMessage then tip:AddLine(nativeMessage, 1, .65, .3, true) end
    end,
})

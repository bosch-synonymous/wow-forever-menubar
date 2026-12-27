-- Host-owned native game actions for independently registered button widgets.
-- Providers use the public widget methods; only Core touches secure input.
local Host, Game = Menubar, Menubar.GameMenu
Host.CAPABILITIES.gameMenuWidgets = true
Host.CAPABILITIES.bagWidget = true
local function combat() return type(InCombatLockdown) == "function" and InCombatLockdown() == true end

-- Combat input must be bound before lockdown, rather than leased on hover.
-- Detached, absolute UIParent rectangles avoid protecting the normal bar tree.
-- Keep the rendered layout in place until lockdown ends, then drain any queued
-- structural/position changes through the host's existing work queue.
function Game:CombatLayoutLocked()
    if not combat() then return false end
    for _, button in pairs(self.combatButtons or {}) do
        if button.bound then return true end
    end
    return false
end

function Game:CombatWidgetReady(widget)
    local button = widget.gameMenuCombatButton
    return button and button.bound == widget.gameMenuAction and button.ready == true
end

function Game:ReleaseCombatWidget(widget)
    local button = widget.gameMenuCombatButton
    if not button then return end
    if combat() then Host.pendingRebuild = true; return end
    button:Hide()
    button:SetAttribute("menubar-active", nil)
    self:ClearNativeAction(button)
    button.bound = nil
    if self.combatButtons then self.combatButtons[widget] = nil end
end

-- Combat actions are fixed before lockdown. Keep blocked presses off the
-- secure target with an ordinary input cover on the widget, never by
-- changing the protected button or hooking Blizzard's bag controls.
local function updateInputCover(button)
    local cover, entry = button.inputCover, button.bound
    local blocked = entry and (entry.id == "bags" and Game:BagInputBlocked()
        or entry.id == "talents" and not Game:Availability(entry, true)) or false
    if cover:IsShown() ~= blocked then cover:SetShown(blocked) end
end

local function prepareInputCover(widget, button, entry)
    local cover = button.inputCover
    if not cover then
        cover = CreateFrame("Frame", nil, widget.frame)
        button.inputCover = cover
        cover:Hide()
        cover:SetAllPoints(widget.frame)
        cover:EnableMouse(true)
        cover:SetScript("OnEnter", button:GetScript("OnEnter"))
        cover:SetScript("OnLeave", button:GetScript("OnLeave"))
        cover:SetScript("OnMouseUp", button:GetScript("PostClick"))
        button:HookScript("OnShow", updateInputCover)
        button:HookScript("OnHide", function() cover:Hide() end)
    end
    cover:SetFrameLevel(button:GetFrameLevel()+1)
    -- Only bags need per-frame cursor checks. Talents refresh with the icon.
    button:SetScript("OnUpdate", entry.id == "bags" and updateInputCover or nil)
end

function Game:SyncCombatWidgets()
    if combat() then return end
    self.combatButtons = self.combatButtons or {}
    for _, button in pairs(self.combatButtons) do
        button.bound = nil
        button:Hide()
        button:SetAttribute("menubar-active", nil)
        self:ClearNativeAction(button)
    end
    for _, widget in pairs(Host.runtime) do
        local entry = widget.gameMenuAction
        -- Game Menu still needs the native button's mouse rectangle borrowed
        -- during a click, which cannot be moved by addon Lua in combat.
        if entry and entry.id ~= "game" and not widget.failed and Host:IsCurrentWidget(widget) and widget.frame:IsVisible() then
            local success, failure = pcall(function()
                local button = widget.gameMenuCombatButton
                if not button then
                    button = CreateFrame("Button", nil, UIParent, "SecureActionButtonTemplate,SecureHandlerStateTemplate,SecureHandlerMouseUpDownTemplate")
                    widget.gameMenuCombatButton = button
                    button:Hide()
                end
                self.combatButtons[widget] = button
                if not button.ready then
                    button:RegisterForClicks("AnyUp")
                    button:SetAttribute("useOnKeyDown", false)
                    -- Remember a reserved modifier press through release, even if
                    -- Ctrl is released first. The native template runs this secure
                    -- snippet; addon mouse scripts never change combat attributes.
                    button:SetAttribute("_onmousedown", [[
                        if button == "LeftButton" then
                            if IsControlKeyDown() or IsShiftKeyDown() then
                                self:SetAttribute("*type1", nil)
                            else
                                self:SetAttribute("*type1", self:GetAttribute("menubar-type") or "click")
                            end
                        end
                    ]])
                    for _, prefix in ipairs({ "shift-", "ctrl-", "ctrl-shift-", "alt-shift-", "alt-ctrl-", "alt-ctrl-shift-" }) do
                        button:SetAttribute(prefix .. "type1", "")
                    end
                    button:SetAttribute("_onstate-menubarcombat", [[
                        if newstate == "combat" and self:GetAttribute("menubar-active") then
                            self:Show()
                        else
                            self:Hide()
                        end
                    ]])
                    button:SetScript("OnEnter", function() Host.UI:ShowWidgetTooltip(widget) end)
                    button:SetScript("OnLeave", function() Host.UI:HideWidgetTooltip(widget.frame) end)
                    button:SetScript("PostClick", function(_, mouseButton)
                        if mouseButton == "RightButton" then Host.UI:OpenWidget(widget.id)
                        elseif mouseButton == "LeftButton" and IsShiftKeyDown() and not IsControlKeyDown() then
                            Host.UI:WidgetMenu(widget.frame, widget.instance)
                        end
                    end)
                    local registered = RegisterStateDriver(button, "menubarcombat", "[combat] combat; idle")
                    if registered == false then error("Menubar: combat button state registration failed") end
                    button.ready = true
                end
                local frame = widget.frame
                local rect = self.NativeClickRect(frame)
                if rect and _G[entry.button] then
                    button:SetScale(1)
                    button:ClearAllPoints()
                    if Host:EffectiveBar(widget.instance) == "top" then
                        button:SetPoint("TOPLEFT", UIParent, "TOPLEFT", rect[1], rect[2]+rect[4]-UIParent:GetHeight())
                    else
                        button:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", rect[1], rect[2])
                    end
                    button:SetSize(rect[3], rect[4])
                    button:SetFrameStrata(frame:GetFrameStrata()); button:SetFrameLevel(frame:GetFrameLevel()+4)
                    if entry.id == "bags" or entry.id == "talents" then prepareInputCover(widget, button, entry)
                    elseif button.inputCover then button:SetScript("OnUpdate", nil) end
                    self:BindNativeAction(button, entry)
                    button:SetAttribute("menubar-active", true)
                    button.bound = entry
                end
            end)
            if not success then
                self:ReleaseCombatWidget(widget)
                if widget.gameMenuCombatFailure ~= failure then
                    Host.Print("Combat input unavailable for " .. entry.title .. ": " .. tostring(failure))
                end
                widget.gameMenuCombatFailure = failure
            else widget.gameMenuCombatFailure = nil end
        end
    end
end

function Game:ReleaseWidgetClick(widget)
    if self.nativeLease and self.nativeLease.widget == widget then self:ClearNativeClick() end
end

function Game:ArmWidget(widget)
    if Host.UI.dragSession then return end
    local entry = widget.gameMenuAction
    if not entry or widget.failed or not Host:IsCurrentWidget(widget) then return end
    local profile, settings, epoch = Host:GetProfile(), widget.settings, widget._menubarEpoch
    local function current()
        return Host:IsCurrentWidget(widget) and not widget.failed and widget.gameMenuAction == entry
            and widget.frame:IsVisible() and widget.settings == settings and widget._menubarEpoch == epoch
            and Host:GetProfile() == profile
    end
    self:ArmNativeClick(widget.frame, nil, current, {}, entry, widget)
end

function Game:WidgetInfo(widget)
    local entry = widget.gameMenuAction
    if not entry then return end
    local available, reason = self:Availability(entry, self:CombatWidgetReady(widget))
    return { id = entry.id, title = entry.title, shortcut = self:Shortcut(entry), available = available,
        reason = reason, notification = self.HasNotification(entry) }
end

local function stopEye(widget)
    if widget.gameMenuEye then
        if widget.gameMenuEye.StopAnimating then widget.gameMenuEye:StopAnimating() end
        widget.gameMenuEye:Hide()
    end
    widget.gameMenuEyeState = nil
end

local function syncEye(widget)
    local eye = widget.gameMenuEyeReady and widget.gameMenuEye
    if not eye then return end
    local state = Game.EyeState()
    if state ~= widget.gameMenuEyeState then
        widget.gameMenuEyeState = state
        eye:StopAnimating(); eye:SetStaticMode(state == "static")
        if state == "found" then eye:StartFoundAnimationInit()
        elseif state == "searching" then eye:StartInitialAnimation()
        elseif eye.texture then eye.texture:Show() end
    end
end

function Game:HideWidgetAction(widget)
    self:ReleaseCombatWidget(widget)
    self:ReleaseWidgetClick(widget)
    Host.UI:HideWidgetTooltip(widget.frame)
    stopEye(widget)
end

function Game:SetWidgetAction(widget, id)
    if id == nil then
        if combat() and self:CombatWidgetReady(widget) then Host.pendingRebuild = true; return end
        self:ReleaseCombatWidget(widget)
        self:ReleaseWidgetClick(widget)
        Host.UI:HideWidgetTooltip(widget.frame)
        widget.gameMenuAction = nil
        stopEye(widget)
        if widget.gameMenuTexture then widget.gameMenuTexture:Hide() end
        if widget.gameMenuMark then widget.gameMenuMark:Hide() end
        widget.customWidth = nil
        widget.label:ClearAllPoints(); widget.label:SetPoint("CENTER", widget.content or widget.frame, "CENTER")
        return
    end
    local entry = type(id) == "string" and self:Entry(id)
    assert(entry, "Menubar: unknown game-menu action")
    assert(Host:IsCurrentWidget(widget), "Menubar: game-menu action requires a current widget")
    if combat() and widget.gameMenuCombatButton and widget.gameMenuCombatButton.bound
        and widget.gameMenuCombatButton.bound ~= entry then Host.pendingRebuild = true; return end
    if widget.gameMenuAction ~= entry then self:ReleaseWidgetClick(widget); stopEye(widget) end
    widget.gameMenuAction = entry
    -- Switching between separate and combined bags need not change bar layout.
    if entry.id == "bags" and not combat() and self:CombatWidgetReady(widget) then
        local target, commands = widget.gameMenuCombatButton, self:BagCommands(false)
        if target:GetAttribute("*macrotext1") ~= commands then target:SetAttribute("*macrotext1", commands) end
    end
    if combat() and self:CombatWidgetReady(widget) then
        local enabled = self:Availability(entry, true)
        if entry.id == "talents" then
            local cover = widget.gameMenuCombatButton.inputCover
            if cover:IsShown() == enabled then cover:SetShown(not enabled) end
        end
        if widget.gameMenuTexture then widget.gameMenuTexture:SetAlpha(enabled and 1 or .45) end
        if widget.gameMenuEye then widget.gameMenuEye:SetAlpha(enabled and 1 or .45) end
        if widget.gameMenuMark then widget.gameMenuMark:SetShown(self.HasNotification(entry)) end
        syncEye(widget)
        return
    end
    local content = widget.content or widget.frame
    local size = math.max(1, math.min(16, content:GetHeight()))
    if entry.id ~= "bags" then widget:SetWidth(size+8) end
    widget:SetText(entry.title) -- Retain a readable name in overflow menus.
    widget.label:SetText("")
    local icon = widget.gameMenuTexture
    if not icon then
        icon = content:CreateTexture(nil, "ARTWORK")
        widget.gameMenuTexture = icon
        icon:SetPoint("CENTER", content, "CENTER")
    end
    icon:SetSize(size, size)
    if entry.id == "group" then
        if not widget.gameMenuEye and not widget.gameMenuEyeUnavailable and type(LFGEyeTemplateMixin) == "table" then
            local ok, eye = pcall(CreateFrame, "Frame", nil, content, "LFGEyeTemplate")
            if ok and eye then
                widget.gameMenuEye = eye
                local configured, ready = pcall(self.ConfigureEye, self, eye)
                widget.gameMenuEyeReady = configured and ready
                if not widget.gameMenuEyeReady then eye:Hide(); widget.gameMenuEyeUnavailable = true end
            else widget.gameMenuEyeUnavailable = true end
        end
        local eye = widget.gameMenuEyeReady and widget.gameMenuEye
        if eye then
            icon:Hide()
            eye:SetSize(45, 45); eye:SetScale(size/45)
            eye:ClearAllPoints(); eye:SetPoint("CENTER", content, "CENTER")
            eye:Show()
            syncEye(widget)
        else icon:SetAtlas("groupfinder-eye-single"); icon:Show() end
    else
        stopEye(widget)
        self:ApplyIcon(icon, entry.id, Host:GetProfile(), {widget.label:GetTextColor()})
        icon:Show()
    end
    local enabled = self:Availability(entry)
    icon:SetAlpha(enabled and 1 or .45)
    if widget.gameMenuEye then widget.gameMenuEye:SetAlpha(enabled and 1 or .45) end
    local mark = widget.gameMenuMark
    if not mark then
        mark = content:CreateTexture(nil, "OVERLAY")
        widget.gameMenuMark = mark
        mark:SetPoint("TOPRIGHT", icon, "TOPRIGHT", 1, 1)
    end
    self:StyleNotification(mark)
    mark:SetShown(self.HasNotification(entry))
end

-- Real host/provider lifecycle; native frame state is modeled, not rendered.
local root = REPO_ROOT or "."
local base = dofile(root .. "/tests/game_menu_fixture.lua")
local passed = 0
local function equal(actual, expected) assert(actual == expected, "expected " .. tostring(expected) .. ", got " .. tostring(actual)) end
local function check(name, run)
    local ok, message = pcall(run); assert(ok, name .. ": " .. tostring(message))
    passed = passed+1; print("PASS " .. name)
end
local function fixture()
    MinimapCluster, MiniMapMailFrame = nil, nil
    local f = base()
    f.writes = 0
    local function native(frame, opacity)
        frame:SetAlpha(opacity); frame:EnableMouse(true)
        for _, method in ipairs({ "SetAlpha", "EnableMouse" }) do
            local original = frame[method]
            frame[method] = function(self, ...)
                assert(not f.combat, "native icon mutation during combat")
                f.writes = f.writes+1
                return original(self, ...)
            end
        end
        return frame
    end
    MinimapCluster = CreateFrame("Frame", nil, UIParent)
    MinimapCluster.IndicatorFrame = CreateFrame("Frame", nil, MinimapCluster)
    f.mail = native(CreateFrame("Frame", nil, MinimapCluster.IndicatorFrame), .7)
    MinimapCluster.IndicatorFrame.MailFrame = f.mail
    f.mail:RegisterEvent("UPDATE_PENDING_MAIL")
    f.mail:SetScript("OnEvent", function() f.mailEvents = (f.mailEvents or 0)+1 end)
    f.queue = native(QueueStatusButton, .8)
    QueueStatusFrame = CreateFrame("Frame", nil, UIParent); QueueStatusFrame:SetAlpha(.9)
    f.static = false
    HasNewMail = function() return true end
    dofile(root .. "/src/menubar-mail/Mail.lua")
    dofile(root .. "/src/menubar-classic/Classic.lua")
    for _, widget in pairs(f.host.runtime) do if widget.instance.type == "mail" then f.mailWidget = widget end end
    assert(f.mailWidget)
    f.service = assert(f.host.NativeMinimapIcons)
    function f:addGroup()
        local instance = self.host:AddWidget("classic_group")
        self.groupWidget = self.host.runtime[instance.id]
        return self.groupWidget
    end
    function f:monitor()
        for _, frame in ipairs(self.Stub.frames) do if frame:IsEventRegistered("LFG_UPDATE") then return frame end end
    end
    function f:pulse()
        local monitor = self:monitor()
        if monitor then monitor:GetScript("OnUpdate")(monitor, .3) end
    end
    function f:hide(widget, value)
        widget.settings.hideMinimapIcon = value; self.host:RefreshWidget(widget.id)
    end
    function f:restored(target, opacity)
        equal(target:GetAlpha(), opacity); equal(target:IsMouseEnabled(), true)
    end
    return f
end

check("Mail and Group Finder default to masking only their native artwork and hit regions", function()
    local f = fixture(); local group = f:addGroup()
    equal(f.mailWidget.settings.hideMinimapIcon, true); equal(group.settings.hideMinimapIcon, true)
    for _, target in ipairs({f.mail, f.queue}) do equal(target:GetAlpha(), 0); equal(target:IsMouseEnabled(), false); equal(target:IsShown(), true) end
    equal(f.mail:IsEventRegistered("UPDATE_PENDING_MAIL"), true)
    f.mail:GetScript("OnEvent")(f.mail, "UPDATE_PENDING_MAIL"); equal(f.mailEvents, 1)
    equal(f.mail:GetParent(), MinimapCluster.IndicatorFrame); equal(f.queue:GetParent(), UIParent)
    equal(f.game.EyeState(), "searching") -- The alpha-masked native source still animates.
    equal(QueueStatusFrame:GetAlpha(), .9)
end)

check("both actual settings checkboxes restore the icons and retain explicit opt-outs on rebuild", function()
    local f = fixture(); local group = f:addGroup()
    for _, widget in ipairs({f.mailWidget, group}) do
        f.host.UI:OpenWidget(widget.id)
        local checkbox
        for _, control in ipairs(f.host.UI.window.controls) do
            if control.caption == "Hide minimap icon" then checkbox = control end
        end
        assert(checkbox); checkbox:Click(); equal(widget.settings.hideMinimapIcon, false)
    end
    f:restored(f.mail, .7); f:restored(f.queue, .8)
    f.host:Rebuild()
    equal(f.mailWidget.settings.hideMinimapIcon, false); equal(group.settings.hideMinimapIcon, false)
    f:restored(f.mail, .7); f:restored(f.queue, .8)
end)

check("duplicate Mail and Group Finder claims cooperate through disable and final removal", function()
    for _, kind in ipairs({"mail", "classic_group"}) do
        local f = fixture()
        local first = kind == "mail" and f.mailWidget or f:addGroup()
        local instance = f.host:AddWidget(kind); local second = f.host.runtime[instance.id]
        local target, opacity = kind == "mail" and f.mail or f.queue, kind == "mail" and .7 or .8
        f:hide(first, false); equal(target:GetAlpha(), 0)
        second.instance.enabled = false; f.host:Rebuild(); f:restored(target, opacity)
        second.instance.enabled = true; f.host:Rebuild(); equal(target:GetAlpha(), 0)
        f.host:RemoveWidget(second.id); f:restored(target, opacity)
    end
end)

check("native alpha changes are reconciled without losing their restoration value", function()
    local f = fixture()
    local writes = f.writes
    f:pulse(); f:pulse(); equal(f.writes, writes)
    f.mail:SetAlpha(.45); f.mail:EnableMouse(true)
    f:pulse(); equal(f.mail:GetAlpha(), 0); equal(f.mail:IsMouseEnabled(), false)
    f:hide(f.mailWidget, false); f:restored(f.mail, .45)
    f:hide(f.mailWidget, true)
    f.mail:SetAlpha(.6) -- A foreign change after masking is preserved on release.
    f:hide(f.mailWidget, false); f:restored(f.mail, .6)
end)

check("hiding or restoring native icons never forces their native visibility", function()
    local f = fixture()
    f:hide(f.mailWidget, false); f.mail:Hide()
    f:hide(f.mailWidget, true); equal(f.mail:IsShown(), false)
    f:hide(f.mailWidget, false); equal(f.mail:IsShown(), false); f:restored(f.mail, .7)
end)

check("late and replaced native frames restore the old owner and acquire the current one", function()
    local f = fixture(); local original = f.mail
    MinimapCluster.IndicatorFrame.MailFrame = nil
    f:pulse(); f:restored(original, .7)
    assert(f.service:GetMessage("mail"):find("not available"))
    local replacement = CreateFrame("Frame", nil, MinimapCluster.IndicatorFrame)
    replacement:SetAlpha(.55)
    MinimapCluster.IndicatorFrame.MailFrame = replacement
    f:pulse(); equal(replacement:GetAlpha(), 0); equal(replacement:IsMouseEnabled(), false)
    f:hide(f.mailWidget, false); f:restored(replacement, .55)
end)

check("combat defers both hide and restore operations without protected writes", function()
    local f = fixture(); local group = f:addGroup()
    f:hide(f.mailWidget, false); f:hide(group, false)
    f:enterCombat(); local writes = f.writes
    f:hide(f.mailWidget, true); f:hide(group, true); f:pulse()
    equal(f.writes, writes); f:restored(f.mail, .7); f:restored(f.queue, .8)
    assert(f.service:GetMessage("mail"):find("combat"))
    f:leaveCombat(); f:pulse(); equal(f.mail:GetAlpha(), 0); equal(f.queue:GetAlpha(), 0)
    f:enterCombat(); writes = f.writes
    f:hide(f.mailWidget, false); f:hide(group, false); f:pulse()
    equal(f.writes, writes); equal(f.mail:GetAlpha(), 0); equal(f.queue:GetAlpha(), 0)
    f:leaveCombat(); f:pulse(); f:restored(f.mail, .7); f:restored(f.queue, .8)
end)

check("failed input suppression stays visible and a later poll recovers", function()
    local f = fixture(); f:hide(f.mailWidget, false)
    local enable = f.mail.EnableMouse
    f.mail.EnableMouse = function() return false end
    f:hide(f.mailWidget, true); f:restored(f.mail, .7)
    assert(f.service:GetMessage("mail"):find("retry"))
    f.mail.EnableMouse = enable; f:pulse()
    equal(f.mail:GetAlpha(), 0); equal(f.mail:IsMouseEnabled(), false)
end)

check("failed restoration retains the baseline and retries after all claims are gone", function()
    local f = fixture(); local set = f.mail.SetAlpha
    f.mail.SetAlpha = function(_, value) if value ~= 0 then return false end end
    f:hide(f.mailWidget, false); equal(f.mail:GetAlpha(), 0)
    assert(f.service:GetMessage("mail"):find("restored")); assert(f:monitor())
    f.mail.SetAlpha = set; f:pulse(); f:restored(f.mail, .7)
    equal(f:monitor(), nil) -- Idle monitor unregisters and stops polling.
end)

check("render failure releases the Mail claim and successful recovery acquires it again", function()
    local f = fixture(); local widget = f.mailWidget; local set = widget.SetText
    widget.SetText = function() error("temporary Mail rendering failure") end
    widget:Refresh(); assert(widget.failed); f:restored(f.mail, .7)
    widget.SetText = set; widget:Refresh()
    equal(widget.failed, nil); equal(f.mail:GetAlpha(), 0)
end)

check("legacy mail frames are supported without changing the native frame's parent", function()
    local f = fixture(); f:hide(f.mailWidget, false)
    MinimapCluster.IndicatorFrame.MailFrame = nil; MiniMapMailFrame = f.mail
    local parent = f.mail:GetParent()
    f:hide(f.mailWidget, true); equal(f.mail:GetAlpha(), 0)
    f:hide(f.mailWidget, false); f:restored(f.mail, .7); equal(f.mail:GetParent(), parent)
end)

check("unreadable alpha and refused native writes remain diagnosable and recover without a new claim", function()
    local f = fixture(); f:hide(f.mailWidget, false)
    local secret = setmetatable({}, {__tostring=function() error("restricted alpha formatted") end})
    issecretvalue = function(value) return rawequal(value, secret) end
    local getter = f.mail.GetAlpha
    f.mail.GetAlpha = function() return secret end
    f:hide(f.mailWidget, true); equal(f.mail:IsMouseEnabled(), true)
    assert(f.service:GetMessage("mail"):find("retry"))
    f.mail.GetAlpha = getter
    f.mail.CanChangeProtectedState = function() return false end
    f:pulse(); f:restored(f.mail, .7)
    f.mail.CanChangeProtectedState = function() return true end
    f:pulse(); equal(f.mail:GetAlpha(), 0)
    f:hide(f.mailWidget, false); f:restored(f.mail, .7)
end)

print(passed .. " native minimap icon checks passed")

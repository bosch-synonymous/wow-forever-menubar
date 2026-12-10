-- Each destination is its own widget type. Players add only the buttons they
-- want, using the normal host UI; no destination selector or default placement.
local Host = Menubar
if not Host.CAPABILITIES or not Host.CAPABILITIES.gameMenuWidgets then
    Host.Print("Classic Buttons requires a newer Menubar core. Update Menubar and restart the game.")
    return
end

for index, action in ipairs(Host:GetGameMenuActions()) do
    local id, title = action.id, action.title
    local function clear(widget)
        if id == "group" and Host.NativeMinimapIcons then Host.NativeMinimapIcons:Release("groupFinder", widget) end
        widget:SetGameMenuAction(nil)
    end
    Host:RegisterWidgetType({
        id = "classic_" .. id, name = title .. " button",
        addGroup = "Classic Buttons", addOrder = index, addLabel = title,
        defaults = id == "group" and { hideMinimapIcon = true } or {},
        settings = id == "group" and { { key = "hideMinimapIcon", label = "Hide minimap icon", type = "toggle" } } or {},
        defaultPlacement = false, interval = .25,
        retainOnDisable = true, deactivate = clear,
        update = function(widget)
            widget:SetGameMenuAction(id)
            if id == "group" and Host.NativeMinimapIcons then
                Host.NativeMinimapIcons:Request("groupFinder", widget, widget.settings.hideMinimapIcon == true)
            end
        end,
        reset = clear, destroy = clear,
        clickHint = "open " .. title,
        click = function(widget)
            local info = widget:GetGameMenuActionInfo()
            Host.Print(info and info.reason or ("Open " .. title .. " with a mouse click or its original game control."))
        end,
        tooltip = function(widget, tip)
            local info = widget:GetGameMenuActionInfo()
            tip:AddLine(title)
            if info and info.shortcut ~= "" then tip:AddLine("Shortcut: " .. info.shortcut, 1, 1, 1) end
            if info and not info.available then tip:AddLine(info.reason, 1, .65, .3, true) end
            local service = Host.NativeMinimapIcons
            local message = id == "group" and service and service:GetMessage("groupFinder")
            if widget.settings.hideMinimapIcon and message then tip:AddLine(message, 1, .65, .3, true) end
        end,
    })
end

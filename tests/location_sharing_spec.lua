local root = REPO_ROOT or "."
local passed = 0
local function check(name, callback)
    local ok, message = pcall(callback); assert(ok, name .. ": " .. tostring(message))
    passed = passed+1; print("PASS " .. name)
end
local function fixture()
    local f = dofile(root .. "/tests/game_menu_fixture.lua")()
    f.mapID, f.x, f.y, f.canPin = 1416, .638, .192, true
    IsInInstance = function() return false end
    GetRealZoneText = function() return "Hillsbrad Foothills" end
    GetSubZoneText = function() return "Tarren Mill" end
    MenubarLocationTerritories = nil
    C_PvP = { GetZonePVPInfo = function() return "contested" end }
    local function forbidden() error("Sharing must not change a waypoint, send chat or write the clipboard") end
    CopyToClipboard, SendChatMessage = forbidden, forbidden
    C_Map = {
        GetBestMapForUnit = function() return f.mapID end,
        GetPlayerMapPosition = function() return { GetXY = function() return f.x, f.y end } end,
        CanSetUserWaypointOnMap = function() return f.canPin end,
        SetUserWaypoint = forbidden, ClearUserWaypoint = forbidden,
        GetUserWaypointFromHyperlink = function(link)
            f.link = link
            if f.decodeFails then return end
            if f.decoded then return f.decoded end
            local id, x, y = link:match("|Hworldmap:(%d+):(%d+):(%d+)|h")
            assert(id, "expected the native worldmap link format")
            return { uiMapID = tonumber(id), position = { x = tonumber(x)/10000, y = tonumber(y)/10000 } }
        end,
    }
    ChatFrameUtil = { OpenChat = function(link) f.chat = link end,
        InsertLink = function(link) if f.activeDraft then f.activeDraft = f.activeDraft .. link; return true end; return false end }
    dofile(root .. "/src/menubar-location/Location.lua")
    for _, instance in ipairs(MenubarModel.GetCharacter(f.host.db, f.host.characterKey).widgets) do
        if instance.type == "location" then f.widget = f.host.runtime[instance.id] end
    end
    assert(f.widget and not f.widget.failed)
    function f:menuItem(title)
        self.host.UI:WidgetMenu(self.widget.frame, self.widget.instance)
        return assert(self.Stub.MenuItem(self.Stub.menus[#self.Stub.menus], title))
    end
    return f
end
check("Location inserts a client-validated map pin with current map and rounded ten-thousandth coordinates", function()
    local f = fixture(); f:menuItem("Insert map pin into chat").callback()
    assert(f.chat:find("|Hworldmap:1416:6380:1920|h", 1, true))
    assert(f.chat == f.link)
end)
check("Forever's plain waypoint vector and captured float precision validate without GetXY", function()
    local f = fixture(); f.mapID, f.x, f.y = 1443, .44, .76
    -- Captured from both plain and formatted links in Forever 1.60.1.
    f.decoded = { uiMapID = 1443, position = { x = .43999999761581, y = .75999999046326 } }
    assert(f.decoded.position.GetXY == nil)
    f:menuItem("Insert map pin into chat").callback()
    assert(f.chat and f.chat:find("|Hworldmap:1443:4400:7600|h", 1, true))
end)
check("chat insertion preserves an active draft and never sends it", function()
    local f = fixture(); f.activeDraft = "Meet here: "
    f:menuItem("Insert map pin into chat").callback()
    assert(f.activeDraft:find("Meet here: |cffffff00", 1, true))
    assert(not f.chat)
end)
check("Alt-click inserts a pin directly into chat without opening a copy dialog", function()
    local f = fixture(); IsAltKeyDown = function() return true end
    f.widget.frame:Click("LeftButton")
    assert(f.chat == f.link and f.chat:find("|Hworldmap:1416:6380:1920|h", 1, true))
    assert(not StaticPopup_FindVisible("MENUBAR_COPY_TEXT"))
end)
check("ordinary left-click still opens the map while Alt-click keeps an existing draft", function()
    local f = fixture(); local opened = 0
    ToggleWorldMap = function() opened = opened+1 end
    f.widget.frame:Click("LeftButton"); assert(opened == 1 and not f.chat)
    f.activeDraft = "Meet here: "
    IsAltKeyDown = function() return true end
    f.widget.frame:Click("LeftButton")
    assert(opened == 1 and f.activeDraft:find("Meet here: |cffffff00", 1, true))
    assert(not f.chat)
end)
check("sharing reads the location when selected rather than when its menu was opened", function()
    local f = fixture(); local item = f:menuItem("Insert map pin into chat")
    f.x, f.y = .12345, .98765; item.callback()
    assert(f.chat:find(":1235:9877|h", 1, true))
end)
check("missing restricted and unsupported positions do not create a misleading map pin", function()
    local f = fixture(); f.canPin = false
    f:menuItem("Insert map pin into chat").callback(); assert(not f.chat)
    f.canPin, f.x = true, nil
    f:menuItem("Insert map pin into chat").callback(); assert(not f.chat)
    f.x, f.decodeFails = .2, true
    f:menuItem("Insert map pin into chat").callback(); assert(not f.chat)
end)
check("a stale sharing menu cannot open chat after the widget is removed", function()
    local f = fixture(); local item = f:menuItem("Insert map pin into chat")
    f.host:RemoveWidget(f.widget.id); item.callback(); assert(not f.chat)
end)
check("sharing rejects wrong maps and missing invalid or mismatched decoded coordinates", function()
    local f = fixture()
    local function rejected(point)
        f.decoded = point
        f:menuItem("Insert map pin into chat").callback()
        assert(not f.chat, "a rejected readback must not open chat")
    end
    rejected({ uiMapID = 999, position = { x = .638, y = .192 } })
    rejected({ uiMapID = 1416 })
    for _, pair in ipairs({ { -.1, .192 }, { 1.1, .192 }, { 0/0, .192 }, { .1, .2 }, { ".638", .192 } }) do
        rejected({ uiMapID = 1416, position = { x = pair[1], y = pair[2] } })
    end
    rejected({ uiMapID = 1416, position = setmetatable({}, { __index = function() error("unreadable") end }) })
end)
print("Passed " .. passed .. " Location sharing checks")

local root = REPO_ROOT or "."
dofile(root .. "/src/menubar-location/TerritoryData.lua")
local data = assert(MenubarLocationTerritories, "The ownership data must load before the provider")
local passed = 0
local function check(name, callback)
    callback(); passed = passed + 1; print("PASS " .. name)
end
local function equal(actual, expected)
    assert(actual == expected, "expected " .. tostring(expected) .. ", got " .. tostring(actual))
end

check("client ownership data separates its version family from independently verified snapshots", function()
    equal(data.version, "1.60.1")
    equal(data.interface, 16001)
    equal(data.verifiedBuilds["70938"], true)
    equal(data.verifiedBuilds["70959"], true)
    equal(data.verifiedBuilds["71037"], true)
    equal(data.verifiedBuilds["99999"], nil)
end)

check("the generated data contains canonical territorial zones and cities", function()
    local owned, contested, sanctuary = 0, 0, 0
    for mapID, record in pairs(data.maps) do
        assert(type(mapID) == "number" and mapID > 0 and mapID == math.floor(mapID))
        assert(type(record.areaID) == "number" and record.areaID > 0 and record.areaID == math.floor(record.areaID))
        assert(type(record.worldMapID) == "number" and record.worldMapID >= 0)
        if record.owner then
            assert(record.owner == "Horde" or record.owner == "Alliance")
            equal(record.classification, nil)
            owned = owned + 1
        else
            assert(record.classification == "contested" or record.classification == "sanctuary")
            if record.classification == "contested" then contested = contested + 1 else sanctuary = sanctuary + 1 end
        end
    end
    equal(owned, 17)
    equal(contested, 32)
    equal(sanctuary, 1)
    equal(data.maps[1414], nil) -- Continent.
    equal(data.maps[1579], nil) -- No canonical outdoor zone assignment.
end)

check("the new outdoor world retains its explicit sanctuary classification", function()
    equal(data.maps[2521].areaID, 16593)
    equal(data.maps[2521].worldMapID, 2991)
    equal(data.maps[2521].classification, "sanctuary")
end)

check("all generated subareas have complete ancestry within their own verified map", function()
    local count, byID = 0, {}
    for mapID, records in pairs(data.subareas) do
        assert(data.maps[mapID])
        byID = {}
        for _, area in ipairs(records) do
            assert(not byID[area.areaID])
            byID[area.areaID] = area
            assert(area.owner == "Alliance" or area.owner == "Horde" or area.classification == "contested"
                or area.classification == "sanctuary" or area.classification == "arena")
            count = count + 1
        end
        for _, area in ipairs(records) do
            local parent, visited = area.parentAreaID, {}
            while parent ~= data.maps[mapID].areaID do
                assert(not visited[parent], "cyclic ancestry")
                visited[parent] = true
                parent = assert(byID[parent], "missing parent").parentAreaID
            end
        end
    end
    equal(count, 973)
end)

check("local ownership, nested sanctuaries and arena overrides survive parent inheritance", function()
    local function area(mapID, id)
        for _, record in ipairs(data.subareas[mapID]) do if record.areaID == id then return record end end
        error("Missing subarea: " .. id)
    end
    equal(area(1416, 279).owner, "Alliance") -- Dalaran, not the surrounding contested mountains.
    equal(area(1416, 279).parentAreaID, 36)
    equal(area(1416, 17824).classification, "sanctuary") -- The Eventide inside Dalaran.
    equal(area(1416, 17824).parentAreaID, 279)
    equal(area(1416, 17707).classification, "contested") -- Old Dalaran Ruins.
    equal(area(1434, 2177).classification, "arena") -- Battle Ring.
    equal(area(2521, 16622).classification, "sanctuary") -- Thendal Grove.
end)

check("contested areas use their outdoor map and area identities on both continents", function()
    for _, expected in ipairs({ {1431, 10, 0}, {1434, 33, 0}, {1440, 331, 1}, {2548, 16591, 0}, {2652, 16651, 1} }) do
        local record = assert(data.maps[expected[1]])
        equal(record.areaID, expected[2])
        equal(record.worldMapID, expected[3])
        equal(record.classification, "contested")
        equal(record.owner, nil)
    end
end)

check("the source joins preserve the canonical Barrens and capital identities", function()
    equal(data.maps[1413].areaID, 17)
    equal(data.maps[1413].worldMapID, 1)
    equal(data.maps[1413].owner, "Horde")
    equal(data.maps[1429].areaID, 12)
    equal(data.maps[1429].owner, "Alliance")
    equal(data.maps[1454].areaID, 1637)
    equal(data.maps[1454].owner, "Horde")
    equal(data.maps[1453].areaID, 1519)
    equal(data.maps[1453].owner, "Alliance")
end)

print(passed .. " territory data tests passed")

local _, addon = ...

local function IsMapPosition(x, y)
    return x and y and x >= 0 and x <= 1 and y >= 0 and y <= 1
end

local function GetParentMap(mapID)
    local info = C_Map.GetMapInfo(mapID)
    local parent = info and info.parentMapID or 0
    return parent > 0 and parent ~= mapID and parent or nil
end

function addon.GetInteractionLocation()
    local mapID = C_Map.GetBestMapForUnit("player")
    while mapID do
        local position = C_Map.GetPlayerMapPosition(mapID, "player")
        if position then
            local x, y = position:GetXY()
            if IsMapPosition(x, y) and (x ~= 0 or y ~= 0) then
                local map = C_Map.GetMapInfo(mapID)
                return { mapID = mapID, mapName = map and map.name, x = x, y = y }
            end
        end
        mapID = GetParentMap(mapID)
    end
end

local function SetMapWaypoint(location)
    local mapID = location.mapID
    while mapID do
        if C_Map.CanSetUserWaypointOnMap(mapID) then
            local x, y = location.x, location.y
            if mapID ~= location.mapID then
                local left, right, top, bottom = C_Map.GetMapRectOnMap(location.mapID, mapID)
                if left and right > left and bottom > top then
                    x, y = left + x * (right - left), top + y * (bottom - top)
                else
                    x, y = nil, nil
                end
            end
            if IsMapPosition(x, y) then
                local point = UiMapPoint.CreateFromCoordinates(mapID, x, y)
                if C_Map.SetUserWaypoint(point) then
                    C_SuperTrack.SetSuperTrackedUserWaypoint(true)
                    return true
                end
            end
        end
        mapID = GetParentMap(mapID)
    end
    return false
end

function addon.GoToWaypoint(entry)
    local location = entry.location
    if not location then
        return
    end

    local mapWaypoint = SetMapWaypoint(location)
    if TomTom and TomTom.AddWaypoint and TomTom.SetCrazyArrow then
        local title = entry.vendor .. " - " .. entry.name
        local waypoint = TomTom:AddWaypoint(location.mapID, location.x, location.y, {
            title = title,
            source = "MiniShoppingList",
            persistent = false,
            silent = true,
            crazy = false,
            minimap = not mapWaypoint,
            world = not mapWaypoint,
        })
        if waypoint then
            TomTom:SetCrazyArrow(waypoint, waypoint.arrivaldistance or 15, title)
        end
    end
    if not mapWaypoint then
        UIErrorsFrame:AddMessage("A world map waypoint couldn't be set here.", 1, 0.35, 0.3)
    end
end

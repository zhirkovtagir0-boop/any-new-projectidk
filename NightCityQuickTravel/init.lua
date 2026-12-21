-- Night City Quick Travel
-- Cyberpunk 2077 / Cyber Engine Tweaks
--
-- Set and track a waypoint on the world map, close the map, then use the CET hotkey.
-- This first prototype is deliberately on-foot only.

local MOD_NAME = "NightCityQuickTravel"

local CONFIG = {
    holdHeight = 3.0,       -- Keep V above the target while the area streams in.
    loadDelay = 0.75,       -- Wait before the first collision scan.
    retryInterval = 0.5,    -- Seconds between scans.
    settleTime = 0.5,       -- The chosen surface must remain stable for this long.
    timeout = 8.0,          -- Return to the starting position after this.
    surfaceSearch = 80.0,   -- Search above and below the map pin's approximate height.
    surfaceStep = 0.35,     -- Step below each detected floor to find lower floors.
    maxSurfaces = 40,
    landingOffset = 0.12,
    headroom = 1.8
}

local COLLISION_GROUPS = { "Static", "Terrain" }
local job = nil

local function log(message)
    print("[" .. MOD_NAME .. "] " .. tostring(message))
end

local function notify(message)
    log(message)

    local player = Game.GetPlayer()
    if player then
        pcall(function()
            player:SetWarningMessage(tostring(message))
        end)
    end
end

local function getWaypoint()
    local system = Game.GetMappinSystem()
    if not system then
        return nil, "The game's map marker system is unavailable."
    end

    -- Prefer the exact marker the player currently tracks.
    local trackedId = system:GetManuallyTrackedMappinID()
    if trackedId and trackedId.value ~= 0 then
        local trackedPin = system:GetMappin(trackedId)
        if trackedPin then
            return trackedPin
        end
    end

    -- If the tracking slot is empty, look for a manually placed map pin.
    local pins = system:GetMappins(gamemappinsMappinTargetType.Map) or {}
    for _, pin in ipairs(pins) do
        if pin and pin:GetVariant() == gamedataMappinVariant.CustomPositionVariant then
            return pin
        end
    end

    return nil, "Set and track a waypoint on the map first."
end

local function teleportTo(player, x, y, z, yaw)
    local ok, err = pcall(function()
        Game.GetTeleportationFacility():Teleport(
            player,
            Vector4.new(x, y, z, 1.0),
            EulerAngles.new(0, 0, yaw or 0)
        )
    end)

    if not ok then
        log("Teleport call failed: " .. tostring(err))
    end

    return ok
end

local function castVerticalRay(x, y, fromZ, toZ, group)
    local spatialQueries = Game.GetSpatialQueriesSystem()
    local from = Vector4.new(x, y, fromZ, 1.0)
    local to = Vector4.new(x, y, toZ, 1.0)
    local hit, trace = spatialQueries:SyncRaycastByCollisionGroup(
        from, to, group, false, false
    )

    if hit and trace and trace.position then
        return trace.position.z
    end

    return nil
end

-- Returns the uppermost collision encountered while looking down.
local function castDown(x, y, fromZ, toZ)
    local bestZ = nil

    for _, group in ipairs(COLLISION_GROUPS) do
        local hitZ = castVerticalRay(x, y, fromZ, toZ, group)
        if hitZ and (not bestZ or hitZ > bestZ) then
            bestZ = hitZ
        end
    end

    return bestZ
end

local function hasHeadroom(x, y, floorZ)
    for _, group in ipairs(COLLISION_GROUPS) do
        local obstruction = castVerticalRay(
            x, y,
            floorZ + 0.15,
            floorZ + CONFIG.headroom,
            group
        )

        if obstruction then
            return false
        end
    end

    return true
end

-- A map pin can sit at map height rather than at the actual floor. Scan the
-- surfaces around it and choose the walkable one closest to the pin's height.
local function findLandingFloor(x, y, targetZ)
    local surfaces = {}
    local fromZ = targetZ + CONFIG.surfaceSearch
    local bottomZ = targetZ - CONFIG.surfaceSearch

    while #surfaces < CONFIG.maxSurfaces and fromZ > bottomZ do
        local surfaceZ = castDown(x, y, fromZ, bottomZ)
        if not surfaceZ then
            break
        end

        table.insert(surfaces, surfaceZ)
        fromZ = surfaceZ - CONFIG.surfaceStep
    end

    local bestZ = nil
    local bestDifference = math.huge

    for index, surfaceZ in ipairs(surfaces) do
        local hasRoomAbove = index == 1
            or (surfaces[index - 1] - surfaceZ) >= CONFIG.headroom

        local difference = math.abs(surfaceZ - targetZ)
        if hasRoomAbove
            and difference < bestDifference
            and hasHeadroom(x, y, surfaceZ) then
            bestZ = surfaceZ
            bestDifference = difference
        end
    end

    return bestZ
end

local function finishAt(player, x, y, z, yaw, message)
    job = nil

    if teleportTo(player, x, y, z, yaw) then
        notify(message)
    else
        notify("Could not complete the teleport. Check the CET log.")
    end
end

local function startTeleport()
    if job then
        notify("A teleport is already in progress.")
        return
    end

    local player = Game.GetPlayer()
    if not player then
        notify("V is not available right now.")
        return
    end

    if player:GetMountedVehicle() then
        notify("Exit the vehicle before using waypoint travel.")
        return
    end

    local ok, pin, reason = pcall(getWaypoint)
    if not ok then
        notify("Could not read the map waypoint: " .. tostring(pin))
        return
    end

    if not pin then
        notify(reason or "No map waypoint is being tracked.")
        return
    end

    local position = pin:GetWorldPosition()
    if not position then
        notify("The tracked map marker has no world position.")
        return
    end

    local origin = player:GetWorldPosition()
    local yaw = player:GetWorldYaw()

    job = {
        x = position.x,
        y = position.y,
        targetZ = position.z,
        holdZ = position.z + CONFIG.holdHeight,
        originX = origin.x,
        originY = origin.y,
        originZ = origin.z,
        yaw = yaw,
        elapsed = 0,
        retryAfter = CONFIG.loadDelay,
        stableFor = 0,
        lastFloorZ = nil
    }

    if not teleportTo(player, job.x, job.y, job.holdZ, yaw) then
        job = nil
        notify("Could not start the teleport. Check the CET log.")
        return
    end

    notify("Travelling to your map waypoint...")
end

registerHotkey(
    "NightCityQuickTravel_TeleportWaypoint",
    "NightCityQuickTravel — Teleport to map waypoint",
    startTeleport
)

registerForEvent("onInit", function()
    job = nil
    log("Loaded. Assign the teleport key in CET → Bindings.")
end)

registerForEvent("onUpdate", function(deltaTime)
    if not job then
        return
    end

    local player = Game.GetPlayer()
    if not player then
        job = nil
        return
    end

    local dt = tonumber(deltaTime) or 0
    job.elapsed = job.elapsed + dt
    job.retryAfter = job.retryAfter - dt

    if job.elapsed < CONFIG.timeout and job.retryAfter <= 0 then
        job.retryAfter = CONFIG.retryInterval

        local ok, floorZ = pcall(findLandingFloor, job.x, job.y, job.targetZ)
        if ok and floorZ then
            if job.lastFloorZ and math.abs(floorZ - job.lastFloorZ) < 0.1 then
                job.stableFor = job.stableFor + CONFIG.retryInterval
            else
                job.stableFor = 0
            end

            job.lastFloorZ = floorZ

            if job.stableFor >= CONFIG.settleTime then
                finishAt(
                    player,
                    job.x, job.y,
                    floorZ + CONFIG.landingOffset,
                    job.yaw,
                    "Arrived at the waypoint."
                )
                return
            end
        else
            job.lastFloorZ = nil
            job.stableFor = 0
        end

        -- Reassert the hold position so V does not fall while the floor streams in.
        teleportTo(player, job.x, job.y, job.holdZ, job.yaw)
    end

    if job and job.elapsed >= CONFIG.timeout then
        local current = job
        finishAt(
            player,
            current.originX, current.originY, current.originZ,
            current.yaw,
            "The destination did not load safely. Returned to your starting point."
        )
    end
end)

-- Native CET overlay window.
-- CET calls onDraw while its overlay is open, so this panel appears alongside
-- the built-in Console / Bindings / Settings pages without extra dependencies.
registerForEvent("onDraw", function()
    if ImGui.Begin("Night City Quick Travel", ImGuiWindowFlags.AlwaysAutoResize) then
        ImGui.Text("Fast travel to your tracked map waypoint.")
        ImGui.Separator()

        if job then
            ImGui.Text("Status: TRAVEL IN PROGRESS")
            ImGui.Text(string.format(
                "Destination: %.1f, %.1f, %.1f",
                job.x, job.y, job.targetZ
            ))

            if ImGui.Button("Cancel and return to starting point", 260, 32) then
                local current = job
                local player = Game.GetPlayer()

                if player then
                    finishAt(
                        player,
                        current.originX, current.originY, current.originZ,
                        current.yaw,
                        "Teleport cancelled. Returned to your starting point."
                    )
                else
                    job = nil
                    notify("Teleport cancelled.")
                end
            end
        else
            local player = Game.GetPlayer()
            if player then
                ImGui.Text("Status: READY")
            else
                ImGui.Text("Status: Waiting for player")
            end

            ImGui.Text("1. Place a marker on the world map.")
            ImGui.Text("2. Track the marker and return to the game.")

            if ImGui.Button("TELEPORT TO WAYPOINT", 260, 36) then
                startTeleport()
            end
        end

        ImGui.Separator()
        ImGui.Text("You can also use your assigned CET hotkey.")
        ImGui.Text("Configure it in the CET Overlay > Bindings tab.")
    end

    ImGui.End()
end)


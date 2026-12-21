-- Night City Quick Travel
-- Cyberpunk 2077 / Cyber Engine Tweaks
--
-- Set a map waypoint, close the map, then use the CET hotkey.
-- This first prototype is deliberately on-foot only.

local MOD_NAME = "NightCityQuickTravel"

local CONFIG = {
    holdHeight = 3.0,       -- Keep V above the target while the area streams in.
    loadDelay = 0.75,       -- Give the destination a moment to load before checking the floor.
    retryInterval = 0.25,   -- Seconds between collision checks.
    settleTime = 0.4,       -- The detected floor must remain stable for this long.
    timeout = 8.0,          -- Give up and return to the starting position after this.
    rayAbove = 8.0,         -- Search this far above the waypoint.
    rayBelow = 24.0,        -- Search this far below the waypoint.
    landingOffset = 0.12,
    maxHeightDifference = 12.0,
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
    if trackedId then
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
    local from = Vector4.new(x, y, fromZ, 1.0)
    local to = Vector4.new(x, y, toZ, 1.0)
    local hit, trace = Game.GetSpatialQueriesSystem():SyncRaycastByCollisionGroup(
        from, to, group, false, false
    )

    if hit and trace and trace.position then
        return trace.position.z
    end

    return nil
end

local function hasHeadroom(x, y, floorZ)
    for _, group in ipairs(COLLISION_GROUPS) do
        local blocked = castVerticalRay(
            x, y,
            floorZ + 0.15,
            floorZ + CONFIG.headroom,
            group
        )

        if blocked then
            return false
        end
    end

    return true
end

local function findLandingFloor(x, y, targetZ)
    local bestZ = nil
    local bestDifference = math.huge

    for _, group in ipairs(COLLISION_GROUPS) do
        local floorZ = castVerticalRay(
            x, y,
            targetZ + CONFIG.rayAbove,
            targetZ - CONFIG.rayBelow,
            group
        )

        if floorZ then
            local difference = math.abs(floorZ - targetZ)
            if difference <= CONFIG.maxHeightDifference
                and difference < bestDifference
                and hasHeadroom(x, y, floorZ) then
                bestZ = floorZ
                bestDifference = difference
            end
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

    local mountedVehicle = player:GetMountedVehicle()
    if mountedVehicle then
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

    -- Keep V at the destination while the streamed world settles.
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

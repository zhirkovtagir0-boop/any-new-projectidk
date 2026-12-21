-- Night City Quick Travel
-- Cyberpunk 2077 / Cyber Engine Tweaks
--
-- Set and track a waypoint on the world map, then use the CET panel or hotkey.
-- Options are saved to settings.cfg beside this file.

local MOD_NAME = "NightCityQuickTravel"
local SETTINGS_FILE = "settings.cfg"

local CONFIG = {
    holdHeight = 3.0,
    vehicleHoldExtra = 1.0,
    loadDelay = 0.75,
    retryInterval = 0.5,
    settleTime = 0.5,
    timeout = 8.0,
    surfaceSearch = 80.0,
    surfaceStep = 0.35,
    maxSurfaces = 40,
    landingOffset = 0.12,
    vehicleLift = 0.55,
    headroom = 1.8,
    vehicleHeadroom = 3.0,
    vehicleFootprintX = 1.15,
    vehicleFootprintY = 2.15,
    vehicleGroundTolerance = 0.85,
    confirmationTimeout = 8.0,
    sceneTierBlockThreshold = 3
}

local DEFAULT_SETTINGS = {
    transportVehicle = false,
    requireConfirmation = true,
    blockDuringScenes = true,
    blockDuringAnimations = true
}

local SETTING_ORDER = {
    "transportVehicle",
    "requireConfirmation",
    "blockDuringScenes",
    "blockDuringAnimations"
}

local settings = {}
local COLLISION_GROUPS = { "Static", "Terrain" }
local job = nil
local pendingConfirmation = false
local confirmationTime = 0
local overlayOpen = false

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

local function resetSettings()
    settings = {}
    for key, value in pairs(DEFAULT_SETTINGS) do
        settings[key] = value
    end
end

local function loadSettings()
    resetSettings()

    local ok, err = pcall(function()
        local file = io.open(SETTINGS_FILE, "r")
        if not file then
            return
        end

        for line in file:lines() do
            local key, value = line:match("^%s*([%w_]+)%s*=%s*(%w+)%s*$")
            if key and DEFAULT_SETTINGS[key] ~= nil then
                if value == "true" or value == "1" then
                    settings[key] = true
                elseif value == "false" or value == "0" then
                    settings[key] = false
                end
            end
        end

        file:close()
    end)

    if not ok then
        log("Could not load settings: " .. tostring(err))
    end
end

local function saveSettings()
    local ok, result = pcall(function()
        local file, err = io.open(SETTINGS_FILE, "w")
        if not file then
            error(err or "could not open settings file")
        end

        file:write("# Night City Quick Travel settings. Edited by the CET panel.\n")
        for _, key in ipairs(SETTING_ORDER) do
            file:write(key .. "=" .. tostring(settings[key] == true) .. "\n")
        end
        file:close()
    end)

    if not ok then
        log("Could not save settings: " .. tostring(result))
        return false
    end

    return true
end

local function setSetting(key, value)
    if DEFAULT_SETTINGS[key] == nil then
        return
    end

    settings[key] = value == true
    if key == "requireConfirmation" and not settings[key] then
        pendingConfirmation = false
        confirmationTime = 0
    end

    saveSettings()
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

-- Read the same player-state blackboard used by the game and by the CET GameUI
-- state observer. SceneTier >= 3 is treated as a restricted scene.
local function getPlayerState(player)
    local defs = Game.GetAllBlackboardDefs()
    local psmDef = defs and defs.PlayerStateMachine
    if not psmDef then
        return nil, "Player state definitions are unavailable."
    end

    local blackboardSystem = Game.GetBlackboardSystem()
    if not blackboardSystem then
        return nil, "Player state blackboard is unavailable."
    end

    local blackboard = blackboardSystem:GetLocalInstanced(player:GetEntityID(), psmDef)
    if not blackboard then
        return nil, "Player state blackboard is unavailable."
    end

    return {
        sceneTier = blackboard:GetInt(psmDef.SceneTier),
        loreAnimation = blackboard:GetBool(psmDef.IsInLoreAnimationScene),
        workspot = blackboard:GetInt(psmDef.IsInWorkspot),
        takedown = blackboard:GetInt(psmDef.Takedown)
    }
end

local function checkSafety(player)
    if not settings.blockDuringScenes and not settings.blockDuringAnimations then
        return true
    end

    local ok, state, reason = pcall(getPlayerState, player)
    if not ok then
        return false, "Safety check failed; teleport was blocked."
    end

    if not state then
        return false, reason or "Could not verify V's current state; teleport was blocked."
    end

    if settings.blockDuringScenes
        and state.sceneTier >= CONFIG.sceneTierBlockThreshold then
        return false, "Teleport is locked during cutscenes or restricted scenes."
    end

    if settings.blockDuringAnimations then
        if state.loreAnimation then
            return false, "Teleport is locked during a scripted V animation."
        end

        if state.workspot and state.workspot ~= 0 then
            return false, "Teleport is locked while V is using a workspot."
        end

        if state.takedown and state.takedown ~= 0 then
            return false, "Teleport is locked during a takedown animation."
        end

        -- WorkspotSystem is an additional check for interaction animations.
        local workspotOk, workspotActive = pcall(function()
            local system = Game.GetWorkspotSystem()
            return system and system:IsActorInWorkspot(player) or false
        end)

        if workspotOk and workspotActive then
            return false, "Teleport is locked while V is playing a workspot animation."
        end
    end

    return true
end

local function resolveTeleport()
    local player = Game.GetPlayer()
    if not player then
        return nil, "V is not available right now."
    end

    if player:IsDead() then
        return nil, "Teleport is unavailable while V is incapacitated."
    end

    local safe, safetyReason = checkSafety(player)
    if not safe then
        return nil, safetyReason
    end

    local vehicle = player:GetMountedVehicle()
    if vehicle and not settings.transportVehicle then
        return nil, "Exit the vehicle or enable 'Transport vehicle with V' in the mod settings."
    end

    local object = vehicle or player
    local pin, pinReason = getWaypoint()
    if not pin then
        return nil, pinReason
    end

    local position = pin:GetWorldPosition()
    if not position then
        return nil, "The tracked map marker has no world position."
    end

    local origin = object:GetWorldPosition()
    local yaw = player:GetWorldYaw()

    if vehicle then
        local yawOk, vehicleYaw = pcall(function()
            return vehicle:GetWorldYaw()
        end)
        if yawOk and vehicleYaw then
            yaw = vehicleYaw
        end
    end

    return {
        player = player,
        object = object,
        isVehicle = vehicle ~= nil,
        x = position.x,
        y = position.y,
        targetZ = position.z,
        originX = origin.x,
        originY = origin.y,
        originZ = origin.z,
        yaw = yaw
    }
end

local function teleportTo(object, x, y, z, yaw)
    local ok, err = pcall(function()
        Game.GetTeleportationFacility():Teleport(
            object,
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

local function hasHeadroom(x, y, floorZ, isVehicle)
    local clearance = isVehicle and CONFIG.vehicleHeadroom or CONFIG.headroom

    for _, group in ipairs(COLLISION_GROUPS) do
        local obstruction = castVerticalRay(
            x, y,
            floorZ + 0.15,
            floorZ + clearance,
            group
        )

        if obstruction then
            return false
        end
    end

    return true
end

local function hasVehicleClearance(x, y, floorZ)
    local offsets = {
        { 0, 0 },
        { CONFIG.vehicleFootprintX, 0 },
        { -CONFIG.vehicleFootprintX, 0 },
        { 0, CONFIG.vehicleFootprintY },
        { 0, -CONFIG.vehicleFootprintY }
    }

    for _, offset in ipairs(offsets) do
        local px = x + offset[1]
        local py = y + offset[2]
        local nearbyFloor = castDown(px, py, floorZ + 1.5, floorZ - 1.5)

        if not nearbyFloor
            or math.abs(nearbyFloor - floorZ) > CONFIG.vehicleGroundTolerance
            or not hasHeadroom(px, py, nearbyFloor, true) then
            return false
        end
    end

    return true
end

-- A map pin can sit at map height rather than at the actual floor. Scan the
-- surfaces around it and choose the walkable one closest to the pin's height.
local function findLandingFloor(x, y, targetZ, isVehicle)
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
            or (surfaces[index - 1] - surfaceZ) >= (isVehicle and CONFIG.vehicleHeadroom or CONFIG.headroom)

        local difference = math.abs(surfaceZ - targetZ)
        local isClear = hasRoomAbove and hasHeadroom(x, y, surfaceZ, isVehicle)

        if isClear and isVehicle then
            isClear = hasVehicleClearance(x, y, surfaceZ)
        end

        if isClear and difference < bestDifference then
            bestZ = surfaceZ
            bestDifference = difference
        end
    end

    return bestZ
end

local function finishAt(object, x, y, z, yaw, message)
    job = nil

    if teleportTo(object, x, y, z, yaw) then
        notify(message)
    else
        notify("Could not complete the teleport. Check the CET log.")
    end
end

local function beginTeleport(context)
    pendingConfirmation = false
    confirmationTime = 0

    local extraHeight = context.isVehicle and CONFIG.vehicleLift or 0
    local holdExtra = context.isVehicle and CONFIG.vehicleHoldExtra or 0

    job = {
        object = context.object,
        isVehicle = context.isVehicle,
        x = context.x,
        y = context.y,
        targetZ = context.targetZ,
        holdZ = context.targetZ + CONFIG.holdHeight + holdExtra,
        originX = context.originX,
        originY = context.originY,
        originZ = context.originZ,
        yaw = context.yaw,
        landingOffset = CONFIG.landingOffset + extraHeight,
        elapsed = 0,
        retryAfter = CONFIG.loadDelay,
        stableFor = 0,
        lastFloorZ = nil
    }

    if not teleportTo(job.object, job.x, job.y, job.holdZ, job.yaw) then
        job = nil
        notify("Could not start the teleport. Check the CET log.")
        return
    end

    if context.isVehicle then
        notify("Travelling to waypoint with your vehicle...")
    else
        notify("Travelling to your map waypoint...")
    end
end

local function startTeleport()
    local ok, context, reason = pcall(resolveTeleport)
    if not ok then
        notify("Could not prepare teleport: " .. tostring(context))
        return
    end

    if not context then
        notify(reason or "Teleport could not be prepared.")
        return
    end

    beginTeleport(context)
end

local function requestTeleport(source)
    if job then
        notify("A teleport is already in progress.")
        return
    end

    -- Pressing the hotkey a second time confirms the pending request.
    if pendingConfirmation and source == "hotkey" then
        startTeleport()
        return
    end

    local ok, context, reason = pcall(resolveTeleport)
    if not ok then
        notify("Could not prepare teleport: " .. tostring(context))
        return
    end

    if not context then
        notify(reason or "Teleport could not be prepared.")
        return
    end

    if settings.requireConfirmation then
        pendingConfirmation = true
        confirmationTime = CONFIG.confirmationTimeout
        notify("Teleport ready. Confirm it in the CET panel or press the hotkey again.")
        return
    end

    beginTeleport(context)
end

local function drawSetting(label, key)
    local value, changed = ImGui.Checkbox(label, settings[key])
    if changed then
        setSetting(key, value)
    end
end

registerHotkey(
    "NightCityQuickTravel_TeleportWaypoint",
    "NightCityQuickTravel — Teleport to map waypoint",
    function()
        requestTeleport("hotkey")
    end
)

registerForEvent("onOverlayOpen", function()
    overlayOpen = true
end)

registerForEvent("onOverlayClose", function()
    overlayOpen = false
end)

registerForEvent("onInit", function()
    overlayOpen = false
    job = nil
    pendingConfirmation = false
    confirmationTime = 0
    loadSettings()
    log("Loaded. Configure travel options in the CET panel.")
end)

registerForEvent("onUpdate", function(deltaTime)
    local dt = tonumber(deltaTime) or 0

    if pendingConfirmation then
        confirmationTime = confirmationTime - dt
        if confirmationTime <= 0 then
            pendingConfirmation = false
            confirmationTime = 0
            log("Pending teleport confirmation expired.")
        end
    end

    if not job then
        return
    end

    local player = Game.GetPlayer()
    if not player then
        job = nil
        return
    end

    -- If a restricted scene or animation begins during the streaming phase,
    -- abort and return the moved object to its original position.
    local safe, safetyReason = checkSafety(player)
    if not safe then
        local current = job
        finishAt(
            current.object,
            current.originX, current.originY, current.originZ,
            current.yaw,
            "Travel interrupted: " .. tostring(safetyReason) .. " Returned to the starting point."
        )
        return
    end

    job.elapsed = job.elapsed + dt
    job.retryAfter = job.retryAfter - dt

    if job.elapsed < CONFIG.timeout and job.retryAfter <= 0 then
        job.retryAfter = CONFIG.retryInterval

        local ok, floorZ = pcall(
            findLandingFloor,
            job.x, job.y, job.targetZ, job.isVehicle
        )

        if ok and floorZ then
            if job.lastFloorZ and math.abs(floorZ - job.lastFloorZ) < 0.1 then
                job.stableFor = job.stableFor + CONFIG.retryInterval
            else
                job.stableFor = 0
            end

            job.lastFloorZ = floorZ

            if job.stableFor >= CONFIG.settleTime then
                local current = job
                finishAt(
                    current.object,
                    current.x, current.y,
                    floorZ + current.landingOffset,
                    current.yaw,
                    current.isVehicle and "Arrived with your vehicle." or "Arrived at the waypoint."
                )
                return
            end
        else
            job.lastFloorZ = nil
            job.stableFor = 0
        end

        -- Reassert the hold position so the player or vehicle does not fall
        -- while the destination is still streaming in.
        teleportTo(job.object, job.x, job.y, job.holdZ, job.yaw)
    end

    if job and job.elapsed >= CONFIG.timeout then
        local current = job
        finishAt(
            current.object,
            current.originX, current.originY, current.originZ,
            current.yaw,
            "The destination did not load safely. Returned to your starting point."
        )
    end
end)

registerForEvent("onDraw", function()
    -- CET calls onDraw continuously, including while its overlay is hidden.
    -- Do not submit the ImGui window unless the CET overlay is currently visible.
    if not overlayOpen then
        return
    end

    if ImGui.Begin("Night City Quick Travel", ImGuiWindowFlags.AlwaysAutoResize) then
        ImGui.Text("NIGHT CITY QUICK TRAVEL  /  v0.2.1")
        ImGui.Separator()

        if job then
            ImGui.Text("Status: TRAVEL IN PROGRESS")
            ImGui.Text(string.format(
                "Destination: %.1f, %.1f, %.1f",
                job.x, job.y, job.targetZ
            ))
            if job.isVehicle then
                ImGui.Text("Mode: Vehicle transport")
            else
                ImGui.Text("Mode: On foot")
            end

            if ImGui.Button("CANCEL AND RETURN", 260, 32) then
                local current = job
                finishAt(
                    current.object,
                    current.originX, current.originY, current.originZ,
                    current.yaw,
                    "Travel cancelled. Returned to the starting point."
                )
            end
        elseif pendingConfirmation then
            ImGui.Text("Status: CONFIRMATION REQUIRED")
            ImGui.Text(string.format("Request expires in %.1f seconds.", confirmationTime))
            ImGui.Text("Press the hotkey again or confirm below.")

            if ImGui.Button("CONFIRM TELEPORT", 260, 36) then
                startTeleport()
            end

            if ImGui.Button("CANCEL REQUEST", 260, 28) then
                pendingConfirmation = false
                confirmationTime = 0
                notify("Teleport request cancelled.")
            end
        else
            local player = Game.GetPlayer()
            if player then
                ImGui.Text("Status: READY")
            else
                ImGui.Text("Status: Waiting for player")
            end

            ImGui.Text("Set and track a marker on the world map.")
            if ImGui.Button("REQUEST TELEPORT", 260, 36) then
                requestTeleport("panel")
            end
        end

        ImGui.Separator()
        ImGui.Text("TRAVEL OPTIONS")
        drawSetting("Transport mounted vehicle with V", "transportVehicle")
        drawSetting("Require confirmation before teleport", "requireConfirmation")
        drawSetting("Block during cutscenes / restricted scenes", "blockDuringScenes")
        drawSetting("Block during V animations / workspots", "blockDuringAnimations")

        ImGui.Separator()
        ImGui.Text("Settings are saved automatically.")
        ImGui.Text("Hotkey: CET Overlay > Bindings.")
        if settings.transportVehicle then
            ImGui.Text("Vehicle mode is experimental; use open, level landing areas.")
        end
    end

    ImGui.End()
end)

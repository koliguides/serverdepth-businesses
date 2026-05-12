-- serverdepth_businesses | client/npcs.lua
-- Spawn, animate, and despawn business NPCs.
-- Uses NetworkRequestControlOfEntity so only the requesting client moves peds.

local SpawnedNPCs = {}  -- keyed by npc_id → { ped, business_id, anim_dict, anim_name, anim_flags }

-- ─────────────────────────────────────────────────────────────────────────────
-- Utility
-- ─────────────────────────────────────────────────────────────────────────────

local function DebugPrint(msg)
    if Config.Debug then
        print('^5[SD-Businesses NPCs]^7 ' .. tostring(msg))
    end
end

--- Load a ped model, waiting until it is loaded.
---@param model string | number
---@return number  hash
local function LoadModel(model)
    local hash = GetHashKey(model)
    if not IsModelValid(hash) then
        DebugPrint('Model not valid: ' .. tostring(model))
        return 0
    end
    RequestModel(hash)
    local timeout = 3000
    while not HasModelLoaded(hash) and timeout > 0 do
        Wait(100)
        timeout = timeout - 100
    end
    return hash
end

--- Load an animation dictionary, waiting until ready.
---@param dict string
---@return boolean
local function LoadAnimDict(dict)
    if not dict or dict == '' then return false end
    if HasAnimDictLoaded(dict) then return true end
    RequestAnimDict(dict)
    local timeout = 3000
    while not HasAnimDictLoaded(dict) and timeout > 0 do
        Wait(100)
        timeout = timeout - 100
    end
    return HasAnimDictLoaded(dict)
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Spawn a single NPC
-- ─────────────────────────────────────────────────────────────────────────────

---@param business_id number
---@param npcData table  { npc_id, model, coords, heading, anim_dict, anim_name, anim_flags, role, npc_name }
local function SpawnNPC(business_id, npcData)
    if not npcData or not npcData.coords then return end
    if SpawnedNPCs[npcData.npc_id] then return end  -- already spawned

    local hash = LoadModel(npcData.model or 'a_m_m_business_01')
    if hash == 0 then return end

    local ped = CreatePed(
        4,  -- PED_TYPE_CIVILIAN_MALE
        hash,
        npcData.coords.x,
        npcData.coords.y,
        npcData.coords.z - 1.0,  -- slight below to avoid floating
        npcData.heading or 0.0,
        false,  -- isNetwork (managed by this client only)
        true    -- bScriptHostPed
    )

    SetModelAsNoLongerNeeded(hash)

    if not DoesEntityExist(ped) then
        DebugPrint('Failed to create ped for NPC #' .. npcData.npc_id)
        return
    end

    -- NPC behaviour flags.
    SetPedCanRagdoll(ped, false)
    SetPedCanBeKnockedOffVehicle(ped, 1)
    SetBlockingOfNonTemporaryEvents(ped, true)
    SetPedFleeAttributes(ped, 0, false)
    SetPedCombatAttributes(ped, 17, true)   -- always fight (but blocked by events block)
    SetEntityInvincible(ped, false)
    SetPedIsTargetPriority(ped, false, 0)
    SetPedAsGroupMember(ped, GetPedGroupIndex(PlayerPedId()))
    SetPedNeverLeavesGroup(ped, true)

    -- Freeze at spawn position (they don't path).
    FreezeEntityPosition(ped, true)
    PlaceObjectOnGroundProperly(ped)

    -- Apply scenario / animation.
    if npcData.anim_dict and npcData.anim_name then
        local loaded = LoadAnimDict(npcData.anim_dict)
        if loaded then
            TaskPlayAnim(
                ped,
                npcData.anim_dict,
                npcData.anim_name,
                8.0,    -- blend in speed
                -8.0,   -- blend out speed
                -1,     -- duration (-1 = loop)
                npcData.anim_flags or 1,
                0,
                false, false, false
            )
        end
    else
        -- Fallback to ambient scenario.
        TaskStartScenarioInPlace(ped, 'WORLD_HUMAN_STAND_IMPATIENT', 0, true)
    end

    -- Store reference.
    SpawnedNPCs[npcData.npc_id] = {
        ped         = ped,
        business_id = business_id,
        anim_dict   = npcData.anim_dict,
        anim_name   = npcData.anim_name,
        anim_flags  = npcData.anim_flags or 1,
        role        = npcData.role,
        npc_name    = npcData.npc_name,
    }

    DebugPrint(('Spawned NPC #%d (%s) at (%.1f, %.1f, %.1f)'):format(
        npcData.npc_id, npcData.npc_name,
        npcData.coords.x, npcData.coords.y, npcData.coords.z))
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Despawn a single NPC
-- ─────────────────────────────────────────────────────────────────────────────

---@param npc_id number
local function DespawnNPC(npc_id)
    local entry = SpawnedNPCs[npc_id]
    if not entry then return end

    local ped = entry.ped
    if DoesEntityExist(ped) then
        ClearPedTasks(ped)
        DeletePed(ped)
    end

    SpawnedNPCs[npc_id] = nil
    DebugPrint('Despawned NPC #' .. npc_id)
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Despawn all NPCs belonging to a business
-- ─────────────────────────────────────────────────────────────────────────────

local function DespawnBusinessNPCs(business_id)
    for npc_id, entry in pairs(SpawnedNPCs) do
        if entry.business_id == business_id then
            DespawnNPC(npc_id)
        end
    end
end

-- ─────────────────────────────────────────────────────────────────────────────
-- NPC animation health-check thread
-- Re-plays animation if it stops (e.g. after collision or script interruption).
-- ─────────────────────────────────────────────────────────────────────────────

CreateThread(function()
    while true do
        Wait(5000)
        for npc_id, entry in pairs(SpawnedNPCs) do
            local ped = entry.ped
            if DoesEntityExist(ped) then
                -- Re-freeze in case something bumped them.
                FreezeEntityPosition(ped, true)

                -- Re-apply animation if it stopped.
                if entry.anim_dict and entry.anim_name then
                    if not IsEntityPlayingAnim(ped, entry.anim_dict, entry.anim_name, 3) then
                        local loaded = LoadAnimDict(entry.anim_dict)
                        if loaded then
                            TaskPlayAnim(ped, entry.anim_dict, entry.anim_name,
                                8.0, -8.0, -1, entry.anim_flags or 1, 0, false, false, false)
                        end
                    end
                end
            else
                -- Ped was deleted externally (e.g. server kill).
                SpawnedNPCs[npc_id] = nil
            end
        end
    end
end)

-- ─────────────────────────────────────────────────────────────────────────────
-- NPC serve-customer animation (turn toward player for a moment)
-- ─────────────────────────────────────────────────────────────────────────────

RegisterNetEvent('sd_businesses:client:npcServeCustomer', function(business_id, role, customer_src)
    -- Find a spawned NPC with the matching role in this business.
    for _, entry in pairs(SpawnedNPCs) do
        if entry.business_id == business_id and entry.role == role then
            local ped = entry.ped
            if DoesEntityExist(ped) then
                -- Brief "look at" gesture.
                SetTimeout(500, function()
                    if DoesEntityExist(ped) then
                        TaskPlayAnim(ped, 'mp_common', 'givetake1_a', 8.0, -8.0, 2000, 0, 0, false, false, false)
                        -- Resume work anim after service.
                        SetTimeout(2500, function()
                            if DoesEntityExist(ped) and entry.anim_dict and entry.anim_name then
                                local loaded = LoadAnimDict(entry.anim_dict)
                                if loaded then
                                    TaskPlayAnim(ped, entry.anim_dict, entry.anim_name,
                                        8.0, -8.0, -1, entry.anim_flags or 1, 0, false, false, false)
                                end
                            end
                        end)
                    end
                end)
            end
            break
        end
    end
end)

-- ─────────────────────────────────────────────────────────────────────────────
-- Network events — from server
-- ─────────────────────────────────────────────────────────────────────────────

--- Receive full spawn list when entering a zone.
RegisterNetEvent('sd_businesses:client:spawnNPCList', function(business_id, npcList)
    -- Despawn any stale NPCs for this business first.
    DespawnBusinessNPCs(business_id)

    for _, npcData in ipairs(npcList) do
        SpawnNPC(business_id, npcData)
    end
end)

--- Spawn a single newly hired NPC.
RegisterNetEvent('sd_businesses:client:spawnNPC', function(business_id, npcData)
    SpawnNPC(business_id, npcData)
end)

--- Despawn a fired NPC.
RegisterNetEvent('sd_businesses:client:despawnNPC', function(business_id, npc_id)
    DespawnNPC(npc_id)
end)

--- When player leaves a zone, despawn NPCs (they'll re-spawn on next entry).
AddEventHandler('sd_businesses:client:leftZone', function(zone_id)
    -- Find business_id for this zone.
    for _, entry in pairs(SpawnedNPCs) do
        local biz = GetBusinessByZoneClient(zone_id)
        if biz and entry.business_id == biz.id then
            DespawnNPC(entry)
        end
    end
    -- Safer: despawn all NPCs from all businesses when leaving ANY zone
    -- (since a player can only be in one zone at a time).
    -- We'll despawn all and let the next zone entry re-populate.
    for npc_id, _ in pairs(SpawnedNPCs) do
        DespawnNPC(npc_id)
    end
end)

--- Helper used above to look up business data by zone on the client.
function GetBusinessByZoneClient(zone_id)
    -- BusinessData is defined in main.lua; access via globals.
    if BusinessData then
        return BusinessData[zone_id]
    end
    return nil
end

DebugPrint('npcs.lua loaded.')

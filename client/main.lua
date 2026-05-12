-- serverdepth_businesses | client/main.lua
-- Zone proximity, map blips, ox_target setup, NUI trigger.

local ActiveBlips     = {}   -- blip handles keyed by zone_id
local BusinessData    = {}   -- full list received from server, keyed by zone_id
local CurrentZone     = nil  -- zone_id the local player is currently inside
local NuiOpen         = false

-- ─────────────────────────────────────────────────────────────────────────────
-- Utility
-- ─────────────────────────────────────────────────────────────────────────────

local function DebugPrint(msg)
    if Config.Debug then
        print('^5[SD-Businesses Client]^7 ' .. tostring(msg))
    end
end

--- Find a zone config by zone_id.
---@param zone_id string
---@return table|nil
local function GetZoneConfig(zone_id)
    for _, z in ipairs(Config.RegisterBusinessZones) do
        if z.zone_id == zone_id then return z end
    end
    return nil
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Blip management
-- ─────────────────────────────────────────────────────────────────────────────

local function CreateBlipForBusiness(biz)
    if ActiveBlips[biz.zone_id] then
        RemoveBlip(ActiveBlips[biz.zone_id])
        ActiveBlips[biz.zone_id] = nil
    end

    local zoneConf = GetZoneConfig(biz.zone_id)
    if not zoneConf then return end

    local bt = BusinessTypes[biz.business_type]
    if not bt then return end

    local blip = AddBlipForCoord(zoneConf.blip_coords.x, zoneConf.blip_coords.y, zoneConf.blip_coords.z)
    SetBlipSprite(blip, bt.blip_sprite)
    SetBlipColour(blip, biz.is_owned and bt.blip_color or 4)  -- grey if unowned
    SetBlipScale(blip, bt.blip_scale)
    SetBlipAsShortRange(blip, true)

    local label = biz.business_name
    if not biz.is_owned then
        label = label .. ' [FOR SALE]'
    elseif biz.for_sale then
        label = label .. ' [MARKETPLACE]'
    end
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentString(label)
    EndTextCommandSetBlipName(blip)

    ActiveBlips[biz.zone_id] = blip
end

local function RemoveAllBlips()
    for _, blip in pairs(ActiveBlips) do
        if DoesBlipExist(blip) then
            RemoveBlip(blip)
        end
    end
    ActiveBlips = {}
end

-- ─────────────────────────────────────────────────────────────────────────────
-- ox_target zone setup
-- ─────────────────────────────────────────────────────────────────────────────

local function BuildTargetOptions(biz)
    local bt      = BusinessTypes[biz.business_type]
    if not bt then return {} end

    local options = {}

    -- Owner-only: open dashboard.
    options[#options + 1] = {
        name     = 'sd_biz_dashboard_' .. biz.zone_id,
        label    = 'Business Dashboard',
        icon     = 'fas fa-chart-bar',
        groups   = {},  -- all players can see, owner check done on click
        canInteract = function()
            -- Only show if this player is the owner (client-side hint — server still validates).
            return BusinessData[biz.zone_id] and BusinessData[biz.zone_id].is_owned
        end,
        onSelect = function()
            TriggerServerEvent('sd_businesses:server:openDashboardRequest', biz.id)
        end,
    }

    -- Purchase if unowned.
    options[#options + 1] = {
        name  = 'sd_biz_buy_' .. biz.zone_id,
        label = ('Purchase %s'):format(biz.business_name),
        icon  = 'fas fa-store',
        canInteract = function()
            local d = BusinessData[biz.zone_id]
            return d and not d.is_owned
        end,
        onSelect = function()
            TriggerServerEvent('sd_businesses:server:purchaseBusiness', biz.zone_id)
        end,
    }

    -- Customer interaction (if business is owned and has interaction defined).
    if bt.customer_interaction then
        local ci = bt.customer_interaction
        options[#options + 1] = {
            name  = 'sd_biz_customer_' .. biz.zone_id,
            label = ci.label or 'Interact',
            icon  = 'fas fa-concierge-bell',
            canInteract = function()
                local d = BusinessData[biz.zone_id]
                return d and d.is_owned
            end,
            onSelect = function()
                -- Open the customer purchase menu.
                TriggerEvent('sd_businesses:client:openCustomerMenu', biz)
            end,
        }
    end

    return options
end

local function RegisterTargetZone(zone_conf, biz)
    local ok = pcall(function()
        exports['ox_target']:addSphereZone({
            coords  = zone_conf.coords,
            radius  = Config.BusinessZoneRadius,
            name    = 'sd_biz_zone_' .. zone_conf.zone_id,
            options = BuildTargetOptions(biz),
            debug   = Config.Debug,
        })
    end)
    if not ok then
        DebugPrint('ox_target not available; falling back to proximity prompt.')
    end
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Proximity zone thread (enter / exit detection for NPC spawning)
-- ─────────────────────────────────────────────────────────────────────────────

local function GetNearestBusiness()
    local playerCoords = GetEntityCoords(PlayerPedId())
    local nearest      = nil
    local nearestDist  = Config.BusinessZoneRadius

    for zone_id, biz in pairs(BusinessData) do
        local zoneConf = GetZoneConfig(zone_id)
        if zoneConf then
            local dist = #(playerCoords - vector3(zoneConf.coords.x, zoneConf.coords.y, zoneConf.coords.z))
            if dist < nearestDist then
                nearestDist = dist
                nearest     = zone_id
            end
        end
    end

    return nearest
end

CreateThread(function()
    -- Wait for business list from server.
    while next(BusinessData) == nil do
        Wait(500)
    end

    while true do
        local sleep    = 1000
        local inRange  = GetNearestBusiness()

        if inRange ~= CurrentZone then
            if CurrentZone then
                -- Left the previous zone.
                TriggerServerEvent('sd_businesses:server:playerLeftZone', CurrentZone)
                TriggerEvent('sd_businesses:client:leftZone', CurrentZone)
                DebugPrint('Left zone: ' .. CurrentZone)
            end

            CurrentZone = inRange

            if CurrentZone then
                -- Entered a new zone.
                TriggerServerEvent('sd_businesses:server:playerEnteredZone', CurrentZone)
                TriggerEvent('sd_businesses:client:enteredZone', CurrentZone)
                DebugPrint('Entered zone: ' .. CurrentZone)
                sleep = 500
            end
        end

        if CurrentZone then sleep = 500 end

        Wait(sleep)
    end
end)

-- ─────────────────────────────────────────────────────────────────────────────
-- Customer purchase menu (ox_lib context menu)
-- ─────────────────────────────────────────────────────────────────────────────

AddEventHandler('sd_businesses:client:openCustomerMenu', function(biz)
    local bt = BusinessTypes[biz.business_type]
    if not bt then return end

    local priceList = bt.default_price_list or {}
    if #priceList == 0 then
        -- Passive business; no direct purchase menu.
        lib.notify({ title = biz.business_name, description = 'This business handles things automatically.', type = 'inform' })
        return
    end

    -- Build ox_lib context menu options.
    local menuOptions = {}
    for _, entry in ipairs(priceList) do
        menuOptions[#menuOptions + 1] = {
            title    = entry.label,
            description = ('$%d'):format(entry.price),
            onSelect = function()
                if biz.business_type == 'tattoo_parlor' then
                    TriggerServerEvent('sd_businesses:server:customerTattoo', biz.id, entry.label)
                elseif biz.business_type == 'garage' then
                    TriggerServerEvent('sd_businesses:server:customerRepair', biz.id, entry.label)
                elseif biz.business_type == 'car_wash' then
                    TriggerServerEvent('sd_businesses:server:customerWash', biz.id, entry.label)
                else
                    TriggerServerEvent('sd_businesses:server:customerBuy', biz.id, entry.item or entry.label)
                end
            end,
        }
    end

    lib.registerContext({
        id      = 'sd_biz_customer_menu',
        title   = biz.business_name,
        options = menuOptions,
    })
    lib.showContext('sd_biz_customer_menu')
end)

-- ─────────────────────────────────────────────────────────────────────────────
-- Vehicle repair (client-side)
-- ─────────────────────────────────────────────────────────────────────────────

RegisterNetEvent('sd_businesses:client:repairVehicle', function()
    local ped     = PlayerPedId()
    local vehicle = GetVehiclePedIsIn(ped, false)
    if vehicle ~= 0 and DoesEntityExist(vehicle) then
        SetVehicleFixed(vehicle)
        SetVehicleEngineHealth(vehicle, 1000.0)
        SetVehicleBodyHealth(vehicle, 1000.0)
    end
end)

-- ─────────────────────────────────────────────────────────────────────────────
-- Vehicle wash (client-side — make car clean)
-- ─────────────────────────────────────────────────────────────────────────────

RegisterNetEvent('sd_businesses:client:washVehicle', function()
    local ped     = PlayerPedId()
    local vehicle = GetVehiclePedIsIn(ped, false)
    if vehicle ~= 0 and DoesEntityExist(vehicle) then
        WashDecalsFromVehicle(vehicle, 1.0)
        SetVehicleDirtLevel(vehicle, 0.0)
    end
end)

-- ─────────────────────────────────────────────────────────────────────────────
-- Customer animation (short clip, non-blocking)
-- ─────────────────────────────────────────────────────────────────────────────

RegisterNetEvent('sd_businesses:client:playCustomerAnim', function(data)
    if not data or not data.dict or not data.name then return end
    local ped = PlayerPedId()
    lib.requestAnimDict(data.dict)
    TaskPlayAnim(ped, data.dict, data.name, 8.0, -8.0, data.duration or 2000, 0, 0, false, false, false)
end)

-- ─────────────────────────────────────────────────────────────────────────────
-- Receive full business list from server (on join / reconnect)
-- ─────────────────────────────────────────────────────────────────────────────

RegisterNetEvent('sd_businesses:client:receiveBusinessList', function(businesses)
    BusinessData = {}

    for _, biz in ipairs(businesses) do
        BusinessData[biz.zone_id] = biz
        CreateBlipForBusiness(biz)

        -- Register ox_target zone.
        local zoneConf = GetZoneConfig(biz.zone_id)
        if zoneConf then
            RegisterTargetZone(zoneConf, biz)
        end
    end

    DebugPrint('Received ' .. #businesses .. ' businesses.')
end)

-- ─────────────────────────────────────────────────────────────────────────────
-- Single business update (ownership change, upgrade, etc.)
-- ─────────────────────────────────────────────────────────────────────────────

RegisterNetEvent('sd_businesses:client:updateBusiness', function(biz)
    BusinessData[biz.zone_id] = biz
    CreateBlipForBusiness(biz)
    -- Rebuild target options in case ownership changed.
    local zoneConf = GetZoneConfig(biz.zone_id)
    if zoneConf then
        pcall(function()
            exports['ox_target']:removeZone('sd_biz_zone_' .. biz.zone_id)
        end)
        RegisterTargetZone(zoneConf, biz)
    end
end)

-- ─────────────────────────────────────────────────────────────────────────────
-- Open owner dashboard (server pushes this after /business)
-- ─────────────────────────────────────────────────────────────────────────────

RegisterNetEvent('sd_businesses:client:openDashboard', function(payload)
    if NuiOpen then return end
    TriggerEvent('sd_businesses:client:nuiOpenDashboard', payload)
end)

-- Dashboard request via ox_target.
RegisterNetEvent('sd_businesses:server:openDashboardRequest', function(payload)
    -- Server re-sends via sd_businesses:client:openDashboard.
end)

-- Alias: server also triggers /business via command → client openDashboard event.
AddEventHandler('sd_businesses:client:openDashboard', function(payload)
    TriggerEvent('sd_businesses:nui:openDashboard', payload)
end)

-- ─────────────────────────────────────────────────────────────────────────────
-- Business purchase result
-- ─────────────────────────────────────────────────────────────────────────────

RegisterNetEvent('sd_businesses:client:purchaseResult', function(result)
    if result.success then
        -- Dashboard will be pushed separately via openDashboard event.
    end
end)

-- ─────────────────────────────────────────────────────────────────────────────
-- Hire menu (ox_lib input dialog)
-- ─────────────────────────────────────────────────────────────────────────────

RegisterNetEvent('sd_businesses:client:openHireMenu', function(bizList)
    if not bizList or #bizList == 0 then return end

    -- If multiple businesses, pick first (or open a select).
    local targetBiz = bizList[1]

    if #bizList > 1 then
        local opts = {}
        for _, b in ipairs(bizList) do
            opts[#opts + 1] = { label = b.name, value = b.id }
        end
        local sel = lib.inputDialog('Select Business', {
            { type = 'select', label = 'Business', options = opts, required = true },
        })
        if not sel then return end
        for _, b in ipairs(bizList) do
            if b.id == sel[1] then targetBiz = b break end
        end
    end

    local bt = BusinessTypes[targetBiz.type]
    if not bt then return end

    -- Build role options.
    local roleOpts = {}
    local allRoles = {}
    for _, r in ipairs(bt.required_roles or {}) do allRoles[#allRoles + 1] = r end
    for _, r in ipairs(bt.optional_roles or {}) do allRoles[#allRoles + 1] = r end

    for _, roleKey in ipairs(allRoles) do
        local rc = Config.NPCRoles[roleKey]
        if rc then
            roleOpts[#roleOpts + 1] = { label = rc.label .. ' (base: $' .. rc.base_wage .. ')', value = roleKey }
        end
    end

    local input = lib.inputDialog('Hire Staff', {
        { type = 'select', label = 'Role',      options = roleOpts,      required = true },
        { type = 'input',  label = 'NPC Name',  placeholder = 'e.g. Mike', required = true },
        { type = 'number', label = 'Wage (per interval)', default = 100, min = 1, max = 9999 },
    })

    if not input then return end

    local role     = input[1]
    local npc_name = input[2]
    local wage     = tonumber(input[3]) or 100

    TriggerServerEvent('sd_businesses:server:hireNPC', targetBiz.id, role, npc_name, wage)
end)

-- ─────────────────────────────────────────────────────────────────────────────
-- Pick business for withdraw / deposit (multi-business owners)
-- ─────────────────────────────────────────────────────────────────────────────

RegisterNetEvent('sd_businesses:client:pickBusinessForWithdraw', function(bizList, amount)
    local opts = {}
    for _, b in ipairs(bizList) do
        opts[#opts + 1] = { label = ('%s ($%d in register)'):format(b.name, b.balance), value = b.id }
    end
    local sel = lib.inputDialog('Withdraw $' .. amount .. ' from:', {
        { type = 'select', label = 'Business', options = opts, required = true },
    })
    if not sel then return end
    TriggerServerEvent('sd_businesses:server:withdraw', sel[1], amount)
end)

RegisterNetEvent('sd_businesses:client:pickBusinessForDeposit', function(bizList, amount)
    local opts = {}
    for _, b in ipairs(bizList) do
        opts[#opts + 1] = { label = b.name, value = b.id }
    end
    local sel = lib.inputDialog('Deposit $' .. amount .. ' into:', {
        { type = 'select', label = 'Business', options = opts, required = true },
    })
    if not sel then return end
    TriggerServerEvent('sd_businesses:server:deposit', sel[1], amount)
end)

-- ─────────────────────────────────────────────────────────────────────────────
-- Robbery animation (client notified)
-- ─────────────────────────────────────────────────────────────────────────────

RegisterNetEvent('sd_businesses:client:businessRobbed', function(business_id, amount)
    -- Show a brief world notification to nearby players.
    lib.notify({ title = 'Business Robbery', description = 'A nearby business is being robbed!', type = 'error', duration = 8000 })
end)

DebugPrint('main.lua loaded.')

-- serverdepth_businesses | client/nui.lua
-- NUI bridge: sends data to HTML/JS and handles callbacks from the UI.

local NuiVisible      = false
local DashboardData   = nil  -- most recent dashboard payload from server

-- ─────────────────────────────────────────────────────────────────────────────
-- Open / close NUI
-- ─────────────────────────────────────────────────────────────────────────────

local function OpenNUI(screen, data)
    if NuiVisible then return end
    NuiVisible = true
    SetNuiFocus(true, true)
    SendNUIMessage({
        type   = 'open',
        screen = screen or 'dashboard',
        data   = data,
    })
end

local function CloseNUI()
    if not NuiVisible then return end
    NuiVisible = false
    SetNuiFocus(false, false)
    SendNUIMessage({ type = 'close' })
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Open dashboard
-- ─────────────────────────────────────────────────────────────────────────────

AddEventHandler('sd_businesses:nui:openDashboard', function(payload)
    DashboardData = payload
    -- Enrich with config data for the UI.
    local enriched = {
        businesses     = payload,
        business_types = BusinessTypes,
        npc_roles      = Config.NPCRoles,
        upgrade_tiers  = Config.UpgradeTiers,
    }
    OpenNUI('dashboard', enriched)
end)

-- Also register as a direct client event for compatibility.
RegisterNetEvent('sd_businesses:client:openDashboardNUI', function(payload)
    TriggerEvent('sd_businesses:nui:openDashboard', payload)
end)

-- ─────────────────────────────────────────────────────────────────────────────
-- Open marketplace (vacant businesses for sale)
-- ─────────────────────────────────────────────────────────────────────────────

local function OpenMarketplace()
    local zoneList = {}
    for _, zone in ipairs(Config.RegisterBusinessZones) do
        local bt = BusinessTypes[zone.business_type]
        -- BusinessData is populated in main.lua
        local bizState = (BusinessData and BusinessData[zone.zone_id]) or {}
        zoneList[#zoneList + 1] = {
            zone_id       = zone.zone_id,
            display_name  = zone.display_name,
            business_type = zone.business_type,
            type_label    = bt and bt.label or zone.business_type,
            purchase_cost = zone.purchase_cost or (bt and bt.purchase_cost) or 0,
            is_owned      = bizState.is_owned or false,
            for_sale      = bizState.for_sale or false,
            for_sale_price = bizState.for_sale_price,
            blip_sprite   = bt and bt.blip_sprite or 52,
        }
    end

    OpenNUI('marketplace', {
        zones          = zoneList,
        upgrade_tiers  = Config.UpgradeTiers,
    })
end

AddEventHandler('sd_businesses:client:openMarketplace', OpenMarketplace)

-- ─────────────────────────────────────────────────────────────────────────────
-- Stats refresh
-- ─────────────────────────────────────────────────────────────────────────────

RegisterNetEvent('sd_businesses:client:statsResult', function(stats)
    SendNUIMessage({ type = 'statsUpdate', data = stats })
end)

RegisterNetEvent('sd_businesses:client:balanceUpdate', function(result)
    SendNUIMessage({ type = 'balanceUpdate', data = result })
end)

RegisterNetEvent('sd_businesses:client:npcList', function(npcList)
    SendNUIMessage({ type = 'npcListUpdate', data = npcList })
end)

RegisterNetEvent('sd_businesses:client:hireResult', function(result)
    SendNUIMessage({ type = 'hireResult', data = result })
    if result.success then
        -- Refresh NPC list for the currently viewed business.
        if DashboardData and #DashboardData > 0 then
            TriggerServerEvent('sd_businesses:server:requestNPCList', DashboardData[1].id)
        end
    end
end)

RegisterNetEvent('sd_businesses:client:fireResult', function(result)
    SendNUIMessage({ type = 'fireResult', data = result })
end)

RegisterNetEvent('sd_businesses:client:upgradeResult', function(result)
    SendNUIMessage({ type = 'upgradeResult', data = result })
end)

-- ─────────────────────────────────────────────────────────────────────────────
-- NUI callbacks (from app.js → Lua)
-- ─────────────────────────────────────────────────────────────────────────────

-- Close the UI.
RegisterNUICallback('closeUI', function(data, cb)
    CloseNUI()
    cb({ ok = true })
end)

-- Fetch stats for a business.
RegisterNUICallback('requestStats', function(data, cb)
    TriggerServerEvent('sd_businesses:server:requestStats', data.business_id, data.time_range or '7d')
    cb({ ok = true })
end)

-- Withdraw money.
RegisterNUICallback('withdraw', function(data, cb)
    local amount = math.floor(tonumber(data.amount) or 0)
    if amount < 1 then
        cb({ ok = false, reason = 'Invalid amount.' })
        return
    end
    TriggerServerEvent('sd_businesses:server:withdraw', data.business_id, amount)
    cb({ ok = true })
end)

-- Deposit money.
RegisterNUICallback('deposit', function(data, cb)
    local amount = math.floor(tonumber(data.amount) or 0)
    if amount < 1 then
        cb({ ok = false, reason = 'Invalid amount.' })
        return
    end
    TriggerServerEvent('sd_businesses:server:deposit', data.business_id, amount)
    cb({ ok = true })
end)

-- Hire NPC.
RegisterNUICallback('hireNPC', function(data, cb)
    if not data.business_id or not data.role or not data.npc_name then
        cb({ ok = false, reason = 'Missing fields.' })
        return
    end
    local wage = math.floor(tonumber(data.wage) or 0)
    TriggerServerEvent('sd_businesses:server:hireNPC', data.business_id, data.role, data.npc_name, wage)
    cb({ ok = true })
end)

-- Fire NPC.
RegisterNUICallback('fireNPC', function(data, cb)
    TriggerServerEvent('sd_businesses:server:fireNPC', data.business_id, data.npc_id)
    cb({ ok = true })
end)

-- Set NPC wage.
RegisterNUICallback('setWage', function(data, cb)
    local wage = math.floor(tonumber(data.wage) or 0)
    if wage < 1 then
        cb({ ok = false, reason = 'Invalid wage.' })
        return
    end
    TriggerServerEvent('sd_businesses:server:setWage', data.business_id, data.npc_id, wage)
    cb({ ok = true })
end)

-- List business for sale.
RegisterNUICallback('listForSale', function(data, cb)
    local price = math.floor(tonumber(data.price) or 0)
    if price < 1 then
        cb({ ok = false, reason = 'Invalid price.' })
        return
    end
    TriggerServerEvent('sd_businesses:server:listForSale', data.business_id, price)
    cb({ ok = true })
end)

-- Delist business.
RegisterNUICallback('delistBusiness', function(data, cb)
    TriggerServerEvent('sd_businesses:server:delistBusiness', data.business_id)
    cb({ ok = true })
end)

-- Upgrade business.
RegisterNUICallback('upgradeBusiness', function(data, cb)
    TriggerServerEvent('sd_businesses:server:upgradeBusiness', data.business_id)
    cb({ ok = true })
end)

-- Purchase from marketplace.
RegisterNUICallback('purchaseBusiness', function(data, cb)
    TriggerServerEvent('sd_businesses:server:purchaseBusiness', data.zone_id)
    CloseNUI()
    cb({ ok = true })
end)

-- Open marketplace view (from dashboard link).
RegisterNUICallback('openMarketplace', function(data, cb)
    CloseNUI()
    Wait(200)
    OpenMarketplace()
    cb({ ok = true })
end)

-- ESC key closes NUI.
CreateThread(function()
    while true do
        Wait(0)
        if NuiVisible and IsControlJustReleased(0, 200) then -- ESCAPE
            CloseNUI()
        end
    end
end)

if Config.Debug then
    print('^5[SD-Businesses Client]^7 nui.lua loaded.')
end

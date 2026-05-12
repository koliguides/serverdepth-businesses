-- serverdepth_businesses | server/integration_reputation.lua
-- Optional integration with serverdepth_reputation.
-- All calls are wrapped in pcall so a missing dependency never crashes the resource.

if not Config.IntegrateReputation then
    if Config.Debug then
        print('^3[SD-Businesses]^7 Reputation integration disabled (Config.IntegrateReputation = false).')
    end
    return
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Dependency check
-- ─────────────────────────────────────────────────────────────────────────────

local repLoaded = false

CreateThread(function()
    Wait(2000)
    local state = GetResourceState('serverdepth_reputation')
    if state == 'started' then
        repLoaded = true
        if Config.Debug then
            print('^2[SD-Businesses]^7 serverdepth_reputation found — integration active.')
        end
    else
        print('^3[SD-Businesses]^7 serverdepth_reputation not running. Reputation features will be skipped.')
    end
end)

-- ─────────────────────────────────────────────────────────────────────────────
-- Helper: safely call reputation export
-- ─────────────────────────────────────────────────────────────────────────────

local function SafeRepExport(fnName, ...)
    if not repLoaded then return nil end
    local ok, result = pcall(function(...)
        return exports['serverdepth_reputation'][fnName](exports['serverdepth_reputation'], ...)
    end, ...)
    if ok then return result end
    return nil
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Customer discount (queried in customers.lua via Config.IntegrateReputation check)
-- ─────────────────────────────────────────────────────────────────────────────
-- customers.lua calls exports['serverdepth_reputation']:GetLegalTier(citizenid) directly
-- after checking Config.IntegrateReputation. This file provides the event-based hooks.

-- ─────────────────────────────────────────────────────────────────────────────
-- Passive legal_rep from owning a business (fires on every income tick)
-- ─────────────────────────────────────────────────────────────────────────────

AddEventHandler('sd_businesses:server:incomeTick', function(owner_citizenid, business_id, net_income)
    if not repLoaded or not owner_citizenid then return end
    if Config.ReputationPerTick <= 0 then return end

    local ok = pcall(function()
        exports['serverdepth_reputation']:AddLegalRep(owner_citizenid, Config.ReputationPerTick)
    end)
    if Config.Debug and ok then
        print(('[SD-Businesses] Added %d legal_rep to %s for income tick on biz #%d'):format(
            Config.ReputationPerTick, owner_citizenid, business_id))
    end
end)

-- ─────────────────────────────────────────────────────────────────────────────
-- Small legal_rep bonus on purchase
-- ─────────────────────────────────────────────────────────────────────────────

AddEventHandler('sd_businesses:server:businessPurchased', function(citizenid, business_id)
    if not repLoaded or not citizenid then return end
    pcall(function()
        exports['serverdepth_reputation']:AddLegalRep(citizenid, 10)
    end)
end)

-- ─────────────────────────────────────────────────────────────────────────────
-- Robbery gate (Config.AllowRobberies must be true)
-- ─────────────────────────────────────────────────────────────────────────────

--- Server-authoritative robbery attempt validator.
--- Called from client via net event.
---@param src number        attacker
---@param business_id number
RegisterNetEvent('sd_businesses:server:attemptRobbery', function(business_id)
    local src = source

    if not Config.AllowRobberies then
        Framework.Notify(src, 'Business robberies are not enabled on this server.', 'error')
        return
    end

    local citizenid = Framework.GetCitizenId(src)
    if not citizenid then return end

    -- Check criminal tier.
    local allowed = false
    if repLoaded then
        local ok, tier = pcall(function()
            return exports['serverdepth_reputation']:GetCriminalTier(citizenid)
        end)
        if ok and tier then
            -- Simple tier hierarchy — expand based on serverdepth_reputation's actual tier names.
            local tierOrder = {
                Clean   = 1, Suspect = 2, Known = 3,
                Wanted  = 4, Notorious = 5, Kingpin = 6,
            }
            local minOrder = tierOrder[Config.RobberyMinTier] or 4
            local actorOrder = tierOrder[tier] or 0
            allowed = actorOrder >= minOrder
        end
    else
        -- If rep not loaded and robberies enabled, allow by default.
        allowed = true
    end

    if not allowed then
        Framework.Notify(src, 'Your reputation is not high enough to rob this business.', 'error')
        return
    end

    local biz = GetBusinessById(business_id)
    if not biz or not biz.owner_citizenid then
        Framework.Notify(src, 'Nothing here to rob.', 'error')
        return
    end

    if biz.cash_balance < 100 then
        Framework.Notify(src, 'The business register is nearly empty.', 'error')
        return
    end

    -- Steal 30-60% of cash balance.
    local pct    = 0.30 + math.random() * 0.30
    local stolen = math.floor(biz.cash_balance * pct)
    stolen       = math.max(50, math.min(stolen, 5000))  -- cap at $5000 per heist

    biz.cash_balance = biz.cash_balance - stolen
    MarkBusinessDirty(business_id)

    Framework.AddCash(src, stolen, 'Business robbery')
    Framework.Notify(src, ('You grabbed $%d from the register!'):format(stolen), 'success')

    MySQL.query(
        [[INSERT INTO `business_transactions`
            (`business_id`,`type`,`amount`,`actor_citizenid`,`notes`)
          VALUES (?,?,?,?,?)]],
        { business_id, 'robbery_loss', -stolen, citizenid, 'Robbery' }
    )

    -- Add criminal rep for successful robbery.
    if repLoaded then
        pcall(function()
            exports['serverdepth_reputation']:AddCriminalRep(citizenid, 15)
        end)
    end

    -- Notify owner if online.
    local allPlayers = Framework.GetAllPlayers()
    for _, p in ipairs(allPlayers) do
        if p.citizenid == biz.owner_citizenid then
            Framework.Notify(p.src, ('Your business "%s" was robbed! $%d stolen.'):format(biz.business_name, stolen), 'error', 15000)
            break
        end
    end

    -- Broadcast robbery event for police dispatch (other scripts can hook this).
    TriggerEvent('sd_businesses:server:businessRobbed', business_id, citizenid, stolen)
    TriggerClientEvent('sd_businesses:client:businessRobbed', -1, business_id, stolen)

    if Config.Debug then
        print(('[SD-Businesses] Robbery: %s robbed biz #%d for $%d'):format(citizenid, business_id, stolen))
    end
end)

-- ─────────────────────────────────────────────────────────────────────────────
-- Exports for other scripts to query discounts without reimplementing logic
-- ─────────────────────────────────────────────────────────────────────────────

exports('GetCustomerDiscount', function(citizenid)
    if not Config.IntegrateReputation or not repLoaded then return 0 end
    local tier = SafeRepExport('GetLegalTier', citizenid)
    if not tier then return 0 end
    return Config.ReputationDiscounts[tier] or 0
end)

if Config.Debug then
    print('^2[SD-Businesses]^7 integration_reputation.lua loaded.')
end

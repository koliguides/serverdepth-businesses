-- serverdepth_businesses | server/ownership.lua
-- Purchase, sell, and transfer business ownership.

-- ─────────────────────────────────────────────────────────────────────────────
-- Internal helpers
-- ─────────────────────────────────────────────────────────────────────────────

--- Return how many businesses a citizenid currently owns.
---@param citizenid string
---@return number
local function CountOwned(citizenid)
    local owned = GetPlayerBusinesses(citizenid)
    return #owned
end

--- Resolve purchase cost: zone override → business type default.
---@param zone table  entry from Config.RegisterBusinessZones
---@param bt   table  entry from BusinessTypes
---@return number
local function ResolvePurchaseCost(zone, bt)
    return zone.purchase_cost or bt.purchase_cost
end

-- ─────────────────────────────────────────────────────────────────────────────
-- PurchaseBusiness
-- ─────────────────────────────────────────────────────────────────────────────

--- Attempt to purchase a vacant business zone.
--- Returns { success=bool, reason=string|nil }.
---@param src number  server source of the purchasing player
---@param zone_id string
---@return table
function PurchaseBusiness(src, zone_id)
    local citizenid = Framework.GetCitizenId(src)
    if not citizenid then
        return { success = false, reason = 'Player not found.' }
    end

    -- Check the zone is defined.
    local zoneConfig = nil
    for _, z in ipairs(Config.RegisterBusinessZones) do
        if z.zone_id == zone_id then
            zoneConfig = z
            break
        end
    end
    if not zoneConfig then
        return { success = false, reason = 'Invalid business zone.' }
    end

    local bt = BusinessTypes[zoneConfig.business_type]
    if not bt then
        return { success = false, reason = 'Unknown business type.' }
    end

    -- Look up the existing DB row.
    local biz = GetBusinessByZone(zone_id)
    if not biz then
        return { success = false, reason = 'Business zone not initialised.' }
    end

    if biz.owner_citizenid then
        if biz.for_sale_price then
            return { success = false, reason = 'This business is for sale by its owner. Use the marketplace.' }
        end
        return { success = false, reason = 'This location is already owned.' }
    end

    -- Max-per-player check.
    if CountOwned(citizenid) >= Config.MaxBusinessesPerPlayer then
        return { success = false, reason = ('You may not own more than %d businesses.'):format(Config.MaxBusinessesPerPlayer) }
    end

    local cost = ResolvePurchaseCost(zoneConfig, bt)

    -- Deduct from bank first, then cash.
    local bank = Framework.GetBank(src)
    if bank >= cost then
        local ok = Framework.RemoveBank(src, cost, 'Business purchase: ' .. zone_id)
        if not ok then
            return { success = false, reason = 'Bank transaction failed.' }
        end
    else
        local cash = Framework.GetCash(src)
        if cash < cost then
            return { success = false, reason = ('You need $%d to buy this business.'):format(cost) }
        end
        local ok = Framework.RemoveCash(src, cost, 'Business purchase: ' .. zone_id)
        if not ok then
            return { success = false, reason = 'Cash transaction failed.' }
        end
    end

    -- Update DB.
    MySQL.query.await(
        [[UPDATE `businesses`
          SET `owner_citizenid` = ?, `purchased_at` = NOW(), `cash_balance` = 0,
              `upgrade_tier` = 'basic', `for_sale_price` = NULL
          WHERE `zone_id` = ?]],
        { citizenid, zone_id }
    )

    -- Log transaction.
    MySQL.query(
        [[INSERT INTO `business_transactions`
            (`business_id`,`type`,`amount`,`actor_citizenid`,`notes`)
          VALUES (?,?,?,?,?)]],
        { biz.id, 'purchase', -cost, citizenid, 'Business purchased' }
    )

    -- Update cache.
    biz.owner_citizenid = citizenid
    biz.purchased_at    = os.date('%Y-%m-%d %H:%M:%S')
    biz.cash_balance    = 0
    biz.upgrade_tier    = 'basic'
    biz.for_sale_price  = nil
    biz.dirty           = false  -- just wrote to DB

    -- Trigger reputation integration.
    TriggerEvent('sd_businesses:server:businessPurchased', citizenid, biz.id)

    BroadcastBusinessUpdate(biz.id)

    Framework.Notify(src, ('You purchased %s for $%d!'):format(biz.business_name, cost), 'success')

    if Config.Debug then
        print(('[SD-Businesses] %s purchased business #%d (%s)'):format(citizenid, biz.id, zone_id))
    end

    return { success = true, business_id = biz.id }
end

-- ─────────────────────────────────────────────────────────────────────────────
-- SellBusiness (list for peer sale)
-- ─────────────────────────────────────────────────────────────────────────────

--- Put a business up for sale at a specified price (0 = owner-set refund).
---@param src number
---@param business_id number
---@param sale_price number
---@return table
function ListBusinessForSale(src, business_id, sale_price)
    local citizenid = Framework.GetCitizenId(src)
    if not citizenid then return { success = false, reason = 'Player not found.' } end

    local biz = GetBusinessById(business_id)
    if not biz then return { success = false, reason = 'Business not found.' } end

    if biz.owner_citizenid ~= citizenid then
        return { success = false, reason = 'You do not own this business.' }
    end

    if sale_price < 1 then
        return { success = false, reason = 'Sale price must be at least $1.' }
    end

    MySQL.query(
        'UPDATE `businesses` SET `for_sale_price` = ? WHERE `id` = ?',
        { sale_price, business_id }
    )

    biz.for_sale_price = sale_price
    biz.dirty          = false

    BroadcastBusinessUpdate(business_id)
    Framework.Notify(src, ('Your business is now listed for $%d.'):format(sale_price), 'inform')

    return { success = true }
end

--- Remove a business from the for-sale listing (owner cancels).
---@param src number
---@param business_id number
---@return table
function DelistBusiness(src, business_id)
    local citizenid = Framework.GetCitizenId(src)
    if not citizenid then return { success = false, reason = 'Player not found.' } end

    local biz = GetBusinessById(business_id)
    if not biz or biz.owner_citizenid ~= citizenid then
        return { success = false, reason = 'Not your business.' }
    end

    MySQL.query('UPDATE `businesses` SET `for_sale_price` = NULL WHERE `id` = ?', { business_id })
    biz.for_sale_price = nil
    biz.dirty          = false

    BroadcastBusinessUpdate(business_id)
    Framework.Notify(src, 'Business removed from the marketplace.', 'inform')
    return { success = true }
end

-- ─────────────────────────────────────────────────────────────────────────────
-- TransferBusiness — direct peer-to-peer transfer
-- ─────────────────────────────────────────────────────────────────────────────

--- Transfer ownership from one player to another, charging agreed_price from the buyer.
---@param buyer_src  number   server source of the buyer
---@param business_id number
---@param seller_citizenid string
---@param agreed_price number
---@return table
function TransferBusiness(buyer_src, business_id, seller_citizenid, agreed_price)
    local buyer_cid = Framework.GetCitizenId(buyer_src)
    if not buyer_cid then return { success = false, reason = 'Buyer not found.' } end

    local biz = GetBusinessById(business_id)
    if not biz then return { success = false, reason = 'Business not found.' } end

    if biz.owner_citizenid ~= seller_citizenid then
        return { success = false, reason = 'Seller does not own this business.' }
    end

    if biz.for_sale_price == nil then
        return { success = false, reason = 'This business is not listed for sale.' }
    end

    if agreed_price < biz.for_sale_price then
        return { success = false, reason = 'Agreed price is below the asking price.' }
    end

    if CountOwned(buyer_cid) >= Config.MaxBusinessesPerPlayer then
        return { success = false, reason = 'Buyer already owns the maximum number of businesses.' }
    end

    -- Deduct from buyer.
    local bank = Framework.GetBank(buyer_src)
    if bank >= agreed_price then
        if not Framework.RemoveBank(buyer_src, agreed_price, 'Business purchase from ' .. seller_citizenid) then
            return { success = false, reason = 'Buyer bank transaction failed.' }
        end
    else
        local cash = Framework.GetCash(buyer_src)
        if cash < agreed_price then
            return { success = false, reason = ('Buyer needs $%d.'):format(agreed_price) }
        end
        if not Framework.RemoveCash(buyer_src, agreed_price, 'Business purchase') then
            return { success = false, reason = 'Buyer cash transaction failed.' }
        end
    end

    -- Find seller source and pay them.
    local allPlayers = Framework.GetAllPlayers()
    for _, p in ipairs(allPlayers) do
        if p.citizenid == seller_citizenid then
            Framework.AddBank(p.src, agreed_price, 'Business sale proceeds')
            Framework.Notify(p.src, ('Your business was sold for $%d.'):format(agreed_price), 'success')
            break
        end
    end

    -- Update DB.
    MySQL.query.await(
        [[UPDATE `businesses`
          SET `owner_citizenid` = ?, `for_sale_price` = NULL, `purchased_at` = NOW()
          WHERE `id` = ?]],
        { buyer_cid, business_id }
    )

    MySQL.query(
        [[INSERT INTO `business_transactions`
            (`business_id`,`type`,`amount`,`actor_citizenid`,`notes`)
          VALUES (?,?,?,?,?)]],
        { business_id, 'sale_received', agreed_price, seller_citizenid,
          'Sold to ' .. buyer_cid }
    )

    biz.owner_citizenid = buyer_cid
    biz.for_sale_price  = nil
    biz.purchased_at    = os.date('%Y-%m-%d %H:%M:%S')
    biz.dirty           = false

    BroadcastBusinessUpdate(business_id)
    Framework.Notify(buyer_src, ('You purchased %s for $%d!'):format(biz.business_name, agreed_price), 'success')

    return { success = true }
end

-- ─────────────────────────────────────────────────────────────────────────────
-- UpgradeBusiness
-- ─────────────────────────────────────────────────────────────────────────────

local TIER_ORDER = { basic = 1, improved = 2, premium = 3 }
local TIER_NAMES = { [1] = 'basic', [2] = 'improved', [3] = 'premium' }

---@param src number
---@param business_id number
---@return table
function UpgradeBusiness(src, business_id)
    local citizenid = Framework.GetCitizenId(src)
    if not citizenid then return { success = false, reason = 'Player not found.' } end

    local biz = GetBusinessById(business_id)
    if not biz or biz.owner_citizenid ~= citizenid then
        return { success = false, reason = 'Not your business.' }
    end

    local currentTier  = TIER_ORDER[biz.upgrade_tier]
    local nextTierIdx  = currentTier + 1

    if nextTierIdx > 3 then
        return { success = false, reason = 'Business is already at Premium tier.' }
    end

    local nextTier    = TIER_NAMES[nextTierIdx]
    local tierConfig  = Config.UpgradeTiers[nextTier]
    local cost        = tierConfig.cost

    local bank = Framework.GetBank(src)
    if bank >= cost then
        if not Framework.RemoveBank(src, cost, 'Business upgrade to ' .. nextTier) then
            return { success = false, reason = 'Bank transaction failed.' }
        end
    else
        local cash = Framework.GetCash(src)
        if cash < cost then
            return { success = false, reason = ('Upgrade to %s costs $%d.'):format(tierConfig.label, cost) }
        end
        if not Framework.RemoveCash(src, cost, 'Business upgrade') then
            return { success = false, reason = 'Cash transaction failed.' }
        end
    end

    MySQL.query.await(
        'UPDATE `businesses` SET `upgrade_tier` = ? WHERE `id` = ?',
        { nextTier, business_id }
    )

    biz.upgrade_tier = nextTier
    biz.dirty        = false

    BroadcastBusinessUpdate(business_id)
    Framework.Notify(src, ('Business upgraded to %s tier!'):format(tierConfig.label), 'success')

    return { success = true, new_tier = nextTier }
end

-- ─────────────────────────────────────────────────────────────────────────────
-- GetBusinessOwnership — full ownership info
-- ─────────────────────────────────────────────────────────────────────────────

---@param business_id number
---@return table|nil
function GetBusinessOwnership(business_id)
    local biz = GetBusinessById(business_id)
    if not biz then return nil end

    local bt   = BusinessTypes[biz.business_type] or {}
    local tier = Config.UpgradeTiers[biz.upgrade_tier] or {}

    return {
        id               = biz.id,
        zone_id          = biz.zone_id,
        owner_citizenid  = biz.owner_citizenid,
        business_type    = biz.business_type,
        business_name    = biz.business_name,
        cash_balance     = biz.cash_balance,
        upgrade_tier     = biz.upgrade_tier,
        purchased_at     = biz.purchased_at,
        for_sale_price   = biz.for_sale_price,
        npc_count        = (function()
            local n = 0
            for _ in pairs(biz.npcs) do n = n + 1 end
            return n
        end)(),
        max_npc_staff    = (bt.max_npc_staff or 0) + (tier.max_npc_bonus or 0),
        income_mult      = tier.income_mult or 1.0,
    }
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Network events
-- ─────────────────────────────────────────────────────────────────────────────

RegisterNetEvent('sd_businesses:server:purchaseBusiness', function(zone_id)
    local src = source
    local result = PurchaseBusiness(src, zone_id)
    if not result.success then
        Framework.Notify(src, result.reason, 'error')
    end
    TriggerClientEvent('sd_businesses:client:purchaseResult', src, result)
end)

RegisterNetEvent('sd_businesses:server:listForSale', function(business_id, price)
    local src    = source
    local result = ListBusinessForSale(src, business_id, math.floor(tonumber(price) or 0))
    if not result.success then
        Framework.Notify(src, result.reason, 'error')
    end
end)

RegisterNetEvent('sd_businesses:server:delistBusiness', function(business_id)
    local src    = source
    local result = DelistBusiness(src, business_id)
    if not result.success then
        Framework.Notify(src, result.reason, 'error')
    end
end)

RegisterNetEvent('sd_businesses:server:transferBusiness', function(business_id, seller_citizenid, agreed_price)
    local src    = source
    local result = TransferBusiness(src, business_id, seller_citizenid, math.floor(tonumber(agreed_price) or 0))
    if not result.success then
        Framework.Notify(src, result.reason, 'error')
    end
end)

RegisterNetEvent('sd_businesses:server:upgradeBusiness', function(business_id)
    local src    = source
    local result = UpgradeBusiness(src, business_id)
    if not result.success then
        Framework.Notify(src, result.reason, 'error')
    end
    TriggerClientEvent('sd_businesses:client:upgradeResult', src, result)
end)

exports('GetBusinessOwnership', GetBusinessOwnership)

if Config.Debug then
    print('^2[SD-Businesses]^7 ownership.lua loaded.')
end

-- serverdepth_businesses | server/customers.lua
-- Handles player-NPC customer transactions: validating payment, triggering animations,
-- adding revenue to the business balance, applying reputation discounts.

-- ─────────────────────────────────────────────────────────────────────────────
-- Discount resolution
-- ─────────────────────────────────────────────────────────────────────────────

--- Return the discount % for a citizen based on their legal_rep tier.
--- Returns 0 if integration is disabled or serverdepth_reputation unavailable.
---@param citizenid string
---@return number  0–100
local function GetRepDiscount(citizenid)
    if not Config.IntegrateReputation then return 0 end

    local ok, tier = pcall(function()
        return exports['serverdepth_reputation']:GetLegalTier(citizenid)
    end)
    if not ok or not tier then return 0 end

    return Config.ReputationDiscounts[tier] or 0
end

--- Apply a discount to a price.
---@param price number
---@param discount_pct number  0–100
---@return number
local function ApplyDiscount(price, discount_pct)
    if discount_pct <= 0 then return price end
    return math.max(1, math.floor(price * (1 - discount_pct / 100)))
end

-- ─────────────────────────────────────────────────────────────────────────────
-- ValidateAndCharge
-- Internal: check player can pay, deduct, credit business.
-- ─────────────────────────────────────────────────────────────────────────────

---@param src number          customer source
---@param business_id number
---@param base_price number
---@param item string|nil     ox_inventory item key (nil = service, no item)
---@param item_count number|nil
---@param notes string
---@return table { success, reason, paid, discounted_price }
local function ValidateAndCharge(src, business_id, base_price, item, item_count, notes)
    local citizenid = Framework.GetCitizenId(src)
    if not citizenid then return { success = false, reason = 'Not logged in.' } end

    local biz = GetBusinessById(business_id)
    if not biz or not biz.owner_citizenid then
        return { success = false, reason = 'This business is not currently open.' }
    end

    -- Ensure there is at least one relevant NPC hired.
    local npcCount = 0
    for _ in pairs(biz.npcs) do npcCount = npcCount + 1 end
    if npcCount == 0 then
        return { success = false, reason = 'No staff are currently on duty.' }
    end

    local discount  = GetRepDiscount(citizenid)
    local price     = ApplyDiscount(base_price, discount)

    -- Try cash then bank.
    local cash = Framework.GetCash(src)
    if cash >= price then
        local ok = Framework.RemoveCash(src, price, 'Customer purchase at ' .. biz.business_name)
        if not ok then return { success = false, reason = 'Payment failed.' } end
    else
        local bank = Framework.GetBank(src)
        if bank < price then
            return { success = false, reason = ('This service costs $%d.'):format(price) }
        end
        local ok = Framework.RemoveBank(src, price, 'Customer purchase at ' .. biz.business_name)
        if not ok then return { success = false, reason = 'Payment failed.' } end
    end

    -- Give item if applicable.
    if item then
        local count = math.max(1, item_count or 1)
        local ok = pcall(function()
            exports['ox_inventory']:AddItem(src, item, count)
        end)
        if not ok then
            -- Refund and abort.
            Framework.AddCash(src, price, 'Refund — inventory error')
            return { success = false, reason = 'Could not add item to your inventory.' }
        end
    end

    -- Credit business.
    biz.cash_balance = biz.cash_balance + price
    MarkBusinessDirty(business_id)

    MySQL.query(
        [[INSERT INTO `business_transactions`
            (`business_id`,`type`,`amount`,`actor_citizenid`,`notes`)
          VALUES (?,?,?,?,?)]],
        { business_id, 'customer_sale', price, citizenid, notes }
    )

    return { success = true, paid = price, discounted_price = price, discount_pct = discount }
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Public transaction handlers — one per business type interaction
-- ─────────────────────────────────────────────────────────────────────────────

--- Generic "buy from menu" used by food_stand, convenience_store, bar, clothing_store.
---@param src number
---@param business_id number
---@param item_key string   key in the business type's default_price_list (or item name)
---@return table
function CustomerBuyItem(src, business_id, item_key)
    local biz = GetBusinessById(business_id)
    if not biz then return { success = false, reason = 'Business not found.' } end

    local bt = BusinessTypes[biz.business_type]
    if not bt then return { success = false, reason = 'Invalid business type.' } end

    -- Find price in price list.
    local entry = nil
    for _, e in ipairs(bt.default_price_list) do
        if e.item == item_key or e.label == item_key then
            entry = e
            break
        end
    end

    if not entry then
        return { success = false, reason = 'Item not available at this business.' }
    end

    local result = ValidateAndCharge(
        src, business_id, entry.price,
        entry.item, 1,
        ('Sold: %s'):format(entry.label)
    )

    if result.success then
        local citizenid = Framework.GetCitizenId(src)
        if result.discount_pct and result.discount_pct > 0 then
            Framework.Notify(src, ('Purchased %s for $%d (%d%% loyalty discount!).'):format(
                entry.label, result.paid, result.discount_pct), 'success')
        else
            Framework.Notify(src, ('Purchased %s for $%d.'):format(entry.label, result.paid), 'success')
        end
        -- Tell client to play customer animation.
        local interaction = bt.customer_interaction or {}
        TriggerClientEvent('sd_businesses:client:playCustomerAnim', src, {
            dict     = interaction.anim_dict,
            name     = interaction.anim_name,
            duration = interaction.duration or 2000,
        })
    end

    return result
end

--- Tattoo parlor service.
---@param src number
---@param business_id number
---@param service_label string  e.g. 'Small Tattoo'
---@return table
function CustomerGetTattoo(src, business_id, service_label)
    local biz = GetBusinessById(business_id)
    if not biz or biz.business_type ~= 'tattoo_parlor' then
        return { success = false, reason = 'Not at a tattoo parlor.' }
    end

    local bt = BusinessTypes['tattoo_parlor']
    local price = 0
    for _, e in ipairs(bt.default_price_list) do
        if e.label == service_label then price = e.price break end
    end
    if price == 0 then price = bt.default_price_list[1] and bt.default_price_list[1].price or 150 end

    local result = ValidateAndCharge(src, business_id, price, nil, nil, 'Tattoo service: ' .. service_label)
    if result.success then
        Framework.Notify(src, ('Tattoo applied! You paid $%d.'):format(result.paid), 'success')
        local interaction = bt.customer_interaction or {}
        TriggerClientEvent('sd_businesses:client:playCustomerAnim', src, {
            dict     = interaction.anim_dict,
            name     = interaction.anim_name,
            duration = interaction.duration or 7000,
        })
        -- Tell the NPC client side to play work animation towards this player.
        TriggerClientEvent('sd_businesses:client:npcServeCustomer', -1, business_id, 'artist', source)
    end
    return result
end

--- Garage repair service.
---@param src number
---@param business_id number
---@param service_label string
---@return table
function CustomerRepairVehicle(src, business_id, service_label)
    local biz = GetBusinessById(business_id)
    if not biz or biz.business_type ~= 'garage' then
        return { success = false, reason = 'Not at a garage.' }
    end

    local bt = BusinessTypes['garage']
    local price = 300
    for _, e in ipairs(bt.default_price_list) do
        if e.label == service_label then price = e.price break end
    end

    local result = ValidateAndCharge(src, business_id, price, nil, nil, 'Repair: ' .. service_label)
    if result.success then
        Framework.Notify(src, ('Vehicle repaired! Cost: $%d.'):format(result.paid), 'success')
        TriggerClientEvent('sd_businesses:client:repairVehicle', src, true)
        TriggerClientEvent('sd_businesses:client:playCustomerAnim', src, {
            dict     = 'amb@world_human_stand_impatient@male@base',
            name     = 'base',
            duration = 10000,
        })
        TriggerClientEvent('sd_businesses:client:npcServeCustomer', -1, business_id, 'mechanic', source)
    end
    return result
end

--- Car wash service.
---@param src number
---@param business_id number
---@param service_label string
---@return table
function CustomerWashVehicle(src, business_id, service_label)
    local biz = GetBusinessById(business_id)
    if not biz or biz.business_type ~= 'car_wash' then
        return { success = false, reason = 'Not at a car wash.' }
    end

    local bt = BusinessTypes['car_wash']
    local price = 50
    for _, e in ipairs(bt.default_price_list) do
        if e.label == service_label then price = e.price break end
    end

    local result = ValidateAndCharge(src, business_id, price, nil, nil, 'Car wash: ' .. service_label)
    if result.success then
        Framework.Notify(src, ('Vehicle washed! Cost: $%d.'):format(result.paid), 'success')
        TriggerClientEvent('sd_businesses:client:washVehicle', src, true)
        TriggerClientEvent('sd_businesses:client:npcServeCustomer', -1, business_id, 'attendant', source)
    end
    return result
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Network events (from client ox_target/prompt interactions)
-- ─────────────────────────────────────────────────────────────────────────────

RegisterNetEvent('sd_businesses:server:customerBuyItem', function(business_id, item_key)
    local src    = source
    local result = CustomerBuyItem(src, business_id, item_key)
    if not result.success then
        Framework.Notify(src, result.reason, 'error')
    end
end)

RegisterNetEvent('sd_businesses:server:customerTattoo', function(business_id, service_label)
    local src    = source
    local result = CustomerGetTattoo(src, business_id, service_label)
    if not result.success then
        Framework.Notify(src, result.reason, 'error')
    end
end)

RegisterNetEvent('sd_businesses:server:customerRepair', function(business_id, service_label)
    local src    = source
    local result = CustomerRepairVehicle(src, business_id, service_label)
    if not result.success then
        Framework.Notify(src, result.reason, 'error')
    end
end)

RegisterNetEvent('sd_businesses:server:customerWash', function(business_id, service_label)
    local src    = source
    local result = CustomerWashVehicle(src, business_id, service_label)
    if not result.success then
        Framework.Notify(src, result.reason, 'error')
    end
end)

-- Generic item sale event (used by food_stand and convenience_store menus).
RegisterNetEvent('sd_businesses:server:customerBuy', function(business_id, item_label)
    local src    = source
    local result = CustomerBuyItem(src, business_id, item_label)
    if not result.success then
        Framework.Notify(src, result.reason, 'error')
    end
end)

exports('CustomerBuyItem',       CustomerBuyItem)
exports('CustomerGetTattoo',     CustomerGetTattoo)
exports('CustomerRepairVehicle', CustomerRepairVehicle)
exports('CustomerWashVehicle',   CustomerWashVehicle)

if Config.Debug then
    print('^2[SD-Businesses]^7 customers.lua loaded.')
end

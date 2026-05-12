-- serverdepth_businesses | server/commands.lua
-- Registers all chat commands. Every command validates ownership or admin ace before acting.

-- ─────────────────────────────────────────────────────────────────────────────
-- /business — open owner dashboard NUI
-- ─────────────────────────────────────────────────────────────────────────────
RegisterCommand('business', function(src)
    local citizenid = Framework.GetCitizenId(src)
    if not citizenid then return end

    local owned = GetPlayerBusinesses(citizenid)
    if #owned == 0 then
        Framework.Notify(src, "You don't own any businesses yet. Use /business_buy [zone_id] to get started.", 'inform')
        return
    end

    -- Build dashboard payload.
    local payload = {}
    for _, biz in ipairs(owned) do
        local bt   = BusinessTypes[biz.business_type] or {}
        local tier = Config.UpgradeTiers[biz.upgrade_tier] or {}
        local npcList = ListNPCs(biz.id)

        -- Quick today stats.
        local statsRows = MySQL.query.await(
            [[SELECT type, IFNULL(SUM(amount),0) AS total
              FROM business_transactions
              WHERE business_id = ? AND DATE(created_at) = CURDATE()
              GROUP BY type]],
            { biz.id }
        ) or {}
        local todayGross, todayTax = 0, 0
        for _, r in ipairs(statsRows) do
            if r.type == 'income_tick' or r.type == 'customer_sale' then
                todayGross = todayGross + (r.total or 0)
            elseif r.type == 'tax' then
                todayTax = todayTax + math.abs(r.total or 0)
            end
        end

        payload[#payload + 1] = {
            id             = biz.id,
            zone_id        = biz.zone_id,
            business_name  = biz.business_name,
            business_type  = biz.business_type,
            type_label     = bt.label or biz.business_type,
            cash_balance   = biz.cash_balance,
            upgrade_tier   = biz.upgrade_tier,
            tier_label     = tier.label or biz.upgrade_tier,
            for_sale_price = biz.for_sale_price,
            today_gross    = todayGross,
            today_net      = todayGross - todayTax,
            npcs           = npcList,
        }
    end

    TriggerClientEvent('sd_businesses:client:openDashboard', src, payload)
end, false)

-- ─────────────────────────────────────────────────────────────────────────────
-- /business_buy [zone_id] — purchase a vacant business
-- ─────────────────────────────────────────────────────────────────────────────
RegisterCommand('business_buy', function(src, args)
    local zone_id = args[1]
    if not zone_id or zone_id == '' then
        Framework.Notify(src, 'Usage: /business_buy [zone_id]', 'error')
        return
    end

    local result = PurchaseBusiness(src, zone_id)
    -- PurchaseBusiness already notifies the player on success and emits BroadcastBusinessUpdate.
    if not result.success then
        Framework.Notify(src, result.reason or 'Purchase failed.', 'error')
    end
end, false)

-- ─────────────────────────────────────────────────────────────────────────────
-- /business_hire — open hire-NPC dialog at current business
-- ─────────────────────────────────────────────────────────────────────────────
RegisterCommand('business_hire', function(src)
    local citizenid = Framework.GetCitizenId(src)
    if not citizenid then return end

    local owned = GetPlayerBusinesses(citizenid)
    if #owned == 0 then
        Framework.Notify(src, "You don't own a business.", 'error')
        return
    end

    -- If multiple businesses, send the list so the client can pick one.
    local bizList = {}
    for _, biz in ipairs(owned) do
        bizList[#bizList + 1] = { id = biz.id, name = biz.business_name, type = biz.business_type }
    end

    TriggerClientEvent('sd_businesses:client:openHireMenu', src, bizList)
end, false)

-- ─────────────────────────────────────────────────────────────────────────────
-- /business_fire [npc_id] — fire an NPC (owner must be near the business)
-- ─────────────────────────────────────────────────────────────────────────────
RegisterCommand('business_fire', function(src, args)
    local npc_id = tonumber(args[1])
    if not npc_id then
        Framework.Notify(src, 'Usage: /business_fire [npc_id]', 'error')
        return
    end

    local citizenid = Framework.GetCitizenId(src)
    if not citizenid then return end

    -- Find which business owns this NPC.
    local target_biz_id = nil
    for _, biz in pairs(GetActiveBusinesses()) do
        if biz.owner_citizenid == citizenid and biz.npcs[npc_id] then
            target_biz_id = biz.id
            break
        end
    end

    if not target_biz_id then
        Framework.Notify(src, 'NPC not found in any of your businesses.', 'error')
        return
    end

    local result = FireNPC(src, target_biz_id, npc_id)
    if not result.success then
        Framework.Notify(src, result.reason, 'error')
    end
end, false)

-- ─────────────────────────────────────────────────────────────────────────────
-- /business_sell [business_id] [price] — list a business for sale
-- ─────────────────────────────────────────────────────────────────────────────
RegisterCommand('business_sell', function(src, args)
    local business_id = tonumber(args[1])
    local price       = tonumber(args[2])

    if not business_id or not price then
        Framework.Notify(src, 'Usage: /business_sell [business_id] [price]', 'error')
        return
    end

    local result = ListBusinessForSale(src, business_id, math.floor(price))
    if not result.success then
        Framework.Notify(src, result.reason, 'error')
    end
end, false)

-- ─────────────────────────────────────────────────────────────────────────────
-- /business_withdraw [amount]
-- ─────────────────────────────────────────────────────────────────────────────
RegisterCommand('business_withdraw', function(src, args)
    local amount = tonumber(args[1])
    if not amount or amount < 1 then
        Framework.Notify(src, 'Usage: /business_withdraw [amount]', 'error')
        return
    end

    local citizenid = Framework.GetCitizenId(src)
    if not citizenid then return end

    local owned = GetPlayerBusinesses(citizenid)
    if #owned == 0 then
        Framework.Notify(src, "You don't own any businesses.", 'error')
        return
    end

    if #owned == 1 then
        local result = WithdrawFromBusiness(src, owned[1].id, amount)
        if not result.success then
            Framework.Notify(src, result.reason, 'error')
        end
    else
        -- Client picks from list.
        local bizList = {}
        for _, biz in ipairs(owned) do
            bizList[#bizList + 1] = { id = biz.id, name = biz.business_name, balance = biz.cash_balance }
        end
        TriggerClientEvent('sd_businesses:client:pickBusinessForWithdraw', src, bizList, amount)
    end
end, false)

-- ─────────────────────────────────────────────────────────────────────────────
-- /business_deposit [amount]
-- ─────────────────────────────────────────────────────────────────────────────
RegisterCommand('business_deposit', function(src, args)
    local amount = tonumber(args[1])
    if not amount or amount < 1 then
        Framework.Notify(src, 'Usage: /business_deposit [amount]', 'error')
        return
    end

    local citizenid = Framework.GetCitizenId(src)
    if not citizenid then return end

    local owned = GetPlayerBusinesses(citizenid)
    if #owned == 0 then
        Framework.Notify(src, "You don't own any businesses.", 'error')
        return
    end

    if #owned == 1 then
        local result = DepositToBusiness(src, owned[1].id, amount)
        if not result.success then
            Framework.Notify(src, result.reason, 'error')
        end
    else
        local bizList = {}
        for _, biz in ipairs(owned) do
            bizList[#bizList + 1] = { id = biz.id, name = biz.business_name, balance = biz.cash_balance }
        end
        TriggerClientEvent('sd_businesses:client:pickBusinessForDeposit', src, bizList, amount)
    end
end, false)

-- ─────────────────────────────────────────────────────────────────────────────
-- /business_admin — admin sub-commands
-- ─────────────────────────────────────────────────────────────────────────────
RegisterCommand('business_admin', function(src, args)
    if not Framework.HasAce(src, Config.AdminAce) then
        Framework.Notify(src, 'Access denied.', 'error')
        return
    end

    local sub = args[1] and args[1]:lower() or ''

    -- /business_admin wipe [business_id]
    if sub == 'wipe' then
        local business_id = tonumber(args[2])
        if not business_id then
            Framework.Notify(src, 'Usage: /business_admin wipe [business_id]', 'error')
            return
        end
        local biz = GetBusinessById(business_id)
        if not biz then
            Framework.Notify(src, 'Business not found.', 'error')
            return
        end
        MySQL.query.await(
            [[UPDATE `businesses`
              SET `owner_citizenid` = NULL, `cash_balance` = 0,
                  `upgrade_tier` = 'basic', `for_sale_price` = NULL
              WHERE `id` = ?]],
            { business_id }
        )
        -- Cascade deletes NPCs via FK.
        MySQL.query.await('DELETE FROM `business_npcs` WHERE `business_id` = ?', { business_id })
        biz.owner_citizenid = nil
        biz.cash_balance    = 0
        biz.upgrade_tier    = 'basic'
        biz.for_sale_price  = nil
        biz.npcs            = {}
        biz.dirty           = false
        BroadcastBusinessUpdate(business_id)
        Framework.Notify(src, 'Business #' .. business_id .. ' wiped.', 'success')

    -- /business_admin setowner [business_id] [citizenid]
    elseif sub == 'setowner' then
        local business_id = tonumber(args[2])
        local new_cid     = args[3]
        if not business_id or not new_cid then
            Framework.Notify(src, 'Usage: /business_admin setowner [business_id] [citizenid]', 'error')
            return
        end
        local biz = GetBusinessById(business_id)
        if not biz then
            Framework.Notify(src, 'Business not found.', 'error')
            return
        end
        MySQL.query.await(
            'UPDATE `businesses` SET `owner_citizenid` = ?, `purchased_at` = NOW() WHERE `id` = ?',
            { new_cid, business_id }
        )
        biz.owner_citizenid = new_cid
        biz.dirty           = false
        BroadcastBusinessUpdate(business_id)
        Framework.Notify(src, ('Business #%d ownership set to %s.'):format(business_id, new_cid), 'success')

    -- /business_admin tick [business_id]
    elseif sub == 'tick' then
        local business_id = tonumber(args[2])
        if not business_id then
            Framework.Notify(src, 'Usage: /business_admin tick [business_id]', 'error')
            return
        end
        local earned = ProcessIncomeTick(business_id)
        Framework.Notify(src, ('Forced income tick on #%d. Earned: $%d'):format(business_id, earned), 'success')

    -- /business_admin list
    elseif sub == 'list' then
        local allBiz = GetActiveBusinesses()
        local lines  = { '^3[SD-Businesses] Business List:^7' }
        for id, biz in pairs(allBiz) do
            lines[#lines + 1] = ('[%d] %s | %s | Owner: %s | $%d'):format(
                id, biz.business_name, biz.business_type,
                biz.owner_citizenid or 'unowned', biz.cash_balance
            )
        end
        for _, line in ipairs(lines) do print(line) end
        Framework.Notify(src, 'Business list printed to server console.', 'inform')

    -- /business_admin setwage [npc_id] [wage]
    elseif sub == 'setwage' then
        local npc_id  = tonumber(args[2])
        local new_wage = tonumber(args[3])
        if not npc_id or not new_wage then
            Framework.Notify(src, 'Usage: /business_admin setwage [npc_id] [wage]', 'error')
            return
        end
        MySQL.query('UPDATE `business_npcs` SET `wage` = ? WHERE `id` = ?', { math.floor(new_wage), npc_id })
        -- Update cache.
        for _, biz in pairs(GetActiveBusinesses()) do
            if biz.npcs[npc_id] then
                biz.npcs[npc_id].wage = math.floor(new_wage)
                break
            end
        end
        Framework.Notify(src, ('NPC #%d wage set to $%d.'):format(npc_id, new_wage), 'success')

    else
        Framework.Notify(src,
            'Admin subcommands: wipe | setowner | tick | list | setwage', 'inform')
    end
end, false)

if Config.Debug then
    print('^2[SD-Businesses]^7 commands.lua loaded.')
end

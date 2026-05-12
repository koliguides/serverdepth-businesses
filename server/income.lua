-- serverdepth_businesses | server/income.lua
-- Income ticks, withdrawals, deposits, and stats queries.

-- ─────────────────────────────────────────────────────────────────────────────
-- Income formula
-- ─────────────────────────────────────────────────────────────────────────────
-- gross = base_hourly_income
--       × (Config.IncomeInterval / 60)          -- scale to tick interval
--       × upgrade_tier.income_mult
--       × (active_npc_count / required_npc_count)  -- staffing ratio
--       × (avg_happiness / 100)
--       × random_variance [0.85 – 1.15]
-- tax   = gross × (Config.TaxRate / 100)
-- net   = gross – tax
-- ─────────────────────────────────────────────────────────────────────────────

math.randomseed(os.time())

--- Compute average NPC happiness for a business.
---@param biz table
---@return number  0–100
local function AverageHappiness(biz)
    local total, count = 0, 0
    for _, npc in pairs(biz.npcs) do
        total = total + npc.happiness
        count = count + 1
    end
    if count == 0 then return 0 end
    return total / count
end

--- Count how many required roles are filled for a business.
---@param biz table
---@param bt  table  BusinessType definition
---@return number ratio  0.0 – 1.0 (can be > 1 if overstaffed, cap at 1)
local function StaffingRatio(biz, bt)
    -- Count active NPCs.
    local npcCount = 0
    for _ in pairs(biz.npcs) do npcCount = npcCount + 1 end

    -- Required minimum = number of required roles.
    local required = #(bt.required_roles or {})
    if required == 0 then required = 1 end  -- avoid division by zero

    return math.min(1.0, npcCount / required)
end

--- Process one income tick for a single business. Returns net income added.
---@param business_id number
---@return number  net income (0 if not eligible)
function ProcessIncomeTick(business_id)
    local biz = GetBusinessById(business_id)
    if not biz then return 0 end

    -- Must be owned.
    if not biz.owner_citizenid then return 0 end

    local bt = BusinessTypes[biz.business_type]
    if not bt then return 0 end

    local tierConfig = Config.UpgradeTiers[biz.upgrade_tier] or Config.UpgradeTiers['basic']

    -- Calculate.
    local intervalHours = Config.IncomeInterval / 60.0
    local base          = bt.base_hourly_income * intervalHours
    local staffRatio    = StaffingRatio(biz, bt)
    local avgHappiness  = AverageHappiness(biz)
    local variance      = 0.85 + math.random() * 0.30  -- [0.85, 1.15]

    local gross = base
                * tierConfig.income_mult
                * staffRatio
                * (avgHappiness / 100.0)
                * variance

    gross = math.floor(gross)
    if gross <= 0 then
        MarkBusinessDirty(business_id)
        biz.last_income_tick = os.date('%Y-%m-%d %H:%M:%S')
        return 0
    end

    local tax = math.floor(gross * (Config.TaxRate / 100.0))
    local net = gross - tax

    -- Update balance.
    biz.cash_balance     = biz.cash_balance + net
    biz.last_income_tick = os.date('%Y-%m-%d %H:%M:%S')
    MarkBusinessDirty(business_id)

    -- Log both income and tax.
    MySQL.query(
        [[INSERT INTO `business_transactions`
            (`business_id`,`type`,`amount`,`notes`)
          VALUES (?,?,?,?),(?,?,?,?)]],
        {
            business_id, 'income_tick', gross,
            ('Tick: staff=%.2f, happiness=%.0f, variance=%.2f'):format(staffRatio, avgHappiness, variance),
            business_id, 'tax', -tax,
            ('Tax at %d%%'):format(Config.TaxRate),
        }
    )

    -- Reputation passive gain.
    TriggerEvent('sd_businesses:server:incomeTick', biz.owner_citizenid, business_id, net)

    -- Notify online owner.
    local allPlayers = Framework.GetAllPlayers()
    for _, p in ipairs(allPlayers) do
        if p.citizenid == biz.owner_citizenid then
            Framework.Notify(
                p.src,
                ('Income tick: %s earned $%d (after $%d tax).'):format(biz.business_name, net, tax),
                'success',
                7000
            )
            break
        end
    end

    if Config.Debug then
        print(('[SD-Businesses] IncomeTick #%d | gross=$%d tax=$%d net=$%d'):format(business_id, gross, tax, net))
    end

    return net
end

--- Run income tick for all owned businesses.
function ProcessAllIncomeTicks()
    for id, biz in pairs(GetActiveBusinesses()) do
        if biz.owner_citizenid then
            ProcessIncomeTick(id)
        end
    end
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Withdraw / Deposit
-- ─────────────────────────────────────────────────────────────────────────────

---@param src number
---@param business_id number
---@param amount number
---@return table
function WithdrawFromBusiness(src, business_id, amount)
    local citizenid = Framework.GetCitizenId(src)
    if not citizenid then return { success = false, reason = 'Player not found.' } end

    local biz = GetBusinessById(business_id)
    if not biz or biz.owner_citizenid ~= citizenid then
        return { success = false, reason = 'Not your business.' }
    end

    amount = math.floor(math.max(1, tonumber(amount) or 0))

    if amount > biz.cash_balance then
        return { success = false, reason = ('Business only has $%d in the register.'):format(biz.cash_balance) }
    end

    biz.cash_balance = biz.cash_balance - amount
    MarkBusinessDirty(business_id)

    Framework.AddCash(src, amount, 'Business withdrawal: ' .. biz.business_name)

    MySQL.query(
        [[INSERT INTO `business_transactions`
            (`business_id`,`type`,`amount`,`actor_citizenid`,`notes`)
          VALUES (?,?,?,?,?)]],
        { business_id, 'withdrawal', -amount, citizenid, 'Owner withdrawal' }
    )

    Framework.Notify(src, ('Withdrew $%d from %s.'):format(amount, biz.business_name), 'success')
    return { success = true, new_balance = biz.cash_balance }
end

---@param src number
---@param business_id number
---@param amount number
---@return table
function DepositToBusiness(src, business_id, amount)
    local citizenid = Framework.GetCitizenId(src)
    if not citizenid then return { success = false, reason = 'Player not found.' } end

    local biz = GetBusinessById(business_id)
    if not biz or biz.owner_citizenid ~= citizenid then
        return { success = false, reason = 'Not your business.' }
    end

    amount = math.floor(math.max(1, tonumber(amount) or 0))

    local cash = Framework.GetCash(src)
    if cash < amount then
        return { success = false, reason = ('You only have $%d cash.'):format(cash) }
    end

    Framework.RemoveCash(src, amount, 'Business deposit: ' .. biz.business_name)
    biz.cash_balance = biz.cash_balance + amount
    MarkBusinessDirty(business_id)

    MySQL.query(
        [[INSERT INTO `business_transactions`
            (`business_id`,`type`,`amount`,`actor_citizenid`,`notes`)
          VALUES (?,?,?,?,?)]],
        { business_id, 'deposit', amount, citizenid, 'Owner deposit' }
    )

    Framework.Notify(src, ('Deposited $%d into %s.'):format(amount, biz.business_name), 'success')
    return { success = true, new_balance = biz.cash_balance }
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Stats
-- ─────────────────────────────────────────────────────────────────────────────

--- Return income stats for the dashboard.
--- time_range: 'today' | '7d' | '30d'
---@param business_id number
---@param time_range string
---@return table
function GetIncomeStats(business_id, time_range)
    local biz = GetBusinessById(business_id)
    if not biz then return {} end

    local interval
    if time_range == 'today' then
        interval = 'DATE(created_at) = CURDATE()'
    elseif time_range == '30d' then
        interval = 'created_at >= NOW() - INTERVAL 30 DAY'
    else
        interval = 'created_at >= NOW() - INTERVAL 7 DAY'
    end

    local rows = MySQL.query.await(
        ('SELECT `type`, SUM(`amount`) AS total FROM `business_transactions`'
         .. ' WHERE `business_id` = ? AND %s GROUP BY `type`'):format(interval),
        { business_id }
    ) or {}

    local stats = {
        gross_income = 0,
        taxes        = 0,
        wages        = 0,
        withdrawals  = 0,
        deposits     = 0,
        customer_sales = 0,
        net          = 0,
    }

    for _, row in ipairs(rows) do
        local amt = row.total or 0
        if row.type == 'income_tick'   then stats.gross_income  = stats.gross_income + amt
        elseif row.type == 'tax'       then stats.taxes         = stats.taxes + math.abs(amt)
        elseif row.type == 'wage_payment' then stats.wages      = stats.wages + math.abs(amt)
        elseif row.type == 'withdrawal' then stats.withdrawals  = stats.withdrawals + math.abs(amt)
        elseif row.type == 'deposit'   then stats.deposits      = stats.deposits + amt
        elseif row.type == 'customer_sale' then stats.customer_sales = stats.customer_sales + amt
        end
    end

    stats.net = stats.gross_income + stats.customer_sales - stats.taxes - stats.wages

    -- 7-day daily breakdown for sparkline.
    local dailyRows = MySQL.query.await(
        [[SELECT DATE(created_at) AS day, SUM(amount) AS total
          FROM `business_transactions`
          WHERE business_id = ? AND type IN ('income_tick','customer_sale')
            AND created_at >= NOW() - INTERVAL 7 DAY
          GROUP BY DATE(created_at)
          ORDER BY day ASC]],
        { business_id }
    ) or {}

    stats.daily_chart = dailyRows

    -- Recent 20 transactions.
    local recentRows = MySQL.query.await(
        [[SELECT type, amount, actor_citizenid, notes, created_at
          FROM business_transactions
          WHERE business_id = ?
          ORDER BY created_at DESC
          LIMIT 20]],
        { business_id }
    ) or {}

    stats.recent_transactions = recentRows

    return stats
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Interval threads
-- ─────────────────────────────────────────────────────────────────────────────

CreateThread(function()
    -- Wait for main.lua to finish loading businesses.
    Wait(8000)

    local incomeMs = Config.IncomeInterval * 60 * 1000
    local wageMs   = Config.WagePaymentInterval * 60 * 1000

    -- Stagger the two timers so they don't fire simultaneously.
    local nextIncome = GetGameTimer() + incomeMs
    local nextWage   = GetGameTimer() + wageMs

    while true do
        Wait(10000)  -- check every 10 seconds

        local now = GetGameTimer()

        if now >= nextIncome then
            ProcessAllIncomeTicks()
            nextIncome = now + incomeMs
        end

        if now >= nextWage then
            ProcessWagePayments()
            nextWage = now + wageMs
        end
    end
end)

-- ─────────────────────────────────────────────────────────────────────────────
-- Network events
-- ─────────────────────────────────────────────────────────────────────────────

RegisterNetEvent('sd_businesses:server:withdraw', function(business_id, amount)
    local src    = source
    local result = WithdrawFromBusiness(src, business_id, amount)
    if not result.success then
        Framework.Notify(src, result.reason, 'error')
    end
    TriggerClientEvent('sd_businesses:client:balanceUpdate', src, result)
end)

RegisterNetEvent('sd_businesses:server:deposit', function(business_id, amount)
    local src    = source
    local result = DepositToBusiness(src, business_id, amount)
    if not result.success then
        Framework.Notify(src, result.reason, 'error')
    end
    TriggerClientEvent('sd_businesses:client:balanceUpdate', src, result)
end)

RegisterNetEvent('sd_businesses:server:requestStats', function(business_id, time_range)
    local src       = source
    local citizenid = Framework.GetCitizenId(src)
    local biz       = GetBusinessById(business_id)

    if not biz or biz.owner_citizenid ~= citizenid then
        TriggerClientEvent('sd_businesses:client:statsResult', src, {})
        return
    end

    local stats = GetIncomeStats(business_id, time_range or '7d')
    TriggerClientEvent('sd_businesses:client:statsResult', src, stats)
end)

exports('ProcessIncomeTick',    ProcessIncomeTick)
exports('WithdrawFromBusiness', WithdrawFromBusiness)
exports('DepositToBusiness',    DepositToBusiness)
exports('GetIncomeStats',       GetIncomeStats)

if Config.Debug then
    print('^2[SD-Businesses]^7 income.lua loaded.')
end

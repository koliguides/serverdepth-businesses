-- serverdepth_businesses | server/main.lua
-- Resource lifecycle, in-memory cache, periodic persistence, and exports.

local ActiveBusinesses = {}   -- keyed by business_id (number)
local ZoneOwnership    = {}   -- keyed by zone_id (string) → business_id

-- ─────────────────────────────────────────────────────────────────────────────
-- Schema bootstrap
-- ─────────────────────────────────────────────────────────────────────────────

local function EnsureTables()
    -- businesses
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `businesses` (
            `id`               INT           NOT NULL AUTO_INCREMENT,
            `zone_id`          VARCHAR(50)   NOT NULL,
            `owner_citizenid`  VARCHAR(50)   NULL,
            `business_type`    VARCHAR(50)   NOT NULL,
            `business_name`    VARCHAR(100)  NOT NULL,
            `cash_balance`     INT           NOT NULL DEFAULT 0,
            `upgrade_tier`     ENUM('basic','improved','premium') NOT NULL DEFAULT 'basic',
            `purchased_at`     TIMESTAMP     NULL,
            `last_income_tick` TIMESTAMP     NULL,
            `last_wage_tick`   TIMESTAMP     NULL,
            `for_sale_price`   INT           NULL,
            PRIMARY KEY (`id`),
            UNIQUE KEY `uq_zone` (`zone_id`),
            INDEX `idx_owner` (`owner_citizenid`),
            INDEX `idx_type`  (`business_type`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    ]])

    -- business_npcs
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `business_npcs` (
            `id`          INT           NOT NULL AUTO_INCREMENT,
            `business_id` INT           NOT NULL,
            `role`        VARCHAR(50)   NOT NULL,
            `npc_name`    VARCHAR(100)  NOT NULL,
            `wage`        INT           NOT NULL,
            `happiness`   INT           NOT NULL DEFAULT 75,
            `hired_at`    TIMESTAMP     NOT NULL DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY (`id`),
            INDEX `idx_business` (`business_id`),
            CONSTRAINT `fk_npc_business`
                FOREIGN KEY (`business_id`) REFERENCES `businesses`(`id`) ON DELETE CASCADE
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    ]])

    -- business_transactions
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `business_transactions` (
            `id`              INT           NOT NULL AUTO_INCREMENT,
            `business_id`     INT           NOT NULL,
            `type`            ENUM(
                'income_tick','customer_sale','wage_payment',
                'withdrawal','deposit','tax','purchase',
                'sale_received','robbery_loss'
            )                 NOT NULL,
            `amount`          INT           NOT NULL,
            `actor_citizenid` VARCHAR(50)   NULL,
            `notes`           VARCHAR(255)  NULL,
            `created_at`      TIMESTAMP     NOT NULL DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY (`id`),
            INDEX `idx_txn_business` (`business_id`),
            INDEX `idx_txn_created`  (`created_at`),
            CONSTRAINT `fk_txn_business`
                FOREIGN KEY (`business_id`) REFERENCES `businesses`(`id`) ON DELETE CASCADE
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    ]])

    if Config.Debug then
        print('^2[SD-Businesses]^7 Database tables verified / created.')
    end
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Load all businesses into memory
-- ─────────────────────────────────────────────────────────────────────────────

local function SeedZonesIfMissing()
    -- Insert pre-defined zones that do not yet have a DB row.
    for _, zone in ipairs(Config.RegisterBusinessZones) do
        local bt = BusinessTypes[zone.business_type]
        if bt then
            MySQL.query.await([[
                INSERT IGNORE INTO `businesses`
                    (`zone_id`, `business_type`, `business_name`, `cash_balance`, `upgrade_tier`)
                VALUES (?, ?, ?, 0, 'basic')
            ]], {
                zone.zone_id,
                zone.business_type,
                zone.display_name,
            })
        end
    end
end

local function LoadAllBusinesses()
    ActiveBusinesses = {}
    ZoneOwnership    = {}

    local rows = MySQL.query.await('SELECT * FROM `businesses`') or {}
    for _, row in ipairs(rows) do
        -- Attach npcs
        local npcs = MySQL.query.await(
            'SELECT * FROM `business_npcs` WHERE `business_id` = ?',
            { row.id }
        ) or {}

        local npcMap = {}
        for _, npc in ipairs(npcs) do
            npcMap[npc.id] = npc
        end

        ActiveBusinesses[row.id] = {
            id               = row.id,
            zone_id          = row.zone_id,
            owner_citizenid  = row.owner_citizenid,
            business_type    = row.business_type,
            business_name    = row.business_name,
            cash_balance     = row.cash_balance,
            upgrade_tier     = row.upgrade_tier,
            purchased_at     = row.purchased_at,
            last_income_tick = row.last_income_tick,
            last_wage_tick   = row.last_wage_tick,
            for_sale_price   = row.for_sale_price,
            npcs             = npcMap,
            -- Runtime fields (not persisted):
            dirty            = false,
        }

        ZoneOwnership[row.zone_id] = row.id
    end

    if Config.Debug then
        print('^2[SD-Businesses]^7 Loaded ' .. #rows .. ' businesses into memory.')
    end
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Periodic persistence
-- ─────────────────────────────────────────────────────────────────────────────

local function PersistDirtyBusinesses()
    local count = 0
    for _, biz in pairs(ActiveBusinesses) do
        if biz.dirty then
            MySQL.query(
                [[UPDATE `businesses` SET
                    `owner_citizenid`  = ?,
                    `business_name`    = ?,
                    `cash_balance`     = ?,
                    `upgrade_tier`     = ?,
                    `last_income_tick` = ?,
                    `last_wage_tick`   = ?,
                    `for_sale_price`   = ?
                WHERE `id` = ?]],
                {
                    biz.owner_citizenid,
                    biz.business_name,
                    biz.cash_balance,
                    biz.upgrade_tier,
                    biz.last_income_tick,
                    biz.last_wage_tick,
                    biz.for_sale_price,
                    biz.id,
                }
            )
            biz.dirty = false
            count     = count + 1
        end
    end
    if Config.Debug and count > 0 then
        print('^2[SD-Businesses]^7 Persisted ' .. count .. ' dirty business records.')
    end
end

CreateThread(function()
    -- Wait until oxmysql is ready.
    while GetResourceState('oxmysql') ~= 'started' do
        Wait(500)
    end
    Wait(1000)

    EnsureTables()
    SeedZonesIfMissing()
    LoadAllBusinesses()

    -- Periodic dirty-write every 5 minutes.
    while true do
        Wait(300000) -- 5 min
        PersistDirtyBusinesses()
    end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource == GetCurrentResourceName() then
        PersistDirtyBusinesses()
    end
end)

-- ─────────────────────────────────────────────────────────────────────────────
-- Internal helpers (used by other server files)
-- ─────────────────────────────────────────────────────────────────────────────

--- Mark a business as needing a DB write on next save cycle.
---@param business_id number
function MarkBusinessDirty(business_id)
    if ActiveBusinesses[business_id] then
        ActiveBusinesses[business_id].dirty = true
    end
end

--- Retrieve a single business by id.
---@param business_id number
---@return table|nil
function GetBusinessById(business_id)
    return ActiveBusinesses[business_id]
end

--- Retrieve a business by zone_id string.
---@param zone_id string
---@return table|nil
function GetBusinessByZone(zone_id)
    local id = ZoneOwnership[zone_id]
    if id then return ActiveBusinesses[id] end
    return nil
end

--- Return all businesses owned by a citizenid.
---@param citizenid string
---@return table[]
function GetPlayerBusinesses(citizenid)
    local result = {}
    for _, biz in pairs(ActiveBusinesses) do
        if biz.owner_citizenid == citizenid then
            result[#result + 1] = biz
        end
    end
    return result
end

--- Return all active businesses (every zone, owned or not).
---@return table
function GetActiveBusinesses()
    return ActiveBusinesses
end

--- Add a freshly-inserted business row into the in-memory cache.
---@param row table  raw DB row
function RegisterBusinessInCache(row)
    ActiveBusinesses[row.id] = {
        id               = row.id,
        zone_id          = row.zone_id,
        owner_citizenid  = row.owner_citizenid,
        business_type    = row.business_type,
        business_name    = row.business_name,
        cash_balance     = row.cash_balance or 0,
        upgrade_tier     = row.upgrade_tier or 'basic',
        purchased_at     = row.purchased_at,
        last_income_tick = row.last_income_tick,
        last_wage_tick   = row.last_wage_tick,
        for_sale_price   = row.for_sale_price,
        npcs             = {},
        dirty            = false,
    }
    ZoneOwnership[row.zone_id] = row.id
end

--- Remove a business from the in-memory cache (used after DELETE).
---@param business_id number
function UnregisterBusinessFromCache(business_id)
    local biz = ActiveBusinesses[business_id]
    if biz then
        ZoneOwnership[biz.zone_id] = nil
    end
    ActiveBusinesses[business_id] = nil
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Exports
-- ─────────────────────────────────────────────────────────────────────────────

exports('GetBusiness',          GetBusinessById)
exports('GetPlayerBusinesses',  GetPlayerBusinesses)
exports('GetActiveBusinesses',  GetActiveBusinesses)

-- ─────────────────────────────────────────────────────────────────────────────
-- Broadcast all businesses to a newly connected player (for blips/targeting)
-- ─────────────────────────────────────────────────────────────────────────────

AddEventHandler('playerJoining', function()
    local src = source
    -- Small delay so the client-side scripts have time to initialise.
    SetTimeout(3000, function()
        local payload = {}
        for _, biz in pairs(ActiveBusinesses) do
            payload[#payload + 1] = {
                id            = biz.id,
                zone_id       = biz.zone_id,
                business_type = biz.business_type,
                business_name = biz.business_name,
                upgrade_tier  = biz.upgrade_tier,
                is_owned      = (biz.owner_citizenid ~= nil),
                for_sale      = (biz.for_sale_price ~= nil),
            }
        end
        TriggerClientEvent('sd_businesses:client:receiveBusinessList', src, payload)
    end)
end)

-- Also re-broadcast whenever a business changes ownership.
function BroadcastBusinessUpdate(business_id)
    local biz = ActiveBusinesses[business_id]
    if not biz then return end
    local payload = {
        id            = biz.id,
        zone_id       = biz.zone_id,
        business_type = biz.business_type,
        business_name = biz.business_name,
        upgrade_tier  = biz.upgrade_tier,
        is_owned      = (biz.owner_citizenid ~= nil),
        for_sale      = (biz.for_sale_price ~= nil),
    }
    TriggerClientEvent('sd_businesses:client:updateBusiness', -1, payload)
end

if Config.Debug then
    print('^2[SD-Businesses]^7 main.lua loaded.')
end

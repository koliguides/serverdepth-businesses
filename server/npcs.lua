-- serverdepth_businesses | server/npcs.lua
-- NPC roster management: hire, fire, wages, happiness, and client-side spawn signals.

-- ─────────────────────────────────────────────────────────────────────────────
-- Constants
-- ─────────────────────────────────────────────────────────────────────────────

local HAPPINESS_MIN      = 0
local HAPPINESS_MAX      = 100
local HAPPINESS_DECAY    = 15  -- points lost per missed wage payment
local HAPPINESS_RECOVERY = 5   -- points gained per paid wage payment

-- ─────────────────────────────────────────────────────────────────────────────
-- HireNPC
-- ─────────────────────────────────────────────────────────────────────────────

--- Add an NPC to a business roster.
---@param src        number   owner server source
---@param business_id number
---@param role       string
---@param npc_name   string
---@param wage       number   per-interval wage; defaults to role base_wage if 0
---@return table { success, reason, npc_id }
function HireNPC(src, business_id, role, npc_name, wage)
    local citizenid = Framework.GetCitizenId(src)
    if not citizenid then return { success = false, reason = 'Player not found.' } end

    local biz = GetBusinessById(business_id)
    if not biz or biz.owner_citizenid ~= citizenid then
        return { success = false, reason = 'Not your business.' }
    end

    local bt = BusinessTypes[biz.business_type]
    if not bt then return { success = false, reason = 'Invalid business type.' } end

    if not IsRoleValidForType(biz.business_type, role) then
        return { success = false, reason = ('Role "%s" is not valid for a %s.'):format(role, bt.label) }
    end

    local roleConfig = Config.NPCRoles[role]
    if not roleConfig then
        return { success = false, reason = 'Unknown NPC role.' }
    end

    -- Tier-adjusted staff cap.
    local tierConfig  = Config.UpgradeTiers[biz.upgrade_tier] or Config.UpgradeTiers['basic']
    local maxStaff    = bt.max_npc_staff + (tierConfig.max_npc_bonus or 0)
    local currentCount = 0
    for _ in pairs(biz.npcs) do currentCount = currentCount + 1 end

    if currentCount >= maxStaff then
        return { success = false, reason = ('Your business can only have %d staff at this tier.'):format(maxStaff) }
    end

    -- Validate / clamp wage.
    wage = math.floor(tonumber(wage) or 0)
    if wage < 1 then wage = roleConfig.base_wage end

    -- Sanitise NPC name.
    npc_name = tostring(npc_name or ''):match('^%s*(.-)%s*$')
    if npc_name == '' then npc_name = roleConfig.label end
    npc_name = npc_name:sub(1, 100)

    -- Insert into DB.
    local npc_id = MySQL.insert.await(
        [[INSERT INTO `business_npcs` (`business_id`,`role`,`npc_name`,`wage`,`happiness`)
          VALUES (?,?,?,?,75)]],
        { business_id, role, npc_name, wage }
    )
    if not npc_id then
        return { success = false, reason = 'Database error when hiring NPC.' }
    end

    -- Update cache.
    biz.npcs[npc_id] = {
        id          = npc_id,
        business_id = business_id,
        role        = role,
        npc_name    = npc_name,
        wage        = wage,
        happiness   = 75,
        hired_at    = os.date('%Y-%m-%d %H:%M:%S'),
    }

    -- Signal nearby clients to spawn this NPC.
    NotifyClientsSpawnNPC(business_id, biz.npcs[npc_id])

    Framework.Notify(src, ('%s hired as %s for $%d/interval.'):format(npc_name, roleConfig.label, wage), 'success')

    return { success = true, npc_id = npc_id }
end

-- ─────────────────────────────────────────────────────────────────────────────
-- FireNPC
-- ─────────────────────────────────────────────────────────────────────────────

---@param src number
---@param business_id number
---@param npc_id number
---@return table
function FireNPC(src, business_id, npc_id)
    local citizenid = Framework.GetCitizenId(src)
    if not citizenid then return { success = false, reason = 'Player not found.' } end

    local biz = GetBusinessById(business_id)
    if not biz or biz.owner_citizenid ~= citizenid then
        return { success = false, reason = 'Not your business.' }
    end

    local npc = biz.npcs[npc_id]
    if not npc then
        return { success = false, reason = 'NPC not found in this business.' }
    end

    MySQL.query.await('DELETE FROM `business_npcs` WHERE `id` = ?', { npc_id })
    biz.npcs[npc_id] = nil

    -- Signal clients to despawn.
    TriggerClientEvent('sd_businesses:client:despawnNPC', -1, business_id, npc_id)

    Framework.Notify(src, (npc.npc_name .. ' has been let go.'), 'inform')
    return { success = true }
end

-- ─────────────────────────────────────────────────────────────────────────────
-- SetWage
-- ─────────────────────────────────────────────────────────────────────────────

---@param src number
---@param business_id number
---@param npc_id number
---@param new_wage number
---@return table
function SetNPCWage(src, business_id, npc_id, new_wage)
    local citizenid = Framework.GetCitizenId(src)
    if not citizenid then return { success = false, reason = 'Player not found.' } end

    local biz = GetBusinessById(business_id)
    if not biz or biz.owner_citizenid ~= citizenid then
        return { success = false, reason = 'Not your business.' }
    end

    local npc = biz.npcs[npc_id]
    if not npc then return { success = false, reason = 'NPC not found.' } end

    new_wage = math.floor(math.max(1, tonumber(new_wage) or 1))

    MySQL.query('UPDATE `business_npcs` SET `wage` = ? WHERE `id` = ?', { new_wage, npc_id })
    npc.wage = new_wage

    Framework.Notify(src, ('%s wage updated to $%d.'):format(npc.npc_name, new_wage), 'inform')
    return { success = true }
end

-- ─────────────────────────────────────────────────────────────────────────────
-- ListNPCs (for owner UI)
-- ─────────────────────────────────────────────────────────────────────────────

---@param business_id number
---@return table[]
function ListNPCs(business_id)
    local biz = GetBusinessById(business_id)
    if not biz then return {} end

    local result = {}
    for _, npc in pairs(biz.npcs) do
        local roleConfig = Config.NPCRoles[npc.role] or {}
        result[#result + 1] = {
            id             = npc.id,
            role           = npc.role,
            role_label     = roleConfig.label or npc.role,
            npc_name       = npc.npc_name,
            wage           = npc.wage,
            happiness      = npc.happiness,
            productivity   = math.floor(npc.happiness),
            hired_at       = npc.hired_at,
            base_wage      = roleConfig.base_wage or npc.wage,
        }
    end

    table.sort(result, function(a, b) return a.id < b.id end)
    return result
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Happiness / wage payment
-- ─────────────────────────────────────────────────────────────────────────────

--- Process a single wage payment for one NPC.
--- Returns the wage actually paid (may be 0 if business couldn't afford it).
---@param biz table
---@param npc table
---@return number  amount deducted
local function PayOneNPC(biz, npc)
    if biz.cash_balance >= npc.wage then
        biz.cash_balance        = biz.cash_balance - npc.wage
        npc.happiness           = math.min(HAPPINESS_MAX, npc.happiness + HAPPINESS_RECOVERY)
        MySQL.query('UPDATE `business_npcs` SET `happiness` = ? WHERE `id` = ?', { npc.happiness, npc.id })
        return npc.wage
    else
        -- Can't pay — happiness decays.
        npc.happiness = math.max(HAPPINESS_MIN, npc.happiness - HAPPINESS_DECAY)
        MySQL.query('UPDATE `business_npcs` SET `happiness` = ? WHERE `id` = ?', { npc.happiness, npc.id })
        return 0
    end
end

--- Run wage payments for ALL businesses. Called on interval from income.lua.
function ProcessWagePayments()
    for _, biz in pairs(GetActiveBusinesses()) do
        if biz.owner_citizenid then
            local totalWages = 0
            for _, npc in pairs(biz.npcs) do
                totalWages = totalWages + PayOneNPC(biz, npc)
            end

            if totalWages > 0 then
                MySQL.query(
                    [[INSERT INTO `business_transactions`
                        (`business_id`,`type`,`amount`,`notes`)
                      VALUES (?,?,?,?)]],
                    { biz.id, 'wage_payment', -totalWages, 'Staff wages' }
                )
                biz.dirty = true
            end

            MarkBusinessDirty(biz.id)

            -- Notify online owner.
            local allPlayers = Framework.GetAllPlayers()
            for _, p in ipairs(allPlayers) do
                if p.citizenid == biz.owner_citizenid then
                    if totalWages > 0 then
                        Framework.Notify(p.src, ('$%d in staff wages paid from %s.'):format(totalWages, biz.business_name), 'inform', 8000)
                    else
                        Framework.Notify(p.src, ('Warning: %s could not pay all staff wages! NPC happiness is dropping.'):format(biz.business_name), 'warning', 10000)
                    end
                    break
                end
            end
        end
    end
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Client-side spawn signals
-- ─────────────────────────────────────────────────────────────────────────────

--- Build the NPC spawn payload for clients.
---@param biz_id number
---@return table[]
function BuildNPCSpawnList(biz_id)
    local biz = GetBusinessById(biz_id)
    if not biz then return {} end

    local result     = {}
    local bt         = BusinessTypes[biz.business_type] or {}
    local npcAnims   = bt.npc_animations or {}

    -- Find zone spawn_coords
    local spawnCoords = {}
    for _, zone in ipairs(Config.RegisterBusinessZones) do
        if zone.zone_id == biz.zone_id then
            spawnCoords = zone.spawn_coords or {}
            break
        end
    end

    local idx = 1
    for _, npc in pairs(biz.npcs) do
        local roleConfig = Config.NPCRoles[npc.role] or {}
        local anim       = npcAnims[npc.role] or {}
        local posData    = spawnCoords[idx] or spawnCoords[1] or {}

        result[#result + 1] = {
            npc_id       = npc.id,
            role         = npc.role,
            npc_name     = npc.npc_name,
            model        = roleConfig.model or 'a_m_m_business_01',
            coords       = posData.coords,
            heading      = posData.heading or 0.0,
            anim_dict    = anim.dict or roleConfig.animation_dict,
            anim_name    = anim.clip or roleConfig.animation_name,
            anim_flags   = anim.flags or 1,
            happiness    = npc.happiness,
        }
        idx = idx + 1
    end

    return result
end

--- Tell all clients in range of a business to spawn a single NPC.
---@param business_id number
---@param npc table  NPC record from biz.npcs
function NotifyClientsSpawnNPC(business_id, npc)
    local biz = GetBusinessById(business_id)
    if not biz then return end

    local bt          = BusinessTypes[biz.business_type] or {}
    local npcAnims    = bt.npc_animations or {}
    local roleConfig  = Config.NPCRoles[npc.role] or {}
    local anim        = npcAnims[npc.role] or {}

    local spawnCoords = {}
    for _, zone in ipairs(Config.RegisterBusinessZones) do
        if zone.zone_id == biz.zone_id then
            spawnCoords = zone.spawn_coords or {}
            break
        end
    end

    -- Pick first available slot; a more complex system would track used slots.
    local posData = spawnCoords[1] or {}

    local payload = {
        npc_id    = npc.id,
        role      = npc.role,
        npc_name  = npc.npc_name,
        model     = roleConfig.model or 'a_m_m_business_01',
        coords    = posData.coords,
        heading   = posData.heading or 0.0,
        anim_dict = anim.dict or roleConfig.animation_dict,
        anim_name = anim.clip or roleConfig.animation_name,
        anim_flags = anim.flags or 1,
    }

    TriggerClientEvent('sd_businesses:client:spawnNPC', -1, business_id, payload)
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Network events
-- ─────────────────────────────────────────────────────────────────────────────

RegisterNetEvent('sd_businesses:server:hireNPC', function(business_id, role, npc_name, wage)
    local src    = source
    local result = HireNPC(src, business_id, role, npc_name, wage)
    if not result.success then
        Framework.Notify(src, result.reason, 'error')
    end
    TriggerClientEvent('sd_businesses:client:hireResult', src, result)
end)

RegisterNetEvent('sd_businesses:server:fireNPC', function(business_id, npc_id)
    local src    = source
    local result = FireNPC(src, business_id, npc_id)
    if not result.success then
        Framework.Notify(src, result.reason, 'error')
    end
    TriggerClientEvent('sd_businesses:client:fireResult', src, result)
end)

RegisterNetEvent('sd_businesses:server:setWage', function(business_id, npc_id, new_wage)
    local src    = source
    local result = SetNPCWage(src, business_id, npc_id, new_wage)
    if not result.success then
        Framework.Notify(src, result.reason, 'error')
    end
end)

RegisterNetEvent('sd_businesses:server:requestNPCList', function(business_id)
    local src      = source
    local citizenid = Framework.GetCitizenId(src)
    local biz      = GetBusinessById(business_id)

    if not biz or biz.owner_citizenid ~= citizenid then
        TriggerClientEvent('sd_businesses:client:npcList', src, {})
        return
    end

    TriggerClientEvent('sd_businesses:client:npcList', src, ListNPCs(business_id))
end)

-- When a player enters a business zone, send them the full NPC spawn list.
RegisterNetEvent('sd_businesses:server:playerEnteredZone', function(zone_id)
    local src = source
    local biz = GetBusinessByZone(zone_id)
    if not biz then return end
    local spawnList = BuildNPCSpawnList(biz.id)
    TriggerClientEvent('sd_businesses:client:spawnNPCList', src, biz.id, spawnList)
end)

exports('HireNPC',         HireNPC)
exports('FireNPC',         FireNPC)
exports('ListNPCs',        ListNPCs)
exports('ProcessWagePayments', ProcessWagePayments)

if Config.Debug then
    print('^2[SD-Businesses]^7 npcs.lua loaded.')
end

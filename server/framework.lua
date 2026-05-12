-- serverdepth_businesses | server/framework.lua
-- Auto-detects QBox or QBCore and exposes a unified helper API.
-- All other server files should call Framework.* rather than touching QBCore/QBox directly.

Framework = Framework or {}

local _framework = nil  -- 'qbox' | 'qbcore'
local _core      = nil

-- ─────────────────────────────────────────────────────────────────────────────
-- Detection
-- ─────────────────────────────────────────────────────────────────────────────

local function detect()
    -- QBox is the preferred framework; check for it first.
    local ok, result = pcall(function()
        return GetResourceState('qbx_core') == 'started'
    end)
    if ok and result then
        _framework = 'qbox'
        local exports_ok, core = pcall(function() return exports['qbx_core']:GetCoreObject() end)
        if exports_ok and core then
            _core = core
            if Config.Debug then
                print('^2[SD-Businesses]^7 Framework: QBox (qbx_core) detected')
            end
            return
        end
    end

    -- Fall back to QBCore.
    local ok2, qb = pcall(function() return exports['qb-core']:GetCoreObject() end)
    if ok2 and qb then
        _framework = 'qbcore'
        _core = qb
        if Config.Debug then
            print('^2[SD-Businesses]^7 Framework: QBCore detected (fallback)')
        end
        return
    end

    -- Fatal — neither framework found.
    error('[SD-Businesses] FATAL: Neither qbx_core nor qb-core is running. Cannot start.')
end

detect()

-- ─────────────────────────────────────────────────────────────────────────────
-- Public API
-- ─────────────────────────────────────────────────────────────────────────────

--- Return the framework string identifier: 'qbox' or 'qbcore'.
function Framework.GetName()
    return _framework
end

--- Return the raw core object (use sparingly; prefer Framework helpers).
function Framework.GetCore()
    return _core
end

--- Retrieve a player object from a server id.
--- Returns nil if the player is not found.
---@param src number  server source id
---@return table|nil
function Framework.GetPlayer(src)
    local ok, player = pcall(function()
        if _framework == 'qbox' then
            return exports['qbx_core']:GetPlayer(src)
        else
            return _core.Functions.GetPlayer(src)
        end
    end)
    if ok then return player end
    return nil
end

--- Get citizenid string for a source.
---@param src number
---@return string|nil
function Framework.GetCitizenId(src)
    local player = Framework.GetPlayer(src)
    if not player then return nil end
    if _framework == 'qbox' then
        return player.PlayerData and player.PlayerData.citizenid
    else
        return player.PlayerData and player.PlayerData.citizenid
    end
end

--- Get the player's full name.
---@param src number
---@return string
function Framework.GetPlayerName(src)
    local player = Framework.GetPlayer(src)
    if not player then return 'Unknown' end
    if _framework == 'qbox' then
        local pd = player.PlayerData
        if pd and pd.charinfo then
            return (pd.charinfo.firstname or '') .. ' ' .. (pd.charinfo.lastname or '')
        end
    else
        local pd = player.PlayerData
        if pd and pd.charinfo then
            return (pd.charinfo.firstname or '') .. ' ' .. (pd.charinfo.lastname or '')
        end
    end
    return 'Unknown'
end

--- Get cash in the player's wallet ($cash).
---@param src number
---@return number
function Framework.GetCash(src)
    local player = Framework.GetPlayer(src)
    if not player then return 0 end
    if _framework == 'qbox' then
        local ok, amt = pcall(function()
            return exports['qbx_core']:GetPlayer(src).Functions.GetMoney('cash')
        end)
        return ok and (amt or 0) or 0
    else
        local ok, amt = pcall(function()
            return player.Functions.GetMoney('cash')
        end)
        return ok and (amt or 0) or 0
    end
end

--- Remove cash from wallet. Returns true on success.
---@param src number
---@param amount number
---@param reason string
---@return boolean
function Framework.RemoveCash(src, amount, reason)
    local player = Framework.GetPlayer(src)
    if not player then return false end
    local ok, result = pcall(function()
        return player.Functions.RemoveMoney('cash', amount, reason or 'business')
    end)
    return ok and (result ~= false)
end

--- Add cash to wallet. Returns true on success.
---@param src number
---@param amount number
---@param reason string
---@return boolean
function Framework.AddCash(src, amount, reason)
    local player = Framework.GetPlayer(src)
    if not player then return false end
    local ok = pcall(function()
        player.Functions.AddMoney('cash', amount, reason or 'business')
    end)
    return ok
end

--- Get bank balance.
---@param src number
---@return number
function Framework.GetBank(src)
    local player = Framework.GetPlayer(src)
    if not player then return 0 end
    local ok, amt = pcall(function()
        return player.Functions.GetMoney('bank')
    end)
    return ok and (amt or 0) or 0
end

--- Remove bank money.
---@param src number
---@param amount number
---@param reason string
---@return boolean
function Framework.RemoveBank(src, amount, reason)
    local player = Framework.GetPlayer(src)
    if not player then return false end
    local ok, result = pcall(function()
        return player.Functions.RemoveMoney('bank', amount, reason or 'business')
    end)
    return ok and (result ~= false)
end

--- Add bank money.
---@param src number
---@param amount number
---@param reason string
---@return boolean
function Framework.AddBank(src, amount, reason)
    local player = Framework.GetPlayer(src)
    if not player then return false end
    local ok = pcall(function()
        player.Functions.AddMoney('bank', amount, reason or 'business')
    end)
    return ok
end

--- Notify a player via ox_lib (falls back to framework notify).
---@param src number
---@param message string
---@param ntype string  'success' | 'error' | 'inform' | 'warning'
---@param duration number  milliseconds
function Framework.Notify(src, message, ntype, duration)
    ntype    = ntype    or 'inform'
    duration = duration or 5000
    local ok = pcall(function()
        TriggerClientEvent('ox_lib:notify', src, {
            title       = 'Business',
            description = message,
            type        = ntype,
            duration    = duration,
        })
    end)
    if not ok then
        -- ox_lib not available, use framework fallback
        TriggerClientEvent('QBCore:Notify', src, message, ntype, duration)
    end
end

--- Check whether a player has a specific ace permission.
---@param src number
---@param ace string
---@return boolean
function Framework.HasAce(src, ace)
    return IsPlayerAceAllowed(tostring(src), ace)
end

--- Return all online players as an array of { src, citizenid }.
---@return table[]
function Framework.GetAllPlayers()
    local result = {}
    local ok, players = pcall(function()
        if _framework == 'qbox' then
            return exports['qbx_core']:GetPlayers()
        else
            return _core.Functions.GetPlayers()
        end
    end)
    if ok and players then
        for src, _ in pairs(players) do
            local cid = Framework.GetCitizenId(src)
            if cid then
                result[#result + 1] = { src = src, citizenid = cid }
            end
        end
    end
    return result
end

if Config.Debug then
    print('^2[SD-Businesses]^7 framework.lua loaded — using: ' .. (_framework or 'NONE'))
end

ESX = exports[Config.Engine]:getSharedObject()

local RESOURCE = GetCurrentResourceName()

local function log(msg, ...)
    print(('[%s] ' .. msg):format(RESOURCE, ...))
end

local function flag(src, reason)
    log('Suspicious: %s (id %s) - %s', GetPlayerName(src) or 'unknown', src, reason)
end

local function isRunning(res)
    local state = GetResourceState(res)
    return state == 'started' or state == 'starting'
end

local function stashId(gang)
    return (gang.Stash and gang.Stash.id) or ('gang_' .. gang.JobName)
end

-- Inventory bridge ---------------------------------------------------
local Inventories = {
    ox = {
        resource = 'ox_inventory',
        registerStash = function(gang)
            local s = gang.Stash
            exports.ox_inventory:RegisterStash(
                stashId(gang),
                s.label or gang.JobName,
                s.slots or 50,
                s.weight or 100000,
                false,                    -- shared stash for the whole gang
                { [gang.JobName] = 0 },   -- only this job can open it
                s.coords                  -- ox also checks the distance
            )
        end,
        openStash = function(src, gang)
            exports.ox_inventory:forceOpenInventory(src, 'stash', stashId(gang))
        end,
    },

    qs = {
        resource = 'qs-inventory',
        openStash = function(src, gang)
            local s = gang.Stash
            local id, slots, weight = stashId(gang), s.slots or 50, s.weight or 100000
            exports['qs-inventory']:RegisterStash(src, id, slots, weight)
            TriggerClientEvent('westman_gangz:client:openQsStash', src, id, slots, weight)
        end,
    },

    esx = {}, -- no stash support, armory still works
}

local function getInventory()
    local name = Config.Inventory or 'auto'

    if name == 'auto' then
        if isRunning('ox_inventory') then
            name = 'ox'
        elseif isRunning('qs-inventory') then
            name = 'qs'
        else
            name = 'esx'
        end
    end

    local inv = Inventories[name]
    if not inv then
        log('Unknown Config.Inventory "%s", falling back to "esx".', tostring(name))
        name, inv = 'esx', Inventories.esx
    end

    return inv, name
end

-- Helpers ------------------------------------------------------------
local function getGangByJob(jobName)
    for _, gang in pairs(Gangs) do
        if type(gang) == 'table' and gang.JobName == jobName then
            return gang
        end
    end
end

local function findArmoryItem(gang, itemName)
    for _, item in ipairs(gang.ArmoryItems or {}) do
        if item.hash == itemName then return item end
    end
end

local function getBalance(xPlayer)
    if Config.MoneyType == 'bank' then
        return xPlayer.getAccount('bank').money
    end
    return xPlayer.getMoney()
end

local function takeMoney(xPlayer, amount)
    if Config.MoneyType == 'bank' then
        xPlayer.removeAccountMoney('bank', amount)
    else
        xPlayer.removeMoney(amount)
    end
end

-- Armory -------------------------------------------------------------
RegisterNetEvent('westman_gangz:Armories', function(itemName, amount)
    local src = source
    if type(itemName) ~= 'string' then return end

    local xPlayer = ESX.GetPlayerFromId(src)
    if not xPlayer then return end

    local gang = getGangByJob(xPlayer.getJob().name)
    if not gang or not gang.Armory then
        return flag(src, 'armory purchase without a gang job')
    end

    local dist = #(GetEntityCoords(GetPlayerPed(src)) - gang.Armory)
    if dist > 5.0 then
        return flag(src, ('armory purchase from %.1f m away'):format(dist))
    end

    local item = findArmoryItem(gang, itemName)
    if not item then
        return flag(src, 'unknown armory item: ' .. itemName)
    end

    amount = math.floor(tonumber(amount) or 0)
local min, max = item.min or 1, item.max or 1
if amount < min or amount > max then
    return flag(src, ('invalid amount %d for %s (allowed %d-%d)'):format(amount, itemName, min, max))
end
local price = math.max(0, item.cost or 0) * amount

    if getBalance(xPlayer) < price then
        return xPlayer.showNotification(Strings.NoMoney)
    end

    if not xPlayer.canCarryItem(itemName, amount) then
        return xPlayer.showNotification(Strings.CantCarry or "You don't have enough space")
    end

    takeMoney(xPlayer, price)
    xPlayer.addInventoryItem(itemName, amount)

    xPlayer.showNotification(('%s %d %s %s %d%s'):format(
        Strings.YouBought, amount, ESX.GetItemLabel(itemName) or itemName,
        Strings.For, price, Strings.Currency))
end)

-- Stash --------------------------------------------------------------
RegisterNetEvent('westman_gangz:openStash', function()
    local src = source
    local xPlayer = ESX.GetPlayerFromId(src)
    if not xPlayer then return end

    local gang = getGangByJob(xPlayer.getJob().name)
    if not gang or not gang.Stash then
        return flag(src, 'tried to open a gang stash without a gang job')
    end

    local dist = #(GetEntityCoords(GetPlayerPed(src)) - gang.Stash.coords)
    if dist > 5.0 then
        return flag(src, ('tried to open stash from %.1f m away'):format(dist))
    end

    local inv, name = getInventory()
    if not inv.openStash then
        log('Stashes are not supported with inventory "%s". Set Config.Inventory to "ox" or "qs".', name)
        return xPlayer.showNotification(Strings.StashUnavailable or 'The stash is unavailable')
    end

    inv.openStash(src, gang)
end)

local function registerStashes()
    local inv, name = getInventory()
    if not inv.registerStash then return end

    local count = 0
    for _, gang in pairs(Gangs) do
        if type(gang) == 'table' and gang.Stash then
            inv.registerStash(gang)
            count = count + 1
        end
    end

    log('Registered %d gang stashes (%s).', count, name)
end

AddEventHandler('onServerResourceStart', function(res)
    local inv = getInventory()
    if res == RESOURCE or (inv.resource and res == inv.resource) then
        registerStashes()
    end
end)

if GetResourceState('esx_society') ~= 'missing' then
    for _, gang in pairs(Gangs) do
        if type(gang) == 'table' then
            local account = 'society_' .. gang.JobName
            TriggerEvent('esx_society:registerSociety', gang.JobName,
                gang.Blip and gang.Blip.name or gang.JobName,
                account, account, account, { type = 'private' })
        end
    end
end
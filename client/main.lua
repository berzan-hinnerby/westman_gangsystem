ESX = exports[Config.Engine]:getSharedObject()

local blips = {}
local PlayerData = {}

-- Uses an existing global DrawText3D if one is defined elsewhere
local DrawText3D = DrawText3D or function(x, y, z, text)
    local onScreen, sx, sy = World3dToScreen2d(x, y, z)
    if not onScreen then return end
    SetTextScale(0.35, 0.35)
    SetTextFont(4)
    SetTextProportional(true)
    SetTextColour(255, 255, 255, 215)
    SetTextCentre(true)
    BeginTextCommandDisplayText("STRING")
    AddTextComponentSubstringPlayerName(text)
    EndTextCommandDisplayText(sx, sy)
end

local function getGang()
    local job = PlayerData.job and PlayerData.job.name
    if not job then return nil end
    for _, gang in pairs(Gangs) do
        if type(gang) == 'table' and gang.JobName == job then
            return gang
        end
    end
end

-- Blips --------------------------------------------------------------
local function addGangBlip(jobName, cfg)
    local blip = AddBlipForCoord(cfg.coords.x, cfg.coords.y, cfg.coords.z)
    SetBlipSprite(blip, cfg.id)
    SetBlipDisplay(blip, 4)
    SetBlipScale(blip, 1.0)
    SetBlipColour(blip, cfg.color)
    SetBlipAsShortRange(blip, true)
    BeginTextCommandSetBlipName("STRING")
    AddTextComponentSubstringPlayerName(cfg.name)
    EndTextCommandSetBlipName(blip)
    blips[jobName] = blip
end

local function removeGangBlip(jobName)
    if blips[jobName] then
        RemoveBlip(blips[jobName])
        blips[jobName] = nil
    end
end

local function refreshGangBlips()
    local job = PlayerData.job and PlayerData.job.name
    for _, gang in pairs(Gangs) do
        if type(gang) == 'table' and gang.Blip then
            local shouldShow = gang.Blip.show and job == gang.JobName
            local exists = blips[gang.JobName] ~= nil
            if shouldShow and not exists then
                addGangBlip(gang.JobName, gang.Blip)
            elseif not shouldShow and exists then
                removeGangBlip(gang.JobName)
            end
        end
    end
end

RegisterNetEvent('esx:playerLoaded', function(data)
    PlayerData = data
    refreshGangBlips()
end)

RegisterNetEvent('esx:setJob', function(job)
    PlayerData.job = job
    refreshGangBlips()
end)

CreateThread(function()
    while not ESX.IsPlayerLoaded() do Wait(100) end
    PlayerData = ESX.GetPlayerData()
    refreshGangBlips()
end)

-- Vehicles -----------------------------------------------------------
local function modelHash(h)
    return type(h) == 'string' and joaat(h) or h
end

local function isGangVehicle(gang, veh)
    local model = GetEntityModel(veh)
    for _, v in ipairs(gang.GarageVehicles or {}) do
        if modelHash(v.hash) == model then return true end
    end
    return false
end

local function spawnGangVehicle(gang, hash, label)
    local pos = gang.VehicleSpawn
    if not pos then
        return print(('[%s] No VehicleSpawn configured for gang "%s"'):format(GetCurrentResourceName(), gang.JobName))
    end

    if IsPositionOccupied(pos.x, pos.y, pos.z, 5.0, false, true, false, false, false, 0, false) then
        return ESX.ShowNotification(Strings.VehicleIsInTheWay)
    end

    ESX.Game.SpawnVehicle(hash, pos, gang.VehicleSpawnHeading or 0.0, function()
        ESX.ShowNotification(Strings.RolledOutVehicle .. " " .. (label or ""))
    end)
end

-- Menus --------------------------------------------------------------
local function openGarageMenu(gang)
    local title = (gang.Blip and gang.Blip.name or "Gang") .. " - " .. Strings.Garage
    ESX.UI.Menu.Open("default", GetCurrentResourceName(), "gang_garage", {
        title = title,
        align = 'center',
        elements = gang.GarageVehicles or {}
    }, function(data, menu)
        if data.current.hash then
            menu.close()
            spawnGangVehicle(gang, data.current.hash, data.current.label)
        end
    end, function(_, menu)
        menu.close()
    end)
end

local function openArmoryMenu(gang)
    local items = gang.ArmoryItems
    if not items or #items == 0 then
        return ESX.ShowNotification(Strings.ArmoryEmpty)
    end

    local title = (gang.Blip and gang.Blip.name or "Gang") .. " - " .. Strings.ArmoryMenu
    ESX.UI.Menu.Open("default", GetCurrentResourceName(), "gang_armory", {
        title = title,
        align = 'center',
        elements = items
    }, function(data, menu)
        if data.current.hash then
            -- Only the item name is sent; price and amount are decided by the server
            TriggerServerEvent("westman_gangz:Armories", data.current.hash, data.current.value)
            menu.close()
        end
    end, function(_, menu)
        ESX.ShowNotification(Strings.ClosedDownMenu)
        menu.close()
    end)
end

-- qs-inventory stash (triggered by the server after validation)
RegisterNetEvent('westman_gangz:client:openQsStash', function(id, slots, weight)
    TriggerServerEvent('inventory:server:OpenInventory', 'stash', id, { maxweight = weight, slots = slots })
    TriggerEvent('inventory:client:SetCurrentStash', id)
end)

-- Interaction points -------------------------------------------------
local points = {
    {
        coords = function(g) return g.Armory end,
        radius = 3.0, text = 'OpenArmoryMenu',
        action = function(g) openArmoryMenu(g) end
    },
    {
        coords = function(g) return g.Garage end,
        radius = 3.0, text = 'OpenGarageMenu',
        action = function(g) openGarageMenu(g) end
    },

{
    coords = function(g) return g.BossMenu end,
    radius = 2.5, text = 'OpenBossMenu',
    action = function(g) Config.BossMenuExport(g.JobName) end
},
    
    {
        coords = function(g) return g.Wardrobe end,
        radius = 2.5, text = 'OpenWardrobe',
        action = function() Config.WardrobeEvent() end
    },
    {
        coords = function(g) return g.Stash and g.Stash.coords end,
        radius = 2.5, text = 'OpenStash',
        action = function() TriggerServerEvent('westman_gangz:openStash') end
    },
    {
        coords = function(g) return g.StoreVehicle end,
        radius = 2.5, text = 'StoreVehicle',
        marker = 6, rotX = 270.0, scale = 3.0, zOffset = 0.99,
        condition = function(ped) return IsPedInAnyVehicle(ped, false) end,
        action = function(g, ped)
            local veh = GetVehiclePedIsIn(ped, false)
            if GetPedInVehicleSeat(veh, -1) ~= ped then return end
            if not isGangVehicle(g, veh) then
                return ESX.ShowNotification(Strings.NotGangVehicle or "This is not a gang vehicle")
            end
            ESX.Game.DeleteVehicle(veh)
            ESX.ShowNotification(Strings.VehicleIsNowInGarage)
        end
    },
}

CreateThread(function()
    while true do
        local sleep = 1500
        local gang = getGang()

        if gang then
            local ped = PlayerPedId()
            local pos = GetEntityCoords(ped)

            for _, p in ipairs(points) do
                local c = p.coords(gang)
                if c and #(pos - c) <= p.radius and (not p.condition or p.condition(ped)) then
                    sleep = 0
                    local s = p.scale or 1.0
                    DrawMarker(p.marker or 25, c.x, c.y, c.z - (p.zOffset or 1.0),
                        0.0, 0.0, 0.0, p.rotX or 0.0, 0.0, 0.0, s, s, s,
                        0, 141, 255, 100, false, true, 2, false, nil, nil, false)
                    DrawText3D(c.x, c.y, c.z, Strings[p.text] or p.text)

                    if IsControlJustReleased(0, 38) then
                        p.action(gang, ped)
                    end
                end
            end
        end

        Wait(sleep)
    end
end)
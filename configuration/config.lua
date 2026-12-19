Config = {

    -- Your core resource name
    Engine = "es_extended",

    -- Automatically create jobs, grades and society accounts on start
    AutoSetup = true,

    -- Inventory system: "auto", "ox", "qs" or "esx"
    -- "auto" detects ox_inventory or qs-inventory automatically.
    -- "esx" has no stash support, but the armory still works.
    Inventory = "auto",

    -- Payment method in the armory: "bank" or "money" (cash)
    MoneyType = "bank",

    -- Boss menu. Receives the gang's job name.
    -- Example for esx_society:
    -- BossMenuExport = function(jobName)
    --     TriggerEvent('esx_society:openBossMenu', jobName, function(_, menu)
    --         menu.close()
    --     end, { wash = false })
    -- end,
    BossMenuExport = function(jobName)
    TriggerEvent('esx_society:openBossMenu', jobName, function(_, menu)
        menu.close()
    end, { wash = false })
end,

    -- Wardrobe. Default is esx_skin; change it if you use another skin script.
    WardrobeEvent = function()
        TriggerEvent("esx_skin:openSaveableMenu")
    end
}


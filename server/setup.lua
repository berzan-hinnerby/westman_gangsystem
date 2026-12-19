if not Config.AutoSetup then return end

local RESOURCE = GetCurrentResourceName()

local function log(msg, ...)
    print(('[%s] ' .. msg):format(RESOURCE, ...))
end

local function isPresent(res)
    return GetResourceState(res) ~= 'missing'
end

local useSociety = isPresent('esx_addonaccount') and isPresent('esx_society')

local function setupJob(gang, label)
    local changed = false

    local job = MySQL.single.await('SELECT name FROM jobs WHERE name = ?', { gang.JobName })
    if not job then
        MySQL.insert.await('INSERT INTO jobs (name, label, whitelisted) VALUES (?, ?, 1)',
            { gang.JobName, label })
        log('Created job "%s"', gang.JobName)
        changed = true
    end

    for _, g in ipairs(gang.Grades or {}) do
        local row = MySQL.single.await(
            'SELECT id, name, label, salary FROM job_grades WHERE job_name = ? AND grade = ?',
            { gang.JobName, g.grade })

        if not row then
            MySQL.insert.await(
                "INSERT INTO job_grades (job_name, grade, name, label, salary, skin_male, skin_female) VALUES (?, ?, ?, ?, ?, '{}', '{}')",
                { gang.JobName, g.grade, g.name, g.label, g.salary or 0 })
            log('Created grade %d (%s) for "%s"', g.grade, g.name, gang.JobName)
            changed = true
        elseif row.name ~= g.name or row.label ~= g.label or row.salary ~= (g.salary or 0) then
            MySQL.update.await('UPDATE job_grades SET name = ?, label = ?, salary = ? WHERE id = ?',
                { g.name, g.label, g.salary or 0, row.id })
            log('Updated grade %d (%s) for "%s"', g.grade, g.name, gang.JobName)
            changed = true
        end
    end

    if gang.Grades and not gang.Grades[#gang.Grades] or (gang.Grades and gang.Grades[#gang.Grades].name ~= 'boss') then
        log('Warning: the highest grade of "%s" is not named "boss" - the boss menu will not work.', gang.JobName)
    end

    return changed
end

local function setupSocietyAccount(gang, label)
    local account = 'society_' .. gang.JobName
    local created = false

    if not MySQL.single.await('SELECT name FROM addon_account WHERE name = ?', { account }) then
        MySQL.insert.await('INSERT INTO addon_account (name, label, shared) VALUES (?, ?, 1)',
            { account, label })
        created = true
    end

    if not MySQL.single.await('SELECT id FROM addon_account_data WHERE account_name = ?', { account }) then
        MySQL.insert.await('INSERT INTO addon_account_data (account_name, money, owner) VALUES (?, 0, NULL)',
            { account })
        created = true
    end

    if created then
        log('Created society account "%s"', account)
    end

    return created
end

MySQL.ready(function()
    local jobsChanged, accountsCreated = false, false

    for _, gang in pairs(Gangs) do
        if type(gang) == 'table' and gang.JobName then
            local label = gang.Label or (gang.Blip and gang.Blip.name) or gang.JobName

            if setupJob(gang, label) then jobsChanged = true end

            if useSociety and setupSocietyAccount(gang, label) then
                accountsCreated = true
            end
        end
    end

    local ESX = exports[Config.Engine]:getSharedObject()

    if jobsChanged then
        if ESX.RefreshJobs then
            ESX.RefreshJobs()
            log('Jobs refreshed.')
        else
            log('Jobs were changed. Restart the server to load them.')
        end
    end

    if accountsCreated then
        log('New society accounts were created. Restart esx_addonaccount and esx_society (or the server) to load them.')
    end

    if useSociety then
        for _, gang in pairs(Gangs) do
            if type(gang) == 'table' and gang.JobName then
                local account = 'society_' .. gang.JobName
                TriggerEvent('esx_society:registerSociety', gang.JobName,
                    gang.Label or gang.JobName, account, account, account, { type = 'private' })
            end
        end
    else
        log('esx_society or esx_addonaccount not found - skipping society setup.')
    end

    log('Setup complete.')
end)
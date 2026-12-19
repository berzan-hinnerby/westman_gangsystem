fx_version "cerulean"
game "gta5"
lua54 "yes"

author "Westman Resourcez"

shared_scripts {
    "@es_extended/imports.lua",
    "configuration/config.lua",
    "configuration/locales.lua",
    "configuration/gangs.lua"
}

client_scripts {
    "client/functions.lua",
    "client/main.lua"
}

server_scripts {
    "@oxmysql/lib/MySQL.lua",
    "server/main.lua",
    "server/setup.lua"
}

dependencies {
    "es_extended",
    "oxmysql",
    "esx_menu_default"
}
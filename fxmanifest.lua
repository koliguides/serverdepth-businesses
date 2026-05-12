fx_version 'cerulean'
game 'gta5'
lua54 'yes'

author 'ServerDepth'
description 'Player-owned civilian businesses with NPC staff for QBox/QBCore'
version '1.0.0'

shared_scripts {
    '@ox_lib/init.lua',
    'config.lua',
    'shared/business_types.lua'
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/framework.lua',
    'server/main.lua',
    'server/ownership.lua',
    'server/npcs.lua',
    'server/income.lua',
    'server/customers.lua',
    'server/commands.lua',
    'server/integration_reputation.lua'
}

client_scripts {
    'client/main.lua',
    'client/npcs.lua',
    'client/nui.lua'
}

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/app.js'
}

dependencies {
    'oxmysql',
    'ox_lib',
    'ox_inventory'
}

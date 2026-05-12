-- serverdepth_businesses | shared/business_types.lua
-- Canonical definitions for every business type.
-- Both server and client consume this table.

BusinessTypes = BusinessTypes or {}

BusinessTypes = {

    -- ─────────────────────────────────────────────────────────────────────
    -- BAR
    -- ─────────────────────────────────────────────────────────────────────
    bar = {
        label              = 'Bar',
        purchase_cost      = 85000,
        base_hourly_income = 420,    -- $ per income tick at full staff, basic tier
        max_npc_staff      = 4,
        required_roles     = { 'bartender', 'bouncer' },
        optional_roles     = { 'cook', 'manager', 'security' },
        blip_sprite        = 93,
        blip_color         = 5,
        blip_scale         = 0.75,
        license_required   = nil,

        -- ox_inventory items this business can sell
        default_price_list = {
            { item = 'beer',        label = 'Beer',         price = 8  },
            { item = 'whiskey',     label = 'Whiskey',      price = 14 },
            { item = 'wine',        label = 'Wine',         price = 12 },
            { item = 'cocktail',    label = 'Cocktail',     price = 16 },
            { item = 'water',       label = 'Water',        price = 3  },
            { item = 'juice',       label = 'Juice',        price = 5  },
        },

        -- Customer interaction at this business type
        customer_interaction = {
            label       = 'Order a Drink',
            description = 'The bartender serves you.',
            npc_role    = 'bartender',
            anim_dict   = 'mp_common',
            anim_name   = 'givetake1_a',
            duration    = 3000,
        },

        -- NPC work animations (overrides role defaults while inside this venue)
        npc_animations = {
            bartender = { dict = 'anim@amb@casino@bar@barcustomer@idle_a', clip = 'idle_a',  flags = 1 },
            bouncer   = { dict = 'amb@world_human_guard_stand@male@idle_a', clip = 'idle_a', flags = 1 },
            cook      = { dict = 'anim@heists@prison_heiststation@cop_control_room_guys', clip = 'idle', flags = 1 },
        },
    },

    -- ─────────────────────────────────────────────────────────────────────
    -- CAR WASH
    -- ─────────────────────────────────────────────────────────────────────
    car_wash = {
        label              = 'Car Wash',
        purchase_cost      = 35000,
        base_hourly_income = 180,
        max_npc_staff      = 2,
        required_roles     = { 'attendant' },
        optional_roles     = { 'manager' },
        blip_sprite        = 100,
        blip_color         = 3,
        blip_scale         = 0.75,
        license_required   = nil,

        default_price_list = {
            { item = nil, label = 'Basic Wash',   price = 50  },
            { item = nil, label = 'Premium Wash', price = 100 },
            { item = nil, label = 'Full Detail',  price = 200 },
        },

        customer_interaction = {
            label       = 'Get Vehicle Washed',
            description = 'An attendant cleans your car.',
            npc_role    = 'attendant',
            anim_dict   = 'amb@world_human_janitor@male@idle_a',
            anim_name   = 'idle_a',
            duration    = 8000,
            vehicle_wash = true,
        },

        npc_animations = {
            attendant = { dict = 'amb@world_human_janitor@male@idle_a', clip = 'idle_a', flags = 1 },
        },
    },

    -- ─────────────────────────────────────────────────────────────────────
    -- FOOD STAND
    -- ─────────────────────────────────────────────────────────────────────
    food_stand = {
        label              = 'Food Stand',
        purchase_cost      = 20000,
        base_hourly_income = 160,
        max_npc_staff      = 2,
        required_roles     = { 'cook' },
        optional_roles     = { 'manager' },
        blip_sprite        = 52,
        blip_color         = 2,
        blip_scale         = 0.65,
        license_required   = nil,

        default_price_list = {
            { item = 'sandwich',   label = 'Sandwich',   price = 6  },
            { item = 'hotdog',     label = 'Hot Dog',    price = 5  },
            { item = 'taco',       label = 'Taco',       price = 7  },
            { item = 'burger',     label = 'Burger',     price = 10 },
            { item = 'soda',       label = 'Soda',       price = 4  },
            { item = 'coffee',     label = 'Coffee',     price = 5  },
        },

        customer_interaction = {
            label       = 'Buy Food',
            description = 'Purchase a meal from the stand.',
            npc_role    = 'cook',
            anim_dict   = 'mp_common',
            anim_name   = 'givetake1_a',
            duration    = 2500,
            gives_item  = true,
        },

        npc_animations = {
            cook = { dict = 'anim@heists@prison_heiststation@cop_control_room_guys', clip = 'idle', flags = 1 },
        },
    },

    -- ─────────────────────────────────────────────────────────────────────
    -- LAUNDROMAT
    -- ─────────────────────────────────────────────────────────────────────
    laundromat = {
        label              = 'Laundromat',
        purchase_cost      = 30000,
        base_hourly_income = 200,
        max_npc_staff      = 2,
        required_roles     = { 'attendant' },
        optional_roles     = { 'cashier', 'manager' },
        blip_sprite        = 72,
        blip_color         = 4,
        blip_scale         = 0.65,
        license_required   = nil,

        -- Pure passive — no customer menu, income from machine rentals simulated server-side
        default_price_list = {},

        customer_interaction = {
            label       = 'Use Laundry Machine',
            description = 'Drop off laundry.',
            npc_role    = 'attendant',
            anim_dict   = 'amb@world_human_janitor@male@idle_a',
            anim_name   = 'idle_a',
            duration    = 2000,
            passive     = true,
        },

        npc_animations = {
            attendant = { dict = 'amb@world_human_janitor@male@idle_a', clip = 'idle_a', flags = 1 },
            cashier   = { dict = 'mp_doorbell',                          clip = 'player_cop',     flags = 1 },
        },
    },

    -- ─────────────────────────────────────────────────────────────────────
    -- TATTOO PARLOR
    -- ─────────────────────────────────────────────────────────────────────
    tattoo_parlor = {
        label              = 'Tattoo Parlor',
        purchase_cost      = 60000,
        base_hourly_income = 350,
        max_npc_staff      = 3,
        required_roles     = { 'artist' },
        optional_roles     = { 'manager', 'security' },
        blip_sprite        = 300,
        blip_color         = 44,
        blip_scale         = 0.75,
        license_required   = nil,

        default_price_list = {
            { item = nil, label = 'Small Tattoo',      price = 150 },
            { item = nil, label = 'Medium Tattoo',     price = 300 },
            { item = nil, label = 'Large Tattoo',      price = 500 },
            { item = nil, label = 'Full Sleeve',       price = 900 },
        },

        customer_interaction = {
            label       = 'Get a Tattoo',
            description = 'Let the artist do their work.',
            npc_role    = 'artist',
            anim_dict   = 'missfinale_c2mcs_1',
            anim_name   = 'fin_c2_mcs_1_camman',
            duration    = 7000,
        },

        npc_animations = {
            artist  = { dict = 'amb@world_human_stand_impatient@male@base',   clip = 'base',   flags = 1 },
            manager = { dict = 'amb@world_human_clipboard@male@idle_a',        clip = 'idle_a', flags = 1 },
        },
    },

    -- ─────────────────────────────────────────────────────────────────────
    -- GARAGE / AUTO REPAIR
    -- ─────────────────────────────────────────────────────────────────────
    garage = {
        label              = 'Auto Repair Garage',
        purchase_cost      = 100000,
        base_hourly_income = 520,
        max_npc_staff      = 4,
        required_roles     = { 'mechanic' },
        optional_roles     = { 'manager', 'security', 'cashier' },
        blip_sprite        = 72,
        blip_color         = 40,
        blip_scale         = 0.80,
        license_required   = nil,

        default_price_list = {
            { item = nil, label = 'Engine Repair',    price = 300 },
            { item = nil, label = 'Body Repair',      price = 200 },
            { item = nil, label = 'Tyre Change',      price = 80  },
            { item = nil, label = 'Full Service',     price = 600 },
        },

        customer_interaction = {
            label        = 'Repair Vehicle',
            description  = 'Have a mechanic fix your car.',
            npc_role     = 'mechanic',
            anim_dict    = 'amb@world_human_car_park_attendant@male@idle_a',
            anim_name    = 'idle_a',
            duration     = 10000,
            repairs_vehicle = true,
        },

        npc_animations = {
            mechanic = { dict = 'amb@world_human_car_park_attendant@male@idle_a', clip = 'idle_a', flags = 1 },
            cashier  = { dict = 'mp_doorbell',                                     clip = 'player_cop',     flags = 1 },
        },
    },

    -- ─────────────────────────────────────────────────────────────────────
    -- CLOTHING STORE
    -- ─────────────────────────────────────────────────────────────────────
    clothing_store = {
        label              = 'Clothing Store',
        purchase_cost      = 65000,
        base_hourly_income = 310,
        max_npc_staff      = 3,
        required_roles     = { 'stylist' },
        optional_roles     = { 'cashier', 'manager', 'security' },
        blip_sprite        = 73,
        blip_color         = 48,
        blip_scale         = 0.75,
        license_required   = nil,

        default_price_list = {
            { item = nil, label = 'Casual Outfit',     price = 120 },
            { item = nil, label = 'Smart Casual',      price = 200 },
            { item = nil, label = 'Formal Wear',       price = 350 },
            { item = nil, label = 'Streetwear Set',    price = 180 },
        },

        customer_interaction = {
            label       = 'Browse Clothing',
            description = 'The stylist helps you find an outfit.',
            npc_role    = 'stylist',
            anim_dict   = 'amb@world_human_stand_impatient@female@base',
            anim_name   = 'base',
            duration    = 5000,
        },

        npc_animations = {
            stylist  = { dict = 'amb@world_human_stand_impatient@female@base', clip = 'base',       flags = 1 },
            cashier  = { dict = 'mp_doorbell',                                  clip = 'player_cop', flags = 1 },
        },
    },

    -- ─────────────────────────────────────────────────────────────────────
    -- CONVENIENCE STORE
    -- ─────────────────────────────────────────────────────────────────────
    convenience_store = {
        label              = 'Convenience Store',
        purchase_cost      = 45000,
        base_hourly_income = 260,
        max_npc_staff      = 3,
        required_roles     = { 'cashier' },
        optional_roles     = { 'manager', 'security' },
        blip_sprite        = 52,
        blip_color         = 0,
        blip_scale         = 0.70,
        license_required   = nil,

        default_price_list = {
            { item = 'water',          label = 'Water Bottle',  price = 3  },
            { item = 'soda',           label = 'Soda',          price = 4  },
            { item = 'sandwich',       label = 'Sandwich',      price = 7  },
            { item = 'coffee',         label = 'Coffee',        price = 5  },
            { item = 'cigarettes',     label = 'Cigarettes',    price = 10 },
            { item = 'chips',          label = 'Chips',         price = 3  },
        },

        customer_interaction = {
            label       = 'Shop',
            description = 'Browse items at the counter.',
            npc_role    = 'cashier',
            anim_dict   = 'mp_common',
            anim_name   = 'givetake1_a',
            duration    = 2000,
            gives_item  = true,
        },

        npc_animations = {
            cashier  = { dict = 'mp_doorbell',                                clip = 'player_cop', flags = 1 },
            security = { dict = 'amb@world_human_guard_stand@male@idle_a',    clip = 'idle_a',     flags = 1 },
        },
    },
}

-- ─────────────────────────────────────────────────────────────────────────────
-- Helpers (shared, used on both sides)
-- ─────────────────────────────────────────────────────────────────────────────

--- Return the BusinessType definition or nil.
---@param type_key string
---@return table|nil
function GetBusinessTypeData(type_key)
    return BusinessTypes[type_key]
end

--- Validate that a role string is applicable to a given business type.
---@param type_key string
---@param role string
---@return boolean
function IsRoleValidForType(type_key, role)
    local bt = BusinessTypes[type_key]
    if not bt then return false end
    local function inList(t)
        for _, v in ipairs(t) do
            if v == role then return true end
        end
        return false
    end
    return inList(bt.required_roles) or inList(bt.optional_roles or {})
end

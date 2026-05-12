-- serverdepth_businesses | config.lua
-- Central configuration file. Edit this to suit your server.

Config = Config or {}

-- ─────────────────────────────────────────────────────────────────────────────
-- GENERAL
-- ─────────────────────────────────────────────────────────────────────────────

-- Minutes between each passive income tick per business.
Config.IncomeInterval = 15

-- Minutes between wage deductions from the business cash balance.
Config.WagePaymentInterval = 30

-- Maximum number of businesses a single player may own at once.
Config.MaxBusinessesPerPlayer = 3

-- Percentage deducted from gross income as a server tax (0-100).
Config.TaxRate = 5

-- Distance (in game units) for a player to be considered "inside" a business zone.
Config.BusinessZoneRadius = 10.0

-- Distance for NPC interaction prompts to appear.
Config.InteractionDistance = 2.5

-- ─────────────────────────────────────────────────────────────────────────────
-- INTEGRATIONS
-- ─────────────────────────────────────────────────────────────────────────────

-- Enable serverdepth_reputation integration.
-- When true: legal_rep grants customer discounts; criminal_rep gates robberies.
Config.IntegrateReputation = true

-- Allow players with sufficient criminal_rep to attempt business robberies.
-- Disabled in v1 by default; set to true once your server's anti-exploit is ready.
Config.AllowRobberies = false

-- Passive legal_rep earned per income tick for owning a business (if integration active).
Config.ReputationPerTick = 2

-- ─────────────────────────────────────────────────────────────────────────────
-- NPC ROLES CATALOG
-- ─────────────────────────────────────────────────────────────────────────────
-- Fields per role:
--   base_wage          : default wage per payment interval (in $)
--   productivity_mult  : how much this NPC contributes to income ratio (relative weight)
--   applicable_types   : business types this role can be hired into
--   model              : default ped model (can be overridden per business zone)
--   animation_dict     : primary work animation dict
--   animation_name     : primary work animation clip

Config.NPCRoles = {
    cashier = {
        label             = 'Cashier',
        base_wage         = 80,
        productivity_mult = 1.0,
        applicable_types  = { 'convenience_store', 'clothing_store', 'laundromat' },
        model             = 's_f_y_shop_mid_01',
        animation_dict    = 'mp_doorbell',
        animation_name    = 'player_cop',
    },
    bartender = {
        label             = 'Bartender',
        base_wage         = 100,
        productivity_mult = 1.2,
        applicable_types  = { 'bar' },
        model             = 's_m_y_barman_01',
        animation_dict    = 'anim@amb@casino@bar@barcustomer@idle_a',
        animation_name    = 'idle_a',
    },
    bouncer = {
        label             = 'Bouncer',
        base_wage         = 90,
        productivity_mult = 0.8,
        applicable_types  = { 'bar' },
        model             = 's_m_m_bouncer_01',
        animation_dict    = 'amb@world_human_guard_stand@male@idle_a',
        animation_name    = 'idle_a',
    },
    cook = {
        label             = 'Cook',
        base_wage         = 85,
        productivity_mult = 1.1,
        applicable_types  = { 'food_stand', 'bar' },
        model             = 's_m_m_cntrybar_01',
        animation_dict    = 'anim@heists@prison_heiststation@cop_control_room_guys',
        animation_name    = 'idle',
    },
    attendant = {
        label             = 'Attendant',
        base_wage         = 70,
        productivity_mult = 1.0,
        applicable_types  = { 'car_wash', 'laundromat' },
        model             = 's_m_y_xmech_02',
        animation_dict    = 'amb@world_human_janitor@male@idle_a',
        animation_name    = 'idle_a',
    },
    artist = {
        label             = 'Tattoo Artist',
        base_wage         = 120,
        productivity_mult = 1.3,
        applicable_types  = { 'tattoo_parlor' },
        model             = 'a_m_y_hipster_01',
        animation_dict    = 'amb@world_human_stand_impatient@male@base',
        animation_name    = 'base',
    },
    mechanic = {
        label             = 'Mechanic',
        base_wage         = 130,
        productivity_mult = 1.4,
        applicable_types  = { 'garage' },
        model             = 's_m_y_xmech_01',
        animation_dict    = 'amb@world_human_car_park_attendant@male@idle_a',
        animation_name    = 'idle_a',
    },
    stylist = {
        label             = 'Stylist',
        base_wage         = 110,
        productivity_mult = 1.2,
        applicable_types  = { 'clothing_store' },
        model             = 's_f_y_shop_high_01',
        animation_dict    = 'amb@world_human_stand_impatient@female@base',
        animation_name    = 'base',
    },
    manager = {
        label             = 'Manager',
        base_wage         = 200,
        productivity_mult = 1.5,
        applicable_types  = { 'bar', 'garage', 'clothing_store', 'convenience_store', 'tattoo_parlor', 'laundromat', 'food_stand', 'car_wash' },
        model             = 'a_m_m_business_01',
        animation_dict    = 'amb@world_human_clipboard@male@idle_a',
        animation_name    = 'idle_a',
    },
    security = {
        label             = 'Security Guard',
        base_wage         = 95,
        productivity_mult = 0.9,
        applicable_types  = { 'bar', 'convenience_store', 'clothing_store', 'garage' },
        model             = 's_m_m_security_01',
        animation_dict    = 'amb@world_human_guard_stand@male@idle_a',
        animation_name    = 'idle_a',
    },
}

-- ─────────────────────────────────────────────────────────────────────────────
-- UPGRADE TIERS
-- ─────────────────────────────────────────────────────────────────────────────
-- cost           : additional cost on top of purchase price to upgrade
-- income_mult    : multiplier applied to base_hourly_income
-- max_npc_bonus  : additional NPC slots unlocked above the business type default

Config.UpgradeTiers = {
    basic = {
        label        = 'Basic',
        cost         = 0,
        income_mult  = 1.0,
        max_npc_bonus = 0,
    },
    improved = {
        label        = 'Improved',
        cost         = 25000,
        income_mult  = 1.35,
        max_npc_bonus = 1,
    },
    premium = {
        label        = 'Premium',
        cost         = 75000,
        income_mult  = 1.80,
        max_npc_bonus = 2,
    },
}

-- ─────────────────────────────────────────────────────────────────────────────
-- PRE-DEFINED BUSINESS ZONES
-- ─────────────────────────────────────────────────────────────────────────────
-- Each entry maps a unique zone_id to a location on the map.
-- business_type must match a key in BusinessTypes (shared/business_types.lua).
-- spawn_coords is where the NPCs are positioned inside the venue.
-- ped_heading is the direction they face.

Config.RegisterBusinessZones = {
    {
        zone_id       = 'bar_pillbox',
        business_type = 'bar',
        display_name  = 'The Rusty Nail Bar',
        coords        = vector3(-31.42, -85.04, 70.57),
        spawn_coords  = {
            { coords = vector3(-33.0, -84.0, 70.57), heading = 200.0 },
            { coords = vector3(-30.0, -86.0, 70.57), heading = 180.0 },
        },
        blip_coords   = vector3(-31.42, -85.04, 70.57),
        purchase_cost = nil, -- nil uses business_type default
    },
    {
        zone_id       = 'bar_vinewood',
        business_type = 'bar',
        display_name  = 'Vinewood Lounge',
        coords        = vector3(-1853.12, -1227.71, 13.02),
        spawn_coords  = {
            { coords = vector3(-1854.0, -1226.0, 13.02), heading = 90.0 },
            { coords = vector3(-1852.0, -1228.0, 13.02), heading = 270.0 },
        },
        blip_coords   = vector3(-1853.12, -1227.71, 13.02),
        purchase_cost = nil,
    },
    {
        zone_id       = 'carwash_strawberry',
        business_type = 'car_wash',
        display_name  = 'Strawberry Auto Spa',
        coords        = vector3(-698.57, -928.75, 19.22),
        spawn_coords  = {
            { coords = vector3(-700.0, -927.0, 19.22), heading = 0.0 },
        },
        blip_coords   = vector3(-698.57, -928.75, 19.22),
        purchase_cost = nil,
    },
    {
        zone_id       = 'carwash_ls',
        business_type = 'car_wash',
        display_name  = 'LS Quick Clean',
        coords        = vector3(152.17, -1568.48, 29.29),
        spawn_coords  = {
            { coords = vector3(153.0, -1567.0, 29.29), heading = 90.0 },
            { coords = vector3(151.0, -1569.0, 29.29), heading = 270.0 },
        },
        blip_coords   = vector3(152.17, -1568.48, 29.29),
        purchase_cost = nil,
    },
    {
        zone_id       = 'foodstand_mirror_park',
        business_type = 'food_stand',
        display_name  = 'Mirror Park Bites',
        coords        = vector3(1134.14, -982.42, 46.41),
        spawn_coords  = {
            { coords = vector3(1135.0, -981.0, 46.41), heading = 180.0 },
        },
        blip_coords   = vector3(1134.14, -982.42, 46.41),
        purchase_cost = nil,
    },
    {
        zone_id       = 'foodstand_downtown',
        business_type = 'food_stand',
        display_name  = 'Downtown Dogs',
        coords        = vector3(-73.42, -817.55, 326.17),
        spawn_coords  = {
            { coords = vector3(-72.0, -816.0, 326.17), heading = 220.0 },
        },
        blip_coords   = vector3(-73.42, -817.55, 326.17),
        purchase_cost = nil,
    },
    {
        zone_id       = 'laundromat_paleto',
        business_type = 'laundromat',
        display_name  = 'Paleto Fresh Wash',
        coords        = vector3(-110.64, 6416.19, 31.63),
        spawn_coords  = {
            { coords = vector3(-111.0, 6415.0, 31.63), heading = 0.0 },
        },
        blip_coords   = vector3(-110.64, 6416.19, 31.63),
        purchase_cost = nil,
    },
    {
        zone_id       = 'laundromat_strawberry',
        business_type = 'laundromat',
        display_name  = 'Strawberry Suds',
        coords        = vector3(-397.91, -1218.47, 31.33),
        spawn_coords  = {
            { coords = vector3(-398.0, -1217.0, 31.33), heading = 90.0 },
        },
        blip_coords   = vector3(-397.91, -1218.47, 31.33),
        purchase_cost = nil,
    },
    {
        zone_id       = 'tattoo_hawick',
        business_type = 'tattoo_parlor',
        display_name  = 'Hawick Ink',
        coords        = vector3(-287.28, 6228.0, 31.49),
        spawn_coords  = {
            { coords = vector3(-288.0, 6227.0, 31.49), heading = 180.0 },
            { coords = vector3(-286.0, 6229.0, 31.49), heading = 0.0 },
        },
        blip_coords   = vector3(-287.28, 6228.0, 31.49),
        purchase_cost = nil,
    },
    {
        zone_id       = 'tattoo_vespucci',
        business_type = 'tattoo_parlor',
        display_name  = 'Vespucci Body Art',
        coords        = vector3(-1153.88, -1425.73, 4.94),
        spawn_coords  = {
            { coords = vector3(-1154.0, -1424.0, 4.94), heading = 90.0 },
        },
        blip_coords   = vector3(-1153.88, -1425.73, 4.94),
        purchase_cost = nil,
    },
    {
        zone_id       = 'garage_benny',
        business_type = 'garage',
        display_name  = "Benny's Workshop",
        coords        = vector3(-202.26, -1334.04, 30.41),
        spawn_coords  = {
            { coords = vector3(-203.0, -1333.0, 30.41), heading = 0.0 },
            { coords = vector3(-201.0, -1335.0, 30.41), heading = 180.0 },
            { coords = vector3(-204.0, -1336.0, 30.41), heading = 90.0 },
        },
        blip_coords   = vector3(-202.26, -1334.04, 30.41),
        purchase_cost = nil,
    },
    {
        zone_id       = 'garage_sandy',
        business_type = 'garage',
        display_name  = 'Sandy Shores Auto Repair',
        coords        = vector3(1900.48, 3747.04, 32.34),
        spawn_coords  = {
            { coords = vector3(1901.0, 3746.0, 32.34), heading = 270.0 },
            { coords = vector3(1899.0, 3748.0, 32.34), heading = 90.0 },
        },
        blip_coords   = vector3(1900.48, 3747.04, 32.34),
        purchase_cost = nil,
    },
    {
        zone_id       = 'clothing_ponsonbys',
        business_type = 'clothing_store',
        display_name  = 'Ponsonbys Boutique',
        coords        = vector3(-710.62, -153.53, 37.42),
        spawn_coords  = {
            { coords = vector3(-711.0, -152.0, 37.42), heading = 180.0 },
        },
        blip_coords   = vector3(-710.62, -153.53, 37.42),
        purchase_cost = nil,
    },
    {
        zone_id       = 'clothing_suburban',
        business_type = 'clothing_store',
        display_name  = 'Suburban Threads',
        coords        = vector3(122.89, -211.12, 54.57),
        spawn_coords  = {
            { coords = vector3(123.0, -210.0, 54.57), heading = 90.0 },
        },
        blip_coords   = vector3(122.89, -211.12, 54.57),
        purchase_cost = nil,
    },
    {
        zone_id       = 'convstore_strawberry',
        business_type = 'convenience_store',
        display_name  = '24/7 Strawberry',
        coords        = vector3(-47.45, -1757.05, 29.53),
        spawn_coords  = {
            { coords = vector3(-48.0, -1756.0, 29.53), heading = 0.0 },
        },
        blip_coords   = vector3(-47.45, -1757.05, 29.53),
        purchase_cost = nil,
    },
    {
        zone_id       = 'convstore_sandy',
        business_type = 'convenience_store',
        display_name  = 'Sandy Shores Grab & Go',
        coords        = vector3(1732.34, 6418.16, 35.04),
        spawn_coords  = {
            { coords = vector3(1733.0, 6417.0, 35.04), heading = 180.0 },
        },
        blip_coords   = vector3(1732.34, 6418.16, 35.04),
        purchase_cost = nil,
    },
}

-- ─────────────────────────────────────────────────────────────────────────────
-- CUSTOMER DISCOUNTS (reputation tiers → discount %)
-- ─────────────────────────────────────────────────────────────────────────────
Config.ReputationDiscounts = {
    Citizen   = 0,
    Trusted   = 5,
    Respected = 10,
    Honored   = 15,
    Elite     = 20,
}

-- Minimum criminal_rep tier required to attempt a robbery
Config.RobberyMinTier = 'Wanted'

-- ─────────────────────────────────────────────────────────────────────────────
-- ADMIN ACE
-- ─────────────────────────────────────────────────────────────────────────────
Config.AdminAce = 'group.admin'

-- ─────────────────────────────────────────────────────────────────────────────
-- DEBUG
-- ─────────────────────────────────────────────────────────────────────────────
Config.Debug = false

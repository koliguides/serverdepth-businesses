# serverdepth_businesses

**Player-owned civilian businesses with NPC hired staff for QBox / QBCore.**

> The "NPC-as-hired-labor" wedge: businesses generate income whether or not the owner is online, driven by the number and happiness of the NPCs they have on payroll.

---

## Features

- **8 business types** — bar, car wash, food stand, laundromat, tattoo parlor, garage, clothing store, convenience store
- **NPC staff roster** — hire by role (bartender, mechanic, bouncer, cook, attendant, artist, cashier, stylist, manager, security)
- **Happiness & productivity system** — NPCs paid on time stay happy; missed wages reduce productivity and income
- **Server-authoritative income** — ticks every N minutes, never trusting the client
- **Customer interactions** — players can walk up, purchase services or items; business earns revenue
- **3-tier upgrades** — Basic → Improved → Premium; unlocks income multiplier and extra NPC slots
- **Peer-to-peer marketplace** — list businesses for sale; another player can buy them via the NUI
- **ox_lib UI** — all prompts, dialogs, and notifications use ox_lib
- **ox_target zones** — per-business sphere zones for interaction
- **Full audit ledger** — every income tick, wage, sale, withdrawal, deposit, and tax logged to DB
- **serverdepth_reputation integration** — legal_rep grants customer discounts; criminal_rep gates robbery
- **QBox primary / QBCore fallback** — auto-detected at runtime
- **Optimized NPC lifecycle** — NPCs spawn on player zone entry, despawn on exit; animation health-check re-applies loops every 5 s

---

## Dependencies

| Resource | Source |
|---|---|
| `oxmysql` | https://github.com/overextended/oxmysql |
| `ox_lib` | https://github.com/overextended/ox_lib |
| `ox_inventory` | https://github.com/overextended/ox_inventory |
| `ox_target` | https://github.com/overextended/ox_target (strongly recommended) |
| `qbx_core` **or** `qb-core` | QBox / QBCore |

Optional:
- `serverdepth_reputation` — for discount and robbery gating features

---

## Installation

1. Copy the `serverdepth_businesses` folder into your `resources/` directory.
2. Run `sql/install.sql` against your database, **or** simply start the resource — it creates the three tables automatically on first boot.
3. Add to `server.cfg`:
   ```
   ensure serverdepth_businesses
   ```
4. Configure `config.lua` (see Configuration below).
5. Restart the resource or reboot the server.

---

## Configuration (`config.lua`)

| Key | Default | Description |
|---|---|---|
| `Config.IncomeInterval` | `15` | Minutes between passive income ticks |
| `Config.WagePaymentInterval` | `30` | Minutes between wage deductions |
| `Config.MaxBusinessesPerPlayer` | `3` | Max businesses owned per player |
| `Config.TaxRate` | `5` | % tax deducted from gross income |
| `Config.IntegrateReputation` | `true` | Enable serverdepth_reputation hooks |
| `Config.AllowRobberies` | `false` | Allow criminal_rep-gated robberies |
| `Config.ReputationPerTick` | `2` | legal_rep gained per income tick |
| `Config.BusinessZoneRadius` | `10.0` | Radius (game units) for zone entry/exit |
| `Config.InteractionDistance` | `2.5` | Radius for NPC interaction prompts |
| `Config.AdminAce` | `'group.admin'` | ACE permission for /business_admin |
| `Config.Debug` | `false` | Print verbose logs to console |

### NPC Roles (`Config.NPCRoles`)

Each role entry:
```lua
cashier = {
    label             = 'Cashier',
    base_wage         = 80,            -- $ per wage interval
    productivity_mult = 1.0,           -- relative income contribution weight
    applicable_types  = { 'convenience_store', 'clothing_store', 'laundromat' },
    model             = 's_f_y_shop_mid_01',
    animation_dict    = 'mp_doorbell',
    animation_name    = 'player_cop',
},
```

### Upgrade Tiers (`Config.UpgradeTiers`)

```lua
improved = {
    label         = 'Improved',
    cost          = 25000,       -- purchase cost on top of business purchase
    income_mult   = 1.35,        -- multiplied against base_hourly_income
    max_npc_bonus = 1,           -- extra NPC slots above business type default
},
```

### Business Zones (`Config.RegisterBusinessZones`)

Pre-defined map locations. Add your own:
```lua
{
    zone_id       = 'my_custom_bar',
    business_type = 'bar',
    display_name  = 'Sandy Shores Dive Bar',
    coords        = vector3(1712.0, 3761.0, 34.0),
    spawn_coords  = {
        { coords = vector3(1713.0, 3760.0, 34.0), heading = 90.0 },
        { coords = vector3(1711.0, 3762.0, 34.0), heading = 270.0 },
    },
    blip_coords   = vector3(1712.0, 3761.0, 34.0),
    purchase_cost = nil,   -- nil = use business type default
},
```

---

## Commands

| Command | Permission | Description |
|---|---|---|
| `/business` | Player | Open owner dashboard NUI |
| `/business_buy [zone_id]` | Player | Purchase a vacant business |
| `/business_hire` | Player | Open hire-NPC dialog |
| `/business_fire [npc_id]` | Player (owner) | Fire an NPC |
| `/business_sell [id] [price]` | Player (owner) | List business for sale |
| `/business_withdraw [amount]` | Player (owner) | Withdraw cash from register |
| `/business_deposit [amount]` | Player (owner) | Deposit cash to register |
| `/business_admin wipe [id]` | Admin ACE | Reset a business to unowned |
| `/business_admin setowner [id] [cid]` | Admin ACE | Force set owner |
| `/business_admin tick [id]` | Admin ACE | Force an income tick |
| `/business_admin list` | Admin ACE | Print all businesses to console |
| `/business_admin setwage [npc_id] [wage]` | Admin ACE | Override NPC wage |

---

## Exports

### Server-side

```lua
-- Get a single business by numeric ID.
-- Returns full business table or nil.
local biz = exports['serverdepth_businesses']:GetBusiness(business_id)

-- Get all businesses owned by a citizenid.
-- Returns array of business tables.
local owned = exports['serverdepth_businesses']:GetPlayerBusinesses(citizenid)

-- Get the full in-memory business cache (all zones, owned + unowned).
local all = exports['serverdepth_businesses']:GetActiveBusinesses()

-- Full ownership info for a business.
local info = exports['serverdepth_businesses']:GetBusinessOwnership(business_id)
-- Returns: { id, zone_id, owner_citizenid, business_type, cash_balance,
--            upgrade_tier, npc_count, max_npc_staff, income_mult, ... }

-- Hire an NPC programmatically.
-- Returns { success, reason, npc_id }
local result = exports['serverdepth_businesses']:HireNPC(src, business_id, role, npc_name, wage)

-- Fire an NPC.
-- Returns { success, reason }
local result = exports['serverdepth_businesses']:FireNPC(src, business_id, npc_id)

-- List NPCs for a business.
-- Returns array of NPC records with happiness and productivity.
local npcs = exports['serverdepth_businesses']:ListNPCs(business_id)

-- Force an income tick for one business.
-- Returns net income added (number).
local earned = exports['serverdepth_businesses']:ProcessIncomeTick(business_id)

-- Withdraw cash from business register to a player's wallet.
-- Returns { success, reason, new_balance }
local r = exports['serverdepth_businesses']:WithdrawFromBusiness(src, business_id, amount)

-- Deposit cash from player wallet to business register.
local r = exports['serverdepth_businesses']:DepositToBusiness(src, business_id, amount)

-- Get income stats (used by dashboard; also useful for external leaderboards).
-- time_range: 'today' | '7d' | '30d'
local stats = exports['serverdepth_businesses']:GetIncomeStats(business_id, time_range)

-- Get reputation-based customer discount % for a citizen.
-- Returns 0 if reputation integration disabled or unavailable.
local pct = exports['serverdepth_businesses']:GetCustomerDiscount(citizenid)
```

---

## Income Formula

```
gross = base_hourly_income
      × (IncomeInterval / 60)           -- scale to tick length
      × upgrade_tier.income_mult        -- 1.0 / 1.35 / 1.80
      × (active_npc_count / required_npc_count)   -- 0.0 – 1.0
      × (average_npc_happiness / 100)   -- 0.0 – 1.0
      × random_variance                 -- [0.85, 1.15]

tax   = gross × (Config.TaxRate / 100)
net   = gross − tax
```

A business with all required roles filled, all NPCs at 100% happiness, and a Premium upgrade earns 1.8× its base rate minus 5% tax. An understaffed business can earn as little as 0 (zero NPCs = zero ratio).

---

## NPC Behavior

1. **On player zone entry** — server sends the full NPC spawn list; client spawns peds, applies work animations, freezes them in position.
2. **Animation health-check** — every 5 seconds the client re-applies work animations if they stopped (collision, script interrupt, etc.).
3. **Happiness** — starts at 75. Paid wages: +5 per interval (capped 100). Missed wages: -15 per interval (floor 0). Unhappy NPCs directly reduce income.
4. **Serve customer** — when a customer purchases a service, the matching NPC plays a brief serve animation then resumes their work loop.
5. **On zone exit** — client despawns all NPC peds. They re-appear when a player next enters.

---

## serverdepth_reputation Integration

When `Config.IntegrateReputation = true` and `serverdepth_reputation` is running:

| Event | Effect |
|---|---|
| Income tick | Owner gains `Config.ReputationPerTick` legal_rep |
| Business purchased | Owner gains +10 legal_rep |
| Customer discount | Citizen=0%, Trusted=5%, Respected=10%, Honored=15%, Elite=20% |
| Robbery attempt | Requires criminal_rep ≥ `Config.RobberyMinTier` (default: Wanted) |
| Successful robbery | +15 criminal_rep for attacker |

All calls are wrapped in `pcall`; if the resource is absent, everything degrades gracefully (0% discounts, no rep changes).

---

## Adding Custom Business Types

1. Add a new entry to `BusinessTypes` in `shared/business_types.lua`:
```lua
pizza_shop = {
    label              = 'Pizza Shop',
    purchase_cost      = 55000,
    base_hourly_income = 290,
    max_npc_staff      = 3,
    required_roles     = { 'cook' },
    optional_roles     = { 'cashier', 'manager' },
    blip_sprite        = 52,
    blip_color         = 1,
    blip_scale         = 0.70,
    license_required   = nil,
    default_price_list = {
        { item = 'pizza_slice', label = 'Pizza Slice', price = 12 },
    },
    customer_interaction = {
        label     = 'Buy Pizza',
        npc_role  = 'cook',
        anim_dict = 'mp_common',
        anim_name = 'givetake1_a',
        duration  = 2500,
        gives_item = true,
    },
    npc_animations = {
        cook = { dict = 'anim@heists@prison_heiststation@cop_control_room_guys', clip = 'idle', flags = 1 },
    },
},
```
2. Add zones to `Config.RegisterBusinessZones` in `config.lua`.
3. The customer purchase route (`gives_item = true`) will use `customers.lua:CustomerBuyItem`, which calls `ox_inventory:AddItem`.

---

## Troubleshooting

**NPCs don't spawn**
- Confirm the player is within `Config.BusinessZoneRadius` of the zone coords.
- Check that `spawn_coords` entries in `Config.RegisterBusinessZones` have valid vector3 coords.
- Enable `Config.Debug = true` and check client console for spawn logs.

**No income ticks**
- Verify `oxmysql` is started *before* `serverdepth_businesses` in `server.cfg`.
- Check server console for `[SD-Businesses]` messages on resource start.
- Use `/business_admin tick [id]` to force a tick and observe output.

**ox_target zones not registering**
- Ensure `ox_target` is in your `server.cfg` and fully started.
- The resource gracefully falls back to proximity prompts if ox_target is unavailable.

**QBCore/QBox not detected**
- Confirm `qbx_core` or `qb-core` is started before `serverdepth_businesses`.
- Check for the `Framework:` line in server console on resource start.

**NUI doesn't open**
- Verify `ui_page 'html/index.html'` is in `fxmanifest.lua`.
- Use F8 → `nui_devtools` to inspect the HTML frame for JS errors.

---

## Changelog

### v1.0.0 — Initial Release
- 8 business types with full NPC staff and income system
- 3-tier upgrade system
- Peer-to-peer marketplace
- Full ox_lib NUI dashboard with Chart.js sparklines
- oxmysql audit ledger
- serverdepth_reputation integration
- QBox + QBCore framework auto-detection

---

## License

Copyright © 2024 ServerDepth. All rights reserved.

This script is sold for use on a single FiveM server. Redistribution, re-uploading, or reselling of this script (modified or unmodified) is strictly prohibited. Support is provided via the ServerDepth Discord.

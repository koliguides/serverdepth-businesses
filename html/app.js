/**
 * serverdepth_businesses | app.js
 * NUI controller — drives dashboard, marketplace, hire modal, charts, and toasts.
 * No framework dependency; plain ES2020.
 */

'use strict';

// ─── State ───────────────────────────────────────────────────────────────────

const State = {
    screen:          'dashboard',   // 'dashboard' | 'marketplace'
    businesses:      [],            // array of owned business objects
    currentBizIdx:   0,             // index into businesses[]
    businessTypes:   {},            // from Lua BusinessTypes
    npcRoles:        {},            // from Lua Config.NPCRoles
    upgradeTiers:    {},            // from Lua Config.UpgradeTiers
    stats:           null,
    statsRange:      'today',
    chart7day:       null,
    marketplaceData: null,
};

// ─── DOM refs ────────────────────────────────────────────────────────────────

const $ = id => document.getElementById(id);
const App             = $('app');
const ScreenDash      = $('screen-dashboard');
const ScreenMarket    = $('screen-marketplace');
const BizTabs         = $('biz-tabs');
const BizName         = $('biz-name');
const BizTypeLabel    = $('biz-type-label');
const StatBalance     = $('stat-balance');
const StatGross       = $('stat-today-gross');
const StatNet         = $('stat-today-net');
const StatTier        = $('stat-tier');
const NpcRoster       = $('npc-roster');
const TxnList         = $('txn-list');
const UpgradeInfo     = $('upgrade-info');
const ForSaleInfo     = $('forsale-info');
const MarketGrid      = $('marketplace-grid');
const ModalHire       = $('modal-hire');
const HireRole        = $('hire-role');
const HireName        = $('hire-name');
const HireWage        = $('hire-wage');
const HireWageHint    = $('hire-wage-hint');
const ToastContainer  = $('toast-container');

// ─── Utility ─────────────────────────────────────────────────────────────────

function fmt(n) {
    return '$' + Math.floor(n ?? 0).toLocaleString('en-US');
}

function fmtDate(ts) {
    if (!ts) return '';
    const d = new Date(ts);
    return d.toLocaleDateString('en-US', { month: 'short', day: 'numeric' })
         + ' ' + d.toLocaleTimeString('en-US', { hour: '2-digit', minute: '2-digit' });
}

function toast(msg, type = 'info', duration = 3500) {
    const el = document.createElement('div');
    el.className = `toast ${type}`;
    el.textContent = msg;
    ToastContainer.appendChild(el);
    setTimeout(() => el.remove(), duration);
}

/** NUI → Lua callback via fetch. */
function nuiCallback(event, data = {}) {
    return fetch(`https://serverdepth_businesses/${event}`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(data),
    }).then(r => r.json()).catch(() => ({ ok: false }));
}

// ─── Screen switching ─────────────────────────────────────────────────────────

function showScreen(name) {
    State.screen = name;
    document.querySelectorAll('.screen').forEach(s => s.classList.remove('active'));
    const target = name === 'dashboard' ? ScreenDash : ScreenMarket;
    target.classList.add('active');
}

// ─── Open / close ─────────────────────────────────────────────────────────────

function openDashboard(payload) {
    State.businesses   = payload.businesses   || [];
    State.businessTypes = payload.business_types || {};
    State.npcRoles     = payload.npc_roles     || {};
    State.upgradeTiers = payload.upgrade_tiers || {};
    State.currentBizIdx = 0;

    buildTabs();
    renderCurrentBusiness();
    showScreen('dashboard');
    App.classList.remove('hidden');

    // Request stats for first business.
    if (State.businesses.length > 0) {
        nuiCallback('requestStats', {
            business_id: State.businesses[0].id,
            time_range:  State.statsRange,
        });
    }
}

function openMarketplace(payload) {
    State.marketplaceData = payload;
    showScreen('marketplace');
    App.classList.remove('hidden');
    renderMarketplace();
}

function closeApp() {
    App.classList.add('hidden');
    nuiCallback('closeUI');
}

// ─── Tabs ─────────────────────────────────────────────────────────────────────

function buildTabs() {
    BizTabs.innerHTML = '';
    if (State.businesses.length <= 1) {
        BizTabs.classList.add('hidden');
        return;
    }
    BizTabs.classList.remove('hidden');
    State.businesses.forEach((biz, idx) => {
        const btn = document.createElement('button');
        btn.className = 'biz-tab' + (idx === State.currentBizIdx ? ' active' : '');
        btn.textContent = biz.business_name;
        btn.onclick = () => {
            State.currentBizIdx = idx;
            document.querySelectorAll('.biz-tab').forEach((b, i) => b.classList.toggle('active', i === idx));
            renderCurrentBusiness();
            nuiCallback('requestStats', { business_id: biz.id, time_range: State.statsRange });
        };
        BizTabs.appendChild(btn);
    });
}

// ─── Render current business ──────────────────────────────────────────────────

function renderCurrentBusiness() {
    const biz = State.businesses[State.currentBizIdx];
    if (!biz) return;

    const btData = State.businessTypes[biz.business_type] || {};
    const tierData = State.upgradeTiers[biz.upgrade_tier] || {};

    BizName.textContent      = biz.business_name;
    BizTypeLabel.textContent = btData.label || biz.business_type;
    StatBalance.textContent  = fmt(biz.cash_balance);
    StatGross.textContent    = fmt(biz.today_gross);
    StatNet.textContent      = fmt(biz.today_net);
    StatTier.textContent     = tierData.label || biz.upgrade_tier;

    // Upgrade info.
    const tiers  = ['basic', 'improved', 'premium'];
    const curIdx = tiers.indexOf(biz.upgrade_tier);
    if (curIdx < tiers.length - 1) {
        const next = tiers[curIdx + 1];
        const nd   = State.upgradeTiers[next] || {};
        UpgradeInfo.textContent = `Next: ${nd.label} — ${fmt(nd.cost)} · ×${nd.income_mult} income`;
    } else {
        UpgradeInfo.textContent = 'Already at maximum tier (Premium).';
    }

    // For-sale info.
    ForSaleInfo.textContent = biz.for_sale_price
        ? `Listed for ${fmt(biz.for_sale_price)}`
        : 'Not listed for sale.';

    // NPC roster.
    renderNPCRoster(biz);

    // Stats placeholders until server responds.
    renderTransactions([]);
}

// ─── NPC roster ──────────────────────────────────────────────────────────────

function renderNPCRoster(biz) {
    const npcs = biz.npcs || [];
    if (npcs.length === 0) {
        NpcRoster.innerHTML = '<div class="empty-state">No staff hired yet.</div>';
        return;
    }

    NpcRoster.innerHTML = '';
    npcs.forEach(npc => {
        const happiness = npc.happiness ?? 75;
        const hClass    = happiness >= 70 ? 'high' : happiness >= 40 ? 'medium' : 'low';
        const card      = document.createElement('div');
        card.className  = 'npc-card';
        card.innerHTML  = `
            <div class="npc-info">
                <div class="npc-name">${escHtml(npc.npc_name)}</div>
                <div class="npc-role">${escHtml(npc.role_label || npc.role)}</div>
                <div class="npc-stats">
                    <span class="npc-stat wage">
                        <i class="fas fa-coins" style="font-size:9px;opacity:.6"></i> ${fmt(npc.wage)}/interval
                    </span>
                    <span class="npc-stat happiness">
                        <i class="fas fa-smile" style="font-size:9px;opacity:.6"></i> ${happiness}%
                    </span>
                </div>
                <div class="happiness-bar" style="margin-top:5px">
                    <div class="happiness-fill ${hClass}" style="width:${happiness}%"></div>
                </div>
            </div>
            <div class="npc-actions">
                <button class="btn-small danger" data-npc-id="${npc.id}" data-biz-id="${biz.id}">
                    <i class="fas fa-user-minus"></i>
                </button>
            </div>
        `;

        card.querySelector('[data-npc-id]').addEventListener('click', (e) => {
            const npcId = parseInt(e.currentTarget.dataset.npcId);
            const bizId = parseInt(e.currentTarget.dataset.bizId);
            if (confirm(`Fire ${npc.npc_name}?`)) {
                nuiCallback('fireNPC', { business_id: bizId, npc_id: npcId });
            }
        });

        NpcRoster.appendChild(card);
    });
}

function escHtml(s) {
    return String(s ?? '').replace(/&/g,'&amp;').replace(/</g,'&lt;').replace(/>/g,'&gt;').replace(/"/g,'&quot;');
}

// ─── Stats / chart ────────────────────────────────────────────────────────────

function renderStats(stats) {
    if (!stats) return;
    State.stats = stats;

    const biz = State.businesses[State.currentBizIdx];
    if (biz) {
        StatGross.textContent = fmt(stats.gross_income + (stats.customer_sales || 0));
        StatNet.textContent   = fmt(stats.net);
    }

    renderTransactions(stats.recent_transactions || []);
    renderChart(stats.daily_chart || []);
}

function renderChart(dailyData) {
    const canvas = $('chart-7day');
    if (!canvas) return;

    // Build 7-day labels even if some days are missing.
    const labels = [];
    const values = [];
    const today  = new Date();
    for (let i = 6; i >= 0; i--) {
        const d = new Date(today);
        d.setDate(today.getDate() - i);
        const key = d.toISOString().slice(0, 10);
        labels.push(d.toLocaleDateString('en-US', { month: 'short', day: 'numeric' }));
        const found = dailyData.find(r => r.day && r.day.slice(0, 10) === key);
        values.push(found ? Math.max(0, parseInt(found.total) || 0) : 0);
    }

    if (State.chart7day) {
        State.chart7day.data.labels      = labels;
        State.chart7day.data.datasets[0].data = values;
        State.chart7day.update();
        return;
    }

    State.chart7day = new Chart(canvas, {
        type: 'line',
        data: {
            labels,
            datasets: [{
                data:            values,
                fill:            true,
                tension:         0.4,
                borderColor:     '#d4a832',
                borderWidth:     2,
                backgroundColor: 'rgba(212,168,50,.12)',
                pointBackgroundColor: '#d4a832',
                pointRadius:     3,
                pointHoverRadius: 5,
            }],
        },
        options: {
            responsive:          true,
            maintainAspectRatio: false,
            plugins:  { legend: { display: false }, tooltip: {
                callbacks: { label: ctx => ' ' + fmt(ctx.raw) },
            }},
            scales: {
                x: { display: false },
                y: {
                    display: true,
                    ticks: { font: { size: 9, family: 'Manrope' }, color: '#a89880',
                        callback: v => '$' + (v >= 1000 ? (v/1000).toFixed(1) + 'k' : v) },
                    grid: { color: 'rgba(0,0,0,.05)' },
                },
            },
        },
    });
}

// ─── Transactions ─────────────────────────────────────────────────────────────

const TXN_ICONS = {
    income_tick:    ['fas fa-arrow-trend-up', 'positive'],
    customer_sale:  ['fas fa-cash-register',  'positive'],
    wage_payment:   ['fas fa-users',          'negative'],
    withdrawal:     ['fas fa-hand-holding-dollar', 'negative'],
    deposit:        ['fas fa-piggy-bank',     'positive'],
    tax:            ['fas fa-landmark',       'negative'],
    purchase:       ['fas fa-store',          'negative'],
    sale_received:  ['fas fa-handshake',      'positive'],
    robbery_loss:   ['fas fa-mask',           'negative'],
};

function renderTransactions(txns) {
    if (!txns || txns.length === 0) {
        TxnList.innerHTML = '<div class="empty-state">No transactions yet.</div>';
        return;
    }
    TxnList.innerHTML = '';
    txns.slice(0, 20).forEach(txn => {
        const [icon, amtClass] = TXN_ICONS[txn.type] || ['fas fa-circle', 'positive'];
        const amount = parseInt(txn.amount) || 0;
        const row    = document.createElement('div');
        row.className = 'txn-row';
        row.innerHTML = `
            <span class="txn-icon"><i class="${icon}" style="color:var(--stone-400);font-size:10px"></i></span>
            <span class="txn-notes">${escHtml(txn.notes || txn.type)}</span>
            <span class="txn-time">${fmtDate(txn.created_at)}</span>
            <span class="txn-amount ${amtClass}">${amount >= 0 ? '+' : ''}${fmt(amount)}</span>
        `;
        TxnList.appendChild(row);
    });
}

// ─── Marketplace ──────────────────────────────────────────────────────────────

function renderMarketplace() {
    const data = State.marketplaceData;
    if (!data || !data.zones) return;

    // Populate type filter.
    const typeFilter = $('marketplace-filter-type');
    const types      = [...new Set(data.zones.map(z => z.business_type))];
    typeFilter.innerHTML = '<option value="">All types</option>'
        + types.map(t => `<option value="${t}">${data.zones.find(z => z.business_type === t)?.type_label || t}</option>`).join('');

    const renderGrid = () => {
        const search    = $('marketplace-search').value.toLowerCase();
        const typeVal   = typeFilter.value;
        const availOnly = $('marketplace-filter-available').checked;

        const filtered = data.zones.filter(z => {
            if (availOnly && z.is_owned && !z.for_sale) return false;
            if (typeVal && z.business_type !== typeVal) return false;
            if (search && !z.display_name.toLowerCase().includes(search) && !z.type_label.toLowerCase().includes(search)) return false;
            return true;
        });

        if (filtered.length === 0) {
            MarketGrid.innerHTML = '<div class="empty-state" style="grid-column:1/-1">No businesses match your filter.</div>';
            return;
        }

        MarketGrid.innerHTML = '';
        filtered.forEach(zone => {
            const card = document.createElement('div');
            const owned  = zone.is_owned && !zone.for_sale;
            const forSale = zone.for_sale;
            card.className = `biz-card${owned ? ' owned' : ''}`;

            let statusHtml = '';
            if (owned) statusHtml = '<span class="biz-card-status status-owned">Owned</span>';
            else if (forSale) statusHtml = `<span class="biz-card-status status-forsale">For Sale — ${fmt(zone.for_sale_price)}</span>`;
            else statusHtml = '<span class="biz-card-status status-available">Available</span>';

            card.innerHTML = `
                <div class="biz-card-header">
                    <div>
                        <div class="biz-card-name">${escHtml(zone.display_name)}</div>
                        <div class="biz-card-type">${escHtml(zone.type_label)}</div>
                    </div>
                    ${statusHtml}
                </div>
                <div class="biz-card-price">${fmt(forSale ? zone.for_sale_price : zone.purchase_cost)}</div>
                ${!owned ? `<button class="btn-medium gold" style="margin-top:4px">
                    ${forSale ? 'Purchase from Owner' : 'Purchase Property'}
                </button>` : ''}
            `;

            if (!owned) {
                card.querySelector('.btn-medium')?.addEventListener('click', () => {
                    if (confirm(`Purchase "${zone.display_name}" for ${fmt(forSale ? zone.for_sale_price : zone.purchase_cost)}?`)) {
                        nuiCallback('purchaseBusiness', { zone_id: zone.zone_id });
                    }
                });
            }

            MarketGrid.appendChild(card);
        });
    };

    renderGrid();

    $('marketplace-search').addEventListener('input', renderGrid);
    typeFilter.addEventListener('change', renderGrid);
    $('marketplace-filter-available').addEventListener('change', renderGrid);
}

// ─── Hire modal ───────────────────────────────────────────────────────────────

function openHireModal() {
    const biz = State.businesses[State.currentBizIdx];
    if (!biz) return;

    const btData = State.businessTypes[biz.business_type] || {};
    const allRoles = [...(btData.required_roles || []), ...(btData.optional_roles || [])];

    HireRole.innerHTML = allRoles.map(r => {
        const rc = State.npcRoles[r] || {};
        return `<option value="${r}">${rc.label || r} (base: ${fmt(rc.base_wage)})</option>`;
    }).join('');

    HireWage.value       = '';
    HireName.value       = '';
    HireWageHint.textContent = '';

    HireRole.addEventListener('change', updateWageHint, { once: false });
    updateWageHint();

    ModalHire.classList.remove('hidden');
}

function updateWageHint() {
    const role = HireRole.value;
    const rc   = State.npcRoles[role] || {};
    HireWageHint.textContent = `Base wage for this role: ${fmt(rc.base_wage)}`;
    if (!HireWage.value) HireWage.value = rc.base_wage || 100;
}

function closeHireModal() {
    ModalHire.classList.add('hidden');
    HireRole.removeEventListener('change', updateWageHint);
}

$('btn-hire-npc').addEventListener('click', openHireModal);
$('btn-hire-close').addEventListener('click', closeHireModal);
$('btn-hire-cancel').addEventListener('click', closeHireModal);
$('btn-hire-confirm').addEventListener('click', () => {
    const biz = State.businesses[State.currentBizIdx];
    if (!biz) return;

    const role     = HireRole.value;
    const npc_name = HireName.value.trim();
    const wage     = parseInt(HireWage.value) || 0;

    if (!npc_name) { toast('Enter a staff name.', 'error'); return; }
    if (wage < 1)  { toast('Wage must be at least $1.', 'error'); return; }

    nuiCallback('hireNPC', { business_id: biz.id, role, npc_name, wage })
        .then(r => { if (!r.ok) toast(r.reason || 'Failed to hire.', 'error'); });

    closeHireModal();
});

// ─── Action buttons ───────────────────────────────────────────────────────────

$('btn-close').addEventListener('click', closeApp);
$('btn-marketplace').addEventListener('click', () => nuiCallback('openMarketplace'));
$('btn-marketplace-back').addEventListener('click', () => showScreen('dashboard'));
$('btn-marketplace-close').addEventListener('click', closeApp);

$('btn-withdraw').addEventListener('click', () => {
    const biz    = State.businesses[State.currentBizIdx];
    const amount = parseInt($('input-amount').value) || 0;
    if (!biz || amount < 1) { toast('Enter a valid amount.', 'error'); return; }
    nuiCallback('withdraw', { business_id: biz.id, amount });
});

$('btn-deposit').addEventListener('click', () => {
    const biz    = State.businesses[State.currentBizIdx];
    const amount = parseInt($('input-amount').value) || 0;
    if (!biz || amount < 1) { toast('Enter a valid amount.', 'error'); return; }
    nuiCallback('deposit', { business_id: biz.id, amount });
});

$('btn-upgrade').addEventListener('click', () => {
    const biz = State.businesses[State.currentBizIdx];
    if (!biz) return;
    if (biz.upgrade_tier === 'premium') { toast('Already at Premium tier.', 'info'); return; }
    const tiers   = ['basic', 'improved', 'premium'];
    const nextIdx = tiers.indexOf(biz.upgrade_tier) + 1;
    const next    = tiers[nextIdx];
    const nd      = State.upgradeTiers[next] || {};
    if (confirm(`Upgrade to ${nd.label} for ${fmt(nd.cost)}?`)) {
        nuiCallback('upgradeBusiness', { business_id: biz.id });
    }
});

$('btn-list-sale').addEventListener('click', () => {
    const biz   = State.businesses[State.currentBizIdx];
    const price = parseInt($('input-sale-price').value) || 0;
    if (!biz || price < 1) { toast('Enter a valid asking price.', 'error'); return; }
    if (confirm(`List ${biz.business_name} for sale at ${fmt(price)}?`)) {
        nuiCallback('listForSale', { business_id: biz.id, price });
    }
});

$('btn-delist').addEventListener('click', () => {
    const biz = State.businesses[State.currentBizIdx];
    if (!biz) return;
    nuiCallback('delistBusiness', { business_id: biz.id });
});

// Stats range toggles.
document.querySelectorAll('.toggle-btn').forEach(btn => {
    btn.addEventListener('click', () => {
        document.querySelectorAll('.toggle-btn').forEach(b => b.classList.remove('active'));
        btn.classList.add('active');
        State.statsRange = btn.dataset.range;
        const biz = State.businesses[State.currentBizIdx];
        if (biz) {
            nuiCallback('requestStats', { business_id: biz.id, time_range: State.statsRange });
        }
    });
});

// ─── NUI message handler (from Lua) ──────────────────────────────────────────

window.addEventListener('message', (event) => {
    const { type, screen, data } = event.data;

    switch (type) {
        case 'open':
            if (screen === 'dashboard') {
                openDashboard(data);
            } else if (screen === 'marketplace') {
                openMarketplace(data);
            }
            break;

        case 'close':
            App.classList.add('hidden');
            if (State.chart7day) {
                State.chart7day.destroy();
                State.chart7day = null;
            }
            break;

        case 'statsUpdate':
            renderStats(data);
            break;

        case 'balanceUpdate':
            if (data && data.new_balance !== undefined) {
                StatBalance.textContent = fmt(data.new_balance);
                if (State.businesses[State.currentBizIdx]) {
                    State.businesses[State.currentBizIdx].cash_balance = data.new_balance;
                }
            }
            break;

        case 'npcListUpdate':
            if (data && State.businesses[State.currentBizIdx]) {
                State.businesses[State.currentBizIdx].npcs = data;
                renderNPCRoster(State.businesses[State.currentBizIdx]);
            }
            break;

        case 'hireResult':
            if (data && data.success) {
                toast('Staff member hired!', 'success');
            } else if (data) {
                toast(data.reason || 'Hire failed.', 'error');
            }
            break;

        case 'fireResult':
            if (data && data.success) {
                toast('Staff member dismissed.', 'info');
            }
            break;

        case 'upgradeResult':
            if (data && data.success) {
                toast('Business upgraded!', 'success');
                if (State.businesses[State.currentBizIdx]) {
                    State.businesses[State.currentBizIdx].upgrade_tier = data.new_tier;
                    renderCurrentBusiness();
                }
            } else if (data) {
                toast(data.reason || 'Upgrade failed.', 'error');
            }
            break;
    }
});

// ─── Keyboard ESC close ───────────────────────────────────────────────────────

document.addEventListener('keydown', (e) => {
    if (e.key === 'Escape') {
        if (!ModalHire.classList.contains('hidden')) {
            closeHireModal();
        } else {
            closeApp();
        }
    }
});

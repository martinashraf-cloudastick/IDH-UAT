/**
 * Pure helpers for the Customer Performance report: Clean Region grouping, metric math,
 * formatting and Excel rows. Kept free of LWC state so the logic is easy to follow and test.
 */

const CURRENCY_CODE = 'EGP';
const CURRENCY_LOCALE = 'en-EG';

/** Metric groups shown after the rep-visit columns, in display order. */
export const METRIC_GROUPS = [
    { key: 'rev', label: 'Revenue', actual: 'revenue', target: 'revenueTarget', currency: true },
    { key: 'vis', label: 'Visits', actual: 'visits', target: 'visitTarget', currency: false },
    { key: 'tst', label: 'Tests', actual: 'tests', target: 'testTarget', currency: false }
];

/** Sub-columns per metric group. */
export const METRIC_PARTS = [
    { key: 'Actual', label: 'Actual' },
    { key: 'Target', label: 'Target' },
    { key: 'Ach', label: 'Achievement %' },
    { key: 'Gap', label: 'Gap' },
    { key: 'Ly', label: 'Last Year' },
    { key: 'Growth', label: 'Growth %' }
];

export const TEXT_COLUMNS = [
    { key: 'cleanRegion', label: 'Ext Clean Region' },
    { key: 'accountName', label: 'Account Description' },
    { key: 'specialty', label: 'Specialty' },
    { key: 'category', label: 'Category' },
    { key: 'address', label: 'Address' },
    { key: 'contactPerson', label: 'Contact Person' },
    { key: 'contactTitle', label: 'Contact Person Title' },
    { key: 'contactMobile', label: 'Contact Person Mobile' }
];

/** Rep visits (Visit__c) per Clean Region. */
export const REP_VISIT_COLUMNS = [
    { key: 'visitsTotal', label: 'Total Visits', percent: false },
    { key: 'visitsCompleted', label: 'Completed', percent: false },
    { key: 'callRate', label: 'Call Rate %', percent: true }
];

const TEXT_SORT_KEYS = new Set(TEXT_COLUMNS.map((c) => c.key));

/** 'YYYY-MM' values from..to inclusive; empty when from is after to or a value is malformed. */
export function monthsBetween(fromMonth, toMonth) {
    const parse = (v) => {
        const m = /^(\d{4})-(\d{2})$/.exec(v || '');
        return m ? Number(m[1]) * 12 + (Number(m[2]) - 1) : null;
    };
    const start = parse(fromMonth);
    const end = parse(toMonth);
    if (start == null || end == null || start > end) {
        return [];
    }
    const out = [];
    for (let o = start; o <= end; o++) {
        const year = Math.floor(o / 12);
        const month = (o % 12) + 1;
        out.push(`${year}-${month < 10 ? '0' : ''}${month}`);
    }
    return out;
}

export function chunk(list, size) {
    const out = [];
    for (let i = 0; i < list.length; i += size) {
        out.push(list.slice(i, i + size));
    }
    return out;
}

export function num(value) {
    const n = Number(value);
    return Number.isFinite(n) ? n : 0;
}

/** part ÷ whole × 100; null when whole is 0. */
export function ratioPercent(part, whole) {
    const w = num(whole);
    return w === 0 ? null : (num(part) / w) * 100;
}

/** Growth % = This Year ÷ Last Year − 1; null when there is no last-year base. */
export function growthPercent(actual, lastYear) {
    const ly = num(lastYear);
    if (ly === 0) {
        return null;
    }
    return (num(actual) / ly - 1) * 100;
}

export function emptyMetrics() {
    return { revenue: 0, revenueTarget: 0, visits: 0, visitTarget: 0, tests: 0, testTarget: 0 };
}

export function addMetrics(into, m) {
    if (!m) {
        return into;
    }
    for (const k of Object.keys(into)) {
        into[k] += num(m[k]);
    }
    return into;
}

/** Actual / Target / Achievement / Gap / LY / Growth for each metric group. */
export function deriveFigures(current, lastYear) {
    const out = {};
    for (const g of METRIC_GROUPS) {
        const actual = num(current?.[g.actual]);
        const target = num(current?.[g.target]);
        const ly = num(lastYear?.[g.actual]);
        out[`${g.key}Actual`] = actual;
        out[`${g.key}Target`] = target;
        out[`${g.key}Ach`] = ratioPercent(actual, target);
        out[`${g.key}Gap`] = target - actual;
        out[`${g.key}Ly`] = ly;
        out[`${g.key}Growth`] = growthPercent(actual, ly);
    }
    return out;
}

/** Total / completed rep visits and Call Rate % (completed ÷ total). */
export function visitFigures(total, completed) {
    return {
        visitsTotal: num(total),
        visitsCompleted: num(completed),
        callRate: ratioPercent(completed, total)
    };
}

export function mergeDistinct(values) {
    const parts = new Set();
    for (const v of values) {
        const t = (v == null ? '' : String(v)).trim();
        if (t) {
            parts.add(t);
        }
    }
    return parts.size ? [...parts].sort((a, b) => a.localeCompare(b)).join(', ') : '';
}

/** Distinct Territory Managers; when there are none, distinct Account Managers. */
export function repCount(rows) {
    const tm = new Set();
    const am = new Set();
    for (const r of rows) {
        (r.territoryManagerIds || []).forEach((id) => tm.add(id));
        (r.accountManagerIds || []).forEach((id) => am.add(id));
    }
    if (tm.size > 0) {
        return { count: tm.size, kind: 'TM' };
    }
    return { count: am.size, kind: am.size > 0 ? 'AM' : '' };
}

function groupKey(row) {
    const region = (row.cleanRegion || '').trim();
    return region && region !== '0' ? region : row.accountId;
}

function buildEntity(key, rows) {
    const current = emptyMetrics();
    const lastYear = emptyMetrics();
    let visitsTotal = 0;
    let visitsCompleted = 0;
    rows.forEach((r) => {
        addMetrics(current, r.current);
        addMetrics(lastYear, r.lastYear);
        visitsTotal += num(r.totalVisits);
        visitsCompleted += num(r.completedVisits);
    });
    const reps = repCount(rows);
    const entity = {
        key,
        cleanRegion: (rows[0].cleanRegion || '').trim() || '—',
        reps: reps.count,
        repsLabel: reps.kind ? `${reps.count} ${reps.kind}` : '0',
        current,
        lastYear,
        ...visitFigures(visitsTotal, visitsCompleted),
        ...deriveFigures(current, lastYear)
    };
    for (const c of TEXT_COLUMNS) {
        if (c.key !== 'cleanRegion') {
            entity[c.key] = mergeDistinct(rows.map((r) => r[c.key])) || '—';
        }
    }
    return entity;
}

/** One entry per Clean Region; regions with several accounts keep their accounts as children. */
export function groupByCleanRegion(rows) {
    const byKey = new Map();
    for (const row of rows || []) {
        const key = groupKey(row);
        if (!byKey.has(key)) {
            byKey.set(key, []);
        }
        byKey.get(key).push(row);
    }
    const groups = [];
    for (const [key, members] of byKey) {
        const group = buildEntity(key, members);
        group.multi = members.length > 1;
        group.accountCount = members.length;
        group.children = group.multi
            ? members
                  .map((m) => buildEntity(`${key}::${m.accountId}`, [m]))
                  .sort((a, b) => a.accountName.localeCompare(b.accountName))
            : [];
        group.searchText = [group.cleanRegion, group.accountName, group.contactPerson]
            .join(' ')
            .toLowerCase();
        groups.push(group);
    }
    return groups;
}

export function totalsOf(groups) {
    const current = emptyMetrics();
    const lastYear = emptyMetrics();
    let visitsTotal = 0;
    let visitsCompleted = 0;
    for (const g of groups) {
        addMetrics(current, g.current);
        addMetrics(lastYear, g.lastYear);
        visitsTotal += num(g.visitsTotal);
        visitsCompleted += num(g.visitsCompleted);
    }
    return { ...deriveFigures(current, lastYear), ...visitFigures(visitsTotal, visitsCompleted) };
}

export function isTextSortKey(key) {
    return TEXT_SORT_KEYS.has(key);
}

export function sortGroups(groups, sortKey, sortDir) {
    const dir = sortDir === 'asc' ? 1 : -1;
    const isText = TEXT_SORT_KEYS.has(sortKey);
    return [...groups].sort((a, b) => {
        let cmp;
        if (isText) {
            cmp = String(a[sortKey] || '').localeCompare(String(b[sortKey] || ''), undefined, {
                sensitivity: 'base'
            });
        } else {
            // Rows with no value (e.g. growth without last year) always sink to the bottom.
            const av = a[sortKey];
            const bv = b[sortKey];
            if (av == null && bv == null) {
                cmp = 0;
            } else if (av == null) {
                return 1;
            } else if (bv == null) {
                return -1;
            } else {
                cmp = av - bv;
            }
        }
        if (cmp === 0) {
            return a.cleanRegion.localeCompare(b.cleanRegion);
        }
        return cmp * dir;
    });
}

// ---------------------------------------------------------------- formatting

const currencyFmt = new Intl.NumberFormat(CURRENCY_LOCALE, {
    style: 'currency',
    currency: CURRENCY_CODE,
    maximumFractionDigits: 0
});
const numberFmt = new Intl.NumberFormat(undefined, { maximumFractionDigits: 0 });

export function formatValue(value, currency) {
    return currency ? currencyFmt.format(num(value)) : numberFmt.format(Math.round(num(value)));
}

/** Signed percent for growth ("+12.3%"). */
export function formatPercent(value) {
    if (value == null) {
        return '—';
    }
    const rounded = Math.round(value * 10) / 10;
    return `${rounded > 0 ? '+' : ''}${rounded.toFixed(1)}%`;
}

/** Unsigned percent for ratios such as achievement and call rate ("87.5%"). */
export function formatRatio(value) {
    if (value == null) {
        return '—';
    }
    return `${(Math.round(value * 10) / 10).toFixed(1)}%`;
}

/** Tone for an achievement-style ratio: on target (≥ 100%) is good. */
export function achievementTone(value) {
    if (value == null) {
        return '';
    }
    return value >= 100 ? 'cp-good' : 'cp-bad';
}

/** Display cells for the rep-visit columns of one entity. */
export function visitCells(entity) {
    return REP_VISIT_COLUMNS.map((c, i) => {
        const value = entity[c.key];
        const label = c.percent ? formatRatio(value) : formatValue(value, false);
        const first = i === 0 ? ' cp-td_group-start' : '';
        return { key: c.key, label, className: `cp-td cp-td_num${first}` };
    });
}

/** Display cells for the metric columns of one entity. */
export function metricCells(entity) {
    const cells = [];
    for (const g of METRIC_GROUPS) {
        for (const p of METRIC_PARTS) {
            const key = `${g.key}${p.key}`;
            const value = entity[key];
            let label;
            let tone = '';
            if (p.key === 'Growth') {
                label = formatPercent(value);
                if (value != null) {
                    tone = value >= 0 ? 'cp-good' : 'cp-bad';
                }
            } else if (p.key === 'Ach') {
                label = formatRatio(value);
                tone = achievementTone(value);
            } else {
                label = formatValue(value, g.currency);
                if (p.key === 'Gap' && (num(entity[`${g.key}Target`]) !== 0 || num(value) !== 0)) {
                    tone = value > 0 ? 'cp-bad' : 'cp-good';
                }
            }
            const first = p.key === 'Actual' ? ' cp-td_group-start' : '';
            cells.push({ key, label, className: `cp-td cp-td_num${first} ${tone}`.trim() });
        }
    }
    return cells;
}

// ---------------------------------------------------------------- export

function roundedPercent(v) {
    return v == null ? '' : (Math.round(v * 10) / 10).toFixed(1);
}

export function exportHeaders() {
    const headers = TEXT_COLUMNS.map((c) => c.label);
    headers.push('Reps');
    for (const c of REP_VISIT_COLUMNS) {
        headers.push(`Rep Visits ${c.label}`);
    }
    for (const g of METRIC_GROUPS) {
        for (const p of METRIC_PARTS) {
            headers.push(`${g.label} ${p.label}`);
        }
    }
    headers.push('Accounts in region');
    return headers;
}

export function exportRow(entity) {
    const out = TEXT_COLUMNS.map((c) => (entity[c.key] === '—' ? '' : entity[c.key]));
    out.push(entity.repsLabel);
    for (const c of REP_VISIT_COLUMNS) {
        const v = entity[c.key];
        out.push(c.percent ? roundedPercent(v) : String(Math.round(num(v))));
    }
    for (const g of METRIC_GROUPS) {
        for (const p of METRIC_PARTS) {
            const v = entity[`${g.key}${p.key}`];
            if (p.key === 'Growth' || p.key === 'Ach') {
                out.push(roundedPercent(v));
            } else {
                out.push(String(Math.round(num(v))));
            }
        }
    }
    out.push(String(entity.accountCount ?? 1));
    return out;
}
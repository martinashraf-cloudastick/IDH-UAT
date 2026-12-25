const REV_ACH_THRESHOLD = 89.5;
const VISIT_ACH_THRESHOLD = 99.5;
const FILTER_ALL = '__all__';

export function daysInCalendarMonth(year, month) {
    if (!year || !month) {
        return 30;
    }
    return new Date(year, month, 0).getDate();
}

/**
 * MAGO Growth % = Revenue / (prior month revenue / 30 * days in current month), as percent.
 */
export function computeMagoGrowthPercent(revenue, priorMonthRevenue, daysInMonth) {
    const rev = Number(revenue) || 0;
    const prior = Number(priorMonthRevenue) || 0;
    const days = Number(daysInMonth) || 0;
    if (prior <= 0 || days <= 0) {
        return null;
    }
    const baseline = (prior / 30) * days;
    if (baseline <= 0) {
        return null;
    }
    return (rev / baseline) * 100;
}

export function computeRevenuePerTest(revenue, tests) {
    const rev = Number(revenue) || 0;
    const t = Number(tests) || 0;
    if (t <= 0) {
        return null;
    }
    return rev / t;
}

export function collectDistinctFilterValues(leaves, field) {
    const parts = new Set();
    (leaves || []).forEach((leaf) => {
        const raw = leaf[field];
        if (!raw || raw === '—') {
            return;
        }
        String(raw)
            .split(',')
            .forEach((piece) => {
                const t = piece.trim();
                if (t) {
                    parts.add(t);
                }
            });
    });
    return [...parts].sort((a, b) => a.localeCompare(b));
}

export function buildFilterOptions(distinctValues) {
    const all = [{ label: 'All', value: FILTER_ALL }];
    return all.concat(
        (distinctValues || []).map((v) => ({
            label: v,
            value: v
        }))
    );
}

export function leafMatchesAccountFilters(leaf, filters) {
    if (!filters) {
        return true;
    }
    return (
        matchesFilterValue(leaf.accountRegion, filters.region) &&
        matchesFilterValue(leaf.specialty, filters.specialty) &&
        matchesFilterValue(leaf.category, filters.category) &&
        matchesFilterValue(leaf.accountClass, filters.accountClass)
    );
}

function matchesFilterValue(leafValue, filterValue) {
    if (!filterValue || filterValue === FILTER_ALL) {
        return true;
    }
    if (!leafValue || leafValue === '—') {
        return false;
    }
    const tokens = String(leafValue)
        .split(',')
        .map((p) => p.trim());
    return tokens.includes(filterValue);
}

export function accountGroupKey(raw) {
    const arabic = (raw.accountArabicName || '').trim();
    if (arabic) {
        return arabic;
    }
    return (raw.accountName || '').trim() || '—';
}

export function achievementPercent(actual, target) {
    if (target == null || target === 0) {
        return 0;
    }
    return (actual / target) * 100;
}

export function mergeDistinctText(...values) {
    const parts = new Set();
    for (const value of values) {
        if (!value || value === '—') {
            continue;
        }
        for (const piece of String(value).split(',')) {
            const t = piece.trim();
            if (t) {
                parts.add(t);
            }
        }
    }
    if (parts.size === 0) {
        return '—';
    }
    return [...parts].sort((a, b) => a.localeCompare(b)).join(', ');
}

export function sumMetricLeaves(leaves) {
    let revenue = 0;
    let target = 0;
    let visits = 0;
    let visitTarget = 0;
    let tests = 0;
    let priorMonthRevenue = 0;
    for (const leaf of leaves) {
        revenue += leaf.revenue ?? 0;
        target += leaf.target ?? 0;
        visits += leaf.visits ?? 0;
        visitTarget += leaf.visitTarget ?? 0;
        tests += leaf.tests ?? 0;
        priorMonthRevenue += leaf.priorMonthRevenue ?? 0;
    }
    return {
        revenue,
        target,
        visits,
        visitTarget,
        tests,
        priorMonthRevenue: priorMonthRevenue > 0 ? priorMonthRevenue : null,
        testPerVisit: visits > 0 ? tests / visits : null,
        revenuePerTest: computeRevenuePerTest(revenue, tests),
        magoGrowthPercent: null
    };
}

export function buildLeafMetrics(raw, brandKey, paceRatio, isMtdMode, daysInMonth) {
    const metrics = raw[brandKey] || raw.total || {};
    const revenue = metrics.revenue ?? 0;
    const target = metrics.target ?? 0;
    const visits = metrics.visits ?? 0;
    const visitTarget = metrics.visitTarget ?? 0;
    const tests = metrics.tests ?? 0;
    const priorMonthRevenue = metrics.priorMonthRevenue ?? null;
    const ratio = isMtdMode ? paceRatio : 1;
    const mtdTarget = ratio > 0 ? target * ratio : target;
    const mtdVisitTarget = ratio > 0 ? visitTarget * ratio : visitTarget;
    const achPercent = achievementPercent(revenue, mtdTarget);
    const visitAchPercent = achievementPercent(visits, mtdVisitTarget);
    return {
        revenue,
        target: mtdTarget,
        visits,
        visitTarget: mtdVisitTarget,
        tests,
        priorMonthRevenue,
        testPerVisit: metrics.testPerVisit ?? (visits > 0 ? tests / visits : null),
        revenuePerTest: computeRevenuePerTest(revenue, tests),
        magoGrowthPercent: computeMagoGrowthPercent(revenue, priorMonthRevenue, daysInMonth),
        achPercent,
        visitAchPercent
    };
}

export function buildLeavesFromAccountRows(
    accountRows,
    brandKey,
    paceRatio,
    isMtdMode,
    daysInMonth
) {
    const leaves = [];
    (accountRows || []).forEach((r, index) => {
        const m = buildLeafMetrics(r, brandKey, paceRatio, isMtdMode, daysInMonth);
        const extId = (r.accountExtId || '').trim() || '—';
        const accountDisplayName = (r.accountName || '').trim() || '—';
        const groupKey = accountGroupKey(r);
        leaves.push({
            key: r.autrId || `${extId}-${index}`,
            autrId: r.autrId,
            groupKey,
            groupLabel: groupKey,
            accountDisplayName,
            accountExtId: extId,
            accountRegion: r.accountRegion || '—',
            employeeName: r.employeeName || '—',
            profileName: r.profileName || '—',
            specialty: r.specialty || '—',
            category: r.category || '—',
            accountClass: r.accountClass || '—',
            ...m
        });
    });
    return leaves;
}

export function groupLeavesByAccountName(leaves) {
    const byKey = new Map();
    for (const leaf of leaves) {
        if (!byKey.has(leaf.groupKey)) {
            byKey.set(leaf.groupKey, []);
        }
        byKey.get(leaf.groupKey).push(leaf);
    }
    const groups = [];
    const keys = [...byKey.keys()].sort((a, b) => a.localeCompare(b));
    for (const groupKey of keys) {
        const groupLeaves = byKey.get(groupKey);
        groupLeaves.sort((a, b) => a.accountDisplayName.localeCompare(b.accountDisplayName));
        groups.push({
            key: groupKey,
            groupLabel: groupKey,
            leaves: groupLeaves,
            multi: groupLeaves.length > 1
        });
    }
    return groups;
}

export function achClass(pct) {
    return pct < REV_ACH_THRESHOLD ? 'autr-ach autr-ach_bad' : 'autr-ach autr-ach_good';
}

export function visitAchClass(pct) {
    return pct < VISIT_ACH_THRESHOLD ? 'autr-ach autr-ach_bad' : 'autr-ach autr-ach_good';
}

export { FILTER_ALL as ACCOUNT_FILTER_ALL };

export function __groupingSelfCheck() {
    const rows = [
        {
            autrId: 'a1',
            accountArabicName: 'X',
            accountName: 'X - South',
            accountExtId: 'E1',
            specialty: 'A',
            category: 'C1',
            total: { revenue: 1, target: 2, visits: 1, visitTarget: 2, tests: 0 }
        },
        {
            autrId: 'a2',
            accountArabicName: 'X',
            accountName: 'X - North',
            accountExtId: 'E2',
            specialty: 'B',
            category: 'C2',
            total: { revenue: 3, target: 4, visits: 1, visitTarget: 2, tests: 0 }
        }
    ];
    const leaves = buildLeavesFromAccountRows(rows, 'total', 1, true, 30);
    const grouped = groupLeavesByAccountName(leaves);
    console.assert(grouped.length === 1 && grouped[0].multi === true);
    console.assert(grouped[0].leaves.length === 2);
}
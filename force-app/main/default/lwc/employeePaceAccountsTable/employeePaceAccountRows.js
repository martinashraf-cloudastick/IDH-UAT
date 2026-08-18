import {
    getMetricsForScope,
    rowHasScopedActivity,
    __scopeSelfCheck
} from './employeePaceAccountScope';

const REV_ACH_THRESHOLD = 89.5;
const VISIT_ACH_THRESHOLD = 99.5;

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
    for (const leaf of leaves) {
        revenue += leaf.revenue ?? 0;
        target += leaf.target ?? 0;
        visits += leaf.visits ?? 0;
        visitTarget += leaf.visitTarget ?? 0;
        tests += leaf.tests ?? 0;
    }
    return {
        revenue,
        target,
        visits,
        visitTarget,
        tests,
        testPerVisit: visits > 0 ? tests / visits : null
    };
}

/**
 * Build leaf metrics from scoped brand keys + channel (or legacy single brandKey).
 */
export function buildLeafMetrics(raw, brandKeysOrKey, channelOrPaceRatio, paceRatioOrIsMtd, maybeIsMtd) {
    let brandKeys;
    let channel;
    let paceRatio;
    let isMtdMode;

    // New signature: (raw, brandKeys[], channel, paceRatio, isMtdMode)
    // Legacy: (raw, brandKey, paceRatio, isMtdMode)
    if (Array.isArray(brandKeysOrKey) || maybeIsMtd !== undefined) {
        brandKeys = Array.isArray(brandKeysOrKey)
            ? brandKeysOrKey
            : [brandKeysOrKey || 'total'];
        channel = channelOrPaceRatio || 'walkin';
        paceRatio = paceRatioOrIsMtd;
        isMtdMode = maybeIsMtd;
    } else {
        brandKeys = [brandKeysOrKey || 'total'];
        channel = 'walkin';
        paceRatio = channelOrPaceRatio;
        isMtdMode = paceRatioOrIsMtd;
    }

    const metrics = getMetricsForScope(raw, brandKeys, channel);
    const revenue = metrics.revenue ?? 0;
    const target = metrics.target ?? 0;
    const visits = metrics.visits ?? 0;
    const visitTarget = metrics.visitTarget ?? 0;
    const tests = metrics.tests ?? 0;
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
        testPerVisit: metrics.testPerVisit ?? (visits > 0 ? tests / visits : null),
        achPercent,
        visitAchPercent
    };
}

/**
 * @param {object[]} accountRows
 * @param {string|string[]} brandKeysOrKey brand keys array or legacy single key
 * @param {string|number} channelOrPaceRatio channel string or legacy paceRatio
 * @param {number|boolean} paceRatioOrIsMtd
 * @param {boolean} [isMtdMode]
 * @param {boolean} [filterZeroRows] when true, drop rows with no scoped activity
 */
export function buildLeavesFromAccountRows(
    accountRows,
    brandKeysOrKey,
    channelOrPaceRatio,
    paceRatioOrIsMtd,
    isMtdMode,
    filterZeroRows
) {
    let brandKeys;
    let channel;
    let paceRatio;
    let mtdMode;
    let filterZeros = false;

    if (Array.isArray(brandKeysOrKey) || typeof channelOrPaceRatio === 'string') {
        brandKeys = Array.isArray(brandKeysOrKey)
            ? brandKeysOrKey
            : [brandKeysOrKey || 'total'];
        channel = channelOrPaceRatio || 'walkin';
        paceRatio = paceRatioOrIsMtd;
        mtdMode = isMtdMode;
        filterZeros = filterZeroRows === true;
    } else {
        // Legacy: (rows, brandKey, paceRatio, isMtdMode)
        brandKeys = [brandKeysOrKey || 'total'];
        channel = 'walkin';
        paceRatio = channelOrPaceRatio;
        mtdMode = paceRatioOrIsMtd;
        filterZeros = false;
    }

    const leaves = [];
    (accountRows || []).forEach((r, index) => {
        if (filterZeros && !rowHasScopedActivity(r, brandKeys, channel)) {
            return;
        }
        const m = buildLeafMetrics(r, brandKeys, channel, paceRatio, mtdMode);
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
            accountRegion: r.accountRegion,
            employeeName: r.employeeName || '—',
            profileName: r.profileName || '—',
            specialty: r.specialty || '—',
            category: r.category || '—',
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
    const leaves = buildLeavesFromAccountRows(rows, 'total', 1, true);
    const grouped = groupLeavesByAccountName(leaves);
    console.assert(grouped.length === 1 && grouped[0].multi === true);
    console.assert(grouped[0].leaves.length === 2);
    __scopeSelfCheck();
}
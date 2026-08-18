const BRAND_WALKIN_KEYS = {
    mokhtabar: 'mokhtabar',
    alborg: 'alborg',
    borgscan: 'borgscan',
    total: 'total'
};

const BRAND_CORPORATE_KEYS = {
    mokhtabar: 'mokhtabarCorporate',
    alborg: 'alborgCorporate',
    borgscan: 'borgscanCorporate'
};

function emptyMetrics() {
    return {
        revenue: 0,
        target: 0,
        visits: 0,
        visitTarget: 0,
        tests: 0,
        testPerVisit: null
    };
}

function nvl(value) {
    return value == null ? 0 : Number(value) || 0;
}

function sumMetrics(a, b) {
    const revenue = nvl(a.revenue) + nvl(b.revenue);
    const target = nvl(a.target) + nvl(b.target);
    const visits = nvl(a.visits) + nvl(b.visits);
    const visitTarget = nvl(a.visitTarget) + nvl(b.visitTarget);
    const tests = nvl(a.tests) + nvl(b.tests);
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
 * Sum walk-in or corporate brand metrics for the given brand keys.
 * @param {object} row AccountRow from Apex
 * @param {string[]} brandKeys e.g. ['mokhtabar'] or ['mokhtabar','alborg']
 * @param {string} channel 'walkin' | 'corporate'
 */
export function getMetricsForScope(row, brandKeys, channel) {
    if (!row) {
        return emptyMetrics();
    }
    const keys = brandKeys?.length ? brandKeys : ['total'];
    const isCorporate = channel === 'corporate';
    let total = emptyMetrics();
    for (const key of keys) {
        const field = isCorporate
            ? BRAND_CORPORATE_KEYS[key]
            : BRAND_WALKIN_KEYS[key] || key;
        if (!field) {
            continue;
        }
        const slice = row[field] || {};
        total = sumMetrics(total, slice);
    }
    return total;
}

export function rowHasScopedActivity(row, brandKeys, channel) {
    const m = getMetricsForScope(row, brandKeys, channel);
    return Boolean(nvl(m.revenue) || nvl(m.target) || nvl(m.visits) || nvl(m.visitTarget));
}

export function formatScopeSubtitle(context, isMtdMode) {
    if (!context?.scopeLabel) {
        return '';
    }
    const period = isMtdMode ? 'MTD' : 'YTD';
    return `${context.scopeLabel} · ${period}`;
}

/** Column brand from User.Company__c — Al Mokhtabar / Al Borg / Al Borg-Scan. */
export function columnBrandLabel(context) {
    const company = context?.company;
    if (company === 'Al Mokhtabar') {
        return 'Al Mokhtabar';
    }
    if (company === 'Al Borg') {
        return 'Al Borg';
    }
    if (company === 'Borgscan') {
        return 'Al Borg-Scan';
    }
    if (company === 'IDH') {
        return 'IDH';
    }
    const keys = context?.brandKeys;
    if (keys?.length === 1) {
        if (keys[0] === 'mokhtabar') {
            return 'Al Mokhtabar';
        }
        if (keys[0] === 'alborg') {
            return 'Al Borg';
        }
        if (keys[0] === 'borgscan') {
            return 'Al Borg-Scan';
        }
    }
    return '';
}

/** Walk-in / Corporate from BusinessSegment__c (via accountViewContext.channel). */
export function columnChannelLabel(context) {
    return context?.channel === 'corporate' ? 'Corporate' : 'Walk-in';
}

export function scopedMetricColumnLabel(context, metricSuffix) {
    const brand = columnBrandLabel(context);
    const channel = columnChannelLabel(context);
    if (!brand) {
        return metricSuffix;
    }
    return `${brand} ${channel} ${metricSuffix}`;
}

export function resolveScopeFromContext(context, fallbackBrandKey) {
    if (context?.brandKeys?.length && context.channel) {
        return {
            brandKeys: context.brandKeys,
            channel: context.channel,
            scopeLabel: context.scopeLabel || '',
            company: context.company || '',
            hasContext: true
        };
    }
    // Legacy fallback: single brand key (often 'total') + walk-in
    const key = fallbackBrandKey || 'total';
    return {
        brandKeys: [key],
        channel: 'walkin',
        scopeLabel: '',
        company: '',
        hasContext: false
    };
}

export function __scopeSelfCheck() {
    const row = {
        mokhtabar: { revenue: 100, target: 200, visits: 1, visitTarget: 2, tests: 4 },
        alborg: { revenue: 50, target: 80, visits: 1, visitTarget: 1, tests: 0 },
        borgscan: { revenue: 0, target: 0, visits: 0, visitTarget: 0, tests: 0 },
        mokhtabarCorporate: {
            revenue: 10,
            target: 20,
            visits: 1,
            visitTarget: 2,
            tests: 2
        },
        alborgCorporate: { revenue: 0, target: 0, visits: 0, visitTarget: 0, tests: 0 },
        borgscanCorporate: { revenue: 0, target: 0, visits: 0, visitTarget: 0, tests: 0 }
    };
    const wi = getMetricsForScope(row, ['mokhtabar'], 'walkin');
    console.assert(wi.revenue === 100 && wi.target === 200);
    const corp = getMetricsForScope(row, ['mokhtabar'], 'corporate');
    console.assert(corp.revenue === 10 && corp.target === 20);
    const idh = getMetricsForScope(row, ['mokhtabar', 'alborg'], 'walkin');
    console.assert(idh.revenue === 150);
    console.assert(rowHasScopedActivity(row, ['mokhtabar'], 'walkin') === true);
    console.assert(
        formatScopeSubtitle({ scopeLabel: 'Al Mokhtabar · Walk-in' }, true) ===
            'Al Mokhtabar · Walk-in · MTD'
    );
    console.assert(
        scopedMetricColumnLabel(
            { company: 'Al Mokhtabar', channel: 'walkin' },
            'Revenue'
        ) === 'Al Mokhtabar Walk-in Revenue'
    );
    console.assert(
        scopedMetricColumnLabel({ company: 'Borgscan', channel: 'corporate' }, 'Visits Ach%') ===
            'Al Borg-Scan Corporate Visits Ach%'
    );
}
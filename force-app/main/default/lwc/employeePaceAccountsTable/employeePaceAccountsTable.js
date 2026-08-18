import { LightningElement, api } from 'lwc';
import {
    buildLeavesFromAccountRows,
    groupLeavesByAccountName,
    sumMetricLeaves,
    mergeDistinctText,
    achClass,
    visitAchClass
} from './employeePaceAccountRows';
import {
    resolveScopeFromContext,
    scopedMetricColumnLabel
} from './employeePaceAccountScope';

const CURRENCY_CODE = 'EGP';
const CURRENCY_LOCALE = 'en-EG';

export default class EmployeePaceAccountsTable extends LightningElement {
    _accountRows = [];
    @api
    get accountRows() {
        return this._accountRows;
    }
    set accountRows(value) {
        this._accountRows = value ?? [];
        this.resetGroupExpansion();
    }

    @api activeBrandKey = 'total';
    @api isMtdMode = false;
    @api paceRatio = 1;
    @api showEmployeeColumns = false;
    @api expandRegionsDefault = false;
    @api compact = false;
    @api accountViewContext;

    accountSortKey = 'achPercent';
    accountSortDir = 'desc';
    expandedAccounts = {};
    _expansionSignature;

    get resolvedScope() {
        return resolveScopeFromContext(this.accountViewContext, this.activeBrandKey);
    }

    get hasRows() {
        return this.bodyRows.length > 0;
    }

    get showEmptyScoped() {
        return (
            (this._accountRows?.length ?? 0) > 0 &&
            this.bodyRows.length === 0 &&
            this.resolvedScope.hasContext
        );
    }

    get emptyScopedMessage() {
        const label = this.accountViewContext?.scopeLabel || 'this scope';
        return `No accounts with targets for ${label} this month.`;
    }

    get revenueColumnLabel() {
        return scopedMetricColumnLabel(this.accountViewContext, 'Revenue');
    }

    get targetColumnLabel() {
        return scopedMetricColumnLabel(this.accountViewContext, 'Target');
    }

    get achPercentColumnLabel() {
        return scopedMetricColumnLabel(this.accountViewContext, 'Revenue Ach%');
    }

    get visitsColumnLabel() {
        return scopedMetricColumnLabel(this.accountViewContext, 'Visits');
    }

    get visitTargetColumnLabel() {
        return scopedMetricColumnLabel(this.accountViewContext, 'Visit Target');
    }

    get visitAchColumnLabel() {
        return scopedMetricColumnLabel(this.accountViewContext, 'Visits Ach%');
    }

    get tableWrapClass() {
        return this.compact ? 'autr-table-wrap autr-table-wrap_compact' : 'autr-table-wrap';
    }

    get achSortHeaderClass() {
        return this.accountSortHeaderClass('achPercent');
    }

    get visitAchSortHeaderClass() {
        return this.accountSortHeaderClass('visitAchPercent');
    }

    get accountGroups() {
        const scope = this.resolvedScope;
        const leaves = buildLeavesFromAccountRows(
            this._accountRows,
            scope.brandKeys,
            scope.channel,
            this.paceRatio,
            this.isMtdMode,
            scope.hasContext
        );
        const grouped = groupLeavesByAccountName(leaves);
        return grouped.map((group) => {
            const accountExpandKey = group.key;
            const accountExpanded = Boolean(this.expandedAccounts[accountExpandKey]);
            if (!group.multi) {
                const leaf = group.leaves[0];
                return {
                    key: group.key,
                    isSingle: true,
                    isMulti: false,
                    rowClass: 'autr-tr',
                    ...this.leafToDisplayRow(leaf)
                };
            }
            const sums = sumMetricLeaves(group.leaves);
            const parentMetrics = {
                ...sums,
                achPercent: sums.target ? (sums.revenue / sums.target) * 100 : 0,
                visitAchPercent: sums.visitTarget ? (sums.visits / sums.visitTarget) * 100 : 0
            };
            const leafRows = group.leaves.map((leaf) => this.leafToDisplayRow(leaf));
            return {
                key: group.key,
                isSingle: false,
                isMulti: true,
                accountExpandKey,
                accountExpanded,
                expandIcon: accountExpanded ? 'utility:dash' : 'utility:add',
                expandAriaLabel: accountExpanded
                    ? `Collapse accounts for ${group.groupLabel}`
                    : `Expand accounts for ${group.groupLabel}`,
                accountName: group.groupLabel,
                accountExtId: mergeDistinctText(...group.leaves.map((l) => l.accountExtId)),
                specialty: mergeDistinctText(...group.leaves.map((l) => l.specialty)),
                category: mergeDistinctText(...group.leaves.map((l) => l.category)),
                ...this.formatDisplayRow(parentMetrics, group.leaves[0]),
                rowClass: 'autr-tr autr-tr_account',
                leafRows,
                showLeafRows: accountExpanded
            };
        });
    }

    get bodyRows() {
        const rows = [];
        const sorted = this.sortAccountGroups(this.accountGroups);
        for (const acct of sorted) {
            if (acct.isSingle) {
                rows.push({
                    ...acct,
                    rowKind: 'data',
                    isRegion: false,
                    isData: true,
                    isMulti: false
                });
            } else {
                rows.push({
                    ...acct,
                    rowKind: 'multi',
                    isRegion: false,
                    isData: false,
                    isMulti: true
                });
                if (acct.showLeafRows) {
                    for (const leaf of acct.leafRows) {
                        rows.push({
                            ...leaf,
                            rowKind: 'leaf',
                            isRegion: false,
                            isData: false,
                            isMulti: false
                        });
                    }
                }
            }
        }
        return rows;
    }

    renderedCallback() {
        this.ensureGroupExpansion();
    }

    ensureGroupExpansion() {
        const scope = this.resolvedScope;
        const sig = `${this._accountRows?.length ?? 0}-${scope.brandKeys.join(',')}-${scope.channel}-${this.isMtdMode}-${this.paceRatio}`;
        if (sig === this._expansionSignature) {
            return;
        }
        this.resetGroupExpansion(sig);
    }

    resetGroupExpansion(signature) {
        this.expandedAccounts = {};
        const scope = this.resolvedScope;
        this._expansionSignature =
            signature ??
            `${this._accountRows?.length ?? 0}-${scope.brandKeys.join(',')}-${scope.channel}-${this.isMtdMode}-${this.paceRatio}`;
    }

    leafToDisplayRow(leaf) {
        const accountExtIdLabel =
            leaf.accountExtId && leaf.accountExtId !== '—' ? leaf.accountExtId : '—';
        return {
            key: leaf.key,
            rowClass: 'autr-tr autr-tr_leaf',
            ...this.formatDisplayRow(leaf, leaf),
            accountExtId: accountExtIdLabel,
            accountName: leaf.accountDisplayName
        };
    }

    formatDisplayRow(metrics, meta) {
        return {
            employeeName: meta.employeeName || '—',
            profileName: meta.profileName || '—',
            accountExtId: metrics.accountExtId || meta.accountExtId || '—',
            accountName: metrics.accountName || meta.accountDisplayName || meta.accountName || '—',
            specialty: metrics.specialty || meta.specialty || '—',
            category: metrics.category || meta.category || '—',
            revenueLabel: this.formatCurrency(metrics.revenue),
            targetLabel: this.formatCurrency(metrics.target),
            achPercent: metrics.achPercent,
            achPercentLabel: this.formatPercent(metrics.achPercent),
            achClass: achClass(metrics.achPercent),
            visitsLabel: this.formatNumber(metrics.visits),
            visitTargetLabel: this.formatNumber(metrics.visitTarget),
            visitAchPercent: metrics.visitAchPercent,
            visitAchPercentLabel: this.formatPercent(metrics.visitAchPercent),
            visitAchClass: visitAchClass(metrics.visitAchPercent)
        };
    }

    sortAccountGroups(accounts) {
        const key = this.accountSortKey;
        const dir = this.accountSortDir === 'asc' ? 1 : -1;
        return [...accounts].sort((a, b) => {
            const av = a[key] ?? 0;
            const bv = b[key] ?? 0;
            if (av === bv) {
                return (a.accountName || '').localeCompare(b.accountName || '');
            }
            return av > bv ? dir : -dir;
        });
    }

    handleToggleAccount(event) {
        event.stopPropagation();
        const key = event.currentTarget.dataset.key;
        this.expandedAccounts = {
            ...this.expandedAccounts,
            [key]: !this.expandedAccounts[key]
        };
    }

    handleAccountSort(event) {
        const key = event.currentTarget.dataset.sortKey;
        if (!key) {
            return;
        }
        if (this.accountSortKey === key) {
            this.accountSortDir = this.accountSortDir === 'asc' ? 'desc' : 'asc';
        } else {
            this.accountSortKey = key;
            this.accountSortDir = 'desc';
        }
    }

    accountSortHeaderClass(key) {
        const base = 'autr-th autr-th_sortable';
        if (this.accountSortKey !== key) {
            return base;
        }
        return `${base} autr-th_sorted autr-th_sorted-${this.accountSortDir}`;
    }

    formatPercent(value) {
        if (value == null) {
            return '0%';
        }
        return `${Math.round(value)}%`;
    }

    formatNumber(value) {
        if (value == null) {
            return '0';
        }
        return new Intl.NumberFormat().format(Math.round(value));
    }

    formatCurrency(value) {
        return new Intl.NumberFormat(CURRENCY_LOCALE, {
            style: 'currency',
            currency: CURRENCY_CODE,
            maximumFractionDigits: 0
        }).format(value ?? 0);
    }
}
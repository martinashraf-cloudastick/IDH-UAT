import { LightningElement, api } from 'lwc';
import {
    buildLeavesFromAccountRows,
    groupLeavesByAccountName,
    collectDistinctFilterValues,
    buildFilterOptions,
    leafMatchesAccountFilters,
    ACCOUNT_FILTER_ALL,
    daysInCalendarMonth
} from 'c/employeePaceAccountRows';

const CURRENCY_CODE = 'EGP';
const CURRENCY_LOCALE = 'en-EG';
const MAX_COLUMN_GROUPS = 40;

export default class EmployeePaceAccountsChart extends LightningElement {
    _accountRows = [];

    @api activeBrandKey = 'total';
    @api isMtdMode = false;
    @api paceRatio = 1;
    @api year;
    @api month;

    filterRegion = ACCOUNT_FILTER_ALL;
    filterSpecialty = ACCOUNT_FILTER_ALL;
    filterCategory = ACCOUNT_FILTER_ALL;
    filterAccountClass = ACCOUNT_FILTER_ALL;

    @api
    get accountRows() {
        return this._accountRows;
    }
    set accountRows(value) {
        this._accountRows = value ?? [];
    }

    get daysInMonth() {
        return daysInCalendarMonth(Number(this.year), Number(this.month));
    }

    get allLeaves() {
        return buildLeavesFromAccountRows(
            this._accountRows,
            this.activeBrandKey,
            this.paceRatio,
            this.isMtdMode,
            this.daysInMonth
        );
    }

    get activeFilters() {
        return {
            region: this.filterRegion,
            specialty: this.filterSpecialty,
            category: this.filterCategory,
            accountClass: this.filterAccountClass
        };
    }

    get filteredLeaves() {
        return this.allLeaves.filter((leaf) => leafMatchesAccountFilters(leaf, this.activeFilters));
    }

    get regionFilterOptions() {
        return buildFilterOptions(collectDistinctFilterValues(this.allLeaves, 'accountRegion'));
    }

    get specialtyFilterOptions() {
        return buildFilterOptions(collectDistinctFilterValues(this.allLeaves, 'specialty'));
    }

    get categoryFilterOptions() {
        return buildFilterOptions(collectDistinctFilterValues(this.allLeaves, 'category'));
    }

    get accountClassFilterOptions() {
        return buildFilterOptions(collectDistinctFilterValues(this.allLeaves, 'accountClass'));
    }

    get hasActiveFilters() {
        return (
            this.filterRegion !== ACCOUNT_FILTER_ALL ||
            this.filterSpecialty !== ACCOUNT_FILTER_ALL ||
            this.filterCategory !== ACCOUNT_FILTER_ALL ||
            this.filterAccountClass !== ACCOUNT_FILTER_ALL
        );
    }

    get hasChartData() {
        return this.chartGroups.length > 0;
    }

    get chartGroups() {
        const filtered = this.filteredLeaves;
        const grouped = groupLeavesByAccountName(filtered);
        const withTotals = grouped.map((group) => {
            let revenue = 0;
            let target = 0;
            for (const leaf of group.leaves) {
                revenue += leaf.revenue ?? 0;
                target += leaf.target ?? 0;
            }
            return {
                key: group.key,
                label: group.groupLabel,
                revenue,
                target
            };
        });
        withTotals.sort((a, b) => (b.revenue ?? 0) - (a.revenue ?? 0));
        return withTotals.slice(0, MAX_COLUMN_GROUPS);
    }

    get scaleMax() {
        let max = 0;
        for (const g of this.chartGroups) {
            max = Math.max(max, g.revenue ?? 0, g.target ?? 0);
        }
        const totals = this.totalRevenue + this.totalTarget;
        max = Math.max(max, totals);
        return max > 0 ? max : 1;
    }

    get totalRevenue() {
        return this.filteredLeaves.reduce((sum, leaf) => sum + (leaf.revenue ?? 0), 0);
    }

    get totalTarget() {
        return this.filteredLeaves.reduce((sum, leaf) => sum + (leaf.target ?? 0), 0);
    }

    get totalRevenueBarStyle() {
        return this.horizontalBarStyle(this.totalRevenue);
    }

    get totalTargetBarStyle() {
        return this.horizontalBarStyle(this.totalTarget);
    }

    get totalRevenueLabel() {
        return this.formatCurrency(this.totalRevenue);
    }

    get totalTargetLabel() {
        return this.formatCurrency(this.totalTarget);
    }

    get formattedColumnGroups() {
        return this.chartGroups.map((g) => ({
            key: g.key,
            label: this.truncateLabel(g.label),
            title: g.label,
            revenueHeightStyle: this.verticalBarStyle(g.revenue),
            targetHeightStyle: this.verticalBarStyle(g.target),
            revenueLabel: this.formatCompactCurrency(g.revenue),
            targetLabel: this.formatCompactCurrency(g.target)
        }));
    }

    get truncatedChartNote() {
        const totalGroups = groupLeavesByAccountName(this.filteredLeaves).length;
        if (totalGroups <= MAX_COLUMN_GROUPS) {
            return '';
        }
        return `Showing top ${MAX_COLUMN_GROUPS} accounts by revenue (${totalGroups} match filters).`;
    }

    get hasTruncatedNote() {
        return Boolean(this.truncatedChartNote);
    }

    handleFilterChange(event) {
        const field = event.target.dataset.filter;
        if (!field) {
            return;
        }
        this[field] = event.detail.value;
    }

    handleClearFilters() {
        this.filterRegion = ACCOUNT_FILTER_ALL;
        this.filterSpecialty = ACCOUNT_FILTER_ALL;
        this.filterCategory = ACCOUNT_FILTER_ALL;
        this.filterAccountClass = ACCOUNT_FILTER_ALL;
    }

    horizontalBarStyle(value) {
        const pct = Math.min(100, Math.max(0, ((Number(value) || 0) / this.scaleMax) * 100));
        return `width: ${pct}%`;
    }

    verticalBarStyle(value) {
        const pct = Math.min(100, Math.max(4, ((Number(value) || 0) / this.scaleMax) * 100));
        return `height: ${pct}%`;
    }

    truncateLabel(label) {
        const text = label || '—';
        return text.length > 14 ? `${text.slice(0, 12)}…` : text;
    }

    formatCurrency(value) {
        return new Intl.NumberFormat(CURRENCY_LOCALE, {
            style: 'currency',
            currency: CURRENCY_CODE,
            maximumFractionDigits: 0
        }).format(value ?? 0);
    }

    formatCompactCurrency(value) {
        const n = Number(value) || 0;
        if (n >= 1_000_000) {
            return `${(n / 1_000_000).toFixed(1)}M`;
        }
        if (n >= 1_000) {
            return `${(n / 1_000).toFixed(0)}K`;
        }
        return String(Math.round(n));
    }
}
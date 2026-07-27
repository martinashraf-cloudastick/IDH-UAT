import { LightningElement, api } from 'lwc';
import getMtdYtdDetail from '@salesforce/apex/EmployeeTimeCardMtdYtdController.getMtdYtdDetail';
import hasSalaryPermission from '@salesforce/customPermission/Manage_Monthly_Salaries';

const CURRENCY_CODE = 'EGP';
const CURRENCY_LOCALE = 'en-EG';
const REV_ACH_THRESHOLD = 89.5;
const VISIT_ACH_THRESHOLD = 99.5;

const BRANDS = [
    { key: 'total', label: 'Total' },
    { key: 'mokhtabar', label: 'Al Mokhtabar' },
    { key: 'alborg', label: 'Al Borg' },
    { key: 'borgscan', label: 'Al Borg Scan' }
];

export default class EmployeePaceMtdYtd extends LightningElement {
    _userId;
    _year;
    _month;
    _employeeName;
    _employeeCompany;

    result;
    isLoading = false;
    errorMessage;
    mode = 'mtd';
    activeBrandKey = 'total';
    accountSortKey = 'achPercent';
    accountSortDir = 'desc';
    _loadSeq = 0;

    @api
    get userId() {
        return this._userId;
    }
    set userId(value) {
        this._userId = value;
        this.queueLoad();
    }

    @api
    get year() {
        return this._year;
    }
    set year(value) {
        this._year = value == null || value === '' ? null : Number(value);
        this.queueLoad();
    }

    @api
    get month() {
        return this._month;
    }
    set month(value) {
        this._month = value == null || value === '' ? null : Number(value);
        this.queueLoad();
    }

    @api
    get employeeName() {
        return this._employeeName;
    }
    set employeeName(value) {
        this._employeeName = value;
    }

    @api
    get employeeCompany() {
        return this._employeeCompany;
    }
    set employeeCompany(value) {
        this._employeeCompany = value;
    }

    get hasEmployeeName() {
        return Boolean(this._employeeName);
    }

    get hasEmployeeCompany() {
        return Boolean(this._employeeCompany);
    }

    get isMtdMode() {
        return this.mode === 'mtd';
    }

    get isYtdMode() {
        return this.mode === 'ytd';
    }

    get mtdChipClass() {
        return this.isMtdMode ? 'pace-chip pace-chip_active' : 'pace-chip';
    }

    get ytdChipClass() {
        return this.isYtdMode ? 'pace-chip pace-chip_active' : 'pace-chip';
    }

    get ytdEnabled() {
        return this.result?.ytd != null || (this.result?.brands ?? []).some((b) => b.ytd != null);
    }

    get ytdChipDisabled() {
        return !this.ytdEnabled;
    }

    get visibleBrandDefs() {
        const byKey = new Map((this.result?.brands ?? []).map((b) => [b.brandKey, b]));
        const withActivity = BRANDS.filter(
            (def) => def.key !== 'total' && this.brandHasActivity(byKey.get(def.key))
        );
        if (withActivity.length === 0) {
            return BRANDS.filter((def) => def.key === 'total' && byKey.has('total'));
        }
        // One brand only → skip Total; multiple → Total + active brands
        if (withActivity.length === 1) {
            return withActivity;
        }
        const total = BRANDS.find((def) => def.key === 'total');
        return total && byKey.has('total') ? [total, ...withActivity] : withActivity;
    }

    get brandTabs() {
        return this.visibleBrandDefs.map((b) => ({
            key: b.key,
            label: b.label,
            active: b.key === this.activeBrandKey,
            className: b.key === this.activeBrandKey ? 'brand-tab active' : 'brand-tab'
        }));
    }

    brandHasActivity(brand) {
        if (!brand) {
            return false;
        }
        const n = (v) => Number(v) || 0;
        const mtd = brand.mtd;
        if (mtd && (n(mtd.revenue) || n(mtd.target) || n(mtd.visits) || n(mtd.visitTarget))) {
            return true;
        }
        const corp = brand.mtdCorporate;
        if (
            corp &&
            (n(corp.revenue) || n(corp.target) || n(corp.visits) || n(corp.visitTarget))
        ) {
            return true;
        }
        const ytd = brand.ytd;
        if (ytd && (n(ytd.ytdRevenue) || n(ytd.ytdTarget) || n(ytd.fyTarget))) {
            return true;
        }
        const ytdCorp = brand.ytdCorporate;
        if (
            ytdCorp &&
            (n(ytdCorp.ytdRevenue) || n(ytdCorp.ytdTarget) || n(ytdCorp.fyTarget))
        ) {
            return true;
        }
        return false;
    }

    get showContent() {
        return Boolean(this.result?.workingDays || (this.result?.brands?.length ?? 0) > 0);
    }

    get workingDaysLabel() {
        const wd = this.result?.workingDays;
        if (!wd) {
            return '';
        }
        if (this.isYtdMode) {
            const ytd = wd.ytdWd ?? 0;
            const year = wd.yearWd ?? 0;
            const rem = wd.remainingYearWd;
            const pct =
                wd.ytdWdPercent != null ? ` (${this.formatPercent(wd.ytdWdPercent)} elapsed)` : '';
            const remPart = rem != null ? ` · ${rem} remaining` : '';
            return `Working Days ${ytd} of ${year}${pct}${remPart}`;
        }
        const mtd = wd.mtdWd ?? 0;
        const month = wd.monthWd ?? 0;
        const rem = wd.remainingWd;
        const pct = wd.mtdWdPercent != null ? ` (${this.formatPercent(wd.mtdWdPercent)} elapsed)` : '';
        const remPart = rem != null ? ` · ${rem} remaining` : '';
        return `Working Days ${mtd} of ${month}${pct}${remPart}`;
    }

    get activeBrand() {
        const brands = this.result?.brands ?? [];
        return (
            brands.find((b) => b.brandKey === this.activeBrandKey) ||
            brands.find((b) => b.brandKey === 'total') ||
            brands[0]
        );
    }

    get mtdMetricCards() {
        const mtd = this.activeBrand?.mtd;
        const mtdCorp = this.activeBrand?.mtdCorporate;
        if (!mtd && !mtdCorp) {
            return [];
        }
        const cards = [];
        if (mtd) {
            cards.push(
                this.buildMoneyMetricCard({
                    key: 'wi-rev',
                    label: 'Walk-in Revenue',
                    periodLabel: 'MTD',
                    metricLabel: 'Revenue',
                    channelLabel: 'Walk-in',
                    targetMetricLabel: 'Target',
                    pct: mtd.achPercent ?? 0,
                    actual: mtd.revenue,
                    target: mtd.target,
                    remaining: mtd.remainingRevenue
                }),
                this.buildCountMetricCard({
                    key: 'wi-vis',
                    label: 'Walk-in Visits',
                    periodLabel: 'MTD',
                    metricLabel: 'Visits',
                    channelLabel: 'Walk-in',
                    targetMetricLabel: 'Visit Target',
                    pct: mtd.visitAchPercent ?? 0,
                    actual: mtd.visits,
                    target: mtd.visitTarget,
                    remaining: mtd.remainingVisits
                })
            );
        }
        if (mtdCorp) {
            cards.push(
                this.buildMoneyMetricCard({
                    key: 'corp-rev',
                    label: 'Corporate Revenue',
                    periodLabel: 'MTD',
                    metricLabel: 'Revenue',
                    channelLabel: 'Corporate',
                    targetMetricLabel: 'Target',
                    pct: mtdCorp.achPercent ?? 0,
                    actual: mtdCorp.revenue,
                    target: mtdCorp.target,
                    remaining: mtdCorp.remainingRevenue
                }),
                this.buildCountMetricCard({
                    key: 'corp-vis',
                    label: 'Corporate Visits',
                    periodLabel: 'MTD',
                    metricLabel: 'Visits',
                    channelLabel: 'Corporate',
                    targetMetricLabel: 'Visit Target',
                    pct: mtdCorp.visitAchPercent ?? 0,
                    actual: mtdCorp.visits,
                    target: mtdCorp.visitTarget,
                    remaining: mtdCorp.remainingVisits
                })
            );
        }
        return cards;
    }

    get activeYtd() {
        return this.activeBrand?.ytd || this.result?.ytd;
    }

    get activeYtdCorporate() {
        return this.activeBrand?.ytdCorporate;
    }

    get ytdMetricCards() {
        const ytd = this.activeYtd;
        const ytdCorp = this.activeYtdCorporate;
        if (!ytd && !ytdCorp) {
            return [];
        }
        const cards = [];
        if (ytd) {
            cards.push(
                this.buildMoneyMetricCard({
                    key: 'wi-rev',
                    label: 'YTD Walk-in Revenue',
                    periodLabel: 'YTD',
                    metricLabel: 'Revenue',
                    channelLabel: 'Walk-in',
                    targetMetricLabel: 'Target',
                    pct: ytd.ytdAchPercent ?? 0,
                    actual: ytd.ytdRevenue,
                    target: ytd.ytdTarget,
                    remaining: ytd.ytdRemaining
                }),
                this.buildMoneyMetricCard({
                    key: 'wi-closing',
                    label: 'Expected Closing Walk-in',
                    periodLabel: 'Closing',
                    metricLabel: 'Closing',
                    channelLabel: 'Walk-in',
                    targetMetricLabel: 'FY Target',
                    pct: ytd.expectedClosingPercent ?? 0,
                    actual: ytd.expectedClosing,
                    target: ytd.fyTarget,
                    remaining: ytd.fyRemaining,
                    remainingLabel: 'FY Remaining'
                })
            );
        }
        if (ytdCorp) {
            cards.push(
                this.buildMoneyMetricCard({
                    key: 'corp-rev',
                    label: 'YTD Corporate Revenue',
                    periodLabel: 'YTD',
                    metricLabel: 'Revenue',
                    channelLabel: 'Corporate',
                    targetMetricLabel: 'Target',
                    pct: ytdCorp.ytdAchPercent ?? 0,
                    actual: ytdCorp.ytdRevenue,
                    target: ytdCorp.ytdTarget,
                    remaining: ytdCorp.ytdRemaining
                }),
                this.buildMoneyMetricCard({
                    key: 'corp-closing',
                    label: 'Expected Closing Corporate',
                    periodLabel: 'Closing',
                    metricLabel: 'Closing',
                    channelLabel: 'Corporate',
                    targetMetricLabel: 'FY Target',
                    pct: ytdCorp.expectedClosingPercent ?? 0,
                    actual: ytdCorp.expectedClosing,
                    target: ytdCorp.fyTarget,
                    remaining: ytdCorp.fyRemaining,
                    remainingLabel: 'FY Remaining'
                })
            );
        }
        return cards;
    }

    buildMoneyMetricCard({
        key,
        label,
        periodLabel,
        metricLabel,
        channelLabel,
        targetMetricLabel,
        pct,
        actual,
        target,
        remaining,
        remainingLabel
    }) {
        const clamped = Math.min(100, Math.max(0, pct ?? 0));
        const actualLabel = this.formatCurrencyAmount(actual);
        const targetLabel = this.formatCurrencyAmount(target);
        const remainingValue =
            remaining != null ? this.formatCurrencyAmount(remaining) : null;
        return {
            key,
            label,
            pctLabel: this.formatPercent(pct),
            barStyle: this.barStyle(pct),
            gapStyle: `width: ${Math.max(0, 100 - clamped)}%`,
            gapHitStyle: `left: ${clamped}%; width: ${Math.max(0, 100 - clamped)}%`,
            showGap: clamped < 100,
            periodLabel,
            metricLabel,
            channelLabel,
            targetMetricLabel: targetMetricLabel || 'Target',
            isCurrency: true,
            actualLabel,
            targetLabel,
            remainingLabel: remainingLabel || 'Remaining',
            remainingValue,
            showRemaining: remaining != null,
            remainingTooltip: remainingValue || 'EGP 0'
        };
    }

    buildCountMetricCard({
        key,
        label,
        periodLabel,
        metricLabel,
        channelLabel,
        targetMetricLabel,
        pct,
        actual,
        target,
        remaining
    }) {
        const clamped = Math.min(100, Math.max(0, pct ?? 0));
        const actualLabel = this.formatNumber(actual);
        const targetLabel = this.formatNumber(target);
        const remainingValue = remaining != null ? this.formatNumber(remaining) : null;
        return {
            key,
            label,
            pctLabel: this.formatPercent(pct),
            barStyle: this.barStyle(pct),
            gapStyle: `width: ${Math.max(0, 100 - clamped)}%`,
            gapHitStyle: `left: ${clamped}%; width: ${Math.max(0, 100 - clamped)}%`,
            showGap: clamped < 100,
            periodLabel,
            metricLabel,
            channelLabel,
            targetMetricLabel: targetMetricLabel || 'Visit Target',
            isCurrency: false,
            actualLabel,
            targetLabel,
            remainingLabel: 'Remaining',
            remainingValue,
            showRemaining: remaining != null,
            remainingTooltip: remainingValue || '0'
        };
    }

    get metricCards() {
        return this.isYtdMode ? this.ytdMetricCards : this.mtdMetricCards;
    }

    get showYtdEmpty() {
        return this.isYtdMode && !this.activeYtd;
    }

    get showCommissionStrip() {
        return this.isMtdMode && this.result?.commissionStrip != null;
    }

    get mtdCommissionLabel() {
        return this.formatCurrency(this.result?.commissionStrip?.mtdCommission);
    }

    get expectedFinalLabel() {
        const v = this.result?.commissionStrip?.expectedFinal;
        return v != null ? this.formatCurrency(v) : '';
    }

    get expectedFinalPayrollLine() {
        if (!this.expectedFinalLabel) {
            return '';
        }
        const payrollMonth = this.payrollMonthName;
        if (!payrollMonth) {
            return `Expected final ${this.expectedFinalLabel}`;
        }
        return `Expected final ${this.expectedFinalLabel} in ${payrollMonth}'s Payroll`;
    }

    get payrollMonthName() {
        if (!this.year || !this.month) {
            return null;
        }
        let payrollYear = Number(this.year);
        let payrollMonth = Number(this.month) + 1;
        if (payrollMonth > 12) {
            payrollMonth = 1;
            payrollYear += 1;
        }
        return new Intl.DateTimeFormat('en-US', { month: 'long' }).format(
            new Date(payrollYear, payrollMonth - 1, 1)
        );
    }

    get payrollNote() {
        return this.result?.commissionStrip?.payrollNote || '';
    }

    get scoreCommissionLine() {
        // ponytail: salary/score gated like parent Manage_Monthly_Salaries
        if (hasSalaryPermission !== true) {
            return '';
        }
        const c = this.result?.commissionStrip;
        if (!c || (c.score == null && c.scoreCommission == null)) {
            return '';
        }
        const parts = [];
        if (c.score != null) {
            parts.push(`Score ${this.formatNumber(c.score)}`);
        }
        if (c.salaryPercent != null) {
            parts.push(`${this.formatPercent(c.salaryPercent)} of salary`);
        }
        if (c.scoreCommission != null) {
            parts.push(this.formatCurrency(c.scoreCommission));
        }
        return parts.join(' · ');
    }

    get paceRatio() {
        const pct = this.result?.workingDays?.mtdWdPercent;
        return pct != null && pct > 0 ? pct / 100 : 1;
    }

    get showAccountTable() {
        return (this.result?.accountRows?.length ?? 0) > 0;
    }

    get achPercentColumnLabel() {
        return this.isYtdMode ? 'YTD Ach%' : 'MTD Ach%';
    }

    get revenueColumnLabel() {
        return this.isYtdMode ? 'YTD Revenue' : 'MTD Revenue';
    }

    get targetColumnLabel() {
        return this.isYtdMode ? 'YTD Target' : 'MTD Target';
    }

    get visitsColumnLabel() {
        return this.isYtdMode ? 'YTD Visits' : 'MTD Visits';
    }

    get visitTargetColumnLabel() {
        return this.isYtdMode ? 'YTD Visit Target' : 'MTD Visit Target';
    }

    get visitAchColumnLabel() {
        return this.isYtdMode ? 'YTD Visits Ach%' : 'MTD Visits Ach%';
    }

    get achSortHeaderClass() {
        return this.accountSortHeaderClass('achPercent');
    }

    get visitAchSortHeaderClass() {
        return this.accountSortHeaderClass('visitAchPercent');
    }

    get accountTableRows() {
        const raw = this.result?.accountRows ?? [];
        const brandKey = this.activeBrandKey;
        const ratio = this.isMtdMode ? this.paceRatio : 1;
        const rows = raw.map((r, index) => {
            const metrics = r[brandKey] || r.total || {};
            const revenue = metrics.revenue ?? 0;
            const target = metrics.target ?? 0;
            const visits = metrics.visits ?? 0;
            const visitTarget = metrics.visitTarget ?? 0;
            const mtdTarget = ratio > 0 ? target * ratio : target;
            const mtdVisitTarget = ratio > 0 ? visitTarget * ratio : visitTarget;
            const achPercent = this.achievementPercent(revenue, mtdTarget);
            const visitAchPercent = this.achievementPercent(visits, mtdVisitTarget);
            const extId = r.accountExtId || '—';
            const region = r.accountRegion;
            const accountExtIdLabel =
                region && extId !== '—' ? `${extId} · ${region}` : extId;
            return {
                key: r.autrId || `${r.accountExtId || 'row'}-${index}`,
                employeeName: r.employeeName || '—',
                profileName: r.profileName || '—',
                accountExtId: accountExtIdLabel,
                accountName: r.accountName || '—',
                specialty: r.specialty || '—',
                category: r.category || '—',
                revenueLabel: this.formatCurrency(revenue),
                targetLabel: this.formatCurrency(mtdTarget),
                achPercent,
                achPercentLabel: this.formatPercent(achPercent),
                achClass: this.revAchClass(achPercent),
                visitsLabel: this.formatNumber(visits),
                visitTargetLabel: this.formatNumber(mtdVisitTarget),
                visitAchPercent,
                visitAchPercentLabel: this.formatPercent(visitAchPercent),
                visitAchClass: this.visitAchClass(visitAchPercent),
                testPerVisitLabel:
                    metrics.testPerVisit != null
                        ? this.formatDecimal(metrics.testPerVisit)
                        : '—'
            };
        });
        return this.sortAccountRows(rows);
    }

    handleModeChip(event) {
        const next = event.currentTarget.dataset.mode;
        if (next === 'ytd' && !this.ytdEnabled) {
            return;
        }
        this.mode = next;
    }

    handleBrandTab(event) {
        this.activeBrandKey = event.currentTarget.dataset.key;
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

    sortAccountRows(rows) {
        const key = this.accountSortKey;
        const dir = this.accountSortDir === 'asc' ? 1 : -1;
        return [...rows].sort((a, b) => {
            const av = a[key] ?? 0;
            const bv = b[key] ?? 0;
            if (av === bv) {
                return (a.accountName || '').localeCompare(b.accountName || '');
            }
            return av > bv ? dir : -dir;
        });
    }

    achievementPercent(actual, target) {
        if (target == null || target === 0) {
            return 0;
        }
        return (actual / target) * 100;
    }

    revAchClass(pct) {
        return pct < REV_ACH_THRESHOLD ? 'autr-ach autr-ach_bad' : 'autr-ach autr-ach_good';
    }

    visitAchClass(pct) {
        return pct < VISIT_ACH_THRESHOLD ? 'autr-ach autr-ach_bad' : 'autr-ach autr-ach_good';
    }

    formatDecimal(value) {
        if (value == null) {
            return '0';
        }
        return new Intl.NumberFormat(undefined, {
            maximumFractionDigits: 2,
            minimumFractionDigits: 0
        }).format(value);
    }

    queueLoad() {
        if (!this._userId || !this._year || !this._month) {
            return;
        }
        this.loadDetail();
    }

    async loadDetail() {
        const seq = ++this._loadSeq;
        this.isLoading = true;
        this.errorMessage = null;
        try {
            const data = await getMtdYtdDetail({
                year: this._year,
                month: this._month,
                userId: this._userId
            });
            if (seq !== this._loadSeq) {
                return;
            }
            this.result = data;
            this.syncActiveBrand();
            if (this.mode === 'ytd' && !this.ytdEnabled) {
                this.mode = 'mtd';
            }
        } catch (error) {
            if (seq !== this._loadSeq) {
                return;
            }
            this.result = null;
            this.errorMessage = this.reduceError(error);
        } finally {
            if (seq === this._loadSeq) {
                this.isLoading = false;
            }
        }
    }

    syncActiveBrand() {
        const keys = this.visibleBrandDefs.map((b) => b.key);
        if (!keys.length) {
            return;
        }
        if (!keys.includes(this.activeBrandKey)) {
            this.activeBrandKey = keys.includes('total') ? 'total' : keys[0];
        }
    }

    barStyle(percent) {
        return `width: ${Math.min(100, Math.max(0, percent || 0))}%`;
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

    formatCurrencyAmount(value) {
        return this.formatCurrency(value);
    }

    reduceError(error) {
        if (Array.isArray(error?.body)) {
            return error.body.map((e) => e.message).join(', ');
        }
        return error?.body?.message || error?.message || 'Unable to load MTD/YTD detail.';
    }
}

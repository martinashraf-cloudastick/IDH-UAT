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

    get sectionTitle() {
        const name = this._employeeName ? ` · ${this._employeeName}` : '';
        return `MTD / YTD${name}`;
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

    get brandTabs() {
        return BRANDS.map((b) => ({
            key: b.key,
            label: b.label,
            active: b.key === this.activeBrandKey,
            className: b.key === this.activeBrandKey ? 'brand-tab active' : 'brand-tab'
        }));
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
            return `WD ${ytd} of ${year}${pct}${remPart}`;
        }
        const mtd = wd.mtdWd ?? 0;
        const month = wd.monthWd ?? 0;
        const rem = wd.remainingWd;
        const pct = wd.mtdWdPercent != null ? ` (${this.formatPercent(wd.mtdWdPercent)} elapsed)` : '';
        const remPart = rem != null ? ` · ${rem} remaining` : '';
        return `WD ${mtd} of ${month}${pct}${remPart}`;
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
        if (!mtd) {
            return [];
        }
        const revPct = mtd.achPercent ?? 0;
        const visPct = mtd.visitAchPercent ?? 0;
        return [
            {
                key: 'rev',
                label: 'Revenue',
                pctLabel: this.formatPercent(revPct),
                barStyle: this.barStyle(revPct),
                primaryLabel: 'MTD',
                primaryLine: `${this.formatCurrency(mtd.revenue)} / ${this.formatCurrency(mtd.target)}`,
                secondaryLabel: 'Remaining',
                secondaryLine:
                    mtd.remainingRevenue != null
                        ? this.formatCurrency(mtd.remainingRevenue)
                        : null
            },
            {
                key: 'vis',
                label: 'Visits',
                pctLabel: this.formatPercent(visPct),
                barStyle: this.barStyle(visPct),
                primaryLabel: 'MTD',
                primaryLine: `${this.formatNumber(mtd.visits)} / ${this.formatNumber(mtd.visitTarget)}`,
                secondaryLabel: 'Remaining',
                secondaryLine:
                    mtd.remainingVisits != null ? this.formatNumber(mtd.remainingVisits) : null
            }
        ];
    }

    get activeYtd() {
        return this.activeBrand?.ytd || this.result?.ytd;
    }

    get ytdMetricCards() {
        const ytd = this.activeYtd;
        if (!ytd) {
            return [];
        }
        const achPct = ytd.ytdAchPercent ?? 0;
        const closePct = ytd.expectedClosingPercent ?? 0;
        return [
            {
                key: 'rev',
                label: 'YTD Revenue',
                pctLabel: this.formatPercent(achPct),
                barStyle: this.barStyle(achPct),
                primaryLabel: 'YTD',
                primaryLine: `${this.formatCurrency(ytd.ytdRevenue)} / ${this.formatCurrency(ytd.ytdTarget)}`,
                secondaryLabel: 'Remaining',
                secondaryLine:
                    ytd.ytdRemaining != null ? this.formatCurrency(ytd.ytdRemaining) : null
            },
            {
                key: 'closing',
                label: 'Expected Closing',
                pctLabel: this.formatPercent(closePct),
                barStyle: this.barStyle(closePct),
                primaryLabel: 'Closing',
                primaryLine: `${this.formatCurrency(ytd.expectedClosing)} / ${this.formatCurrency(ytd.fyTarget)}`,
                secondaryLabel: 'FY Remaining',
                secondaryLine:
                    ytd.fyRemaining != null ? this.formatCurrency(ytd.fyRemaining) : null
            }
        ];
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
            return {
                key: r.autrId || `${r.accountExtId || 'row'}-${index}`,
                employeeName: r.employeeName || '—',
                profileName: r.profileName || '—',
                accountExtId: r.accountExtId || '—',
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
        const keys = (this.result?.brands ?? []).map((b) => b.brandKey);
        if (keys.length && !keys.includes(this.activeBrandKey)) {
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

    reduceError(error) {
        if (Array.isArray(error?.body)) {
            return error.body.map((e) => e.message).join(', ');
        }
        return error?.body?.message || error?.message || 'Unable to load MTD/YTD detail.';
    }
}

import { LightningElement, wire } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import getFilterOptions from '@salesforce/apex/CustomerPerformanceController.getFilterOptions';
import getReportChunk from '@salesforce/apex/CustomerPerformanceController.getReportChunk';
import getReportDetails from '@salesforce/apex/CustomerPerformanceController.getReportDetails';
import { buildAuExportWorkbook } from 'c/auExcel';
import { loadThemePreference, saveThemePreference, THEME_DARK, THEME_LIGHT } from 'c/paceThemeUtil';
import {
    METRIC_GROUPS,
    METRIC_PARTS,
    TEXT_COLUMNS,
    REP_VISIT_COLUMNS,
    groupByCleanRegion,
    totalsOf,
    sortGroups,
    isTextSortKey,
    metricCells,
    visitCells,
    formatValue,
    formatPercent,
    formatRatio,
    achievementTone,
    exportHeaders,
    exportRow,
    emptyMetrics,
    addMetrics,
    monthsBetween,
    chunk
} from './customerPerformanceRows';

const PAGE_SIZE = 100;
const ALL_PEOPLE = '';
const ALL = '';
const DEFAULT_CHUNK_MONTHS = 3;

/** Account filters under "More filters": request field, label, options property. */
const MORE_FILTERS = [
    { name: 'region', label: 'Region', options: 'regionOptions' },
    { name: 'area', label: 'Area', options: 'areaOptions' },
    { name: 'category', label: 'Category', options: 'categoryOptions' },
    { name: 'specialtyId', label: 'Specialty name', options: 'specialtyOptions' },
    { name: 'accountClass', label: 'Class', options: 'classOptions' },
    { name: 'mokhtabarClass', label: 'Mokhtabar class', options: 'mokhtabarClassOptions' },
    { name: 'borgClass', label: 'Borg class', options: 'borgClassOptions' },
    { name: 'borgScanClass', label: 'Borg Scan class', options: 'borgScanClassOptions' },
    { name: 'mokhtabarListed', label: 'Mokhtabar listed', options: 'listedOptions' },
    { name: 'borgListed', label: 'Borg listed', options: 'listedOptions' },
    { name: 'borgScanListed', label: 'BorgScan listed', options: 'listedOptions' }
];

/** Text columns after Clean Region and Account Description, rendered from a loop. */
const DETAIL_TEXT_KEYS = TEXT_COLUMNS.map((c) => c.key).filter(
    (k) => k !== 'cleanRegion' && k !== 'accountName'
);

export default class CustomerPerformanceReport extends LightningElement {
    theme = loadThemePreference();

    // Filters (null, not undefined, so the options wire runs on load and returns the defaults)
    fromMonth = null;
    toMonth = null;
    customerType = 'ALL';
    company = 'ALL';
    accountType = ALL;
    amUserId = ALL_PEOPLE;
    pmUserId = ALL_PEOPLE;
    region = ALL;
    area = ALL;
    category = ALL;
    specialtyId = ALL;
    accountClass = ALL;
    mokhtabarClass = ALL;
    borgClass = ALL;
    borgScanClass = ALL;
    mokhtabarListed = ALL;
    borgListed = ALL;
    borgScanListed = ALL;
    showMoreFilters = false;

    // Option data
    monthOptions = [];
    customerTypeOptions = [];
    companyOptions = [];
    accountTypeOptions = [];
    amOptions = [];
    pmOptions = [];
    regionOptions = [];
    rawAreaOptions = [];
    categoryOptions = [];
    specialtyOptions = [];
    classOptions = [];
    mokhtabarClassOptions = [];
    borgClassOptions = [];
    borgScanClassOptions = [];
    listedOptions = [];
    fullAccess = true;
    optionsError;

    // Pickers
    openPicker = null;
    pickerSearch = '';

    chunkMonths = DEFAULT_CHUNK_MONTHS;
    maxRangeMonths = 12;

    // Report state
    isLoading = false;
    progressLabel = '';
    errorMessage;
    report;
    groups = [];
    searchTerm = '';
    sortKey = 'revActual';
    sortDir = 'desc';
    visibleCount = PAGE_SIZE;
    expanded = {};

    _requestSeq = 0;
    _initialised = false;
    _outsideClickHandler;

    // ------------------------------------------------------------ lifecycle

    connectedCallback() {
        this._outsideClickHandler = () => {
            if (this.openPicker) {
                this.openPicker = null;
            }
        };
        document.addEventListener('click', this._outsideClickHandler);
    }

    disconnectedCallback() {
        document.removeEventListener('click', this._outsideClickHandler);
    }

    @wire(getFilterOptions, { fromMonth: '$fromMonth', toMonth: '$toMonth' })
    wiredOptions({ data, error }) {
        if (error) {
            this.optionsError = this.reduceError(error);
            return;
        }
        if (!data) {
            return;
        }
        this.optionsError = undefined;
        this.monthOptions = data.monthOptions || [];
        this.customerTypeOptions = data.customerTypeOptions || [];
        this.companyOptions = data.companyOptions || [];
        this.accountTypeOptions = data.accountTypeOptions || [];
        this.amOptions = data.amOptions || [];
        this.pmOptions = data.pmOptions || [];
        this.regionOptions = data.regionOptions || [];
        this.rawAreaOptions = data.areaOptions || [];
        this.categoryOptions = data.categoryOptions || [];
        this.specialtyOptions = data.specialtyOptions || [];
        this.classOptions = data.classOptions || [];
        this.mokhtabarClassOptions = data.mokhtabarClassOptions || [];
        this.borgClassOptions = data.borgClassOptions || [];
        this.borgScanClassOptions = data.borgScanClassOptions || [];
        this.listedOptions = data.listedOptions || [];
        this.fullAccess = data.fullAccess !== false;
        this.chunkMonths = data.chunkMonths || DEFAULT_CHUNK_MONTHS;
        this.maxRangeMonths = data.maxRangeMonths || 12;

        if (!this._initialised) {
            this._initialised = true;
            this.fromMonth = data.defaultFromMonth;
            this.toMonth = data.defaultToMonth;
            this.customerType = data.defaultCustomerType || 'ALL';
            this.runReport();
            return;
        }
        // A person picked for an earlier period may have no AUTR in the new one.
        let cleared = false;
        if (this.amUserId && !this.amOptions.some((o) => o.value === this.amUserId)) {
            this.amUserId = ALL_PEOPLE;
            cleared = true;
        }
        if (this.pmUserId && !this.pmOptions.some((o) => o.value === this.pmUserId)) {
            this.pmUserId = ALL_PEOPLE;
            cleared = true;
        }
        if (cleared) {
            this.runReport();
        }
    }

    // ------------------------------------------------------------ data

    buildRequest() {
        const blankToNull = (v) => (v === undefined || v === null || v === '' ? null : v);
        const request = {
            fromMonth: this.fromMonth,
            toMonth: this.toMonth,
            customerType: this.customerType,
            company: this.company,
            accountType: blankToNull(this.accountType),
            amUserId: blankToNull(this.amUserId),
            pmUserId: blankToNull(this.pmUserId)
        };
        for (const f of MORE_FILTERS) {
            request[f.name] = blankToNull(this[f.name]);
        }
        return request;
    }

    async runReport() {
        if (!this.fromMonth || !this.toMonth) {
            return;
        }
        const seq = ++this._requestSeq;
        const months = monthsBetween(this.fromMonth, this.toMonth);
        if (months.length === 0) {
            this.errorMessage = 'From month must be on or before To month.';
            this.report = undefined;
            this.groups = [];
            return;
        }
        if (months.length > this.maxRangeMonths) {
            this.errorMessage = `Select a range of ${this.maxRangeMonths} months or fewer.`;
            this.report = undefined;
            this.groups = [];
            return;
        }
        const request = this.buildRequest();
        this.isLoading = true;
        this.errorMessage = undefined;
        try {
            // A year-to-date window is more ATR rows than one Apex call may read, so the
            // range is fetched in blocks of months and summed per account here.
            const blocks = chunk(months, this.chunkMonths);
            const merged = new Map();
            let done = 0;
            this.progressLabel = `Loading ${blocks.length > 1 ? `1 of ${blocks.length}` : ''}`.trim();
            const results = await Promise.all(
                blocks.map((block) =>
                    getReportChunk({ request, months: block }).then((rows) => {
                        done += 1;
                        if (seq === this._requestSeq && blocks.length > 1) {
                            this.progressLabel = `Loading ${Math.min(done + 1, blocks.length)} of ${blocks.length}`;
                        }
                        return rows;
                    })
                )
            );
            if (seq !== this._requestSeq) {
                return;
            }
            for (const rows of results) {
                for (const r of rows || []) {
                    let entry = merged.get(r.accountId);
                    if (!entry) {
                        entry = { current: emptyMetrics(), lastYear: emptyMetrics() };
                        merged.set(r.accountId, entry);
                    }
                    addMetrics(entry.current, r.current);
                    addMetrics(entry.lastYear, r.lastYear);
                }
            }
            this.progressLabel = 'Loading account details';
            const details = await getReportDetails({ request, accountIds: [...merged.keys()] });
            if (seq !== this._requestSeq) {
                return;
            }
            const rows = (details?.rows || []).map((d) => ({
                ...d,
                current: merged.get(d.accountId)?.current,
                lastYear: merged.get(d.accountId)?.lastYear
            }));
            this.report = { ...details, rows };
            this.groups = groupByCleanRegion(rows);
            this.expanded = {};
            this.visibleCount = PAGE_SIZE;
        } catch (e) {
            if (seq !== this._requestSeq) {
                return;
            }
            this.report = undefined;
            this.groups = [];
            this.errorMessage = this.reduceError(e);
        } finally {
            if (seq === this._requestSeq) {
                this.isLoading = false;
            }
        }
    }

    // ------------------------------------------------------------ filter handlers

    handleFromChange(event) {
        this.fromMonth = event.detail.value;
        if (this.toMonth && this.fromMonth > this.toMonth) {
            this.toMonth = this.fromMonth;
        }
        this.runReport();
    }

    handleToChange(event) {
        this.toMonth = event.detail.value;
        if (this.fromMonth && this.fromMonth > this.toMonth) {
            this.fromMonth = this.toMonth;
        }
        this.runReport();
    }

    /** Every single-value combobox filter: data-filter names the property. */
    handleFilterChange(event) {
        const name = event.target.dataset.filter;
        this[name] = event.detail.value;
        if (name === 'region' && this.area && !this.areaOptions.some((o) => o.value === this.area)) {
            this.area = ALL;
        }
        this.runReport();
    }

    handleToggleMoreFilters() {
        this.showMoreFilters = !this.showMoreFilters;
    }

    handleClearFilters() {
        this.company = 'ALL';
        this.accountType = ALL;
        this.amUserId = ALL_PEOPLE;
        this.pmUserId = ALL_PEOPLE;
        for (const f of MORE_FILTERS) {
            this[f.name] = ALL;
        }
        this.runReport();
    }

    handleRefresh() {
        this.runReport();
    }

    // lightning-input fires "change" on every keystroke, with the text in event.detail.value.
    handleSearchChange(event) {
        this.searchTerm = event.detail.value || '';
        this.visibleCount = PAGE_SIZE;
    }

    handleShowMore() {
        this.visibleCount += PAGE_SIZE;
    }

    handleThemeToggle() {
        this.theme = this.theme === THEME_DARK ? THEME_LIGHT : THEME_DARK;
        saveThemePreference(this.theme);
    }

    // ------------------------------------------------------------ filter view models

    withAll(options, allLabel = 'All') {
        return [{ value: ALL, label: allLabel }, ...(options || []).map((o) => ({ value: o.value, label: o.label }))];
    }

    get accountTypeComboOptions() {
        return this.accountTypeOptions.map((o) => ({ value: o.value || ALL, label: o.label }));
    }

    /** Areas of the selected Region, or every Area (once) when no Region is selected. */
    get areaOptions() {
        const seen = new Set();
        const out = [];
        for (const o of this.rawAreaOptions) {
            if (this.region && o.subLabel !== this.region) {
                continue;
            }
            if (!seen.has(o.value)) {
                seen.add(o.value);
                out.push(o);
            }
        }
        return out;
    }

    get moreFilters() {
        return MORE_FILTERS.map((f) => {
            const source = f.options === 'listedOptions' ? this.listedOptions : this[f.options];
            const options =
                f.options === 'listedOptions'
                    ? (source || []).map((o) => ({ value: o.value || ALL, label: o.label }))
                    : this.withAll(source);
            return { ...f, value: this[f.name] || ALL, comboOptions: options };
        });
    }

    get activeMoreFilterCount() {
        return MORE_FILTERS.filter((f) => this[f.name]).length;
    }

    get moreFiltersLabel() {
        const count = this.activeMoreFilterCount;
        const base = this.showMoreFilters ? 'Hide filters' : 'More filters';
        return count ? `${base} (${count})` : base;
    }

    get moreFiltersIcon() {
        return this.showMoreFilters ? 'utility:chevronup' : 'utility:filterList';
    }

    get hasActiveFilters() {
        return (
            this.company !== 'ALL' ||
            Boolean(this.accountType) ||
            Boolean(this.amUserId) ||
            Boolean(this.pmUserId) ||
            this.activeMoreFilterCount > 0
        );
    }

    get isClearDisabled() {
        return this.isLoading || !this.hasActiveFilters;
    }

    // ------------------------------------------------------------ people pickers

    get amPicker() {
        return this.buildPicker('am', 'AM', this.amOptions, this.amUserId);
    }

    get pmPicker() {
        return this.buildPicker('pm', 'PM', this.pmOptions, this.pmUserId);
    }

    buildPicker(side, label, options, selected) {
        const isOpen = this.openPicker === side;
        const term = isOpen ? this.pickerSearch.trim().toLowerCase() : '';
        const items = [{ value: ALL_PEOPLE, label: `All ${label}s`, subLabel: '' }, ...options]
            .filter((o) => !term || o.value === ALL_PEOPLE || (o.label || '').toLowerCase().includes(term))
            .map((o) => ({
                ...o,
                itemClass:
                    o.value === selected ? 'cp-picker__item cp-picker__item_selected' : 'cp-picker__item'
            }));
        const current = options.find((o) => o.value === selected);
        return {
            side,
            label,
            isOpen,
            ariaExpanded: String(isOpen),
            items,
            hasItems: items.length > 0,
            valueLabel: current ? current.label : `All ${label}s`,
            disabled: options.length === 0
        };
    }

    stopPropagation(event) {
        event.stopPropagation();
    }

    togglePicker(event) {
        event.stopPropagation();
        const side = event.currentTarget.dataset.side;
        this.pickerSearch = '';
        this.openPicker = this.openPicker === side ? null : side;
        if (this.openPicker) {
            // Focus the search box once the menu renders.
            Promise.resolve().then(() => {
                const input = this.template.querySelector(`input[data-side="${side}"]`);
                if (input) {
                    input.focus();
                }
            });
        }
    }

    handlePickerSearch(event) {
        this.pickerSearch = event.target.value || '';
    }

    handlePickerSelect(event) {
        event.stopPropagation();
        const { side, value } = event.currentTarget.dataset;
        if (side === 'am') {
            this.amUserId = value;
        } else {
            this.pmUserId = value;
        }
        this.openPicker = null;
        this.runReport();
    }

    // ------------------------------------------------------------ table

    get metricGroups() {
        return METRIC_GROUPS.map((g) => ({ key: g.key, label: g.label, colspan: METRIC_PARTS.length }));
    }

    get repVisitColspan() {
        return REP_VISIT_COLUMNS.length;
    }

    get headerTextColumns() {
        return [...TEXT_COLUMNS, { key: 'reps', label: 'Reps' }].map((c) => ({
            ...c,
            ...this.sortState(c.key, c.key === 'reps')
        }));
    }

    get headerSubColumns() {
        const cols = REP_VISIT_COLUMNS.map((c, i) => {
            const state = this.sortState(c.key, true);
            if (i === 0) {
                state.thClass += ' cp-th_group-start';
            }
            return { key: c.key, label: c.label, ...state };
        });
        for (const g of METRIC_GROUPS) {
            for (const p of METRIC_PARTS) {
                const key = `${g.key}${p.key}`;
                const state = this.sortState(key, true);
                if (p.key === 'Actual') {
                    state.thClass += ' cp-th_group-start';
                }
                cols.push({ key, label: p.label, ...state });
            }
        }
        return cols;
    }

    sortState(key, numeric) {
        const active = this.sortKey === key;
        let thClass = numeric ? 'cp-th cp-th_num' : 'cp-th';
        if (active) {
            thClass += ` cp-th_sorted cp-th_sorted-${this.sortDir}`;
        }
        return {
            thClass,
            ariaSort: active ? (this.sortDir === 'asc' ? 'ascending' : 'descending') : 'none',
            btnClass: numeric ? 'cp-sort-btn' : 'cp-sort-btn cp-sort-btn_left'
        };
    }

    handleSort(event) {
        const key = event.currentTarget.dataset.key;
        if (this.sortKey === key) {
            this.sortDir = this.sortDir === 'asc' ? 'desc' : 'asc';
        } else {
            this.sortKey = key;
            this.sortDir = isTextSortKey(key) ? 'asc' : 'desc';
        }
    }

    handleToggleGroup(event) {
        const key = event.currentTarget.dataset.key;
        this.expanded = { ...this.expanded, [key]: !this.expanded[key] };
    }

    get filteredGroups() {
        const term = this.searchTerm.trim().toLowerCase();
        const base = term
            ? this.groups.filter(
                  (g) => g.searchText.includes(term) || g.children.some((c) => c.accountName.toLowerCase().includes(term))
              )
            : this.groups;
        return sortGroups(base, this.sortKey, this.sortDir);
    }

    get bodyRows() {
        const rows = [];
        for (const g of this.filteredGroups.slice(0, this.visibleCount)) {
            const isExpanded = Boolean(this.expanded[g.key]);
            rows.push({
                ...this.displayRow(g),
                rowClass: g.multi ? 'cp-tr cp-tr_group' : 'cp-tr',
                isGroup: g.multi,
                expandIcon: isExpanded ? 'utility:dash' : 'utility:add',
                expandLabel: `${isExpanded ? 'Collapse' : 'Expand'} ${g.accountCount} accounts in ${g.cleanRegion}`,
                ariaExpanded: String(isExpanded),
                accountCountLabel: `${g.accountCount} accounts`
            });
            if (g.multi && isExpanded) {
                for (const child of g.children) {
                    rows.push({
                        ...this.displayRow(child),
                        rowClass: 'cp-tr cp-tr_child',
                        isGroup: false
                    });
                }
            }
        }
        return rows;
    }

    displayRow(entity) {
        return {
            key: entity.key,
            groupKey: entity.key,
            cleanRegion: entity.cleanRegion,
            accountName: entity.accountName,
            textCells: DETAIL_TEXT_KEYS.map((k) => ({ key: k, value: entity[k] })),
            repsLabel: entity.repsLabel,
            visitCells: visitCells(entity),
            cells: metricCells(entity)
        };
    }

    get hasRows() {
        return this.groups.length > 0;
    }

    get hasVisibleRows() {
        return this.filteredGroups.length > 0;
    }

    get showEmpty() {
        return !this.isLoading && !this.errorMessage && this.report && !this.hasRows;
    }

    get showNoMatches() {
        return this.hasRows && !this.hasVisibleRows;
    }

    get hasMore() {
        return this.filteredGroups.length > this.visibleCount;
    }

    get showingLabel() {
        const total = this.filteredGroups.length;
        const shown = Math.min(total, this.visibleCount);
        return `Showing ${shown} of ${total} customers`;
    }

    // ------------------------------------------------------------ KPIs & meta

    get kpis() {
        if (!this.hasRows) {
            return [];
        }
        const t = totalsOf(this.groups);
        return METRIC_GROUPS.map((g) => {
            const gap = t[`${g.key}Gap`];
            const growth = t[`${g.key}Growth`];
            const ach = t[`${g.key}Ach`];
            return {
                key: g.key,
                label: g.label,
                actual: formatValue(t[`${g.key}Actual`], g.currency),
                target: formatValue(t[`${g.key}Target`], g.currency),
                achievement: formatRatio(ach),
                achievementClass: `cp-kpi__stat-value ${achievementTone(ach)}`.trim(),
                gap: formatValue(gap, g.currency),
                gapClass: gap > 0 ? 'cp-kpi__stat-value cp-bad' : 'cp-kpi__stat-value cp-good',
                ly: formatValue(t[`${g.key}Ly`], g.currency),
                growth: formatPercent(growth),
                growthClass:
                    growth == null
                        ? 'cp-kpi__growth'
                        : `cp-kpi__growth ${growth >= 0 ? 'cp-good' : 'cp-bad'}`
            };
        });
    }

    get visitKpi() {
        if (!this.hasRows) {
            return null;
        }
        const t = totalsOf(this.groups);
        return {
            total: formatValue(t.visitsTotal, false),
            completed: formatValue(t.visitsCompleted, false),
            callRate: formatRatio(t.callRate)
        };
    }

    get customerCountLabel() {
        const regions = this.groups.length;
        const accounts = this.report?.rows?.length || 0;
        return `${regions} customers · ${accounts} accounts`;
    }

    get periodChip() {
        return this.report ? `${this.report.periodLabel} vs ${this.report.lastYearPeriodLabel}` : '';
    }

    get filterChips() {
        return (this.report?.filterLabels || []).map((label, i) => ({ key: `f${i}`, label }));
    }

    get showCompanyChip() {
        return this.report && this.company !== 'ALL';
    }

    get accessChip() {
        return this.fullAccess ? '' : 'Your accounts only';
    }

    // ------------------------------------------------------------ theme

    get rootClass() {
        return this.theme === THEME_DARK ? 'cp-root cp-root_dark' : 'cp-root';
    }

    get themeToggleLabel() {
        return this.theme === THEME_DARK ? 'Dark' : 'Light';
    }

    get themeAriaChecked() {
        return String(this.theme === THEME_DARK);
    }

    // ------------------------------------------------------------ export

    get isExportDisabled() {
        return this.isLoading || !this.hasVisibleRows;
    }

    handleExport() {
        try {
            const headers = ['Level', ...exportHeaders()];
            const data = [];
            for (const g of this.filteredGroups) {
                data.push(['Customer', ...exportRow(g)]);
                if (g.multi) {
                    for (const child of g.children) {
                        data.push(['Account', ...exportRow({ ...child, accountCount: 1 })]);
                    }
                }
            }
            const bytes = buildAuExportWorkbook('Customer Performance', headers, data);
            this.downloadFile(bytes, `Customer_Performance_${this.fromMonth}_to_${this.toMonth}.xlsx`);
        } catch (e) {
            this.dispatchEvent(
                new ShowToastEvent({ title: 'Export failed', message: this.reduceError(e), variant: 'error' })
            );
        }
    }

    /**
     * Lightning Web Security rejects Blobs typed as xlsx, so the file goes out as
     * application/octet-stream through an anchor that lives in the template (same as AU Bulk Manager).
     */
    downloadFile(bytes, filename) {
        const link = this.template.querySelector('a.cp-download');
        if (!link) {
            throw new Error('Download is not available in this view.');
        }
        const url = URL.createObjectURL(new Blob([bytes], { type: 'application/octet-stream' }));
        link.href = url;
        link.setAttribute('download', filename);
        link.click();
        // eslint-disable-next-line @lwc/lwc/no-async-operation
        window.setTimeout(() => {
            link.removeAttribute('download');
            link.removeAttribute('href');
            URL.revokeObjectURL(url);
        }, 3000);
    }

    // ------------------------------------------------------------ utils

    reduceError(error) {
        if (!error) {
            return 'Unknown error';
        }
        if (Array.isArray(error.body)) {
            return error.body.map((e) => e.message).join(', ');
        }
        return error.body?.message || error.message || String(error);
    }
}
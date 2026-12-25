import { LightningElement, track } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import getCascadeOptions from '@salesforce/apex/GiftsRoiReportController.getCascadeOptions';
import getFilterOptions from '@salesforce/apex/GiftsRoiReportController.getFilterOptions';
import getReport from '@salesforce/apex/GiftsRoiReportController.getReport';
import getAccountFilterOptions from '@salesforce/apex/GiftsRoiReportController.getAccountFilterOptions';
import {
  buildExportFilename,
  buildGiftsRoiWorkbook,
  downloadWorkbook
} from './giftsRoiReportExport';

export default class GiftsRoiReport extends LightningElement {
  @track monthOptions = [];
  @track categoryOptions = [];
  @track voucherNameOptions = [];
  @track valueBandOptions = [];
  @track companyOptions = [];
  @track revenueTypeOptions = [];
  @track accountOptions = [];
  @track chartDots = [];
  @track chartLabels = [];
  chartLinePath = '';

  selectedMonth;
  selectedCategory = 'VOUCHER';
  selectedVoucherName;
  selectedValueBand;
  selectedCompany = '';
  selectedRevenueType = 'ALL';
  selectedAccountId = '';
  selectedAccountOption = null;
  selectedRegion = '';
  accountSearchTerm = '';
  isAccountMenuOpen = false;
  accountSearchTimeout;

  canViewTeam = false;
  showVoucherName = false;
  showValueBand = false;
  isLoading = false;
  isExporting = false;
  hasReport = false;
  hasChartData = false;
  exportSnapshot = null;

  accountCount = 0;
  costDisplay = '—';
  avgBeforeDisplay = '—';
  avgAfterDisplay = '—';
  growthDisplay = '—';
  avgAfterLyDisplay = '—';
  growthLyDisplay = '—';
  selectedMonthLabel = '';
  categoryLabel = '';
  growthPositive = false;
  growthLyPositive = false;

  _boundCloseAccountMenu;

  connectedCallback() {
    this._boundCloseAccountMenu = this.handleCloseAccountMenu.bind(this);
    this.loadFilters();
  }

  disconnectedCallback() {
    document.removeEventListener('click', this._boundCloseAccountMenu);
    window.clearTimeout(this.accountSearchTimeout);
  }

  get companySelectOptions() {
    return [{ label: 'All companies', value: '' }, ...(this.companyOptions || [])];
  }

  get selectedAccountLabel() {
    if (!this.selectedAccountId) {
      return 'All accounts';
    }
    if (this.selectedAccountOption && this.selectedAccountOption.value === this.selectedAccountId) {
      return this.formatAccountDisplay(
        this.selectedAccountOption.label,
        this.selectedAccountOption.externalId
      );
    }
    const match = this.findAccountOption(this.selectedAccountId);
    return match ? this.formatAccountDisplay(match.label, match.externalId) : 'All accounts';
  }

  get filteredAccountRows() {
    const term = (this.accountSearchTerm || '').trim();
    const termLower = term.toLowerCase();
    let rows = this.accountOptions || [];

    if (term.length > 0 && term.length < 2) {
      rows = rows.filter((row) => this.matchesAccountSearch(row, termLower));
    }

    const seen = new Set();
    const result = [
      this.buildAccountRow({
        displayLabel: 'All accounts',
        value: ''
      })
    ];

    rows.forEach((row) => {
      if (!row?.value || seen.has(row.value)) {
        return;
      }
      seen.add(row.value);
      result.push(
        this.buildAccountRow({
          displayLabel: this.formatAccountDisplay(row.label, row.externalId),
          label: row.label,
          externalId: row.externalId || '',
          value: row.value
        })
      );
    });

    return result;
  }

  findAccountOption(accountId) {
    return (this.accountOptions || []).find((row) => row.value === accountId) || null;
  }

  get isVoucherIncomplete() {
    return this.selectedCategory === 'VOUCHER' && (!this.selectedVoucherName || !this.selectedValueBand);
  }

  get growthClass() {
    return this.growthPositive ? 'kpi-value kpi-value--up' : 'kpi-value kpi-value--down';
  }

  get growthLyClass() {
    return this.growthLyPositive ? 'kpi-value kpi-value--up' : 'kpi-value kpi-value--down';
  }

  get isExportDisabled() {
    return !this.hasReport || this.isLoading || this.isExporting;
  }

  buildAccountRow({ displayLabel, value, subLabel, label, externalId }) {
    const selected = this.selectedAccountId === value;
    return {
      displayLabel,
      label,
      externalId,
      value,
      subLabel: subLabel && value ? '' : subLabel,
      itemClass: selected
        ? 'roi-account-picker__item roi-account-picker__item--selected'
        : 'roi-account-picker__item'
    };
  }

  formatAccountDisplay(name, cleanRegion) {
    if (!name) {
      return '';
    }
    if (!cleanRegion) {
      return name;
    }
    return `${name} · ${cleanRegion}`;
  }

  buildReportRequest() {
    return {
      monthValue: this.selectedMonth,
      category: this.selectedCategory,
      voucherName: this.selectedVoucherName,
      valueBand: this.selectedValueBand,
      company: this.selectedCompany || null,
      revenueType: this.selectedRevenueType || 'ALL',
      accountId: this.selectedAccountId || null
    };
  }

  async refreshAccountOptions(searchTerm = '') {
    if (!this.selectedMonth || !this.selectedCategory || this.isVoucherIncomplete) {
      this.accountOptions = [];
      return;
    }

    const request = this.buildReportRequest();
    request.accountId = null;
    const term = (searchTerm || '').trim();

    try {
      this.accountOptions = await getAccountFilterOptions({
        request,
        searchTerm: term.length >= 2 ? term : null
      });
    } catch (e) {
      this.accountOptions = [];
      this.toastError(e);
    }

    if (
      this.selectedAccountId &&
      !(this.accountOptions || []).some((row) => row.value === this.selectedAccountId)
    ) {
      this.selectedAccountId = '';
      this.selectedAccountOption = null;
    }
  }

  matchesAccountSearch(row, term) {
    const hay = `${row.label || ''} ${row.externalId || ''}`.toLowerCase();
    return hay.includes(term);
  }

  async loadFilters() {
    this.isLoading = true;
    try {
      const opts = await getFilterOptions();
      this.canViewTeam = opts.canViewTeam === true;
      this.monthOptions = opts.monthOptions || [];
      this.categoryOptions = opts.categoryOptions || [];
      this.companyOptions = opts.companyOptions || [];
      this.revenueTypeOptions = opts.revenueTypeOptions || [];
      this.selectedRevenueType = opts.defaultRevenueType || 'ALL';
      this.accountOptions = opts.accountOptions || [];
      this.selectedMonth = opts.defaultMonthValue;
      this.selectedCategory = opts.defaultCategory || 'VOUCHER';
      await this.refreshCascade(this.selectedCategory);
      await this.refreshAccountOptions();
      if (!this.isVoucherIncomplete) {
        await this.runReport();
      }
    } catch (e) {
      this.toastError(e);
    } finally {
      this.isLoading = false;
    }
  }

  async refreshCascade(category) {
    const cascade = await getCascadeOptions({ category });
    this.showVoucherName = cascade.showVoucherName === true;
    this.showValueBand = cascade.showValueBand === true;
    this.voucherNameOptions = cascade.voucherNameOptions || [];
    this.valueBandOptions = cascade.valueBandOptions || [];
    if (!this.showVoucherName) {
      this.selectedVoucherName = null;
      this.selectedValueBand = null;
    }
  }

  async handleMonthChange(event) {
    this.selectedMonth = event.detail.value;
    await this.refreshAccountOptions();
    await this.runReport();
  }

  async handleCategoryChange(event) {
    this.selectedCategory = event.detail.value;
    this.selectedVoucherName = null;
    this.selectedValueBand = null;
    await this.refreshCascade(this.selectedCategory);
    await this.refreshAccountOptions();
    if (!this.isVoucherIncomplete) {
      await this.runReport();
    } else {
      this.hasReport = false;
    }
  }

  async handleVoucherNameChange(event) {
    this.selectedVoucherName = event.detail.value;
    await this.refreshAccountOptions();
    if (!this.isVoucherIncomplete) {
      await this.runReport();
    }
  }

  async handleValueBandChange(event) {
    this.selectedValueBand = event.detail.value;
    await this.refreshAccountOptions();
    if (!this.isVoucherIncomplete) {
      await this.runReport();
    }
  }

  async handleCompanyChange(event) {
    this.selectedCompany = event.detail.value;
    await this.refreshAccountOptions();
    await this.runReport();
  }

  async handleRevenueTypeChange(event) {
    this.selectedRevenueType = event.detail.value;
    await this.runReport();
  }

  toggleAccountMenu(event) {
    event.stopPropagation();
    this.isAccountMenuOpen = !this.isAccountMenuOpen;
    if (this.isAccountMenuOpen) {
      this.accountSearchTerm = '';
      this.refreshAccountOptions();
      window.setTimeout(() => {
        document.addEventListener('click', this._boundCloseAccountMenu);
        const search = this.template.querySelector('.roi-account-picker__search');
        if (search) {
          search.focus();
        }
      }, 0);
      return;
    }
    document.removeEventListener('click', this._boundCloseAccountMenu);
  }

  handleAccountMenuClick(event) {
    event.stopPropagation();
  }

  handleCloseAccountMenu(event) {
    const picker = this.template.querySelector('.roi-account-picker');
    if (picker && picker.contains(event.target)) {
      return;
    }
    this.isAccountMenuOpen = false;
    document.removeEventListener('click', this._boundCloseAccountMenu);
  }

  handleAccountSearchInput(event) {
    this.accountSearchTerm = event.target.value;
    window.clearTimeout(this.accountSearchTimeout);

    const term = (this.accountSearchTerm || '').trim();
    this.accountSearchTimeout = window.setTimeout(() => {
      this.refreshAccountOptions(term.length >= 2 ? term : '');
    }, 300);
  }

  async handleAccountSelect(event) {
    event.stopPropagation();
    const value = event.currentTarget.dataset.value;
    this.selectedAccountId = value;
    if (value) {
      const row = this.filteredAccountRows.find((item) => item.value === value);
      this.selectedAccountOption = row
        ? { value, label: row.label, externalId: row.externalId }
        : null;
    } else {
      this.selectedAccountOption = null;
    }
    this.isAccountMenuOpen = false;
    this.accountSearchTerm = '';
    document.removeEventListener('click', this._boundCloseAccountMenu);
    await this.runReport();
  }

  async handleRefresh() {
    await this.runReport();
  }

  async handleExportExcel() {
    if (!this.exportSnapshot) {
      return;
    }
    this.isExporting = true;
    try {
      const bytes = buildGiftsRoiWorkbook(this.exportSnapshot);
      downloadWorkbook(bytes, buildExportFilename(this.selectedMonth));
      this.dispatchEvent(
        new ShowToastEvent({
          title: 'Gifts ROI',
          message: 'Excel export downloaded.',
          variant: 'success'
        })
      );
    } catch (error) {
      this.toastError(error);
    } finally {
      this.isExporting = false;
    }
  }

  async runReport() {
    if (!this.selectedMonth || !this.selectedCategory || this.isVoucherIncomplete) {
      return;
    }
    this.isLoading = true;
    try {
      const result = await getReport({
        request: {
          monthValue: this.selectedMonth,
          category: this.selectedCategory,
          voucherName: this.selectedVoucherName,
          valueBand: this.selectedValueBand,
          company: this.selectedCompany || null,
          revenueType: this.selectedRevenueType || 'ALL',
          accountId: this.selectedAccountId || null
        }
      });
      this.applyReport(result);
      this.hasReport = true;
    } catch (e) {
      this.hasReport = false;
      this.toastError(e);
    } finally {
      this.isLoading = false;
    }
  }

  applyReport(result) {
    this.accountCount = result.accountCount || 0;
    this.costDisplay = this.formatCurrency(result.cost);
    this.avgBeforeDisplay = this.formatCurrency(result.avgRevenueBefore);
    this.avgAfterDisplay = this.formatCurrency(result.avgRevenueAfter);
    this.avgAfterLyDisplay = this.formatCurrency(result.avgRevenueAfterLy);
    this.growthDisplay = this.formatPct(result.growthPct);
    this.growthLyDisplay = this.formatPct(result.growthPctVsLy);
    this.growthPositive = (result.growthPct || 0) >= 0;
    this.growthLyPositive = (result.growthPctVsLy || 0) >= 0;
    this.selectedMonthLabel = result.selectedMonthLabel || '';
    this.categoryLabel = result.categoryLabel || '';
    this.selectedRegion = result.selectedRegion || '';
    this.chartLinePath = '';
    this.chartDots = [];
    this.chartLabels = [];
    this.buildChartLine(result.chartPoints || []);
    this.hasChartData = (result.chartPoints || []).some((point) => Number(point.avgRevenue) > 0);
    this.exportSnapshot = this.buildExportSnapshot(result);
  }

  buildExportSnapshot(result) {
    return {
      generatedAt: new Date().toLocaleString(),
      monthLabel: result.selectedMonthLabel || '',
      categoryLabel: result.categoryLabel || '',
      voucherName: this.selectedVoucherName || '',
      valueBand: this.selectedValueBand || '',
      company: this.selectedCompany || 'All companies',
      revenueType: this.revenueTypeLabel(this.selectedRevenueType),
      account: this.selectedAccountLabel,
      selectedRegion: this.selectedRegion || '',
      accountCount: result.accountCount || 0,
      costDisplay: this.formatCurrency(result.cost),
      avgBeforeDisplay: this.formatCurrency(result.avgRevenueBefore),
      avgAfterDisplay: this.formatCurrency(result.avgRevenueAfter),
      avgAfterLyDisplay: this.formatCurrency(result.avgRevenueAfterLy),
      growthDisplay: this.formatPct(result.growthPct),
      growthLyDisplay: this.formatPct(result.growthPctVsLy),
      chartPoints: (result.chartPoints || []).map((point) => ({
        label: point.label,
        monthValue: point.monthValue,
        avgRevenue: Number(point.avgRevenue) || 0,
        isSelectedMonth: point.isSelectedMonth === true
      }))
    };
  }

  buildChartLine(points) {
    if (!points.length) {
      return;
    }

    const width = 640;
    const height = 180;
    const padX = 28;
    const padTop = 18;
    const padBottom = 8;
    const plotW = width - padX * 2;
    const plotH = height - padTop - padBottom;
    const max = Math.max(...points.map((p) => Number(p.avgRevenue) || 0), 1);

    const coords = points.map((point, index) => {
      const value = Number(point.avgRevenue) || 0;
      const x =
        points.length === 1
          ? padX + plotW / 2
          : padX + (index / (points.length - 1)) * plotW;
      const y = padTop + plotH - (value / max) * plotH;
      return {
        key: point.monthValue,
        label: point.label,
        valueLabel: this.formatCurrency(value),
        x,
        y,
        isSelectedMonth: point.isSelectedMonth === true
      };
    });

    this.chartLinePath = this.buildSmoothPath(coords);
    this.chartDots = coords.map((coord) => ({
      key: coord.key,
      title: `${coord.label}: ${coord.valueLabel}`,
      tooltip: `${coord.label} · ${coord.valueLabel}`,
      style: `left:${((coord.x / width) * 100).toFixed(2)}%;top:${((coord.y / height) * 100).toFixed(2)}%;`,
      dotClass: coord.isSelectedMonth ? 'chart-line__dot chart-line__dot--selected' : 'chart-line__dot'
    }));
    this.chartLabels = coords.map((coord) => ({
      key: coord.key,
      label: coord.label
    }));
  }

  buildSmoothPath(coords) {
    if (coords.length === 0) {
      return '';
    }
    if (coords.length === 1) {
      return `M ${coords[0].x} ${coords[0].y}`;
    }

    let path = `M ${coords[0].x} ${coords[0].y}`;
    for (let i = 0; i < coords.length - 1; i++) {
      const current = coords[i];
      const next = coords[i + 1];
      const midX = (current.x + next.x) / 2;
      path += ` C ${midX} ${current.y}, ${midX} ${next.y}, ${next.x} ${next.y}`;
    }
    return path;
  }

  revenueTypeLabel(value) {
    const map = {
      WALK_IN: 'Walk-in',
      CORPORATE: 'Corporate',
      ALL: 'All'
    };
    return map[value] || value || 'All';
  }

  formatCurrency(value) {
    if (value === null || value === undefined) {
      return '—';
    }
    return new Intl.NumberFormat('en-US', {
      style: 'currency',
      currency: 'EGP',
      maximumFractionDigits: 0
    }).format(value);
  }

  formatPct(value) {
    if (value === null || value === undefined) {
      return '—';
    }
    const sign = value > 0 ? '+' : '';
    return `${sign}${value}%`;
  }

  toastError(error) {
    const message =
      error?.body?.message || error?.message || 'Unable to load Gifts ROI report.';
    this.dispatchEvent(
      new ShowToastEvent({
        title: 'Gifts ROI',
        message,
        variant: 'error'
      })
    );
  }
}
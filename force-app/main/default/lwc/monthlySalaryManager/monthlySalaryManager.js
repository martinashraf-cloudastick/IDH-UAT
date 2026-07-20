import { LightningElement, track } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { loadScript } from 'lightning/platformResourceLoader';
import hasSalaryPermission from '@salesforce/customPermission/Manage_Monthly_Salaries';
import loadMonthlySalaries from '@salesforce/apex/EmployeeTimeCardSalaryController.loadMonthlySalaries';
import saveSalaryUpdates from '@salesforce/apex/EmployeeTimeCardSalaryController.saveSalaryUpdates';
import previewSalaryCsv from '@salesforce/apex/EmployeeTimeCardSalaryController.previewSalaryCsv';
import processSalaryCsv from '@salesforce/apex/EmployeeTimeCardSalaryController.processSalaryCsv';
import previewCopySalaries from '@salesforce/apex/EmployeeTimeCardSalaryController.previewCopySalaries';
import processCopySalaries from '@salesforce/apex/EmployeeTimeCardSalaryController.processCopySalaries';
import PAPAPARSE from '@salesforce/resourceUrl/papaparse';

const COPY_MODE_OVERWRITE = 'OVERWRITE';
const COPY_MODE_FILL_BLANKS = 'FILL_BLANKS';

const MONTH_OPTIONS = [
    { label: 'January', value: '1' },
    { label: 'February', value: '2' },
    { label: 'March', value: '3' },
    { label: 'April', value: '4' },
    { label: 'May', value: '5' },
    { label: 'June', value: '6' },
    { label: 'July', value: '7' },
    { label: 'August', value: '8' },
    { label: 'September', value: '9' },
    { label: 'October', value: '10' },
    { label: 'November', value: '11' },
    { label: 'December', value: '12' }
];

export default class MonthlySalaryManager extends LightningElement {
    @track rows = [];
    @track draftByCardId = {};
    @track validationErrors = [];

    selectedYear;
    selectedMonth;
    isLoading = false;
    showSpinner = false;
    showCsvPanel = false;
    showCopyPanel = false;
    sourceYear;
    sourceMonth;
    copyMode = COPY_MODE_OVERWRITE;
    copyPreviewRows = [];
    copyWarnings = [];
    copyTotalSource = 0;
    copyWillUpdateCount = 0;
    copySkipCount = 0;
    showCopyPreview = false;
    papaparseInitialized = false;
    csvRowsData = [];
    totalRows = 0;
    errorRowsCount = 0;
    validRowsCount = 0;
    showPreview = false;
    statusMessage;
    statusIsError = false;

    connectedCallback() {
        const today = new Date();
        this.selectedYear = String(today.getFullYear());
        this.selectedMonth = String(today.getMonth() + 1);
        this.initSourceMonthDefaults();
        if (this.isAuthorized) {
            this.loadData();
        }
    }

    initSourceMonthDefaults() {
        const targetDate = new Date(
            parseInt(this.selectedYear, 10),
            parseInt(this.selectedMonth, 10) - 1,
            1
        );
        targetDate.setMonth(targetDate.getMonth() - 1);
        this.sourceYear = String(targetDate.getFullYear());
        this.sourceMonth = String(targetDate.getMonth() + 1);
    }

    renderedCallback() {
        if (this.papaparseInitialized) {
            return;
        }
        this.papaparseInitialized = true;
        loadScript(this, PAPAPARSE).catch(() => {
            this.showToast('Error', 'CSV parser could not be loaded.', 'error');
        });
    }

    get isAuthorized() {
        return hasSalaryPermission;
    }

    get yearOptions() {
        const currentYear = new Date().getFullYear();
        const options = [];
        for (let y = currentYear - 3; y <= currentYear + 3; y++) {
            options.push({ label: String(y), value: String(y) });
        }
        return options;
    }

    get monthOptions() {
        return MONTH_OPTIONS;
    }

    get copyModeOptions() {
        return [
            { label: 'Overwrite target salaries', value: COPY_MODE_OVERWRITE },
            { label: 'Fill blanks only', value: COPY_MODE_FILL_BLANKS }
        ];
    }

    get targetMonthLabel() {
        const month = MONTH_OPTIONS.find((m) => m.value === this.selectedMonth);
        return `${month ? month.label : ''} ${this.selectedYear}`;
    }

    get copySummaryMessage() {
        return `${this.copyWillUpdateCount} of ${this.copyTotalSource} employees will be updated (${this.copySkipCount} skipped).`;
    }

    get hasCopyPreview() {
        return this.showCopyPreview && this.copyPreviewRows.length > 0;
    }

    get hasCopyWarnings() {
        return this.copyWarnings.length > 0;
    }

    get canApplyCopy() {
        return this.showCopyPreview && this.copyWillUpdateCount > 0;
    }

    get copyApplyDisabled() {
        return this.showSpinner || !this.canApplyCopy;
    }

    get displayCopyPreviewRows() {
        return (this.copyPreviewRows || []).map((row, index) => ({
            ...row,
            key: row.employeeId || `copy-row-${index}`,
            sourceSalaryDisplay: this.formatCurrency(row.sourceSalary),
            targetSalaryDisplay: this.formatCurrency(row.targetSalary),
            newSalaryDisplay: this.formatCurrency(row.newSalary),
            statusClass: row.willUpdate ? 'salary-copy__status_update' : 'salary-copy__status_skip'
        }));
    }

    get hasRows() {
        return this.displayRows.length > 0;
    }

    get hasDraftChanges() {
        return Object.keys(this.draftByCardId).length > 0;
    }

    get hasValidationErrors() {
        return this.validationErrors.length > 0;
    }

    get canProceedCsv() {
        return this.showPreview && this.validRowsCount > 0 && this.errorRowsCount === 0;
    }

    get statusBannerClass() {
        return this.statusIsError
            ? 'salary-status salary-status_error'
            : 'salary-status salary-status_success';
    }

    get summaryMessage() {
        return `${this.validRowsCount} of ${this.totalRows} rows ready to import.`;
    }

    get displayRows() {
        return (this.rows || []).map((row) => {
            const draft = this.draftByCardId[row.timeCardId];
            const salary = draft !== undefined ? draft : row.salary;
            return {
                ...row,
                key: row.timeCardId,
                salaryDisplay: this.formatCurrency(salary),
                salaryInput: salary != null ? String(salary) : '',
                lockedLabel: row.locked ? 'Locked' : '',
                cardClass: row.locked ? 'salary-card salary-card_locked' : 'salary-card',
                isEditable: !row.locked
            };
        });
    }

    handleYearChange(event) {
        this.selectedYear = event.detail.value;
        this.clearCsvState();
        this.clearCopyState();
        this.initSourceMonthDefaults();
        this.loadData();
    }

    handleMonthChange(event) {
        this.selectedMonth = event.detail.value;
        this.clearCsvState();
        this.clearCopyState();
        this.initSourceMonthDefaults();
        this.loadData();
    }

    handleSourceYearChange(event) {
        this.sourceYear = event.detail.value;
        this.clearCopyState();
    }

    handleSourceMonthChange(event) {
        this.sourceMonth = event.detail.value;
        this.clearCopyState();
    }

    handleCopyModeChange(event) {
        this.copyMode = event.detail.value;
        this.clearCopyState();
    }

    handleSalaryInput(event) {
        const cardId = event.target.dataset.id;
        const value = event.target.value;
        this.draftByCardId = { ...this.draftByCardId, [cardId]: value === '' ? null : Number(value) };
    }

    async loadData() {
        this.isLoading = true;
        this.statusMessage = undefined;
        this.draftByCardId = {};
        try {
            const data = await loadMonthlySalaries({
                year: parseInt(this.selectedYear, 10),
                month: parseInt(this.selectedMonth, 10)
            });
            this.rows = data || [];
        } catch (error) {
            this.statusMessage = this.reduceError(error);
            this.statusIsError = true;
            this.rows = [];
        } finally {
            this.isLoading = false;
        }
    }

    async handleSave() {
        if (!this.hasDraftChanges) {
            this.showToast('Info', 'No changes to save.', 'info');
            return;
        }
        const updates = Object.keys(this.draftByCardId).map((timeCardId) => ({
            timeCardId,
            salary: this.draftByCardId[timeCardId]
        }));

        this.isLoading = true;
        try {
            const result = await saveSalaryUpdates({ updates });
            this.showToast('Success', result.message, 'success');
            this.draftByCardId = {};
            await this.loadData();
        } catch (error) {
            this.showToast('Error', this.reduceError(error), 'error');
        } finally {
            this.isLoading = false;
        }
    }

    handleExport() {
        if (!this.rows.length) {
            this.showToast('Info', 'No records to export.', 'info');
            return;
        }
        const header = [
            'TimeCardId',
            'EmployeeId',
            'EmployeeName',
            'Company',
            'MonthStart',
            'Salary',
            'Locked'
        ];
        const lines = [header.join(',')];
        for (const row of this.rows) {
            const draft = this.draftByCardId[row.timeCardId];
            const salary = draft !== undefined ? draft : row.salary;
            lines.push(
                [
                    row.timeCardId,
                    row.employeeId,
                    this.csvEscape(row.employeeName),
                    this.csvEscape(row.company),
                    row.monthStart,
                    salary != null ? salary : '',
                    row.locked ? 'true' : 'false'
                ].join(',')
            );
        }
        this.downloadCsv(lines.join('\n'), `salaries_${this.selectedYear}_${this.selectedMonth}.csv`);
    }

    toggleCsvPanel() {
        this.showCsvPanel = !this.showCsvPanel;
        if (!this.showCsvPanel) {
            this.clearCsvState();
        }
    }

    toggleCopyPanel() {
        this.showCopyPanel = !this.showCopyPanel;
        if (!this.showCopyPanel) {
            this.clearCopyState();
        } else {
            this.initSourceMonthDefaults();
        }
    }

    async handleCopyPreview() {
        this.showSpinner = true;
        this.statusMessage = undefined;
        try {
            const preview = await previewCopySalaries({
                sourceYear: parseInt(this.sourceYear, 10),
                sourceMonth: parseInt(this.sourceMonth, 10),
                targetYear: parseInt(this.selectedYear, 10),
                targetMonth: parseInt(this.selectedMonth, 10),
                copyMode: this.copyMode
            });
            this.copyTotalSource = preview.totalSource;
            this.copyWillUpdateCount = preview.willUpdateCount;
            this.copySkipCount = preview.skipCount;
            this.copyPreviewRows = preview.previewRows || [];
            this.copyWarnings = preview.warnings || [];
            this.showCopyPreview = true;
        } catch (error) {
            this.showToast('Error', this.reduceError(error), 'error');
        } finally {
            this.showSpinner = false;
        }
    }

    async handleCopyApply() {
        if (!this.canApplyCopy) {
            return;
        }
        this.showSpinner = true;
        try {
            const result = await processCopySalaries({
                sourceYear: parseInt(this.sourceYear, 10),
                sourceMonth: parseInt(this.sourceMonth, 10),
                targetYear: parseInt(this.selectedYear, 10),
                targetMonth: parseInt(this.selectedMonth, 10),
                copyMode: this.copyMode
            });
            this.showToast('Success', result.message, 'success');
            this.clearCopyState();
            this.showCopyPanel = false;
            await this.loadData();
        } catch (error) {
            this.showToast('Error', this.reduceError(error), 'error');
        } finally {
            this.showSpinner = false;
        }
    }

    clearCopyState() {
        this.copyPreviewRows = [];
        this.copyWarnings = [];
        this.copyTotalSource = 0;
        this.copyWillUpdateCount = 0;
        this.copySkipCount = 0;
        this.showCopyPreview = false;
    }

    handleCsvFile(event) {
        const file = event.target.files[0];
        if (!file) {
            return;
        }
        if (!window.Papa) {
            this.showToast('Error', 'CSV parser not ready.', 'error');
            return;
        }
        this.showSpinner = true;
        const reader = new FileReader();
        reader.onload = () => {
            const results = window.Papa.parse(reader.result, {
                header: true,
                skipEmptyLines: true
            });
            if (results.errors?.length) {
                this.showToast('Error', 'Error parsing CSV file.', 'error');
                this.showSpinner = false;
                return;
            }
            this.csvRowsData = results.data;
            this.runPreview();
        };
        reader.readAsText(file);
    }

    async runPreview() {
        try {
            const preview = await previewSalaryCsv({
                year: parseInt(this.selectedYear, 10),
                month: parseInt(this.selectedMonth, 10),
                rowsData: this.csvRowsData
            });
            this.totalRows = preview.totalRows;
            this.errorRowsCount = preview.errorRowsCount;
            this.validRowsCount = preview.validRowsCount;
            this.validationErrors = preview.validationErrors || [];
            this.showPreview = true;
        } catch (error) {
            this.showToast('Error', this.reduceError(error), 'error');
        } finally {
            this.showSpinner = false;
        }
    }

    async handleCsvImport() {
        if (!this.canProceedCsv) {
            return;
        }
        this.showSpinner = true;
        try {
            const result = await processSalaryCsv({
                year: parseInt(this.selectedYear, 10),
                month: parseInt(this.selectedMonth, 10),
                rowsData: this.csvRowsData
            });
            if (result.isSuccess) {
                this.showToast('Success', result.message, 'success');
                this.clearCsvState();
                await this.loadData();
            } else {
                this.showToast('Error', result.message, 'error');
            }
        } catch (error) {
            this.showToast('Error', this.reduceError(error), 'error');
        } finally {
            this.showSpinner = false;
        }
    }

    clearCsvState() {
        this.csvRowsData = [];
        this.showPreview = false;
        this.validationErrors = [];
        this.totalRows = 0;
        this.errorRowsCount = 0;
        this.validRowsCount = 0;
    }

    csvEscape(value) {
        const str = value == null ? '' : String(value);
        if (str.includes(',') || str.includes('"') || str.includes('\n')) {
            return `"${str.replace(/"/g, '""')}"`;
        }
        return str;
    }

    downloadCsv(content, filename) {
        const blob = new Blob([content], { type: 'text/csv;charset=utf-8;' });
        const link = document.createElement('a');
        link.href = URL.createObjectURL(blob);
        link.download = filename;
        link.click();
        URL.revokeObjectURL(link.href);
    }

    formatCurrency(value) {
        if (value == null || value === '') {
            return '—';
        }
        return new Intl.NumberFormat(undefined, {
            style: 'currency',
            currency: 'EGP',
            maximumFractionDigits: 2
        }).format(Number(value));
    }

    showToast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
    }

    reduceError(error) {
        if (Array.isArray(error?.body)) {
            return error.body.map((e) => e.message).join(', ');
        }
        if (typeof error?.body?.message === 'string') {
            return error.body.message;
        }
        if (typeof error?.message === 'string') {
            return error.message;
        }
        return 'An unexpected error occurred.';
    }
}
import { LightningElement, api } from 'lwc';
import hasLockPermission from '@salesforce/customPermission/Lock_Employee_Time_Cards';
import getMonthLockStatus from '@salesforce/apex/EmployeeTimeCardLockController.getMonthLockStatus';
import submitMonthLockAction from '@salesforce/apex/EmployeeTimeCardLockController.submitMonthLockAction';
import getBatchJobStatus from '@salesforce/apex/EmployeeTimeCardLockController.getBatchJobStatus';
import getAffectedEmployees from '@salesforce/apex/EmployeeTimeCardLockController.getAffectedEmployees';
import getAffectedTimeCards from '@salesforce/apex/EmployeeTimeCardLockController.getAffectedTimeCards';
import { toReportDetailsHtml } from './etcReportDetailsFormat';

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

const LOCK_MODE_OPTIONS = [
    { label: 'Unlock', value: 'unlock' },
    { label: 'Lock', value: 'lock' }
];

const POLL_INTERVAL_MS = 2000;
const MAX_POLL_ATTEMPTS = 90;
const MAX_ACTIVITY_CARDS = 10;
const ACTIVITY_POLL_LIMIT = 40;

export default class EtcMonthLockConsole extends LightningElement {
    @api embedVariant = 'dark';

    selectedYear;
    selectedMonth;
    lockMode = 'unlock';
    isLoading = false;
    isStatusLoading = false;
    isJobRunning = false;
    jobProgress = 0;
    jobStatusLabel;
    showConfirmModal = false;
    errorMessage;
    successMessage;
    jobId;
    monthStatus;
    affectedEmployees = [];
    activityCards = [];
    lastCompletedAction;
    pendingAction;

    _pollCancelled = false;
    _seenTimeCardIds = new Set();

    connectedCallback() {
        const today = new Date();
        this.selectedYear = String(today.getFullYear());
        this.selectedMonth = String(today.getMonth() + 1);
        if (this.isAuthorized) {
            this.loadMonthStatus();
        }
    }

    disconnectedCallback() {
        this._pollCancelled = true;
    }

    get isAuthorized() {
        return hasLockPermission;
    }

    get rootClass() {
        return this.embedVariant === 'light'
            ? 'pace-root pace-root_light'
            : 'pace-root';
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

    get lockModeOptions() {
        return LOCK_MODE_OPTIONS;
    }

    get isLockMode() {
        return this.lockMode === 'lock';
    }

    get applyButtonLabel() {
        return this.isLockMode ? 'Run lock job' : 'Apply';
    }

    get applyButtonClass() {
        const base = 'pace-btn ';
        return base + (this.isLockMode ? 'pace-btn_primary_warn' : 'pace-btn_primary');
    }

    get confirmModalTitle() {
        return 'Confirm month lock';
    }

    get confirmModalMessage() {
        const monthLabel = MONTH_OPTIONS.find((m) => m.value === this.selectedMonth)?.label ?? this.selectedMonth;
        return `Lock all employee time cards for ${monthLabel} ${this.selectedYear}? Locked cards are excluded from target calculation.`;
    }

    get hasMonthStatus() {
        return Boolean(this.monthStatus?.statusLabel);
    }

    get isBusy() {
        return this.isLoading || this.isJobRunning;
    }

    get progressBarStyle() {
        const pct = Math.min(100, Math.max(0, this.jobProgress ?? 0));
        return `width: ${pct}%`;
    }

    get hasAffectedEmployees() {
        return (this.affectedEmployees?.length ?? 0) > 0;
    }

    get showAffectedEmployees() {
        return this.hasAffectedEmployees && (this.isJobRunning || this.successMessage);
    }

    get showActivityStrip() {
        return this.isJobRunning && (this.activityCardRows?.length ?? 0) > 0;
    }

    get affectedEmployeeRows() {
        return (this.affectedEmployees ?? []).map((row, index) => ({
            ...row,
            key: row.employeeId ?? `row-${index}-${row.employeeName}`
        }));
    }

    get activityCardRows() {
        const lock = this.isLockMode;
        return (this.activityCards ?? []).map((card) => {
            const reportDetailsHtml = toReportDetailsHtml(card.employeeReportDetails);
            const hasRichText = reportDetailsHtml.length > 0;
            return {
                key: card.timeCardId,
                hasRichText,
                reportDetailsHtml: hasRichText ? reportDetailsHtml : 'Time card updated',
                cardClass: `pace-etc-card ${lock ? 'pace-etc-card--lock' : 'pace-etc-card--unlock'}`,
                lockIcon: lock ? 'utility:lock' : 'utility:unlock',
                lockAnimClass: `pace-etc-card__lock ${
                    lock ? 'pace-etc-card__lock--engage' : 'pace-etc-card__lock--release'
                }`
            };
        });
    }

    get affectedEmployeesHeading() {
        const count = this.affectedEmployees?.length ?? 0;
        const action = this.pendingAction ?? this.lastCompletedAction ?? this.lockMode;
        const verb = action === 'lock' ? 'locked' : 'unlocked';
        const monthLabel = MONTH_OPTIONS.find((m) => m.value === this.selectedMonth)?.label ?? this.selectedMonth;
        const suffix = this.isJobRunning ? ' so far' : '';
        return `${count} employee${count === 1 ? '' : 's'} ${verb}${suffix} (${monthLabel} ${this.selectedYear})`;
    }

    get statusBannerClass() {
        const code = this.monthStatus?.statusCode;
        if (code === 'LOCKED') {
            return 'pace-banner pace-banner_status pace-banner_status_locked';
        }
        if (code === 'MIXED') {
            return 'pace-banner pace-banner_status pace-banner_status_mixed';
        }
        if (code === 'EMPTY') {
            return 'pace-banner pace-banner_status pace-banner_status_empty';
        }
        return 'pace-banner pace-banner_status pace-banner_status_unlocked';
    }

    get applyHint() {
        if (!this.monthStatus?.statusCode || this.monthStatus.statusCode === 'EMPTY') {
            return null;
        }
        const selected = this.isLockMode ? 'LOCKED' : 'UNLOCKED';
        if (this.monthStatus.statusCode === selected) {
            return 'This month already matches the selected action. Apply will re-run the job (safe to repeat).';
        }
        if (this.monthStatus.statusCode === 'MIXED') {
            return 'Mixed month: Apply will set all time cards for this month to the selected action.';
        }
        return null;
    }

    handleYearChange(event) {
        this.selectedYear = event.detail.value;
        this.clearStatus();
        this.loadMonthStatus();
    }

    handleMonthChange(event) {
        this.selectedMonth = event.detail.value;
        this.clearStatus();
        this.loadMonthStatus();
    }

    handleLockModeChange(event) {
        this.lockMode = event.detail.value;
        this.clearStatus();
    }

    async loadMonthStatus(options = {}) {
        if (!this.isAuthorized) {
            return;
        }
        this.isStatusLoading = true;
        try {
            const status = await getMonthLockStatus({
                year: parseInt(this.selectedYear, 10),
                month: parseInt(this.selectedMonth, 10)
            });
            this.monthStatus = status;
            if (status?.suggestedAction && !options.preserveLockMode) {
                this.lockMode = status.suggestedAction;
            }
        } catch (error) {
            this.errorMessage = this.reduceError(error);
            this.monthStatus = undefined;
        } finally {
            this.isStatusLoading = false;
        }
    }

    handleApplyClick() {
        if (!this.isAuthorized || this.isBusy) {
            return;
        }
        if (this.isLockMode) {
            this.showConfirmModal = true;
            return;
        }
        this.runJob();
    }

    handleConfirmLock() {
        this.showConfirmModal = false;
        this.runJob();
    }

    handleCancelConfirm() {
        this.showConfirmModal = false;
    }

    async runJob() {
        this.isLoading = true;
        this.clearStatus();
        this._pollCancelled = false;
        const action = this.isLockMode ? 'lock' : 'unlock';
        this.pendingAction = action;

        try {
            const result = await submitMonthLockAction({
                year: parseInt(this.selectedYear, 10),
                month: parseInt(this.selectedMonth, 10),
                lockRecords: this.isLockMode
            });
            this.jobId = result?.jobId;
            this.isLoading = false;
            this.isJobRunning = true;
            this.jobProgress = 5;
            this.jobStatusLabel = result?.message ?? 'Job queued…';
            await this.refreshJobActivity();

            await this.pollUntilJobComplete(this.jobId);

            await this.refreshJobActivity();
            this.lastCompletedAction = action;
            this.pendingAction = undefined;
            this.successMessage =
                (this.isLockMode ? 'Lock' : 'Unlock') +
                ' completed. Current month status updated below.';
            await this.loadMonthStatus({ preserveLockMode: true });
        } catch (error) {
            this.errorMessage = this.reduceError(error);
        } finally {
            this.isLoading = false;
            this.isJobRunning = false;
        }
    }

    async pollUntilJobComplete(jobId) {
        for (let attempt = 0; attempt < MAX_POLL_ATTEMPTS; attempt++) {
            if (this._pollCancelled) {
                return;
            }

            const status = await getBatchJobStatus({ jobId });
            this.jobProgress = status?.percentComplete ?? 0;
            this.jobStatusLabel = status?.statusLabel ?? 'Processing…';
            await this.refreshJobActivity();

            if (status?.isComplete) {
                if (!status.isSuccess) {
                    const detail =
                        status.numberOfErrors > 0
                            ? ` Batch reported ${status.numberOfErrors} error(s).`
                            : '';
                    throw new Error((status.statusLabel ?? 'Month lock job failed.') + detail);
                }
                this.jobProgress = 100;
                return;
            }

            await this.delay(POLL_INTERVAL_MS);
        }
        throw new Error('Job is still running. Refresh the page in a minute to see updated status.');
    }

    delay(ms) {
        return new Promise((resolve) => {
            // eslint-disable-next-line @lwc/lwc/no-async-operation
            setTimeout(resolve, ms);
        });
    }

    updateProgressFromProcessedCards() {
        const total = this.monthStatus?.totalCards ?? 0;
        if (total <= 0 || !this.isJobRunning) {
            return;
        }
        const done = this._seenTimeCardIds.size;
        const fromCards = Math.min(99, Math.round((done / total) * 100));
        if (fromCards > (this.jobProgress ?? 0)) {
            this.jobProgress = fromCards;
        }
    }

    mergeNewActivityCards(timeCards) {
        if (!timeCards?.length) {
            return;
        }
        const nextCards = [...(this.activityCards ?? [])];
        for (const row of timeCards) {
            const id = row?.timeCardId;
            if (!id || this._seenTimeCardIds.has(id)) {
                continue;
            }
            this._seenTimeCardIds.add(id);
            nextCards.unshift(row);
        }
        this.activityCards = nextCards.slice(0, MAX_ACTIVITY_CARDS);
        this.updateProgressFromProcessedCards();
    }

    async refreshJobActivity() {
        const year = parseInt(this.selectedYear, 10);
        const month = parseInt(this.selectedMonth, 10);
        const locked = this.isLockMode;

        try {
            const [employees, timeCards] = await Promise.all([
                getAffectedEmployees({ year, month, locked }),
                getAffectedTimeCards({ year, month, locked, limitRows: ACTIVITY_POLL_LIMIT })
            ]);
            this.affectedEmployees = employees ?? [];
            this.mergeNewActivityCards(timeCards);
        } catch (error) {
            if (!this.isJobRunning) {
                this.errorMessage = this.reduceError(error);
            }
        }
    }

    clearStatus() {
        this.errorMessage = undefined;
        this.successMessage = undefined;
        this.jobId = undefined;
        this.affectedEmployees = [];
        this.activityCards = [];
        this._seenTimeCardIds = new Set();
        this.lastCompletedAction = undefined;
        this.pendingAction = undefined;
        this.jobProgress = 0;
        this.jobStatusLabel = undefined;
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
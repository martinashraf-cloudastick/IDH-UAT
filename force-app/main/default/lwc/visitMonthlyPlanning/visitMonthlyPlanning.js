import { LightningElement, wire } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { refreshApex } from '@salesforce/apex';
import userId from '@salesforce/user/Id';
import getPlanningData from '@salesforce/apex/VisitMonthlyPlanningController.getPlanningData';
import saveDraftPlan from '@salesforce/apex/VisitMonthlyPlanningController.saveDraftPlan';
import submitPlan from '@salesforce/apex/VisitMonthlyPlanningController.submitPlan';
import {
    buildPlannedDatesMap,
    clearPlanCache,
    readPlanCache,
    writePlanCache
} from './visitMonthlyPlanningCache';

const DRAG_TYPE_ACCOUNT = 'account';
const MAGO_SORT_ASC = 'asc';
const MAGO_SORT_DESC = 'desc';
const DEFAULT_PLANNED_TIME = '09:00';
const AUTO_SAVE_DEBOUNCE_MS = 800;
const SAVED_STATUS_HIDE_MS = 2500;

export default class VisitMonthlyPlanning extends LightningElement {
    planId;
    planStatus;
    context;
    userCompany;
    showMokhtabar;
    showAlborg;
    showBorgscan;
    accountRows = [];
    calendarWeeks = [];
    accountSearch = '';
    magoSortDirection = MAGO_SORT_ASC;
    isLoading = true;
    isSaving = false;
    isDirty = false;
    saveState = 'idle';
    autoSaveTimer;
    savedStatusTimer;
    saveQueued = false;
    wiredResult;
    dragPayload;
    expandedByAuvId = {};
    selectedPlanYear = null;
    selectedPlanMonth = null;
    pendingSchedule = null;
    suppressVisitClick = false;
    offDateSet = new Set();

    get showScheduleModal() {
        return !!this.pendingSchedule;
    }

    @wire(getPlanningData, { planYear: '$selectedPlanYear', planMonth: '$selectedPlanMonth' })
    wiredPlanningData(result) {
        this.wiredResult = result;
        const { data, error } = result;
        if (data) {
            this.applyPlanningData(data);
            this.isLoading = false;
        } else if (error) {
            this.isLoading = false;
            this.showToast('Error', this.reduceError(error), 'error');
        } else if (!this.context) {
            this.isLoading = true;
        }
    }

    get hasAccounts() {
        return this.accountRows && this.accountRows.length > 0;
    }

    get displayAccounts() {
        const term = (this.accountSearch || '').trim().toLowerCase();
        const rows = term
            ? this.accountRows.filter((row) => this.matchesSearch(row, term))
            : this.accountRows;

        const sortedRows = this.sortAccountsByMago(rows);

        return sortedRows.map((row) => {
            const isExpanded = !!this.expandedByAuvId[row.assignedUserVisitsId];
            return {
                ...row,
                chipClass: this.buildChipClass(row),
                chipTitle: row.accountName,
                isExpanded,
                toggleIconClass: isExpanded
                    ? 'account-toggle-icon is-expanded'
                    : 'account-toggle-icon',
                externalIdCleanDisplay: this.displayValue(row.externalIdClean),
                externalIdDisplay: this.displayValue(row.externalId),
                accountNameDisplay: this.displayValue(row.accountName),
                regionDisplay: this.displayValue(row.region),
                areaDisplay: this.displayValue(row.area),
                specialtyDisplay: this.displayValue(row.specialty),
                categoryDisplay: this.displayValue(row.category),
                accountTypeDisplay: this.displayValue(row.accountType),
                shippingStreetDisplay: this.displayValue(row.shippingStreet),
                plannedDateDisplay: row.plannedDate
                    ? this.formatPlannedDate(row.plannedDate)
                    : this.displayValue(null),
                magoDisplay: row.priorityGrowthDisplay || 'N/A'
            };
        });
    }

    get accountCountLabel() {
        const total = this.accountRows.length;
        const shown = this.displayAccounts.length;
        if (!total) {
            return 'No assigned accounts';
        }
        if (shown === total) {
            return `Showing ${total} account${total === 1 ? '' : 's'}`;
        }
        return `Showing ${shown} of ${total} accounts`;
    }

    get accountSearchDisabled() {
        return !this.hasAccounts;
    }

    get magoSortOptions() {
        return [
            { label: 'MAGO: Low to High', value: MAGO_SORT_ASC },
            { label: 'MAGO: High to Low', value: MAGO_SORT_DESC }
        ];
    }

    get showEmptyAccountsHint() {
        return !this.isLoading && this.displayAccounts.length === 0;
    }

    get emptyAccountsHint() {
        if (!this.hasAccounts) {
            return 'No active assigned accounts found for visit planning.';
        }
        return 'No accounts match your search.';
    }

    get accountChipDraggable() {
        return this.canEdit;
    }

    get isPlanningWindowClosed() {
        return !!(this.context && !this.context.windowOpen);
    }

    get planningWindowTestModeMessage() {
        if (!this.context?.windowBypassEnabled) {
            return null;
        }
        return 'Test mode: Visit Planning Settings has the planning window bypass enabled. Submitted or approved plans reopen as draft for testing.';
    }

    get planningWindowLabel() {
        return this.context?.windowLabel || '23rd through the 7th';
    }

    get planningWindowDisclaimer() {
        if (!this.isPlanningWindowClosed) {
            return null;
        }
        const nextOpen = this.formatDisplayDate(this.context.nextWindowOpenDate);
        const windowLabel = this.planningWindowLabel;
        return {
            title: 'Planning window closed',
            message: `You can only plan visits from the ${windowLabel} of each month. Planning is closed right now, so accounts and the calendar are view-only. The next window opens on ${nextOpen}.`
        };
    }

    get sidebarSectionTitle() {
        if (!this.canEdit) {
            return 'Accounts — view only';
        }
        return 'Accounts — drag to calendar';
    }

    get allowedPlanMonths() {
        return this.context?.allowedPlanMonths || [];
    }

    get navigablePlanMonths() {
        const browseable = this.context?.browseablePlanMonths;
        if (browseable && browseable.length > 0) {
            return browseable;
        }
        return this.allowedPlanMonths;
    }

    get currentPlanMonthIndex() {
        const year = this.context?.planYear;
        const month = this.context?.planMonth;
        if (!year || !month) {
            return -1;
        }
        return this.navigablePlanMonths.findIndex(
            (entry) => Number(entry.year) === Number(year) && Number(entry.month) === Number(month)
        );
    }

    get canGoPreviousMonth() {
        return this.currentPlanMonthIndex > 0;
    }

    get canGoNextMonth() {
        const index = this.currentPlanMonthIndex;
        return index >= 0 && index < this.navigablePlanMonths.length - 1;
    }

    get cannotGoPreviousMonth() {
        return !this.canGoPreviousMonth;
    }

    get cannotGoNextMonth() {
        return !this.canGoNextMonth;
    }

    get planHeader() {
        if (!this.context?.planMonthLabel) {
            return 'Monthly Visit Planning';
        }
        if (this.allowedPlanMonths.length > 1) {
            const labels = this.allowedPlanMonths.map((entry) => entry.label).join(' and ');
            return `Plan visits for ${labels}`;
        }
        return `Plan visits for ${this.context.planMonthLabel}`;
    }

    get calendarTitle() {
        return this.context?.planMonthLabel || 'Plan month';
    }

    get calendarToolbarHint() {
        if (this.canEdit) {
            if (this.allowedPlanMonths.length > 1) {
                return 'Use the arrows to switch between planning months. Drop accounts onto working days and choose a visit time. Grayed-out days are the rep\'s days off.';
            }
            return 'Drop accounts onto working days and choose a visit time. Grayed-out days are the rep\'s days off. Drag visits back to the account list to remove them, or drag visits to reschedule.';
        }
        if (this.navigablePlanMonths.length > 1) {
            return 'View-only mode. Use the arrows to browse past plans and planning window months.';
        }
        return 'View-only mode.';
    }

    get isViewingOtherMonth() {
        return this.context && this.context.isActivePlanningMonth === false;
    }

    get statusLabel() {
        return this.planStatus || 'Draft';
    }

    get canEdit() {
        return this.context && this.context.canEdit;
    }

    get isReadOnly() {
        return !this.canEdit;
    }

    get readOnlyBannerMessage() {
        if (this.isLoading || !this.isReadOnly) {
            return null;
        }
        if (this.context.isActivePlanningMonth === false) {
            return 'Only months in the current planning window can be edited. Use the arrows to browse other months.';
        }
        if (this.planStatus === 'Submitted') {
            return 'This plan has been submitted and is awaiting manager approval.';
        }
        if (this.planStatus === 'Approved') {
            return 'This plan has been approved and is read-only.';
        }
        return null;
    }

    get showReadOnlyBanner() {
        return !!this.readOnlyBannerMessage;
    }

    get showActions() {
        return this.canEdit && this.hasAccounts;
    }

    get saveStatusLabel() {
        if (!this.showActions) {
            return '';
        }
        switch (this.saveState) {
            case 'pending':
                return 'Unsaved changes';
            case 'saving':
                return 'Saving...';
            case 'saved':
                return 'All changes saved';
            case 'error':
                return 'Save failed — retrying';
            default:
                return '';
        }
    }

    get showSaveStatus() {
        return !!this.saveStatusLabel;
    }

    disconnectedCallback() {
        window.clearTimeout(this.autoSaveTimer);
        window.clearTimeout(this.savedStatusTimer);
        if (this.canEdit && this.isDirty) {
            this.persistDraft({ silent: true });
        }
    }

    get showCalendar() {
        return this.context && this.context.minDate && this.context.maxDate;
    }

    applyPlanningData(data) {
        this.context = data.context;
        this.offDateSet = new Set(data.context?.repOffDates || []);
        this.planId = data.planId;
        this.planStatus = data.planStatus;
        this.userCompany = data.userCompany;
        this.showMokhtabar = data.showMokhtabar;
        this.showAlborg = data.showAlborg;
        this.showBorgscan = data.showBorgscan;
        this.accountRows = (data.accounts || []).map((row) => ({
            ...row,
            plannedDate: row.plannedDate || '',
            priorityGrowthDisplay: row.magoDisplayLabel || this.formatGrowth(row.priorityGrowth)
        }));

        if (this.canEdit) {
            const cached = readPlanCache(userId, this.context?.planYear, this.context?.planMonth);
            if (cached?.plannedDates && this.hasCacheDifferences(this.accountRows, cached.plannedDates)) {
                this.accountRows = this.applyCachedPlannedDates(this.accountRows, cached.plannedDates);
                this.isDirty = true;
                this.saveState = 'pending';
                this.scheduleAutoSave(0);
            } else {
                this.isDirty = false;
                this.saveState = 'idle';
            }
        } else {
            clearPlanCache(userId, this.context?.planYear, this.context?.planMonth);
            this.isDirty = false;
            this.saveState = 'idle';
        }

        this.buildCalendar();
    }

    getCacheKey() {
        if (!this.context?.planYear || !this.context?.planMonth) {
            return null;
        }
        return {
            planYear: this.context.planYear,
            planMonth: this.context.planMonth
        };
    }

    applyCachedPlannedDates(rows, plannedDates) {
        return rows.map((row) => {
            const auvId = row.assignedUserVisitsId;
            if (!auvId || !Object.prototype.hasOwnProperty.call(plannedDates, auvId)) {
                return row;
            }
            return {
                ...row,
                plannedDate: plannedDates[auvId] || ''
            };
        });
    }

    hasCacheDifferences(rows, plannedDates) {
        return (rows || []).some((row) => {
            const auvId = row.assignedUserVisitsId;
            if (!auvId || !Object.prototype.hasOwnProperty.call(plannedDates, auvId)) {
                return false;
            }
            const cached = plannedDates[auvId] || '';
            const current = row.plannedDate || '';
            return cached !== current;
        });
    }

    cacheCurrentPlan() {
        const cacheKey = this.getCacheKey();
        if (!cacheKey || !this.canEdit) {
            return;
        }
        writePlanCache(
            userId,
            cacheKey.planYear,
            cacheKey.planMonth,
            this.planId,
            buildPlannedDatesMap(this.accountRows)
        );
    }

    markPlanChanged() {
        if (!this.canEdit) {
            return;
        }
        this.isDirty = true;
        this.saveState = 'pending';
        this.cacheCurrentPlan();
        this.scheduleAutoSave();
    }

    scheduleAutoSave(delayMs = AUTO_SAVE_DEBOUNCE_MS) {
        window.clearTimeout(this.autoSaveTimer);
        this.autoSaveTimer = window.setTimeout(() => {
            this.persistDraft({ silent: true });
        }, delayMs);
    }

    async flushAutoSave(options = {}) {
        window.clearTimeout(this.autoSaveTimer);
        if (!this.isDirty && !this.isSaving) {
            return;
        }
        await this.persistDraft(options);
    }

    formatGrowth(value) {
        if (value === null || value === undefined) {
            return 'N/A';
        }
        if (Number(value) >= 999999) {
            return 'N/A';
        }
        return `${(Number(value) * 100).toFixed(1)}%`;
    }

    displayValue(value) {
        if (value === null || value === undefined || String(value).trim() === '') {
            return '—';
        }
        return value;
    }

    formatDisplayDate(isoDate) {
        if (!isoDate) {
            return '';
        }
        const date = this.parseIsoDate(isoDate);
        return date.toLocaleDateString(undefined, {
            month: 'short',
            day: 'numeric',
            year: 'numeric'
        });
    }

    sortAccountsByMago(rows) {
        const direction = this.magoSortDirection || MAGO_SORT_ASC;
        return [...rows].sort((a, b) => {
            const magoCompare = this.compareMagoGrowth(a.priorityGrowth, b.priorityGrowth);
            if (magoCompare !== 0) {
                return direction === MAGO_SORT_DESC ? -magoCompare : magoCompare;
            }

            const nameA = (a.accountName || '').toLowerCase();
            const nameB = (b.accountName || '').toLowerCase();
            return nameA.localeCompare(nameB);
        });
    }

    compareMagoGrowth(left, right) {
        const growthA = left == null ? Number.POSITIVE_INFINITY : Number(left);
        const growthB = right == null ? Number.POSITIVE_INFINITY : Number(right);

        if (growthA < growthB) {
            return -1;
        }
        if (growthA > growthB) {
            return 1;
        }
        return 0;
    }

    matchesSearch(row, term) {
        const haystack = [
            row.accountName,
            row.region,
            row.area,
            row.specialty,
            row.category,
            row.accountType,
            row.externalId,
            row.externalIdClean,
            row.shippingStreet
        ]
            .filter(Boolean)
            .join(' ')
            .toLowerCase();
        return haystack.includes(term);
    }

    buildChipClass(row) {
        const classes = ['account-chip'];
        if (row.plannedDate) {
            classes.push('is-scheduled');
        }
        if (!this.canEdit) {
            classes.push('is-readonly');
        }
        return classes.join(' ');
    }

    formatPlannedDate(value) {
        if (!value) {
            return '';
        }
        const date = this.parsePlannedDateTime(value);
        const dateText = date.toLocaleDateString(undefined, {
            month: 'short',
            day: 'numeric',
            year: 'numeric'
        });
        const timeText = date.toLocaleTimeString(undefined, {
            hour: 'numeric',
            minute: '2-digit'
        });
        return `${dateText} at ${timeText}`;
    }

    getDatePart(value) {
        if (!value) {
            return '';
        }
        return value.trim().split(/[T ]/)[0];
    }

    extractTimeFromPlannedDate(value) {
        if (!value) {
            return DEFAULT_PLANNED_TIME;
        }
        const parts = value.trim().split(/[T ]/);
        if (parts.length < 2) {
            return DEFAULT_PLANNED_TIME;
        }
        const timeParts = parts[1].split(':');
        return `${timeParts[0].padStart(2, '0')}:${(timeParts[1] || '00').padStart(2, '0')}`;
    }

    parsePlannedDateTime(value) {
        const normalized = value.trim().replace('T', ' ');
        const [datePart, timePart = `${DEFAULT_PLANNED_TIME}:00`] = normalized.split(' ');
        const [year, month, day] = datePart.split('-').map(Number);
        const [hour, minute] = timePart.split(':').map(Number);
        return new Date(year, month - 1, day, hour || 0, minute || 0, 0);
    }

    buildPlannedDateTimeValue(isoDate, plannedTime) {
        const time = plannedTime || DEFAULT_PLANNED_TIME;
        const [hour, minute] = time.split(':');
        return `${isoDate} ${hour.padStart(2, '0')}:${(minute || '00').padStart(2, '0')}:00`;
    }

    formatScheduleDateLabel(isoDate) {
        if (!isoDate) {
            return '';
        }
        const date = this.parseIsoDate(isoDate);
        return date.toLocaleDateString(undefined, {
            weekday: 'long',
            month: 'long',
            day: 'numeric',
            year: 'numeric'
        });
    }

    buildCalendar() {
        if (!this.context?.minDate || !this.context?.maxDate) {
            this.calendarWeeks = [];
            return;
        }

        const start = this.parseIsoDate(this.context.minDate);
        const end = this.parseIsoDate(this.context.maxDate);
        const firstDay = new Date(start.getFullYear(), start.getMonth(), 1);
        const leadingBlanks = firstDay.getDay();
        const daysInMonth = end.getDate();

        const cells = [];
        for (let i = 0; i < leadingBlanks; i += 1) {
            cells.push({ key: `blank-${i}`, isBlank: true });
        }
        for (let day = 1; day <= daysInMonth; day += 1) {
            const isoDate = this.toIsoDate(start.getFullYear(), start.getMonth(), day);
            const visits = this.getVisitsForDate(isoDate);
            const isPlanable = this.isPlanableDate(isoDate);
            cells.push({
                key: isoDate,
                isBlank: false,
                dayNumber: day,
                isoDate,
                visits,
                visitCount: visits.length,
                isPlanable,
                dropClass: this.buildDayDropClass(isoDate, isPlanable)
            });
        }

        const weeks = [];
        for (let i = 0; i < cells.length; i += 7) {
            const weekCells = cells.slice(i, i + 7);
            while (weekCells.length < 7) {
                weekCells.push({ key: `pad-${i}-${weekCells.length}`, isBlank: true });
            }
            weeks.push({
                key: `week-${i}`,
                days: weekCells
            });
        }
        this.calendarWeeks = weeks;
    }

    getVisitsForDate(isoDate) {
        return (this.accountRows || [])
            .filter((row) => this.getDatePart(row.plannedDate) === isoDate)
            .map((row) => ({
                key: `${row.assignedUserVisitsId}-${isoDate}`,
                accountName: row.accountName,
                assignedUserVisitsId: row.assignedUserVisitsId,
                visitTitle: row.plannedDate
                    ? `${row.accountName} — ${this.formatPlannedDate(row.plannedDate)}`
                    : row.accountName
            }));
    }

    refreshCalendarVisits() {
        this.calendarWeeks = (this.calendarWeeks || []).map((week) => ({
            ...week,
            days: week.days.map((day) => {
                if (day.isBlank) {
                    return day;
                }
                const visits = this.getVisitsForDate(day.isoDate);
                const isPlanable = this.isPlanableDate(day.isoDate);
                return {
                    ...day,
                    visits,
                    visitCount: visits.length,
                    isPlanable,
                    dropClass: this.buildDayDropClass(day.isoDate, isPlanable)
                };
            })
        }));
    }

    parseIsoDate(iso) {
        const [year, month, day] = iso.split('-').map(Number);
        return new Date(year, month - 1, day);
    }

    toIsoDate(year, monthIndex, day) {
        const month = String(monthIndex + 1).padStart(2, '0');
        const dayText = String(day).padStart(2, '0');
        return `${year}-${month}-${dayText}`;
    }

    isRepOffDate(isoDate) {
        return !!isoDate && this.offDateSet?.has(isoDate);
    }

    buildDayDropClass(isoDate, isPlanable) {
        if (isPlanable) {
            return 'month-day';
        }
        if (this.isRepOffDate(isoDate)) {
            return 'month-day month-day_off';
        }
        return 'month-day month-day_past';
    }

    isPlanableDate(isoDate) {
        if (!isoDate) {
            return false;
        }
        if (this.isRepOffDate(isoDate)) {
            return false;
        }
        if (!this.context?.earliestPlanDate) {
            return true;
        }
        const target = this.parseIsoDate(isoDate);
        const earliest = this.parseIsoDate(this.context.earliestPlanDate);
        return target >= earliest;
    }

    normalizePlannedDateTime(value) {
        if (!value) {
            return '';
        }
        const normalized = value.trim().replace('T', ' ');
        const [datePart, timePart = '09:00:00'] = normalized.split(' ');
        const [hour, minute, second = '00'] = timePart.split(':');
        return `${datePart} ${hour.padStart(2, '0')}:${(minute || '00').padStart(2, '0')}:${(second || '00').padStart(2, '0')}`;
    }

    hasPlannedSlotConflict(auvId, plannedDateTime) {
        const slotKey = this.normalizePlannedDateTime(plannedDateTime);
        return (this.accountRows || []).some(
            (row) =>
                row.assignedUserVisitsId !== auvId &&
                row.plannedDate &&
                this.normalizePlannedDateTime(row.plannedDate) === slotKey
        );
    }

    setPlannedDateTime(auvId, plannedDateTime) {
        const isoDate = this.getDatePart(plannedDateTime);
        if (this.isRepOffDate(isoDate)) {
            this.showToast('Validation', 'Visits cannot be planned on the rep\'s days off.', 'warning');
            return false;
        }
        if (!this.isPlanableDate(isoDate)) {
            this.showToast('Validation', 'Visits can only be planned for future dates.', 'warning');
            return false;
        }
        if (this.hasPlannedSlotConflict(auvId, plannedDateTime)) {
            this.showToast(
                'Validation',
                'Two accounts cannot be scheduled for the same day and time. Please choose a different time.',
                'warning'
            );
            return false;
        }
        this.accountRows = this.accountRows.map((row) =>
            row.assignedUserVisitsId === auvId ? { ...row, plannedDate: plannedDateTime } : row
        );
        this.refreshCalendarVisits();
        this.markPlanChanged();
        return true;
    }

    clearPlannedDate(auvId) {
        const account = this.accountRows.find((row) => row.assignedUserVisitsId === auvId);
        if (!account?.plannedDate) {
            return;
        }
        this.accountRows = this.accountRows.map((row) =>
            row.assignedUserVisitsId === auvId ? { ...row, plannedDate: '' } : row
        );
        this.refreshCalendarVisits();
        this.markPlanChanged();
    }

    isCalendarVisitDrag() {
        return (
            this.dragPayload?.dragSource === 'calendar' &&
            !!this.getDatePart(this.dragPayload?.account?.plannedDate)
        );
    }

    openScheduleModal(auvId, isoDate) {
        const account = this.accountRows.find((row) => row.assignedUserVisitsId === auvId);
        const isEditing = this.getDatePart(account?.plannedDate) === isoDate;
        this.pendingSchedule = {
            auvId,
            isoDate,
            accountName: account?.accountName || 'Account',
            dateLabel: this.formatScheduleDateLabel(isoDate),
            plannedTime: this.extractTimeFromPlannedDate(account?.plannedDate),
            modalTitle: isEditing ? 'Edit visit time' : 'Schedule visit'
        };
    }

    closeScheduleModal() {
        this.pendingSchedule = null;
    }

    handleScheduleTimeChange(event) {
        if (!this.pendingSchedule) {
            return;
        }
        this.pendingSchedule = {
            ...this.pendingSchedule,
            plannedTime: event.detail.value || DEFAULT_PLANNED_TIME
        };
    }

    handleScheduleCancel() {
        this.closeScheduleModal();
    }

    handleModalClick(event) {
        event.stopPropagation();
    }

    handleScheduleConfirm() {
        if (!this.pendingSchedule) {
            return;
        }
        const plannedDateTime = this.buildPlannedDateTimeValue(
            this.pendingSchedule.isoDate,
            this.pendingSchedule.plannedTime
        );
        if (this.setPlannedDateTime(this.pendingSchedule.auvId, plannedDateTime)) {
            this.closeScheduleModal();
        }
    }

    handleAccountSearch(event) {
        this.accountSearch = event.detail.value || '';
    }

    handleMagoSortChange(event) {
        this.magoSortDirection = event.detail.value || MAGO_SORT_ASC;
    }

    async handlePreviousMonth() {
        await this.shiftSelectedMonth(-1);
    }

    async handleNextMonth() {
        await this.shiftSelectedMonth(1);
    }

    async shiftSelectedMonth(delta) {
        const currentIndex = this.currentPlanMonthIndex;
        if (currentIndex < 0) {
            return;
        }
        const nextIndex = currentIndex + delta;
        if (nextIndex < 0 || nextIndex >= this.navigablePlanMonths.length) {
            return;
        }
        if (this.canEdit && this.isDirty) {
            await this.flushAutoSave({ silent: true });
        }
        const targetMonth = this.navigablePlanMonths[nextIndex];
        this.selectedPlanYear = targetMonth.year;
        this.selectedPlanMonth = targetMonth.month;
        this.isLoading = true;
    }

    handleToggleExpand(event) {
        event.stopPropagation();
        const auvId = event.currentTarget.dataset.auvId;
        if (!auvId) {
            return;
        }
        const isExpanded = !!this.expandedByAuvId[auvId];
        this.expandedByAuvId = {
            ...this.expandedByAuvId,
            [auvId]: !isExpanded
        };
    }

    handleAccountDragStart(event, dragSource = 'sidebar') {
        if (!this.canEdit) {
            event.preventDefault();
            return;
        }
        const auvId = event.currentTarget.dataset.auvId;
        const account = this.accountRows.find((row) => row.assignedUserVisitsId === auvId);
        if (!account) {
            return;
        }
        this.dragPayload = {
            kind: DRAG_TYPE_ACCOUNT,
            assignedUserVisitsId: auvId,
            account,
            dragSource
        };
        event.dataTransfer.effectAllowed = this.getDatePart(account.plannedDate) ? 'move' : 'copy';
        event.dataTransfer.setData('text/plain', auvId);
        event.stopPropagation();
    }

    handleVisitDragStart(event) {
        this.handleAccountDragStart(event, 'calendar');
    }

    handleVisitClick(event) {
        event.stopPropagation();
        if (!this.canEdit || this.suppressVisitClick) {
            return;
        }
        const auvId = event.currentTarget.dataset.auvId;
        const isoDate = event.currentTarget.dataset.date;
        if (!auvId || !isoDate) {
            return;
        }
        this.openScheduleModal(auvId, isoDate);
    }

    handleDragOver(event) {
        if (!this.canEdit || this.dragPayload?.kind !== DRAG_TYPE_ACCOUNT) {
            return;
        }
        const isoDate = event.currentTarget.dataset.date;
        if (!this.isPlanableDate(isoDate)) {
            return;
        }
        event.preventDefault();
        event.dataTransfer.dropEffect = this.getDatePart(this.dragPayload?.account?.plannedDate)
            ? 'move'
            : 'copy';
        event.currentTarget.classList.add('calendar-drop-target');
    }

    handleDragLeave(event) {
        event.currentTarget.classList.remove('calendar-drop-target');
    }

    handleCalendarDrop(event) {
        event.preventDefault();
        event.currentTarget.classList.remove('calendar-drop-target');
        if (!this.canEdit) {
            return;
        }
        const isoDate = event.currentTarget.dataset.date;
        const auvId = this.dragPayload?.assignedUserVisitsId || event.dataTransfer.getData('text/plain');
        if (!isoDate || !auvId) {
            return;
        }
        this.openScheduleModal(auvId, isoDate);
        this.dragPayload = null;
    }

    handleSidebarDragOver(event) {
        if (!this.canEdit || !this.isCalendarVisitDrag()) {
            return;
        }
        event.preventDefault();
        event.dataTransfer.dropEffect = 'move';
        event.currentTarget.classList.add('sidebar-drop-target');
    }

    handleSidebarDragLeave(event) {
        event.currentTarget.classList.remove('sidebar-drop-target');
    }

    handleSidebarDrop(event) {
        event.preventDefault();
        event.currentTarget.classList.remove('sidebar-drop-target');
        if (!this.canEdit || !this.isCalendarVisitDrag()) {
            return;
        }
        const auvId =
            this.dragPayload?.assignedUserVisitsId || event.dataTransfer.getData('text/plain');
        if (!auvId) {
            return;
        }
        this.clearPlannedDate(auvId);
        this.dragPayload = null;
    }

    handleDragEnd() {
        this.suppressVisitClick = true;
        this.dragPayload = null;
        this.template.querySelectorAll('.calendar-drop-target, .sidebar-drop-target').forEach((el) => {
            el.classList.remove('calendar-drop-target', 'sidebar-drop-target');
        });
        // Browsers fire click after dragend; ignore that one click.
        window.setTimeout(() => {
            this.suppressVisitClick = false;
        }, 0);
    }

    buildLineInputs() {
        return this.accountRows.map((row) => ({
            assignedUserVisitsId: row.assignedUserVisitsId,
            accountId: row.accountId,
            plannedDate: row.plannedDate || null,
            priorityGrowth: row.priorityGrowth
        }));
    }

    buildScheduledLineInputs() {
        return this.accountRows
            .filter((row) => row.plannedDate)
            .map((row) => ({
                assignedUserVisitsId: row.assignedUserVisitsId,
                accountId: row.accountId,
                plannedDate: row.plannedDate,
                priorityGrowth: row.priorityGrowth
            }));
    }

    async persistDraft({ silent = true } = {}) {
        if (!this.canEdit) {
            return;
        }
        if (this.isSaving) {
            this.saveQueued = true;
            return;
        }

        this.isSaving = true;
        this.saveState = 'saving';
        try {
            this.planId = await saveDraftPlan({
                planId: this.planId,
                planYear: this.context.planYear,
                planMonth: this.context.planMonth,
                lines: this.buildLineInputs()
            });
            this.isDirty = false;
            this.saveState = 'saved';
            const cacheKey = this.getCacheKey();
            if (cacheKey) {
                clearPlanCache(userId, cacheKey.planYear, cacheKey.planMonth);
            }
            window.clearTimeout(this.savedStatusTimer);
            this.savedStatusTimer = window.setTimeout(() => {
                if (this.saveState === 'saved') {
                    this.saveState = 'idle';
                }
            }, SAVED_STATUS_HIDE_MS);
        } catch (error) {
            this.saveState = 'error';
            this.cacheCurrentPlan();
            this.showToast('Error', this.reduceError(error), 'error');
            this.scheduleAutoSave(AUTO_SAVE_DEBOUNCE_MS * 4);
        } finally {
            this.isSaving = false;
            if (this.saveQueued || this.isDirty) {
                this.saveQueued = false;
                this.scheduleAutoSave(0);
            }
        }
    }

    async handleSubmit() {
        const lines = this.buildScheduledLineInputs();
        if (lines.length === 0) {
            this.showToast(
                'Validation',
                'Add at least one planned visit before submitting.',
                'warning'
            );
            return;
        }

        try {
            await this.flushAutoSave({ silent: true });
            this.isSaving = true;
            this.planId = await submitPlan({
                planId: this.planId,
                planYear: this.context.planYear,
                planMonth: this.context.planMonth,
                lines: this.buildScheduledLineInputs()
            });
            const cacheKey = this.getCacheKey();
            if (cacheKey) {
                clearPlanCache(userId, cacheKey.planYear, cacheKey.planMonth);
            }
            this.isDirty = false;
            this.saveState = 'idle';
            this.showToast('Success', 'Visit plan submitted to your manager.', 'success');
            await refreshApex(this.wiredResult);
        } catch (error) {
            this.showToast('Error', this.reduceError(error), 'error');
        } finally {
            this.isSaving = false;
        }
    }

    showToast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
    }

    reduceError(error) {
        if (Array.isArray(error?.body)) {
            return error.body.map((e) => e.message).join(', ');
        }
        return error?.body?.message || error?.message || 'Unknown error';
    }
}

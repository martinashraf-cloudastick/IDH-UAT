import { LightningElement, wire } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { refreshApex } from '@salesforce/apex';
import getPendingPlans from '@salesforce/apex/VisitPlanApprovalController.getPendingPlans';
import getPlanDetail from '@salesforce/apex/VisitPlanApprovalController.getPlanDetail';
import updatePlanItems from '@salesforce/apex/VisitPlanApprovalController.updatePlanItems';
import approvePlan from '@salesforce/apex/VisitPlanApprovalController.approvePlan';
import rejectPlan from '@salesforce/apex/VisitPlanApprovalController.rejectPlan';

const DRAG_TYPE_ACCOUNT = 'account';
const MAGO_SORT_ASC = 'asc';
const MAGO_SORT_DESC = 'desc';
const DEFAULT_PLANNED_TIME = '09:00';

export default class VisitPlanManagerReview extends LightningElement {
    pendingPlans = [];
    selectedPlanId;
    planDetail;
    planContext;
    accountRows = [];
    calendarWeeks = [];
    accountSearch = '';
    magoSortDirection = MAGO_SORT_ASC;
    rejectionReason = '';
    isListLoading = true;
    isDetailLoading = false;
    isProcessing = false;
    hasUnsavedChanges = false;
    wiredPendingResult;
    dragPayload;
    expandedByAuvId = {};
    pendingSchedule = null;
    suppressVisitClick = false;
    offDateSet = new Set();

    get showScheduleModal() {
        return !!this.pendingSchedule;
    }

    @wire(getPendingPlans)
    wiredPendingPlans(result) {
        this.wiredPendingResult = result;
        if (result.data) {
            this.pendingPlans = result.data;
            this.isListLoading = false;
            this.clearSelectionIfMissing();
        } else if (result.error) {
            this.isListLoading = false;
            this.showToast('Error', this.reduceError(result.error), 'error');
        }
    }

    get hasPendingPlans() {
        return this.pendingPlans && this.pendingPlans.length > 0;
    }

    get pendingCountLabel() {
        const count = this.pendingPlans?.length || 0;
        return `${count} pending`;
    }

    get displayPlans() {
        return (this.pendingPlans || []).map((plan) => ({
            ...plan,
            rowClass: this.buildRowClass(plan.planId),
            isSelected: plan.planId === this.selectedPlanId,
            metaLine: this.buildPlanMetaLine(plan)
        }));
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
                magoDisplay: row.magoDisplayLabel || this.formatGrowth(row.priorityGrowth)
            };
        });
    }

    get accountCountLabel() {
        const total = this.accountRows.length;
        const shown = this.displayAccounts.length;
        if (!total) {
            return 'No accounts';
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
        return !this.isDetailLoading && this.displayAccounts.length === 0;
    }

    get emptyAccountsHint() {
        if (!this.hasAccounts) {
            return 'No accounts in this plan.';
        }
        return 'No accounts match your search.';
    }

    get accountChipDraggable() {
        return this.canEditPlan;
    }

    get showDetail() {
        return this.planDetail != null && !this.isDetailLoading;
    }

    get showCalendar() {
        return this.planContext && this.planContext.minDate && this.planContext.maxDate;
    }

    get canEditPlan() {
        return this.showDetail && this.planDetail.status === 'Submitted';
    }

    get calendarTitle() {
        return this.planContext?.planMonthLabel || this.planDetail?.planMonthLabel || 'Plan month';
    }

    get calendarToolbarHint() {
        return 'Blue accounts are already scheduled. Drag white accounts onto working days. Grayed-out days are the rep\'s days off. Drag visits back here to remove them, or drag visits to reschedule.';
    }

    get detailSubtitle() {
        if (!this.planDetail) {
            return '';
        }
        const visitCount = this.accountRows.filter((row) => row.plannedDate).length;
        const visitLabel = visitCount === 1 ? '1 planned visit' : `${visitCount} planned visits`;
        const unsaved = this.hasUnsavedChanges ? ' · Unsaved changes' : '';
        return `${this.planDetail.planMonthLabel} · ${visitLabel} · Status: ${this.planDetail.status}${unsaved}`;
    }

    get saveDisabled() {
        return this.isProcessing || !this.hasUnsavedChanges;
    }

    buildRowClass(planId) {
        const classes = ['request-row'];
        if (planId === this.selectedPlanId) {
            classes.push('is-selected');
        }
        return classes.join(' ');
    }

    buildPlanMetaLine(plan) {
        const parts = [];
        const visitCount = plan.itemCount || 0;
        parts.push(visitCount === 1 ? '1 visit' : `${visitCount} visits`);
        if (plan.submittedDate) {
            parts.push(`Submitted ${this.formatSubmittedDate(plan.submittedDate)}`);
        }
        return parts.join(' · ');
    }

    formatSubmittedDate(value) {
        if (!value) {
            return '';
        }
        const date = new Date(value);
        return date.toLocaleDateString(undefined, {
            month: 'short',
            day: 'numeric',
            year: 'numeric'
        });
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
        return classes.join(' ');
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
        if (!this.planContext?.minDate || !this.planContext?.maxDate) {
            this.calendarWeeks = [];
            return;
        }

        const start = this.parseIsoDate(this.planContext.minDate);
        const end = this.parseIsoDate(this.planContext.maxDate);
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
        if (!this.planContext?.earliestPlanDate) {
            return true;
        }
        const target = this.parseIsoDate(isoDate);
        const earliest = this.parseIsoDate(this.planContext.earliestPlanDate);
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
        this.hasUnsavedChanges = true;
        this.refreshCalendarVisits();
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
        this.hasUnsavedChanges = true;
        this.refreshCalendarVisits();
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
        if (!this.canEditPlan) {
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
        if (!this.canEditPlan || this.suppressVisitClick) {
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
        if (!this.canEditPlan || this.dragPayload?.kind !== DRAG_TYPE_ACCOUNT) {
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
        if (!this.canEditPlan) {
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
        if (!this.canEditPlan || !this.isCalendarVisitDrag()) {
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
        if (!this.canEditPlan || !this.isCalendarVisitDrag()) {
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

    applyPlanDetail(data) {
        this.planDetail = data;
        this.planContext = data.context;
        this.offDateSet = new Set(data.context?.repOffDates || []);
        this.accountRows = (data.items || []).map((row) => ({
            ...row,
            plannedDate: row.plannedDate || ''
        }));
        this.accountSearch = '';
        this.expandedByAuvId = {};
        this.hasUnsavedChanges = false;
        this.buildCalendar();
    }

    async handlePlanSelect(event) {
        const planId = event.currentTarget.dataset.planId;
        if (!planId || planId === this.selectedPlanId) {
            return;
        }

        this.selectedPlanId = planId;
        this.rejectionReason = '';
        this.isDetailLoading = true;
        this.planDetail = null;
        this.planContext = null;
        this.accountRows = [];
        this.calendarWeeks = [];

        try {
            const detail = await getPlanDetail({ planId: this.selectedPlanId });
            this.applyPlanDetail(detail);
        } catch (error) {
            this.showToast('Error', this.reduceError(error), 'error');
            this.planDetail = null;
            this.selectedPlanId = null;
        } finally {
            this.isDetailLoading = false;
        }
    }

    handleReasonChange(event) {
        this.rejectionReason = event.detail.value;
    }

    async handleSaveChanges() {
        if (!this.selectedPlanId) {
            return;
        }
        this.isProcessing = true;
        try {
            await updatePlanItems({
                planId: this.selectedPlanId,
                lines: this.buildLineInputs()
            });
            this.hasUnsavedChanges = false;
            this.showToast('Success', 'Plan changes saved.', 'success');
        } catch (error) {
            this.showToast('Error', this.reduceError(error), 'error');
        } finally {
            this.isProcessing = false;
        }
    }

    async handleApprove() {
        if (!this.selectedPlanId) {
            return;
        }
        const scheduledCount = this.accountRows.filter((row) => row.plannedDate).length;
        if (scheduledCount === 0) {
            this.showToast('Validation', 'At least one visit must be scheduled before approval.', 'warning');
            return;
        }

        this.isProcessing = true;
        try {
            if (this.hasUnsavedChanges) {
                await updatePlanItems({
                    planId: this.selectedPlanId,
                    lines: this.buildLineInputs()
                });
                this.hasUnsavedChanges = false;
            }
            await approvePlan({ planId: this.selectedPlanId });
            this.showToast('Success', 'Visit plan approved and visits created.', 'success');
            this.resetSelection();
            await refreshApex(this.wiredPendingResult);
        } catch (error) {
            this.showToast('Error', this.reduceError(error), 'error');
        } finally {
            this.isProcessing = false;
        }
    }

    async handleReject() {
        if (!this.selectedPlanId) {
            return;
        }
        if (!this.rejectionReason?.trim()) {
            this.showToast('Validation', 'Enter a rejection reason before rejecting.', 'warning');
            return;
        }
        this.isProcessing = true;
        try {
            await rejectPlan({
                planId: this.selectedPlanId,
                rejectionReason: this.rejectionReason
            });
            this.showToast('Success', 'Visit plan rejected.', 'success');
            this.resetSelection();
            await refreshApex(this.wiredPendingResult);
        } catch (error) {
            this.showToast('Error', this.reduceError(error), 'error');
        } finally {
            this.isProcessing = false;
        }
    }

    clearSelectionIfMissing() {
        if (!this.selectedPlanId) {
            return;
        }
        const stillPending = (this.pendingPlans || []).some(
            (plan) => plan.planId === this.selectedPlanId
        );
        if (!stillPending) {
            this.resetSelection();
        }
    }

    resetSelection() {
        this.selectedPlanId = null;
        this.planDetail = null;
        this.planContext = null;
        this.accountRows = [];
        this.calendarWeeks = [];
        this.rejectionReason = '';
        this.hasUnsavedChanges = false;
        this.pendingSchedule = null;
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

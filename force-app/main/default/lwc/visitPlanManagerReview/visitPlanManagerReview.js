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
const AUTO_SAVE_DEBOUNCE_MS = 800;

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
    isSavingDraft = false;
    hasUnsavedChanges = false;
    autoSaveTimer;
    saveQueued = false;
    wiredPendingResult;
    dragPayload;
    expandedByAuvId = {};
    suppressVisitClick = false;
    offDateSet = new Set();
    selectedViewYear = null;
    selectedViewMonth = null;
    anchorPlanYear = null;
    anchorPlanMonth = null;
    materializedVisitKeys = new Set();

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

    get navigablePlanMonths() {
        const browseable = this.planContext?.browseablePlanMonths;
        if (browseable && browseable.length > 0) {
            return browseable;
        }
        return this.planContext?.allowedPlanMonths || [];
    }

    get currentPlanMonthIndex() {
        const year = this.planContext?.planYear;
        const month = this.planContext?.planMonth;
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

    get showMonthNavigation() {
        return this.navigablePlanMonths.length > 1;
    }

    get isViewingAnchorPlanMonth() {
        if (!this.planContext || this.anchorPlanYear == null || this.anchorPlanMonth == null) {
            return true;
        }
        return (
            Number(this.planContext.planYear) === Number(this.anchorPlanYear) &&
            Number(this.planContext.planMonth) === Number(this.anchorPlanMonth)
        );
    }

    get isViewingEditablePlanMonth() {
        const year = this.planContext?.planYear;
        const month = this.planContext?.planMonth;
        if (year == null || month == null) {
            return false;
        }
        return this.navigablePlanMonths.some(
            (entry) => Number(entry.year) === Number(year) && Number(entry.month) === Number(month)
        );
    }

    get canEditPlan() {
        return (
            this.showDetail &&
            this.planDetail.status === 'Submitted' &&
            this.isViewingEditablePlanMonth
        );
    }

    get calendarTitle() {
        return this.planContext?.planMonthLabel || this.planDetail?.planMonthLabel || 'Plan month';
    }

    get calendarToolbarHint() {
        if (!this.isViewingAnchorPlanMonth) {
            return 'You can edit visits in this calendar month. Approve or reject applies to the submitted plan month shown above.';
        }
        return 'Green visits are manager-approved and cannot be changed. Blue visits are scheduled pending approval. Drag white accounts onto working days. Grayed-out days are the rep\'s days off.';
    }

    isMaterializedKeyInPlanMonth(key) {
        if (!key) {
            return false;
        }
        const min = this.planContext?.minDate;
        const max = this.planContext?.maxDate;
        if (!min || !max) {
            return true;
        }
        const datePart = String(key).split('|')[1];
        return !!datePart && datePart >= min && datePart <= max;
    }

    normalizeAccountIdKey(accountId) {
        if (!accountId) {
            return '';
        }
        return String(accountId).substring(0, 15).toLowerCase();
    }

    visitKeyMatchesAccount(accountId, key) {
        if (!accountId || !key) {
            return false;
        }
        const parts = String(key).split('|');
        if (parts.length < 2 || !parts[0]) {
            return false;
        }
        return this.normalizeAccountIdKey(accountId) === this.normalizeAccountIdKey(parts[0]);
    }

    isApprovedVisit(accountId, plannedDate) {
        if (!accountId) {
            return false;
        }
        const datePart = this.getDatePart(plannedDate);
        if (!datePart) {
            return false;
        }
        for (const key of this.materializedVisitKeys || []) {
            if (!this.visitKeyMatchesAccount(accountId, key)) {
                continue;
            }
            if (!this.isMaterializedKeyInPlanMonth(key)) {
                continue;
            }
            const keyDate = String(key).split('|')[1];
            if (keyDate === datePart) {
                return true;
            }
        }
        return false;
    }

    hasMaterializedVisitForAccount(accountId) {
        if (!accountId) {
            return false;
        }
        for (const key of this.materializedVisitKeys || []) {
            if (
                this.visitKeyMatchesAccount(accountId, key) &&
                this.isMaterializedKeyInPlanMonth(key)
            ) {
                return true;
            }
        }
        return false;
    }

    get reviewActionsDisabled() {
        return this.isProcessing || this.planDetail?.status !== 'Submitted';
    }

    get detailSubtitle() {
        if (!this.planDetail) {
            return '';
        }
        const visitCount = this.accountRows.filter((row) => row.plannedDate).length;
        const visitLabel = visitCount === 1 ? '1 planned visit' : `${visitCount} planned visits`;
        const windowLabel =
            this.planContext?.planMonthLabel || this.planDetail?.planMonthLabel || '';
        let saveState = '';
        if (this.isSavingDraft) {
            saveState = ' · Saving…';
        } else if (this.hasUnsavedChanges) {
            saveState = ' · Pending save';
        }
        return `${windowLabel} · ${visitLabel} · Status: ${this.planDetail.status}${saveState}`;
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
        const date = this.parsePlannedDate(value);
        return date.toLocaleDateString(undefined, {
            month: 'short',
            day: 'numeric',
            year: 'numeric'
        });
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
        if (row.plannedDate || this.hasMaterializedVisitForAccount(row.accountId)) {
            classes.push('is-scheduled');
        }
        if (
            (row.plannedDate && this.isApprovedVisit(row.accountId, row.plannedDate)) ||
            this.hasMaterializedVisitForAccount(row.accountId)
        ) {
            classes.push('is-approved-lock');
        }
        return classes.join(' ');
    }

    getDatePart(value) {
        if (!value) {
            return '';
        }
        return value.trim().split(/[T ]/)[0];
    }

    parsePlannedDate(value) {
        const isoDate = this.getDatePart(value);
        if (!isoDate) {
            return null;
        }
        const [year, month, day] = isoDate.split('-').map(Number);
        return new Date(year, month - 1, day);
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
            .map((row) => {
                const approved = this.isApprovedVisit(row.accountId, row.plannedDate);
                const classes = ['calendar-visit-chip'];
                if (approved) {
                    classes.push('calendar-visit-chip_locked');
                }
                return {
                    key: `${row.assignedUserVisitsId}-${isoDate}`,
                    accountName: row.accountName,
                    assignedUserVisitsId: row.assignedUserVisitsId,
                    chipClass: classes.join(' '),
                    isDraggable: this.canEditPlan && !approved,
                    visitTitle: row.plannedDate
                        ? `${row.accountName} — ${this.formatPlannedDate(row.plannedDate)}${
                              approved ? ' (approved)' : ' (pending approval)'
                          }`
                        : row.accountName
                };
            });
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

    /** Compare YYYY-MM-DD strings (calendar days); avoids TZ bugs from Date object comparison. */
    compareIsoCalendarDates(isoA, isoB) {
        const a = (isoA && String(isoA).split(/[T ]/)[0]) || '';
        const b = (isoB && String(isoB).split(/[T ]/)[0]) || '';
        return a.localeCompare(b);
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
        return this.compareIsoCalendarDates(isoDate, this.planContext.earliestPlanDate) >= 0;
    }

    setPlannedDate(auvId, isoDate) {
        if (!isoDate) {
            return false;
        }
        if (this.isRepOffDate(isoDate)) {
            this.showToast('Validation', 'Visits cannot be planned on the rep\'s days off.', 'warning');
            return false;
        }
        if (!this.isPlanableDate(isoDate)) {
            this.showToast(
                'Validation',
                'That date can’t be used. Schedule within the plan month and not on the rep’s days off.',
                'warning'
            );
            return false;
        }
        this.accountRows = this.accountRows.map((row) =>
            row.assignedUserVisitsId === auvId ? { ...row, plannedDate: isoDate } : row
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

    markPlanChanged() {
        this.hasUnsavedChanges = true;
        this.scheduleAutoSave();
    }

    scheduleAutoSave(delayMs = AUTO_SAVE_DEBOUNCE_MS) {
        if (!this.canEditPlan || !this.selectedPlanId) {
            return;
        }
        window.clearTimeout(this.autoSaveTimer);
        this.autoSaveTimer = window.setTimeout(() => {
            this.persistDraft({ silent: true });
        }, delayMs);
    }

    async flushAutoSave({ silent = true } = {}) {
        window.clearTimeout(this.autoSaveTimer);
        if (!this.hasUnsavedChanges) {
            return;
        }
        await this.persistDraft({ silent });
    }

    async persistDraft({ silent = true } = {}) {
        if (!this.canEditPlan || !this.selectedPlanId) {
            return;
        }
        if (this.isSavingDraft) {
            this.saveQueued = true;
            return;
        }
        this.isSavingDraft = true;
        try {
            await updatePlanItems({
                planId: this.selectedPlanId,
                viewYear: this.planContext?.planYear ?? this.selectedViewYear,
                viewMonth: this.planContext?.planMonth ?? this.selectedViewMonth,
                lines: this.buildLineInputs()
            });
            this.hasUnsavedChanges = false;
            await this.refreshPlanTotals();
        } catch (error) {
            if (!silent) {
                this.showToast('Error', this.reduceError(error), 'error');
            }
        } finally {
            this.isSavingDraft = false;
            if (this.saveQueued) {
                this.saveQueued = false;
                if (this.hasUnsavedChanges) {
                    this.scheduleAutoSave(0);
                }
            }
        }
    }

    async refreshPlanTotals() {
        if (!this.selectedPlanId) {
            return;
        }
        try {
            const detail = await getPlanDetail({
                planId: this.selectedPlanId,
                viewYear: this.selectedViewYear,
                viewMonth: this.selectedViewMonth
            });
            if (this.planDetail) {
                this.planDetail = {
                    ...this.planDetail,
                    totalPlannedVisits: detail.totalPlannedVisits,
                    qualifyingWindowLabel: detail.qualifyingWindowLabel
                };
            }
        } catch (error) {
            // Totals refresh is best-effort after save.
        }
    }

    isCalendarVisitDrag() {
        return (
            this.dragPayload?.dragSource === 'calendar' &&
            !!this.getDatePart(this.dragPayload?.account?.plannedDate)
        );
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
        this.setPlannedDate(auvId, isoDate);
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
        return this.accountRows
            .filter((row) => row.plannedDate || row.planItemId)
            .map((row) => ({
                assignedUserVisitsId: row.assignedUserVisitsId,
                accountId: row.accountId,
                plannedDate: row.plannedDate || null,
                priorityGrowth: row.priorityGrowth
            }));
    }

    applyPlanDetail(data) {
        this.planDetail = data;
        this.planContext = data.context;
        if (data.anchorPlanYear != null && data.anchorPlanMonth != null) {
            this.anchorPlanYear = data.anchorPlanYear;
            this.anchorPlanMonth = data.anchorPlanMonth;
        }
        if (data.context?.planYear != null && data.context?.planMonth != null) {
            this.selectedViewYear = data.context.planYear;
            this.selectedViewMonth = data.context.planMonth;
        }
        this.offDateSet = new Set(data.context?.repOffDates || []);
        this.materializedVisitKeys = new Set(data.context?.materializedVisitKeys || []);
        this.accountRows = (data.items || []).map((row) => ({
            ...row,
            plannedDate: row.plannedDate || ''
        }));
        this.accountSearch = '';
        this.expandedByAuvId = {};
        this.hasUnsavedChanges = false;
        this.buildCalendar();
    }

    async loadPlanDetail({ showSpinner = true } = {}) {
        if (!this.selectedPlanId) {
            return;
        }
        if (showSpinner) {
            this.isDetailLoading = true;
        }
        try {
            const detail = await getPlanDetail({
                planId: this.selectedPlanId,
                viewYear: this.selectedViewYear,
                viewMonth: this.selectedViewMonth
            });
            this.applyPlanDetail(detail);
        } catch (error) {
            this.showToast('Error', this.reduceError(error), 'error');
            if (showSpinner) {
                this.planDetail = null;
                this.selectedPlanId = null;
            }
        } finally {
            if (showSpinner) {
                this.isDetailLoading = false;
            }
        }
    }

    async handlePlanSelect(event) {
        const planId = event.currentTarget.dataset.planId;
        if (!planId || planId === this.selectedPlanId) {
            return;
        }

        await this.flushAutoSave({ silent: true });

        this.selectedPlanId = planId;
        this.selectedViewYear = null;
        this.selectedViewMonth = null;
        this.anchorPlanYear = null;
        this.anchorPlanMonth = null;
        this.rejectionReason = '';
        this.planDetail = null;
        this.planContext = null;
        this.accountRows = [];
        this.calendarWeeks = [];

        await this.loadPlanDetail({ showSpinner: true });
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
        await this.flushAutoSave({ silent: true });
        const targetMonth = this.navigablePlanMonths[nextIndex];
        this.selectedViewYear = targetMonth.year;
        this.selectedViewMonth = targetMonth.month;
        await this.loadPlanDetail({ showSpinner: false });
    }

    handleReasonChange(event) {
        this.rejectionReason = event.detail.value;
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
                await this.flushAutoSave({ silent: true });
            }
            const result = await approvePlan({ planId: this.selectedPlanId });
            const message = result?.visitsCreatedAsync
                ? 'Visit plan approved. Visits are being created on the rep calendar (this may take a minute).'
                : 'Visit plan approved and visits created.';
            this.showToast('Success', message, 'success');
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
        this.selectedViewYear = null;
        this.selectedViewMonth = null;
        this.anchorPlanYear = null;
        this.anchorPlanMonth = null;
        this.planDetail = null;
        this.planContext = null;
        this.accountRows = [];
        this.calendarWeeks = [];
        this.rejectionReason = '';
        this.hasUnsavedChanges = false;
        window.clearTimeout(this.autoSaveTimer);
    }

    showToast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
    }

    reduceError(error) {
        const messages = [];
        const push = (value) => {
            if (value && !messages.includes(value)) {
                messages.push(String(value));
            }
        };

        if (Array.isArray(error?.body)) {
            error.body.forEach((entry) => push(entry?.message));
        }

        let body = error?.body;
        if (typeof body === 'string') {
            try {
                body = JSON.parse(body);
            } catch (parseError) {
                push(body);
                body = null;
            }
        }

        if (body?.pageErrors?.length) {
            body.pageErrors.forEach((entry) => push(entry?.message));
        }
        if (body?.fieldErrors) {
            Object.values(body.fieldErrors).forEach((entries) => {
                (entries || []).forEach((entry) => push(entry?.message));
            });
        }
        if (body?.output?.errors?.length) {
            body.output.errors.forEach((entry) => push(entry?.message));
        }

        push(body?.output?.message);
        push(body?.exceptionMessage);
        if (body?.message && body.message !== 'Script-thrown exception') {
            push(body.message);
        }
        push(error?.statusText);
        push(error?.message);
        if (error?.status === 500 || String(error?.body)?.includes('Server Error')) {
            push(
                'The server could not complete this action. If you were approving, wait a minute and refresh—the plan may still process.'
            );
        }

        if (messages.length) {
            return messages.join(' ');
        }
        return 'Unknown error';
    }
}

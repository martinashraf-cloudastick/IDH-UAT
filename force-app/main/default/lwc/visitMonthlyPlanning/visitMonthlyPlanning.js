import { LightningElement } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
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
    isSubmitting = false;
    isDirty = false;
    saveState = 'idle';
    autoSaveTimer;
    savedStatusTimer;
    saveQueued = false;
    planningLoadId = 0;
    dragPayload;
    dragSourceChip;
    expandedByAuvId = {};
    selectedPlanYear = null;
    selectedPlanMonth = null;
    suppressVisitClick = false;
    offDateSet = new Set();
    materializedVisitKeys = new Set();
    pendingPlanVisitKeys = new Set();
    selectedScheduleAuvId = null;
    dayDetailIsoDate = null;
    dayDetailMoveAuvId = null;
    dayDetailMoveTargetDate = '';
    pendingMoveAuvId = null;
    pendingMoveAccountName = '';
    tapToScheduleEnabled = false;
    _tapModeMediaQuery;
    _tapModeListener;

    connectedCallback() {
        this.bindTapScheduleModeListener();
        this.reloadPlanningData();
    }

    disconnectedCallback() {
        if (this._tapModeMediaQuery && this._tapModeListener) {
            if (this._tapModeMediaQuery.removeEventListener) {
                this._tapModeMediaQuery.removeEventListener('change', this._tapModeListener);
            } else if (this._tapModeMediaQuery.removeListener) {
                this._tapModeMediaQuery.removeListener(this._tapModeListener);
            }
        }
        this._tapModeMediaQuery = null;
        this._tapModeListener = null;
    }

    bindTapScheduleModeListener() {
        if (typeof window === 'undefined' || !window.matchMedia) {
            this.tapToScheduleEnabled = false;
            return;
        }
        this._tapModeMediaQuery = window.matchMedia('(max-width: 1024px), (pointer: coarse)');
        this._tapModeListener = () => {
            this.tapToScheduleEnabled = this._tapModeMediaQuery.matches;
            if (!this.tapToScheduleEnabled) {
                this.selectedScheduleAuvId = null;
            }
        };
        this.tapToScheduleEnabled = this._tapModeMediaQuery.matches;
        if (this._tapModeMediaQuery.addEventListener) {
            this._tapModeMediaQuery.addEventListener('change', this._tapModeListener);
        } else if (this._tapModeMediaQuery.addListener) {
            this._tapModeMediaQuery.addListener(this._tapModeListener);
        }
    }

    async reloadPlanningData({ showSpinner = true } = {}) {
        const loadId = ++this.planningLoadId;
        if (showSpinner) {
            this.isLoading = true;
        }
        try {
            const data = await getPlanningData({
                planYear: this.selectedPlanYear,
                planMonth: this.selectedPlanMonth
            });
            if (loadId !== this.planningLoadId) {
                return;
            }
            this.applyPlanningData(data);
            this.isLoading = !data?.context;
        } catch (error) {
            if (loadId !== this.planningLoadId) {
                return;
            }
            this.isLoading = false;
            this.showToast('Error', this.reduceError(error), 'error');
        }
    }

    get hasPlanningContext() {
        return !!this.context;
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
                magoDisplay: row.priorityGrowthDisplay || 'N/A',
                isDraggable:
                    this.canEdit &&
                    !this.isScheduleLocked(row.assignedUserVisitsId) &&
                    !this.tapToScheduleEnabled,
                dragHandleClass: this.buildDragHandleClass(row)
            };
        });
    }

    get showTapScheduleBanner() {
        return !!(this.tapToScheduleEnabled && this.canEdit && this.selectedScheduleAuvId);
    }

    get tapScheduleBannerMessage() {
        if (!this.selectedScheduleAuvId) {
            return '';
        }
        const row = this.accountRows.find(
            (account) => account.assignedUserVisitsId === this.selectedScheduleAuvId
        );
        const name = row?.accountName || 'Account';
        return `Selected: ${name}. Tap a working day on the calendar to schedule. Tap the account again to cancel.`;
    }

    get showPendingMoveBanner() {
        return !!(this.pendingMoveAuvId && this.canEdit);
    }

    get pendingMoveBannerMessage() {
        if (!this.pendingMoveAccountName) {
            return 'Tap a working day on the calendar to move this visit.';
        }
        return `Tap a working day on the calendar to move "${this.pendingMoveAccountName}".`;
    }

    get showDayDetailModal() {
        return !!this.dayDetailIsoDate;
    }

    get dayDetailTitle() {
        if (!this.dayDetailIsoDate) {
            return '';
        }
        const date = this.parseIsoDate(this.dayDetailIsoDate);
        return date.toLocaleDateString(undefined, {
            weekday: 'long',
            month: 'long',
            day: 'numeric',
            year: 'numeric'
        });
    }

    get dayDetailVisitRows() {
        if (!this.dayDetailIsoDate) {
            return [];
        }
        const iso = this.dayDetailIsoDate;
        return (this.accountRows || [])
            .filter((row) => this.getDatePart(row.plannedDate) === iso)
            .map((row) => {
                const approved = this.isApprovedVisit(row.accountId, row.plannedDate);
                const locked = this.isScheduleLocked(row.assignedUserVisitsId);
                const canChange = this.canEdit && !this.isAddOnly && !approved && !locked;
                return {
                    key: row.assignedUserVisitsId,
                    assignedUserVisitsId: row.assignedUserVisitsId,
                    accountName: row.accountName || 'Account',
                    specialtyDisplay: row.specialty || '',
                    statusLabel: approved ? 'Approved — cannot change' : 'Pending approval',
                    statusClass: approved
                        ? 'day-detail-visit-status day-detail-visit-status_approved'
                        : 'day-detail-visit-status day-detail-visit-status_pending',
                    canRemove: canChange,
                    canMove: canChange,
                    isMoveExpanded: this.dayDetailMoveAuvId === row.assignedUserVisitsId,
                    moveButtonLabel:
                        this.dayDetailMoveAuvId === row.assignedUserVisitsId
                            ? 'Cancel move'
                            : 'Move to another day'
                };
            });
    }

    get dayDetailIsEmpty() {
        return this.dayDetailVisitRows.length === 0;
    }

    get dayDetailCanScheduleSelected() {
        return (
            this.canEdit &&
            this.selectedScheduleAuvId &&
            this.dayDetailIsoDate &&
            this.isPlanableDate(this.dayDetailIsoDate) &&
            !this.isScheduleLocked(this.selectedScheduleAuvId)
        );
    }

    get dayDetailMoveDateMin() {
        return this.context?.minDate || '';
    }

    get dayDetailMoveDateMax() {
        return this.context?.maxDate || '';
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

    get isAddOnly() {
        return !!(this.context && this.context.addOnly);
    }

    get allowMultipleVisitsPerAccount() {
        return !!this.context?.allowMultipleVisitsPerAccount;
    }

    isMaterializedKeyInPlanMonth(key) {
        if (!key) {
            return false;
        }
        const min = this.context?.minDate;
        const max = this.context?.maxDate;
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

    isScheduleLocked(auvId) {
        const row = (this.accountRows || []).find((entry) => entry.assignedUserVisitsId === auvId);
        if (!row?.accountId) {
            return false;
        }
        const planned = this.getDatePart(row.plannedDate);
        const rowIsApprovedCommitment = !!(
            planned && this.isApprovedVisit(row.accountId, row.plannedDate)
        );
        const accountCommitted =
            !this.allowMultipleVisitsPerAccount &&
            this.hasMaterializedVisitForAccount(row.accountId);

        // Approved plan + open window: add-only — cannot change approved dates or add a second visit for the same account.
        if (this.isAddOnly) {
            if (rowIsApprovedCommitment) {
                return true;
            }
            return accountCommitted;
        }
        if (rowIsApprovedCommitment) {
            return true;
        }
        return accountCommitted;
    }

    get isPlanningWindowClosed() {
        return !!(this.context && !this.context.windowOpen);
    }

    get planningWindowTestModeMessage() {
        if (!this.context?.windowBypassEnabled) {
            return null;
        }
        return 'Test mode: Visit Planning Settings has the planning window bypass enabled. Approved plans reopen as draft when you save for testing; submitted plans stay locked.';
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
        if (this.tapToScheduleEnabled) {
            if (this.isAddOnly) {
                return 'Accounts — tap unscheduled, then tap a calendar day';
            }
            return 'Accounts — tap to select, then tap a calendar day';
        }
        if (this.isAddOnly) {
            return 'Accounts — drag unscheduled accounts to calendar';
        }
        return 'Accounts — drag to calendar';
    }

    get allowedPlanMonths() {
        return this.context?.allowedPlanMonths || [];
    }

    get editablePlanMonths() {
        if (this.context?.editablePlanMonths?.length) {
            return this.context.editablePlanMonths;
        }
        return this.allowedPlanMonths;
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
        if (this.editablePlanMonths.length > 0) {
            const labels = this.editablePlanMonths.map((entry) => entry.label).join(' and ');
            return `Plan visits for ${labels}`;
        }
        return `Plan visits for ${this.context.planMonthLabel}`;
    }

    get calendarTitle() {
        return this.context?.planMonthLabel || 'Plan month';
    }

    get calendarToolbarHint() {
        if (this.canEdit) {
            if (this.isAddOnly) {
                if (this.tapToScheduleEnabled) {
                    return 'This plan is approved. Tap an unscheduled account, then tap a working day to add a visit. Existing visits cannot be moved or removed.';
                }
                return 'This plan is approved. You can add visits for accounts that are not scheduled yet until the planning window closes. Existing visits cannot be moved or removed.';
            }
            if (this.tapToScheduleEnabled) {
                if (this.navigablePlanMonths.length > 1) {
                    return 'Tap an account, then tap a working day to schedule. Tap a day to open visits and see full account names. Use the arrows to browse other months (view-only).';
                }
                return 'Tap an account, then tap a working day to schedule. Tap any day to open visits, remove, or move them. Grayed-out days are the rep\'s days off.';
            }
            if (this.navigablePlanMonths.length > 1) {
                return 'Click a day to see full account names and manage visits. Use the arrows to browse other months (view-only). Drag and drop to schedule on desktop.';
            }
            return 'Click a day to see full account names and manage visits. Drag and drop to schedule, or drag visits back to the account list to remove them.';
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
        if (this.isLoading || !this.isReadOnly || !this.context) {
            return null;
        }
        if (this.context.isActivePlanningMonth === false) {
            return 'Only months in the current planning window can be edited. Use the arrows to browse other months.';
        }
        if (this.planStatus === 'Submitted') {
            return 'This plan has been submitted and is awaiting manager approval.';
        }
        if (this.planStatus === 'Approved') {
            return this.canEdit
                ? 'This plan is approved. You can add new visits during the planning window; visits your manager already approved cannot be changed until they send an update request.'
                : 'This plan has been approved and is read-only.';
        }
        return null;
    }

    get showReadOnlyBanner() {
        return !!this.readOnlyBannerMessage;
    }

    get showAddOnlyBanner() {
        return this.canEdit && this.isAddOnly;
    }

    get minVisitsRequired() {
        const value = this.context?.minVisitsRequired;
        return value == null ? 0 : Number(value);
    }

    get scheduledVisitCount() {
        return (this.accountRows || []).filter((row) => row.plannedDate).length;
    }

    get approvedVisitCount() {
        return this.materializedVisitKeys?.size ?? 0;
    }

    buildVisitMinimumKey(accountId, plannedDate) {
        const datePart = this.getDatePart(plannedDate);
        if (!accountId || !datePart) {
            return null;
        }
        return `${accountId}|${datePart}`;
    }

    isVisitKeyInViewMonth(key) {
        const viewMin = this.context?.minDate;
        const viewMax = this.context?.maxDate;
        if (!key || !viewMin || !viewMax) {
            return false;
        }
        const datePart = key.split('|')[1];
        return !!datePart && datePart >= viewMin && datePart <= viewMax;
    }

    isVisitKeyInMinimumCountRange(key) {
        const rangeStart = this.context?.minVisitCountRangeStart;
        const rangeEnd = this.context?.minVisitCountRangeEnd;
        if (!key || !rangeStart || !rangeEnd) {
            return false;
        }
        const datePart = key.split('|')[1];
        return !!datePart && datePart >= rangeStart && datePart <= rangeEnd;
    }

    isVisitKeyInAllowedPlanMonth(key) {
        if (!key) {
            return false;
        }
        const datePart = key.split('|')[1];
        if (!datePart) {
            return false;
        }
        for (const ref of this.allowedPlanMonths || []) {
            if (!ref?.year || !ref?.month) {
                continue;
            }
            const year = Number(ref.year);
            const month = Number(ref.month);
            const monthStart = `${year}-${String(month).padStart(2, '0')}-01`;
            const lastDay = new Date(year, month, 0).getDate();
            const monthEnd = `${year}-${String(month).padStart(2, '0')}-${String(lastDay).padStart(2, '0')}`;
            if (datePart >= monthStart && datePart <= monthEnd) {
                return true;
            }
        }
        return false;
    }

    get approvedVisitCountInQualifyingMonths() {
        let count = 0;
        for (const key of this.materializedVisitKeys || []) {
            if (this.isVisitKeyInAllowedPlanMonth(key)) {
                count += 1;
            }
        }
        return count;
    }

    buildQualifyingVisitKeySet() {
        const approvedKeys = new Set(
            [...(this.materializedVisitKeys || [])].filter((key) =>
                this.isVisitKeyInAllowedPlanMonth(key)
            )
        );
        const keys = new Set(approvedKeys);

        for (const key of this.pendingPlanVisitKeys || []) {
            if (!approvedKeys.has(key) && this.isVisitKeyInAllowedPlanMonth(key)) {
                keys.add(key);
            }
        }

        if (!this.isDirty || !this.canEdit) {
            return keys;
        }

        for (const key of [...keys]) {
            if (!approvedKeys.has(key) && this.isVisitKeyInViewMonth(key)) {
                keys.delete(key);
            }
        }

        for (const row of this.accountRows || []) {
            if (!row.accountId) {
                continue;
            }
            const dates = this.getAllPlannedDatesForRow(row);
            for (const date of dates) {
                const key = this.buildVisitMinimumKey(row.accountId, date);
                if (key && !approvedKeys.has(key) && this.isVisitKeyInAllowedPlanMonth(key)) {
                    keys.add(key);
                }
            }
        }
        return keys;
    }

    getAllPlannedDatesForRow(row) {
        if (!row) {
            return [];
        }
        const dates = [];
        const primary = this.getDatePart(row.plannedDate);
        if (primary) {
            dates.push(primary);
        }
        for (const extra of row.additionalPlannedDates || []) {
            const datePart = this.getDatePart(extra);
            if (datePart && !dates.includes(datePart)) {
                dates.push(datePart);
            }
        }
        return dates;
    }

    rowHasAnyPlannedDate(row) {
        return this.getAllPlannedDatesForRow(row).length > 0;
    }

    get pendingApprovalCountInQualifyingMonths() {
        const keys = this.buildQualifyingVisitKeySet();
        const approved = this.approvedVisitCountInQualifyingMonths;
        return Math.max(0, keys.size - approved);
    }

    buildQualifyingVisitStatusNote() {
        const approved = this.approvedVisitCountInQualifyingMonths;
        const pending = this.pendingApprovalCountInQualifyingMonths;
        if (approved === 0 && pending === 0) {
            return '';
        }
        const parts = [];
        if (approved > 0) {
            parts.push(`${approved} approved`);
        }
        if (pending > 0) {
            parts.push(`${pending} pending approval`);
        }
        return ` (${parts.join(', ')})`;
    }

    get pendingApprovalCount() {
        return this.pendingApprovalCountInQualifyingMonths;
    }

    get totalVisitsTowardMinimum() {
        return this.buildQualifyingVisitKeySet().size;
    }

    get pendingVisitCountTowardMinimum() {
        return this.pendingApprovalCount;
    }

    get showMinimumVisitRequirement() {
        // Minimum is for the whole planning window (both allowed months), not one plan month.
        return (
            this.canEdit &&
            this.minVisitsRequired > 0 &&
            this.planStatus !== 'Submitted' &&
            this.context?.isActivePlanningMonth !== false
        );
    }

    get minimumVisitRequirementTitle() {
        return `Plan at least ${this.minVisitsRequired} visits before submitting`;
    }

    get minimumVisitRequirementDetail() {
        const daily = this.context?.dailyActivities ?? 0;
        const days = this.context?.planningWorkingDaysRemaining ?? 0;
        const minimum = this.minVisitsRequired;
        const startDay = this.context?.windowStartDay;
        const endDay = this.context?.windowEndDay;
        const planYear = this.context?.planYear;
        const planMonth = this.context?.planMonth;
        const targetMonthName =
            planYear != null && planMonth != null
                ? new Date(planYear, planMonth - 1, 1).toLocaleString('en-US', { month: 'long' })
                : this.context?.planMonthLabel || 'the plan month';
        const windowPhrase = this.formatPlanningWindowCalendarPhrase(
            startDay,
            endDay,
            planYear,
            planMonth
        );
        return `This minimum is ${minimum} visits (${daily} daily activities × ${days} working days). You can add your planned visits of ${targetMonthName} ${windowPhrase}. You may plan more than the minimum.`;
    }

    /**
     * Calendar labels for the configured window (e.g. 23rd Oct → 7th Nov when planning November).
     */
    formatPlanningWindowCalendarPhrase(startDay, endDay, planYear, planMonth) {
        if (
            startDay == null ||
            endDay == null ||
            planYear == null ||
            planMonth == null ||
            Number.isNaN(planYear) ||
            Number.isNaN(planMonth)
        ) {
            return 'during the planning window';
        }
        const planMonthStart = new Date(planYear, planMonth - 1, 1);
        const prevMonthStart = new Date(planYear, planMonth - 2, 1);

        const monthLong = (d) => d.toLocaleString('en-US', { month: 'long' });

        if (startDay > endDay) {
            const startMonth = monthLong(prevMonthStart);
            const endMonth = monthLong(planMonthStart);
            return `from ${startDay} of ${startMonth} to ${endDay} of ${endMonth}`;
        }
        const m = monthLong(planMonthStart);
        return `from ${startDay} of ${m} to ${endDay} of ${m}`;
    }

    get minimumVisitRequirementProgress() {
        const total = this.totalVisitsTowardMinimum;
        const minimum = this.minVisitsRequired;
        const statusNote = this.buildQualifyingVisitStatusNote();

        if (total >= minimum) {
            return `You have ${total} of ${minimum} visits counted toward the minimum${statusNote} and meet the requirement for approval.`;
        }
        const remaining = minimum - total;
        return `You have ${total} of ${minimum} visits counted toward the minimum${statusNote}. Schedule ${remaining} more before you submit for approval.`;
    }

    get minimumVisitRequirementMet() {
        return this.totalVisitsTowardMinimum >= this.minVisitsRequired;
    }

    get minimumVisitRequirementMessage() {
        return `${this.minimumVisitRequirementTitle} ${this.minimumVisitRequirementProgress}`;
    }

    get minimumVisitBannerClass() {
        const base = 'planner-minimum-banner';
        return this.minimumVisitRequirementMet
            ? `${base} planner-minimum-banner_met`
            : `${base} planner-minimum-banner_pending`;
    }

    get minimumVisitBannerIcon() {
        return this.minimumVisitRequirementMet ? 'utility:success' : 'utility:info';
    }

    get addOnlyBannerMessage() {
        const windowLabel = this.planningWindowLabel;
        return `Plan approved. Add new visits until the planning window closes (${windowLabel}), then submit additions for manager approval. Visits already approved by your manager cannot be changed or removed; pending visits can be moved or removed until you submit.`;
    }

    get isAdditionSubmit() {
        return this.context?.addOnly === true;
    }

    get meetsMinimumVisitRequirementForSubmit() {
        if (this.isAdditionSubmit || this.minVisitsRequired <= 0) {
            return true;
        }
        return this.totalVisitsTowardMinimum >= this.minVisitsRequired;
    }

    get showSubmitButton() {
        return (
            this.canEdit &&
            this.hasAccounts &&
            this.planStatus !== 'Submitted' &&
            this.meetsMinimumVisitRequirementForSubmit
        );
    }

    get submitButtonLabel() {
        return this.isAdditionSubmit
            ? 'Submit Additions for Approval'
            : 'Submit for Approval';
    }

    get saveStatusLabel() {
        if (!this.canEdit || !this.hasAccounts) {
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
        return this.canEdit && this.hasAccounts && !!this.saveStatusLabel;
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

    applyWindowVisitKeySnapshot(context) {
        if (!context) {
            return;
        }
        this.materializedVisitKeys = new Set(context.materializedVisitKeys || []);
        this.pendingPlanVisitKeys = new Set(context.pendingPlanVisitKeys || []);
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
            additionalPlannedDates: row.additionalPlannedDates || [],
            additionalPlanItemIds: row.additionalPlanItemIds || [],
            priorityGrowthDisplay: row.magoDisplayLabel || this.formatGrowth(row.priorityGrowth)
        }));

        this.applyWindowVisitKeySnapshot(data.context);

        window.clearTimeout(this.autoSaveTimer);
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
        if (!this.canEdit || this.planStatus === 'Submitted') {
            return;
        }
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

    materializedVisitBlockedMessage(auvIdOrRow) {
        const row =
            typeof auvIdOrRow === 'string'
                ? (this.accountRows || []).find((entry) => entry.assignedUserVisitsId === auvIdOrRow)
                : auvIdOrRow;
        const name = this.displayValue(row?.accountName);
        const extId = this.displayValue(row?.externalIdClean);
        const accountId = row?.accountId;
        const planned = this.getDatePart(row?.plannedDate);
        const rowApproved = !!(planned && this.isApprovedVisit(accountId, row.plannedDate));
        const accountCommitted = this.hasMaterializedVisitForAccount(accountId);
        const accountLabel = `Account: ${name} (External Id Clean: ${extId}).`;

        if (accountCommitted && !rowApproved) {
            return (
                'This account already has a manager-approved visit in this plan month. ' +
                'If you see two roster lines with the same name, check External Id Clean — ' +
                'only the account code that already has a visit is locked. ' +
                accountLabel
            );
        }
        return (
            'This account already has a manager-approved visit in this plan month and cannot be scheduled again. ' +
            accountLabel
        );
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
        if (this.rowHasAnyPlannedDate(row) || this.hasMaterializedVisitForAccount(row.accountId)) {
            classes.push('is-scheduled');
        }
        if (this.isScheduleLocked(row.assignedUserVisitsId)) {
            classes.push('is-approved-lock');
        }
        if (!this.canEdit) {
            classes.push('is-readonly');
        }
        if (this.selectedScheduleAuvId === row.assignedUserVisitsId) {
            classes.push('is-selected');
        }
        return classes.join(' ');
    }

    buildDragHandleClass(row) {
        const classes = ['account-drag-handle'];
        const draggable = this.canEdit && !this.isScheduleLocked(row.assignedUserVisitsId);
        if (!draggable) {
            classes.push('is-disabled');
        }
        return classes.join(' ');
    }

    setAccountDragGhost(event, label) {
        if (!event.dataTransfer?.setDragImage) {
            return;
        }
        const ghost = this.template.querySelector('[data-drag-ghost]');
        if (!ghost) {
            return;
        }
        ghost.textContent = label || 'Account';
        ghost.style.transform = 'translate(0, 0)';
        ghost.style.left = `${Math.max(0, event.clientX - 20)}px`;
        ghost.style.top = `${Math.max(0, event.clientY - 16)}px`;
        try {
            event.dataTransfer.setDragImage(ghost, 20, 16);
        } catch (e) {
            // Fall back to browser default if setDragImage is rejected.
        }
        ghost.style.left = '0';
        ghost.style.top = '0';
        ghost.style.transform = 'translate(-9999px, -9999px)';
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
        const visits = [];
        for (const row of this.accountRows || []) {
            const primary = this.getDatePart(row.plannedDate);
            if (primary === isoDate) {
                visits.push(this.buildCalendarVisitChip(row, isoDate, 'primary', null));
            }
            (row.additionalPlannedDates || []).forEach((extraDate, index) => {
                if (this.getDatePart(extraDate) === isoDate) {
                    visits.push(
                        this.buildCalendarVisitChip(row, isoDate, 'additional', index)
                    );
                }
            });
        }
        return visits;
    }

    buildCalendarVisitChip(row, isoDate, kind, extraIndex) {
        const plannedDateValue = kind === 'primary' ? row.plannedDate : row.additionalPlannedDates[extraIndex];
        const approved = this.isApprovedVisit(row.accountId, plannedDateValue);
        const classes = ['calendar-visit-chip'];
        if (approved) {
            classes.push('calendar-visit-chip_locked');
        }
        const key =
            kind === 'primary'
                ? `${row.assignedUserVisitsId}|${isoDate}|primary`
                : `${row.assignedUserVisitsId}|${isoDate}|extra|${extraIndex}`;
        return {
            key,
            accountName: row.accountName,
            assignedUserVisitsId: row.assignedUserVisitsId,
            instanceKind: kind,
            instanceIndex: extraIndex,
            instancePlannedDate: isoDate,
            chipClass: classes.join(' '),
            isDraggable: this.canEdit && !approved && !this.tapToScheduleEnabled,
            visitTitle: plannedDateValue
                ? `${row.accountName} — ${this.formatPlannedDate(plannedDateValue)}${
                      approved ? ' (approved)' : ' (pending approval)'
                  }`
                : row.accountName
        };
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
        const classes = ['month-day'];
        if (isPlanable) {
            if (this.tapToScheduleEnabled && this.selectedScheduleAuvId) {
                classes.push('month-day_tap-target');
            }
        } else if (this.isRepOffDate(isoDate)) {
            classes.push('month-day_off');
        } else {
            classes.push('month-day_past');
        }
        return classes.join(' ');
    }

    isPlanableDate(isoDate) {
        if (!isoDate) {
            return false;
        }
        if (!this.canEdit || this.context?.isActivePlanningMonth === false) {
            return false;
        }
        if (this.isRepOffDate(isoDate)) {
            return false;
        }
        if (!this.context?.earliestPlanDate) {
            return true;
        }
        return this.compareIsoCalendarDates(isoDate, this.context.earliestPlanDate) >= 0;
    }

    setPlannedDate(auvId, isoDate) {
        if (!isoDate) {
            return false;
        }
        const account = this.accountRows.find((row) => row.assignedUserVisitsId === auvId);
        if (this.isScheduleLocked(auvId)) {
            this.showToast('Validation', this.materializedVisitBlockedMessage(auvId), 'warning');
            return false;
        }
        if (this.isRepOffDate(isoDate)) {
            this.showToast('Validation', 'Visits cannot be planned on the rep\'s days off.', 'warning');
            return false;
        }
        if (!this.isPlanableDate(isoDate)) {
            this.showToast(
                'Validation',
                'That date can’t be used. Schedule within the open plan month (including earlier days this month) and not on days off.',
                'warning'
            );
            return false;
        }
        this.accountRows = this.accountRows.map((row) =>
            row.assignedUserVisitsId === auvId ? { ...row, plannedDate: isoDate } : row
        );
        this.selectedScheduleAuvId = null;
        this.refreshCalendarVisits();
        this.markPlanChanged();
        return true;
    }

    scheduleAccountOnDate(auvId, isoDate) {
        const row = this.accountRows.find((entry) => entry.assignedUserVisitsId === auvId);
        if (
            this.allowMultipleVisitsPerAccount &&
            row &&
            this.rowHasAnyPlannedDate(row) &&
            !this.getAllPlannedDatesForRow(row).includes(isoDate)
        ) {
            return this.addAdditionalPlannedDate(auvId, isoDate);
        }
        return this.setPlannedDate(auvId, isoDate);
    }

    addAdditionalPlannedDate(auvId, isoDate) {
        if (!this.allowMultipleVisitsPerAccount || !isoDate) {
            return false;
        }
        const row = this.accountRows.find((entry) => entry.assignedUserVisitsId === auvId);
        if (!row || this.isScheduleLocked(auvId)) {
            return false;
        }
        if (this.isRepOffDate(isoDate) || !this.isPlanableDate(isoDate)) {
            return false;
        }
        const dates = this.getAllPlannedDatesForRow(row);
        if (dates.includes(isoDate)) {
            this.showToast('Validation', 'That account is already planned on this day.', 'warning');
            return false;
        }
        if (!this.getDatePart(row.plannedDate)) {
            return this.setPlannedDate(auvId, isoDate);
        }
        this.accountRows = this.accountRows.map((entry) => {
            if (entry.assignedUserVisitsId !== auvId) {
                return entry;
            }
            const additionalPlannedDates = [...(entry.additionalPlannedDates || []), isoDate];
            const additionalPlanItemIds = [...(entry.additionalPlanItemIds || [])];
            while (additionalPlanItemIds.length < additionalPlannedDates.length) {
                additionalPlanItemIds.push(null);
            }
            return {
                ...entry,
                additionalPlannedDates,
                additionalPlanItemIds
            };
        });
        this.selectedScheduleAuvId = null;
        this.refreshCalendarVisits();
        this.markPlanChanged();
        return true;
    }

    movePlannedDateInstance(auvId, fromIso, toIso) {
        if (!fromIso || !toIso || fromIso === toIso) {
            return false;
        }
        const row = this.accountRows.find((entry) => entry.assignedUserVisitsId === auvId);
        if (!row) {
            return false;
        }
        if (this.getDatePart(row.plannedDate) === fromIso) {
            return this.setPlannedDate(auvId, toIso);
        }
        const index = (row.additionalPlannedDates || []).findIndex(
            (extra) => this.getDatePart(extra) === fromIso
        );
        if (index < 0) {
            return false;
        }
        this.accountRows = this.accountRows.map((entry) => {
            if (entry.assignedUserVisitsId !== auvId) {
                return entry;
            }
            const additionalPlannedDates = [...(entry.additionalPlannedDates || [])];
            additionalPlannedDates[index] = toIso;
            return { ...entry, additionalPlannedDates };
        });
        this.refreshCalendarVisits();
        this.markPlanChanged();
        return true;
    }

    clearPlannedDate(auvId) {
        const account = this.accountRows.find((row) => row.assignedUserVisitsId === auvId);
        if (!account?.plannedDate) {
            return;
        }
        if (this.isScheduleLocked(auvId)) {
            this.showToast(
                'Validation',
                'Existing scheduled visits cannot be removed after approval.',
                'warning'
            );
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
        this.selectedScheduleAuvId = null;
        this.pendingMoveAuvId = null;
        this.pendingMoveAccountName = '';
        this.closeDayDetail();
        await this.reloadPlanningData();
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

    handleAccountTapSchedule(event) {
        if (!this.tapToScheduleEnabled || !this.canEdit || this.suppressVisitClick) {
            return;
        }
        if (event.target?.closest?.('.account-toggle')) {
            return;
        }
        const chip = event.currentTarget.closest?.('.account-chip') || event.currentTarget;
        const auvId = chip?.dataset?.auvId;
        if (!auvId) {
            return;
        }
        if (this.isScheduleLocked(auvId)) {
            this.showToast('Validation', this.materializedVisitBlockedMessage(auvId), 'warning');
            return;
        }
        if (this.selectedScheduleAuvId === auvId) {
            this.selectedScheduleAuvId = null;
        } else {
            this.selectedScheduleAuvId = auvId;
        }
        this.refreshCalendarVisits();
    }

    handleCalendarDayTap(event) {
        if (event.target?.closest?.('.calendar-visit-chip')) {
            return;
        }
        const isoDate = event.currentTarget.dataset.date;
        if (!isoDate) {
            return;
        }

        if (this.pendingMoveAuvId && this.canEdit) {
            if (this.setPlannedDate(this.pendingMoveAuvId, isoDate)) {
                this.pendingMoveAuvId = null;
                this.pendingMoveAccountName = '';
            }
            return;
        }

        if (this.tapToScheduleEnabled && this.canEdit && this.selectedScheduleAuvId) {
            if (this.isPlanableDate(isoDate)) {
                this.scheduleAccountOnDate(this.selectedScheduleAuvId, isoDate);
                return;
            }
        }

        this.openDayDetail(isoDate);
    }

    handleVisitChipTap(event) {
        event.stopPropagation();
        const isoDate = event.currentTarget.dataset.date;
        if (isoDate) {
            this.openDayDetail(isoDate);
        }
    }

    openDayDetail(isoDate) {
        if (!isoDate) {
            return;
        }
        this.dayDetailIsoDate = isoDate;
        this.dayDetailMoveAuvId = null;
        this.dayDetailMoveTargetDate = '';
        // After the day panel renders, scroll so the header is visible (mobile list views).
        requestAnimationFrame(() => {
            requestAnimationFrame(() => {
                this.scrollPlannerToTop();
            });
        });
    }

    scrollPlannerToTop() {
        if (typeof window === 'undefined') {
            return;
        }
        try {
            window.scrollTo({ top: 0, left: 0, behavior: 'smooth' });
        } catch (e) {
            window.scrollTo(0, 0);
        }

        const scrollableRoots = [
            this.template.querySelector('.day-detail-body'),
            this.template.querySelector('.day-detail-panel'),
            this.template.querySelector('.planner-shell')
        ];
        for (const element of scrollableRoots) {
            if (element) {
                element.scrollTop = 0;
            }
        }

        let node = this.template.host?.parentElement;
        while (node && node !== document.body) {
            if (node.scrollTop > 0) {
                try {
                    node.scrollTo({ top: 0, behavior: 'smooth' });
                } catch (e) {
                    node.scrollTop = 0;
                }
            }
            node = node.parentElement;
        }

        this.template.querySelector('.day-detail-panel')?.scrollIntoView?.({
            behavior: 'smooth',
            block: 'start'
        });
    }

    closeDayDetail() {
        this.dayDetailIsoDate = null;
        this.dayDetailMoveAuvId = null;
        this.dayDetailMoveTargetDate = '';
    }

    handleDayDetailBackdropClick() {
        this.closeDayDetail();
    }

    handleDayDetailPanelClick(event) {
        event.stopPropagation();
    }

    handleDayDetailCloseClick() {
        this.closeDayDetail();
    }

    handleCancelPendingMove() {
        this.pendingMoveAuvId = null;
        this.pendingMoveAccountName = '';
    }

    handleDayDetailRemove(event) {
        const auvId = event.currentTarget.dataset.auvId;
        if (!auvId) {
            return;
        }
        this.clearPlannedDate(auvId);
        this.refreshCalendarVisits();
    }

    handleDayDetailMoveToggle(event) {
        const auvId = event.currentTarget.dataset.auvId;
        if (!auvId) {
            return;
        }
        if (this.dayDetailMoveAuvId === auvId) {
            this.dayDetailMoveAuvId = null;
            this.dayDetailMoveTargetDate = '';
            return;
        }
        this.dayDetailMoveAuvId = auvId;
        this.dayDetailMoveTargetDate = this.dayDetailIsoDate;
    }

    handleDayDetailMoveDateChange(event) {
        this.dayDetailMoveTargetDate = event.detail.value;
    }

    handleDayDetailMoveConfirm(event) {
        const auvId = event.currentTarget.dataset.auvId;
        const targetDate = this.getDatePart(this.dayDetailMoveTargetDate);
        if (!auvId || !targetDate) {
            return;
        }
        if (targetDate === this.dayDetailIsoDate) {
            this.dayDetailMoveAuvId = null;
            this.dayDetailMoveTargetDate = '';
            return;
        }
        if (this.setPlannedDate(auvId, targetDate)) {
            this.dayDetailMoveAuvId = null;
            this.dayDetailMoveTargetDate = '';
            this.refreshCalendarVisits();
            if (this.getVisitsForDate(this.dayDetailIsoDate).length === 0) {
                this.closeDayDetail();
            }
        }
    }

    handleDayDetailMoveOnCalendar(event) {
        const auvId = event.currentTarget.dataset.auvId;
        if (!auvId) {
            return;
        }
        const row = this.accountRows.find((entry) => entry.assignedUserVisitsId === auvId);
        this.pendingMoveAuvId = auvId;
        this.pendingMoveAccountName = row?.accountName || 'Visit';
        this.closeDayDetail();
    }

    handleDayDetailScheduleSelected() {
        if (!this.dayDetailCanScheduleSelected) {
            return;
        }
        this.scheduleAccountOnDate(this.selectedScheduleAuvId, this.dayDetailIsoDate);
        this.refreshCalendarVisits();
    }

    handleAccountDragStart(event, dragSource = 'sidebar') {
        if (!this.canEdit) {
            event.preventDefault();
            return;
        }
        if (dragSource === 'sidebar' && event.target?.closest?.('.account-toggle')) {
            event.preventDefault();
            return;
        }
        const chip =
            dragSource === 'sidebar'
                ? event.currentTarget.closest('.account-chip') || event.currentTarget
                : event.currentTarget;
        const auvId = chip?.dataset?.auvId;
        if (!auvId) {
            event.preventDefault();
            return;
        }
        if (this.isScheduleLocked(auvId)) {
            event.preventDefault();
            this.showToast('Validation', this.materializedVisitBlockedMessage(auvId), 'warning');
            return;
        }
        const account = this.accountRows.find((row) => row.assignedUserVisitsId === auvId);
        if (!account) {
            event.preventDefault();
            return;
        }
        const instancePlannedDate =
            dragSource === 'calendar'
                ? event.currentTarget?.dataset?.date || this.getDatePart(account.plannedDate)
                : null;
        this.dragPayload = {
            kind: DRAG_TYPE_ACCOUNT,
            assignedUserVisitsId: auvId,
            account,
            dragSource,
            instancePlannedDate,
            instanceKind: event.currentTarget?.dataset?.instanceKind,
            instanceIndex: event.currentTarget?.dataset?.instanceIndex
        };
        const canCopyAdditional =
            this.allowMultipleVisitsPerAccount &&
            dragSource === 'sidebar' &&
            this.rowHasAnyPlannedDate(account);
        event.dataTransfer.effectAllowed =
            canCopyAdditional || !this.getDatePart(account.plannedDate) ? 'copy' : 'move';
        event.dataTransfer.setData('text/plain', auvId);
        this.clearDragSourceChipHighlight();
        this.dragSourceChip = chip;
        chip?.classList?.add('is-dragging');
        this.setAccountDragGhost(event, account.accountName || account.accountNameDisplay);
        event.stopPropagation();
    }

    clearDragSourceChipHighlight() {
        if (this.dragSourceChip) {
            this.dragSourceChip.classList.remove('is-dragging');
            this.dragSourceChip = null;
        }
    }

    handleVisitDragStart(event) {
        this.handleAccountDragStart(event, 'calendar');
    }

    handleDragOver(event) {
        if (!this.canEdit) {
            return;
        }
        const hasAccountDrag =
            this.dragPayload?.kind === DRAG_TYPE_ACCOUNT ||
            !!event.dataTransfer?.types?.includes?.('text/plain');
        if (!hasAccountDrag) {
            return;
        }
        const isoDate = event.currentTarget.dataset.date;
        if (!this.isPlanableDate(isoDate)) {
            return;
        }
        event.preventDefault();
        const canCopyAdditional =
            this.allowMultipleVisitsPerAccount &&
            this.dragPayload?.dragSource === 'sidebar' &&
            this.rowHasAnyPlannedDate(this.dragPayload?.account);
        event.dataTransfer.dropEffect =
            canCopyAdditional || !this.getDatePart(this.dragPayload?.account?.plannedDate)
                ? 'copy'
                : 'move';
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
        const dragFromSidebar = this.dragPayload?.dragSource === 'sidebar';
        const row = this.accountRows.find((entry) => entry.assignedUserVisitsId === auvId);
        const shouldAddCopy =
            this.allowMultipleVisitsPerAccount &&
            dragFromSidebar &&
            row &&
            this.rowHasAnyPlannedDate(row) &&
            !this.getAllPlannedDatesForRow(row).includes(isoDate);

        if (shouldAddCopy) {
            this.addAdditionalPlannedDate(auvId, isoDate);
        } else if (
            this.dragPayload?.dragSource === 'calendar' &&
            this.dragPayload?.instancePlannedDate
        ) {
            this.movePlannedDateInstance(
                auvId,
                this.dragPayload.instancePlannedDate,
                isoDate
            );
        } else {
            this.setPlannedDate(auvId, isoDate);
        }
        this.dragPayload = null;
    }

    handleSidebarDragOver(event) {
        if (!this.canEdit || this.isAddOnly || !this.isCalendarVisitDrag()) {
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
        if (!this.canEdit || this.isAddOnly || !this.isCalendarVisitDrag()) {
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
        this.clearDragSourceChipHighlight();
        this.template.querySelectorAll('.calendar-drop-target, .sidebar-drop-target').forEach((el) => {
            el.classList.remove('calendar-drop-target', 'sidebar-drop-target');
        });
        // Browsers fire click after dragend; ignore that one click.
        window.setTimeout(() => {
            this.suppressVisitClick = false;
        }, 0);
    }

    buildLineInputs() {
        const lines = [];
        for (const row of this.accountRows || []) {
            const base = {
                assignedUserVisitsId: row.assignedUserVisitsId,
                accountId: row.accountId,
                accountName: row.accountName || null,
                externalIdClean: row.externalIdClean || null,
                priorityGrowth: row.priorityGrowth
            };
            if (this.getDatePart(row.plannedDate)) {
                lines.push({
                    ...base,
                    planItemId: row.planItemId || null,
                    plannedDate: row.plannedDate
                });
            }
            (row.additionalPlannedDates || []).forEach((extraDate, index) => {
                if (this.getDatePart(extraDate)) {
                    lines.push({
                        ...base,
                        planItemId: row.additionalPlanItemIds?.[index] || null,
                        plannedDate: extraDate
                    });
                }
            });
            if (!this.getDatePart(row.plannedDate) && !(row.additionalPlannedDates || []).length) {
                lines.push({
                    ...base,
                    planItemId: null,
                    plannedDate: null
                });
            }
        }
        return lines;
    }

    buildScheduledLineInputs() {
        return this.buildLineInputs().filter((line) => this.getDatePart(line.plannedDate));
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
            await this.reloadPlanningData({ showSpinner: false });
            window.clearTimeout(this.savedStatusTimer);
            this.savedStatusTimer = window.setTimeout(() => {
                if (this.saveState === 'saved') {
                    this.saveState = 'idle';
                }
            }, SAVED_STATUS_HIDE_MS);
        } catch (error) {
            if (!this.canEdit || this.planStatus === 'Submitted') {
                this.isDirty = false;
                this.saveState = 'idle';
                window.clearTimeout(this.autoSaveTimer);
            } else {
                this.saveState = 'error';
                this.cacheCurrentPlan();
                if (!silent) {
                    this.showToast('Error', this.reduceError(error), 'error');
                }
                this.scheduleAutoSave(AUTO_SAVE_DEBOUNCE_MS * 4);
            }
        } finally {
            this.isSaving = false;
            if ((this.saveQueued || this.isDirty) && this.canEdit && this.planStatus !== 'Submitted') {
                this.saveQueued = false;
                this.scheduleAutoSave(0);
            } else {
                this.saveQueued = false;
            }
        }
    }

    async handleSubmit() {
        try {
            if (this.isDirty) {
                await this.flushAutoSave({ silent: true });
            }

            const lines = this.buildScheduledLineInputs();
            if (lines.length === 0) {
                this.showToast(
                    'Validation',
                    'Add at least one planned visit before submitting.',
                    'warning'
                );
                return;
            }

            if (!this.meetsMinimumVisitRequirementForSubmit) {
                this.showToast('Validation', this.minimumVisitRequirementMessage, 'warning');
                return;
            }

            this.isSubmitting = true;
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
            const successMessage = this.isAdditionSubmit
                ? 'Visit plan additions submitted to your manager.'
                : 'Visit plan submitted to your manager.';
            this.showToast('Success', successMessage, 'success');
            this.applySubmittedPlanState();
            await this.reloadPlanningData({ showSpinner: false });
        } catch (error) {
            this.showToast('Error', this.reduceError(error), 'error');
        } finally {
            this.isSubmitting = false;
        }
    }

    applySubmittedPlanState() {
        this.planStatus = 'Submitted';
        this.isDirty = false;
        this.saveState = 'idle';
        this.selectedScheduleAuvId = null;
        this.pendingMoveAuvId = null;
        this.pendingMoveAccountName = '';
        this.closeDayDetail();
        if (this.context) {
            this.context = {
                ...this.context,
                canEdit: false,
                addOnly: false
            };
        }
        this.refreshCalendarVisits();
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

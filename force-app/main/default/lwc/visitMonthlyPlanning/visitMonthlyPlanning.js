import { LightningElement, wire } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { refreshApex } from '@salesforce/apex';
import getPlanningData from '@salesforce/apex/VisitMonthlyPlanningController.getPlanningData';
import saveDraftPlan from '@salesforce/apex/VisitMonthlyPlanningController.saveDraftPlan';
import submitPlan from '@salesforce/apex/VisitMonthlyPlanningController.submitPlan';

const DRAG_TYPE_ACCOUNT = 'account';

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
    isLoading = true;
    isSaving = false;
    wiredResult;
    dragPayload;
    expandedByAuvId = {};

    @wire(getPlanningData)
    wiredPlanningData(result) {
        this.wiredResult = result;
        this.isLoading = true;
        if (result.data) {
            this.applyPlanningData(result.data);
            this.isLoading = false;
        } else if (result.error) {
            this.isLoading = false;
            this.showToast('Error', this.reduceError(result.error), 'error');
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

        return rows.map((row) => {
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

    get windowClosedMessage() {
        if (!this.context || this.context.windowOpen) {
            return null;
        }
        return `Visit planning is closed. The next window opens on ${this.context.nextWindowOpenDate}.`;
    }

    get planHeader() {
        if (!this.context || !this.context.planMonthLabel) {
            return 'Monthly Visit Planning';
        }
        return `Plan visits for ${this.context.planMonthLabel}`;
    }

    get calendarTitle() {
        return this.context?.planMonthLabel || 'Plan month';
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

    get showActions() {
        return this.canEdit && this.hasAccounts;
    }

    get showCalendar() {
        return this.context && this.context.minDate && this.context.maxDate;
    }

    applyPlanningData(data) {
        this.context = data.context;
        this.planId = data.planId;
        this.planStatus = data.planStatus;
        this.userCompany = data.userCompany;
        this.showMokhtabar = data.showMokhtabar;
        this.showAlborg = data.showAlborg;
        this.showBorgscan = data.showBorgscan;
        this.accountRows = (data.accounts || []).map((row) => ({
            ...row,
            plannedDate: row.plannedDate || '',
            priorityGrowthDisplay: this.formatGrowth(row.priorityGrowth)
        }));
        this.buildCalendar();
    }

    formatGrowth(value) {
        if (value === null || value === undefined) {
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

    formatPlannedDate(isoDate) {
        if (!isoDate) {
            return '';
        }
        const date = this.parseIsoDate(isoDate);
        return date.toLocaleDateString(undefined, {
            month: 'short',
            day: 'numeric'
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
            cells.push({
                key: isoDate,
                isBlank: false,
                dayNumber: day,
                isoDate,
                visits,
                visitCount: visits.length,
                dropClass: 'month-day'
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
            .filter((row) => row.plannedDate === isoDate)
            .map((row) => ({
                key: `${row.assignedUserVisitsId}-${isoDate}`,
                accountName: row.accountName,
                assignedUserVisitsId: row.assignedUserVisitsId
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
                return {
                    ...day,
                    visits,
                    visitCount: visits.length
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

    setPlannedDate(auvId, isoDate) {
        this.accountRows = this.accountRows.map((row) =>
            row.assignedUserVisitsId === auvId ? { ...row, plannedDate: isoDate } : row
        );
        this.refreshCalendarVisits();
    }

    handleAccountSearch(event) {
        this.accountSearch = event.detail.value || '';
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

    handleAccountDragStart(event) {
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
            account
        };
        event.dataTransfer.effectAllowed = 'copy';
        event.dataTransfer.setData('text/plain', auvId);
    }

    handleDragOver(event) {
        if (!this.canEdit || this.dragPayload?.kind !== DRAG_TYPE_ACCOUNT) {
            return;
        }
        event.preventDefault();
        event.dataTransfer.dropEffect = 'copy';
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
        this.setPlannedDate(auvId, isoDate);
        this.dragPayload = null;
    }

    handleDragEnd() {
        this.dragPayload = null;
        this.template.querySelectorAll('.calendar-drop-target').forEach((el) => {
            el.classList.remove('calendar-drop-target');
        });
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

    async handleSaveDraft() {
        this.isSaving = true;
        try {
            this.planId = await saveDraftPlan({
                planId: this.planId,
                lines: this.buildLineInputs()
            });
            this.showToast('Success', 'Draft saved.', 'success');
            await refreshApex(this.wiredResult);
        } catch (error) {
            this.showToast('Error', this.reduceError(error), 'error');
        } finally {
            this.isSaving = false;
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

        this.isSaving = true;
        try {
            this.planId = await submitPlan({
                planId: this.planId,
                lines
            });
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

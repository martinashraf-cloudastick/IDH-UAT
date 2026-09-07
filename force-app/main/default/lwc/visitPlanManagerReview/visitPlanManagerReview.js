import { LightningElement, wire } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { refreshApex } from '@salesforce/apex';
import getPendingPlans from '@salesforce/apex/VisitPlanApprovalController.getPendingPlans';
import getPlanDetail from '@salesforce/apex/VisitPlanApprovalController.getPlanDetail';
import approvePlan from '@salesforce/apex/VisitPlanApprovalController.approvePlan';
import rejectPlan from '@salesforce/apex/VisitPlanApprovalController.rejectPlan';

export default class VisitPlanManagerReview extends LightningElement {
    pendingPlans = [];
    selectedPlanId;
    planDetail;
    rejectionReason = '';
    isListLoading = true;
    isDetailLoading = false;
    isProcessing = false;
    wiredPendingResult;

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

    get detailAccountItems() {
        return (this.planDetail?.items || []).map((item) => ({
            planItemId: item.planItemId,
            accountNameDisplay: this.displayValue(item.accountName),
            externalIdCleanDisplay: this.displayValue(item.externalIdClean),
            externalIdDisplay: this.displayValue(item.externalId),
            regionDisplay: this.displayValue(item.region),
            areaDisplay: this.displayValue(item.area),
            specialtyDisplay: this.displayValue(item.specialty),
            categoryDisplay: this.displayValue(item.category),
            accountTypeDisplay: this.displayValue(item.accountType),
            shippingStreetDisplay: this.displayValue(item.shippingStreet),
            magoDisplay: this.formatGrowth(item.priorityGrowth),
            plannedDateDisplay: item.plannedDate
                ? this.formatPlannedDate(item.plannedDate)
                : this.displayValue(null)
        }));
    }

    get showDetail() {
        return this.planDetail != null && !this.isDetailLoading;
    }

    get detailSubtitle() {
        if (!this.planDetail) {
            return '';
        }
        const visitCount = this.planDetail.items?.length || 0;
        const visitLabel = visitCount === 1 ? '1 planned visit' : `${visitCount} planned visits`;
        return `${this.planDetail.planMonthLabel} · ${visitLabel} · Status: ${this.planDetail.status}`;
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

    formatPlannedDate(isoDate) {
        if (!isoDate) {
            return '';
        }
        const [year, month, day] = isoDate.split('-').map(Number);
        const date = new Date(year, month - 1, day);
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
        return `${(Number(value) * 100).toFixed(1)}%`;
    }

    displayValue(value) {
        if (value === null || value === undefined || String(value).trim() === '') {
            return '—';
        }
        return value;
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

        try {
            this.planDetail = await getPlanDetail({ planId: this.selectedPlanId });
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

    async handleApprove() {
        if (!this.selectedPlanId) {
            return;
        }
        this.isProcessing = true;
        try {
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
        this.rejectionReason = '';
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

import { LightningElement, track, api, wire } from 'lwc';
import getBusinessUnits from '@salesforce/apex/ProductTargetPlanningController.getBusinessUnits';
import getLastYearData from '@salesforce/apex/ProductTargetPlanningController.getLastYearData';
import startBatch from '@salesforce/apex/ProductTargetPlanningController.startBatch';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import getFamilyTarget from '@salesforce/apex/ProductTargetPlanningController.getFamilyTarget';

const COLUMNS = [
    { label: 'Year', fieldName: 'year', type: 'number' },
    { label: 'Product Name', fieldName: 'productName' },
    // { label: 'Product Family', fieldName: 'family' },
    { label: 'Revenue', fieldName: 'revenue', type: 'currency' },
    { label: 'Revenue Share (%)', fieldName: 'revenueShare', type: 'number' },
    { label: 'Target Value', fieldName: 'targetValue', type: 'number' }
];

export default class ProductTargetPlanning extends LightningElement {
    businessUnit;
    subCompany = 'None';

    @track businessUnitOptions = [];
    subCompanyOptions = [
        { label: 'None', value: 'None' },
        { label: 'AlBorg', value: 'AlBorg' },
        { label: 'AlBorgscan', value: 'AlBorgscan' },
        { label: 'AlMokhtabar', value: 'AlMokhtabar' },
        { label: 'WalkIn', value: 'WalkIn' },
        { label: 'Corporate', value: 'Corporate' }
    ];


    @track rows = [];
    columns = COLUMNS;
    isLoading = false;
    @api recordId;
    @track monthlyRows = [];
    @track totalPercentage = 0;
    @track errorMessage = '';
    showDistribution = false;

    @track familyTarget;
    @track isOverLimit = false;
    @track isUnderLimit = false;
    @track remainingTarget = 0;

    planningMode = false;

    get rowsIsEmpty() {
        return !Array.isArray(this.rows) || this.rows.length === 0;
    }

    get isDisabledPlan() {
        const isRowsEmpty = !Array.isArray(this.rows) || this.rows.length === 0;
        return this.isOverLimit || this.isUnderLimit || isRowsEmpty;
    }

    @wire(getBusinessUnits)
    wiredBusinessUnits({ data, error }) {
        if (data) {
            this.businessUnitOptions = data.map(v => ({ label: v, value: v }));
        } else if (error) {
            this.showToast('Error', 'Error loading Business Units', 'error');
            console.error(error);
        }
    }


    handleBusinessUnitChange(event) {
        this.businessUnit = event.detail.value;
    }

    handleSubCompanyChange(event) {
        this.subCompany = event.detail.value;
    }

    validateFilters() {
        if (!this.businessUnit) {
            this.showToast('Validation', 'Please select a Business Unit', 'warning');
            return false;
        }
        if (!this.subCompany || this.subCompany === 'None') {
            this.showToast('Validation', 'Please select a Sub-company (not None)', 'warning');
            return false;
        }
        return true;
    }

    handleLoadData() {
        if (!this.validateFilters()) return;

        this.isLoading = true;
        this.rows = [];
        this.showDistribution = false;

        getLastYearData({
            businessUnit: this.businessUnit,
            subCompany: this.subCompany
        })
            .then(result => {
                // Calculate total revenue for share calculation
                const totalRevenue = (result || []).reduce((sum, r) => sum + (Number(r.revenue) || 0), 0);
                this.rows = (result || []).map(r => {
                    const revenue = Number(r.revenue) || 0;
                    return {
                        ...r,
                        revenue: revenue,
                        revenueDisplay: this.formatLargeNumber(revenue),
                        targetValue: parseInt(r.targetValue ?? 0, 10),
                        revenueShare: `${Number((r.revenueShare ?? 0) * 100).toFixed(2)}%`
                    };
                });
                // this.showToast('Success', 'Loaded last-year data.', 'success');

                // get current year family target 
                getFamilyTarget({
                    businessUnit: this.businessUnit,
                    subCompany: this.subCompany
                })
                    .then(familyTargetValue => {
                        this.familyTarget = familyTargetValue;
                    })
                    .catch(error => {
                        const msg = error?.body?.message || 'Error loading family target';
                        this.showToast('Error', msg, 'error');
                    });

                // initialize monthly distribution 100/12
                this.monthlyRows = [];
                for (let i = 1; i <= 12; i++) {
                    if (i === 12) {
                        const sumSoFar = this.monthlyRows.reduce((sum, r) => sum + r.value, 0);
                        this.monthlyRows.push({ month: i, label: 'Month ' + i, value: +(100 - sumSoFar).toFixed(2) });
                    } else {
                        this.monthlyRows.push({ month: i, label: 'Month ' + i, value: +(100 / 12).toFixed(2) });
                    }

                    // this.monthlyRows.push({ month: i, label: 'Month ' + i, value: +(100/12).toFixed(2) });
                }
                this.recalculateTotal();
                this.showDistribution = true;

            })
            .catch(error => {
                const msg = error?.body?.message || 'Error loading data';
                this.showToast('Error', msg, 'error');
                console.error(error);
            })
            .finally(() => {
                this.isLoading = false;
            });
    }

    handleMonthlyChange(event) {
        const month = parseInt(event.target.dataset.month);
        const value = parseFloat(event.target.value) || 0;

        this.monthlyRows = this.monthlyRows.map(r => r.month === month ? { ...r, value } : r);
        this.recalculateTotal();
    }


    handleEnterPlanning() {
        // Enter planning mode: hide other components and show distribution controls only
        this.planningMode = true;
        // Ensure monthly table is visible in planning
        this.showDistribution = true;
        // If needed, you could also clear rows/view state here; keeping rows for back navigation context
    }

    handleExitPlanning() {
        // Exit planning mode: show filters/table again
        this.planningMode = false;
        // Keep showDistribution as-is; monthly section is only rendered in planning template
    }

    recalculateTotal() {
        let total = 0;
        this.monthlyRows.forEach(r => total += Number(r.value));
        this.totalPercentage = +(total.toFixed(2));

        if (this.totalPercentage !== 100) {
            this.errorMessage = 'Total percentage must equal 100%';
        } else {
            this.errorMessage = '';
        }
    }

    handleTargetChange(event) {
        const recordId = event.target.dataset.id;
        const value = event.target.value === '' ? null : parseFloat(event.target.value);
        this.rows = this.rows.map(r =>
            r.recordId === recordId ? { ...r, targetValue: value } : r
        );

        this.recalculateTargetTotals();
    }

    get isSaveDisabled() {
        return this.totalPercentage !== 100 || this.isLoading;
    }

    handleRunBatch() {
        if (!this.validateFilters()) return;

        if (this.totalPercentage !== 100) {
            this.showToast('Validation', 'Total percentage must equal 100% before running batch', 'error');
            return;
        }

        this.isLoading = true;

        const distributionList = this.monthlyRows.map(r => r.value);

        const targets = (this.rows || [])
            .filter(r => r.targetValue !== null && r.targetValue !== undefined)
            .map(r => ({
                recordId: r.recordId,
                targetValue: r.targetValue
            }));

        if (!targets.length) {
            this.showToast('Validation', 'Please enter at least one target value.', 'warning');
            this.isLoading = false;
            return;
        }

        startBatch({
            businessUnit: this.businessUnit,
            subCompany: this.subCompany,
            targets: targets,
            distribution: distributionList
        })
            .then(message => {
                this.showToast('Batch Started', message, 'success');
                // End the flow/screen when planning is finished (as requested)
                this.planningMode = false;
                // Optionally clear the screen by hiding distribution and table
                this.showDistribution = false;
                this.rows = [];
            })
            .catch(error => {
                const msg = error?.body?.message || 'Error starting batch';
                this.showToast('Error', msg, 'error');
                console.error(error);
            })
            .finally(() => this.isLoading = false);
    }

    // Format numbers as K/M for display
    formatLargeNumber(value) {
        if (value === null || value === undefined || isNaN(value)) return '';
        const abs = Math.abs(value);
        if (abs >= 1_000_000) {
            return Math.round(value / 1_000_000) + 'M';
        } else if (abs >= 1_000) {
            return Math.round(value / 1_000) + 'K';
        }
        return Math.round(value).toLocaleString();
    }

    showToast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
    }


    recalculateTargetTotals() {
        const totalAllocated = (this.rows || []).reduce((sum, r) => {
            const v = Number(r.targetValue) || 0;
            return sum + v;
        }, 0);

        const familyTotal = parseInt(Number(this.familyTarget) || 0);

        if (familyTotal > 0) {
            const diff = +(familyTotal - totalAllocated).toFixed(2);
            this.remainingTarget = Math.abs(diff);
            this.isOverLimit = diff < 0;
            this.isUnderLimit = diff > 0;
        } else {
            this.remainingTarget = 0;
            this.isOverLimit = false;
            this.isUnderLimit = false;
        }
    }
}
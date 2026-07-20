import { api, LightningElement, track } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import getSubCompanyOptions from '@salesforce/apex/ProductFamilyPlanningController.getSubCompanyOptions';
import getProductFamilyRevenues from '@salesforce/apex/ProductFamilyPlanningController.getProductFamilyRevenues';
import submitProductFamilyTargets from '@salesforce/apex/ProductFamilyPlanningController.submitProductFamilyTargets';

const lastYear = new Date().getFullYear() - 1;
const currentYear = new Date().getFullYear();

export default class ProductFamilyPlanning extends LightningElement {
    @api recordId;
    @track isLoading = false;
    @track subCompanyOptions = [];
    @track subCompanyValue = '';
    @track revenueFieldLabel = '';
    @track showResults = false;
    @track showSuccess = false;
    @track familyData = [];
    @track totalAnnualTarget = 0;
    @track totalLastYearRevenue = 0;
    @track totalAllocatedTarget = 0;
    @track isOverLimit = false;
    @track isUnderLimit = false;

    connectedCallback() {
        this.loadPicklistOptions();
        if (!this.recordId) {
            const rid = this._extractRecordIdFromUrl();
            if (rid) this.recordId = rid;
        }
    }

    _extractRecordIdFromUrl() {
        try {
            const { search, pathname } = window.location;
            // 1) look for recordId or c__recordId in query string
            if (search) {
                const params = new URLSearchParams(search);
                if (params.get('recordId')) return params.get('recordId');
                if (params.get('c__recordId')) return params.get('c__recordId');
                // some pages embed c__params as JSON in a single param (less common)
            }

            // 2) try Lightning URL pattern: /lightning/r/Account/<id>/view
            const lightningMatch = pathname.match(/\/lightning\/r\/[^\/]+\/([A-Za-z0-9]{15,18})\//);
            if (lightningMatch && lightningMatch[1]) return lightningMatch[1];

            // 3) try to find any 15/18-char id in the pathname
            const anyIdMatch = pathname.match(/([A-Za-z0-9]{15,18})/);
            if (anyIdMatch && anyIdMatch[1]) return anyIdMatch[1];

            return null;
        } catch (e) {
            console.error('Error extracting recordId from URL', e);
            return null;
        }
    }

    async loadPicklistOptions() {
        try {
            this.isLoading = true;
            const subCompanyOptions = await getSubCompanyOptions();
            this.subCompanyOptions = [{ label: '--None--', value: '' }, ...subCompanyOptions];
        } catch (error) {
            this.showToast('Error', 'Failed to load filter options: ' + error.body?.message, 'error');
        } finally {
            this.isLoading = false;
        }
    }

    handleFilterChange(event) {
        const field = event.target.name;
        const value = event.target.value;

        if (field === 'subCompany') {
            this.subCompanyValue = value;
            if (value === 'Al Borg') {
                this.revenueFieldLabel = 'Al Borg Revenue';
            } else if (value === 'Borgscan') {
                this.revenueFieldLabel = 'Borgscan Revenue';
            } else if (value === 'Al Mokhtabar') {
                this.revenueFieldLabel = 'Al Mokhtabar Revenue';
            } else {
                this.revenueFieldLabel = '';
            }
        }
    }

    handleTargetChange(event) {
        const familyId = parseInt(event.target.dataset.id, 10);
        const newValue = parseInt(event.target.value, 10) || 0;

        this.familyData = this.familyData.map(family => {
            if (family.id === familyId) {
                return { ...family, currentYearTarget: newValue };
            }
            return family;
        });

        this.calculateTotalAllocated();
    }

    calculateTotalAllocated() {
        this.totalAllocatedTarget = this.familyData.reduce((sum, family) => {
            return sum + (parseInt(family.currentYearTarget, 10) || 0);
        }, 0);
        const difference = this.totalAnnualTarget - this.totalAllocatedTarget;
        const absDiff = Math.abs(difference);
        // Only show warnings if difference is at least 1
        this.isOverLimit = difference < 0 && absDiff >= 1;
        this.isUnderLimit = difference > 0 && absDiff >= 1;
    }

    get remainingTarget() {
        return Math.round(this.totalAnnualTarget - this.totalAllocatedTarget);
    }

    get remainingClass() {
        if (this.isOverLimit) return 'slds-text-color_error';
        if (this.isUnderLimit) return 'slds-text-color_warning';
        return 'slds-text-color_success';
    }

    // Format numbers for preview (k / m)
    formatPreviewNumber(value) {
        const num = Number(value) || 0;
        const abs = Math.abs(num);
        if (abs >= 1000000) {
            return (num / 1000000).toFixed(1).replace(/\.0$/, '') + 'M';
        }
        if (abs >= 1000) {
            return (num / 1000).toFixed(1).replace(/\.0$/, '') + 'K';
        }
        return Math.round(num).toString();
    }

    get totalAnnualTargetPreview() {
        return this.formatPreviewNumber(this.totalAnnualTarget);
    }

    get totalAllocatedTargetPreview() {
        return this.formatPreviewNumber(this.totalAllocatedTarget);
    }

    async handleFind() {
        console.log('Find product families with Sub Company: ' + this.subCompanyValue);

        if (!this.subCompanyValue) {
            this.showToast('Error', 'Sub Company is required', 'error');
            return;
        }

        try {
            this.showSuccess = false;
            this.isLoading = true;
            this.showResults = false;
            this.familyData = [];

            const result = await getProductFamilyRevenues({
                subCompany: this.subCompanyValue,
                totalAnnualTarget: null,
                targetSettingsRecordId: this.recordId
            });

            if (!result || !result.families || result.families.length === 0) {
                this.showToast('Info', 'No product families found for the selected Sub Company.', 'info');
                return;
            }

            this.totalAnnualTarget = result.totalAnnualTarget || 0;
            this.totalLastYearRevenue = result.totalLastYearRevenue || 0;

            this.familyData = result.families.map((wrapper, index) => {
                return {
                    id: index + 1,
                    familyName: wrapper.familyName,
                    lastYearRevenue: wrapper.lastYearRevenue,
                    lastYearRevenueFormatted: this.formatPreviewNumber(wrapper.lastYearRevenue),
                    revenueShareRaw: wrapper.revenueShare,
                    revenueShare: `${Number(wrapper.revenueShare)?.toFixed(2) ?? ''}%`,
                    currentYearTarget: Math.round(Number(wrapper.currentYearTarget) || 0),
                    subCompany: wrapper.subCompany
                };
            });

            this.calculateTotalAllocated();
            this.showResults = true;
            this.showToast('Success', `Found ${result.families.length} product families`, 'success');

        } catch (error) {
            console.log(JSON.stringify(error))
            this.showToast('Error', 'Failed to find product families: ' + error.body?.message, 'error');
        } finally {
            this.isLoading = false;
        }
    }

    get currentYearLabel() {
        return `${currentYear} Target`;
    }

    get isSubmitDisabled() {
        return this.isOverLimit || this.isUnderLimit || this.familyData.length === 0;
    }

    async handleSubmit() {
        try {
            this.isLoading = true;

            // Prepare data for submission
            const targetInputs = this.familyData.map(family => ({
                familyName: family.familyName,
                currentYearTarget: family.currentYearTarget,
                subCompany: family.subCompany
            }));

            const batchJobId = await submitProductFamilyTargets({
                familyTargets: targetInputs,
                subCompany: this.subCompanyValue,
                targetSettingsRecordId: this.recordId
            });

            console.log('Batch job queued with ID: ' + batchJobId);

            // Show success screen
            this.showResults = false;
            this.showSuccess = true;
            this.showToast('Success', 'Product family planning batch job has been queued successfully!', 'success');

        } catch (error) {
            let errorMsg = 'Unknown error';
            if (error && error.body && error.body.message) {
                errorMsg = error.body.message;
            } else if (error && error.message) {
                errorMsg = error.message;
            } else if (typeof error === 'string') {
                errorMsg = error;
            } else {
                errorMsg = JSON.stringify(error);
            }
            console.log('Error in handleSubmit:', errorMsg, error);
            this.showToast('Error', 'Failed to submit targets: ' + errorMsg, 'error');
        } finally {
            this.isLoading = false;
        }
    }

    showToast(title, message, variant) {
        const event = new ShowToastEvent({
            title: title,
            message: message,
            variant: variant
        });
        this.dispatchEvent(event);
    }
}
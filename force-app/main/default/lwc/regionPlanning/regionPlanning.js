import { api, LightningElement, track } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import getSubCompanyOptions from '@salesforce/apex/RegionPlanningController.getSubCompanyOptions';
import getTargetTypeOptions from '@salesforce/apex/RegionPlanningController.getTargetTypeOptions';
import getRegionRevenues from '@salesforce/apex/RegionPlanningController.getRegionRevenues';
import getAreaRevenues from '@salesforce/apex/RegionPlanningController.getAreaRevenues';
import submitAllTargets from '@salesforce/apex/RegionPlanningController.submitAllTargets';

const lastYear = new Date().getFullYear() - 1;
const currentYear = new Date().getFullYear();

export default class RegionPlanning extends LightningElement {
    @api recordId;
    @track isLoading = false;
    @track subCompanyOptions = [];
    @track targetTypeOptions = [];
    @track subCompanyValue = '';
    @track targetTypeValue = '';
    @track showResults = false;
    @track showSuccess = false;
    @track regionData = [];
    @track totalAnnualTarget = 0;
    @track totalLastYearRevenue = 0;
    @track totalAllocatedTarget = 0;
    @track isOverLimit = false;
    @track isUnderLimit = false;
    @track selectedTargetType = '';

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
            const [subCompanyOptions, targetTypeOptions] = await Promise.all([
                getSubCompanyOptions(),
                getTargetTypeOptions()
            ]);
            this.subCompanyOptions = [{ label: '--None--', value: '' }, ...subCompanyOptions];
            this.targetTypeOptions = [{ label: '--None--', value: '' }, ...targetTypeOptions];
        } catch (error) {
            this.showToast('Error', 'Failed to load filter options: ' + (error.body?.message || error.message), 'error');
        } finally {
            this.isLoading = false;
        }
    }

    handleFilterChange(event) {
        const field = event.target.name;
        const value = event.target.value;

        if (field === 'subCompany') {
            this.subCompanyValue = value;
        } else if (field === 'targetType') {
            this.targetTypeValue = value;
        }
    }

    handleTargetChange(event) {
        const regionId = parseInt(event.target.dataset.id, 10);
        const newValue = parseFloat(event.target.value) || 0;

        this.regionData = this.regionData.map(region => {
            if (region.id === regionId) {
                const updated = { ...region, currentYearTarget: newValue };
                // Recalculate area status if areas are loaded
                if (updated.areasLoaded && updated.areas) {
                    this.recalculateAreaStatus(updated);
                }
                return updated;
            }
            return region;
        });

        this.calculateTotalAllocated();
    }

    // Toggle region expand/collapse
    async handleToggleRegion(event) {
        const regionId = parseInt(event.currentTarget.dataset.regionId, 10);

        this.regionData = this.regionData.map(region => {
            if (region.id === regionId) {
                const newExpanded = !region.isExpanded;
                return {
                    ...region,
                    isExpanded: newExpanded,
                    expandIcon: newExpanded ? 'utility:chevrondown' : 'utility:chevronright'
                };
            }
            return region;
        });

        const region = this.regionData.find(r => r.id === regionId);

        // Load areas if expanding and not already loaded
        if (region && region.isExpanded && !region.areasLoaded && !region.areasLoading) {
            await this.loadAreasForRegion(regionId);
        }
    }

    // Expand all regions and load their areas
    async handleExpandAll() {
        // First, expand all regions visually
        this.regionData = this.regionData.map(region => ({
            ...region,
            isExpanded: true,
            expandIcon: 'utility:chevrondown'
        }));

        // Then load areas for all regions that haven't loaded yet
        const regionsToLoad = this.regionData.filter(r => !r.areasLoaded && !r.areasLoading);
        
        for (const region of regionsToLoad) {
            await this.loadAreasForRegion(region.id);
        }
    }

    // Stop event propagation (for input clicks inside header)
    stopPropagation(event) {
        event.stopPropagation();
    }

    // Load areas for a specific region
    async loadAreasForRegion(regionId) {
        const regionIndex = this.regionData.findIndex(r => r.id === regionId);
        if (regionIndex === -1) return;

        const region = this.regionData[regionIndex];

        // Set loading state
        this.regionData = this.regionData.map(r => {
            if (r.id === regionId) {
                return { ...r, areasLoading: true };
            }
            return r;
        });

        try {
            const result = await getAreaRevenues({
                regionName: region.regionName,
                regionTarget: region.currentYearTarget,
                subCompany: this.subCompanyValue,
                targetType: this.targetTypeValue
            });

            const areas = (result.areas || []).map(area => ({
                areaName: area.areaName,
                lastYearRevenue: area.lastYearRevenue,
                lastYearRevenueFormatted: this.formatPreviewNumber(area.lastYearRevenue),
                revenueShareRaw: area.revenueShare,
                revenueShare: `${Number(area.revenueShare)?.toFixed(2) ?? ''}%`,
                defaultTarget: Math.round(area.defaultTarget || 0),
                defaultTargetFormatted: this.formatPreviewNumber(area.defaultTarget || 0),
                currentYearTarget: Math.round(area.defaultTarget || 0)
            }));

            this.regionData = this.regionData.map(r => {
                if (r.id === regionId) {
                    const updated = {
                        ...r,
                        areas: areas,
                        areasLoading: false,
                        areasLoaded: true
                    };
                    this.recalculateAreaStatus(updated);
                    return updated;
                }
                return r;
            });

        } catch (error) {
            console.error('Error loading areas:', error);
            this.showToast('Error', 'Failed to load areas: ' + (error.body?.message || error.message), 'error');

            this.regionData = this.regionData.map(r => {
                if (r.id === regionId) {
                    return { ...r, areasLoading: false };
                }
                return r;
            });
        }
    }

    // Handle area target change
    handleAreaTargetChange(event) {
        const regionId = parseInt(event.target.dataset.regionId, 10);
        const areaName = event.target.dataset.areaName;
        const newValue = parseFloat(event.target.value) || 0;

        this.regionData = this.regionData.map(region => {
            if (region.id === regionId && region.areas) {
                const updatedAreas = region.areas.map(area => {
                    if (area.areaName === areaName) {
                        return { ...area, currentYearTarget: newValue };
                    }
                    return area;
                });
                const updated = { ...region, areas: updatedAreas };
                this.recalculateAreaStatus(updated);
                return updated;
            }
            return region;
        });
    }

    // Recalculate area totals and over/under status for a region
    recalculateAreaStatus(region) {
        if (!region.areas || region.areas.length === 0) {
            region.totalAreaTarget = 0;
            region.areaOverLimit = false;
            region.areaUnderLimit = false;
            region.areasBalanced = false;
            region.areaOverUnderAmount = 0;
            region.areaRemainingClass = '';
            return;
        }

        const totalAreaTarget = region.areas.reduce((sum, area) => {
            return sum + (parseFloat(area.currentYearTarget) || 0);
        }, 0);

        region.totalAreaTarget = Math.round(totalAreaTarget);
        const difference = region.currentYearTarget - totalAreaTarget;
        const absDiff = Math.abs(difference);

        region.areaOverLimit = difference < 0 && absDiff >= 1;
        region.areaUnderLimit = difference > 0 && absDiff >= 1;
        region.areasBalanced = absDiff < 1;
        region.areaOverUnderAmount = Math.round(absDiff);

        if (region.areaOverLimit) {
            region.areaRemainingClass = 'slds-text-color_error';
        } else if (region.areaUnderLimit) {
            region.areaRemainingClass = 'slds-text-color_warning';
        } else {
            region.areaRemainingClass = 'slds-text-color_success';
        }
    }

    calculateTotalAllocated() {
        this.totalAllocatedTarget = this.regionData.reduce((sum, region) => {
            return sum + (parseFloat(region.currentYearTarget) || 0);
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

    get overUnderAmount() {
        return Math.abs(Math.round(this.totalAnnualTarget - this.totalAllocatedTarget));
    }

    get remainingClass() {
        if (this.isOverLimit) return 'slds-text-color_error';
        if (this.isUnderLimit) return 'slds-text-color_warning';
        return 'slds-text-color_success';
    }

    get lastYearLabel() {
        return `${lastYear} ${this.selectedTargetType || 'Revenue'}`;
    }

    get currentYearLabel() {
        return `${currentYear} Target`;
    }

    get isSubmitDisabled() {
        return this.isOverLimit || this.isUnderLimit || this.regionData.length === 0;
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
        console.log('Find regions with Sub Company: ' + this.subCompanyValue + ', Target Type: ' + this.targetTypeValue);

        if (!this.subCompanyValue) {
            this.showToast('Error', 'Sub Company is required', 'error');
            return;
        }

        if (!this.targetTypeValue) {
            this.showToast('Error', 'Target Type is required', 'error');
            return;
        }

        try {
            this.showSuccess = false;
            this.isLoading = true;
            this.showResults = false;
            this.regionData = [];

            const result = await getRegionRevenues({
                subCompany: this.subCompanyValue,
                targetType: this.targetTypeValue,
                targetSettingsRecordId: this.recordId
            });

            if (!result || !result.regions || result.regions.length === 0) {
                this.showToast('Info', 'No regions found for the selected Sub Company and Target Type.', 'info');
                return;
            }

            this.totalAnnualTarget = result.totalAnnualTarget || 0;
            this.totalLastYearRevenue = result.totalLastYearRevenue || 0;
            this.selectedTargetType = this.targetTypeValue;

            this.regionData = result.regions.map((wrapper, index) => {
                const branchesTarget = Math.round(Number(wrapper.currentYearTarget) || 0);
                return {
                    id: index + 1,
                    regionName: wrapper.regionName,
                    lastYearRevenue: wrapper.lastYearRevenue,
                    lastYearRevenueFormatted: this.formatPreviewNumber(wrapper.lastYearRevenue),
                    revenueShareRaw: wrapper.revenueShare,
                    revenueShare: `${Number(wrapper.revenueShare)?.toFixed(2) ?? ''}%`,
                    branchesTarget: branchesTarget,
                    branchesTargetFormatted: this.formatPreviewNumber(branchesTarget),
                    currentYearTarget: branchesTarget,
                    subCompany: wrapper.subCompany,
                    targetType: wrapper.targetType,
                    // Expand/collapse state
                    isExpanded: false,
                    expandIcon: 'utility:chevronright',
                    // Area data
                    areas: [],
                    areasLoading: false,
                    areasLoaded: false,
                    totalAreaTarget: 0,
                    areaOverLimit: false,
                    areaUnderLimit: false,
                    areasBalanced: false,
                    areaOverUnderAmount: 0,
                    areaRemainingClass: ''
                };
            });

            this.calculateTotalAllocated();
            this.showResults = true;
            this.showToast('Success', `Found ${result.regions.length} regions`, 'success');

        } catch (error) {
            console.log(JSON.stringify(error));
            this.showToast('Error', 'Failed to find regions: ' + (error.body?.message || error.message), 'error');
        } finally {
            this.isLoading = false;
        }
    }

    // Check if all regions have their areas balanced
    get hasUnbalancedAreas() {
        return this.regionData.some(region => {
            if (region.areasLoaded) {
                return region.areaOverLimit || region.areaUnderLimit;
            }
            return false;
        });
    }

    // Check if all regions have loaded their areas
    get allAreasLoaded() {
        return this.regionData.every(region => region.areasLoaded);
    }

    get isSubmitDisabledFull() {
        return this.isOverLimit || this.isUnderLimit ||
            this.regionData.length === 0 ||
            !this.allAreasLoaded ||
            this.hasUnbalancedAreas;
    }

    async handleSubmit() {
        try {
            // Check if all areas are loaded
            if (!this.allAreasLoaded) {
                this.showToast('Warning', 'Please expand all regions to load and adjust area targets before submitting.', 'warning');
                return;
            }

            // Check if any areas are unbalanced
            if (this.hasUnbalancedAreas) {
                this.showToast('Warning', 'Some regions have unbalanced area targets. Please adjust before submitting.', 'warning');
                return;
            }

            this.isLoading = true;

            // Prepare data for submission - include regions with their areas
            const allRegionAreas = this.regionData.map(region => ({
                regionName: region.regionName,
                regionTarget: region.currentYearTarget,
                areas: (region.areas || []).map(area => ({
                    areaName: area.areaName,
                    currentYearTarget: area.currentYearTarget
                }))
            }));

            const result = await submitAllTargets({
                allRegionAreas: allRegionAreas,
                subCompany: this.subCompanyValue,
                targetType: this.targetTypeValue
            });

            console.log('Submit result: ' + result);

            // Show success screen
            this.showResults = false;
            this.showSuccess = true;
            this.showToast('Success', result || 'Targets distributed successfully!', 'success');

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
            this.showToast('Error', 'Failed to save targets: ' + errorMsg, 'error');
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
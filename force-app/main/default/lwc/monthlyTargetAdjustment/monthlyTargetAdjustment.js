import { LightningElement, track, api, wire } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { getRecord } from 'lightning/uiRecordApi';
import getMonthOptions from '@salesforce/apex/MonthlyTargetAdjustmentController.getMonthOptions';
import getMonthlyTargets from '@salesforce/apex/MonthlyTargetAdjustmentController.getMonthlyTargets';
import updateMonthlyTargets from '@salesforce/apex/MonthlyTargetAdjustmentController.updateMonthlyTargets';
import getAverageRevenue from '@salesforce/apex/MonthlyTargetAdjustmentController.getAverageRevenue';
import SUB_COMPANY_FIELD from '@salesforce/schema/Account.Sub_Company__c';
import ACCOUNT_TYPE_FIELD from '@salesforce/schema/Account.AccountType__c';
import LIST_OF_IDH_COMPANIES_FIELD from '@salesforce/schema/Account.List_of_IDH_companies__c';

const currentYear = new Date().getFullYear();
const lastYear = currentYear - 1;

const TARGET_TYPES = ['Revenue', 'Visits', 'Tests'];
const MONTH_NAMES = ['January', 'February', 'March', 'April', 'May', 'June',
    'July', 'August', 'September', 'October', 'November', 'December'];

export default class MonthlyTargetAdjustment extends LightningElement {
    @api recordId;

    @track subCompanyValue = '';
    @track listOfIDHCompanies = [];
    @track monthOptions = [];
    @track targetTypeOptions = TARGET_TYPES.map(item => ({ label: item, value: item }));
    @track revenueOfOptions = ['Walkin', 'Corporate'].map(item => ({ label: item, value: item }));

    @track selectedMonths = [];
    @track targetTypeValue = '';
    @track revenueOfValue = '';
    @track isTargetTypeDisabled = false;

    @track targetData = [];
    @track draftValues = [];
    @track isLoading = false;
    @track showResults = false;
    @track isOverTarget = false;
    @track isUnderTarget = false;
    @track annualTargetDisplay = 0;
    @track totalNewTargetDisplay = 0;
    @track differenceDisplay = 0;
    @track unselectedMonthsTotal = 0;

    // Forecast properties
    @track showMonthPicker = false;
    @track forecastMonthOptions = MONTH_NAMES.map((name, index) => ({ label: name, value: (index + 1).toString() }));
    @track selectedForecastMonths = [];
    @track currentEditingRecordId = null;

    // Track which rows have been manually edited in the datatable
    manuallyEditedRows = new Set();

    @wire(getRecord, { recordId: '$recordId', fields: [ACCOUNT_TYPE_FIELD, SUB_COMPANY_FIELD, LIST_OF_IDH_COMPANIES_FIELD] })
    wiredAccountRecord(result) {
        try {
            const fields = result.data.fields;
            console.log(fields)
            this.accountType = fields.AccountType__c.value;
            this.subCompanyValue = fields.Sub_Company__c.value;
            this.listOfIDHCompanies = fields.List_of_IDH_companies__c.value
                ? fields.List_of_IDH_companies__c.value.split(';').map(item => ({ label: item.trim(), value: item.trim() }))
                : [];
            this.revenueOfOptions = [...this.listOfIDHCompanies, ...this.revenueOfOptions];
            this.revenueOfValue = this.subCompanyValue;
        } catch (error) {
            this.showToast('Error', 'Failed to load account record: ' + error.body?.message, 'error');
        }
    }

    get isHiddenRevenueOf() {
        return this.accountType !== 'Dr Lead';
    }

    get isSaveDisabled() {
        return this.isOverTarget || this.isUnderTarget;
    }

    handleRevenueOfChange(event) {
        this.revenueOfValue = event.detail.value;
        if (this.revenueOfValue === 'Walkin' || this.revenueOfValue === 'Corporate') {
            this.targetTypeValue = 'Revenue';
            this.isTargetTypeDisabled = true;
        } else {
            this.isTargetTypeDisabled = false;
        }
    }

    connectedCallback() {
        this.loadOptions();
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

    async loadOptions() {
        try {
            this.isLoading = true;

            const monthOptions = await getMonthOptions();

            this.monthOptions = monthOptions;

        } catch (error) {
            this.showToast('Error', 'Failed to load options: ' + error.body?.message, 'error');
        } finally {
            this.isLoading = false;
        }
    }

    handleMonthChange(event) {
        this.selectedMonths = event.detail.value;
    }

    handleTargetTypeChange(event) {
        this.targetTypeValue = event.detail.value;
    }

    async handleFind() {
        // Validation
        if (this.selectedMonths.length === 0) {
            this.showToast('Error', 'Please select at least one month', 'error');
            return;
        }
        if (!this.revenueOfValue) {
            this.showToast('Error', 'Couldn\'t find Account Sub Company or walkin or corporate', 'error');
            return;
        }
        if (!this.targetTypeValue) {
            this.showToast('Error', 'Target Type is required', 'error');
            return;
        }

        try {
            this.isLoading = true;
            this.showResults = false;
            this.manuallyEditedRows.clear();

            const wrappers = await getMonthlyTargets({
                recordId: this.recordId,
                selectedMonths: this.selectedMonths,
                subCompany: this.subCompanyValue,
                targetType: this.targetTypeValue,
                revenueOf: this.revenueOfValue
            });

            if (wrappers && wrappers.length > 0) {
                // Map to display format with month name
                this.targetData = wrappers.map(w => ({
                    recordId: w.recordId,
                    accountId: w.accountId,
                    accountName: w.accountName,
                    monthNumber: w.monthNumber,
                    monthName: MONTH_NAMES[w.monthNumber - 1],
                    year: w.year,
                    currentTarget: Math.round(w.currentTarget || 0),
                    newTarget: Math.round(w.currentTarget || 0),
                    numHolidays: w.numHolidays || 0,
                    targetField: w.targetField,
                    revenue: Math.round(w.revenue || 0),
                    currentYearTarget: Math.round(w.currentYearTarget || 0),
                    lastYearTargetShare: `${Number(w.lastYearTargetShare).toFixed(2) ?? ''}%`,
                    currentYearShare: '',
                    forecastAverage: 0,
                    forecastDisplay: '-',
                    showForecastPicker: false,
                    selectedMonths: [],
                    isEdited: false,
                    rowClass: ''
                }));

                // Fetch unselected months to calculate their total
                await this.fetchUnselectedMonthsTotal();

                // Calculate current year shares
                this.calculateCurrentYearShares();

                this.showResults = true;
                this.showToast('Success', `Found ${wrappers.length} monthly target records`, 'success');
            } else {
                this.showToast('Info', 'No monthly target records found', 'info');
            }

        } catch (error) {
            this.showToast('Error', 'Failed to fetch monthly targets: ' + error.body?.message, 'error');
        } finally {
            this.isLoading = false;
        }
    }

    handleSave(event) {
        const draftValues = event.detail.draftValues;
        this.saveDraftValues(draftValues);
    }

    // Handle row-level newTarget direct edit - recalculates current year shares
    handleRowTargetChange(event) {
        const recordId = event.target.dataset.id;
        const newTarget = parseInt(event.target.value, 10) || 0;

        // Mark as manually edited
        this.manuallyEditedRows.add(recordId);

        // Update the record
        this.targetData = this.targetData.map(record => {
            if (record.recordId === recordId) {
                return {
                    ...record,
                    newTarget: newTarget,
                    isEdited: true,
                    rowClass: 'edited-row'
                };
            }
            return record;
        });

        // Recalculate all current year shares
        this.calculateCurrentYearShares();
    }

    async fetchUnselectedMonthsTotal() {
        try {
            // Get all months (1-12)
            const allMonths = ['1', '2', '3', '4', '5', '6', '7', '8', '9', '10', '11', '12'];

            // Find unselected months
            const unselectedMonths = allMonths.filter(month => !this.selectedMonths.includes(month));

            if (unselectedMonths.length === 0) {
                this.unselectedMonthsTotal = 0;
                return;
            }

            // Fetch unselected months data
            const unselectedWrappers = await getMonthlyTargets({
                recordId: this.recordId,
                selectedMonths: unselectedMonths,
                subCompany: this.subCompanyValue,
                targetType: this.targetTypeValue,
                revenueOf: this.revenueOfValue
            });

            // Calculate total of unselected months
            if (unselectedWrappers && unselectedWrappers.length > 0) {
                this.unselectedMonthsTotal = unselectedWrappers.reduce((sum, w) => {
                    return sum + Math.round(w.currentTarget || 0);
                }, 0);
            } else {
                this.unselectedMonthsTotal = 0;
            }
        } catch (error) {
            console.error('Error fetching unselected months:', error);
            this.unselectedMonthsTotal = 0;
        }
    }

    async handleSaveAll() {
        try {
            this.isLoading = true;

            const recordsToSave = this.targetData.map(record => ({
                recordId: record.recordId,
                accountId: record.accountId,
                accountName: record.accountName,
                monthNumber: record.monthNumber,
                year: record.year,
                currentTarget: record.currentTarget,
                newTarget: record.newTarget,
                targetField: record.targetField
            }));

            if (recordsToSave.length > 0) {
                await updateMonthlyTargets({ targets: recordsToSave });
                this.showToast('Success', `${recordsToSave.length} record(s) saved successfully`, 'success');

                // Clear tracking and refresh
                this.manuallyEditedRows.clear();
                this.draftValues = [];
                await this.handleFind();
            }
        } catch (error) {
            this.showToast('Error', 'Failed to save: ' + error.body?.message, 'error');
        } finally {
            this.isLoading = false;
        }
    }

    async saveDraftValues(draftValues) {
        try {
            this.isLoading = true;

            // Update targetData with draft values
            const updatedRecords = [];

            draftValues.forEach(draft => {
                const record = this.targetData.find(r => r.recordId === draft.recordId);
                if (record) {
                    // If newTarget was directly edited, use that
                    if (draft.newTarget !== undefined) {
                        record.newTarget = parseInt(draft.newTarget, 10);
                    }

                    updatedRecords.push({
                        recordId: record.recordId,
                        accountId: record.accountId,
                        accountName: record.accountName,
                        monthNumber: record.monthNumber,
                        year: record.year,
                        currentTarget: record.currentTarget,
                        newTarget: record.newTarget,
                        targetField: record.targetField
                    });
                }
            });

            if (updatedRecords.length > 0) {
                await updateMonthlyTargets({ targets: updatedRecords });

                this.showToast('Success', `${updatedRecords.length} record(s) updated successfully`, 'success');
                this.draftValues = [];

                await this.handleFind();
            }

        } catch (error) {
            this.showToast('Error', 'Failed to save: ' + error.body?.message, 'error');
        } finally {
            this.isLoading = false;
        }
    }

    calculateCurrentYearShares() {
        if (this.targetData.length === 0) return;

        //  the annual target from the first record (all should have same currentYearTarget)
        const annualTarget = this.targetData[0].currentYearTarget || 0;

        //  total of all new targets for selected months
        const totalSelectedNewTarget = this.targetData.reduce((sum, record) => {
            return sum + (parseInt(record.newTarget, 10) || 0);
        }, 0);

        //  total including unselected months
        const totalNewTarget = totalSelectedNewTarget + this.unselectedMonthsTotal;

        //  if total exceeds or is under the annual target
        const difference = annualTarget - totalNewTarget;
        this.isOverTarget = totalNewTarget > annualTarget;
        this.isUnderTarget = totalNewTarget < annualTarget && annualTarget > 0 && Math.abs(difference) > 0;

        this.annualTargetDisplay = annualTarget;
        this.totalNewTargetDisplay = totalNewTarget;
        this.differenceDisplay = Math.abs(difference);

        // Calculate percentage share for each record
        this.targetData = this.targetData.map(record => {
            const share = annualTarget > 0
                ? ((parseInt(record.newTarget, 10) || 0) / annualTarget * 100).toFixed(2)
                : '0.00';
            return {
                ...record,
                currentYearShare: `${share}%`,
                rowClass: record.isEdited ? 'edited-row' : ''
            };
        });
    }

    handleEditForecast(event) {
        event.stopPropagation();
        const recordId = event.currentTarget.dataset.id;

        // Close all other pickers and open this one
        this.targetData = this.targetData.map(r => ({
            ...r,
            showForecastPicker: r.recordId === recordId ? !r.showForecastPicker : false
        }));
    }

    closeMonthPicker(event) {
        const recordId = event.currentTarget.dataset.id;
        this.targetData = this.targetData.map(r => ({
            ...r,
            showForecastPicker: r.recordId === recordId ? false : r.showForecastPicker
        }));
    }

    handleForecastMonthChange(event) {
        const recordId = event.target.dataset.id;
        const selectedMonths = event.detail.value;

        this.targetData = this.targetData.map(r => ({
            ...r,
            selectedMonths: r.recordId === recordId ? selectedMonths : r.selectedMonths
        }));
    }

    async applyForecastMonths(event) {
        const recordId = event.currentTarget.dataset.id;
        const record = this.targetData.find(r => r.recordId === recordId);

        if (!record || !record.selectedMonths || record.selectedMonths.length === 0) {
            this.showToast('Error', 'Please select at least one month', 'error');
            return;
        }

        try {
            this.isLoading = true;

            const average = await getAverageRevenue({
                accountId: record.accountId,
                months: record.selectedMonths.map(m => parseInt(m, 10)),
                revenueOf: this.revenueOfValue,
                targetType: this.targetTypeValue
            });

            // Update the forecast average for the row
            this.targetData = this.targetData.map(r => {
                if (r.recordId === recordId) {
                    return {
                        ...r,
                        forecastAverage: Math.round(average || 0),
                        forecastDisplay: Math.round(average || 0).toString(),
                        showForecastPicker: false
                    };
                }
                return r;
            });

            this.showToast('Success', 'Forecast updated successfully', 'success');
        } catch (error) {
            this.showToast('Error', 'Failed to calculate forecast: ' + error.body?.message, 'error');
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
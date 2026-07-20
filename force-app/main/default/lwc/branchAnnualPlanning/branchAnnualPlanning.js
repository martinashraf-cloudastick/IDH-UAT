import { api, LightningElement, track } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import getSubCompanyOptions from '@salesforce/apex/BranchPlanningController.getSubCompanyOptions';
import getFilteredBranches from '@salesforce/apex/BranchPlanningController.getFilteredBranches';
import planAnnualBranchesRevenue from '@salesforce/apex/BranchPlanningController.planAnnualBranchesRevenue';

const lastYear = new Date().getFullYear() - 1;
// const currentYear = new Date().getFullYear();

const TARGET_TYPES = ['Revenue', 'Visits', 'Tests'];

export default class BranchAnnualPlanning extends LightningElement {
    @api recordId;
    @track isLoading = false;
    @track subCompanyOptions = [];
    @track subCompanyValue = '';
    @track targetTypeOptions = TARGET_TYPES.map(item => ({ label: item, value: item }));
    @track targetTypeValue = '';
    @track revenueField;
    @track revenueFieldLabel;
    @track showResults = false;
    @track showSuccess = false;
    @track accountData = [];
    @track columns = [
        {
            label: 'Account Name',
            fieldName: 'accountLink',
            type: 'url',
            sortable: true,
            typeAttributes: { label: { fieldName: 'Name' }, target: '_blank' }
        },
    ];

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
            const [subCompanyOptions] = await Promise.all([
                getSubCompanyOptions(),
            ]);

            this.subCompanyOptions = [{ label: '--None--', value: '' }, ...subCompanyOptions];

        } catch (error) {
            this.showToast('Error', 'Failed to load filter options: ' + error.body.message, 'error');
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
                this.revenueField = 'AlBorg_Revenue__c';
                this.revenueFieldLabel = 'Al Borg Revenue';
            } else if (value === 'Borgscan') {
                this.revenueField = 'AlBorgscan_Revenue__c';
                this.revenueFieldLabel = 'Borgscan Revenue';
            } else if (value === 'Al Mokhtabar') {
                this.revenueField = 'AlMokhtabar_Revenue__c';
                this.revenueFieldLabel = 'Al Mokhtabar Revenue';
            }
        } else if (field === 'targetType') {
            this.targetTypeValue = value;
        }
    }

    async handleFind() {
        console.log('Find branches with Sub Company: ' + this.subCompanyValue + ', Target Type: ' + this.targetTypeValue);
        // validate required fields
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
            this.accountData = [];

            const accountWrappers = await getFilteredBranches({ subCompany: this.subCompanyValue, targetType: this.targetTypeValue });
            if (!accountWrappers || accountWrappers.length === 0) {
                this.showToast('Info', 'No branches found for the selected Sub Company.', 'info');
                return;
            }
            this.accountData = accountWrappers.map(wrapper => {
                console.log('Processing account: ' + wrapper.account.Id + ', Last Year Revenue: ' + wrapper.lastYearRevenue + ', Revenue Share: ' + wrapper.revenueShare);
                // add accountLink so datatable can render a clickable URL to the record
                return { ...wrapper.account, accountLink: '/' + wrapper.account.Id, [this.revenueField]: wrapper.lastYearRevenue, branchLastYearRevenueShare: `${Number(wrapper.revenueShare)?.toFixed(2) ?? ''}%` };
            });

            // Update columns to include revenue field
            this.columns = [...this.columns.filter(col => !col.added),
            {
                label: `${lastYear} ${this.targetTypeValue}`,
                fieldName: this.revenueField,
                type: 'number',
                sortable: true,
                cellAttributes: { alignment: 'left' },
                added: true
            },
            {
                label: `${lastYear} ${this.targetTypeValue} Share (%)`,
                fieldName: 'branchLastYearRevenueShare',
                type: 'text',
                sortable: true,
                cellAttributes: { alignment: 'left' },
                added: true
            }];
            console.log(JSON.stringify(this.accountData))
            console.log(' Columns after adding revenue field:', this.columns);
            this.showResults = true;
            this.showToast('Success', `Found ${accountWrappers.length} sample Branches`, 'success');
            console.log('success');

        } catch (error) {
            this.showToast('Error', 'Failed to find branches: ' + error.body.message, 'error');
        } finally {
            this.isLoading = false;
        }
    }

    async handlePlan() {
        try {
            this.isLoading = true;
            console.log('Planning annual branch revenue for Sub Company: ' + this.subCompanyValue);
            console.log('recordId: ' + this.recordId);
            await planAnnualBranchesRevenue({ targetSettingsRecordId: this.recordId, subCompany: this.subCompanyValue, targetType: this.targetTypeValue });
            // Hide results and show success screen
            this.showResults = false;
            this.showSuccess = true;
        } catch (error) {
            console.log(' Error during planning: ' + JSON.stringify(error));
            this.showToast('Error', 'Failed to initiate annual branch revenue planning: ' + error.body.message, 'error');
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
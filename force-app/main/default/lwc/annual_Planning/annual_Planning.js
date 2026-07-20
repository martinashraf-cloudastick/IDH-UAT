import { LightningElement, track, api, wire } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import getAccountTypeOptions from '@salesforce/apex/AnnualPlanningController.getAccountTypeOptions';
import getSubCompanyOptions from '@salesforce/apex/AnnualPlanningController.getSubCompanyOptions';
import getCategoryOptions from '@salesforce/apex/AnnualPlanningController.getCategoryOptions';
import getFilteredAccounts from '@salesforce/apex/AnnualPlanningController.getFilteredAccounts';
import getRevenueField from '@salesforce/apex/AnnualPlanningController.getRevenueField';
import executePlan from '@salesforce/apex/AnnualPlanningController.executePlan';
import { getObjectInfo } from 'lightning/uiObjectInfoApi';
import ATR_OBJECT from '@salesforce/schema/AccountTargetRevenue__c';
import getDefaultFactorIncrease from '@salesforce/apex/AnnualPlanningController.getDefaultFactorIncrease';
import getIsActiveTargetSetting from '@salesforce/apex/AnnualPlanningController.getIsActiveTargetSetting';
import updatePercentages from '@salesforce/apex/AnnualPlanningController.updatePercentages';
import getStats from '@salesforce/apex/AnnualPlanningController.getStats';
import getClassOptions from '@salesforce/apex/AnnualPlanningController.getClassOptions';


const TARGET_TYPES = ['Revenue', 'Visits', 'Tests'];
const REVENUE_TYPES = ['Walkin', 'Corporate'];
const lastYear = new Date().getFullYear() - 1;
const currentYear = new Date().getFullYear();

export default class Annual_Planning extends LightningElement {
    @api recordId;
    @track targetSetting;
    // stats;
    @track totalLastYearRevenue;
    @track growth;
    @track totalIDHTarget;
    @track baseTotalIDHTarget;
    @track avgLastYearRevenue;
    @track avgTarget;
    @track totalTarget;
    @track numberOfAccounts;

    @track accountTypeOptions = [];
    @track subCompanyOptions = [];
    @track categoryOptions = [];
    @track classTypeOptions = [];
    @track targetTypeOptions = [{ label: '--None--', value: '' }, ...TARGET_TYPES.map(item => ({ label: item, value: item }))];
    @track revenueTypeOptions = [{ label: '--None--', value: '' }, ...REVENUE_TYPES.map(item => ({ label: item, value: item }))];

    @track accountTypeValue = '';
    @track subCompanyValue = '';
    @track categoryValue = '';
    @track classTypeValue = '';
    @track targetTypeValue = '';
    @track revenueTypeValue = '';
    @track revenueField;
    // Factor entered by user as percentage (100 = no change, 130 = +30%)
    @track factorIncrease = 100;
    @track factorMultiplier = 1.0;
    // Total manual increase distributed proportionally by each account's contribution
    @track manualIncrease = 0;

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

    @track isCategoryDisabled = true;
    @track isClassTypeDisabled = true;

    @track isLoading = false;
    @track showResults = false;
    @track showPlanningPhase = false;
    @track showNoResults = false;
    @track accountCount = 0;

    @track monthlyDistribution = [];

    @wire(getObjectInfo, { objectApiName: ATR_OBJECT })
    atrObjectInfo;

    get totalPercentage() {
        return this.monthlyDistribution.reduce((sum, month) => sum + parseFloat(month.percentage || 0), 0).toFixed(2);
    }

    get isPercentageValid() {
        return Math.abs(parseFloat(this.totalPercentage) - 100) < 0.001;
    }

    get isSubmitDisabled() {
        return !this.isPercentageValid;
    }

    // Dynamic field-level help text for comboboxes that may be disabled
    get categoryFieldHelp() {
        if (this.isCategoryDisabled) {
            return 'Category is disabled until an Account Type is selected (needs Corporate).';
        }
        return 'Category options depend on selected Target Type.';
    }

    get subCompanyFieldHelp() {
        return 'Select a Sub Company to filter accounts.';
    }

    get revenueTypeFieldHelp() {
        return 'Select Revenue Type: Walkin or Corporate. This field is required.';
    }

    get classTypeHelp() {
        if (this.isClassTypeDisabled) {
            return 'Class is disabled if the Account Type is not "Dr".';
        }
    }

    get isFactorDisabled() {
        return this.manualIncrease > 0;
    }

    get isManualDisabled() {
        return this.factorIncrease !== 100 && this.factorIncrease !== 0 && this.factorIncrease !== '';
    }

    connectedCallback() {
        this.loadPicklistOptions();
        this.initializeMonthlyDistribution();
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

    // Initialize monthly distribution with equal percentages
    initializeMonthlyDistribution() {
        const monthNames = ['January', 'February', 'March', 'April', 'May', 'June',
            'July', 'August', 'September', 'October', 'November', 'December'];

        const base = parseFloat((100 / 12).toFixed(2));
        const monthly = monthNames.map((name, index) => ({
            monthNumber: index + 1,
            monthName: name,
            percentage: base.toFixed(2)
        }));

        const total = monthly.reduce((sum, m) => sum + parseFloat(m.percentage || 0), 0);
        const remainder = parseFloat((100 - total).toFixed(2));
        if (Math.abs(remainder) >= 0.01) {
            const last = monthly[monthly.length - 1];
            last.percentage = (parseFloat(last.percentage) + remainder).toFixed(2);
        }

        this.monthlyDistribution = monthly;
        // console.log(this.monthlyDistribution.reduce((sum, month) => sum + parseFloat(month.percentage || 0), 0).toFixed(2));
    }

    async loadPicklistOptions() {
        try {
            this.isLoading = true;

            const [accountTypeOptions, subCompanyOptions, categoryOptions, classOptions] = await Promise.all([
                getAccountTypeOptions(),
                getSubCompanyOptions(),
                getCategoryOptions(),
                getClassOptions()
            ]);

            this.accountTypeOptions = [{ label: '--None--', value: '' }, ...accountTypeOptions];
            this.categoryOptions = [{ label: '--None--', value: '' }, ...categoryOptions];
            this.subCompanyOptions = [{ label: '--None--', value: '' }, ...subCompanyOptions];
            this.classTypeOptions = [{ label: '--None--', value: '' }, ...classOptions];

        } catch (error) {
            this.showToast('Error', 'Failed to load filter options: ' + error.body.message, 'error');
        } finally {
            this.isLoading = false;
        }
    }

    changeDiabledFields() {
        // reset to prevent both being disabled
        this.isCategoryDisabled = false;
        this.isClassTypeDisabled = false;
        // Disable category
        if (this.accountTypeValue !== 'Corporate Lead') {
            this.isCategoryDisabled = true;
            this.categoryValue = '';
        }
        // Disable class
        if (this.accountTypeValue !== 'Dr Lead') {
            this.isClassTypeDisabled = true;
            this.classTypeValue = '';
        }
    }

    handleFilterChange(event) {
        const fieldName = event.target.name;
        const value = event.detail.value;

        switch (fieldName) {
            case 'accountType':
                this.accountTypeValue = value;
                break;
            case 'subCompany':
                this.subCompanyValue = value;
                break;
            case 'category':
                this.categoryValue = value;
                break;
            case 'targetType':
                this.targetTypeValue = value;
                break;
            case 'revenueType':
                this.revenueTypeValue = value;
                break;
            case 'classType':
                this.classTypeValue = value;
                break;
            default:
                break;
        }
        this.changeDiabledFields()
    }

    handleFactorChange(event) {
        // store percent as entered (e.g. 130), compute multiplier as percent/100
        this.factorIncrease = parseFloat(event.detail.value) || 0;
        this.factorMultiplier = this.factorIncrease / 100 || 1.0;
        // Either/or: reset manual when factor is changed from default
        if (this.factorIncrease !== 100) {
            this.manualIncrease = 0;
        }
        this.recalculateTargets();
    }

    handleManualIncreaseChange(event) {
        this.manualIncrease = parseFloat(event.detail.value);
        if (Number.isNaN(this.manualIncrease) || this.manualIncrease === null || this.manualIncrease === undefined) {
            this.manualIncrease = 0;
        }
        // Either/or: reset factor when manual is set
        if (this.manualIncrease > 0) {
            this.factorIncrease = 100;
            this.factorMultiplier = 1.0;
        }
        this.recalculateTargets();
    }

    recalculateTargets() {
        if (!this.accountData || this.accountData.length === 0 || !this.revenueField) return;
        const manual = parseFloat(this.manualIncrease) || 0;
        const factor = parseFloat(this.factorMultiplier) || 1.0;
        this.accountData = this.accountData.map(a => {
            const lastYearValue = a[this.revenueField] ? parseFloat(a[this.revenueField]) : 0;
            let target;
            if (manual > 0) {
                const contribution = this.totalLastYearRevenue > 0 ? (lastYearValue / this.totalLastYearRevenue) : 0;
                target = manual * contribution;
            } else {
                target = lastYearValue * factor;
            }
            return { ...a, thisYearTarget: target?.toFixed(0) };
        });

        // Update stats — either manual total or factor-based total
        this.totalTarget = manual > 0 ? manual : this.totalLastYearRevenue * factor;
        const yearChange = this.totalTarget - this.totalLastYearRevenue;
        this.totalIDHTarget = this.baseTotalIDHTarget + yearChange;
        this.avgTarget = this.totalTarget / this.numberOfAccounts;
        this.growth = ((this.totalTarget / this.totalLastYearRevenue) - 1) * 100;
    }

    async handleFind() {
        // validate required fields
        if (!this.accountTypeValue) {
            this.showToast('Error', 'Account Type is required', 'error');
            return;
        }
        if (!this.targetTypeValue) {
            this.showToast('Error', 'Target Type is required', 'error');
            return;
        }
        if (!this.revenueTypeValue) {
            this.showToast('Error', 'Revenue Type is required', 'error');
            return;
        }
        // require Sub Company for non-doctor account types 
        if (this.accountTypeValue !== 'Dr Lead' && !this.subCompanyValue) {
            this.showToast('Error', 'Sub Company is required for non-doctor Account Types', 'error');
            return;
        }
        // require Sub Company for doctor accounts with target type other than revenue
        if (this.accountTypeValue === 'Dr Lead' && this.targetTypeValue !== 'Revenue' && !this.subCompanyValue) {
            this.showToast('Error', 'Sub Company is required for doctor Account Type when Target Type is not Revenue', 'error');
            return;
        }

        try {
            this.isLoading = true;
            this.showResults = false;
            this.showNoResults = false;
            this.accountData = [];

            const defaultFactorIncrease = await getDefaultFactorIncrease({ subCompany: this.subCompanyValue, targetType: this.targetTypeValue, accountType: this.accountTypeValue, revenueType: this.revenueTypeValue, targetSettingsId: this.recordId });
            if (defaultFactorIncrease) {
                this.factorIncrease = defaultFactorIncrease;
                this.factorMultiplier = this.factorIncrease / 100;
            } else {
                this.factorIncrease = 100;
                this.factorMultiplier = 1.0;
            }

            const accountsRevenueWrappers = await getFilteredAccounts({
                accountType: this.accountTypeValue,
                subCompany: this.subCompanyValue,
                category: this.categoryValue,
                targetType: this.targetTypeValue,
                revenueType: this.revenueTypeValue,
                classType: this.classTypeValue,
            });

            console.log('accountRevenueWrappers:', JSON.stringify(accountsRevenueWrappers));

            if (accountsRevenueWrappers && accountsRevenueWrappers.length > 0) {

                this.revenueField = await getRevenueField({ subCompany: this.subCompanyValue, targetType: this.targetTypeValue, revenueType: this.revenueTypeValue });
                if (!this.revenueField) {
                    throw new Error('Unable to determine revenue field for the selected Sub Company and Target Type.');
                }
                this.accountData = accountsRevenueWrappers.map(a => {
                    const revenueFieldValue = a.revenueValue;
                    const total = revenueFieldValue ? parseFloat(revenueFieldValue) : 0;
                    // Initial target uses factor only; contribution-based manual increase applied after stats load
                    const target = total * this.factorMultiplier;
                    // add accountLink so the datatable can render a clickable URL that opens in a new tab
                    return { ...a.account, accountLink: '/' + a.account.Id, [this.revenueField]: revenueFieldValue, thisYearTarget: target.toFixed(0) };
                });
                console.log('revenue field:' + this.revenueField);
                const revenueFieldLabel = this.getFieldLabel(this.revenueField)
                // Update columns to include revenue field and target
                this.columns = [...this.columns.filter(col => !col.added),
                {
                    label: `${revenueFieldLabel} ${lastYear}`,
                    fieldName: this.revenueField,
                    type: 'number',
                    sortable: true,
                    added: true
                },
                {
                    label: `${revenueFieldLabel} Target ${currentYear}`,
                    fieldName: 'thisYearTarget',
                    type: 'number',
                    sortable: true,
                    cellAttributes: { class: 'slds-text-color_success' },
                    added: true
                }];

                this.showResults = true;
                this.showToast('Success', `Found ${accountsRevenueWrappers.length} sample accounts`, 'success');

                // get stats
                const stats = await getStats({ subCompany: this.subCompanyValue, targetType: this.targetTypeValue, classType: this.classTypeValue, revenueType: this.revenueTypeValue, accountType: this.accountTypeValue, factorIncrease: this.factorIncrease, manualIncrease: this.manualIncrease, targetSettingsId: this.recordId });
                console.log('Stats:', JSON.stringify(stats));
                this.totalLastYearRevenue = stats.totalLastYearRevenue;
                this.growth = stats.growth;
                this.totalIDHTarget = stats.totalIDHTarget;
                this.baseTotalIDHTarget = stats.totalIDHTarget;
                // Calculate initial yearChange to get the true base
                const initialTotalTarget = this.manualIncrease > 0 ? this.manualIncrease : this.totalLastYearRevenue * this.factorMultiplier;
                const initialYearChange = initialTotalTarget - this.totalLastYearRevenue;
                this.baseTotalIDHTarget = stats.totalIDHTarget - initialYearChange;
                this.avgLastYearRevenue = stats.avgLastYearRevenue;
                this.avgTarget = stats.avgTarget;
                this.totalTarget = stats.totalTarget;
                this.numberOfAccounts = stats.numberOfAccounts || 1;
                // Re-apply contribution-based manual increase now that totalLastYearRevenue is available
                this.recalculateTargets();
            } else {
                this.accountData = [];
                this.showNoResults = true;
                this.showToast('Info', 'No accounts found matching your criteria', 'info');
            }

        } catch (error) {
            this.showToast('Error', 'Failed to search accounts: ' + (error.body?.message || error.message), 'error');
            this.accountData = [];
            this.showNoResults = true;
        } finally {
            this.isLoading = false;
        }
    }

    async handlePlan() {

        await updatePercentages({
            targetSettingsId: this.recordId,
            subCompany: this.subCompanyValue,
            targetType: this.targetTypeValue,
            accountType: this.accountTypeValue,
            revenueType: this.revenueTypeValue,
            factorMultiplier: this.factorMultiplier
        })

        this.showToast('Success', 'Updated Target Setting percentages based on your selections.', 'success');

        const isActive = await getIsActiveTargetSetting({ targetSettingsId: this.recordId });
        if (!isActive) {
            this.showToast('Warning', 'The selected Target Setting is not active. Please select an active Target Setting to proceed.', 'warning');
            return;
        }
        this.accountCount = this.accountData.length;
        this.showResults = false;
        this.showPlanningPhase = true;
    }

    handlePercentageChange(event) {
        const monthNumber = parseInt(event.target.dataset.month);
        const newValue = event.detail.value;

        this.monthlyDistribution = this.monthlyDistribution.map(month => {
            if (month.monthNumber === monthNumber) {
                return { ...month, percentage: newValue };
            }
            return month;
        });
    }

    handlePercentageBlur(event) {
        const monthNumber = parseInt(event.target.dataset.month);
        const rawValue = event.target.value;
        const numValue = parseFloat(rawValue) || 0;

        this.monthlyDistribution = this.monthlyDistribution.map(month => {
            if (month.monthNumber === monthNumber) {
                // format to 2 decimals on blur
                return { ...month, percentage: numValue.toFixed(2) };
            }
            return month;
        });
    }

    handleBack() {
        this.showPlanningPhase = false;
        this.showResults = true;
        this.initializeMonthlyDistribution();
    }

    async handleSubmit() {
        if (!this.isPercentageValid) {
            this.showToast('Warning', 'Monthly percentages must total 100%', 'warning');
            return;
        }
        try {
            this.isLoading = true;
            const planningData = {
                accountType: this.accountTypeValue,
                subCompany: this.subCompanyValue,
                category: this.categoryValue,
                targetType: this.targetTypeValue,
                classType: this.classTypeValue,
                revenueType: this.revenueTypeValue,
                factorMultiplier: this.factorMultiplier, // convert percent to multiplier
                manualIncrease: this.manualIncrease,
                // [{"monthNumber":1,"monthName":"January","percentage":"8.333"} => [8.333, ...]
                monthlyDistribution: this.monthlyDistribution.map(m => parseFloat(m.percentage) / 100), // convert percent to decimal
                targetSettingsId: this.recordId
            };

            await executePlan(planningData);

            console.log('Planning Data:', JSON.stringify(planningData));

            this.showToast('Success', 'Planning submitted successfully! Batch process will begin shortly.', 'success');

            this.showPlanningPhase = false;
            this.showResults = false;
            this.accountData = [];
            this.accountCount = 0;

        } catch (error) {
            this.showToast('Error', 'Failed to submit plan: ' + (error.body?.message || error.message), 'error');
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

    getFieldLabel(fieldApiName) {
        if (!fieldApiName) return '';
        // prefer the ATR object metadata (child object)
        if (this.atrObjectInfo && this.atrObjectInfo.data && this.atrObjectInfo.data.fields) {
            const fld = this.atrObjectInfo.data.fields[fieldApiName];
            if (fld && fld.label) return fld.label;
        }
        // fallback: friendly name from API
        return (fieldApiName || '').replace(/__c$/, '').replace(/_/g, ' ');
    }
}
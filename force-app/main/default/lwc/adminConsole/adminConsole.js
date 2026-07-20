import { LightningElement, track } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import hasSalaryPermission from '@salesforce/customPermission/Manage_Monthly_Salaries';
import hasLockPermission from '@salesforce/customPermission/Lock_Employee_Time_Cards';

const MASS_ACTION_RECORD_ID = 'a2kNM000CSUZe1EYYT';
const MASS_ACTION_OBJECT = 'dca_mass_action__Mass_Action_Configuration__c';

const VIEW_HOME = 'home';
const VIEW_COMMISSIONS = 'commissions';
const VIEW_SALARIES = 'salaries';
const VIEW_LOCK = 'lock';

export default class AdminConsole extends NavigationMixin(LightningElement) {
    @track searchTerm = '';
    currentView = VIEW_HOME;
    _allTiles = [];

    connectedCallback() {
        this._allTiles = this.buildTileCatalog();
    }

    buildTileCatalog() {
        return [
            {
                id: 'salaries',
                view: VIEW_SALARIES,
                section: 'Compensation',
                title: 'Monthly Salaries',
                description:
                    'View and edit employee salaries for a selected month; copy from another month; import or export CSV.',
                icon: 'utility:money',
                iconClass: 'admin-tile__icon admin-tile__icon_money',
                enabled: hasSalaryPermission,
                requiresNav: true
            },
            {
                id: 'commissions',
                view: VIEW_COMMISSIONS,
                section: 'Compensation',
                title: 'Commissions Management',
                description: 'Run commission calculation jobs and lock time cards for payroll.',
                icon: 'utility:percent',
                iconClass: 'admin-tile__icon admin-tile__icon_commission',
                enabled: hasSalaryPermission || hasLockPermission,
                requiresNav: true
            },
            {
                id: 'mass-action',
                view: null,
                section: 'Commissions',
                title: 'Manage Commissions Job',
                description: 'Open the Mass Action configuration to run commission calculations.',
                icon: 'utility:settings',
                iconClass: 'admin-tile__icon admin-tile__icon_settings',
                enabled: true,
                requiresNav: false,
                parentView: VIEW_COMMISSIONS,
                isExternalNav: true
            },
            {
                id: 'lock-etc',
                view: VIEW_LOCK,
                section: 'Commissions',
                title: 'Lock / Unlock Employee Time Cards',
                description:
                    'Lock or unlock employee time cards and month AUTRs for a selected period.',
                icon: 'utility:lock',
                iconClass: 'admin-tile__icon admin-tile__icon_lock',
                enabled: hasLockPermission,
                requiresNav: true,
                parentView: VIEW_COMMISSIONS
            }
        ];
    }

    get isHome() {
        return this.currentView === VIEW_HOME;
    }

    get isCommissions() {
        return this.currentView === VIEW_COMMISSIONS;
    }

    get isSalaries() {
        return this.currentView === VIEW_SALARIES;
    }

    get isLock() {
        return this.currentView === VIEW_LOCK;
    }

    get showBack() {
        return !this.isHome;
    }

    get backLabel() {
        if (this.isCommissions) {
            return 'Admin Console';
        }
        if (this.isLock || this.isSalaries) {
            return this.isLock ? 'Commissions Management' : 'Admin Console';
        }
        return 'Back';
    }

    get pageTitle() {
        switch (this.currentView) {
            case VIEW_SALARIES:
                return 'Monthly Salaries';
            case VIEW_COMMISSIONS:
                return 'Commissions Management';
            case VIEW_LOCK:
                return 'Lock / Unlock Time Cards';
            default:
                return 'Admin Console';
        }
    }

    get pageSubtitle() {
        switch (this.currentView) {
            case VIEW_HOME:
                return 'Manage compensation, employee time cards, and operational payroll settings.';
            case VIEW_SALARIES:
                return 'Edit salaries on employee time cards for the selected month.';
            case VIEW_COMMISSIONS:
                return 'Commission jobs and time card lock controls.';
            case VIEW_LOCK:
                return 'Locked cards are excluded from target and commission calculation.';
            default:
                return '';
        }
    }

    get filteredTiles() {
        if (!this._allTiles?.length) {
            return [];
        }
        const term = (this.searchTerm || '').trim().toLowerCase();
        const parentView = this.isHome ? VIEW_HOME : this.currentView;
        return this._allTiles
            .filter((t) => {
                const parent = t.parentView || VIEW_HOME;
                if (parent !== parentView) {
                    return false;
                }
                if (!t.enabled) {
                    return false;
                }
                if (!term) {
                    return true;
                }
                const haystack = `${t.title} ${t.description} ${t.section}`.toLowerCase();
                return haystack.includes(term);
            })
            .map((t) => ({
                ...t,
                key: t.id,
                disabled: !t.enabled
            }));
    }

    get hasVisibleTiles() {
        return this.filteredTiles.length > 0;
    }

    get sectionLabel() {
        return this.isHome ? 'Compensation' : 'Actions';
    }

    get tileCountLabel() {
        const n = this.filteredTiles.length;
        return `${n} module${n === 1 ? '' : 's'}`;
    }

    handleSearchChange(event) {
        this.searchTerm = event.target.value;
    }

    handleBack() {
        if (this.isLock) {
            this.currentView = VIEW_COMMISSIONS;
        } else {
            this.currentView = VIEW_HOME;
            this.searchTerm = '';
        }
    }

    handleTileClick(event) {
        const tileId = event.currentTarget.dataset.id;
        const tile = this._allTiles.find((t) => t.id === tileId);
        if (!tile || !tile.enabled) {
            return;
        }
        if (tile.isExternalNav) {
            this.navigateToMassAction();
            return;
        }
        if (tile.view) {
            this.currentView = tile.view;
        }
    }

    navigateToMassAction() {
        this[NavigationMixin.Navigate]({
            type: 'standard__recordPage',
            attributes: {
                recordId: MASS_ACTION_RECORD_ID,
                objectApiName: MASS_ACTION_OBJECT,
                actionName: 'view'
            }
        });
    }
}
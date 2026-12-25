import { LightningElement } from 'lwc';
import {
  loadThemePreference,
  saveThemePreference,
  THEME_DARK,
  THEME_LIGHT
} from 'c/paceThemeUtil';
import { parseExcelAuRows, buildAuExportWorkbook } from 'c/auExcel';
import searchUsers from '@salesforce/apex/AuBulkManagerController.searchUsers';
import searchAccounts from '@salesforce/apex/AuBulkManagerController.searchAccounts';
import previewTransfer from '@salesforce/apex/AuBulkManagerController.previewTransfer';
import executeTransfer from '@salesforce/apex/AuBulkManagerController.executeTransfer';
import previewAssignManual from '@salesforce/apex/AuBulkManagerController.previewAssignManual';
import previewAssignCSV from '@salesforce/apex/AuBulkManagerController.previewAssignCSV';
import executeAssign from '@salesforce/apex/AuBulkManagerController.executeAssign';
import executeAssignFromRows from '@salesforce/apex/AuBulkManagerController.executeAssignFromRows';
import previewDeactivateManual from '@salesforce/apex/AuBulkManagerController.previewDeactivateManual';
import previewDeactivateCSV from '@salesforce/apex/AuBulkManagerController.previewDeactivateCSV';
import executeDeactivate from '@salesforce/apex/AuBulkManagerController.executeDeactivate';
import executeDeactivateFromRows from '@salesforce/apex/AuBulkManagerController.executeDeactivateFromRows';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import hasManageDirectorCategories from '@salesforce/customPermission/Manage_Director_Categories';

const CSV_PREVIEW_CHUNK_SIZE = 2000;

export default class AuBulkManager extends LightningElement {
  activeTab = 'transfer';
  isLoading = false;
  errorMessage = null;
  theme = THEME_LIGHT;
  recordMode = 'AU';

  connectedCallback() {
    this.theme = loadThemePreference();
    this._onWindowClick = this.handleWindowClick.bind(this);
    window.addEventListener('click', this._onWindowClick);
  }

  disconnectedCallback() {
    window.removeEventListener('click', this._onWindowClick);
  }

  handleWindowClick() {
    this.closeAllDropdowns();
  }

  closeAllDropdowns() {
    this.showFromUserDropdown = false;
    this.showToUserDropdown = false;
    this.showAssignUserDropdown = false;
    this.showAssignAccountDropdown = false;
    this.showDeactivateUserDropdown = false;
    this.showDeactivateAccountDropdown = false;
  }

  get isDarkTheme() {
    return this.theme === THEME_DARK;
  }

  get themeToggleAriaChecked() {
    return this.isDarkTheme ? 'true' : 'false';
  }

  get themeToggleClass() {
    return this.isDarkTheme
      ? 'au-theme-toggle au-theme-toggle_dark'
      : 'au-theme-toggle au-theme-toggle_light';
  }

  get themeToggleLabel() {
    return this.isDarkTheme ? 'Dark' : 'Light';
  }

  get themeToggleTitle() {
    return this.isDarkTheme ? 'Switch to light mode' : 'Switch to dark mode';
  }

  handleThemeToggle() {
    this.theme = this.isDarkTheme ? THEME_LIGHT : THEME_DARK;
    saveThemePreference(this.theme);
  }

  get isAuvMode() {
    return this.recordMode === 'AUV';
  }

  get showTypeColumn() {
    return !this.isAuvMode;
  }

  get recordNoun() {
    return this.isAuvMode ? 'AUV' : 'AU';
  }

  get auModeChipClass() {
    return `au-toggle-chip ${this.isAuvMode ? '' : 'au-toggle-chip_active'}`;
  }

  get auvModeChipClass() {
    return `au-toggle-chip ${this.isAuvMode ? 'au-toggle-chip_active' : ''}`;
  }

  get assignCardHint() {
    return this.isAuvMode
      ? 'Create new AUV records linking accounts to a user. Source Assigned User is set when a matching AU exists.'
      : 'Create new AU records linking accounts to a user. Type will be set from the user\'s profile name.';
  }

  get deactivateCardTitle() {
    return `Deactivate ${this.recordNoun}s for a user`;
  }

  get deactivateCardHint() {
    return this.isAuvMode
      ? 'Set active AUV records to Inactive.'
      : 'Set active AU records to Inactive. AUTR records are preserved.';
  }

  get searchRecordsLabel() {
    return `Search ${this.recordNoun}s`;
  }

  handleRecordModeChange(event) {
    const nextMode = event.currentTarget.dataset.mode;
    if (!nextMode || nextMode === this.recordMode) {
      return;
    }
    this.recordMode = nextMode;
    this.errorMessage = null;
    this.transferPreviewRows = null;
    this.transferPreviewCount = 0;
    this.transferUserAUList = null;
    this.transferAuSearchTerm = '';
    this.assignPreview = null;
    this.assignPreviewPanel = 'assign';
    this.assignExistingRows = null;
    this.deactivatePreview = null;
    this.deactivateUserAUList = null;
    this.deactivateAuSearchTerm = '';
    if (this.fromUserId) {
      this._loadTransferAUs(this.fromUserId, []);
    }
    if (this.deactivateUserId) {
      this._loadUserAUs(this.deactivateUserId);
    }
    if (this.assignUserId) {
      this._loadAssignExisting(this.assignUserId);
    }
  }

  // Transfer state
  fromUserId = null;
  fromUserSearchTerm = '';
  fromUserOptions = [];
  showFromUserDropdown = false;
  fromUserNoResults = false;
  toUserId = null;
  toUserSearchTerm = '';
  toUserOptions = [];
  showToUserDropdown = false;
  toUserNoResults = false;
  transferPreviewRows = null;
  transferPreviewCount = 0;
  transferUserAUList = null;
  transferAuSearchTerm = '';

  // Assign state
  assignMode = 'manual';
  assignUserId = null;
  assignUserSearchTerm = '';
  assignUserOptions = [];
  showAssignUserDropdown = false;
  assignUserNoResults = false;
  assignAccountSearchTerm = '';
  assignAccountOptions = [];
  showAssignAccountDropdown = false;
  assignAccountNoResults = false;
  selectedAssignAccountIds = [];
  selectedAssignAccounts = [];
  assignExcelFileName = '';
  assignExcelRows = [];
  assignPreview = null;
  assignPreviewPanel = 'assign';
  assignExistingRows = null;

  // Deactivate state
  deactivateMode = 'manual';
  deactivateUserId = null;
  deactivateUserSearchTerm = '';
  deactivateUserOptions = [];
  showDeactivateUserDropdown = false;
  deactivateUserNoResults = false;
  deactivateUserAUList = null;
  deactivateAuSearchTerm = '';
  deactivateExcelFileName = '';
  deactivateExcelRows = [];
  deactivatePreview = null;
  deactivateAccountSearchTerm = '';
  deactivateAccountOptions = [];
  showDeactivateAccountDropdown = false;
  deactivateAccountNoResults = false;
  selectedDeactivateAccountIds = [];
  selectedDeactivateAccounts = [];

  // Timers
  _fromUserTimer;
  _toUserTimer;
  _assignUserTimer;
  _assignAccountTimer;
  _deactivateUserTimer;
  _deactivateAccountTimer;

  // Tab classes
  get isTransferTab() { return this.activeTab === 'transfer'; }
  get isAssignTab() { return this.activeTab === 'assign'; }
  get isDeactivateTab() { return this.activeTab === 'deactivate'; }
  get transferTabClass() { return `au-tab ${this.isTransferTab ? 'au-tab_active' : ''}`; }
  get assignTabClass() { return `au-tab ${this.isAssignTab ? 'au-tab_active' : ''}`; }
  get assignTabLabel() { return 'Assign New'; }
  get deactivateTabClass() { return `au-tab ${this.isDeactivateTab ? 'au-tab_active' : ''}`; }
  get showDirectorTab() { return hasManageDirectorCategories === true; }
  get isDirectorTab() { return this.activeTab === 'director'; }
  get directorTabClass() { return `au-tab ${this.isDirectorTab ? 'au-tab_active' : ''}`; }

  // Transfer computed
  get isTransferPreviewDisabled() {
    return !this.fromUserId || !this.toUserId || this.isLoading || this.selectedTransferCount === 0;
  }
  get isTransferConfirmDisabled() {
    return !this.fromUserId || !this.toUserId || this.isLoading || this.selectedTransferCount === 0;
  }
  get transferCardHint() {
    return `Select the ${this.recordNoun}s to move. Confirm transfers only the selected accounts.`;
  }
  get filteredTransferAUs() {
    const list = this.transferUserAUList || [];
    const term = (this.transferAuSearchTerm || '').trim().toLowerCase();
    if (!term) {
      return list;
    }
    return list.filter((au) => {
      const name = (au.accountName || '').toLowerCase();
      const region = (au.cleanRegion || '').toLowerCase();
      const extId = (au.accountExtId || '').toLowerCase();
      return name.includes(term) || region.includes(term) || extId.includes(term);
    });
  }
  get hasTransferAUs() {
    return (this.transferUserAUList || []).length > 0;
  }
  get selectedTransferCount() {
    return (this.transferUserAUList || []).filter((au) => au.selected).length;
  }
  get visibleTransferCount() {
    return this.filteredTransferAUs.length;
  }
  get isTransferSelectAllChecked() {
    const visible = this.filteredTransferAUs;
    return visible.length > 0 && visible.every((au) => au.selected);
  }
  get selectedTransferAccountIds() {
    return (this.transferUserAUList || [])
      .filter((au) => au.selected)
      .map((au) => au.accountId || au.id);
  }

  // Assign computed
  get isAssignManualMode() { return this.assignMode === 'manual'; }
  get isAssignExcelMode() { return this.assignMode === 'excel'; }
  get assignManualChipClass() { return `au-toggle-chip ${this.isAssignManualMode ? 'au-toggle-chip_active' : ''}`; }
  get assignExcelChipClass() { return `au-toggle-chip ${this.isAssignExcelMode ? 'au-toggle-chip_active' : ''}`; }
  get hasAssignExcelFile() { return Boolean(this.assignExcelFileName); }
  get assignExcelRowCount() { return this.assignExcelRows.length; }
  get selectedAssignAccountRows() {
    return this.selectedAssignAccounts;
  }
  get hasSelectedAssignAccounts() {
    return this.selectedAssignAccounts.length > 0;
  }
  get assignPreviewRows() { return this.assignPreview ? this.assignPreview.rows : null; }
  get useAssignPreviewGroupedTable() {
    return this.isAssignExcelMode && (this.assignPreview?.rows || []).length > 0;
  }
  get assignPreviewGroups() {
    const rows = this.assignPreview?.rows || [];
    if (!rows.length) {
      return [];
    }
    const byUser = new Map();
    rows.forEach((row) => {
      const groupKey = row.targetUserId || row.userName || 'unknown';
      if (!byUser.has(groupKey)) {
        byUser.set(groupKey, {
          key: String(groupKey),
          userName: row.userName || 'Unknown user',
          userExtId: row.userExtId,
          rowCount: 0,
          rows: []
        });
      }
      const group = byUser.get(groupKey);
      group.rows.push({
        ...row,
        rowKey: `${row.accountId}-${groupKey}`,
        targetUserId: row.targetUserId
      });
      group.rowCount = group.rows.length;
    });
    return [...byUser.values()].sort((a, b) =>
      (a.userName || '').localeCompare(b.userName || '', undefined, { sensitivity: 'base' })
    );
  }

  _buildGroupedTableEntries(rows) {
    const byUser = new Map();
    rows.forEach((row) => {
      const groupKey = row.targetUserId || row.userName || 'unknown';
      if (!byUser.has(groupKey)) {
        byUser.set(groupKey, {
          key: String(groupKey),
          userName: row.userName || 'Unknown user',
          userExtId: row.userExtId,
          rows: []
        });
      }
      byUser.get(groupKey).rows.push(row);
    });
    const entries = [];
    [...byUser.values()]
      .sort((a, b) =>
        (a.userName || '').localeCompare(b.userName || '', undefined, { sensitivity: 'base' })
      )
      .forEach((group) => {
        entries.push({
          isGroup: true,
          key: `group-${group.key}`,
          groupLabel: group.userExtId
            ? `${group.userName} (${group.userExtId})`
            : group.userName,
          groupCount: group.rows.length
        });
        group.rows.forEach((row) => {
          entries.push({
            isGroup: false,
            key: `row-${row.accountId}-${group.key}`,
            row
          });
        });
      });
    return entries;
  }

  handleAssignPreviewShowAssign() {
    this.assignPreviewPanel = 'assign';
  }

  handleAssignPreviewShowSkipped() {
    if (this.hasAssignPreviewSkippedRows) {
      this.assignPreviewPanel = 'skipped';
    }
  }
  get assignPreviewSkipCount() { return this.assignPreview ? this.assignPreview.skipCount : 0; }
  get assignPreviewSkippedRows() {
    return this.assignPreview?.skippedRows || [];
  }
  get hasAssignPreviewSkippedRows() {
    return this.assignPreviewSkippedRows.length > 0;
  }
  get isAssignPreviewSkippedPanel() {
    return this.assignPreviewPanel === 'skipped';
  }
  get isAssignPreviewAssignPanel() {
    return this.assignPreviewPanel === 'assign';
  }
  get assignPreviewAssignTabClass() {
    return `au-preview-tab ${this.isAssignPreviewAssignPanel ? 'au-preview-tab_active' : ''}`;
  }
  get assignPreviewSkippedTabClass() {
    return `au-preview-tab ${this.isAssignPreviewSkippedPanel ? 'au-preview-tab_active' : ''}`;
  }
  get assignPreviewReactivateCount() { return this.assignPreview ? this.assignPreview.reactivateCount : 0; }
  get assignPreviewErrors() { return this.assignPreview ? this.assignPreview.errors : null; }
  get assignPreviewTableEntries() {
    const sourceRows = this.isAssignPreviewSkippedPanel
      ? this.assignPreviewSkippedRows
      : (this.assignPreview?.rows || []);
    if (!sourceRows.length) {
      return [];
    }
    if (!this.isAssignPreviewSkippedPanel && !this.useAssignPreviewGroupedTable) {
      return sourceRows.map((row) => ({
        isGroup: false,
        key: `row-${row.accountId}`,
        row
      }));
    }
    return this._buildGroupedTableEntries(sourceRows);
  }
  get showAssignPreviewTable() {
    return this.assignPreviewTableEntries.length > 0;
  }
  get assignPreviewTableColspan() {
    return this.showTypeColumn ? 5 : 4;
  }
  get assignPreviewStatusColumnLabel() {
    return this.isAssignPreviewSkippedPanel ? 'Reason' : 'Status';
  }
  get hasAssignExistingRows() {
    return (this.assignExistingRows || []).length > 0;
  }
  get isAssignPreviewDisabled() {
    if (this.isLoading) {
      return true;
    }
    if (this.isAssignManualMode) {
      return !this.assignUserId || this.selectedAssignAccountIds.length === 0;
    }
    return this.assignExcelRows.length === 0;
  }
  get isAssignConfirmDisabled() {
    if (this.isLoading) {
      return true;
    }
    if (this.isAssignExcelMode) {
      const newCount = this.assignPreview?.newCount || 0;
      const reactivateCount = this.assignPreview?.reactivateCount || 0;
      return !this.assignPreview || (newCount + reactivateCount === 0);
    }
    return !this.assignUserId || this.selectedAssignAccountIds.length === 0;
  }

  // Deactivate computed
  get isDeactivateManualMode() { return this.deactivateMode === 'manual'; }
  get isDeactivateExcelMode() { return this.deactivateMode === 'excel'; }
  get deactivateManualChipClass() { return `au-toggle-chip ${this.isDeactivateManualMode ? 'au-toggle-chip_active' : ''}`; }
  get deactivateExcelChipClass() { return `au-toggle-chip ${this.isDeactivateExcelMode ? 'au-toggle-chip_active' : ''}`; }
  get hasDeactivateExcelFile() { return Boolean(this.deactivateExcelFileName); }
  get deactivateExcelRowCount() { return this.deactivateExcelRows.length; }
  get deactivatePreviewRows() { return this.deactivatePreview ? this.deactivatePreview.rows : null; }
  get useDeactivatePreviewGroupedTable() {
    return this.isDeactivateExcelMode && (this.deactivatePreview?.rows || []).length > 0;
  }
  get deactivatePreviewTableEntries() {
    const sourceRows = this.deactivatePreview?.rows || [];
    if (!sourceRows.length) {
      return [];
    }
    if (!this.useDeactivatePreviewGroupedTable) {
      return sourceRows.map((row) => ({
        isGroup: false,
        key: `row-${row.id || row.accountId}`,
        row
      }));
    }
    return this._buildGroupedTableEntries(sourceRows);
  }
  get showDeactivatePreviewTable() {
    return this.deactivatePreviewTableEntries.length > 0;
  }
  get deactivatePreviewTableColspan() {
    return this.showTypeColumn ? 4 : 3;
  }
  get filteredDeactivateAUs() {
    const list = this.deactivateUserAUList || [];
    const term = (this.deactivateAuSearchTerm || '').trim().toLowerCase();
    if (!term) {
      return list;
    }
    return list.filter((au) => {
      const name = (au.accountName || '').toLowerCase();
      const region = (au.cleanRegion || '').toLowerCase();
      const extId = (au.accountExtId || '').toLowerCase();
      return name.includes(term) || region.includes(term) || extId.includes(term);
    });
  }
  get hasDeactivateAUs() {
    return (this.deactivateUserAUList || []).length > 0;
  }
  get selectedDeactivateCount() {
    return (this.deactivateUserAUList || []).filter((au) => au.selected).length;
  }
  get visibleDeactivateCount() {
    return this.filteredDeactivateAUs.length;
  }
  get isDeactivateSelectAllChecked() {
    const visible = this.filteredDeactivateAUs;
    return visible.length > 0 && visible.every((au) => au.selected);
  }
  get selectedDeactivateAccountRows() {
    return this.selectedDeactivateAccounts;
  }
  get hasSelectedDeactivateAccounts() {
    return this.selectedDeactivateAccounts.length > 0;
  }
  get isDeactivatePreviewDisabled() {
    if (this.isLoading) {
      return true;
    }
    if (this.isDeactivateExcelMode) {
      return this.deactivateExcelRows.length === 0;
    }
    return !this.deactivateUserId;
  }
  get isDeactivateConfirmDisabled() {
    if (this.isLoading) {
      return true;
    }
    if (this.isDeactivateExcelMode) {
      return !this.deactivatePreview || this.deactivatePreview.count === 0;
    }
    if (!this.deactivateUserId) {
      return true;
    }
    return this.selectedDeactivateCount === 0;
  }

  // ---- Tab ----
  handleTabChange(event) {
    this.activeTab = event.currentTarget.dataset.tab;
    this.errorMessage = null;
  }

  // ---- Transfer ----
  handleFromUserSearch(event) {
    this.fromUserSearchTerm = event.target.value;
    this._debounceSearch('fromUser', event.target.value);
  }

  handleToUserSearch(event) {
    this.toUserSearchTerm = event.target.value;
    this._debounceSearch('toUser', event.target.value);
  }

  handleFromUserSelect(event) {
    const userId = event.currentTarget.dataset.value;
    const opt = this.fromUserOptions.find(o => o.value === userId);
    this.fromUserId = userId;
    this.fromUserSearchTerm = opt ? opt.label : '';
    this.showFromUserDropdown = false;
    this.transferPreviewRows = null;
    this.transferAuSearchTerm = '';
    this.transferUserAUList = null;
    this._loadTransferAUs(userId, []);
  }

  handleToUserSelect(event) {
    const userId = event.currentTarget.dataset.value;
    const opt = this.toUserOptions.find(o => o.value === userId);
    this.toUserId = userId;
    this.toUserSearchTerm = opt ? opt.label : '';
    this.showToUserDropdown = false;
    this.transferPreviewRows = null;
  }

  handleTransferAuSearch(event) {
    this.transferAuSearchTerm = event.target.value;
  }

  handleTransferSelectAll(event) {
    const checked = event.detail.checked === true;
    const visibleIds = new Set(this.filteredTransferAUs.map((au) => au.id));
    this.transferUserAUList = this.transferUserAUList.map((au) => ({
      ...au,
      selected: visibleIds.has(au.id) ? checked : au.selected
    }));
    this.transferPreviewRows = null;
  }

  handleTransferAuToggle(event) {
    const auId = event.currentTarget.dataset.id;
    this.transferUserAUList = this.transferUserAUList.map((au) => ({
      ...au,
      selected: au.id === auId ? !au.selected : au.selected
    }));
    this.transferPreviewRows = null;
  }

  async handleTransferPreview() {
    this.isLoading = true;
    this.errorMessage = null;
    try {
      const accountIds = this.selectedTransferAccountIds;
      if (accountIds.length === 0) {
        this.errorMessage = `Please select at least one ${this.recordNoun} to transfer.`;
        this.isLoading = false;
        return;
      }
      const result = await previewTransfer({
        fromUserId: this.fromUserId,
        toUserId: this.toUserId,
        accountIds,
        isAuv: this.isAuvMode
      });
      this.transferPreviewRows = result.rows;
      this.transferPreviewCount = result.count;
      if (result.count === 0) {
        this.showToast('No ' + this.recordNoun + 's', 'No matching active ' + this.recordNoun + 's found for the source user.', 'info');
      }
    } catch (e) {
      this.errorMessage = this.reduceError(e);
    } finally {
      this.isLoading = false;
    }
  }

  async handleTransferConfirm() {
    this.isLoading = true;
    this.errorMessage = null;
    try {
      const accountIds = this.selectedTransferAccountIds;
      if (accountIds.length === 0) {
        this.errorMessage = `Please select at least one ${this.recordNoun} to transfer.`;
        this.isLoading = false;
        return;
      }
      const result = await executeTransfer({
        fromUserId: this.fromUserId,
        toUserId: this.toUserId,
        accountIds,
        isAuv: this.isAuvMode
      });
      this._showExecuteToast('Transfer', result.message);
      this.transferPreviewRows = null;
      this.transferPreviewCount = 0;
      await this._loadTransferAUs(this.fromUserId, []);
    } catch (e) {
      this.errorMessage = this.reduceError(e);
    } finally {
      this.isLoading = false;
    }
  }

  // ---- Assign ----
  handleAssignManualMode() {
    this.assignMode = 'manual';
    this.assignPreview = null;
  }
  handleAssignExcelMode() { this.assignMode = 'excel'; this.assignPreview = null; }

  handleAssignUserSearch(event) {
    this.assignUserSearchTerm = event.target.value;
    this._debounceSearch('assignUser', event.target.value);
  }

  handleAssignUserSelect(event) {
    const userId = event.currentTarget.dataset.value;
    const opt = this.assignUserOptions.find(o => o.value === userId);
    this.assignUserId = userId;
    this.assignUserSearchTerm = opt ? opt.label : '';
    this.showAssignUserDropdown = false;
    this.assignPreview = null;
    this.assignPreviewPanel = 'assign';
    this.assignExistingRows = null;
    this._loadAssignExisting(userId);
  }

  handleAssignAccountSearch(event) {
    this.assignAccountSearchTerm = event.target.value;
    this._debounceSearch('assignAccount', event.target.value);
  }

  handleAssignAccountToggle(event) {
    event.stopPropagation();
    const accountId = event.currentTarget.dataset.value;
    if (!accountId) {
      return;
    }
    const idx = this.selectedAssignAccountIds.indexOf(accountId);
    if (idx >= 0) {
      this.selectedAssignAccountIds = this.selectedAssignAccountIds.filter((id) => id !== accountId);
      this.selectedAssignAccounts = this.selectedAssignAccounts.filter((row) => row.value !== accountId);
    } else {
      this.selectedAssignAccountIds = [...this.selectedAssignAccountIds, accountId];
      const opt = this.assignAccountOptions.find((o) => o.value === accountId);
      if (opt && !this.selectedAssignAccounts.some((row) => row.value === accountId)) {
        this.selectedAssignAccounts = [
          ...this.selectedAssignAccounts,
          {
            value: opt.value,
            label: opt.label,
            cleanRegion: opt.cleanRegion,
            externalId: opt.externalId
          }
        ];
      }
    }
    this.assignAccountOptions = this.assignAccountOptions.map((o) => ({
      ...o,
      selected: this.selectedAssignAccountIds.includes(o.value)
    }));
    this.assignPreview = null;
  }

  async handleAssignExcelFile(event) {
    await this._loadExcelFile(event, 'assign');
  }

  async handleAssignPreview() {
    this.isLoading = true;
    this.errorMessage = null;
    try {
      if (this.isAssignManualMode) {
        const result = await previewAssignManual({ userId: this.assignUserId, accountIds: this.selectedAssignAccountIds, isAuv: this.isAuvMode });
        this.assignPreview = result;
        this.assignPreviewPanel = 'assign';
        await this._openTransferFromAssign(result);
      } else {
        if (this.assignExcelRows.length === 0) {
          this.errorMessage = 'Please upload an Excel file.';
          this.isLoading = false;
          return;
        }
        const userId = this.isAssignExcelMode ? null : this.assignUserId;
        const result = await this._previewAssignCsvInChunks(
          this.assignExcelRows,
          userId
        );
        this.assignPreview = result;
        this.assignPreviewPanel = 'assign';
        await this._openTransferFromAssign(result);
      }
    } catch (e) {
      this.errorMessage = this.reduceError(e);
    } finally {
      this.isLoading = false;
    }
  }

  _serializeExecutionRow(row) {
    const targetUserId = row?.targetUserId || row?.userId;
    return {
      targetUserId: targetUserId ? String(targetUserId) : '',
      accountId: row?.accountId ? String(row.accountId) : '',
      userExtId: row?.userExtId ? String(row.userExtId) : ''
    };
  }

  async handleAssignConfirm() {
    this.isLoading = true;
    this.errorMessage = null;
    try {
      let result;
      if (this.isAssignExcelMode && this.assignPreview) {
        const rows = (this.assignPreview.rows || [])
          .filter((r) => r.status === 'New' || r.status === 'Reactivate')
          .map((r) => this._serializeExecutionRow(r));
        if (rows.length === 0) {
          this.errorMessage = 'No rows to assign. Run Preview first.';
          this.isLoading = false;
          return;
        }
        result = await executeAssignFromRows({ rows, isAuv: this.isAuvMode });
      } else {
        const accountIds = this.assignPreview
          ? (this.assignPreview.rows || []).map((r) => r.accountId || r.id)
          : this.selectedAssignAccountIds;
        result = await executeAssign({
          userId: this.assignUserId,
          accountIds,
          isAuv: this.isAuvMode
        });
      }
      this._showExecuteToast('Assign', result.message);
      this.assignPreview = null;
      this.assignExistingRows = null;
      this.selectedAssignAccountIds = [];
      this.selectedAssignAccounts = [];
      this.assignExcelFileName = '';
      this.assignExcelRows = [];
      this.assignAccountOptions = this.assignAccountOptions.map(o => ({ ...o, selected: false }));
      this._resetExcelInput('assign-excel');
    } catch (e) {
      this.errorMessage = this.reduceError(e);
    } finally {
      this.isLoading = false;
    }
  }

  // ---- Deactivate ----
  handleDeactivateManualMode() { this.deactivateMode = 'manual'; this.deactivatePreview = null; }
  handleDeactivateExcelMode() { this.deactivateMode = 'excel'; this.deactivatePreview = null; }

  handleDeactivateUserSearch(event) {
    this.deactivateUserSearchTerm = event.target.value;
    this._debounceSearch('deactivateUser', event.target.value);
  }

  handleDeactivateUserSelect(event) {
    const userId = event.currentTarget.dataset.value;
    const opt = this.deactivateUserOptions.find(o => o.value === userId);
    this.deactivateUserId = userId;
    this.deactivateUserSearchTerm = opt ? opt.label : '';
    this.showDeactivateUserDropdown = false;
    this.deactivateUserAUList = null;
    this.deactivateAuSearchTerm = '';
    this.deactivatePreview = null;
    this.selectedDeactivateAccountIds = [];
    this.selectedDeactivateAccounts = [];
    this.deactivateAccountSearchTerm = '';
    this._loadUserAUs(userId);
  }

  handleDeactivateAccountSearch(event) {
    this.deactivateAccountSearchTerm = event.target.value;
    this._debounceSearch('deactivateAccount', event.target.value);
  }

  handleDeactivateAccountToggle(event) {
    event.stopPropagation();
    const accountId = event.currentTarget.dataset.value;
    if (!accountId) {
      return;
    }
    const idx = this.selectedDeactivateAccountIds.indexOf(accountId);
    if (idx >= 0) {
      this.selectedDeactivateAccountIds = this.selectedDeactivateAccountIds.filter((id) => id !== accountId);
      this.selectedDeactivateAccounts = this.selectedDeactivateAccounts.filter((row) => row.value !== accountId);
    } else {
      this.selectedDeactivateAccountIds = [...this.selectedDeactivateAccountIds, accountId];
      const opt = this.deactivateAccountOptions.find((o) => o.value === accountId);
      if (opt && !this.selectedDeactivateAccounts.some((row) => row.value === accountId)) {
        this.selectedDeactivateAccounts = [
          ...this.selectedDeactivateAccounts,
          {
            value: opt.value,
            label: opt.label,
            cleanRegion: opt.cleanRegion,
            externalId: opt.externalId
          }
        ];
      }
    }
    this.deactivateAccountOptions = this.deactivateAccountOptions.map((o) => ({
      ...o,
      selected: this.selectedDeactivateAccountIds.includes(o.value)
    }));
    this.deactivatePreview = null;
    if (this.deactivateUserId) {
      this._loadUserAUs(this.deactivateUserId, this.selectedDeactivateAccountIds);
    }
  }

  handleDeactivateAuSearch(event) {
    this.deactivateAuSearchTerm = event.target.value;
  }

  handleDeactivateSelectAll(event) {
    const checked = event.detail.checked === true;
    const visibleIds = new Set(this.filteredDeactivateAUs.map((au) => au.id));
    this.deactivateUserAUList = this.deactivateUserAUList.map((au) => ({
      ...au,
      selected: visibleIds.has(au.id) ? checked : au.selected
    }));
    this.deactivatePreview = null;
  }

  handleDeactivateAuToggle(event) {
    const auId = event.currentTarget.dataset.id;
    this.deactivateUserAUList = this.deactivateUserAUList.map(au => ({
      ...au,
      selected: au.id === auId ? !au.selected : au.selected
    }));
    this.deactivatePreview = null;
  }

  async handleDeactivateExcelFile(event) {
    await this._loadExcelFile(event, 'deactivate');
  }

  async handleDeactivatePreview() {
    this.isLoading = true;
    this.errorMessage = null;
    try {
      if (this.isDeactivateManualMode) {
        const selectedIds = this.deactivateUserAUList.filter(au => au.selected).map(au => au.accountId || au.id);
        if (selectedIds.length === 0) {
        this.errorMessage = `Please select at least one ${this.recordNoun} to deactivate.`;
          this.isLoading = false;
          return;
        }
        const result = await previewDeactivateManual({ userId: this.deactivateUserId, accountIds: selectedIds, isAuv: this.isAuvMode });
        this.deactivatePreview = result;
      } else {
        if (this.deactivateExcelRows.length === 0) {
          this.errorMessage = 'Please upload an Excel file.';
          this.isLoading = false;
          return;
        }
        const userId = this.isDeactivateExcelMode ? null : this.deactivateUserId;
        const result = await this._previewDeactivateCsvInChunks(
          this.deactivateExcelRows,
          userId
        );
        this.deactivatePreview = result;
      }
    } catch (e) {
      this.errorMessage = this.reduceError(e);
    } finally {
      this.isLoading = false;
    }
  }

  async handleDeactivateConfirm() {
    this.isLoading = true;
    this.errorMessage = null;
    try {
      let result;
      if (this.isDeactivateExcelMode) {
        const rows = (this.deactivatePreview?.rows || []).map((r) =>
          this._serializeExecutionRow(r)
        );
        result = await executeDeactivateFromRows({ rows, isAuv: this.isAuvMode });
      } else {
        const accountIds = this.deactivateUserAUList
          .filter((au) => au.selected)
          .map((au) => au.accountId || au.id);
        result = await executeDeactivate({
          userId: this.deactivateUserId,
          accountIds,
          isAuv: this.isAuvMode
        });
      }
      this._showExecuteToast('Deactivate', result.message);
      this.deactivatePreview = null;
      this.deactivateExcelFileName = '';
      this.deactivateExcelRows = [];
      this._resetExcelInput('deactivate-excel');
      this._loadUserAUs(this.deactivateUserId);
    } catch (e) {
      this.errorMessage = this.reduceError(e);
    } finally {
      this.isLoading = false;
    }
  }

  // ---- Helpers ----
  stopDropdownClick(event) { event.stopPropagation(); }

  async _loadTransferAUs(userId, selectedAccountIds) {
    if (!userId) {
      this.transferUserAUList = [];
      return;
    }
    this.isLoading = true;
    try {
      const result = await previewDeactivateManual({ userId, accountIds: [], isAuv: this.isAuvMode });
      const selected = new Set((selectedAccountIds || []).map((id) => String(id)));
      this.transferUserAUList = (result.rows || []).map((au) => ({
        ...au,
        selected: selected.has(String(au.accountId || au.id))
      }));
    } catch (e) {
      this.transferUserAUList = [];
      this.errorMessage = this.reduceError(e);
    } finally {
      this.isLoading = false;
    }
  }

  async _loadUserAUs(userId, accountIds = null) {
    if (!userId) {
      this.deactivateUserAUList = [];
      return;
    }
    this.isLoading = true;
    try {
      const filterIds = accountIds != null ? accountIds : this.selectedDeactivateAccountIds;
      const result = await previewDeactivateManual({
        userId,
        accountIds: filterIds,
        isAuv: this.isAuvMode
      });
      this.deactivateUserAUList = (result.rows || []).map((au) => ({ ...au, selected: false }));
    } catch (e) {
      this.deactivateUserAUList = [];
    } finally {
      this.isLoading = false;
    }
  }

  async _loadAssignExisting(userId) {
    if (!userId) {
      this.assignExistingRows = null;
      return;
    }
    try {
      const result = await previewDeactivateManual({
        userId,
        accountIds: [],
        isAuv: this.isAuvMode
      });
      this.assignExistingRows = result.rows || [];
    } catch (e) {
      this.assignExistingRows = [];
    }
  }

  handleExportAssignExisting() {
    this._exportAuRows(this.assignExistingRows, 'assign-existing');
  }

  handleExportDeactivateExisting() {
    this._exportAuRows(this.deactivateUserAUList, 'deactivate-existing');
  }

  handleExportAssignPreview() {
    const rows = this.isAssignPreviewSkippedPanel
      ? this.assignPreviewSkippedRows
      : (this.assignPreview?.rows || []);
    const prefix = this.isAssignPreviewSkippedPanel ? 'assign-skipped' : 'assign-preview';
    this._exportAuRows(rows, prefix);
  }

  handleExportDeactivatePreview() {
    this._exportAuRows(this.deactivatePreview?.rows || [], 'deactivate-preview');
  }

  _buildExportTable(list) {
    const headers = [
      'Account',
      'Clean Region',
      'External ID',
      'User',
      'User External ID',
      'Company',
      'Status'
    ];
    if (this.showTypeColumn) {
      headers.splice(3, 0, 'Type');
    }
    const dataRows = (list || []).map((row) => {
      const values = [
        row.accountName,
        row.cleanRegion,
        row.accountExtId,
        row.userName,
        row.userExtId,
        row.company,
        row.status
      ];
      if (this.showTypeColumn) {
        values.splice(3, 0, row.type);
      }
      return values.map((v) => (v == null ? '' : String(v)));
    });
    return { headers, dataRows };
  }

  _exportAuRows(rows, prefix) {
    const list = rows || [];
    if (!list.length) {
      this.showToast('Export', 'No rows to export.', 'warning');
      return;
    }
    const { headers, dataRows } = this._buildExportTable(list);
    const filename = `${prefix}-${this.recordMode.toLowerCase()}.xlsx`;
    try {
      const bytes = buildAuExportWorkbook('AU Export', headers, dataRows);
      this._downloadExcelFile(bytes, filename);
      this.showToast('Export ready', filename, 'success');
    } catch (e) {
      this.showToast('Export failed', this.reduceError(e), 'error');
    }
  }

  _downloadExcelFile(bytes, filename) {
    const link = this.template.querySelector('.au-csv-download');
    if (!link) {
      throw new Error('Download is not available in this view.');
    }
    const blob = new Blob([bytes], { type: 'application/octet-stream' });
    const url = URL.createObjectURL(blob);
    link.href = url;
    link.setAttribute('download', filename);
    link.click();
    window.setTimeout(() => {
      link.removeAttribute('download');
      link.href = '';
      URL.revokeObjectURL(url);
    }, 3000);
  }

  _debounceSearch(field, term) {
    const timers = {
      fromUser: '_fromUserTimer',
      toUser: '_toUserTimer',
      assignUser: '_assignUserTimer',
      assignAccount: '_assignAccountTimer',
      deactivateUser: '_deactivateUserTimer',
      deactivateAccount: '_deactivateAccountTimer'
    };
    const dropdowns = {
      fromUser: 'showFromUserDropdown',
      toUser: 'showToUserDropdown',
      assignUser: 'showAssignUserDropdown',
      assignAccount: 'showAssignAccountDropdown',
      deactivateUser: 'showDeactivateUserDropdown',
      deactivateAccount: 'showDeactivateAccountDropdown'
    };
    const noResults = {
      fromUser: 'fromUserNoResults',
      toUser: 'toUserNoResults',
      assignUser: 'assignUserNoResults',
      assignAccount: 'assignAccountNoResults',
      deactivateUser: 'deactivateUserNoResults',
      deactivateAccount: 'deactivateAccountNoResults'
    };

    clearTimeout(this[timers[field]]);
    if (!term || term.length < 2) {
      this[dropdowns[field]] = false;
      return;
    }
    this[timers[field]] = setTimeout(async () => {
      try {
        if (field === 'assignAccount' || field === 'deactivateAccount') {
          const results = await searchAccounts({ term });
          const options = results.map((o) => ({
            ...o,
            selected: field === 'assignAccount'
              ? this.selectedAssignAccountIds.includes(o.value)
              : this.selectedDeactivateAccountIds.includes(o.value),
            itemClass: 'au-search-option'
          }));
          if (field === 'assignAccount') {
            this.assignAccountOptions = options;
            this.assignAccountNoResults = results.length === 0;
            this.showAssignAccountDropdown = true;
          } else {
            this.deactivateAccountOptions = options;
            this.deactivateAccountNoResults = results.length === 0;
            this.showDeactivateAccountDropdown = true;
          }
        } else {
          const results = await searchUsers({ term });
          const options = results.map(o => ({ ...o, itemClass: 'au-search-option' }));
          this[field + 'Options'] = options;
          this[noResults[field]] = options.length === 0;
          this[dropdowns[field]] = true;
        }
      } catch (e) {
        this.errorMessage = this.reduceError(e);
      }
    }, 300);
  }

  async _openTransferFromAssign(result) {
    if (!result || result.redirectToTransfer !== true) {
      return;
    }
    this.fromUserId = result.transferFromUserId;
    this.fromUserSearchTerm = result.transferFromUserLabel || '';
    this.toUserId = this.assignUserId;
    this.toUserSearchTerm = this.assignUserSearchTerm;
    this.showFromUserDropdown = false;
    this.showToUserDropdown = false;
    this.activeTab = 'transfer';
    this.transferAuSearchTerm = '';
    this.transferPreviewRows = null;

    const remaining = (result.newCount || 0) + (result.reactivateCount || 0);
    const moved = result.transferCount || 0;
    const owner = result.transferFromUserLabel || 'the current owner';
    const message = remaining > 0
      ? `${moved} accounts are assigned to ${owner}. Opened Transfer for those. ${remaining} unassigned remain on Assign.`
      : `${moved} accounts are assigned to ${owner}. Opened Transfer.`;
    this.showToast('Use Transfer', message, 'info');

    await this._loadTransferAUs(this.fromUserId, result.transferAccountIds || []);
    if (!this.toUserId || this.selectedTransferAccountIds.length === 0) {
      return;
    }
    const preview = await previewTransfer({
      fromUserId: this.fromUserId,
      toUserId: this.toUserId,
      accountIds: this.selectedTransferAccountIds,
      isAuv: this.isAuvMode
    });
    this.transferPreviewRows = preview.rows;
    this.transferPreviewCount = preview.count;
  }

  async _loadExcelFile(event, target) {
    const file = event.target.files && event.target.files[0];
    if (!file) {
      return;
    }
    this.isLoading = true;
    this.errorMessage = null;
    try {
      if (!file.name.toLowerCase().endsWith('.xlsx')) {
        throw new Error('Please upload an .xlsx Excel file.');
      }
      const accountKeyField = this.isAuvMode ? 'accountExternalId' : 'cleanRegion';
      const rows = await parseExcelAuRows(
        await file.arrayBuffer(),
        file.size,
        accountKeyField
      );
      if (target === 'assign') {
        this.assignExcelFileName = file.name;
        this.assignExcelRows = rows;
        this.assignPreview = null;
        await this.handleAssignPreview();
      } else {
        this.deactivateExcelFileName = file.name;
        this.deactivateExcelRows = rows;
        this.deactivatePreview = null;
        await this.handleDeactivatePreview();
      }
    } catch (e) {
      this.errorMessage = this.reduceError(e);
      if (target === 'assign') {
        this.assignExcelFileName = '';
        this.assignExcelRows = [];
      } else {
        this.deactivateExcelFileName = '';
        this.deactivateExcelRows = [];
      }
    } finally {
      this.isLoading = false;
    }
  }

  _resetExcelInput(dataId) {
    const input = this.template.querySelector(`[data-id="${dataId}"]`);
    if (input) {
      input.value = '';
    }
  }

  async _previewAssignCsvInChunks(csvRows, userId) {
    if (!csvRows || csvRows.length === 0) {
      return null;
    }
    let merged = null;
    for (let offset = 0; offset < csvRows.length; offset += CSV_PREVIEW_CHUNK_SIZE) {
      const chunkRows = csvRows.slice(offset, offset + CSV_PREVIEW_CHUNK_SIZE);
      const chunkResult = await previewAssignCSV({
        userId,
        csvRows: chunkRows,
        isAuv: this.isAuvMode
      });
      merged = merged
        ? this._mergeAssignPreviews(merged, chunkResult)
        : chunkResult;
    }
    return merged;
  }

  async _previewDeactivateCsvInChunks(csvRows, userId) {
    if (!csvRows || csvRows.length === 0) {
      return null;
    }
    let merged = null;
    for (let offset = 0; offset < csvRows.length; offset += CSV_PREVIEW_CHUNK_SIZE) {
      const chunkRows = csvRows.slice(offset, offset + CSV_PREVIEW_CHUNK_SIZE);
      const chunkResult = await previewDeactivateCSV({
        userId,
        csvRows: chunkRows,
        isAuv: this.isAuvMode
      });
      merged = merged
        ? this._mergeDeactivatePreviews(merged, chunkResult)
        : chunkResult;
    }
    return merged;
  }

  _mergeAssignPreviews(accumulator, chunk) {
    return {
      rows: [...(accumulator.rows || []), ...(chunk.rows || [])],
      skippedRows: [...(accumulator.skippedRows || []), ...(chunk.skippedRows || [])],
      errors: [...(accumulator.errors || []), ...(chunk.errors || [])],
      newCount: (accumulator.newCount || 0) + (chunk.newCount || 0),
      reactivateCount: (accumulator.reactivateCount || 0) + (chunk.reactivateCount || 0),
      skipCount: (accumulator.skipCount || 0) + (chunk.skipCount || 0),
      redirectToTransfer:
        accumulator.redirectToTransfer || chunk.redirectToTransfer,
      transferFromUserId:
        accumulator.transferFromUserId || chunk.transferFromUserId,
      transferFromUserLabel:
        accumulator.transferFromUserLabel || chunk.transferFromUserLabel,
      transferAccountIds: [
        ...(accumulator.transferAccountIds || []),
        ...(chunk.transferAccountIds || [])
      ],
      transferCount: (accumulator.transferCount || 0) + (chunk.transferCount || 0)
    };
  }

  _mergeDeactivatePreviews(accumulator, chunk) {
    return {
      rows: [...(accumulator.rows || []), ...(chunk.rows || [])],
      count: (accumulator.count || 0) + (chunk.count || 0)
    };
  }

  _showExecuteToast(operation, message) {
    if ((message || '').includes('background')) {
      this.showToast(operation + ' started', message, 'info');
    } else {
      this.showToast(operation + ' complete', message, 'success');
    }
  }

  showToast(title, message, variant) {
    this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
  }

  reduceError(error) {
    if (Array.isArray(error?.body)) {
      return error.body.map(e => e.message).join(', ');
    }
    return error?.body?.message || error?.message || 'Unknown error';
  }
}
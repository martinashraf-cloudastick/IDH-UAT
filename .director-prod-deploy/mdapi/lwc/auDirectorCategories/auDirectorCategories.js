import { LightningElement } from 'lwc';
import LightningConfirm from 'lightning/confirm';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { parseExcelMatrix, buildAuExportWorkbook } from 'c/auExcel';
import getMappingData from '@salesforce/apex/DirectorCategoryMappingController.getMappingData';
import saveMapping from '@salesforce/apex/DirectorCategoryMappingController.saveMapping';
import deleteMapping from '@salesforce/apex/DirectorCategoryMappingController.deleteMapping';
import previewImport from '@salesforce/apex/DirectorCategoryMappingController.previewImport';
import applyImport from '@salesforce/apex/DirectorCategoryMappingController.applyImport';
import recalculateAll from '@salesforce/apex/DirectorCategoryMappingController.recalculateAll';

const ROLE_HEADERS = new Set(['role', 'rolename', 'directorrole', 'director']);
const CATEGORY_HEADERS = new Set(['category', 'categoryname', 'accountcategory']);
const EXPORT_HEADERS = ['Role', 'Category Name'];

function normalizeHeader(value) {
  return String(value || '')
    .trim()
    .toLowerCase()
    .replace(/[^a-z0-9]/g, '');
}

/**
 * Director Categories tab of the AU Bulk Manager.
 * Maintains Director_Category_Mapping__c: which director role gets read access to
 * records of Accounts in each Category. Theme tokens (--au-*) come from the parent.
 */
export default class AuDirectorCategories extends LightningElement {
  isLoading = false;
  errorMessage = null;

  mappings = [];
  roles = [];
  categories = [];
  unmappedCategories = [];

  searchTerm = '';
  roleFilter = '';
  showUnmapped = false;

  showForm = false;
  editId = null;
  formRole = '';
  formCategory = '';
  formActive = true;

  importRows = null;
  importInput = null;
  importFileName = '';

  connectedCallback() {
    this.run(async () => {
      this.applyData(await getMappingData());
    });
  }

  // ---------------------------------------------------------------- data

  applyData(data) {
    this.mappings = data?.mappings || [];
    this.roles = data?.roles || [];
    this.categories = data?.categories || [];
    this.unmappedCategories = data?.unmappedCategories || [];
  }

  async run(work) {
    this.isLoading = true;
    this.errorMessage = null;
    try {
      await work();
    } catch (e) {
      this.errorMessage = this.reduceError(e);
    } finally {
      this.isLoading = false;
    }
  }

  // ---------------------------------------------------------------- summary

  get mappingCount() {
    return this.mappings.filter((m) => m.active).length;
  }

  get unmappedCount() {
    return this.unmappedCategories.length;
  }

  get hasUnmapped() {
    return this.unmappedCount > 0;
  }

  get unmappedToggleLabel() {
    return this.showUnmapped ? 'Hide' : 'Show';
  }

  get roleSummary() {
    const byRole = new Map();
    this.mappings.forEach((m) => {
      if (!byRole.has(m.roleName)) {
        byRole.set(m.roleName, {
          key: m.roleName,
          label: m.roleLabel,
          count: 0,
          userCount: m.userCount,
          roleFound: m.roleFound
        });
      }
      if (m.active) {
        byRole.get(m.roleName).count += 1;
      }
    });
    return [...byRole.values()].map((r) => ({
      ...r,
      usersText: !r.roleFound ? 'role not found' : `${r.userCount} ${r.userCount === 1 ? 'user' : 'users'}`,
      cardClass: `dc-role${!r.roleFound || r.userCount === 0 ? ' dc-role_warn' : ''}`
    }));
  }

  get hasRoleSummary() {
    return this.roleSummary.length > 0;
  }

  // ---------------------------------------------------------------- table

  get roleFilterOptions() {
    const used = new Map();
    this.mappings.forEach((m) => used.set(m.roleName, m.roleLabel));
    return [
      { label: 'All roles', value: '' },
      ...[...used.entries()].map(([value, label]) => ({ label, value }))
    ];
  }

  get filteredRows() {
    const term = this.searchTerm.trim().toLowerCase();
    return this.mappings
      .filter((m) => !this.roleFilter || m.roleName === this.roleFilter)
      .filter(
        (m) =>
          !term ||
          (m.category || '').toLowerCase().includes(term) ||
          (m.roleLabel || '').toLowerCase().includes(term)
      )
      .map((m) => ({
        ...m,
        usersText: m.roleFound ? String(m.userCount) : '—',
        warning: !m.roleFound
          ? 'Role not found'
          : m.userCount === 0
            ? 'No users in role'
            : null,
        statusLabel: m.active ? 'Active' : 'Inactive',
        statusClass: `dc-status ${m.active ? 'dc-status_on' : 'dc-status_off'}`
      }));
  }

  get hasRows() {
    return this.filteredRows.length > 0;
  }

  get emptyMessage() {
    return this.mappings.length
      ? 'No mappings match the current filter.'
      : 'No mappings yet. Add one, or import the mapping Excel file.';
  }

  handleSearch(event) {
    this.searchTerm = event.target.value || '';
  }

  handleRoleFilter(event) {
    this.roleFilter = event.detail.value;
  }

  handleToggleUnmapped() {
    this.showUnmapped = !this.showUnmapped;
  }

  // ---------------------------------------------------------------- form

  get formTitle() {
    return this.editId ? 'Edit mapping' : 'Add mapping';
  }

  get roleOptions() {
    return this.roles.map((r) => ({
      label: `${r.label} (${r.userCount} ${r.userCount === 1 ? 'user' : 'users'})`,
      value: r.value
    }));
  }

  /** Categories already mapped to another row are left out: one director per Category. */
  get categoryOptions() {
    const taken = new Set(
      this.mappings.filter((m) => m.id !== this.editId).map((m) => m.category)
    );
    return this.categories
      .filter((c) => !taken.has(c) || c === this.formCategory)
      .map((c) => ({ label: c, value: c }));
  }

  get isSaveDisabled() {
    return this.isLoading || !this.formRole || !this.formCategory;
  }

  handleAdd() {
    this.editId = null;
    this.formRole = this.roleFilter || '';
    this.formCategory = '';
    this.formActive = true;
    this.showForm = true;
  }

  handleAddForCategory(event) {
    this.handleAdd();
    this.formCategory = event.currentTarget.dataset.category;
  }

  handleEdit(event) {
    const row = this.mappings.find((m) => m.id === event.currentTarget.dataset.id);
    if (!row) {
      return;
    }
    this.editId = row.id;
    this.formRole = row.roleName;
    this.formCategory = row.category;
    this.formActive = row.active;
    this.showForm = true;
  }

  handleFormRole(event) {
    this.formRole = event.detail.value;
  }

  handleFormCategory(event) {
    this.formCategory = event.detail.value;
  }

  handleFormActive(event) {
    this.formActive = event.target.checked;
  }

  handleCancelForm() {
    this.showForm = false;
    this.editId = null;
  }

  handleSave() {
    this.run(async () => {
      const data = await saveMapping({
        recordId: this.editId,
        roleName: this.formRole,
        category: this.formCategory,
        active: this.formActive
      });
      this.applyData(data);
      this.showForm = false;
      this.editId = null;
      this.toast('Mapping saved', 'Director access is being recalculated in the background.', 'success');
    });
  }

  async handleDelete(event) {
    const row = this.mappings.find((m) => m.id === event.currentTarget.dataset.id);
    if (!row) {
      return;
    }
    const ok = await LightningConfirm.open({
      label: 'Delete mapping',
      message: `Remove "${row.category}" from ${row.roleLabel}? Directors in that role will lose access to records of Accounts in this Category.`,
      theme: 'warning'
    });
    if (!ok) {
      return;
    }
    this.run(async () => {
      this.applyData(await deleteMapping({ recordId: row.id }));
      this.toast('Mapping deleted', 'Director access is being recalculated in the background.', 'success');
    });
  }

  // ---------------------------------------------------------------- import / export

  get hasImportRows() {
    return Array.isArray(this.importRows) && this.importRows.length > 0;
  }

  get importDisplayRows() {
    return (this.importRows || []).map((r) => ({
      ...r,
      key: `row-${r.rowNumber}`,
      roleDisplay: r.roleLabel || r.roleInput,
      categoryDisplay: r.category || r.categoryInput,
      actionClass: `dc-action dc-action_${(r.action || '').toLowerCase()}`
    }));
  }

  get importCounts() {
    const counts = { New: 0, Update: 0, Unchanged: 0, Error: 0 };
    (this.importRows || []).forEach((r) => {
      counts[r.action] = (counts[r.action] || 0) + 1;
    });
    return counts;
  }

  get importChangeCount() {
    return this.importCounts.New + this.importCounts.Update;
  }

  get isApplyImportDisabled() {
    return this.isLoading || this.importChangeCount === 0;
  }

  get applyImportLabel() {
    return `Save ${this.importChangeCount} ${this.importChangeCount === 1 ? 'mapping' : 'mappings'}`;
  }

  async handleImportFile(event) {
    const file = event.target.files && event.target.files[0];
    event.target.value = null;
    if (!file) {
      return;
    }
    this.run(async () => {
      const matrix = await parseExcelMatrix(await file.arrayBuffer(), file.size);
      const rows = this.matrixToRows(matrix);
      if (!rows.length) {
        throw new Error('No mapping rows found. The first sheet needs "Role" and "Category Name" columns.');
      }
      this.importInput = rows;
      this.importFileName = file.name;
      this.importRows = await previewImport({ rows });
    });
  }

  matrixToRows(matrix) {
    if (!matrix || !matrix.length) {
      return [];
    }
    const header = matrix[0].map(normalizeHeader);
    let roleIdx = header.findIndex((h) => ROLE_HEADERS.has(h));
    let categoryIdx = header.findIndex((h) => CATEGORY_HEADERS.has(h));
    let start = 1;
    if (roleIdx < 0 || categoryIdx < 0) {
      // No recognised header: assume column A = Role, column B = Category, no header row.
      roleIdx = 0;
      categoryIdx = 1;
      start = 0;
    }
    const rows = [];
    for (let i = start; i < matrix.length; i += 1) {
      const line = matrix[i] || [];
      const role = (line[roleIdx] || '').trim();
      const category = (line[categoryIdx] || '').trim();
      if (role || category) {
        rows.push({ role, category });
      }
    }
    return rows;
  }

  handleApplyImport() {
    this.run(async () => {
      const saved = this.importChangeCount;
      this.applyData(await applyImport({ rows: this.importInput }));
      this.handleCancelImport();
      this.toast(
        'Import saved',
        `${saved} ${saved === 1 ? 'mapping' : 'mappings'} saved. Director access is being recalculated in the background.`,
        'success'
      );
    });
  }

  handleCancelImport() {
    this.importRows = null;
    this.importInput = null;
    this.importFileName = '';
  }

  handleExport() {
    if (!this.mappings.length) {
      this.toast('Export', 'There are no mappings to export.', 'warning');
      return;
    }
    try {
      const dataRows = this.mappings
        .filter((m) => m.active)
        .map((m) => [m.roleLabel, m.category]);
      const bytes = buildAuExportWorkbook('Director Categories', EXPORT_HEADERS, dataRows);
      this.download(bytes, 'DirectorsRolesMappingCategory.xlsx');
    } catch (e) {
      this.toast('Export failed', this.reduceError(e), 'error');
    }
  }

  download(bytes, filename) {
    const link = this.template.querySelector('.dc-download');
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

  // ---------------------------------------------------------------- recalc

  async handleRecalculate() {
    const ok = await LightningConfirm.open({
      label: 'Recalculate director access',
      message:
        'Rebuild director access for every Account? Changes made on this tab already update access automatically. Use this only after bulk data loads or to repair access.',
      theme: 'info'
    });
    if (!ok) {
      return;
    }
    this.run(async () => {
      await recalculateAll();
      this.toast('Recalculation started', 'Director access is being rebuilt in the background.', 'success');
    });
  }

  // ---------------------------------------------------------------- utils

  toast(title, message, variant) {
    this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
  }

  reduceError(e) {
    if (!e) {
      return 'Unknown error';
    }
    if (Array.isArray(e.body)) {
      return e.body.map((b) => b.message).join(', ');
    }
    if (e.body && e.body.message) {
      return e.body.message;
    }
    return e.message || String(e);
  }
}
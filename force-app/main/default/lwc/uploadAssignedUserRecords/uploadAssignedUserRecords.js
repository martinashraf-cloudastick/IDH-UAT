import { LightningElement, track, wire } from "lwc";
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import processAssignedUserCSV from "@salesforce/apex/InsertAssignedUserRecords.processAssignedUserCSV";
import previewAssignedUserCSV from "@salesforce/apex/InsertAssignedUserRecords.previewAssignedUserCSV";
import copyVisitsToCommission from "@salesforce/apex/AuVisitsToCommissionSyncController.copyVisitsToCommission";
import canCopyVisitsToCommission from "@salesforce/apex/AuVisitsToCommissionSyncController.canCopyVisitsToCommission";
import { loadScript } from 'lightning/platformResourceLoader';
import PAPAPARSE from '@salesforce/resourceUrl/papaparse';
import SHEETJS from '@salesforce/resourceUrl/sheetjs';

const HEADER_ALIASES = {
  'external id': 'External Id',
  'user external id': 'External Id',
  'externalid': 'External Id',
  'userid': 'External Id',
  'account external id': 'Account External Id',
  'account externalid': 'Account External Id',
  'accountexternalid': 'Account External Id',
  'title': 'Title',
  'type': 'Title',
  'type value': 'Title'
};

export default class UploadAssignedUserRecords extends LightningElement {
  file;
  csvRowsData = [];
  showSpinner = false;
  showPreview = false;
  validationErrors = [];
  totalRows = 0;
  errorRowsCount = 0;
  validRowsCount = 0;
  scriptsReady = false;
  @track isSuccessfullyInserted = false;
  copyVisitsInProgress = false;
  showCopyVisitsToCommission = false;

  @wire(canCopyVisitsToCommission)
  wiredCanCopyVisitsToCommission({ data, error }) {
    if (data === true) {
      this.showCopyVisitsToCommission = true;
    } else if (data === false) {
      this.showCopyVisitsToCommission = false;
    } else if (error) {
      this.showCopyVisitsToCommission = false;
    }
  }

  renderedCallback() {
    if (this.scriptsReady) {
      return;
    }
    Promise.all([loadScript(this, PAPAPARSE), loadScript(this, SHEETJS)])
      .then(() => {
        this.scriptsReady = true;
      })
      .catch((error) => {
        this.showToast(
          'Error',
          'Could not load file parsers. Contact your administrator.',
          'error'
        );
        console.error('Error loading upload scripts:', error);
      });
  }

  handleFileSelected(event) {
    this.file = event.target.files[0];
    if (!this.file) {
      this.showToast('Error', 'Please select a file to upload', 'error');
      this.resetData();
      return;
    }
    if (!this.scriptsReady) {
      this.showToast('Error', 'Upload is still loading. Try again in a moment.', 'error');
      return;
    }

    this.showSpinner = true;
    const name = (this.file.name || '').toLowerCase();
    const isExcel = name.endsWith('.xlsx') || name.endsWith('.xls');

    if (isExcel) {
      const reader = new FileReader();
      reader.onload = () => {
        try {
          const workbook = window.XLSX.read(reader.result, { type: 'array' });
          const sheetName = workbook.SheetNames[0];
          const sheet = workbook.Sheets[sheetName];
          const rawRows = window.XLSX.utils.sheet_to_json(sheet, {
            defval: '',
            raw: false
          });
          this.csvRowsData = this.normalizeUploadRows(rawRows);
          this.afterParse();
        } catch (parseError) {
          console.error(parseError);
          this.showToast(
            'Error',
            'Could not read the Excel file. Use the first sheet with columns: External Id, Account External Id, Title.',
            'error'
          );
          this.showSpinner = false;
        }
      };
      reader.readAsArrayBuffer(this.file);
      return;
    }

    const reader = new FileReader();
    reader.onload = () => {
      const results = window.Papa.parse(reader.result, {
        header: true,
        skipEmptyLines: true
      });

      if (results.errors && results.errors.length > 0) {
        console.error('CSV parsing errors:', results.errors);
        this.showToast(
          'Error',
          'Error parsing CSV. If this file is from Excel, save as CSV UTF-8 or upload .xlsx directly.',
          'error'
        );
        this.showSpinner = false;
        return;
      }

      this.csvRowsData = this.normalizeUploadRows(results.data);
      this.afterParse();
    };
    reader.readAsText(this.file);
  }

  normalizeUploadRows(rows) {
    if (!rows || !rows.length) {
      return [];
    }
    const normalized = [];
    for (const row of rows) {
      const out = {
        'External Id': '',
        'Account External Id': '',
        Title: ''
      };
      for (const [rawKey, rawVal] of Object.entries(row)) {
        const norm = String(rawKey).trim().toLowerCase().replace(/\s+/g, ' ');
        const target = HEADER_ALIASES[norm];
        if (target) {
          out[target] = rawVal != null ? String(rawVal).trim() : '';
        }
      }
      const hasData =
        out['External Id'] || out['Account External Id'] || out.Title;
      if (hasData) {
        normalized.push(out);
      }
    }
    return normalized;
  }

  afterParse() {
    if (!this.csvRowsData.length) {
      this.showToast(
        'Error',
        'No data rows found. Required columns: External Id, Account External Id, Title.',
        'error'
      );
      this.showSpinner = false;
      return;
    }
    this.handlePreview();
  }

  resetData() {
    this.showPreview = false;
    this.validationErrors = [];
    this.csvRowsData = [];
    this.totalRows = 0;
    this.errorRowsCount = 0;
    this.validRowsCount = 0;
  }

  handlePreview() {
    if (!this.csvRowsData || this.csvRowsData.length === 0) {
      this.showToast('Error', 'Please upload a file first', 'error');
      return;
    }

    this.showSpinner = true;
    previewAssignedUserCSV({
      rowsData: this.csvRowsData
    })
      .then(({ totalRows, errorRowsCount, validationErrors }) => {
        this.errorRowsCount = errorRowsCount;
        this.validRowsCount = totalRows - errorRowsCount;
        this.totalRows = totalRows;
        this.validationErrors = validationErrors;
        this.showPreview = true;

        if (validationErrors.length > 0) {
          this.showToast(
            'Validation Summary',
            `Found ${this.errorRowsCount} errors out of ${this.totalRows} rows. Review errors below.`,
            'warning'
          );
        } else {
          this.showToast(
            'Success',
            `All ${totalRows} rows are valid and ready to import.`,
            'success'
          );
        }
      })
      .catch((error) => {
        console.error(error);
        const errorMessage = error?.body?.message || error?.message || 'Unknown error occurred';
        this.showToast('Error', `Error previewing file: ${errorMessage}`, 'error');
      })
      .finally(() => {
        this.showSpinner = false;
      });
  }

  async handleCopyVisitsToCommission() {
    const confirmed = window.confirm(
      'Copy all active Assigned User Visits into Assigned User (commission) records? ' +
        'Commission assignments not on the visit roster will be marked Inactive.'
    );
    if (!confirmed) {
      return;
    }

    this.copyVisitsInProgress = true;
    this.showSpinner = true;
    try {
      const result = await copyVisitsToCommission();
      const message = result?.message || 'Copy completed.';
      this.showToast('Success', message, 'success');
    } catch (error) {
      const errorMessage = error?.body?.message || error?.message || 'Copy failed.';
      this.showToast('Error', errorMessage, 'error');
    } finally {
      this.copyVisitsInProgress = false;
      this.showSpinner = false;
    }
  }

  handleSave() {
    if (!this.csvRowsData || this.csvRowsData.length === 0) {
      this.showToast('Error', 'Please upload and preview a file first', 'error');
      return;
    }

    this.showSpinner = true;
    processAssignedUserCSV({
      rowsData: this.csvRowsData
    })
      .then(({ isSuccess, message }) => {
        this.showToast(isSuccess ? 'Success' : 'Error', message, isSuccess ? 'success' : 'error');
        this.isSuccessfullyInserted = isSuccess;
      })
      .catch((error) => {
        console.error(error);
        const errorMessage = error?.body?.message || error?.message || 'Unknown error occurred';
        this.showToast('Error', `Error importing records: ${errorMessage}`, 'error');
      })
      .finally(() => {
        this.showSpinner = false;
      });
  }

  showToast(title, message, variant) {
    this.dispatchEvent(
      new ShowToastEvent({
        title,
        message,
        variant
      })
    );
  }

  get hasValidationErrors() {
    return this.validationErrors && this.validationErrors.length > 0;
  }

  get summaryMessage() {
    if (this.totalRows === 0) return '';

    if (this.errorRowsCount === 0) {
      return `✅ All ${this.totalRows} rows are valid and ready to import.`;
    }
    return `📊 Summary: ${this.validRowsCount} valid rows, ${this.errorRowsCount} error rows out of ${this.totalRows} total rows.`;
  }

  get disabledInsertButton() {
    return this.errorRowsCount > 0 || this.isSuccessfullyInserted;
  }

  get canProceed() {
    return this.totalRows > 0 && this.errorRowsCount === 0 && this.validationErrors.length === 0;
  }

  get hasErrors() {
    return this.errorRowsCount > 0;
  }
}
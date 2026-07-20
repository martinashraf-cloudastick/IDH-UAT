import { LightningElement, track } from "lwc";
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import processAssignedUserCSV from "@salesforce/apex/InsertAssignedUserRecords.processAssignedUserCSV";
import previewAssignedUserCSV from "@salesforce/apex/InsertAssignedUserRecords.previewAssignedUserCSV";
import { loadScript } from 'lightning/platformResourceLoader';
import PAPAPARSE from '@salesforce/resourceUrl/papaparse';


export default class UploadAssignedUserRecords extends LightningElement {
  file;
  csvRowsData = []; // Store parsed CSV data from PapaParse
  showSpinner = false;
  showPreview = false;
  validationErrors = [];
  totalRows = 0;
  errorRowsCount = 0;
  validRowsCount = 0;
  papaparseInitialized = false;
  @track isSuccessfullyInserted = false;

  renderedCallback() {
    if (this.papaparseInitialized) {
      return;
    }
    this.papaparseInitialized = true;
    loadScript(this, PAPAPARSE)
      .catch(error => {
        this.showToast('Error', 'Error: You can\'t upload CSV files', 'error');
        console.error('Error loading PapaParse:', error);
      });
  }


  handleCSV(event) {
    this.file = event.target.files[0];
    if (!this.file) {
      this.showToast('Error', 'Please select a file to upload', 'error');
      this.resetData();
      return;
    }
    const reader = new FileReader();
    reader.onload = () => {
      const csvText = reader.result;
      const results = window.Papa.parse(csvText, {
        header: true,
        skipEmptyLines: true
      });

      if (results.errors && results.errors.length > 0) {
        console.error('CSV parsing errors:', results.errors);
        this.showToast('Error', 'Error parsing CSV file', 'error');
        this.showSpinner = false;
        return;
      }

      this.csvRowsData = results.data;
      this.handlePreview();
      // REMOVE this.showSpinner = false; from here!
    };
    this.showSpinner = true;
    reader.readAsText(this.file);
  }


  resetData() {
    this.showPreview = false;
    this.previewData = [];
    this.validationErrors = [];
    this.csvRowsData = [];
    this.totalRows = 0;
    this.errorRowsCount = 0;
    this.validRowsCount = 0;
  }

  handlePreview() {
    if (!this.csvRowsData || this.csvRowsData.length === 0) {
      this.showToast('Error', 'Please upload a CSV file first', 'error');
      return;
    }

    this.showSpinner = true;
    previewAssignedUserCSV({
      rowsData: this.csvRowsData
    })
      .then(({ totalRows, errorRowsCount, validationErrors }) => {
        // Use error count from Apex response
        this.errorRowsCount = errorRowsCount;
        this.validRowsCount = totalRows - errorRowsCount;
        this.totalRows = totalRows;

        this.validationErrors = validationErrors;
        this.showPreview = true;

        if (validationErrors.length > 0) {
          this.showToast('Validation Summary',
            `Found ${this.errorRowsCount} errors out of ${this.totalRows} rows. Review errors below.`,
            'warning');
        } else {
          this.showToast('Success', `All ${totalRows} rows are valid and ready to import.`, 'success');
        }
      })
      .catch((error) => {
        console.error(error);
        const errorMessage = error?.body?.message || error?.message || 'Unknown error occurred';
        this.showToast('Error', `Error previewing CSV: ${errorMessage}`, 'error');
      })
      .finally(() => {
        this.showSpinner = false;
      });
  }

  handleSave() {
    if (!this.csvRowsData || this.csvRowsData.length === 0) {
      this.showToast('Error', 'Please upload and preview a CSV file first', 'error');
      return;
    }

    this.showSpinner = true;
    processAssignedUserCSV({
      rowsData: this.csvRowsData
    })
      .then(({ isSuccess, message }) => {
        // Show the message from Apex as a toast, using the correct variant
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
    const toastEvent = new ShowToastEvent({
      title: title,
      message: message,
      variant: variant
    });
    this.dispatchEvent(toastEvent);
  }

  get hasValidationErrors() {
    return this.validationErrors && this.validationErrors.length > 0;
  }

  get summaryMessage() {
    if (this.totalRows === 0) return '';

    if (this.errorRowsCount === 0) {
      return `✅ All ${this.totalRows} rows are valid and ready to import.`;
    } else {
      return `📊 Summary: ${this.validRowsCount} valid rows, ${this.errorRowsCount} error rows out of ${this.totalRows} total rows.`;
    }
  }


  get disabledInsertButton() {
    // Disable button if there are errors or if records have been inserted once
    return this.errorRowsCount > 0 || this.isSuccessfullyInserted;
  }

  get canProceed() {
    return this.totalRows > 0 && this.errorRowsCount === 0 && this.validationErrors.length === 0;
  }
}
import { LightningElement, wire, track } from 'lwc';
import getVisitSettings from '@salesforce/apex/VisitSettingsController.getVisitSettings';
import saveVisitSettings from '@salesforce/apex/VisitSettingsController.saveVisitSettings';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { refreshApex } from '@salesforce/apex';

export default class VisitSettingsTable extends LightningElement {
    @track visitData = [];
    @track columns = [];
    @track dataForTable = [];
    @track draftValues = [];
    wiredVisitSettingsResult; // Store the wired result for refresh

    @wire(getVisitSettings)
    wiredVisitSettings(result) {
        this.wiredVisitSettingsResult = result;
        if (result.data) {
            this.visitData = result.data;
            const groupedData = this.groupDataByAccountTypeAndClass(result.data);
            this.dataForTable = groupedData.data;
            this.columns = groupedData.columns;
        } else if (result.error) {
            console.error(result.error);
        }
    }

    groupDataByAccountTypeAndClass(data) {
        let grouped = {};
        let columns = [];

        // Group data by AccountType and Class
        data.forEach(item => {
            const accountType = item.Account_Type__c;
            const classType = item.Class__c;
            const numberOfVisits = item.Number_of_Visits__c;

            if (!grouped[accountType]) {
                grouped[accountType] = {};
            }

            grouped[accountType][classType] = numberOfVisits || 0;

            if (!columns.includes(classType)) {
                columns.push(classType);
            }
        });

        columns.sort();

        const tableColumns = [
            { label: 'Account Type', fieldName: 'AccountType' },
            ...columns.map(classType => ({ label: classType, fieldName: classType, editable: true }))
        ];

        // Prepare rows data for datatable
        const tableData = Object.keys(grouped).sort().map(accountType => {
            const row = { AccountType: accountType };
            columns.forEach(classType => {
                row[classType] = grouped[accountType][classType] || 0;
            });
            return row;
        });

        return { columns: tableColumns, data: tableData };
    }

    handleSave() {
        const updatedFields = this.template.querySelector('lightning-datatable').draftValues;

        console.log('Updated Fields:', updatedFields); // Log updated fields

        const recordsToUpdate = updatedFields.map(field => {
            const accountType = field.AccountType;
            return Object.keys(field).filter(key => key !== "AccountType").map(classType => {
                return {
                    Id: this.getRecordId(accountType, classType),
                    Account_Type__c: accountType,
                    Class__c: classType,
                    Number_of_Visits__c: field[classType],
                    sobjectType: 'Visit_Settings__c'
                };
            });
        }).flat().filter(record => record.Id);

        console.log('Records to update:', recordsToUpdate); // Log records to update

        saveVisitSettings({ records: recordsToUpdate })
            .then(() => {
                console.log('Save successful');
                this.dispatchEvent(
                    new ShowToastEvent({
                        title: 'Success',
                        message: 'Visits updated successfully!',
                        variant: 'success'
                    })
                );
                this.draftValues = [];
                return refreshApex(this.wiredVisitSettingsResult); // Refresh data after save
            })
            .then(() => {
                console.log('Data refresh successful');
            })
            .catch(error => {
                console.error('Error:', error);
                const errorMessage = error.body ? error.body.message : 'Unknown error';
                this.dispatchEvent(
                    new ShowToastEvent({
                        title: 'Error updating visits',
                        message: errorMessage,
                        variant: 'error'
                    })
                );
            });
    }

    getRecordId(accountType, classType) {
        const record = this.visitData.find(item => item.Account_Type__c === accountType && item.Class__c === classType);
        return record ? record.Id : null;
    }
}
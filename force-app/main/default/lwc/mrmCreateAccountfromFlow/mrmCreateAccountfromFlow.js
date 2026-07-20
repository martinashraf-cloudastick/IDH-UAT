import { LightningElement } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';

export default class MrmCreateAccountfromFlow extends NavigationMixin(LightningElement) {
    
    handleStatusChange(event) {
        // Wait for the Flow to finish
        if (event.detail.status === 'FINISHED') {
            const outputVariables = event.detail.outputVariables;
            let newRecordId = null;
            
            // Search the output variables for your specific ID
            if (outputVariables) {
                for (let i = 0; i < outputVariables.length; i++) {
                    if (outputVariables[i].name === 'outputRecordId') {
                        newRecordId = outputVariables[i].value;
                        break;
                    }
                }
            }
            
            // If we found the ID, fire the native redirect
            if (newRecordId) {
                this[NavigationMixin.Navigate]({
                    type: 'standard__recordPage',
                    attributes: {
                        recordId: newRecordId,
                        actionName: 'view'
                    }
                });
            }
        }
    }
}
import LightningModal from 'lightning/modal';
import removeOldContentDocument from '@salesforce/apex/DocumentRelatedListController.removeOldContentDocument';
import { api } from 'lwc';
import { updateRecord } from 'lightning/uiRecordApi';

export default class DocumentRelatedListUploadModal extends LightningModal {
    @api relatedRecordId;

    handleUploadFinished(event) {
        console.log('here');
        var documentId = '';
        const uploadedFiles = event.detail.files;
        console.log(JSON.stringify(uploadedFiles));
        if (uploadedFiles && uploadedFiles.length > 0) {
            documentId = uploadedFiles[0].documentId;
            
            console.log(documentId);

            removeOldContentDocument({relatedRecordId: this.relatedRecordId, excludedDocumentId: documentId})
            .then(result => {
                this.handleUpdateRecordStatus();
            })
            .catch(error => {
                console.error(`removeOldContentDocument error: ${JSON.stringify(error)}`);
            });
        }
    }

    handleUpdateRecordStatus() {
        const fields = {};
        fields['Id'] = this.relatedRecordId;
        fields['Status__c'] = 'Uploaded';

        updateRecord({fields}) 
        .then(() => {
            this.handleSuccessUpload();
        })
        .catch(error => {
            console.error(`removeOldContentDocument error: ${JSON.stringify(error)}`);
        });
    }

    handleSuccessUpload() {
        var eventDetails = {};
        var eventType = 'successupload';
        var changeEvent = new CustomEvent(eventType, eventDetails);
        this.dispatchEvent(changeEvent);
        
        this.close('cancel');
    }
}
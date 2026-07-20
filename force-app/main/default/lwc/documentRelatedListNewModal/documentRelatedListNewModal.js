import LightningModal from 'lightning/modal';
import { api } from 'lwc';

export default class DocumentRelatedListNewModal extends LightningModal {
    @api relatedRecordId;
    @api relatedField;
    @api documentType;
    @api recordId;

    handleSuccess() {
        var eventDetails = {};
        var eventType = 'successrelatedlist';
        var changeEvent = new CustomEvent(eventType, eventDetails);
        this.dispatchEvent(changeEvent);
        
        this.close('cancel');
    }
}
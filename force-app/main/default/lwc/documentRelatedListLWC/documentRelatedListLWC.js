import { LightningElement, api, wire , track} from "lwc";
import { NavigationMixin } from 'lightning/navigation';
import { refreshApex } from '@salesforce/apex';
import { getObjectInfo } from 'lightning/uiObjectInfoApi';
import DOCUMENT_OBJECT from '@salesforce/schema/Document__c';
import getRelatedDocuments from '@salesforce/apex/DocumentRelatedListController.getRelatedDocuments'
import DocumentRelatedListNewModal from 'c/documentRelatedListNewModal';
import DocumentRelatedListUploadModal from 'c/documentRelatedListUploadModal';
import EditDetails from '@salesforce/label/c.RowActionEditDetails';
import UploadFile from '@salesforce/label/c.RowActionUploadFile';
import ViewDocument from '@salesforce/label/c.RowActionViewDocument';
import NavigateRecord from '@salesforce/label/c.RowActionNavigateRecord';

export default class DocumentRelatedListLWC extends NavigationMixin(LightningElement) {@api recordId;
	@api objectApiName;
    @api documentType;
    @api relatedField;
    @api componentTitle;
    @api componentIcon;
    //@track sortedBy = 'UploadedDate';
    @track sortedBy = 'CreatedDate';
    @track sortedDirection = 'asc';

    rowActionLabel = {
        EditDetails,
        UploadFile,
        ViewDocument,
        NavigateRecord
    };

    dataTableColumns = [];

    relatedDocumentsWireResult;

    isLoadingObjectInfo = true;
    isLoadingRelatedDocuments = true;

    @wire(getObjectInfo, { objectApiName: DOCUMENT_OBJECT })
    oppInfo({ data, error }) {
        this.isLoadingObjectInfo = false;
        if (data) {
            this.dataTableColumns = [
                //{ label: data.fields.cl_doccheck__Type__c.label, fieldName: 'Type' },
                { label: data.fields.Document_Filename__c.label, fieldName: 'DocumentFilename' },
                { label: data.fields.DocumentSubType__c.label, fieldName: 'SubType' },
                //{ label: data.fields.Uploaded_Date__c.label, fieldName: 'UploadedDate', type: 'datetime' , sortable: true },
                { label: data.fields.CreatedDate.label, fieldName: 'CreatedDate', type: 'datetime' , sortable: true }, 
                { label: data.fields.Status__c.label, fieldName: 'Status' },
                { type: 'action', typeAttributes: { rowActions: this.getRowActions.bind(this) } }
            ];
        }
    }

    @wire(getRelatedDocuments, { relatedField: '$relatedField', relatedRecordId: '$recordId' })
    wiredRelatedDocuments(wireResult) {
        const { error, data } = wireResult;
        this.relatedDocumentsWireResult = wireResult;
        this.isLoadingRelatedDocuments = false;

        if (data) {
            console.log(JSON.stringify(data));
        } else if (error) {
            console.error(`getRelatedDocuments error: ${JSON.stringify(error)}`);
        }
    }

    handleNewOnClick() {
        this.openNewEditModal(null);
    }

    handleRowAction(event) {
        const actionName = event.detail.action.name;
        const row = event.detail.row;
        switch (actionName) {
            case 'upload':
                this.openUploadModal(row.Id)
                break;
            case 'preview':
                if (row.DocumentId) {
                    this.filePreview(row.DocumentId);
                }
                break;
            case 'edit':
                this.openNewEditModal(row.Id)
                break;
            case 'view':
                this.naviagteToDocumentRecord(row.Id)
                break;
            default:
        }
    }

    filePreview(contentDocumentId) {
        // Naviagation Service to the show preview
        this[NavigationMixin.Navigate]({
            type: 'standard__namedPage',
            attributes: {
                pageName: 'filePreview'
            },
            state: {
                // assigning ContentDocumentId to show the preview of file
                selectedRecordId: contentDocumentId
            }
        })
    }

    naviagteToDocumentRecord(recordId) {
        // Naviagation Service to the show preview
        this[NavigationMixin.Navigate]({
            type: 'standard__recordPage',
            attributes: {
                recordId: recordId,
                actionName: 'view',
            },
        });
    }

    openNewEditModal(recordId) {
        DocumentRelatedListNewModal.open({
			size: 'small',
			relatedRecordId: this.recordId,
            relatedField: this.relatedField,
            documentType: this.documentType,
            recordId: recordId,
			onsuccessRelatedList: (e) => {
				refreshApex(this.relatedDocumentsWireResult);
			}
		});
        
    }

    openUploadModal(recordId) {
        DocumentRelatedListUploadModal.open({
			size: 'small',
            relatedRecordId: recordId,
			onsuccessupload: (e) => {
				refreshApex(this.relatedDocumentsWireResult);
			}
		});
        
    }

    getRowActions(row, doneCallback) {
        var actions = [];

        if (row.Status === 'Rejected' || row.Status === 'Uploaded' || row.Status === 'Pending Approval' || row.Status === 'Approved') {
            actions.push({ label: this.rowActionLabel.NavigateRecord, name: 'view', iconName: 'utility:preview' });
        }

        if(row.Status === 'Pending Upload' || row.Status === 'Rejected') {
            
            actions.push({ label: this.rowActionLabel.EditDetails, name: 'edit', iconName: 'utility:edit' });
            //if (row.IssueDate) {
                actions.push({ label: this.rowActionLabel.UploadFile, name: 'upload', iconName: 'utility:upload' });
            //}
        }

        if(row.Status === 'Uploaded' || row.Status === 'Pending Approval' || row.Status === 'Approved') {
            actions.push({ label: this.rowActionLabel.ViewDocument, name: 'preview', iconName: 'utility:document_preview' });
        }
        
        doneCallback(actions);
    }

    get isLoading() {
        return (this.isLoadingObjectInfo && this.isLoadingRelatedDocuments);
    }

    handleSort(event) {
        const { fieldName: sortedBy, sortDirection } = event.detail;
        const cloneData = [...this.relatedDocumentsWireResult.data];

        // Sort data
        cloneData.sort((a, b) => {
            const aValue = new Date(a[sortedBy]);
            const bValue = new Date(b[sortedBy]);

            return sortDirection === 'asc' ? aValue - bValue : bValue - aValue;
        });

        // Update sorted data
        this.relatedDocumentsWireResult.data = cloneData;
        this.sortedBy = sortedBy;
        this.sortedDirection = sortDirection;
    }

    formatDateTime(dateTime) {
        if (!dateTime) return '';
        const options = {
            year: 'numeric',
            month: 'short',
            day: '2-digit',
            hour: '2-digit',
            minute: '2-digit',
            second: '2-digit',
        };
        return new Intl.DateTimeFormat('en-US', options).format(new Date(dateTime));
    }
}
import { LightningElement, api } from 'lwc';
import getFilesByCategory from '@salesforce/apex/AccountDocumentUploadController.getFilesByCategory';
import finalizeUploadedDocuments from '@salesforce/apex/AccountDocumentUploadController.finalizeUploadedDocuments';
import deleteDocument from '@salesforce/apex/AccountDocumentUploadController.deleteDocument';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';

const CATEGORIES = [
    { value: 'Dr_Business_Card', labelEn: "Dr's Business Card", labelAr: 'بطاقة عمل' },
    { value: 'Sample_Prescription', labelEn: 'Sample Prescription', labelAr: 'روشتة' },
    { value: 'Other_Supporting', labelEn: 'Other Supporting documents', labelAr: 'وثيقة إثبات أخرى' }
];

export default class AccountDocumentUpload extends LightningElement {
    @api recordId;

    filesByCategory = {};
    loading = true;
    error;
    /** For "Other Supporting" only: user-typed document type (max 80 chars), used in file name tag */
    otherDocumentType = '';
    /** { documentId, title } when user is confirming remove */
    fileToRemove = null;
    /** { category, currentIndex, imageItems } when image viewer is open; null when closed */
    viewerState = null;

    /** Categories config for template */
    categories = CATEGORIES;

    connectedCallback() {
        if (this.recordId) {
            this.loadFiles();
        } else {
            this.loading = false;
        }
    }

    loadFiles() {
        if (!this.recordId) return;
        this.loading = true;
        this.error = undefined;
        const baseUrl = typeof window !== 'undefined' && window.location && window.location.origin ? window.location.origin : '';
        const imageExt = /\.(jpg|jpeg|png|gif|heic|webp|bmp)$/i;
        getFilesByCategory({ accountId: this.recordId })
            .then((data) => {
                const byCat = {};
                CATEGORIES.forEach((c) => (byCat[c.value] = []));
                (data || []).forEach((f) => {
                    if (byCat[f.category]) {
                        const title = f.title || '';
                        const isImage = imageExt.test(title);
                        const previewPath = `/sfc/servlet.shepherd/version/download/${f.contentVersionId}`;
                        byCat[f.category].push({
                            ...f,
                            previewUrl: baseUrl ? `${baseUrl}${previewPath}` : previewPath,
                            isImage,
                            showPreview: isImage
                        });
                    }
                });
                this.filesByCategory = byCat;
            })
            .catch((e) => {
                this.error = e.body?.message || e.message || 'Failed to load files';
            })
            .finally(() => {
                this.loading = false;
            });
    }

    get hasRecordId() {
        return !!this.recordId;
    }

    getFilesForCategory(categoryValue) {
        return this.filesByCategory[categoryValue] || [];
    }

    get categoryConfigs() {
        return CATEGORIES.map((c) => ({
            ...c,
            isOther: c.value === 'Other_Supporting',
            files: this.getFilesForCategory(c.value),
            count: (this.getFilesForCategory(c.value) || []).length
        }));
    }

    get acceptedFormats() {
        return ['.jpg', '.jpeg', '.png', '.gif', '.webp', '.bmp', '.heic', '.pdf'];
    }

    get showRemoveModal() {
        return this.fileToRemove != null;
    }

    get fileToRemoveTitle() {
        return this.fileToRemove && this.fileToRemove.title ? this.fileToRemove.title : '';
    }

    get showViewerModal() {
        return this.viewerState != null;
    }

    get viewerCurrentItem() {
        if (!this.viewerState || !this.viewerState.imageItems || !this.viewerState.imageItems.length) return null;
        const idx = Math.max(0, Math.min(this.viewerState.currentIndex, this.viewerState.imageItems.length - 1));
        return this.viewerState.imageItems[idx];
    }

    get viewerHasPrev() {
        return this.viewerState && this.viewerState.currentIndex > 0;
    }

    get viewerHasNext() {
        return this.viewerState && this.viewerState.imageItems && this.viewerState.currentIndex < this.viewerState.imageItems.length - 1;
    }

    showToast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
    }

    /**
     * Category is on the lightning-file-upload host. On mobile, event.target is often
     * an inner shadow element, so dataset.category is missing — use currentTarget first.
     */
    resolveUploadCategoryFromEvent(event) {
        let category = event.currentTarget?.dataset?.category;
        if (category) {
            return category;
        }
        const path = typeof event.composedPath === 'function' ? event.composedPath() : [];
        for (let i = 0; i < path.length; i++) {
            const node = path[i];
            if (node && node.dataset && node.dataset.category) {
                return node.dataset.category;
            }
        }
        return event.target?.dataset?.category;
    }

    handleUploadFinished(event) {
        const category = this.resolveUploadCategoryFromEvent(event);
        const uploadedFiles = event.detail?.files || [];
        if (!category || !uploadedFiles.length || !this.recordId) {
            if (!category && uploadedFiles.length) {
                this.showToast(
                    'Upload incomplete',
                    'Could not determine document category after upload. Try again or contact support.',
                    'error'
                );
            }
            this.loadFiles();
            return;
        }
        const documentIds = uploadedFiles
            .map((f) => f.documentId)
            .filter((id) => !!id);
        if (!documentIds.length) {
            this.showToast('Warning', 'Upload finished, but file IDs were not returned.', 'warning');
            this.loadFiles();
            return;
        }
        const documentTypeLabel = category === 'Other_Supporting' ? (this.otherDocumentType || '') : '';
        this.loading = true;
        finalizeUploadedDocuments({
            accountId: this.recordId,
            contentDocumentIds: documentIds,
            category,
            documentTypeLabel
        })
            .then(() => {
                const count = uploadedFiles.length;
                this.showToast('Success', count === 1 ? 'File uploaded.' : `${count} files uploaded.`, 'success');
            })
            .catch((e) => {
                this.showToast('Error', e.body?.message || e.message || 'Failed to finalize uploaded file metadata.', 'error');
            })
            .finally(() => {
                this.loading = false;
                this.loadFiles();
            });
    }

    handleOtherTypeChange(event) {
        this.otherDocumentType = (event.target.value || '').slice(0, 80);
    }

    handleImageError(event) {
        const docId = event.target && event.target.dataset && event.target.dataset.documentId;
        if (!docId) return;
        const byCat = this.filesByCategory;
        const next = {};
        Object.keys(byCat).forEach((cat) => {
            next[cat] = byCat[cat].map((f) =>
                f.documentId === docId ? { ...f, showPreview: false } : f
            );
        });
        this.filesByCategory = next;
    }

    handleRemoveClick(event) {
        event.stopPropagation();
        const documentId = event.target?.dataset?.documentId;
        const category = event.target?.dataset?.category;
        const title = event.target?.dataset?.fileTitle;
        if (!documentId) return;
        const fileTitle = title || this.getFilesForCategory(category || '').find((f) => f.documentId === documentId)?.title || 'this file';
        this.fileToRemove = { documentId, title: fileTitle };
    }

    handleImageClick(event) {
        const documentId = event.currentTarget?.dataset?.documentId;
        const category = event.currentTarget?.dataset?.category;
        if (!documentId || !category) return;
        const files = this.getFilesForCategory(category);
        const imageItems = files.filter((f) => f.isImage && f.showPreview);
        const index = imageItems.findIndex((f) => f.documentId === documentId);
        if (index < 0) return;
        this.viewerState = { category, currentIndex: index, imageItems };
    }

    handleViewerPrev() {
        if (!this.viewerState || this.viewerState.currentIndex <= 0) return;
        this.viewerState = { ...this.viewerState, currentIndex: this.viewerState.currentIndex - 1 };
    }

    handleViewerNext() {
        if (!this.viewerState || !this.viewerState.imageItems || this.viewerState.currentIndex >= this.viewerState.imageItems.length - 1) return;
        this.viewerState = { ...this.viewerState, currentIndex: this.viewerState.currentIndex + 1 };
    }

    handleViewerClose() {
        this.viewerState = null;
    }

    handleCancelRemove() {
        this.fileToRemove = null;
    }

    handleConfirmRemove() {
        if (!this.fileToRemove || !this.recordId) {
            this.fileToRemove = null;
            return;
        }
        const { documentId } = this.fileToRemove;
        this.fileToRemove = null;
        deleteDocument({ accountId: this.recordId, contentDocumentId: documentId })
            .then(() => {
                this.showToast('Success', 'File removed.', 'success');
                this.loadFiles();
            })
            .catch((e) => {
                this.showToast('Error', e.body?.message || e.message || 'Failed to remove file', 'error');
            });
    }
}
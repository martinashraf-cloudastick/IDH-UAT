import { LightningElement, api, wire } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { NavigationMixin } from 'lightning/navigation';
import { CloseActionScreenEvent } from 'lightning/actions';
import { getRecord, getFieldValue, refreshApex } from 'lightning/uiRecordApi';
import getNewslettersForVisit from '@salesforce/apex/NewsletterViewTimeController.getNewslettersForVisit';
import recordDocumentViewSession from '@salesforce/apex/NewsletterViewTimeController.recordDocumentViewSession';
import NEWSLETTER_VIEW_TIME_FIELD from '@salesforce/schema/Visit__c.Newsletter_View_Time_Mins__c';

const VISIT_FIELDS = [NEWSLETTER_VIEW_TIME_FIELD];
const TICK_MS = 1000;
const POPUP_SESSION_KEY = 'visitNewsletterPopupSession';

export default class VisitNewsletterDocumentViewer extends NavigationMixin(LightningElement) {
    @api recordId;

    newsletters = [];
    isLoading = true;
    isSaving = false;
    errorMessage;
    localVisitTotalMinutes = null;

    isSessionActive = false;
    elapsedMs = 0;
    activeVisitNewsletterId;

    _wiredVisitResult;
    _wiredNewslettersResult;
    _tickHandle;
    _sessionStartMs;
    _finalizing = false;
    _closingIntentionally = false;

    @wire(getRecord, { recordId: '$recordId', fields: VISIT_FIELDS })
    wiredVisit(result) {
        this._wiredVisitResult = result;
    }

    @wire(getNewslettersForVisit, { visitId: '$recordId' })
    wiredNewsletters(result) {
        this._wiredNewslettersResult = result;
        const { data, error } = result;
        if (data) {
            this.newsletters = this.mapNewsletterRows(data);
            this.errorMessage = undefined;
            this.isLoading = false;
        } else if (error) {
            this.errorMessage = this.reduceError(error);
            this.newsletters = [];
            this.isLoading = false;
        } else if (this.recordId) {
            this.isLoading = true;
        }
    }

    connectedCallback() {
        this.restorePopupSession();
        if (this.isSessionActive) {
            this.startTicker();
        }
    }

    disconnectedCallback() {
        this.stopTicker();
        if (this.isSessionActive && !this._closingIntentionally) {
            this.finalizeSession();
        }
    }

    get visitTotalMinutes() {
        if (this.localVisitTotalMinutes != null) {
            return this.formatMinutes(this.localVisitTotalMinutes);
        }
        const value = getFieldValue(this._wiredVisitResult?.data, NEWSLETTER_VIEW_TIME_FIELD);
        return this.formatMinutes(value == null ? 0 : value);
    }

    get sessionElapsedMinutes() {
        return this.formatMinutes(this.elapsedMs / 60000);
    }

    get showSessionTimer() {
        return this.isSessionActive;
    }

    get hasNewsletters() {
        return this.newsletters.length > 0;
    }

    mapNewsletterRows(rows) {
        return (rows || []).map((row) => ({
            ...row,
            displayTime: this.formatMinutes(row.documentViewTimeMinutes),
            thumbnailDataUri: row.thumbnailBase64
                ? `data:image/png;base64,${row.thumbnailBase64}`
                : '',
            rowClass: row.hasDocument ? 'slds-item newsletter-row tappable-row' : 'slds-item newsletter-row disabled-row',
            thumbnailAlt: row.documentTitle || 'Document thumbnail'
        }));
    }

    handleDocumentTap(event) {
        const documentKey = event.currentTarget.dataset.key;
        const hasDocument = event.currentTarget.dataset.hasDocument === 'true';
        const item = this.newsletters.find((n) => n.documentKey === documentKey);
        if (!hasDocument || !item || !item.hasDocument) {
            return;
        }

        if (!this.isSessionActive) {
            this.startSession();
        }

        this.activeVisitNewsletterId = item.visitNewsletterId;
        this.persistPopupSession();
        this.openStandardPreview(item);
    }

    openStandardPreview(item) {
        if (item.contentDocumentId) {
            this[NavigationMixin.Navigate]({
                type: 'standard__namedPage',
                attributes: {
                    pageName: 'filePreview'
                },
                state: {
                    selectedRecordId: item.contentDocumentId,
                    recordIds: item.contentDocumentId
                }
            });
            return;
        }
        if (item.filesUrl) {
            window.open(item.filesUrl, '_blank');
        }
    }

    async handleDone() {
        this._closingIntentionally = true;
        await this.finalizeSession();
        this.clearPopupSession();
        this.dispatchEvent(new CloseActionScreenEvent());
    }

    startSession() {
        this.isSessionActive = true;
        this._sessionStartMs = Date.now();
        this.elapsedMs = 0;
        this.startTicker();
        this.persistPopupSession();
    }

    startTicker() {
        this.stopTicker();
        this._tickHandle = window.setInterval(() => {
            if (this._sessionStartMs != null) {
                this.elapsedMs = Date.now() - this._sessionStartMs;
            }
        }, TICK_MS);
    }

    stopTicker() {
        if (this._tickHandle) {
            window.clearInterval(this._tickHandle);
            this._tickHandle = undefined;
        }
    }

    persistPopupSession() {
        if (!this.recordId || !this.isSessionActive || this._sessionStartMs == null) {
            return;
        }
        try {
            window.sessionStorage.setItem(
                POPUP_SESSION_KEY,
                JSON.stringify({
                    visitId: this.recordId,
                    visitNewsletterId: this.activeVisitNewsletterId,
                    startMs: this._sessionStartMs
                })
            );
        } catch (e) {
            // ignore
        }
    }

    restorePopupSession() {
        try {
            const raw = window.sessionStorage.getItem(POPUP_SESSION_KEY);
            if (!raw) {
                return;
            }
            const stored = JSON.parse(raw);
            if (stored.visitId !== this.recordId || !stored.startMs) {
                return;
            }
            this.isSessionActive = true;
            this._sessionStartMs = Number(stored.startMs);
            this.activeVisitNewsletterId = stored.visitNewsletterId;
            this.elapsedMs = Date.now() - this._sessionStartMs;
        } catch (e) {
            this.clearPopupSession();
        }
    }

    clearPopupSession() {
        try {
            window.sessionStorage.removeItem(POPUP_SESSION_KEY);
        } catch (e) {
            // ignore
        }
    }

    async finalizeSession() {
        if (!this.isSessionActive || this._finalizing) {
            return;
        }

        this._finalizing = true;
        this.stopTicker();
        const elapsed = Math.max(0, Date.now() - (this._sessionStartMs || Date.now()));
        const durationMinutes = Math.round((elapsed / 60000) * 100) / 100;

        this.isSessionActive = false;
        this._sessionStartMs = null;
        this.elapsedMs = 0;

        if (durationMinutes > 0 && this.activeVisitNewsletterId) {
            await this.saveSession(this.activeVisitNewsletterId, durationMinutes);
        }
        await this.refreshDisplayedTimes();
        this._finalizing = false;
    }

    async saveSession(visitNewsletterId, durationMinutes) {
        this.isSaving = true;
        try {
            const result = await recordDocumentViewSession({
                visitId: this.recordId,
                visitNewsletterId,
                durationMinutes
            });
            this.localVisitTotalMinutes = Number(result.visitTotalMinutes);
            this.newsletters = this.newsletters.map((item) =>
                item.visitNewsletterId === visitNewsletterId
                    ? {
                          ...item,
                          documentViewTimeMinutes: Number(result.documentTotalMinutes),
                          displayTime: this.formatMinutes(result.documentTotalMinutes)
                      }
                    : item
            );
        } catch (error) {
            this.showToast('Could not save view time', this.reduceError(error), 'error');
        } finally {
            this.isSaving = false;
        }
    }

    async refreshDisplayedTimes() {
        const refreshTasks = [];
        if (this._wiredNewslettersResult) {
            refreshTasks.push(refreshApex(this._wiredNewslettersResult));
        }
        if (this._wiredVisitResult) {
            refreshTasks.push(refreshApex(this._wiredVisitResult));
        }
        if (refreshTasks.length) {
            await Promise.all(refreshTasks);
        }
        this.localVisitTotalMinutes = null;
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

    formatMinutes(value) {
        const num = Number(value || 0);
        return `${num.toFixed(2)} min`;
    }

    reduceError(error) {
        if (!error) {
            return 'Unknown error';
        }
        if (Array.isArray(error.body)) {
            return error.body.map((e) => e.message).join(', ');
        }
        if (typeof error.body?.message === 'string') {
            return error.body.message;
        }
        if (typeof error.message === 'string') {
            return error.message;
        }
        return 'Unexpected error';
    }
}
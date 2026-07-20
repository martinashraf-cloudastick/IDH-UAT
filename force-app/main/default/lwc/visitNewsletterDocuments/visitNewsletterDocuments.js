import { LightningElement, api, wire } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { getRecord, getFieldValue, getRecordNotifyChange } from 'lightning/uiRecordApi';
import FORM_FACTOR from '@salesforce/client/formFactor';
import getNewslettersForVisit from '@salesforce/apex/NewsletterViewTimeController.getNewslettersForVisit';
import getPublicDocumentUrl from '@salesforce/apex/NewsletterViewTimeController.getPublicDocumentUrl';
import recordDocumentViewSession from '@salesforce/apex/NewsletterViewTimeController.recordDocumentViewSession';
import NEWSLETTER_VIEW_TIME_FIELD from '@salesforce/schema/Visit__c.Newsletter_View_Time_Mins__c';
import {
    clearPopupSession,
    markPopupOpen,
    readPopupSession,
    writePopupSession,
    readPendingFlushes,
    enqueuePendingFlush,
    removePendingFlush
} from 'c/visitNewsletterSession';

const VISIT_FIELDS = [NEWSLETTER_VIEW_TIME_FIELD];
const TICK_MS = 1000;
const PERSIST_MS = 5000;
// ponytail: option E — last-known SF value within one interval of a kill.
const CHECKPOINT_MS = 30000;

export default class VisitNewsletterDocuments extends NavigationMixin(LightningElement) {
    // ponytail: getter/setter so _tryResumeSession fires when Aura binds recordId after remount.
    _recordId;
    @api
    get recordId() { return this._recordId; }
    set recordId(value) {
        this._recordId = value;
        if (value && this._connected) {
            this._tryResumeSession();
        }
    }

    newsletters = [];
    isLoading = true;
    isOpeningDocument = false;
    isClosing = false;
    errorMessage;
    localVisitTotalMinutes = null;
    documentOpenedHint = false;
    showOpenFallback = false;
    pendingDocumentUrl = '';
    showTimerStopped = false;

    isSessionActive = false;
    elapsedMs = 0;
    activeVisitNewsletterId;

    _wiredVisitResult;
    _tickHandle;
    _persistHandle;
    _checkpointHandle;
    _flushPromise;
    _sessionStartMs;
    _segmentStartMs;
    _closingIntentionally = false;
    _awaitingReturn = false;
    _visibilityHandler;
    _connected = false;

    /**
     * Phone/tablet form factor OR iPad/iPhone (often mis-reported as Large/DESKTOP).
     * Those clients need force:navigateToURL — window.open is a silent no-op.
     */
    get needsNavigateOpen() {
        if (FORM_FACTOR === 'Small' || FORM_FACTOR === 'Medium') {
            return true;
        }
        return this.isIOSDevice();
    }

    isIOSDevice() {
        try {
            const ua = navigator.userAgent || '';
            const platform = navigator.platform || '';
            return (
                /iPad|iPhone|iPod/i.test(ua) ||
                ((platform === 'MacIntel' || /Macintosh/i.test(ua)) &&
                    (navigator.maxTouchPoints || 0) > 1)
            );
        } catch (e) {
            return false;
        }
    }

    @wire(getRecord, { recordId: '$recordId', fields: VISIT_FIELDS })
    wiredVisit(result) {
        this._wiredVisitResult = result;
    }

    @wire(getNewslettersForVisit, { visitId: '$recordId' })
    wiredNewsletters(result) {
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
        this._connected = true;
        this.flushPendingQueue();
        this._tryResumeSession();
        this._visibilityHandler = () => {
            if (!this._connected) {
                return;
            }
            if (document.visibilityState === 'visible') {
                this.flushPendingQueue();
                this.syncSessionFromStorage();
                this.documentOpenedHint = false;
            } else if (this.isSessionActive) {
                this.persistPopupSession();
                this.checkpointSegment();
            }
        };
        document.addEventListener('visibilitychange', this._visibilityHandler);
    }

    disconnectedCallback() {
        this._connected = false;
        document.removeEventListener('visibilitychange', this._visibilityHandler);
        this.stopTicker();
        this.stopPersist();
        this.stopCheckpoint();
        if (this.isSessionActive && !this._closingIntentionally) {
            this._awaitingReturn = true;
            this.persistPopupSession({ popupOpen: false, awaitingReturn: true });
            this.checkpointSegment();
        }
    }

    _tryResumeSession() {
        if (this.isSessionActive || !this.recordId) return;
        this.flushPendingQueue();
        this.restorePopupSession();
        if (this.isSessionActive) {
            this.startTicker();
            this.startPersist();
            this.startCheckpoint();
            markPopupOpen(this.recordId);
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

    get saveButtonLabel() {
        return this._closingIntentionally ? 'Close' : 'Save';
    }

    get hasNewsletters() {
        return this.newsletters.length > 0;
    }

    mapNewsletterRows(rows) {
        return (rows || []).map((row) => ({
            ...row,
            displayTime: this.formatMinutes(row.documentViewTimeMinutes),
            thumbnailSrc: this.resolveThumbnailSrc(row),
            rowClass: row.hasDocument ? 'slds-item newsletter-row tappable-row' : 'slds-item newsletter-row disabled-row',
            thumbnailAlt: row.documentTitle || 'Document thumbnail'
        }));
    }

    resolveThumbnailSrc(row) {
        if (row.thumbnailUrl) {
            return this.buildContentUrl(row.thumbnailUrl);
        }
        if (row.thumbnailBase64) {
            return `data:image/png;base64,${row.thumbnailBase64}`;
        }
        return '';
    }

    buildContentUrl(path) {
        if (!path) {
            return '';
        }
        if (path.startsWith('http://') || path.startsWith('https://')) {
            return path;
        }
        let origin = '';
        try {
            origin = window.location.origin || '';
        } catch (e) {
            origin = '';
        }
        return `${origin}${path.startsWith('/') ? path : `/${path}`}`;
    }

    handleThumbnailError(event) {
        const documentKey = event.target.dataset.key;
        this.newsletters = this.newsletters.map((item) =>
            item.documentKey === documentKey ? { ...item, thumbnailSrc: '' } : item
        );
    }

    handleDocumentTap(event) {
        event.stopPropagation();
        event.preventDefault();
        // Sync lock before any await — double click/touch both pass if lock is set later.
        if (this.isOpeningDocument) {
            return;
        }
        const documentKey = event.currentTarget.dataset.key;
        const hasDocument = event.currentTarget.dataset.hasDocument === 'true';
        const item = this.newsletters.find((n) => n.documentKey === documentKey);
        if (!hasDocument || !item || !item.hasDocument) {
            return;
        }

        this.isOpeningDocument = true;

        if (!this.isSessionActive) {
            this.startSession();
        }

        if (
            this.activeVisitNewsletterId &&
            this.activeVisitNewsletterId !== item.visitNewsletterId &&
            this._segmentStartMs != null
        ) {
            this.flushSegmentInBackground(this.activeVisitNewsletterId, this._segmentStartMs);
            this._segmentStartMs = Date.now();
        }

        this.activeVisitNewsletterId = item.visitNewsletterId;
        if (this._segmentStartMs == null) {
            this._segmentStartMs = this._sessionStartMs || Date.now();
        }
        this.openDocumentInBrowser(item);
    }

    async openDocumentInBrowser(item) {
        const useNavigate = this.needsNavigateOpen;
        try {
            // Navigate path destroys this action — park so Watcher can restore timer.
            if (useNavigate) {
                this._awaitingReturn = true;
                this.documentOpenedHint = false;
                this.persistPopupSession({ awaitingReturn: true, popupOpen: false });
            }

            let url = item.publicViewUrl || '';
            if (!url && item.contentVersionId) {
                url = await getPublicDocumentUrl({
                    contentVersionId: item.contentVersionId,
                    newsletterFilesUrl: item.newsletterFilesUrl || null
                });
            }
            if (!this._connected) {
                return;
            }
            if (!url && item.filesUrl) {
                url = this.buildContentUrl(item.filesUrl);
            }
            if (!url) {
                this.showToast('Could not open document', 'No public document URL is available.', 'error');
                if (useNavigate) {
                    this._awaitingReturn = false;
                    this.persistPopupSession({ awaitingReturn: false, popupOpen: true });
                }
                return;
            }

            // Always keep a manual open link — auto-open fails on some iPad builds.
            this.pendingDocumentUrl = url;
            this.showOpenFallback = true;

            if (!useNavigate) {
                this._awaitingReturn = false;
                this.documentOpenedHint = true;
                this.persistPopupSession({ awaitingReturn: false, popupOpen: true });
            }

            this.dispatchEvent(
                new CustomEvent('openurl', {
                    detail: { url, useNavigate },
                    bubbles: true,
                    composed: true
                })
            );
            this.syncElapsedFromSessionStart();
        } catch (error) {
            if (this._connected) {
                this.showToast('Could not open document', this.reduceError(error), 'error');
            }
        } finally {
            window.setTimeout(() => {
                if (this._connected) {
                    this.isOpeningDocument = false;
                }
            }, 1500);
        }
    }

    handleDone() {
        if (this.isClosing) {
            return;
        }
        this.isClosing = true;
        const visitId = this.recordId;

        // Second press (Close): return to Visit detail.
        if (this._closingIntentionally) {
            this.dispatchEvent(new CustomEvent('requestclose', { bubbles: true, composed: true }));
            this.navigateToVisit(visitId);
            window.setTimeout(() => {
                if (this._connected) this.isClosing = false;
            }, 500);
            return;
        }

        this.stopCheckpoint();
        const finishSave = () => {
            const visitNewsletterId = this.activeVisitNewsletterId;
            const segmentStartMs = this._segmentStartMs || this._sessionStartMs;
            const durationMinutes =
                this.isSessionActive && segmentStartMs != null
                    ? Math.round((Math.max(0, Date.now() - segmentStartMs) / 60000) * 100) / 100
                    : 0;

            if (durationMinutes > 0) {
                const current =
                    this.localVisitTotalMinutes != null
                        ? Number(this.localVisitTotalMinutes)
                        : Number(
                              getFieldValue(
                                  this._wiredVisitResult?.data,
                                  NEWSLETTER_VIEW_TIME_FIELD
                              ) || 0
                          );
                this.localVisitTotalMinutes =
                    Math.round((current + durationMinutes) * 100) / 100;
            }

            this._closingIntentionally = true;
            this.stopTicker();
            this.stopPersist();
            this.isSessionActive = false;
            this._sessionStartMs = null;
            this._segmentStartMs = null;
            this.elapsedMs = 0;
            this.documentOpenedHint = false;
            this.showOpenFallback = false;
            this.pendingDocumentUrl = '';
            this.showTimerStopped = true;
            clearPopupSession();

            if (durationMinutes > 0 && visitNewsletterId && visitId) {
                recordDocumentViewSession({ visitId, visitNewsletterId, durationMinutes })
                    .then((result) => {
                        removePendingFlush(visitId, visitNewsletterId);
                        if (!this._connected || !result) {
                            return;
                        }
                        this.localVisitTotalMinutes = Number(result.visitTotalMinutes);
                        getRecordNotifyChange([{ recordId: visitId }]);
                    })
                    .catch(() => {
                        enqueuePendingFlush({ visitId, visitNewsletterId, durationMinutes });
                    });
            }

            this.isClosing = false;
        };

        // Wait for in-flight checkpoint so we don't double-count the same segment.
        if (this._flushPromise) {
            this._flushPromise.finally(finishSave);
        } else {
            finishSave();
        }
    }

    navigateToVisit(visitId) {
        if (!visitId) {
            return;
        }
        this[NavigationMixin.Navigate]({
            type: 'standard__recordPage',
            attributes: {
                recordId: visitId,
                objectApiName: 'Visit__c',
                actionName: 'view'
            }
        });
    }

    /** Periodic SF write so abrupt kill loses at most ~CHECKPOINT_MS. */
    checkpointSegment() {
        if (
            this._closingIntentionally ||
            !this.isSessionActive ||
            !this.activeVisitNewsletterId ||
            this._segmentStartMs == null ||
            this._flushPromise
        ) {
            return;
        }
        this.flushSegmentInBackground(this.activeVisitNewsletterId, this._segmentStartMs, {
            advanceSegment: true,
            silent: true
        });
    }

    flushPendingQueue() {
        const pending = readPendingFlushes();
        if (!pending.length) {
            return;
        }
        pending.forEach((item) => {
            const visitId = item.visitId;
            const visitNewsletterId = item.visitNewsletterId;
            const durationMinutes = Number(item.durationMinutes);
            if (!visitId || !visitNewsletterId || !(durationMinutes > 0)) {
                removePendingFlush(visitId, visitNewsletterId);
                return;
            }
            recordDocumentViewSession({ visitId, visitNewsletterId, durationMinutes })
                .then((result) => {
                    removePendingFlush(visitId, visitNewsletterId);
                    if (!this._connected || !result) {
                        return;
                    }
                    if (visitId === this.recordId) {
                        this.localVisitTotalMinutes = Number(result.visitTotalMinutes);
                        this.newsletters = this.newsletters.map((row) =>
                            row.visitNewsletterId === visitNewsletterId
                                ? {
                                      ...row,
                                      documentViewTimeMinutes: Number(result.documentTotalMinutes),
                                      displayTime: this.formatMinutes(result.documentTotalMinutes)
                                  }
                                : row
                        );
                        getRecordNotifyChange([{ recordId: visitId }]);
                    }
                })
                .catch(() => {
                    // leave in queue
                });
        });
    }

    flushSegmentInBackground(visitNewsletterId, segmentStartMs, options = {}) {
        const { advanceSegment = false, silent = false } = options;
        const durationMinutes =
            Math.round((Math.max(0, Date.now() - segmentStartMs) / 60000) * 100) / 100;
        if (durationMinutes <= 0 || !visitNewsletterId) {
            return;
        }
        if (this._flushPromise) {
            return;
        }
        const visitId = this.recordId;
        const flushedUntilMs = Date.now();
        this._flushPromise = recordDocumentViewSession({
            visitId,
            visitNewsletterId,
            durationMinutes
        })
            .then((result) => {
                removePendingFlush(visitId, visitNewsletterId);
                if (advanceSegment && this.isSessionActive && !this._closingIntentionally) {
                    this._segmentStartMs = flushedUntilMs;
                    this.persistPopupSession();
                }
                if (!this._connected || !result) {
                    return;
                }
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
                getRecordNotifyChange([{ recordId: visitId }]);
            })
            .catch((error) => {
                enqueuePendingFlush({ visitId, visitNewsletterId, durationMinutes });
                if (!silent && this._connected) {
                    this.showToast('Could not save view time', this.reduceError(error), 'error');
                }
            })
            .finally(() => {
                this._flushPromise = undefined;
            });
    }

    startSession() {
        this.isSessionActive = true;
        this._sessionStartMs = Date.now();
        this._segmentStartMs = this._sessionStartMs;
        this.elapsedMs = 0;
        this.showTimerStopped = false;
        this.startTicker();
        this.startPersist();
        this.startCheckpoint();
        this.persistPopupSession({ popupOpen: true, awaitingReturn: false });
    }

    startTicker() {
        this.stopTicker();
        this._tickHandle = window.setInterval(() => {
            this.syncElapsedFromSessionStart();
        }, TICK_MS);
    }

    stopTicker() {
        if (this._tickHandle) {
            window.clearInterval(this._tickHandle);
            this._tickHandle = undefined;
        }
    }

    startPersist() {
        this.stopPersist();
        this._persistHandle = window.setInterval(() => {
            this.persistPopupSession();
        }, PERSIST_MS);
    }

    stopPersist() {
        if (this._persistHandle) {
            window.clearInterval(this._persistHandle);
            this._persistHandle = undefined;
        }
    }

    startCheckpoint() {
        this.stopCheckpoint();
        this._checkpointHandle = window.setInterval(() => {
            this.checkpointSegment();
        }, CHECKPOINT_MS);
    }

    stopCheckpoint() {
        if (this._checkpointHandle) {
            window.clearInterval(this._checkpointHandle);
            this._checkpointHandle = undefined;
        }
    }

    syncElapsedFromSessionStart() {
        if (this._sessionStartMs != null) {
            this.elapsedMs = Date.now() - this._sessionStartMs;
        }
    }

    persistPopupSession(options = {}) {
        if (!this.recordId || !this.isSessionActive || this._sessionStartMs == null) {
            return;
        }
        const existing = readPopupSession();
        const awaitingReturn =
            options.awaitingReturn !== undefined ? options.awaitingReturn : this._awaitingReturn;
        const popupOpen =
            options.popupOpen !== undefined ? options.popupOpen : !awaitingReturn;
        writePopupSession({
            visitId: this.recordId,
            visitNewsletterId: this.activeVisitNewsletterId,
            startMs: this._sessionStartMs,
            segmentStartMs: this._segmentStartMs || this._sessionStartMs,
            awaitingReturn,
            popupOpen,
            reopenInProgress: popupOpen === true ? false : existing?.reopenInProgress === true
        });
    }

    restorePopupSession() {
        const stored = readPopupSession();
        if (!stored || stored.visitId !== this.recordId || !stored.startMs) {
            return;
        }
        this.isSessionActive = true;
        this._sessionStartMs = Number(stored.startMs);
        // Don't bill offline gap after a kill — checkpoints already saved prior time.
        this._segmentStartMs = Date.now();
        this.activeVisitNewsletterId = stored.visitNewsletterId;
        this._awaitingReturn = false;
        this.syncElapsedFromSessionStart();
        this.persistPopupSession();
    }

    syncSessionFromStorage() {
        if (!this.isSessionActive || this._sessionStartMs == null) {
            this.restorePopupSession();
        }
        if (this.isSessionActive && this._sessionStartMs != null) {
            this.syncElapsedFromSessionStart();
            if (!this._tickHandle) {
                this.startTicker();
            }
            if (!this._persistHandle) {
                this.startPersist();
            }
            if (!this._checkpointHandle) {
                this.startCheckpoint();
            }
        }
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

    // ponytail: keep Number mins in Apex; format only for display (always 2 decimals).
    formatMinutes(value) {
        const num = Number(value || 0);
        if (num >= 60) {
            return `${(num / 60).toFixed(2)} hrs`;
        }
        return `${num.toFixed(2)} mins`;
    }

    reduceError(error) {
        if (!error) {
            return 'Unknown error';
        }
        if (Array.isArray(error.body)) {
            return error.body.map((e) => e.message).join(', ');
        }
        if (error.body && typeof error.body.message === 'string') {
            return error.body.message;
        }
        if (typeof error.message === 'string') {
            return error.message;
        }
        return 'Unexpected error';
    }
}
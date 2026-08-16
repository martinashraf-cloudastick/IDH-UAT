import { LightningElement, api, wire } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { getRecord, getFieldValue, getRecordNotifyChange } from 'lightning/uiRecordApi';
import FORM_FACTOR from '@salesforce/client/formFactor';
import getNewslettersForVisit from '@salesforce/apex/NewsletterViewTimeController.getNewslettersForVisit';
import getPublicDocumentUrl from '@salesforce/apex/NewsletterViewTimeController.getPublicDocumentUrl';
import getPublicDocumentUrls from '@salesforce/apex/NewsletterViewTimeController.getPublicDocumentUrls';
import recordDocumentViewSession from '@salesforce/apex/NewsletterViewTimeController.recordDocumentViewSession';
import getSendContext from '@salesforce/apex/WhatsAppSendController.getSendContext';
import sendNewslettersToDoctor from '@salesforce/apex/WhatsAppSendController.sendNewslettersToDoctor';
import NEWSLETTER_VIEW_TIME_FIELD from '@salesforce/schema/Visit__c.Newsletter_View_Time_Mins__c';
import {
    clearIntentionalClose,
    markIntentionalClose,
    markPopupOpen,
    readPopupSession,
    writePopupSession,
    readPendingFlushes,
    enqueuePendingFlush,
    removePendingFlushById,
    subtractPendingFlush,
    timerDebugLog,
    pendingFlushSummary,
    clearTimerDebugLogs
} from 'c/visitNewsletterSession';

const VISIT_FIELDS = [NEWSLETTER_VIEW_TIME_FIELD];
const TICK_MS = 1000;
const PERSIST_MS = 5000;
// Last-known SF value within one interval of a kill (when checkpoints succeed).
const CHECKPOINT_MS = 30000;
const MAX_PENDING_MINUTES = 240;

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

    // Feature gate for the WhatsApp send path. Aura passes this as a Boolean;
    // undefined means the gate is open (default ON); 'false'/false closes it.
    @api enableWhatsApp;
    get whatsAppFeatureEnabled() {
        return !(this.enableWhatsApp === false || this.enableWhatsApp === 'false');
    }

    newsletters = [];
    isLoading = true;
    isOpeningDocument = false;
    isPreparing = false;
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

    // WhatsApp send mode (additive; does not alter view-time / session behavior).
    isWhatsAppMode = false;
    isLoadingWhatsAppContext = false;
    isSendingWhatsApp = false;
    showConfirmSend = false;
    accountId;
    accountName;
    whatsAppConfigMessage;
    recipientPhone = '';
    phoneInputKey = 0;
    selectedIds = {};
    sendResultById = {};
    _sendStatusesByKey = {};

    _wiredVisitResult;
    _tickHandle;
    _persistHandle;
    _checkpointHandle;
    _flushPromise;
    _drainInFlightIds = {};
    _sessionStartMs;
    _segmentStartMs;
    _closingIntentionally = false;
    _userClosing = false;
    _awaitingReturn = false;
    _visibilityHandler;
    _resumeHandler;
    _onlineHandler;
    _offlineHandler;
    _connected = false;

    /** Snapshot used in every timer debug line. */
    timerDebugContext(extra = {}) {
        const elapsedMin =
            this._sessionStartMs != null
                ? Math.round(((Date.now() - this._sessionStartMs) / 60000) * 100) / 100
                : null;
        const segmentAgeMin =
            this._segmentStartMs != null
                ? Math.round(((Date.now() - this._segmentStartMs) / 60000) * 100) / 100
                : null;
        return {
            visitId: this.recordId,
            visitNewsletterId: this.activeVisitNewsletterId,
            sessionActive: this.isSessionActive,
            elapsedMin,
            segmentAgeMin,
            localVisitTotal: this.localVisitTotalMinutes,
            pending: pendingFlushSummary(),
            ...extra
        };
    }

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
            // Gate taps until every openable doc has a public URL, so the first tap
            // always opens synchronously inside the gesture (iOS drops post-await opens).
            this.isPreparing = this.newsletters.some(
                (n) => n.hasDocument && !n.publicViewUrl && n.contentVersionId
            );
            this.preResolvePublicUrls();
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
        timerDebugLog('lifecycle.connected', this.timerDebugContext());
        this.flushPendingQueue();
        this._tryResumeSession();
        this._visibilityHandler = () => {
            if (!this._connected) {
                return;
            }
            timerDebugLog('visibility.change', this.timerDebugContext({
                visibilityState: document.visibilityState
            }));
            if (document.visibilityState === 'visible') {
                this.handleAppResume();
            } else if (this.isSessionActive) {
                this.persistPopupSession();
                this.checkpointSegment();
            }
        };
        // iOS often skips visibilitychange when returning from the in-app browser;
        // focus/pageshow are needed so the timer resumes on the FIRST document too.
        this._resumeHandler = () => {
            if (this._connected) {
                this.handleAppResume();
            }
        };
        this._onlineHandler = () => {
            timerDebugLog('network.online', this.timerDebugContext({ phase: 'after-cutoff' }));
            this.flushPendingQueue();
        };
        this._offlineHandler = () => {
            timerDebugLog('network.offline', this.timerDebugContext({ phase: 'cutoff' }));
            if (this.isSessionActive) {
                this.persistPopupSession();
                this.checkpointSegment();
            }
        };
        document.addEventListener('visibilitychange', this._visibilityHandler);
        window.addEventListener('focus', this._resumeHandler);
        window.addEventListener('pageshow', this._resumeHandler);
        window.addEventListener('online', this._onlineHandler);
        window.addEventListener('offline', this._offlineHandler);
    }

    handleAppResume() {
        timerDebugLog('lifecycle.resume', this.timerDebugContext({ phase: 'after-cutoff-or-focus' }));
        this.flushPendingQueue();
        this.syncSessionFromStorage();
        this.documentOpenedHint = false;
    }

    disconnectedCallback() {
        timerDebugLog('lifecycle.disconnected', this.timerDebugContext());
        this._connected = false;
        document.removeEventListener('visibilitychange', this._visibilityHandler);
        window.removeEventListener('focus', this._resumeHandler);
        window.removeEventListener('pageshow', this._resumeHandler);
        window.removeEventListener('online', this._onlineHandler);
        window.removeEventListener('offline', this._offlineHandler);
        this.stopTicker();
        this.stopPersist();
        this.stopCheckpoint();
        if (this.isSessionActive && !this._closingIntentionally && !this._userClosing) {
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
        return 'Close';
    }

    get panelHeader() {
        return this.isWhatsAppUiActive ? 'Send to WhatsApp' : 'Newsletter Documents';
    }

    get isWhatsAppUiActive() {
        return this.isWhatsAppMode;
    }

    get showWhatsAppEntry() {
        return !this.isWhatsAppMode && this.whatsAppFeatureEnabled;
    }

    get hasNewsletters() {
        return this.newsletters.length > 0;
    }

    get displayNewsletters() {
        return this.newsletters.map((item) => {
            const whatsAppSent = this._isSent(item.documentKey);
            const selected = !!this.selectedIds[item.documentKey];
            const selectDisabled = !item.hasDocument || this.isSendingWhatsApp || whatsAppSent;
            const sendResult = this.sendResultById[item.documentKey];
            let rowClass = item.rowClass;
            if (this.isWhatsAppUiActive) {
                rowClass = selectDisabled
                    ? 'slds-item newsletter-row disabled-row'
                    : 'slds-item newsletter-row tappable-row';
            } else if (this.isPreparing && item.hasDocument) {
                rowClass = 'slds-item newsletter-row disabled-row';
            }
            return {
                ...item,
                selected,
                selectDisabled,
                whatsAppSent,
                sendResultLabel: sendResult
                    ? sendResult.success
                        ? 'Sent'
                        : `Failed: ${sendResult.errorMessage || 'error'}`
                    : '',
                sendResultClass: sendResult
                    ? sendResult.success
                        ? 'send-ok'
                        : 'send-fail'
                    : '',
                rowClass,
                rowRole: this.isWhatsAppUiActive ? 'button' : undefined,
                rowTabIndex:
                    this.isWhatsAppUiActive && item.hasDocument && !selectDisabled ? '0' : undefined,
                rowAriaPressed: selected
            };
        });
    }

    get selectedCount() {
        return this.getSelectedDocumentSelections().length;
    }

    get hasSelectableNewsletters() {
        return this.newsletters.some((n) => n.hasDocument && !this._isSent(n.documentKey));
    }

    get selectAllDisabled() {
        return this.isSendingWhatsApp || !this.hasSelectableNewsletters;
    }

    get sendDisabled() {
        return (
            this.isSendingWhatsApp ||
            this.isLoadingWhatsAppContext ||
            this.selectedCount === 0 ||
            !(this.recipientPhone || '').trim()
        );
    }

    get hasSelection() {
        return this.selectedCount > 0;
    }

    get clearAllDisabled() {
        return this.isSendingWhatsApp || this.selectedCount === 0;
    }

    get whatsAppEntryDisabled() {
        return (
            !this.whatsAppFeatureEnabled ||
            this.isClosing ||
            this.isLoading ||
            !this.hasNewsletters
        );
    }

    get sendButtonLabel() {
        return this.selectedCount > 0 ? `Send (${this.selectedCount})` : 'Send';
    }

    get footerCancelDisabled() {
        return this.isSendingWhatsApp || this.showConfirmSend;
    }

    get sendButtonDisabled() {
        return this.sendDisabled || this.showConfirmSend;
    }

    get confirmMessage() {
        return `Notify ${this.recipientPhone} about ${this.selectedCount} document(s) via company WhatsApp?`;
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

    /**
     * iOS blocks force:navigateToURL when it runs after an await (gesture lost).
     * Pre-resolving public URLs on load lets the first tap open the file synchronously.
     */
    async preResolvePublicUrls() {
        const contentVersionIds = [
            ...new Set(
                (this.newsletters || [])
                    .filter((n) => n.hasDocument && !n.publicViewUrl && n.contentVersionId)
                    .map((n) => n.contentVersionId)
            )
        ];
        if (!contentVersionIds.length) {
            this.isPreparing = false;
            return;
        }
        try {
            const urlByCv = await getPublicDocumentUrls({ contentVersionIds });
            if (!this._connected || !urlByCv) {
                return;
            }
            this.newsletters = this.newsletters.map((n) =>
                !n.publicViewUrl && n.contentVersionId && urlByCv[n.contentVersionId]
                    ? { ...n, publicViewUrl: urlByCv[n.contentVersionId] }
                    : n
            );
        } catch (error) {
            // Leave URLs lazy; the tap handler resolves on demand and falls back to the link.
            // eslint-disable-next-line no-console
            console.error('Newsletter pre-resolve failed', this.reduceError(error));
        } finally {
            // Unblock taps regardless: on failure the tap uses the async fallback + link.
            if (this._connected) {
                this.isPreparing = false;
            }
        }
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

    handleRowActivate(event) {
        if (this.isWhatsAppUiActive) {
            this.handleWhatsAppRowTap(event);
            return;
        }
        this.handleDocumentTap(event);
    }

    handleWhatsAppRowTap(event) {
        event.stopPropagation();
        event.preventDefault();
        if (this.isSendingWhatsApp) {
            return;
        }
        this.toggleSelection(event.currentTarget.dataset.documentKey);
    }

    handleWhatsAppRowKeydown(event) {
        if (event.key !== 'Enter' && event.key !== ' ') {
            return;
        }
        event.preventDefault();
        event.stopPropagation();
        if (this.isSendingWhatsApp) {
            return;
        }
        this.toggleSelection(event.currentTarget.dataset.documentKey);
    }

    toggleSelection(documentKey) {
        const item = this.newsletters.find((n) => n.documentKey === documentKey);
        if (!item || !item.hasDocument || this._isSent(item.documentKey)) {
            return;
        }
        const next = { ...this.selectedIds };
        if (next[documentKey]) {
            delete next[documentKey];
        } else {
            next[documentKey] = true;
        }
        this.selectedIds = next;
    }

    _isSent(documentKey) {
        const recipientDigits = this._phoneDigits(this.recipientPhone);
        if (!recipientDigits || !documentKey) {
            return false;
        }
        return (this._sendStatusesByKey[documentKey] || []).some(
            (status) =>
                status.whatsAppSent &&
                this._phonesMatch(status.whatsAppRecipientPhone, recipientDigits)
        );
    }

    _phoneDigits(phone) {
        return (phone || '').replace(/\D/g, '');
    }

    _phonesMatch(left, rightDigits) {
        const leftDigits = typeof left === 'string' ? this._phoneDigits(left) : '';
        const targetDigits =
            typeof rightDigits === 'string' ? this._phoneDigits(rightDigits) : '';
        return !!leftDigits && leftDigits === targetDigits;
    }

    _appendSendStatus(documentKey, status) {
        const next = { ...this._sendStatusesByKey };
        next[documentKey] = [...(next[documentKey] || []), status];
        this._sendStatusesByKey = next;
    }

    handleCheckboxStop(event) {
        event.stopPropagation();
    }

    handleToggleSelect(event) {
        const documentKey =
            event.currentTarget?.dataset?.documentKey ||
            event.target?.dataset?.documentKey ||
            event.target?.name;
        if (!documentKey || this.isSendingWhatsApp) {
            return;
        }
        const checked =
            event.detail && event.detail.checked !== undefined
                ? event.detail.checked
                : event.target.checked;
        const item = this.newsletters.find((n) => n.documentKey === documentKey);
        if (item && this._isSent(item.documentKey)) {
            return;
        }
        const next = { ...this.selectedIds };
        if (checked) {
            next[documentKey] = true;
        } else {
            delete next[documentKey];
        }
        this.selectedIds = next;
    }

    handleSelectAll() {
        if (this.isSendingWhatsApp) {
            return;
        }
        const next = {};
        this.newsletters.forEach((n) => {
            if (n.hasDocument && n.documentKey && !this._isSent(n.documentKey)) {
                next[n.documentKey] = true;
            }
        });
        this.selectedIds = next;
    }

    handleClearAll() {
        if (this.isSendingWhatsApp) {
            return;
        }
        this.selectedIds = {};
    }

    handleRecipientPhoneChange(event) {
        this.recipientPhone = event.detail.value;
        this.sendResultById = {};
        const next = { ...this.selectedIds };
        let changed = false;
        this.newsletters.forEach((item) => {
            if (next[item.documentKey] && this._isSent(item.documentKey)) {
                delete next[item.documentKey];
                changed = true;
            }
        });
        if (changed) {
            this.selectedIds = next;
        }
    }

    async handleEnterWhatsAppMode() {
        if (this.isWhatsAppMode || !this.recordId || !this.whatsAppFeatureEnabled) {
            return;
        }
        this.isWhatsAppMode = true;
        this.sendResultById = {};
        this.selectedIds = {};
        this.showConfirmSend = false;
        await this.loadWhatsAppContext();
    }

    handleExitWhatsAppMode() {
        if (this.isSendingWhatsApp) {
            return;
        }
        this.isWhatsAppMode = false;
        this.showConfirmSend = false;
        this.selectedIds = {};
        this.sendResultById = {};
        this.whatsAppConfigMessage = undefined;
        this.recipientPhone = '';
        this.phoneInputKey += 1;
    }

    async loadWhatsAppContext() {
        this.isLoadingWhatsAppContext = true;
        try {
            const ctx = await getSendContext({ visitId: this.recordId });
            if (!this._connected || !this.isWhatsAppMode) {
                return;
            }
            this.accountId = ctx.accountId;
            this.accountName = ctx.accountName;
            this.whatsAppConfigMessage = ctx.isConfigured ? undefined : ctx.configurationMessage;
            this.recipientPhone = ctx.defaultPhone || '';
            this.phoneInputKey += 1;
            const byKey = {};
            (ctx.sendStatuses || []).forEach((s) => {
                const key = s.documentKey || s.visitNewsletterId;
                if (!key) {
                    return;
                }
                if (!byKey[key]) {
                    byKey[key] = [];
                }
                byKey[key].push(s);
            });
            this._sendStatusesByKey = byKey;
        } catch (error) {
            if (this._connected) {
                this.showToast('WhatsApp', this.reduceError(error), 'error');
                this.isWhatsAppMode = false;
            }
        } finally {
            if (this._connected && this.isWhatsAppMode) {
                this.isLoadingWhatsAppContext = false;
            }
        }
    }

    handleSendWhatsAppClick() {
        if (this.sendDisabled) {
            return;
        }
        this.showConfirmSend = true;
        Promise.resolve().then(() => {
            const cancelButton = this.template.querySelector(
                '.confirm-box lightning-button.cancel-button'
            );
            if (cancelButton) {
                cancelButton.focus();
            }
        });
    }

    handleCancelConfirm() {
        this.showConfirmSend = false;
        const sendTrigger = this.template.querySelector('lightning-button.send-trigger');
        if (sendTrigger) {
            sendTrigger.focus();
        }
    }

    handleConfirmKeydown(event) {
        if (event.key === 'Escape') {
            event.preventDefault();
            event.stopPropagation();
            this.handleCancelConfirm();
            return;
        }
        if (event.key !== 'Tab') {
            return;
        }
        event.preventDefault();
        event.stopPropagation();
        const buttons = this.template.querySelectorAll('.confirm-box lightning-button');
        if (!buttons.length) {
            return;
        }
        const count = buttons.length;
        let index = -1;
        buttons.forEach((button, i) => {
            if (button === document.activeElement) {
                index = i;
            }
        });
        if (event.shiftKey) {
            const target = index <= 0 ? buttons[count - 1] : buttons[index - 1];
            target.focus();
        } else {
            const target = index >= count - 1 ? buttons[0] : buttons[index + 1];
            target.focus();
        }
    }

    getSelectedDocumentSelections() {
        const selections = [];
        this.newsletters.forEach((n) => {
            if (
                this.selectedIds[n.documentKey] &&
                n.visitNewsletterId &&
                n.hasDocument &&
                !this._isSent(n.documentKey)
            ) {
                selections.push({
                    visitNewsletterId: n.visitNewsletterId,
                    contentDocumentId: n.contentDocumentId || null,
                    documentKey: n.documentKey
                });
            }
        });
        return selections;
    }

    async handleConfirmSend() {
        this.showConfirmSend = false;
        if (this.sendDisabled) {
            return;
        }
        this.isSendingWhatsApp = true;
        try {
            const selections = this.getSelectedDocumentSelections();
            const result = await sendNewslettersToDoctor({
                visitId: this.recordId,
                selections,
                recipientPhoneE164: this.recipientPhone
            });
            if (!this._connected) {
                return;
            }
            const nextResults = { ...this.sendResultById };
            const sentPhone = this.recipientPhone;
            (result.items || []).forEach((item) => {
                const key = item.documentKey || item.visitNewsletterId;
                nextResults[key] = item;
                if (item.success) {
                    this._appendSendStatus(key, {
                        visitNewsletterId: item.visitNewsletterId,
                        documentKey: item.documentKey,
                        whatsAppSent: true,
                        whatsAppRecipientPhone: sentPhone
                    });
                }
            });
            this.sendResultById = nextResults;
            if (result.sentCount > 0) {
                this.showToast(
                    'WhatsApp',
                    `Sent ${result.sentCount} of ${selections.length} document(s) via WhatsApp.`,
                    result.failedCount > 0 ? 'warning' : 'success'
                );
            } else {
                this.showToast(
                    'WhatsApp send failed',
                    result.items?.[0]?.errorMessage || 'No messages sent.',
                    'error'
                );
            }
        } catch (error) {
            if (this._connected) {
                this.showToast('WhatsApp send failed', this.reduceError(error), 'error');
            }
        } finally {
            if (this._connected) {
                this.isSendingWhatsApp = false;
            }
        }
    }

    handleDocumentTap(event) {
        event.stopPropagation();
        event.preventDefault();
        // WhatsApp mode must never open docs or start timers.
        if (this.isWhatsAppUiActive) {
            return;
        }
        // Sync lock before any await — double click/touch both pass if lock is set later.
        if (this.isOpeningDocument) {
            return;
        }
        // URLs not ready yet: ignore the tap so we never hit the post-await open path.
        if (this.isPreparing) {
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
        // Sync guard so an unmount during the (possible) flush wait never re-parks the session.
        this._userClosing = true;
        const visitId = this.recordId;

        timerDebugLog('close.start', this.timerDebugContext({ phase: 'save' }));

        // Halt the timer immediately on tap.
        this.stopTicker();
        this.stopPersist();
        this.stopCheckpoint();

        let finalized = false;
        const finishAndClose = () => {
            if (finalized) {
                return;
            }
            finalized = true;

            const visitNewsletterId = this.activeVisitNewsletterId;
            const segmentStartMs = this._segmentStartMs || this._sessionStartMs;
            const durationMinutes =
                this.isSessionActive && segmentStartMs != null
                    ? Math.round((Math.max(0, Date.now() - segmentStartMs) / 60000) * 100) / 100
                    : 0;

            timerDebugLog('close.finalize', this.timerDebugContext({
                phase: 'save',
                finalSegmentMinutes: durationMinutes
            }));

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
            this.isSessionActive = false;
            this._sessionStartMs = null;
            this._segmentStartMs = null;
            this.elapsedMs = 0;
            this.documentOpenedHint = false;
            this.showOpenFallback = false;
            this.pendingDocumentUrl = '';
            this.showTimerStopped = false;

            // Drop the session AND block the Watcher from reopening the quick action.
            markIntentionalClose(visitId);

            if (durationMinutes > 0 && visitNewsletterId && visitId) {
                // Bank final slice locally first so a hung close-write cannot drop it.
                enqueuePendingFlush({ visitId, visitNewsletterId, durationMinutes });
            }
            // Single writer path: drain pending (including final slice).
            this.flushPendingQueue();

            let navigated = false;
            const navigateAway = () => {
                if (navigated) {
                    return;
                }
                navigated = true;
                timerDebugLog('close.navigate', {
                    visitId,
                    pending: pendingFlushSummary(),
                    localVisitTotal: this.localVisitTotalMinutes
                });
                this.dispatchEvent(
                    new CustomEvent('requestclose', { bubbles: true, composed: true })
                );
                this.navigateToVisit(visitId);
                this.isClosing = false;
            };

            // Give the drain a brief chance to hit Salesforce before leaving.
            if (this._flushPromise) {
                this._flushPromise.finally(navigateAway);
                window.setTimeout(navigateAway, 2000);
            } else {
                navigateAway();
            }
        };

        // Wait for any in-flight checkpoint drain, but never block close forever.
        if (this._flushPromise) {
            this._flushPromise.finally(finishAndClose);
            window.setTimeout(finishAndClose, 1500);
        } else {
            finishAndClose();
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
            this._segmentStartMs == null
        ) {
            return;
        }
        // Do not block on an in-flight flush: offline XHRs can hang and would
        // freeze segment advances for the rest of the session.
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
        timerDebugLog('drain.start', this.timerDebugContext({
            sliceCount: pending.length
        }));
        pending.forEach((item) => {
            const visitId = item.visitId;
            const visitNewsletterId = item.visitNewsletterId;
            const durationMinutes = Number(item.durationMinutes);
            const sliceId = item.id || null;
            const drainKey = sliceId || `${visitId}|${visitNewsletterId}|${durationMinutes}`;
            if (!visitId || !visitNewsletterId || !(durationMinutes > 0)) {
                if (sliceId) {
                    removePendingFlushById(sliceId);
                }
                return;
            }
            if (this._drainInFlightIds[drainKey]) {
                timerDebugLog('drain.skipInFlight', this.timerDebugContext({
                    sliceId,
                    durationMinutes
                }));
                return;
            }
            this._drainInFlightIds[drainKey] = true;
            timerDebugLog('drain.apex.start', this.timerDebugContext({
                sliceId,
                durationMinutes
            }));
            const flushPromise = recordDocumentViewSession({
                visitId,
                visitNewsletterId,
                durationMinutes
            })
                .then((result) => {
                    if (sliceId) {
                        removePendingFlushById(sliceId);
                    } else {
                        subtractPendingFlush(visitId, visitNewsletterId, durationMinutes);
                    }
                    timerDebugLog('drain.apex.success', this.timerDebugContext({
                        sliceId,
                        durationMinutes,
                        visitTotalMinutes: result?.visitTotalMinutes,
                        documentTotalMinutes: result?.documentTotalMinutes
                    }));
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
                .catch((error) => {
                    timerDebugLog('drain.apex.fail', this.timerDebugContext({
                        sliceId,
                        durationMinutes,
                        error: this.reduceError(error)
                    }));
                })
                .finally(() => {
                    delete this._drainInFlightIds[drainKey];
                });
            const previous = this._flushPromise;
            const aggregate = Promise.all([previous, flushPromise].filter(Boolean));
            this._flushPromise = aggregate;
            aggregate.finally(() => {
                if (this._flushPromise === aggregate) {
                    this._flushPromise = undefined;
                }
            });
        });
    }

    flushSegmentInBackground(visitNewsletterId, segmentStartMs, options = {}) {
        const { advanceSegment = false } = options;
        const rawMinutes =
            Math.round((Math.max(0, Date.now() - segmentStartMs) / 60000) * 100) / 100;
        const durationMinutes = Math.min(MAX_PENDING_MINUTES, rawMinutes);
        if (durationMinutes <= 0 || !visitNewsletterId) {
            return;
        }
        const visitId = this.recordId;
        const flushedUntilMs = Date.now();
        timerDebugLog('checkpoint.bank', this.timerDebugContext({
            durationMinutes,
            advanceSegment,
            segmentStartMs
        }));
        // Local-first: bank the slice immediately, then advance. Hung Apex can no
        // longer drop time — flushPendingQueue is the only writer to Salesforce.
        enqueuePendingFlush({ visitId, visitNewsletterId, durationMinutes });
        if (advanceSegment && this.isSessionActive && !this._closingIntentionally) {
            this._segmentStartMs = flushedUntilMs;
            this.persistPopupSession();
            timerDebugLog('checkpoint.advanced', this.timerDebugContext({
                flushedUntilMs
            }));
        }
        this.flushPendingQueue();
    }

    startSession() {
        // New session supersedes any prior intentional close (handles reused instances).
        this._closingIntentionally = false;
        this._userClosing = false;
        clearIntentionalClose();
        clearTimerDebugLogs();
        this.isSessionActive = true;
        this._sessionStartMs = Date.now();
        this._segmentStartMs = this._sessionStartMs;
        this.elapsedMs = 0;
        this.showTimerStopped = false;
        this.startTicker();
        this.startPersist();
        this.startCheckpoint();
        this.persistPopupSession({ popupOpen: true, awaitingReturn: false });
        timerDebugLog('session.start', this.timerDebugContext({ phase: 'before-cutoff' }));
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
            timerDebugLog('session.restore.skip', this.timerDebugContext({
                reason: !stored ? 'no-stored' : 'visit-mismatch-or-no-start'
            }));
            return;
        }
        this.isSessionActive = true;
        this._sessionStartMs = Number(stored.startMs);
        // Resume the unbilled segment from storage so remount/offline gaps are
        // charged on the next checkpoint/close (capped in flush).
        const storedSegment = Number(stored.segmentStartMs);
        this._segmentStartMs =
            Number.isFinite(storedSegment) && storedSegment > 0
                ? storedSegment
                : this._sessionStartMs;
        this.activeVisitNewsletterId = stored.visitNewsletterId;
        this._awaitingReturn = false;
        this.syncElapsedFromSessionStart();
        this.persistPopupSession();
        timerDebugLog('session.restore', this.timerDebugContext({
            phase: 'after-cutoff-or-remount',
            storedStartMs: stored.startMs,
            storedSegmentMs: stored.segmentStartMs
        }));
        // Bank any gap immediately so a fast Close after remount still counts it.
        if (this.activeVisitNewsletterId && this._segmentStartMs != null) {
            this.checkpointSegment();
        }
    }

    syncSessionFromStorage() {
        if (!this.isSessionActive || this._sessionStartMs == null) {
            this.restorePopupSession();
        }
        if (this.isSessionActive && this._sessionStartMs != null) {
            this.syncElapsedFromSessionStart();
            // Restart unconditionally: iOS can leave a live handle whose interval
            // was killed while the in-app browser was open, freezing the counter.
            this.startTicker();
            this.startPersist();
            this.startCheckpoint();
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
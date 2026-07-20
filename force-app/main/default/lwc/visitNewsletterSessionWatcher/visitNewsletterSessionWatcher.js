import { LightningElement, api } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import {
    readPopupSession,
    shouldReopenPopup,
    markReopenInProgress,
    clearReopenInProgress,
    hasParkedSession
} from 'c/visitNewsletterSession';

const RETRY_MS = 800;
const RETRY_WINDOW_MS = 20000;
const STUCK_REOPEN_MS = 5000;
const TICK_MS = 1000;

export default class VisitNewsletterSessionWatcher extends NavigationMixin(LightningElement) {
    @api recordId;

    showResumeBanner = false;
    sessionElapsedLabel = '0.00 min';

    _reopenTimer;
    _stuckTimer;
    _tickHandle;
    _boundResumeHandler;
    _retryUntilMs = 0;
    _navigateAttempts = 0;
    _sessionStartMs;

    connectedCallback() {
        this._boundResumeHandler = () => this.beginRetryWindow();
        document.addEventListener('visibilitychange', this._boundResumeHandler);
        window.addEventListener('pageshow', this._boundResumeHandler);
        window.addEventListener('focus', this._boundResumeHandler);
        this.refreshBannerFromStorage();
        this.beginRetryWindow();
    }

    disconnectedCallback() {
        document.removeEventListener('visibilitychange', this._boundResumeHandler);
        window.removeEventListener('pageshow', this._boundResumeHandler);
        window.removeEventListener('focus', this._boundResumeHandler);
        this.clearTimers();
    }

    beginRetryWindow() {
        if (document.visibilityState && document.visibilityState !== 'visible') {
            return;
        }
        this.refreshBannerFromStorage();
        this._retryUntilMs = Date.now() + RETRY_WINDOW_MS;
        this._navigateAttempts = 0;
        this.scheduleReopenCheck(300);
    }

    refreshBannerFromStorage() {
        const session = readPopupSession();
        const active = hasParkedSession(session, this.recordId);
        this.showResumeBanner = !!active;
        if (active) {
            this._sessionStartMs = Number(session.startMs);
            this.syncElapsed();
            this.startTicker();
        } else {
            this.stopTicker();
        }
    }

    scheduleReopenCheck(delayMs = RETRY_MS) {
        if (this._reopenTimer) {
            window.clearTimeout(this._reopenTimer);
        }
        this._reopenTimer = window.setTimeout(() => {
            this.tryReopenPopup();
        }, delayMs);
    }

    tryReopenPopup() {
        this.refreshBannerFromStorage();
        const session = readPopupSession();
        if (!shouldReopenPopup(session, this.recordId)) {
            if (Date.now() < this._retryUntilMs && session?.awaitingReturn === true) {
                if (session.reopenInProgress === true) {
                    clearReopenInProgress(this.recordId);
                }
                this.scheduleReopenCheck(RETRY_MS);
            }
            return;
        }

        if (this._navigateAttempts >= 3) {
            return;
        }

        this._navigateAttempts += 1;
        markReopenInProgress(this.recordId);
        this.navigateToNewsletterAction(this._navigateAttempts);

        if (this._stuckTimer) {
            window.clearTimeout(this._stuckTimer);
        }
        this._stuckTimer = window.setTimeout(() => {
            const latest = readPopupSession();
            if (latest?.reopenInProgress && latest?.popupOpen !== true) {
                clearReopenInProgress(this.recordId);
                if (Date.now() < this._retryUntilMs) {
                    this.scheduleReopenCheck(RETRY_MS);
                }
            }
        }, STUCK_REOPEN_MS);
    }

    handleResumeClick() {
        const session = readPopupSession();
        if (!session || session.visitId !== this.recordId) {
            this.showResumeBanner = false;
            return;
        }
        clearReopenInProgress(this.recordId);
        markReopenInProgress(this.recordId);
        this.navigateToNewsletterAction(1);
    }

    navigateToNewsletterAction(attempt) {
        const state = {
            recordId: this.recordId,
            objectApiName: 'Visit__c'
        };
        // Alternate attribute names — SF Mobile vs LEX differ.
        const attributes =
            attempt % 2 === 1
                ? { apiName: 'Visit__c.Newsletter' }
                : { actionName: 'Visit__c.Newsletter' };

        this[NavigationMixin.Navigate]({
            type: 'standard__quickAction',
            attributes,
            state
        });
    }

    startTicker() {
        this.stopTicker();
        this._tickHandle = window.setInterval(() => this.syncElapsed(), TICK_MS);
    }

    stopTicker() {
        if (this._tickHandle) {
            window.clearInterval(this._tickHandle);
            this._tickHandle = undefined;
        }
    }

    syncElapsed() {
        if (this._sessionStartMs == null) {
            return;
        }
        const mins = Math.max(0, Date.now() - this._sessionStartMs) / 60000;
        this.sessionElapsedLabel = `${mins.toFixed(2)} min`;
    }

    clearTimers() {
        if (this._reopenTimer) {
            window.clearTimeout(this._reopenTimer);
            this._reopenTimer = undefined;
        }
        if (this._stuckTimer) {
            window.clearTimeout(this._stuckTimer);
            this._stuckTimer = undefined;
        }
        this.stopTicker();
    }
}
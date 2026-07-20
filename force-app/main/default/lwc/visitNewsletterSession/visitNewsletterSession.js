// localStorage survives SF Mobile app backgrounding better than sessionStorage
// when the document opens in an external/in-app browser.
export const POPUP_SESSION_KEY = 'visitNewsletterPopupSession';
// ponytail: offline / failed Apex deltas until next successful flush (option E).
export const PENDING_FLUSH_KEY = 'visitNewsletterPendingFlush';

export function readPopupSession() {
    try {
        let raw = window.localStorage.getItem(POPUP_SESSION_KEY);
        // Migrate older sessionStorage sessions once.
        if (!raw) {
            raw = window.sessionStorage.getItem(POPUP_SESSION_KEY);
            if (raw) {
                window.localStorage.setItem(POPUP_SESSION_KEY, raw);
                window.sessionStorage.removeItem(POPUP_SESSION_KEY);
            }
        }
        return raw ? JSON.parse(raw) : null;
    } catch (e) {
        return null;
    }
}

export function writePopupSession(session) {
    try {
        window.localStorage.setItem(POPUP_SESSION_KEY, JSON.stringify(session));
    } catch (e) {
        // ignore
    }
}

export function clearPopupSession() {
    try {
        window.localStorage.removeItem(POPUP_SESSION_KEY);
        window.sessionStorage.removeItem(POPUP_SESSION_KEY);
    } catch (e) {
        // ignore
    }
}

export function readPendingFlushes() {
    try {
        const raw = window.localStorage.getItem(PENDING_FLUSH_KEY);
        return raw ? JSON.parse(raw) : [];
    } catch (e) {
        return [];
    }
}

export function writePendingFlushes(list) {
    try {
        window.localStorage.setItem(PENDING_FLUSH_KEY, JSON.stringify(list || []));
    } catch (e) {
        // ignore
    }
}

export function clearPendingFlushes() {
    try {
        window.localStorage.removeItem(PENDING_FLUSH_KEY);
    } catch (e) {
        // ignore
    }
}

/** Merge failed/offline duration for the same visit + newsletter (cap 240). */
export function enqueuePendingFlush({ visitId, visitNewsletterId, durationMinutes }) {
    const mins = Number(durationMinutes);
    if (!visitId || !visitNewsletterId || !(mins > 0)) {
        return;
    }
    const list = readPendingFlushes();
    const idx = list.findIndex(
        (p) => p.visitId === visitId && p.visitNewsletterId === visitNewsletterId
    );
    const capped = Math.min(240, Math.round(mins * 100) / 100);
    if (idx >= 0) {
        list[idx].durationMinutes = Math.min(
            240,
            Math.round((Number(list[idx].durationMinutes) + capped) * 100) / 100
        );
    } else {
        list.push({ visitId, visitNewsletterId, durationMinutes: capped });
    }
    writePendingFlushes(list);
}

export function removePendingFlush(visitId, visitNewsletterId) {
    writePendingFlushes(
        readPendingFlushes().filter(
            (p) => !(p.visitId === visitId && p.visitNewsletterId === visitNewsletterId)
        )
    );
}

export function shouldReopenPopup(session, recordId) {
    return (
        session &&
        session.visitId === recordId &&
        session.startMs &&
        session.awaitingReturn === true &&
        session.popupOpen !== true &&
        session.reopenInProgress !== true
    );
}

/** Banner / manual resume — ignore reopenInProgress lock. */
export function hasParkedSession(session, recordId) {
    return !!(
        session &&
        session.visitId === recordId &&
        session.startMs &&
        session.awaitingReturn === true
    );
}

export function markReopenInProgress(recordId) {
    const session = readPopupSession();
    if (session && session.visitId === recordId) {
        writePopupSession({
            ...session,
            reopenInProgress: true
        });
    }
}

export function markPopupOpen(recordId) {
    const session = readPopupSession();
    if (session && session.visitId === recordId) {
        writePopupSession({
            ...session,
            popupOpen: true,
            reopenInProgress: false,
            awaitingReturn: false
        });
    }
}

export function clearReopenInProgress(recordId) {
    const session = readPopupSession();
    if (session && session.visitId === recordId) {
        writePopupSession({
            ...session,
            reopenInProgress: false
        });
    }
}

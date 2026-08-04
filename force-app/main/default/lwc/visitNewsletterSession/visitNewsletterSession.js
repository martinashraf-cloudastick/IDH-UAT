// localStorage survives SF Mobile app backgrounding better than sessionStorage
// when the document opens in an external/in-app browser.
export const POPUP_SESSION_KEY = 'visitNewsletterPopupSession';
// ponytail: offline / failed Apex deltas until next successful flush (option E).
export const PENDING_FLUSH_KEY = 'visitNewsletterPendingFlush';
// Tombstone written on an intentional Close so the record-page Watcher never
// re-opens the quick action (root cause of the reopen loop on repeat use).
export const CLOSE_FLAG_KEY = 'visitNewsletterClosedFlag';
// Stress-test / cutoff diagnostics (console + localStorage ring).
export const TIMER_DEBUG_LOG_KEY = 'visitNewsletterTimerDebugLog';
const REOPEN_SUPPRESS_MS = 20000;
const TIMER_DEBUG_LOG_MAX = 200;

/** Console + localStorage ring buffer. Filter console by [VN-Timer]. */
export function timerDebugLog(event, detail = {}) {
    const entry = {
        ts: new Date().toISOString(),
        ms: Date.now(),
        online: typeof navigator !== 'undefined' ? navigator.onLine : null,
        event,
        ...detail
    };
    try {
        // eslint-disable-next-line no-console
        console.log('[VN-Timer]', event, entry);
    } catch (e) {
        // ignore
    }
    try {
        const raw = window.localStorage.getItem(TIMER_DEBUG_LOG_KEY);
        const list = raw ? JSON.parse(raw) : [];
        list.push(entry);
        while (list.length > TIMER_DEBUG_LOG_MAX) {
            list.shift();
        }
        window.localStorage.setItem(TIMER_DEBUG_LOG_KEY, JSON.stringify(list));
    } catch (e) {
        // ignore
    }
}

export function readTimerDebugLogs() {
    try {
        const raw = window.localStorage.getItem(TIMER_DEBUG_LOG_KEY);
        return raw ? JSON.parse(raw) : [];
    } catch (e) {
        return [];
    }
}

export function clearTimerDebugLogs() {
    try {
        window.localStorage.removeItem(TIMER_DEBUG_LOG_KEY);
    } catch (e) {
        // ignore
    }
}

export function pendingFlushSummary() {
    const list = readPendingFlushes();
    const totalMinutes = list.reduce(
        (sum, p) => sum + (Number(p.durationMinutes) || 0),
        0
    );
    return {
        count: list.length,
        totalMinutes: Math.round(totalMinutes * 100) / 100,
        slices: list.map((p) => ({
            id: p.id || null,
            mins: Number(p.durationMinutes) || 0
        }))
    };
}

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

/**
 * Queue duration for a visit + newsletter as its own slice (cap 240).
 * Slices are drained independently so a hung Apex call cannot drop time.
 */
export function enqueuePendingFlush({ visitId, visitNewsletterId, durationMinutes }) {
    const mins = Number(durationMinutes);
    if (!visitId || !visitNewsletterId || !(mins > 0)) {
        return null;
    }
    const capped = Math.min(240, Math.round(mins * 100) / 100);
    const list = readPendingFlushes();
    const slice = {
        id: `${Date.now()}-${Math.random().toString(36).slice(2, 10)}`,
        visitId,
        visitNewsletterId,
        durationMinutes: capped
    };
    list.push(slice);
    writePendingFlushes(list);
    timerDebugLog('pending.enqueue', {
        sliceId: slice.id,
        visitId,
        visitNewsletterId,
        durationMinutes: capped,
        pending: pendingFlushSummary()
    });
    return slice.id;
}

export function removePendingFlush(visitId, visitNewsletterId) {
    writePendingFlushes(
        readPendingFlushes().filter(
            (p) => !(p.visitId === visitId && p.visitNewsletterId === visitNewsletterId)
        )
    );
}

export function removePendingFlushById(sliceId) {
    if (!sliceId) {
        return;
    }
    writePendingFlushes(readPendingFlushes().filter((p) => p.id !== sliceId));
    timerDebugLog('pending.removeById', {
        sliceId,
        pending: pendingFlushSummary()
    });
}

/** Reduce aggregated legacy pending (no id) by durationMinutes after a successful write. */
export function subtractPendingFlush(visitId, visitNewsletterId, durationMinutes) {
    const mins = Number(durationMinutes);
    if (!visitId || !visitNewsletterId || !(mins > 0)) {
        return;
    }
    const list = readPendingFlushes();
    const idx = list.findIndex(
        (p) =>
            p.visitId === visitId &&
            p.visitNewsletterId === visitNewsletterId &&
            !p.id
    );
    if (idx < 0) {
        return;
    }
    const next =
        Math.round((Math.max(0, Number(list[idx].durationMinutes) - mins) * 100) / 100);
    if (next <= 0) {
        list.splice(idx, 1);
    } else {
        list[idx].durationMinutes = next;
    }
    writePendingFlushes(list);
}

/** Record an intentional Close: drop the session and block reopen for a short window. */
export function markIntentionalClose(visitId) {
    try {
        window.localStorage.setItem(
            CLOSE_FLAG_KEY,
            JSON.stringify({ visitId, ts: Date.now() })
        );
    } catch (e) {
        // ignore
    }
    clearPopupSession();
}

export function clearIntentionalClose() {
    try {
        window.localStorage.removeItem(CLOSE_FLAG_KEY);
    } catch (e) {
        // ignore
    }
}

export function isReopenSuppressed(visitId) {
    try {
        const raw = window.localStorage.getItem(CLOSE_FLAG_KEY);
        if (!raw) {
            return false;
        }
        const flag = JSON.parse(raw);
        if (!flag || flag.visitId !== visitId) {
            return false;
        }
        if (Date.now() - Number(flag.ts) > REOPEN_SUPPRESS_MS) {
            window.localStorage.removeItem(CLOSE_FLAG_KEY);
            return false;
        }
        return true;
    } catch (e) {
        return false;
    }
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
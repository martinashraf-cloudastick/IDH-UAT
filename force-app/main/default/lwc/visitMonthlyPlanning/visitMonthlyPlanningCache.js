const STORAGE_PREFIX = 'visitMonthlyPlanning';

function buildStorageKey(userId, planYear, planMonth) {
    return `${STORAGE_PREFIX}:${userId}:${planYear}:${planMonth}`;
}

export function readPlanCache(userId, planYear, planMonth) {
    if (!userId || !planYear || !planMonth) {
        return null;
    }
    try {
        const raw = window.localStorage.getItem(buildStorageKey(userId, planYear, planMonth));
        if (!raw) {
            return null;
        }
        const parsed = JSON.parse(raw);
        if (!parsed || typeof parsed !== 'object' || !parsed.plannedDates) {
            return null;
        }
        return parsed;
    } catch (e) {
        return null;
    }
}

export function writePlanCache(userId, planYear, planMonth, planId, plannedDates) {
    if (!userId || !planYear || !planMonth) {
        return;
    }
    try {
        const payload = {
            planId: planId || null,
            updatedAt: Date.now(),
            plannedDates
        };
        window.localStorage.setItem(
            buildStorageKey(userId, planYear, planMonth),
            JSON.stringify(payload)
        );
    } catch (e) {
        // Ignore quota / private-mode errors; server auto-save still runs.
    }
}

export function clearPlanCache(userId, planYear, planMonth) {
    if (!userId || !planYear || !planMonth) {
        return;
    }
    try {
        window.localStorage.removeItem(buildStorageKey(userId, planYear, planMonth));
    } catch (e) {
        // no-op
    }
}

export function buildPlannedDatesMap(accountRows) {
    const plannedDates = {};
    (accountRows || []).forEach((row) => {
        if (!row?.assignedUserVisitsId) {
            return;
        }
        plannedDates[row.assignedUserVisitsId] = row.plannedDate || '';
    });
    return plannedDates;
}

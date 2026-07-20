({
    handleDone: function (component) {
        var closeEvent = $A.get('e.force:closeQuickAction');
        if (closeEvent) {
            closeEvent.fire();
        }
        // Ensure return to Visit record when close alone fails (common on iPad).
        var recordId = component.get('v.recordId');
        if (recordId) {
            var navEvent = $A.get('e.force:navigateToSObject');
            if (navEvent) {
                navEvent.setParams({
                    recordId: recordId,
                    slideDevName: 'detail'
                });
                navEvent.fire();
            }
        }
    },

    handleOpenUrl: function (component, event) {
        var url = event.getParam('url');
        if (!url) {
            return;
        }
        var now = Date.now();
        if (component._lastOpenUrl === url && now - (component._lastOpenMs || 0) < 2000) {
            return;
        }
        component._lastOpenUrl = url;
        component._lastOpenMs = now;

        // iPad often reports DESKTOP form factor — still must navigate, not window.open.
        var useNavigate = event.getParam('useNavigate') === true;
        if (!useNavigate) {
            var formFactor = $A.get('$Browser.formFactor');
            useNavigate = formFactor === 'PHONE' || formFactor === 'TABLET';
        }
        if (!useNavigate) {
            try {
                var ua = navigator.userAgent || '';
                var platform = navigator.platform || '';
                useNavigate =
                    /iPad|iPhone|iPod/i.test(ua) ||
                    ((platform === 'MacIntel' || /Macintosh/i.test(ua)) &&
                        (navigator.maxTouchPoints || 0) > 1);
            } catch (e) {
                useNavigate = false;
            }
        }

        if (useNavigate) {
            var navigateEvent = $A.get('e.force:navigateToURL');
            if (navigateEvent) {
                navigateEvent.setParams({
                    url: url,
                    isredirect: false
                });
                navigateEvent.fire();
            }
            return;
        }

        try {
            window.open(url, '_blank', 'noopener,noreferrer');
        } catch (e2) {
            // ignore
        }
    }
})
// Presentation only: the always-on controls receiver must keep ticking while hidden.
(function () {
    'use strict';
    var root = document.getElementById('app-root');
    var compact = false, blocked = false, clockPaused = false, menuMode = 'normal', reading = null, pressed = null, expandedPosition = null;
    var readCount = 0, readStatus = 'none', nativeState = null, lastInput = null;
    var readTimeout = 2000;
    var drag = null, suppressRestoreClick = false, titleDrag = false, photoMode = false;
    var photoCamera = false, cameraRead = null, nextCameraRead = 0;
    var compactSize = 48;
    var restore = document.createElement('button');
    restore.id = 'scene-restore';
    restore.type = 'button';
    function labelRestore() {
        restore.setAttribute('aria-label', window.SceneZOILocalization.text('Show SceneZOI controls'));
    }
    labelRestore();
    root.appendChild(restore);
    window.SceneZOILocalization.onChange(labelRestore);

    // Both the generated manager and the attached-panel controller report bounds.
    // Gate their final reports so an invisible/blocked view cannot swallow menu clicks.
    var pickerInput = false;
    var report = inzoi.view.setContentRect;
    if (typeof report === 'function') inzoi.view.setContentRect = function () {
        // The standalone picker shares the view but lives outside the hidden panel.
        if (pickerInput && !blocked) return report.call(inzoi.view, 0, 0, window.innerWidth || 1920, window.innerHeight || 1080);
        if (blocked || root.style.visibility === 'hidden') {
            return report.call(inzoi.view, -10000, -10000, 1, 1);
        }
        // Keep native input routed to the view when the pointer crosses the
        // small restore button's bounds before cohtml moves it.
        if (drag) return report.call(inzoi.view, 0, 0, window.innerWidth || 1920, window.innerHeight || 1080);
        if (compact) return report.call(inzoi.view, root.offsetLeft, root.offsetTop, root.offsetWidth, root.offsetHeight);
        return report.apply(inzoi.view, arguments);
    };
    var hover = inzoi.view.hover;
    if (typeof hover === 'function') inzoi.view.hover = function (over) {
        return hover.call(inzoi.view, !blocked && (pickerInput || !!drag || over));
    };
    function layoutLocked() { return blocked || (clockPaused && !photoMode); }
    function refresh() {
        root.classList.toggle('scene-compact', compact);
        root.classList.toggle('scene-menu-blocked', menuMode === 'blocked');
        root.classList.toggle('scene-menu-hidden', menuMode === 'hidden');
        root.setAttribute('aria-disabled', layoutLocked() ? 'true' : 'false');
        // inZOI also injects a direct-to-native rect watcher. Its measurement does
        // not know about attached panels or modality; our controller reports both.
        window.__uimod_rectActive = false;
        if (typeof inzoi.view.setContentRect === 'function') {
            inzoi.view.setContentRect(root.offsetLeft, root.offsetTop, root.offsetWidth, root.offsetHeight);
        }
    }
    function release() {
        if (document.activeElement && typeof document.activeElement.blur === 'function') document.activeElement.blur();
        if (typeof inzoi.view.hover === 'function') inzoi.view.hover(false);
    }
    function placeCompact(x, y) {
        root.style.left = Math.max(0, Math.min(x, (window.innerWidth || 1920) - compactSize)) + 'px';
        root.style.top = Math.max(0, Math.min(y, (window.innerHeight || 1080) - compactSize)) + 'px';
    }
    function collapse(value) {
        if (value === compact) { refresh(); return; }
        if (value && !compact) {
            // The scaffold persists the expanded size, even while our compact tab is visible.
            if (root._savedW == null) root._savedW = root.offsetWidth;
            if (root._savedH == null) root._savedH = root.offsetHeight;
            expandedPosition = {left:root.style.left, top:root.style.top};
            // The expanded title may be only partly on-screen. Keep its shorter
            // restore tab reachable without changing the expanded placement.
            placeCompact(root.offsetLeft, root.offsetTop);
        } else if (!value && expandedPosition) {
            root.style.left = expandedPosition.left;
            root.style.top = expandedPosition.top;
            expandedPosition = null;
        }
        compact = value;
        drag = null; pressed = null;
        restore.classList.remove('scene-dragging');
        release(); refresh();
    }
    function action(target) {
        while (target && target !== root) {
            if (target.id === 'hide-btn') return 'hide';
            if (target.id === 'scene-restore') return 'restore';
            target = target.parentNode;
        }
        return null;
    }
    function consume(event) {
        event.preventDefault(); event.stopImmediatePropagation();
    }
    function endPointerGesture() {
        if (typeof document.dispatchEvent !== 'function') return;
        try { document.dispatchEvent(new MouseEvent('mouseup', {bubbles:true})); }
        catch (_) {
            var up = document.createEvent('MouseEvents');
            up.initEvent('mouseup', true, true); document.dispatchEvent(up);
        }
    }
    function cancelLayoutInput() {
        drag = null; pressed = null;
        endPointerGesture();
        titleDrag = false;
        restore.classList.remove('scene-dragging');
        release();
    }
    function titleBar(target) {
        while (target && target !== root) {
            if (target.id === 'title-buttons') return false;
            if (target.id === 'title-bar') return true;
            target = target.parentNode;
        }
        return false;
    }
    // Capture before the game's injected button listener, scaffold dragging and
    // synthetic clicks. Mouseup handles cohtml builds that omit native click.
    document.addEventListener('mousedown', function (event) {
        var a = action(event.target);
        if (!a) return;
        if (event.button != null && event.button !== 0) { consume(event); return; }
        suppressRestoreClick = false;
        pressed = layoutLocked() ? null : a;
        if (!layoutLocked() && compact && a === 'restore') {
            drag = {x:event.clientX, y:event.clientY, left:root.offsetLeft, top:root.offsetTop, moved:false};
            refresh();
            if (typeof inzoi.view.hover === 'function') inzoi.view.hover(true);
            // Let the native view finish capturing the pointer.
            return;
        }
        consume(event);
    }, true);
    function moveCompact(event) {
        if (typeof event.clientX !== 'number' || typeof event.clientY !== 'number') return;
        var dx = event.clientX - drag.x, dy = event.clientY - drag.y;
        if (!drag.moved && dx * dx + dy * dy < 16) return;
        drag.moved = true;
        restore.classList.add('scene-dragging');
        placeCompact(drag.left + dx, drag.top + dy);
    }
    document.addEventListener('mousemove', function (event) {
        if (drag && !layoutLocked()) moveCompact(event);
    });
    document.addEventListener('mouseup', function (event) {
        // Let the window scaffold finish a title drag even over the hide icon.
        if (titleDrag) return;
        var a = action(event.target), previous = pressed; pressed = null;
        if (drag) {
            if (!layoutLocked()) moveCompact(event);
            var moved = drag.moved; drag = null;
            refresh();
            restore.classList.remove('scene-dragging');
            if (moved) {
                // Restore the panel at the tab's new position, retaining full size.
                expandedPosition = {left:root.style.left, top:root.style.top};
                if (typeof root._saveWindowState === 'function') root._saveWindowState();
                suppressRestoreClick = true;
                release();
                consume(event); return;
            }
        }
        if (!a) return;
        consume(event);
        if (!layoutLocked() && previous === a) collapse(a === 'hide');
    }, true);
    document.addEventListener('click', function (event) {
        var a = action(event.target);
        if (!a) return;
        consume(event);
        if (a === 'restore' && suppressRestoreClick) { suppressRestoreClick = false; return; }
        if (!layoutLocked()) collapse(a === 'hide');
    }, true);
    ['mousedown', 'mouseup', 'click', 'dblclick', 'contextmenu', 'wheel', 'keydown', 'keyup'].forEach(function (name) {
        document.addEventListener(name, function (event) {
            if (name === 'mousedown' || name === 'click') lastInput = {type:name,target:event.target && event.target.id || '',blocked:blocked};
            var titlePress = !layoutLocked() && name === 'mousedown' &&
                (event.button == null || event.button === 0) && titleBar(event.target);
            var titleRelease = name === 'mouseup' && titleDrag;
            if (titlePress) titleDrag = true;
            if (titleRelease) titleDrag = false;
            if (blocked || (!pickerInput && clockPaused && !(photoMode && (titlePress || titleRelease)))) consume(event);
        }, true);
    });
    function presentation(state) {
        if (!state.blocked) return 'normal';
        var reasons = state.pause_reasons || [];
        // Options pushes onto the Esc stack while GameMenu still owns native input.
        if (state.input_block_ui_type === 'GameOption' || reasons.indexOf('GameOption') >= 0) return 'hidden';
        var menuPopup = state.primary_kind === 'popup' && state.esc_stack_remains && reasons.indexOf('GameMenu') >= 0;
        if (state.input_block_ui_type === 'GameMenu' && (state.primary_kind === 'modal_ui' || menuPopup)) return 'blocked';
        return 'normal';
    }
    function replyData(response) {
        if (!response || response.success === false) return null;
        var data = response.data !== undefined ? response.data : response;
        return typeof data === 'string' ? JSON.parse(data) : data;
    }
    function updatePresentation() {
        var next = nativeState ? presentation(nativeState) : 'normal';
        var nextPhoto = clockPaused && next === 'normal' && photoCamera &&
            nativeState && (!nativeState.blocked || nativeState.primary_kind === 'modal_ui');
        if (next === menuMode && nextPhoto === photoMode) return;
        // End a layout gesture before blocking the scaffold mouseup.
        if (!layoutLocked() && (next !== 'normal' || (clockPaused && !nextPhoto))) cancelLayoutInput();
        menuMode = next; blocked = next !== 'normal'; photoMode = !!nextPhoto;
        refresh();
    }
    function pollPhotoCamera(now) {
        if (!clockPaused || blocked || now < nextCameraRead) return;
        if (cameraRead && now - cameraRead.started < readTimeout) return;
        if (cameraRead) {
            photoCamera = false;
            updatePresentation();
        }
        // Photo Mode pauses the clock without reporting a UI blocker.
        var request = {started:now};
        cameraRead = request;
        nextCameraRead = now + 500;
        Promise.resolve().then(function () {
            if (cameraRead === request) return inzoi.cli.execute('camera.get_view');
        }).then(replyData).catch(function () { return null; }).then(function (view) {
            if (cameraRead !== request) return;
            cameraRead = null;
            photoCamera = !!view && view.camera_mode === 'PhotoMode';
            updatePresentation();
        });
    }
    function resetPhotoCamera() {
        cameraRead = null;
        nextCameraRead = 0;
        photoCamera = false;
    }
    function poll() {
        refresh();
        var now = Date.now();
        if (reading && now - reading.started < readTimeout) return;
        if (reading) readStatus = 'timeout';
        var request = {id:++readCount,started:now};
        reading = request;
        Promise.resolve().then(function () { if (reading === request) return inzoi.cli.execute('ui.get_blocking'); }).then(function (response) {
            // A timed-out reply or a reply from an earlier session cannot relock this panel.
            if (reading !== request) return;
            if (response && response.success === false) { readStatus = 'error'; return; }
            var state = replyData(response);
            if (!state || typeof state.blocked !== 'boolean') { readStatus = 'invalid'; return; }
            readStatus = 'ok';
            nativeState = {blocked:state.blocked,primary_kind:state.primary_kind || '',primary_detail:state.primary_detail || '',
                input_block_ui_type:state.input_block_ui_type || '',esc_stack_remains:!!state.esc_stack_remains,pause_reasons:state.pause_reasons || []};
            updatePresentation();
            pollPhotoCamera(Date.now());
        }).catch(function () { if (reading === request) readStatus = 'error'; }).then(function () { if (reading === request) reading = null; });
    }
    window.SceneZOIPanel = {
        setPickerInput: function (value) {
            pickerInput = !!value;
            refresh();
            if (typeof inzoi.view.hover === 'function') inzoi.view.hover(pickerInput);
        },
        // Photo Mode keeps only panel layout controls usable while paused.
        setClockPaused: function (value) {
            value = !!value;
            if (value === clockPaused) return;
            if (value && !photoMode && !blocked) cancelLayoutInput();
            clockPaused = value;
            if (!value) {
                resetPhotoCamera();
                updatePresentation();
            }
            refresh();
        },
        expand: function () { if (compact) collapse(false); },
        reset: function () {
            reading = null; readStatus = 'reset';
            resetPhotoCamera(); updatePresentation();
            collapse(false); poll();
        },
        snapshot: function () { return {blocked:blocked,clock_paused:clockPaused,photo_mode:photoMode,compact:compact,menu_mode:menuMode,read_status:readStatus,
            request_id:readCount,request_age_ms:reading ? Math.max(0,Date.now()-reading.started) : 0,native:nativeState,last_input:lastInput}; }
    };
    setInterval(poll, 125);
    poll();
})();

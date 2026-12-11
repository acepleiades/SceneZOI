(function () {
    'use strict';
    function iconNode(glyph) {
        var ns = 'http://www.w3.org/2000/svg';
        var svg = document.createElementNS(ns, 'svg');
        svg.setAttribute('viewBox', '0 0 48 36');
        svg.setAttribute('aria-hidden', 'true');
        var path = document.createElementNS(ns, 'path');
        path.setAttribute('fill', '#fff');
        path.setAttribute('fill-rule', 'evenodd');
        if (glyph.rotation) path.setAttribute('transform', 'rotate(' + glyph.rotation + ' 24 18)');
        path.setAttribute('d', glyph.path);
        svg.appendChild(path);
        return svg;
    }

    function buttonNode(row, click) {
        var button = document.createElement('button');
        var status = null;
        button.type = 'button';
        button.setAttribute('data-panel-action', String(row.id));
        if (row.icon || row.show_state || row.control_style === 'dial') {
            var dial = row.control_style === 'dial';
            var caption = document.createElement('span');
            caption.className = 'addon-action-caption';
            if (row.icon) {
                caption.appendChild(iconNode(row.glyph));
                button.setAttribute('data-panel-icon', row.icon);
            } else caption.textContent = row.label;
            button.appendChild(caption);
            button.setAttribute('aria-label', row.group_label ? row.label + ' — ' + row.group_label : row.label);
            button.title = row.label;
            if (dial) {
                var track = document.createElement('span');
                track.className = 'addon-action-dial';
                track.setAttribute('aria-hidden', 'true');
                var thumb = document.createElement('span');
                thumb.className = 'addon-action-dial-thumb';
                track.appendChild(thumb);
                button.appendChild(track);
                button.setAttribute('data-panel-dial', 'true');
                button.setAttribute('data-panel-state', 'true');
            } else if (row.show_state) {
                status = document.createElement('span');
                status.setAttribute('aria-hidden', 'true');
                status.className = 'addon-action-state';
                button.setAttribute('data-panel-state', 'true');
                button.appendChild(status);
            }
        } else button.textContent = row.label;
        button.addEventListener('click', function () { click(row.ticket); });
        return {button:button, status:status};
    }

    function setPressed(control, pressed) {
        if (typeof pressed !== 'boolean' || control.button.getAttribute('aria-pressed') === String(pressed)) return;
        control.button.setAttribute('aria-pressed', String(pressed));
        if (!control.status) return;
        var label = pressed ? 'ON' : 'OFF';
        control.status.setAttribute('data-i18n', label);
        control.status.textContent = window.SceneZOILocalization ? window.SceneZOILocalization.text(label) : label;
    }

    function afterPaint(callback) {
        if (typeof window.requestAnimationFrame !== 'function') { setTimeout(callback, 34); return; }
        // The first callback runs before a paint. Give the confirmed or
        // restored button one render opportunity before accepting another click.
        window.requestAnimationFrame(function () { window.requestAnimationFrame(callback); });
    }

    function bottomGroup(container, row, named, adaptive, groups) {
        if (row.group === undefined) return container;
        var group = groups[row.group];
        if (!group) {
            group = document.createElement('div');
            group.className = 'addon-action-group';
            group.setAttribute('role', 'group');
            if (adaptive) group.setAttribute('data-panel-group', 'adaptive');
            if (named && row.group_label) {
                var caption = document.createElement('div');
                caption.className = 'addon-action-group-label';
                caption.textContent = row.group_label;
                caption.title = row.group_label;
                group.setAttribute('aria-label', row.group_label);
                group.appendChild(caption);
            }
            groups[row.group] = group;
            container.appendChild(group);
        }
        return group;
    }

    window.SceneZOIPanelActions = {
        create: function (options) {
            var container = options.container, bottom = options.bottomContainer, frame = null, reading = null;
            var pending = null, rendered = null, buttons = [];
            var counter = Date.now() * 1000, readSerial = 0;

            function bound(frame, state) {
                return frame && state.active && state.token && frame.client === state.client &&
                    frame.sequence === state.sequence && frame.token === state.token && frame.generation === state.generation;
            }
            function current(frame, state) { return bound(frame, state) && frame.revision === state.revision; }

            function settlePolicy(request) {
                if (pending !== request || request.settling) return;
                request.preview = false;
                request.settling = true;
                render();
                afterPaint(function () {
                    if (pending === request) { pending = null; render(); }
                });
            }

            function recoverPolicy(request) {
                if (pending !== request || request.settling || request.recoverAfter !== undefined) return;
                // A write without a receipt may still have reached the host.
                // Restore the latest known state and reconcile with a new read.
                request.preview = false;
                request.recoverAfter = readSerial;
                poll();
            }

            // A receipt can arrive a few frames before an add-on publishes its
            // new toggle state. Follow both updates without speeding up idle polling.
            function followClick(request) {
                var deadline = Date.now() + (request.policy ? 400 : 320);
                function refresh() {
                    var state = options.state();
                    if (Date.now() >= deadline || counter !== request.count ||
                        !(request.policy ? bound(request.frame, state) : current(request.frame, state)) ||
                        frame.binding !== request.frame.binding) return;
                    if (request.policy) {
                        if (pending !== request || request.settling) return;
                    } else if (frame.ack >= request.count && (!request.waitForToggle ||
                            !frame.rows.some(function (row) { return row.ticket === request.ticket; }))) return;
                    Promise.resolve(poll()).then(function () { setTimeout(refresh, 25); });
                }
                refresh();
            }

            function click(ticket) {
                var state = options.state();
                if (!current(frame, state) || !state.interactive || pending) return;
                var row = frame.rows.find(function (item) { return item.ticket === ticket && item.enabled; });
                if (!row) return;
                counter = Math.max(counter + 1, frame.ack + 1);
                var request = {count:counter, frame:frame, ticket:ticket, rowId:row.id,
                    policy:row.policy_toggle === true, preview:row.policy_toggle === true,
                    predicted:!row.pressed, waitForToggle:typeof row.pressed === 'boolean'};
                pending = request;
                render();
                var packet = ['SZ2', state.client, state.sequence, 'panel_action', request.count, state.revision,
                    state.token, ticket, frame.binding].join('|');
                options.write('panel_action', packet).then(function () {
                    if (!request.policy) followClick(request);
                }, function () {
                    if (request.policy) recoverPolicy(request);
                    else if (pending === request) { pending = null; render(); }
                });
                if (request.policy) setTimeout(function () { followClick(request); }, 0);
                setTimeout(function () {
                    if (pending !== request) return;
                    if (request.policy) recoverPolicy(request);
                    else { pending = null; render(); }
                }, 4000);
            }
            function display(dock, show) {
                var value = show ? 'flex' : 'none';
                if (!dock || dock.style.display === value) return false;
                dock.style.display = value;
                return true;
            }
            function render() {
                var state = options.state();
                var playing = current(frame, state) && state.playing;
                var rows = playing ? frame.rows : state.keepBottom && bound(frame, state) ?
                    frame.rows.filter(function (row) { return row.dock === 'bottom'; }) : [];
                if (pending && !(pending.policy ? bound(pending.frame, state) : current(pending.frame, state))) pending = null;
                var signature = rows.length ? (playing ? 'all:' : 'bottom:') + frame.payload : '';
                var layoutChanged = rendered !== signature;
                var showTop = false, showBottom = false;
                rows.forEach(function (row) {
                    if (row.dock === 'bottom' && bottom) showBottom = true;
                    else showTop = true;
                });
                if (layoutChanged) {
                    var focused = document.activeElement;
                    var retained = focused && focused.getAttribute('data-panel-action');
                    var scroll = bottom && bottom.scrollTop;
                    container.textContent = '';
                    if (bottom) bottom.textContent = '';
                    var bottomRows = rows.filter(function (row) { return row.dock === 'bottom'; });
                    var grouped = bottomRows.filter(function (row) { return row.group !== undefined; });
                    var named = grouped.some(function (row) { return row.group !== grouped[0].group; });
                    var adaptiveGroups = new Set(grouped.filter(function (row) { return row.group_layout === 'adaptive'; })
                        .map(function (row) { return row.group; }));
                    var solo = adaptiveGroups.size === 1 && bottomRows.every(function (row) { return adaptiveGroups.has(row.group); });
                    if (bottom) bottom.setAttribute('data-panel-layout', adaptiveGroups.size > 1 ? 'full' : solo ? 'solo' : 'default');
                    var groups = Object.create(null);
                    buttons = rows.map(function (row) {
                        var adaptive = row.dock === 'bottom' && adaptiveGroups.has(row.group);
                        var target = row.dock === 'bottom' && bottom ? bottomGroup(bottom, row, named, adaptive, groups) : container;
                        var control = buttonNode(row, click);
                        target.appendChild(control.button);
                        return control;
                    });
                    rendered = signature;
                    if (bottom && showBottom) bottom.scrollTop = scroll || 0;
                }
                buttons.forEach(function (control, index) {
                    var row = rows[index];
                    var showingPolicy = pending && pending.policy && pending.rowId === row.id;
                    // The same bottom dock can outlive a scene revision while the
                    // host prepares. Keep the preview until its receipt arrives.
                    var preview = showingPolicy && pending.preview;
                    var button = control.button;
                    setPressed(control, preview ? pending.predicted : row.pressed);
                    button.disabled = !playing || !state.interactive || !!pending || !row.enabled;
                    if (showingPolicy) {
                        button.setAttribute('data-policy-feedback', 'true');
                        button.setAttribute('aria-busy', 'true');
                    } else if (button.getAttribute('data-policy-feedback')) {
                        button.removeAttribute('data-policy-feedback');
                        button.removeAttribute('aria-busy');
                    }
                    if (layoutChanged && button.getAttribute('data-panel-action') === retained && !button.disabled) button.focus();
                });
                var topChanged = display(container, showTop), bottomChanged = display(bottom, showBottom);
                if ((layoutChanged || topChanged || bottomChanged) && options.changed) options.changed();
            }
            function decode(packet, generation) {
                if (typeof packet !== 'string' || packet.length > 600000) return null;
                var fields = packet.split('|');
                if (fields.length !== 8 || fields[0] !== 'SZ2' || !/^(?:[0-9a-f]{2})+$/i.test(fields[7])) return null;
                var ack = Number(fields[5]), binding = Number(fields[6]);
                if (!Number.isSafeInteger(ack) || ack < 0 || !Number.isSafeInteger(binding) || binding < 0) return null;
                var rows = JSON.parse(decodeURIComponent(fields[7].replace(/../g, function (pair) { return '%' + pair; })));
                if (!Array.isArray(rows) || rows.length > 136 || rows.some(function (row) {
                    return !row || !Number.isSafeInteger(row.id) || !Number.isSafeInteger(row.ticket) ||
                        typeof row.label !== 'string' || typeof row.enabled !== 'boolean' ||
                        (row.dock !== undefined && row.dock !== 'bottom') ||
                        (row.group !== undefined && !Number.isSafeInteger(row.group)) ||
                        (row.group_label !== undefined && typeof row.group_label !== 'string') ||
                        (row.icon !== undefined && (typeof row.icon !== 'string' || !/^[a-z][a-z0-9_.-]{0,95}$/.test(row.icon))) ||
                        (row.control_style !== undefined && !['icon_toggle', 'dial'].includes(row.control_style)) ||
                        (row.group_layout !== undefined && row.group_layout !== 'adaptive') ||
                        (row.policy_toggle !== undefined && (row.policy_toggle !== true || typeof row.pressed !== 'boolean')) ||
                        (row.show_state !== undefined && (row.show_state !== true || typeof row.pressed !== 'boolean'));
                })) return null;
                var icons = new Map();
                for (var row of rows) {
                    if (row.glyph !== undefined) {
                        var glyph = row.glyph;
                        if (!row.icon || icons.has(row.icon) || !glyph || typeof glyph.path !== 'string' ||
                            glyph.path.length > 1024 || !/^[Mm][MmZzLlHhVvCcSsQqTtAaEe0-9., +\\-]+$/.test(glyph.path) ||
                            (glyph.rotation !== undefined && (!Number.isFinite(glyph.rotation) || Math.abs(glyph.rotation) > 180))) return null;
                        icons.set(row.icon, glyph);
                    }
                }
                for (var row of rows) {
                    if (row.icon) {
                        if (!icons.has(row.icon)) return null;
                        row.glyph = icons.get(row.icon);
                    }
                }
                return {client:fields[1], sequence:Number(fields[2]), revision:Number(fields[3]), token:fields[4],
                    ack:ack, binding:binding, rows:rows, payload:fields[7], generation:generation};
            }
            function poll() {
                render();
                var state = options.state();
                var now = Date.now();
                if (!state.active || !state.token || reading && now - reading.started < 2000 &&
                    reading.generation === state.generation) return;
                var request = {started:now, generation:state.generation, serial:++readSerial};
                reading = request;
                return options.cfg('uimod.cfg_load', 'panel_actions_state').then(function (data) {
                    if (reading !== request) return;
                    var value = data && data.value !== undefined ? data.value : data;
                    var next = decode(value, state.generation);
                    if (!current(next, options.state())) return;
                    if (frame && current(frame, options.state()) && (frame.binding > next.binding ||
                        (frame.binding === next.binding && frame.ack > next.ack))) return;
                    frame = next;
                    if (pending && frame.binding !== pending.frame.binding) pending = null;
                    if (pending && (frame.ack >= pending.count ||
                        (pending.recoverAfter !== undefined && request.serial > pending.recoverAfter))) {
                        if (pending.policy) {
                            var row = frame.rows.find(function (item) { return item.id === pending.rowId; });
                            if (!row || row.enabled) settlePolicy(pending);
                        } else pending = null;
                    }
                    render();
                }).catch(function () {}).then(function () {
                    if (reading !== request) return;
                    reading = null;
                    if (pending && !pending.settling && pending.recoverAfter === request.serial) poll();
                });
            }
            return {poll:poll, render:render};
        }
    };
})();

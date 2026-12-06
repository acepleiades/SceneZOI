(function () {
    'use strict';
    window.SceneZOIPanelActions = {
        create: function (options) {
            var container = options.container, frame = null, reading = null;
            var pending = null, rendered = null, buttons = [];
            var counter = Date.now() * 1000;

            function current(frame, state) {
                return frame && state.active && state.token && frame.client === state.client &&
                    frame.sequence === state.sequence && frame.revision === state.revision &&
                    frame.token === state.token && frame.generation === state.generation;
            }
            function click(ticket) {
                var state = options.state();
                if (!current(frame, state) || !state.interactive || pending) return;
                if (!frame.rows.some(function (row) { return row.ticket === ticket && row.enabled; })) return;
                counter = Math.max(counter + 1, frame.ack + 1);
                var request = {count:counter, frame:frame};
                pending = request;
                render();
                var packet = ['SZ2', state.client, state.sequence, 'panel_action', request.count, state.revision,
                    state.token, ticket, frame.binding].join('|');
                options.write('panel_action', packet).catch(function () {
                    if (pending === request) { pending = null; render(); }
                });
                setTimeout(function () {
                    if (pending === request) { pending = null; render(); }
                }, 4000);
            }
            function render() {
                var state = options.state();
                var rows = current(frame, state) && state.playing ? frame.rows : [];
                if (pending && !current(pending.frame, state)) pending = null;
                var signature = rows.length ? frame.payload : '';
                var layoutChanged = rendered !== signature;
                if (layoutChanged) {
                    var focused = document.activeElement;
                    var retained = focused && focused.getAttribute('data-panel-action');
                    container.textContent = '';
                    buttons = rows.map(function (row) {
                        var button = document.createElement('button');
                        button.type = 'button';
                        button.textContent = row.label;
                        button.setAttribute('data-panel-action', String(row.id));
                        if (typeof row.pressed === 'boolean') button.setAttribute('aria-pressed', String(row.pressed));
                        button.addEventListener('click', function () { click(row.ticket); });
                        container.appendChild(button);
                        return button;
                    });
                    rendered = signature;
                    buttons.forEach(function (button, index) {
                        if (button.getAttribute('data-panel-action') === retained && state.interactive &&
                            rows[index].enabled && !pending) button.focus();
                    });
                }
                var display = buttons.length === 0 ? 'none' : 'flex';
                if (container.style.display !== display) {
                    container.style.display = display;
                    layoutChanged = true;
                }
                buttons.forEach(function (button, index) {
                    button.disabled = !state.interactive || !!pending || !rows[index].enabled;
                });
                if (layoutChanged && options.changed) options.changed();
            }
            function decode(packet, generation) {
                if (typeof packet !== 'string') return null;
                var fields = packet.split('|');
                if (fields.length !== 8 || fields[0] !== 'SZ2' || !/^(?:[0-9a-f]{2})+$/i.test(fields[7])) return null;
                var ack = Number(fields[5]), binding = Number(fields[6]);
                if (!Number.isSafeInteger(ack) || ack < 0 || !Number.isSafeInteger(binding) || binding < 0) return null;
                var rows = JSON.parse(decodeURIComponent(fields[7].replace(/../g, function (pair) { return '%' + pair; })));
                if (!Array.isArray(rows) || rows.length > 8 || rows.some(function (row) {
                    return !row || !Number.isSafeInteger(row.id) || !Number.isSafeInteger(row.ticket) ||
                        typeof row.label !== 'string' || typeof row.enabled !== 'boolean';
                })) return null;
                return {client:fields[1], sequence:Number(fields[2]), revision:Number(fields[3]), token:fields[4],
                    ack:ack, binding:binding, rows:rows, payload:fields[7], generation:generation};
            }
            function poll() {
                render();
                var state = options.state();
                var now = Date.now();
                if (!state.active || !state.token || reading && now - reading.started < 2000 &&
                    reading.generation === state.generation) return;
                var request = {started:now, generation:state.generation};
                reading = request;
                options.cfg('uimod.cfg_load', 'panel_actions_state').then(function (data) {
                    if (reading !== request) return;
                    var value = data && data.value !== undefined ? data.value : data;
                    var next = decode(value, state.generation);
                    if (!current(next, options.state())) return;
                    if (frame && current(frame, options.state()) && (frame.binding > next.binding ||
                        (frame.binding === next.binding && frame.ack > next.ack))) return;
                    frame = next;
                    if (pending && (frame.ack >= pending.count || frame.binding !== pending.frame.binding)) pending = null;
                    render();
                }).catch(function () {}).then(function () { if (reading === request) reading = null; });
            }
            return {poll:poll, render:render};
        }
    };
})();

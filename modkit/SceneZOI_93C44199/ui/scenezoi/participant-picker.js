// Local draft only. The host validates and owns the request and controls the pause.
(function () {
    'use strict';
    var current = null;
    var categories = ['all', 'household', 'business', 'love', 'family', 'friendship'];
    var colors = {all:'#76b9ec', household:'#5babf2', business:'#e99b54', love:'#f34c87', family:'#34b28c', friendship:'#608fe9'};
    var paths = {
        all:'M2 2h9v9H2z M13 2h9v9h-9z M2 13h9v9H2z M13 13h9v9h-9z',
        household:'M1 11L12 2l11 9-2 2-2-2v10h-5v-6h-4v6H5V11l-2 2z',
        business:'M2 7h20v6H2z M2 14h20v7H2z M8 3h8v3h-2V5h-4v1H8z',
        love:'M12 21C-7 9 6 -1 12 7C18 -1 31 9 12 21Z',
        family:'M6 2a4 5 0 1 0 .01 0M6 13a2.5 2.5 0 1 0 .01 0 M17 6a4 5 0 1 0 .01 0 M17 17a2.5 2.5 0 1 0 .01 0',
        friendship:'M7 3a4 4 0 1 0 .01 0 M17 3a4 4 0 1 0 .01 0 M1 20v-3a5.5 5.5 0 0 1 11 0 5.5 5.5 0 0 1 11 0v3Z',
        profile:'M2 3h20v18H2z M8 6a3 3 0 1 0 .01 0 M4 17h8a4 4 0 0 0-8 0 M13 8h7v2h-7z M13 13h7v2h-7z',
        locked:'M5 10h14v11H5z M7 10V7a5 5 0 0 1 10 0v3h-3V7a2 2 0 0 0-4 0v3z',
        check:'M2 13l3-3 5 5L20 5l3 3-13 13z',
        person:'M12 3a5 5 0 1 0 .01 0 M2 23v-1c0-11 20-11 20 0v1Z'
    };
    function icon(parent, symbol, fill) {
        var ns = 'http://www.w3.org/2000/svg';
        var svg = document.createElementNS(ns, 'svg'), path = document.createElementNS(ns, 'path');
        svg.setAttribute('viewBox', '0 0 24 24');
        svg.setAttribute('aria-hidden', 'true');
        path.setAttribute('d', paths[symbol]);
        path.setAttribute('fill', fill || '#ffffff');
        path.setAttribute('fill-rule', 'evenodd');
        svg.appendChild(path);
        parent.appendChild(svg);
    }
    function node(parent, tag, style, content) {
        var el = document.createElement(tag);
        if (style.charAt(0) === '#') el.id = 'scene-picker' + style.slice(1);
        else el.className = style;
        if (content !== undefined) el.textContent = content;
        parent.appendChild(el);
        return el;
    }
    function description(el, label) {
        el.title = label;
        el.setAttribute('aria-label', label);
    }
    function control(parent, style, label, action, caption) {
        var el = node(parent, 'button', style, caption);
        el.type = 'button';
        el.pickerAction = action;
        description(el, label);
        return el;
    }
    function pressed(el, yes) { el.setAttribute('aria-pressed', yes ? 'true' : 'false'); }
    function disable(el, yes) { el.setAttribute('aria-disabled', yes ? 'true' : 'false'); }
    function portrait(parent, person) {
        var face = node(parent, 'div', 'pick-face');
        face.style.backgroundColor = '#698296';
        icon(face, 'person', '#e6f2ff');
        setImage(face, person.portrait_url);
    }
    function setImage(face, url) {
        // Replace only the image inside the existing face. Moving the face
        // after the badge changes their paint order when a texture arrives.
        var old = face.querySelector('.pick-image');
        if (old) face.removeChild(old);
        // No remote image downloads or inline SVG from player data.
        if (typeof url !== 'string' || !/^(?:coui:\/\/|data:image\/(?:png|jpeg|webp|bmp);base64,)/i.test(url)) return;
        var image = node(face, 'img', 'pick-image');
        image.alt = '';
        image.onerror = function () { image.style.display = 'none'; };
        image.src = url;
    }
    function has(person, category) {
        return category === 'all' || (category === 'household' && person.household) ||
            (Array.isArray(person.categories) && person.categories.indexOf(category) >= 0);
    }

    // Candidate IDs are the entire domain, regardless of extra presentation data.
    // Named roles keep their original indices. Roster selection alone compacts.
    function draft(model) {
        var owner = model.viewer_id, ids = model.candidate_ids, people = Object.create(null);
        if (!Array.isArray(ids) || !Array.isArray(model.people) || !owner) return null;
        model.people.forEach(function (p) { people[p.id] = p; });
        var allowed = new Set(ids), disabled = model.disabled || {};
        if (ids.length !== allowed.size || ids.some(function (id) { return !people[id]; })) return null;
        var self = people[owner] || {id:owner};
        var roles = model.mode === 'roles', slots = roles ? model.slots : null;
        if (roles && (!Array.isArray(slots) || !slots.length)) return null;
        var required = !roles && model.self === 'required';
        var picks = roles ? slots.map(function (s) { return s.locked_id || null; }) : (model.initial_ids || []).slice();
        if (required && picks[0] !== owner) picks.unshift(owner);
        var min = roles ? slots.length : Math.max(model.min || 1, model.solo_enabled === false ? 2 : 1);
        var max = roles ? slots.length : model.max;
        var pools = roles && slots.map(function (slot) {
            return new Set((slot.candidate_ids || ids).filter(function (id) { return allowed.has(id) && !disabled[id]; }));
        });
        var active = picks.indexOf(null), cache = Object.create(null);
        function list() { return picks.filter(Boolean); }
        function valid() {
            var selected = list();
            return selected.length <= max && new Set(selected).size === selected.length &&
                (!required || picks[0] === owner) && (roles || model.self !== 'excluded' || picks.indexOf(owner) < 0) &&
                picks.every(function (id, i) {
                    if (roles && slots[i].locked_id && slots[i].locked_id !== id) return false;
                    return !id || (allowed.has(id) && !disabled[id] && (!roles || pools[i].has(id)));
                });
        }
        if (!valid()) return null;

        // Keep at least one distinct assignment for the other vacant slots.
        function fits(id) {
            if (!pools[active].has(id)) return false;
            var used = new Set(picks), assigned = Object.create(null);
            used.add(id);
            function match(slot, visited) {
                return ids.some(function (other) {
                    if (used.has(other) || visited.has(other) || !pools[slot].has(other)) return false;
                    visited.add(other);
                    if (assigned[other] !== undefined && !match(assigned[other], visited)) return false;
                    assigned[other] = slot;
                    return true;
                });
            }
            return picks.every(function (chosen, i) { return chosen || active === i || match(i, new Set()); });
        }
        function reason(id) {
            if (!allowed.has(id) || (!roles && id === owner && model.self === 'excluded')) return t('Unavailable');
            if (disabled[id]) return disabled[id];
            var n = picks.indexOf(id);
            if (n >= 0) return ((required && id === owner) || (roles && slots[n].locked_id)) ? t('Required') : '';
            if (roles && active >= 0) {
                if (cache[id] === undefined) cache[id] = fits(id);
                return cache[id] ? '' : t('Unavailable for this role');
            }
            return picks.length >= max ? t('All places filled') : '';
        }
        function selectSlot(i) { active = i; cache = Object.create(null); }
        function toggle(id) {
            if (reason(id)) return false;
            var n = picks.indexOf(id);
            if (!roles) {
                if (n >= 0) picks.splice(n, 1);
                else picks.push(id);
            } else if (n >= 0) {
                picks[n] = null;
                selectSlot(n);
            } else {
                picks[active] = id;
                selectSlot(picks.indexOf(null));
            }
            return true;
        }
        return {
            self:self, people:people, ids:ids, min:min, max:max, slots:slots, picks:picks, list:list, reason:reason,
            active:function () { return roles && slots[active]; },
            selectSlot:selectSlot, toggle:toggle, complete:function () { return valid() && list().length >= min; }
        };
    }

    function t(value, args) { return window.SceneZOILocalization.text(value, args); }
    function categoryName(key) {
        return t({all:'All', household:'Household', business:'Business', love:'Love', family:'Family', friendship:'Friendship'}[key]);
    }
    function meter(parent, m, index) {
        var kind = m.kind, label = m.label || (m.tier === 4 ? '…' : categoryName(kind));
        var row = node(parent, 'div', 'pick-meter'), symbol = node(row, 'span', 'pick-meter-symbol');
        symbol.style.backgroundColor = colors[kind];
        icon(symbol, kind);
        row.style.top = (41 + index * 29) + 'px';
        node(row, 'span', 'pick-line', label);
        row.title = label;
        if (typeof m.value !== 'number' || !isFinite(m.value)) return;
        var value = Math.max(-1, Math.min(1, m.value));
        var gauge = node(row, 'div', 'pick-gauge'), fill = node(gauge, 'span', 'pick-value');
        fill.style.left = (50 + Math.min(0, value) * 50) + '%';
        fill.style.width = (Math.abs(value) * 50) + '%';
        fill.style.backgroundColor = colors[kind];
        node(gauge, 'span', 'pick-mid');
    }

    function show(model, state, callback) {
        var root = node(document.body, 'div', '#'), panel = node(root, 'div', '#-panel');
        var header = node(panel, 'div', '#-header'), title = node(header, 'div', '#-title', model.title || t('Choose Zois'));
        var count = control(header, '#-count', t('Review selection'), function () { review = !review; render(true); });
        var review = false, category = 'all', picks = state.picks, owner = state.self.id;
        var cells = [], rendered = Object.create(null), tabs = {}, rowHeight = 158, cellWidth = 194;
        var offset = 0, limit = 0, columns, frame, travel, press, drag, suppressClick = false;
        function finish(result) {
            if (!current || current.root !== root) return;
            close();
            callback(result);
        }
        function setHelp(message) {
            help.textContent = message;
            help.title = message;
        }
        var profileButton = null;
        function resumeProfile(failed) {
            if (!profileButton) return;
            if (failed) setHelp(t('Unavailable'));
            focus(profileButton.parentNode && profileButton.parentNode.parentNode === list ? profileButton : count);
            profileButton = null;
        }
        function cancel() { finish({action:'cancel'}); }
        function confirm() {
            if (state.complete()) finish({action:'confirm',participants:state.list()});
        }
        function browse(key) { category = key; review = false; render(true); }
        function choose(id) {
            if (!state.toggle(id)) { setHelp(state.reason(id)); return; }
            render(false);
        }
        panel.setAttribute('role', 'dialog');
        panel.setAttribute('aria-modal', 'true');
        panel.setAttribute('aria-labelledby', title.id);
        title.title = title.textContent;
        control(header, '#-close', t('Cancel'), cancel, '×');
        var viewer = node(panel, 'div', '#-viewer');
        node(viewer, 'span', 'pick-line', state.self.name || '');
        var subtitle = node(viewer, 'span', 'pick-line pick-secondary');
        var self = control(panel, '#-self', state.self.name || owner, function () { choose(owner); });
        var filters = node(panel, 'div', '#-tabs');
        categories.forEach(function (key) {
            var button = tabs[key] = control(filters, 'pick-tab', categoryName(key), function () { browse(key); });
            button.setAttribute('data-category', key);
            icon(button, key);
        });
        var list = node(panel, 'div', '#-list'), rail = node(panel, 'div', '#-rail'), thumb = node(rail, 'div', '#-thumb');
        var footer = node(panel, 'div', '#-footer'), help = node(footer, 'div', '#-help');
        var accept = control(footer, '#-confirm', '', confirm);
        help.setAttribute('role', 'status');

        function renderViewer() {
            var index = picks.indexOf(owner), why = state.reason(owner);
            self.textContent = '';
            portrait(self, state.self);
            var badge = node(self, 'span', 'pick-self-mark', index === -1 ? '+' : String(index + 1));
            if (why && index < 0) { badge.textContent = ''; icon(badge, 'locked', '#182a3b'); }
            disable(self, !!why);
            pressed(self, index >= 0);
            description(self, [state.self.name || owner, why].filter(Boolean).join(' · '));
            var slot = state.active();
            subtitle.textContent = review ? t('Review selection') : slot ? slot.label || slot.role : why;
            subtitle.title = subtitle.textContent;
        }
        function createCard(index) {
            var id = cells[index];
            if (!id) {
                var slot = state.slots[index], name = (index + 1) + ' · ' + (slot.label || slot.role);
                return control(list, 'pick-card pick-vacant', name, function () {
                    state.selectSlot(index); browse('all');
                }, name);
            }
            var p = state.people[id], n = picks.indexOf(id), selected = n >= 0, why = state.reason(id);
            var card = node(list, 'div', 'pick-card' + (selected ? ' pick-card-selected' : why ? ' pick-card-disabled' : ''));
            var info = [p.name || p.id, p.role_label, p.relationship, why].filter(Boolean).join(' · ');
            var button = control(card, 'pick-select', info, function () { choose(id); });
            button.style.textAlign = 'left';
            button.setAttribute('data-zoi', id);
            pressed(button, selected);
            disable(button, !!why);
            node(button, 'div', 'pick-name pick-line', p.name || id);
            if (p.relationship) {
                var titles = node(button, 'div', 'pick-relationship pick-line');
                if (p.role_label) node(titles, 'span', 'pick-role', p.role_label);
                node(titles, 'span', '', p.relationship);
            }
            portrait(button, p);
            if (has(p, 'household')) icon(node(button, 'span', 'pick-badge'), 'household');
            if (Array.isArray(p.meters)) {
                p.meters.filter(function (m) { return categories.indexOf(m.kind) > 0; })
                    .slice(0, 3).forEach(function (m, i) { meter(button, m, i); });
            }
            if (selected) node(button, 'span', 'pick-check', String(n + 1));
            else if (!why) icon(node(button, 'span', 'pick-check pick-pulse'), 'check');
            var slotLabel = selected && state.slots && (state.slots[n].label || state.slots[n].role);
            if (why || slotLabel) node(button, 'div', 'pick-reason pick-line', [slotLabel, why].filter(Boolean).join(' · '));
            if (model.profiles && owner !== id) {
                var profile = control(card, 'pick-profile', t('View profile') + ' · ' + p.name, function () {
                    profileButton = profile;
                    callback({action:'profile', target_id:id});
                });
                icon(profile, 'profile');
            }
            return card;
        }

        // Paint the visible rows and a single buffer row each side. Scrolling
        // and switching categories use only this draft, never the simulation.
        function scrollTo(position) {
            offset = Math.max(0, Math.min(limit, position));
            thumb.style.top = (limit ? offset / limit * travel : 0) + 'px';
            var start = Math.max(0, Math.floor(offset / rowHeight) - 1) * columns;
            var end = Math.min(cells.length, (Math.ceil((offset + frame) / rowHeight) + 1) * columns);
            Object.keys(rendered).forEach(function (i) {
                if (+i < start || +i >= end) { list.removeChild(rendered[i]); delete rendered[i]; }
            });
            for (var i = start; i < end; i++) {
                var card = rendered[i] || (rendered[i] = createCard(i));
                card.style.top = (4 + Math.floor(i / columns) * rowHeight - offset) + 'px';
                card.style.left = (4 + (i % columns) * cellWidth) + 'px';
            }
        }
        function matches(id) {
            if (id === owner || !has(state.people[id], category)) return false;
            var slot = state.active();
            return !slot || !slot.candidate_ids || slot.candidate_ids.indexOf(id) >= 0 || picks.indexOf(id) >= 0;
        }
        function render(reset) {
            var selected = state.list(), complete = state.complete();
            var focused = document.activeElement;
            var focusId = focused && focused.getAttribute && focused.getAttribute('data-zoi');
            renderViewer();
            count.textContent = selected.length + ' / ' + state.max;
            pressed(count, review);
            categories.forEach(function (key) {
                var active = !review && key === category;
                pressed(tabs[key], active);
                tabs[key].style.backgroundColor = active ? colors[key] : '';
            });
            accept.textContent = model.confirm || (model.debug ?
                t(selected.length === 1 && state.min === 1 ? 'Start Solo' : 'Start SceneZOI') : t('Choose'));
            description(accept, accept.textContent);
            disable(accept, !complete);
            var hint = '';
            if (!complete) hint = state.min > 1 ? t('Select at least {min} Zois.', {min:state.min}) : t('Choose a Zoi');
            else if (model.debug && picks.indexOf(owner) < 0) hint = t('Background session');
            if (state.active()) hint = state.active().label || state.active().role;
            setHelp(hint);
            list.textContent = '';
            rendered = Object.create(null);
            cells = review ? picks.slice() : state.ids.filter(matches);
            if (!cells.length) {
                var empty = node(list, 'div', 'pick-empty');
                var filtered = category !== 'all';
                node(empty, 'span', '', review ? t('No Zois selected.') :
                    filtered ? t('No Zois in this category.') : t('No Zois available.'));
                if (review || filtered) control(empty, 'pick-show-all', t('Show all'), function () { browse('all'); }, t('Show all'));
            }
            var total = Math.ceil(cells.length / columns) * rowHeight;
            limit = Math.max(0, total - frame);
            rail.style.display = limit ? 'flex' : 'none';
            var bar = limit ? Math.max(30, frame * frame / total) : 0;
            thumb.style.height = bar + 'px';
            travel = frame - bar;
            scrollTo(reset ? 0 : offset);
            if (focusId) {
                var replacement = rendered[cells.indexOf(focusId)];
                focus(replacement ? replacement.firstChild : count);
            }
        }
        function layout() {
            var width = window.innerWidth || 1920, height = window.innerHeight || 1080;
            columns = width >= 444 ? 2 : 1;
            var panelWidth = columns * cellWidth + 24;
            var panelHeight = Math.min(630, height - 24);
            panel.style.width = panelWidth + 'px';
            panel.style.height = panelHeight + 'px';
            panel.style.right = '16px';
            panel.style.bottom = Math.min(70, height - panelHeight - 8) + 'px';
            self.style.left = (panelWidth / 2 - 28) + 'px';
            viewer.style.display = columns === 1 ? 'none' : 'flex';
            filters.style.top = columns === 1 ? '129px' : '99px';
            var rowTop = columns === 1 ? 158 : 130;
            frame = panelHeight - rowTop - 62;
            list.style.width = (columns * cellWidth) + 'px';
            list.style.top = rail.style.top = rowTop + 'px';
            list.style.height = rail.style.height = frame + 'px';
            render(false);
        }
        function refreshPortrait(id, url) {
            var p = state.people[id];
            if (!p || !url || p.portrait_url === url) return;
            p.portrait_url = url;
            if (id === owner) setImage(self.querySelector('.pick-face'), url);
            var card = rendered[cells.indexOf(id)];
            if (card) setImage(card.firstChild.querySelector('.pick-face'), url);
        }


        function visibleIds() {
            var ids = state.people[owner] ? [owner] : [];
            var start = Math.floor(offset / rowHeight) * columns;
            var end = Math.min(cells.length, Math.ceil((offset + frame) / rowHeight) * columns);
            for (var i = start; i < end; i++) {
                if (cells[i] && cells[i] !== owner) ids.push(cells[i]);
            }
            return ids;
        }
        function focus(button) {
            if (button && typeof button.focus === 'function') button.focus();
        }
        function buttonOf(target) {
            while (target && target !== root && !target.pickerAction) target = target.parentNode;
            return target && target.pickerAction ? target : null;
        }
        function consume(e) { e.preventDefault(); e.stopPropagation(); }
        // cohtml can omit click. Commit on matching mouseup and ignore the
        // native click for this gesture, just as the window scaffold does.
        root.addEventListener('mousedown', function (e) {
            press = null;
            if (e.button && e.button !== 0) return;
            if (limit && (e.target === rail || e.target === thumb)) {
                if (e.target === rail) {
                    var y = e.clientY - rail.getBoundingClientRect().top;
                    scrollTo(offset + (y < offset / limit * travel ? -frame : frame));
                }
                drag = {y:e.clientY, offset:offset};
                consume(e);
            } else press = buttonOf(e.target);
        }, true);
        root.addEventListener('mousemove', function (e) {
            if (drag && travel > 0) scrollTo(drag.offset + (e.clientY - drag.y) * limit / travel);
        });
        root.addEventListener('mouseup', function (e) {
            var button = buttonOf(e.target), previous = press;
            press = drag = null;
            if (!button || previous !== button || e.button) return;
            consume(e);
            suppressClick = true;
            setTimeout(function () { suppressClick = false; }, 0);
            button.pickerAction();
        }, true);
        root.addEventListener('click', function (e) {
            var button = buttonOf(e.target);
            consume(e);
            if (!suppressClick && button) button.pickerAction();
        }, true);
        root.addEventListener('wheel', function (e) {
            consume(e);
            scrollTo(offset + (e.deltaY > 0 ? 1 : -1) * rowHeight / 2);
        }, {passive:false});
        function keydown(e) {
            if (!current || current.root !== root || root.style.visibility === 'hidden') return;
            var key = e.key, button = buttonOf(document.activeElement);
            if (key === 'Escape' || e.keyCode === 27) {
                consume(e);
                if (!review) cancel();
                else { review = false; render(true); focus(count); }
            } else if (key === 'Tab') {
                consume(e);
                var buttons = Array.prototype.filter.call(root.querySelectorAll('button'), function (item) {
                    var card = item.parentNode === list ? item : item.parentNode;
                    if (!card || card.parentNode !== list || !card.style.top) return true;
                    var top = parseInt(card.style.top, 10);
                    return top >= 0 && top + 150 <= frame;
                });
                var pos = buttons.indexOf(button);
                focus(buttons[(pos + (e.shiftKey ? -1 : 1) + buttons.length) % buttons.length]);
            } else if (key === 'Enter' || key === ' ') {
                consume(e);
                if (button && !e.repeat) button.pickerAction();
            } else if (key === 'PageDown' || key === 'PageUp') {
                consume(e);
                scrollTo(offset + (key === 'PageDown' ? 1 : -1) * rowHeight * Math.max(1, Math.floor(frame / rowHeight)));
                focus(count);
            }
        }
        function dispose() {
            window.removeEventListener('resize', layout);
            document.removeEventListener('keydown', keydown, true);
            if (root.parentNode) root.parentNode.removeChild(root);
        }
        current = {root:root, dispose:dispose, portrait:refreshPortrait, visibleIds:visibleIds, resumeProfile:resumeProfile};
        window.addEventListener('resize', layout);
        document.addEventListener('keydown', keydown, true);
        layout();
        focus(count);
    }
    function close() {
        if (current) current.dispose();
        current = null;
    }
    window.SceneZOIPicker = {
        open:function (model, callback) {
            if (current || !model || typeof callback !== 'function') return false;
            try {
                var state = draft(model);
                if (!state) return false;
                show(model, state, callback);
                return true;
            } catch (e) {
                close();
                var partial = document.getElementById('scene-picker');
                if (partial) partial.parentNode.removeChild(partial);
                console.error('SceneZOI picker could not open', e);
                return false;
            }
        },
        isOpen:function () { return !!current; },
        close:close,
        resumeProfile:function (failed) { if (current) current.resumeProfile(failed); },
        portrait:function (id, url) { if (current) current.portrait(id, url); },
        visibleIds:function () { return current ? current.visibleIds() : []; }
    };
})();

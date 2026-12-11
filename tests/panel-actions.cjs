const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const base = 'modkit/SceneZOI_93C44199/ui/scenezoi/';
const timers = [];
const paints = [];
const context = {window: {requestAnimationFrame(callback) { paints.push(callback); }},
    setTimeout(callback, delay) { timers.push({callback, delay}); }};
vm.runInNewContext(fs.readFileSync(base + 'panel-actions.js', 'utf8'), context);

function element() {
    return {
        attributes: {}, children: [], style: {},
        getAttribute(name) { return this.attributes[name]; },
        setAttribute(name, value) { this.attributes[name] = value; },
        removeAttribute(name) { delete this.attributes[name]; },
        addEventListener(name, callback) { this[name] = callback; },
        focus() { document.activeElement = this; },
        set textContent(value) { this.text = value; this.children = []; },
        get textContent() { return this.text; },
        appendChild(child) { this.children.push(child); },
    };
}
const document = {activeElement: null, createElement: element, createElementNS: element};
context.document = document;
const container = element();
const bottom = element();
const state = {active: true, playing: true, interactive: true, client: 'ui.1', sequence: 6,
    token: 'scene.1', revision: 4, generation: 1};
const requests = [];
let response;
let nextWrite;
let layoutChanges = 0;
let reads = 0;
function frame(rows, ack = 0, overrides = {}) {
    const s = {...state, binding: 0, ...overrides};
    return ['SZ2', s.client, s.sequence, s.revision, s.token, ack, s.binding,
        Buffer.from(JSON.stringify(rows), 'utf8').toString('hex')].join('|');
}
const action = {id: 1, ticket: 4, label: '<Protection> 🎵', pressed: false, enabled: true};
const panel = context.window.SceneZOIPanelActions.create({
    container,
    bottomContainer: bottom,
    state: () => ({...state}),
    changed() { layoutChanges++; },
    cfg(command, key) {
        assert.equal(command, 'uimod.cfg_load');
        assert.equal(key, 'panel_actions_state');
        reads++;
        return Promise.resolve(response);
    },
    write(key, packet) {
        assert.equal(key, 'panel_action');
        requests.push(packet.split('|'));
        const result = nextWrite;
        nextWrite = undefined;
        return Promise.resolve(result);
    },
});
async function settle() {
    for (let i = 0; i < 8; i++) await Promise.resolve();
}
async function poll() {
    panel.poll();
    await settle();
}
function deferred() {
    let resolve, reject;
    const promise = new Promise((resolved, rejected) => { resolve = resolved; reject = rejected; });
    return {promise, resolve, reject};
}
async function verify() {
    response = {value: frame([action], 0, {token: 'other.scene'})};
    await poll();
    assert.equal(container.style.display, 'none', 'A different session cannot populate the action tray');
    response = {value: frame([action])};
    await poll();
    const button = container.children[0];
    assert.equal(button.textContent, action.label, 'Labels are treated as plain text');
    assert.equal(button.getAttribute('aria-pressed'), 'false');
    state.interactive = false;
    panel.render();
    assert(button.disabled);
    button.click();
    assert.equal(requests.length, 0, 'Blocked or compact panels cannot send a click');
    state.interactive = true;
    panel.render();
    button.click();
    button.click();
    assert.equal(requests.length, 1, 'A second click waits until the first is acknowledged');
    assert(button.disabled);
    const request = requests[0];
    assert.deepEqual(request.slice(0, 4), ['SZ2', 'ui.1', '6', 'panel_action']);
    assert.deepEqual(request.slice(5), ['4', 'scene.1', '4', '0']);
    response = {value: frame([{...action, ticket: 7, pressed: true}], Number(request[4]))};
    await poll();
    assert.equal(container.children[0].getAttribute('aria-pressed'), 'true');
    assert(!container.children[0].disabled);
    state.revision++;
    panel.render();
    assert.equal(container.style.display, 'none', 'A node change drops old actions immediately');
    state.generation++;
    state.token = 'scene.2';
    await poll();
    assert.equal(container.style.display, 'none', 'The previous session frame cannot resurrect its controls');
    response = {value: frame([{...action, id: 3, ticket: 8, enabled: false}])};
    await poll();
    assert(container.children[0].disabled);
    const guarded = {dock:'bottom', show_state:true, enabled:true, group:101, group_label:'Test <Zoi>'};
    const barrier = {...guarded, id:101, ticket:102, icon:'wardrobe.badge', control_style:'icon_toggle', group_layout:'adaptive', glyph:{path:'M2 2L30 3L2 32Z',rotation:-27}, label:'Barrier protection', pressed:true};
    const auto = {...guarded, id:103, ticket:104, label:'AUTO', control_style:'dial', pressed:false};
    const generic = {...action, dock:'bottom', show_state:true};
    response = {value: frame([generic])};
    await poll();
    assert.equal(bottom.getAttribute('data-panel-layout'), 'default', 'A generic action uses the regular bottom dock');
    response = {value: frame([barrier, auto])};
    await poll();
    assert.equal(container.style.display, 'none');
    assert.equal(bottom.style.display, 'flex');
    assert.equal(bottom.getAttribute('data-panel-layout'), 'solo');
    const one = bottom.children[0];
    assert.equal(one.getAttribute('data-panel-group'), 'adaptive');
    assert.equal(one.children.length, 2, 'One participant needs no name header');
    assert.equal(one.children[0].getAttribute('aria-label'), 'Barrier protection — Test <Zoi>');
    assert.equal(one.children[0].getAttribute('data-panel-icon'), 'wardrobe.badge');
    const silhouette = one.children[0].children[0].children[0];
    assert.equal(silhouette.children.length, 1, 'The pack supplies a single rotated path');
    const approvedIcon = silhouette.children[0].getAttribute('d');
    assert.match(silhouette.children[0].getAttribute('transform'), /^rotate\(-27 24 18\)$/);
    assert.equal(one.children[0].children[1].textContent, 'ON');
    assert.equal(one.children[1].getAttribute('data-panel-dial'), 'true');
    assert.equal(one.children[1].children[0].textContent, 'AUTO');
    assert.equal(one.children[1].getAttribute('aria-pressed'), 'false');
    assert.equal(one.children[1].children[1].className, 'addon-action-dial');
    assert.equal(one.children[1].children[1].children[0].className, 'addon-action-dial-thumb');
    const ungrouped = {...action, id:3, ticket:8, enabled:true};
    const second = {...barrier, glyph:undefined, id:201, ticket:202, group:201, group_label:'Partner', pressed:false};
    const secondAuto = {...auto, id:203, ticket:204, group:201, group_label:'Partner', pressed:true};
    response = {value: frame([ungrouped, barrier, auto, second, secondAuto])};
    await poll();
    assert.equal(container.style.display, 'flex', 'Legacy controls coexist with the bottom dock');
    assert.equal(bottom.getAttribute('data-panel-layout'), 'full');
    assert.equal(bottom.children.length, 2);
    assert.equal(bottom.children[0].children[0].textContent, 'Test <Zoi>', 'Group captions are plain text');
    assert.equal(bottom.children[1].children[0].textContent, 'Partner');
    assert.equal(bottom.children[1].children[1].children[0].children[0].children[0].getAttribute('d'), approvedIcon,
      'Both participants use the same registered artwork');
    assert.equal(bottom.children[1].children[1].children[1].textContent, 'OFF');
    assert.equal(bottom.children[1].children[2].getAttribute('data-panel-dial'), 'true');
    assert.equal(bottom.children[1].children[2].getAttribute('aria-pressed'), 'true');
    bottom.scrollTop = 48;
    bottom.children[1].children[1].click();
    const secondRequest = requests.at(-1);
    assert.deepEqual(secondRequest.slice(5), [String(state.revision), state.token, '202', '0']);
    response = {value: frame([barrier, auto, {...second, ticket:205, pressed:true}, secondAuto], Number(secondRequest[4]))};
    await poll();
    assert.equal(bottom.scrollTop, 48, 'Acknowledging the toggle preserves the dock scroll position');
    assert.equal(bottom.children[1].children[1].children[1].textContent, 'ON');
    state.keepBottom = true;
    state.playing = false;
    state.revision++;
    panel.render();
    assert.equal(bottom.style.display, 'flex', 'The same session keeps its bottom dock during preparation');
    assert.equal(bottom.getAttribute('data-panel-layout'), 'full');
    assert.equal(bottom.children[1].children[1].disabled, true);
    const countBeforePrepare = requests.length;
    bottom.children[1].children[1].click();
    assert.equal(requests.length, countBeforePrepare, 'The prior revision cannot send a click during preparation');
    state.playing = true;
    const beforeSwitch = layoutChanges;
    state.generation++;
    state.token = 'other.focus';
    await poll();
    assert.equal(bottom.style.display, 'none', 'Other sessions do not inherit the toggle groups');
    assert.equal(layoutChanges, beforeSwitch + 1);
    response = {value: frame([barrier, auto])};
    await poll();
    assert.equal(bottom.style.display, 'flex');
    assert.equal(bottom.getAttribute('data-panel-layout'), 'solo', 'A fresh single-wearer session uses standalone controls');
    const star = {path:'M24 0L30 12H46L33 21L38 36L24 26L10 36L15 21L2 12H18Z'};
    const badge = {...barrier, group_layout:undefined, icon:'dance_badge.star', glyph:star, control_style:'icon_toggle'};
    const dial = {...auto, control_style:'dial'};
    response = {value: frame([badge, dial])};
    await poll();
    assert.equal(bottom.getAttribute('data-panel-layout'), 'default', 'Artwork alone cannot choose a layout');
    assert.equal(bottom.children[0].children[1].getAttribute('data-panel-dial'), 'true');
    badge.group_layout = 'adaptive';
    response = {value: frame([badge, dial, {...badge, glyph:undefined, id:201, ticket:202, group:201}])};
    await poll();
    assert.equal(bottom.getAttribute('data-panel-layout'), 'full');
    const secondBadge = bottom.children[1].children[1];
    assert.equal(secondBadge.children[0].children[0].children[0].getAttribute('d'),star.path);
    const beforeHide = layoutChanges;
    state.keepBottom = false;
    state.playing = false;
    panel.render();
    assert.equal(container.style.display, 'none', 'Exit and preparation hide the action tray');
    assert.equal(bottom.style.display, 'none');
    assert.equal(layoutChanges, beforeHide + 1, 'Removing the dock immediately releases its external input bounds');
    const html = fs.readFileSync(base + 'index.html', 'utf8');
    const app = fs.readFileSync(base + 'app.js', 'utf8');
    assert(html.includes('scene-compact > #content') && html.includes('scene-menu-hidden *'));
    const content = vm.runInNewContext(app.match(/wf\.content\.innerHTML = (.*?);\r?\n    var status/s)[1], {
        window: {SceneZOILocalization: {html: label => label}},
    });
    assert.match(content, /id="scene-navigation"[^>]*><\/div><div id="scene-footer">/);
    assert.doesNotMatch(content, /scene-addon-actions/);
    assert.match(app, /root\.insertAdjacentHTML\('beforeend', '<div id="scene-addon-actions"><\/div>'\)/);
    assert.match(html, /#scene-addon-actions\s*\{[^}]*position:\s*absolute/);
    assert.match(html, /#app-root\.scene-compact\s*>\s*#scene-addon-actions\s*\{\s*display:\s*none !important/);
    for (const id of ['scene-navigation', 'scene-addon-actions', 'scene-addon-bottom-actions']) {
        assert.match(html, new RegExp('#' + id + '\\s*\\{[^}]*overflow-y:\\s*(auto|scroll)'));
    }

    state.playing = true;
    state.generation++;
    response = {value: frame([action])};
    await poll();
    timers.length = 0;
    const readsBeforeClick = reads;
    container.children[0].click();
    const receipt = Number(requests.at(-1)[4]);
    response = {value: frame([action], receipt)};
    await settle();
    assert.equal(reads, readsBeforeClick + 1, 'A written click starts a state read without an idle poll');
    assert.equal(container.children[0].getAttribute('aria-pressed'), 'false', 'The receipt cannot announce an uncommitted toggle');
    const next = timers.find(timer => timer.delay === 25);
    assert(next, 'Follow the confirmed receipt while waiting for the add-on state');
    timers.splice(timers.indexOf(next), 1);
    response = {value: frame([{...action, ticket:9, pressed:true}], receipt)};
    next.callback();
    await settle();
    assert.equal(container.children[0].getAttribute('aria-pressed'), 'true');
    const afterToggle = reads;
    timers.find(timer => timer.delay === 25)?.callback();
    await settle();
    assert.equal(reads, afterToggle, 'Stop the extra reads after the confirmed toggle');

    state.generation++;
    const policy = {...barrier, policy_toggle:true};
    response = {value: frame([policy])};
    await poll();
    const displayedPolicy = () => bottom.children[0].children[0];
    const original = displayedPolicy();
    original.click();
    const previewRequest = requests.at(-1);
    const previewAck = Number(previewRequest[4]);
    const countAfterPreview = requests.length;
    assert.equal(displayedPolicy(), original, 'Preview updates the existing button');
    assert.equal(original.children[1].textContent, 'OFF');
    assert.equal(original.getAttribute('aria-pressed'), 'false');
    assert.equal(original.getAttribute('aria-busy'), 'true');
    assert(original.disabled, 'Immediate display does not allow a second action');

    state.keepBottom = true;
    state.playing = false;
    state.revision++;
    panel.render();
    assert.equal(displayedPolicy().children[1].textContent, 'OFF', 'Stage preparation keeps the pending preview in the same dock');
    assert(displayedPolicy().disabled, 'The retained control remains locked through stage preparation');
    state.playing = true;

    response = {value: frame([{...policy, enabled:false}], previewAck)};
    await poll();
    displayedPolicy().click();
    assert.equal(requests.length, countAfterPreview, 'A received click is still locked while the host prepares');
    assert.equal(paints.length, 0);
    const committed = {...policy, ticket:110, pressed:false};
    response = {value: frame([committed], previewAck)};
    await poll();
    assert(displayedPolicy().disabled, 'Host confirmation waits for a render opportunity');
    paints.shift()();
    displayedPolicy().click();
    assert.equal(requests.length, countAfterPreview, 'The first animation-frame callback precedes paint');
    paints.shift()();
    assert(!displayedPolicy().disabled);
    assert.equal(displayedPolicy().getAttribute('aria-busy'), undefined);
    displayedPolicy().click();
    assert.equal(requests.at(-1)[7], '110', 'The next click uses the newly committed ticket');
    assert.equal(displayedPolicy().children[1].textContent, 'ON');
    response = {value: frame([committed], Number(requests.at(-1)[4]))};
    await poll();
    assert.equal(displayedPolicy().children[1].textContent, 'OFF', 'A refused click restores the authoritative label');
    assert(displayedPolicy().disabled, 'Rollback paints before releasing the button');
    paints.shift()();
    paints.shift()();
    assert(!displayedPolicy().disabled);

    state.generation++;
    response = {value: frame([policy])};
    await poll();
    timers.length = 0;
    displayedPolicy().click();
    const delayedAck = Number(requests.at(-1)[4]);
    const preTimeoutRead = deferred();
    const postTimeoutRead = deferred();
    response = preTimeoutRead.promise;
    panel.poll();
    response = postTimeoutRead.promise;
    timers.find(timer => timer.delay === 4000).callback();
    assert.equal(displayedPolicy().children[1].textContent, 'ON', 'A timed-out prediction is restored');
    preTimeoutRead.resolve({value: frame([policy])});
    await settle();
    assert.equal(paints.length, 0, 'A reply to a pre-timeout read cannot unlock a click with no receipt');
    postTimeoutRead.resolve({value: frame([committed], delayedAck)});
    await settle();
    assert.equal(displayedPolicy().children[1].textContent, 'OFF');
    assert(displayedPolicy().disabled);
    paints.shift()();
    paints.shift()();
    assert(!displayedPolicy().disabled);

    const lostWrite = deferred();
    nextWrite = lostWrite.promise;
    displayedPolicy().click();
    const lostWriteAck = Number(requests.at(-1)[4]);
    const readAfterError = deferred();
    response = readAfterError.promise;
    lostWrite.reject(new Error('reply lost after write'));
    await settle();
    assert.equal(displayedPolicy().children[1].textContent, 'OFF', 'A failed write restores the last known state');
    assert.equal(paints.length, 0, 'A failed write reply needs authoritative reconciliation before releasing the button');
    response = {value: frame([{...policy, ticket:111}], lostWriteAck)};
    readAfterError.resolve(response);
    await settle();
    assert.equal(displayedPolicy().children[1].textContent, 'ON', 'A lost write reply does not erase a committed choice');
    assert(displayedPolicy().disabled);
    paints.shift()();
    paints.shift()();
    assert(!displayedPolicy().disabled);

    displayedPolicy().click();
    const oldFocusAck = Number(requests.at(-1)[4]);
    const oldFocusToken = state.token;
    response = {value: frame([{...committed, ticket:112}], oldFocusAck)};
    await poll();
    const abandonedPaint = paints.shift();
    const abandonedRead = deferred();
    response = abandonedRead.promise;
    panel.poll();

    state.generation++;
    state.token = 'different.wearer';
    response = {value: frame([policy])};
    await poll();
    assert.equal(displayedPolicy().children[1].textContent, 'ON', 'A pending preview never transfers to another wearer');
    displayedPolicy().click();
    const newFocusClick = requests.at(-1);
    const countNewFocus = requests.length;
    abandonedRead.resolve({value: frame([committed], oldFocusAck, {token:oldFocusToken})});
    abandonedPaint();
    paints.shift()();
    await settle();
    displayedPolicy().click();
    assert.equal(requests.length, countNewFocus, 'A previous focus read or paint cannot release the current lock');
    assert.equal(newFocusClick[6], 'different.wearer');
    response = {value: frame([committed], Number(newFocusClick[4]))};
    await poll();
    paints.shift()();
    paints.shift()();
    assert(!displayedPolicy().disabled);
    console.log('Panel actions UI passed: independent attached dock, literal labels, guarded clicks, acknowledgements and session isolation.');
}
verify().catch(error => { console.error(error); process.exitCode = 1; });

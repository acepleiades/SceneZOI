const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const base = 'modkit/SceneZOI_93C44199/ui/scenezoi/';
const context = {window: {}, setTimeout() {}};
vm.runInNewContext(fs.readFileSync(base + 'panel-actions.js', 'utf8'), context);

const document = {
    activeElement: null,
    createElement() {
        return {
            attributes: {},
            getAttribute(name) { return this.attributes[name]; },
            setAttribute(name, value) { this.attributes[name] = value; },
            addEventListener(name, callback) { this[name] = callback; },
            focus() { document.activeElement = this; },
        };
    },
};
context.document = document;
const container = {
    style: {},
    children: [],
    set textContent(value) {
        assert.equal(value, '');
        this.children = [];
    },
    appendChild(button) { this.children.push(button); },
};
const state = {active: true, playing: true, interactive: true, client: 'ui.1', sequence: 6,
    token: 'scene.1', revision: 4, generation: 1};
const requests = [];
let response;
let layoutChanges = 0;
function frame(rows, ack = 0, overrides = {}) {
    const s = {...state, binding: 0, ...overrides};
    return ['SZ2', s.client, s.sequence, s.revision, s.token, ack, s.binding,
        Buffer.from(JSON.stringify(rows), 'utf8').toString('hex')].join('|');
}
const action = {id: 1, ticket: 4, label: '<Protection> 🎵', pressed: false, enabled: true};
const panel = context.window.SceneZOIPanelActions.create({
    container,
    state: () => ({...state}),
    changed() { layoutChanges++; },
    cfg(command, key) {
        assert.equal(command, 'uimod.cfg_load');
        assert.equal(key, 'panel_actions_state');
        return Promise.resolve(response);
    },
    write(key, packet) {
        assert.equal(key, 'panel_action');
        requests.push(packet.split('|'));
        return Promise.resolve();
    },
});
async function poll() {
    panel.poll();
    for (let i = 0; i < 5; i++) await Promise.resolve();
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
    const beforeHide = layoutChanges;
    state.playing = false;
    panel.render();
    assert.equal(container.style.display, 'none', 'Exit and preparation hide the action tray');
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
    for (const id of ['scene-navigation', 'scene-addon-actions']) {
        assert.match(html, new RegExp('#' + id + '\\s*\\{[^}]*overflow-y:\\s*(auto|scroll)'));
    }
    console.log('Panel actions UI passed: independent attached dock, literal labels, guarded clicks, acknowledgements and session isolation.');
}
verify().catch(error => { console.error(error); process.exitCode = 1; });

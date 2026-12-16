// Offline UI checks. No game, files or calls to the group system are available to the picker.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const path = require('node:path');
const ui = path.join(__dirname, '../modkit/SceneZOI_93C44199/ui/scenezoi');
const languages = JSON.parse(fs.readFileSync(path.join(__dirname, '../packs/scenezoi/localization/text.json'), 'utf8')).translations;
class Element {
    constructor() { this.attrs = {}; this.style = {}; this.children = []; this.events = {}; }
    setAttribute(name, value) { this.attrs[name] = value; }
    getAttribute(name) { return this.attrs[name]; }
    set textContent(value) { this.text = value; this.children = []; }
    get textContent() { return this.text; }
    get firstChild() { return this.children[0]; }
    appendChild(child) { child.parentNode = this; this.children.push(child); }
    removeChild(child) { assert.equal(child.parentNode, this); child.parentNode = null; this.children.splice(this.children.indexOf(child), 1); }
    addEventListener(event, fn) { this.events[event] = fn; }
    removeEventListener(event, fn) { assert.equal(this.events[event], fn); delete this.events[event]; }
    focus() { document.activeElement = this; }
    querySelector(selector) { return find(el => el.className === selector.slice(1), this); }
}
function find(predicate, root = document.body) {
    if (predicate(root)) return root;
    for (const child of root.children) {
        const found = find(predicate, child);
        if (found) return found;
    }
}
const document = Object.assign(new Element(), {
    body:new Element(), createElement:() => new Element(), createElementNS:() => new Element(),
    getElementById:id => find(el => el.id === id)
});
const strings = new Set();
const window = Object.assign(new Element(), {SceneZOILocalization:{text(key, params) {
    strings.add(key);
    return key.replace('{min}', params?.min);
}}});
const timers = [];
vm.runInNewContext(fs.readFileSync(path.join(ui, 'participant-picker.js'), 'utf8'),
    {window, document, setTimeout:fn => timers.push(fn), console});
const picker = window.SceneZOIPicker;
const get = id => document.getElementById('scene-picker' + (id ? '-' + id : ''));
const choice = id => find(el => el.attrs['data-zoi'] === id);
const tab = key => find(el => el.attrs['data-category'] === key);
const event = {preventDefault(){}, stopPropagation(){}};
const dispatch = (target, args = {}) => get().events.click({...event, target, ...args});
const click = target => { assert(target); dispatch(target); };
const escape = () => document.events.keydown({...event, key:'Escape'});
const count = value => assert.equal(get('count').textContent, value);
const results = [];
const people = Array.from({length:20}, (_, i) => ({
    id:String(i + 1), name:'<Zoi ' + (i + 1) + '>', categories:i === 2 ? ['household'] : []
}));
const base = {viewer_id:'1', people, mode:'roster', self:'optional', initial_ids:['1'],
    candidate_ids:['1','2','3','4'], min:1, max:3, debug:true};
function open(changes = {}) {
    assert.equal(picker.open({...base, ...changes}, result => results.push(JSON.parse(JSON.stringify(result)))), true);
    assert.equal(picker.open(base, () => assert.fail('Competing caller')), false);
    assert.equal(picker.isOpen(), true);
}
function finish(ids) {
    click(get('confirm'));
    assert.deepEqual(results.pop(), {action:'confirm', participants:ids});
    assert(!picker.isOpen() && !get() && !document.events.keydown && !window.events.resize);
    assert.deepEqual(Array.from(picker.visibleIds()), []);
}

// The viewer is initially selected. Mouseup and a native click form one action.
open();
count('1 / 3');
assert.equal(get('confirm').textContent, 'Start Solo');
assert.equal(choice('2').firstChild.textContent, '<Zoi 2>');
assert(!choice('5'), 'Extra presentation data cannot widen candidate_ids');
const mouse = {...event, target:get('self'), button:0};
for (const name of ['mousedown','mouseup','click']) get().events[name](mouse);
timers.splice(0).forEach(fn => fn());
count('0 / 3');
click(get('confirm'));
assert.equal(results.length, 0);
click(choice('3')); click(choice('2')); click(get('self'));
count('3 / 3');
assert.equal(get('self').firstChild.className, 'pick-face');
click(choice('4')); count('3 / 3');
click(tab('family'));
assert(!choice('3'));
count('3 / 3');
click(get('count'));
click(choice('1'));
escape();
assert(!choice('3'), 'Exiting review returns to the empty Family filter');
click(get('list').firstChild.children[1]);
assert.equal(get('help').textContent, 'Background session');
finish(['3','2']);

// Debug can begin with a disabled viewer and no initial selection. The host
// supplies the translated reason for both the top portrait and the cards.
const ghost = 'Geister können an keiner Debug-Szene teilnehmen.';
open({initial_ids:[], disabled:{'1':ghost,'3':ghost}});
count('0 / 3');
assert.equal(get('confirm').attrs['aria-disabled'], 'true');
assert.equal(get('self').attrs['aria-pressed'], 'false');
assert.equal(get('self').attrs['aria-disabled'], 'true');
assert(get('self').title.endsWith(ghost));
assert(get('self').querySelector('.pick-self-mark').firstChild, 'Locked portrait');
click(get('self'));
assert.equal(get('help').textContent, ghost);
assert.equal(get('help').title, ghost);
click(tab('household'));
assert.equal(choice('3').attrs['aria-disabled'], 'true');
assert(choice('3').parentNode.className.includes('pick-card-disabled'));
assert(!choice('3').querySelector('.pick-check'));
choice('3').focus();
document.events.keydown({...event, key:'Enter'});
assert.equal(get('help').textContent, ghost);
click(get('confirm')); count('0 / 3');
assert.equal(results.length, 0);
click(tab('all')); click(choice('2')); click(choice('4'));
assert.equal(get('help').textContent, 'Background session');
finish(['2','4']);

open({self:'required', initial_ids:[], min:2, max:2, disabled:{'2':'Busy'}, profiles:true, debug:false});
click(get('self')); count('1 / 2');
click(get('count')); click(choice('1')); count('1 / 2'); escape();
assert.equal(choice('2').attrs['aria-disabled'], 'true');
click(choice('2')); count('1 / 2');
click(tab('household')); assert(choice('3') && !choice('2'));
const profile = find(el => el.className === 'pick-profile');
click(profile);
picker.resumeProfile(false);
assert.equal(document.activeElement,profile);
assert.deepEqual(results.pop(), {action:'profile',target_id:'3'});
count('1 / 2');
click(choice('3'));
finish(['1','3']);

// Omitted Romance collapses the row. Family has its own bar and filter.
// A card without Romance stays selectable even after changing tabs.
const otherBars = [{kind:'friendship', label:'Close'}, {kind:'business', label:'...'}];
open({people:[
    people[0],
    {...people[1], relationship:'Daughter', categories:['family'], meters:[{kind:'family',label:'Close'}, ...otherBars]},
    {...people[2], relationship:'Roommate', role_label:'Sweetheart', meters:otherBars},
    {...people[3], categories:['love'], meters:[{kind:'love',label:'True Love'}, ...otherBars]}
]});
const bars = id => choice(id).children.filter(el => el.className === 'pick-meter').map(el => el.title);
const subtitles = id => choice(id).children.filter(el => el.className.includes('pick-relationship'))
    .map(el => el.children.map(part => part.textContent).join(' '));
assert.deepEqual(subtitles('2'), ['Daughter']);
assert.deepEqual(subtitles('3'), ['Sweetheart Roommate']);
assert(choice('3').title.includes('Sweetheart · Roommate'));
assert.deepEqual(bars('2'), ['Close','Close','...']);
assert.deepEqual(subtitles('4'), []);
assert.deepEqual(bars('3'), ['Close','...']);
assert.deepEqual(bars('4'), ['True Love','Close','...']);
// High relationship levels and named roles never select or highlight a card.
for (const id of ['2','3','4']) assert.equal(choice(id).parentNode.className, 'pick-card');
click(choice('3'));
assert.equal(choice('3').parentNode.className, 'pick-card pick-card-selected');
assert.equal(choice('4').parentNode.className, 'pick-card');
click(tab('family'));
assert(choice('2') && !choice('3') && !choice('4'));
click(tab('love'));
assert(!choice('2') && !choice('3') && choice('4'));
finish(['1','3']);

// Excluding the viewer is enforced even when the caller lists that ID.
open({self:'excluded', initial_ids:[], solo_enabled:false});
click(get('self')); count('0 / 3');
click(choice('3')); click(get('confirm'));
assert.equal(results.length, 0);
click(choice('2'));
finish(['3','2']);
open({self:'excluded',initial_ids:[],candidate_ids:[],people:[]});
assert.deepEqual(Array.from(picker.visibleIds()), [], 'No portrait requests outside the candidate list');
assert.equal(get('list').firstChild.firstChild.textContent, 'No Zois available.');
click(tab('all')); assert(!choice('2'));
click(get('confirm'));
get().style.visibility = 'hidden';
escape();
assert(picker.isOpen(), 'A hidden picker must not consume the Game Menu key');
get().style.visibility = 'visible';
escape();
assert.deepEqual(results.pop(), {action:'cancel'});

// 3 is the only valid last choice. Never assign 3 to slot 2 or move slot 3.
const slots = [{role:'lead',locked_id:'1'}, {role:'guide',candidate_ids:['2','3']}, {role:'guest',candidate_ids:['3']}];
open({mode:'roles',slots});
assert(!choice('4'));
click(get('self')); click(choice('3')); count('1 / 3');
click(choice('2')); click(choice('3')); click(choice('2'));
assert.equal(choice('3').querySelector('.pick-check').textContent, '3');
click(get('count'));
click(find(el => el.className === 'pick-card pick-vacant'));
click(choice('2'));
finish(['1','2','3']);
assert.equal(picker.open({...base, mode:'roles', slots:[slots[0], {...slots[0],role:'guide'}]}, () => {}), false);
assert.equal(picker.open({...base, initial_ids:['1','1']}, () => {}), false);
assert.equal(picker.open({...base, initial_ids:['8']}, () => {}), false);

open({candidate_ids:people.map(p => p.id)});
assert(!choice('20'), 'Long lists render the visible rows with a small buffer');
const face=choice('3').querySelector('.pick-face');
const badge=choice('3').querySelector('.pick-badge');
assert(badge && face);
for (const url of ['data:image/bmp;base64,Qk0=', 'data:image/png;base64,Qk0=']) {
    picker.portrait('3',url);
    assert.equal(choice('3').querySelector('.pick-face'),face);
    assert.equal(choice('3').querySelector('.pick-badge'),badge);
    assert(choice('3').children.indexOf(face)<choice('3').children.indexOf(badge));
    assert.equal(face.children.length,2);
}
picker.portrait('2', 'https://example.invalid/portrait.png');
assert.equal(choice('2').querySelector('.pick-face').children.length, 1);
picker.portrait('2', 'data:image/bmp;base64,Qk0=');
assert.equal(choice('2').querySelector('.pick-face').children.length, 2);
for (let i = 0; i < 20; i++) get().events.wheel({...event, deltaY:1});
assert(choice('20') && !choice('2'));
assert(picker.visibleIds().includes('20'));
picker.close();
picker.portrait('20', 'data:image/bmp;base64,Qk0=');
assert.equal(results.length, 0);
for (const [lang, data] of Object.entries(languages)) {
    for (const key of strings) assert(data.messages[key], lang + ' missing picker translation ' + key);
}
console.log('Participant picker passed. Tested roster and role selection, filters, profiles, scrolling and cancellation.');

require('./fixtures/localization.cjs');
const fs = require('fs');
const vm = require('vm');
const assert = require('node:assert/strict');
const path = require('node:path');
const source = fs.readFileSync(path.resolve(__dirname, '../modkit/SceneZOI_93C44199/ui/scenezoi/app.js'), 'utf8');
function fixture(options = {}) {
  const elements = {};
  for (const id of ['title-text', 'close-btn', 'scene-status', 'scene-exit', 'scene-navigation', 'speed-down', 'speed-up', 'speed-label', 'speed-dots', 'scene-tools', 'outfit-toggle', 'view-options', 'scene-first-person', 'scene-settings', 'outfit-panel', 'outfit-close', 'outfit-selector', 'outfit-participants', 'outfit-status', 'outfit-pieces', 'outfit-title', 'personality-fields', 'personality-status', 'expression-set', 'expression-choices', 'voice-fields', 'settings-fields', 'outfit-selector-wrap', 'settings-status-audio', 'settings-status-task_rates', 'task-rate-settings', 'audio-volume-settings', 'camera-settings', 'settings-status-camera', 'debug-start-settings', 'settings-status-debug_start', 'setting-toggle-manual-start', 'hand-placement-settings', 'settings-status-hand_placement', 'setting-toggle-hand-enabled', ...['sfx','female','male','task-female','task-male','camera-sensitivity','hand-base','hand-clothing'].flatMap(k=>['slider','number','fill','thumb'].map(v=>'volume-'+v+'-'+k))]) {
    elements[id] = {style: {}, listeners: {}, getAttribute(k){return this[k];}, setAttribute(k,v){this[k]=v;}, addEventListener(k, cb) { this.listeners[k] = cb; }};
  }
  elements['scene-addon-actions'] = {style:{display:'none'}, offsetHeight:96,
    get offsetWidth(){return this.style.display === 'none' ? 0 : parseFloat(this.style.width);}};
  elements['scene-addon-bottom-actions'] = {style:{display:'none'}, naturalHeight:270,
    attributes:{}, getAttribute(name){return this.attributes[name] ?? null;}, setAttribute(name,value){this.attributes[name]=value;},
    get offsetHeight(){
      return Math.min(Number.parseFloat(this.style.height) || this.naturalHeight,
        Number.parseFloat(this.style.maxHeight) || Infinity);
    },
    get offsetWidth(){return this.style.display === 'none' ? 0 : parseFloat(this.style.width);}};
  for (const suffix of ['', '-editor', '-person', '-mesh', '-bone', '-X', '-Y', '-Z', '-export', '-status']) {
    elements['attachment-preview'+suffix] = {style: {}, addEventListener(){}};
  }
  elements['scene-speed']={style:{}};
  elements['scene-navigation'].children=[];
  elements['scene-navigation'].appendChild=function(el){this.children.push(el);};
  elements['scene-navigation'].parentNode={insertBefore(el){elements[el.id]=el;}};
  const classes=new Set(),documentListeners={};
  const root = {id:'app-root',style: {},classList:{toggle(name,on){on?classes.add(name):classes.delete(name);}},setAttribute(){}, offsetLeft:100, offsetTop:100, offsetWidth:410, offsetHeight:210,appendChild(el){elements[el.id]=el;},insertAdjacentHTML(){}};
  const timers = {}, deferred = [], hover = [], rects = [], commands = [];
  let time = Date.now();
  class TestDate extends Date { static now() { return time; } }
  let controlled = options.controlled === undefined ? 20524 : options.controlled;
  const genders = {20522:'Male',20524:'Female',...(options.genders || {})};
  let characterFailure = options.characterFailure || false;
  let activated, navigationState = '', playbackState = '', wardrobeState = '', state = '', hidden = 0, blurred = 0, failWrite = false;
  const limited = {};
  let personalityState = '';let catalogState='';let taskState='';let focusState='';let planState='';
  let deferNavigation = false, resolveNavigation;
  const context = {
    wf: {root, state:{}, content:{}, MOD_ID:'SceneZOI_93C44199'},
    document:{addEventListener(name,fn){(documentListeners[name]??=[]).push(fn);},createElement(){return {style:{},listeners:{},addEventListener(k,cb){this.listeners[k]=cb;},classList:{add(){},remove(){},toggle(){}},setAttribute(k,v){this[k]=v;},innerHTML:""};},getElementById:id=>id==='app-root'?root:elements[id],activeElement:{blur(){blurred++;}}},
    window:{addEventListener(){}},
    inzoi:{
      saveState:{register(cb){context.saveProvider=cb;}},
      trigger:{onActivated(cb){activated=cb;}},
      view:{hide(){hidden++;},hover(value){hover.push(value);},setContentRect(...rect){rects.push(rect);}},
      cli:{execute(command,params){
        commands.push({command,params});
        if (command==='ui.get_blocking') return Promise.resolve({success:true,data:{blocked:false,pause_reasons:[]}});
        if (command === 'entity.get_possessed') return Promise.resolve({success:true,data:{entity_id:controlled}});
        if (command === 'entity.get_character_info') {
          if (characterFailure) return Promise.reject(Error('Injected character lookup failure'));
          return Promise.resolve({success:true,data:{entity_id:params.entity_id,gender:genders[params.entity_id],bio_gender:genders[params.entity_id]==='Male'?'Female':'Male',growth_step:options.growth || 'Youth'}});
        }
        if (command==='uimod.cfg_load' && params?.key==='focus_session') return Promise.resolve({success:true,data:{value:focusState}});
        if (command==='uimod.cfg_load' && params?.key==='plan_state') return Promise.resolve({success:true,data:{value:planState}});
        if (command==='uimod.cfg_load' && params?.key==='navigation_state' && deferNavigation) {
          deferNavigation=false;return new Promise(resolve=>{resolveNavigation=resolve;});
        }
        if (limited[params?.key]>0) {
          limited[params.key]--; return Promise.resolve({success:false,message:'요청 제한 초과'});
        }
        if (failWrite && params?.key==='request') { failWrite=false; return Promise.reject(Error('Injected bridge failure')); }
        return Promise.resolve({success:true,data:command==='entity.get_possessed'?{entity_id:20524}:{value:params?.key==='navigation_state'?navigationState:params?.key==='playback_state'?playbackState:params?.key==='outfit_state'?wardrobeState:params?.key==='personality_state'?personalityState:params?.key==='catalog_state'?catalogState:params?.key==='task_state'?taskState:state}});
      }}
    },
    setInterval(cb,time){const earlier=timers[time];timers[time]=earlier?()=>{earlier();cb();}:cb;},setTimeout(cb){deferred.push(cb);},Promise,Date:TestDate,Math,String,Number,Error,JSON
  };
  context.window = context;
  context.addEventListener = function() {};
  vm.runInNewContext(fs.readFileSync(path.resolve(__dirname, 'fixtures/catalog.js'), 'utf8'), context);
  vm.runInNewContext(fs.readFileSync(path.resolve(__dirname, '../modkit/SceneZOI_93C44199/ui/scenezoi/panel-state.js'),'utf8'),context);
  vm.runInNewContext(fs.readFileSync(path.resolve(__dirname, '../modkit/SceneZOI_93C44199/ui/scenezoi/voice-ui.js'),'utf8'),context);
  vm.runInNewContext(fs.readFileSync(path.resolve(__dirname, '../modkit/SceneZOI_93C44199/ui/scenezoi/settings-ui.js'),'utf8'),context);
  vm.runInNewContext(fs.readFileSync(path.resolve(__dirname, '../modkit/SceneZOI_93C44199/ui/scenezoi/outfit-ui.js'),'utf8'),context);
  vm.runInNewContext(fs.readFileSync(path.resolve(__dirname, '../modkit/SceneZOI_93C44199/ui/scenezoi/task-ui.js'),'utf8'),context);
  vm.runInNewContext(fs.readFileSync(path.resolve(__dirname, '../modkit/SceneZOI_93C44199/ui/scenezoi/save-guard.js'),'utf8'),context);
  vm.runInNewContext(fs.readFileSync(path.resolve(__dirname, '../modkit/SceneZOI_93C44199/ui/scenezoi/addon-bridge.js'),'utf8'),context);
  vm.runInNewContext(source,context);
  root.choosePairs=choices=>context.SceneZOIControls.chooseFurniturePair(choices);
  root.canStart=()=>context.SceneZOIControls.available();

  return {elements,root,timers,commands,hover,rects,classes,advanceTime(ms){time+=ms;},clickHide(){for(const fn of documentListeners.click)fn({target:{id:'hide-btn'},preventDefault(){},stopImmediatePropagation(){}});},start:(entry={})=>context.SceneZOIControls.start({initiator:String(controlled),node:'scenezoi.standing_idle',bindings:{male:'20522',female:'20524'},...entry}),setTasks:s=>{taskState=s;},setFocus:s=>{focusState=s;},setPlan:s=>{planState=s;},setState:s=>{state=s;},setNavigation:s=>{
      const [,client,sequence,revision,node]=s.split('|');
      focusState=`SZ2|1|test.session|${client}|${sequence}|${revision}|${node}|playing`;
      navigationState=s+'|test.session';
    },setRawNavigation:s=>{navigationState=s;},setPlayback:s=>{playbackState=s;},setWardrobe:s=>{wardrobeState=s;},setPersonality:s=>{personalityState=s;},
    deferNavigation:()=>{deferNavigation=true;},resolveNavigation:value=>resolveNavigation({success:true,data:{value}}),
    setControlled:value=>{controlled=value;},setGender:(entity,value)=>{genders[entity]=value;},setCharacterFailure:value=>{characterFailure=value;},
    catalog:context.SceneZOICatalog,setCatalog:value=>{catalogState=value;},readCatalog:()=>context.SceneZOICatalog,refreshCatalog:()=>context.SceneZOIControls.refreshCatalog(),decline:(...args)=>context.SceneZOIControls.decline(...args),content:context.wf.content,hidden:()=>hidden,blurred:()=>blurred,failWrite:()=>{failWrite=true;},limit:(key,count)=>{limited[key]=count;},runDeferred:()=>deferred.splice(0).forEach(cb=>cb())};
}
async function flush(){for(let i=0;i<60;i++)await Promise.resolve();}
const writes=(ui,key)=>ui.commands.filter(c=>c.params?.key===key).map(c=>c.params.value);
const reads=(ui,...keys)=>ui.commands.filter(c=>c.command==='uimod.cfg_load' && keys.includes(c.params.key)).length;
async function run(){
  const probe=fixture({controlled:1}), reports=[];
  const pickerEntry={initiator:'1',bindings:{a:'1',b:'2'},picker_id:'pick.1',reportHandoff:(code,id)=>reports.push([code,id])};
  const changed=fixture({controlled:1});
  const delayed={...pickerEntry,readPossession:read=>{changed.setControlled(3);return read();}};
  assert.equal(await changed.start(delayed),false);
  assert.deepEqual(reports.pop(),['control_changed','3']);
  assert.equal(writes(changed,'request').length,0);
  probe.setControlled(3);
  assert.equal(await probe.start(pickerEntry),false);
  assert.deepEqual(reports.pop(),['control_changed','3']);
  assert.equal(writes(probe,'request').length,0);
  probe.setControlled(null);
  assert.equal(await probe.start(pickerEntry),false);
  assert.deepEqual(reports.pop(),['possession_unknown',null]);
  probe.setControlled(1);
  const first=probe.start(pickerEntry);
  assert.equal(await probe.start(pickerEntry),false);
  assert.equal(reports.pop()[0],'checking_start');
  assert.equal(await first,true);
  assert.match(writes(probe,'request').at(-1),/\|a:1\+b:2\|none\|none\|none\|none\|pick\.1$/);
  assert.equal(await probe.start(pickerEntry),false);
  assert.equal(reports.pop()[0],'panel_active');
  assert.equal(writes(probe,'request').length,1);
  const solo=fixture();await solo.start({bindings:{male:'20522'},solo_launcher:true});await flush();
  assert.match(writes(solo,'request').at(-1),/\|male:20522\|none\|none\|none\|solo$/,'Start keeps the launcher mode after the optional furniture and API fields');
  const pairPicker=fixture();await flush();
  const pairResult=pairPicker.root.choosePairs([{id:'left',label:'Left seats'},{id:'right',label:'Right seats'}]);
  assert.equal(pairPicker.root.canStart(),false);assert.equal(pairPicker.root.style.visibility,'visible');
  assert.equal(pairPicker.elements['scene-navigation'].children.length,2);
  const oldClient=writes(pairPicker,'ui_boot').at(-1);pairPicker.setState(`SZ2|${oldClient}|0|idle|ok`);pairPicker.timers[250]();await flush();
  assert.equal(pairPicker.root.style.visibility,'visible','A previous idle acknowledgement cannot close the pair choices');
  assert.equal(await pairPicker.start(),false,'No second start may steal this selection');
  pairPicker.elements['scene-navigation'].children[1].listeners.click();assert.equal(await pairResult,'right');assert.equal(pairPicker.root.canStart(),true);
  const cancelPicker=fixture();await flush();const cancelResult=cancelPicker.root.choosePairs([{id:'one',label:'<script>not markup</script>'},{id:'two',label:'Seat pair 2'}]);
  assert.equal(cancelPicker.elements['scene-navigation'].children[0].textContent,'<script>not markup</script>');
  cancelPicker.elements['scene-exit'].listeners.click();assert.equal(await cancelResult,null);assert.equal(writes(cancelPicker,'request').length,0,'Cancel never starts or mutates a scene');
  console.log('Sofa pair chooser passed: both choices, explicit second pair, stale idle isolation, start exclusion, text safety and Cancel.');
  const hiddenPanel=fixture();await hiddenPanel.start();await flush();hiddenPanel.clickHide();
  assert(hiddenPanel.classes.has('scene-compact'));
  for(let i=0;i<12;i++){hiddenPanel.timers[1000]();await flush();}
  assert.equal(writes(hiddenPanel,'heartbeat').length,12,'Hidden presentation must keep session heartbeats running beyond the lease timeout');
  assert.equal(hiddenPanel.hidden(),0,'The native view must never be suspended');
  const savingExit=fixture();await savingExit.start();await flush();
  const savingFields=writes(savingExit,'request').at(-1).split('|');
  savingExit.setState(`SZ2|${savingFields[1]}|1|idle|saving`);savingExit.timers[250]();await flush();
  assert.equal(savingExit.root.style.visibility,'hidden','Saving exits close controls through the normal idle path');
  savingExit.runDeferred();await flush();assert.match(writes(savingExit,'focus').at(-1),/\|closed$/);
  for(const [phase,code,visibility] of [['idle','sofa_unavailable','hidden'],['error','furniture_unavailable','visible']]){
    const denied=fixture();await denied.start();await flush();
    const fields=writes(denied,'request').at(-1).split('|');
    denied.setState(`SZ2|${fields[1]}|${fields[2]}|${phase}|${code}`);denied.timers[250]();await flush();
    assert.equal(denied.root.style.visibility,visibility,'Only the expected manual sofa denial skips Dismiss');
    assert.equal(denied.commands.filter(c=>c.command==='toast.show').length,0,'The runtime owns its single denial toast');
  }
  const reason = 'Søren and Minah stopped after someone walked in on them.';
  const hexReason = text => Buffer.from(text, 'utf8').toString('hex');
  const stopNotice=fixture();await flush();
  stopNotice.setFocus('SZ2|1|host.5.6|host|6|3|scenezoi.standing_idle|playing');
  stopNotice.timers[250]();await flush();
  stopNotice.clickHide();assert(stopNotice.classes.has('scene-compact'));
  // The final focus packet can be read before the status mailbox updates.
  stopNotice.setFocus('SZ2|2|none|host|6|idle|addon_requested|' + hexReason(reason));
  stopNotice.timers[250]();await flush();
  assert(!stopNotice.classes.has('scene-compact'),'Expand a compact panel so the player can read the notice');
  assert.equal(stopNotice.elements['scene-status'].textContent,'Session ended: ' + reason);
  assert.equal(stopNotice.elements['scene-exit'].textContent,'Dismiss (10)');
  stopNotice.advanceTime(1000);
  stopNotice.setState('SZ2|host|6|idle|addon_requested|' + hexReason(reason));
  stopNotice.timers[250]();await flush();
  assert.equal(stopNotice.elements['scene-exit'].textContent,'Dismiss (9)','Duplicate delivery must not restart the countdown');
  stopNotice.advanceTime(9000);stopNotice.timers[250]();await flush();
  assert.equal(stopNotice.elements['scene-exit'].textContent,'Dismiss (0)');
  stopNotice.runDeferred();assert.equal(stopNotice.root.style.visibility,'hidden');
  stopNotice.runDeferred();await flush();
  assert.match(writes(stopNotice,'focus').at(-1),/\|host\|6\|closed$/);

  const backgroundStop=fixture();await flush();
  backgroundStop.setFocus('SZ2|1|host.5.6|host|6|3|scenezoi.standing_idle|playing');
  backgroundStop.timers[250]();await flush();
  backgroundStop.setFocus('SZ2|2|none');
  backgroundStop.timers[250]();await flush();
  assert.equal(backgroundStop.root.style.visibility,'hidden');
  backgroundStop.setFocus('SZ2|3|none|host|6|idle|addon_requested|' + hexReason(reason));
  backgroundStop.timers[250]();await flush();
  assert.equal(backgroundStop.root.style.visibility,'hidden','A delayed terminal status cannot reopen a detached panel');

  const leaveNotice=fixture();await flush();
  leaveNotice.setFocus('SZ2|1|host.5.8|host|8|1|scenezoi.standing_idle|playing');
  leaveNotice.timers[250]();await flush();
  leaveNotice.setFocus('SZ2|2|none|host|8|idle|addon_requested|' + hexReason(reason));
  leaveNotice.timers[250]();await flush();
  assert.equal(leaveNotice.elements['scene-exit'].textContent,'Dismiss (10)');
  leaveNotice.setFocus('SZ2|3|none');
  leaveNotice.timers[250]();await flush();
  assert.equal(leaveNotice.root.style.visibility,'hidden','Switching to a bystander also closes a visible end notice');

  for (const [phase,code,encoded,expected] of [
    ['idle','ok','00','The add-on ended this session.'],
    ['idle','ok',hexReason('<b>Plain text.</b>'),'Session ended: <b>Plain text.</b>'],
    ['error','restore_error',hexReason(reason),'Cleanup reported an error. Check the diagnostic records before continuing.'],
    ['error','interrupted',null,'The session ended unexpectedly. Check the diagnostic records.']
  ]) {
    const ended=fixture();await ended.start();await flush();
    const [,client,seq]=writes(ended,'request').at(-1).split('|');
    ended.setState(['SZ2',client,seq,phase,code,encoded].filter(Boolean).join('|'));
    ended.timers[250]();await flush();
    assert.equal(ended.elements['scene-status'].textContent,expected);
    assert.equal(ended.elements['scene-exit'].textContent,phase==='idle'?'Dismiss (10)':'Dismiss');
    if (phase==='idle') ended.elements['scene-exit'].listeners.click();
    ended.advanceTime(15000);ended.timers[250]();ended.runDeferred();await flush();
    assert.equal(ended.root.style.visibility,phase==='idle'?'hidden':'visible');
  }

  const replaced=fixture();await flush();
  replaced.setFocus('SZ2|1|host.1.5|host|5|1|scenezoi.standing_idle|playing');
  replaced.timers[250]();await flush();
  replaced.setState('SZ2|host|5|idle|ok|00');
  replaced.timers[250]();await flush();
  replaced.advanceTime(10000);replaced.timers[250]();await flush();
  replaced.setFocus('SZ2|2|host.1.6|host|6|1|scenezoi.standing_idle|playing');
  replaced.timers[250]();await flush();
  replaced.runDeferred();
  assert.equal(replaced.root.style.visibility,'visible','A prior panel timer cannot close a new session');
  assert.equal(replaced.elements['scene-exit'].textContent,'Exit');

  // The panel follows the controlled Zoi's session, whoever started it.
  const follower=fixture();await flush();
  assert.notEqual(follower.root.style.visibility,'visible');
  follower.setFocus('SZ2|1|host.5.6|host|6|3|scenezoi.standing_idle|playing');follower.timers[250]();await flush();
  assert.equal(follower.root.style.visibility,'visible','Controlling a participant shows that scene');
  follower.timers[1000]();await flush();
  assert.match(writes(follower,'heartbeat').at(-1),/^SZ2\|host\|6\|/,'The panel speaks for the scene it shows');
  follower.setFocus('SZ2|2|none');follower.timers[250]();await flush();
  assert.equal(follower.root.style.visibility,'hidden','A Zoi outside every scene shows no panel');
  follower.runDeferred();await flush();
  await follower.start();await flush();
  const ownStart=writes(follower,'request').at(-1).split('|');
  assert.notEqual(ownStart[1],'host','A start after following another scene keeps this panel identity');
  assert.equal(ownStart[2],'1','This panel sequence is untouched by the scene it followed');
  // A scene with a plan shows the Auto-mode toggle, and the toggle sends one counted command.
  const planned=fixture();await flush();
  planned.setFocus('SZ2|1|host.5.6|host|6|3|scenezoi.standing_idle|playing');planned.timers[250]();await flush();
  planned.setPlan('SZ2|host|6|1|1|1|3|1');planned.timers[250]();await flush();
  const toggle=planned.elements['scene-auto-mode'];
  assert(toggle,'The toggle exists for a planned scene');
  assert.equal(toggle.style.display,'block','It is shown while the scene has a plan');
  assert.equal(toggle.textContent,'Auto-mode (ON)');
  assert.equal(toggle['aria-label'],'Auto-mode');
  assert.equal(toggle['aria-pressed'],'true');
  assert.doesNotMatch(planned.elements['scene-navigation'].innerHTML||'',/data-option/,'Manual choices are hidden while Auto-mode drives');
  planned.setPlayback('SZ2|host|6|0|1|1.0000|0.5000');planned.timers[350]();await flush();
  assert.equal(planned.elements['speed-label'].textContent,'x0.50');
  planned.setPlayback('SZ2|host|6|0|3|1.0000|1.5000');planned.timers[350]();await flush();
  assert.equal(planned.elements['speed-label'].textContent,'x1.50');
  assert.equal(planned.elements['speed-up'].disabled,true);
  assert.equal(planned.elements['speed-up']['aria-disabled'],'true');
  assert.equal(planned.elements['speed-down']['aria-disabled'],'true');
  planned.elements['speed-up'].listeners.click();await flush();
  assert.equal(writes(planned,'playback').length,0);
  toggle.listeners.click();await flush();
  assert.match(writes(planned,'auto_mode').at(-1),/^SZ2\|host\|6\|auto_mode\|\d+\|0\|\d+$/,'Turning it off names the scene it controls');
  assert.equal(toggle.textContent,'Auto-mode (ON)','The label follows the runtime acknowledgement');
  planned.setPlan('SZ2|host|6|1|0|1|3|0');planned.timers[250]();await flush();
  assert.equal(toggle.textContent,'Auto-mode (OFF)');
  assert.equal(toggle['aria-label'],'Auto-mode');
  assert.equal(toggle['aria-pressed'],'false');
  assert.equal(planned.elements['speed-up'].disabled,false);
  assert.equal(planned.elements['speed-up']['aria-disabled'],'false');
  assert.equal(planned.elements['speed-down']['aria-disabled'],'false');
  planned.elements['speed-up'].listeners.click();await flush();
  assert.equal(planned.elements['speed-label'].textContent,'x2.00');
  toggle.listeners.click();await flush();
  assert.match(writes(planned,'auto_mode').at(-1),/\|1\|\d+$/,'And back on');
  const counts=writes(planned,'auto_mode').map(v=>Number(v.split('|')[4]));assert(counts[1]>counts[0],'Each command is newer than the last');
  planned.setFocus('SZ2|2|none');planned.timers[250]();await flush();
  assert.equal(toggle.style.display,'none','A panel with no scene shows no toggle');
  const manual=fixture();await flush();
  manual.setFocus('SZ2|1|ui.1.2|ui.1|2|1|scenezoi.standing_idle|playing');manual.timers[250]();await flush();
  manual.setPlan('SZ2|ui.1|2|0|0|0|0');manual.timers[250]();await flush();
  assert.equal(manual.elements['scene-auto-mode'].style.display,'none','A manual scene has no toggle');
  const editorExit=fixture();await editorExit.start();await flush();
  const editorClient=writes(editorExit,'request').at(-1).split('|')[1];
  editorExit.setState(`SZ2|${editorClient}|1|idle|character_editor`);editorExit.timers[250]();await flush();
  assert.equal(editorExit.root.style.visibility,'hidden','Create a Zoi interruption must close the panel cleanly');
  await editorExit.start();await flush();
  assert.match(writes(editorExit,'request').at(-1),/\|2\|start\|/,'Returning from the editor must allow a fresh session');
  const discovery=fixture();
  const encode=value=>Buffer.from(JSON.stringify(value),'utf8').toString('hex');
  discovery.setCatalog(encode({nodes:{'designer.hub':{id:'designer.hub',label:'Neutral 日本語',navigation:[]}}}));
  await discovery.refreshCatalog();assert.deepEqual(Object.keys(discovery.readCatalog().nodes),['designer.hub']);
  assert.equal(discovery.readCatalog().nodes['designer.hub'].label,'Neutral 日本語');
  discovery.setCatalog(encode({nodes:{}}));await discovery.refreshCatalog();assert.equal(Object.keys(discovery.readCatalog().nodes).length,0);
  discovery.setCatalog('not hex');await assert.rejects(discovery.refreshCatalog());assert.equal(Object.keys(discovery.readCatalog().nodes).length,0);
  discovery.decline('20522','picker.test');await flush();assert.match(writes(discovery,'focus').at(-1),/\|rejected\|20522\|picker.test$/);
  const binding=fixture();await flush();
  binding.setCatalog(encode({nodes:{'addon.scoped':{id:'addon.scoped',label:'Scoped',navigation:[]}}}));
  binding.limit('catalog_state',1);
  const catalogReads=reads(binding,'catalog_state');
  binding.setState('SZ2|live.client|3|playing|ok');
  binding.setFocus('SZ2|2|live.addon.session|live.client|3|1|addon.scoped|playing');
  binding.setRawNavigation('SZ2|live.client|3|1|addon.scoped|0|ok|live.addon.session');
  binding.timers[250]();await flush();
  assert.equal(binding.elements['title-text'].textContent,'SceneZOI');
  binding.advanceTime(250);binding.timers[250]();await flush();
  assert.equal(reads(binding,'catalog_state'),catalogReads+1,'A throttled refresh must respect its retry cadence');
  binding.advanceTime(250);binding.timers[250]();await flush();
  assert.equal(binding.elements['title-text'].textContent,'Scoped','A throttled catalog refresh must retry for the current focus');
  binding.advanceTime(1000);binding.timers[250]();await flush();
  assert.equal(reads(binding,'catalog_state'),catalogReads+2,'A successful refresh stops retrying');
  const ui=fixture();
  let client;
  for(let sequence=1;sequence<=20;sequence++){
    ui.start();await flush();
    const start=writes(ui,'request').at(-1);
    const fields=start.split('|');client=fields[1];
    assert.deepEqual(fields.slice(2),[String(sequence),'start','20524','scenezoi.standing_idle','female:20524+male:20522']);
    ui.timers[1000]();await flush();
    assert.equal(writes(ui,'request').at(-1),start,'retry must reuse the exact Start request');
    assert.match(writes(ui,'heartbeat').at(-1),new RegExp(`\\|${sequence}\\|heartbeat\\|`));
    ui.setState(`SZ2|${client}|${sequence}|playing|ok`);ui.timers[250]();await flush();
    const requestCount=writes(ui,'request').length;
    for(let i=0;i<12;i++){ui.timers[1000]();await flush();}
    assert.equal(writes(ui,'request').length,requestCount,'heartbeats must not replace commands');
    ui.elements['scene-exit'].listeners.click();await flush();
    const exit=writes(ui,'request').at(-1);assert.equal(exit,`SZ2|${client}|${sequence}|exit`);
    // An old playing acknowledgement must not cancel the pending Exit.
    ui.setState(`SZ2|${client}|${sequence}|playing|ok`);ui.timers[250]();await flush();
    ui.timers[1000]();await flush();assert.equal(writes(ui,'request').at(-1),exit);
    assert.equal(ui.elements['scene-exit'].disabled,true);
    ui.setState(`SZ2|${client}|${sequence}|exiting|ok`);ui.timers[250]();await flush();
    assert.equal(ui.root.style.visibility,'visible');
    ui.setState(`SZ2|${client}|${sequence}|idle|ok`);ui.timers[250]();await flush();
    assert.equal(ui.root.style.visibility,'hidden');assert.deepEqual(ui.rects.at(-1),[-10000,-10000,1,1]);
    ui.runDeferred();await flush();
    assert.equal(writes(ui,'focus').at(-1),`SZ2|${client}|${sequence}|closed`);
    assert.equal(ui.hidden(),0);assert.equal(ui.blurred(),sequence);
  }
  ui.start();await flush();
  ui.setState(`SZ2|${client}|20|idle|ok`);ui.timers[250]();await flush();
  assert.equal(ui.root.style.visibility,'visible','previous-session acknowledgements must be ignored');
  const retry=fixture();retry.failWrite();retry.start();await flush();
  assert.match(retry.elements['scene-status'].textContent,/Retrying/);
  retry.timers[1000]();await flush();assert.equal(writes(retry,'request')[0],writes(retry,'request')[1]);
  assert(ui.hover.length>0 && ui.hover.every(v=>v===false));
  const rate=fixture();rate.limit('request',1);
  let startCompleted=false;
  const rateStart=rate.start().then(result=>{startCompleted=true;return result;});
  await flush();assert.equal(startCompleted,false,'A throttled Start remains pending while a quick retry is scheduled');
  const firstRequest=writes(rate,'request')[0];rate.runDeferred();await flush();
  assert.equal(await rateStart,true);
  assert.deepEqual(writes(rate,'request'),[firstRequest,firstRequest],'Quick retry reuses the same Start packet');
  const rateClient=firstRequest.split('|')[1];
  rate.setState(`SZ2|${rateClient}|1|playing|ok`);rate.timers[250]();await flush();
  rate.limit('playback',2);
  rate.elements['speed-down'].listeners.click();await flush();
  rate.timers[1000]();await flush();
  assert.equal(writes(rate,'playback').length,1,'The periodic retry must not duplicate an in-flight quick retry');
  for(let i=0;i<2;i++){rate.runDeferred();await flush();}
  const speedPacket=writes(rate,'playback')[0];
  assert.deepEqual(writes(rate,'playback'),[speedPacket,speedPacket,speedPacket]);
  rate.limit('playback',1);
  rate.elements['speed-up'].listeners.click();await flush();
  rate.elements['speed-up'].listeners.click();await flush();
  rate.runDeferred();await flush();
  assert.equal(writes(rate,'playback').length,5,'A superseded speed retry must not overwrite the new preset');
  rate.limit('playback',1);
  rate.elements['speed-down'].listeners.click();await flush();
  rate.elements['scene-exit'].listeners.click();await flush();
  assert.match(writes(rate,'request').at(-1),/\|exit$/,'A pending speed retry must not hold up Exit');
  rate.runDeferred();await flush();
  assert.equal(writes(rate,'playback').length,6,'A speed retry after Exit must be discarded');
  const nav=fixture();nav.start();await flush();
  const id=writes(nav,'request').at(-1).split('|')[1];
  nav.setState(`SZ2|${id}|1|playing|ok`);nav.timers[250]();await flush();
  nav.setNavigation(`SZ2|${id}|1|1|scenezoi.standing_idle|0|ok`);nav.timers[250]();await flush();nav.timers[300]();await flush();
  assert.match(nav.elements['scene-navigation'].innerHTML,/Example/);
  const catalogLoads = () => nav.commands.filter(({command,params}) => command === 'uimod.cfg_load' && params.key === 'catalog_state').length;
  const initialCatalogLoads = catalogLoads(), initialRects = nav.rects.length;
  nav.timers[300]();await flush();
  assert.equal(nav.rects.length,initialRects,'Repeated navigation replies must not update hit bounds');
  nav.setState(`SZ2|${id}|1|preparing|ok`);nav.timers[250]();await flush();
  nav.setState(`SZ2|${id}|1|playing|ok`);nav.timers[250]();await flush();
  assert.equal(catalogLoads(),initialCatalogLoads,'Scene phase changes must reuse the catalog');
  const catalogNodes = nav.readCatalog().nodes;
  nav.setCatalog(encode({nodes:{...catalogNodes,'example.standing_idle':{...catalogNodes['example.standing_idle'],label:'Renamed destination'}}}));
  await nav.refreshCatalog();nav.timers[300]();await flush();
  assert.equal(nav.elements['title-text'].textContent,'Standing Idle Hub');
  assert.match(nav.elements['scene-navigation'].innerHTML,/Renamed destination/,'An unchanged navigation reply must use the new snapshot');
  const navigationReads = () => reads(nav,'state','navigation_state');
  let afterReads = navigationReads();
  nav.timers[100]();await flush();
  assert.equal(navigationReads(),afterReads,'Idle navigation does not poll faster');
  nav.elements['scene-navigation'].listeners.click({target:{getAttribute:()=> 'example.enter'}});await flush();
  const request=writes(nav,'navigation').at(-1);
  assert.equal(request,`SZ2|${id}|1|navigate|1|example.enter|1|test.session`);
  nav.timers[1000]();await flush();assert.equal(writes(nav,'navigation').at(-1),request);
  nav.setNavigation(`SZ2|${id}|1|1|scenezoi.standing_idle|0|ok`);nav.timers[100]();await flush();
  assert.equal(nav.elements['scene-navigation'].innerHTML,'','Old navigation state must not unlock a pending command');
  nav.setRawNavigation(`SZ2|${id}|1|2|example.standing_idle|1|ok|old.session`);nav.timers[100]();await flush();
  assert.equal(nav.elements['scene-navigation'].innerHTML,'','A reply from an old session cannot unlock a pending click');
  nav.setState(`SZ2|${id}|1|preparing|ok`);nav.timers[250]();await flush();
  nav.setNavigation(`SZ2|${id}|1|2|example.standing_idle|1|ok`);nav.timers[100]();await flush();
  assert.equal(nav.elements['scene-navigation'].innerHTML,'','Navigation waits for playback after its acknowledgement');
  nav.setState(`SZ2|${id}|1|playing|ok`);nav.timers[100]();await flush();
  assert.match(nav.elements['scene-navigation'].innerHTML,/Bow/);
  afterReads = navigationReads();
  nav.timers[100]();await flush();
  assert.equal(navigationReads(),afterReads,'A complete navigation stops polling faster');
  nav.setRawNavigation(`SZ2|${id}|1|2|example.standing_idle|1|navigation_error|test.session`);
  nav.timers[300]();await flush();
  nav.setPlayback(`SZ2|${id}|1|0|2|1.0000|1.0000`);nav.timers[350]();await flush();
  assert.match(nav.elements['scene-status'].textContent,/That scene could not load/,'Steady playback must preserve a navigation error');
  nav.elements['scene-navigation'].listeners.click({target:{getAttribute:()=> 'back'}});await flush();
  nav.advanceTime(2100);
  afterReads = navigationReads();
  nav.timers[100]();await flush();
  assert.equal(navigationReads(),afterReads,'A slow navigation returns to normal polling');
  nav.deferNavigation();nav.timers[300]();await flush();
  nav.elements['scene-exit'].listeners.click();await flush();
  const count=writes(nav,'navigation').length;nav.timers[1000]();await flush();
  assert.equal(writes(nav,'navigation').length,count,'Exit must cancel navigation retries');
  nav.setFocus('SZ2|2|none');nav.setState(`SZ2|${id}|1|idle|ok`);nav.timers[250]();await flush();
  assert.equal(nav.root.style.visibility,'hidden');
  nav.resolveNavigation(`SZ2|${id}|1|2|example.standing_idle|1|ok`);await flush();
  assert.equal(nav.root.style.visibility,'hidden','A delayed navigation reply cannot reopen the exited panel');
  const speed=fixture();speed.start();await flush();
  const speedClient=writes(speed,'request').at(-1).split('|')[1];
  speed.setState(`SZ2|${speedClient}|1|playing|ok`);speed.timers[250]();await flush();
  speed.elements['speed-up'].listeners.click();await flush();
  assert.equal(writes(speed,'playback').at(-1),`SZ2|${speedClient}|1|speed|1|3`);
  assert.equal(speed.elements['speed-label'].textContent,'x1.50');
  speed.timers[1000]();await flush();
  assert.equal(writes(speed,'playback').at(-1),`SZ2|${speedClient}|1|speed|1|3`);
  speed.setPlayback(`SZ2|${speedClient}|1|0|2|1.0000|1.0000`);speed.timers[350]();await flush();
  assert.equal(speed.elements['speed-label'].textContent,'x1.50','Old acknowledgement reset an in-flight speed change');
  speed.setPlayback(`SZ2|${speedClient}|1|1|3|0.0000|0.0000`);speed.timers[350]();await flush();
  assert.match(speed.elements['scene-status'].textContent,/Paused/);
  const pausedRequests=writes(speed,'request').length,pausedSpeedWrites=writes(speed,'playback').length;
  speed.elements['speed-up'].listeners.click();await flush();
  assert.equal(speed.elements['speed-label'].textContent,'x1.50');
  for(const key of ['speed-up','speed-down','scene-exit','outfit-toggle','view-options','scene-settings']) assert.equal(speed.elements[key].disabled,true,key);
  speed.elements['scene-exit'].listeners.click();speed.timers[1000]();await flush();
  assert.equal(writes(speed,'request').length,pausedRequests,'A paused Exit click must do nothing');
  assert.equal(writes(speed,'playback').length,pausedSpeedWrites,'Paused speed clicks must not queue changes');
  assert(writes(speed,'heartbeat').length,'The paused UI must retain its lease');
  speed.setPlayback(`SZ2|${speedClient}|1|1|3|1.0000|1.5000`);speed.timers[350]();await flush();
  assert.equal(speed.elements['scene-exit'].disabled,false);
  speed.elements['speed-up'].listeners.click();await flush();assert.equal(speed.elements['speed-label'].textContent,'x2.00');
  speed.elements['scene-exit'].listeners.click();await flush();
  const speedWrites=writes(speed,'playback').length;speed.timers[1000]();await flush();
  assert.equal(writes(speed,'playback').length,speedWrites,'Exit left speed retries active');
  const pendingPause=fixture();await pendingPause.start();await flush();
  const pendingClient=writes(pendingPause,'request').at(-1).split('|')[1];
  pendingPause.setState(`SZ2|${pendingClient}|1|playing|ok`);pendingPause.timers[250]();await flush();
  pendingPause.elements['speed-up'].listeners.click();await flush();
  pendingPause.setPlayback(`SZ2|${pendingClient}|1|0|2|0.0000|0.0000`);pendingPause.timers[350]();await flush();
  assert.equal(pendingPause.elements['scene-exit'].disabled,true,'An unacknowledged speed click must not hide game pause');
  pendingPause.setPlayback(`SZ2|${pendingClient}|1|1|2|1.0000|1.0000`);pendingPause.timers[350]();await flush();
  assert.equal(pendingPause.elements['speed-label'].textContent,'x1.00','A refused in-flight click must not replay on resume');
  assert.match(ui.content.innerHTML,/&lt;/);
  assert.match(ui.content.innerHTML,/&gt;/);
  const captions=fixture();
  const choices=captions.catalog.nodes['example.standing_idle'].navigation;
  choices[0].label='Return...';
  choices[1].label='';
  delete choices[2].label;
  choices[3].label='Custom <caption> & text';
  captions.start();await flush();
  const captionClient=writes(captions,'request').at(-1).split('|')[1];
  captions.setState(`SZ2|${captionClient}|1|playing|ok`);captions.timers[250]();await flush();
  captions.setNavigation(`SZ2|${captionClient}|1|1|example.standing_idle|0|ok`);captions.timers[250]();await flush();captions.timers[300]();await flush();
  assert.match(captions.elements['scene-navigation'].innerHTML,/Return\.\.\./);
  assert.match(captions.elements['scene-navigation'].innerHTML,/Wave/);
  assert.match(captions.elements['scene-navigation'].innerHTML,/Handshake/);
  assert.match(captions.elements['scene-navigation'].innerHTML,/Custom &lt;caption> &amp; text/);
  console.log('Navigation captions passed: custom plain text, missing/empty destination-name fallback and escaped markup.');
  const ratedChoices = [
    {id:'explicit-z', label:'Zebra', rating:'EXPLICIT'},
    {id:'suggestive-z', label:'Zulu', rating:'SUGGESTIVE'},
    {id:'general-z', label:'Zephyr', rating:'GENERAL'},
    {id:'unrated', label:'Absolute'},
    {id:'general-delayed', label:'Aardvark', rating:'GENERAL', priority:8},
    {id:'explicit-first', label:'Zinnia', rating:'EXPLICIT', priority:-5},
    {id:'explicit-a', label:'Amber', rating:'EXPLICIT'},
    {id:'suggestive-a', label:'Lantern', caption:'Arc', rating:'SUGGESTIVE', priority:0},
    {id:'general-a', label:'Aster', rating:'GENERAL', priority:0},
    {id:'route', label:'Lead-in', rating:'GENERAL', destination:'second-transition'}
  ];
  const ratedNodes = captions.catalog.nodes;
  ratedNodes['second-transition'] = {id:'second-transition', label:'Second lead-in', kind:'transition',
    destination:'explicit-z', navigation:[]};
  ratedNodes['example.standing_idle'].navigation = ratedChoices.map(choice => {
    ratedNodes[choice.id] = {id:choice.id, label:choice.label, content_rating:choice.rating,
      kind:choice.destination ? 'transition' : 'loop', destination:choice.destination, navigation:[]};
    return {id:choice.id, target:choice.id, label:choice.caption, priority:choice.priority};
  });
  const ratedMenu = captions.elements['scene-navigation'];
  captions.setCatalog(encode({nodes:ratedNodes}));
  await captions.refreshCatalog();
  captions.timers[300](); await flush();
  const ratedMarkup = ratedMenu.innerHTML;
  let ratingReads = 0;
  Object.defineProperty(captions.readCatalog().nodes['explicit-z'], 'content_rating', {
    get() { ratingReads++; return 'EXPLICIT'; }
  });
  const ratedRows = [...ratedMarkup.matchAll(/data-option="([^"]+)"(.*?)<\/button>/g)];
  const rowMarkup = id => ratedRows.find(row => row[1] === id)[2];
  assert.deepEqual(ratedRows.map(row => row[1]),
    ['explicit-first','general-a','general-z','suggestive-a','suggestive-z','explicit-a',
      'route','explicit-z','unrated','general-delayed'],
    'Priority wins, followed by rating and the visible caption');
  assert.match(rowMarkup('general-a'),/aria-label="Aster \(General\)".*data-rating="GENERAL"/);
  assert.match(rowMarkup('suggestive-a'),/aria-label="Arc \(Suggestive\)".*data-rating="SUGGESTIVE"/);
  assert.match(rowMarkup('route'),/aria-label="Lead-in \(Explicit\)".*data-rating="EXPLICIT"/,
    'A general transition displays the highest rating of its automatic destinations');
  assert.match(rowMarkup('unrated'),/class="scene-navigation-caption">Absolute<\/span>/);
  assert.doesNotMatch(rowMarkup('unrated'),/data-rating=/);
  assert.match(rowMarkup('route'),/class="scene-navigation-gutter"[^>]*><svg.*<\/svg><\/span><span class="scene-navigation-caption">Lead-in<\/span>/,
    'The icon slot and caption are separate siblings in the navigation row');
  const updateEligibility = async (allowed, blocked = '') => {
    captions.setRawNavigation(`SZ2|${captionClient}|1|1|example.standing_idle|0|ok|test.session|${allowed}${blocked}`);
    captions.timers[300](); await flush();
  };
  await updateEligibility(0);
  assert.deepEqual([...ratedMenu.innerHTML.matchAll(/data-option="([^"]+)"/g)].map(match => match[1]),
    ['general-a','general-z','unrated','general-delayed'], 'Blocked pairs lose direct and chained rated routes');
  await updateEligibility(1);
  assert.equal(ratedMenu.innerHTML, ratedMarkup, 'The same catalog restores the routes on a new pair verdict');
  await updateEligibility(1, '|+general-a+route');
  assert.doesNotMatch(ratedMenu.innerHTML, /data-option="(?:general-a|route)"/,
    'The host can hide a General or transition option for the current roster');
  const hiddenOption = {getAttribute: () => 'general-a', parentNode: ratedMenu};
  const beforeHidden = writes(captions, 'navigation').length;
  ratedMenu.listeners.click({target: hiddenOption}); await flush();
  assert.equal(writes(captions, 'navigation').length, beforeHidden, 'Ignore a click on stale markup');
  await updateEligibility(1, '|+');
  assert.equal(ratedMenu.innerHTML, ratedMarkup, 'Restore an eligible route without republishing the catalog');
  captions.setFocus('SZ2|2|none');captions.timers[250]();await flush();
  captions.setFocus(`SZ2|3|test.session|${captionClient}|1|1|example.standing_idle|playing`);
  captions.timers[250]();await flush();captions.timers[300]();await flush();
  assert.equal(ratedMenu.innerHTML, ratedMarkup, 'Restore the same menu when focus returns with an identical packet');
  const ratedButton = {getAttribute:name=>name === 'data-option' ? 'route' : null, parentNode:ratedMenu};
  const ratedIconPath = {getAttribute:()=>null, parentNode:{getAttribute:()=>null, parentNode:ratedButton}};
  ratedMenu.listeners.click({target:ratedIconPath}); await flush();
  assert.equal(ratingReads, 0, 'Eligibility changes, focus and clicks reuse the sorted catalog choices');
  assert.match(writes(captions,'navigation').at(-1),/\|navigate\|\d+\|route\|1\|test\.session$/);
  console.log('Navigation ratings passed: priority and caption ordering, transition rating, unclassified fallback and icon clicks.');
  const wardrobe=fixture();
  wardrobe.start();await flush();
  const wardrobeClient=writes(wardrobe,'request').at(-1).split('|')[1];
  wardrobe.setState(`SZ2|${wardrobeClient}|1|playing|ok`);wardrobe.timers[250]();await flush();
  wardrobe.setNavigation(`SZ2|${wardrobeClient}|1|1|example.standing_idle|0|ok`);wardrobe.timers[250]();await flush();wardrobe.timers[300]();await flush();
  const hex=s=>Buffer.from(s,'utf8').toString('hex');
  const row=(on)=>`piece1:accessory:${hex('Bag')}:${hex('Bag: <Canvas> & "mod"')}:${on?1:0}:${hex('bag_id')}`;
  const inventory=(ack,on,status='ok',session=1)=>`SZ2|${wardrobeClient}|${session}|1|${ack}|${status}|20524:${hex('ZoÃ« Jang')}:${hex(row(on))}+20522:${hex('Jonovan Jang')}:${hex('none')}`;
  wardrobe.setWardrobe(inventory(0,true));wardrobe.timers[400]();await flush();
  wardrobe.elements['outfit-toggle'].listeners.click();
  assert.equal(wardrobe.elements['outfit-panel'].style.display,'flex');
  assert.equal(wardrobe.elements['scene-tools'].style.display,'flex');
  assert.equal(wardrobe.elements['outfit-selector'].textContent,'ZoÃ« Jang');
  assert.match(wardrobe.elements['outfit-pieces'].innerHTML,/Bag: &lt;Canvas> &amp; &quot;mod&quot;/);
  assert.match(wardrobe.elements['outfit-pieces'].innerHTML,/aria-checked="true"/);
  assert.equal(typeof wardrobe.elements['view-options'].listeners.click,'function');
  assert.equal(typeof wardrobe.elements['scene-settings'].listeners.click,'function');
  wardrobe.elements['scene-settings'].listeners.click();
  assert.equal(wardrobe.elements['outfit-title'].textContent,'Scene Settings');
  assert.equal(wardrobe.elements['outfit-selector-wrap'].style.display,'none');
  assert.equal(wardrobe.elements['settings-fields'].style.display,'block');
  assert.equal(wardrobe.elements['outfit-pieces'].style.display,'none');
  assert.equal(wardrobe.elements['scene-settings']['aria-expanded'],'true');
  wardrobe.elements['view-options'].listeners.click();
  assert.equal(wardrobe.elements['settings-fields'].style.display,'none');
  assert.equal(wardrobe.elements['outfit-title'].textContent,'Personality Management');
  wardrobe.elements['outfit-toggle'].listeners.click();
  // The hit rectangle includes attached controls and follows dragging.
  assert(wardrobe.rects.at(-1)[1]<wardrobe.root.offsetTop && wardrobe.rects.at(-1)[2]>wardrobe.root.offsetWidth);
  wardrobe.root.offsetLeft=700;wardrobe.root.offsetTop=480;
  wardrobe.elements['outfit-close'].listeners.click();
  assert.equal(wardrobe.elements['outfit-panel'].style.display,'none');
  assert.equal(wardrobe.rects.at(-1)[0],700);assert.equal(wardrobe.rects.at(-1)[1],440);
  wardrobe.elements['outfit-toggle'].listeners.click();
  const clickPiece=()=>wardrobe.elements['outfit-pieces'].listeners.click({target:{getAttribute:k=>k==='data-piece'?'piece1':null}});
  clickPiece();await flush();
  const outfitCommand=writes(wardrobe,'outfit').at(-1);
  assert.equal(outfitCommand,`SZ2|${wardrobeClient}|1|outfit|1|20524|piece1|0|1`);
  clickPiece();wardrobe.timers[1000]();await flush();
  assert(writes(wardrobe,'outfit').every(v=>v===outfitCommand),'A retry must reuse the absolute outfit command');
  assert.equal(wardrobe.elements['scene-navigation'].innerHTML,'','Navigation overtook a manual outfit update');
  const beforeRegularOutfitReads = reads(wardrobe,'outfit_state');
  wardrobe.timers[400]();await flush();
  assert.equal(reads(wardrobe,'outfit_state'),beforeRegularOutfitReads,'Fast outfit checks replace regular checks while pending');
  wardrobe.setWardrobe(inventory(0,true));wardrobe.timers[100]();await flush();
  assert.match(wardrobe.elements['outfit-pieces'].innerHTML,/disabled/,'Old acknowledgement unlocked a pending edit');
  wardrobe.setWardrobe(inventory(1,false,'ok',2));wardrobe.timers[100]();await flush();
  assert.match(wardrobe.elements['outfit-pieces'].innerHTML,/disabled/,'An outfit reply from a different session cannot settle the click');
  wardrobe.setWardrobe(inventory(1,false));wardrobe.timers[100]();await flush();
  assert.match(wardrobe.elements['outfit-pieces'].innerHTML,/aria-checked="false"/);
  assert(!wardrobe.elements['outfit-pieces'].innerHTML.includes(' disabled'));
  const afterOutfitReads = reads(wardrobe,'outfit_state');
  wardrobe.timers[100]();await flush();
  assert.equal(reads(wardrobe,'outfit_state'),afterOutfitReads,'A completed outfit edit stops polling faster');
  // Selecting another participant preserves the first person's starting rows.
  wardrobe.elements['outfit-participants'].listeners.click({target:{getAttribute:k=>k==='data-participant'?'20522':null}});
  assert.equal(wardrobe.elements['outfit-pieces'].innerHTML,'');
  wardrobe.elements['outfit-participants'].listeners.click({target:{getAttribute:k=>k==='data-participant'?'20524':null}});
  assert.match(wardrobe.elements['outfit-pieces'].innerHTML,/aria-checked="false"/);
  wardrobe.elements['outfit-toggle'].listeners.click();assert.equal(wardrobe.elements['outfit-panel'].style.display,'none');
  wardrobe.elements['outfit-toggle'].listeners.click();clickPiece();await flush();
  wardrobe.advanceTime(2100);
  wardrobe.timers[100]();await flush();
  assert.equal(reads(wardrobe,'outfit_state'),afterOutfitReads,'A slow outfit edit returns to normal polling');
  wardrobe.timers[400]();await flush();
  assert.equal(reads(wardrobe,'outfit_state'),afterOutfitReads+1,'Regular outfit checks resume after the fast window');
  wardrobe.elements['scene-exit'].listeners.click();await flush();
  assert.equal(wardrobe.elements['outfit-panel'].style.display,'none');
  assert.equal(wardrobe.elements['scene-tools'].style.display,'none');
  const manualWrites=writes(wardrobe,'outfit').length;wardrobe.timers[1000]();await flush();
  assert.equal(writes(wardrobe,'outfit').length,manualWrites,'Exit left outfit retries active');
  wardrobe.setWardrobe(inventory(2,true));wardrobe.timers[400]();await flush();
  assert.equal(wardrobe.elements['outfit-panel'].style.display,'none','Late outfit acknowledgement reopened a closed panel');
  const rebind=fixture();await rebind.start();await flush();
  const rebindClient=writes(rebind,'request')[0].split('|')[1];
  rebind.setState(`SZ2|${rebindClient}|1|playing|ok`);
  rebind.setNavigation(`SZ2|${rebindClient}|1|1|scenezoi.standing_idle|0|ok`);
  rebind.timers[250]();await flush();
  rebind.setWardrobe(`SZ2|${rebindClient}|1|1|0|ok|20524:${hex('Zoi')}:${hex(row(true))}`);
  rebind.timers[400]();await flush();
  rebind.elements['outfit-toggle'].listeners.click();
  rebind.limit('outfit',1);
  rebind.elements['outfit-pieces'].listeners.click({target:{getAttribute:k=>k==='data-piece'?'piece1':null}});await flush();
  assert.equal(writes(rebind,'outfit').length,1,'The edit must reach the throttled bridge before focus changes');
  rebind.setFocus('SZ2|2|none');rebind.timers[250]();await flush();
  rebind.setFocus(`SZ2|3|test.session|${rebindClient}|1|1|scenezoi.standing_idle|playing`);
  rebind.timers[250]();await flush();
  rebind.runDeferred();await flush();
  assert.equal(writes(rebind,'outfit').length,1,'A retry must not survive detaching and reopening the same scene');
  const personality=fixture();personality.start();await flush();
  const pc=writes(personality,'request').at(-1).split('|')[1];
  personality.setState(`SZ2|${pc}|1|playing|ok`);personality.timers[250]();await flush();
  personality.setNavigation(`SZ2|${pc}|1|1|example.standing_idle|0|ok`);personality.timers[250]();await flush();personality.timers[300]();await flush();
  personality.setWardrobe(`SZ2|${pc}|1|1|0|ok|20524:${hex('ZoÃ«')}:${hex('none')}+20522:${hex('Jonovan')}:${hex('none')}`);
  personality.timers[400]();await flush();
  const metadata=[['example.pleasure_face','Pleasure face','female'],['example.downer','Downer','female'],['example.grinning_face','Grinning face','female'],['example.troubled_face','Troubled face','female'],['example.confident','Confident','male']].map(([id,label,body])=>`${hex(id)}:${hex(label)}:${body}`).join('+');
  const ps=(ack,set='example.pleasure_face',rev=1,code='ok',available=metadata)=>`SZ2|${pc}|1|${rev}|${ack}|${code}|20524:${hex('ZoÃ«')}:female:${hex(set)||'00'}:00+20522:${hex('Jonovan')}:male:${available==='none'?'00':hex('example.confident')}:00|${available}`;
  personality.setPersonality(ps(0));personality.timers[450]();await flush();
  assert.equal(reads(personality,'personality_state'),0,'Closed Personality must leave expression state alone');
  personality.elements['outfit-toggle'].listeners.click();
  personality.elements['view-options'].listeners.click();
  personality.timers[450]();await flush();
  assert.equal(personality.elements['outfit-title'].textContent,'Personality Management');
  assert.equal(personality.elements['outfit-pieces'].style.display,'none');
  assert.equal(personality.elements['personality-fields'].style.display,'block');
  assert.equal((personality.elements['expression-choices'].innerHTML.match(/data-expression=/g)||[]).length,4);
  assert.equal(personality.elements['expression-choices'].style.display,'none');
  personality.elements['expression-set'].listeners.click();
  assert.equal(personality.elements['expression-choices'].style.display,'block');
  personality.elements['expression-choices'].listeners.click({target:{getAttribute:k=>k==='data-expression'?'example.downer':null}});await flush();
  assert.equal(personality.elements['expression-choices'].style.display,'none');
  const pp=writes(personality,'personality').at(-1);assert.equal(pp,`SZ2|${pc}|1|personality2|1|20524|${hex("example.downer")}|1`);
  personality.timers[1000]();await flush();assert.equal(writes(personality,'personality').at(-1),pp);
  personality.setPersonality(ps(0));personality.timers[450]();await flush();
  assert(personality.elements['expression-set'].disabled,'Old acknowledgement must not finish a pending preference');
  personality.elements['outfit-close'].listeners.click();
  personality.setPersonality(ps(1,'example.downer'));personality.timers[450]();await flush();
  const expressionReads = reads(personality,'personality_state');
  personality.timers[450]();await flush();
  assert.equal(reads(personality,'personality_state'),expressionReads,'A hidden expression edit can finish and stop polling');
  personality.elements['view-options'].listeners.click();
  assert.equal(personality.elements['expression-set'].textContent,'Downer');assert(!personality.elements['expression-set'].disabled);
  personality.setPersonality(ps(0));personality.timers[450]();await flush();
  assert.equal(personality.elements['expression-set'].textContent,'Downer','An older preference packet rolled back the acknowledged selection');
  personality.setPersonality(ps(1,'example.confident'));personality.timers[450]();await flush();
  assert.equal(personality.elements['expression-set'].textContent,'Downer','A mismatched-body definition was accepted');
  personality.elements['outfit-participants'].listeners.click({target:{getAttribute:k=>k==='data-participant'?'20522':null}});
  assert.equal((personality.elements['expression-choices'].innerHTML.match(/data-expression=/g)||[]).length,1);
  assert.match(personality.elements['expression-choices'].innerHTML,/Confident/);
  personality.setPersonality(ps(1,'',1,'ok','none'));personality.timers[450]();await flush();
  assert(personality.elements['expression-set'].disabled);assert.equal(personality.elements['expression-set'].textContent,'No expression sets available');
  assert.match(personality.elements['personality-status'].textContent,/No expression sets installed/);
  const extra=metadata+'+'+hex('designer tongue set')+':'+hex('Designer <custom>')+':male';
  personality.setPersonality(ps(1,'example.downer',1,'ok',extra));personality.timers[450]();await flush();
  assert.match(personality.elements['expression-choices'].innerHTML,/Designer &lt;custom>/,'Runtime installed definition was not added');
  personality.elements['outfit-toggle'].listeners.click();
  assert.equal(personality.elements['personality-fields'].style.display,'none');
  assert.equal(personality.elements['outfit-title'].textContent,'Outfit Management');
  personality.elements['view-options'].listeners.click();personality.elements['scene-exit'].listeners.click();await flush();
  assert.equal(personality.elements['outfit-panel'].style.display,'none');
  personality.setPersonality(ps(1));personality.timers[450]();await flush();assert.equal(personality.elements['outfit-panel'].style.display,'none');
    // Exercise the actual combined app/task/outfit layout and native hit rectangle.
    const tasksUI=fixture();tasksUI.start();await flush();
    const tc=writes(tasksUI,'request').at(-1).split('|')[1];
    tasksUI.setState(`SZ2|${tc}|1|playing|ok`);tasksUI.timers[250]();await flush();
    tasksUI.setNavigation(`SZ2|${tc}|1|1|scenezoi.standing_idle|0|ok`);tasksUI.timers[250]();await flush();tasksUI.timers[300]();await flush();
    tasksUI.elements['view-options'].listeners.click();
    const oldLeft=parseFloat(tasksUI.elements['outfit-panel'].style.left);
    const taskRow={participant_id:'1',participant_name:'Zoi',task_id:'spell',label:'Spell',percent:50,value:45,maximum:90,color:'#3185c3',track_color:'#bfbfbf',text_color:'#222222'};
    function taskFrame(rows,n){return `SZ2|${tc}|1|1|${n}|`+Buffer.from(JSON.stringify({rows})).toString('hex');}
    tasksUI.setTasks(taskFrame([taskRow],1));tasksUI.timers[150]();await flush();
    assert.equal(parseFloat(tasksUI.elements['outfit-panel'].style.left),oldLeft+142);
    assert(tasksUI.rects.at(-1)[2]>=tasksUI.root.offsetWidth*2+152);
    const dock = tasksUI.elements['scene-addon-actions'];
    const config = tasksUI.elements['outfit-panel'];
    const bottomDock = tasksUI.elements['scene-addon-bottom-actions'];
    dock.style.display = 'flex';
    bottomDock.style.display = 'flex';
    for (const tab of ['scene-settings','outfit-toggle','view-options']) {
      tasksUI.elements[tab].listeners.click();
      const configRight = parseFloat(config.style.left) + parseFloat(config.style.width);
      assert.equal(parseFloat(dock.style.left), configRight + 10,
        'The dock goes after the task tray and whichever configuration pane is open');
      assert.equal(tasksUI.rects.at(-1)[2], configRight + 10 + dock.offsetWidth,
        'The native hit rectangle ends at the dock');
      assert.equal(parseFloat(bottomDock.style.left), configRight + 10);
      assert.equal(parseFloat(bottomDock.style.top) + bottomDock.offsetHeight, tasksUI.root.offsetHeight,
        'The lower dock follows the bottom right of all visible panes');
      assert(parseFloat(bottomDock.style.top) >= parseFloat(dock.style.top) + dock.offsetHeight,
        'The two independent docks cannot overlap');
      assert(bottomDock.offsetHeight < bottomDock.naturalHeight, 'The bottom dock caps its height for scrolling');
    }
    tasksUI.elements['outfit-close'].listeners.click();
    assert.equal(parseFloat(dock.style.left), tasksUI.root.offsetWidth + 142 + 10,
      'Closing configuration docks actions after the task tray');

    bottomDock.setAttribute('data-panel-layout','full');
    tasksUI.elements['scene-settings'].listeners.click();
    const settingsRight = parseFloat(config.style.left) + parseFloat(config.style.width);
    const topDockLeft = parseFloat(dock.style.left), groupDockLeft = parseFloat(bottomDock.style.left);
    assert.equal(Math.min(topDockLeft, groupDockLeft), settingsRight + 10);
    assert(topDockLeft + dock.offsetWidth <= groupDockLeft || groupDockLeft + bottomDock.offsetWidth <= topDockLeft,
      'The full-height panel sits beside other add-on controls');
    assert.equal(bottomDock.offsetWidth,136);
    assert.equal(bottomDock.offsetHeight,tasksUI.root.offsetHeight);
    assert.equal(parseFloat(bottomDock.style.top),0,'The multi-wearer list starts at the Scene Mode panel top');
    assert.equal(tasksUI.rects.at(-1)[2],Math.max(topDockLeft+dock.offsetWidth,groupDockLeft+bottomDock.offsetWidth));

    dock.style.display = 'none';
    tasksUI.root.offsetWidth=360;
    tasksUI.root.offsetHeight=380;
    tasksUI.elements['outfit-toggle'].listeners.click();
    assert.equal(bottomDock.offsetWidth,136,'Resizing Scene Mode keeps the list width fixed');
    assert.equal(bottomDock.offsetHeight,380,'Resizing Scene Mode resizes the list to match its height');
    assert.equal(parseFloat(bottomDock.style.left),parseFloat(config.style.left)+parseFloat(config.style.width)+10,
      'The list stays next to the open customization tab');

    bottomDock.setAttribute('data-panel-layout','solo');
    bottomDock.naturalHeight=104;
    tasksUI.elements['view-options'].listeners.click();
    assert.equal(bottomDock.offsetWidth,80);
    assert.equal(bottomDock.offsetHeight,104,'Standalone controls only occupy their content height');
    assert.equal(parseFloat(bottomDock.style.top)+bottomDock.offsetHeight,tasksUI.root.offsetHeight,
      'Standalone controls align to the bottom when customization is open');
    assert.equal(parseFloat(bottomDock.style.left),parseFloat(config.style.left)+parseFloat(config.style.width)+10);

    dock.style.display = 'none';
    bottomDock.style.display = 'none';
    tasksUI.elements['outfit-toggle'].listeners.click();
    tasksUI.root.offsetHeight=510;tasksUI.root.offsetWidth=350;
    tasksUI.timers[150]();await flush();
    assert.equal(tasksUI.elements['scene-tasks'].style.height,'510px');
    assert.equal(parseFloat(tasksUI.elements['outfit-panel'].style.left),350+10+142);
    tasksUI.setTasks(taskFrame([],2));tasksUI.timers[150]();await flush();
    assert.equal(parseFloat(tasksUI.elements['outfit-panel'].style.left),360);
    tasksUI.elements['scene-exit'].listeners.click();await flush();assert.equal(tasksUI.elements['scene-tasks'].style.display,'none');
    console.log('Combined panels passed: task tray priority, configuration shift/return, external dock placement, resize, hit bounds and Exit.');
  const transitionUI=fixture();transitionUI.start();await flush();
  const trc=writes(transitionUI,'request').at(-1).split('|')[1];
  transitionUI.catalog.nodes['example.transition']={id:'example.transition',label:'Transition',kind:'transition',destination:'example.standing_idle',navigation:[{id:'should_not_show',target:'example.standing_idle'}]};
  transitionUI.setState(`SZ2|${trc}|1|playing|ok`);transitionUI.timers[250]();await flush();
  transitionUI.setNavigation(`SZ2|${trc}|1|1|example.transition|0|ok`);transitionUI.timers[250]();await flush();transitionUI.timers[300]();await flush();
  assert.equal(transitionUI.elements['scene-navigation'].innerHTML,'');assert.match(transitionUI.elements['scene-status'].textContent,/Transition in progress/);
  const attempts=writes(transitionUI,'navigation').length;
  transitionUI.elements['scene-navigation'].listeners.click({target:{getAttribute:()=> 'should_not_show'}});await flush();assert.equal(writes(transitionUI,'navigation').length,attempts);
  assert.equal(transitionUI.elements['speed-up'].disabled,false);transitionUI.elements['speed-up'].listeners.click();await flush();assert(writes(transitionUI,'playback').length>0);
  transitionUI.setNavigation(`SZ2|${trc}|1|2|example.standing_idle|0|ok`);transitionUI.timers[250]();await flush();transitionUI.timers[300]();await flush();assert.match(transitionUI.elements['scene-navigation'].innerHTML,/Bow/);
  transitionUI.elements['scene-exit'].listeners.click();await flush();assert.equal(writes(transitionUI,'request').at(-1).split('|').at(-1),'exit');
  console.log('Transition UI passed: hidden/locked navigation, live speed controls, automatic destination reappearance and Exit.');
  console.log('Personality UI passed: exclusive panels, native participant selector, four female/one male options, absolute preference retries, stale acknowledgements, selection isolation and Exit closure.');
  console.log('Outfit controls passed: UTF-8/escaped starting items, participant selection, absolute/retried toggles, stale acknowledgement, attached hit bounds, close/reopen and immediate Exit closure.');
  console.log('Controls checks passed: 20 sessions, separate heartbeats, stable command retries, stale acknowledgements, pending Exit, transient write failure, persistent native view, focus/hover release.');
}
run().catch(e=>{console.error(e);process.exitCode=1;});

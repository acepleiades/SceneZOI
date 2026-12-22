require('./fixtures/localization.cjs');
const fs=require('fs'),vm=require('vm'),assert=require('node:assert/strict'),path=require('path');
const base=path.join(__dirname,'../modkit/SceneZOI_93C44199/ui');
const receiver=fs.readFileSync(path.join(base,'scenezoi/demo-entry.js'),'utf8');
const launcher=fs.readFileSync(path.join(base,'scenezoi-starter/app.js'),'utf8');
// The native menu filters objects before Lua can inspect the furniture.
const manifest=JSON.parse(fs.readFileSync(path.join(base,'scenezoi-starter/uimod_manifest.json'),'utf8'));
const furnitureTrigger=manifest.triggers.find(t=>t.id==='scenezoi_furniture'&&t.target==='object');
for(const kind of ['Bed','Sofa','ShowerBooth'])assert.ok(furnitureTrigger.filter.objectCategory.includes(kind),kind);
async function flush(){for(let i=0;i<45;i++)await Promise.resolve();}
function fixture(controlled='1',body={1:'Male',2:'Male',3:'Female',4:'Female'},fault={}){
 const values={state:'SZ2|none|0|idle|ok',selection_request:'SZ2|old|open|1',selection_host_ready:'SZ2|host|ready|none'};
 if(fault.delayedReceiver){values.selection_ui_ready='SZ2|host|ready|ui.old|launcher.99.1';values.selection_launcher_ready='SZ2|launcher.99.1|ready|ui.old|old';}
 const starts=[],declines=[],declineTokens=[],notices=[],toasts=[],reads=[],pairChoices=[];let available=true,activate,timer,visible=false,hides=0,tick=0;const retries=[];
 function cli(command,p){
  if(command==='toast.show'){toasts.push(p);return Promise.resolve({data:{}});}
  if(command==='entity.get_possessed')return Promise.resolve({data:{entity_id:controlled}});
  if(command==='entity.get_character_info')return Promise.resolve({data:{gender:body[p.entity_id],growth_step:'Youth'}});
  if(command==='uimod.cfg_save'){
   if(p.key==='selection_handoff'&&fault.limitReport>0){fault.limitReport--;return Promise.resolve({success:false,message:'Request limit exceeded'});}
   if(p.key==='selection_handoff'&&fault.noDiagnostics)return Promise.reject(new Error('Diagnostic channel unavailable'));
   if(p.key==='selection_ui_ready'&&fault.readyWrites>0){fault.readyWrites--;return Promise.resolve({success:false,message:'Temporary write failure'});}
   if(p.key==='selection_pair'&&fault.pairWrites>0){fault.pairWrites--;return Promise.resolve({success:false,message:'Temporary write failure'});}
   values[p.key]=p.value;return Promise.resolve({data:{}});
  }
  if(command==='uimod.cfg_load'){
   reads.push(p.key);
   if(p.key==='selection_host_ready'&&fault.hostReads>0){fault.hostReads--;return Promise.resolve({success:false,message:'Request limit exceeded'});}
   if(p.key==='selection_request'&&fault.requestReads>0){fault.requestReads--;return Promise.resolve({success:false,message:'Temporary read failure'});}
   if(!(p.key in values))return Promise.resolve({success:false,message:'Key not found: '+p.key});
   return Promise.resolve({data:{value:values[p.key]}});
  }
  throw Error(command);
 }
 const common={Promise,Math,JSON,String,Number,Set,Error,Date:{now:()=>++tick}};
 const c={...common,wf:{MOD_ID:'mod'},window:null,setTimeout:f=>retries.push(f),
  SceneZOIControls:{bootId:'ui.new',refreshCatalog:()=>fault.catalogFailure?Promise.reject(new Error('Bad catalog')):Promise.resolve(),available:()=>available,sceneActive:()=>!available,decline:(id,token)=>{declines.push(id);declineTokens.push(token);},reject:(...a)=>notices.push(a),start:e=>{starts.push(e);return Promise.resolve(true);},chooseFurniturePair:choices=>{pairChoices.push(choices);return Promise.resolve(fault.pairChoice===undefined?choices[0].id:fault.pairChoice);}},
  inzoi:{cli:{execute:cli}},setInterval:(f,t)=>{assert.equal(t,200);timer=f;}};
 if(fault.limitCatalog)c.SceneZOIControls.refreshCatalog=()=>fault.limitCatalog-- > 0 ? Promise.reject(Error('Request limit exceeded')) : Promise.resolve();
 c.window=c;function startReceiver(){vm.runInNewContext(receiver,c);}
 if(!fault.delayedReceiver)startReceiver();
 const l={...common,setTimeout:(f)=>retries.push(f),inzoi:{cli:{execute:cli},trigger:{onActivated:f=>activate=f},view:{hide:()=>{visible=false;hides++;}}}};
 vm.runInNewContext(launcher,l);
 return {activate:(id=controlled,kind='scenezoi_demo')=>{if(visible){visible=false;return Promise.resolve();}visible=true;return activate({triggerId:kind,targetEntityId:id});},
  poll:()=>timer(),set:(kind,ids,node='scenezoi.standing_idle',roles='female:3+male:1',bed='none',pair='none',mode='none')=>values.selection_state=['SZ2',values.selection_request.split('|')[1],kind,ids,node,roles,bed,pair,'none',mode].join('|'),
  starts,declines,declineTokens,notices,toasts,reads,pairChoices,setPairChoices:choices=>{values.selection_state=['SZ2',values.selection_request.split('|')[1],'choosing_pair','none','none','none','50','none',Buffer.from(JSON.stringify(choices),'utf8').toString('hex')].join('|');},get pairReply(){return values.selection_pair;},advanceTime:ms=>{tick+=ms;},setRequest:raw=>{values.selection_request=raw;},idle:()=>{available=true;},restartHost:(name='nextHost')=>{values.selection_host_ready='SZ2|'+name+'|ready|none';values.selection_ui_ready='none';},retry:()=>retries.splice(0).forEach(f=>f()),get request(){return values.selection_request;},get handoff(){return values.selection_handoff;},get ready(){return values.selection_ui_ready;},get launcher(){return values.selection_launcher_ready;},startReceiver,get hides(){return hides;},setPhase:phase=>{values.state='SZ2|session|1|'+phase+'|ok';},busy:()=>{available=false;values.state='SZ2|session|1|playing|ok';}};
}
async function boot(f){
 await flush();
 for(let i=0;i<5 && !f.hides;i++){await f.poll();f.retry();await flush();}
 assert.equal(f.hides,1,'The launcher hides only once the current receiver acknowledges it');
 assert.equal(f.launcher.split('|')[2],'ready');
 assert.equal(f.launcher.split('|')[3],'ui.new');
 return f;
}
async function run(){
 const startup=fixture('1',undefined,{delayedReceiver:true});await flush();
 assert.equal(startup.hides,0,'An acknowledgement left by the previous UI cannot finish startup');
 assert.equal(startup.launcher.split('|')[2],'waiting');
 startup.startReceiver();await boot(startup);
 for(const fault of [{requestReads:1},{readyWrites:1}]){
  const f=fixture('1',undefined,fault);await flush();assert.equal(f.ready,undefined);
  await boot(f);assert.equal(f.ready,'SZ2|host|ready|ui.new|'+f.launcher.split('|')[1],'Failed readiness work must retry for the same host');
  await f.poll();await flush();assert.equal(f.starts.length,0,'A retried handshake must still discard the stale boot request');
  await f.activate();await f.poll();f.set('selected','1+3');await f.poll();await flush();assert.equal(f.starts.length,1);
 }
 for(const [name,control,ids,node,roles] of [
  ['MF','1','1+3','scenezoi.standing_idle',{male:'1',female:'3'}],
  ['FM','3','3+1','scenezoi.standing_idle',{female:'3',male:'1'}]]){
  const f=await boot(fixture(control));await f.activate();await flush();await f.poll();await flush();
  assert(f.request.includes('|open|'+control));assert.equal(f.hides,2);assert.equal(f.starts.length,0);
  f.set('selected',ids,node,Object.entries(roles).map(([role,id])=>role+':'+id).join('+'));await f.poll();await flush();assert.equal(f.starts.length,1,name);assert.equal(f.starts[0].node,node);assert.deepEqual(JSON.parse(JSON.stringify(f.starts[0].bindings)),roles);
 }
 for(const [fault,roles,expected] of [
  [{},'a:1+b:3','written'],[{},'a:1','incomplete_bindings'],[{},'a:1+b:1','invalid_bindings'],
  [{catalogFailure:true},'a:1+b:3','catalog_failed'],[{noDiagnostics:true},'a:1+b:3',null]
 ]){
  const probe=await boot(fixture('1',undefined,fault));
  await probe.activate();probe.set('selected','1+3','test.greeting',roles);await probe.poll();await flush();
  const token=probe.request.split('|')[1];
  if(expected)assert.equal(probe.handoff,'SZ2|'+token+'|'+expected+'|none|ui.new');
  if(!expected || expected==='written')assert.equal(probe.starts[0].picker_id,token);
  else{assert.equal(probe.starts.length,0);assert.equal(probe.declines.length,1);}
 }
 for(const expire of ['none','host','request','exhausted']){
  const f=await boot(fixture('26919',undefined,{limitCatalog:expire==='exhausted'?6:1,limitReport:2}));
  await f.activate('27153','scenezoi_furniture');await f.poll();
  f.set('opening','none');
  const before=f.reads.length;await f.poll();
  assert.deepEqual(f.reads.slice(before),['selection_request','selection_state']);
  f.set('selected','26919+26921','scenezoi.shower_idle','female:26921+male:26919','27153');
  const first=f.poll();await flush();
  if(expire==='host')f.restartHost();
  if(expire==='request')f.setRequest('SZ2|new.pick|open|26919|27153');
  for(let i=0;i<4;i++){f.retry();await flush();}
  await first;await flush();
  assert.equal(f.starts.length,expire==='none'?1:0,expire);
  assert.ok(f.handoff.includes(expire==='none'?'|written|':'|catalog_failed|'));
  if(expire==='none'){
   const read=f.starts[0].readPossession;
   let attempts=0;
   const job=read(()=>++attempts===1?Promise.reject(Error('요청 제한 초과')):Promise.resolve('26919'));
   await flush();f.retry();await flush();assert.equal(await job,'26919');
   await f.poll();assert.equal(f.starts.length,1,'No duplicate after a delayed first pick');
  }
 }
 const bed=await boot(fixture());await bed.activate('50','scenezoi_furniture');await bed.poll();await flush();assert(bed.request.endsWith('|1|50'));
 bed.set('selected','1+3','scenezoi.bed_single_idle','male:1+female:3','50');await bed.poll();await flush();assert.equal(bed.starts[0].furniture,'50');assert.equal(bed.starts[0].node,'scenezoi.bed_single_idle');
 const sofa=await boot(fixture());await sofa.activate('50','scenezoi_furniture');await sofa.poll();await flush();
 sofa.set('selected','1+3','author.sofa_idle','male:1+female:3','50','right_pair');await sofa.poll();await flush();assert.equal(sofa.starts[0].furniture_pair_id,'right_pair','Keep the selected physical pair through the UI handoff');
 const choice=await boot(fixture('1',undefined,{pairChoice:'right'}));await choice.activate('50','scenezoi_furniture');await choice.poll();await flush();
 choice.setPairChoices([{id:'left',label:'左側の座席'},{id:'right',label:'右側の座席'}]);await choice.poll();await flush();assert(choice.pairReply.endsWith('|choose|right'));assert.equal(choice.starts.length,0);
 await choice.poll();await flush();assert.equal(choice.pairChoices.length,1,'An unchanged pending choice packet cannot reopen the chooser');
 choice.set('selected','1+3','author.sofa_idle','male:1+female:3','50','right');await choice.poll();await flush();assert.equal(choice.starts[0].furniture_pair_id,'right');
 for(const pairChoice of ['right',null]){
  const retryChoice=await boot(fixture('1',undefined,{pairChoice,pairWrites:1}));await retryChoice.activate('50','scenezoi_furniture');await retryChoice.poll();
  retryChoice.setPairChoices([{id:'left',label:'Left seats'},{id:'right',label:'Right seats'}]);await retryChoice.poll();await flush();
  assert.equal(retryChoice.pairReply,undefined,'A failed reply is not a confirmed seat selection');
  await retryChoice.poll();await flush();assert(retryChoice.pairReply.endsWith(pairChoice?'|choose|right':'|cancel'));
  assert.equal(retryChoice.pairChoices.length,1,'Retry the same reply without reopening the chooser or needing a second click');
 }
 for(const code of ['sofa_unavailable','sofa_no_starting_scene']){
  const denied=await boot(fixture());await denied.activate('50','scenezoi_furniture');await denied.poll();denied.set('unavailable',code,'none','none','50');
  for(let i=0;i<4;i++){await denied.poll();await flush();}
  assert.equal(denied.starts.length,0);assert.equal(denied.notices.length,0,'An unavailable sofa does not open a Dismiss notice');assert.equal(denied.declines.length,1,'Release picker focus once');
 }
 const ff=await boot(fixture('3'));await ff.activate();await ff.poll();ff.set('unavailable','no_starting_scene');await ff.poll();await flush();assert.equal(ff.starts.length,0);assert.equal(ff.declines.length,1);assert.equal(ff.declineTokens[0],ff.request.split('|')[1]);
 const cold=await boot(fixture());const readyBefore=cold.launcher;cold.restartHost();
 await cold.poll();
 assert.equal(cold.launcher,readyBefore,'The hidden launcher need not run to reconnect to a new Lua host');
 assert.equal(cold.ready,'SZ2|nextHost|ready|ui.new|'+readyBefore.split('|')[1]);
 cold.restartHost('thirdHost');
 const firstClick=cold.activate();await flush();assert.equal(cold.request,'SZ2|old|open|1','Cold entry must wait for receiver readiness');
 await cold.poll();await flush();cold.retry();await firstClick;await flush();assert(cold.request.includes('|open|1'),'The original click must complete without another activation');
 const wrong=await boot(fixture());await wrong.activate('3');await flush();assert.equal(wrong.request,'SZ2|old|open|1');assert.equal(wrong.hides,2);
 const busy=await boot(fixture());busy.busy();await busy.activate();assert.equal(busy.request,'SZ2|old|open|1');assert.equal(busy.hides,2);assert.equal(busy.toasts.length,1);assert.match(busy.toasts[0].message,/already in progress/);
 for(const phase of ['preparing','exiting']){const f=await boot(fixture());f.busy();f.setPhase(phase);await f.activate();assert.equal(f.toasts.length,1);assert.equal(f.request,'SZ2|old|open|1');}
 const quietFault={};const quiet=await boot(fixture('1',undefined,quietFault));quiet.busy();quiet.setRequest('SZ2|while.busy|open|1|none');
 const firstReads=quiet.reads.length;await quiet.poll();
 assert.equal(quiet.handoff,'SZ2|while.busy|controls_busy|none|ui.new');
 assert.deepEqual(quiet.reads.slice(firstReads),['selection_request'],'Active scenes keep draining picker requests without three reads per tick');
 quiet.idle();await quiet.poll();quiet.set('selected','1+3');await quiet.poll();
 assert.equal(quiet.starts.length,0,'A request made during a scene cannot open after Exit');
 quiet.busy();quiet.advanceTime(1000);await quiet.poll();
 assert(quiet.reads.slice(-3).includes('selection_host_ready'),'Still check for host changes during an active scene');
 quietFault.hostReads=1;quiet.advanceTime(1000);await quiet.poll();
 const afterRejection=quiet.reads.length;quiet.advanceTime(200);await quiet.poll();
 assert.deepEqual(quiet.reads.slice(afterRejection),['selection_request'],'Throttling must not increase active picker readiness polling');
 const failed=await boot(fixture());await failed.activate();await failed.poll();failed.set('error','gameplay_group_changed');await failed.poll();await flush();assert.equal(failed.starts.length,0);assert.equal(failed.declines.length,1);
 const solo=await boot(fixture());await solo.activate();await solo.poll();
 solo.set('selected','1','other.hub','solo:1','none','none','solo');await solo.poll();await flush();
 assert.equal(solo.starts[0].solo_launcher,true,'Carry the default launcher mode to Start');
 for(const cancel of [false,true]){
  const f=await boot(fixture());
  f.setRequest('SZ2|old.pick|open|1|none');
  await f.poll();f.set('selecting','none');await f.poll();
  if(cancel){f.setRequest('SZ2|old.pick|cancel');await f.poll();}
  f.setRequest('SZ2|new.pick|open|1|none');
  f.set('selected','1','scenezoi.solo_idle_male','male:1');
  await f.poll();
  assert.equal(f.starts.length,1,'A stale picker cannot block the next solo start');
  assert.equal(f.starts[0].node,'scenezoi.solo_idle_male');
  assert.deepEqual(f.declineTokens,['old.pick']);
 }
 const doubleOpen=await boot(fixture());
 doubleOpen.setRequest('SZ2|first.pick|open|1|none');
 await doubleOpen.poll();doubleOpen.set('opening','none');await doubleOpen.poll();
 doubleOpen.setRequest('SZ2|ignored.pick|open|1|none');
 await doubleOpen.poll();
 doubleOpen.setRequest('SZ2|first.pick|open|1|none');
 doubleOpen.set('selected','1','scenezoi.solo_idle_male','male:1');
 doubleOpen.setRequest('SZ2|ignored.pick|open|1|none');
 await doubleOpen.poll();
 assert.equal(doubleOpen.starts.length,1,'Ignore a newer open until the host accepts it');
 const repeated=await boot(fixture());
 for(let n=0;n<8;n++){
  const old=repeated.request;await repeated.activate();await flush();assert.notEqual(repeated.request,old,'Every single native activation must write a new request');
  await repeated.poll();repeated.set('cancelled','none');await repeated.poll();await flush();
 }
 assert.equal(repeated.hides,9);assert.equal(repeated.declines.length,8);
 for(const ids of ['1','1+1','3+1','1+2','1+3+4','1+2+3','1+2+3+4']){
  const f=await boot(fixture());await f.activate();await f.poll();f.set('selected',ids);await f.poll();await flush();assert.equal(f.starts.length,0,ids);
 }
 for(const [ids,roles] of [['1','solo:1'],['1+2','first:1+second:2'],['3+4','first:3+second:4'],['1+3+4','one:1+two:3+three:4'],['1+2+3','one:1+two:2+three:3']]){const f=await boot(fixture(ids[0]));await f.activate();await flush();await f.poll();f.set('selected',ids,'other.hub',roles);await f.poll();await flush();assert.equal(f.starts.length,1);assert.equal(f.starts[0].node,'other.hub');assert.equal(f.starts[0].solo_launcher,false);}
 console.log('Demo entry passed: separate launcher/receiver, eight single native activations, discovered MF/MM/FF/MFF/MMF roles accepted; unavailable scenes declined, self-only preflight, busy guard/group change, stale boot request and cancellation.');
}
run().catch(e=>{console.error(e);process.exitCode=1;});

require('./fixtures/localization.cjs');
const fs=require('node:fs'),vm=require('node:vm'),assert=require('node:assert/strict');
const base='modkit/SceneZOI_93C44199/ui/scenezoi/';
const listeners={},classes=new Set(),reports=[],hovers=[],timers={};
let state={blocked:false,pause_reasons:[]},blurred=0,requests=0,resolvePoll=null,saved=0,now=0;
let cameraMode='ShoulderView', cameraRequests=0;
// The scaffold can reveal the document before app.js runs, even on a clean install.
const startup=fs.readFileSync(base+'index.html','utf8').match(/<div id="app-root"[^>]*style="[^"]*visibility:\s*(hidden)\b[^"]*"/);
assert(startup,'The session panel must start hidden in the markup, before the first paint');
const root={id:'app-root',style:{visibility:startup[1]},offsetLeft:100,offsetTop:200,offsetWidth:320,offsetHeight:410,
 classList:{toggle(name,on){on?classes.add(name):classes.delete(name);}},_saveWindowState(){saved++;},setAttribute(k,v){this[k]=v;},appendChild(el){el.parentNode=this;}};
const document={getElementById:id=>id==='app-root'?root:null,createElement:()=>({classList:{add(){},remove(){}},setAttribute(k,v){this[k]=v;}}),activeElement:{blur(){blurred++;}},
 addEventListener(name,fn){(listeners[name]??=[]).push(fn);},dispatchEvent(e){emit(e.type,e.target||document,e);}};
const ctx={document,window:{},inzoi:{view:{setContentRect(...args){reports.push(args);},hover(v){hovers.push(v);}},
 cli:{execute(command){
   if(command==='camera.get_view'){cameraRequests++;return Promise.resolve({success:true,data:{camera_mode:cameraMode}});}
   assert.equal(command,'ui.get_blocking');requests++;if(resolvePoll===true)return new Promise(r=>resolvePoll=r);return Promise.resolve({success:true,data:state});
 }}},
 setInterval(fn,ms){timers[ms]=fn;},MouseEvent:function(type){this.type=type;this.clientX=0;this.clientY=0;},JSON,Promise,Date:{now(){return now;}}};
function emit(type,target,fields={}){let stopped=false;const event={type,target,...fields,preventDefault(){},stopImmediatePropagation(){stopped=true;}};
 for(const fn of listeners[type]||[]){fn(event);if(stopped)break;}return stopped;}
async function flush(){for(let i=0;i<15;i++)await Promise.resolve();}
vm.runInNewContext(fs.readFileSync(base+'panel-state.js','utf8'),ctx);
(async()=>{
 await flush();assert(!classes.has('scene-menu-blocked'));
 ctx.inzoi.view.setContentRect(100,200,320,410);
 assert.deepEqual(reports.at(-1),[-10000,-10000,1,1],'Startup must not intercept input');
 root.style.visibility='visible';
 ctx.inzoi.view.setContentRect(100,200,320,410);assert.deepEqual(reports.at(-1),[100,200,320,410]);
 // Simulate a late native injected hide button with an icon as the click target.
 const hide={id:'hide-btn',parentNode:root},icon={parentNode:hide},restore={id:'scene-restore',parentNode:root};
 assert(emit('mousedown',icon));assert(emit('mouseup',icon));assert(emit('click',icon));
 assert(classes.has('scene-compact'));assert.equal(root._savedW,320);assert.equal(root._savedH,410);
 root.offsetWidth=48;root.offsetHeight=48;
 // Attached panel/scaffold bounds must collapse to just the restore tab.
 ctx.inzoi.view.setContentRect(0,0,1000,900);assert.deepEqual(reports.at(-1),[100,200,48,48]);
 for(let i=0;i<100;i++){timers[125]();await flush();}
 assert(classes.has('scene-compact'),'Polling never reopens a deliberately hidden panel');
 assert(emit('click',restore));assert(!classes.has('scene-compact'));
 root.offsetWidth=320;root.offsetHeight=410;
 ctx.inzoi.view.setContentRect(100,160,800,450);assert.deepEqual(reports.at(-1),[100,160,800,450]);
 state={blocked:true,primary_kind:'modal_ui',input_block_ui_type:'GameMenu'};timers[125]();await flush();
 assert(classes.has('scene-menu-blocked'));assert.deepEqual(reports.at(-1),[-10000,-10000,1,1]);
 assert.equal(root['aria-disabled'],'true');ctx.inzoi.view.hover(true);assert.equal(hovers.at(-1),false);
 assert.equal(ctx.window.SceneZOIPanel.snapshot().menu_mode,'blocked');
 assert(!classes.has('scene-menu-hidden'),'Game Menu leaves the panel visible');
 for(const id of ['scene-exit','resize-handle','outfit-toggle','scene-tasks','scene-addon-actions','scene-addon-bottom-actions']){
   const control={id,parentNode:root};
   for(const name of ['mousedown','mouseup','click','wheel','keydown','keyup','contextmenu'])assert(emit(name,control),id+' '+name);
 }
 emit('click',icon);assert(!classes.has('scene-compact'),'Native hide cannot run behind a menu');
 // The native Game Menu remains visible and owns pause under both confirmations.
 for(const primary_detail of ['GameMenu_LobbyButton','GameMenu_QuitButton']){
   state={blocked:true,primary_kind:'popup',primary_detail,input_block_ui_type:'GameMenu',
     esc_stack_remains:true,pause_reasons:['CommonPopup','GameMenu']};
   timers[125]();await flush();
   assert(classes.has('scene-menu-blocked')&&!classes.has('scene-menu-hidden'));
   assert(emit('click',{id:'scene-exit',parentNode:root}));
   assert.deepEqual(reports.at(-1),[-10000,-10000,1,1]);
 }
 // Options records GameMenu as the input owner but adds the GameOption pause.
 root.style.visibility='visible';
 state={blocked:true,primary_kind:'modal_ui',primary_detail:'GameMenu',input_block_ui_type:'GameMenu',
   esc_stack_remains:true,pause_reasons:['GameMenu','GameOption']};
 timers[125]();await flush();
 assert(!classes.has('scene-menu-blocked')&&classes.has('scene-menu-hidden'));
 assert.equal(ctx.window.SceneZOIPanel.snapshot().menu_mode,'hidden');
 assert(emit('keydown',{id:'scene-exit',parentNode:root}));
 assert.deepEqual(reports.at(-1),[-10000,-10000,1,1]);
 assert.equal(root.style.visibility,'visible','Options presentation must not overwrite session visibility');
 state={blocked:true,primary_kind:'modal_ui',input_block_ui_type:'GameMenu',pause_reasons:['GameMenu']};
 timers[125]();await flush();
 assert(classes.has('scene-menu-blocked')&&!classes.has('scene-menu-hidden'),'Options Back restores the visible, input-blocked panel');
 state={blocked:false,pause_reasons:['UserPause']};timers[125]();await flush();
 assert(!classes.has('scene-menu-blocked'),'Time-control pause does not use the native menu input gate');
 assert(!emit('click',{id:'scene-exit',parentNode:root}));
 assert.equal(root['aria-disabled'],'false');ctx.inzoi.view.hover(true);assert.equal(hovers.at(-1),true);
 ctx.window.SceneZOIPanel.setClockPaused(true);
 assert.equal(root['aria-disabled'],'true');assert(!classes.has('scene-menu-blocked'));
 assert.equal(ctx.window.SceneZOIPanel.snapshot().clock_paused,true);
 for(const name of ['mousedown','mouseup','click','wheel','keydown','keyup'])assert(emit(name,{id:'scene-exit',parentNode:root}));
 emit('click',icon);assert(!classes.has('scene-compact'),'Pause also blocks the native hide listener');
 assert.notDeepEqual(reports.at(-1),[-10000,-10000,1,1],'Clock pause retains the panel hit area');
 ctx.window.SceneZOIPanel.setClockPaused(false);assert.equal(root['aria-disabled'],'false');
 assert(!emit('click',{id:'scene-exit',parentNode:root}));
 // Photo Mode pauses without reporting a UI blocker.
 const title={id:'title-bar',parentNode:root},heading={id:'title-text',parentNode:title};
 assert.equal(cameraRequests,0,'Camera queries are unnecessary at normal game speed');
 state={blocked:false,pause_reasons:[]};cameraMode='PhotoMode';
 ctx.window.SceneZOIPanel.setClockPaused(true);timers[125]();await flush();
 assert.equal(ctx.window.SceneZOIPanel.snapshot().photo_mode,true);
 timers[125]();await flush();
 assert.equal(cameraRequests,1,'The camera query is throttled');
 assert.equal(root['aria-disabled'],'false');
 assert(!emit('mousedown',heading,{button:0}),'Title drag can reach the window manager');
 assert(!emit('mouseup',icon),'A title drag must finish even over minimize');
 for(const key of ['scene-exit','speed-up','outfit-toggle','scene-settings','resize-handle']){
   const control={id:key,parentNode:root};
   for(const event of ['mousedown','mouseup','click','keydown'])assert(emit(event,control),key+' '+event);
 }
 emit('mousedown',icon,{button:0});emit('mouseup',icon);
 assert(classes.has('scene-compact'));
 emit('mousedown',restore,{clientX:110,clientY:210,button:0});
 assert.deepEqual(reports.at(-1),[0,0,1920,1080],'The native view keeps pointer routing for the duration of the drag');
 ctx.inzoi.view.hover(false);assert.equal(hovers.at(-1),true);
 emit('mousemove',restore,{clientX:150,clientY:250});
 emit('mouseup',restore);emit('click',restore);
 assert(classes.has('scene-compact'),'Dragging the button must not restore it');
 assert.deepEqual(reports.at(-1),[100,200,320,410],'The compact drag releases native pointer routing');
 assert.equal(root.style.left,'140px');assert.equal(root.style.top,'240px');
 emit('mousedown',restore,{button:0});emit('mouseup',restore);
 assert(!classes.has('scene-compact'),'Restore remains usable while in Photo Mode');
 emit('click',icon);
 emit('mousedown',restore,{clientX:110,clientY:210,button:0});
 state={blocked:false,pause_reasons:['UserPause']};cameraMode='ShoulderView';now=500;timers[125]();await flush();
 assert.equal(ctx.window.SceneZOIPanel.snapshot().photo_mode,false);
 assert.equal(root['aria-disabled'],'true');
 assert.equal(root.style.left,'100px','Leaving Photo Mode cancels a compact drag in place');
 assert.deepEqual(reports.at(-1),[100,200,320,410],'Leaving Photo Mode releases native pointer routing');
 assert(emit('mousedown',heading,{button:0}),'A normal clock pause still blocks layout');
 emit('click',restore);assert(classes.has('scene-compact'));
 ctx.window.SceneZOIPanel.setClockPaused(false);saved=0;now=0;
 emit('click',restore);assert(!classes.has('scene-compact'));
 // An unrelated blocker, or a popup without the Esc stack, leaves presentation alone.
 for(const overlay of [
   {primary_kind:'modal_ui',input_block_ui_type:'',esc_stack_remains:true},
   {primary_kind:'modal_ui',input_block_ui_type:'PhotoMode'},
   {primary_kind:'popup',primary_detail:'GameMenu_WaitForSaving',input_block_ui_type:'GameMenu',pause_reasons:['GameMenu']},
   {primary_kind:'coach_mark'}
 ]) {
   state={blocked:true,...overlay};timers[125]();await flush();
   assert(!classes.has('scene-menu-blocked'),'SceneZOI blocked input for '+(overlay.primary_detail||overlay.input_block_ui_type||overlay.primary_kind));
   assert(!emit('click',{id:'scene-exit',parentNode:root}));
   assert.deepEqual(reports.at(-1),[100,200,320,410]);
 }
 state={blocked:false};timers[125]();await flush();

 emit('click',icon);ctx.window.SceneZOIPanel.reset();assert(!classes.has('scene-compact'),'New entry resets the hidden presentation');
 root.style.left='-280px';root.offsetLeft=-280;emit('click',icon);assert.equal(root.style.left,'0px','Restore tab must remain on-screen');
 emit('click',restore);assert.equal(root.style.left,'-280px','Expanded position is restored');root.offsetLeft=100;
 emit('click',icon);
 emit('mousedown',restore,{clientX:110,clientY:210,button:0});
 emit('mousemove',document,{clientX:170,clientY:250});
 assert.equal(root.style.left,'160px');assert.equal(root.style.top,'240px');
 assert(emit('mouseup',document,{clientX:170,clientY:250}));
 emit('click',restore);assert(classes.has('scene-compact'),'Mouseup/native click after dragging must not restore');
 assert.equal(saved,1,'Dragging persists the new placement with the expanded size');
 emit('mousedown',restore,{clientX:170,clientY:250,button:0});
 emit('mousemove',restore,{clientX:172,clientY:251});
 emit('mouseup',restore,{clientX:172,clientY:251});
 assert(!classes.has('scene-compact'),'Small pointer jitter must remain a normal restore click');
 assert.equal(root.style.left,'160px');assert.equal(root.style.top,'240px','Restored panel follows the dragged tab');
 assert.equal(root._savedW,320);assert.equal(root._savedH,410);
 emit('click',icon);emit('mousedown',restore,{clientX:110,clientY:210,button:0});
 emit('mousemove',document,{clientX:-900,clientY:3000});
 emit('mouseup',document);assert.equal(root.style.left,'0px');assert.equal(root.style.top,'1032px','Drag clamps the logo button into the viewport');
 ctx.window.SceneZOIPanel.reset();
 root.style.visibility='hidden';ctx.inzoi.view.setContentRect(100,200,320,410);assert.deepEqual(reports.at(-1),[-10000,-10000,1,1]);
 resolvePoll=true;timers[125]();await flush();const count=requests;timers[125]();await flush();assert.equal(requests,count,'Only one native modal query may be in flight');
 resolvePoll({success:true,data:state});await flush();
 ctx.window.SceneZOIPanel.setClockPaused(true);
 ctx.window.SceneZOIPanel.setPickerInput(true);
 ctx.inzoi.view.setContentRect(-10000,-10000,1,1);
 assert.deepEqual(reports.at(-1),[0,0,1920,1080]);
 assert.equal(emit("click",{id:"scene-picker-confirm"}),false);
 ctx.window.SceneZOIPanel.setPickerInput(false);
 assert.deepEqual(reports.at(-1),[-10000,-10000,1,1]);
 assert.equal(hovers.at(-1),false);
 ctx.window.SceneZOIPanel.setClockPaused(false);
 // A lost bridge reply while blocked must not leave the panel input-blocked permanently.
 root.style.visibility='visible';state={blocked:true,primary_kind:'modal_ui',input_block_ui_type:'GameMenu'};
 timers[125]();await flush();assert(classes.has('scene-menu-blocked'));
 resolvePoll=true;timers[125]();await flush();const delayed=resolvePoll;
 now=1999;timers[125]();await flush();assert(classes.has('scene-menu-blocked'),'Keep the real blocker while waiting');
 now=2001;resolvePoll=null;state={blocked:false,pause_reasons:[]};timers[125]();await flush();
 assert(!classes.has('scene-menu-blocked'),'An unanswered read must expire so a fresh native response can unlock controls');
 delayed({success:true,data:{blocked:true,primary_kind:'modal_ui',input_block_ui_type:'GameMenu'}});await flush();
 assert(!classes.has('scene-menu-blocked'),'A late expired response cannot reapply an old blocker');
 // Reset for a later session also retires an unfinished read and immediately polls again.
 resolvePoll=true;timers[125]();await flush();const previousSession=resolvePoll;
 resolvePoll=null;ctx.window.SceneZOIPanel.reset();await flush();
 previousSession({success:true,data:{blocked:true,primary_kind:'modal_ui',input_block_ui_type:'GameMenu'}});await flush();
 assert(!classes.has('scene-menu-blocked'),'An old-session modal response cannot wedge the next session');
 assert.equal(ctx.window.SceneZOIPanel.snapshot().native.blocked,false);
 const css=fs.readFileSync(base+'index.html','utf8');
 assert.doesNotMatch(css,/background:\s*var\(/,'inZOI ignores CSS variables in the background shorthand');
 assert.match(css,/#scene-navigation button, #scene-exit, #scene-restore \{ font-family: var\(--inzoi-font-ui\);/);
 assert(css.indexOf('src="window.js"')<css.indexOf('src="panel-state.js"'));
 assert(css.indexOf('src="panel-state.js"')<css.indexOf('src="outfit-ui.js"'));
 assert.match(css, /#app-root\.scene-menu-blocked \{ pointer-events: none; \}/);
 assert.equal(css.match(/\.scene-menu-blocked\b/g)?.length,1,'The Game Menu class only blocks pointer input');
 assert.match(css, /#app-root\.scene-menu-hidden \* \{ visibility: hidden !important;/);
 assert(!fs.readFileSync(base+'panel-state.js','utf8').includes("action: 'hide'"));
 console.log('Panel state passed: hide, restore, layout-only Photo Mode controls, paused scene controls, Game Menu and Options handling, viewport bounds and serialized polling.');
})().catch(e=>{console.error(e);process.exit(1);});

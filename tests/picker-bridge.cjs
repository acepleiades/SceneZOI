const assert=require('node:assert/strict');
const vm=require('node:vm'),fs=require('node:fs');
const cfg={},mask={style:{}},seen=[];
let capture,send,read,close=0,ids=['1'],opens=0;
const resumed=[];
const win={SceneZOIPicker:{
    resumeProfile(failed){resumed.push(failed);},
    open(model,cb){send=cb;opens++;return model.token==='test';},
    close(){close++;},visibleIds(){return ids;},portrait(id){seen.push(id);}
},SceneZOIPanel:{setPickerInput(on){capture=on;}},SceneZOIControls:{available:()=>true}};
const env={window:win,wf:{MOD_ID:'test'},document:{getElementById:()=>mask},setInterval(cb){read=cb;},
    inzoi:{cli:{async execute(cmd,args){
        if(cmd==='uimod.cfg_save')cfg[args.key]=args.value;
        return {success:true,data:{value:cfg[args.key]||'none'}};
    }}}};
const hex=x=>Buffer.from(x).toString('hex');
vm.runInNewContext(fs.readFileSync('modkit/SceneZOI_93C44199/ui/scenezoi/picker-bridge.js','utf8'),env);
(async()=>{
    cfg.picker_state='SZ2|test|open';
    cfg.picker_view='SZ2|test|view|'+hex(JSON.stringify({token:'test',people:[]}));
    await read();assert.equal(capture,true);
    ids=['2'];cfg.picker_portrait='SZ2|test|1|'+hex('img');await read();
    assert.deepEqual(seen,['1']);
    cfg.picker_state='SZ2|test|hidden';await read();
    assert.equal(capture,false);assert.equal(mask.style.visibility,'hidden');
    cfg.picker_state='SZ2|test|open';await read();assert.equal(capture,true);assert.equal(opens,1);
    send({action:'profile',target_id:'3'});
    await new Promise(resolve=>setImmediate(resolve));
    const profile=cfg.picker_action.split('|');
    assert.equal(profile[2],'profile');
    assert.equal(profile[4],'3');
    assert.equal(capture,false);
    send({action:'profile',target_id:'2'});
    await read();
    assert.equal(cfg.picker_action,profile.join('|'),'retry same profile request until acknowledged');
    cfg.picker_state='SZ2|test|hidden|'+profile[3];
    await read();assert.equal(capture,false);
    cfg.picker_state='SZ2|test|open|'+profile[3];
    await read();assert.equal(capture,true);
    assert.deepEqual(resumed,[false]);
    assert.equal(opens,1);
    send({action:'profile',target_id:'4'});
    await new Promise(resolve=>setImmediate(resolve));
    const again=cfg.picker_action.split('|');
    assert.notEqual(again[3],profile[3]);
    cfg.picker_state='SZ2|test|open|'+again[3]+'|failed';
    await read();
    assert.deepEqual(resumed,[false,true]);
    assert.equal(capture,true);
    send({action:'confirm',participants:['3','2']});await new Promise(resolve=>setImmediate(resolve));
    assert.equal(cfg.picker_action,'SZ2|test|confirm|3+2');
    assert.equal(capture,false);
    cfg.picker_state='SZ2|test|closed';await read();assert.equal(close,1);
    cfg.picker_state='SZ2|test|open';await read();assert.equal(opens,1);
    console.log('Picker bridge passed: input, pause layers, portrait delivery, ordered confirmation, stale tokens.');
})().catch(e=>{console.error(e);process.exitCode=1;});

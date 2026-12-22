// SceneZOI picker handoff. Resolve the returned roster into explicit scene roles.
(function(){
    'use strict';
    var pending=null, replacement=null;
    function decode(r){if(r && r.success===false)throw new Error(r.message);var d=r && r.data!==undefined?r.data:r;return typeof d==='string'?JSON.parse(d):d;}
    function cfg(cmd,key,value){var args={mod_id:wf.MOD_ID,section:'scenezoi_runtime',key:key};if(value!==undefined)args.value=value;return inzoi.cli.execute(cmd,args).then(decode);}
    function stop(p){if(pending!==p)return;pending=null;if(p.pairRequest)cfg('uimod.cfg_save','selection_pair',['SZ2',p.token,'cancel'].join('|')).catch(function(){});window.SceneZOIControls.decline(p.initiator,p.token);}
    // One delayed diagnostic retry if the same burst that blocked a read also
    // blocked its report. Never let a late status overwrite a newer one.
    var lastReport;
    function report(p,code,controlled){
        if(!p || !p.token || !/^[a-zA-Z0-9_.:+-]{1,96}$/.test(p.token))return;
        try{
            var packet=['SZ2',p.token,code,controlled||'none',window.SceneZOIControls.bootId||'none'].join('|');
            lastReport=packet;
            cfg('uimod.cfg_save','selection_handoff',packet).catch(function(error){
                if(!limited(error))return;
                setTimeout(function(){
                    if(lastReport===packet)cfg('uimod.cfg_save','selection_handoff',packet).catch(function(){});
                },400);
            });
        }catch(_){}
    }
    function limited(error){
        return /요청 제한 초과|(?:request|rate) limit exceeded|too many requests/i.test(String(error && error.message || error));
    }
    // Only retry preflight reads. Never reissue Start, re-arm a persisted
    // selection or accept a newer picker's result on an older request.
    function readForPicker(p,read,stage){
        var delays=[150,350,650], retries=0;
        function attempt(){
            var check=retries ? Promise.all([cfg('uimod.cfg_load','selection_host_ready'),cfg('uimod.cfg_load','selection_request')]).then(function(data){
                if(value(data[0]).split('|')[1]!==p.host || value(data[1])!==p.raw)throw Error('Picker superseded');
            }) : Promise.resolve();
            return check.then(read).catch(function(error){
                if(!limited(error) || retries===delays.length)throw error;
                if(!retries)report(p,stage+'_limited');
                return new Promise(function(resolve){setTimeout(resolve,delays[retries++]);}).then(attempt);
            });
        }
        return attempt();
    }
    function writePairReply(p){
        var packet=p.pairReply;if(!packet || pending!==p)return Promise.resolve();
        return cfg('uimod.cfg_save','selection_pair',packet).then(function(){if(p.pairReply===packet)p.pairReply=null;});
    }
    function selected(p,ids,node,roster,furniture,pairId,entryMode){
        function invalid(reason){report(p,reason);stop(p);return Promise.resolve();}
        if(ids.length<1 || new Set(ids).size!==ids.length || ids[0]!==p.initiator)return invalid('invalid_selection');
        var bindings={},seen=new Set();
        if(typeof node!=='string'||typeof roster!=='string')return invalid('missing_scene_data');
        for(var item of roster.split('+')){
            var pair=item.split(':');
            if(pair.length!==2 || !/^[a-z][a-z0-9_.-]*$/.test(pair[0]) || bindings[pair[0]] || ids.indexOf(pair[1])<0 || seen.has(pair[1]))return invalid('invalid_bindings');
            bindings[pair[0]]=pair[1];seen.add(pair[1]);
        }
        if(seen.size!==ids.length)return invalid('incomplete_bindings');
        var stage='catalog_failed';
        var ready=readForPicker(p,function(){
            if(window.SceneZOIControls.refreshCatalog)return window.SceneZOIControls.refreshCatalog();
        },'catalog');
        return ready.then(function(){
            if(pending!==p){report(p,'selection_replaced');return false;}
            stage=window.SceneZOICatalog && !window.SceneZOICatalog.nodes[node]?'unknown_scene':'start_failed';
            pending=null;
            return window.SceneZOIControls.start({
                initiator:p.initiator,node:node,bindings:bindings,furniture:furniture==='none'?null:furniture,
                furniture_pair_id:pairId==='none'?null:pairId,solo_launcher:entryMode==='solo',
                picker_id:p.token,reportHandoff:function(code,controlled){report(p,code,controlled);},
                readPossession:function(read){return readForPicker(p,read,'possession');}
            });
        }).then(function(started){
            if(started)report(p,'written');
        }).catch(function(){report(p,stage);if(pending===p)stop(p);else window.SceneZOIControls.decline(p.initiator,p.token);});
    }
    function poll(){
        var p=pending;if(!p)return Promise.resolve();
        return (p.pairReply?writePairReply(p):Promise.resolve()).then(function(){return cfg('uimod.cfg_load','selection_state');}).then(function(data){
            var raw=data && data.value!==undefined?data.value:data;
            var f=String(raw || '').split('|');
            if(pending!==p || f[0]!=='SZ2')return;
            // Lua can ignore a second open while the first picker is still active.
            // Only switch once Lua has published a state for the newer token.
            if(replacement && f[1]===replacement.token){
                report(p,'selection_replaced');
                stop(p);
                p=pending=replacement;
                replacement=null;
            }
            if(f[1]!==p.token)return;
            if(f[2]==='choosing_pair'){
                if(p.pairRequest===raw)return;p.pairRequest=raw;
                var choices=JSON.parse(decodeURIComponent(String(f[8]||'').replace(/../g,function(byte){return '%'+byte;})));
                return window.SceneZOIControls.chooseFurniturePair(choices,p.initiator,p.token).then(function(id){
                    if(pending!==p)return;
                    // Keep a failed reply for the next poll. Repeating this exact
                    // token/choice is safe, and does not ask the player to click again.
                    p.pairReply=['SZ2',p.token,id?'choose':'cancel'].concat(id?[id]:[]).join('|');
                    return writePairReply(p);
                });
            }
            if(f[2]==='selected')return selected(p,(f[3]||'').split('+'),f[4],f[5],f[6],f[7],f[9]);
            if(f[2]==='cancelled' || f[2]==='error' || f[2]==='unavailable')stop(p);
        }).catch(function(){
            if(!p.readFailed){p.readFailed=true;report(p,'state_read_failed');}
        });
    }
    var lastRequest, hostToken, launcherToken, lastReadinessCheck=0, watching=false;
    function value(data){return String(data && data.value!==undefined?data.value:data || '');}
    function readRequest(){
        return cfg('uimod.cfg_load','selection_request').then(function(data){
            var raw=value(data);
            if(raw===lastRequest)return poll();
            lastRequest=raw;
            var f=raw.split('|');
            if(f[0]!=='SZ2')return poll();
            if(f[2]==='cancel' && pending && f[1]===pending.token){
                stop(pending);
                replacement=null;
                return;
            }
            if(f[2]!=='open' || !/^\d+$/.test(f[3]))return poll();
            var request={token:f[1],initiator:f[3],host:hostToken,raw:raw};
            var controls=window.SceneZOIControls;
            var blocked=controls.startBlocked?controls.startBlocked():!controls.available()?'controls_busy':null;
            if(blocked){report(request,blocked);return poll();}
            report(request,'watching_selection');
            if(pending){
                if(f[1]!==pending.token)replacement=request;
            }else{
                pending=request;
                replacement=null;
            }
            return poll();
        });
    }
    function watch(){
        if(watching)return Promise.resolve();
        watching=true;
        // Leave room for portrait requests while picking. The host is still
        // checked every second, and every retry validates it independently.
        var checkReadiness=!hostToken || (!pending && !window.SceneZOIControls.sceneActive()) || Date.now()-lastReadinessCheck>=1000;
        if(checkReadiness)lastReadinessCheck=Date.now();
        var result=checkReadiness?refreshReadiness():readRequest();
        return result.catch(function(){}).then(function(){watching=false;});
    }
    function refreshReadiness(){
        return Promise.all([cfg('uimod.cfg_load','selection_host_ready'),
            cfg('uimod.cfg_load','selection_launcher_ready').catch(function(){return null;})]).then(function(data){
            var host=value(data[0]).split('|'), launcher=value(data[1]).split('|');
            if(host[0]!=='SZ2' || host[2]!=='ready')return;
            var newHost=hostToken!==host[1];
            var token=launcher[0]==='SZ2' && /^launcher\.[0-9.]+$/.test(launcher[1])?launcher[1]:'none';
            if(newHost || launcherToken!==token){
                if(newHost){
                    if(pending)stop(pending);
                    replacement=null;
                }
                var request=newHost?cfg('uimod.cfg_load','selection_request'):Promise.resolve(lastRequest);
                return request.then(function(raw){
                    var ready=['SZ2',host[1],'ready',window.SceneZOIControls.bootId,token].join('|');
                    return cfg('uimod.cfg_save','selection_ui_ready',ready).then(function(){
                        // Commit the host identity only after the readiness write.
                        // A failed cfg read/write must retry; old Start packets stay retired.
                        lastRequest=value(raw);hostToken=host[1];launcherToken=token;
                    });
                });
            }
            // Consume requests made during a scene so they cannot open a picker after Exit.
            return readRequest();
        });
    }
    watch();
    setInterval(watch,200);
})();

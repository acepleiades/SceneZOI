(function () {
    'use strict';
    var section = 'scenezoi_runtime';
    var client = 'ui.' + Date.now() + '.' + Math.floor(Math.random() * 1000000);
    var sequence = 0;
    // The panel may show a session it did not start: these keep this panel's own identity for new starts.
    var ownClient = client, ownSequence = 0, counterBase = 0, lastFocus = null, sessionToken = null;
    var panelGeneration = 0, scopedCatalogRead = null;
    var hasPlan = false, autoMode = false, autoSpeed = false, autoCount = 0, lastPlan = null, autoButton = null;
    var heartbeat = 0;
    var pendingCommand = null;
    var active = false;
    var checkingStart = false;
    var furnitureChoice = null;
    var noticeInitiator = null, noticeToken = null;
    var exiting = false;
    var dismissal = null;
    var dismissDelay = 10000;
    var reading = false;
    var lastState = '';
    var pendingNavigation = null, quickNavigationUntil = 0;
    var navigationCount = 0;
    var revision = 0;
    var lastNavigation = null;
    var currentNode = null;
    var restrictedNavigationAllowed = false;
    var blockedNavigation = new Set();
    var visibleNavigation = new Set();
    var playing = false;
    var speeds = [0.50, 1.00, 1.50, 2.00];
    var speedIndex = 2;
    var playbackCounter = 0;
    var acknowledgedPlayback = 0;
    var pendingPlayback = null;
    var gameScale = 1;
    var navigationMarkup = null;
    var writes = Promise.resolve();
    var playerWrites = Object.create(null);
    var retryableWrites = {request:true, navigation:true, playback:true, outfit:true, auto_mode:true, panel_action:true};
    var retryDelays = [100, 200, 350];
    var root = wf.root;
    root.style.visibility = 'hidden';
    document.getElementById('close-btn').style.display = 'none';
    document.getElementById('title-text').textContent = 'SceneZOI';
    wf.content.innerHTML = '<div id="scene-status" role="status" aria-live="polite"></div>' +
        '<div id="scene-navigation" data-i18n-aria="Scene navigation" aria-label="'+window.SceneZOILocalization.html("Scene navigation")+'"></div>' +
        '<div id="scene-footer"><button id="scene-exit" type="button"><span data-i18n="Exit">'+window.SceneZOILocalization.html("Exit")+'</span></button>' +
        '<div id="scene-speed" data-i18n-aria="Animation playback speed" aria-label="'+window.SceneZOILocalization.html("Animation playback speed")+'">' +
        '<button id="speed-down" type="button" data-i18n-aria="Slower animation" aria-label="'+window.SceneZOILocalization.html("Slower animation")+'">&lt;</button>' +
        '<div id="speed-display"><span id="speed-label">x1.00</span><div id="speed-dots" aria-hidden="true"></div></div>' +
        '<button id="speed-up" type="button" data-i18n-aria="Faster animation" aria-label="'+window.SceneZOILocalization.html("Faster animation")+'">&gt;</button></div></div>';
    var status = document.getElementById('scene-status');
    var exit = document.getElementById('scene-exit');
    var navigation = document.getElementById('scene-navigation');
    var speedDown = document.getElementById('speed-down');
    var speedUp = document.getElementById('speed-up');
    var speedLabel = document.getElementById('speed-label');
    var speedDots = document.getElementById('speed-dots');

    root.insertAdjacentHTML('beforeend', '<div id="scene-addon-actions"></div>');
    root.insertAdjacentHTML('beforeend', '<div id="scene-addon-bottom-actions"></div>');
    var actionsDock = document.getElementById('scene-addon-actions');
    var bottomActionsDock = document.getElementById('scene-addon-bottom-actions');
    var panelActions = window.SceneZOIPanelActions && window.SceneZOIPanelActions.create({
        container:actionsDock, bottomContainer:bottomActionsDock, cfg:cfg, write:writePacket, changed:updateHitRect,
        state:function () {
            var panel = window.SceneZOIPanel && window.SceneZOIPanel.snapshot();
            var playingScene = playing && !exiting && !scopedCatalogRead && currentNode && currentNode.kind !== 'transition';
            return {active:active, playing:playingScene, keepBottom:active && !exiting, client:client, sequence:sequence, revision:revision,
                token:sessionToken, generation:panelGeneration, interactive:playingScene && !pendingNavigation &&
                    !clockPaused() && root.style.visibility === 'visible' && (!panel || !panel.blocked && !panel.compact)};
        }
    });
    if (panelActions) setInterval(panelActions.poll, 400);

    var tasks = window.SceneZOITaskUI ? window.SceneZOITaskUI.create({root:root,cfg:cfg,
        state:function(){return {active:active,exiting:exiting,client:client,sequence:sequence,revision:revision};},
        changed:function(){updateHitRect();}}) : null;
    var outfits = window.SceneZOIOutfitUI.create({root:root, cfg:cfg, write:writePacket, tasks:tasks, actions:actionsDock, bottomActions:bottomActionsDock,
        state:function () { return {active:active, playing:playing, exiting:exiting, client:client, sequence:sequence,
            revision:revision, paused:clockPaused(), pendingNavigation:pendingNavigation, counterBase:counterBase, token:sessionToken}; },
        changed:function () { renderNavigation(); renderPlayback(); }});

    function decode(response) {
        if (response && response.success === false) throw new Error(response.message || 'Game command failed');
        var value = response && response.data !== undefined ? response.data : response;
        if (typeof value === 'string') {
            try { return JSON.parse(value); } catch (_) { return value; }
        }
        return value;
    }
    function cfg(command, key, value) {
        var params = {mod_id: wf.MOD_ID, section: section, key: key};
        if (value !== undefined) params.value = value;
        return inzoi.cli.execute(command, params).then(decode);
    }
    var saveGuard=window.SceneZOISaveGuard.create({client:client,state:wf.state,sdk:inzoi.saveState,
        encode:function(v){return Array.prototype.map.call(unescape(encodeURIComponent(JSON.stringify(v))),function(c){return ('0'+c.charCodeAt(0).toString(16)).slice(-2);}).join('');},
        decode:function(v){return JSON.parse(decodeURIComponent(escape(String(v).replace(/../g,function(h){return String.fromCharCode(parseInt(h,16));}))));},
        read:function(key){return cfg('uimod.cfg_load',key).then(function(r){return r&&r.value!==undefined?r.value:r;});},
        write:writePacket,
        stopForSave:function(){
            // Every scene exits for a save, including ones this panel is not showing.
            writePacket('save_request',client+'.'+Date.now()).catch(function(){});
            if(active){exiting=true;playing=false;pendingNavigation=null;pendingPlayback=null;send('save').catch(function(){});}
        },
        stopForLoad:function(){if(active){exiting=true;send('exit').catch(function(){});}}});
    function show(message) {
        if (tasks) tasks.update();
        outfits.update();
        root.style.visibility = 'visible';
        updateHitRect();
        status.textContent = clockPaused() ? playingMessage() : message;
        exit.textContent = window.SceneZOILocalization.text(active ? 'Exit' : 'Dismiss');
        exit.disabled = exiting || clockPaused();
        document.getElementById('title-text').textContent = currentNode ? currentNode.label : 'SceneZOI';
        renderNavigation();
        renderPlayback();
    }
    function openPanel() {
        panelGeneration++;
        dismissal = null;
        // Keep the always-on native view running; hiding it suspends its timers.
        if (window.SceneZOIPanel) window.SceneZOIPanel.reset();
        root.style.visibility = 'visible';
        updateHitRect();
    }
    function updateHitRect() {
        if (window.SceneZOIPanel) window.SceneZOIPanel.setClockPaused(clockPaused());
        if (typeof inzoi.view.setContentRect !== 'function') return;
        // An invisible DOM panel can still intercept world clicks through the native hit rectangle.
        var hidden = root.style.visibility === 'hidden';
        inzoi.view.setContentRect(hidden ? -10000 : root.offsetLeft,
            hidden ? -10000 : root.offsetTop, hidden ? 1 : root.offsetWidth,
            hidden ? 1 : root.offsetHeight);
    }
    function closePanel(detached) {
        panelGeneration++;
        dismissal = null;
        scopedCatalogRead = null;
        var closedGeneration = panelGeneration;
        var focusFields=['SZ2', client, String(sequence), noticeInitiator?'rejected':'closed'];
        if(noticeInitiator)focusFields.push(noticeInitiator,noticeToken);
        noticeInitiator=null;noticeToken=null;
        if (window.SceneZOIPanel) window.SceneZOIPanel.reset();
        root.style.visibility = 'hidden';
        if (tasks) tasks.update();
        outfits.update();
        updateHitRect();
        if (document.activeElement && typeof document.activeElement.blur === 'function') {
            document.activeElement.blur();
        }
        function releaseHover() {
            if (typeof inzoi.view.hover === 'function') inzoi.view.hover(false);
            else if (typeof engine !== 'undefined') {
                engine.call('_uimod_request', JSON.stringify({type: 'view', action: 'hover', over: false, promiseId: 0}));
            }
        }
        releaseHover();
        // Release hover after the click dispatch too; never suspend the native view.
        setTimeout(function () {
            if (panelGeneration !== closedGeneration || root.style.visibility !== 'hidden') return;
            releaseHover();
            // The runtime restores game input after this acknowledgement, not before closure.
            if (!detached) writePacket('focus', focusFields.join('|')).catch(function () {});
        }, 50);
    }
    function finishFurnitureChoice(id) {
        var choice=furnitureChoice;if(!choice)return;
        furnitureChoice=null;
        navigation.innerHTML='';navigationMarkup=null;
        document.getElementById('scene-speed').style.display='';
        root.style.visibility='hidden';updateHitRect();
        choice.resolve(id);
    }
    function chooseFurniturePair(choices) {
        if(active||checkingStart||furnitureChoice)return Promise.reject(new Error('Another scene selection is open.'));
        if(!Array.isArray(choices)||choices.length<2||choices.length>128)return Promise.reject(new Error('Invalid sitting-pair choices.'));
        var seen=new Set();
        choices.forEach(function(choice){
            if(!choice||typeof choice.id!=='string'||!/^[a-z][a-z0-9_.-]*$/.test(choice.id)||seen.has(choice.id)||typeof choice.label!=='string')throw new Error('Invalid sitting-pair choice.');
            seen.add(choice.id);
        });
        return new Promise(function(resolve){
            furnitureChoice={resolve:resolve};currentNode=null;
            openPanel();
            if(tasks)tasks.update();outfits.update();renderAutoMode();
            document.getElementById('title-text').textContent=window.SceneZOILocalization.text('Choose seats');
            status.textContent=window.SceneZOILocalization.text('Choose two adjacent seats for this scene.');
            exit.textContent=window.SceneZOILocalization.text('Cancel');exit.disabled=false;
            document.getElementById('scene-speed').style.display='none';
            navigation.innerHTML='';navigationMarkup=null;
            choices.forEach(function(choice){
                var button=document.createElement('button');button.type='button';button.textContent=choice.label;
                button.addEventListener('click',function(){finishFurnitureChoice(choice.id);});
                navigation.appendChild(button);
            });
            updateHitRect();
        });
    }
    function enqueueWrite(key, packet, current) {
        writes = writes.catch(function () {}).then(function () {
            if (current && !current()) throw new Error('Scene command superseded');
            return cfg('uimod.cfg_save', key, packet);
        });
        return writes;
    }
    function writePacket(key, packet) {
        if (!retryableWrites[key]) return enqueueWrite(key, packet);
        var previous = playerWrites[key];
        if (previous && previous.packet === packet && previous.generation === panelGeneration) return previous.promise;
        var job = {packet:packet, client:client, sequence:sequence, revision:revision, generation:panelGeneration};
        playerWrites[key] = job;
        function current() {
            if (playerWrites[key] !== job || client !== job.client || sequence !== job.sequence ||
                panelGeneration !== job.generation) return false;
            if (key === 'request') return pendingCommand === packet;
            if (clockPaused()) return false;
            if (!active || exiting) return false;
            if (key === 'playback') return pendingPlayback === packet;
            if (key === 'navigation') return pendingNavigation === packet;
            return revision === job.revision;
        }
        function attempt(index) {
            return enqueueWrite(key, packet, index ? current : function(){return key === 'request' || !clockPaused();}).catch(function (error) {
                // Retail can reject the request before writing anything. Keep the original counter.
                if (index === retryDelays.length || !current() ||
                        !/요청 제한 초과|(?:request|rate) limit exceeded|too many requests/i.test(String(error.message))) throw error;
                // Waiting is local to this command so it cannot delay Exit or a newer click.
                return new Promise(function (resolve) { setTimeout(resolve, retryDelays[index]); })
                    .then(function () { return attempt(index + 1); });
            });
        }
        function forget() { if (playerWrites[key] === job) delete playerWrites[key]; }
        job.promise = attempt(0).then(function (result) { forget(); return result; },
            function (error) { forget(); throw error; });
        return job.promise;
    }
    function send(action, initiator, roster, node, furniture, apiToken, pairId, soloLauncher, pickerId) {
        var fields = ['SZ2', client, String(sequence), action];
        if (initiator && roster) {
            fields.push(initiator, node, roster);
            if(furniture||apiToken||pairId||soloLauncher)fields.push(furniture||"none");
            if(apiToken||pairId||soloLauncher)fields.push(apiToken||"none");
            if(pairId||soloLauncher)fields.push(pairId||"none");
            if(soloLauncher)fields.push("solo");
            // Optional diagnostic correlation only. Preserve all existing Start positions.
            if (pickerId && /^[a-zA-Z0-9_.:+-]{1,96}$/.test(pickerId)) {
                while (fields.length < 11) fields.push('none');
                fields.push(pickerId);
            }
        }
        var packet = fields.join('|');
        pendingCommand = packet;
        return writePacket('request', packet);
    }
    function entityId(value) {
        if (value && typeof value === 'object') value = value.entity_id || value.entityId || value.Value;
        return /^\d+$/.test(String(value)) && Number(value) > 0 ? String(value) : null;
    }
    function clickedTarget(t) {
        // Read only explicit target/context fields, never infer from proximity.
        var values = [];
        function visit(object, depth) {
            if (!object || typeof object !== 'object' || depth > 3) return;
            ['target_entity_id', 'targetEntityId', 'target_id', 'targetId', 'entity_id', 'entityId'].forEach(function (key) {
                var value = entityId(object[key]);
                if (value && values.indexOf(value) < 0) values.push(value);
            });
            var direct = entityId(object.target);
            if (direct && values.indexOf(direct) < 0) values.push(direct);
            ['target', 'context', 'payload', 'params', 'data'].forEach(function (key) { visit(object[key], depth + 1); });
        }
        visit(t, 0);
        return values.length === 1 ? values[0] : null;
    }
    window.addEventListener('error', function (event) {
        cfg('uimod.cfg_save', 'ui_error', String(event.message || 'UI error')).catch(function () {});
    });
    cfg('uimod.cfg_save', 'ui_boot', client).catch(function () {});
    cfg('uimod.cfg_save', 'ui_build', '20261125-session-dismissal-ui-1').catch(function () {});
    function declineStart(initiator,token) {
        if (active) return;
        dismissal = null;
        if(furnitureChoice)finishFurnitureChoice(null);
        root.style.visibility = 'hidden';
        updateHitRect();
        if (document.activeElement && typeof document.activeElement.blur === 'function') document.activeElement.blur();
        inzoi.view.hover(false);
        initiator = entityId(initiator);
        if (initiator) {
            var fields=['SZ2',client,String(sequence),'rejected',initiator];
            if(typeof token==='string'&&/^[a-zA-Z0-9_.:+-]+$/.test(token))fields.push(token);
            writePacket('focus',fields.join('|')).catch(function(){});
        }
    }
    window.SceneZOICatalog = window.SceneZOICatalog || {nodes:{}};
    var lastCatalog='', catalogRequest=0, catalogApplied=0;
    function refreshCatalog(){
        var request=++catalogRequest;
        return cfg('uimod.cfg_load','catalog_state').then(function(data){
            var raw=data && data.value!==undefined?data.value:data;
            if(typeof raw!=='string'||!raw)return window.SceneZOICatalog;
            if(request<catalogApplied)return window.SceneZOICatalog;
            if(raw===lastCatalog){catalogApplied=request;return window.SceneZOICatalog;}
            if(raw.length>4194304||!/^(?:[0-9a-f]{2})+$/i.test(raw))throw new Error('Invalid scene catalog snapshot');
            catalogApplied=request;
            var parsed=JSON.parse(decodeURIComponent(raw.replace(/../g,function(byte){return '%'+byte;})));
            if(!parsed||!parsed.nodes||typeof parsed.nodes!=='object'||Array.isArray(parsed.nodes))throw new Error('Invalid scene catalog');
            Object.keys(parsed.nodes).forEach(function(id){
                var node=parsed.nodes[id];
                if(!node||node.id!==id||typeof node.label!=='string'||!Array.isArray(node.navigation))throw new Error('Invalid scene catalog node');
            });
            lastCatalog=raw;window.SceneZOICatalog=parsed;return parsed;
        });
    }
    window.SceneZOILocalization.refresh().then(function(){outfits.update();renderNavigation();});
    refreshCatalog().catch(function(){});
    setInterval(function(){if(!active&&!checkingStart)refreshCatalog().catch(function(){});},2000);
    function startBlocked() {
        return active ? 'panel_active' : checkingStart ? 'checking_start' :
            furnitureChoice ? 'choosing_seats' : !saveGuard.available() ? 'save_blocked' : null;
    }
    window.SceneZOIControls = {
        bootId: ownClient,
        clickedTarget: clickedTarget,
        refreshCatalog: refreshCatalog,
        decline: declineStart,
        chooseFurniturePair: chooseFurniturePair,
        startBlocked: startBlocked,
        available: function(){return !startBlocked();},
        sceneActive: function(){return active;},
        reject: function(message,initiator,token){
            if(active || checkingStart)return;
            noticeInitiator=entityId(initiator);noticeToken=token;currentNode=null;
            openPanel();show(message);
        },
        start: function (entry) {
            var node=entry.node, initiator=entityId(entry.initiator);
            if (!window.SceneZOICatalog.nodes[node]) return Promise.reject(new Error('Unknown requested scene.'));
            var blocked = startBlocked();
            if (blocked) {
                if (entry.reportHandoff) entry.reportHandoff(blocked);
                return Promise.resolve(false);
            }
            var roster=Object.keys(entry.bindings).sort().map(function(role){
                var id=entityId(entry.bindings[role]);
                if (!id || !/^[a-z][a-z0-9_.-]*$/.test(role)) throw new Error('Invalid role assignment');
                return role+':'+id;
            }).join('+');
            checkingStart = true;
            var failure = 'localization_failed';
            return window.SceneZOILocalization.refresh().then(function(){
                failure = 'possession_failed';
                function read(){return inzoi.cli.execute('entity.get_possessed').then(decode);}
                return entry.readPossession ? entry.readPossession(read) : read();
            }).then(function(data){
                var controlled = entityId(data);
                if (!initiator || controlled!==initiator) {
                    if (entry.reportHandoff) entry.reportHandoff(controlled ? 'control_changed' : 'possession_unknown', controlled);
                    declineStart(initiator);
                    return false;
                }
                failure = 'panel_failed';
                client=ownClient;sequence=++ownSequence;counterBase=0;sessionToken=null;
                hasPlan=false;autoMode=false;autoSpeed=false;lastPlan=null;
                active=true;exiting=false;noticeInitiator=null;noticeToken=null;
                pendingNavigation=null;quickNavigationUntil=0;navigationCount=0;revision=0;currentNode=null;playing=false;
                restrictedNavigationAllowed = false;
                lastNavigation = null;
                blockedNavigation.clear();
                pendingPlayback=null;playbackCounter=0;acknowledgedPlayback=0;speedIndex=2;gameScale=1;
                heartbeat=0;pendingCommand=null;
                openPanel();show(window.SceneZOILocalization.text('Preparing Scene Mode…'));
                failure = 'request_retry';
                return send('start',initiator,roster,node,entry.furniture,entry.api_token,entry.furniture_pair_id,entry.solo_launcher,entry.picker_id).then(function(){return true;});
            }).catch(function(error){
                if (entry.reportHandoff) entry.reportHandoff(failure);
                if(pendingCommand){show(window.SceneZOILocalization.text('Retrying the scene request…'));return false;}
                if(active){active=false;pendingCommand=null;show(window.SceneZOILocalization.text('Could not request Scene Mode.'));}
                return false;
            }).then(function(started){checkingStart=false;return started;});
        }

    };
    var addonBridge=window.SceneZOIAddonBridge.create({
        read:function(key){return cfg('uimod.cfg_load',key).then(function(r){return r&&r.value!==undefined?r.value:r;});},
        write:writePacket,refresh:refreshCatalog,start:function(entry){return window.SceneZOIControls.start(entry);}});
    setInterval(function(){addonBridge.poll();},250);
    exit.addEventListener('click', function () {
        if (clockPaused()) return;
        if(furnitureChoice){finishFurnitureChoice(null);return;}
        if (!active) { closePanel(); return; }
        exiting = true; pendingNavigation = null; pendingPlayback = null; playing = false;
        show(window.SceneZOILocalization.text('Exiting and restoring all participants…'));
        var exitGeneration = panelGeneration;
        send('exit').catch(function () {
            if (active && exiting && panelGeneration === exitGeneration) {
                show(window.SceneZOILocalization.text('Retrying Exit and waiting for all participants…'));
            }
        });
    });
    function updateDismissal() {
        if (!dismissal) return;
        var seconds = Math.max(0, Math.ceil((dismissal.until - Date.now()) / 1000));
        if (seconds === dismissal.seconds) return;
        dismissal.seconds = seconds;
        exit.textContent = window.SceneZOILocalization.text('Dismiss ({seconds})', {seconds:seconds});
        if (seconds === 0) {
            var finished = dismissal;
            setTimeout(function () { if (dismissal === finished) closePanel(); }, 100);
        }
    }
    function decodedStopReason(encoded) {
        if (encoded !== '00' && encoded.length <= 1024 && /^(?:[0-9a-f]{2})+$/i.test(encoded)) {
            try { return decodeURIComponent(encoded.replace(/../g, function (byte) { return '%' + byte; })); }
            catch (_) {}
        }
        return null;
    }
    // Ended on purpose or by its own limits without an add-on notice.
    var quietEnds = {ok: true, addon_requested: true, saving: true, character_editor: true, lifetime_expired: true, owner_expired: true,
        goal_unreachable: true, required_stage_unavailable: true, no_progress: true, playback_budget_exceeded: true, sofa_unavailable: true};
    var errors = {
        transition_destination_error: window.SceneZOILocalization.text('The transition finished, but its destination could not load. The session has ended.'),
        busy: window.SceneZOILocalization.text('A participant is already in another session.'),
        binding_error: window.SceneZOILocalization.text('The selected Zois do not match this scene’s roles.'),
        body_type: window.SceneZOILocalization.text('This scene requires compatible adult body skeletons.'),
        eligibility: window.SceneZOILocalization.text('The selected Zois do not meet the participant requirements for this scene.'),
        possession_changed: window.SceneZOILocalization.text('The controlled Zoi changed before the session could start.'),
        entry_error: window.SceneZOILocalization.text('Session entry failed. The diagnostic records contain the reason.'),
        prepare_error: window.SceneZOILocalization.text('A participant could not enter Scene Mode.'),
        prepare_timeout: window.SceneZOILocalization.text('The current tasks did not finish or all participants did not acknowledge preparation.'),
        appearance_timeout: window.SceneZOILocalization.text('The participants’ appearance did not finish updating. The blocking clothing slot or animation state was recorded in the diagnostic log.'),
        attachment_timeout: window.SceneZOILocalization.text('The scene attachment did not finish preparing. Details were recorded in the diagnostic log.'),
        playback_error: window.SceneZOILocalization.text('Scene playback failed; cleanup was requested.'),
        ui_disconnected: window.SceneZOILocalization.text('The session ended because its control panel disconnected.'),
        outfit_timeout: window.SceneZOILocalization.text('The outfit did not finish updating. Cleanup was requested.'),
        restore_error: window.SceneZOILocalization.text('Cleanup reported an error. Check the diagnostic records before continuing.'),
        restore_timeout: window.SceneZOILocalization.text('Session cleanup did not finish. Check the diagnostic records.'),
        runtime_error: window.SceneZOILocalization.text('The session stopped after a runtime error. Cleanup was requested.')
    };
    setInterval(function () {
        outfits.retry();
        // Retry the same session request until acknowledged without creating a second session.
        if (pendingCommand) writePacket('request', pendingCommand).catch(function () {});
        if (pendingNavigation && !exiting) writePacket('navigation', pendingNavigation).catch(function () {});
        if (pendingPlayback && !exiting) writePacket('playback', pendingPlayback).catch(function () {});
        if (active && !exiting) {
            writePacket('heartbeat', ['SZ2', client, String(sequence), 'heartbeat', String(++heartbeat)].join('|')).catch(function () {});
            if (window.SceneZOIPanel && window.SceneZOIPanel.snapshot) {
                var panel = window.SceneZOIPanel.snapshot();
                panel.client=client;panel.sequence=sequence;panel.playing=playing;panel.exiting=exiting;
                panel.node=currentNode && currentNode.id || null;panel.visibility=root.style.visibility;
                writePacket('panel_state', JSON.stringify(panel)).catch(function () {});
            }
        }
    }, 1000);
    function applyState(fields) {
        // A closed or superseded panel must not reopen on a repeated terminal status.
        if (!active || fields[0] !== 'SZ2' || fields[1] !== client || fields[2] !== String(sequence)) return;
        var phase = fields[3], code = fields[4];
        // Playing/Preparing may arrive after Exit; preserve the pending Exit and its retries.
        if (phase === 'playing') {
            if (!exiting) { pendingCommand = null; playing = true; show(playingMessage()); }
        }
        else if (phase === 'preparing') {
            if (!exiting) { pendingCommand = null; playing = false; show(window.SceneZOILocalization.text('Preparing all participants…')); }
        }
        else if (phase === 'exiting') { exiting = true; pendingNavigation = null; pendingPlayback = null; playing = false; show(window.SceneZOILocalization.text('Restoring all participants…')); }
        else {
            active = false; exiting = false; pendingNavigation = null; pendingPlayback = null; playing = false;
            pendingCommand = null;
            var addonStop = phase === 'idle' && fields[5] && (code === 'ok' || code === 'addon_requested');
            if (!addonStop && phase === 'idle' && quietEnds[code]) { closePanel(); return; }
            if (window.SceneZOIPanel) window.SceneZOIPanel.expand();
            if (addonStop) {
                var reason = decodedStopReason(fields[5]);
                show(reason ? window.SceneZOILocalization.text('Session ended: {reason}', {reason:reason}) :
                    window.SceneZOILocalization.text('The add-on ended this session.'));
                dismissal = {until:Date.now() + dismissDelay};
                updateDismissal();
            } else show(errors[code] || window.SceneZOILocalization.text('The session ended unexpectedly. Check the diagnostic records.'));
        }
    }
    function pollState() {
        if (!active || reading || furnitureChoice) return;
        reading = true;
        cfg('uimod.cfg_load', 'state').then(function (data) {
            var value = data && data.value !== undefined ? data.value : data;
            if (typeof value !== 'string' || value === lastState) return;
            lastState = value;
            applyState(value.split('|'));
        }).catch(function () {}).then(function () { reading = false; });
    }
    setInterval(function () {
        saveGuard.poll();
        updateDismissal();
        // The generated window scaffold can report layout later; keep its hidden hit area off-screen.
        if (root.style.visibility === 'hidden') updateHitRect();
        pollState();
    }, 250);
    // The panel follows the controlled Zoi: it shows that Zoi's session, or nothing.
    function detachPanel() {
        sessionToken = null;
        if (!active) {
            if (dismissal) closePanel(true);
            return;
        }
        active = false; exiting = false; playing = false; currentNode = null;
        pendingCommand = null; pendingNavigation = null; pendingPlayback = null;
        client = ownClient; sequence = ownSequence; counterBase = 0;
        hasPlan = false; autoMode = false; autoSpeed = false; lastPlan = null;
        renderAutoMode();
        closePanel(true);
    }
    function attachPanel(f) {
        if(furnitureChoice)finishFurnitureChoice(null);
        client = f[3]; sequence = Number(f[4]) || 0;
        active = true; exiting = f[7] === 'exiting'; playing = f[7] === 'playing'; heartbeat = 0;
        pendingCommand = null; pendingNavigation = null; pendingPlayback = null;
        quickNavigationUntil = 0;
        noticeInitiator = null; noticeToken = null; lastState = ''; gameScale = 1;
        hasPlan = false; autoMode = false; autoSpeed = false; lastPlan = null;
        // Counters must beat anything this session has already acknowledged from an earlier binding.
        counterBase = Math.floor(Date.now() / 1000);
        navigationCount = counterBase; playbackCounter = counterBase; acknowledgedPlayback = 0;
        revision = Number(f[5]) || 0;
        restrictedNavigationAllowed = false;
        lastNavigation = null;
        blockedNavigation.clear();
        currentNode = window.SceneZOICatalog.nodes[f[6]] || null;
        openPanel();
        show(playing ? playingMessage() : window.SceneZOILocalization.text('Preparing all participants…'));
    }
    function pollScopedCatalog() {
        var request = scopedCatalogRead;
        if (!request || !active || exiting || request.reading || Date.now() < request.retryAt) return;
        request.reading = true;
        refreshCatalog().then(function () {
            if (scopedCatalogRead !== request) return;
            scopedCatalogRead = null;
            pollNavigation();
        }, function () {
            // Until the current scene's catalog arrives, avoid showing navigation from an older scope.
            request.reading = false;
            request.retryAt = Date.now() + 500;
        });
    }
    function applyFocus(f) {
        if (f[0] !== 'SZ2') return;
        if (f[2] === 'none') {
            if (f.length >= 7) applyState(['SZ2'].concat(f.slice(3)));
            else { scopedCatalogRead = null; detachPanel(); }
            return;
        }
        var samePanel = active && client === f[3] && String(sequence) === f[4] && (!sessionToken || sessionToken === f[2]);
        if (samePanel && sessionToken) return;
        sessionToken = f[2];
        scopedCatalogRead = {reading:false, retryAt:0};
        if (!samePanel) attachPanel(f);
    }
    var readingFocus = false;
    setInterval(function () {
        if (readingFocus) return;
        readingFocus = true;
        cfg('uimod.cfg_load', 'focus_session').then(function (data) {
            var value = data && data.value !== undefined ? data.value : data;
            if (typeof value !== 'string' || value === lastFocus) return;
            lastFocus = value;
            applyFocus(value.split('|'));
        }).catch(function () {}).then(function () { readingFocus = false; pollScopedCatalog(); });
    }, 250);
    function escapeText(value) {
        return String(value).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/"/g, '&quot;');
    }
    function renderAutoMode() {
        if (!autoButton) return;
        autoButton.style.display = hasPlan && active && !exiting ? 'block' : 'none';
        var caption = window.SceneZOILocalization.text(autoMode ? 'Auto-mode (ON)' : 'Auto-mode (OFF)');
        if (autoButton.textContent !== caption) autoButton.textContent = caption;
        autoButton.setAttribute('aria-label', window.SceneZOILocalization.text('Auto-mode'));
        autoButton.setAttribute('aria-pressed', autoMode ? 'true' : 'false');
        autoButton.disabled = clockPaused();
    }
    function applyPlan(value) {
        var fields = value.split('|');
        if (fields[0] !== 'SZ2' || fields[1] !== client || fields[2] !== String(sequence)) return;
        hasPlan = fields[3] === '1'; autoMode = hasPlan && fields[4] === '1';
        autoSpeed = autoMode && fields[7] === '1';
        renderNavigation(); renderPlayback();
    }
    function ensureAutoButton() {
        if (autoButton || !navigation || !navigation.parentNode || !navigation.parentNode.insertBefore) return;
        autoButton = document.createElement('button');
        autoButton.id = 'scene-auto-mode'; autoButton.type = 'button';
        navigation.parentNode.insertBefore(autoButton, navigation);
        autoButton.addEventListener('click', function () {
            if (!active || exiting || !hasPlan || clockPaused()) return;
            var enabled = autoMode ? '0' : '1';
            autoCount = Math.max(autoCount + 1, counterBase + 1);
            writePacket('auto_mode', ['SZ2', client, String(sequence), 'auto_mode', String(autoCount), enabled, String(revision)].join('|')).catch(function () {});
        });
    }
    var readingPlan = false;
    setInterval(function () {
        if (!active || readingPlan) return;
        readingPlan = true;
        cfg('uimod.cfg_load', 'plan_state').then(function (data) {
            var value = data && data.value !== undefined ? data.value : data;
            if (typeof value !== 'string' || value === lastPlan) return;
            lastPlan = value;
            applyPlan(value);
        }).catch(function () {}).then(function () { readingPlan = false; });
    }, 250);
    var navigationRatings = [
        { id: 'GENERAL', label: 'General', shape:
            '<circle cx="6.5" cy="5.5" r="2.4"/><circle cx="17.4" cy="5.5" r="2.4"/>' +
            '<path d="M4.8 9h3.4a2.4 2.4 0 0 1 2.4 2.4v4.5H9V22H7.1v-6.1H5.9V22H4v-6.1H2.4v-4.5A2.4 2.4 0 0 1 4.8 9zM15.6 9h3.6l3 8.4h-2.5V22h-1.8v-4.6h-1V22h-1.8v-4.6h-2.5z"/>' },
        { id: 'SUGGESTIVE', label: 'Suggestive', shape:
            '<path d="M9.5 9c-.2-3.7 3.2-5.6 5.7-3.3C17.7 2 22.8 3.7 22.5 7.5c-.2 3-3.4 5.9-6.5 8.4" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"/>' +
            '<path d="M9.2 22C7.7 20.9 1 16.5 1 12.5 1 8.1 6.4 6.6 9.2 10.4 12 6.6 17.4 8.1 17.4 12.5c0 4-6.7 8.4-8.2 9.5z"/>' },
        { id: 'EXPLICIT', label: 'Explicit', shape:
            '<path d="M6.6 21c-2.8-1.4-4.3-3.6-4.3-6.3 0-2.8 1.3-4.7 2.7-6.5-.1 2.5 1.4 3.2 2.3 3.6C7 8 12.4 6.6 11.8 2c4.4 2 6 5.5 5.2 9.5 1.9-.7 2.6-2 3-3.4 1.3 1.9 1.7 4.1 1.7 6.1 0 3-1.5 5.2-4.3 6.7" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"/>' +
            '<path d="M12 22.5c-1-.7-6-3.8-6-7 0-3 3.8-4 6-1.5 2.2-2.5 6-1.5 6 1.5 0 3.2-5 6.3-6 7z"/>' }
    ];
    var navigationCulture, navigationCollator, sortedNavigation = new WeakMap();
    var ratingOrder = new Map(navigationRatings.map(function (value, index) { return [value.id, index]; }));
    function navigationRating(target, nodes) {
        var rating = -1;
        var visited = Object.create(null);
        while (target && !visited[target.id]) {
            visited[target.id] = true;
            var order = ratingOrder.get(target.content_rating);
            if (order !== undefined) rating = Math.max(rating, order);
            if (target.kind !== 'transition' || rating === navigationRatings.length - 1) break;
            target = nodes[target.destination];
        }
        return rating < 0 ? navigationRatings.length : rating;
    }
    function navigationChoices(node) {
        var culture = window.SceneZOILocalization.culture();
        var nodes = window.SceneZOICatalog.nodes;
        // Ratings, captions and ordering belong to the catalog. A change to
        // who may enter a destination only changes the visible subset.
        if (culture !== navigationCulture) {
            navigationCulture = culture;
            sortedNavigation = new WeakMap();
            if (typeof Intl !== 'undefined' && Intl.Collator) {
                navigationCollator = new Intl.Collator(culture, { sensitivity: 'base' });
            }
        }
        var previous = sortedNavigation.get(node);
        if (previous && previous.nodes === nodes) return previous.choices;
        var choices = node.navigation.map(function (edge, index) {
            var target = nodes[edge.target];
            var caption = typeof edge.label === 'string' && edge.label.trim()
                ? edge.label : target ? target.label : edge.target;
            return {
                id: edge.id, caption: caption, sortCaption: caption.trim(), index: index,
                priority: Number.isInteger(edge.priority) ? edge.priority : 0,
                rating: navigationRating(target, nodes)
            };
        }).sort(function (a, b) {
            return a.priority - b.priority || a.rating - b.rating ||
                (navigationCollator ? navigationCollator.compare(a.sortCaption, b.sortCaption)
                    : a.sortCaption.localeCompare(b.sortCaption)) || a.index - b.index;
        });
        sortedNavigation.set(node, {nodes:nodes, choices:choices});
        return choices;
    }
    function renderNavigation() {
        if(furnitureChoice)return;
        var html = '';
        ensureAutoButton();
        renderAutoMode();
        visibleNavigation.clear();
        if (active && playing && !exiting && lastNavigation && !scopedCatalogRead && !pendingNavigation && !autoMode && !outfits.busy() && currentNode && currentNode.kind !== 'transition') {
            var disabled = clockPaused() ? ' disabled' : '';
            html = navigationChoices(currentNode).map(function (choice) {
                var rating = navigationRatings[choice.rating];
                if (blockedNavigation.has(choice.id) || (!restrictedNavigationAllowed && rating &&
                    (rating.id === 'SUGGESTIVE' || rating.id === 'EXPLICIT'))) return '';
                visibleNavigation.add(choice.id);
                var caption = escapeText(choice.caption);
                var label = rating ? ' aria-label="' + caption + ' (' + window.SceneZOILocalization.html(rating.label) + ')"' : '';
                var icon = rating ? '<svg class="scene-rating-icon" data-rating="' + rating.id +
                    '" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true" focusable="false">' +
                    rating.shape + '</svg>' : '';
                return '<button class="scene-navigation-option" type="button"' + disabled +
                    ' data-option="' + escapeText(choice.id) + '"' + label + '>' +
                    '<span class="scene-navigation-content">' +
                    '<span class="scene-navigation-gutter" aria-hidden="true">' + icon + '</span>' +
                    '<span class="scene-navigation-caption">' + caption + '</span>' +
                    '<span class="scene-navigation-gutter" aria-hidden="true"></span></span></button>';
            }).join('');
        }
        // Preserve the user's scroll position while status/clock polling continues.
        if (html !== navigationMarkup) { navigation.innerHTML = html; navigationMarkup = html; }
        updateHitRect();
    }
    navigation.addEventListener('click', function (event) {
        var option, element = event.target;
        while (element && element !== navigation) {
            option = element.getAttribute && element.getAttribute('data-option');
            if (option) break;
            element = element.parentNode;
        }
        if (!option || !sessionToken || !active || !playing || exiting || clockPaused() || scopedCatalogRead || pendingNavigation || autoMode || outfits.busy() || !currentNode || currentNode.kind === 'transition') return;
        if (!visibleNavigation.has(option)) return;
        pendingNavigation = ['SZ2', client, String(sequence), 'navigate', String(++navigationCount), option, String(revision), sessionToken].join('|');
        quickNavigationUntil = Date.now() + 2000;
        writePacket('navigation', pendingNavigation).catch(function () {});
        show(window.SceneZOILocalization.text('Changing scene…'));
    });
    var readingNavigation = false;
    function pollNavigation() {
        if (!active || exiting || scopedCatalogRead || readingNavigation) return;
        readingNavigation = true;
        cfg('uimod.cfg_load', 'navigation_state').then(function (data) {
            if (!active || exiting) return;
            var value = data && data.value !== undefined ? data.value : data;
            if (typeof value !== 'string') return;
            var fields = value.split('|');
            if (fields[0] !== 'SZ2' || fields[1] !== client || fields[2] !== String(sequence)) return;
            if (!sessionToken || fields[7] !== sessionToken) return;
            var nextRevision = Number(fields[3]), acknowledged = Number(fields[5]);
            var node = window.SceneZOICatalog.nodes[fields[4]];
            if (nextRevision < revision || !node) return;
            if (pendingNavigation && acknowledged < navigationCount) return;
            // A fresh catalog can rename destinations without changing the navigation packet.
            if (value === lastNavigation && node === currentNode) return;
            lastNavigation = value;
            revision = nextRevision; currentNode = node;
            restrictedNavigationAllowed = fields[8] !== '0';
            blockedNavigation = new Set(fields[9] ? fields[9].split('+') : []);
            if (pendingNavigation && acknowledged === navigationCount) pendingNavigation = null;
            if (fields[6] === 'task_route_error') show(window.SceneZOILocalization.text('The automatic scene could not load. The current scene continues.'));
            else if (fields[6] === 'navigation_error') show(window.SceneZOILocalization.text('That scene could not load. The current scene continues.'));
            else if (fields[6] === 'navigation_locked') show(playingMessage());
            else if (fields[6] === 'stale_navigation') show(window.SceneZOILocalization.text('Scene navigation changed. Choose again.'));
            else if (playing) show(playingMessage());
            else renderNavigation();
        }).catch(function () {}).then(function () { readingNavigation = false; });
    }
    setInterval(pollNavigation, 300);
    setInterval(function () {
        // The node acknowledgement is published after playback starts. Finish reading the phase if it is still preparing.
        if (!active || exiting || Date.now() >= quickNavigationUntil || (!pendingNavigation && playing)) return;
        if (pendingNavigation) pollNavigation();
        else pollState();
    }, 100);
    function clockPaused() { return active && gameScale === 0; }
    function playingMessage() {
        return gameScale === 0 ? window.SceneZOILocalization.text('Paused with the game clock') : currentNode && currentNode.kind === 'transition' ? window.SceneZOILocalization.text('Transition in progress') : '';
    }
    function renderPlayback() {
        if (panelActions) panelActions.render();
        speedLabel.textContent = 'x' + speeds[speedIndex - 1].toFixed(2);
        speedDown.disabled = !active || !playing || exiting || clockPaused() || autoSpeed || speedIndex === 1;
        speedUp.disabled = !active || !playing || exiting || clockPaused() || autoSpeed || speedIndex === speeds.length;
        speedDown.setAttribute('aria-disabled', String(speedDown.disabled));
        speedUp.setAttribute('aria-disabled', String(speedUp.disabled));
        speedDots.innerHTML = speeds.map(function (_, index) {
            return '<span class="speed-dot' + (index + 1 === speedIndex ? ' selected' : '') + '"></span>';
        }).join('');
    }
    function selectSpeed(index) {
        if (!active || !playing || exiting || clockPaused() || autoSpeed || index < 1 || index > speeds.length || index === speedIndex) return;
        speedIndex = index;
        pendingPlayback = ['SZ2', client, String(sequence), 'speed', String(++playbackCounter), String(index)].join('|');
        writePacket('playback', pendingPlayback).catch(function () {});
        renderPlayback();
    }
    speedDown.addEventListener('click', function () { selectSpeed(speedIndex - 1); });
    speedUp.addEventListener('click', function () { selectSpeed(speedIndex + 1); });
    var readingPlayback = false;
    var eye = document.getElementById('scene-first-person');
    var eyeToken = '', eyeViewer = '', eyeSerial = 0, eyePending = 0;
    eye.addEventListener('click', function () {
        if (!active || !playing || exiting || clockPaused() || eyeToken !== sessionToken || !eyeViewer || eyePending) return;
        eyeSerial = Math.max(eyeSerial + 1, Date.now());
        eyePending = eyeSerial;
        eye.disabled = true;
        var desired = eye.getAttribute('aria-pressed') === 'true' ? 'off' : 'on';
        writePacket('first_person', ['SZ2', sessionToken, eyeViewer, eyeSerial, desired].join('|'))
            .catch(function () { eyePending = 0; });
    });
    setInterval(function () {
        if (!active || exiting || readingPlayback) return;
        readingPlayback = true;
        cfg('uimod.cfg_load', 'playback_state').then(function (data) {
            if (!active || exiting) return;
            var value = data && data.value !== undefined ? data.value : data;
            if (typeof value !== 'string') return;
            var fields = value.split('|');
            if (fields[0] !== 'SZ2' || fields[1] !== client || fields[2] !== String(sequence)) return;
            var acknowledged = Number(fields[3]), index = Number(fields[4]), scale = Number(fields[5]);
            if (fields[7] === sessionToken) {
                if (eyeToken !== sessionToken || eyeViewer !== fields[8] || Number(fields[10]) >= eyePending) eyePending = 0;
                eyeToken = sessionToken;
                eyeViewer = fields[8];
                eye.setAttribute('aria-pressed', fields[9] === 'on' ? 'true' : 'false');
                eye.disabled = !playing || exiting || scale === 0 || !eyeViewer || eyeViewer === 'none' || !!eyePending;
            }
            if (!Number.isInteger(acknowledged) || acknowledged < acknowledgedPlayback ||
                !Number.isInteger(index) || index < 1 || index > speeds.length || !Number.isFinite(scale) || scale < 0) return;
            // Pause is independent of a speed-command acknowledgement. Never leave input
            // enabled while waiting for an earlier click to reach the runtime.
            var pausedChanged = (gameScale === 0) !== (scale === 0);
            gameScale = scale;
            if (pausedChanged) {
                if (clockPaused()) { pendingNavigation = null; pendingPlayback = null; }
                updateHitRect(); outfits.update(); renderNavigation(); renderPlayback();
                exit.disabled = exiting || clockPaused();
                if (clockPaused() || playing && !pendingNavigation) status.textContent = playingMessage();
            }
            if (pendingPlayback && acknowledged < playbackCounter) return;
            acknowledgedPlayback = acknowledged;
            if (pendingPlayback && acknowledged >= playbackCounter) pendingPlayback = null;
            speedIndex = index; gameScale = scale;
            renderPlayback();
            if (playing && !pendingNavigation && pausedChanged) status.textContent = playingMessage();
        }).catch(function () {}).then(function () { readingPlayback = false; });
    }, 350);
    renderPlayback();
    window.addEventListener('beforeunload', function () { if (active) send('exit'); });
})();

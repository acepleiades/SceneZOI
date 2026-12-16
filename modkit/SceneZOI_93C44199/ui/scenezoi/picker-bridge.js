// Transport for the independent picker. Keep the UI responsive on a paused clock.
(function () {
    'use strict';
    var view = window.SceneZOIPicker, controls = window.SceneZOIControls;
    var active = null, reading = false, retired = null;
    function cfg(key, value) {
        var args = {mod_id:wf.MOD_ID, section:'scenezoi_runtime', key:'picker_' + key};
        if (value !== undefined) args.value = value;
        return inzoi.cli.execute(value === undefined ? 'uimod.cfg_load' : 'uimod.cfg_save', args).then(function(r) {
            if (r && r.success === false) throw Error('picker mailbox unavailable');
            if (value !== undefined) return;
            var data = r && r.data !== undefined ? r.data : r;
            if (typeof data === 'string' && data.charAt(0) === '{') data = JSON.parse(data);
            return String(data && data.value !== undefined ? data.value : data || '').split('|');
        });
    }
    function decode(hex) {
        if (!hex || hex.length % 2 || /[^a-f0-9]/i.test(hex)) throw Error('Invalid picker data');
        return decodeURIComponent(hex.replace(/../g,function(b){return '%'+b;}));
    }
    function capture(p, on) {
        if (p.capture === on) return;
        p.capture = on;
        window.SceneZOIPanel.setPickerInput(on);
        var el = document.getElementById('scene-picker');
        if (el) el.style.visibility = on ? 'visible' : 'hidden';
    }
    function close(p) {
        if (p !== active) return;
        retired = p.token;
        active = null;
        try { view.close(); } finally { capture(p, false); }
    }
    function done(p, result) {
        if (p !== active || p.reply) return;
        if (result.action === 'profile') {
            if (p.profile || !p.capture) return;
            // Hide immediately so only the native child receives the next click.
            // Keep the draft and scroll position alive until the child closes.
            p.profile = {seq:String(++p.seq), id:result.target_id};
            capture(p, false);
            poll();
            return;
        }
        var fields=['SZ2', p.token, result.action === 'confirm' ? 'confirm' : 'cancel'];
        if (result.action === 'confirm') fields.push(result.participants.join('+'));
        p.reply=fields.join('|');
        capture(p, false);
        // Serialize with any in-flight heartbeat. A lost write is retried until acknowledged.
        poll();
    }
    function heartbeat(p) {
        if (active !== p) return;
        if (p.reply) return cfg('action',p.reply);
        if (p.profile && !p.profile.ack) {
            return cfg('action', ['SZ2',p.token,'profile',p.profile.seq,p.profile.id].join('|'));
        }
        var ids = view.visibleIds && p.capture ? view.visibleIds() : [];
        // Do not abandon a request halfway through a scroll. B1 captures each
        // face only once and reuses one mailbox for the next visible card.
        if (p.capture && p.image && ++p.wait>10) { p.seen[p.image]=true; p.image=null; }
        if (!p.image) {
            p.image=ids.filter(function(candidate){return !p.seen[candidate];})[0];
            p.wait=0;
        }
        var id=p.capture && p.image;
        var now = Date.now();
        if (!id && now-p.beat<900) return;
        var fields = ['SZ2',p.token,'live',String(++p.seq)];
        p.beat = now;
        if (id) fields.push(id);
        return cfg('action', fields.join('|')).then(function(){
            if (active!==p || p.reply || !id) return;
            return cfg('portrait').then(function(f){
                if (active!==p || p.reply || f[1]!==p.token || f[2]!==id) return;
                p.seen[id]=true; p.image=null;
                if (f[3]!=='none') view.portrait(id,decode(f[3]));
            });
        });
    }
    function update(f) {
        if (active && (f[1]!==active.token || f[2]==='closed')) close(active);
        if (f[0]!=='SZ2' || f[1]===retired || (f[2]!=='open' && f[2]!=='hidden')) return;
        if (active) {
            if (active.profile && f[3]===active.profile.seq) {
                active.profile.ack=true;
                if (f[2]==='open') {
                    active.profile=null;
                    capture(active,true);
                    view.resumeProfile(f[4]==='failed');
                }
            }
            if (!active.reply && !active.profile) capture(active,f[2]==='open');
            return heartbeat(active);
        }
        if (f[2]==='hidden') return;
        return cfg('view').then(function(body){
            if (body[1]!==f[1] || body[2]!=='view') return;
            var model=JSON.parse(decode(body[3]));
            if (model.token!==f[1]) return;
            var p=active={token:f[1],seen:{},seq:0,beat:0};
            model.people.forEach(function(row){ if (row.portrait_url) p.seen[row.id]=true; });
            try {
                if (!controls.available() || !view.open(model,function(result){done(p,result);})) {
                    done(p,{action:'cancel'});
                } else capture(p,true);
            } catch (e) {
                view.close();
                done(p,{action:'cancel'});
            }
            return heartbeat(p);
        });
    }
    function poll(){
        if (reading) return;
        reading=true;
        return cfg('state').then(update).then(function(){
            if (active) active.errors=0;
        },function(){
            if (active && (active.errors=(active.errors||0)+1)>20) close(active);
        }).then(function(){reading=false;});
    }
    setInterval(poll,180);
})();

-- The focused panel polls frequently. Identical updates should avoid not only
-- writes, but also reconstruction, localization, sorting and encoding.
package.path='modkit/SceneZOI_93C44199/workspace/lua/B1/?.lua;'..package.path
local P=require('SceneZOI.Protocol')
local J=require('SceneZOI.Json')
local writes,attempts,failed={},0,nil
local language='en-US'
inzoi={cli={execute=function(command)
    if command=='gameplay.get_settings' then return true,nil,J.encode({language=language}) end
    local key,packet=command:match(' key=([%w_]+) value=(.*)$')
    assert(key,command)
    attempts=attempts+1
    if failed==key then return false end
    writes[key]=packet
    return true
end}}
local source={messages={},warnings={},labels={['en-US']={},['it-IT']={}}}
package.loaded['SceneZOI.DataFiles']={get=function()return source end}
package.loaded['SceneZOI.LocalizationData']={compile=function(data)return data end}
local voices={archetypes={},contexts={},sets={v={label='Voice'}}}
local faces={sets={e={label='Default',body='male'}}}
package.loaded['SceneZOI.VoiceLibrary']={get=function()return voices end}
package.loaded['SceneZOI.ExpressionLibrary']={get=function()return faces end}
local rotations={bone={1,2,3}}
package.loaded['SceneZOI.Attachment']={preview=function()return {mesh='asset',rotations=rotations}end}
local L=require('SceneZOI.Localization')
local Voice=require('SceneZOI.VoicePersonality')
local Expression=require('SceneZOI.Personality')
local Outfit=require('SceneZOI.OutfitControl')
local Preview=require('SceneZOI.AttachmentPreview')
local Settings=require('SceneZOI.Settings')
local person={id='9',outfit_name='4566',outfit_rows='one',expression_body='male',expression_set='e',
    voice_loaded=true,voice_body='male',voice_profile={sets={talk='v'}}}
local item={id='test',engine={id='attachment'},context={node={attachment={participant='actor'}}}}
local s={client='panel',sequence='1',revision=1,token='a.1',participants={person},
    started=true,bindings={actor=person},subsystems={items={item}}}
local function tick()
    Voice.publish(s)
    Expression.publish(s)
    Outfit.publish(s)
    Preview.publish(s,.11)
    Settings.publish(s)
end
local function fields(key)return P.unpack(writes[key])end
local function voice()return J.decode(P.decode(fields('voice_state')[6]))end
local function face()return P.decode(fields('personality_state')[7]:match('^%x+:(%x+):'))end
local function preview()return J.decode(P.decode(fields('attachment_preview_state')[7]))end

L.refresh()
local before=attempts
tick()
assert(attempts==before+9 and voice().participants['9'].sets.talk=='v' and face()=='Default')
before=attempts
local function unexpected()error('Unchanged panel work')end
local pack,encode,json,label,sort=P.pack,P.encode,J.encode,L.label,table.sort
P.pack,P.encode,J.encode,L.label,table.sort=unexpected,unexpected,unexpected,unexpected,unexpected
for _=1,100 do tick() end
P.pack,P.encode,J.encode,L.label,table.sort=pack,encode,json,label,sort
assert(attempts==before)

-- In-place updates of the existing objects must not modify their snapshots.
person.voice_profile.sets.talk='new'
person.outfit_rows='two'
person.expression_error='missing'
rotations.bone[1]=42
tick()
assert(attempts==before+4 and voice().participants['9'].sets.talk=='new')
assert(fields('outfit_state')[6]=='9:4566:'..P.encode('two'))
assert(fields('personality_state')[6]:find(P.encode('missing'),1,true))
assert(preview()[1].rotations.bone[1]==42)
person.voice_loaded=false
person.outfit_name=nil
person.expression_body=nil
tick()
assert(not next(voice().participants) and fields('outfit_state')[6]=='none' and fields('personality_state')[6]=='none')

-- Compiled pack snapshots are swapped on source changes, and label data can
-- refresh separately, even under the same language.
voices={archetypes={},contexts={},sets={v={label='New voice'}}}
faces={sets={e={label='New expression',body='male'}}}
tick()
assert(voice().sets.v.label=='New voice' and face()=='New expression')
source={messages={},warnings={},labels={['en-US']={['voice_set.v']='Speaker',['expression_set.e']='Smile'},
    ['it-IT']={['voice_set.v']='Voce',['expression_set.e']='Sorriso'}}}
L.refresh()
tick()
assert(voice().sets.v.label=='Speaker' and face()=='Smile')
language='it-IT'
L.refresh()
tick()
assert(voice().sets.v.label=='Voce' and face()=='Sorriso')

-- A failed write may never acknowledge new state. An unchanged retry and
-- focus rebind must both resend, without recomputing localized bodies.
failed='voice_state'
s.voice_ack,s.voice_code=2,'voice_storage'
J.encode,L.label=unexpected,unexpected
tick()
assert(fields('voice_state')[4]=='0')
failed=nil
tick()
assert(fields('voice_state')[4]=='2' and fields('voice_state')[5]=='voice_storage')
before=attempts
s.outfit_state,s.voice_state,s.personality_state,s.attachment_preview_state=nil,nil,nil,nil
Settings.forget(s)
tick()
assert(attempts==before+9)
s.client,s.sequence,s.revision='changed','2',4
tick()
for _,key in ipairs({'voice_state','personality_state','outfit_state','attachment_preview_state','settings_audio_state'})do
    local f=fields(key)
    assert(f[1]=='changed' and f[2]=='2' and f[3]=='4')
end
J.encode,L.label=json,label
s.preparing=true
tick()
assert(fields('settings_audio_state')[5]=='busy' and fields('voice_state')[5]=='busy' and #preview()==0)
s.preparing=false
tick()
assert(fields('voice_state')[5]=='voice_storage' and #preview()==1)
print('Panel publication passed unchanged updates, nested edits, labels, retries, focus and revision changes.')

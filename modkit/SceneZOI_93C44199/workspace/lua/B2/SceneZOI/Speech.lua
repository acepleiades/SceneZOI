-- The session participant carries both messages even when a bystander speaks.
local Protocol=require("SceneZOI.Protocol")
local M={}
local function perform(f)
    local function entity(value)
        local id=inzoi.FB1EntityId()
        id.Value=assert(math.tointeger(tonumber(value)))
        return id
    end
    local speaker,target=entity(f[5]),entity(f[6])
    local kind
    if f[4]=="show" then
        local manager=inzoi.getB2Manager("FB2EntityManager")
        assert(manager:FindCharacter(speaker) and manager:FindCharacter(target))
        kind="AddSpeechBubble"
    elseif f[4]=="clear" then kind="RemoveSpeechBubble"
    else return end
    local context=inzoi.FB2ScriptContext(speaker,target,inzoi.EB1ScriptReason.Howling)
    local cmd=inzoi.FB1Execute()
    cmd.BaseObject=inzoi.EB1BaseObject.Self
    cmd.Command=inzoi.EB1ExecuteType[kind]
    cmd.S1,cmd.S2,cmd.F1,cmd.Prob=f[7],"None",0,1
    inzoi.FB2Script_SpeechBubble["Execute_"..kind](context,cmd)
end
function M.receive(owner,content)
    local f=Protocol.unpack(content)
    if not f or #f~=7 then return end
    local ok=pcall(perform,f)
    if f[4]=="show" then
        inzoi.message.send_to_client(owner:GetEntityId(),"SceneZOI.SpeechAck",Protocol.pack(f[1],f[2],f[3],ok and "ok" or "failed"))
    end
end
return M

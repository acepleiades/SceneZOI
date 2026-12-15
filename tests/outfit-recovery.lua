-- Cross the real simulation / host packet boundary, with a native resolver
-- that can restore a full outfit independently of SceneZOI between two nodes.
local root = "modkit/SceneZOI_93C44199/workspace/lua/"
package.path = root.."B1/?.lua;"..root.."B2/?.lua;"..package.path
local C = assert(loadfile("tests/support/containers.lua"))()
local log = {}
package.loaded["SceneZOI.Diagnostics"] = {record=function(event, fields)
    assert(event == "outfit_recovery")
    log[#log+1] = fields
end}
package.loaded["SceneZOI.Profiles"] = {body=function() return {coverage_bit=7} end}
local Body = require("SceneZOI.BodyRegion")
-- Only the Unreal component operations are stubbed. Coverage comes from
-- the actual resolved garment flags via BodyRegion.attachment_covered.
Body.prepare, Body.ready, Body.enter = function() return true end, function() return true end, function() end
package.loaded["SceneZOI.MaterialMatch"] = {}
package.loaded["SceneZOI.AttachmentRestPose"] = {}
inzoi = {EB2ComponentType={Appearance=1}, EB1ChangeOutfitReason={Script=2},
    FB1StyleSetting=C.style, FB1GarmentDescription=function() return {} end}
local Wardrobe = require("SceneZOI.Wardrobe")
local Outfit = require("SceneZOI.Outfit")
local Control = require("SceneZOI.OutfitControl")
local P = require("SceneZOI.Protocol")
local Appearance = require("SceneZOI.Appearance")
local Attach = require("SceneZOI.Attachment")

local other = {Reason=2, Outfit={CostumeId="other_system"}}
local layers, style, native = {other}, C.style(), {GarmentId="swim_outfit"}
local garments = style.Outfit.Garments
garments.Full = native
garments.InnerUnder = {GarmentId="normalized_base"}
local setting = {FinalStyle=style, Outfit={ActiveStyleList=layers}}
local appearance = {refreshes=0}
function appearance:GetAppearanceSetting() return setting end
function appearance:GetActiveCostumeIdByReason() return layers[#layers].Outfit.CostumeId end
function appearance:RemoveCostumeByCostumeId(id, reason)
    assert(id == "SceneZOI_Demo_Outfit" and reason == 2 and layers[2].Outfit.CostumeId == id)
    layers[2], garments.Full = nil, native
end
function appearance:EmplaceActiveOutfit(layer)
    assert(#layers == 1 and layers[1] == other)
    layers[2] = layer
    local full = layer.Outfit.Garments.Full
    if not self.forced and full and full.GarmentId == "None" then garments.Full = nil end
end
function appearance:RefreshAppearance() self.refreshes = self.refreshes + 1 end
local actor = {AppearanceComponent={AppearanceSetting=setting},
    Mesh={GetAnimInstance=function() return 1 end, GetBoneIndex=function() return 0 end},
    GetComponent=function() return appearance end, GetFirstName=function() return "Sample" end,
    GetLastName=function() return "Participant" end}
local participant = {actor=actor, id="1", role="a"}
local lease = {revision=1, token="session"}
local spec = {participant="a", when_undressed=true, body_profile="test.coverage"}
local session = {token=lease.token, node={id="second", attachment=spec, outfits={b={remove_slots={"Bottom","Full"}}}},
    participants={participant}, require_resolved_outfit=true, coverage_owner=participant, defer_visibility=true}
local component = {GetSkeletalMeshAsset=function() return "asset" end, GetNumBones=function() return 1 end,
    GetNumMaterials=function() return 1 end, GetMaterial=function() return true end,
    SetHiddenInGame=function(self, hidden) self.bHiddenInGame=hidden end}
session.attachment = {actor=actor, parent=actor.Mesh, component=component, ready_frames=0, poseable=false}
session.attachment_asset = "asset"
local function reconcile(slots)
    session.revision, session.scene_revision = lease.revision, lease.revision
    Outfit.apply(actor, lease, slots or {})
    local ack = P.unpack(Wardrobe.inventory(actor, lease))
    Control.receive(session, actor, ack)
    session.removed_slots = participant.removed_slots
    for _=1,4 do Appearance.ready(session) end
    assert(Appearance.status(session) == "appearance=ready", Appearance.status(session))
    return ack
end
local function handoff(hidden)
    session.hide_attachment = spec.when_undressed and Body.attachment_covered(actor, spec.body_profile)
    session.attachment.ready_frames = 0
    assert(Attach.prepare(session, actor), session.attachment_wait)
    assert(not Attach.ready(session) and not Attach.ready(session) and Attach.ready(session))
    Attach.enter(session)
    assert(component.bHiddenInGame == hidden)
end
Appearance.capture(participant)
Wardrobe.capture(actor, lease)
reconcile({"Top","Bottom","Full","InnerUnder","InnerTop"})
handoff(false)
reconcile()
assert(appearance.refreshes == 1 and #log == 0, "Healthy layers and normalized base slots need no repair")

-- The second node only changes the other participant. The full outfit has
-- returned even though our layer is still present and the request is identical.
lease.revision, garments.Full = 2, native
local old = reconcile()
assert(not garments.Full and participant.removed_slots.Full and appearance.refreshes == 2)
assert(#log == 1 and log[1].reason == "garment_returned" and log[1].previous_garment == native.GarmentId
    and log[1].resolved_garment == "None")
handoff(false)
reconcile()
assert(#log == 1 and appearance.refreshes == 2, "Duplicate Prepare must not rebuild again")

-- A game-owned override wins even after repair. Prepare hidden instead of
-- waiting indefinitely, only when the confirmed clothing really covers it.
lease.revision, layers[2], garments.Full, appearance.forced, native.BodyFlags = 3, nil, native, true, 1 << 7
local current = reconcile()
for _=1,10 do reconcile() end
assert(appearance.refreshes == 3 and #log == 2 and log[2].reason == "missing_layer")
assert(log[2].resolved_garment == native.GarmentId)
Control.receive(session, actor, old)
assert(participant.outfit_revision == 3 and #log == 2)
handoff(true)
spec.when_undressed = false
assert(not Attach.prepare(session, actor) and session.attachment_wait == "Full:swim_outfit")
spec.when_undressed, native.BodyFlags = true, 0
assert(not Attach.prepare(session, actor), "Visible attachments must still wait")
native.BodyFlags, session.scene_revision = 1 << 7, 4
assert(not Attach.prepare(session, actor), "An old ack cannot authorize the next node")
session.scene_revision, garments.Full = 3, {GarmentId="different_outfit"}
assert(not Attach.prepare(session, actor) and not Attach.ready(session), "Unexpected native clothing must still block")
garments.Full = native
local no_repair = {table.unpack(current,1,8)}
Control.receive(session, actor, no_repair)
assert(not Attach.prepare(session, actor), "An ordinary resolved result alone is insufficient")

-- Manual restore survives a retry of the original removal. A later node
-- may remove the same piece again, and Exit leaves foreign layers intact.
local piece
for _, item in ipairs(lease.wardrobe.items) do if item.key == "Full" then piece = item.id end end
assert(Wardrobe.toggle(lease, piece, true))
lease.outfit_counter, appearance.forced = 1, false
session.node.outfits.a = {remove_slots={"Full"}}
reconcile()
Control.receive(session, actor, current)
assert(not participant.removed_slots.Full and not participant.outfit_repaired and garments.Full)
reconcile()
assert(appearance.refreshes == 4 and not participant.removed_slots.Full)
lease.revision = 4
reconcile({"Full"})
assert(not garments.Full and participant.removed_slots.Full)
handoff(false)
lease.revision, layers[2] = 5, nil
reconcile()
assert(layers[2] and #log == 3 and log[3].reason == "missing_layer" and not log[3].slot)
Outfit.restore(actor, lease)
assert(#layers == 1 and layers[1] == other and garments.Full == native and not lease.outfit_repair)
print("Outfit recovery passed: retained layer, forced cover, bounded retries, stale replies, manual changes and restoration.")

-- Feed a captured client snapshot to B2, then return the settled outfit to
-- B1 before the last participant is ready. No outfit choice may leak to
-- another participant or mutate the scene declaration.
local root = "modkit/SceneZOI_93C44199/workspace/lua/"
package.path = root.."B1/?.lua;"..root.."B2/?.lua;"..package.path
local C = dofile("tests/support/containers.lua")
local P, Json = require("SceneZOI.Protocol"), require("SceneZOI.Json")
local Catalog = require("SceneZOI.Catalog")
local Appearance, Control = require("SceneZOI.Appearance"), require("SceneZOI.OutfitControl")
local Session, Wardrobe = require("SceneZOI.Session"), require("SceneZOI.Wardrobe")
local Outfit = require("SceneZOI.Outfit")
local slots = {"Top","Bottom","Full","Jacket","Shoes","Socks","InnerTop","InnerUnder","Stockings","Gloves","Scarf"}
local directive = {remove_slots=slots,preserve_swimwear=true}
local node = {id="example.swim",participants={a={body="female"}},anchor_participant="a",
    tracks={a="body"}, outfits={a=directive},content_rating="GENERAL"}
local rows = {
    custom_top={subCategories={"Swimsuit"},outfitCategoryTags={"Everyday","Swimwear"}},
    custom_bottom={outfitCategoryTags={7}},
    shirt={subCategories={"SweatShirt"},outfitCategoryTags={"Everyday","Swimwear"}},
    skirt={tags={"BikiniPrint"},outfitCategoryTags={"Everyday"}},
    mod_suit={tags={"Bikini"}},
}
local calls = 0
inzoi = {EB2ComponentType={Appearance=1},EB1ChangeOutfitReason={Script=2},
    FB1StyleSetting=C.style, FB1GarmentDescription=function() return {} end,
    cli={execute=function(cmd)
        calls=calls+1
        local id=cmd:match('^data%.table_get alias=Garment%a+ row="([%w_]+)"$')
        if id and rows[id] then return true,nil,Json.encode(rows[id]) end
        error("No metadata available")
    end}}
local base, temporary, final = C.style(), C.style(), C.style()
base.Outfit.Garments.Top={GarmentId="custom_top"}
base.Outfit.Garments.Bottom={GarmentId="custom_bottom"}
temporary.Outfit.Garments.Full={GarmentId="mod_suit"}
final.Outfit.Garments.Top={GarmentId="shirt",CustomGarmentName="Swimsuit"}
final.Outfit.Garments.Bottom={GarmentId="skirt"}
final.StyleCategory=7
local setting = {FinalStyle=final,Outfit={BaseStyle=base,ActiveStyleList={temporary}}}
local appearance = {AppearanceSetting=setting}
function appearance:GetAppearanceSetting() return setting end
function appearance:GetActiveCostumeIdByReason() return self.layer.Outfit.CostumeId end
function appearance:EmplaceActiveOutfit(layer)
    self.layer=layer
    for slot in pairs(layer.Outfit.Garments:ToTable()) do final.Outfit.Garments[slot]=nil end
end
function appearance:RefreshAppearance()end
local actor={AppearanceComponent=appearance,Mesh={GetAnimInstance=function() return 1 end},
    GetComponent=function() return appearance end,GetFirstName=function()return "A"end,GetLastName=function()return "B"end}
local p={id="1",actor=actor,role="a",body="female"}
local session={token="swim",node=node,participants={p},revision=1,require_resolved_outfit=true}
directive.preserve_swimwear=false
assert(not Catalog.simulation(node,p,{p}).swimwear and calls==0)
directive.preserve_swimwear=true
local snapshot=Json.decode(Json.encode(Catalog.simulation(node,p,{p})))
assert(not node.swimwear and snapshot.swimwear.Full[1]=="mod_suit")
for _,env in ipairs({"B1","B2"}) do
    local V=dofile(root..env.."/SceneZOI/DataValidation.lua")
    V.outfits(snapshot.outfits,node.participants,snapshot.swimwear)
    assert(not pcall(V.outfits,{a={remove_slots={},preserve_swimwear="true"}},node.participants))
    assert(not pcall(V.outfits,snapshot.outfits,node.participants,{Full={123}}))
end
local lease = {token=session.token,revision=1}
local function resolve()
    lease.wardrobe=nil
    Wardrobe.capture(actor,lease)
    local removed=Wardrobe.except_swimwear(lease,slots,snapshot.swimwear)
    return require("SceneZOI.OutfitState").merge(nil,removed),removed
end
local everyday=resolve()
assert(everyday.Top and everyday.Bottom and everyday.Full,"Do not preserve a category, name or stale slot alone")
local g=final.Outfit.Garments
g.Full={GarmentId="W_CHY_Swim001_001"}
assert(not resolve().Full)
g.Full={GarmentId="None",MeshId="M_Swim001",BodyFlags=0x10000}
assert(not resolve().Full)
local coverage=require("SceneZOI.ContactGarments").read(actor)
assert(coverage.raw==0x10000 and coverage.body==0,"A swimsuit should not add thick clothing clearance")
g.Full={GarmentId="W_PostSwim001_001"}
assert(resolve().Full,"An arbitrary word containing 'Swim' is not a swimsuit family")
g.Full={GarmentId="mod_suit"}
assert(not resolve().Full)
g.Full=nil
g.Top,g.Bottom=base.Outfit.Garments.Top,base.Outfit.Garments.Bottom
g.Jacket,g.Shoes,g.Hat={GarmentId="coat"},{GarmentId="boots"},{GarmentId="hat"}
final.Outfit.Accessories.Glasses={AccessoryId="frames"}
final.Outfit.PrintedAccessories:Add({PrintedAccessoryData={head={PrintedAccessoryId="print"}}})
Appearance.capture(p)
local kept,removed=resolve()
assert(not kept.Top and not kept.Bottom and kept.Jacket and kept.Shoes and not kept.Hat)
assert(#slots==11 and #removed==9)
Outfit.apply(actor,lease,removed)
assert(not appearance.layer.Outfit.Garments.Top and not appearance.layer.Outfit.Garments.Bottom)
assert(not next(appearance.layer.Outfit.Accessories:ToTable()) and #appearance.layer.Outfit.PrintedAccessories==0)
Control.receive(session,actor,P.unpack(Wardrobe.inventory(actor,lease)))
Session.bind(session)
for _=1,4 do Appearance.ready(session) end
assert(Appearance.status(session)=="appearance=ready",Appearance.status(session))
assert(not p.removed_slots.Top and not p.removed_slots.Bottom and p.removed_slots.Shoes)
assert(g.Hat and final.Outfit.Accessories.Glasses and #final.Outfit.PrintedAccessories==1)
print("Swimwear exception passed: catalog, native IDs, settled layers, ordinary clothes, accessories and early acknowledgement.")

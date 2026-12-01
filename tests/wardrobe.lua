package.path="modkit/SceneZOI_93C44199/workspace/lua/B2/?.lua;"..package.path
local C=assert(loadfile("tests/support/containers.lua"))()
inzoi={EB2ComponentType={Appearance=2},EB1ChangeOutfitReason={Script=2},FB1StyleSetting=C.style,
    FB1GarmentDescription=function() return {} end,FB1AccessoryDescription=function() return {} end,
    FB1PrintedAccessoryDescription=function() return {PrintedAccessoryData=C.map()} end}
local source=C.style()
source.Outfit.Garments:Add("Top",{GarmentId="modded_shirt",MeshId="mesh",CustomGarmentName="My shirt",VectorParameters={Tint="red"}})
source.Outfit.Garments:Add("Hat",{GarmentId="hat",MeshId="hat_mesh"})
source.Outfit.Accessories:Add("Bag",{AccessoryId="hand_bag",AccessoryMeshId="bag_mesh",AccessoryTransformData={hand_r={scale=1.5}},VectorParameters={Tint="blue"}})
source.Outfit.PrintedAccessories:Add({PrintedAccessoryName="canvas",bHasUnlockedItems=true,PrintedAccessoryData=C.map({
    hand_l={PrintedAccessoryId="canvas_bag",SaveData={scale=.8}},head={PrintedAccessoryId="canvas_hat",SaveData={scale=1.2}}})})
local appearance={active="None",refreshes=0}
function appearance:GetAppearanceSetting()
    local layers={}
    for _,style in ipairs(self.overlays or {}) do layers[#layers+1]=style end
    if self.layer then layers[#layers+1]=self.layer end
    return {FinalStyle=source,Outfit={BaseStyle=self.base,ActiveStyleList=layers}}
end
function appearance:GetActiveCostumeIdByReason() return self.active end
function appearance:EmplaceActiveOutfit(style) self.active="SceneZOI_Demo_Outfit";self.layer=style end
function appearance:RemoveCostumeByCostumeId() self.active="None";self.layer=nil end
function appearance:RefreshAppearance() self.refreshes=self.refreshes+1 end
local owner={GetComponent=function() return appearance end,GetFirstName=function() return "Zoë" end,GetLastName=function() return "Jang" end}
local W=require("SceneZOI.Wardrobe")
local Outfit=require("SceneZOI.Outfit")
local P=require("SceneZOI.Protocol")
local lease={token="test",revision=1}
W.capture(owner,lease)
local original=lease.wardrobe
W.capture(owner,lease);assert(lease.wardrobe==original)
local items={};for _,item in ipairs(original.items) do items[item.key]=item end
assert(#original.items==5 and items.Top and items.Bag and items["1/hand_l"] and items["1/head"])
assert(P.decode(P.encode("Zoë <Bag>"))=="Zoë <Bag>")
source.Outfit.Garments.Top.VectorParameters.Tint="changed_after_capture"
Outfit.apply(owner,lease,{"Top"})
assert(not W.enabled(lease,items.Top) and W.enabled(lease,items.Hat) and W.enabled(lease,items.Bag))
assert(next(appearance.layer.Outfit.Accessories:ToTable())==nil,"Automatic undressing touched accessories")
assert(W.toggle(lease,items.Top.id,true));Outfit.apply(owner,lease,{})
assert(appearance.layer.Outfit.Garments.Top.GarmentId=="modded_shirt" and appearance.layer.Outfit.Garments.Top.VectorParameters.Tint=="red")
assert(W.toggle(lease,items.Bag.id,false));Outfit.apply(owner,lease,{})
assert(appearance.layer.Outfit.Accessories.Bag.AccessoryId=="None")
local refreshes=appearance.refreshes
Outfit.apply(owner,lease,{});assert(appearance.refreshes==refreshes,"Hub navigation rebuilt an unchanged manual outfit")
Outfit.apply(owner,lease,{"Top"})
assert(not W.enabled(lease,items.Top) and not W.enabled(lease,items.Bag),"A node must apply its own removal and retain the manual accessory choice")
assert(W.toggle(lease,items.Bag.id,true));Outfit.apply(owner,lease,{})
assert(appearance.layer.Outfit.Accessories.Bag.AccessoryTransformData.hand_r.scale==1.5 and appearance.layer.Outfit.Accessories.Bag.VectorParameters.Tint=="blue")
assert(W.toggle(lease,items["1/hand_l"].id,false));Outfit.apply(owner,lease,{})
local printed=appearance.layer.Outfit.PrintedAccessories[1]
assert(not printed.PrintedAccessoryData:Find("hand_l") and printed.PrintedAccessoryData:Find("head").SaveData.scale==1.2)
assert(W.toggle(lease,items["1/hand_l"].id,true));Outfit.apply(owner,lease,{})
assert(appearance.layer.Outfit.PrintedAccessories[1].PrintedAccessoryData:Find("hand_l").SaveData.scale==.8)
local version=original.version
assert(not W.toggle(lease,"invented_piece",false) and original.version==version)
assert(W.toggle(lease,items.Bag.id,true) and original.version==version,"A duplicate absolute choice must not rebuild")
local inventory=P.unpack(W.inventory(owner,lease))
assert(P.decode(inventory[6])=="Zoë Jang" and inventory[7]:find(items.Bag.id,1,true))
Outfit.restore(owner,lease);assert(not lease.outfit and appearance.active=="None" and not lease.removed_slots)
assert(source.Outfit.Accessories.Bag.VectorParameters.Tint=="blue" and source.Outfit.PrintedAccessories[1].PrintedAccessoryData:Find("hand_l"))
print("Wardrobe checks passed: captured pieces, colors/transforms, ordinary and per-bone printed accessories, exact re-equip, automatic/manual precedence, no-op retries, inert labels and final layer restoration.")
source.Outfit.Garments.InnerTop={GarmentId="W_InnTop03_001"}
local result=P.unpack(W.inventory(owner,lease))
assert(result[8]:find("g."..P.encode("InnerTop")..":"..P.encode("W_InnTop03_001"),1,true))
assert(not original.snapshot.Outfit.Garments:Find("InnerTop"),"Resolved metadata must not seed a new starting piece")
print("Wardrobe result metadata follows the game resolver independently of the immutable entry pieces.")

local stock_id="M_InnUnder04_001"
local fallback_id="M_InnUnder02_001"
local authored={GarmentId=stock_id,MeshId=stock_id,VectorParameters={Tint="navy"}}
local stock={GarmentId=stock_id,MeshId=stock_id.."_CT001",VectorParameters={Tint="navy"}}
local fallback={GarmentId=fallback_id,MeshId=fallback_id}
local function underwear_item(lease)
    local found
    for _,item in ipairs(lease.wardrobe.items) do
        if item.kind=="garment" and item.key=="InnerUnder" then
            assert(not found,"Only one underwear control may own the slot")
            found=item
        end
    end
    return found
end

appearance.base=C.style()
appearance.base.Outfit.Garments:Add("InnerUnder",authored)
local indoor=C.style()
indoor.Outfit.Garments:Add("Shoes",{GarmentId="None",MeshId="None"})
appearance.overlays={indoor}
source.Outfit.Garments:Add("Bottom",{GarmentId="trousers",MeshId="trousers_mesh"})
source.Outfit.Garments:Add("InnerUnder",{GarmentId="None",MeshId="None"})
local hidden={token="hidden",revision=1}
W.capture(owner,hidden)
local underlying=assert(underwear_item(hidden),"Configured underwear must have a control while covered by trousers")
assert(underlying.asset==stock_id and W.enabled(hidden,underlying))
local entry=P.unpack(W.inventory(owner,hidden))
assert(entry[7]:find(underlying.id..":garment:"..P.encode("InnerUnder")..":",1,true))
assert(entry[8]:find("p."..underlying.id..":"..P.encode("None"),1,true),
    "The initial outcome is still the game's resolved clothing")

appearance.base.Outfit.Garments.InnerUnder.VectorParameters.Tint="changed_after_capture"
assert(W.toggle(hidden,underlying.id,false))
Outfit.apply(owner,hidden,{})
assert(appearance.layer.Outfit.Garments.InnerUnder.GarmentId=="None"
    and not appearance.layer.Outfit.Garments:Find("Bottom"),
    "Removing underwear first must leave the trousers untouched")
Outfit.apply(owner,hidden,{"Bottom"})
assert(appearance.layer.Outfit.Garments.InnerUnder.GarmentId=="None"
    and appearance.layer.Outfit.Garments.Bottom.GarmentId=="None",
    "Removing trousers afterward must keep the underwear removed")
source.Outfit.Garments:Add("InnerUnder",fallback)
W.inventory(owner,hidden)
assert(underwear_item(hidden)==underlying and not W.enabled(hidden,underlying),
    "Normalization cannot replace the original garment or checkbox")
assert(W.toggle(hidden,underlying.id,true))
Outfit.apply(owner,hidden,{})
local restored=appearance.layer.Outfit.Garments:Find("InnerUnder")
assert(restored.GarmentId==stock_id and restored.MeshId==authored.MeshId and restored.VectorParameters.Tint=="navy")
source.Outfit.Garments:Add("InnerUnder",stock)
local result=P.unpack(W.inventory(owner,hidden))
assert(result[8]:find("p."..underlying.id..":"..P.encode(stock_id),1,true) and underwear_item(hidden)==underlying)
Outfit.restore(owner,hidden)
assert(appearance.active=="None" and not appearance.layer,"Exit must remove the temporary underwear override")

source.Outfit.Garments:Add("InnerUnder",{GarmentId="None",MeshId="None"})
local bottom_first={token="bottom_first",revision=1}
W.capture(owner,bottom_first)
local covered_item=assert(underwear_item(bottom_first))
Outfit.apply(owner,bottom_first,{"Bottom"})
source.Outfit.Garments:Add("InnerUnder",stock)
W.inventory(owner,bottom_first)
assert(underwear_item(bottom_first)==covered_item and W.enabled(bottom_first,covered_item),
    "Removing trousers first must leave the underwear and its existing control on")
Outfit.apply(owner,bottom_first,{"InnerUnder"})
assert(not W.enabled(bottom_first,covered_item),"A scene removal must switch off the existing underwear control")
Outfit.restore(owner,bottom_first)

local overlay=C.style()
overlay.Outfit.Garments:Add("InnerUnder",{GarmentId="layer_underwear",MeshId="layer_mesh"})
appearance.overlays={overlay,indoor}
source.Outfit.Garments:Add("InnerUnder",{GarmentId="None",MeshId="None"})
local layered={token="layered",revision=1}
W.capture(owner,layered)
assert(underwear_item(layered).asset=="layer_underwear","The latest relevant style layer overrides the base")
local cleared=C.style()
cleared.Outfit.Garments:Add("InnerUnder",{GarmentId="None",MeshId="None"})
appearance.overlays={overlay,indoor,cleared}
local absent={token="absent",revision=1}
W.capture(owner,absent)
assert(not underwear_item(absent),"An explicit removal in a later layer overrides earlier garments")
source.Outfit.Garments:Add("InnerUnder",fallback)
W.inventory(owner,absent)
assert(not underwear_item(absent),"Native normalization must not create a control for absent underwear")
print("Hidden underwear passed: entry controls, either removal order, exact restoration, native layer precedence and normalization.")

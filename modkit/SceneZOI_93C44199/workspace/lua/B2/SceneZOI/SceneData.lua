-- The client sends only the scene fields needed for participant preparation.
local V=require('SceneZOI.DataValidation')
local M={}
function M.simulation(v)
 V.fields(v,{'id','participants','outfits','cleanup_layers','roster','content_rating','swimwear'},{'id','participants'})
 V.id(v.id);V.roles(v.participants);V.outfits(v.outfits or {},v.participants,v.swimwear)
 if v.content_rating then
  assert(v.content_rating=='GENERAL' or v.content_rating=='SUGGESTIVE' or v.content_rating=='EXPLICIT','Invalid scene rating')
 end
 if v.roster then
  assert(V.object(v.roster),'Invalid session roster')
  local seen={}
  for role in pairs(v.roster)do assert(v.participants[role],'Unknown session role')end
  for role in pairs(v.participants)do
   local id=v.roster[role]
   assert(type(id)=='string' and id:match('^%d+$') and not seen[id],'Invalid session role binding')
   seen[id]=true
  end
 end
 if v.cleanup_layers then V.array(v.cleanup_layers,16);for _,name in ipairs(v.cleanup_layers)do V.name(name)end end
 return v
end
return M

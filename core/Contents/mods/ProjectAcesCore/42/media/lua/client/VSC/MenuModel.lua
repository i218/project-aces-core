VSC=VSC or {};VSC.MenuModel={}
local M=VSC.MenuModel
function M.new(player)
 local model={player=player,options={},vscMenuModel=true}
 function model:addOption(name,target,callback,...)
  local row={name=name,target=target,onSelect=callback};local args={...}
  for i=1,10 do row['param'..i]=args[i]end
  self.options[#self.options+1]=row;return row
 end
 function model:addSubMenu(row,sub)row.subOption=sub end
 function model:getSubMenu(sub)return sub end
 return model
end
function M.submenu(parent)
 if parent.vscMenuModel then return M.new(parent.player)end
 return ISContextMenu:getNew(parent)
end
function M.invoke(row)
 if not row or row.notAvailable or row.isDisabled or type(row.onSelect)~='function'then return false end
 row.onSelect(row.target,row.param1,row.param2,row.param3,row.param4,row.param5,row.param6,row.param7,row.param8,row.param9,row.param10)
 return true
end
return M

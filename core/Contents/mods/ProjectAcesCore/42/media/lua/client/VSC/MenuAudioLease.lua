VSC=VSC or {}
VSC.MenuAudioLease={}
local L=VSC.MenuAudioLease
local path='ProjectAces/menu-audio-lease.txt'
local function write(text)
 if L.lastText==text then return true end
 local ok=pcall(function()
  local writer=getFileWriter(path,true,false)
  assert(writer,'menu audio journal unavailable')
  writer:write(text);writer:close()
  -- LuaFileWriter may log an I/O failure without throwing; verify before muting.
  local reader=getFileReader(path,false);assert(reader,'menu audio journal not readable')
  local matches=true
  for line in string.gmatch(text,'([^\n]*)\n')do if reader:readLine()~=line then matches=false end end
  if reader:readLine()~=nil then matches=false end
  reader:close();assert(matches,'menu audio journal not saved')
 end)
 if ok then L.lastText=text
 elseif not L.warned then L.warned=true;print('[VSC] menu audio journal unavailable; leaving sound enabled') end
 return ok
end
-- Recover a volume lease left by a Core version that muted the global channel.
function L.clear()return write('RELEASED\n')end
function L.read(manager)
 if not manager or not getFileReader then return end
 local rows={}
 local ok=pcall(function()
  local reader=getFileReader(path,false);if not reader then return end
  for i=1,7 do rows[i]=reader:readLine() end
  reader:close()
 end)
 if not ok or (rows[1]~='ACES_AUDIO_1' and rows[1]~='ACES_AUDIO_2') or rows[2]~=tostring(manager) then return end
 local function volume(value)
  local n=tonumber(value)
  if n and n==n and n>=0 and n<=1 then return n end
 end
 local sound,music=volume(rows[3]),volume(rows[4])
 if sound==nil or music==nil or (rows[7]~='0' and rows[7]~='1') then return end
 return {volumes={Sound=sound,Music=music},options={Sound=volume(rows[5]),Music=volume(rows[6])},ui=rows[7]=='1',legacy=rows[1]=='ACES_AUDIO_1'}
end

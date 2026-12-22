-- ComputerCraftMiners | Noystequee
-- Mise a jour depuis le depot public.
if not http or not http.get then print("HTTP desactive.");return end
local url="https://raw.githubusercontent.com/Noystequee/ComputerCraftMiners/main/install.lua?fresh="..tostring(os.epoch("utc")).."_"..tostring(os.getComputerID())
local response,why,failed=http.get(url,{["Cache-Control"]="no-cache"})
if not response then
  if failed then failed.close() end
  print("Impossible de recuperer l'installateur : "..tostring(why));return
end
local source=response.readAll();response.close()
local installer,err=load(source,"@install.lua","t",_ENV)
if not installer then print("Installateur invalide : "..tostring(err));return end
local ok,message=pcall(installer)
if not ok then print("Mise a jour interrompue : "..tostring(message)) end

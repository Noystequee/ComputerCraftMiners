-- ComputerCraftMiners | Noystequee
-- Installation automatique sur un ordinateur ou une tortue CC:Tweaked.
local BASE="https://raw.githubusercontent.com/Noystequee/ComputerCraftMiners/93d9e2256e859030a1a129737be9bf42272cbe76/"
local MIN_VERSION="2.6.0"
local nonce=tostring(os.epoch and os.epoch("utc") or os.clock()).."_"..tostring(os.getComputerID())
local role=turtle and "tortue" or "ordinateur"
local function fail(msg) error(msg,0) end
local function archiveLocks()
  for _,stem in ipairs({"quarry","quarry-worker"}) do
    local lock="/"..stem..".lock"
    if fs.exists(lock) then
      local backup=lock..".bak";local i=0
      while fs.exists(backup) do i=i+1;backup=lock..".bak."..i end
      local marker=assert(fs.open("/"..stem..".recovery","w"))
      marker.write("Position a confirmer apres interruption");marker.close()
      fs.move(lock,backup)
      print("Journal archive : "..backup)
    end
  end
end
local function download(name,version)
  if not http or not http.get then fail("HTTP est desactive sur ce serveur.") end
  local url=BASE..name.."?fresh="..nonce..(version and ("&v="..version) or "")
  local response,why,failed=http.get(url,{["Cache-Control"]="no-cache"})
  if not response then
    if failed then failed.close() end
    fail("Telechargement impossible : "..name.." ("..tostring(why)..")")
  end
  local data=response.readAll();response.close()
  if type(data)~="string" or #data==0 then fail("Fichier vide : "..name) end
  return data
end
local function checksum(s)
  local a,b=1,0
  for i=1,#s do a=(a+s:byte(i))%65521;b=(b+a)%65521 end
  return a+b*65536
end
local function backupName(path)
  local n=0
  -- Les sauvegardes ne doivent jamais etre placees dans le repertoire startup.
  local base=path:sub(1,9)=="/startup/" and "/ComputerCraftMiners-startup" or path
  local candidate=base..".bak"
  while fs.exists(candidate) do n=n+1;candidate=base..".bak."..n end
  return candidate
end
local function write(path,s)
  local f=assert(fs.open(path,"w"));f.write(s);f.close()
  local r=assert(fs.open(path,"r"));local actual=r.readAll();r.close()
  if actual~=s then fail("Ecriture incomplete : "..path) end
end
local function main()
  print("ComputerCraftMiners - "..role)
  print("Recherche de la version...")
  local manifest=textutils.unserializeJSON(download("manifest.json"))
  if type(manifest)~="table" or type(manifest.version)~="string" or not manifest.version:match("^[%w%.%-]+$") or type(manifest.files)~="table" then
    fail("Manifeste invalide.")
  end
  local function code(v)
    local a,b,c=v:match("^(%d+)%.(%d+)%.(%d+)$")
    if not a then return 0 end
    return tonumber(a)*1000000+tonumber(b)*1000+tonumber(c)
  end
  if code(manifest.version)<code(MIN_VERSION) then
    fail("Version recue "..manifest.version.." trop ancienne. Reessayer avec l'installateur versionne.")
  end
  print("Version recue : "..manifest.version)
  local files={{remote="install.lua",dest="/install"},{remote="update.lua",dest="/update"},{remote="fleet.lua",dest="/fleet.lua"}}
  if role=="tortue" then
    if fs.exists("/startup") and not fs.isDir("/startup") then
      fail("Un fichier /startup existe deja. Le conserver et le renommer en /startup.lua avant installation.")
    end
    files[#files+1]={remote="worker.lua",dest="/worker"}
    files[#files+1]={remote="startup-worker.lua",dest="/startup/ComputerCraftMiners.lua"}
  else
    files[#files+1]={remote="quarry.lua",dest="/quarry"}
    if not fs.exists("/config.lua") then files[#files+1]={remote="config.lua",dest="/config.lua"} end
  end
  for _,item in ipairs(files) do
    local entry=manifest.files[item.remote]
    if type(entry)~="table" then fail("Fichier absent du manifeste : "..item.remote) end
    print("Reception : "..item.remote)
    item.data=download(item.remote,manifest.version)
    if #item.data~=entry.size or checksum(item.data)~=entry.adler32 then
      fail("Contenu incomplet ou version incoherente : "..item.remote)
    end
    local fn,why=load(item.data,"@"..item.remote)
    if not fn then fail("Script invalide : "..tostring(why)) end
  end
  -- Rien n'est modifie tant que tous les fichiers ne sont pas verifies.
  local ok,why=pcall(function()
    if role=="tortue" and not fs.exists("/startup") then fs.makeDir("/startup") end
    for _,item in ipairs(files) do
      if fs.exists(item.dest) then
        item.backup=backupName(item.dest)
        fs.copy(item.dest,item.backup)
      end
    end
    for _,item in ipairs(files) do
      item.modified=true
      write(item.dest,item.data)
    end
  end)
  if not ok then
    for _,item in ipairs(files) do
      if item.modified then
        pcall(function()
          if fs.exists(item.dest) then fs.delete(item.dest) end
          if item.backup then fs.copy(item.backup,item.dest) end
        end)
      end
    end
    fail("Echec lors de l'installation : "..tostring(why)..". Verifier les sauvegardes .bak.")
  end
  archiveLocks()
  print("Installation terminee - version "..manifest.version)
  if role=="tortue" then
    print("Demarrage automatique active.")
    print("La tortue utilise son ID defini dans /fleet.lua.")
    print("Ctrl+T : retour au terminal pour une mise a jour.")
  else
    print("Lancer : quarry")
    print("Controle : quarry controle")
    print("ID du PC : "..os.getComputerID())
  end
  print("Pour une prochaine mise a jour : update")
  if role=="ordinateur" then print("Configuration personnelle : /config.lua")
  else
    -- L'installation lance le service immediatement, sans reboot.
    shell.run("/startup/ComputerCraftMiners.lua")
  end
end
local ok,why=pcall(main)
if not ok then print("ERREUR : "..tostring(why)) end

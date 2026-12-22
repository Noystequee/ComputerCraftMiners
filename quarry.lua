-- QUARRY | Tableau de bord FR v2 - CC:Tweaked / CraftOS 1.9
-- Usage: quarry_ui [longueur X] [largeur Z] [profondeur]
-- Compatible avec worker.lua V1. Tous les libelles sont en francais ASCII.
local args = {...}
local P = "quarry-v1"
local N = 5
local cfg = {x=616,y=71,z=136,cx=607,cy=71,cz=140,
             length=32,width=30,depth=130}
local LOCK = "quarry.lock"
if fs.exists(LOCK) then
  print("Mission precedente non terminee.")
  print("Ne pas redemarrer avant recuperation des 5 turtles.")
  print("Voir les fichiers quarry.lock et quarry-worker.lock.")
  return
end
for i,k in ipairs({"length","width","depth"}) do
  if args[i] then cfg[k]=tonumber(args[i]) end
  if not cfg[k] or cfg[k]~=math.floor(cfg[k]) or cfg[k]<1 then
    error("Dimensions: entiers positifs uniquement",0)
  end
end
assert(cfg.width>=N,"Largeur minimum: 5")
assert(cfg.y-cfg.depth>=-59,"Fond sous Y=-59 non autorise")
assert(peripheral.getType("left")=="modem","Modem PC a gauche requis")
assert(peripheral.call("left","isWireless"),"Modem sans fil requis")
rednet.open("left")
local mon=peripheral.wrap("top")
if mon and peripheral.getType("top")=="monitor" then mon.setTextScale(0.5)
else mon=nil end
local function clock() return os.clock() end
local mission=tostring(os.getComputerID())..":"..tostring(os.epoch("utc"))
local peers={}
local stage="IDLE"
local previous="RUN"
local layer=1
local layers=math.ceil(cfg.depth/3)
local owner,grantSeq=nil,nil
local note="En attente des 5 tortues."
local volume=cfg.length*cfg.width*cfg.depth
local function band(i)
  local q,r=math.floor(cfg.width/N),cfg.width%N
  return q+(i<=r and 1 or 0)
end
local function online(p)
  return p and clock()-p.seen<6
end
local function countOnline()
  local n=0
  for i=1,N do if online(peers[i]) then n=n+1 end end
  return n
end
local function writeLock()

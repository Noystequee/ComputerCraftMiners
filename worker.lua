-- ComputerCraftMiners | Noystequee | Tortue v2.4 - CC:Tweaked / CraftOS 1.9
-- Usage: worker <numero 1-5> <ID du PC central>
local args={...}
local slot,pc=tonumber(args[1]),tonumber(args[2])
local SETTINGS="/quarry-tortue.cfg"
if fs.exists("/fleet.lua") then
  local fleet=assert(loadfile("/fleet.lua"))()
  assert(type(fleet)=="table" and type(fleet.workers)=="table" and type(fleet.pc)=="number","fleet.lua invalide")
  local assigned
  for i,id in ipairs(fleet.workers) do if id==os.getComputerID() then assigned=i;break end end
  assert(assigned,"ID non attribue dans /fleet.lua : "..os.getComputerID())
  if args[1] then
    assert(slot==assigned and pc==fleet.pc,"ID attribue a T"..assigned.." sur PC "..fleet.pc)
  else slot,pc=assigned,fleet.pc end
elseif not args[1] and fs.exists(SETTINGS) then
  local f=assert(fs.open(SETTINGS,"r"))
  local saved=textutils.unserialize(f.readAll());f.close()
  if type(saved)=="table" then slot,pc=saved.slot,saved.pc end
end
assert(slot and slot%1==0 and slot>=1 and slot<=5,"Usage: worker <1-5> <ID PC>")
assert(pc and pc>=0 and pc%1==0,"ID PC requis")
local P="quarry-v4"
local LOCK="quarry-worker.lock"
local RECOVERY="quarry-worker.recovery"
local function archiveLock()
  if not fs.exists(LOCK) then return end
  local dest=LOCK..".bak";local i=0
  while fs.exists(dest) do i=i+1;dest=LOCK..".bak."..i end
  local marker=assert(fs.open(RECOVERY,"w"));marker.write("Position a confirmer apres interruption");marker.close()
  fs.move(LOCK,dest)
  print("Ancien journal archive. Attente de la confirmation du PC.")
end
archiveLock()
local needsReset=fs.exists(RECOVERY)
assert(turtle,"Ce programme exige une turtle")
assert(peripheral.getType("right")=="modem","Modem a droite requis")
assert(peripheral.call("right","isWireless"),"Modem sans fil requis")
rednet.open("right")
if args[1] then
  local f=assert(fs.open(SETTINGS,"w"))
  f.write(textutils.serialize({slot=slot,pc=pc}));f.close()
end
local ctrl,last=nil,-100
local session,cfg,home,start,pos,initialised
local deployed=false
local dir=0 -- 0 est, 1 sud, 2 ouest, 3 nord
local seq,doneLayer,blocks=0,0,0
local phase,problem=needsReset and "RECOVERY" or "READY",nil
local blocked
local flightY,flightCeiling
local anchorVerified=false
local want,finished,fatal=false,false,false
local currentLayer=0
local RETURN={}
local function now() return os.clock() end
local function freeSlots()
  local n=0
  for i=2,16 do if turtle.getItemCount(i)==0 then n=n+1 end end
  return n
end
local function checkpoint()
  if not initialised then return end
  local f=assert(fs.open(LOCK,"w"))
  f.write(textutils.serialize({session=session,slot=slot,config=cfg,
    home=home,start=start,deployed=deployed,lastKnownPosition=pos,direction=dir,layer=currentLayer,
    doneLayer=doneLayer,covered=blocks,phase=phase,wantDock=want}))
  f.close()
end
local function report()
  seq=seq+1
  rednet.send(pc,{kind="status",slot=slot,session=session,seq=seq,
    phase=phase,problem=problem,doneLayer=doneLayer,blocks=blocks,
    fuel=turtle.getFuelLevel(),free=freeSlots(),want=want,finished=finished,
    fatal=fatal,pos=pos,deployed=deployed,needsReset=needsReset,blocked=blocked,anchorVerified=anchorVerified},P)
end
local function setPhase(s,p)
  if s~="BLOCK" then blocked=nil end
  if phase~=s or problem~=p then
    phase,problem=s,p
    local labels={ANCHOR="RECHERCHE DU COFFRE REPERE",ANCHORFAIL="COFFRE REPERE ABSENT",RECOVERY="POSITION A CONFIRMER",DEPLOYWAIT="ATTENTE DE PLACEMENT",DEPLOY="DEPLOIEMENT",READY="PRETE",MINING="EXCAVATION",WAIT="ATTENTE",SYNC="SYNCHRONISATION",
      QUEUE="FILE DE DEPOT",["TO CHEST"]="VERS COFFRE",DEPOSIT="DEPOT",
      BACK="RETOUR AU POSTE",HOME="RENTREE",FUEL="CARBURANT",BLOCK="OBSTACLE",
      CHEST="COFFRE",ERROR="ERREUR"}
    print((labels[s] or s)..(p and (": "..p) or ""))
    report()
  end
end

local function network()
  report()
  local timer=os.startTimer(1)
  while true do
    local e,a,b,c=os.pullEvent()
    if e=="rednet_message" and a==pc and c==P and type(b)=="table"
        and b.kind=="control" and b.slot==slot then
      if not session or b.session==session then
        ctrl=b;last=now()
      end
    elseif e=="timer" and a==timer then report();timer=os.startTimer(1) end
  end
end

-- Ne pas avancer en l'absence de signal. RETURN interrompt uniquement
-- le minage, jamais un trajet de depot deja engage.
local function guard(transit)
  while not ctrl or now()-last>5 or ctrl.mode=="PAUSE" or ctrl.mode=="IDLE" do
    sleep(0.25)
  end
  if ctrl.mode=="RETURN" and not transit then error(RETURN,0) end
  if ctrl.mode~="RUN" and ctrl.mode~="RETURN" then
    error("Etat de controle inattendu: "..tostring(ctrl.mode),0)
  end
end
local function waitProblem(label,msg,transit)
  setPhase(label,msg)
  sleep(1)
  guard(transit)
end
local function fuelItem()
  local d=turtle.getItemDetail(1)
  return d and (d.name=="minecraft:coal" or d.name=="minecraft:charcoal" or d.name=="minecraft:coal_block")
end
local function ensureFuel(n,transit)
  while true do
    guard(transit)
    local f=turtle.getFuelLevel()
    if f=="unlimited" or f>=n then return end
    if fuelItem() then
      turtle.select(1)
      local ok=turtle.refuel(1)
      turtle.select(2)
      if not ok then waitProblem("FUEL","Refuel impossible; slot 1",transit) end
    else
      waitProblem("FUEL","Ajouter charbon ou bloc de charbon au slot 1",transit)
    end
  end
end
local function chestDist(p)
  return math.abs(p.x-cfg.cx)+math.abs(p.z-cfg.cz)+math.abs(p.y-flightCeiling)+math.abs(flightCeiling-(cfg.cy+1))
end
local function copy(p) return {x=p.x,y=p.y,z=p.z} end
local function workingVolume(x,y,z)
  return x>=home.x and x<home.x+cfg.length and z>=home.z and z<home.z+cfg.band
         and y<=cfg.y-1 and y>=cfg.y-cfg.depth
end

local steps={
  forward={move=turtle.forward,detect=turtle.detect,dig=turtle.dig,inspect=turtle.inspect},
  up={move=turtle.up,detect=turtle.detectUp,dig=turtle.digUp,inspect=turtle.inspectUp},
  down={move=turtle.down,detect=turtle.detectDown,dig=turtle.digDown,inspect=turtle.inspectDown}}
local dx,dz={[0]=1,[1]=0,[2]=-1,[3]=0},{[0]=0,[1]=1,[2]=0,[3]=-1}
local function target(which)
  local p=copy(pos)
  if which=="up" then p.y=p.y+1
  elseif which=="down" then p.y=p.y-1
  else p.x=p.x+dx[dir];p.z=p.z+dz[dir] end
  return p
end
local directions={forward="Devant",up="Dessus",down="Dessous"}
local function blockProblem(which,why,transit,p,name)
  local ok,data=steps[which].inspect()
  name=name or (ok and data.name or nil)
  local short=name and name:gsub("^minecraft:","") or "aucun bloc detecte"
  blocked={direction=directions[which],target=p,block=name,reason=tostring(why or "Mouvement obstrue")}
  waitProblem("BLOCK",directions[which].." : "..short,transit)
end
local function protected(name)
  return name=="minecraft:bedrock" or name:find("turtle",1,true)
      or name:find("chest",1,true) or name:find("barrel",1,true)
end
local function clear(which,transit)
  local p=target(which)
  assert(workingVolume(p.x,p.y,p.z),"Tentative de creuser hors bande")
  local s=steps[which]
  while s.detect() do
    guard(transit)
    local ok,data=s.inspect()
    if ok and protected(data.name) then
      blockProblem(which,"Bloc protege",transit,p,data.name)
    else
      turtle.select(2)
      local dug,why=s.dig()
      if not dug then blockProblem(which,why,transit,p)
      else sleep(0.05) end
    end
  end
end
local naturalGround={
  ["minecraft:grass_block"]=true,["minecraft:dirt"]=true,["minecraft:coarse_dirt"]=true,
  ["minecraft:rooted_dirt"]=true,["minecraft:podzol"]=true,["minecraft:mycelium"]=true,
  ["minecraft:sand"]=true,["minecraft:red_sand"]=true,["minecraft:gravel"]=true,
  ["minecraft:clay"]=true,["minecraft:stone"]=true,
  ["minecraft:deepslate"]=true,["minecraft:moss_block"]=true,["minecraft:mud"]=true,
  ["minecraft:snow"]=true,["minecraft:snow_block"]=true,["minecraft:dirt_path"]=true
}
local function isNatural(name)
  return naturalGround[name] or name:match("^minecraft:.*_leaves$")~=nil
end
local function accessAllowed(p,access)
  if p.y>flightCeiling then return false end
  if access=="band" then
    return p.y>=cfg.y and p.x>=home.x and p.x<home.x+cfg.length
      and p.z>=home.z and p.z<home.z+cfg.band
  elseif access=="start" then
    return p.y>=start.y and p.x==start.x and p.z==start.z
  elseif access=="chest" then
    return p.y>cfg.cy and p.x==cfg.cx and p.z==cfg.cz
  end
  return false
end
local function clearAccess(which,transit,p,access)
  assert(which~="forward" and accessAllowed(p,access),"Acces hors zone")
  local s=steps[which]
  while s.detect() do
    guard(transit)
    local ok,data=s.inspect()
    if not ok or protected(data.name) or not isNatural(data.name) then
      blockProblem(which,"Bloc non naturel protege",transit,p,ok and data.name or nil)
    else
      turtle.select(2)
      local dug,why=s.dig()
      if not dug then blockProblem(which,why,transit,p,data.name) else sleep(0.05) end
    end
  end
end
local function face(wanted,transit)
  while dir~=wanted do
    guard(transit)
    local left=(dir-wanted)%4==1
    local ok,why
    if left then ok,why=turtle.turnLeft()
    else ok,why=turtle.turnRight() end
    if ok then dir=(dir+(left and 3 or 1))%4;checkpoint()
    else waitProblem("BLOCK",tostring(why),transit) end
  end
end
local function move(which,allowDig,transit,access)
  local p=target(which);local previousPhase=phase
  while true do
    guard(transit)
    ensureFuel(1,transit)
    if allowDig then clear(which,transit)
    elseif access and accessAllowed(p,access) then clearAccess(which,transit,p,access) end
    local ok,why=steps[which].move()
    if ok then
      pos=p;checkpoint()
      if phase=="BLOCK" and previousPhase~="BLOCK" then setPhase(previousPhase) end
      return
    end
    blockProblem(which,why,transit,p)
  end
end
local function horizontal(x,z,mayDig,transit)
  while pos.x~=x do
    face(pos.x<x and 0 or 2,transit)
    move("forward",mayDig,transit)
  end
  while pos.z~=z do
    face(pos.z<z and 1 or 3,transit)
    move("forward",mayDig,transit)
  end
end
local function vertical(y,mayDig,transit,access)
  while pos.y~=y do
    local which=pos.y<y and "up" or "down"
    local p=target(which)
    move(which,mayDig and workingVolume(p.x,p.y,p.z),transit,access)
  end
end
-- Trajets aeriens : monter pour contourner un obstacle, jamais le creuser.
local function flyStep()
  local previousPhase=phase
  while true do
    guard(true);ensureFuel(1,true)
    local p=target("forward")
    local ok,why=turtle.forward()
    if ok then
      pos=p;checkpoint()
      if phase=="BLOCK" and previousPhase~="BLOCK" then setPhase(previousPhase) end
      return
    end
    if pos.y<flightCeiling and not turtle.detectUp() then
      local up,upWhy=turtle.up()
      if up then pos=target("up");checkpoint()
      else blockProblem("up",upWhy,true,target("up")) end
    else blockProblem("forward",why,true,p) end
  end
end
local function flyHorizontal(x,z)
  while pos.x~=x do face(pos.x<x and 0 or 2,true);flyStep() end
  while pos.z~=z do face(pos.z<z and 1 or 3,true);flyStep() end
end

-- Chemin de depot: un seul worker au-dessus de la zone (Y=72).
-- Aucune excavation hors du volume autorise.
local function acquire()
  want=true;checkpoint();setPhase("QUEUE");report()
  while true do
    guard(true)
    if ctrl.owner==slot then return end
    sleep(0.25)
  end
end
local function release()
  want=false;checkpoint();report()
  -- Attendre que le PC ait enregistre la restitution avant une nouvelle requete.
  while ctrl.owner==slot do guard(true);sleep(0.25) end
end
local function dump()
  for i=1,16 do
    -- Slot 1 reserve uniquement au charbon/charcoal.
    if i~=1 or not fuelItem() then
      turtle.select(i)
      while turtle.getItemCount(i)>0 do
        guard(true)
        local ok,info=turtle.inspectDown()
        if not ok or not (info.name:find("chest",1,true) or info.name:find("barrel",1,true)) then
          waitProblem("CHEST","Coffre absent sous la turtle",true)
        else
          local old=turtle.getItemCount(i)
          turtle.dropDown()
          if turtle.getItemCount(i)>=old then
            waitProblem("CHEST","Coffre plein ou depot bloque",true)
          else setPhase("DEPOSIT") end
        end
      end
    end
  end
  turtle.select(2)
end
local function deposit(final)
  local saved=copy(pos);local savedDir=dir
  local dest=final and start or saved
  ensureFuel(chestDist(saved)+chestDist(dest)+3,true)
  acquire()
  setPhase("TO CHEST")
  vertical(flightY,true,true,"band")
  flyHorizontal(cfg.cx,cfg.cz)
  vertical(cfg.cy+1,false,true,"chest")
  setPhase("DEPOSIT")
  dump()
  setPhase("BACK")
  vertical(flightY,false,true,"chest")
  flyHorizontal(dest.x,dest.z)
  vertical(dest.y,not final,true,final and "start" or "band")
  face(final and 0 or savedDir,true)
  release()
  setPhase(final and "HOME" or "MINING")
end

-- Reserve de carburant: trajet de depot aller-retour, puis retour final.
-- On verifie avant chaque cellule et chaque descente.
local function service()
  guard(false)
  local d=chestDist(pos)
  ensureFuel(3*d+chestDist(start)+18,false)
  if freeSlots()<=2 then deposit(false) end
  setPhase("MINING")
  guard(false)
end
local function makePath()
  local path={}
  for j=0,cfg.band-1 do
    for k=0,cfg.length-1 do
      local x=home.x+(j%2==0 and k or cfg.length-1-k)
      path[#path+1]={x=x,z=home.z+j}
    end
  end
  return path
end
local function mine()
  local path=makePath()
  for l=1,math.ceil(cfg.depth/3) do
    currentLayer=l
    setPhase("WAIT")
    while ctrl.layer<l do guard(false);sleep(0.25) end
    guard(false)
    local top=cfg.y-1-(l-1)*3
    local height=math.min(3,cfg.depth-(l-1)*3)
    local center=top-(height==3 and 1 or 0)
    service()
    while pos.y>center do
      service();move("down",true,false)
    end
    for k=1,#path do
      service()
      local index=l%2==1 and k or #path+1-k
      local point=path[index]
      horizontal(point.x,point.z,true,false)
      if center<top then clear("up",false) end
      if center>top-height+1 then clear("down",false) end
      blocks=blocks+height -- volume visite, y compris les blocs deja vides
      checkpoint()
    end
    doneLayer=l;checkpoint();setPhase("SYNC");report()
    -- Le PC attend les cinq confirmations avant d'autoriser la suivante.
    while ctrl.layer<=l do guard(false);sleep(0.25) end
  end
end
-- Localisation sans GPS : le coffre commun est un repere physique de coordonnees
-- connues. Le scan est limite, sans creuser ni vider de ressources.
local function probeChest()
  local low=cfg.cy-(cfg.anchorHeightRange or 4)
  while pos.y>=low do
    guard(true);ensureFuel(1,true)
    local found,b=turtle.inspectDown()
    if found then
      if b.name:find("chest",1,true) or b.name:find("barrel",1,true) then return true end
      return false
    end
    if pos.y==low then return false end
    local ok=turtle.down()
    if not ok then return false end
    pos=target("down");checkpoint()
  end
  return false
end
local function calibrateAnchor()
  setPhase("ANCHOR")
  local radius=cfg.anchorRadius or 2
  local hRange=cfg.anchorHeightRange or 4
  -- Reserve suffisante pour rechercher, se deployer puis revenir.
  ensureFuel(chestDist(start)*2+2*(2*radius+1)^2*(flightCeiling-cfg.cy+hRange+2)+20,true)
  vertical(flightY,false,true,"start")
  local candidates={{dx=0,dz=0}}
  for r=1,radius do
    for dx=-r,r do for dz=-r,r do
      if math.max(math.abs(dx),math.abs(dz))==r then
        candidates[#candidates+1]={dx=dx,dz=dz}
      end
    end end
  end
  for _,c in ipairs(candidates) do
    guard(true)
    if pos.y<flightY then vertical(flightY,false,true) end
    flyHorizontal(cfg.cx+c.dx,cfg.cz+c.dz)
    if probeChest() then
      local dx,dy,dz=cfg.cx-pos.x,cfg.cy+1-pos.y,cfg.cz-pos.z
      if math.abs(dx)<=radius and math.abs(dz)<=radius and math.abs(dy)<=hRange then
        start={x=start.x+dx,y=start.y+dy,z=start.z+dz}
        pos={x=cfg.cx,y=cfg.cy+1,z=cfg.cz}
        anchorVerified=true
        checkpoint()
        print(("Calibrage coffre : ecart X%+d Y%+d Z%+d"):format(dx,dy,dz))
        report()
        return
      end
    end
  end
  if pos.y<flightY then vertical(flightY,false,true) end
  setPhase("ANCHORFAIL","Coffre introuvable : verifier EST et zone de depart")
  while true do guard(true);sleep(1) end
end
local function deploy()
  setPhase("DEPLOYWAIT")
  while ctrl.deploySlot~=slot do guard(true);sleep(0.25) end
  guard(true)
  calibrateAnchor()
  setPhase("DEPLOY")
  -- Un seul worker est autorise a traverser le corridor aerien.
  -- La position initiale physique ne doit jamais etre confondue avec la bande.
  ensureFuel(chestDist(home)+chestDist(start)+5,true)
  vertical(flightY,false,true,"chest")
  flyHorizontal(home.x,home.z)
  vertical(home.y,false,true,"band")
  face(0,true)
  deployed=true;checkpoint();setPhase("WAIT");report()
  while ctrl.layer<1 do guard(true);sleep(0.25) end
end
local function main()
  print("T"..slot.." | PC "..pc.." | ID "..os.getComputerID())
  print("Connexion automatique au PC. Orientation EST obligatoire.")
  -- Les messages COMPLETE d'une ancienne mission ne peuvent jamais redeclencher le minage.
  while not ctrl or not ctrl.session or ctrl.layer~=0
      or (ctrl.mode~="RUN" and ctrl.mode~="PAUSE")
      or (needsReset and not ctrl.resetApproved) do sleep(0.25) end
  session=ctrl.session
  cfg=ctrl.config
  flightY=cfg.y+(cfg.transitHeight or 5)
  flightCeiling=flightY+8
  local q,r=math.floor(cfg.width/5),cfg.width%5
  cfg.band=q+(slot<=r and 1 or 0)
  home={x=cfg.x,y=cfg.y,z=cfg.z+(slot-1)*q+math.min(slot-1,r)}
  assert(cfg.placement=="compact" or cfg.placement=="bandes","Configuration de placement inconnue")
  start={x=cfg.x,y=cfg.y,z=cfg.placement=="compact" and cfg.z+slot-1 or home.z}
  pos=copy(start)
  initialised=true;checkpoint()
  if needsReset then fs.delete(RECOVERY);needsReset=false end
  report()
  print(("Origine physique attendue: %d %d %d"):format(pos.x,pos.y,pos.z))
  print(("Bande attribuee: X %d Z %d a %d"):format(home.x,home.z,home.z+cfg.band-1))
  deploy()
  local ok,why=pcall(mine)
  if not ok and why~=RETURN then error(why,0) end
  deposit(true)
  finished=true;checkpoint();report()
  while not ctrl or ctrl.mode~="COMPLETE" do sleep(0.25) end
  fs.delete(LOCK)
  print("Mission terminee. Tortue au point de depart, vers EST.")
end
local function run()
  local ok,why=pcall(main)
  if not ok then
    fatal=true;setPhase("ERROR",tostring(why));checkpoint();report()
    while true do sleep(1) end
  end
end
parallel.waitForAny(network,run)

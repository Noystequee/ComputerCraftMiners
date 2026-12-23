-- ComputerCraftMiners | Noystequee | Quarry v2.6.0 - CC:Tweaked / CraftOS 1.9
-- Usage: quarry [longueur X] [largeur Z] [profondeur]
-- Identification automatique des cinq tortues, protocole radio V5.
local args = {...}
local dryRun=args[1]=="controle"
if dryRun then table.remove(args,1) end
local P = "quarry-v5"
local N = 5
local fleet
if fs.exists("/fleet.lua") then
  fleet=assert(loadfile("/fleet.lua"))()
  assert(type(fleet)=="table" and type(fleet.workers)=="table" and #fleet.workers==N,"fleet.lua requiert cinq IDs")
  assert(fleet.pc==os.getComputerID(),"Ce PC doit avoir l'ID "..tostring(fleet.pc))
  local ids={}
  for i=1,N do
    local id=fleet.workers[i]
    assert(type(id)=="number" and id%1==0 and id>=0 and id~=fleet.pc and not ids[id],"ID tortue invalide ou duplique")
    ids[id]=true
  end
end
local cfg = {x=610,y=71,z=149,cx=607,cy=71,cz=140,
             length=32,width=30,depth=130,placement="compact",startSpacing=5,dryRun=dryRun}
-- La configuration personnelle reste intacte lors des mises a jour.
if fs.exists("/config.lua") then
  local custom=assert(loadfile("/config.lua"))()
  assert(type(custom)=="table","config.lua doit retourner une table")
  for k in pairs(cfg) do if custom[k]~=nil and k~="dryRun" then cfg[k]=custom[k] end end
end
-- Les coordonnees physiques du chantier peuvent etre synchronisees depuis fleet.lua.
if fleet and type(fleet.site)=="table" then
  for _,k in ipairs({"x","y","z","cx","cy","cz","startSpacing"}) do
    if fleet.site[k]~=nil then cfg[k]=fleet.site[k] end
  end
end
for _,k in ipairs({"x","y","z","cx","cy","cz","length","width","depth","startSpacing"}) do
  assert(type(cfg[k])=="number" and cfg[k]==math.floor(cfg[k]),"Parametre invalide : "..k)
end
assert(cfg.startSpacing>=1 and cfg.startSpacing<=32,"Espacement des tortues invalide")
assert(cfg.placement=="compact" or cfg.placement=="bandes","placement : compact ou bandes")
assert(cfg.length>=1 and cfg.width>=N and cfg.depth>=1 and cfg.y-cfg.depth>=-59,"Dimensions config.lua invalides")
local presets={length=cfg.length,width=cfg.width,depth=cfg.depth}
local LOCK = "quarry.lock"
local RECOVERY = "quarry.recovery"
if fs.exists(LOCK) then
  local dest=LOCK..".bak";local i=0
  while fs.exists(dest) do i=i+1;dest=LOCK..".bak."..i end
  local marker=assert(fs.open(RECOVERY,"w"));marker.write("Position a confirmer apres interruption");marker.close()
  fs.move(LOCK,dest)
  print("Ancien journal archive. Confirmation avant nouvelle mission.")
end
local needsReset=fs.exists(RECOVERY)
local resetApproved=false
for i,k in ipairs({"length","width","depth"}) do
  if args[i] then cfg[k]=tonumber(args[i]) end
  if not cfg[k] or cfg[k]~=math.floor(cfg[k]) or cfg[k]<1 then
    error("Dimensions: entiers positifs uniquement",0)
  end
end
assert(cfg.width>=N,"Largeur minimum: 5")
assert(cfg.y-cfg.depth>=-59,"Fond sous Y=-59 non autorise")
assert(cfg.cx<cfg.x or cfg.cx>=cfg.x+math.max(cfg.length,presets.length) or cfg.cz<cfg.z or cfg.cz>=cfg.z+math.max(cfg.width,presets.width),"Coffre dans la zone de minage")
assert(peripheral.getType("left")=="modem","Modem PC a gauche requis")
assert(peripheral.call("left","isWireless"),"Modem sans fil requis")
rednet.open("left")
local mon=peripheral.wrap("top")
if mon and peripheral.getType("top")=="monitor" then mon.setTextScale(0.5)
else mon=nil end
local function clock() return os.clock() end
local serial=0
local function newMissionID()
  serial=serial+1
  return tostring(os.getComputerID())..":"..tostring(os.epoch("utc"))..":"..serial
end
local mission=newMissionID()
local peers={}
local stage="IDLE"
local previous="RUN"
local layer=0
local deploySlot=nil
local deployOrder,deployIndex={},0
local blockedSince={}
local layers=math.ceil(cfg.depth/3)
local owner,grantSeq=nil,nil
local note=needsReset and "Ancienne mission archivee. Verifier les origines." or "En attente des 5 tortues."
local volume=cfg.length*cfg.width*cfg.depth
local function band(i)
  local q,r=math.floor(cfg.width/N),cfg.width%N
  return q+(i<=r and 1 or 0)
end
local function bandZ(i)
  local q,r=math.floor(cfg.width/N),cfg.width%N
  return cfg.z+(i-1)*q+math.min(i-1,r)
end
local function startZ(i)
  return cfg.placement=="compact" and cfg.z+(i-1)*cfg.startSpacing or bandZ(i)
end
-- Ordonner les deplacements pour ne jamais prendre un emplacement occupe.
local function planDeployment()
  local occupied,remaining,order={},{},{}
  for i=1,N do occupied[startZ(i)]=i;remaining[i]=true end
  while #order<N do
    local chosen
    for i=N,1,-1 do
      if remaining[i] and (not occupied[bandZ(i)] or occupied[bandZ(i)]==i) then chosen=i;break end
    end
    assert(chosen,"Formation impossible : positions de depart incompatibles")
    occupied[startZ(chosen)]=nil;occupied[bandZ(chosen)]=chosen
    remaining[chosen]=nil;order[#order+1]=chosen
  end
  return order
end
local function online(p)
  return p and clock()-p.seen<6
end
local function countOnline()
  local n=0
  for i=1,N do if online(peers[i]) then n=n+1 end end
  return n
end
local function requiresReset()
  if needsReset then return true end
  for i=1,N do if peers[i] and peers[i].status.needsReset then return true end end
  return false
end
local function writeLock()
  local f=assert(fs.open(LOCK,"w"))
  f.write(textutils.serialize({session=mission,config=cfg,
     stage=stage,layer=layer,deploySlot=deploySlot,deployOrder=deployOrder,deployIndex=deployIndex,owner=owner,peers=peers}))
  f.close()
end
local function pause(why)
  if stage=="RUN" or stage=="RETURN" then
    previous=stage
    stage="PAUSE"
    note=why
    writeLock()
  end
end
local function command(c,confirmed)
  if c=="s" and stage=="COMPLETE" then
    for i=1,N do
      if not online(peers[i] and peers[i].nextReady) then
        note="Attente du service automatique T"..i;return
      end
    end
    for i=1,N do peers[i]=peers[i].nextReady end
    mission=newMissionID();stage="IDLE";previous="RUN";layer=0;deploySlot=nil;owner=nil;grantSeq=nil;resetApproved=false
    note="Nouvelle mission prete. Verifier le placement."
    return
  elseif c=="s" and stage=="IDLE" then
    if countOnline()~=N then note="Il faut 5 tortues en ligne."; return end
    for i=1,N do
      if peers[i].status.session then note="Tortue deja en mission!"; return end
    end
    if requiresReset() and not confirmed then note="Confirmer les positions de depart.";return end
    resetApproved=confirmed==true
    deployOrder=planDeployment();deployIndex=1;deploySlot=deployOrder[deployIndex]
    stage="RUN";layer=0;blockedSince={};note="Deploiement : T"..deploySlot;writeLock()
    if needsReset then fs.delete(RECOVERY);needsReset=false end
  elseif c=="p" then pause("Pause manuelle.")
  elseif c=="r" and stage=="PAUSE" then
    if countOnline()~=N then note="Reconnexion requise."; return end
    for i=1,N do
      if peers[i].status.fatal then note="Erreur fatale: recuperation manuelle.";return end
    end
    stage=previous;blockedSince={};note="Reprise.";writeLock()
  elseif c=="h" and (stage=="RUN" or stage=="PAUSE" or stage=="RETURN") then
    if layer==0 then note="Attendre la fin du deploiement.";return end
    if countOnline()~=N then note="Retour: reconnecter les 5.";return end
    stage="RETURN";previous="RETURN";note="Retour final + depot.";writeLock()
  end
end
local function accept(sender,m)
  if type(m)~="table" or m.kind~="status" then return end
  local i=m.slot
  if type(i)~="number" or i%1~=0 or i<1 or i>N then return end
  if fleet and sender~=fleet.workers[i] then
    note="ID refuse pour T"..i.." : "..sender
    return
  end
  local p=peers[i]
  for j=1,N do
    if j~=i and peers[j] and peers[j].id==sender then return end
  end
  if stage=="IDLE" then
    if m.session then return end
    if p and p.id~=sender and online(p) then
      note="Doublon T"..i.." : ID "..sender;return
    end
    peers[i]={id=sender,seen=clock(),status=m}
  elseif stage=="COMPLETE" and p and p.id==sender and not m.session then
    -- Un service relance apres COMPLETE indique qu'il a efface son journal.
    -- Conserver le bilan de mission et memoriser la prochaine connexion.
    p.nextReady={id=sender,seen=clock(),status=m}
  elseif p and p.id==sender then
    -- Pendant une mission, ne jamais remplacer l'identite d'un worker.
    if m.session~=mission then return end
    if p.status.session==mission and (m.seq or 0)<=(p.status.seq or 0) then return end
    p.seen=clock();p.status=m
  end
end
local function tick()
  if stage=="RUN" or stage=="RETURN" then
    if countOnline()~=N then pause("Perte radio: pause de securite.") end
    for i=1,N do
      local m=peers[i].status
      if m.fatal then pause("Erreur T"..i..": recuperation requise.") end
      if m.session==mission and m.problem and (m.phase=="BLOCK" or m.phase=="FUEL" or m.phase=="CHEST") then
        blockedSince[i]=blockedSince[i] or clock()
        if clock()-blockedSince[i]>=3 then pause("T"..i.." : "..m.problem) end
      else blockedSince[i]=nil end
    end
  end
  if stage~="IDLE" and stage~="COMPLETE" then
    -- Le jeton n'expire JAMAIS: un worker deconnecte peut encore etre au coffre.
    if owner then
      local m=peers[owner].status
      if m.session==mission and not m.want and (m.seq or 0)>grantSeq then
        owner=nil;grantSeq=nil;writeLock()
      end
    end
    if layer>0 and not owner and (stage=="RUN" or stage=="RETURN") then
      for i=1,N do
        local m=peers[i].status
        if online(peers[i]) and m.session==mission and m.want then
          owner=i;grantSeq=m.seq;writeLock();break
        end
      end
    end
    -- Deploiement sequentiel selon les emplacements libres.
    -- Aucun minage, aucun autre trajet Y+1 tant que la formation n'est pas complete.
    if stage=="RUN" and layer==0 then
      local m=peers[deploySlot].status
      if m.session==mission and m.deployed then
        deployIndex=deployIndex+1;deploySlot=deployOrder[deployIndex]
        if not deploySlot then
          layer=1
          if cfg.dryRun then stage="RETURN";previous="RETURN";note="Controle sans minage : retour par le coffre."
          else note="Formation prete : couche 1/"..layers end
        else note="Deploiement : T"..deploySlot end
        writeLock()
      end
    elseif stage=="RUN" then
      local all=true
      for i=1,N do
        local m=peers[i].status
        if m.session~=mission or (m.doneLayer or 0)<layer then all=false end
      end
      if all then
        if layer==layers then
          stage="RETURN";previous="RETURN";note="Fin du minage: retour final."
        else layer=layer+1;note="Couche "..layer.."/"..layers end
        writeLock()
      end
    end
    if stage=="RETURN" and not owner then
      local all=true
      for i=1,N do
        local m=peers[i].status
        if m.session~=mission or not m.finished then all=false end
      end
      if all then
        stage="COMPLETE";note="5 tortues rentrees. Mission terminee."
        fs.delete(LOCK)
      end
    end
  end
  for i=1,N do
    local p=peers[i]
    if p then
      rednet.send(p.id,{kind="control",slot=i,
       session=stage~="IDLE" and mission or nil,
       mode=stage,config=cfg,layer=layer,deploySlot=deploySlot,owner=owner,resetApproved=resetApproved},P)
    end
  end
end

-- Interface responsive : deploiement et progression.
-- Palette 16 couleurs, compatible terminal avance et moniteur avance.
local C={bg=colors.black,panel=colors.gray,muted=colors.lightGray,
  text=colors.white,accent=colors.cyan,green=colors.lime,blue=colors.lightBlue,
  amber=colors.orange,red=colors.red,bar=colors.blue,nav=colors.brown}
local palette={
  [colors.black]=0x0B1220,[colors.gray]=0x172539,[colors.lightGray]=0x91A4BA,
  [colors.white]=0xEAF2FF,[colors.cyan]=0x24D8CD,[colors.lime]=0x69E2A2,
  [colors.lightBlue]=0x78ACFF,[colors.orange]=0xF5BB69,[colors.red]=0xF47D8C,
  [colors.blue]=0x244D68,[colors.brown]=0x233349,[colors.green]=0x176B58,
  [colors.yellow]=0xF3E2A0,[colors.purple]=0x575886,[colors.magenta]=0xC69AF1,
  [colors.pink]=0xF2B8D7}
local original={}
local function applyPalette(t)
  if not t or not t.isColor() or not t.setPaletteColor then return end
  original[t]=original[t] or {}
  for c,v in pairs(palette) do
    if not original[t][c] and t.getPaletteColor then
      original[t][c]={t.getPaletteColor(c)}
    end
    t.setPaletteColor(c,v)
  end
end
applyPalette(term)
applyPalette(mon)

local page="dashboard"
local selected=1
local confirmReturn=false
local confirmRecovery=false
local hitboxes={}
local phaseFR={
  RECOVERY={"Position a confirmer","RESET"},
  DEPLOYWAIT={"Attente placement","PLACE"},DEPLOY={"Deploiement","PLACE"},
  READY={"Prete","PRETE"},MINING={"Excavation","MINE"},
  WAIT={"En attente","ATTENTE"},SYNC={"Synchronisation","SYNC"},
  QUEUE={"File de depot","FILE"},["TO CHEST"]={"Vers coffre","COFFRE"},
  DEPOSIT={"Dechargement","DEPOT"},DETOUR={"Contournement","DETOUR"},BACK={"Retour au poste","RETOUR"},
  HOME={"Rentree","RENTREE"},FUEL={"Carburant faible","CARB."},
  BLOCK={"Passage bloque","BLOQUE"},CHEST={"Coffre a verifier","PLEIN"},
  ERROR={"Erreur critique","ERREUR"}
}
local stageFR={IDLE="EN ATTENTE",RUN="EXCAVATION",PAUSE="EN PAUSE",
  RETURN="RAPATRIEMENT",COMPLETE="TERMINE"}
local function stageLabel()
  if stage=="RUN" and layer==0 then return "DEPLOIEMENT" end
  if cfg.dryRun and stage=="IDLE" then return "CONTROLE SANS MINAGE" end
  return stageFR[stage]
end
local function stageColor()
  return stage=="RUN" and (layer==0 and C.blue or C.green) or stage=="PAUSE" and C.amber
    or stage=="RETURN" and C.blue or stage=="COMPLETE" and C.green or C.accent
end
local function number(n)
  local s=tostring(math.floor(tonumber(n) or 0))
  local out=s:reverse():gsub("(%d%d%d)","%1 "):reverse()
  return (out:gsub("^ ",""))
end
local function worker(i)
  local p=peers[i]
  local s=p and p.status or {}
  local connected=online(p)
  local blocks=s.session==mission and (s.blocks or 0) or 0
  local pc=math.min(100,math.floor(100*blocks/(cfg.length*band(i)*cfg.depth)))
  local name,short,fg
  if s.finished and s.session==mission then
    name,short,fg="Rentree","RENTREE",C.green
  elseif not connected then name,short,fg="Deconnectee","HORS L.",C.muted
  elseif stage=="PAUSE" and s.session==mission and not s.problem then
    name,short,fg="En pause","PAUSE",C.amber
  else
    local entry=phaseFR[s.phase] or {"En attente","ATTENTE"}
    name,short=entry[1],entry[2]
    fg=s.fatal and C.red or s.problem and C.amber or
      (s.phase=="MINING" and C.green or C.accent)
  end
  return {peer=p,status=s,connected=connected,blocks=blocks,pc=pc,
    name=name,short=short,fg=fg}
end
local function totals()
  local done,homeCount=0,0
  for i=1,N do
    local m=worker(i)
    done=done+m.blocks
    if m.status.finished and m.status.session==mission then homeCount=homeCount+1 end
  end
  return done,math.min(100,math.floor(100*done/volume)),homeCount
end
local function alert(only)
  for i=1,N do
    local m=worker(i);local s=m.status
    if s.problem and (not only or i==only) then
      local msg=s.problem
      if s.fatal then msg="Erreur critique, intervention requise"
      elseif s.phase=="FUEL" then msg="Charbon ou bloc de charbon slot 1"
      elseif s.phase=="CHEST" then msg="Verifier le coffre de depot"
      end
      return "T"..i.." : "..msg,C.amber
    end
  end
  return note,stage=="PAUSE" and C.amber or C.muted
end
local function setPreset(kind)
  if stage~="IDLE" then note="Dimensions verrouillees pendant une mission.";return end
  if kind=="test" then cfg.length,cfg.width,cfg.depth=math.min(10,presets.length),presets.width,math.min(6,presets.depth)
  else cfg.length,cfg.width,cfg.depth=presets.length,presets.width,presets.depth end
  layers=math.ceil(cfg.depth/3);volume=cfg.length*cfg.width*cfg.depth
  note=kind=="test" and "Zone de test selectionnee." or "Grande quarry selectionnee."
end
local function action(a)
  if type(a)=="table" then
    selected=a.worker;page="detail";return
  end
  if a=="dashboard" or a=="fleet" or a=="zone" then page=a;return end
  if a=="prev" then selected=(selected-2)%N+1;return end
  if a=="next" then selected=selected%N+1;return end
  if a=="test" or a=="large" then setPreset(a);return end
  if a=="cancel" then confirmReturn=false;confirmRecovery=false;return end
  if a=="confirm" then
    if confirmReturn then confirmReturn=false;command("h")
    elseif confirmRecovery then confirmRecovery=false;command("s",true) end
    return
  end
  if confirmReturn or confirmRecovery then return end
  if a=="s" and stage=="IDLE" and requiresReset() and countOnline()==N then confirmRecovery=true;return end
  if a=="h" then
    if layer>0 and (stage=="RUN" or stage=="PAUSE") then confirmReturn=true end
    return
  end
  command(a)
end
local function draw(t)
  local w,h=t.getSize()
  if w<7 or h<5 then return end
  local color=t.isColor()
  local hits={};hitboxes[t]=hits
  local function paint(x,y,len,s,fg,bg)
    if x<1 or x>w or y<1 or y>h or len<=0 then return end
    len=math.min(len,w-x+1)
    local str=tostring(s or "")
    t.setCursorPos(x,y)
    if color then t.setTextColor(fg or C.text);t.setBackgroundColor(bg or C.bg) end
    t.write((str..string.rep(" ",len)):sub(1,len))
  end
  local function center(x,y,len,s,fg,bg)
    s=tostring(s):sub(1,len)
    paint(x,y,len,string.rep(" ",math.max(0,math.floor((len-#s)/2)))..s,fg,bg)
  end
  local function row(y,s,fg,bg) paint(1,y,w,s,fg,bg) end
  local function click(x,y,len,a,hgt)
    hits[#hits+1]={x=x,y=y,x2=x+len-1,y2=y+(hgt or 1)-1,action=a}
  end
  local function button(x,y,len,s,bg,a,enabled,fg)
    local active=enabled~=false
    center(x,y,len,s,active and (fg or C.text) or C.muted,active and bg or C.panel)
    if active then click(x,y,len,a) end
  end
  local function bar(x,y,len,p)
    if len<1 then return end
    local filled=math.floor(len*math.max(0,math.min(100,p))/100)
    paint(x,y,len,"",C.text,C.bar)
    if filled>0 then paint(x,y,filled,"",C.text,C.accent) end
  end
  local done,percent,homeCount=totals()
  local connected=countOnline()
  local wide=w>=40 and h>=15
  local medium=w>=25 and h>=12
  local single=w>=40
  local footer=single and h or h-1
  local bodyMax=footer-1
  if color then t.setBackgroundColor(C.bg);t.setTextColor(C.text) end
  t.clear()
  if wide then
    row(1,"  QUARRY 2.6.0 / Centre de controle",C.text,C.panel)
    local id="PC "..os.getComputerID()
    paint(w-#id,1,#id+1,id,C.muted,C.panel)
  else row(1,w>=22 and " QUARRY 2.6.0" or " Q 2.6.0",C.accent,C.panel) end

  -- Barre de navigation tactile.
  local third=math.floor(w/3)
  for i,item in ipairs({{"dashboard","Vue generale","ETAT"},{"fleet","Flotte","FLOTTE"},{"zone","Configuration","ZONE"}}) do
    local x=1+(i-1)*third;local len=i==3 and w-x+1 or third
    local active=page==item[1] or page=="detail" and item[1]=="fleet"
    button(x,2,len,wide and item[2] or item[3],active and C.bar or C.nav,item[1],true,active and C.accent or C.muted)
  end

  local function fleetRow(y,i,compact)
    local m=worker(i);local s=m.status
    if y>bodyMax then return end
    local bg=i%2==1 and C.panel or C.bg
    if compact then
      paint(1,y,w,"T"..i.." "..string.format("%3d%%",m.pc).." "..m.short,m.fg,bg)
    elseif w>=50 then
      paint(1,y,w,"",C.text,bg)
      paint(2,y,4,"T"..i,C.text,bg)
      bar(6,y,10,m.pc);paint(17,y,5,string.format("%3d%%",m.pc),C.text,bg)
      paint(23,y,16,m.name,m.fg,bg)
      paint(40,y,7,tostring(s.fuel=="unlimited" and "ILLIM." or s.fuel or "-"),C.text,bg)
      paint(48,y,w-47,tostring(s.free or "-"),C.muted,bg)
    elseif w>=35 then
      paint(1,y,w,"",C.text,bg)
      paint(2,y,4,"T"..i,C.text,bg);bar(6,y,7,m.pc)
      paint(14,y,5,string.format("%3d%%",m.pc),C.text,bg)
      paint(20,y,w-19,m.name,m.fg,bg)
    else
      paint(1,y,w,string.format("T%d %3d%%  %s",i,m.pc,m.name),m.fg,bg)
    end
    click(1,y,w,{worker=i})
  end

  if page=="dashboard" then
    if wide then
      local a=math.floor(w/3)
      local metrics={
        {"VOLUME TRAITE",number(done),C.accent},
        {"TORTUES",stage=="COMPLETE" and homeCount.." / 5 rentrees" or connected.." / 5 en ligne",(connected==N or homeCount==N) and C.green or C.amber},
        {"COUCHE",layer==0 and (deploySlot and ("Placement T"..deploySlot) or "Attente") or (layer.." / "..layers),C.blue}
      }
      for i,m in ipairs(metrics) do
        local x=(i-1)*a+1;local len=i==3 and w-x+1 or a-1
        paint(x,4,len," "..m[1],C.muted,C.panel)
        paint(x,5,len," "..m[2],m[3],C.panel)
      end
      paint(1,6,w," "..stageLabel().." | "..cfg.length.."x"..cfg.width.."x"..cfg.depth.." | "..number(volume).." blocs",stageColor())
      bar(1,7,w-7,percent);paint(w-5,7,6,string.format("%3d%%",percent),C.accent)
      if w>=50 then row(8," ID   PROGRESSION     ETAT             CARB.   INV.",C.muted)
      else row(8," ID   PROGRES      ETAT",C.muted) end
      local spacing=bodyMax>=20 and 2 or 1
      for i=1,N do fleetRow(9+(i-1)*spacing,i,false) end
      local y=9+N*spacing
      if y<=bodyMax-1 then
        row(y,owner and (" Coffre : T"..owner.." en cours de depot") or " Coffre : libre",C.blue,C.panel)
        if y+1<bodyMax then row(y+1," Toucher une tortue pour ouvrir sa fiche.",C.muted) end
      end
    else
      row(3,stageLabel(),stageColor())
      bar(1,4,math.max(1,w-5),percent);paint(w-4,4,5,string.format("%3d%%",percent),C.accent)
      row(5,number(done).."/"..number(volume),C.text)
      row(6,(stage=="COMPLETE" and homeCount.." rentrees" or connected.."/5 en ligne"),(connected==N or homeCount==N) and C.green or C.amber)
      row(7,layer==0 and (deploySlot and ("Placement T"..deploySlot) or "Attente") or ("Couche "..layer.."/"..layers),C.blue)
      if bodyMax>=8 then row(8,owner and ("Depot : T"..owner) or "Depot libre",C.muted) end
      if medium and bodyMax>=9 then row(9,cfg.length.." x "..cfg.width.." x "..cfg.depth.." blocs",C.muted) end
    end
  elseif page=="fleet" then
    if wide then
      row(3," Selectionner une tortue",C.accent)
      row(4,w>=50 and " ID   PROGRESSION     ETAT             CARB.   INV." or " ID   PROGRES      ETAT",C.muted)
      for i=1,N do fleetRow(4+i,i,false) end
      row(10," CARB. = deplacements restants | INV. = places libres",C.muted)
      if bodyMax>=12 then row(12," Le depot est reserve a une seule tortue a la fois.",C.text) end
    else
      for i=1,N do fleetRow(i+2,i,not medium) end
      if bodyMax>=8 then row(8,"Toucher une T",C.muted) end
    end
  elseif page=="detail" then
    local m=worker(selected);local s=m.status
    local pos=s.pos
    button(1,3,math.min(4,w),"<",C.nav,"prev")
    center(5,3,w-8,"Tortue "..selected,C.accent,C.panel)
    button(w-3,3,4,">",C.nav,"next")
    row(4,m.name,m.fg)
    bar(1,5,math.max(1,w-5),m.pc);paint(w-4,5,5,string.format("%3d%%",m.pc),C.accent)
    row(6,"Carb : "..tostring(s.fuel=="unlimited" and "illim." or s.fuel or "--"),C.text)
    row(7,"Inv. libres : "..tostring(s.free or "--").."/15",C.text)
    if bodyMax>=8 then row(8,"Couche : "..(s.doneLayer or 0).."/"..layers,C.muted) end
    if bodyMax>=9 then row(9,"Volume : "..number(m.blocks),C.text) end
    if bodyMax>=10 then row(10,pos and ("X "..pos.x.."  Y "..pos.y.."  Z "..pos.z) or "Position non disponible",C.muted) end
    if bodyMax>=11 then row(11,"ID radio : "..(m.peer and m.peer.id or fleet and fleet.workers[selected] or "--"),C.muted) end
    if bodyMax>=12 then
      local a,fg=alert(selected);row(12,s.problem and a or (m.connected and "Liaison radio active" or "Liaison inactive"),fg)
    end
    if s.blocked then
      local p=s.blocked.target
      if bodyMax>=13 and p then row(13,"Cible : X"..p.x.." Y"..p.y.." Z"..p.z,C.amber) end
      if bodyMax>=14 then row(14,"Cause : "..tostring(s.blocked.reason or ""),C.muted) end
      if bodyMax<12 and bodyMax>=8 then row(8,s.problem or "Passage bloque",C.amber) end
    end
  else
    row(3,(w<25 and "Zone:" or "Zone : ")..cfg.length.."x"..cfg.width.."x"..cfg.depth,C.accent)
    row(4,"Fond : Y "..(cfg.y-cfg.depth),C.text)
    row(5,(w<25 and "C " or "Coffre : ")..cfg.cx.."/"..cfg.cy.."/"..cfg.cz,C.muted)
    local left=math.floor(w/2)
    if stage=="IDLE" then
      button(1,6,left,"TEST",C.bar,"test")
      button(left+1,6,w-left,"GRANDE",C.bar,"large")
    else row(6,"Zone verrouillee",C.amber) end
    row(7,"ID PC : "..os.getComputerID(),C.muted)
    if bodyMax>=8 then row(8,"EST | "..(cfg.placement=="compact" and ("pas "..cfg.startSpacing) or "bandes"),C.text) end
    if bodyMax>=9 then row(9,"Origines : X "..cfg.x.." | Y "..cfg.y,C.muted) end
    if bodyMax>=14 then
      local q,r=math.floor(cfg.width/N),cfg.width%N
      for i=1,N do
        local z=cfg.z+(i-1)*q+math.min(i-1,r)
        local physical=startZ(i)
        row(9+i," T"..i.." : Z "..physical.." -> "..z.." | bande "..band(i),C.text)
      end
    end
    if bodyMax>=16 then row(16," Test : petite zone | Grande : config.lua",C.muted) end
  end

  -- Bandeau d'alerte sur les ecrans disposant de hauteur supplementaire.
  if wide and bodyMax>=15 and page~="zone" and page~="detail" then
    local msg,fg=alert();row(bodyMax," "..msg,fg,C.panel)
  elseif not wide and bodyMax>=9 and page=="dashboard" then
    local msg,fg=alert();row(bodyMax,msg,fg,C.panel)
  end
  if confirmReturn or confirmRecovery then
    row(footer-1,confirmRecovery and (w>=25 and "Tortues aux origines exactes ?" or "TORTUES EN PLACE?") or "Retour final ?",C.amber,C.panel)
    local half=math.floor(w/2)
    button(1,footer,half,w>=25 and "CONFIRMER" or "OUI",C.red,"confirm")
    button(half+1,footer,w-half,w>=25 and "ANNULER" or "NON",C.nav,"cancel")
    if not single then row(h,confirmRecovery and "Retour origine" or "Fin de mission",C.amber) end
  else
    local buttons={
      {stage=="COMPLETE" and (w>=40 and "NOUVELLE" or "NOUV.") or "LANCER",colors.green,"s",stage=="IDLE" or stage=="COMPLETE"},
      {"PAUSE",C.amber,"p",stage=="RUN" or stage=="RETURN"},
      {"REPRISE",C.blue,"r",stage=="PAUSE"},
      {"RETOUR",C.red,"h",layer>0 and (stage=="RUN" or stage=="PAUSE")}}
    for i,b in ipairs(buttons) do
      local cols=single and 4 or 2
      local col=(i-1)%cols;local yy=footer+math.floor((i-1)/cols)
      local len=math.floor(w/cols);local xx=col*len+1
      if col==cols-1 then len=w-xx+1 end
      button(xx,yy,len,b[1],b[2],b[3],b[4],(b[2]==C.amber or b[2]==C.blue or b[2]==C.red) and C.bg or C.text)
    end
  end
  if color then t.setBackgroundColor(C.bg);t.setTextColor(C.text) end
end

local function refresh()
  draw(term)
  if mon then draw(mon) end
end
local function touch(t,x,y)
  local hits=hitboxes[t] or {}
  -- Le dernier bouton dessine prend priorite sur les zones sous-jacentes.
  for i=#hits,1,-1 do
    local r=hits[i]
    if x>=r.x and x<=r.x2 and y>=r.y and y<=r.y2 then action(r.action);return end
  end
end
local keysFR={["1"]="dashboard",["2"]="fleet",["3"]="zone",
  s="s",p="p",r="r",h="h",o="confirm",n="cancel",t="test",g="large"}
local function run()
  tick();refresh()
  local timer=os.startTimer(1)
  while true do
    local e,a,b,c=os.pullEvent()
    if e=="rednet_message" and c==P then accept(a,b)
    elseif e=="timer" and a==timer then
      tick();refresh();timer=os.startTimer(1)
    elseif e=="char" then
      local k=keysFR[string.lower(a)]
      if k then action(k);tick();refresh() end
    elseif e=="monitor_touch" and a=="top" and mon then
      touch(mon,b,c);tick();refresh()
    elseif e=="mouse_click" and a==1 then
      touch(term,b,c);tick();refresh()
    elseif e=="monitor_resize" or e=="term_resize" then refresh() end
  end
end
local ok,why=pcall(run)
for t,values in pairs(original) do
  for c,rgb in pairs(values) do pcall(t.setPaletteColor,c,(table.unpack or unpack)(rgb)) end
end
if not ok then
  term.setBackgroundColor(colors.black);term.setTextColor(colors.white)
  term.clear();term.setCursorPos(1,1)
  print("Controle ferme. Si une mission est active, les tortues se mettront en pause.")
  print(tostring(why))
end

-- QUARRY CONTROL | PC central CC:Tweaked / CraftOS 1.9
-- Usage: quarry [longueur X] [largeur Z] [profondeur]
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
local note="Attente des 5 turtles..."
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
  local f=assert(fs.open(LOCK,"w"))
  f.write(textutils.serialize({session=mission,config=cfg,
     stage=stage,layer=layer,owner=owner,peers=peers}))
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
local function command(c)
  if c=="s" and stage=="IDLE" then
    if countOnline()~=N then note="Il faut 5 turtles en ligne."; return end
    for i=1,N do
      if peers[i].status.session then note="Turtle deja en mission!"; return end
    end
    stage="RUN"; note="Mission lancee."; writeLock()
  elseif c=="p" then pause("Pause manuelle.")
  elseif c=="r" and stage=="PAUSE" then
    if countOnline()~=N then note="Reconnexion requise."; return end
    for i=1,N do
      if peers[i].status.fatal then note="Erreur fatale: recuperation manuelle.";return end
    end
    stage=previous; note="Reprise.";writeLock()
  elseif c=="h" and (stage=="RUN" or stage=="PAUSE" or stage=="RETURN") then
    if countOnline()~=N then note="Retour: reconnecter les 5.";return end
    stage="RETURN";previous="RETURN";note="Retour final + depot.";writeLock()
  end
end
local function accept(sender,m)
  if type(m)~="table" or m.kind~="status" then return end
  local i=m.slot
  if type(i)~="number" or i%1~=0 or i<1 or i>N then return end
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
    if not owner and (stage=="RUN" or stage=="RETURN") then
      for i=1,N do
        local m=peers[i].status
        if online(peers[i]) and m.session==mission and m.want then
          owner=i;grantSeq=m.seq;writeLock();break
        end
      end
    end
    if stage=="RUN" then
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
        stage="COMPLETE";note="5 turtles rentrees. Mission terminee."
        fs.delete(LOCK)
      end
    end
  end
  for i=1,N do
    local p=peers[i]
    if p then
      rednet.send(p.id,{kind="control",slot=i,
       session=stage~="IDLE" and mission or nil,
       mode=stage,config=cfg,layer=layer,owner=owner},P)
    end
  end
end

local function draw(t)
  local w,h=t.getSize()
  local color=t.isColor()
  local function line(y,s,fg,bg)
    if y<1 or y>h then return end
    t.setCursorPos(1,y)
    if color then t.setTextColor(fg or colors.white);t.setBackgroundColor(bg or colors.black) end
    t.write(string.sub(s..string.rep(" ",w),1,w))
  end
  if color then t.setBackgroundColor(colors.black);t.setTextColor(colors.white) end
  t.clear()
  line(1,"QUARRY "..stage,colors.lime)
  local done=0
  for i=1,N do
    local p=peers[i]
    if p and p.status.session==mission then done=done+(p.status.blocks or 0) end
  end
  local percent=math.min(100,math.floor(100*done/volume))
  line(2,string.format("%d/5 | %d%% C%d/%d",countOnline(),percent,layer,layers),colors.cyan)
  for i=1,N do
    local p=peers[i];local s=p and p.status or {}
    local label=not online(p) and "OFFLINE" or (s.phase or "READY")
    local pc=math.min(100,math.floor(100*(s.blocks or 0)/(cfg.length*band(i)*cfg.depth)))
    if w>=32 and online(p) then
      line(2+i,string.format("T%d %3d%% %-9s F:%s I:%s",i,pc,label,tostring(s.fuel or "?"),tostring(s.free or "?")),
        s.problem and colors.orange or colors.white)
    else
      line(2+i,string.format("T%d %3d%% %s",i,pc,label),online(p) and colors.white or colors.red)
    end
  end
  if h>=12 then
    line(8,string.format("Zone: %dx%dx%d | Depot: %s",cfg.length,cfg.width,cfg.depth,owner and ("T"..owner) or "-"),colors.cyan)
    local details=note
    for i=1,N do
      local p=peers[i]
      if p and p.status.problem then details="T"..i..": "..p.status.problem;break end
    end
    line(9,details,colors.yellow)
    line(10,"ID PC: "..os.getComputerID().." | F: fuel I: places libres")
  elseif h>=9 then line(h-2,owner and ("Depot T"..owner) or (percent.."% mine"),colors.cyan) end

  -- Two lines of touch controls, independent of monitor width.
  local split=math.floor(w/2)
  local function button(x,y,len,s,bg)
    if y<1 or len<1 then return end
    t.setCursorPos(x,y)
    if color then t.setBackgroundColor(bg);t.setTextColor(colors.white) end
    t.write(string.sub(s..string.rep(" ",len),1,len))
  end
  button(1,h-1,split,"START",colors.green)
  button(split+1,h-1,w-split,"PAUSE",colors.orange)
  button(1,h,split,"RESUME",colors.blue)
  button(split+1,h,w-split,"RETURN",colors.red)
  if color then t.setBackgroundColor(colors.black);t.setTextColor(colors.white) end
end

local function refresh()
  draw(term)
  if mon then draw(mon) end
end
print("ID PC: "..os.getComputerID())
tick();refresh()
local timer=os.startTimer(1)
while true do
  local e,a,b,c=os.pullEvent()
  if e=="rednet_message" and c==P then accept(a,b)
  elseif e=="timer" and a==timer then
    tick();refresh();timer=os.startTimer(1)
  elseif e=="char" then command(string.lower(a));tick();refresh()
  elseif e=="monitor_touch" and a=="top" and mon then
    local w,h=mon.getSize()
    local left=b<=math.floor(w/2)
    if c==h-1 then command(left and "s" or "p")
    elseif c==h then command(left and "r" or "h") end
    tick();refresh()
  elseif e=="monitor_resize" or e=="term_resize" then refresh() end
end

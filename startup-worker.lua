-- ComputerCraftMiners | Noystequee
-- Service automatique des tortues. Aucun mouvement avant une mission autorisee.
if not turtle then return end
if shell.setDir then shell.setDir("/") end
while true do
  if fs.exists("/quarry-worker.lock") or fs.exists("quarry-worker.lock") then
    print("Mission non terminee : repositionnement manuel requis.")
    return
  end
  -- Apres une fin normale, le worker redevient disponible pour la mission suivante.
  -- Un Ctrl+T ou une erreur interrompt le service et rend la main au terminal.
  local ok=shell.run("/worker")
  if not ok or fs.exists("/quarry-worker.lock") or fs.exists("quarry-worker.lock") then return end
  sleep(1)
end

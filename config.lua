-- ComputerCraftMiners | Noystequee
-- Coordonnees du chantier, modifiables sur le PC avant le lancement.
return {
  x=616, y=71, z=136,          -- origine de la tortue 1, vers l'est
  cx=607, cy=71, cz=140,       -- coffre commun (depot par le dessus)
  length=32, width=30, depth=130,
  placement="compact",        -- 5 tortues collees, T1 au nord
  transitHeight=5,            -- hauteur au-dessus du depart
  anchorRadius=2,             -- recherche horizontale du coffre repere (+/- 2)
  anchorHeightRange=4         -- tolerance verticale du calibrage
}

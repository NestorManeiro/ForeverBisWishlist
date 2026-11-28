local ADDON, BT = ...

-- Origen conocido de objetos (opcional). El addon funciona sin esto: lo que
-- apuntes a mano, o lo que aprenda al ver dropear un objeto, tiene prioridad.
--
-- Formato:
--   [itemID] = { t = "dungeon", d = "Nombre de la mazmorra", b = "Jefe" },
--
-- Tipos válidos (t): quest, dungeon, raid, ah, prof, vendor, pvp, world, other
--   quest   -> d = nombre de la misión,   b = zona / nota
--   dungeon -> d = mazmorra,              b = jefe
--   raid    -> d = banda,                 b = jefe
BT.Sources = BT.Sources or {}

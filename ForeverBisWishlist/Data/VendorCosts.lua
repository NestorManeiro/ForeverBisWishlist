local ADDON, BT = ...

-- Precios del vendedor Pix Xizzix (Booty Bay, Undermine Reals), leidos en el juego con el vendedor abierto.
-- c = { tipo (c moneda, i objeto), id, cantidad, nombre }. No editar a mano.
BT.VENDOR_COSTS = {
    [272393] = {c={{"c",3469,100,"Tarnished Undermine Real"}}},
    [272394] = {c={{"c",3469,100,"Tarnished Undermine Real"}}},
    [272406] = {c={{"c",3469,75,"Tarnished Undermine Real"}}},
    [272407] = {c={{"c",3469,75,"Tarnished Undermine Real"}}},
    [272408] = {c={{"c",3469,75,"Tarnished Undermine Real"}}},
    [272409] = {c={{"c",3469,75,"Tarnished Undermine Real"}}},
    [272411] = {c={{"c",3469,75,"Tarnished Undermine Real"}}},
    [272413] = {c={{"c",3469,75,"Tarnished Undermine Real"}}},
    [272414] = {c={{"c",3469,75,"Tarnished Undermine Real"}}},
    [272415] = {c={{"c",3469,75,"Tarnished Undermine Real"}}},
    [272427] = {c={{"c",3469,50,"Tarnished Undermine Real"}}},
    [272428] = {c={{"c",3469,50,"Tarnished Undermine Real"}}},
    [272429] = {c={{"c",3469,50,"Tarnished Undermine Real"}}},
    [272430] = {c={{"c",3469,50,"Tarnished Undermine Real"}}},
    [272431] = {c={{"c",3469,50,"Tarnished Undermine Real"}}},
    [272432] = {c={{"c",3469,50,"Tarnished Undermine Real"}}},
    [272433] = {c={{"c",3469,50,"Tarnished Undermine Real"}}},
    [272434] = {c={{"c",3469,50,"Tarnished Undermine Real"}}},
    [272435] = {c={{"c",3469,50,"Tarnished Undermine Real"}}},
    [272436] = {c={{"c",3469,50,"Tarnished Undermine Real"}}},
    [272437] = {c={{"c",3469,125,"Tarnished Undermine Real"}}},
    [272438] = {c={{"c",3469,125,"Tarnished Undermine Real"}}},
    [272439] = {c={{"c",3469,125,"Tarnished Undermine Real"}}},
    [272440] = {c={{"c",3469,125,"Tarnished Undermine Real"}}},
}

BT.Sources = BT.Sources or {}
for id in pairs(BT.VENDOR_COSTS) do
    if not BT.Sources[id] then BT.Sources[id] = { t = "vendor", npc = 227853, d = "Pix Xizzix", map = 1434, b = "Stranglethorn Vale" } end
end

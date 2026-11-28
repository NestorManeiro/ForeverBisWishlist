local ADDON, BT = ...

------------------------------------------------------------------------
-- Catálogo del juego: todos los objetos equipables que trae el cliente.
-- GetItemInfoInstant lee la base de datos local (sin servidor), así que sirve para
-- cualquier objeto, incluidos los nuevos de Forever. Los nombres sí vienen del servidor:
-- se piden poco a poco mientras la ventana está abierta y el juego los guarda en su caché.
------------------------------------------------------------------------
local C = {}
BT.Catalog = C

local MAX_ID = 320000   -- los objetos de Forever rondan el 280000
local SCAN_STEP = 4000  -- IDs revisados por fotograma
local REQ_PER_TICK = 8  -- peticiones de nombre cada 0,1 s (~80/s)

local Instant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
local Info = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local NameOf = (C_Item and C_Item.GetItemNameByID) or function(id) return (Info(id)) end
local Request = C_Item and C_Item.RequestLoadItemDataByID

local RECIPE_CLASS = 9
-- Recetas que no crean equipo: cocina, primeros auxilios, encantamiento, pesca.
local RECIPE_SKIP = { [5] = true, [7] = true, [8] = true, [9] = true }

local ids = {}
local consumables = {}   -- objetos consumibles (clase 0): pociones, frascos, comida, aceites...
local recipes = {}       -- { id, sub } de los objetos de receta
local queue = {}         -- orden de carga de nombres: primero recetas, luego equipables
local lower = {}         -- id -> nombre en minúsculas, cuando ya se conoce
local cursor, nextReq = 1, 1
local scanned, started = false, false
local acc = 0
C.loading = false

local runner = CreateFrame("Frame")
runner:Hide()
runner:SetScript("OnUpdate", function(self, elapsed)
    if not scanned then
        local last = math.min(cursor + SCAN_STEP - 1, MAX_ID)
        for id = cursor, last do
            local _, _, _, loc, _, class, sub = Instant(id)
            if loc and BT.EQUIP[loc] then
                ids[#ids + 1] = id
            elseif class == 0 then
                consumables[#consumables + 1] = id
            elseif class == RECIPE_CLASS and sub and not RECIPE_SKIP[sub] then
                recipes[#recipes + 1] = { id = id, sub = sub }
            end
        end
        cursor = last + 1
        if cursor > MAX_ID then
            scanned = true
            for _, r in ipairs(recipes) do queue[#queue + 1] = r.id end
            for _, id in ipairs(ids) do queue[#queue + 1] = id end
            for _, id in ipairs(consumables) do queue[#queue + 1] = id end
            BT.Notify("items")
        end
        return
    end
    if not Request or not C.loading or nextReq > #queue then
        self:Hide()
        return
    end
    acc = acc + elapsed
    if acc < 0.1 then return end
    acc = 0
    local sent = 0
    while nextReq <= #queue and sent < REQ_PER_TICK do
        local id = queue[nextReq]
        nextReq = nextReq + 1
        if not NameOf(id) then
            pcall(Request, id)
            sent = sent + 1
        end
    end
end)

-- Recorre la base de datos (una vez por sesión); no pide nada al servidor.
function C.Scan()
    started = true
    runner:Show()
end

-- Además del recorrido, carga nombres mientras `loading` sea cierto (con la ventana abierta).
function C.Start()
    C.loading = true
    C.Scan()
end

function C.Stop()
    C.loading = false
end

function C.Busy()
    return started and (not scanned or (Request ~= nil and nextReq <= #queue))
end

function C.Progress()
    return scanned, #queue, math.min(nextReq - 1, #queue)
end

------------------------------------------------------------------------
-- Objetos fabricados: "Diseño: Cinturón de torio" fabrica "Cinturón de torio".
------------------------------------------------------------------------
local craftMap = {}      -- nombre en minúsculas -> profesión
local recipeDone = {}
local lastCraftUpdate = -10

local PROF_NAMES = { [1] = "Leatherworking", [2] = "Tailoring", [3] = "Engineering", [4] = "Blacksmithing",
    [6] = "Alchemy", [10] = "Jewelcrafting", [11] = "Inscription" }

local function ProfName(sub)
    local GetSub = (C_Item and C_Item.GetItemSubClassInfo) or GetItemSubClassInfo
    local n = GetSub and GetSub(RECIPE_CLASS, sub)
    return (type(n) == "string" and n ~= "") and n or PROF_NAMES[sub] or "Profession"
end

-- Añade al mapa las recetas cuyos nombres ya han llegado (como mucho una vez por segundo).
local function UpdateCraftMap()
    local now = GetTime()
    if now - lastCraftUpdate < 1 then return end
    lastCraftUpdate = now
    for _, r in ipairs(recipes) do
        if not recipeDone[r.id] then
            local name = NameOf(r.id)
            if name then
                recipeDone[r.id] = true
                local made = name:match("^[^:]+:%s*(.+)$") or name:match("^.-\239\188\154%s*(.+)$")
                if made then craftMap[strlower(made)] = ProfName(r.sub) end
            end
        end
    end
end

-- Profesión que fabrica este objeto, si se sabe por las recetas del juego.
function C.CraftedBy(id)
    if #recipes == 0 then return nil end
    UpdateCraftMap()
    local name = lower[id]
    if not name then
        local n = NameOf(id)
        if not n then return nil end
        name = strlower(n)
        lower[id] = name
    end
    return craftMap[name]
end

-- Busca por nombre; devuelve ids ordenados por nivel de objeto (los mejores primero).
-- Solo calidad poco común o mejor: lo gris y blanco no es BiS de nadie.
function C.Search(text, max, skip)
    local out = {}
    if not started then return out end
    for _, id in ipairs(ids) do
        if not (skip and skip[id]) then
            local n = lower[id]
            if not n then
                local name = NameOf(id)
                if name then
                    n = strlower(name)
                    lower[id] = n
                end
            end
            if n and n:find(text, 1, true) then
                local _, _, q, ilvl = Info(id)
                if not q or q >= 2 then
                    out[#out + 1] = { id = id, ilvl = ilvl or 0 }
                end
            end
        end
    end
    table.sort(out, function(a, b) return a.ilvl > b.ilvl end)
    local res = {}
    for i = 1, math.min(#out, max or 60) do res[i] = out[i].id end
    return res
end

-- Busca consumibles por nombre (los de más nivel primero). `subs` (opcional) limita a esas
-- subcategorías del juego; `first` va delante (p. ej. 6 = mejoras de objeto: arcanas, kits...).
function C.SearchConsumables(text, max, subs, first)
    local out = {}
    text = strlower(strtrim(text or ""))
    if #text < 2 then return out end
    for _, id in ipairs(consumables) do
        local n = lower[id]
        if not n then
            local name = NameOf(id)
            if name then
                n = strlower(name)
                lower[id] = n
            end
        end
        if n and n:find(text, 1, true) then
            local _, _, _, _, _, _, sub = Instant(id)
            if not subs or subs[sub or 0] then
                local _, _, _, ilvl = Info(id)
                out[#out + 1] = { id = id, ilvl = ilvl or 0, top = (first ~= nil and sub == first) }
            end
        end
    end
    table.sort(out, function(a, b)
        if a.top ~= b.top then return a.top end
        return a.ilvl > b.ilvl
    end)
    local res = {}
    for i = 1, math.min(#out, max or 40) do res[i] = out[i].id end
    return res
end

-- Tipo de ligado: 1 = al recogerlo, 2 = al equipar (se puede comprar en la subasta).
function C.Bind(id)
    return (select(14, Info(id)))
end

function C.IsBoE(id)
    return C.Bind(id) == 2
end

local NOTE_BOE = "Binds when equipped: also on the Auction House"
local NOTE_BOP = "Binds when picked up: you must craft it yourself"
C.NOTE_BOE, C.NOTE_BOP = NOTE_BOE, NOTE_BOP

-- Origen "Profesión" de un objeto fabricado, con la nota de ligado.
function C.CraftSource(id)
    local prof = C.CraftedBy(id)
    if not prof then return nil end
    local bind = C.Bind(id)
    return { t = "prof", d = prof, b = bind == 2 and NOTE_BOE or bind == 1 and NOTE_BOP or "" }
end

------------------------------------------------------------------------
-- Origen que da el propio juego: la colección de transfiguración del motor moderno sabe si una
-- apariencia sale de un jefe (y cuál), de una misión, de un vendedor, del mundo o de una profesión.
-- Si el cliente de Forever no la trae, todo esto devuelve nil y no molesta.
------------------------------------------------------------------------
local TYPE_BY_SOURCE = { [1] = "dungeon", [2] = "quest", [3] = "vendor", [4] = "world", [5] = "other", [6] = "prof" }
local gameCache = {}
local NO = {}

local function SourceTypeOf(sourceID)
    local TC = C_TransmogCollection
    for _, fn in ipairs({ "GetSourceInfo", "GetAppearanceSourceInfo" }) do
        if TC[fn] then
            local ok, info = pcall(TC[fn], sourceID)
            if ok and type(info) == "table" and info.sourceType then return info.sourceType end
        end
    end
end

function C.GameSource(id)
    local cached = gameCache[id]
    if cached then return cached ~= NO and cached or nil end
    local TC = C_TransmogCollection
    if not (TC and TC.GetItemInfo) then return nil end
    local ok, _, sourceID = pcall(TC.GetItemInfo, id)
    if not ok or not sourceID then
        -- sin datos del objeto todavía no se puede descartar: solo se recuerda el "no" si ya cargó
        if NameOf(id) then gameCache[id] = NO end
        return nil
    end
    local st = SourceTypeOf(sourceID)
    local t = TYPE_BY_SOURCE[st or 0]
    if not t then
        gameCache[id] = NO
        return nil
    end
    local src = { t = t, d = "", b = "" }
    if st == 5 then src.d = "Achievement" end
    if st == 4 and C.IsBoE(id) then src.b = NOTE_BOE end
    if st == 1 and TC.GetAppearanceSourceDrops then
        local okD, drops = pcall(TC.GetAppearanceSourceDrops, sourceID)
        local d = okD and type(drops) == "table" and drops[1]
        if d then
            src.d = d.instance or ""
            src.b = d.encounter or ""
            local kind = BT.Questie and BT.Questie.InstanceKind and BT.Questie.InstanceKind(src.d)
            if kind == "raid" then src.t = "raid" end
        end
    end
    gameCache[id] = src
    return src
end

-- Para "Comprobar Diario": ¿el juego da orígenes? Se prueba con lo que llevas puesto.
function C.GameSourceReport()
    local TC = C_TransmogCollection
    if not (TC and TC.GetItemInfo) then return "Game sources (transmog): |cffff6060NO|r (API not available)" end
    local tried, found, sample = 0, 0, nil
    for slot = 1, 18 do
        local id = GetInventoryItemID("player", slot)
        if id then
            tried = tried + 1
            gameCache[id] = nil
            local s = C.GameSource(id)
            if s then
                found = found + 1
                sample = sample or (BT.ItemInfo(id) or id) .. " = " .. BT.SourceText(s)
            end
        end
    end
    local yes = found > 0
    return "Game sources (transmog): " .. (yes and "|cff40ff40YES|r" or "|cffff6060NO|r")
        .. string.format(" (%d of %d equipped items)", found, tried) .. (sample and ("\n  Example: " .. sample) or "")
end

-- El recorrido de la base de datos se hace al poco de entrar, para que tooltips y progreso
-- sepan qué es fabricado aunque no uses el buscador.
local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", function() BT.After(10, C.Scan) end)

-- Texto corto del origen para la lista de resultados.
function C.SourceLabel(id)
    local src = BT.ResolveSource({ id = id })
    if src then return BT.SourceText(src) end
    return "Unknown source"
end

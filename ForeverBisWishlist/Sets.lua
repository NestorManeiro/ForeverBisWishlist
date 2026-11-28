local ADDON, BT = ...

------------------------------------------------------------------------
-- Sets
------------------------------------------------------------------------
function BT.Sets() return BT.char.sets end

function BT.ActiveSet()
    local c = BT.char
    return c.sets[c.active] or c.sets[1]
end

function BT.SetActive(i)
    if BT.char.sets[i] then
        BT.char.active = i
        BT.Notify("data")
    end
end

local function UniqueName(name)
    name = strtrim(name or "")
    if name == "" then name = "New set" end
    local base, n = name, 1
    local function taken(nm)
        for _, s in ipairs(BT.char.sets) do
            if s.name == nm then return true end
        end
        return false
    end
    while taken(name) do
        n = n + 1
        name = base .. " (" .. n .. ")"
    end
    return name
end

function BT.NewSet(name)
    table.insert(BT.char.sets, { name = UniqueName(name), slots = {} })
    BT.char.active = #BT.char.sets
    BT.Notify("data")
end

function BT.RenameSet(i, name)
    local set = BT.char.sets[i]
    if not set then return end
    name = strtrim(name or "")
    if name == "" or name == set.name then return end
    set.name = UniqueName(name)
    BT.Notify("data")
end

function BT.DuplicateSet(i)
    local set = BT.char.sets[i]
    if not set then return end
    local copy = { name = UniqueName(set.name .. " (copy)"), slots = {} }
    for slotId, list in pairs(set.slots) do
        local l = {}
        for _, e in ipairs(list) do
            local ne = { id = e.id, got = e.got }
            if e.src then ne.src = { t = e.src.t, d = e.src.d, b = e.src.b } end
            l[#l + 1] = ne
        end
        copy.slots[slotId] = l
    end
    table.insert(BT.char.sets, copy)
    BT.char.active = #BT.char.sets
    BT.Notify("data")
end

------------------------------------------------------------------------
-- Compartir un set como una línea de texto (para pasárselo a un amigo):
--   FBWSET1~Nombre del set~1:16693;3:16695,16700@t=dungeon@fdj=Scholomance;...
-- Ranura:objetos (el primero es el BiS). Cada objeto puede llevar su origen con IDs
-- (no depende del idioma); los nombres guardados van solo como respaldo.
------------------------------------------------------------------------
local SET_HEADER = "FBWSET1"
local SRC_KEYS = { "t", "inst", "boss", "q", "fdj", "fdjBoss", "area", "wing", "map", "npc", "skill", "d", "b" }

local function Safe(v)
    return (tostring(v):gsub("[~;,@=:|\r\n]", " "))
end

function BT.ExportSet(i)
    local set = BT.char.sets[i]
    if not set then return nil end
    local parts = {}
    for _, s in ipairs(BT.SLOTS) do
        local list = set.slots[s.id]
        if list and #list > 0 then
            local items = {}
            for _, e in ipairs(list) do
                local tok = tostring(e.id)
                if e.src then
                    for _, k in ipairs(SRC_KEYS) do
                        local v = e.src[k]
                        if v ~= nil and v ~= "" then tok = tok .. "@" .. k .. "=" .. Safe(v) end
                    end
                end
                items[#items + 1] = tok
            end
            parts[#parts + 1] = s.id .. ":" .. table.concat(items, ",")
        end
    end
    return SET_HEADER .. "~" .. Safe(set.name) .. "~" .. table.concat(parts, ";")
end

-- Crea un set nuevo con lo importado. Devuelve (nombre, objetos) o nil + motivo.
function BT.ImportSet(text)
    text = strtrim(tostring(text or ""))
    local name, body = text:match(SET_HEADER .. "~([^~]*)~(.*)$")
    if not name then return nil, "This is not a Forever BiS Wishlist set (it should start with " .. SET_HEADER .. ")." end
    local set = { name = UniqueName(name ~= "" and name or "Imported set"), slots = {} }
    local count = 0
    for slotStr, itemsStr in body:gmatch("(%d+):([^;]+)") do
        local slotId = tonumber(slotStr)
        if BT.SLOT[slotId] then
            local list = {}
            for tok in itemsStr:gmatch("[^,]+") do
                local id = tonumber(tok:match("^(%d+)"))
                if id and #list < BT.MAX_PER_SLOT then
                    local e = { id = id }
                    for k, v in tok:gmatch("@(%w+)=([^@]*)") do
                        e.src = e.src or {}
                        e.src[k] = tonumber(v) or v
                    end
                    if e.src and not e.src.t then e.src = nil end
                    list[#list + 1] = e
                    BT.ItemInfo(id)
                    count = count + 1
                end
            end
            if #list > 0 then set.slots[slotId] = list end
        end
    end
    if count == 0 then return nil, "No items found in that text." end
    table.insert(BT.char.sets, set)
    BT.char.active = #BT.char.sets
    BT.Notify("data")
    return set.name, count
end

function BT.DeleteSet(i)
    local sets = BT.char.sets
    if #sets <= 1 or not sets[i] then return false end
    table.remove(sets, i)
    if BT.char.active > #sets then BT.char.active = #sets end
    BT.Notify("data")
    return true
end

------------------------------------------------------------------------
-- Objetos dentro de una ranura (el primero es el BiS, el resto alternativas)
------------------------------------------------------------------------
-- Acepta un enlace, un número, "item:123" o una URL de Wowhead.
function BT.ParseItem(text)
    if not text then return nil end
    text = strtrim(text)
    if text == "" then return nil end
    local id = text:match("item:(%d+)") or text:match("item=(%d+)") or text:match("^(%d+)$")
    return id and tonumber(id) or nil
end

function BT.SlotAccepts(slotId, itemID)
    local equipLoc = BT.InstantEquipLoc(itemID)
    if not equipLoc or equipLoc == "" then return true end -- sin datos: no molestamos
    local ok = BT.EQUIP[equipLoc]
    if not ok then return false end
    for _, s in ipairs(ok) do
        if s == slotId then return true end
    end
    return false
end

function BT.AddItem(slotId, itemID, setIdx, src)
    local set = setIdx and BT.char.sets[setIdx] or BT.ActiveSet()
    if not BT.SLOT[slotId] then return false, "Invalid slot." end
    if not itemID then return false, "Unknown item." end
    local list = set.slots[slotId]
    if not list then
        list = {}
        set.slots[slotId] = list
    end
    if #list >= BT.MAX_PER_SLOT then
        return false, "That slot already has the maximum number of items (" .. BT.MAX_PER_SLOT .. ")."
    end
    for _, e in ipairs(list) do
        if e.id == itemID then return false, "That item is already in that slot." end
    end
    local entry = { id = itemID }
    if src then entry.src = { t = src.t, d = src.d, b = src.b } end
    table.insert(list, entry)
    BT.ItemInfo(itemID) -- pide los datos a la caché del juego
    local warn
    if not BT.SlotAccepts(slotId, itemID) then
        warn = "Warning: that item doesn't seem to fit in " .. BT.SLOT[slotId].name .. "."
    end
    BT.Notify("data")
    return true, warn
end

function BT.RemoveItem(slotId, index)
    local list = BT.ActiveSet().slots[slotId]
    if list and list[index] then
        table.remove(list, index)
        BT.Notify("data")
    end
end

function BT.MoveItem(slotId, index, delta)
    local list = BT.ActiveSet().slots[slotId]
    local to = index + delta
    if not list or not list[index] or not list[to] then return end
    list[index], list[to] = list[to], list[index]
    BT.Notify("data")
end

function BT.ImportEquipped()
    local set = BT.ActiveSet()
    local added = 0
    for _, s in ipairs(BT.SLOTS) do
        local list = set.slots[s.id]
        if not list or #list == 0 then
            local id = GetInventoryItemID("player", s.id)
            if id then
                set.slots[s.id] = { { id = id } }
                BT.ItemInfo(id)
                added = added + 1
            end
        end
    end
    if added > 0 then BT.Notify("data") end
    return added
end

-- Importa muchos objetos a la vez: enlaces de objeto, URLs de Wowhead o IDs sueltos.
-- Cada uno va a su ranura (el primer hueco libre). Devuelve añadidos, repetidos, no reconocidos.
function BT.ImportList(text)
    local ids, seen = {}, {}
    local function push(n)
        n = tonumber(n)
        if n and n > 0 and not seen[n] then
            seen[n] = true
            ids[#ids + 1] = n
        end
    end
    local rest = tostring(text or "")
    -- fuera los códigos de color (|cffa335ee … |r): sus dígitos no son IDs
    rest = rest:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[^:]*:", ""):gsub("|r", "")
    rest = rest:gsub("|Hitem:(%d+)[^|]*|h.-|h", function(n) push(n) return " " end)
    rest = rest:gsub("https?://%S+", function(u)
        local n = u:match("item=(%d+)")
        if n then push(n) end
        return " "
    end)
    rest = rest:gsub("item[:=](%d+)", function(n) push(n) return " " end)
    for n in rest:gmatch("%f[%d]%d+%f[%D]") do
        if #n >= 3 then push(n) end
    end

    local J = BT.Journal
    local added, dup, skipped = 0, 0, 0
    for _, id in ipairs(ids) do
        if J.InActiveSet(id) then
            dup = dup + 1
        else
            local slot = J.SlotFor(id, nil)
            if slot and BT.AddItem(slot, id) then
                added = added + 1
            else
                skipped = skipped + 1
            end
        end
    end
    return added, dup, skipped
end

------------------------------------------------------------------------
-- Búsqueda: ¿este objeto está en alguno de mis sets?
------------------------------------------------------------------------
-- Índice id -> apariciones, rehecho solo cuando cambian los sets (lo consultan tooltips y botín).
local index
local NONE = {}
BT.Listen(function(kind) if kind == "data" then index = nil end end)

local function BuildIndex()
    index = {}
    local sets = BT.char.sets
    local order = { BT.char.active }
    for i = 1, #sets do
        if i ~= BT.char.active then order[#order + 1] = i end
    end
    for _, si in ipairs(order) do
        local set = sets[si]
        if set then
            for _, s in ipairs(BT.SLOTS) do
                local list = set.slots[s.id]
                if list then
                    for rank, e in ipairs(list) do
                        local hits = index[e.id]
                        if not hits then
                            hits = {}
                            index[e.id] = hits
                        end
                        hits[#hits + 1] = { set = set, setIndex = si, slot = s.id, rank = rank, entry = e }
                    end
                end
            end
        end
    end
end

-- No modificar la tabla devuelta: es la del índice.
function BT.FindItem(id)
    if not BT.char then return NONE end
    if not index then BuildIndex() end
    return index[id] or NONE
end

------------------------------------------------------------------------
-- Origen: lo apuntado a mano > lo aprendido en el juego > Data/Sources.lua
------------------------------------------------------------------------
local AH = { t = "ah", d = "", b = "" }
local AH_BOE = { t = "ah", d = "", b = "Binds when equipped" }

function BT.ResolveSource(entry)
    -- lo guardado lleva IDs: se convierte a nombres en el idioma actual al mostrarlo
    if entry.src then return BT.Journal.Localize(entry.src) end
    local l = BT.db.learned[entry.id]
    if l then return BT.Journal.Localize(l) end
    local s = BT.Sources and BT.Sources[entry.id]
    if s then return s end
    local Cat = BT.Catalog
    -- El juego dice el tipo (y en botín de jefe, jefe y mazmorra); QuestieDB, el detalle
    -- (qué bicho, qué vendedor, qué misión); la receta, qué profesión.
    local game = Cat and Cat.GameSource(entry.id)
    if game and game.d ~= "" then return game end
    local craft = Cat and Cat.CraftSource(entry.id)
    if craft then return craft end
    local qs = BT.Questie and BT.Questie.Source(entry.id)
    if qs then return qs end
    if game then return game end
    if BT.db.ahSeen and BT.db.ahSeen[entry.id] then return AH end
    if BT.Catalog and BT.Catalog.IsBoE(entry.id) then return AH_BOE end
    return nil
end


------------------------------------------------------------------------
-- Progreso del set activo
------------------------------------------------------------------------
function BT.Counts()
    local set = BT.ActiveSet()
    local total, have = 0, 0
    for _, s in ipairs(BT.SLOTS) do
        local list = set.slots[s.id]
        if list and list[1] then
            total = total + 1
            if BT.OwnedWhere(list[1]) then have = have + 1 end
        end
    end
    return have, total
end

function BT.BuildProgress(includeAlts)
    local set = BT.ActiveSet()
    local res = { total = 0, have = 0, groups = {}, owned = {} }
    local byKey = {}

    local function group(key)
        local g = byKey[key]
        if not g then
            g = { key = key, count = 0, places = {}, placeIdx = {} }
            byKey[key] = g
        end
        return g
    end

    for _, s in ipairs(BT.SLOTS) do
        local list = set.slots[s.id]
        if list then
            for rank, e in ipairs(list) do
                local isBis = rank == 1
                local where = BT.OwnedWhere(e)
                if isBis then
                    res.total = res.total + 1
                    if where then res.have = res.have + 1 end
                end
                if isBis or includeAlts then
                    local rec = { id = e.id, slot = s.id, rank = rank, entry = e }
                    if where then
                        rec.where = where
                        res.owned[#res.owned + 1] = rec
                    else
                        local src = BT.ResolveSource(e)
                        local b = src and src.b
                        local d = src and src.d
                        rec.boss = (b and b ~= "") and b or nil
                        local key = src and src.t or "none"
                        if key ~= "none" and not BT.SOURCE_INDEX[key] then key = "other" end
                        local g = group(key)
                        g.count = g.count + 1
                        local pname = (d and d ~= "") and d or nil
                        local pk = pname or "\0"
                        local p = g.placeIdx[pk]
                        if not p then
                            p = { name = pname, items = {} }
                            g.placeIdx[pk] = p
                            g.places[#g.places + 1] = p
                        end
                        p.items[#p.items + 1] = rec
                    end
                end
            end
        end
    end

    for _, t in ipairs(BT.SOURCE_TYPES) do
        local g = byKey[t.key]
        if g then
            table.sort(g.places, function(a, b)
                if a.name and b.name then return a.name < b.name end
                return a.name ~= nil and b.name == nil
            end)
            res.groups[#res.groups + 1] = g
        end
    end
    if byKey.none then res.groups[#res.groups + 1] = byKey.none end
    return res
end

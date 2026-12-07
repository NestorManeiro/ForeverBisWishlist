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

local function Copy(t)
    if type(t) ~= "table" then return t end
    local c = {}
    for k, v in pairs(t) do c[k] = Copy(v) end
    return c
end

function BT.DuplicateSet(i)
    local set = BT.char.sets[i]
    if not set then return end
    local copy = Copy(set)
    copy.name = UniqueName(set.name .. " (copy)")
    table.insert(BT.char.sets, copy)
    BT.char.active = #BT.char.sets
    BT.Notify("data")
end

------------------------------------------------------------------------
-- Encantamientos por ranura: hasta 3 en orden (el primero es el BiS), por set.
--   set.enchants[slotId] = { spellID, spellID, -itemID, ... }   set.enchApplied[slotId] = true
-- Un número negativo es un OBJETO que encanta (arcanas, libras, kits de armadura...): así cabeza,
-- piernas y hombros, que no tienen recetas de Encantamiento, también se pueden apuntar.
------------------------------------------------------------------------
BT.MAX_ENCHANTS = 3

local enchantBySpell
function BT.EnchantInfo(spell)
    if not enchantBySpell then
        enchantBySpell = {}
        for _, e in ipairs(BT.ENCHANTS or {}) do enchantBySpell[e.spell] = e end
    end
    return enchantBySpell[spell]
end

-- Precio de un objeto según Auctionator (si está instalado); nil si no hay dato.
local function AuctionAPI()
    local api = Auctionator and Auctionator.API and Auctionator.API.v1
    return api and api.GetAuctionPriceByItemID and api
end

function BT.HasAuctionator() return AuctionAPI() ~= nil end

function BT.AuctionPrice(id)
    local api = AuctionAPI()
    if not api then return nil end
    local ok, price = pcall(api.GetAuctionPriceByItemID, "ForeverBisWishlist", id)
    return ok and type(price) == "number" and price > 0 and price or nil
end

-- Coste de un encantamiento: suma de sus materiales, o el precio del objeto si es un objeto que encanta.
-- Devuelve cobre y cuántos materiales no tienen precio (en ese caso el total es parcial).
function BT.EnchantCost(spell)
    if not AuctionAPI() then return nil end
    if spell < 0 then
        local p = BT.AuctionPrice(-spell)
        return p or 0, p and 0 or 1
    end
    local info = BT.EnchantInfo(spell)
    if not info or not info.reagents then return nil end
    local total, missing = 0, 0
    for _, r in ipairs(info.reagents) do
        local p = BT.AuctionPrice(r[1])
        if p then total = total + p * r[2] else missing = missing + 1 end
    end
    return total, missing
end

function BT.Money(copper)
    local g, s = math.floor(copper / 10000), math.floor(copper / 100) % 100
    if g > 0 then return g .. "g " .. s .. "s" end
    return s .. "s " .. (copper % 100) .. "c"
end

-- Nombre del encantamiento en el idioma del juego (por su hechizo); si no, el de los datos.
function BT.EnchantName(spell)
    if spell < 0 then
        local def = BT.ItemEnchantInfo(-spell)
        return (BT.ItemInfo(-spell)) or (def and def.name) or ("Item " .. -spell)
    end
    local n
    if C_Spell and C_Spell.GetSpellName then
        local ok, v = pcall(C_Spell.GetSpellName, spell)
        if ok then n = v end
    elseif GetSpellInfo then
        local ok, v = pcall(GetSpellInfo, spell)
        if ok then n = v end
    end
    if type(n) == "string" and n ~= "" then return n end
    local e = BT.EnchantInfo(spell)
    return e and e.name or ("Enchant " .. spell)
end

-- Encantamientos posibles para una ranura, los mejores primero.
function BT.EnchantsForSlot(slotId)
    local out = {}
    for _, e in ipairs(BT.ENCHANTS or {}) do
        for _, s in ipairs(e.slots) do
            if s == slotId then
                out[#out + 1] = e
                break
            end
        end
    end
    return out
end

-- Objetos que encantan esta pieza (Data/ItemEnchants.lua: arcanas, kits, miras, sellos de hombro...).
local itemEnchantByID
function BT.ItemEnchantsForSlot(slotId)
    local out = {}
    for _, e in ipairs(BT.ITEM_ENCHANTS or {}) do
        for _, s in ipairs(e.slots) do
            if s == slotId then
                out[#out + 1] = e
                break
            end
        end
    end
    return out
end

function BT.ItemEnchantInfo(item)
    if not itemEnchantByID then
        itemEnchantByID = {}
        for _, e in ipairs(BT.ITEM_ENCHANTS or {}) do itemEnchantByID[e.item] = e end
    end
    return itemEnchantByID[item]
end

function BT.SlotEnchants(slotId, set)
    set = set or BT.ActiveSet()
    return (set.enchants and set.enchants[slotId]) or {}
end

function BT.AddEnchant(slotId, spell)
    local set = BT.ActiveSet()
    set.enchants = set.enchants or {}
    local list = set.enchants[slotId] or {}
    for _, s in ipairs(list) do
        if s == spell then return false, "That enchant is already in the list." end
    end
    if #list >= BT.MAX_ENCHANTS then
        return false, "This slot already has " .. BT.MAX_ENCHANTS .. " enchants."
    end
    list[#list + 1] = spell
    set.enchants[slotId] = list
    BT.Notify("data")
    return true
end

function BT.RemoveEnchant(slotId, index)
    local set = BT.ActiveSet()
    local list = set.enchants and set.enchants[slotId]
    if list and list[index] then
        table.remove(list, index)
        if index == 1 and set.enchApplied then set.enchApplied[slotId] = nil end
        if #list == 0 then set.enchants[slotId] = nil end
        BT.Notify("data")
    end
end

function BT.MoveEnchant(slotId, index, delta)
    local list = BT.ActiveSet().enchants and BT.ActiveSet().enchants[slotId]
    local to = index + delta
    if not list or not list[index] or not list[to] then return end
    list[index], list[to] = list[to], list[index]
    -- cambia el BiS: el "aplicado" era del anterior
    local set = BT.ActiveSet()
    if (index == 1 or to == 1) and set.enchApplied then set.enchApplied[slotId] = nil end
    BT.Notify("data")
end

-- "Ya lo llevo puesto": se marca a mano (el juego no permite comprobarlo con fiabilidad).
function BT.SetEnchantApplied(slotId, v)
    local set = BT.ActiveSet()
    set.enchApplied = set.enchApplied or {}
    set.enchApplied[slotId] = v and true or nil
    BT.Notify("data")
end

function BT.EnchantApplied(slotId, set)
    set = set or BT.ActiveSet()
    return set.enchApplied and set.enchApplied[slotId] or false
end

------------------------------------------------------------------------
-- Consumibles por set: lista de { id = itemID, qty = cuántos quieres llevar }.
------------------------------------------------------------------------
function BT.Consumables(set)
    set = set or BT.ActiveSet()
    set.consumables = set.consumables or {}
    return set.consumables
end

function BT.AddConsumable(id, qty)
    if not id then return false, "I don't recognise that item." end
    local _, _, _, _, _, class = BT.InstantInfo(id)
    if class and class ~= 0 then return false, "That is not a consumable." end
    local list = BT.Consumables()
    for _, c in ipairs(list) do
        if c.id == id then return false, "That consumable is already in the list." end
    end
    list[#list + 1] = { id = id, qty = qty or 1 }
    BT.ItemInfo(id)
    BT.Notify("data")
    return true
end

function BT.RemoveConsumable(index)
    local list = BT.Consumables()
    if list[index] then
        table.remove(list, index)
        BT.Notify("data")
    end
end

function BT.SetConsumableQty(index, qty)
    local c = BT.Consumables()[index]
    if c then
        c.qty = math.max(1, math.min(999, math.floor(tonumber(qty) or 1)))
        BT.Notify("data")
    end
end

-- Cuántos tienes (bolsas + banco).
function BT.OwnedCount(id)
    local fn = (C_Item and C_Item.GetItemCount) or GetItemCount
    if not fn then return 0 end
    local ok, n = pcall(fn, id, true)
    return ok and n or 0
end

------------------------------------------------------------------------
-- Compartir un set como una línea de texto (para pasárselo a un amigo):
--   FBWSET1~Nombre~1:16693;3:16695,16700@t=dungeon@fdj=Scholomance~E~16:20034,23799~C~13510*3,13452*10
-- Ranura:objetos (el primero es el BiS). Cada objeto puede llevar su origen con IDs
-- (no depende del idioma). Tras ~E~ van los encantamientos por ranura y tras ~C~ los consumibles.
------------------------------------------------------------------------
local SET_HEADER = "FBWSET1"
local SRC_KEYS = { "t", "inst", "boss", "q", "fdj", "fdjBoss", "area", "wing", "map", "npc", "skill", "d", "b" }

local function Safe(v)
    return (tostring(v):gsub("[~;,@=:|*\r\n]", " "))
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
    local out = SET_HEADER .. "~" .. Safe(set.name) .. "~" .. table.concat(parts, ";")
    local ench = {}
    for _, s in ipairs(BT.SLOTS) do
        local list = set.enchants and set.enchants[s.id]
        if list and #list > 0 then ench[#ench + 1] = s.id .. ":" .. table.concat(list, ",") end
    end
    if #ench > 0 then out = out .. "~E~" .. table.concat(ench, ";") end
    local cons = {}
    for _, c in ipairs(set.consumables or {}) do cons[#cons + 1] = c.id .. "*" .. (c.qty or 1) end
    if #cons > 0 then out = out .. "~C~" .. table.concat(cons, ",") end
    return out
end

-- Crea un set nuevo con lo importado. Devuelve (nombre, elementos) o nil + motivo.
function BT.ImportSet(text)
    text = strtrim(tostring(text or ""))
    local name, rest = text:match(SET_HEADER .. "~([^~]*)~(.*)$")
    if not name then return nil, "This is not a Forever BiS Wishlist set (it should start with " .. SET_HEADER .. ")." end
    local body = rest:match("^(.-)~[EC]~") or rest
    local enchStr = rest:match("~E~([^~]*)")
    local consStr = rest:match("~C~([^~]*)")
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
    for slotStr, spells in (enchStr or ""):gmatch("(%d+):([%-%d,]+)") do
        local slotId = tonumber(slotStr)
        if BT.SLOT[slotId] then
            local list = {}
            for sp in spells:gmatch("%-?%d+") do
                if #list < BT.MAX_ENCHANTS then list[#list + 1] = tonumber(sp) end
            end
            if #list > 0 then
                set.enchants = set.enchants or {}
                set.enchants[slotId] = list
                count = count + #list
            end
        end
    end
    for id, qty in (consStr or ""):gmatch("(%d+)%*(%d+)") do
        set.consumables = set.consumables or {}
        set.consumables[#set.consumables + 1] = { id = tonumber(id), qty = tonumber(qty) }
        count = count + 1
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
    if BT.char.active > i or BT.char.active > #sets then BT.char.active = BT.char.active - 1 end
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
    if src then entry.src = Copy(src) end -- con sus IDs, para mostrarlo en el idioma de cada uno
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

-- Pega en el chat del grupo (instancia, banda o grupo) los objetos de tu set que te faltan y caen en la
-- mazmorra o banda donde estás, como enlaces clicables en mensajes de menos de 255 caracteres.
function BT.ShareHere(auto)
    local iname, itype = GetInstanceInfo()
    if itype ~= "party" and itype ~= "raid" then
        if not auto then BT.Print("Enter a dungeon or raid to share your items from it.") end
        return
    end
    local channel = (IsInGroup and LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE)) and "INSTANCE_CHAT"
        or (IsInRaid and IsInRaid() and "RAID") or (IsInGroup and IsInGroup() and "PARTY") or nil
    if not channel then
        if not auto then BT.Print("Join a group to share your items from " .. iname .. ".") end
        return
    end
    local links, seen = {}, {}
    for _, s in ipairs(BT.SLOTS) do
        for _, e in ipairs(BT.ActiveSet().slots[s.id] or {}) do
            if not seen[e.id] and not BT.OwnedWhere(e) then
                local src = BT.ResolveSource(e)
                local d = src and (src.t == "dungeon" or src.t == "raid") and src.d or ""
                if d ~= "" and (d == iname or d:find(iname, 1, true) or iname:find(d, 1, true)) then
                    seen[e.id] = true
                    local _, link = BT.ItemInfo(e.id)
                    if link then links[#links + 1] = link end
                end
            end
        end
    end
    if #links == 0 then
        if not auto then BT.Print("None of the items you still need drop in " .. iname .. ".") end
        return
    end
    local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    local cur = "Forever BiS Wishlist: my BiS from " .. iname .. ":"
    for _, l in ipairs(links) do
        if #cur + #l + 1 > 240 then send(cur, channel); cur = l else cur = cur .. " " .. l end
    end
    send(cur, channel)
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

    -- Lo que cuesta comprar lo que te falta (precio de vendedor aprendido al abrirlo): por moneda, lo que
    -- necesitas y lo que tienes.
    local totals, order = {}, {}
    for _, g in ipairs(res.groups) do
        for _, p in ipairs(g.places) do
            for _, rec in ipairs(p.items) do
                local cost = BT.ItemCost(rec.id)
                if cost then
                    rec.cost = cost
                    for _, l in ipairs(BT.CostLines(cost)) do
                        local tt = totals[l.key]
                        if not tt then
                            tt = { label = l.label, need = 0, have = l.have, gold = l.gold }
                            totals[l.key] = tt
                            order[#order + 1] = tt
                        end
                        tt.need = tt.need + l.n
                    end
                end
            end
        end
    end
    res.totals = order
    return res
end

-- Precio de vendedor de un objeto: lo que has visto tú, o el incluido con el addon.
function BT.ItemCost(id)
    return (BT.db.costs and BT.db.costs[id]) or (BT.VENDOR_COSTS and BT.VENDOR_COSTS[id])
end

-- Partes de un precio de vendedor: { key, label, n, have, gold }. El oro va como "Gold".
function BT.CostLines(cost)
    local out = {}
    if cost.g and cost.g > 0 then
        out[#out + 1] = { key = "gold", label = "Gold", n = cost.g, have = GetMoney and GetMoney() or nil, gold = true }
    end
    for _, c in ipairs(cost.c or {}) do
        local kind, id, n, name = c[1], c[2], c[3], c[4]
        local label, have = name, nil
        if kind == "c" and C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo then
            local ok, info = pcall(C_CurrencyInfo.GetCurrencyInfo, id)
            if ok and type(info) == "table" then
                label = BT.Plain(info.name) or label
                have = BT.Plain(info.quantity)
            end
        elseif kind == "i" then
            label = BT.ItemInfo(id) or label
            have = BT.OwnedCount(id)
        end
        out[#out + 1] = { key = kind .. (id or name or "?"), label = label or "?", n = n, have = have }
    end
    return out
end

-- "250 Undermine Reals", "12g 40s + 3 Badge"
function BT.CostText(cost)
    local parts = {}
    for _, l in ipairs(BT.CostLines(cost)) do
        parts[#parts + 1] = l.gold and BT.Money(l.n) or (l.n .. " " .. l.label)
    end
    return table.concat(parts, " + ")
end

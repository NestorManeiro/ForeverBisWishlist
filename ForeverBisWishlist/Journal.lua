local ADDON, BT = ...

local J = {}
BT.Journal = J

------------------------------------------------------------------------
-- Fuentes del Diario:
--   1) El Diario de Mazmorras del juego (EJ_*), si el cliente lo trae.
--   2) ForeverDungeonJournal, si está instalado (se lee en vivo).
--   3) Lo aprendido jugando: botín de jefes y recompensas de misiones.
--
-- Lo aprendido se guarda por ID (mazmorra = instanceID, jefe = PNJ o encuentro, misión = questID,
-- zona = mapID) y el nombre se pide al juego al mostrarlo, en el idioma de cada jugador. El
-- nombre que se vio se guarda también, por si el juego no sabe dar el nombre de un ID.
------------------------------------------------------------------------
function J.HasEJ()
    return (EJ_GetInstanceByIndex and EJ_SelectInstance and EJ_GetNumLoot
        and EJ_GetLootInfoByIndex and EJ_GetEncounterInfoByIndex and EJ_SelectEncounter) and true or false
end

local function Store(name)
    BT.db[name] = BT.db[name] or {}
    return BT.db[name]
end
local function Insts() return Store("inst") end
local function Quests() return Store("quests") end

local OTHER = "other"          -- botín que no es de un jefe concreto
J.OTHER_LABEL = "Other drops"

local function Equippable(id)
    local loc = BT.InstantEquipLoc(id)
    return loc ~= nil and BT.EQUIP[loc] ~= nil
end

function J.NpcFromGUID(guid)
    guid = BT.Plain(guid)
    if type(guid) ~= "string" then return nil end
    local kind, _, _, _, _, npc = strsplit("-", guid)
    if kind == "Creature" or kind == "Vehicle" then return tonumber(npc) end
end

function J.PlayerMap()
    if C_Map and C_Map.GetBestMapForUnit then
        local ok, m = pcall(C_Map.GetBestMapForUnit, "player")
        if ok then return m end
    end
end

------------------------------------------------------------------------
-- Nombres en el idioma actual (con el nombre guardado como respaldo)
------------------------------------------------------------------------
local function QuestieName(entity, id)
    return BT.Questie and BT.Questie.Name and BT.Questie.Name(entity, id)
end

local function Ok(v) return type(v) == "string" and v ~= "" end

function J.InstName(key, stored)
    if type(key) == "number" and GetRealZoneText then
        local ok, n = pcall(GetRealZoneText, key)
        if ok and Ok(n) then return n end
    end
    return stored or (type(key) == "string" and key:match("^n:(.+)")) or "?"
end

function J.BossName(key, stored)
    if key == OTHER then return J.OTHER_LABEL end
    local npc = type(key) == "string" and tonumber(key:match("^n(%d+)$"))
    if npc then
        local n = QuestieName("Npc", npc)
        if Ok(n) then return n end
    end
    return stored or (type(key) == "string" and key:match("^s:(.+)")) or "?"
end

function J.QuestName(key, stored)
    if type(key) == "number" then
        local QL = C_QuestLog
        if QL and QL.GetTitleForQuestID then
            local ok, n = pcall(QL.GetTitleForQuestID, key)
            if ok and Ok(n) then return n end
        end
        local n = QuestieName("Quest", key)
        if Ok(n) then return n end
    end
    return stored or (type(key) == "string" and key:match("^n:(.+)")) or "?"
end

-- Nombre de una zona por su areaID (C_Map), en el idioma del jugador.
function J.AreaName(area, stored, wing)
    local n
    if type(area) == "number" and C_Map and C_Map.GetAreaInfo then
        local ok, v = pcall(C_Map.GetAreaInfo, area)
        if ok and Ok(v) then n = v end
    end
    n = n or stored or "?"
    if wing and not n:find(wing, 1, true) then n = n .. " - " .. wing end
    return n
end

function J.MapName(map, stored)
    if type(map) == "number" and C_Map and C_Map.GetMapInfo then
        local ok, info = pcall(C_Map.GetMapInfo, map)
        if ok and info and Ok(info.name) then return info.name end
    end
    return stored or ""
end

function J.NpcName(npc, stored)
    local n = npc and QuestieName("Npc", npc)
    return Ok(n) and n or stored or ""
end

local function ProfName(skill, stored)
    local T = C_TradeSkillUI
    if skill and T and T.GetProfessionInfoBySkillLineID then
        local ok, info = pcall(T.GetProfessionInfoBySkillLineID, skill)
        if ok and info and Ok(info.professionName) then return info.professionName end
    end
    return stored or ""
end

------------------------------------------------------------------------
-- ForeverDungeonJournal (de Exehn), si está instalado: se lee en vivo, no se copia nada.
-- No es una API pública: todo va protegido para que un cambio suyo no rompa este addon.
------------------------------------------------------------------------
local function FDJ()
    local ns = _G.ForeverDungeonJournal_NS
    if type(ns) == "table" and type(ns.DB) == "table" then return ns end
end
J.FDJ = FDJ

local function FDJText(fn, fallback, ...)
    local ns = FDJ()
    if ns and type(ns[fn]) == "function" then
        local ok, v = pcall(ns[fn], ...)
        if ok and Ok(v) then return v end
    end
    return fallback
end

-- Origen con IDs -> { t, d, b } con nombres en el idioma actual. Si no lleva IDs, se devuelve tal cual.
local locCache = setmetatable({}, { __mode = "k" })

function J.Localize(src)
    if not src then return nil end
    if not (src.inst or src.boss or src.q or src.map or src.npc or src.fdj or src.skill or src.area) then return src end
    local c = locCache[src]
    if c and GetTime() - c.at < 5 then return c.res end
    local t, d, b = src.t, src.d or "", src.b or ""
    local fdjName = src.fdj and FDJText("LocalizeDungeonName", nil, src.fdj)
    if src.area then fdjName = J.AreaName(src.area, src.wing and src.d or fdjName or d, src.wing) end
    if t == "dungeon" or t == "raid" then
        d = (src.area and fdjName) or (src.inst and J.InstName(src.inst, fdjName or d)) or fdjName or d
        if src.boss then
            b = J.BossName(src.boss, b)
        elseif src.fdjBoss then
            b = FDJText("LocalizeBossName", b, src.fdjBoss)
        end
    elseif t == "quest" then
        if src.q then d = J.QuestName(src.q, d) end
        if src.map then
            b = J.MapName(src.map, b)
        elseif src.area and fdjName then
            b = fdjName
        elseif src.inst then
            b = J.InstName(src.inst, fdjName or b)
        elseif fdjName then
            b = fdjName
        end
    elseif t == "vendor" then
        if src.npc then d = J.NpcName(src.npc, d) end
        if src.map then b = J.MapName(src.map, b) end
    elseif t == "world" then
        if src.map then d = J.MapName(src.map, d) end
        if src.npc then b = J.NpcName(src.npc, b) end
    elseif t == "prof" then
        d = ProfName(src.skill, d)
    end
    local res = { t = t, d = d, b = b }
    locCache[src] = { res = res, at = GetTime() }
    return res
end

------------------------------------------------------------------------
-- Aprender
------------------------------------------------------------------------
-- Guarda el origen general de un objeto (lo usan el tooltip y el progreso). Manda el primero que
-- se vio; solo se completa el jefe si antes no se sabía.
function J.Learn(id, src)
    local l = BT.db.learned[id]
    if not l then
        BT.db.learned[id] = src
    elseif not l.boss and src.boss and l.t == src.t and l.inst and l.inst == src.inst then
        l.boss, l.b = src.boss, src.b
    end
end

-- boss = { key = "n<npcID>" | "e<encounterID>" | "s:<nombre>", name = "..." } o nil (botín suelto)
function J.RecordLoot(instKey, instName, isRaid, boss, id)
    if not BT.db or not instKey or not Equippable(id) then return end
    local all = Insts()
    local inst = all[instKey]
    if not inst then
        inst = { raid = isRaid and true or false, name = instName, bosses = {} }
        all[instKey] = inst
    end
    if Ok(instName) then inst.name = instName end
    local bk = boss and boss.key or OTHER
    local b = inst.bosses[bk]
    if not b then
        b = { name = boss and boss.name, items = {} }
        inst.bosses[bk] = b
    end
    if boss and Ok(boss.name) then b.name = boss.name end
    if not b.items[id] then J.InvalidateSearch() end
    b.items[id] = true
    J.Learn(id, {
        t = isRaid and "raid" or "dungeon", inst = instKey, d = instName or "",
        boss = boss and bk or nil, b = boss and boss.name or "",
    })
end

function J.RecordQuest(questKey, title, map, zone, id)
    if not BT.db or not questKey or not Equippable(id) then return end
    local all = Quests()
    local q = all[questKey]
    if not q then
        q = { name = title, map = map, zone = zone, items = {} }
        all[questKey] = q
    end
    if Ok(title) then q.name = title end
    if not q.items[id] then J.InvalidateSearch() end
    q.items[id] = true
    J.Learn(id, { t = "quest", q = questKey, d = title or "", map = map, b = zone or "" })
end

-- Datos de versiones anteriores (guardados por nombre) -> nuevo formato con claves.
local function Migrate()
    local db = BT.db
    if db.catalog then
        for name, c in pairs(db.catalog) do
            for bname, items in pairs(c.bosses or {}) do
                local boss = (bname ~= "Otros" and bname ~= "Other drops") and { key = "s:" .. bname, name = bname } or nil
                for id in pairs(items) do J.RecordLoot("n:" .. name, name, c.raid, boss, id) end
            end
        end
        db.catalog = nil
    end
    if db.questCat then
        for title, q in pairs(db.questCat) do
            for id in pairs(q.items or {}) do J.RecordQuest("n:" .. title, title, nil, q.zone, id) end
        end
        db.questCat = nil
    end
end
J.Migrate = Migrate

------------------------------------------------------------------------
-- Lectura del Diario del juego
------------------------------------------------------------------------
local ejCache

local function EJInstances()
    if ejCache then return ejCache end
    ejCache = {}
    if not J.HasEJ() then return ejCache end
    local seen = {}
    local tiers = (EJ_GetNumTiers and EJ_GetNumTiers()) or 1
    for tier = 1, tiers do
        if EJ_SelectTier then pcall(EJ_SelectTier, tier) end
        for _, raid in ipairs({ false, true }) do
            for i = 1, 200 do
                local ok, id, name = pcall(EJ_GetInstanceByIndex, i, raid)
                if not ok or not id then break end
                local key = (raid and "R:" or "D:") .. tostring(name)
                if not seen[key] then
                    seen[key] = true
                    ejCache[#ejCache + 1] = { name = name, raid = raid, ejID = id, kind = raid and "raid" or "dungeon" }
                end
            end
        end
    end
    return ejCache
end

function J.ResetCache() ejCache = nil end

-- Algunos clientes traen el Diario como addon de Blizzard "bajo demanda": se intenta cargarlo.
function J.TryLoad()
    local loadFn = (C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn
    if not loadFn then return end
    for _, name in ipairs({ "Blizzard_EncounterJournal", "Blizzard_AdventureGuide" }) do
        pcall(loadFn, name)
    end
    J.ResetCache()
end

-- Informe de qué hay en el cliente relacionado con el Diario de Mazmorras.
function J.Detect()
    J.TryLoad()
    local isLoaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
    local lines = {}
    lines[#lines + 1] = "Game Dungeon Journal (EJ_*): " .. (J.HasEJ() and "|cff40ff40YES|r" or "|cffff6060NO|r")
    for _, name in ipairs({ "Blizzard_EncounterJournal", "Blizzard_AdventureGuide" }) do
        local ok, loaded = false, false
        if isLoaded then ok, loaded = pcall(isLoaded, name) end
        lines[#lines + 1] = name .. ": " .. ((ok and loaded) and "loaded" or "not available")
    end
    local found = {}
    for k in pairs(_G) do
        if type(k) == "string" and (k:find("^EJ_") or k:find("^C_EncounterJournal")
            or k:find("^C_AdventureGuide") or k:find("^C_AdventureJournal")) then
            found[#found + 1] = k
        end
    end
    table.sort(found)
    if #found > 0 then
        local show = {}
        for i = 1, math.min(#found, 4) do show[#show + 1] = found[i] end
        lines[#lines + 1] = "Related functions: " .. #found .. " (" .. table.concat(show, ", ") .. (#found > 4 and ", ..." or "") .. ")"
    else
        lines[#lines + 1] = "Related functions: none"
    end
    return table.concat(lines, "\n")
end

local function FDJInstances()
    local out = {}
    local ns = FDJ()
    if not ns then return out end
    for key, d in pairs(ns.DB) do
        -- fuera las páginas que no son mazmorras (cadenas de misiones como el Cozy Sleeping Bag)
        local hasLoot = false
        if type(d) == "table" and not d.questChainPage and type(d.bosses) == "table" then
            for _, b in ipairs(d.bosses) do
                if type(b) == "table" and type(b.loot) == "table" and #b.loot > 0 then
                    hasLoot = true
                    break
                end
            end
        end
        if hasLoot then
            out[#out + 1] = { name = FDJText("LocalizeDungeonName", key, key), fdjKey = key }
        end
    end
    return out
end

local function SortByName(list)
    table.sort(list, function(a, b) return (a.name or "") < (b.name or "") end)
    return list
end

-- Mazmorras incluidas en el addon (Data/Instances.lua, generado desde NorgannonDB).
local function BundledName(def)
    return J.AreaName(def.area, def.name, def.wing)
end

-- PNJ (jefe) -> mazmorra incluida, para unir otras fuentes por ID y no por nombre.
local bundledByNpc
local function BundledByNpc()
    if bundledByNpc then return bundledByNpc end
    bundledByNpc = {}
    for _, def in ipairs(BT.INSTANCES or {}) do
        for _, b in ipairs(def.bosses) do
            if b.npc then bundledByNpc[b.npc] = def end
        end
    end
    return bundledByNpc
end

-- Nivel 1: mazmorras, bandas y misiones. Base incluida + Diario del juego + ForeverDungeonJournal
-- + lo aprendido; se unen por los ID de PNJ de sus jefes y, si no, por el nombre.
function J.Instances()
    local out = { dungeon = {}, raid = {}, quests = nil }
    local byName, byDef = {}, {}
    local function add(inst)
        table.insert(out[inst.kind], inst)
        byName[inst.kind .. ":" .. inst.name] = inst
        return inst
    end
    for _, def in ipairs(BT.INSTANCES or {}) do
        local kind = def.raid and "raid" or "dungeon"
        byDef[def] = add({ name = BundledName(def), raid = def.raid and true or false, kind = kind, def = def })
    end
    for _, e in ipairs(EJInstances()) do
        if not byName[e.kind .. ":" .. e.name] then
            add({ name = e.name, raid = e.raid, ejID = e.ejID, kind = e.kind })
        else
            byName[e.kind .. ":" .. e.name].ejID = e.ejID
        end
    end
    local npcMap = BundledByNpc()
    for _, e in ipairs(FDJInstances()) do
        local inst
        local d = FDJ().DB[e.fdjKey]
        for _, b in ipairs(d.bosses or {}) do
            local def = type(b) == "table" and b.npcID and npcMap[b.npcID]
            if def then inst = byDef[def] break end
        end
        inst = inst or byName["dungeon:" .. e.name] or add({ name = e.name, raid = false, kind = "dungeon" })
        inst.fdjKey = e.fdjKey
    end
    for key, c in pairs(Insts()) do
        local kind = c.raid and "raid" or "dungeon"
        local inst
        for bk in pairs(c.bosses) do
            local npc = tonumber(tostring(bk):match("^n(%d+)$"))
            local def = npc and npcMap[npc]
            if def then inst = byDef[def] break end
        end
        local name = J.InstName(key, c.name)
        inst = inst or byName[kind .. ":" .. name] or add({ name = name, raid = c.raid, kind = kind })
        inst.learnedKey = key
        inst.learned = true
    end
    SortByName(out.dungeon)
    SortByName(out.raid)
    local nq = 0
    for _ in pairs(Quests()) do nq = nq + 1 end
    if nq > 0 then out.quests = { name = "Quests", kind = "quests", count = nq } end
    return out
end

-- Nivel 2: jefes de una mazmorra / banda (se unen por ID de PNJ), o las misiones aprendidas.
function J.Bosses(inst)
    local list, byNpc, byName = {}, {}, {}
    if inst.kind == "quests" then
        for key, q in pairs(Quests()) do
            list[#list + 1] = { name = J.QuestName(key, q.name), zone = J.MapName(q.map, q.zone), questKey = key, isQuest = true }
        end
        return SortByName(list)
    end
    local function push(b)
        list[#list + 1] = b
        byName[b.name] = b
        if b.npc then byNpc[b.npc] = b end
        return b
    end
    local function find(npc, name)
        return (npc and byNpc[npc]) or (name and byName[name])
    end
    if inst.def then
        for _, b in ipairs(inst.def.bosses) do
            push({ name = b.npc and J.NpcName(b.npc, b.name) or b.name, npc = b.npc, bundled = b })
        end
    end
    if inst.ejID and J.HasEJ() then
        pcall(EJ_SelectInstance, inst.ejID)
        for i = 1, 60 do
            local ok, name, _, encID = pcall(EJ_GetEncounterInfoByIndex, i)
            if not ok or not name then break end
            local b = find(nil, name) or push({ name = name })
            b.encID = encID
        end
    end
    local d = inst.fdjKey and FDJ() and FDJ().DB[inst.fdjKey]
    if d then
        for _, fb in ipairs(d.bosses or {}) do
            if type(fb) == "table" and fb.name and type(fb.loot) == "table" then
                local name = FDJText("LocalizeBossName", fb.name, fb.name)
                local b = find(tonumber(fb.npcID), name) or push({ name = name, npc = tonumber(fb.npcID) })
                b.fdj = fb
            end
        end
    end
    local c = inst.learnedKey and Insts()[inst.learnedKey]
    if c then
        local extra = {}
        for bk, lb in pairs(c.bosses) do
            local npc = tonumber(tostring(bk):match("^n(%d+)$"))
            local name = J.BossName(bk, lb.name)
            local b = find(npc, name)
            if b then
                b.learnedKey = bk
            else
                extra[#extra + 1] = { name = name, npc = npc, learnedKey = bk }
            end
        end
        SortByName(extra)
        for _, b in ipairs(extra) do list[#list + 1] = b end
    end
    -- misiones de la mazmorra y botín de bichos normales
    local hasQuests = (inst.def and inst.def.quests) or (d and type(d.quests) == "table" and #d.quests > 0)
    if hasQuests then
        list[#list + 1] = { name = "Dungeon quests", questList = true, fdjQuests = d and d.quests }
    end
    if inst.def and inst.def.trash then
        list[#list + 1] = { name = J.OTHER_LABEL, trash = inst.def.trash }
    end
    return list
end

local function EJLoot(inst, boss, add)
    if not (inst.ejID and boss.encID and J.HasEJ()) then return end
    pcall(EJ_SelectInstance, inst.ejID)
    pcall(EJ_SelectEncounter, boss.encID)
    if EJ_ResetLootFilter then pcall(EJ_ResetLootFilter) end
    local n = EJ_GetNumLoot() or 0
    for i = 1, n do
        local ok, a, _, _, _, e5 = pcall(EJ_GetLootInfoByIndex, i)
        if ok then
            local id
            if type(a) == "table" then
                id = a.itemID
            else
                id = e5 -- name, icon, slot, armorType, itemID, ...
            end
            if id then add(id) end
        end
    end
end

-- Nivel 3: objetos de un jefe (o de las misiones). Suma todas las fuentes, solo lo equipable.
function J.Items(inst, boss)
    local ids, seen = {}, {}
    local function add(id)
        if id and not seen[id] and Equippable(id) then
            seen[id] = true
            ids[#ids + 1] = id
        end
    end
    if inst.kind == "quests" then
        local q = Quests()[boss.questKey]
        if q then for id in pairs(q.items) do add(id) end end
    elseif boss.questList then
        boss.questOf, boss.questIdOf = {}, {}
        boss.altName, boss.altQ = {}, {}
        for _, q in ipairs(inst.def and inst.def.quests or {}) do
            local title = J.QuestName(q.id, q.name)
            for _, id in ipairs(q.items) do
                add(id)
                if seen[id] and not boss.questOf[id] then
                    boss.questOf[id], boss.questIdOf[id] = title, q.id
                end
            end
        end
        for _, q in ipairs(boss.fdjQuests or {}) do
            if type(q) == "table" and type(q.rewardItems) == "table" then
                local title = q.id and FDJText("LocalizeQuestField", q.name, q.id, "name", q.name) or q.name
                for _, r in ipairs(q.rewardItems) do
                    local id = type(r) == "table" and tonumber(r[1])
                    if id then
                        add(id)
                        if seen[id] and not boss.questOf[id] then
                            boss.questOf[id], boss.questIdOf[id] = title, tonumber(q.id)
                        end
                        boss.altName[id] = boss.altName[id] or r[2]
                        boss.altQ[id] = boss.altQ[id] or tonumber(r[3])
                    end
                end
            end
        end
    elseif boss.trash then
        for _, id in ipairs(boss.trash) do add(id) end
    else
        if boss.bundled then for _, id in ipairs(boss.bundled.loot) do add(id) end end
        EJLoot(inst, boss, add)
        if boss.fdj then
            boss.altName = boss.altName or {}
            boss.altQ = boss.altQ or {}
            for _, l in ipairs(boss.fdj.loot) do
                if type(l) == "table" and tonumber(l[1]) then
                    add(tonumber(l[1]))
                    boss.altName[tonumber(l[1])] = l[2]
                    boss.altQ[tonumber(l[1])] = tonumber(l[4])
                end
            end
        end
        local c = inst.learnedKey and Insts()[inst.learnedKey]
        local b = c and boss.learnedKey and c.bosses[boss.learnedKey]
        if b then for id in pairs(b.items) do add(id) end end
        -- lo que QuestieDB sabe que suelta este PNJ (si su índice ya está hecho)
        if boss.npc and BT.Questie and BT.Questie.NpcLoot then
            for _, id in ipairs(BT.Questie.NpcLoot(boss.npc)) do add(id) end
        end
    end
    table.sort(ids)
    return ids
end

-- Buscar por nombre en todo el Diario (nombre del juego o, si aún no está en caché, el de
-- ForeverDungeonJournal). Devuelve { id, inst, boss } como mucho para `max` objetos.
-- El índice se construye una vez y se rehace solo si se aprende algo nuevo.
local searchIndex
function J.InvalidateSearch()
    searchIndex = nil
    if BT.Questie and BT.Questie.ResetInstances then BT.Questie.ResetInstances() end
end

local GetItemNameFn = (C_Item and C_Item.GetItemNameByID) or function(id) return (GetItemInfo(id)) end

local function BuildSearchIndex()
    searchIndex = {}
    J.indexBuilt = true -- la interfaz repite la búsqueda una vez, cuando lleguen los nombres pedidos
    local seen = {}
    local data = J.Instances()
    local insts = {}
    for _, i in ipairs(data.dungeon) do insts[#insts + 1] = i end
    for _, i in ipairs(data.raid) do insts[#insts + 1] = i end
    if data.quests then insts[#insts + 1] = data.quests end
    local request = C_Item and C_Item.RequestLoadItemDataByID
    for _, inst in ipairs(insts) do
        for _, boss in ipairs(J.Bosses(inst)) do
            for _, id in ipairs(J.Items(inst, boss)) do
                if not seen[id] then
                    seen[id] = true
                    local alt = boss.altName and boss.altName[id]
                    searchIndex[#searchIndex + 1] = { id = id, inst = inst, boss = boss, alt = alt and strlower(alt) }
                    -- una sola petición por objeto, para tener su nombre traducido la próxima vez
                    if request and not GetItemNameFn(id) then pcall(request, id) end
                end
            end
        end
    end
end

function J.Search(text, max)
    text = strlower(strtrim(text or ""))
    local out = {}
    if #text < 2 then return out end
    if not searchIndex then BuildSearchIndex() end
    for _, e in ipairs(searchIndex) do
        local name = e.name
        if not name then
            name = GetItemNameFn(e.id)
            if name then
                name = strlower(name)
                e.name = name
            end
        end
        if (name and name:find(text, 1, true)) or (e.alt and e.alt:find(text, 1, true)) then
            out[#out + 1] = e
            if #out >= (max or 60) then break end
        end
    end
    -- Después, el resto del juego: raros de mundo, vendedores, misiones sueltas, profesiones...
    local Cat = BT.Catalog
    if Cat and #out < (max or 60) then
        local skip = {}
        for _, e in ipairs(out) do skip[e.id] = true end
        for _, id in ipairs(Cat.Search(text, (max or 60) - #out, skip)) do
            out[#out + 1] = { id = id, inst = J.CATALOG, boss = { name = Cat.SourceLabel(id) } }
        end
    end
    return out
end

J.CATALOG = { name = "Game", kind = "catalog" }

------------------------------------------------------------------------
-- Elegir: el origen se guarda con IDs para que se muestre en el idioma de cada uno
------------------------------------------------------------------------
function J.SourceFor(inst, boss, id)
    if inst.kind == "catalog" then
        return nil -- se calcula siempre al mostrarlo (juego, QuestieDB, recetas...)
    end
    if inst.kind == "quests" then
        local q = Quests()[boss.questKey]
        return { t = "quest", q = boss.questKey, d = boss.name, map = q and q.map, b = boss.zone or "" }
    end
    local def = inst.def
    -- la mazmorra se guarda por su areaID (y ala) para mostrarse en el idioma de cada uno
    local area, wing = def and def.area, def and def.wing
    if boss.questOf then
        return { t = "quest", q = boss.questIdOf and boss.questIdOf[id], d = boss.questOf[id] or "",
            inst = inst.learnedKey, fdj = inst.fdjKey, area = area, wing = wing, b = inst.name }
    end
    local src = { t = inst.raid and "raid" or "dungeon", d = inst.name, b = "",
        inst = inst.learnedKey, fdj = inst.fdjKey, area = area, wing = wing }
    if boss.trash or boss.learnedKey == OTHER then
        return src
    elseif boss.npc then
        src.boss, src.b = "n" .. boss.npc, boss.name
    elseif boss.learnedKey then
        src.boss, src.b = boss.learnedKey, boss.name
    elseif boss.fdj then
        src.fdjBoss, src.b = boss.fdj.name, boss.name
    else
        src.b = boss.name
    end
    return src
end

-- Ranura donde va un objeto: la preferida si encaja; si no, el primer hueco libre
-- (así dos anillos o abalorios ocupan las dos ranuras), y si no hay, la primera con sitio.
function J.SlotFor(id, preferred)
    local ok = BT.EQUIP[BT.InstantEquipLoc(id) or ""]
    if not ok then return preferred end
    for _, s in ipairs(ok) do
        if s == preferred then return preferred end
    end
    local set = BT.ActiveSet()
    for _, s in ipairs(ok) do
        local l = set.slots[s]
        if not l or #l == 0 then return s end
    end
    for _, s in ipairs(ok) do
        local l = set.slots[s]
        if #l < BT.MAX_PER_SLOT then return s end
    end
    return ok[1]
end

------------------------------------------------------------------------
-- Compartir lo aprendido (texto plano, una línea por jefe o misión), con IDs:
--   I~<mazmorra>~<R|D>~<nombre>~<jefe>~<nombre jefe>~id,id,...
--   Q~<misión>~<título>~<mapa>~<zona>~id,id,...
-- La versión 1 (por nombres: D~Mazmorra~Jefe~ids / Q~Misión~Zona~ids) se sigue leyendo.
------------------------------------------------------------------------
local HEADER, HEADER_V1 = "BisTomeData2", "BisTomeData1"

local function clean(s)
    return (tostring(s or ""):gsub("[|~\r\n]", "/"))
end

local function sortedKeys(t)
    local keys = {}
    for k in pairs(t) do keys[#keys + 1] = k end
    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    return keys
end

local function KeyText(k) return tostring(k) end
local function KeyFrom(s)
    if s == "" then return nil end
    return tonumber(s) or s
end

function J.Export()
    local out = { HEADER }
    local all = Insts()
    for _, key in ipairs(sortedKeys(all)) do
        local c = all[key]
        for _, bk in ipairs(sortedKeys(c.bosses)) do
            local b = c.bosses[bk]
            local ids = sortedKeys(b.items)
            out[#out + 1] = table.concat({ "I", KeyText(key), c.raid and "R" or "D", clean(c.name),
                KeyText(bk), clean(b.name), table.concat(ids, ",") }, "~")
        end
    end
    local qs = Quests()
    for _, key in ipairs(sortedKeys(qs)) do
        local q = qs[key]
        out[#out + 1] = table.concat({ "Q", KeyText(key), clean(q.name), q.map and tostring(q.map) or "",
            clean(q.zone), table.concat(sortedKeys(q.items), ",") }, "~")
    end
    return table.concat(out, "\n")
end

-- Devuelve (objetos nuevos, líneas leídas) o nil + motivo.
function J.ImportData(text)
    text = tostring(text or "")
    local v2, v1 = text:find(HEADER, 1, true), text:find(HEADER_V1, 1, true)
    if not v2 and not v1 then
        return nil, "This doesn't look like Forever BiS Wishlist data (missing the " .. HEADER .. " header)."
    end
    local newItems, lines = 0, 0
    local function each(list, fn)
        for idstr in list:gmatch("%d+") do
            if fn(tonumber(idstr)) then newItems = newItems + 1 end
        end
    end
    local function loot(instKey, name, raid, boss, list)
        lines = lines + 1
        each(list, function(id)
            local c = Insts()[instKey]
            local known = c and c.bosses[boss and boss.key or OTHER]
            known = known and known.items[id]
            J.RecordLoot(instKey, name, raid, boss, id)
            return not known
        end)
    end
    local function quest(key, title, map, zone, list)
        lines = lines + 1
        each(list, function(id)
            local q = Quests()[key]
            local known = q and q.items[id]
            J.RecordQuest(key, title, map, zone, id)
            return not known
        end)
    end
    for line in text:gmatch("[^\r\n]+") do
        local k, a, rd, an, bk, bn, list = line:match("^(I)~([^~]*)~([RD])~([^~]*)~([^~]*)~([^~]*)~([%d,]*)$")
        if k then
            local bkey = KeyFrom(bk)
            local boss = (bkey and bkey ~= OTHER) and { key = bkey, name = bn } or nil
            loot(KeyFrom(a), an, rd == "R", boss, list)
        else
            local qk, title, map, zone, qlist = line:match("^Q~([^~]*)~([^~]*)~([^~]*)~([^~]*)~([%d,]*)$")
            if qk then
                quest(KeyFrom(qk), title, tonumber(map), zone, qlist)
            else
                -- versión 1, por nombres
                local kind, n1, n2, l1 = line:match("^(%u)~([^~]*)~([^~]*)~([%d,]*)$")
                if kind == "D" or kind == "R" then
                    local boss = (n2 ~= "" and n2 ~= "Otros" and n2 ~= "Other drops") and { key = "s:" .. n2, name = n2 } or nil
                    loot("n:" .. n1, n1, kind == "R", boss, l1)
                elseif kind == "Q" then
                    quest("n:" .. n1, n1, nil, n2, l1)
                end
            end
        end
    end
    if lines == 0 then return nil, "No valid lines found." end
    BT.Notify("items")
    return newItems, lines
end

function J.InActiveSet(id)
    local set = BT.ActiveSet()
    for _, s in ipairs(BT.SLOTS) do
        local list = set.slots[s.id]
        if list then
            for rank, e in ipairs(list) do
                if e.id == id then return rank end
            end
        end
    end
end

------------------------------------------------------------------------
-- ¿De qué jefe es este botín? Se apoya en ENCOUNTER_END (el motor moderno lo da también en
-- mazmorras): el primer cadáver o cofre que abres tras matar al jefe es el suyo.
-- Devuelve (jefe = { key, name } o nil, esJefe, pnj = { npc, name } del cadáver).
------------------------------------------------------------------------
function J.LootBoss(guid)
    guid = BT.Plain(guid)
    if not guid then return nil, false, nil end
    local npc = J.NpcFromGUID(guid)
    local name, class, lvl
    for _, u in ipairs({ "target", "mouseover" }) do
        if BT.Plain(UnitGUID(u)) == guid then
            name = BT.Plain(UnitName(u))
            class = BT.Plain(UnitClassification(u))
            lvl = BT.Plain(UnitLevel(u))
            break
        end
    end
    local mob = { npc = npc, name = name }
    local k = J.lastKill
    if k and GetTime() - k.t < 180 then
        if k.guid == guid or name == k.name or (not k.guid and not guid:find("^Player")) then
            k.guid = guid
            local key = npc and ("n" .. npc) or (k.enc and ("e" .. k.enc)) or ("s:" .. k.name)
            return { key = key, name = k.name }, true, mob
        end
    end
    if name and (class == "worldboss" or lvl == -1) then
        return { key = npc and ("n" .. npc) or ("s:" .. name), name = name }, true, mob
    end
    return nil, false, mob
end

------------------------------------------------------------------------
-- Más formas de aprender orígenes: registro de misiones, recetas, vendedores y subasta
------------------------------------------------------------------------
local function LinkID(link)
    return link and tonumber(link:match("item:(%d+)"))
end

local function ScanQuestLogEntry(key, title, map, zone, questID)
    for _, kind in ipairs({ "choice", "reward" }) do
        local numFn = kind == "choice" and GetNumQuestLogChoices or GetNumQuestLogRewards
        local okN, n = pcall(numFn, questID)
        for i = 1, (okN and n or 0) do
            local ok, link = pcall(GetQuestLogItemLink, kind, i, questID)
            local id = ok and LinkID(link)
            if id then J.RecordQuest(key, title, map, zone, id) end
        end
    end
end

-- Cada misión se lee una sola vez por sesión: cambiar la misión seleccionada despierta a otros
-- addons (Questie, el rastreador...), así que se evita repetirlo.
local scannedQuests = {}

function J.ScanQuestLog()
    if not BT.db or not GetQuestLogItemLink or not GetNumQuestLogChoices then return end
    local QL = C_QuestLog
    local zone = ""
    local any = false
    if QL and QL.GetNumQuestLogEntries and QL.GetInfo then
        local prev = QL.GetSelectedQuest and QL.GetSelectedQuest()
        for i = 1, (QL.GetNumQuestLogEntries() or 0) do
            local info = QL.GetInfo(i)
            if info and info.isHeader then
                zone = info.title or ""
            elseif info and info.questID and info.title and not scannedQuests[info.questID] then
                scannedQuests[info.questID] = true
                any = true
                if QL.SetSelectedQuest then QL.SetSelectedQuest(info.questID) end
                ScanQuestLogEntry(info.questID, info.title, nil, zone, info.questID)
            end
        end
        if any and prev and prev ~= 0 and QL.SetSelectedQuest then QL.SetSelectedQuest(prev) end
    elseif GetNumQuestLogEntries and GetQuestLogTitle and SelectQuestLogEntry then
        local prev = GetQuestLogSelection and GetQuestLogSelection()
        for i = 1, (GetNumQuestLogEntries() or 0) do
            local title, _, _, isHeader, _, _, _, questID = GetQuestLogTitle(i)
            if isHeader then
                zone = title or ""
            elseif title and not scannedQuests[questID or title] then
                scannedQuests[questID or title] = true
                any = true
                SelectQuestLogEntry(i)
                ScanQuestLogEntry(questID or ("n:" .. title), title, nil, zone)
            end
        end
        if any and prev and prev > 0 then SelectQuestLogEntry(prev) end
    end
    if any then BT.Notify("items") end
end

-- Nota de ligado para lo fabricado (Catalog.lua carga después, por eso se consulta al llamar).
local function BindNote(id)
    local Cat = BT.Catalog
    if not Cat then return "" end
    local b = Cat.Bind(id)
    return b == 2 and Cat.NOTE_BOE or b == 1 and Cat.NOTE_BOP or ""
end

-- Recetas de la profesión abierta: los objetos equipables que fabrica pasan a "Profesión".
-- Una vez por profesión y sesión (TRADE_SKILL_LIST_UPDATE salta muchísimo mientras fabricas).
local scannedProf = {}

function J.ScanTradeSkill()
    if not BT.db then return end
    local T = C_TradeSkillUI
    if T and T.GetAllRecipeIDs and T.GetRecipeSchematic then
        local base = T.GetBaseProfessionInfo and T.GetBaseProfessionInfo()
        local prof = base and base.professionName or ""
        local skill = base and base.professionID
        local recipes = T.GetAllRecipeIDs() or {}
        local sig = prof .. ":" .. #recipes
        if #recipes == 0 or scannedProf[sig] then return end
        scannedProf[sig] = true
        for _, rid in ipairs(recipes) do
            local ok, sch = pcall(T.GetRecipeSchematic, rid, false)
            local id = ok and sch and sch.outputItemID
            if id and Equippable(id) then J.Learn(id, { t = "prof", d = prof, skill = skill, b = BindNote(id) }) end
        end
    elseif GetNumTradeSkills and GetTradeSkillItemLink then
        local prof = GetTradeSkillLine and GetTradeSkillLine() or ""
        local sig = prof .. ":" .. (GetNumTradeSkills() or 0)
        if scannedProf[sig] then return end
        scannedProf[sig] = true
        for i = 1, (GetNumTradeSkills() or 0) do
            local id = LinkID(GetTradeSkillItemLink(i))
            if id and Equippable(id) then J.Learn(id, { t = "prof", d = prof, b = BindNote(id) }) end
        end
    end
    BT.Notify("items")
end

-- Precio de un objeto del vendedor abierto: oro y/o monedas u objetos (ficha, divisa...).
local function MerchantCost(i)
    local cost = {}
    local price, curID
    local mf = C_MerchantFrame and C_MerchantFrame.GetItemInfo and C_MerchantFrame.GetItemInfo(i)
    if type(mf) == "table" then
        price, curID = BT.Plain(mf.price), BT.Plain(mf.currencyID)
    elseif GetMerchantItemInfo then
        local _, _, p, _, _, _, _, _, cid = GetMerchantItemInfo(i)
        price, curID = BT.Plain(p), BT.Plain(cid)
    end
    if type(price) == "number" and price > 0 then cost.g = price end
    local n = GetMerchantItemCostInfo and BT.Plain(GetMerchantItemCostInfo(i)) or 0
    for j = 1, (type(n) == "number" and n or 0) do
        local _, value, link, name = GetMerchantItemCostItem(i, j)
        value, link, name = BT.Plain(value), BT.Plain(link), BT.Plain(name)
        if type(value) == "number" and value > 0 then
            cost.c = cost.c or {}
            local cur = type(link) == "string" and link:match("currency:(%d+)")
            local item = type(link) == "string" and link:match("item:(%d+)")
            name = type(name) == "string" and name or nil
            if cur then
                cost.c[#cost.c + 1] = { "c", tonumber(cur), value, name }
            elseif item then
                cost.c[#cost.c + 1] = { "i", tonumber(item), value, name }
            elseif type(curID) == "number" and n == 1 then
                cost.c[#cost.c + 1] = { "c", curID, value, name }
            elseif name then
                cost.c[#cost.c + 1] = { "n", nil, value, name }
            end
        end
    end
    if cost.g or cost.c then return cost end
end

-- Lo que vende el vendedor abierto: "Vendedor", con su PNJ y zona, y lo que cuesta.
-- Los objetos del vendedor llegan poco a poco, así que se repite al actualizarse la ventana.
function J.ScanMerchant()
    if not BT.db or not GetMerchantNumItems or not GetMerchantItemLink then return end
    local name = BT.Plain(UnitName("npc")) or ""
    local npc = J.NpcFromGUID(UnitGUID("npc"))
    local map = J.PlayerMap()
    local zone = GetRealZoneText and GetRealZoneText() or ""
    for i = 1, (GetMerchantNumItems() or 0) do
        local id = LinkID(GetMerchantItemLink(i))
        if id and Equippable(id) then
            J.Learn(id, { t = "vendor", npc = npc, d = name, map = map, b = zone })
            local cost = MerchantCost(i)
            if cost then
                BT.db.costs = BT.db.costs or {}
                BT.db.costs[id] = cost
            end
        end
    end
    BT.Notify("items")
end

-- /bis vendor: qué devuelve el juego para el primer objeto del vendedor abierto (para depurar precios).
function J.VendorProbe()
    if not (MerchantFrame and MerchantFrame:IsShown()) then BT.Print("Open a vendor first.") return end
    local mf = C_MerchantFrame and C_MerchantFrame.GetItemInfo and C_MerchantFrame.GetItemInfo(1)
    local parts = { "items=" .. tostring(GetMerchantNumItems and GetMerchantNumItems()) }
    if type(mf) == "table" then
        for k, v in pairs(mf) do parts[#parts + 1] = k .. "=" .. tostring(BT.Plain(v)) end
    else
        parts[#parts + 1] = "C_MerchantFrame.GetItemInfo=" .. type(mf)
    end
    local n = GetMerchantItemCostInfo and BT.Plain(GetMerchantItemCostInfo(1))
    parts[#parts + 1] = "costItems=" .. tostring(n)
    if type(n) == "number" and n > 0 then
        local tex, value, link, name = GetMerchantItemCostItem(1, 1)
        parts[#parts + 1] = "cost1=" .. tostring(BT.Plain(value)) .. " link=" .. tostring(BT.Plain(link)) .. " name=" .. tostring(BT.Plain(name))
    end
    local c = BT.db.costs and BT.db.costs[LinkID(GetMerchantItemLink(1)) or 0]
    parts[#parts + 1] = "stored=" .. (c and BT.CostText(c) or "no")
    BT.Print(table.concat(parts, " · "))
end
-- Subasta: solo se anota si el objeto está en alguno de tus sets (para no llenar los datos guardados).
local function SeenInAH(id)
    if id and #BT.FindItem(id) > 0 then
        BT.db.ahSeen = BT.db.ahSeen or {}
        BT.db.ahSeen[id] = time()
    end
end

function J.ScanAuctions(event, arg1)
    if not BT.db then return end
    local AH = C_AuctionHouse
    if event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" and AH and AH.GetBrowseResults then
        for _, r in ipairs(AH.GetBrowseResults() or {}) do
            SeenInAH(r.itemKey and r.itemKey.itemID)
        end
    elseif event == "ITEM_SEARCH_RESULTS_UPDATED" and type(arg1) == "table" then
        SeenInAH(arg1.itemID)
    elseif event == "AUCTION_ITEM_LIST_UPDATE" and GetNumAuctionItems and GetAuctionItemLink then
        for i = 1, (GetNumAuctionItems("list") or 0) do
            SeenInAH(LinkID(GetAuctionItemLink("list", i)))
        end
    end
end

-- Precarga integrada (Data/Preload.lua): se suma a lo aprendido cuando cambia su contenido.
function J.ApplyPreload()
    local text = BT.PRELOAD
    if not text or not text:find("~", 1, true) then return end
    local sig = #text .. ":" .. BT.version
    if BT.db.preloadSig == sig then return end
    if J.ImportData(text) then BT.db.preloadSig = sig end
end

------------------------------------------------------------------------
-- Eventos
------------------------------------------------------------------------
local ev = CreateFrame("Frame")
local function Reg(name) pcall(ev.RegisterEvent, ev, name) end
Reg("QUEST_DETAIL")
Reg("QUEST_COMPLETE")
Reg("QUEST_ACCEPTED")
Reg("EJ_LOOT_DATA_RECEIVED")
Reg("PLAYER_LOGIN")
Reg("ENCOUNTER_END")
Reg("TRADE_SKILL_SHOW")
Reg("TRADE_SKILL_LIST_UPDATE")
Reg("MERCHANT_SHOW")
Reg("MERCHANT_UPDATE")
Reg("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
Reg("ITEM_SEARCH_RESULTS_UPDATED")
Reg("AUCTION_ITEM_LIST_UPDATE")

local function ScanQuest()
    if not BT.db then return end
    local title = GetTitleText and GetTitleText()
    if not title or title == "" then return end
    local questID = GetQuestID and GetQuestID()
    if questID == 0 then questID = nil end
    local key = questID or ("n:" .. title)
    local map = J.PlayerMap()
    local zone = GetRealZoneText and GetRealZoneText() or ""
    local function scan(kind, n)
        for i = 1, (n or 0) do
            local link = GetQuestItemLink and GetQuestItemLink(kind, i)
            local id = link and tonumber(link:match("item:(%d+)"))
            if id then J.RecordQuest(key, title, map, zone, id) end
        end
    end
    scan("choice", GetNumQuestChoices and GetNumQuestChoices())
    scan("reward", GetNumQuestRewards and GetNumQuestRewards())
    BT.Notify("items")
end

local tradePending = false

ev:SetScript("OnEvent", function(_, event, ...)
    if event == "EJ_LOOT_DATA_RECEIVED" then
        BT.Notify("items")
    elseif event == "PLAYER_LOGIN" then
        Migrate()
        J.TryLoad()
        J.ApplyPreload()
        BT.After(5, J.ScanQuestLog)
    elseif event == "ENCOUNTER_END" then
        local encID, name, _, _, success = ...
        name = BT.Plain(name)
        if (success == 1 or success == true) and name then
            J.lastKill = { name = name, enc = BT.Plain(encID), t = GetTime() }
        end
    elseif event == "QUEST_ACCEPTED" then
        BT.After(1, J.ScanQuestLog)
    elseif event == "TRADE_SKILL_SHOW" or event == "TRADE_SKILL_LIST_UPDATE" then
        if tradePending then return end
        tradePending = true
        BT.After(0.5, function()
            tradePending = false
            J.ScanTradeSkill()
        end)
    elseif event == "MERCHANT_SHOW" or event == "MERCHANT_UPDATE" then
        J.ScanMerchant()
        if event == "MERCHANT_SHOW" then BT.After(1.5, function() if MerchantFrame and MerchantFrame:IsShown() then J.ScanMerchant() end end) end
    elseif event:find("^AUCTION") or event == "ITEM_SEARCH_RESULTS_UPDATED" then
        J.ScanAuctions(event, ...)
    else
        ScanQuest()
    end
end)

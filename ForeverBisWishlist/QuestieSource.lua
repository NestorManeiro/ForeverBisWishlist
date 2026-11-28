local ADDON, BT = ...

------------------------------------------------------------------------
-- Orígenes desde QuestieDB (si está instalado). Se lee en vivo con su API pública
-- (LibQuestieDB); no se copia nada. Dice qué bichos sueltan un objeto, qué vendedores
-- lo venden, de qué misiones es recompensa y en qué cofres o contenedores sale.
------------------------------------------------------------------------
local Q = {}
BT.Questie = Q

local CONTRACT = 5
local lib, rejected
local cache, NO = {}, {}

-- Solo se recuerda el "sí" (o una versión incompatible): si aún no ha cargado, se vuelve a mirar.
local function Lib()
    if lib or rejected then return lib end
    local L = _G.LibQuestieDB
    if type(L) == "table" and type(L.Item) == "table" and L.Item.GetAll then
        local ok = true
        if L.RequireContract then
            local okCall, res = pcall(L.RequireContract, CONTRACT)
            ok = okCall and res
        end
        if ok then lib = L else rejected = L end
    end
    return lib
end

function Q.Available() return Lib() ~= nil end

-- Nombre (traducido por QuestieDB) de un PNJ, misión u objeto del mundo; nil si no lo sabe.
function Q.Name(entity, id)
    local L = Lib()
    local e = L and L[entity]
    if not (e and e.Get) then return nil end
    local ok, v = pcall(e.Get, id, "name")
    return ok and type(v) == "string" and v or nil
end

local function Get(entity, id, key)
    local L = Lib()
    local e = L and L[entity]
    if not (e and e.Get) then return nil end
    local ok, v = pcall(e.Get, id, key)
    return ok and v or nil
end

local function AreaName(areaId)
    if not areaId or not (C_Map and C_Map.GetAreaInfo) then return nil end
    local ok, n = pcall(C_Map.GetAreaInfo, areaId)
    return ok and n or nil
end

-- Mazmorras y bandas conocidas (Diario, ForeverDungeonJournal, lo aprendido), por nombre.
-- Las alas ("Dire Maul - East") cuentan también por el nombre de la zona ("Dire Maul").
local instances
local function InstanceKind(name)
    if not name or not BT.Journal then return nil end
    if not instances then
        instances = {}
        local data = BT.Journal.Instances()
        for kind, list in pairs({ dungeon = data.dungeon, raid = data.raid }) do
            for _, i in ipairs(list) do
                local n = strlower(i.name)
                instances[n] = kind
                local base = n:match("^(.-) %- ")
                if base then instances[base] = instances[base] or kind end
            end
        end
    end
    return instances[strlower(name)]
end

function Q.ResetInstances() instances = nil end

Q.InstanceKind = InstanceKind

local function More(list)
    return (#list > 1) and (" (+" .. (#list - 1) .. " more)") or ""
end

local function Resolve(id)
    local L = Lib()
    local okAll, rec = pcall(L.Item.GetAll, id, { "npcDrops", "objectDrops", "itemDrops", "questRewards", "vendors" })
    if not okAll or type(rec) ~= "table" then return nil end
    local drops, objects, containers, quests, vendors = rec[1], rec[2], rec[3], rec[4], rec[5]

    if type(quests) == "table" and quests[1] then
        return { t = "quest", d = (Get("Quest", quests[1], "name") or ("Quest " .. quests[1])) .. More(quests), b = "" }
    end
    if type(vendors) == "table" and vendors[1] then
        local npc = vendors[1]
        return { t = "vendor", d = (Get("Npc", npc, "name") or ("NPC " .. npc)) .. More(vendors),
            b = AreaName(Get("Npc", npc, "zoneID")) or "" }
    end
    if type(drops) == "table" and drops[1] then
        local npc = drops[1]
        local zone = AreaName(Get("Npc", npc, "zoneID"))
        local kind = InstanceKind(zone)
        if #drops > 5 then
            -- botín de muchos bichos distintos: es un botín de mundo
            return { t = kind or "world", d = zone or "", b = "Dropped by " .. #drops .. " different mobs" }
        end
        return { t = kind or "world", d = zone or "", b = (Get("Npc", npc, "name") or ("NPC " .. npc)) .. More(drops) }
    end
    if type(objects) == "table" and objects[1] then
        return { t = "world", d = (Get("Object", objects[1], "name") or "Chest") .. More(objects), b = "" }
    end
    if type(containers) == "table" and containers[1] then
        local name = (BT.ItemInfo(containers[1])) or ("Item " .. containers[1])
        return { t = "other", d = "Inside: " .. name .. More(containers), b = "" }
    end
    return nil
end

-- Índice PNJ -> objetos equipables que suelta (QuestieDB no lo trae hecho). Se construye una vez,
-- en segundo plano y por tandas, para completar el botín de cada jefe del Diario.
local npcLoot, EMPTY = {}, {}
local indexState -- nil = sin empezar, "building", "done"
local MAX_DROPPERS = 8   -- más PNJ que esto = botín de mundo, no de un jefe
local PER_FRAME = 400

function Q.BuildNpcIndex()
    local L = Lib()
    if indexState or not L or not L.Item.GetAllIds then return end
    local ok, ids = pcall(L.Item.GetAllIds)
    if not ok or type(ids) ~= "table" then return end
    indexState = "building"
    local i = 1
    local runner = CreateFrame("Frame")
    runner:SetScript("OnUpdate", function(self)
        local stop = math.min(i + PER_FRAME - 1, #ids)
        for k = i, stop do
            local id = ids[k]
            local okR, r = pcall(L.Item.GetAll, id, { "class", "npcDrops" })
            local drops = okR and r and (r[1] == 2 or r[1] == 4) and r[2]
            if type(drops) == "table" and #drops > 0 and #drops <= MAX_DROPPERS then
                for _, npc in ipairs(drops) do
                    local t = npcLoot[npc]
                    if not t then
                        t = {}
                        npcLoot[npc] = t
                    end
                    t[#t + 1] = id
                end
            end
        end
        i = stop + 1
        if i > #ids then
            self:SetScript("OnUpdate", nil)
            indexState = "done"
            if BT.Journal and BT.Journal.InvalidateSearch then BT.Journal.InvalidateSearch() end
            BT.Notify("items")
        end
    end)
end

function Q.NpcLoot(npc)
    return npcLoot[npc] or EMPTY
end

function Q.IndexReady() return indexState == "done" end

local loginFrame = CreateFrame("Frame")
loginFrame:RegisterEvent("PLAYER_LOGIN")
loginFrame:SetScript("OnEvent", function() BT.After(20, Q.BuildNpcIndex) end)

function Q.Source(id)
    local c = cache[id]
    if c then return c ~= NO and c or nil end
    if not Lib() then return nil end
    local src = Resolve(id)
    cache[id] = src or NO
    return src
end

function Q.Report()
    local L = Lib()
    if not L then return "QuestieDB (item sources): |cffff6060NO|r (not installed or incompatible version)" end
    return "QuestieDB (item sources): |cff40ff40YES|r"
end

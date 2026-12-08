local ADDON, BT = ...
_G.BisTome = BT

local GetMeta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
BT.version = (GetMeta and GetMeta(ADDON, "Version")) or "?"
BT.TMPL = BackdropTemplateMixin and "BackdropTemplate" or nil
BT.ACCENT = { 1, 0.82, 0 }
-- La fuente del juego no tiene "★": se usa la estrella de marcador de banda como textura.
BT.STAR = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_1:0|t"
BT.ICON = "Interface\\AddOns\\ForeverBisWishlist\\Media\\icon"
BT.MAX_PER_SLOT = 6

------------------------------------------------------------------------
-- Ranuras (id de inventario). El orden es el de las listas de progreso.
------------------------------------------------------------------------
BT.SLOTS = {
    { id = 1,  key = "HeadSlot",          name = "Head" },
    { id = 2,  key = "NeckSlot",          name = "Neck" },
    { id = 3,  key = "ShoulderSlot",      name = "Shoulder" },
    { id = 15, key = "BackSlot",          name = "Back" },
    { id = 5,  key = "ChestSlot",         name = "Chest" },
    { id = 4,  key = "ShirtSlot",         name = "Shirt" },
    { id = 19, key = "TabardSlot",        name = "Tabard" },
    { id = 9,  key = "WristSlot",         name = "Wrist" },
    { id = 10, key = "HandsSlot",         name = "Hands" },
    { id = 6,  key = "WaistSlot",         name = "Waist" },
    { id = 7,  key = "LegsSlot",          name = "Legs" },
    { id = 8,  key = "FeetSlot",          name = "Feet" },
    { id = 11, key = "Finger0Slot",       name = "Finger", n = 1 },
    { id = 12, key = "Finger1Slot",       name = "Finger", n = 2 },
    { id = 13, key = "Trinket0Slot",      name = "Trinket", n = 1 },
    { id = 14, key = "Trinket1Slot",      name = "Trinket", n = 2 },
    { id = 16, key = "MainHandSlot",      name = "Main Hand" },
    { id = 17, key = "SecondaryHandSlot", name = "Off Hand" },
    { id = 18, key = "RangedSlot",        name = "Ranged" },
}
-- El nombre visible lo da el juego (HEADSLOT, NECKSLOT...), en el idioma de cada jugador.
for _, s in ipairs(BT.SLOTS) do
    local g = _G[strupper(s.key)]
    if type(g) == "string" and g ~= "" then s.name = g end
    if s.n then s.name = s.name .. " " .. s.n end
end
BT.SLOT = {}
for _, s in ipairs(BT.SLOTS) do BT.SLOT[s.id] = s end

-- Qué ranuras admite cada tipo de equipo (para avisar si te equivocas).
BT.EQUIP = {
    INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 },
    INVTYPE_CLOAK = { 15 }, INVTYPE_CHEST = { 5 }, INVTYPE_ROBE = { 5 },
    INVTYPE_WRIST = { 9 }, INVTYPE_HAND = { 10 }, INVTYPE_WAIST = { 6 },
    INVTYPE_LEGS = { 7 }, INVTYPE_FEET = { 8 }, INVTYPE_FINGER = { 11, 12 },
    INVTYPE_TRINKET = { 13, 14 }, INVTYPE_WEAPON = { 16, 17 },
    INVTYPE_2HWEAPON = { 16 }, INVTYPE_WEAPONMAINHAND = { 16 },
    INVTYPE_WEAPONOFFHAND = { 17 }, INVTYPE_SHIELD = { 17 },
    INVTYPE_HOLDABLE = { 17 }, INVTYPE_RANGED = { 18 },
    INVTYPE_RANGEDRIGHT = { 18 }, INVTYPE_THROWN = { 18 },
    INVTYPE_RELIC = { 18 }, INVTYPE_BODY = { 4 }, INVTYPE_TABARD = { 19 },
}

------------------------------------------------------------------------
-- Tipos de origen: dónde se consigue un objeto.
------------------------------------------------------------------------
BT.SOURCE_TYPES = {
    { key = "quest",   label = "Quest",   plural = "quests",    place = "Quest name",  extra = "Zone / note",    color = { 1, 0.82, 0 } },
    { key = "dungeon", label = "Dungeon", plural = "dungeons",   place = "Dungeon",             extra = "Boss",           color = { 0.45, 0.8, 1 } },
    { key = "raid",    label = "Raid",    plural = "raids",      place = "Raid",                extra = "Boss",           color = { 1, 0.5, 0.25 } },
    { key = "ah",      label = "Auction House",  plural = "the Auction House",     place = "Note (optional)",      extra = "Approx. price",  color = { 0.5, 1, 0.5 } },
    { key = "prof",    label = "Profession", plural = "professions", place = "Profession",            extra = "Recipe / note",  color = { 0.8, 0.7, 1 } },
    { key = "vendor",  label = "Vendor", plural = "vendors",  place = "Vendor / faction",   extra = "Requirement",      color = { 1, 0.75, 0.4 } },
    { key = "pvp",     label = "PvP",      plural = "PvP",         place = "Rank / place",        extra = "Note",           color = { 1, 0.4, 0.4 } },
    { key = "world",   label = "World",    plural = "the world",    place = "Zone",                 extra = "Mob",       color = { 0.7, 0.9, 0.7 } },
    { key = "other",   label = "Other",     plural = "other places", place = "Where",               extra = "Note",           color = { 0.75, 0.75, 0.75 } },
}
BT.SOURCE_INDEX = {}
for i, t in ipairs(BT.SOURCE_TYPES) do BT.SOURCE_INDEX[t.key] = i end

BT.OWNED_TXT = {
    equipped = "equipped",
    bags = "in your bags",
    bank = "in the bank",
    manual = "marked by hand",
}

function BT.SourceType(key)
    return BT.SOURCE_TYPES[BT.SOURCE_INDEX[key or ""] or 0]
end

function BT.SourceText(src)
    if not src then return nil end
    local t = BT.SourceType(src.t)
    local txt = t and t.label or "Source"
    if src.d and src.d ~= "" then txt = txt .. ": " .. src.d end
    if src.b and src.b ~= "" then txt = txt .. " — " .. src.b end
    return txt
end

------------------------------------------------------------------------
-- Utilidades
------------------------------------------------------------------------
function BT.Print(msg)
    print("|cffffd100Forever BiS:|r " .. tostring(msg))
end

-- El cliente de Forever usa el motor moderno: algunos valores llegan "secretos" en combate.
function BT.Plain(v)
    if v ~= nil and issecretvalue and issecretvalue(v) then return nil end
    return v
end

local GetItemInfoFn = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local GetItemInfoInstantFn = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant

-- Objetos que la interfaz pidió y aún no estaban en caché: solo su llegada refresca la ventana.
BT.waiting = {}

-- nombre, enlace, calidad, icono, tipo de equipo
function BT.ItemInfo(id)
    local name, link, quality, equipLoc, icon
    if GetItemInfoFn then
        local n, l, q, _, _, _, _, _, e, i = GetItemInfoFn(id)
        name, link, quality, equipLoc, icon = n, l, q, e, i
    end
    if not name and id then BT.waiting[id] = true end
    if not icon then
        if C_Item and C_Item.GetItemIconByID then
            icon = C_Item.GetItemIconByID(id)
        elseif GetItemIcon then
            icon = GetItemIcon(id)
        end
    end
    return name, link, quality, icon, equipLoc
end

-- Calidad de un objeto; si aún no está en caché, se deduce del color del enlace.
local LINK_QUALITY = { ["9d9d9d"] = 0, ffffff = 1, ["1eff00"] = 2, ["0070dd"] = 3, a335ee = 4, ff8000 = 5 }
function BT.Quality(id, link)
    local _, _, q = BT.ItemInfo(id)
    if q then return q end
    if link then
        local n = link:match("|cnIQ(%d):")
        if n then return tonumber(n) end
        local hex = link:match("|cff(%x%x%x%x%x%x)")
        if hex then return LINK_QUALITY[hex:lower()] end
    end
end

function BT.QColor(q)
    local c = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
    if c then return c.r, c.g, c.b end
    return 0.62, 0.62, 0.62
end

-- "|cffRRGGBB" a partir de componentes 0..1
function BT.Hex(r, g, b)
    local function c(v) return math.floor(math.max(0, math.min(1, v or 0)) * 255 + 0.5) end
    return string.format("|cff%02x%02x%02x", c(r), c(g), c(b))
end

-- id, tipo, subtipo, equipLoc, icono, classID, subclassID (de la base de datos local, sin servidor)
function BT.InstantInfo(id)
    if not GetItemInfoInstantFn or not id then return nil end
    return GetItemInfoInstantFn(id)
end

function BT.InstantEquipLoc(id)
    if not GetItemInfoInstantFn then return nil end
    local _, _, _, equipLoc = GetItemInfoInstantFn(id)
    return equipLoc
end

-- Avisos internos: "data" (sets/objetos), "owned" (inventario), "items" (caché).
BT.listeners = {}
function BT.Listen(fn) table.insert(BT.listeners, fn) end
function BT.Notify(kind)
    for _, fn in ipairs(BT.listeners) do fn(kind) end
end

local function After(delay, fn)
    if C_Timer and C_Timer.After then C_Timer.After(delay, fn) else fn() end
end
BT.After = After

------------------------------------------------------------------------
-- Datos guardados
------------------------------------------------------------------------
local DEFAULTS = {
    popup = true,
    sound = true,
    alertAlts = false,
    alertOwned = false,
    autoShare = false,
    autoRepair = false,
    autoSell = false,
    tooltip = true,
    progressAlts = false,
    journalOnlySlot = true,
    minimapShow = true,
    minimapAngle = 215,
}

local function InitDB()
    BT.freshDB = BisTomeDB == nil
    BisTomeDB = BisTomeDB or {}
    local db = BisTomeDB
    db.chars = db.chars or {}
    db.learned = db.learned or {}
    db.opts = db.opts or {}
    for k, v in pairs(DEFAULTS) do
        if db.opts[k] == nil then db.opts[k] = v end
    end
    BT.db = db
end

-- Personaje: se identifica por su GUID (único por personaje y reino) al entrar al juego.
-- Antes era "Nombre-Reino" calculado al cargar el addon, y en Forever el reino llega vacío:
-- los datos con esa clave vieja pasan a la nueva.
local function InitChar()
    local db = BT.db
    local name = BT.Plain(UnitName("player")) or "?"
    local realm = (GetNormalizedRealmName and GetNormalizedRealmName()) or GetRealmName() or ""
    local key = BT.Plain(UnitGUID("player")) or (name .. "-" .. realm)
    local c = db.chars[key]
    if not c then
        for _, old in ipairs({ name .. "-" .. (GetRealmName() or ""), name .. "-" .. realm, name .. "-?" }) do
            if db.chars[old] then
                c = db.chars[old]
                db.chars[old] = nil
                break
            end
        end
    end
    if not c then c = { sets = {}, active = 1, bank = {} } end
    db.chars[key] = c
    c.name, c.realm = name, realm
    c.sets = c.sets or {}
    c.bank = c.bank or {}
    if #c.sets == 0 then
        table.insert(c.sets, { name = "My BiS", slots = {} })
    end
    if not c.sets[c.active or 0] then c.active = 1 end
    BT.char = c
    BT.charKey = key
end

------------------------------------------------------------------------
-- Qué tienes: equipado, bolsas, banco (última visita) y marcado a mano.
------------------------------------------------------------------------
BT.owned = {}

local function ContainerSlots(bag)
    if C_Container and C_Container.GetContainerNumSlots then
        return C_Container.GetContainerNumSlots(bag) or 0
    end
    if GetContainerNumSlots then return GetContainerNumSlots(bag) or 0 end
    return 0
end

local function ContainerItemID(bag, slot)
    if C_Container and C_Container.GetContainerItemID then
        return C_Container.GetContainerItemID(bag, slot)
    end
    if GetContainerItemID then return GetContainerItemID(bag, slot) end
    return nil
end

-- Bolsas equipadas (incluida la de componentes del motor moderno).
local function BagIDs()
    local last = NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4
    local ids = {}
    for bag = 0, last do ids[#ids + 1] = bag end
    return ids
end

-- Banco: pestañas del motor moderno o, si no existen, el banco clásico (-1 y bolsas de banco).
local function BankIDs()
    local BI = Enum and Enum.BagIndex
    if BI and BI.CharacterBankTab_1 then
        local ids = {}
        for i = 1, 6 do
            local id = BI["CharacterBankTab_" .. i]
            if id then ids[#ids + 1] = id end
        end
        return ids
    end
    local ids = { BANK_CONTAINER or -1 }
    local nb = NUM_BAG_SLOTS or 4
    for b = nb + 1, nb + (NUM_BANKBAGSLOTS or 7) do ids[#ids + 1] = b end
    return ids
end

BT.bankOpen = false

function BT.ScanOwned()
    if not BT.char then return end
    local owned = {}
    for id in pairs(BT.char.bank or {}) do owned[id] = "bank" end
    for _, bag in ipairs(BagIDs()) do
        for s = 1, ContainerSlots(bag) do
            local id = ContainerItemID(bag, s)
            if id then owned[id] = "bags" end
        end
    end
    for slot = 1, 19 do
        local id = GetInventoryItemID("player", slot)
        if id then owned[id] = "equipped" end
    end
    BT.owned = owned
end

-- Solo con el banco abierto: cerrado, el juego no da su contenido y se borraría lo anotado.
function BT.ScanBank()
    if not BT.char or not BT.bankOpen then return end
    local bank = {}
    for _, bag in ipairs(BankIDs()) do
        for s = 1, ContainerSlots(bag) do
            local id = ContainerItemID(bag, s)
            if id then bank[id] = true end
        end
    end
    BT.char.bank = bank
end

function BT.Rescan()
    BT.ScanBank()
    BT.ScanOwned()
    BT.Notify("owned")
    BT.Print("Bags and gear rescanned.")
end

-- Texto de estado del Diario (lo usan /bis probe, el menú y la pestaña Opciones).
function BT.StatusText()
    local ni, nq = 0, 0
    for _ in pairs(BT.db.inst or {}) do ni = ni + 1 end
    for _ in pairs(BT.db.quests or {}) do nq = nq + 1 end
    local ej = BT.Journal and BT.Journal.HasEJ()
    return "Game Dungeon Journal: " .. (ej and "|cff40ff40YES|r" or "|cffff6060NO|r")
        .. "\nLearned so far: " .. ni .. " dungeons/raids and " .. nq .. " quests."
        .. (BT.Catalog and ("\n" .. BT.Catalog.GameSourceReport()) or "")
        .. (BT.Questie and ("\n" .. BT.Questie.Report()) or "")
        .. "\nAuctionator (needed for enchant prices): "
        .. (BT.HasAuctionator and BT.HasAuctionator() and "|cff40ff40installed|r" or "|cffff6060not found|r")
end

-- Avisos de migración desde la versión que se llamaba BisTome.
function BT.LoginNotices()
    local isLoaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
    if isLoaded and isLoaded("BisTome") then
        BT.Print("|cffff6060You also have the old version loaded (BisTome folder).|r Disable or delete it: both share data and commands.")
    end
    if BT.freshDB then
        BT.Print("First time with this folder. If you used the old version (BisTome), close the game and in "
            .. "WTF\\Account\\<account>\\SavedVariables copy BisTome.lua as ForeverBisWishlist.lua.")
    end
end

function BT.OwnedWhere(entry)
    if entry.got then return "manual" end
    return BT.owned[entry.id]
end

------------------------------------------------------------------------
-- Eventos
------------------------------------------------------------------------
local ev = CreateFrame("Frame")
local scanPending = false
local infoPending = false

local function SafeRegister(name)
    pcall(ev.RegisterEvent, ev, name)
end

local function RescanSoon()
    if scanPending then return end
    scanPending = true
    After(0.3, function()
        scanPending = false
        BT.ScanOwned()
        BT.Notify("owned")
    end)
end

ev:RegisterEvent("ADDON_LOADED")
-- Registrado aquí (Core.lua carga primero) para que este PLAYER_LOGIN vaya antes que el del resto.
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 ~= ADDON then return end
        self:UnregisterEvent("ADDON_LOADED")
        InitDB()
        SafeRegister("BAG_UPDATE_DELAYED")
        SafeRegister("PLAYER_EQUIPMENT_CHANGED")
        SafeRegister("BANKFRAME_OPENED")
        SafeRegister("BANKFRAME_CLOSED")
        SafeRegister("PLAYER_INTERACTION_MANAGER_FRAME_SHOW")
        SafeRegister("PLAYER_INTERACTION_MANAGER_FRAME_HIDE")
        SafeRegister("PLAYERBANKSLOTS_CHANGED")
        SafeRegister("GET_ITEM_INFO_RECEIVED")
    elseif event == "PLAYER_LOGIN" then
        if not BT.db then return end
        InitChar()
        RescanSoon()
        BT.LoginNotices()
    elseif event == "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" or event == "PLAYER_INTERACTION_MANAGER_FRAME_HIDE" then
        local PIT = Enum and Enum.PlayerInteractionType
        if PIT and arg1 == PIT.Banker then
            BT.bankOpen = event == "PLAYER_INTERACTION_MANAGER_FRAME_SHOW"
            BT.After(0.2, function() BT.ScanBank() RescanSoon() end)
        end
    elseif event == "BANKFRAME_CLOSED" then
        BT.bankOpen = false
    elseif event == "BANKFRAME_OPENED" or event == "PLAYERBANKSLOTS_CHANGED" then
        if event == "BANKFRAME_OPENED" then BT.bankOpen = true end
        BT.ScanBank()
        RescanSoon()
    elseif event == "BAG_UPDATE_DELAYED" and BT.bankOpen then
        BT.ScanBank()
        RescanSoon()
    elseif event == "GET_ITEM_INFO_RECEIVED" then
        -- Otros addons piden objetos sin parar: solo interesan los que esperamos nosotros.
        if not BT.waiting[arg1] then return end
        BT.waiting[arg1] = nil
        if infoPending then return end
        infoPending = true
        After(0.5, function()
            infoPending = false
            BT.Notify("items")
        end)
    else
        RescanSoon()
    end
end)

------------------------------------------------------------------------
-- Comandos y tecla
------------------------------------------------------------------------
BINDING_HEADER_BISTOME = "Forever BiS Wishlist"
BINDING_NAME_BISTOME_TOGGLE = "Open / close Forever BiS Wishlist"

function BisTome_Toggle()
    if BT.UI then BT.UI.Toggle() end
end

SLASH_BISTOME1 = "/bis"
SLASH_BISTOME2 = "/bistome"
SlashCmdList["BISTOME"] = function(msg)
    msg = strlower(strtrim(msg or ""))
    if msg == "" then
        BT.UI.Toggle()
    elseif msg == "test" then
        if BT.TestPopup then BT.TestPopup() end
    elseif msg == "probe" then
        BT.Print((BT.StatusText():gsub("\n", " · ")))
    elseif msg == "share" then
        BT.ShareHere()
    elseif msg == "scan" then
        BT.Rescan()
    elseif msg == "minimap" then
        if BT.Minimap then BT.Minimap.Toggle() end
    else
        BT.Print("Commands: /bis (open) · /bis test · /bis scan · /bis share (your items from this dungeon, to the group) · /bis probe · /bis minimap (show/hide the button). "
            .. "All of this is also in the Options tab.")
    end
end

------------------------------------------------------------------------
-- Al abrir un vendedor: vender lo gris y reparar (opciones, desactivadas de serie)
------------------------------------------------------------------------
local function SellJunk()
    local C = C_Container
    if not (C and C.GetContainerNumSlots and C.GetContainerItemInfo and C.UseContainerItem) then return end
    local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local count, total = 0, 0
    for bag = 0, 4 do
        for slot = 1, (C.GetContainerNumSlots(bag) or 0) do
            local info = C.GetContainerItemInfo(bag, slot)
            if info and info.quality == 0 and not info.hasNoValue and not info.isLocked then
                local price = select(11, getInfo(info.itemID))
                C.UseContainerItem(bag, slot)
                count = count + 1
                total = total + (price or 0) * (info.stackCount or 1)
            end
        end
    end
    if count > 0 then BT.Print("Sold " .. count .. " junk items for " .. BT.Money(total) .. ".") end
end

local function Repair()
    if not (CanMerchantRepair and CanMerchantRepair()) then return end
    local cost, needed = GetRepairAllCost()
    if not needed or cost <= 0 then return end
    if cost > GetMoney() then
        BT.Print("Not enough money to repair (" .. BT.Money(cost) .. ").")
        return
    end
    RepairAllItems()
    BT.Print("Gear repaired for " .. BT.Money(cost) .. ".")
end

local merchant = CreateFrame("Frame")
pcall(merchant.RegisterEvent, merchant, "MERCHANT_SHOW")
merchant:SetScript("OnEvent", function()
    if not BT.db then return end
    if BT.db.opts.autoSell then SellJunk() end
    if BT.db.opts.autoRepair then Repair() end
end)

local ADDON, BT = ...
local TMPL = BT.TMPL

local popup
local queue = {}
local recent = {}

------------------------------------------------------------------------
-- El aviso
------------------------------------------------------------------------
local function ShowNext() end

local function Create()
    if popup then return popup end
    local p = CreateFrame("Button", "BisTomePopup", UIParent, TMPL)
    p:SetSize(350, 96)
    p:SetFrameStrata("FULLSCREEN_DIALOG")
    p:SetClampedToScreen(true)
    p:SetMovable(true)
    p:RegisterForDrag("LeftButton")
    p:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    p:Hide()

    local pos = BT.db and BT.db.opts.popupPos
    if pos then
        p:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
    else
        p:SetPoint("TOP", UIParent, "TOP", 0, -170)
    end

    p:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border",
        tile = true, tileSize = 32, edgeSize = 32,
        insets = { left = 9, right = 9, top = 9, bottom = 9 },
    })

    p.iconFrame = CreateFrame("Frame", nil, p, TMPL)
    p.iconFrame:SetSize(54, 54)
    p.iconFrame:SetPoint("LEFT", 20, 0)
    p.iconFrame:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 12,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    p.iconFrame:SetBackdropColor(0, 0, 0, 0.9)
    p.icon = p.iconFrame:CreateTexture(nil, "ARTWORK")
    p.icon:SetPoint("TOPLEFT", 4, -4)
    p.icon:SetPoint("BOTTOMRIGHT", -4, 4)
    p.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

    p.title = p:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    p.title:SetPoint("TOPLEFT", p.iconFrame, "TOPRIGHT", 12, -2)
    p.title:SetTextColor(1, 0.82, 0)

    p.item = p:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    p.item:SetPoint("TOPLEFT", p.title, "BOTTOMLEFT", 0, -4)
    p.item:SetWidth(240)
    p.item:SetJustifyH("LEFT")

    p.sub = p:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    p.sub:SetPoint("TOPLEFT", p.item, "BOTTOMLEFT", 0, -3)
    p.sub:SetWidth(240)
    p.sub:SetJustifyH("LEFT")
    p.sub:SetTextColor(0.8, 0.8, 0.8)

    -- Se desvanece solo a los 8 s; si pasas el ratón se queda.
    p.anim = p:CreateAnimationGroup()
    local fade = p.anim:CreateAnimation("Alpha")
    fade:SetFromAlpha(1)
    fade:SetToAlpha(0)
    fade:SetStartDelay(8)
    fade:SetDuration(1.2)
    p.anim:SetScript("OnFinished", function()
        p:Hide()
        ShowNext()
    end)

    p:SetScript("OnEnter", function(self)
        self.anim:Stop()
        self:SetAlpha(1)
        if self.itemID then
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:SetHyperlink("item:" .. self.itemID)
            GameTooltip:Show()
        end
    end)
    p:SetScript("OnLeave", function(self)
        GameTooltip:Hide()
        self.anim:Play()
    end)
    p:SetScript("OnDragStart", function(self)
        if IsShiftKeyDown() then self:StartMoving() end
    end)
    p:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relPoint, x, y = self:GetPoint()
        if BT.db then BT.db.opts.popupPos = { point, relPoint, x, y } end
    end)
    p:SetScript("OnClick", function(self, btn)
        self.anim:Stop()
        self:Hide()
        if btn == "LeftButton" and self.slot and BT.UI then
            BT.UI.Open(self.slot)
        end
        ShowNext()
    end)

    popup = p
    return p
end

local function ShowNow(d)
    local p = Create()
    local name, link, quality, icon = BT.ItemInfo(d.id)
    p.itemID = d.id
    p.slot = d.slot
    p.icon:SetTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark")
    p.iconFrame:SetBackdropBorderColor(BT.QColor(quality))
    p.title:SetText(d.title or (d.roll and "Roll for your BiS!" or "Your BiS dropped!"))
    local r, g, b = BT.QColor(quality)
    p.item:SetText(name or ("item:" .. d.id))
    p.item:SetTextColor(r, g, b)
    p.sub:SetText(d.sub or "")

    p:SetAlpha(1)
    p:Show()
    p.anim:Stop()
    p.anim:Play()

    if BT.db.opts.sound then
        local snd = (SOUNDKIT and (SOUNDKIT.UI_EPICLOOT_TOAST or SOUNDKIT.RAID_WARNING)) or 8959
        pcall(PlaySound, snd)
    end
end

ShowNext = function()
    local d = table.remove(queue, 1)
    if d then ShowNow(d) end
end

function BT.ShowDrop(d)
    if popup and popup:IsShown() then
        queue[#queue + 1] = d
    else
        ShowNow(d)
    end
end

------------------------------------------------------------------------
-- Detectar un BiS tuyo en el botín
------------------------------------------------------------------------
local function Wants(id, received)
    local opts = BT.db.opts
    for _, h in ipairs(BT.FindItem(id)) do
        local where = BT.OwnedWhere(h.entry)
        if (h.rank == 1 or opts.alertAlts) and (opts.alertOwned or not where or (received and where == "bags")) then
            return h
        end
    end
end

-- Tipo de sitio, nombre y su ID (instanceID en mazmorras y bandas).
local function CurrentPlace()
    local iname, itype, _, _, _, _, _, instanceID = GetInstanceInfo()
    if itype == "party" then return "dungeon", iname, instanceID end
    if itype == "raid" then return "raid", iname, instanceID end
    local zone = GetRealZoneText and GetRealZoneText() or iname
    return "world", zone
end

local function Describe(d, bossName)
    local _, place = CurrentPlace()
    local parts = {}
    local h = d.hit
    parts[#parts + 1] = BT.SLOT[h.slot].name .. " · " .. h.set.name .. (h.rank > 1 and " (alternative)" or "")
    local where = place
    if bossName and bossName ~= "" then where = (where and (where .. " — ") or "") .. bossName end
    if where and where ~= "" then parts[#parts + 1] = "in " .. where end
    return table.concat(parts, "\n")
end

-- Registra el objeto en el Diario aprendido y devuelve el nombre del jefe, si se sabe.
-- En mazmorras solo se guarda el botín de jefes; el de bichos normales, solo si es raro o mejor
-- (va a "Otros"). Fuera de instancias, solo raro o mejor, o si está en tus sets.
local function Learn(id, slotIndex, link)
    local J = BT.Journal
    local t, place, instanceID = CurrentPlace()
    local guid = GetLootSourceInfo and GetLootSourceInfo(slotIndex)
    local boss, isBoss, mob = J.LootBoss(guid)
    local q = BT.Quality(id, link) or 0
    if t == "dungeon" or t == "raid" then
        local key = instanceID or ("n:" .. (place or "?"))
        if isBoss then
            J.RecordLoot(key, place, t == "raid", boss, id)
        elseif q >= 3 then
            J.RecordLoot(key, place, t == "raid", nil, id)
        end
    elseif q >= 3 or #BT.FindItem(id) > 0 then
        J.Learn(id, { t = "world", map = J.PlayerMap(), d = place or "",
            npc = mob and mob.npc, b = (mob and mob.name) or "" })
    end
    return isBoss and boss and boss.name or nil
end

local function Alert(id, extra)
    if not BT.db.opts.popup then return end
    local h = Wants(id, extra and extra.received)
    if not h then return end
    local now = GetTime()
    if recent[id] and now - recent[id] < 20 then return end
    recent[id] = now
    local d = { id = id, slot = h.slot, hit = h }
    d.roll = extra and extra.roll
    d.title = extra and extra.title
    d.sub = Describe(d, extra and extra.boss)
    BT.ShowDrop(d)
end

local function OnLoot()
    if not BT.db then return end
    local n = GetNumLootItems and GetNumLootItems() or 0
    for i = 1, n do
        local link = GetLootSlotLink and GetLootSlotLink(i)
        local id = link and tonumber(link:match("item:(%d+)"))
        if id then
            local boss = Learn(id, i, link)
            if #BT.FindItem(id) > 0 then Alert(id, { boss = boss }) end
        end
    end
    BT.Notify("items")
end

local function OnRoll(rollID)
    if not BT.db or not GetLootRollItemLink then return end
    local link = GetLootRollItemLink(rollID)
    local id = link and tonumber(link:match("item:(%d+)"))
    if id then Alert(id, { roll = true }) end
end

-- Todo lo que recibes (subasta, correo, intercambio, misión, fabricación, tiradas ganadas) sale en el chat.
local SELF_MSGS = { "LOOT_ITEM_SELF", "LOOT_ITEM_PUSHED_SELF", "LOOT_ITEM_CREATED_SELF", "LOOT_ITEM_SELF_MULTIPLE",
    "LOOT_ITEM_PUSHED_SELF_MULTIPLE", "LOOT_ITEM_CREATED_SELF_MULTIPLE" }

-- Mensaje propio: por el GUID del jugador, o (si el motor lo oculta) por el comienzo del texto del juego.
local function IsOwnMessage(text, guid)
    if guid and guid ~= "" then return guid == UnitGUID("player") end
    for _, g in ipairs(SELF_MSGS) do
        local fmt = _G[g]
        local prefix = type(fmt) == "string" and fmt:match("^(.-)%%")
        if prefix and prefix ~= "" and text:sub(1, #prefix) == prefix then return true end
    end
end

local function OnReceive(text, guid)
    if not BT.db then return end
    text, guid = BT.Plain(text), BT.Plain(guid)
    if type(text) ~= "string" or not IsOwnMessage(text, guid) then return end
    local id = tonumber(text:match("item:(%d+)"))
    if id and #BT.FindItem(id) > 0 then Alert(id, { title = "You got your BiS!", received = true }) end
end

-- Opción "Post my BiS in group chat when I enter a dungeon": una vez por entrada (un /reload no repite).
-- Volver a la misma antes de 10 minutos (correr tras morir) no lo repite.
local function Shared(instanceID)
    local last = BT.db.lastShared
    if type(last) ~= "table" or last.id ~= instanceID then return false end
    if last.left then return time() - last.left < 600 end
    return time() - last.at < 4 * 3600
end

local function AutoShare()
    if not BT.db then return end
    local _, itype, _, _, _, _, _, instanceID = GetInstanceInfo()
    if itype ~= "party" and itype ~= "raid" then
        local last = BT.db.lastShared
        if type(last) == "table" then last.left = last.left or time() end
        return
    end
    if not BT.db.opts.autoShare then return end
    if Shared(instanceID) then
        BT.db.lastShared.left = nil
        return
    end
    BT.After(6, function()
        if Shared(instanceID) then return end
        BT.db.lastShared = { id = instanceID, at = time() }
        BT.ShareHere(true)
    end)
end

local f = CreateFrame("Frame")
local function Reg(name) pcall(f.RegisterEvent, f, name) end
Reg("PLAYER_ENTERING_WORLD")
Reg("LOOT_OPENED")
Reg("START_LOOT_ROLL")
Reg("CHAT_MSG_LOOT")
f:SetScript("OnEvent", function(_, event, arg1, _, _, _, _, _, _, _, _, _, _, arg12)
    if event == "PLAYER_ENTERING_WORLD" then
        AutoShare()
    elseif event == "LOOT_OPENED" then
        OnLoot()
    elseif event == "START_LOOT_ROLL" then
        OnRoll(arg1)
    elseif event == "CHAT_MSG_LOOT" then
        OnReceive(arg1, arg12)
    end
end)

-- /bis test
function BT.TestPopup()
    local id, slot, hit
    for _, s in ipairs(BT.SLOTS) do
        local list = BT.ActiveSet().slots[s.id]
        if list and list[1] then
            id, slot = list[1].id, s.id
            hit = { slot = s.id, rank = 1, set = BT.ActiveSet(), entry = list[1] }
            break
        end
    end
    if not id then
        id, slot = 19019, 16 -- objeto de ejemplo
        hit = { slot = 16, rank = 1, set = BT.ActiveSet(), entry = {} }
    end
    local d = { id = id, slot = slot, hit = hit }
    d.sub = Describe(d, "Test boss")
    BT.ShowDrop(d)
end

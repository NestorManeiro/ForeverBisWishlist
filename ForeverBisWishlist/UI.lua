local ADDON, BT = ...
local TMPL = BT.TMPL

local UI = {}
BT.UI = UI

local TIP_BG = "Interface\\Tooltips\\UI-Tooltip-Background"
local TIP_EDGE = "Interface\\Tooltips\\UI-Tooltip-Border"
local QUESTION = "Interface\\Icons\\INV_Misc_QuestionMark"
local ARROW = "Interface\\ChatFrame\\ChatFrameExpandArrow"

------------------------------------------------------------------------
-- Tema oscuro, como la ventana de profesiones del juego: fondo de piedra marrón oscura,
-- bordes dorados apagados y texto claro con buen contraste.
------------------------------------------------------------------------
local INK = { 0.93, 0.91, 0.86 }    -- texto normal
local TITLE = { 1.00, 0.82, 0.00 }  -- títulos (dorado del juego)
local MUTED = { 0.70, 0.66, 0.58 }  -- notas y pistas
local EDGE = { 0.60, 0.48, 0.26, 1 }
local HEX = { good = "4cd44c", bad = "ff5a5a", gold = "ffd100", alt = "8fb8ff", grey = "a9a397", ink = "ece8de" }

local function C(key, s) return "|cff" .. HEX[key] .. s .. "|r" end

-- Sobre fondo oscuro valen los colores de calidad normales del juego.
local function PaperQ(q) return BT.QColor(q) end

local function Ink(fs, color)
    local c = color or INK
    fs:SetTextColor(c[1], c[2], c[3])
    if fs.SetShadowColor then
        fs:SetShadowColor(0, 0, 0, 1)
        fs:SetShadowOffset(1, -1)
    end
    return fs
end

local function Text(parent, font, color)
    return Ink(parent:CreateFontString(nil, "OVERLAY", font or "GameFontNormal"), color)
end

-- Fondo de piedra oscura en mosaico (el de las ventanas del juego), tintado a marrón.
local ROCK = "Interface\\FrameGeneral\\UI-Background-Rock"
local function DarkBG(tex)
    tex:SetTexture(ROCK, "REPEAT", "REPEAT")
    if tex.SetHorizTile then tex:SetHorizTile(true) end
    if tex.SetVertTile then tex:SetVertTile(true) end
    if not tex:GetTexture() then tex:SetColorTexture(0.12, 0.09, 0.07, 1) end
    tex:SetVertexColor(0.42, 0.35, 0.28)
end

-- Panel hundido (zona de listas): más oscuro, con borde fino dorado apagado.
local PANEL_BG = { 0.05, 0.035, 0.025, 0.82 }

-- Fondo del probador según tu raza (como el del juego); si no existe, se queda oscuro.
local function DressingRoomAtlas()
    if not (C_Texture and C_Texture.GetAtlasInfo) then return nil end
    local _, race = UnitRace("player")
    local _, class = UnitClass("player")
    for _, key in ipairs({ race, class }) do
        if key then
            local atlas = "dressingroom-background-" .. strlower(key)
            if C_Texture.GetAtlasInfo(atlas) then return atlas end
        end
    end
end

local frame, model, ed, pr, jr, op, setBtn, bar
local slotButtons = {}
local tabButtons = {}
local selected = 1
local currentTab = "slot"
local pending = false

------------------------------------------------------------------------
-- Piezas de interfaz
------------------------------------------------------------------------
local function Backdrop(f, bg, edge, edgeSize, inset, bgc, edgec)
    f:SetBackdrop({
        bgFile = bg, edgeFile = edge, tile = true, tileSize = 16, edgeSize = edgeSize,
        insets = { left = inset, right = inset, top = inset, bottom = inset },
    })
    if bgc then f:SetBackdropColor(bgc[1], bgc[2], bgc[3], bgc[4]) end
    if edgec then f:SetBackdropBorderColor(edgec[1], edgec[2], edgec[3], edgec[4]) end
end

-- Botón rojo de Blizzard (el de las ventanas del juego).
local function RedButton(parent, w, h, label)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(w, h)
    b:SetText(label or "")
    if h < 24 and b.SetNormalFontObject then
        b:SetNormalFontObject("GameFontNormalSmall")
        b:SetHighlightFontObject("GameFontHighlightSmall")
    end
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    return b
end

local function Edit(parent, w, h, hint)
    local e = CreateFrame("EditBox", nil, parent, TMPL)
    e:SetSize(w, h)
    e:SetAutoFocus(false)
    e:SetFontObject("GameFontHighlightSmall")
    e:SetTextColor(INK[1], INK[2], INK[3])
    e:SetTextInsets(6, 6, 0, 0)
    e:SetMaxLetters(80)
    Backdrop(e, TIP_BG, TIP_EDGE, 8, 2, { 0, 0, 0, 0.65 }, EDGE)
    e.hint = Text(e, "GameFontNormalSmall", MUTED)
    e.hint:SetPoint("LEFT", 7, 0)
    e.hint:SetPoint("RIGHT", -4, 0)
    e.hint:SetJustifyH("LEFT")
    e.hint:SetText(hint or "")
    local function upd(self) self.hint:SetShown(self:GetText() == "" and not self:HasFocus()) end
    e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    e:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    e:HookScript("OnEditFocusGained", upd)
    e:HookScript("OnEditFocusLost", upd)
    e:HookScript("OnTextChanged", upd)
    upd(e)
    return e
end

local function Check(parent, label)
    local c = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    c:SetSize(24, 24)
    c.label = Text(c, "GameFontNormal")
    c.label:SetPoint("LEFT", c, "RIGHT", 2, 1)
    c.label:SetText(label or "")
    return c
end

-- Línea separadora dorada
local function Rule(parent)
    local t = parent:CreateTexture(nil, "ARTWORK")
    t:SetColorTexture(0.75, 0.6, 0.3, 0.45)
    t:SetHeight(1)
    return t
end

local function ItemTooltip(owner, id)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetHyperlink("item:" .. id)
    GameTooltip:Show()
end

-- TryOn con el enlace real; si el motor lo rechaza, se prueba con la apariencia de transfiguración.
local function Preview(id)
    if not model then return end
    local _, link = BT.ItemInfo(id)
    local ok, res = false, nil
    if model.TryOn then ok, res = pcall(model.TryOn, model, link or ("item:" .. id)) end
    if ok and res ~= false then return end
    local TC = C_TransmogCollection
    if TC and TC.GetItemInfo and ItemUtil and ItemUtil.CreateItemTransmogInfo and model.SetItemTransmogInfo then
        local okA, _, sourceID = pcall(TC.GetItemInfo, id)
        if okA and sourceID then
            pcall(model.SetItemTransmogInfo, model, ItemUtil.CreateItemTransmogInfo(sourceID))
        end
    end
end

local function LinkInChat(id)
    local _, link = BT.ItemInfo(id)
    local insert = (ChatFrameUtil and ChatFrameUtil.InsertLink) or ChatEdit_InsertLink
    if link and insert then insert(link) end
end

------------------------------------------------------------------------
-- Menú desplegable propio (como los del juego, sin depender de su API)
------------------------------------------------------------------------
local menu, menuCatcher
local menuRows = {}

local function CloseMenu()
    if menu then menu:Hide() end
    if menuCatcher then menuCatcher:Hide() end
end
UI.CloseMenu = CloseMenu

-- entries: { text=, fn=, checked=, color={r,g,b}, title=true, sep=true }
function UI.Menu(anchor, entries)
    if not menu then
        menuCatcher = CreateFrame("Button", nil, UIParent)
        menuCatcher:SetAllPoints(UIParent)
        menuCatcher:SetFrameStrata("FULLSCREEN")
        menuCatcher:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        menuCatcher:SetScript("OnClick", CloseMenu)
        menu = CreateFrame("Frame", nil, UIParent, TMPL)
        menu:SetFrameStrata("FULLSCREEN_DIALOG")
        Backdrop(menu, "Interface\\DialogFrame\\UI-DialogBox-Background-Dark", TIP_EDGE, 14, 4,
            { 0.12, 0.09, 0.05, 0.98 }, { 0.9, 0.7, 0.25, 1 })
        menu:EnableMouse(true)
    end
    -- como mínimo, tan ancho como el botón que lo abre
    local y, w = 8, math.max(200, anchor.GetWidth and (anchor:GetWidth() or 0) or 0)
    for i, e in ipairs(entries) do
        local r = menuRows[i]
        if not r then
            r = CreateFrame("Button", nil, menu)
            r.t = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            r.t:SetPoint("LEFT", 24, 0)
            r.t:SetJustifyH("LEFT")
            r.check = r:CreateTexture(nil, "OVERLAY")
            r.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
            r.check:SetSize(18, 18)
            r.check:SetPoint("LEFT", 3, 0)
            r.hl = r:CreateTexture(nil, "HIGHLIGHT")
            r.hl:SetColorTexture(1, 0.82, 0, 0.25)
            r.hl:SetAllPoints()
            r.line = r:CreateTexture(nil, "ARTWORK")
            r.line:SetColorTexture(0.9, 0.7, 0.25, 0.6)
            r.line:SetHeight(1)
            r.line:SetPoint("BOTTOMLEFT", 4, 0)
            r.line:SetPoint("BOTTOMRIGHT", -4, 0)
            menuRows[i] = r
        end
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 8, -y)
        r:SetPoint("RIGHT", menu, "RIGHT", -8, 0)
        -- separadores y títulos llevan línea debajo
        r.line:SetShown((e.sep or e.title) and true or false)
        r.t:SetShown(not e.sep)
        r.check:SetShown(e.checked and true or false)
        r:EnableMouse(not e.sep and not e.title)
        local h = e.sep and 9 or (e.title and 24 or 22)
        r:SetHeight(h)
        if not e.sep then
            r.t:SetFontObject(e.title and "GameFontNormal" or "GameFontHighlight")
            r.t:ClearAllPoints()
            r.t:SetPoint("LEFT", e.title and 4 or 24, 0)
            r.t:SetText(e.text or "")
            local c = (e.title or e.checked) and { 1, 0.82, 0 } or e.color or { 1, 1, 1 }
            r.t:SetTextColor(c[1], c[2], c[3])
            w = math.max(w, (r.t:GetStringWidth() or 0) + 48)
        end
        r:SetScript("OnClick", function()
            CloseMenu()
            if e.fn then e.fn() end
        end)
        r:Show()
        y = y + h
    end
    for k = #entries + 1, #menuRows do menuRows[k]:Hide() end
    menu:SetSize(w, y + 8)
    menu:ClearAllPoints()
    menu:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
    menuCatcher:Show()
    menu:Show()
end

------------------------------------------------------------------------
-- Diálogos (nombre de set / confirmar)
------------------------------------------------------------------------
local function PopupEditBox(self)
    return (self.GetEditBox and self:GetEditBox()) or self.editBox or self.EditBox
end

StaticPopupDialogs["BISTOME_INPUT"] = {
    text = "%s",
    button1 = ACCEPT or "Accept",
    button2 = CANCEL or "Cancel",
    hasEditBox = 1,
    maxLetters = 32,
    timeout = 0,
    whileDead = 1,
    hideOnEscape = 1,
    preferredIndex = 3,
    OnShow = function(self)
        local eb = PopupEditBox(self)
        if eb then
            eb:SetText(UI.inputDefault or "")
            eb:HighlightText()
        end
    end,
    OnAccept = function(self)
        local eb = PopupEditBox(self)
        if eb and UI.inputCb then UI.inputCb(eb:GetText()) end
    end,
    EditBoxOnEnterPressed = function(self)
        local p = self:GetParent()
        if UI.inputCb then UI.inputCb(self:GetText()) end
        p:Hide()
    end,
    EditBoxOnEscapePressed = function(self) self:GetParent():Hide() end,
}

StaticPopupDialogs["BISTOME_CONFIRM"] = {
    text = "%s",
    button1 = YES or "Yes",
    button2 = NO or "No",
    timeout = 0,
    whileDead = 1,
    hideOnEscape = 1,
    preferredIndex = 3,
    OnAccept = function() if UI.confirmCb then UI.confirmCb() end end,
}

local function AskName(prompt, default, cb)
    UI.inputDefault, UI.inputCb = default, cb
    StaticPopup_Show("BISTOME_INPUT", prompt)
end

local function Confirm(prompt, cb)
    UI.confirmCb = cb
    StaticPopup_Show("BISTOME_CONFIRM", prompt)
end

-- Ventana con un cuadro de texto grande: para pegar listas o copiar datos.
local dlg
function UI.TextDialog(title, hint, text, acceptLabel, onAccept)
    if not dlg then
        dlg = CreateFrame("Frame", "BisTomeTextDialog", UIParent, TMPL)
        dlg:SetSize(520, 360)
        dlg:SetPoint("CENTER", 0, 20)
        dlg:SetFrameStrata("FULLSCREEN_DIALOG")
        dlg:EnableMouse(true)
        dlg:SetMovable(true)
        dlg:RegisterForDrag("LeftButton")
        dlg:SetScript("OnDragStart", dlg.StartMoving)
        dlg:SetScript("OnDragStop", dlg.StopMovingOrSizing)
        dlg:SetBackdrop({
            edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border",
            tile = true, tileSize = 32, edgeSize = 32,
            insets = { left = 11, right = 12, top = 12, bottom = 11 },
        })
        local paper = dlg:CreateTexture(nil, "BACKGROUND", nil, -7)
        paper:SetPoint("TOPLEFT", 10, -10)
        paper:SetPoint("BOTTOMRIGHT", -10, 10)
        DarkBG(paper)
        dlg:Hide()
        tinsert(UISpecialFrames, "BisTomeTextDialog")

        dlg.title = Text(dlg, "GameFontNormalLarge", TITLE)
        dlg.title:SetPoint("TOPLEFT", 24, -22)
        dlg.hint = Text(dlg, "GameFontNormalSmall", MUTED)
        dlg.hint:SetPoint("TOPLEFT", 24, -48)
        dlg.hint:SetWidth(470)
        dlg.hint:SetHeight(30)
        dlg.hint:SetJustifyH("LEFT")
        dlg.hint:SetJustifyV("TOP")

        local box = CreateFrame("Frame", nil, dlg, TMPL)
        box:SetPoint("TOPLEFT", 20, -82)
        box:SetPoint("BOTTOMRIGHT", -20, 52)
        Backdrop(box, TIP_BG, TIP_EDGE, 10, 3, { 0.08, 0.06, 0.04, 0.85 }, EDGE)

        local scroll = CreateFrame("ScrollFrame", "BisTomeTextScroll", box, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", 8, -8)
        scroll:SetPoint("BOTTOMRIGHT", -28, 8)
        local eb = CreateFrame("EditBox", nil, scroll)
        eb:SetMultiLine(true)
        eb:SetAutoFocus(false)
        eb:SetFontObject("ChatFontNormal")
        eb:SetWidth(440)
        eb:SetMaxLetters(0)
        eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        eb:SetScript("OnTextChanged", function(self)
            if ScrollingEdit_OnTextChanged then ScrollingEdit_OnTextChanged(self, scroll) end
        end)
        eb:SetScript("OnCursorChanged", function(self, x, y, w, h)
            if ScrollingEdit_OnCursorChanged then ScrollingEdit_OnCursorChanged(self, x, y, w, h) end
        end)
        scroll:SetScrollChild(eb)
        scroll:EnableMouse(true)
        scroll:SetScript("OnMouseDown", function() eb:SetFocus() end)
        dlg.eb = eb

        dlg.accept = RedButton(dlg, 130, 24, "Accept")
        dlg.accept:SetPoint("BOTTOMRIGHT", -150, 20)
        dlg.accept:SetScript("OnClick", function()
            local cb = dlg.onAccept
            if cb and cb(dlg.eb:GetText()) == false then return end
            dlg:Hide()
        end)
        dlg.close = RedButton(dlg, 110, 24, "Cancel")
        dlg.close:SetPoint("BOTTOMRIGHT", -26, 20)
        dlg.close:SetScript("OnClick", function() dlg:Hide() end)
    end

    dlg.title:SetText(title or "")
    dlg.hint:SetText(hint or "")
    dlg.onAccept = onAccept
    dlg.accept:SetText(acceptLabel or "Accept")
    dlg.close:SetText(onAccept and "Cancel" or "Close")
    dlg.accept:SetShown(onAccept ~= nil)
    dlg.eb:SetText(text or "")
    dlg:Show()
    dlg.eb:SetFocus()
    if text and text ~= "" and dlg.eb.HighlightText then dlg.eb:HighlightText() end
end

------------------------------------------------------------------------
-- Ranuras del muñeco
------------------------------------------------------------------------
local function AddFromCursor(id)
    local ctype, itemID = GetCursorInfo()
    if ctype ~= "item" then return false end
    ClearCursor()
    local _, msg = BT.AddItem(id, itemID)
    if msg then BT.Print(msg) end
    UI.SelectSlot(id)
    return true
end

local function UpdateSlotButton(b)
    local id = b.def.id
    local list = BT.ActiveSet().slots[id]
    local e = list and list[1]
    if e then
        local _, _, q, icon = BT.ItemInfo(e.id)
        local owned = BT.OwnedWhere(e)
        b.icon:SetTexture(icon or QUESTION)
        b.icon:SetDesaturated(not owned)
        local v = owned and 1 or 0.65
        b.icon:SetVertexColor(v, v, v)
        b:SetBackdropBorderColor(BT.QColor(q))
        b.check:SetShown(owned and true or false)
        b.count:SetText(#list > 1 and ("+" .. (#list - 1)) or "")
    else
        b.icon:SetTexture(b.emptyTex or QUESTION)
        b.icon:SetDesaturated(false)
        b.icon:SetVertexColor(0.75, 0.75, 0.75)
        b:SetBackdropBorderColor(0.45, 0.35, 0.2, 1)
        b.check:Hide()
        b.count:SetText("")
    end
    b.sel:SetShown(selected == id)
end

local function MakeSlotButton(parent, def)
    local b = CreateFrame("Button", nil, parent, TMPL)
    b.def = def
    b:SetSize(40, 40)
    Backdrop(b, TIP_BG, TIP_EDGE, 10, 3, { 0.05, 0.04, 0.03, 0.95 }, { 0.45, 0.35, 0.2, 1 })
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 3, -3)
    b.icon:SetPoint("BOTTOMRIGHT", -3, 3)
    b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    b.hl = b:CreateTexture(nil, "HIGHLIGHT")
    b.hl:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
    b.hl:SetAllPoints()
    b.hl:SetBlendMode("ADD")
    b.sel = b:CreateTexture(nil, "OVERLAY")
    b.sel:SetTexture("Interface\\Buttons\\CheckButtonHilight")
    b.sel:SetPoint("TOPLEFT", -6, 6)
    b.sel:SetPoint("BOTTOMRIGHT", 6, -6)
    b.sel:SetBlendMode("ADD")
    b.sel:Hide()
    b.check = b:CreateTexture(nil, "OVERLAY")
    b.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    b.check:SetSize(22, 22)
    b.check:SetPoint("BOTTOMRIGHT", 5, -5)
    b.check:SetVertexColor(0.3, 1, 0.3)
    b.check:Hide()
    b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    b.count:SetPoint("TOPLEFT", 3, -3)
    b.count:SetTextColor(0.6, 0.85, 1)

    local ok, _, tex = pcall(GetInventorySlotInfo, def.key)
    if ok then b.emptyTex = tex end

    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")
    b:SetScript("OnClick", function(_, btn)
        if AddFromCursor(def.id) then return end
        local list = BT.ActiveSet().slots[def.id]
        if btn == "RightButton" then
            if list and list[1] then Preview(list[1].id) end
        else
            if currentTab ~= "slot" and currentTab ~= "journal" then UI.SetTab("slot") end
            UI.SelectSlot(def.id)
        end
    end)
    b:SetScript("OnReceiveDrag", function() AddFromCursor(def.id) end)
    b:SetScript("OnEnter", function(self)
        local list = BT.ActiveSet().slots[def.id]
        if list and list[1] then
            ItemTooltip(self, list[1].id)
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine("Click: view the slot · Right-click: preview on the character", 0.6, 0.6, 0.6)
            GameTooltip:Show()
        else
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(def.name, 1, 0.82, 0)
            GameTooltip:AddLine("Empty. Click to choose what you want here,", 0.8, 0.8, 0.8)
            GameTooltip:AddLine("or drag an item from your bags.", 0.8, 0.8, 0.8)
            GameTooltip:Show()
        end
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return b
end

------------------------------------------------------------------------
-- Pestaña Ranura: lo que quieres en la ranura seleccionada
------------------------------------------------------------------------
local rows = {}

local function RowEntry(row)
    local list = BT.ActiveSet().slots[selected]
    return list and list[row.index]
end

-- Colores de cada tipo de origen, oscurecidos para leerse sobre papel.
local SOURCE_HEX = {
    quest = "ffd100", dungeon = "5fb4ff", raid = "ff8a3d", ah = "6bdc6b", prof = "c79bff",
    vendor = "ffb066", pvp = "ff6060", world = "9ad68a", other = "c0c0c0",
}

-- "Mazmorra: Barrow Deeps — Rey del Túmulo", con el tipo en su color. Solo lectura.
function UI.SourceLine(src)
    if not src then return C("grey", "Unknown source") end
    local t = BT.SourceType(src.t)
    local txt = "|cff" .. (SOURCE_HEX[src.t] or HEX.grey) .. (t and t.label or "Source") .. "|r"
    local rest = {}
    if src.d and src.d ~= "" then rest[#rest + 1] = src.d end
    if src.b and src.b ~= "" then rest[#rest + 1] = src.b end
    if #rest > 0 then txt = txt .. C("ink", ": " .. table.concat(rest, " — ")) end
    return txt
end

local ROW_H, ROW_GAP = 64, 3

local function MakeRow(i)
    local row = CreateFrame("Frame", nil, ed, TMPL)
    row.index = i
    row:SetHeight(ROW_H)
    row:SetPoint("TOPLEFT", ed, "TOPLEFT", 0, -(66 + (i - 1) * (ROW_H + ROW_GAP)))
    row:SetPoint("RIGHT", ed, "RIGHT", 0, 0)
    Backdrop(row, TIP_BG, TIP_EDGE, 10, 3, { 1, 1, 1, 0.04 }, { 0.42, 0.34, 0.2, 0.9 })

    -- icono con marco del color de la calidad
    row.iconBtn = CreateFrame("Button", nil, row, TMPL)
    row.iconBtn:SetSize(42, 42)
    row.iconBtn:SetPoint("LEFT", 6, 0)
    Backdrop(row.iconBtn, nil, TIP_EDGE, 10, 2, nil, { 0.5, 0.5, 0.5, 1 })
    row.icon = row.iconBtn:CreateTexture(nil, "ARTWORK")
    row.icon:SetPoint("TOPLEFT", 3, -3)
    row.icon:SetPoint("BOTTOMRIGHT", -3, 3)
    row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    row.iconBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row.iconBtn:SetScript("OnEnter", function(self)
        local e = RowEntry(row)
        if not e then return end
        ItemTooltip(self, e.id)
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Right-click: preview on the character · Shift-click: link", 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    row.iconBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row.iconBtn:SetScript("OnClick", function(_, btn)
        local e = RowEntry(row)
        if not e then return end
        if btn == "RightButton" then
            Preview(e.id)
        elseif IsModifiedClick and IsModifiedClick("CHATLINK") then
            LinkInChat(e.id)
        end
    end)

    row.rank = Text(row, "GameFontNormalSmall")
    row.rank:SetPoint("TOPLEFT", 58, -10)

    row.name = Text(row, "GameFontNormal")
    row.name:SetPoint("LEFT", row.rank, "RIGHT", 6, 0)
    row.name:SetPoint("RIGHT", row, "RIGHT", -70, 0)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)

    row.source = Text(row, "GameFontNormalSmall")
    row.source:SetPoint("TOPLEFT", 58, -30)
    row.source:SetPoint("RIGHT", row, "RIGHT", -70, 0)
    row.source:SetJustifyH("LEFT")
    row.source:SetWordWrap(false)

    row.state = Text(row, "GameFontNormalSmall")
    row.state:SetPoint("BOTTOMLEFT", 58, 11)

    row.got = Check(row, "")
    row.got:SetSize(20, 20)
    row.got:SetPoint("LEFT", row.state, "RIGHT", 10, 0)
    row.got.label:SetFontObject("GameFontNormalSmall")
    Ink(row.got.label, MUTED)
    row.got.label:SetText("I have it")
    row.got:SetScript("OnClick", function(self)
        local e = RowEntry(row)
        if e then
            e.got = self:GetChecked() and true or nil
            BT.Notify("data")
        end
    end)
    row.got:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("I have it", 1, 0.82, 0)
        GameTooltip:AddLine("Check it if you have it on another character", 0.8, 0.8, 0.8)
        GameTooltip:AddLine("or outside your bags and bank.", 0.8, 0.8, 0.8)
        GameTooltip:Show()
    end)
    row.got:SetScript("OnLeave", function() GameTooltip:Hide() end)

    row.up = CreateFrame("Button", nil, row)
    row.up:SetSize(22, 22)
    row.up:SetPoint("TOPRIGHT", -32, -4)
    row.up:SetNormalTexture("Interface\\Buttons\\UI-ScrollBar-ScrollUpButton-Up")
    row.up:SetPushedTexture("Interface\\Buttons\\UI-ScrollBar-ScrollUpButton-Down")
    row.up:SetHighlightTexture("Interface\\Buttons\\UI-ScrollBar-ScrollUpButton-Highlight")
    row.up:SetScript("OnClick", function() BT.MoveItem(selected, i, -1) end)
    row.up:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText(i == 2 and "Make it your BiS" or "Move up the list", 1, 0.82, 0)
        GameTooltip:Show()
    end)
    row.up:SetScript("OnLeave", function() GameTooltip:Hide() end)

    row.down = CreateFrame("Button", nil, row)
    row.down:SetSize(22, 22)
    row.down:SetPoint("BOTTOMRIGHT", -32, 4)
    row.down:SetNormalTexture("Interface\\Buttons\\UI-ScrollBar-ScrollDownButton-Up")
    row.down:SetPushedTexture("Interface\\Buttons\\UI-ScrollBar-ScrollDownButton-Down")
    row.down:SetHighlightTexture("Interface\\Buttons\\UI-ScrollBar-ScrollDownButton-Highlight")
    row.down:SetScript("OnClick", function() BT.MoveItem(selected, i, 1) end)
    row.down:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("Move down the list", 1, 0.82, 0)
        GameTooltip:Show()
    end)
    row.down:SetScript("OnLeave", function() GameTooltip:Hide() end)

    row.remove = CreateFrame("Button", nil, row, "UIPanelCloseButton")
    row.remove:SetSize(24, 24)
    row.remove:SetPoint("RIGHT", -4, 0)
    row.remove:SetScript("OnClick", function() BT.RemoveItem(selected, i) end)
    row.remove:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("Remove from the list", 1, 0.82, 0)
        GameTooltip:Show()
    end)
    row.remove:HookScript("OnLeave", function() GameTooltip:Hide() end)

    row:EnableMouse(true)
    row:SetScript("OnReceiveDrag", function() AddFromCursor(selected) end)
    rows[i] = row
    return row
end

local function UpdateRow(i)
    local row = rows[i] or MakeRow(i)
    local list = BT.ActiveSet().slots[selected]
    local e = list and list[i]
    if not e then
        row:Hide()
        return
    end
    row:Show()

    local name, _, q, icon = BT.ItemInfo(e.id)
    row.icon:SetTexture(icon or QUESTION)
    row.iconBtn:SetBackdropBorderColor(BT.QColor(q))
    row.name:SetText(name or ("Item " .. e.id))
    row.name:SetTextColor(PaperQ(q))
    row.rank:SetText(i == 1 and (BT.STAR .. " " .. C("gold", "BiS")) or C("alt", "Alt. " .. (i - 1)))
    row.source:SetText(UI.SourceLine(BT.ResolveSource(e)))

    local where = BT.OwnedWhere(e)
    row.state:SetText(where and C("good", "You have it: " .. BT.OWNED_TXT[where]) or C("bad", "Missing"))
    row.got:SetChecked(e.got and true or false)
    row.got:SetShown(where == nil or where == "manual")
    row.up:SetShown(i > 1)
    row.down:SetShown(i < #list)
end

local function DoAdd()
    local id = BT.ParseItem(UI.addBox:GetText())
    local ok, msg = BT.AddItem(selected, id)
    if msg then BT.Print(msg) end
    if ok then
        UI.addBox:SetText("")
        UI.addBox:ClearFocus()
    end
end

local function OpenJournalForSlot()
    BT.db.opts.journalOnlySlot = true
    UI.SetTab("journal")
end

local BuildEnchantView, RefreshEnchantView, ev

local function BuildEditor(parent)
    ed = CreateFrame("Frame", nil, parent)
    ed:SetPoint("TOPLEFT", parent, "TOPLEFT", 8, -34)
    ed:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -8, 6)

    ed.icon = ed:CreateTexture(nil, "ARTWORK")
    ed.icon:SetSize(26, 26)
    ed.icon:SetPoint("TOPLEFT", 0, -2)
    ed.title = Text(ed, "GameFontNormalLarge", TITLE)
    ed.title:SetPoint("TOPLEFT", ed.icon, "TOPRIGHT", 6, 0)
    ed.sub = Text(ed, "GameFontNormalSmall", MUTED)
    ed.sub:SetPoint("TOPLEFT", ed.title, "BOTTOMLEFT", 0, -3)
    ed.sub:SetPoint("RIGHT", ed, "RIGHT", -250, 0)
    ed.sub:SetJustifyH("LEFT")
    ed.sub:SetWordWrap(true)
    ed.sub:SetSpacing(2)
    ed.ench = Text(ed, "GameFontNormalSmall", MUTED)
    ed.ench:SetPoint("TOPLEFT", 0, -50)
    ed.ench:SetPoint("RIGHT", ed, "RIGHT", 0, 0)
    ed.ench:SetJustifyH("LEFT")
    ed.ench:SetWordWrap(false)

    local pick = RedButton(ed, 140, 24, "Find items")
    pick:SetPoint("TOPRIGHT", 0, -4)
    pick:SetScript("OnClick", OpenJournalForSlot)
    ed.pick = pick
    ed.enchBtn = RedButton(ed, 96, 24, "Enchants")
    ed.enchBtn:SetPoint("RIGHT", pick, "LEFT", -4, 0)
    ed.enchBtn:SetScript("OnClick", function()
        UI.enchMode = not UI.enchMode
        UI.RefreshEditor()
    end)

    -- Estado vacío: qué hacer cuando la ranura no tiene nada.
    ed.empty = CreateFrame("Frame", nil, ed)
    ed.empty:SetPoint("TOPLEFT", 0, -78)
    ed.empty:SetPoint("RIGHT", 0, 0)
    ed.empty:SetHeight(160)
    local et = Text(ed.empty, "GameFontNormalLarge", TITLE)
    et:SetPoint("TOP", 0, -14)
    et:SetText("You haven't picked anything here yet")
    ed.empty.text = Text(ed.empty, "GameFontNormal", MUTED)
    ed.empty.text:SetPoint("TOP", et, "BOTTOM", 0, -8)
    ed.empty.text:SetWidth(360)
    ed.empty.text:SetSpacing(3)
    local eb = RedButton(ed.empty, 200, 26, "Find items")
    eb:SetPoint("TOP", ed.empty.text, "BOTTOM", 0, -12)
    eb:SetScript("OnClick", OpenJournalForSlot)

    -- Pie: añadir a mano por ID o enlace (lo secundario, abajo)
    local addLabel = Text(ed, "GameFontNormalSmall", MUTED)
    addLabel:SetPoint("BOTTOMLEFT", 0, 6)
    addLabel:SetText("Add by ID or link:")
    UI.addBox = Edit(ed, 170, 22, "ID, link or drag")
    UI.addBox:SetPoint("LEFT", addLabel, "RIGHT", 6, 0)
    UI.addBox:SetScript("OnEnterPressed", function() DoAdd() end)
    local add = RedButton(ed, 70, 22, "Add")
    add:SetPoint("LEFT", UI.addBox, "RIGHT", 4, 0)
    add:SetScript("OnClick", DoAdd)
    ed.footer = { addLabel, UI.addBox, add }

    ed:EnableMouse(true)
    ed:SetScript("OnReceiveDrag", function() AddFromCursor(selected) end)
    ed:SetScript("OnMouseUp", function() AddFromCursor(selected) end)

    for i = 1, BT.MAX_PER_SLOT do MakeRow(i) end
    BuildEnchantView(ed)
end

function UI.RefreshEditor()
    if not ed then return end
    local def = BT.SLOT[selected]
    ed.title:SetText(def.name)
    local b = slotButtons[selected]
    ed.icon:SetTexture(b and b.emptyTex or QUESTION)
    local list = BT.ActiveSet().slots[selected]
    local n = list and #list or 0
    local enchMode = UI.enchMode and true or false
    ed.enchBtn:Show()
    ed.enchBtn:SetText(enchMode and "Items" or "Enchants")
    local sub = n == 0 and "What you want to get for this slot"
        or ("BiS first, then alts (" .. n .. " of " .. BT.MAX_PER_SLOT .. ")")
    local ench = BT.SlotEnchants(selected)[1]
    ed.ench:SetText(ench and ("Enchant: " .. C("good", BT.EnchantName(ench))
        .. (BT.EnchantApplied(selected) and C("grey", " (applied)") or "")) or "")
    ed.ench:SetShown(ench and not enchMode)
    if enchMode then sub = "Pick a BiS enchant and up to two alternatives." end
    ed.sub:SetText(sub)
    ev:SetShown(enchMode)
    for _, f in ipairs(ed.footer) do f:SetShown(not enchMode) end
    if enchMode then
        ed.empty:Hide()
        for i = 1, BT.MAX_PER_SLOT do if rows[i] then rows[i]:Hide() end end
        RefreshEnchantView()
        return
    end
    ed.empty:SetShown(n == 0)
    ed.empty.text:SetText("Press \"Find items\" to choose what you want for your " .. strlower(def.name)
        .. " (dungeons, raids, quests or any item in the game), or drag one here from your bags.")
    for i = 1, BT.MAX_PER_SLOT do UpdateRow(i) end
end

------------------------------------------------------------------------
-- Listas con desplazamiento (Progreso y Diario comparten el estilo de fila)
------------------------------------------------------------------------
-- Fila de lista. Las que se pueden pulsar son "fichas": recuadro con borde, resaltado al pasar
-- el ratón y flecha si llevan a otra lista. Las cabeceras y etiquetas van sin recuadro.
local CARD_BG = { 1, 1, 1, 0.035 }
local CARD_HOVER = { 1, 0.82, 0, 0.12 }
local CARD_EDGE = { 0.42, 0.34, 0.2, 0.9 }
local CARD_EDGE_HOVER = { 0.95, 0.75, 0.3, 1 }

local function CardColors(r, hover)
    if r.tint and not hover then
        -- fila marcada (por ejemplo, consumible ya en tu lista): fondo verde
        r:SetBackdropColor(0.2, 0.6, 0.2, 0.18)
        r:SetBackdropBorderColor(0.3, 0.8, 0.3, 1)
        return
    end
    local bg, edge = hover and CARD_HOVER or CARD_BG, hover and CARD_EDGE_HOVER or CARD_EDGE
    r:SetBackdropColor(bg[1], bg[2], bg[3], bg[4])
    r:SetBackdropBorderColor(edge[1], edge[2], edge[3], edge[4])
end

local function ListRow(parent)
    local r = CreateFrame("Button", nil, parent, TMPL)
    Backdrop(r, TIP_BG, TIP_EDGE, 10, 3, CARD_BG, CARD_EDGE)
    r.iconFrame = CreateFrame("Frame", nil, r, TMPL)
    r.iconFrame:SetSize(24, 24)
    Backdrop(r.iconFrame, nil, TIP_EDGE, 8, 2, nil, EDGE)
    r.icon = r.iconFrame:CreateTexture(nil, "ARTWORK")
    r.icon:SetPoint("TOPLEFT", 3, -3)
    r.icon:SetPoint("BOTTOMRIGHT", -3, 3)
    r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    r.text = Text(r, "GameFontNormal")
    r.text:SetJustifyH("LEFT")
    r.text:SetWordWrap(false)
    r.right = Text(r, "GameFontNormalSmall", MUTED)
    r.right:SetJustifyH("RIGHT")
    r.arrow = r:CreateTexture(nil, "OVERLAY")
    r.arrow:SetTexture(ARROW)
    r.arrow:SetSize(14, 14)
    r.arrow:SetPoint("RIGHT", -8, 0)
    r.arrow:SetVertexColor(1, 0.82, 0)
    r.line = Rule(r)
    r.line:SetPoint("BOTTOMLEFT", 0, 0)
    r.line:SetPoint("BOTTOMRIGHT", 0, 0)
    r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r:SetScript("OnEnter", function(self)
        if self.card then CardColors(self, true) end
        if self.itemID then
            ItemTooltip(self, self.itemID)
        elseif self.spellID then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetSpellByID(self.spellID)
            GameTooltip:Show()
        end
    end)
    r:SetScript("OnLeave", function(self)
        if self.card then CardColors(self, false) end
        GameTooltip:Hide()
    end)
    r:SetScript("OnClick", function(self, btn)
        if self.onClick then self.onClick(btn) end
    end)
    return r
end

-- Coloca filas una tras otra; devuelve un "escritor" para no repetir código.
local GAP = 3
local function ListWriter(child, pool)
    local w = { y = 2, n = 0 }
    function w.row(height, text, right, onClick, itemID, icon, indent, altQ)
        w.n = w.n + 1
        local r = pool[w.n]
        if not r then
            r = ListRow(child)
            pool[w.n] = r
        end
        local card = onClick ~= nil or itemID ~= nil
        r.card = card
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", child, "TOPLEFT", 4, -w.y)
        r:SetPoint("TOPRIGHT", child, "TOPRIGHT", -4, -w.y)
        r:SetHeight(height)
        r:Show()
        r.itemID, r.onClick = itemID, onClick
        r.spellID = nil
        r.tint = nil
        r:EnableMouse(card)
        if card then
            CardColors(r, false)
        else
            r:SetBackdropColor(0, 0, 0, 0)
            r:SetBackdropBorderColor(0, 0, 0, 0)
        end
        -- flecha solo en las que llevan a otra lista (no en objetos)
        local nav = onClick ~= nil and itemID == nil
        r.arrow:SetShown(nav)
        r.line:Hide()
        r.text:SetFontObject("GameFontNormal")
        Ink(r.text)
        r.iconFrame:SetShown(icon ~= nil)
        r.text:ClearAllPoints()
        r.right:ClearAllPoints()
        r.right:SetPoint("RIGHT", nav and -26 or -8, 0)
        indent = indent or 8
        if icon then
            r.iconFrame:ClearAllPoints()
            r.iconFrame:SetPoint("LEFT", indent, 0)
            r.icon:SetTexture(icon)
            if itemID then
                local _, _, q = BT.ItemInfo(itemID)
                r.iconFrame:SetBackdropBorderColor(BT.QColor(q or altQ))
            else
                r.iconFrame:SetBackdropBorderColor(EDGE[1], EDGE[2], EDGE[3], EDGE[4])
            end
            r.text:SetPoint("LEFT", indent + 32, 0)
        else
            r.text:SetPoint("LEFT", indent, 0)
        end
        r.text:SetPoint("RIGHT", r.right, "LEFT", -6, 0)
        r.text:SetText(text or "")
        r.right:SetText(right or "")
        w.y = w.y + height + (card and GAP or 0)
        return r
    end
    function w.header(text, color)
        w.y = w.y + 6
        local r = w.row(24, text, nil, nil, nil, nil, 10)
        r:SetBackdropColor(0.22, 0.15, 0.08, 0.95)
        r:SetBackdropBorderColor(EDGE[1], EDGE[2], EDGE[3], EDGE[4])
        Ink(r.text, color or TITLE)
        w.y = w.y + 4
        return r
    end
    function w.finish()
        for k = w.n + 1, #pool do
            pool[k]:Hide()
        end
        child:SetHeight(math.max(w.y, 10))
    end
    return w
end

local function ScrollList(parent, name, top)
    local scroll = CreateFrame("ScrollFrame", name, parent, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 0, top)
    scroll:SetPoint("BOTTOMRIGHT", -24, 0)
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(388, 10)
    scroll:SetScrollChild(child)
    return child
end

local function ItemLabel(id, alt, altQ)
    local name, _, q = BT.ItemInfo(id)
    q = q or altQ
    local r, g, b = PaperQ(q)
    return BT.Hex(r, g, b) .. (name or alt or ("Item " .. id)) .. "|r"
end

------------------------------------------------------------------------
-- Pestaña Ranura, vista de encantamientos: hasta 3 en orden (el primero es el BiS) y la lista
-- de los posibles para esa ranura.
------------------------------------------------------------------------
local evChild
local evPool, evCards = {}, {}

-- "4x Large Brilliant Shard, 2x Righteous Orb" (nombres del juego, en el idioma del jugador)
local function ReagentText(e)
    if not e or not e.reagents or #e.reagents == 0 then return "" end
    local parts = {}
    for _, r in ipairs(e.reagents) do
        local name = BT.ItemInfo(r[1])
        parts[#parts + 1] = r[2] .. "x " .. (name or ("item " .. r[1]))
    end
    return table.concat(parts, ", ")
end
UI.ReagentText = ReagentText

-- "~12g 40s" con precios de Auctionator ("+" si a algún material le falta precio); "" sin Auctionator.
local function CostText(spell)
    local cost, missing = BT.EnchantCost(spell)
    if not cost or (cost == 0 and missing > 0) then return "" end
    return "~" .. BT.Money(cost) .. (missing > 0 and "+" or "")
end

local function MakeEnchantCard(i)
    local c = CreateFrame("Frame", nil, ev, TMPL)
    c:SetHeight(48)
    c:SetPoint("TOPLEFT", 0, -(22 + (i - 1) * 52))
    c:SetPoint("RIGHT", ev, "RIGHT", 0, 0)
    Backdrop(c, TIP_BG, TIP_EDGE, 10, 3, { 1, 1, 1, 0.04 }, { 0.42, 0.34, 0.2, 0.9 })
    c.rank = Text(c, "GameFontNormalSmall")
    c.rank:SetPoint("TOPLEFT", 10, -8)
    c.name = Text(c, "GameFontNormal", { 0.3, 1, 0.3 })
    c.name:SetPoint("LEFT", c.rank, "RIGHT", 6, 0)
    c.name:SetPoint("RIGHT", c, "RIGHT", -70, 0)
    c.name:SetJustifyH("LEFT")
    c.name:SetWordWrap(false)
    c.reag = Text(c, "GameFontNormalSmall", MUTED)
    c.reag:SetPoint("TOPLEFT", 10, -28)
    c.reag:SetPoint("RIGHT", c, "RIGHT", -110, 0)
    c.reag:SetJustifyH("LEFT")
    c.reag:SetWordWrap(false)
    c.applied = Check(c, "")
    c.applied:SetSize(20, 20)
    c.applied:SetPoint("BOTTOMRIGHT", -34, 4)
    c.applied.label:ClearAllPoints()
    c.applied.label:SetPoint("RIGHT", c.applied, "LEFT", -2, 1)
    c.applied.label:SetFontObject("GameFontNormalSmall")
    Ink(c.applied.label, MUTED)
    c.applied.label:SetText("Applied")
    c.applied:SetScript("OnClick", function(self) BT.SetEnchantApplied(selected, self:GetChecked()) end)
    c.up = CreateFrame("Button", nil, c)
    c.up:SetSize(20, 20)
    c.up:SetPoint("TOPRIGHT", -34, -3)
    c.up:SetNormalTexture("Interface\\Buttons\\UI-ScrollBar-ScrollUpButton-Up")
    c.up:SetPushedTexture("Interface\\Buttons\\UI-ScrollBar-ScrollUpButton-Down")
    c.up:SetHighlightTexture("Interface\\Buttons\\UI-ScrollBar-ScrollUpButton-Highlight")
    c.up:SetScript("OnClick", function() BT.MoveEnchant(selected, i, -1) end)
    c.down = CreateFrame("Button", nil, c)
    c.down:SetSize(20, 20)
    c.down:SetPoint("TOPRIGHT", -54, -3)
    c.down:SetNormalTexture("Interface\\Buttons\\UI-ScrollBar-ScrollDownButton-Up")
    c.down:SetPushedTexture("Interface\\Buttons\\UI-ScrollBar-ScrollDownButton-Down")
    c.down:SetHighlightTexture("Interface\\Buttons\\UI-ScrollBar-ScrollDownButton-Highlight")
    c.down:SetScript("OnClick", function() BT.MoveEnchant(selected, i, 1) end)
    c.remove = CreateFrame("Button", nil, c, "UIPanelCloseButton")
    c.remove:SetSize(24, 24)
    c.remove:SetPoint("RIGHT", -4, 0)
    c.remove:SetScript("OnClick", function() BT.RemoveEnchant(selected, i) end)
    c:EnableMouse(true)
    c:SetScript("OnEnter", function(self)
        if self.spell and self.spell < 0 then
            ItemTooltip(self, -self.spell)
        elseif self.spell then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetSpellByID(self.spell)
            GameTooltip:Show()
        end
    end)
    c:SetScript("OnLeave", function() GameTooltip:Hide() end)
    evCards[i] = c
    return c
end

BuildEnchantView = function(parent)
    ev = CreateFrame("Frame", nil, parent)
    ev:SetPoint("TOPLEFT", 0, -60)
    ev:SetPoint("BOTTOMRIGHT", 0, 0)
    ev:Hide()
    ev.h1 = Text(ev, "GameFontNormal", TITLE)
    ev.h1:SetPoint("TOPLEFT", 2, -2)
    ev.h1:SetText("Your enchants (best first)")
    ev.none = Text(ev, "GameFontNormalSmall", MUTED)
    ev.none:SetPoint("TOPLEFT", 4, -26)
    ev.none:SetText("None yet: pick one from the list below.")
    for i = 1, BT.MAX_ENCHANTS do MakeEnchantCard(i) end
    ev.h2 = Text(ev, "GameFontNormal", TITLE)
    ev.h2:SetPoint("TOPLEFT", 2, -184)
    ev.h2:SetText("Available enchants")
    ev.search = Edit(ev, 210, 22, "Filter enchants...")
    ev.search:SetPoint("TOPRIGHT", 0, -180)
    local evPending = false
    ev.search:HookScript("OnTextChanged", function(_, user)
        if not user or evPending then return end
        evPending = true
        BT.After(0.3, function()
            evPending = false
            RefreshEnchantView()
        end)
    end)
    ev.search:SetScript("OnEscapePressed", function(self)
        self:SetText("")
        self:ClearFocus()
        RefreshEnchantView()
    end)
    evChild = ScrollList(ev, "BisTomeEnchantScroll", -206)
end

RefreshEnchantView = function()
    local list = BT.SlotEnchants(selected)
    local query = strlower(strtrim(ev.search:GetText() or ""))
    -- lo que vale para esta pieza: recetas de Encantamiento y objetos que encantan (arcanas, kits...)
    local entries = {}
    for _, e in ipairs(BT.EnchantsForSlot(selected)) do
        entries[#entries + 1] = { key = e.spell, name = BT.EnchantName(e.spell), skill = e.skill }
    end
    for _, ie in ipairs(BT.ItemEnchantsForSlot(selected)) do
        entries[#entries + 1] = { key = -ie.item, item = ie.item, name = BT.EnchantName(-ie.item), fallback = ie.name }
    end
    ev.h1:Show()
    ev.h2:SetText(#query >= 2 and ("Available enchants: " .. query) or "Available enchants")
    ev.none:SetShown(#list == 0)
    ev.none:SetWidth(410)
    ev.none:SetJustifyH("LEFT")
    ev.none:SetText(#entries == 0 and ("No enchants are known for " .. strlower(BT.SLOT[selected].name) .. ".")
        or "None yet: pick one from the list below (use the search box to filter it).")
    for i = 1, BT.MAX_ENCHANTS do
        local c = evCards[i]
        local spell = list[i]
        c.spell = spell
        if spell then
            c:Show()
            c.rank:SetText(i == 1 and (BT.STAR .. " " .. C("gold", "BiS")) or C("alt", "#" .. i))
            if spell < 0 then
                c.name:SetText(ItemLabel(-spell, BT.EnchantName(spell)))
                local cost = CostText(spell)
                c.reag:SetText((cost ~= "" and (C("gold", cost) .. " · ") or "") .. C("grey", "Item that enchants this slot"))
            else
                c.name:SetText(BT.EnchantName(spell))
                local cost = CostText(spell)
                c.reag:SetText((cost ~= "" and (C("gold", cost) .. " · ") or "") .. ReagentText(BT.EnchantInfo(spell)))
            end
            c.applied:SetShown(i == 1)
            c.applied:SetChecked(BT.EnchantApplied(selected) and true or false)
            c.up:SetShown(i > 1)
            c.down:SetShown(i < #list)
        else
            c:Hide()
        end
    end
    local pos = {}
    for i, s in ipairs(list) do pos[s] = i end
    local w = ListWriter(evChild, evPool)
    for _, e in ipairs(entries) do
        if #query < 2 or strlower(e.name):find(query, 1, true) or (e.fallback and strlower(e.fallback):find(query, 1, true)) then
            local p = pos[e.key]
            local mark = p and ((p == 1) and (BT.STAR .. " " .. C("gold", "BiS")) or C("alt", "#" .. p))
            local onClick = function()
                if p then return end
                local _, msg = BT.AddEnchant(selected, e.key)
                if msg then BT.Print(msg) end
            end
            local r
            if e.item then
                local _, _, _, icon = BT.ItemInfo(e.item)
                local cost = CostText(e.key)
                r = w.row(30, ItemLabel(e.item, e.fallback), mark or C("grey", cost ~= "" and cost or "Item"), onClick, e.item, icon or QUESTION, 6)
            else
                local cost = CostText(e.key)
                r = w.row(26, C("good", e.name) .. (cost ~= "" and (" " .. C("grey", "· " .. cost)) or ""), mark or C("grey", "Skill " .. e.skill), onClick, nil, nil, 8)
                r.spellID = e.key
            end
            r.arrow:Hide()
        end
    end
    w.finish()
end

------------------------------------------------------------------------
-- Pestaña Consumibles: lo que quieres llevar (frascos, pociones, comida, aceites...),
-- cuántos y cuántos tienes ya. Por set, para tener una lista por banda o mazmorra.
------------------------------------------------------------------------
local cs, csChild, csResults
local csRows, csResPool = {}, {}

-- Orden de los grupos (subclase de consumible del juego) y nombre de respaldo.
local CONS_ORDER = { 3, 2, 1, 5, 6, 4, 7, 8, 0 }
local CONS_NAMES = { [0] = "Consumables", [1] = "Potions", [2] = "Elixirs", [3] = "Flasks", [4] = "Scrolls",
    [5] = "Food & Drink", [6] = "Item Enhancements", [7] = "Bandages", [8] = "Other" }

local CHECK = "|TInterface\\Buttons\\UI-CheckBox-Check:0|t"

local function ConsGroupName(sub)
    local GetSub = (C_Item and C_Item.GetItemSubClassInfo) or GetItemSubClassInfo
    local n = GetSub and GetSub(0, sub)
    return (type(n) == "string" and n ~= "") and n or CONS_NAMES[sub] or CONS_NAMES[0]
end

local function ConsAdd(id)
    local _, msg = BT.AddConsumable(id)
    if msg then BT.Print(msg) end
end

local function ConsFromCursor()
    local ctype, id = GetCursorInfo()
    if ctype ~= "item" then return false end
    ClearCursor()
    ConsAdd(id)
    return true
end

local function MakeConsRow(n)
    local r = CreateFrame("Frame", nil, csChild, TMPL)
    Backdrop(r, TIP_BG, TIP_EDGE, 10, 3, { 1, 1, 1, 0.035 }, { 0.42, 0.34, 0.2, 0.9 })
    r.iconBtn = CreateFrame("Button", nil, r, TMPL)
    r.iconBtn:SetSize(28, 28)
    r.iconBtn:SetPoint("LEFT", 6, 0)
    Backdrop(r.iconBtn, nil, TIP_EDGE, 8, 2, nil, EDGE)
    r.icon = r.iconBtn:CreateTexture(nil, "ARTWORK")
    r.icon:SetPoint("TOPLEFT", 3, -3)
    r.icon:SetPoint("BOTTOMRIGHT", -3, 3)
    r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    r.iconBtn:SetScript("OnEnter", function(self) if r.id then ItemTooltip(self, r.id) end end)
    r.iconBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r.name = Text(r, "GameFontNormal")
    r.name:SetPoint("LEFT", 42, 0)
    r.name:SetPoint("RIGHT", r, "RIGHT", -170, 0)
    r.name:SetJustifyH("LEFT")
    r.name:SetWordWrap(false)
    r.count = Text(r, "GameFontNormalSmall")
    r.count:SetPoint("RIGHT", r, "RIGHT", -88, 0)
    r.count:SetJustifyH("RIGHT")
    r.minus = RedButton(r, 22, 20, "-")
    r.minus:SetPoint("RIGHT", r, "RIGHT", -58, 0)
    r.minus:SetScript("OnClick", function()
        local step = IsShiftKeyDown() and 5 or 1
        BT.SetConsumableQty(r.index, (r.qty or 1) - step)
    end)
    r.plus = RedButton(r, 22, 20, "+")
    r.plus:SetPoint("LEFT", r.minus, "RIGHT", 2, 0)
    r.plus:SetScript("OnClick", function()
        local step = IsShiftKeyDown() and 5 or 1
        BT.SetConsumableQty(r.index, (r.qty or 1) + step)
    end)
    r.remove = CreateFrame("Button", nil, r, "UIPanelCloseButton")
    r.remove:SetSize(22, 22)
    r.remove:SetPoint("RIGHT", -3, 0)
    r.remove:SetScript("OnClick", function() BT.RemoveConsumable(r.index) end)
    r.header = Text(r, "GameFontNormal", TITLE)
    r.header:SetPoint("LEFT", 10, 0)
    csRows[n] = r
    return r
end

function UI.RefreshConsumables()
    if not cs then return end
    local query = strtrim(cs.search:GetText() or "")
    local searching = #query >= 2
    csChild:GetParent():SetShown(not searching)
    csResults:GetParent():SetShown(searching)
    if searching then
        BT.Catalog.Start()
        local w = ListWriter(csResults, csResPool)
        local hits = BT.Catalog.SearchConsumables(query, 60)
        local inList = {}
        for i, c in ipairs(BT.Consumables()) do inList[c.id] = i end
        for _, id in ipairs(hits) do
            local _, _, _, icon = BT.ItemInfo(id)
            local added = inList[id]
            local right = added and (CHECK .. " " .. C("good", "In your list")) or C("grey", "have " .. BT.OwnedCount(id))
            local r = w.row(30, ItemLabel(id), right, function()
                if added then
                    BT.RemoveConsumable(added)
                else
                    ConsAdd(id)
                end
            end, id, icon or QUESTION, 6)
            r.arrow:Hide()
            if added then
                r.tint = true
                CardColors(r, false)
            end
        end
        w.finish()
        local scanned = BT.Catalog.Progress()
        cs.note:SetText(#hits == 0 and (scanned and "Nothing found yet. Names load in the background the first time."
            or "Preparing the game's item list...") or "Click to add it to your list; click again to remove it. Added ones are marked in green.")
        if BT.Catalog.Busy() and not cs.retry then
            cs.retry = true
            BT.After(2, function()
                cs.retry = false
                if cs:IsVisible() then UI.RefreshConsumables() end
            end)
        end
        return
    end

    local list = BT.Consumables()
    cs.note:SetText(#list == 0 and "Nothing here yet. Search above, drag a consumable from your bags or Shift-click its link."
        or "How many you want to bring and how many you have (bags + bank). Shift-click +/- for 5.")
    local groups = {}
    for i, c in ipairs(list) do
        local _, _, _, _, _, class, sub = BT.InstantInfo(c.id)
        sub = (class == 0 and sub) or 0
        groups[sub] = groups[sub] or {}
        table.insert(groups[sub], i)
    end
    local y, n = 2, 0
    local function nextRow(h)
        n = n + 1
        local r = csRows[n] or MakeConsRow(n)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", csChild, "TOPLEFT", 4, -y)
        r:SetPoint("TOPRIGHT", csChild, "TOPRIGHT", -4, -y)
        r:SetHeight(h)
        r:Show()
        y = y + h + 3
        return r
    end
    local function setHeader(r, on)
        r.header:SetShown(on)
        for _, f in ipairs({ r.iconBtn, r.name, r.count, r.minus, r.plus, r.remove }) do f:SetShown(not on) end
        if on then
            r:SetBackdropColor(0.22, 0.15, 0.08, 0.95)
            r:SetBackdropBorderColor(EDGE[1], EDGE[2], EDGE[3], EDGE[4])
        else
            r:SetBackdropColor(1, 1, 1, 0.035)
            r:SetBackdropBorderColor(0.42, 0.34, 0.2, 0.9)
        end
    end
    for _, sub in ipairs(CONS_ORDER) do
        local g = groups[sub]
        if g then
            y = y + 4
            local h = nextRow(24)
            setHeader(h, true)
            h.header:SetText(ConsGroupName(sub))
            for _, idx in ipairs(g) do
                local c = list[idx]
                local r = nextRow(36)
                setHeader(r, false)
                r.index, r.id, r.qty = idx, c.id, c.qty or 1
                local _, _, q, icon = BT.ItemInfo(c.id)
                r.icon:SetTexture(icon or QUESTION)
                r.iconBtn:SetBackdropBorderColor(BT.QColor(q))
                r.name:SetText(ItemLabel(c.id))
                local have = BT.OwnedCount(c.id)
                r.count:SetText((have >= r.qty and C("good", "have " .. have) or C("bad", "have " .. have))
                    .. C("grey", " / " .. r.qty))
            end
        end
    end
    for k = n + 1, #csRows do csRows[k]:Hide() end
    csChild:SetHeight(math.max(y, 10))
end

local function BuildConsumables(parent)
    cs = CreateFrame("Frame", nil, parent)
    cs:SetPoint("TOPLEFT", parent, "TOPLEFT", 8, -34)
    cs:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -8, 6)
    local title = Text(cs, "GameFontNormalLarge", TITLE)
    title:SetPoint("TOPLEFT", 2, -2)
    title:SetText("Consumables")
    cs.search = Edit(cs, 200, 22, "Search consumables...")
    cs.search:SetPoint("TOPRIGHT", 0, -2)
    local pending = false
    cs.search:HookScript("OnTextChanged", function(_, user)
        if not user or pending then return end
        pending = true
        BT.After(0.3, function()
            pending = false
            UI.RefreshConsumables()
        end)
    end)
    cs.search:SetScript("OnEscapePressed", function(self)
        self:SetText("")
        self:ClearFocus()
        UI.RefreshConsumables()
    end)
    cs.note = Text(cs, "GameFontNormalSmall", MUTED)
    cs.note:SetPoint("TOPLEFT", 2, -30)
    cs.note:SetWidth(410)
    cs.note:SetJustifyH("LEFT")
    csChild = ScrollList(cs, "BisTomeConsScroll", -52)
    csResults = ScrollList(cs, "BisTomeConsSearchScroll", -52)
    cs:EnableMouse(true)
    cs:SetScript("OnReceiveDrag", ConsFromCursor)
    cs:SetScript("OnMouseUp", ConsFromCursor)
    csChild:EnableMouse(true)
    csChild:SetScript("OnReceiveDrag", ConsFromCursor)
    UI.consSearch = cs.search
end

------------------------------------------------------------------------
-- Pestaña Progreso
------------------------------------------------------------------------
local ppool, pchild = {}, nil

local function Summary(res)
    if res.total == 0 then
        return "You haven't picked any BiS in this set yet. Click a slot on the character to start."
    end
    local txt = "You have " .. C("good", res.have) .. " of " .. C("gold", res.total) .. " BiS."
    local parts = {}
    for _, g in ipairs(res.groups) do
        if g.key == "none" then
            parts[#parts + 1] = g.count .. " with no source set"
        else
            parts[#parts + 1] = g.count .. " from " .. BT.SourceType(g.key).plural
        end
    end
    if #parts > 0 then
        txt = txt .. " Missing: " .. table.concat(parts, ", ") .. "."
    elseif res.have == res.total then
        txt = txt .. " Set complete!"
    end
    return txt
end

function UI.RefreshProgress()
    if not pr then return end
    local res = BT.BuildProgress(BT.db.opts.progressAlts)
    pr.summary:SetText(Summary(res))
    pr.alts:SetChecked(BT.db.opts.progressAlts and true or false)

    local w = ListWriter(pchild, ppool)
    local function itemRow(rec, indent)
        local txt = ItemLabel(rec.id)
        if rec.rank > 1 then txt = txt .. " " .. C("alt", "(alt)") end
        if rec.boss then txt = txt .. " " .. C("grey", "· " .. rec.boss) end
        local where = rec.where and (" " .. C("good", BT.OWNED_TXT[rec.where])) or ""
        local _, _, _, icon = BT.ItemInfo(rec.id)
        local costText = rec.cost and (" " .. C("gold", "· " .. BT.CostText(rec.cost))) or ""
        w.row(30, txt, BT.SLOT[rec.slot].name .. where .. costText, function(btn)
            if btn == "RightButton" then
                Preview(rec.id)
            elseif IsModifiedClick and IsModifiedClick("CHATLINK") then
                LinkInChat(rec.id)
            else
                UI.SetTab("slot")
                UI.SelectSlot(rec.slot)
            end
        end, rec.id, icon or QUESTION, indent)
    end

    if #res.totals > 0 then
        w.header("To buy — what you have / what you need")
        for _, tt in ipairs(res.totals) do
            local need = tt.gold and BT.Money(tt.need) or tt.need
            local have = tt.have and (tt.gold and BT.Money(tt.have) or tt.have) or "?"
            local color = (tt.have and tt.have >= tt.need) and "good" or "alt"
            w.row(24, tt.label, C(color, have) .. " / " .. C("gold", need), nil, nil, nil, 8)
        end
        w.y = w.y + 6
    end
    for _, g in ipairs(res.groups) do
        local t = BT.SourceType(g.key)
        w.header((t and t.label or "No source") .. " — " .. g.count)
        for _, p in ipairs(g.places) do
            if p.name then
                w.row(20, C("ink", p.name) .. " " .. C("grey", "(" .. #p.items .. ")"), nil, nil, nil, nil, 8)
            end
            for _, rec in ipairs(p.items) do itemRow(rec, p.name and 18 or 8) end
        end
        w.y = w.y + 6
    end
    if #res.owned > 0 then
        w.header("Obtained — " .. #res.owned, { 0.3, 0.9, 0.3 })
        for _, rec in ipairs(res.owned) do itemRow(rec, 8) end
    end
    local set = BT.ActiveSet()
    local ench = {}
    for _, sdef in ipairs(BT.SLOTS) do
        local spell = BT.SlotEnchants(sdef.id, set)[1]
        if spell and not BT.EnchantApplied(sdef.id, set) then ench[#ench + 1] = { slot = sdef.id, spell = spell } end
    end
    if #ench > 0 then
        w.y = w.y + 6
        w.header("Enchants to apply — " .. #ench)
        for _, e in ipairs(ench) do
            local cost = CostText(e.spell)
            local label = e.spell < 0 and ItemLabel(-e.spell)
                or (C("good", BT.EnchantName(e.spell)) .. " " .. C("grey", "· " .. (cost ~= "" and (cost .. " · ") or "") .. ReagentText(BT.EnchantInfo(e.spell))))
            local r = w.row(30, label, BT.SLOT[e.slot].name, function()
                    UI.enchMode = true
                    UI.SetTab("slot")
                    UI.SelectSlot(e.slot)
                end, e.spell < 0 and -e.spell or nil, nil, 8)
            if e.spell > 0 then r.spellID = e.spell end
            r.arrow:Hide()
        end
    end
    local cons = {}
    for _, c in ipairs(set.consumables or {}) do
        local have = BT.OwnedCount(c.id)
        if have < (c.qty or 1) then cons[#cons + 1] = { id = c.id, need = (c.qty or 1) - have } end
    end
    if #cons > 0 then
        w.y = w.y + 6
        w.header("Consumables to get — " .. #cons)
        for _, c in ipairs(cons) do
            local _, _, _, icon = BT.ItemInfo(c.id)
            local r = w.row(30, ItemLabel(c.id), C("bad", c.need .. " more"), function() UI.SetTab("consumables") end,
                c.id, icon or QUESTION, 8)
            r.arrow:Hide()
        end
    end
    w.finish()
end

local function BuildProgressTab(parent)
    pr = CreateFrame("Frame", nil, parent)
    pr:SetPoint("TOPLEFT", parent, "TOPLEFT", 4, -34)
    pr:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -4, 4)

    pr.summary = Text(pr, "GameFontNormal")
    pr.summary:SetPoint("TOPLEFT", 2, -2)
    pr.summary:SetWidth(410)
    pr.summary:SetHeight(44)
    pr.summary:SetSpacing(3)
    pr.summary:SetJustifyH("LEFT")
    pr.summary:SetJustifyV("TOP")

    pr.alts = Check(pr, "Include alternatives")
    pr.alts:SetPoint("TOPLEFT", 0, -48)
    pr.alts:SetScript("OnClick", function(self)
        BT.db.opts.progressAlts = self:GetChecked() and true or false
        UI.RefreshAll()
    end)

    pr.share = RedButton(pr, 150, 22, "Share this dungeon")
    pr.share:SetPoint("TOPRIGHT", 0, -46)
    pr.share:SetScript("OnClick", function() BT.ShareHere() end)

    pchild = ScrollList(pr, "BisTomeProgressScroll", -78)
end

------------------------------------------------------------------------
-- Pestaña Diario: mazmorra / banda / misión → jefe → objeto, y buscador
------------------------------------------------------------------------
local jpool, jchild = {}, nil
local jState = { level = 1 }

local function PickItem(id, inst, boss)
    local J = BT.Journal
    local slot = J.SlotFor(id, selected)
    local src = J.SourceFor(inst, boss, id)
    local ok, msg = BT.AddItem(slot, id, nil, src)
    local shown = BT.ResolveSource({ id = id, src = src })
    local name = BT.ItemInfo(id)
    if ok then
        BT.Print((name or ("Item " .. id)) .. " added to " .. BT.SLOT[slot].name
            .. " (" .. (BT.SourceText(shown) or "unknown source: you can set it in the Slot tab") .. ").")
        if msg then BT.Print(msg) end
    else
        BT.Print(msg)
    end
end

local EMPTY_NOTE = "Your client has no Dungeon Journal, so the addon learns it "
    .. "as you play: open a boss's loot inside a dungeon or raid, or look at a quest, "
    .. "and they will show up here."

function UI.RefreshJournal()
    if not jr then return end
    local J = BT.Journal
    local query = strtrim(jr.search:GetText() or "")
    local searching = #query >= 2
    local lvl = searching and 2 or jState.level
    jr.back:SetShown(lvl > 1 and not searching)
    jr.only:SetShown(lvl == 2)
    jr.only:SetChecked(BT.db.opts.journalOnlySlot and true or false)
    jr.only.label:SetText("Only items for " .. strlower(BT.SLOT[selected].name))

    local crumb = "Journal"
    if searching then
        crumb = "Search: " .. query
    else
        if lvl == 2 then crumb = jState.inst.name end
    end
    jr.crumb:SetText(crumb)
    jr.crumb:ClearAllPoints()
    jr.crumb:SetPoint("LEFT", jr.back, jr.back:IsShown() and "RIGHT" or "LEFT", jr.back:IsShown() and 8 or 0, 0)

    local w = ListWriter(jchild, jpool)
    local only = BT.db.opts.journalOnlySlot

    local function itemRow(id, inst, boss, sourceLabel)
        local _, _, _, icon, equipLoc = BT.ItemInfo(id)
        local rank = J.InActiveSet(id)
        local right = sourceLabel or (equipLoc and _G[equipLoc]) or ""
        if rank then
            local mark = (rank == 1) and (BT.STAR .. " " .. C("gold", "in your set")) or C("alt", "alt. in your set")
            right = sourceLabel and (mark .. "  " .. sourceLabel) or mark
        end
        local alt = boss.altName and boss.altName[id]
        local altQ = boss.altQ and boss.altQ[id]
        w.row(32, ItemLabel(id, alt, altQ), right, function(btn)
            if btn == "RightButton" then
                Preview(id)
            elseif IsModifiedClick and IsModifiedClick("CHATLINK") then
                LinkInChat(id)
            else
                PickItem(id, inst, boss)
            end
        end, id, icon or QUESTION, 6, altQ)
    end

    local note = ""
    if searching then
        local Cat = BT.Catalog
        Cat.Start()
        local shown = 0
        local hits = J.Search(query, 80)
        if J.indexBuilt then
            J.indexBuilt = false
            BT.After(1.5, UI.RefreshJournal)
        end
        -- Mientras el catálogo carga nombres, la búsqueda se repite sola cada 2 s.
        if Cat.Busy() and not jr.retry then
            jr.retry = true
            BT.After(2, function()
                jr.retry = false
                if jr:IsVisible() and #strtrim(jr.search:GetText() or "") >= 2 then UI.RefreshJournal() end
            end)
        end
        for _, hit in ipairs(hits) do
            if not only or BT.SlotAccepts(selected, hit.id) then
                shown = shown + 1
                local k = hit.inst.kind
                local where = (k == "quests" or k == "catalog") and hit.boss.name or (hit.inst.name .. " · " .. hit.boss.name)
                itemRow(hit.id, hit.inst, hit.boss, C("grey", where))
            end
        end
        if shown == 0 then
            note = only and ("None of these fit " .. strlower(BT.SLOT[selected].name) .. ". Uncheck the filter to see all.")
                or "Nothing found yet."
        else
            note = "Click: add to your set · Right-click: preview on the character · Shift-click: link."
        end
        local scanned, total, done = Cat.Progress()
        if not scanned then
            note = note .. "\n" .. C("alt", "Preparing the game's item catalog...")
        elseif Cat.Busy() then
            note = note .. "\n" .. C("alt", string.format("Loading game names: %d / %d (first time only)", done, total))
        end
    elseif lvl == 1 then
        local data = J.Instances()
        local total = #data.dungeon + #data.raid + (data.quests and 1 or 0)
        if total == 0 then
            note = J.HasEJ() and "The game's Journal returned no dungeons." or EMPTY_NOTE
        else
            note = (J.FDJ() and "Dungeons from ForeverDungeonJournal plus what you learn. "
                    or J.HasEJ() and "Game Journal data plus what you learn. "
                    or "Learned as you play: the more you play, the more complete. ")
                .. "Know its name? Search for it at the top right."
        end
        local function inst(list, title)
            if #list == 0 then return end
            w.header(title .. " — " .. #list)
            for _, it in ipairs(list) do
                w.row(28, it.name, (it.learned and not it.ejID and not it.fdjKey) and C("alt", "learned") or "", function()
                    jState = { level = 2, inst = it }
                    UI.RefreshAll()
                end, nil, nil, 12)
            end
            w.y = w.y + 6
        end
        inst(data.raid, "Raids")
        inst(data.dungeon, "Dungeons")
        if data.quests then
            w.header("Quests")
            w.row(28, "Quests with rewards", C("grey", data.quests.count .. " seen"), function()
                jState = { level = 2, inst = data.quests }
                UI.RefreshAll()
            end, nil, nil, 12)
        end
    else
        -- Todo lo que cae en la mazmorra (o todas las recompensas de misión) en una sola lista;
        -- a la derecha, qué jefe lo suelta o de qué misión es.
        local inst = jState.inst
        local seen, total, shown = {}, 0, 0
        for _, boss in ipairs(J.Bosses(inst)) do
            for _, id in ipairs(J.Items(inst, boss)) do
                if not seen[id] then
                    seen[id] = true
                    total = total + 1
                    if not only or BT.SlotAccepts(selected, id) then
                        shown = shown + 1
                        local from = boss.questOf and boss.questOf[id] or boss.name
                        itemRow(id, inst, boss, C("grey", from))
                    end
                end
            end
        end
        if total == 0 then
            note = inst.kind == "quests" and "No quest rewards known yet."
                or "Nothing known here yet. Open a boss's loot inside to learn it."
        elseif shown == 0 then
            note = "Nothing here fits " .. strlower(BT.SLOT[selected].name) .. ". Uncheck the filter to see all."
        else
            note = shown .. " items. Click: add to your set · Right-click: preview on the character · Shift-click: link."
        end
    end
    jr.note:SetText(note)
    w.finish()
end

local function BuildJournalTab(parent)
    jr = CreateFrame("Frame", nil, parent)
    jr:SetPoint("TOPLEFT", parent, "TOPLEFT", 4, -34)
    jr:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -4, 4)

    jr.back = RedButton(jr, 70, 22, "< Back")
    jr.back:SetPoint("TOPLEFT", 0, -2)
    jr.back:SetScript("OnClick", function()
        jState = { level = 1 }
        UI.RefreshAll()
    end)

    jr.crumb = Text(jr, "GameFontNormalLarge", TITLE)
    jr.crumb:SetWidth(180)
    jr.crumb:SetJustifyH("LEFT")
    jr.crumb:SetWordWrap(false)

    jr.search = Edit(jr, 160, 22, "Search items...")
    jr.search:SetPoint("TOPRIGHT", 0, -2)
    local searchPending = false
    jr.search:HookScript("OnTextChanged", function(_, user)
        if not user or searchPending then return end
        searchPending = true
        BT.After(0.3, function()
            searchPending = false
            UI.RefreshJournal()
        end)
    end)
    jr.search:SetScript("OnEscapePressed", function(self)
        self:SetText("")
        self:ClearFocus()
        UI.RefreshJournal()
    end)

    jr.note = Text(jr, "GameFontNormalSmall", MUTED)
    jr.note:SetPoint("TOPLEFT", 2, -32)
    jr.note:SetWidth(410)
    jr.note:SetHeight(30)
    jr.note:SetSpacing(2)
    jr.note:SetJustifyH("LEFT")
    jr.note:SetJustifyV("TOP")

    jr.only = Check(jr, "")
    jr.only:SetPoint("TOPLEFT", 0, -60)
    jr.only:SetScript("OnClick", function(self)
        BT.db.opts.journalOnlySlot = self:GetChecked() and true or false
        UI.RefreshAll()
    end)

    jchild = ScrollList(jr, "BisTomeJournalScroll", -88)
end

------------------------------------------------------------------------
-- Pestaña Opciones
------------------------------------------------------------------------
local optChecks = {}

local function BuildOptions(parent)
    op = CreateFrame("Frame", nil, parent)
    op:SetPoint("TOPLEFT", parent, "TOPLEFT", 4, -34)
    op:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -4, 4)

    local h1 = Text(op, "GameFontNormalLarge", TITLE)
    h1:SetPoint("TOPLEFT", 2, -2)
    h1:SetText("Alerts and tooltips")

    local list = {
        { "popup", "Alert when one of your BiS drops" },
        { "sound", "With sound" },
        { "alertAlts", "Also alert for alternatives" },
        { "alertOwned", "Alert even if I already have it" },
        { "tooltip", "Mark your BiS in tooltips" },
        { "autoShare", "Post my BiS in group chat when I enter a dungeon" },
        { "autoSell", "Sell grey items at vendors" },
        { "autoRepair", "Repair my gear at vendors" },
        { "minimapShow", "Minimap button" },
    }
    for i, o in ipairs(list) do
        local c = Check(op, o[2])
        c:SetPoint("TOPLEFT", 0, -24 - (i - 1) * 22)
        c:SetScript("OnClick", function(self)
            BT.db.opts[o[1]] = self:GetChecked() and true or false
            if o[1] == "minimapShow" and BT.Minimap then BT.Minimap.Update() end
        end)
        optChecks[o[1]] = c
    end

    local h2 = Text(op, "GameFontNormalLarge", TITLE)
    h2:SetPoint("TOPLEFT", 2, -228)
    h2:SetText("Tools")

    local function actionButton(label, w, x, y, fn)
        local b = RedButton(op, w, 22, label)
        b:SetPoint("TOPLEFT", x, y)
        b:SetScript("OnClick", fn)
        return b
    end
    actionButton("Test the alert", 134, 0, -250, function() if BT.TestPopup then BT.TestPopup() end end)
    actionButton("Rescan bags", 134, 138, -250, function() BT.Rescan() end)
    actionButton("Check Journal", 134, 276, -250, function()
        op.status:SetText(BT.Journal.Detect() .. "\n" .. BT.StatusText())
    end)
    actionButton("Export learned data", 204, 0, -276, function()
        UI.TextDialog("Export learned data",
            "Copy this text with Ctrl+C and give it to anyone; they import it with \"Import learned data\".",
            BT.Journal.Export(), nil, nil)
    end)
    actionButton("Import learned data", 204, 206, -276, function()
        UI.TextDialog("Import learned data",
            "Paste the text you were given here. It is added to what you have; nothing is deleted.",
            "", "Import", function(text)
                local n, info = BT.Journal.ImportData(text)
                if n then
                    BT.Print(string.format("Added %d new items to the Journal (%d lines read).", n, info))
                else
                    BT.Print(info)
                    return false
                end
            end)
    end)

    op.status = Text(op, "GameFontNormalSmall")
    op.status:SetPoint("TOPLEFT", 4, -308)
    op.status:SetWidth(410)
    op.status:SetJustifyH("LEFT")

    local help = Text(op, "GameFontNormalSmall", MUTED)
    help:SetPoint("BOTTOMLEFT", 4, 4)
    help:SetWidth(410)
    help:SetJustifyH("LEFT")
    help:SetText("Shift + drag moves the drop alert. The minimap button can be dragged around "
        .. "the minimap; right-click opens its menu. The bank is recorded the last time you opened it.\n"
        .. "Commands: /bis · /bis test · /bis scan · /bis share · /bis probe · /bis minimap")
end

local function RefreshOptions()
    for key, c in pairs(optChecks) do c:SetChecked(BT.db.opts[key] and true or false) end
    if op and op.status then op.status:SetText(BT.StatusText()) end
end

------------------------------------------------------------------------
-- Menús de sets
------------------------------------------------------------------------
local function NewSetPrompt()
    AskName("Name of the new set:", "", function(name) BT.NewSet(name) end)
end

local function ShowSetMenu()
    local entries = { { text = (BT.char.name and (BT.char.name .. "'s sets") or "Your sets"), title = true } }
    for i, set in ipairs(BT.Sets()) do
        entries[#entries + 1] = { text = set.name, checked = BT.char.active == i, fn = function() BT.SetActive(i) end }
    end
    entries[#entries + 1] = { sep = true }
    entries[#entries + 1] = { text = "New set...", color = { 0.5, 1, 0.5 }, fn = NewSetPrompt }
    UI.Menu(setBtn, entries)
end

local function ShowMoreMenu(anchor)
    UI.Menu(anchor, {
        { text = BT.ActiveSet().name, title = true },
        { text = "Rename...", fn = function()
            AskName("New name for the set:", BT.ActiveSet().name, function(name) BT.RenameSet(BT.char.active, name) end)
        end },
        { text = "Duplicate", fn = function() BT.DuplicateSet(BT.char.active) end },
        { text = "Delete...", color = { 1, 0.45, 0.45 }, fn = function()
            if #BT.Sets() <= 1 then
                BT.Print("You need at least one set.")
                return
            end
            local idx = BT.char.active
            Confirm("Delete the set \"" .. BT.ActiveSet().name .. "\"?", function() BT.DeleteSet(idx) end)
        end },
        { sep = true },
        { text = "Post my dungeon BiS in group chat", fn = BT.ShareHere },
        { text = "Share this set...", fn = function()
            UI.TextDialog("Share \"" .. BT.ActiveSet().name .. "\"",
                "Copy this line (Ctrl+C) and send it to a friend. They paste it in \"Import a shared set...\".",
                BT.ExportSet(BT.char.active), nil, nil)
        end },
        { text = "Import a shared set...", fn = function()
            UI.TextDialog("Import a shared set",
                "Paste the line a friend sent you. It is added as a new set; your sets are not changed.",
                "", "Import", function(text)
                    local name, info = BT.ImportSet(text)
                    if name then
                        BT.Print(string.format("Set \"%s\" imported (%d items).", name, info))
                    else
                        BT.Print(info)
                        return false
                    end
                end)
        end },
        { sep = true },
        { text = "Fill with what I'm wearing", fn = function()
            local n = BT.ImportEquipped()
            BT.Print(n > 0 and (n .. " equipped items added as BiS.") or "No empty slots to fill.")
        end },
        { text = "Import item list...", fn = function()
            UI.TextDialog("Import item list",
                "Paste item links, Wowhead URLs or IDs, one per line. Each item goes to its slot in the active set.",
                "", "Import", function(text)
                    local added, dup, skipped = BT.ImportList(text)
                    BT.Print(string.format("Imported %d items (%d already there, %d not recognized).", added, dup, skipped))
                end)
        end },
    })
end

------------------------------------------------------------------------
-- Ventana principal
------------------------------------------------------------------------
-- Mismo orden que la ventana de personaje del juego.
local LEFT_SLOTS = { 1, 2, 3, 15, 5, 4, 19, 9 }
local RIGHT_SLOTS = { 10, 6, 7, 8, 11, 12, 13, 14 }
local SLOT_GAP = 44
local BOTTOM_SLOTS = { 16, 17, 18 }

-- SetUnit carga el modelo de forma asíncrona: desvestir y probar justo después no surte efecto.
local function PreviewSet()
    if not model then return end
    pcall(model.SetUnit, model, "player")
    BT.After(0.15, function()
        if model.Undress then pcall(model.Undress, model) end
        local set = BT.ActiveSet()
        for _, s in ipairs(BT.SLOTS) do
            local list = set.slots[s.id]
            if list and list[1] then Preview(list[1].id) end
        end
    end)
end

local function PreviewMine()
    if model then pcall(model.SetUnit, model, "player") end
end

-- Pestaña activa: resaltada, letra blanca y barra dorada debajo; las demás, letra amarilla.
local function StyleTab(b, on)
    if on then b:LockHighlight() else b:UnlockHighlight() end
    local fs = b.GetFontString and b:GetFontString()
    if fs then
        if on then fs:SetTextColor(1, 1, 1) else fs:SetTextColor(1, 0.82, 0) end
    end
    b.mark:SetShown(on)
end

function UI.SetTab(name)
    currentTab = name
    ed:SetShown(name == "slot")
    pr:SetShown(name == "progress")
    jr:SetShown(name == "journal")
    op:SetShown(name == "options")
    cs:SetShown(name == "consumables")
    for key, b in pairs(tabButtons) do StyleTab(b, key == name) end
    UI.RefreshAll()
end

function UI.SelectSlot(id)
    selected = id
    UI.RefreshAll()
end

function UI.RefreshAll()
    if not frame or not frame:IsShown() then return end
    local set = BT.ActiveSet()
    setBtn:SetText(set.name)

    for _, b in pairs(slotButtons) do UpdateSlotButton(b) end

    local have, total = BT.Counts()
    bar:SetMinMaxValues(0, math.max(total, 1))
    bar:SetValue(have)
    if total > 0 and have == total then
        bar:SetStatusBarColor(0.2, 0.75, 0.2)
    else
        bar:SetStatusBarColor(0.85, 0.6, 0.1)
    end
    bar.text:SetText(total > 0
        and string.format("BiS obtained: %d / %d  (%d%%)", have, total, math.floor(have / total * 100))
        or "You haven't picked any BiS yet")

    if currentTab == "slot" then UI.RefreshEditor() end
    if currentTab == "progress" then UI.RefreshProgress() end
    if currentTab == "journal" then UI.RefreshJournal() end
    if currentTab == "options" then RefreshOptions() end
    if currentTab == "consumables" then UI.RefreshConsumables() end
end

local function OnNotify()
    if not frame or not frame:IsShown() or pending then return end
    pending = true
    BT.After(0.05, function()
        pending = false
        UI.RefreshAll()
    end)
end

function UI.Create()
    if frame then return frame end

    frame = CreateFrame("Frame", "BisTomeFrame", UIParent, TMPL)
    frame:SetSize(840, 670)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("HIGH")
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:SetClampedToScreen(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:SetBackdrop({
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border",
        tile = true, tileSize = 32, edgeSize = 32,
        insets = { left = 11, right = 12, top = 12, bottom = 11 },
    })
    frame:Hide()
    tinsert(UISpecialFrames, "BisTomeFrame")

    -- Fondo de pergamino, con los bordes algo tostados
    local paper = frame:CreateTexture(nil, "BACKGROUND", nil, -7)
    paper:SetPoint("TOPLEFT", 10, -10)
    paper:SetPoint("BOTTOMRIGHT", -10, 10)
    DarkBG(paper)

    local header = frame:CreateTexture(nil, "ARTWORK")
    header:SetTexture("Interface\\DialogFrame\\UI-DialogBox-Header")
    header:SetSize(320, 64)
    header:SetPoint("TOP", 0, 12)
    local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOP", header, "TOP", 0, -14)
    title:SetText("Forever BiS Wishlist")

    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -6, -6)

    -- Guía rápida al pie
    local footRule = Rule(frame)
    footRule:SetPoint("BOTTOMLEFT", 22, 34)
    footRule:SetPoint("BOTTOMRIGHT", -22, 34)
    local foot = Text(frame, "GameFontNormalSmall", MUTED)
    foot:SetPoint("BOTTOM", 0, 18)
    foot:SetText(C("gold", "1.") .. " Click a slot on the character  "
        .. C("gold", "2.") .. " Press \"Find items\" and pick what you want  "
        .. C("gold", "3.") .. " Track what's missing in \"Progress\"")

    -- Barra de sets: selector, "Nuevo" y un menú con el resto
    local setLabel = Text(frame, "GameFontNormal", TITLE)
    setLabel:SetPoint("TOPLEFT", 26, -46)
    setLabel:SetText("Set:")
    setBtn = RedButton(frame, 210, 24, "")
    setBtn:SetPoint("LEFT", setLabel, "RIGHT", 6, 0)
    local setArrow = setBtn:CreateTexture(nil, "OVERLAY")
    setArrow:SetTexture(ARROW)
    setArrow:SetSize(12, 12)
    setArrow:SetPoint("RIGHT", -8, 0)
    setArrow:SetRotation(-math.pi / 2)
    setBtn:SetScript("OnClick", ShowSetMenu)
    local bNew = RedButton(frame, 80, 24, "New")
    bNew:SetPoint("LEFT", setBtn, "RIGHT", 6, 0)
    bNew:SetScript("OnClick", NewSetPrompt)
    local bMore = RedButton(frame, 90, 24, "More")
    local moreArrow = bMore:CreateTexture(nil, "OVERLAY")
    moreArrow:SetTexture(ARROW)
    moreArrow:SetSize(12, 12)
    moreArrow:SetPoint("RIGHT", -8, 0)
    moreArrow:SetRotation(-math.pi / 2)
    bMore:SetPoint("LEFT", bNew, "RIGHT", 4, 0)
    bMore:SetScript("OnClick", function(self) ShowMoreMenu(self) end)

    -- Barra de progreso del set
    -- Caja oscura + barra metida dentro + marco dorado encima (si no, el relleno tapa el borde).
    local barBox = CreateFrame("Frame", nil, frame, TMPL)
    barBox:SetPoint("LEFT", bMore, "RIGHT", 14, 0)
    barBox:SetPoint("RIGHT", frame, "RIGHT", -28, 0)
    barBox:SetHeight(22)
    Backdrop(barBox, TIP_BG, nil, 0, 0, { 0.08, 0.05, 0.03, 0.9 })
    bar = CreateFrame("StatusBar", nil, barBox)
    bar:SetPoint("TOPLEFT", 4, -4)
    bar:SetPoint("BOTTOMRIGHT", -4, 4)
    bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    local barEdge = CreateFrame("Frame", nil, barBox, TMPL)
    barEdge:SetAllPoints(barBox)
    barEdge:SetFrameLevel(bar:GetFrameLevel() + 2)
    Backdrop(barEdge, nil, TIP_EDGE, 12, 3, nil, { 0.85, 0.65, 0.25, 1 })
    bar.text = barEdge:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    bar.text:SetPoint("CENTER")

    local sep = Rule(frame)
    sep:SetPoint("TOPLEFT", 22, -74)
    sep:SetPoint("TOPRIGHT", -22, -74)

    -- Muñeco
    local doll = CreateFrame("Frame", nil, frame)
    doll:SetPoint("TOPLEFT", 22, -84)
    doll:SetSize(350, 456)

    local modelBG = CreateFrame("Frame", nil, doll, TMPL)
    modelBG:SetPoint("TOPLEFT", 52, -2)
    modelBG:SetSize(246, 344)
    Backdrop(modelBG, TIP_BG, TIP_EDGE, 14, 4, { 0.06, 0.05, 0.04, 1 }, { 0.6, 0.45, 0.2, 1 })
    local atlas = DressingRoomAtlas()
    if atlas then
        local room = modelBG:CreateTexture(nil, "BACKGROUND", nil, -6)
        room:SetPoint("TOPLEFT", 4, -4)
        room:SetPoint("BOTTOMRIGHT", -4, 4)
        room:SetAtlas(atlas)
    end

    local ok, m = pcall(CreateFrame, "DressUpModel", nil, modelBG)
    if not ok then ok, m = pcall(CreateFrame, "PlayerModel", nil, modelBG) end
    if ok and m then
        model = m
        model:SetPoint("TOPLEFT", 6, -6)
        model:SetPoint("BOTTOMRIGHT", -6, 6)
        pcall(model.SetUnit, model, "player")
        model:EnableMouse(true)
        model.rot = 0
        -- OnUpdate solo mientras se arrastra para girar (no en cada fotograma).
        local function rotate(self)
            local x = GetCursorPosition()
            self.rot = (self.rot or 0) + (x - self.lastX) * 0.01
            self.lastX = x
            if self.SetFacing then
                self:SetFacing(self.rot)
            elseif self.SetRotation then
                self:SetRotation(self.rot)
            end
        end
        model:SetScript("OnMouseDown", function(self)
            self.lastX = GetCursorPosition()
            self:SetScript("OnUpdate", rotate)
        end)
        model:SetScript("OnMouseUp", function(self) self:SetScript("OnUpdate", nil) end)
        model:SetScript("OnHide", function(self) self:SetScript("OnUpdate", nil) end)
    end

    local rotHint = modelBG:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    rotHint:SetPoint("BOTTOM", 0, 8)
    rotHint:SetText("Drag to rotate")

    for i, id in ipairs(LEFT_SLOTS) do
        local b = MakeSlotButton(doll, BT.SLOT[id])
        b:SetPoint("TOPLEFT", 4, -(2 + (i - 1) * SLOT_GAP))
        slotButtons[id] = b
    end
    for i, id in ipairs(RIGHT_SLOTS) do
        local b = MakeSlotButton(doll, BT.SLOT[id])
        b:SetPoint("TOPRIGHT", -4, -(2 + (i - 1) * SLOT_GAP))
        slotButtons[id] = b
    end
    for i, id in ipairs(BOTTOM_SLOTS) do
        local b = MakeSlotButton(doll, BT.SLOT[id])
        b:SetPoint("TOPLEFT", 103 + (i - 1) * 52, -358)
        slotButtons[id] = b
    end

    local bSet = RedButton(doll, 118, 22, "View my BiS")
    bSet:SetPoint("TOPLEFT", 56, -412)
    bSet:SetScript("OnClick", PreviewSet)
    local bMine = RedButton(doll, 118, 22, "My gear")
    bMine:SetPoint("LEFT", bSet, "RIGHT", 8, 0)
    bMine:SetScript("OnClick", PreviewMine)

    -- Panel derecho: pestañas encima de un recuadro de papel más tostado
    local right = CreateFrame("Frame", nil, frame)
    right:SetPoint("TOPLEFT", 388, -84)
    right:SetSize(430, 542)

    local panel = CreateFrame("Frame", nil, right, TMPL)
    panel:SetPoint("TOPLEFT", 0, -26)
    panel:SetPoint("BOTTOMRIGHT", 0, 0)
    panel:SetFrameLevel(right:GetFrameLevel())
    Backdrop(panel, TIP_BG, TIP_EDGE, 14, 4, PANEL_BG, EDGE)

    local tabs = { { "slot", "Slot" }, { "journal", "Journal" }, { "progress", "Progress" },
        { "consumables", "Consumables" }, { "options", "Options" } }
    for i, t in ipairs(tabs) do
        local b = RedButton(right, 84, 26, t[2])
        b:SetPoint("TOPLEFT", (i - 1) * 86, 0)
        b:SetScript("OnClick", function() UI.SetTab(t[1]) end)
        b.mark = b:CreateTexture(nil, "OVERLAY")
        b.mark:SetColorTexture(1, 0.82, 0, 0.9)
        b.mark:SetHeight(2)
        b.mark:SetPoint("BOTTOMLEFT", 8, 1)
        b.mark:SetPoint("BOTTOMRIGHT", -8, 1)
        tabButtons[t[1]] = b
    end

    BuildEditor(right)
    BuildProgressTab(right)
    BuildJournalTab(right)
    BuildOptions(right)
    BuildConsumables(right)
    cs:Hide()
    pr:Hide()
    jr:Hide()
    op:Hide()

    frame:SetScript("OnShow", function()
        BT.Catalog.Start() -- con la ventana abierta se van cargando nombres (recetas primero)
        BT.ScanOwned()
        if model then pcall(model.SetUnit, model, "player") end
        UI.SetTab(currentTab)
    end)
    frame:HookScript("OnHide", function()
        CloseMenu()
        BT.Catalog.Stop() -- los nombres del catálogo solo se piden con la ventana abierta
    end)

    BT.Listen(OnNotify)

    -- Mayús+clic en un enlace mientras escribes en la caja de "Añadir".
    -- hooksecurefunc en vez de sustituir la función: así no se contamina (taint) la interfaz.
    local function onInsert(text)
        local cbox = UI.consSearch
        if type(text) == "string" and cbox and cbox:IsVisible() and cbox:HasFocus() then
            local id = tonumber(text:match("item:(%d+)"))
            if id then ConsAdd(id) end
            return
        end
        local box = UI.addBox
        if type(text) == "string" and box and box:IsVisible() and box:HasFocus() then box:Insert(text) end
    end
    if ChatFrameUtil and ChatFrameUtil.InsertLink then
        hooksecurefunc(ChatFrameUtil, "InsertLink", onInsert)
    elseif ChatEdit_InsertLink then
        hooksecurefunc("ChatEdit_InsertLink", onInsert)
    end

    return frame
end

function UI.Toggle()
    UI.Create()
    if frame:IsShown() then frame:Hide() else frame:Show() end
end

function UI.Open(slotId)
    UI.Create()
    if slotId then selected = slotId end
    currentTab = "slot"
    UI.enchMode = false
    if frame:IsShown() then
        UI.SetTab("slot")
    else
        frame:Show()
    end
end

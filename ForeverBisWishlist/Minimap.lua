local ADDON, BT = ...
local TMPL = BT.TMPL

local M = {}
BT.Minimap = M

local btn, menu, catcher
local ICON = BT.ICON

------------------------------------------------------------------------
-- Posición alrededor del minimapa (redondo o cuadrado)
------------------------------------------------------------------------
local atan2 = math.atan2 or math.atan

local function Reposition()
    if not btn or not Minimap then return end
    local angle = math.rad(BT.db.opts.minimapAngle or 215)
    local x, y = math.cos(angle), math.sin(angle)
    local shape = GetMinimapShape and GetMinimapShape() or "ROUND"
    if shape ~= "ROUND" then
        local m = math.max(math.abs(x), math.abs(y))
        if m > 0 then x, y = x / m, y / m end
    end
    local w = (Minimap:GetWidth() / 2) + 5
    local h = (Minimap:GetHeight() / 2) + 5
    btn:ClearAllPoints()
    btn:SetPoint("CENTER", Minimap, "CENTER", x * w, y * h)
end

local function UpdateDrag()
    local mx, my = Minimap:GetCenter()
    local scale = Minimap:GetEffectiveScale()
    local cx, cy = GetCursorPosition()
    cx, cy = cx / scale, cy / scale
    BT.db.opts.minimapAngle = math.deg(atan2(cy - my, cx - mx)) % 360
    Reposition()
end

------------------------------------------------------------------------
-- Menú de clic derecho (propio, sin depender de EasyMenu)
------------------------------------------------------------------------
local menuButtons = {}

local function CloseMenu()
    if menu then menu:Hide() end
    if catcher then catcher:Hide() end
end

local function Entries()
    return {
        { "Open Forever BiS Wishlist", function() BT.UI.Toggle() end },
        { "Post my dungeon BiS in group chat", function() BT.ShareHere() end },
        { "Test the drop alert", function() BT.TestPopup() end },
        { "Rescan bags and gear", function() BT.Rescan() end },
        { "Journal status", function() BT.Print((BT.StatusText():gsub("\n", " · "))) end },
        { "Hide this button", function()
            M.SetShown(false)
            BT.Print("Minimap button hidden. Show it again in Options or with /bis minimap.")
        end },
    }
end

local function ShowMenu()
    if not menu then
        catcher = CreateFrame("Button", nil, UIParent)
        catcher:SetAllPoints(UIParent)
        catcher:SetFrameStrata("DIALOG")
        catcher:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        catcher:SetScript("OnClick", CloseMenu)
        catcher:Hide()

        menu = CreateFrame("Frame", nil, UIParent, TMPL)
        menu:SetFrameStrata("FULLSCREEN_DIALOG")
        menu:SetBackdrop({
            bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile = true, tileSize = 16, edgeSize = 12,
            insets = { left = 4, right = 4, top = 4, bottom = 4 },
        })
        menu:SetBackdropColor(0.08, 0.06, 0.04, 0.98)
        menu:SetBackdropBorderColor(0.7, 0.6, 0.3, 1)
        menu:Hide()
    end

    local list = Entries()
    for i, e in ipairs(list) do
        local b = menuButtons[i]
        if not b then
            b = CreateFrame("Button", nil, menu)
            b:SetSize(210, 20)
            b.t = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            b.t:SetPoint("LEFT", 8, 0)
            b.hl = b:CreateTexture(nil, "HIGHLIGHT")
            b.hl:SetColorTexture(1, 0.82, 0, 0.2)
            b.hl:SetAllPoints()
            menuButtons[i] = b
        end
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", 6, -6 - (i - 1) * 20)
        b.t:SetText(e[1])
        b:SetScript("OnClick", function()
            CloseMenu()
            e[2]()
        end)
        b:Show()
    end
    for k = #list + 1, #menuButtons do menuButtons[k]:Hide() end

    menu:SetSize(222, #list * 20 + 12)
    menu:ClearAllPoints()
    local scale = UIParent:GetEffectiveScale()
    local cx, cy = GetCursorPosition()
    menu:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", cx / scale + 10, cy / scale + 10)
    catcher:Show()
    menu:Show()
end

------------------------------------------------------------------------
-- El botón
------------------------------------------------------------------------
local function Create()
    if btn or not Minimap then return end
    btn = CreateFrame("Button", "BisTomeMinimapButton", Minimap)
    btn:SetSize(31, 31)
    btn:SetFrameStrata("MEDIUM")
    btn:SetFrameLevel(8)
    btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    btn:RegisterForDrag("LeftButton")
    if btn.SetFixedFrameStrata then btn:SetFixedFrameStrata(true) end
    if btn.SetFixedFrameLevel then btn:SetFixedFrameLevel(true) end

    local bg = btn:CreateTexture(nil, "BACKGROUND")
    bg:SetSize(21, 21)
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    bg:SetPoint("TOPLEFT", 6, -5)

    btn.icon = btn:CreateTexture(nil, "ARTWORK")
    btn.icon:SetSize(17, 17)
    btn.icon:SetTexture(ICON)
    btn.icon:SetTexCoord(0.1, 0.9, 0.1, 0.9) -- sin el marco exterior: dentro del aro del minimapa
    btn.icon:SetPoint("TOPLEFT", 7, -6)

    local ring = btn:CreateTexture(nil, "OVERLAY")
    ring:SetSize(53, 53)
    ring:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    ring:SetPoint("TOPLEFT")

    local hl = btn:CreateTexture(nil, "HIGHLIGHT")
    hl:SetTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    hl:SetBlendMode("ADD")
    hl:SetAllPoints()

    btn:SetScript("OnClick", function(_, button)
        if button == "RightButton" then
            ShowMenu()
        else
            CloseMenu()
            BT.UI.Toggle()
        end
    end)

    btn:SetScript("OnDragStart", function(self)
        self.dragging = true
        GameTooltip:Hide()
        self:SetScript("OnUpdate", UpdateDrag)
    end)
    btn:SetScript("OnDragStop", function(self)
        self.dragging = false
        self:SetScript("OnUpdate", nil)
    end)

    btn:SetScript("OnEnter", function(self)
        if self.dragging then return end
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("Forever BiS Wishlist", 1, 0.82, 0)
        local have, total = BT.Counts()
        if total > 0 then
            GameTooltip:AddLine(string.format("You have %d of %d BiS (%s)", have, total, BT.ActiveSet().name), 0.8, 0.8, 0.8)
        end
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Left-click: open", 1, 1, 1)
        GameTooltip:AddLine("Right-click: menu", 1, 1, 1)
        GameTooltip:AddLine("Drag: move the button", 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function() GameTooltip:Hide() end)

    Reposition()
end

function M.Update()
    if not BT.db then return end
    Create()
    if not btn then return end
    if BT.db.opts.minimapShow then
        btn:Show()
        Reposition()
    else
        btn:Hide()
        CloseMenu()
    end
end

function M.SetShown(v)
    BT.db.opts.minimapShow = v and true or false
    M.Update()
    BT.Notify("opts")
end

function M.Toggle()
    M.SetShown(not BT.db.opts.minimapShow)
end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", function() M.Update() end)

local ADDON, BT = ...

local function AddLines(tip, id)
    if not id or not BT.db or not BT.db.opts.tooltip then return end
    if tip.__btId == id then return end -- ya añadido en este tooltip
    local hits = BT.FindItem(id)
    if #hits == 0 then return end
    tip.__btId = id

    tip:AddLine(" ")
    local shown = 0
    for _, h in ipairs(hits) do
        if shown >= 4 then break end
        local slotName = BT.SLOT[h.slot].name
        if h.rank == 1 then
            tip:AddLine(BT.STAR .. " BiS · " .. slotName .. " · " .. h.set.name, 1, 0.82, 0)
        else
            tip:AddLine("Alternative " .. (h.rank - 1) .. " · " .. slotName .. " · " .. h.set.name, 0.6, 0.8, 1)
        end
        shown = shown + 1
    end

    local first = hits[1]
    local where = BT.OwnedWhere(first.entry)
    if where then
        tip:AddLine("You have it (" .. BT.OWNED_TXT[where] .. ")", 0.25, 1, 0.25)
    else
        local line = "Missing"
        local txt = BT.SourceText(BT.ResolveSource(first.entry))
        if txt then line = line .. " — " .. txt end
        tip:AddLine(line, 1, 0.4, 0.4)
    end
end

local function ItemIdFromTooltip(tip)
    if not tip.GetItem then return nil end
    local _, link = tip:GetItem()
    return link and tonumber(link:match("item:(%d+)")) or nil
end

local tips = {
    "GameTooltip", "ItemRefTooltip",
    "ShoppingTooltip1", "ShoppingTooltip2",
    "ItemRefShoppingTooltip1", "ItemRefShoppingTooltip2",
}

local function Setup()
    local usePostCall = TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall
        and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item

    for _, name in ipairs(tips) do
        local tip = _G[name]
        if tip and tip.HookScript then
            pcall(tip.HookScript, tip, "OnTooltipCleared", function(self) self.__btId = nil end)
            if not usePostCall then
                pcall(tip.HookScript, tip, "OnTooltipSetItem", function(self)
                    AddLines(self, ItemIdFromTooltip(self))
                    self:Show() -- recalcula el tamaño con las líneas nuevas
                end)
            end
        end
    end

    if usePostCall then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tip, data)
            local id = data and data.id
            if not id then id = ItemIdFromTooltip(tip) end
            AddLines(tip, id)
        end)
    end
end

-- Ventana del vendedor: una estrella en los objetos que son tu BiS (y un cuadrado azul en las alternativas)
-- y que aún no tienes.
local MARK_BIS = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_1"
local MARK_ALT = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_6"

local function MarkMerchant()
    local perPage = MERCHANT_ITEMS_PER_PAGE or 10
    local page = (MerchantFrame and MerchantFrame.page) or 1
    for i = 1, perPage do
        local btn = _G["MerchantItem" .. i .. "ItemButton"]
        if btn then
            local mark = btn.__btMark
            if not mark then
                mark = btn:CreateTexture(nil, "OVERLAY", nil, 7)
                mark:SetSize(20, 20)
                mark:SetPoint("TOPLEFT", btn, "TOPLEFT", -6, 6)
                btn.__btMark = mark
            end
            local tex
            if BT.db and BT.db.opts.tooltip then
                local index = (page - 1) * perPage + i
                local link = GetMerchantItemLink and GetMerchantItemLink(index)
                local id = link and tonumber(link:match("item:(%d+)"))
                if id then
                    for _, h in ipairs(BT.FindItem(id)) do
                        if not BT.OwnedWhere(h.entry) then
                            tex = (h.rank == 1) and MARK_BIS or MARK_ALT
                            if h.rank == 1 then break end
                        end
                    end
                end
            end
            mark:SetTexture(tex)
            mark:SetShown(tex ~= nil)
        end
    end
end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", function()
    Setup()
    if hooksecurefunc and _G.MerchantFrame_UpdateMerchantInfo then
        hooksecurefunc("MerchantFrame_UpdateMerchantInfo", function() pcall(MarkMerchant) end)
        if _G.MerchantFrame_UpdateBuybackInfo then
            hooksecurefunc("MerchantFrame_UpdateBuybackInfo", function()
                for i = 1, (BUYBACK_ITEMS_PER_PAGE or 12) do
                    local btn = _G["MerchantItem" .. i .. "ItemButton"]
                    if btn and btn.__btMark then btn.__btMark:Hide() end
                end
            end)
        end
    end
end)

local _, addon = ...
local buttons = {}
local trackButton
local activeVendor, activeLocation
local pendingPurchases = {}
local cursorPurchase
local PURCHASE_TIMEOUT = 5

local function ReadVendor()
    local name = UnitName("npc")
    if issecretvalue and issecretvalue(name) then
        name = nil
    end
    if not name then
        return
    end

    local zone = GetRealZoneText()
    if not zone or zone == "" then
        zone = GetZoneText()
    end
    if not zone or zone == "" then
        zone = "Unknown zone"
    end

    local guid = UnitGUID("npc")
    local npcID
    if not (issecretvalue and issecretvalue(guid)) and guid then
        npcID = guid:match("^[^-]+%-[^-]+%-[^-]+%-[^-]+%-[^-]+%-(%d+)%-")
    end
    return npcID or (name .. "@" .. zone), name, zone
end

local function RememberVendorLocation(vendorKey, zone)
    if activeVendor ~= vendorKey then
        activeVendor, activeLocation = vendorKey, nil
    end
    if activeLocation then
        return
    end

    activeLocation = addon.GetInteractionLocation()
    if not activeLocation then
        return
    end

    local prefix = vendorKey .. "/"
    local updated = false
    for _, items in ipairs({ addon.character.items, addon.account.items }) do
        for key, entry in pairs(items) do
            if not entry.location and key:sub(1, #prefix) == prefix
                and (entry.zone == zone or entry.zone == "Unknown zone") then
                entry.location = activeLocation
                entry.zone = zone
                updated = true
            end
        end
    end
    if updated then
        addon.RefreshList()
    end
end

local function ReadProduct(index, info)
    local link = GetMerchantItemLink(index)
    local itemID = GetMerchantItemID(index) or (link and tonumber(link:match("|Hitem:(%d+)")))
    if not itemID and not info.currencyID and not info.spellID then
        local tooltip = C_TooltipInfo.GetMerchantItem(index)
        if tooltip and tooltip.type == Enum.TooltipDataType.Item and tooltip.id and tooltip.id > 0 then
            itemID = tooltip.id
        end
    end
    if info.currencyID then
        return "currency:" .. info.currencyID, link, itemID
    end
    if itemID then
        return "item:" .. itemID, link, itemID
    end
    if info.spellID then
        return "spell:" .. info.spellID, link
    end
    return link and (link:match("|H([^|]+)|h") or link) or ("name:" .. (info.name or index)), link
end

local function ReadPurchase(index)
    if type(index) ~= "number" or index <= 0 or not MerchantFrame:IsVisible() or MerchantFrame.selectedTab ~= 1 then
        return
    end

    local vendorKey = ReadVendor()
    local info = C_MerchantFrame.GetItemInfo(index)
    if not vendorKey or not info then
        return
    end

    local product, _, itemID = ReadProduct(index, info)
    local key, entry = addon.FindTrackedProduct(product, vendorKey .. "/" .. product)
    local receipts = {}
    if itemID then
        receipts[#receipts + 1] = "item:" .. itemID
    end
    if info.currencyID then
        receipts[#receipts + 1] = "currency:" .. info.currencyID
    elseif not itemID and info.spellID then
        receipts[#receipts + 1] = "spell:" .. info.spellID
    end
    return { key = key, entry = entry, receipts = receipts }
end

local function ForgetPurchase(purchase)
    for _, receipt in ipairs(purchase.receipts) do
        if pendingPurchases[receipt] == purchase then
            pendingPurchases[receipt] = nil
        end
    end
end

local function WaitForPurchaseReceipt(purchase)
    if not purchase then
        return
    end
    for _, receipt in ipairs(purchase.receipts) do
        pendingPurchases[receipt] = purchase.entry and purchase or nil
    end
    if purchase.entry and #purchase.receipts > 0 then
        C_Timer.After(PURCHASE_TIMEOUT, function() ForgetPurchase(purchase) end)
    end
end

local function ConfirmPurchase(receipt)
    local purchase = pendingPurchases[receipt]
    if not purchase then
        return
    end
    ForgetPurchase(purchase)
    -- Compare the saved record so a delayed receipt cannot remove a replacement entry.
    if addon.character.items[purchase.key] == purchase.entry then
        addon.RemoveEntry(purchase.key, false)
    elseif addon.account.items[purchase.key] == purchase.entry then
        addon.RemoveEntry(purchase.key, true)
    end
end

local function ReceiptPattern(format)
    if not format then
        return nil
    end
    local pattern = format:gsub("%%%d+%$", "%%"):gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1")
    return "^" .. pattern:gsub("%%%%s", ".+"):gsub("%%%%d", "%%d+") .. "$"
end

local function InstallPurchaseTracking()
    local single = ReceiptPattern(LOOT_ITEM_PUSHED_SELF)
    local multiple = ReceiptPattern(LOOT_ITEM_PUSHED_SELF_MULTIPLE)
    local vendorCurrencySource = Enum.CurrencySource and Enum.CurrencySource.Vendor or 5
    local events = CreateFrame("Frame")
    events:RegisterEvent("CHAT_MSG_LOOT")
    events:RegisterEvent("CURRENCY_DISPLAY_UPDATE")
    events:RegisterEvent("LEARNED_SPELL_IN_SKILL_LINE")
    events:RegisterEvent("CURSOR_CHANGED")
    events:SetScript("OnEvent", function(_, event, value, _, change, source)
        if event == "CURSOR_CHANGED" then
            if cursorPurchase and GetCursorInfo() ~= "merchant" then
                local cleared = cursorPurchase
                -- The native bag click's post-hook still needs the held offer this frame.
                C_Timer.After(0, function()
                    if cursorPurchase == cleared then
                        cursorPurchase = nil
                    end
                end)
            end
        elseif event == "CHAT_MSG_LOOT" then
            if not next(pendingPurchases) or (issecretvalue and issecretvalue(value)) or type(value) ~= "string" then
                return
            end
            local itemID = value:match("|Hitem:(%d+)")
            if itemID and ((single and value:match(single)) or (multiple and value:match(multiple))) then
                ConfirmPurchase("item:" .. itemID)
            end
        elseif event == "CURRENCY_DISPLAY_UPDATE" then
            if value and change and change > 0 and source == vendorCurrencySource then
                ConfirmPurchase("currency:" .. value)
            end
        elseif value then
            ConfirmPurchase("spell:" .. value)
        end
    end)

    hooksecurefunc("BuyMerchantItem", function(index)
        WaitForPurchaseReceipt(ReadPurchase(index))
    end)
    hooksecurefunc("PickupMerchantItem", function(index)
        local kind, slot = GetCursorInfo()
        cursorPurchase = kind == "merchant" and slot == index and ReadPurchase(index) or nil
    end)
    local function ObserveBagDrop()
        if cursorPurchase and GetCursorInfo() ~= "merchant" then
            WaitForPurchaseReceipt(cursorPurchase)
            cursorPurchase = nil
        end
    end
    hooksecurefunc(C_Container, "PickupContainerItem", ObserveBagDrop)
    if PutItemInBackpack then
        hooksecurefunc("PutItemInBackpack", ObserveBagDrop)
    end
    if PutItemInBag then
        hooksecurefunc("PutItemInBag", ObserveBagDrop)
    end
end

local function ReadCosts(index, info)
    local costs = {}
    if info.hasExtendedCost then
        local count = GetMerchantItemCostInfo(index)
        if count > 0 then
            for costIndex = 1, math.max(count, MAX_ITEM_COST) do
                local icon, amount, link, name = GetMerchantItemCostItem(index, costIndex)
                if amount and (icon or link or name) then
                    local cost = {
                        icon = icon,
                        amount = amount,
                        link = link,
                        name = name or (link and link:match("|h%[(.-)%]|h")),
                    }
                    addon.IdentifyMerchantCost(cost, index, costIndex, name)
                    costs[#costs + 1] = cost
                end
            end
        end
    end
    return costs
end

local function BuildOffer(vendor, zone, index, info, product, link, itemID)
    local name, icon = info.name, info.texture
    if info.currencyID then
        name, icon = CurrencyContainerUtil.GetCurrencyContainerInfo(
            info.currencyID, info.numAvailable, name, icon, nil)
    end
    local offer = {
        product = product,
        vendor = vendor,
        zone = zone,
        location = activeLocation,
        name = (name and name ~= "" and name) or (link and link:match("|h%[(.-)%]|h")) or "Vendor item",
        icon = icon,
        link = link,
        itemID = itemID,
        currencyID = info.currencyID,
        spellID = info.spellID,
        quantity = math.max(info.stackCount or 1, 1),
        copper = info.price or 0,
        costs = ReadCosts(index, info),
    }
    addon.GetOfferName(offer)
    return offer
end

local function CatalogKey(vendorKey, zone)
    return vendorKey .. "\n" .. zone
end

local function TrackVendor()
    if not MerchantFrame:IsVisible() or MerchantFrame.selectedTab ~= 1 then
        return
    end
    local vendorKey, vendor, zone = ReadVendor()
    if not vendorKey then
        return
    end
    RememberVendorLocation(vendorKey, zone)

    local filter = GetMerchantFilter()
    local changedFilter = filter and filter ~= LE_LOOT_FILTER_ALL
    if changedFilter then
        SetMerchantFilter(LE_LOOT_FILTER_ALL)
    end
    local offers, complete = {}, true
    for index = 1, GetMerchantNumItems() do
        local info = C_MerchantFrame.GetItemInfo(index)
        if not info then
            complete = false
            break
        end
        local product, link, itemID = ReadProduct(index, info)
        offers[#offers + 1] = {
            key = vendorKey .. "/" .. product,
            entry = BuildOffer(vendor, zone, index, info, product, link, itemID),
        }
    end
    if changedFilter then
        SetMerchantFilter(filter)
    end
    if not complete then
        UIErrorsFrame:AddMessage("Vendor inventory is still loading. Try again in a moment.", 1, 0.45, 0.3)
        return
    end

    addon.character.vendors[CatalogKey(vendorKey, zone)] = { vendor = vendor, zone = zone, offers = offers }
    trackButton:SetText("Refresh Vendor")
    addon.OpenList()
end

local function BackfillCostIDs(entry, index, info)
    local currentCosts
    local updated = false
    for _, saved in ipairs(entry.costs) do
        if not addon.GetCostIdentity(saved) then
            currentCosts = currentCosts or ReadCosts(index, info)
            for _, current in ipairs(currentCosts) do
                if (current.currencyID or current.itemID) and current.name == saved.name and current.icon == saved.icon then
                    saved.currencyID, saved.itemID = current.currencyID, current.itemID
                    updated = true
                    break
                end
            end
        end
    end
    return updated
end

local function HideButtons()
    for _, button in pairs(buttons) do
        button:Hide()
    end
    if trackButton then
        trackButton:Hide()
    end
end

local function ToggleEntry(button)
    if not MerchantFrame:IsVisible() or MerchantFrame.selectedTab ~= 1 then
        return
    end

    local vendorKey, vendor, zone = ReadVendor()
    local index = button:GetParent().ItemButton:GetID()
    local info = C_MerchantFrame.GetItemInfo(index)
    if not vendorKey or not info then
        return
    end

    local product, link, itemID = ReadProduct(index, info)
    local key = vendorKey .. "/" .. product
    if key ~= button.offerKey then
        addon.RefreshMerchantButtons()
        return
    end

    if addon.character.items[key] then
        addon.RemoveEntry(key, false)
    elseif addon.account.items[key] then
        addon.RemoveEntry(key, true)
    else
        RememberVendorLocation(vendorKey, zone)
        addon.AddEntry(key, BuildOffer(vendor, zone, index, info, product, link, itemID))
    end
end

local function CreateToggle(slot)
    local button = CreateFrame("Button", nil, slot, "BackdropTemplate")
    button:SetSize(14, 14)
    button:SetPoint("BOTTOMRIGHT", 1, -3)
    button:SetFrameLevel(slot:GetFrameLevel() + 5)
    button:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    local bg = button:CreateTexture(nil, "BACKGROUND")
    bg:SetPoint("TOPLEFT", 1, -1)
    bg:SetPoint("BOTTOMRIGHT", -1, 1)
    bg:SetColorTexture(0.09, 0.08, 0.07, 0.95)
    local symbol = button:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    symbol:SetPoint("CENTER", 0, 1)
    button.symbol = symbol
    button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    button:RegisterForClicks("LeftButtonUp")
    button:SetScript("OnClick", ToggleEntry)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(self.hint)
        GameTooltip:Show()
    end)
    local function HideTooltip(self)
        if GameTooltip:IsOwned(self) then
            GameTooltip:Hide()
        end
    end
    button:SetScript("OnLeave", HideTooltip)
    button:SetScript("OnHide", HideTooltip)
    return button
end

function addon.RefreshMerchantButtons()
    if not MerchantFrame or not MerchantFrame:IsVisible() or MerchantFrame.selectedTab ~= 1 then
        HideButtons()
        return
    end

    local vendorKey, _, zone = ReadVendor()
    if not vendorKey then
        HideButtons()
        return
    end
    RememberVendorLocation(vendorKey, zone)
    local tracked = addon.character.vendors[CatalogKey(vendorKey, zone)]
    trackButton:SetText(tracked and "Refresh Vendor" or "Track Vendor")
    trackButton:Show()

    local updatedCosts = false
    for slotIndex = 1, MERCHANT_ITEMS_PER_PAGE do
        local slot = _G["MerchantItem" .. slotIndex]
        local itemButton = slot and slot.ItemButton
        local index = itemButton and itemButton.hasItem and itemButton:GetID()
        local info = index and itemButton:IsShown() and C_MerchantFrame.GetItemInfo(index)
        local button = buttons[slotIndex]
        if info then
            local product = ReadProduct(index, info)
            local key = vendorKey .. "/" .. product
            local personal = addon.character.items[key]
            local shared = addon.account.items[key]
            if personal and BackfillCostIDs(personal, index, info) then
                updatedCosts = true
            end
            if shared and BackfillCostIDs(shared, index, info) then
                updatedCosts = true
            end
            if not button then
                button = CreateToggle(slot)
                buttons[slotIndex] = button
            end
            button.offerKey = key
            if personal or shared then
                button.symbol:SetText("-")
                button.symbol:SetTextColor(1, 0.8, 0.45)
                button:SetBackdropBorderColor(0.59, 0.42, 0.19)
                button.hint = personal and "Remove from this character's list" or "Remove from Global"
            else
                button.symbol:SetText("+")
                button.symbol:SetTextColor(0.72, 0.94, 0.62)
                button:SetBackdropBorderColor(0.34, 0.48, 0.28)
                button.hint = "Add to Unsorted"
            end
            if GameTooltip:IsOwned(button) then
                GameTooltip:SetText(button.hint)
            end
            button:Show()
        elseif button then
            button:Hide()
        end
    end
    if updatedCosts then
        addon.RefreshList()
    end
end

function addon.InstallMerchantHooks()
    if not MerchantFrame or not MerchantFrame_UpdateMerchantInfo or not MerchantFrame_UpdateBuybackInfo then
        return false
    end
    trackButton = CreateFrame("Button", nil, MerchantFrame, "UIPanelButtonTemplate")
    trackButton:SetSize(96, 22)
    trackButton:SetPoint("TOPLEFT", 72, -34)
    trackButton:SetScript("OnClick", TrackVendor)
    hooksecurefunc("MerchantFrame_UpdateMerchantInfo", addon.RefreshMerchantButtons)
    hooksecurefunc("MerchantFrame_UpdateBuybackInfo", HideButtons)
    MerchantFrame:HookScript("OnHide", function()
        activeVendor, activeLocation = nil, nil
        cursorPurchase = nil
        HideButtons()
    end)
    InstallPurchaseTracking()
    addon.RefreshMerchantButtons()
    return true
end

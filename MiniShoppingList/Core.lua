local addonName, addon = ...
local requestedItems = {}
local itemRefreshScheduled

function addon.RequestOfferItemData(itemID)
    if requestedItems[itemID] == nil then
        requestedItems[itemID] = true
        C_Item.RequestLoadItemDataByID(itemID)
    end
end

function addon.GetOfferName(entry)
    if entry.name and entry.name ~= "" and entry.name ~= "Vendor item" then
        return entry.name
    end
    if not entry.itemID then
        return "Vendor item"
    end

    local name, link = C_Item.GetItemInfo(entry.itemID)
    if not name or name == "" then
        name = C_Item.GetItemNameByID(entry.itemID)
    end
    if name and name ~= "" then
        entry.name, entry.link = name, entry.link or link
        return name
    end
    addon.RequestOfferItemData(entry.itemID)
    return "Item #" .. entry.itemID
end

function addon.GetEntryProduct(key, entry)
    if entry.product then
        return entry.product
    elseif entry.currencyID then
        return "currency:" .. entry.currencyID
    elseif entry.itemID then
        return "item:" .. entry.itemID
    elseif entry.spellID then
        return "spell:" .. entry.spellID
    end
    return key:match("^[^/]+/(.+)$")
end

function addon.FindTrackedProduct(product, preferredKey)
    local personal, shared = addon.character.items, addon.account.items
    local exact = preferredKey and (personal[preferredKey] or shared[preferredKey])
    if exact then
        return preferredKey, exact
    end
    for _, items in ipairs({ personal, shared }) do
        local match
        for key, entry in pairs(items) do
            if addon.GetEntryProduct(key, entry) == product and (not match or key < match) then
                match = key
            end
        end
        if match then
            return match, items[match]
        end
    end
end

function addon.AddEntry(key, entry)
    if addon.character.items[key] or addon.account.items[key] then
        return
    end
    entry.category = 1
    addon.character.items[key] = entry
    addon.RefreshMerchantButtons()
    addon.OpenList(key, 1)
end

function addon.RemoveEntry(key, shared)
    local items = shared and addon.account.items or addon.character.items
    items[key] = nil
    addon.RefreshMerchantButtons()
    addon.RefreshList()
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("ITEM_DATA_LOAD_RESULT")
events:SetScript("OnEvent", function(self, event, arg1, success)
    if event == "ITEM_DATA_LOAD_RESULT" then
        local itemID = arg1
        if requestedItems[itemID] then
            requestedItems[itemID] = false
            if success and not itemRefreshScheduled then
                itemRefreshScheduled = true
                C_Timer.After(0, function()
                    itemRefreshScheduled = nil
                    addon.RefreshList()
                end)
            end
        end
        return
    end

    if arg1 == addonName then
        MiniShoppingListDB = MiniShoppingListDB or { items = {} }
        MiniShoppingListCharacterDB = MiniShoppingListCharacterDB or { categories = { "Unsorted" }, items = {} }
        addon.account = MiniShoppingListDB
        addon.character = MiniShoppingListCharacterDB
        addon.character.collapsed = addon.character.collapsed or {}
        addon.character.vendors = addon.character.vendors or {}

        SLASH_MINISHOPPINGLIST1 = "/minilist"
        SlashCmdList.MINISHOPPINGLIST = addon.ToggleList
    end

    if addon.character and addon.InstallMerchantHooks() then
        self:UnregisterEvent("ADDON_LOADED")
    end
end)

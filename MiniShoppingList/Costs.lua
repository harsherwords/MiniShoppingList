local _, addon = ...

function addon.GetCostIdentity(cost)
    if cost.currencyID then
        return "currency", cost.currencyID
    elseif cost.itemID then
        return "item", cost.itemID
    elseif cost.link then
        local kind, id = cost.link:match("|H(%a+):(%d+)")
        if kind == "currency" or kind == "item" then
            return kind, tonumber(id)
        end
    end
end

function addon.IdentifyMerchantCost(cost, slot, costIndex, currencyName)
    local kind, id = addon.GetCostIdentity(cost)
    if not id then
        local data = C_TooltipInfo.GetMerchantCostItem(slot, costIndex)
        if data and data.id and data.id > 0 then
            if data.type == Enum.TooltipDataType.Currency then
                kind, id = "currency", data.id
            elseif not currencyName and data.type == Enum.TooltipDataType.Item then
                kind, id = "item", data.id
            end
        end
    end
    if not id and currencyName then
        for _, currencyID in ipairs(C_MerchantFrame.GetMerchantCurrencies() or {}) do
            local info = C_CurrencyInfo.GetCurrencyInfo(currencyID)
            if info and info.name == currencyName and info.iconFileID == cost.icon then
                kind, id = "currency", currencyID
                break
            end
        end
    end
    if kind == "currency" then
        cost.currencyID = id
    elseif kind == "item" then
        cost.itemID = id
    end
end

local function NameAndIcon(name, icon)
    return (name or "") .. "\n" .. tostring(icon or "")
end

local function IndexCurrency(index, key, id)
    if index[key] == nil then
        index[key] = id
    elseif index[key] ~= id then
        index[key] = false
    end
end

function addon.BuildCostTotals()
    local copper, costs = 0, {}
    local currencies, needsCurrencyLookup = {}, false
    for _, items in ipairs({ addon.character.items, addon.account.items }) do
        for _, entry in pairs(items) do
            copper = copper + entry.copper
            for _, cost in ipairs(entry.costs) do
                if cost.amount > 0 then
                    costs[#costs + 1] = cost
                    local kind, id = addon.GetCostIdentity(cost)
                    if kind == "currency" and cost.name then
                        IndexCurrency(currencies, NameAndIcon(cost.name, cost.icon), id)
                    elseif not id and cost.name then
                        needsCurrencyLookup = true
                    end
                end
            end
        end
    end

    if needsCurrencyLookup then
        for i = 1, C_CurrencyInfo.GetCurrencyListSize() do
            local info = C_CurrencyInfo.GetCurrencyListInfo(i)
            if info and not info.isHeader and info.currencyID and info.currencyID > 0 then
                IndexCurrency(currencies, NameAndIcon(info.name, info.iconFileID), info.currencyID)
            end
        end
    end

    local totals, byKey = {}, {}
    if copper > 0 then
        totals[1] = { kind = "money", name = "Money", needed = copper }
    end
    for _, cost in ipairs(costs) do
        local kind, id = addon.GetCostIdentity(cost)
        local nameAndIcon = NameAndIcon(cost.name, cost.icon)
        if not id and cost.name and not cost.link and currencies[nameAndIcon] then
            kind, id = "currency", currencies[nameAndIcon]
        end
        local key = id and (kind .. ":" .. id) or nameAndIcon
        local total = byKey[key]
        if not total then
            local currency = kind == "currency" and C_CurrencyInfo.GetCurrencyInfo(id)
            local itemName = not cost.name and kind == "item" and C_Item.GetItemInfo(id)
            total = {
                key = key,
                kind = kind,
                id = id,
                name = (currency and currency.name) or cost.name or itemName or "Unknown cost",
                icon = (currency and currency.iconFileID) or cost.icon,
                needed = 0,
            }
            byKey[key] = total
            totals[#totals + 1] = total
        end
        total.needed = total.needed + cost.amount
    end

    table.sort(totals, function(a, b)
        if a.kind == "money" or b.kind == "money" then
            return a.kind == "money" and b.kind ~= "money"
        elseif a.name == b.name then
            return a.key < b.key
        end
        return a.name < b.name
    end)
    return totals
end

function addon.RefreshAvailableAmounts(totals)
    local bagCosts = {}
    for _, total in ipairs(totals) do
        if total.kind == "money" then
            total.available = GetMoney()
        elseif total.kind == "currency" then
            local info = C_CurrencyInfo.GetCurrencyInfo(total.id)
            total.available = info and info.quantity
        elseif total.kind == "item" then
            bagCosts[total.id] = total
            total.available = 0
        end
    end

    if next(bagCosts) then
        for bag = Enum.BagIndex.Backpack, Enum.BagIndex.ReagentBag or NUM_BAG_SLOTS do
            for slot = 1, C_Container.GetContainerNumSlots(bag) do
                local item = C_Container.GetContainerItemInfo(bag, slot)
                local total = item and bagCosts[item.itemID]
                if total then
                    total.available = total.available + item.stackCount
                end
            end
        end
    end
end

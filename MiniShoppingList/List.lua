local _, addon = ...
local panel
local headers, rows, totalRows = {}, {}, {}
local vendorHeaders, vendorRows, expandedVendors = {}, {}, {}
local PANEL_WIDTH, PANEL_HEIGHT = 520, 500
local VENDOR_WIDTH, PANE_GAP = 340, 8
local HEADER_HEIGHT, ROW_HEIGHT = 24, 84
local VENDOR_ROW_HEIGHT = 52
local TOTAL_ROW_HEIGHT = 20
local QUESTION_MARK = 134400

local function AddText(parent, font)
    local text = parent:CreateFontString(nil, "OVERLAY", font)
    text:SetJustifyH("LEFT")
    text:SetWordWrap(false)
    return text
end

local function AddItemName(parent, font)
    local text = AddText(parent, font)
    text:SetAllPoints()
    text:SetWordWrap(true)
    text:SetMaxLines(2)
    text:SetJustifyV("TOP")
    return text
end

local function ItemNameWithQuantity(entry)
    local name = addon.GetOfferName(entry)
    return entry.quantity > 1 and (name .. " x" .. entry.quantity) or name
end

local function AddBackground(parent, r, g, b, a)
    local texture = parent:CreateTexture(nil, "BACKGROUND")
    texture:SetAllPoints()
    texture:SetColorTexture(r, g, b, a)
    return texture
end

local function HideTooltip(self)
    if GameTooltip:IsOwned(self) then
        GameTooltip:Hide()
    end
end

local function SetTooltipScript(widget, onEnter)
    widget:SetScript("OnEnter", onEnter)
    widget:SetScript("OnLeave", HideTooltip)
    widget:SetScript("OnHide", HideTooltip)
end

local function SetHint(widget)
    SetTooltipScript(widget, function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(self.hint, 1, 1, 1, 1, true)
        GameTooltip:Show()
    end)
end

local function MoveEntry(row, direction)
    local globalSection = #addon.character.categories + 1
    local destination = row.section + direction
    if destination < 1 or destination > globalSection then
        return
    end

    local fromGlobal = row.section == globalSection
    local toGlobal = destination == globalSection
    local from = fromGlobal and addon.account.items or addon.character.items
    local entry = from[row.key]
    if not entry then
        return
    end
    if fromGlobal ~= toGlobal then
        local to = toGlobal and addon.account.items or addon.character.items
        to[row.key] = to[row.key] or entry
        from[row.key] = nil
        entry = to[row.key]
    end
    if toGlobal then
        entry.category = nil
    else
        entry.category = destination
    end
    addon.RefreshList(row.key, destination)
end

local function ShowItem(self)
    local entry = self:GetParent().entry
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if entry.link then
        GameTooltip:SetHyperlink(entry.link)
    elseif entry.itemID then
        GameTooltip:SetItemByID(entry.itemID)
    elseif entry.currencyID then
        GameTooltip:SetCurrencyTokenByID(entry.currencyID)
    elseif entry.spellID then
        GameTooltip:SetSpellByID(entry.spellID)
    else
        GameTooltip:SetText(entry.name)
    end
    GameTooltip:Show()
end

local function CreateItemLinkButton(row)
    local button = CreateFrame("Button", nil, row)
    button:RegisterForClicks("LeftButtonUp")
    button:SetScript("OnClick", function(self)
        if not IsModifiedClick("CHATLINK") then
            return
        end

        local entry = self:GetParent().entry
        local link = entry.link
        if not link and entry.itemID then
            link = select(2, C_Item.GetItemInfo(entry.itemID))
        end
        if not link and entry.currencyID then
            link = C_CurrencyInfo.GetCurrencyLink(entry.currencyID)
        end
        if not link and entry.spellID then
            link = C_Spell.GetSpellLink(entry.spellID)
        end
        if link then
            HandleModifiedItemClick(link)
        end
    end)
    SetTooltipScript(button, ShowItem)
    return button
end

local function CostText(entry)
    local parts = {}
    if entry.copper > 0 then
        parts[1] = C_CurrencyInfo.GetCoinTextureString(entry.copper, 13)
    end
    for _, cost in ipairs(entry.costs) do
        if cost.icon then
            parts[#parts + 1] = ("%d |T%s:13:13|t"):format(cost.amount, cost.icon)
        else
            parts[#parts + 1] = ("%d %s"):format(cost.amount, cost.name or "Currency")
        end
    end
    return #parts > 0 and table.concat(parts, "    ") or "Free"
end

local function ShowCost(self)
    local entry = self:GetParent().entry
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText("Vendor price")
    if entry.copper > 0 then
        GameTooltip:AddLine(C_CurrencyInfo.GetCoinText(entry.copper), 1, 1, 1)
    elseif #entry.costs == 0 then
        GameTooltip:AddLine("Free", 1, 1, 1)
    end
    for _, cost in ipairs(entry.costs) do
        local label = cost.link or cost.name or "Currency"
        GameTooltip:AddDoubleLine(label, tostring(cost.amount), 1, 1, 1, 1, 1, 1)
    end
    GameTooltip:Show()
end

local function MakeArrow(row, direction)
    local art = "Interface\\Buttons\\UI-ScrollBar-Scroll" .. (direction < 0 and "Up" or "Down") .. "Button-"
    local arrow = CreateFrame("Button", nil, row)
    arrow:SetSize(21, 21)
    arrow:SetNormalTexture(art .. "Up")
    arrow:SetPushedTexture(art .. "Down")
    arrow:SetDisabledTexture(art .. "Disabled")
    arrow:SetHighlightTexture(art .. "Highlight", "ADD")
    arrow:SetScript("OnClick", function() MoveEntry(row, direction) end)
    SetHint(arrow)
    return arrow
end

local function CreateRow(parent)
    local row = CreateFrame("Frame", nil, parent)
    row:SetHeight(ROW_HEIGHT)
    AddBackground(row, 0.16, 0.14, 0.11, 0.68)

    row.remove = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    row.remove:SetSize(23, 21)
    row.remove:SetPoint("TOPRIGHT", -6, -6)
    row.remove:SetText("-")
    row.remove:SetScript("OnClick", function()
        addon.RemoveEntry(row.key, row.section > #addon.character.categories)
    end)
    SetHint(row.remove)

    row.down = MakeArrow(row, 1)
    row.down:SetPoint("RIGHT", row.remove, "LEFT", -5, 0)
    row.up = MakeArrow(row, -1)
    row.up:SetPoint("RIGHT", row.down, "LEFT", -1, 0)

    row.waypoint = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    row.waypoint:SetSize(104, 22)
    row.waypoint:SetPoint("BOTTOMRIGHT", -6, 6)
    row.waypoint:SetText("Go To Waypoint")
    row.waypoint:SetMotionScriptsWhileDisabled(true)
    row.waypoint:SetScript("OnClick", function() addon.GoToWaypoint(row.entry) end)
    SetHint(row.waypoint)

    local icon = CreateItemLinkButton(row)
    icon:SetPoint("TOPLEFT", 7, -8)
    icon:SetSize(36, 36)
    row.icon = icon:CreateTexture(nil, "ARTWORK")
    row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    row.icon:SetAllPoints()

    local item = CreateItemLinkButton(row)
    item:SetPoint("TOPLEFT", row, "TOPLEFT", 51, -6)
    item:SetPoint("TOPRIGHT", row, "TOPRIGHT", -118, -6)
    item:SetHeight(27)
    row.name = AddItemName(item, "GameFontHighlight")

    local source = CreateFrame("Frame", nil, row)
    source:SetPoint("TOPLEFT", item, "BOTTOMLEFT", 0, -2)
    source:SetPoint("TOPRIGHT", item, "BOTTOMRIGHT", 0, -2)
    source:SetHeight(13)
    source:EnableMouse(true)
    SetHint(source)
    row.source = source
    row.sourceText = AddText(source, "GameFontHighlightSmall")
    row.sourceText:SetAllPoints()
    row.sourceText:SetTextColor(0.75, 0.71, 0.64)

    row.coordinates = AddText(row, "GameFontHighlightSmall")
    row.coordinates:SetPoint("TOPLEFT", source, "BOTTOMLEFT", 0, -2)
    row.coordinates:SetPoint("TOPRIGHT", source, "BOTTOMRIGHT", 0, -2)
    row.coordinates:SetHeight(13)
    row.coordinates:SetTextColor(0.68, 0.83, 0.93)

    local cost = CreateFrame("Frame", nil, row)
    cost:SetPoint("TOPLEFT", row.coordinates, "BOTTOMLEFT", 0, -2)
    cost:SetPoint("TOPRIGHT", row.coordinates, "BOTTOMRIGHT", 0, -2)
    cost:SetHeight(15)
    cost:EnableMouse(true)
    SetTooltipScript(cost, ShowCost)
    row.cost = AddText(cost, "GameFontHighlightSmall")
    row.cost:SetAllPoints()
    return row
end

local function RemoveCategory(section)
    local categories = addon.character.categories
    if section <= 1 or section > #categories then
        return
    end

    local items = addon.character.items
    for _, entry in pairs(items) do
        if entry.category == section then
            return
        end
    end

    addon.character.collapsed[categories[section]] = nil
    table.remove(categories, section)
    for _, entry in pairs(items) do
        if entry.category and entry.category > section then
            entry.category = entry.category - 1
        end
    end
    addon.RefreshList()
end

local function CreateHeader(parent)
    local header = CreateFrame("Frame", nil, parent)
    header:SetHeight(HEADER_HEIGHT)
    header.background = AddBackground(header, 0.29, 0.22, 0.12, 0.65)
    local toggle = CreateFrame("Button", nil, header)
    toggle:SetPoint("TOPLEFT")
    toggle:SetPoint("BOTTOMRIGHT", -36, 0)
    toggle:SetScript("OnClick", function(self)
        local collapsed = addon.character.collapsed
        collapsed[header.categoryName] = not collapsed[header.categoryName] or nil
        HideTooltip(self)
        addon.RefreshList(nil, header.section)
    end)
    SetHint(toggle)
    header.toggle = toggle
    header.chevron = toggle:CreateTexture(nil, "ARTWORK")
    header.chevron:SetSize(17, 17)
    header.chevron:SetPoint("LEFT", 3, 0)
    header.chevron:SetTexture("Interface\\Buttons\\UI-ScrollBar-ScrollDownButton-Up")
    header.name = AddText(toggle, "GameFontNormal")
    header.name:SetPoint("LEFT", 25, 0)
    header.name:SetPoint("RIGHT", -73, 0)
    header.scope = AddText(header, "GameFontHighlightSmall")
    header.scope:SetPoint("RIGHT", -8, 0)
    header.scope:SetText("Account-wide")
    header.scope:SetTextColor(0.68, 0.83, 0.93)

    header.remove = CreateFrame("Button", nil, header, "UIPanelButtonTemplate")
    header.remove:SetSize(23, 21)
    header.remove:SetPoint("RIGHT", -6, 0)
    header.remove:SetText("-")
    header.remove:SetMotionScriptsWhileDisabled(true)
    header.remove:SetScript("OnClick", function(self)
        HideTooltip(self)
        RemoveCategory(header.section)
    end)
    SetHint(header.remove)
    return header
end

local function Place(frame, top)
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", frame:GetParent(), "TOPLEFT", 0, -top)
    frame:SetPoint("TOPRIGHT", frame:GetParent(), "TOPRIGHT", 0, -top)
    frame:Show()
end

local function CategoryName(section)
    return addon.character.categories[section] or "Global"
end

local function SafeText(text)
    return (text:gsub("|", "||"))
end

local function AddTotalColumns(parent, font)
    local available = AddText(parent, font)
    available:SetJustifyH("RIGHT")
    available:SetWidth(112)
    available:SetPoint("RIGHT", -6, 0)

    local needed = AddText(parent, font)
    needed:SetJustifyH("RIGHT")
    needed:SetWidth(112)
    needed:SetPoint("RIGHT", available, "LEFT", -8, 0)
    return needed, available
end

local function CreateTotalRow(parent)
    local row = CreateFrame("Frame", nil, parent)
    row:SetHeight(TOTAL_ROW_HEIGHT)
    AddBackground(row, 0.16, 0.14, 0.11, 0.45)
    row.needed, row.available = AddTotalColumns(row, "GameFontHighlightSmall")
    row.name = AddText(row, "GameFontHighlightSmall")
    row.name:SetPoint("LEFT", 6, 0)
    row.name:SetPoint("RIGHT", row.needed, "LEFT", -8, 0)
    row:EnableMouse(true)
    SetHint(row)
    return row
end

local function UpdateScrollChild(scroll, content, height)
    content:SetSize(math.max(1, scroll:GetWidth()), math.max(height, scroll:GetHeight()))
    scroll:UpdateScrollChildRect()
    scroll:SetVerticalScroll(math.min(scroll:GetVerticalScroll(), scroll:GetVerticalScrollRange()))
end

local function CreateVendorHeader(parent, onToggle, onRemove)
    local header = CreateFrame("Button", nil, parent)
    header:SetHeight(HEADER_HEIGHT)
    AddBackground(header, 0.29, 0.22, 0.12, 0.65)
    header.chevron = header:CreateTexture(nil, "ARTWORK")
    header.chevron:SetSize(17, 17)
    header.chevron:SetPoint("LEFT", 3, 0)
    header.chevron:SetTexture("Interface\\Buttons\\UI-ScrollBar-ScrollDownButton-Up")
    header.label = AddText(header, "GameFontNormalSmall")
    header.label:SetPoint("LEFT", 25, 0)
    header.label:SetPoint("RIGHT", -34, 0)
    header:SetScript("OnClick", onToggle)
    SetHint(header)

    local remove = CreateFrame("Button", nil, header, "UIPanelButtonTemplate")
    remove:SetSize(23, 21)
    remove:SetPoint("RIGHT", -4, 0)
    remove:SetText("-")
    remove.hint = "Untrack vendor"
    remove:SetScript("OnClick", onRemove)
    SetHint(remove)
    header.remove = remove
    return header
end

local function IsOfferKnown(entry)
    if not entry.itemID then
        return entry.spellID ~= nil and C_SpellBook.IsSpellInSpellBook(entry.spellID) or false
    end

    local tooltip = C_TooltipInfo.GetItemByID(entry.itemID)
    if not tooltip or not tooltip.lines or #tooltip.lines < 2 then
        addon.RequestOfferItemData(entry.itemID)
        return false
    end
    local knownText = ITEM_SPELL_KNOWN or "Already known"
    for _, line in ipairs(tooltip.lines) do
        local text = line.leftText
        if not (issecretvalue and issecretvalue(text)) and type(text) == "string" then
            text = text:gsub("|cn[%w_]+:", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
            if strcmputf8i(strtrim(text), knownText) == 0 then
                return true
            end
        end
    end
    return false
end

local function CreateVendorRow(parent)
    local row = CreateFrame("Frame", nil, parent)
    row:SetHeight(VENDOR_ROW_HEIGHT)
    row.background = AddBackground(row, 0.16, 0.14, 0.11, 0.68)

    local icon = CreateItemLinkButton(row)
    icon:SetPoint("LEFT", 6, 0)
    icon:SetSize(28, 28)
    row.icon = icon:CreateTexture(nil, "ARTWORK")
    row.icon:SetAllPoints()
    row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

    local item = CreateItemLinkButton(row)
    item:SetPoint("TOPLEFT", row, "TOPLEFT", 40, -4)
    item:SetPoint("TOPRIGHT", row, "TOPRIGHT", -65, -4)
    item:SetHeight(27)
    row.name = AddItemName(item, "GameFontHighlightSmall")

    local cost = CreateFrame("Frame", nil, row)
    cost:SetPoint("TOPLEFT", item, "BOTTOMLEFT", 0, -2)
    cost:SetPoint("TOPRIGHT", item, "BOTTOMRIGHT", 0, -2)
    cost:SetHeight(15)
    cost:EnableMouse(true)
    SetTooltipScript(cost, ShowCost)
    row.cost = AddText(cost, "GameFontHighlightSmall")
    row.cost:SetAllPoints()

    row.known = AddText(row, "GameFontHighlightSmall")
    row.known:SetPoint("RIGHT", -6, -13)
    row.known:SetText("Already Known")
    row.known:SetTextColor(1, 0.43, 0.39)

    row.add = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    row.add:SetSize(53, 21)
    row.add:SetPoint("RIGHT", -5, 0)
    row.add:SetMotionScriptsWhileDisabled(true)
    row.add:SetScript("OnClick", function()
        if not IsOfferKnown(row.entry) and not addon.FindTrackedProduct(row.entry.product, row.offerKey) then
            addon.AddEntry(row.offerKey, CopyTable(row.entry))
        end
    end)
    SetHint(row.add)
    return row
end

local function RefreshVendorPane()
    if not panel.vendorPane:IsShown() then
        return
    end
    local catalogs = addon.character.vendors
    local query = strtrim(panel.vendorSearch:GetText()):lower()
    local searching = query ~= ""
    local hideKnown = addon.character.hideKnownVendorItems
    local knownThisView = {}
    local function IsKnown(entry)
        if not entry.itemID then
            return IsOfferKnown(entry)
        end
        local known = knownThisView[entry.itemID]
        if known == nil then
            known = IsOfferKnown(entry)
            knownThisView[entry.itemID] = known
        end
        return known
    end

    local order, displayedOffers = {}, {}
    for key, catalog in pairs(catalogs) do
        local offers = catalog.offers
        if searching or (hideKnown and expandedVendors[key]) then
            offers = {}
            for _, offer in ipairs(catalog.offers) do
                if (not searching or addon.GetOfferName(offer.entry):lower():find(query, 1, true))
                    and (not hideKnown or not IsKnown(offer.entry)) then
                    offers[#offers + 1] = offer
                end
            end
        end
        if not searching or #offers > 0 then
            order[#order + 1] = key
            displayedOffers[key] = offers
        end
    end
    table.sort(order, function(a, b)
        local first, second = catalogs[a], catalogs[b]
        if first.zone ~= second.zone then
            return first.zone < second.zone
        elseif first.vendor ~= second.vendor then
            return first.vendor < second.vendor
        end
        return a < b
    end)

    local tracked = {}
    for _, items in ipairs({ addon.character.items, addon.account.items }) do
        for key, entry in pairs(items) do
            local product = addon.GetEntryProduct(key, entry)
            if product then
                tracked[product] = true
            end
        end
    end

    local top, rowIndex = 0, 0
    local content = panel.vendorContent
    for _, row in ipairs(vendorRows) do
        row:Hide()
    end
    for i, key in ipairs(order) do
        local catalog = catalogs[key]
        local header = vendorHeaders[i] or CreateVendorHeader(content, function(self)
            if not self.searching then
                expandedVendors[self.catalogKey] = not expandedVendors[self.catalogKey] or nil
                RefreshVendorPane()
            end
        end, function(self)
            local catalogKey = self:GetParent().catalogKey
            HideTooltip(self)
            addon.character.vendors[catalogKey] = nil
            expandedVendors[catalogKey] = nil
            addon.RefreshMerchantButtons()
            RefreshVendorPane()
        end)
        vendorHeaders[i] = header
        header.catalogKey, header.searching = key, searching
        header.hint = SafeText(catalog.zone .. " / " .. catalog.vendor)
        header.label:SetText(header.hint)
        local expanded = searching or expandedVendors[key]
        header.chevron:SetShown(not searching)
        header.chevron:SetRotation(expanded and 0 or math.pi / 2)
        Place(header, top)
        top = top + HEADER_HEIGHT + 3
        if expanded then
            for _, offer in ipairs(displayedOffers[key]) do
                rowIndex = rowIndex + 1
                local row = vendorRows[rowIndex] or CreateVendorRow(content)
                vendorRows[rowIndex] = row
                local entry = offer.entry
                row.entry, row.offerKey = entry, offer.key
                row.icon:SetTexture(entry.icon or QUESTION_MARK)
                row.name:SetText(ItemNameWithQuantity(entry))
                row.cost:SetText(CostText(entry))
                local known = not hideKnown and IsKnown(entry)
                local brightness = known and 0.64 or 1
                row.icon:SetDesaturated(known)
                row.name:SetTextColor(brightness, brightness, brightness)
                row.cost:SetTextColor(brightness, brightness, brightness)
                row.cost:GetParent():SetPoint("TOPRIGHT", row.name:GetParent(), "BOTTOMRIGHT", known and -25 or 0, -2)
                row.known:SetShown(known)
                local added = tracked[entry.product] or addon.character.items[offer.key] or addon.account.items[offer.key]
                row.add:SetShown(not known)
                row.add:SetEnabled(not added and not known)
                row.add:SetText(added and "Added" or "+")
                row.add.hint = added and "Already on your shopping list" or "Add to Unsorted"
                if known then
                    row.background:SetColorTexture(0.16, 0.16, 0.16, 0.8)
                elseif added then
                    row.background:SetColorTexture(0.19, 0.30, 0.19, 0.9)
                else
                    row.background:SetColorTexture(0.16, 0.14, 0.11, 0.68)
                end
                Place(row, top)
                top = top + VENDOR_ROW_HEIGHT + 3
            end
        end
        top = top + 4
    end
    for i = #order + 1, #vendorHeaders do
        vendorHeaders[i]:Hide()
    end
    panel.vendorEmpty:SetShown(#order == 0)
    panel.vendorEmpty:SetText(searching and "No matching items." or "Click Track Vendor at a merchant.")
    panel.vendorHeight = top
    UpdateScrollChild(panel.vendorScroll, content, top)
end

local function CreateVendorPane()
    local pane = CreateFrame("Frame", nil, panel, "BackdropTemplate")
    panel.vendorPane = pane
    pane:SetPoint("TOPLEFT", panel, "TOPRIGHT", PANE_GAP, 0)
    pane:SetPoint("BOTTOMLEFT", panel, "BOTTOMRIGHT", PANE_GAP, 0)
    pane:SetWidth(panel.vendorWidth)
    pane:EnableMouse(true)
    pane:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 13,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    pane:SetBackdropColor(0.085, 0.075, 0.06, 0.98)
    pane:SetBackdropBorderColor(0.58, 0.45, 0.29)

    local title = AddText(pane, "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -14)
    title:SetText("Vendor Tracking")

    local search = CreateFrame("EditBox", nil, pane, "SearchBoxTemplate")
    search:SetPoint("TOPLEFT", 16, -40)
    search:SetPoint("TOPRIGHT", -16, -40)
    search:SetHeight(23)
    panel.vendorSearch = search

    local hideKnown = CreateFrame("CheckButton", nil, pane, "UICheckButtonTemplate")
    hideKnown:SetPoint("TOPLEFT", 12, -65)
    hideKnown:SetSize(22, 22)
    hideKnown:SetChecked(addon.character.hideKnownVendorItems == true)
    local label = AddText(hideKnown, "GameFontHighlightSmall")
    label:SetPoint("LEFT", hideKnown, "RIGHT", 3, 0)
    label:SetText("Hide Already Known")
    hideKnown:SetHitRectInsets(0, -(label:GetStringWidth() + 3), 0, 0)

    local scroll = CreateFrame("ScrollFrame", nil, pane, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 12, -93)
    scroll:SetPoint("BOTTOMRIGHT", -29, 15)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(1, 1)
    scroll:SetScrollChild(content)
    panel.vendorScroll, panel.vendorContent = scroll, content
    panel.vendorHeight = 0

    local empty = AddText(content, "GameFontHighlightSmall")
    empty:SetPoint("TOPLEFT", 5, -4)
    empty:SetText("Click Track Vendor at a merchant.")
    panel.vendorEmpty = empty
    local function RefreshFromTop()
        scroll:SetVerticalScroll(0)
        RefreshVendorPane()
    end
    search:HookScript("OnTextChanged", RefreshFromTop)
    hideKnown:SetScript("OnClick", function(self)
        addon.character.hideKnownVendorItems = self:GetChecked() and true or nil
        RefreshFromTop()
    end)
end

local function ResizeListContents()
    local maxTotalRows = math.max(1, math.floor(panel:GetHeight() * 0.2 / TOTAL_ROW_HEIGHT))
    panel.totalsScroll:SetHeight(math.min(panel.totalHeight, maxTotalRows * TOTAL_ROW_HEIGHT))
    UpdateScrollChild(panel.totalsScroll, panel.totalsContent, panel.totalHeight)
    UpdateScrollChild(panel.scroll, panel.content, panel.listHeight)
    UpdateScrollChild(panel.vendorScroll, panel.vendorContent, panel.vendorHeight)
end

local function FormatAmount(kind, amount)
    if amount == nil then
        return "Unknown"
    elseif kind == "money" and amount > 0 then
        return C_CurrencyInfo.GetCoinTextureString(amount, 12)
    end
    return BreakUpLargeNumbers(amount)
end

local function RefreshTotals()
    local totals = addon.BuildCostTotals()
    addon.RefreshAvailableAmounts(totals)
    for i, total in ipairs(totals) do
        local row = totalRows[i] or CreateTotalRow(panel.totalsContent)
        totalRows[i] = row
        local name = total.name
        if total.icon then
            name = ("|T%s:13:13|t %s"):format(total.icon, name)
        end
        local needed = FormatAmount(total.kind, total.needed)
        local available = FormatAmount(total.kind, total.available)
        row.name:SetText(name)
        row.needed:SetText(needed)
        row.available:SetText(available)
        row.hint = name .. "\nNeeded " .. needed .. "\nOn You " .. available
        if total.available == nil then
            row.available:SetTextColor(0.65, 0.63, 0.59)
        elseif total.available < total.needed then
            row.available:SetTextColor(1, 0.6, 0.44)
        else
            row.available:SetTextColor(0.73, 0.92, 0.62)
        end
        Place(row, (i - 1) * TOTAL_ROW_HEIGHT)
    end
    for i = #totals + 1, #totalRows do
        totalRows[i]:Hide()
    end
    panel.noCosts:SetShown(#totals == 0)
    panel.totalHeight = math.max(1, #totals) * TOTAL_ROW_HEIGHT
    ResizeListContents()
    if panel.cratePlanner and panel.cratePlanner:IsShown() then
        panel.cratePlanner:Refresh(totals)
    end
end

local function SetCratePlannerShown(shown)
    if shown then
        if not panel.cratePlanner then
            panel.cratePlanner = addon.CreateCratePlanner(panel, panel.vendorPane)
        end
        panel.vendorSearch:ClearFocus()
        panel.vendorPane:Hide()
        panel.cratePlanner:Show()
    else
        if panel.cratePlanner then
            panel.cratePlanner:Hide()
        end
        panel.vendorPane:Show()
    end
end

local function SetMoveButton(button, section, enabled)
    button:SetEnabled(enabled)
    if enabled then
        button.hint = "Move to " .. SafeText(CategoryName(section))
        if section > #addon.character.categories then
            button.hint = button.hint .. " (account-wide)"
        elseif button:GetParent().section > #addon.character.categories then
            button.hint = button.hint .. " (this character only)"
        end
    end
end

local function UpdateRow(row, key, entry, section, globalSection)
    row.key, row.entry, row.section = key, entry, section
    row.icon:SetTexture(entry.icon or QUESTION_MARK)
    row.name:SetText(ItemNameWithQuantity(entry))
    local quality = entry.itemID and select(3, C_Item.GetItemInfo(entry.link or entry.itemID))
    local color = quality and ITEM_QUALITY_COLORS[quality]
    if color then
        row.name:SetTextColor(color.r, color.g, color.b)
    else
        row.name:SetTextColor(1, 0.94, 0.82)
    end
    row.source.hint = entry.vendor .. "  /  " .. entry.zone
    row.sourceText:SetText(row.source.hint)
    local location = entry.location
    if location then
        local coordinates = ("%.1f, %.1f"):format(location.x * 100, location.y * 100)
        if location.mapName and location.mapName ~= entry.zone then
            coordinates = coordinates .. "  /  " .. location.mapName
        end
        row.coordinates:SetText(coordinates)
        row.waypoint.hint = "Track this vendor on the world map and in TomTom when enabled."
    else
        row.coordinates:SetText("Coordinates unavailable")
        row.waypoint.hint = "Visit this vendor to record coordinates."
    end
    row.waypoint:SetEnabled(location ~= nil)
    row.cost:SetText(CostText(entry))
    row.remove.hint = section == globalSection and "Remove from Global" or "Remove from this character's list"
    SetMoveButton(row.up, section - 1, section > 1)
    SetMoveButton(row.down, section + 1, section < globalSection)
end

function addon.RefreshList(focusKey, focusSection)
    if not panel or not panel:IsShown() then
        return
    end

    local scroll, content = panel.scroll, panel.content
    local previousScroll = scroll:GetVerticalScroll()
    for _, row in ipairs(rows) do
        row:Hide()
    end

    local globalSection = #addon.character.categories + 1
    local entries = {}
    for section = 1, globalSection do
        entries[section] = {}
    end
    for key, entry in pairs(addon.character.items) do
        local group = entries[entry.category] or entries[1]
        group[#group + 1] = key
    end
    for key in pairs(addon.account.items) do
        table.insert(entries[globalSection], key)
    end

    local top, rowIndex, focusTop, focusHeight = 0, 0
    for section, group in ipairs(entries) do
        local isGlobal = section == globalSection
        local isCustom = section > 1 and not isGlobal
        local isEmpty = #group == 0
        local name = CategoryName(section)
        local collapsed = addon.character.collapsed[name]
        local header = headers[section] or CreateHeader(content)
        headers[section] = header
        header.section, header.categoryName = section, name
        header.name:SetText(SafeText(name))
        header.chevron:SetRotation(collapsed and math.pi / 2 or 0)
        header.toggle.hint = collapsed and "Expand category" or "Collapse category"
        header.scope:SetShown(isGlobal)
        header.remove:SetEnabled(isCustom and isEmpty)
        header.remove.hint = isEmpty and "Delete category" or "Move all items out to delete this category."
        header.remove:SetShown(isCustom)
        if isGlobal then
            header.name:SetTextColor(0.72, 0.86, 0.96)
            header.background:SetColorTexture(0.18, 0.27, 0.33, 0.78)
        else
            header.name:SetTextColor(1, 0.82, 0.48)
            header.background:SetColorTexture(0.29, 0.22, 0.12, 0.65)
        end
        Place(header, top)
        if section == focusSection then
            focusTop, focusHeight = top, HEADER_HEIGHT
        end
        top = top + HEADER_HEIGHT + 3

        if not collapsed then
            local items = isGlobal and addon.account.items or addon.character.items
            local names = {}
            for _, key in ipairs(group) do
                names[key] = addon.GetOfferName(items[key])
            end
            table.sort(group, function(a, b)
                if names[a] == names[b] then
                    return a < b
                end
                return names[a] < names[b]
            end)
            for _, key in ipairs(group) do
                rowIndex = rowIndex + 1
                local row = rows[rowIndex] or CreateRow(content)
                rows[rowIndex] = row
                UpdateRow(row, key, items[key], section, globalSection)
                Place(row, top)
                if section == focusSection and key == focusKey then
                    focusTop, focusHeight = top, ROW_HEIGHT
                end
                top = top + ROW_HEIGHT + 3
            end
        end
        top = top + 6
    end
    for section = globalSection + 1, #headers do
        headers[section].remove:Hide()
        headers[section]:Hide()
    end

    local empty = not next(addon.character.items) and not next(addon.account.items)
    panel.empty:SetShown(empty)
    if empty then
        panel.empty:ClearAllPoints()
        panel.empty:SetPoint("TOPLEFT", 8, -top - 3)
        top = top + 20
    end
    panel.listHeight = top
    RefreshTotals()
    RefreshVendorPane()
    if focusTop then
        previousScroll = math.min(previousScroll, focusTop)
        previousScroll = math.max(previousScroll, focusTop + focusHeight - scroll:GetHeight())
    end
    scroll:SetVerticalScroll(math.min(previousScroll, scroll:GetVerticalScrollRange()))
end

local function CategoryInputChanged(input)
    local name = strtrim(input:GetText())
    local duplicate = strcmputf8i(name, "Global") == 0
    for _, existing in ipairs(addon.character.categories) do
        if strcmputf8i(existing, name) == 0 then
            duplicate = true
            break
        end
    end
    panel.categoryName = name
    panel.addCategory:SetEnabled(name ~= "" and not duplicate)
    panel.placeholder:SetShown(input:GetText() == "")
    panel.categoryError:SetShown(duplicate)
end

local function AddCategory()
    if not panel.addCategory:IsEnabled() then
        return
    end
    local categories = addon.character.categories
    categories[#categories + 1] = panel.categoryName
    panel.input:SetText("")
    panel.input:ClearFocus()
    addon.RefreshList(nil, #categories)
end

local function FinishResizing()
    if panel.resizing then
        panel:StopMovingOrSizing()
        panel.resizing = nil
        panel.wasMoved = true
        addon.character.window = { width = panel:GetWidth(), height = panel:GetHeight() }
    end
end

local function CreateList()
    panel = CreateFrame("Frame", "MiniShoppingListWindow", UIParent, "BackdropTemplate")
    panel:Hide()
    local availableWidth, maxHeight = UIParent:GetWidth() - 24, UIParent:GetHeight() - 24
    panel.vendorWidth = math.min(VENDOR_WIDTH, math.floor((availableWidth - PANE_GAP) * 0.4))
    local maxWidth = availableWidth - panel.vendorWidth - PANE_GAP
    local minWidth, minHeight = math.min(420, maxWidth), math.min(320, maxHeight)
    local savedSize = addon.character.window or {}
    panel:SetResizable(true)
    panel:SetResizeBounds(minWidth, minHeight, maxWidth, maxHeight)
    panel:SetSize(
        math.max(minWidth, math.min(savedSize.width or PANEL_WIDTH, maxWidth)),
        math.max(minHeight, math.min(savedSize.height or PANEL_HEIGHT, maxHeight)))
    panel:SetFrameStrata("DIALOG")
    panel:SetClampedToScreen(true)
    panel:SetClampRectInsets(0, panel.vendorWidth + PANE_GAP, 0, 0)
    panel:SetMovable(true)
    panel:EnableMouse(true)
    panel:SetBackdrop({ edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 13 })
    panel:SetBackdropBorderColor(0.58, 0.45, 0.29)
    local bg = AddBackground(panel, 0.085, 0.075, 0.06, 0.98)
    bg:ClearAllPoints()
    bg:SetPoint("TOPLEFT", 3, -3)
    bg:SetPoint("BOTTOMRIGHT", -3, 3)
    tinsert(UISpecialFrames, panel:GetName())

    local titleBar = CreateFrame("Frame", nil, panel)
    titleBar:SetPoint("TOPLEFT", 4, -4)
    titleBar:SetPoint("TOPRIGHT", -156, -4)
    titleBar:SetHeight(31)
    titleBar:EnableMouse(true)
    titleBar:RegisterForDrag("LeftButton")
    titleBar:SetScript("OnDragStart", function() panel:StartMoving() end)
    titleBar:SetScript("OnDragStop", function()
        panel:StopMovingOrSizing()
        panel.wasMoved = true
    end)
    local title = AddText(titleBar, "GameFontNormalLarge")
    title:SetPoint("LEFT", 12, 0)
    title:SetText("MiniShoppingList")

    local close = CreateFrame("Button", nil, panel, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -4, -4)

    local crateToggle = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
    crateToggle:SetPoint("TOPRIGHT", -128, -9)
    crateToggle:SetSize(22, 22)
    crateToggle:EnableMouse(true)
    crateToggle:RegisterForClicks("LeftButtonUp")
    crateToggle:SetChecked(addon.character.showCratePlanner == true)
    local crateLabel = AddText(crateToggle, "GameFontHighlightSmall")
    crateLabel:SetPoint("LEFT", crateToggle, "RIGHT", 3, 0)
    crateLabel:SetText("Waylaid Crates")
    crateToggle:SetHitRectInsets(0, -(crateLabel:GetStringWidth() + 3), 0, 0)
    crateToggle:SetScript("OnClick", function(self)
        local shown = self:GetChecked()
        addon.character.showCratePlanner = shown and true or nil
        SetCratePlannerShown(shown)
        if shown then
            RefreshTotals()
        else
            RefreshVendorPane()
        end
    end)

    local resize = CreateFrame("Button", nil, panel)
    resize:SetSize(17, 17)
    resize:SetPoint("BOTTOMRIGHT", -3, 3)
    resize:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    resize:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    resize:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    resize:RegisterForDrag("LeftButton")
    resize:SetScript("OnDragStart", function()
        panel.resizing = true
        panel:StartSizing("BOTTOMRIGHT")
    end)
    resize:SetScript("OnDragStop", FinishResizing)

    local add = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    add:SetSize(112, 24)
    add:SetPoint("TOPRIGHT", -15, -43)
    add:SetText("Add category")
    add:SetScript("OnClick", AddCategory)
    panel.addCategory = add

    local input = CreateFrame("EditBox", nil, panel, "InputBoxTemplate")
    input:SetAutoFocus(false)
    input:SetMaxLetters(64)
    input:SetHeight(24)
    input:SetPoint("TOPLEFT", 19, -43)
    input:SetPoint("TOPRIGHT", add, "TOPLEFT", -9, 0)
    local placeholder = AddText(input, "GameFontHighlightSmall")
    placeholder:SetPoint("LEFT", 4, 0)
    placeholder:SetText("Category name")
    placeholder:SetTextColor(0.62, 0.58, 0.52)
    panel.placeholder = placeholder
    panel.input = input

    local categoryError = AddText(panel, "GameFontHighlightSmall")
    categoryError:SetPoint("TOPLEFT", 18, -70)
    categoryError:SetText("That category already exists.")
    categoryError:SetTextColor(1, 0.54, 0.48)
    panel.categoryError = categoryError
    input:SetScript("OnTextChanged", CategoryInputChanged)
    input:SetScript("OnEnterPressed", AddCategory)
    input:SetScript("OnEscapePressed", input.ClearFocus)
    CategoryInputChanged(input)

    local divider = panel:CreateTexture(nil, "ARTWORK")
    divider:SetPoint("TOPLEFT", 14, -85)
    divider:SetPoint("TOPRIGHT", -14, -85)
    divider:SetHeight(1)
    divider:SetColorTexture(0.57, 0.43, 0.26, 0.8)

    local totalsHeader = CreateFrame("Frame", nil, panel)
    totalsHeader:SetPoint("TOPLEFT", 14, -93)
    totalsHeader:SetPoint("TOPRIGHT", -30, -93)
    totalsHeader:SetHeight(20)
    local totalTitle = AddText(totalsHeader, "GameFontNormal")
    totalTitle:SetPoint("LEFT", 6, 0)
    totalTitle:SetText("Total Needed")
    local neededLabel, availableLabel = AddTotalColumns(totalsHeader, "GameFontNormalSmall")
    neededLabel:SetText("Needed")
    availableLabel:SetText("On You")

    local totalsScroll = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
    totalsScroll:SetPoint("TOPLEFT", totalsHeader, "BOTTOMLEFT", 0, -2)
    totalsScroll:SetPoint("TOPRIGHT", totalsHeader, "BOTTOMRIGHT", 0, -2)
    totalsScroll:SetHeight(TOTAL_ROW_HEIGHT)
    local totalsContent = CreateFrame("Frame", nil, totalsScroll)
    totalsContent:SetSize(1, TOTAL_ROW_HEIGHT)
    totalsScroll:SetScrollChild(totalsContent)
    panel.totalsScroll, panel.totalsContent = totalsScroll, totalsContent
    panel.totalHeight = TOTAL_ROW_HEIGHT

    local noCosts = AddText(totalsContent, "GameFontHighlightSmall")
    noCosts:SetPoint("TOPLEFT", 6, -3)
    noCosts:SetText("No vendor costs to total.")
    noCosts:SetTextColor(0.75, 0.71, 0.64)
    panel.noCosts = noCosts

    local scroll = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", totalsScroll, "BOTTOMLEFT", 0, -10)
    scroll:SetPoint("BOTTOMRIGHT", -30, 15)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(1, 1)
    scroll:SetScrollChild(content)
    panel.scroll, panel.content = scroll, content
    panel.listHeight = 1

    local empty = AddText(content, "GameFontHighlightSmall")
    empty:SetPoint("TOPLEFT", 8, -75)
    empty:SetText("Use + at a vendor to save an item.")
    empty:SetTextColor(0.75, 0.71, 0.64)
    panel.empty = empty
    CreateVendorPane()
    SetCratePlannerShown(crateToggle:GetChecked())
    panel:SetScript("OnSizeChanged", ResizeListContents)
    panel:SetScript("OnHide", function()
        FinishResizing()
        input:ClearFocus()
        panel.vendorSearch:ClearFocus()
    end)
    panel:RegisterEvent("PLAYER_MONEY")
    panel:RegisterEvent("CURRENCY_DISPLAY_UPDATE")
    panel:RegisterEvent("BAG_UPDATE_DELAYED")
    panel:RegisterEvent("PLAYER_LEVEL_UP")
    panel:RegisterEvent("LEARNED_SPELL_IN_SKILL_LINE")
    panel:RegisterEvent("TRADE_SKILL_LIST_UPDATE")
    panel:SetScript("OnEvent", function(self, event)
        if self:IsShown() then
            if event == "LEARNED_SPELL_IN_SKILL_LINE" or event == "TRADE_SKILL_LIST_UPDATE" then
                RefreshVendorPane()
            else
                RefreshTotals()
            end
        end
    end)
end

local function PositionList()
    panel:ClearAllPoints()
    local merchant = MerchantFrame
    local paneWidth = panel.vendorWidth + PANE_GAP
    local width = panel:GetWidth() + paneWidth
    if merchant and merchant:IsVisible() and merchant:GetRight() then
        local scale = merchant:GetEffectiveScale() / UIParent:GetEffectiveScale()
        local right, left, top = merchant:GetRight() * scale, merchant:GetLeft() * scale, merchant:GetTop() * scale
        top = math.max(panel:GetHeight() + 12, math.min(top, UIParent:GetHeight() - 12))
        if UIParent:GetWidth() - right >= width + 12 then
            panel:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", right + 12, top)
            return
        elseif left >= width + 12 then
            panel:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", left - paneWidth - 12, top)
            return
        end
    end
    panel:SetPoint("CENTER", UIParent, "CENTER", -paneWidth / 2, 0)
end

function addon.OpenList(focusKey, focusSection)
    if not panel then
        CreateList()
    end
    if not panel:IsShown() then
        if not panel.wasMoved then
            PositionList()
        end
        panel:Show()
    end
    panel:Raise()
    addon.RefreshList(focusKey, focusSection)
end

function addon.ToggleList()
    if panel and panel:IsShown() then
        panel:Hide()
    else
        addon.OpenList()
    end
end

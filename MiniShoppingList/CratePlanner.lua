local _, addon = ...
local MARKET_EVENTS = { "LOGIN", "SCAN_DATA", "SCAN_TOTALS", "HISTORY_MERGED" }
local ROW_HEIGHT = 53
local PLAN_BUTTON_HEIGHT = 44
local COMPARISON_REWARDS = { 30, 40 }

local function Gold(copper)
    return C_CurrencyInfo.GetCoinTextureString(math.floor(copper + 0.5), 12)
end

local function CostDifference(cost, cheapest)
    if cost == cheapest then
        return "Same cost as #1"
    end
    return "+" .. Gold(cost - cheapest) .. " vs. #1"
end

local function Material(fill, count)
    return BreakUpLargeNumbers(fill.count * (count or 1)) .. " x " .. addon.WaylaidMaterialNames[fill.id]
end

local function Text(parent, font)
    local label = parent:CreateFontString(nil, "OVERLAY", font)
    label:SetJustifyH("LEFT")
    label:SetJustifyV("TOP")
    return label
end

local function HideTooltip(row)
    if GameTooltip:IsOwned(row) then
        GameTooltip:Hide()
    end
end

local function ShowCrateDetails(row)
    local offer = row.offer
    local crate = offer.crate
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:SetText("Waylaid Crate: " .. crate.name)
    GameTooltip:AddLine(("Level %d   |   %d Merchant's Favor"):format(crate.level, crate.favor), 1, 1, 1)
    GameTooltip:AddLine("Empty crate  " .. (offer.emptyCost and Gold(offer.emptyCost) or "No AuctionDB price"))
    GameTooltip:AddLine("Fill options per crate")
    for _, fill in ipairs(offer.fills) do
        local suffix = fill.cost and Gold(fill.cost) or "No AuctionDB price"
        if fill == offer.fill then
            GameTooltip:AddLine(Material(fill) .. "   " .. suffix, 0.73, 0.92, 0.62, true)
        else
            GameTooltip:AddLine(Material(fill) .. "   " .. suffix, 0.84, 0.81, 0.76, true)
        end
    end
    if offer.cost then
        GameTooltip:AddLine("Crate + cheapest fill  " .. Gold(offer.cost)
            .. "  (" .. Gold(offer.cost / crate.favor) .. "/Favor)", 1, 0.82, 0)
    end
    GameTooltip:Show()
end

local function CreateRow(content)
    local row = CreateFrame("Frame", nil, content)
    row:SetHeight(ROW_HEIGHT)
    row:EnableMouse(true)
    row:SetScript("OnEnter", ShowCrateDetails)
    row:SetScript("OnLeave", HideTooltip)
    row:SetScript("OnHide", HideTooltip)

    local background = row:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints()
    background:SetColorTexture(0.16, 0.14, 0.11, 0.85)
    row.name = Text(row, "GameFontHighlight")
    row.name:SetPoint("TOPLEFT", 6, -4)
    row.name:SetPoint("TOPRIGHT", -6, -4)
    row.name:SetWordWrap(false)
    row.detail = Text(row, "GameFontHighlightSmall")
    row.detail:SetPoint("TOPLEFT", 6, -20)
    row.detail:SetPoint("TOPRIGHT", -6, -20)
    row.detail:SetMaxLines(2)
    return row
end

local function CreatePlanButton(content, onClick)
    local button = CreateFrame("Button", nil, content)
    button:SetHeight(PLAN_BUTTON_HEIGHT)
    button:EnableMouse(true)
    button:RegisterForClicks("LeftButtonUp")
    button:SetScript("OnClick", onClick)
    button:SetHighlightTexture("Interface\\Buttons\\WHITE8X8")
    button:GetHighlightTexture():SetAlpha(0.12)
    button.background = button:CreateTexture(nil, "BACKGROUND")
    button.background:SetAllPoints()

    button.title = Text(button, "GameFontHighlight")
    button.title:SetPoint("TOPLEFT", 6, -4)
    button.title:SetPoint("TOPRIGHT", -6, -4)
    button.title:SetMaxLines(1)
    button.subtitle = Text(button, "GameFontHighlightSmall")
    button.subtitle:SetPoint("TOPLEFT", 6, -21)
    button.subtitle:SetPoint("TOPRIGHT", -6, -21)
    button.subtitle:SetMaxLines(2)
    return button
end

local function ResizeContent(scroll, content, height)
    content:SetSize(math.max(scroll:GetWidth(), 1), math.max(scroll:GetHeight(), height))
    scroll:UpdateScrollChildRect()
    scroll:SetVerticalScroll(math.min(scroll:GetVerticalScroll(), scroll:GetVerticalScrollRange()))
end

function addon.CreateCratePlanner(parent, anchor)
    local pane = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    pane:Hide()
    pane:SetAllPoints(anchor)
    pane:EnableMouse(true)
    pane:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 13,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    pane:SetBackdropColor(0.085, 0.075, 0.06, 0.98)
    pane:SetBackdropBorderColor(0.58, 0.45, 0.29)

    local title = Text(pane, "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -14)
    title:SetText("Waylaid Crates")
    local balance = Text(pane, "GameFontHighlightSmall")
    balance:SetPoint("TOPLEFT", 16, -39)
    balance:SetPoint("TOPRIGHT", -13, -39)

    local scroll = CreateFrame("ScrollFrame", nil, pane, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 12, -76)
    scroll:SetPoint("BOTTOMRIGHT", -29, 15)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(1, 1)
    scroll:SetScrollChild(content)

    local summaries, rows, planButtons = {}, {}, {}
    local plans, benchmarks, offers, missing, house, lastLevel, lastShortfall
    local lastNeeded, lastAvailable, lastTotals
    local selectedRank = 1
    local contentHeight = 1
    local marketChanged = true
    local queued, watched
    local function QueueMarketRefresh()
        marketChanged = true
        if queued or not pane:IsVisible() then
            return
        end
        queued = true
        C_Timer.After(0, function()
            queued = nil
            if lastTotals and pane:IsVisible() then
                pane:Refresh(lastTotals)
            end
        end)
    end

    local function Render(needed, available, shortfall, level)
        local number = BreakUpLargeNumbers
        local held = available and number(available) or "Unknown"
        balance:SetText(("Merchant's Favor\nNeeded %s   On You %s   To Earn %s"):format(
            number(needed), held, number(shortfall)))

        ResizeContent(scroll, content, contentHeight)
        local top, summaryCount, rowCount = 0, 0, 0
        local function AddSummary(value, heading)
            summaryCount = summaryCount + 1
            local label = summaries[summaryCount]
            if not label then
                label = Text(content, "GameFontHighlightSmall")
                summaries[summaryCount] = label
            end
            label:ClearAllPoints()
            label:SetPoint("TOPLEFT", 5, -top)
            label:SetPoint("TOPRIGHT", -3, -top)
            label:SetText(value)
            if heading then
                label:SetTextColor(1, 0.82, 0)
            else
                label:SetTextColor(0.85, 0.82, 0.76)
            end
            label:Show()
            top = top + label:GetStringHeight() + 6
        end

        local function AddOffer(offer, name, detail, red, green, blue)
            rowCount = rowCount + 1
            local row = rows[rowCount] or CreateRow(content)
            rows[rowCount] = row
            row.offer = offer
            row.name:SetText(name)
            row.name:SetTextColor(red, green, blue)
            row.detail:SetText(detail)
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", 0, -top)
            row:SetPoint("TOPRIGHT", 0, -top)
            row:Show()
            if GameTooltip:IsOwned(row) then
                ShowCrateDetails(row)
            end
            top = top + ROW_HEIGHT + 4
        end

        if not house then
            AddSummary("Enable AuctionDB to price these turn-ins.")
        elseif not offers[1].cost then
            AddSummary("No complete crate prices. Scan the auction house with AuctionDB.")
        elseif missing > 0 then
            AddSummary("Some AuctionDB prices are missing. Estimates use the options with known prices.")
        end
        if not available and needed > 0 then
            AddSummary("Favor balance is unknown. The estimate uses the full amount needed.")
        end

        local cheapest = plans[1]
        if cheapest then
            AddSummary("Best turn-in plans", true)
            for rank, plan in ipairs(plans) do
                local button = planButtons[rank]
                if not button then
                    button = CreatePlanButton(content, function()
                        selectedRank = rank
                        Render(lastNeeded, lastAvailable, lastShortfall, lastLevel)
                    end)
                    planButtons[rank] = button
                end
                local subtitle = number(plan.count) .. (plan.count == 1 and " crate" or " crates")
                if plan.favor > shortfall then
                    subtitle = subtitle .. "   " .. number(plan.favor - shortfall) .. " extra Favor"
                end
                if rank > 1 then
                    subtitle = subtitle .. "   " .. CostDifference(plan.cost, cheapest.cost)
                end
                button.title:SetText(rank .. ". " .. number(plan.favor) .. " Favor   Est. " .. Gold(plan.cost))
                button.subtitle:SetText(subtitle)
                if rank == selectedRank then
                    button.background:SetColorTexture(0.19, 0.30, 0.19, 0.95)
                else
                    button.background:SetColorTexture(0.16, 0.14, 0.11, 0.85)
                end
                button:ClearAllPoints()
                button:SetPoint("TOPLEFT", 0, -top)
                button:SetPoint("TOPRIGHT", 0, -top)
                button:Show()
                top = top + PLAN_BUTTON_HEIGHT + 4
            end

            local plan = plans[selectedRank]
            AddSummary("Plan " .. selectedRank .. " breakdown", true)
            if plan.savings and plan.savings > 0 then
                AddSummary("Mixing saves " .. Gold(plan.savings) .. " vs. one crate type.")
            end
            for _, line in ipairs(plan.lines) do
                local offer, count = line.offer, line.count
                local name = number(count) .. " x " .. offer.crate.name
                local detail = number(count * offer.crate.favor) .. " Favor   " .. Gold(count * offer.cost)
                    .. "\n" .. Material(offer.fill, count)
                AddOffer(offer, name, detail, 0.73, 0.92, 0.62)
            end

            AddSummary("Using larger crates only", true)
            for _, reward in ipairs(COMPARISON_REWARDS) do
                local comparison = benchmarks[reward]
                if comparison then
                    local name = reward .. " Favor each   " .. number(comparison.count)
                        .. " x " .. comparison.offer.crate.name
                    local detail = number(comparison.favor) .. " Favor   Est. " .. Gold(comparison.cost)
                        .. "\n" .. CostDifference(comparison.cost, cheapest.cost)
                        .. "   " .. Gold(comparison.offer.cost / reward) .. "/Favor"
                    AddOffer(comparison.offer, name, detail, 1, 0.93, 0.80)
                else
                    AddSummary("No priced " .. reward .. "-Favor crate at your level.")
                end
            end
        elseif needed == 0 then
            AddSummary("Track an item that costs Merchant's Favor to get a crate plan.")
        elseif shortfall == 0 then
            AddSummary("You have enough Favor for your shopping list.")
        elseif house and offers[1].cost then
            AddSummary("No priced turn-ins are available at your level.")
        end

        local faction = UnitFactionGroup("player")
        if faction == "Alliance" then
            AddSummary("Turn in to Marcy Baker in Redridge Mountains.")
        elseif faction == "Horde" then
            AddSummary("Turn in to Dokimi in The Barrens.")
        end
        AddSummary("Cost per Favor", true)
        AddSummary("AuctionDB unit buyouts for the empty crate and fill. Hover to compare fill options.")
        for rank, offer in ipairs(offers) do
            local crate = offer.crate
            local name = offer.cost and (rank .. ". " .. crate.name) or crate.name
            local detail = crate.favor .. " Favor"
            if offer.cost then
                detail = detail .. "   " .. Gold(offer.cost) .. "   (" .. Gold(offer.cost / crate.favor) .. "/Favor)"
                    .. "\n" .. Material(offer.fill)
            else
                detail = detail .. "   No complete price"
            end
            if level < crate.level then
                name = name .. "  (Level " .. crate.level .. ")"
                AddOffer(offer, name, detail, 0.67, 0.65, 0.61)
            else
                AddOffer(offer, name, detail, 1, 0.93, 0.80)
            end
        end
        for i = rowCount + 1, #rows do
            rows[i]:Hide()
        end
        for i = summaryCount + 1, #summaries do
            summaries[i]:Hide()
        end
        for i = #plans + 1, #planButtons do
            planButtons[i]:Hide()
        end
        contentHeight = top
        ResizeContent(scroll, content, contentHeight)
    end

    function pane:Refresh(totals)
        lastTotals = totals
        if not self:IsVisible() then
            return
        end
        if watched ~= AuctionDB and AuctionDB and AuctionDB.Listen then
            watched = AuctionDB
            for _, event in ipairs(MARKET_EVENTS) do
                watched:Listen(event, QueueMarketRefresh)
            end
            marketChanged = true
        end
        local needed, available, shortfall = addon.GetWaylaidFavorTarget(totals)
        local level = UnitLevel("player")
        local replan = marketChanged or lastLevel ~= level or lastShortfall ~= shortfall
        if not replan and lastNeeded == needed and lastAvailable == available then
            return
        end
        if marketChanged then
            offers, missing, house = addon.PriceWaylaidCrates(AuctionDB)
            marketChanged = false
        end
        if replan then
            plans, benchmarks = addon.PlanWaylaidCrates(shortfall, level, offers)
            if not plans[selectedRank] then
                selectedRank = 1
            end
            lastLevel, lastShortfall = level, shortfall
        end
        lastNeeded, lastAvailable = needed, available
        Render(needed, available, shortfall, level)
    end

    pane:SetScript("OnSizeChanged", function()
        ResizeContent(scroll, content, contentHeight)
    end)
    pane:SetScript("OnShow", function() marketChanged = true end)
    pane:RegisterEvent("ADDON_LOADED")
    pane:SetScript("OnEvent", function(_, _, name)
        if name == "AuctionDB" then
            QueueMarketRefresh()
        end
    end)
    return pane
end

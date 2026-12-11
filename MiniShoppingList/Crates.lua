local _, addon = ...
local MERCHANTS_FAVOR_ID = 3402
local FAVOR_STEP = 5
local PLAN_LIMIT = 3

function addon.GetWaylaidFavorTarget(totals)
    local info = C_CurrencyInfo.GetCurrencyInfo(MERCHANTS_FAVOR_ID)
    local name = info and info.name or "Merchant's Favor"
    local available = info and info.quantity
    local needed = 0
    for _, total in ipairs(totals) do
        if total.kind == "currency" and total.id == MERCHANTS_FAVOR_ID then
            needed = needed + total.needed
        elseif not total.id and not total.kind and total.name == name then
            needed = needed + total.needed
        end
    end
    return needed, available, math.max(0, needed - (available or 0))
end

local function CompareCratePrices(a, b)
    if a.cost and b.cost then
        local left, right = a.cost * b.crate.favor, b.cost * a.crate.favor
        if left ~= right then
            return left < right
        elseif a.cost ~= b.cost then
            return a.cost < b.cost
        end
    elseif a.cost or b.cost then
        return a.cost ~= nil
    end
    return a.crate.id < b.crate.id
end

function addon.PriceWaylaidCrates(db)
    local house = db and db.sv and db.PlayerHouse and db.LastPrice and db:PlayerHouse()
    local prices, offers = {}, {}
    local missingQuotes = 0
    local function Quote(id)
        if prices[id] == nil then
            local point = house and db:LastPrice(id, house)
            if point and type(point[2]) == "number" and point[2] > 0 then
                prices[id] = point[2]
            else
                prices[id] = false
                missingQuotes = missingQuotes + 1
            end
        end
        return prices[id]
    end

    for _, crate in ipairs(addon.WaylaidCrates) do
        local offer = { crate = crate, emptyCost = Quote(crate.id), fills = {} }
        for _, bundle in ipairs(crate.fills) do
            local id, count = bundle[1], bundle[2]
            local price = Quote(id)
            local fill = { id = id, count = count, cost = price and price * count }
            offer.fills[#offer.fills + 1] = fill
            if fill.cost and (not offer.fill or fill.cost < offer.fill.cost) then
                offer.fill = fill
            end
        end
        if offer.emptyCost and offer.fill then
            offer.cost = offer.emptyCost + offer.fill.cost
        end
        offers[#offers + 1] = offer
    end
    table.sort(offers, CompareCratePrices)
    return offers, missingQuotes, house
end

local function KeepCandidate(ranked, units, cost, count, offer, previous)
    for rank = 1, PLAN_LIMIT do
        local candidate = ranked[rank]
        if not candidate or cost < candidate.cost
            or (cost == candidate.cost and (units < candidate.units
                or (units == candidate.units and count < candidate.count))) then
            local quantity = 1
            if previous.offer == offer then
                quantity = previous.quantity + 1
                previous = previous.previous
            end
            ranked[PLAN_LIMIT] = nil
            table.insert(ranked, rank, {
                units = units, cost = cost, count = count,
                offer = offer, quantity = quantity, previous = previous,
            })
            return
        end
    end
end

function addon.PlanWaylaidCrates(shortfall, level, offers)
    local plans, benchmarks = {}, {}
    if shortfall <= 0 then
        return plans, benchmarks
    end

    local eligible = {}
    local singleCost = math.huge
    for _, offer in ipairs(offers) do
        local crate = offer.crate
        if offer.cost and level >= crate.level then
            eligible[#eligible + 1] = offer
            local count = math.ceil(shortfall / crate.favor)
            local cost = count * offer.cost
            singleCost = math.min(singleCost, cost)
            if crate.favor == 30 or crate.favor == 40 then
                local current = benchmarks[crate.favor]
                if not current or cost < current.cost then
                    benchmarks[crate.favor] = { offer = offer, count = count, cost = cost, favor = count * crate.favor }
                end
            end
        end
    end
    table.sort(eligible, function(a, b)
        if a.crate.favor ~= b.crate.favor then
            return a.crate.favor > b.crate.favor
        end
        return a.crate.id < b.crate.id
    end)

    local target = math.ceil(shortfall / FAVOR_STEP)
    local subtotals = { [0] = { { units = 0, cost = 0, count = 0 } } }
    local complete = {}
    -- Larger crates go first so each mix is counted once. A finished mix
    -- crosses the target with its smallest crate, so every crate is needed.
    for _, offer in ipairs(eligible) do
        local reward = offer.crate.favor / FAVOR_STEP
        for earned = 0, target - 1 do
            local previous = subtotals[earned]
            if previous then
                for _, candidate in ipairs(previous) do
                    local nextEarned = earned + reward
                    local ranked = complete
                    if nextEarned < target then
                        ranked = subtotals[nextEarned] or {}
                        subtotals[nextEarned] = ranked
                    end
                    KeepCandidate(ranked, nextEarned, candidate.cost + offer.cost, candidate.count + 1, offer, candidate)
                end
            end
        end
    end

    for rank, candidate in ipairs(complete) do
        local plan = { cost = candidate.cost, favor = candidate.units * FAVOR_STEP, count = candidate.count, lines = {} }
        while candidate.offer do
            table.insert(plan.lines, 1, { offer = candidate.offer, count = candidate.quantity })
            candidate = candidate.previous
        end
        plans[rank] = plan
    end
    if plans[1] then
        plans[1].savings = singleCost - plans[1].cost
    end
    return plans, benchmarks
end

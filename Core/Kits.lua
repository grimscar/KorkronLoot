local _, KL = ...

local Kits = {}
KL.Kits = Kits

local Data = KL.KitData

local function Number(v)
    return type(v) == "number" and KL.Readable(v) and v or nil
end

function Kits.Spec(id)
    return id and Data.specs[id]
end

local function Spent(configID, trees)
    local ids = {}
    for i, tree in ipairs(trees) do ids[i] = tree.groupID end
    local spent = {}
    for _, info in ipairs(C_Traits.GetGroupCurrencyInfo(configID, ids) or {}) do
        local currency = info.currencyInfos and info.currencyInfos[1]
        local id = Number(info.traitNodeGroupID)
        if id and currency then spent[id] = Number(currency.spent) end
    end
    return spent
end

function Kits.MySpec()
    local specs, traits = C_SpecializationInfo, C_Traits
    if not (specs and specs.GetActiveSpecGroup and traits and traits.GetGroupCurrencyInfo) then return nil end
    local group = Number(specs.GetActiveSpecGroup())
    local configID = group and Number(specs.GetCombatConfigIDForSpecGroup(group))
    local config = configID and traits.GetConfigInfo(configID)
    local treeID = config and config.treeIDs and Number(config.treeIDs[1])
    local trees = treeID and traits.GetGroupDisplayInfoByTreeID(treeID)
    if type(trees) ~= "table" then return nil end
    table.sort(trees, function(a, b) return (Number(a.orderIndex) or 0) < (Number(b.orderIndex) or 0) end)
    local spent, best, most = Spent(configID, trees), nil, 0
    for _, tree in ipairs(trees) do
        local points = spent[Number(tree.groupID)] or 0
        if points > most then best, most = Number(tree.skillLineID), points end
    end
    return Kits.Spec(best) and best or nil
end

local function LineCheck(line, holder)
    local row = { line = line, item = line.items[1], bags = 0, bank = 0 }
    local mostBags, mostBank = 0, 0
    for _, id in ipairs(line.items) do
        local bags, bank = holder.bags[id] or 0, holder.bank[id] or 0
        row.bags, row.bank = row.bags + bags, row.bank + bank
        if bags > mostBags then
            row.item, mostBags = id, bags
        elseif mostBags == 0 and bank > mostBank then
            row.item, mostBank = id, bank
        end
    end
    row.status = (row.bags > 0 and "bags") or (row.bank > 0 and "bank") or "missing"
    return row
end

function Kits.Check(holder)
    local spec = Kits.Spec(holder.spec)
    if not spec then return nil end
    local check = { spec = spec, lines = {}, counted = 0, bags = 0, bank = 0, missing = 0 }
    for i, line in ipairs(spec.lines) do
        local row = LineCheck(line, holder)
        row.index = i
        check.lines[i] = row
        if not line.why then
            check.counted = check.counted + 1
            check[row.status] = check[row.status] + 1
        end
    end
    return check
end

function Kits.Gaps(checks)
    local count, ids = {}, {}
    for _, check in ipairs(checks) do
        for _, row in ipairs(check.lines) do
            local id = row.line.items[1]
            if not row.line.why and row.status ~= "bags" then
                if not count[id] then ids[#ids + 1] = id end
                count[id] = (count[id] or 0) + 1
            end
        end
    end
    table.sort(ids, function(a, b)
        if count[a] ~= count[b] then return count[a] > count[b] end
        return a < b
    end)
    local out = {}
    for i, id in ipairs(ids) do out[i] = { id = id, count = count[id] } end
    return out
end

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService        = game:GetService("RunService")
local UserInputService  = game:GetService("UserInputService")
local TweenService      = game:GetService("TweenService")
local CollectionService = game:GetService("CollectionService")
local Workspace         = game:GetService("Workspace")
local HttpService       = game:GetService("HttpService")
local Lighting          = game:GetService("Lighting")
local LocalPlayer       = Players.LocalPlayer

local Net = (function() local ok,m = pcall(function() return require(ReplicatedStorage.SharedModules.Networking) end) return ok and m or nil end)()
local PSC = (function() local ok,m = pcall(function() return require(ReplicatedStorage.ClientModules.PlayerStateClient) end) return ok and m or nil end)()
if not Net then warn("[Emerald GAG2] Networking module missing - aborting."); return end

local SeedData = (function() local ok,d = pcall(function() return require(ReplicatedStorage.SharedModules.SeedData) end) return ok and d or {} end)()
local SeedPrice = {}
for _, e in ipairs(SeedData) do
    if type(e) == "table" and e.SeedName then SeedPrice[e.SeedName] = tonumber(e.PurchasePrice) or math.huge end
end
local FruitValueCalc = (function() local ok,m = pcall(function() return require(ReplicatedStorage.SharedModules.FruitValueCalc) end) return (ok and type(m) == "function") and m or nil end)()
local SeedBaseValue = {}
if FruitValueCalc then
    for _, e in ipairs(SeedData) do
        if type(e) == "table" and e.SeedName then
            local ok, v = pcall(FruitValueCalc, e.SeedName, 1, nil, LocalPlayer, nil)
            SeedBaseValue[e.SeedName] = (ok and type(v) == "number") and v or 0
        end
    end
end
local MUT_BONUS = 2.35
local SIZE_EXP  = 2.65
local function sizeMul(sz) sz = tonumber(sz) or 1 return sz ^ SIZE_EXP end
local PetData = (function() local ok,m = pcall(function() return require(ReplicatedStorage.SharedData.PetData) end) return ok and m or {} end)()
local function getAnimalOptions()
    local list = {}
    for k, v in pairs(PetData) do if type(v) == "table" and type(k) == "string" then list[#list + 1] = k end end
    table.sort(list); return list
end

local Hub = { running = true, conns = {} }
local genv = (getgenv and getgenv()) or _G
if genv.EMERALDGAG2_unload then pcall(genv.EMERALDGAG2_unload) end
local function track(conn) table.insert(Hub.conns, conn); return conn end
local function spawnLoop(interval, fn)
    task.spawn(function()
        while Hub.running do
            task.wait(interval)
            if not Hub.running then break end
            pcall(fn)
        end
    end)
end

local S = {
    autoBuySeed = false, buySeeds = {},
    autoPlant = false, plantSeeds = {}, plantReserve = 0, maxPerCycle = 40, plantDelay = 0.14, plantLoop = 1.2, smartReplant = false, autoExpand = false,
    plantPattern = "Fill", plantSource = "My Seeds", autoBuild = false, removeCrops = {},
    autoCollect = false, harvestCrops = {}, harvestMutsOnly = false, perFruitDelay = 0.05, harvestLoop = 1,
    autoSell = false, sellInterval = 20, sellOnFull = false,
    autoSteal = false, stealReturn = true, stealMult = 1,
    panicHarvest = false, retaliate = false,
    autoGrabPacks = false, grabRareOnly = true, packReturn = true, notifyRare = true,
    autoBuyGear = false, buyGears = {}, autoBuyCrate = false,
    autoEggs = false, autoCrates = false, autoPacks = false,
    autoTame = false, tameAnimals = {}, autoEquipPets = false, equipPets = {},
    walkSpeed = 16, jumpPower = 50, infJump = false, noclip = false, fly = false, flySpeed = 60,
    antiAfk = true, optimize = false, autoProgress = false,
    highlightReady = false, highlightRare = false, rareNotify = false,
    webhookUrl = "", whRareSeed = false, whBigHarvest = false, autoHopRare = false,
}

local SAVE_FILE = "EmeraldGAG2_Settings.json"
local function saveSettings()
    if not writefile then return end
    pcall(function() writefile(SAVE_FILE, HttpService:JSONEncode(S)) end)
end
local function loadSettings()
    if not (readfile and isfile) then return end
    local ok, raw = pcall(function() return isfile(SAVE_FILE) and readfile(SAVE_FILE) or nil end)
    if not (ok and raw) then return end
    local good, data = pcall(function() return HttpService:JSONDecode(raw) end)
    if not (good and type(data) == "table") then return end
    for k, v in pairs(data) do
        if S[k] ~= nil then
            if type(S[k]) == "table" and type(v) == "table" then
                table.clear(S[k]); for kk, vv in pairs(v) do S[k][kk] = vv end
            elseif type(S[k]) == type(v) then
                S[k] = v
            end
        end
    end
end
loadSettings()

local function getReplica() if not PSC then return nil end local ok,r = pcall(function() return PSC:GetLocalReplica() end) return ok and r or nil end
local function getData()    local r = getReplica() return r and r.Data or nil end
local function getSheckles() local d = getData() return d and d.Sheckles or 0 end
local function myPlot()
    local g = Workspace:FindFirstChild("Gardens"); if not g then return nil end
    for _, plot in ipairs(g:GetChildren()) do if plot:GetAttribute("OwnerUserId") == LocalPlayer.UserId then return plot end end
end
local function isNight() local n = ReplicatedStorage:FindFirstChild("Night") return n and n.Value == true end
local function char()     return LocalPlayer.Character end
local function hrp()      local c = char() return c and c:FindFirstChild("HumanoidRootPart") end
local function humanoid() local c = char() return c and c:FindFirstChildOfClass("Humanoid") end
local function fire(pkt, ...) local a = {...} return pcall(function() return pkt:Fire(table.unpack(a)) end) end
local function teleportTo(pos) local r = hrp() if r and pos then r.CFrame = CFrame.new(pos + Vector3.new(0, 3, 0)) end end

local function setCharCollide(on)
    local c = char(); if not c then return end
    for _, p in ipairs(c:GetDescendants()) do if p:IsA("BasePart") then pcall(function() p.CanCollide = on end) end end
end
local HOP = 70
local function reach(pos)
    local r = hrp(); if not (r and pos) then return end
    local target = pos + Vector3.new(0, 3, 0)
    setCharCollide(false)
    for _ = 1, 60 do
        local cur = r.Position; local delta = target - cur
        if delta.Magnitude <= HOP then r.CFrame = CFrame.new(target); break end
        r.CFrame = CFrame.new(cur + delta.Unit * HOP); RunService.Heartbeat:Wait()
    end
    if not S.noclip then setCharCollide(true) end
end
local function fruitValue(m)
    local base = SeedBaseValue[m:GetAttribute("CorePartName") or m:GetAttribute("SeedName")] or 0
    return base * sizeMul(m:GetAttribute("SizeMulti") or 1) * (m:GetAttribute("Mutation") and MUT_BONUS or 1)
end
local function modelRipe(m)
    local age = tonumber(m:GetAttribute("Age")); local mx = tonumber(m:GetAttribute("MaxAge"))
    if age and mx then return age >= mx - 0.001 end
    for _, d in ipairs(m:GetDescendants()) do
        if d:IsA("ProximityPrompt") and CollectionService:HasTag(d, "HarvestPrompt") then return true end
    end
    return false
end
local function ownHarvestTargets(respectFilter)
    local useCrop = respectFilter and next(S.harvestCrops) ~= nil
    local out = {}
    local plot = myPlot(); if not plot then return out end
    local plants = plot:FindFirstChild("Plants"); if not plants then return out end
    local function consider(m)
        if not m:GetAttribute("PlantId") then return end
        local crop = m:GetAttribute("CorePartName") or m:GetAttribute("SeedName")
        local mutOk = (not respectFilter) or (not S.harvestMutsOnly) or (m:GetAttribute("Mutation") ~= nil)
        if ((not useCrop) or (crop and S.harvestCrops[crop] == true)) and mutOk then out[#out + 1] = m end
    end
    for _, plant in ipairs(plants:GetChildren()) do
        local fr = plant:FindFirstChild("Fruits")
        local fruits = fr and fr:GetChildren() or {}
        if #fruits > 0 then
            for _, m in ipairs(fruits) do if modelRipe(m) then consider(m) end end
        elseif modelRipe(plant) then
            consider(plant)
        end
    end
    return out
end
local function stealTargets()
    local out = {}
    for _, p in ipairs(CollectionService:GetTagged("StealPrompt")) do
        local m = p.Parent and p.Parent:FindFirstAncestorWhichIsA("Model")
        if m then
            local uid = tonumber(m:GetAttribute("UserId"))
            if uid and uid ~= LocalPlayer.UserId and m:GetAttribute("PlantId") then out[#out + 1] = { model = m, value = fruitValue(m) } end
        end
    end
    table.sort(out, function(a, b) return a.value > b.value end)
    return out
end
local function harvestAll(respectFilter)
    local plot = myPlot(); local ref = plot and plot:FindFirstChild("PlotSizeReference"); local r = hrp()
    if ref and r and (Vector3.new(r.Position.X,0,r.Position.Z) - Vector3.new(ref.Position.X,0,ref.Position.Z)).Magnitude > 16 then
        reach(ref.Position); task.wait(0.12)
    end
    local t = ownHarvestTargets(respectFilter); local n = 0
    for _, m in ipairs(t) do
        local pid = m:GetAttribute("PlantId")
        if pid then fire(Net.Garden.CollectFruit, pid, m:GetAttribute("FruitId") or ""); n = n + 1; task.wait(S.perFruitDelay) end
    end
    return n
end
local function stealModel(m, mult, skipReach)
    if not m or not m.Parent then return end
    local uid = tonumber(m:GetAttribute("UserId")); local pid = m:GetAttribute("PlantId")
    if not (uid and pid) then return end
    if not skipReach then reach(m:GetPivot().Position); task.wait(0.05) end
    fire(Net.Steal.BeginSteal, uid, pid, m:GetAttribute("FruitId") or "")
    for _ = 1, math.max(1, mult or 1) do fire(Net.Steal.CompleteSteal) end
end

local function stockItems(shop)
    local sv = ReplicatedStorage:FindFirstChild("StockValues"); sv = sv and sv:FindFirstChild(shop)
    return sv and sv:FindFirstChild("Items")
end
local function seedStockItems() return stockItems("SeedShop") end
local function gearStockItems() return stockItems("GearShop") end
local function stockOf(shop, name) local it = stockItems(shop); local v = it and it:FindFirstChild(name) return (v and v:IsA("ValueBase")) and v.Value or 0 end
local function seedStockOf(name) return stockOf("SeedShop", name) end
local function gearStockOf(name) return stockOf("GearShop", name) end
local function getGearOptions()
    local it = gearStockItems(); local list = {}
    if it then for _, sv in ipairs(it:GetChildren()) do list[#list + 1] = sv.Name end end
    table.sort(list); return list
end
local function getSeedOptions()
    local seen = {}
    for _, e in ipairs(SeedData) do if e.SeedName then seen[e.SeedName] = tonumber(e.SeedShopDisplayOrder) or 900 end end
    local it = seedStockItems(); if it then for _, sv in ipairs(it:GetChildren()) do if seen[sv.Name] == nil then seen[sv.Name] = 899 end end end
    local list = {} for name, ord in pairs(seen) do list[#list + 1] = { name, ord } end
    table.sort(list, function(a, b) if a[2] == b[2] then return a[1] < b[1] end return a[2] < b[2] end)
    local names = {} for _, x in ipairs(list) do names[#names + 1] = x[1] end
    return names
end
local function getOwnedSeedOptions()
    local d = getData(); local order = {}
    for _, e in ipairs(SeedData) do if e.SeedName then order[e.SeedName] = tonumber(e.SeedShopDisplayOrder) or 900 end end
    local list = {}
    if d and d.Inventory and d.Inventory.Seeds then
        for n, c in pairs(d.Inventory.Seeds) do if (c or 0) > 0 then list[#list + 1] = n end end
    end
    table.sort(list, function(a, b) local oa, ob = order[a] or 900, order[b] or 900 if oa == ob then return a < b end return oa < ob end)
    return list
end
local function getPlantedOptions()
    local plot = myPlot(); local seen = {}
    if plot then local plants = plot:FindFirstChild("Plants")
        if plants then for _, pl in ipairs(plants:GetChildren()) do local s = pl:GetAttribute("SeedName") or pl:GetAttribute("CorePartName") if s then seen[s] = true end end end
    end
    local list = {} for k in pairs(seen) do list[#list + 1] = k end table.sort(list); return list
end
local function getHarvestOptions()
    local seen = {}
    local plot = myPlot()
    if plot then local plants = plot:FindFirstChild("Plants") if plants then for _, pl in ipairs(plants:GetChildren()) do local s = pl:GetAttribute("SeedName") or pl:GetAttribute("CorePartName") if s then seen[s] = true end end end end
    local d = getData(); if d and d.Inventory and d.Inventory.Seeds then for n in pairs(d.Inventory.Seeds) do seen[n] = true end end
    local list = {} for k in pairs(seen) do list[#list + 1] = k end table.sort(list); return list
end
local function getPetOptions()
    local d = getData(); local seen = {}
    if d and d.Inventory and d.Inventory.Pets then
        for _, info in pairs(d.Inventory.Pets) do local nm = (type(info) == "table" and (info.PetType or info.Name)) or tostring(info) if nm and nm ~= "" then seen[nm] = true end end
    end
    local list = {} for k in pairs(seen) do list[#list + 1] = k end table.sort(list); return list
end
local function maxEquip() return tonumber(LocalPlayer:GetAttribute("MaxEquippedPets")) or 3 end
local function bestOwnedSeed()
    local d = getData(); local seeds = d and d.Inventory and d.Inventory.Seeds; if not seeds then return nil end
    local best, bestV
    for name, count in pairs(seeds) do
        if (count or 0) > 0 then local v = SeedBaseValue[name] or 0 if not bestV or v > bestV then best, bestV = name, v end end
    end
    return best, bestV
end
local function inventoryValue()
    local total, n = 0, 0
    local function scan(c) if not c then return end for _, t in ipairs(c:GetChildren()) do
        if t:IsA("Tool") and (t:GetAttribute("HarvestedFruit") or t:GetAttribute("Fruit")) then
            n = n + 1
            local base = SeedBaseValue[t:GetAttribute("Fruit") or t:GetAttribute("CorePartName")] or 0
            total = total + base * sizeMul(t:GetAttribute("SizeMultiplier") or t:GetAttribute("SizeMulti") or 1) * (t:GetAttribute("Mutation") and MUT_BONUS or 1)
        end
    end end
    scan(LocalPlayer:FindFirstChild("Backpack")); scan(char())
    return total, n
end
local function abbrev(n)
    n = tonumber(n) or 0
    if n >= 1e9 then return string.format("%.2fB", n/1e9) end
    if n >= 1e6 then return string.format("%.2fM", n/1e6) end
    if n >= 1e3 then return string.format("%.1fK", n/1e3) end
    return tostring(math.floor(n))
end
local function commafy(n)
    local neg = n < 0; local s = tostring(math.floor(math.abs(n) + 0.5))
    local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
    return (neg and "-" or "") .. out
end
local function money(n) return "$" .. commafy(n) end
local function fmtPrice(n)
    n = tonumber(n); if not n or n <= 0 or n == math.huge then return "" end
    local s
    if n >= 1e9 then s = string.format("%.1fB", n/1e9)
    elseif n >= 1e6 then s = string.format("%.1fM", n/1e6)
    elseif n >= 1e3 then s = string.format("%.0fK", n/1e3)
    else s = commafy(n) end
    s = s:gsub("%.0(%a)", "%1")
    return s .. "\xc2\xa2"
end
local function seedPriceTag(nm) return fmtPrice(SeedPrice[nm]) end

local EVENT_NAME = { Moon = "Moonlit", Bloodmoon = "Blood Moon", Goldmoon = "Gold Moon",
    ["Rainbow Moon"] = "Rainbow Moon", ["Chained Moon"] = "Chained Moon", ["Pizza Moon"] = "Pizza Moon", Sunset = "Sunset", Day = "Day" }
local function eventNameOf(r) return EVENT_NAME[r] or tostring(r or "-") end
local function currentEvent() return workspace:GetAttribute("ActiveWeather"), workspace:GetAttribute("ActivePhase"), tonumber(workspace:GetAttribute("PhaseDuration")) end
local function fmtClock(s) s = math.max(0, math.floor(s or 0)) return string.format("%d:%02d", s // 60, s % 60) end
local function restockIn(shop)
    local sv = ReplicatedStorage:FindFirstChild("StockValues"); sv = sv and sv:FindFirstChild(shop)
    local nx = sv and sv:FindFirstChild("UnixNextRestock")
    return nx and math.max(0, nx.Value - os.time()) or nil
end

local PLANT_PATTERNS = { "Fill", "Checkerboard", "Rows", "Columns", "Diagonal", "Spaced" }
local function patternKeep(pat, gx, gz)
    if pat == "Checkerboard" then return (gx + gz) % 2 == 0
    elseif pat == "Rows" then return gz % 2 == 0
    elseif pat == "Columns" then return gx % 2 == 0
    elseif pat == "Diagonal" then return (gx - gz) % 3 == 0
    elseif pat == "Spaced" then return gx % 2 == 0 and gz % 2 == 0 end
    return true
end
local function plantAreas(plot)
    local areas = {}
    for _, p in ipairs(CollectionService:GetTagged("PlantArea")) do
        if p:IsA("BasePart") and p:IsDescendantOf(plot) and p.Size.X * p.Size.Z > 400 then areas[#areas + 1] = p end
    end
    if #areas == 0 then local ref = plot:FindFirstChild("PlotSizeReference"); if ref then areas = { ref } end end
    return areas
end
local function plantPositions(plot)
    local pat = S.plantPattern or "Fill"
    local step = 6
    local seen, list = {}, {}
    for _, area in ipairs(plantAreas(plot)) do
        local cf, sz = area.CFrame, area.Size
        local topY = area.Position.Y + sz.Y/2 + 0.3
        local hx, hz = sz.X/2 - 3, sz.Z/2 - 3
        local nx, nz = math.floor((2*hx)/step), math.floor((2*hz)/step)
        for ix = 0, nx do for iz = 0, nz do
            local w = (cf * CFrame.new(-hx + ix*step, 0, -hz + iz*step)).Position
            local gx, gz = math.floor(w.X/step + 0.5), math.floor(w.Z/step + 0.5)
            if patternKeep(pat, gx, gz) then
                local key = math.floor(w.X/4 + 0.5) .. "," .. math.floor(w.Z/4 + 0.5)
                if not seen[key] then seen[key] = true; list[#list + 1] = Vector3.new(w.X, topY, w.Z) end
            end
        end end
    end
    return list
end
local function freePlantPositions(plot)
    local grid = plantPositions(plot); local plants = plot:FindFirstChild("Plants"); local occ = {}
    if plants then for _, pl in ipairs(plants:GetChildren()) do local ok, pv = pcall(function() return pl:GetPivot().Position end) if ok then occ[#occ+1] = pv end end end
    local free = {}
    for _, pos in ipairs(grid) do
        local clear = true
        for _, o in ipairs(occ) do if (Vector3.new(o.X,0,o.Z) - Vector3.new(pos.X,0,pos.Z)).Magnitude < 6 then clear = false break end end
        if clear then free[#free+1] = pos end
    end
    return free
end

local SNAP_FILE = "EmeraldGAG2_Snapshots.json"
local Snapshots = {}
local function saveSnapshots() if writefile then pcall(function() writefile(SNAP_FILE, HttpService:JSONEncode(Snapshots)) end) end end
do
    if readfile and isfile then
        local ok, raw = pcall(function() return isfile(SNAP_FILE) and readfile(SNAP_FILE) or nil end)
        if ok and raw then local g, d = pcall(function() return HttpService:JSONDecode(raw) end) if g and type(d) == "table" then Snapshots = d end end
    end
end
local function snapshotNames()
    local list = {} for n in pairs(Snapshots) do list[#list + 1] = n end table.sort(list); return list
end
local function gardenNearPlayer()
    local g = Workspace:FindFirstChild("Gardens"); local r = hrp(); if not (g and r) then return nil end
    local best, bestD
    for _, plot in ipairs(g:GetChildren()) do
        local ref = plot:FindFirstChild("PlotSizeReference")
        if ref then local d = (Vector3.new(ref.Position.X,0,ref.Position.Z) - Vector3.new(r.Position.X,0,r.Position.Z)).Magnitude
            if not bestD or d < bestD then best, bestD = plot, d end end
    end
    return best
end
local BUILD_FOLDERS = { "Props", "Sprinklers", "Gnomes", "PottedPlants", "Pots", "Objects", "Decor" }
local function captureSnapshot(name)
    local plot = gardenNearPlayer(); if not plot then return false, "no garden nearby" end
    local ref = plot:FindFirstChild("PlotSizeReference"); local center = ref and ref.Position or Vector3.zero
    local snap = { seeds = {}, buildings = {}, owner = plot:GetAttribute("OwnerUserId") }
    local plants = plot:FindFirstChild("Plants")
    if plants then for _, pl in ipairs(plants:GetChildren()) do
        local s = pl:GetAttribute("SeedName") or pl:GetAttribute("CorePartName")
        if s then snap.seeds[s] = (snap.seeds[s] or 0) + 1 end
    end end
    for _, fname in ipairs(BUILD_FOLDERS) do
        local f = plot:FindFirstChild(fname)
        if f then for _, b in ipairs(f:GetChildren()) do
            local ok, piv = pcall(function() return b:GetPivot().Position end)
            if ok then
                local kind = b:GetAttribute("PropName") or b:GetAttribute("ItemName") or b:GetAttribute("Name") or b:GetAttribute("Type") or b.Name
                snap.buildings[#snap.buildings + 1] = { kind = tostring(kind), folder = fname,
                    rx = piv.X - center.X, ry = piv.Y - center.Y, rz = piv.Z - center.Z,
                    rot = (select(2, (b:GetPivot()):ToOrientation()) or 0) }
            end
        end end
    end
    Snapshots[name] = snap; saveSnapshots()
    local nSeeds = 0 for _ in pairs(snap.seeds) do nSeeds = nSeeds + 1 end
    return true, ("captured %d seed types, %d buildings"):format(nSeeds, #snap.buildings)
end

local function findShovel()
    local function scan(cont) if cont then for _, c in ipairs(cont:GetChildren()) do if c:IsA("Tool") and (c:GetAttribute("Shovel") ~= nil or c.Name:lower():find("shovel")) then return c end end end end
    return scan(char()) or scan(LocalPlayer:FindFirstChild("Backpack"))
end
local function equipShovel()
    local sh = findShovel(); if not sh then return nil end
    local h = humanoid()
    if h and sh.Parent ~= char() then pcall(function() h:EquipTool(sh) end); task.wait(0.3) end
    return sh
end
local function removePlants(matchFn)
    local plot = myPlot(); if not plot then return 0 end
    local plants = plot:FindFirstChild("Plants"); if not plants then return 0 end
    local sh = equipShovel(); if not sh then return 0 end
    local sa = sh:GetAttribute("Shovel"); local n = 0; local lastPos
    for _, pl in ipairs(plants:GetChildren()) do
        local pid = pl:GetAttribute("PlantId")
        local crop = pl:GetAttribute("SeedName") or pl:GetAttribute("CorePartName")
        if pid and ((not matchFn) or matchFn(crop)) then
            local ok, pos = pcall(function() return pl:GetPivot().Position end)
            if ok and (not lastPos or (pos - lastPos).Magnitude > 10) then reach(pos); lastPos = pos end
            pcall(function() Net.Shovel.UseShovel:Fire(pid, "", sa, sh) end)
            n = n + 1; task.wait(0.05)
        end
    end
    return n
end
local function removeAllPlants() return removePlants(nil) end
local function removeSelectedPlants() return removePlants(function(crop) return crop and S.removeCrops[crop] == true end) end
local function removeAllBuildings()
    local plot = myPlot(); if not plot then return 0 end
    local n = 0
    for _, fname in ipairs(BUILD_FOLDERS) do
        local f = plot:FindFirstChild(fname)
        if f then for _, b in ipairs(f:GetChildren()) do
            pcall(function()
                if Net.Prop and Net.Prop.PickupProp then Net.Prop.PickupProp:Fire(b) end
                if Net.PotPlacement and Net.PotPlacement.PickUpPottedPlant then Net.PotPlacement.PickUpPottedPlant:Fire(b) end
                if fname == "Gnomes" and Net.Place and Net.Place.RemoveGnome then Net.Place.RemoveGnome:Fire(b) end
            end)
            n = n + 1; task.wait(0.06)
        end end
    end
    return n
end
local function buildSnapshot()
    local snap = (S.plantSource and S.plantSource ~= "My Seeds") and Snapshots[S.plantSource] or nil
    if not (snap and snap.buildings and #snap.buildings > 0) then return 0 end
    local plot = myPlot(); if not plot then return 0 end
    local ref = plot:FindFirstChild("PlotSizeReference"); local center = ref and ref.Position or Vector3.zero
    local n = 0
    for _, b in ipairs(snap.buildings) do
        local pos = Vector3.new(center.X + (b.rx or 0), center.Y + (b.ry or 0), center.Z + (b.rz or 0))
        pcall(function() if Net.Prop and Net.Prop.PlaceProp then Net.Prop.PlaceProp:Fire(pos, b.kind, b.rot or 0, b.rot or 0) end end)
        n = n + 1; task.wait(0.15)
    end
    return n
end

local function packKind(loc)
    if loc:GetAttribute("GoldSeed") == true then return "Gold Seed" end
    if loc:GetAttribute("RainbowSeed") == true then return "Rainbow Seed" end
    if loc:GetAttribute("SeedPack") ~= nil then return tostring(loc:GetAttribute("SeedPack")) end
    return nil
end
local function isRarePack(loc)
    if loc:GetAttribute("GoldSeed") == true or loc:GetAttribute("RainbowSeed") == true then return true end
    local sp = loc:GetAttribute("SeedPack")
    return type(sp) == "string" and (sp:lower():find("gold") ~= nil or sp:lower():find("rainbow") ~= nil)
end
local function firePrompt(d)
    pcall(function()
        local hold = tonumber(d.HoldDuration) or 0
        if fireproximityprompt then
            if hold > 0 then fireproximityprompt(d, hold) else fireproximityprompt(d) end
        else
            d:InputHoldBegin(); task.wait(hold + 0.1); d:InputHoldEnd()
        end
    end)
end
local function packLocations()
    local map = Workspace:FindFirstChild("Map"); local f = map and map:FindFirstChild("SeedPackSpawnServerLocations")
    return f and f:GetChildren() or {}
end
local function holdSeedPrompts(pos)
    local map = Workspace:FindFirstChild("Map")
    for _, cont in ipairs({ map and map:FindFirstChild("SeedPackSpawnServerLocations"), map and map:FindFirstChild("SeedPackSpawnClient"), Workspace:FindFirstChild("Temporary") }) do
        if cont then for _, d in ipairs(cont:GetDescendants()) do
            if d:IsA("ProximityPrompt") then
                local p = d.Parent; local ok, pp = pcall(function() return p.Position end)
                if (not ok) or (pp - pos).Magnitude <= 35 then firePrompt(d) end
            end
        end end
    end
end
local function locPart(loc) return loc:IsA("BasePart") and loc or loc:FindFirstChildWhichIsA("BasePart", true) end
local function locPos(loc)
    if loc:IsA("BasePart") then return loc.Position end
    local ok, cf = pcall(function() return loc:GetPivot() end); if ok then return cf.Position end
    local bp = locPart(loc); return bp and bp.Position or nil
end
local function grabPack(loc)
    local landed = false
    for _ = 1, 90 do
        if not (loc and loc.Parent) then break end
        local pos = locPos(loc); if not pos then break end
        local r = hrp()
        if (not landed) or (r and (r.Position - pos).Magnitude > 6) then reach(pos); landed = true end
        for _, d in ipairs(loc:GetDescendants()) do if d:IsA("ProximityPrompt") then firePrompt(d) end end
        holdSeedPrompts(pos)
        local part = locPart(loc)
        if firetouchinterest and part and hrp() then pcall(function() firetouchinterest(hrp(), part, 0); firetouchinterest(hrp(), part, 1) end) end
        task.wait(0.12)
    end
end

local Profit = { startS = nil, session = 0, perMin = 0, perHr = 0, win = {} }
spawnLoop(2, function()
    local s = getSheckles()
    if Profit.startS == nil then Profit.startS = s end
    Profit.session = s - Profit.startS
    table.insert(Profit.win, { t = os.clock(), s = s })
    while #Profit.win > 1 and (os.clock() - Profit.win[1].t) > 60 do table.remove(Profit.win, 1) end
    local f = Profit.win[1]; local dt = os.clock() - f.t
    if dt > 4 then Profit.perMin = (s - f.s)/dt*60; Profit.perHr = Profit.perMin*60 end
end)

spawnLoop(2, function()
    if not S.autoBuySeed then return end
    local it = seedStockItems(); if not it then return end
    local anySel = next(S.buySeeds) ~= nil
    for _, sv in ipairs(it:GetChildren()) do
        if sv:IsA("ValueBase") and sv.Value > 0 and ((not anySel) or S.buySeeds[sv.Name] == true) then
            if getSheckles() >= (SeedPrice[sv.Name] or 0) then fire(Net.SeedShop.PurchaseSeed, sv.Name); task.wait(0.08) end
        end
    end
end)

spawnLoop(0.6, function()
    if not S.autoPlant then return end
    task.wait(math.max(0, S.plantLoop - 0.6))
    if not S.autoPlant then return end
    local plot = myPlot(); if not plot then return end
    local d = getData(); local seeds = d and d.Inventory and d.Inventory.Seeds; if not seeds then return end
    local useFilter = next(S.plantSeeds) ~= nil
    local toPlant = {}
    local snap = (S.plantSource and S.plantSource ~= "My Seeds") and Snapshots[S.plantSource] or nil
    if snap then
        local have = {}
        local plf = plot:FindFirstChild("Plants")
        if plf then for _, pl in ipairs(plf:GetChildren()) do local s = pl:GetAttribute("SeedName") or pl:GetAttribute("CorePartName") if s then have[s] = (have[s] or 0) + 1 end end end
        for seed, target in pairs(snap.seeds) do
            local need = math.min((target or 0) - (have[seed] or 0), seeds[seed] or 0)
            for _ = 1, math.max(0, need) do toPlant[#toPlant + 1] = seed end
        end
    elseif S.smartReplant then
        local best = bestOwnedSeed()
        if best and ((not useFilter) or S.plantSeeds[best]) then
            local keep = S.plantReserve or 0
            for _ = 1, math.min(math.max(0, (seeds[best] or 0) - keep), 80) do toPlant[#toPlant + 1] = best end
        end
    else
        for name, count in pairs(seeds) do
            if (not useFilter) or S.plantSeeds[name] == true then
                local keep = S.plantReserve or 0
                for _ = 1, math.min(math.max(0, (count or 0) - keep), 40) do toPlant[#toPlant + 1] = name end
            end
        end
    end
    if #toPlant == 0 then return end
    local free = freePlantPositions(plot); if #free == 0 then return end
    local cap = math.min(#free, #toPlant, S.maxPerCycle); local planted = 0
    for i = 1, cap do
        fire(Net.Plant.PlantSeed, free[i], toPlant[i], plot); planted = planted + 1; task.wait(S.plantDelay)
    end
end)

spawnLoop(6, function()
    if not S.autoExpand then return end
    local plot = myPlot(); if not plot then return end
    fire(Net.Actions.ExpandGarden)
end)

spawnLoop(8, function()
    if not S.autoBuild then return end
    local snap = (S.plantSource and S.plantSource ~= "My Seeds") and Snapshots[S.plantSource] or nil
    if not (snap and snap.buildings and #snap.buildings > 0) then return end
    local plot = myPlot(); if not plot then return end
    local built = 0
    for _, fname in ipairs(BUILD_FOLDERS) do local f = plot:FindFirstChild(fname) if f then built = built + #f:GetChildren() end end
    if built < #snap.buildings then buildSnapshot() end
end)

spawnLoop(0.4, function()
    if not S.autoCollect then return end
    task.wait(math.max(0, S.harvestLoop - 0.4))
    if not S.autoCollect then return end
    harvestAll(true)
end)

spawnLoop(1, function()
    if S.sellOnFull then
        local fc = LocalPlayer:GetAttribute("FruitCount") or 0
        local mx = LocalPlayer:GetAttribute("MaxFruitCapacity") or 100
        if fc >= mx - 1 then fire(Net.NPCS.SellAll) end
    end
end)
do
    local acc = 0
    spawnLoop(1, function() acc = acc + 1 if S.autoSell and acc >= S.sellInterval then acc = 0 fire(Net.NPCS.SellAll) end end)
end

spawnLoop(0.8, function()
    if not S.autoSteal then return end
    if not isNight() then return end
    local home = hrp() and hrp().Position
    local t = stealTargets(); local n = 0; local lastPos
    for _, e in ipairs(t) do
        if not S.autoSteal or not isNight() then break end
        local m = e.model; local pos = (m and m.Parent) and m:GetPivot().Position or nil
        local skip = (lastPos and pos and (pos - lastPos).Magnitude <= 12) or false
        if pos and not skip then lastPos = pos end
        stealModel(m, S.stealMult, skip); n = n + 1; task.wait(0.03)
    end
    if S.stealReturn and home then reach(home - Vector3.new(0,3,0)) end
end)

do
    local grabbing = {}
    spawnLoop(0.6, function()
        if not S.autoGrabPacks then return end
        for _, loc in ipairs(packLocations()) do
            if loc.Parent and not grabbing[loc] then
                local rare = isRarePack(loc)
                if (not S.grabRareOnly) or rare then
                    grabbing[loc] = true
                    task.spawn(function() grabPack(loc); grabbing[loc] = nil end)
                end
            end
        end
    end)
end

do
    local wasNight = false
    spawnLoop(0.5, function()
        local n = isNight()
        if S.panicHarvest and n and not wasNight then harvestAll(false) end
        wasNight = n
    end)
end
spawnLoop(0.6, function()
    if not S.retaliate then return end
    local plot = myPlot(); local ref = plot and plot:FindFirstChild("PlotSizeReference"); if not ref then return end
    local center, size = ref.Position, ref.Size
    for _, pl in ipairs(Players:GetPlayers()) do
        if pl ~= LocalPlayer and pl.Character then
            local r = pl.Character:FindFirstChild("HumanoidRootPart")
            if r and math.abs(r.Position.X - center.X) < size.X/2 + 4 and math.abs(r.Position.Z - center.Z) < size.Z/2 + 4 then fire(Net.Shovel.HitPlayer, pl.UserId) end
        end
    end
end)

spawnLoop(3, function()
    if not S.autoBuyCrate then return end
    local it = stockItems("CrateShop"); if not it then return end
    for _, sv in ipairs(it:GetChildren()) do if sv:IsA("ValueBase") and sv.Value > 0 then fire(Net.CrateShop.PurchaseCrate, sv.Name); task.wait(0.1) end end
end)
spawnLoop(3, function()
    if not S.autoBuyGear then return end
    local it = gearStockItems(); if not it then return end
    local anySel = next(S.buyGears) ~= nil
    for _, sv in ipairs(it:GetChildren()) do
        if sv:IsA("ValueBase") and sv.Value > 0 and ((not anySel) or S.buyGears[sv.Name] == true) then fire(Net.GearShop.PurchaseGear, sv.Name); task.wait(0.1) end
    end
end)

local function openAll(invKey, pkt, flag)
    spawnLoop(2.5, function()
        if not S[flag] then return end
        local d = getData(); local bag = d and d.Inventory and d.Inventory[invKey]; if not bag then return end
        for name, count in pairs(bag) do local n = (type(count) == "number") and count or 1 for _ = 1, n do task.spawn(function() fire(pkt, name) end) task.wait(0.15) end end
    end)
end
openAll("Eggs", Net.Egg.OpenEgg, "autoEggs")
openAll("Crates", Net.Crate.OpenCrate, "autoCrates")
openAll("SeedPacks", Net.SeedPack.OpenSeedPack, "autoPacks")

spawnLoop(1.2, function()
    if not S.autoTame then return end
    local map = Workspace:FindFirstChild("Map"); local refs = map and map:FindFirstChild("WildPetRef"); if not refs then return end
    local anySel = next(S.tameAnimals) ~= nil
    for _, pet in ipairs(refs:GetChildren()) do
        if not S.autoTame then break end
        local owner = tonumber(pet:GetAttribute("OwnerUserId")) or 0
        local species = pet:GetAttribute("PetName")
        if ((not anySel) or (species and S.tameAnimals[species] == true)) and (owner == 0 or owner == LocalPlayer.UserId) and pet:IsA("BasePart") then
            reach(pet.Position)
            for _ = 1, 6 do if not S.autoTame then break end pcall(function() Net.Pets.WildPetTame:Fire(pet) end) task.wait(0.08) end
        end
    end
end)

local GOOD_PETS = {
    Raccoon = true, Dragonfly = true, ["Dragon Fly"] = true, Dragonling = true, Mimic = true,
    ["Disco Bee"] = true, ["Queen Bee"] = true, Kitsune = true, ["Red Fox"] = true, Fox = true,
    Owl = true, ["Night Owl"] = true, Bear = true, ["Polar Bear"] = true, Butterfly = true,
    ["Golden Lab"] = true, Cat = true, ["Red Giant Ant"] = true, Snail = true,
}
local function progressBuy()
    local it = seedStockItems(); if not it then return end
    local cash = getSheckles(); local best, bestV
    for _, sv in ipairs(it:GetChildren()) do
        if sv:IsA("ValueBase") and sv.Value > 0 then
            local price, val = SeedPrice[sv.Name] or math.huge, SeedBaseValue[sv.Name] or 0
            if price <= cash * 0.5 and (not bestV or val > bestV) then best, bestV = sv.Name, val end
        end
    end
    if best then for _ = 1, 6 do if getSheckles() < (SeedPrice[best] or 0) then break end fire(Net.SeedShop.PurchaseSeed, best); task.wait(0.1) end end
end
local function progressPlant()
    local plot = myPlot(); if not plot then return 0 end
    local d = getData(); local seeds = d and d.Inventory and d.Inventory.Seeds; if not seeds then return 0 end
    local toPlant = {}
    for name, count in pairs(seeds) do for _ = 1, math.min(count or 0, 30) do toPlant[#toPlant + 1] = name end end
    if #toPlant == 0 then return 0 end
    local free = freePlantPositions(plot); local cap = math.min(#free, #toPlant); local n = 0
    for i = 1, cap do fire(Net.Plant.PlantSeed, free[i], toPlant[i], plot); n = n + 1; task.wait(0.08) end
    return n
end
spawnLoop(4, function()
    if not S.autoProgress then return end
    harvestAll(false)
    if (LocalPlayer:GetAttribute("FruitCount") or 0) > 0 then fire(Net.NPCS.SellAll); task.wait(0.2) end
    progressBuy()
    progressPlant()
end)
spawnLoop(1.5, function()
    if not S.autoProgress then return end
    local map = Workspace:FindFirstChild("Map"); local refs = map and map:FindFirstChild("WildPetRef"); if not refs then return end
    for _, pet in ipairs(refs:GetChildren()) do
        if not S.autoProgress then break end
        local species = pet:GetAttribute("PetName"); local owner = tonumber(pet:GetAttribute("OwnerUserId")) or 0
        if species and GOOD_PETS[species] and (owner == 0 or owner == LocalPlayer.UserId) and pet:IsA("BasePart") then
            reach(pet.Position)
            for _ = 1, 6 do if not S.autoProgress then break end pcall(function() Net.Pets.WildPetTame:Fire(pet) end) task.wait(0.08) end
        end
    end
end)
spawnLoop(5, function()
    if not S.autoEquipPets then return end
    local n, mx = 0, maxEquip()
    for name in pairs(S.equipPets) do if n >= mx then break end fire(Net.Pets.RequestEquipByName, tostring(name)); n = n + 1; task.wait(0.15) end
end)

local flyBV, flyBG
local function stopFly()
    if flyBV then pcall(function() flyBV:Destroy() end) flyBV = nil end
    if flyBG then pcall(function() flyBG:Destroy() end) flyBG = nil end
    local h = humanoid(); if h then h.PlatformStand = false end
end
Hub.stopFly = stopFly
local function startFly()
    local r = hrp(); if not r then return end
    stopFly()
    flyBV = Instance.new("BodyVelocity"); flyBV.MaxForce = Vector3.new(1,1,1)*9e9; flyBV.Velocity = Vector3.zero; flyBV.Parent = r
    flyBG = Instance.new("BodyGyro"); flyBG.MaxTorque = Vector3.new(1,1,1)*9e9; flyBG.P = 1e5; flyBG.CFrame = r.CFrame; flyBG.Parent = r
end
track(RunService.Heartbeat:Connect(function()
    if not Hub.running then return end
    local h = humanoid()
    if h then
        if S.walkSpeed ~= 16 then h.WalkSpeed = S.walkSpeed end
        if S.jumpPower ~= 50 then h.UseJumpPower = true; h.JumpPower = S.jumpPower end
    end
    if S.noclip then local c = char() if c then for _, p in ipairs(c:GetDescendants()) do if p:IsA("BasePart") and p.CanCollide then p.CanCollide = false end end end end
    if S.fly then
        local r = hrp(); local cam = Workspace.CurrentCamera
        if r and cam then
            if not flyBV then startFly() end
            if h then h.PlatformStand = true end
            local d = Vector3.zero
            local function k(c) return UserInputService:IsKeyDown(c) end
            if k(Enum.KeyCode.W) then d = d + cam.CFrame.LookVector end
            if k(Enum.KeyCode.S) then d = d - cam.CFrame.LookVector end
            if k(Enum.KeyCode.D) then d = d + cam.CFrame.RightVector end
            if k(Enum.KeyCode.A) then d = d - cam.CFrame.RightVector end
            if k(Enum.KeyCode.Space) then d = d + Vector3.new(0,1,0) end
            if k(Enum.KeyCode.LeftControl) then d = d - Vector3.new(0,1,0) end
            if flyBV then flyBV.Velocity = (d.Magnitude > 0 and d.Unit or Vector3.zero) * S.flySpeed end
            if flyBG then flyBG.CFrame = cam.CFrame end
        end
    elseif flyBV then stopFly() end
end))
track(UserInputService.JumpRequest:Connect(function() if S.infJump then local h = humanoid() if h then h:ChangeState(Enum.HumanoidStateType.Jumping) end end end))

do
    local VU = game:GetService("VirtualUser")
    track(LocalPlayer.Idled:Connect(function()
        if not S.antiAfk then return end
        pcall(function() VU:CaptureController(); VU:ClickButton2(Vector2.new()) end)
    end))
end

local TPS = game:GetService("TeleportService")
local httpRequest = (syn and syn.request) or (http and http.request) or (fluxus and fluxus.request) or (typeof(request) == "function" and request) or http_request
local function sendWebhook(content)
    if not (S.webhookUrl and S.webhookUrl ~= "" and httpRequest) then return false end
    task.spawn(function()
        pcall(function()
            httpRequest({ Url = S.webhookUrl, Method = "POST", Headers = { ["Content-Type"] = "application/json" },
                Body = HttpService:JSONEncode({ username = "Emerald GAG2", content = content }) })
        end)
    end)
    return true
end
local function fetchServers()
    local ok, res = pcall(function()
        local raw = game:HttpGet("https://games.roblox.com/v1/games/" .. game.PlaceId .. "/servers/Public?sortOrder=Asc&limit=100")
        return HttpService:JSONDecode(raw)
    end)
    return (ok and res and res.data) or {}
end
local function serverHop(lowPop)
    local servers = fetchServers(); local pick
    for _, s in ipairs(servers) do
        if s.id ~= game.JobId and s.playing and s.maxPlayers and s.playing < s.maxPlayers then
            if lowPop then if not pick or s.playing < pick.playing then pick = s end
            else pick = s; break end
        end
    end
    if pick then pcall(function() TPS:TeleportToPlaceInstance(game.PlaceId, pick.id, LocalPlayer) end) end
end
local function rareSeedInStock()
    local it = seedStockItems(); if not it then return false end
    for _, sv in ipairs(it:GetChildren()) do if sv:IsA("ValueBase") and sv.Value > 0 and (SeedPrice[sv.Name] or 0) >= 5000 then return true, sv.Name end end
    return false
end
spawnLoop(20, function()
    if not S.autoHopRare then return end
    if not rareSeedInStock() then serverHop(false) end
end)

local optConns, optOrig
local function optimizeInstance(o)
    pcall(function()
        if o:IsA("BasePart") then
            o.Material = Enum.Material.SmoothPlastic; o.Reflectance = 0; o.CastShadow = false
        elseif o:IsA("Decal") or o:IsA("Texture") then
            o.Transparency = 1
        elseif o:IsA("ParticleEmitter") or o:IsA("Trail") or o:IsA("Beam") or o:IsA("Smoke") or o:IsA("Fire") or o:IsA("Sparkles") then
            o.Enabled = false
        elseif o:IsA("PostEffect") then
            o.Enabled = false
        end
    end)
end
local function setOptimize(on)
    if on then
        optOrig = optOrig or { gs = Lighting.GlobalShadows, fc = Lighting.FogColor, fs = Lighting.FogStart, fe = Lighting.FogEnd, br = Lighting.Brightness, oa = Lighting.OutdoorAmbient, am = Lighting.Ambient }
        pcall(function()
            Lighting.GlobalShadows = false
            Lighting.FogColor = Color3.fromRGB(131,133,139); Lighting.FogStart = 220; Lighting.FogEnd = 780
            Lighting.OutdoorAmbient = Color3.fromRGB(140,140,146); Lighting.Ambient = Color3.fromRGB(122,122,128)
        end)
        for _, e in ipairs(Lighting:GetDescendants()) do
            if e:IsA("Atmosphere") or e:IsA("Clouds") or e:IsA("PostEffect") then pcall(function() e.Enabled = false end) end
            if e:IsA("Sky") then pcall(function() e.CelestialBodiesShown = false end) end
        end
        pcall(function() Workspace.Terrain.Decoration = false end)
        pcall(function() settings().Rendering.QualityLevel = Enum.QualityLevel.Level01 end)
        for _, o in ipairs(Workspace:GetDescendants()) do optimizeInstance(o) end
        if optConns then for _, c in ipairs(optConns) do pcall(function() c:Disconnect() end) end end
        local function onAdd(o) if S.optimize then task.defer(optimizeInstance, o) end end
        optConns = { Workspace.DescendantAdded:Connect(onAdd), Lighting.DescendantAdded:Connect(onAdd) }
        for _, c in ipairs(optConns) do track(c) end
    else
        if optConns then for _, c in ipairs(optConns) do pcall(function() c:Disconnect() end) end optConns = nil end
        if optOrig then pcall(function()
            Lighting.GlobalShadows = optOrig.gs; Lighting.FogColor = optOrig.fc; Lighting.FogStart = optOrig.fs; Lighting.FogEnd = optOrig.fe; Lighting.Brightness = optOrig.br
            Lighting.OutdoorAmbient = optOrig.oa; Lighting.Ambient = optOrig.am
        end) end
        for _, e in ipairs(Lighting:GetDescendants()) do
            if e:IsA("Atmosphere") or e:IsA("Clouds") or e:IsA("PostEffect") then pcall(function() e.Enabled = true end) end
            if e:IsA("Sky") then pcall(function() e.CelestialBodiesShown = true end) end
        end
        pcall(function() Workspace.Terrain.Decoration = true end)
        for _, o in ipairs(Workspace:GetDescendants()) do
            if o:IsA("ParticleEmitter") or o:IsA("Trail") or o:IsA("Beam") or o:IsA("Smoke") or o:IsA("Fire") or o:IsA("Sparkles") then pcall(function() o.Enabled = true end)
            elseif o:IsA("Decal") or o:IsA("Texture") then pcall(function() o.Transparency = 0 end) end
        end
    end
end

do
    local prev = {}
    spawnLoop(3, function()
        if not S.rareNotify then return end
        local it = seedStockItems(); if not it then return end
        for _, sv in ipairs(it:GetChildren()) do
            if sv:IsA("ValueBase") then
                local now = sv.Value > 0
                if now and not prev[sv.Name] and (SeedPrice[sv.Name] or 0) >= 5000 then
                    if S.whRareSeed then sendWebhook("**Rare seed in stock:** " .. sv.Name .. " (" .. sv.Value .. "x)  -  " .. LocalPlayer.Name) end
                end
                prev[sv.Name] = now
            end
        end
    end)
end

local TweenServiceUI = game:GetService("TweenService")
local UserInputServiceUI = game:GetService("UserInputService")
local HttpServiceUI = game:GetService("HttpService")
local RunServiceUI = game:GetService("RunService")
local PlayersUI = game:GetService("Players")
local CoreGuiUI = game:GetService("CoreGui")
local LocalPlayerUI = PlayersUI.LocalPlayer

local Emerald = {
	Flags        = {},
	Elements     = {},
	Windows      = {},
	ConfigFolder = "EmeraldGAG2",
}

local Theme = {
	Accent      = Color3.fromRGB(80, 224, 198),
	AccentDark  = Color3.fromRGB(28, 118, 108),
	AccentText  = Color3.fromRGB(96, 226, 202),
	Window      = Color3.fromRGB(13, 17, 21),
	Sidebar     = Color3.fromRGB(13, 17, 21),
	Card        = Color3.fromRGB(16, 21, 26),
	CardHeader  = Color3.fromRGB(9, 12, 15),
	Element     = Color3.fromRGB(21, 27, 33),
	Stroke      = Color3.fromRGB(28, 36, 44),
	Popup       = Color3.fromRGB(15, 20, 25),
	Divider     = Color3.fromRGB(24, 31, 38),
	Text        = Color3.fromRGB(238, 242, 245),
	TextDim     = Color3.fromRGB(108, 122, 134),
	TextFaint   = Color3.fromRGB(64, 76, 87),
	Knob        = Color3.fromRGB(245, 247, 248),
	TrackOff    = Color3.fromRGB(30, 38, 46),
}
Emerald.Theme = Theme

local FontMain  = Enum.Font.GothamMedium
local FontBold  = Enum.Font.GothamBold
local ArrowDownIcon = "rbxassetid://13582137949"
local GearIcon      = "rbxassetid://6031280882"
local CheckIcon     = "rbxassetid://6031094667"
local SidebarWidth  = 74
local HeaderHeight  = 48
local TabBarHeight  = 40

local function Create(class, props, children)
	local inst = Instance.new(class)
	for key, value in pairs(props or {}) do
		if key ~= "Parent" then inst[key] = value end
	end
	for index = 1, #(children or {}) do children[index].Parent = inst end
	if props and props.Parent then inst.Parent = props.Parent end
	return inst
end
local function ResolveIcon(icon)
	if type(icon) == "number" then return "rbxassetid://" .. icon end
	return icon
end
local function Corner(radius)
	return Create("UICorner", { CornerRadius = UDim.new(0, radius) })
end
local function RoundCorner()
	return Create("UICorner", { CornerRadius = UDim.new(1, 0) })
end
local function Stroke(color, thickness, transparency)
	return Create("UIStroke", {
		Color = color or Theme.Stroke,
		Thickness = thickness or 1,
		Transparency = transparency or 0,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	})
end
local function Padding(all, l, r, t, b)
	return Create("UIPadding", {
		PaddingLeft   = UDim.new(0, l or all),
		PaddingRight  = UDim.new(0, r or all),
		PaddingTop    = UDim.new(0, t or all),
		PaddingBottom = UDim.new(0, b or all),
	})
end
local function Tween(inst, props, time, style)
	local t = TweenServiceUI:Create(inst, TweenInfo.new(time or 0.18, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props)
	t:Play(); return t
end
local function Round(value, decimals)
	local mult = 10 ^ (decimals or 0)
	return math.floor(value * mult + 0.5) / mult
end
local MonthNames = { "january","february","march","april","may","june","july","august","september","october","november","december" }
local function DateText()
	local now = os.date("*t")
	return now.day .. " " .. MonthNames[now.month] .. ", " .. string.sub(tostring(now.year), 3)
end
local KeyShortNames = {
	LeftShift="LS",RightShift="RS",LeftControl="LC",RightControl="RC",LeftAlt="LA",RightAlt="RA",
	MouseButton1="MB1",MouseButton2="MB2",MouseButton3="MB3",Backspace="Back",CapsLock="Caps",
	ButtonA="A",ButtonB="B",ButtonX="X",ButtonY="Y",ButtonL1="LB",ButtonR1="RB",ButtonL2="LT",ButtonR2="RT",
	ButtonL3="LS3",ButtonR3="RS3",ButtonSelect="Select",ButtonStart="Start",
	DPadUp="DUp",DPadDown="DDown",DPadLeft="DLeft",DPadRight="DRight",
}
local function KeyName(bind)
	if bind == nil then return "None" end
	local name = (typeof(bind) == "EnumItem") and bind.Name or tostring(bind)
	return KeyShortNames[name] or name
end
local function IsGamepadButton(input)
	return input.UserInputType == Enum.UserInputType.Gamepad1
		and input.KeyCode ~= Enum.KeyCode.Unknown
		and input.KeyCode ~= Enum.KeyCode.Thumbstick1
		and input.KeyCode ~= Enum.KeyCode.Thumbstick2
end
local function MakeLeafMark(parent, size)
	local holder = Create("Frame", { AnchorPoint=Vector2.new(0.5,0.5), BackgroundTransparency=1, Position=UDim2.new(0.5,0,0.5,0), Size=UDim2.fromOffset(size,size), Parent=parent })
	Create("Frame", { AnchorPoint=Vector2.new(0.5,0.5), BackgroundColor3=Theme.Accent, BorderSizePixel=0, Position=UDim2.new(0.42,0,0.58,0), Rotation=-35, Size=UDim2.fromOffset(math.floor(size*0.42),size), Parent=holder }, { Corner(math.floor(size*0.21)) })
	Create("Frame", { AnchorPoint=Vector2.new(0.5,0.5), BackgroundColor3=Theme.Accent, BackgroundTransparency=0.35, BorderSizePixel=0, Position=UDim2.new(0.66,0,0.42,0), Rotation=-35, Size=UDim2.fromOffset(math.floor(size*0.34),math.floor(size*0.8)), Parent=holder }, { Corner(math.floor(size*0.17)) })
	return holder
end
local function FilesSupported()
	return type(writefile)=="function" and type(readfile)=="function" and type(isfile)=="function"
		and type(isfolder)=="function" and type(makefolder)=="function" and type(listfiles)=="function"
end
local function EncodeValue(value)
	local valueType = typeof(value)
	if valueType == "Color3" then return { __Type="Color3", R=value.R, G=value.G, B=value.B }
	elseif valueType == "EnumItem" then return { __Type="EnumItem", EnumType=tostring(value.EnumType), Name=value.Name } end
	return value
end
local function DecodeValue(value)
	if type(value)=="table" and value.__Type then
		if value.__Type=="Color3" then return Color3.new(value.R,value.G,value.B)
		elseif value.__Type=="EnumItem" then local ok,item=pcall(function() return Enum[value.EnumType][value.Name] end) if ok then return item end return nil end
	end
	return value
end
function Emerald:SetConfigFolder(name) if type(name)=="string" and name~="" then Emerald.ConfigFolder=name end end
function Emerald:SaveConfig(name)
	if not FilesSupported() then return false,"file functions not supported" end
	if type(name)~="string" or name=="" then return false,"invalid config name" end
	if not isfolder(Emerald.ConfigFolder) then makefolder(Emerald.ConfigFolder) end
	local data = {}
	for flag, value in pairs(Emerald.Flags) do data[flag] = EncodeValue(value) end
	local ok, encoded = pcall(HttpServiceUI.JSONEncode, HttpServiceUI, data)
	if not ok then return false,"failed to encode config" end
	writefile(Emerald.ConfigFolder.."/"..name..".json", encoded)
	return true
end
function Emerald:GetConfigs()
	local names = {}
	if not FilesSupported() or not isfolder(Emerald.ConfigFolder) then return names end
	local files = listfiles(Emerald.ConfigFolder)
	for index = 1, #files do
		local name = string.match(files[index], "([^/\\]+)%.json$")
		if name then table.insert(names, name) end
	end
	return names
end
function Emerald:LoadConfig(name)
	if not FilesSupported() then return false,"file functions not supported" end
	local path = Emerald.ConfigFolder.."/"..tostring(name)..".json"
	if not isfile(path) then return false,"config does not exist" end
	local ok, data = pcall(function() return HttpServiceUI:JSONDecode(readfile(path)) end)
	if not ok or type(data)~="table" then return false,"failed to decode config" end
	for flag, encoded in pairs(data) do
		local element = Emerald.Elements[flag]
		local value = DecodeValue(encoded)
		if element and element.Set then pcall(function() element:Set(value) end) end
	end
	return true
end
function Emerald:DeleteConfig(name)
	if not FilesSupported() or type(delfile)~="function" then return false end
	local path = Emerald.ConfigFolder.."/"..tostring(name)..".json"
	if isfile(path) then delfile(path); return true end
	return false
end

local function CreateScreenGui()
	local gui = Create("ScreenGui", { Name="EmeraldGAG2", IgnoreGuiInset=true, ResetOnSpawn=false, ZIndexBehavior=Enum.ZIndexBehavior.Sibling, DisplayOrder=999 })
	if syn and syn.protect_gui then pcall(syn.protect_gui, gui) end
	local parented = pcall(function() gui.Parent = (gethui and gethui()) or CoreGuiUI end)
	if not parented then gui.Parent = LocalPlayerUI:WaitForChild("PlayerGui") end
	return gui
end

function Emerald:CreateWindow(cfg)
	cfg = cfg or {}
	local Window = { Tabs={}, CurrentTab=nil, Visible=true }
	local toggleKey     = cfg.ToggleKeybind or Enum.KeyCode.RightShift
	local gamepadToggle = cfg.GamepadToggleKeybind or Enum.KeyCode.ButtonSelect
	local winSize       = cfg.Size or UDim2.fromOffset(760, 540)
	local Connections = {}
	local function TrackConnection(connection) table.insert(Connections, connection); return connection end
	local AccentTargets = {}
	local AccentRefreshers = {}
	local function RegisterAccent(inst, prop) table.insert(AccentTargets, { inst=inst, prop=prop }) end
	local gui = CreateScreenGui()
	Window.Gui = gui
	local root = Create("Frame", {
		Name="Window", AnchorPoint=Vector2.new(0.5,0.5), BackgroundColor3=Theme.Window,
		BorderSizePixel=0, Position=UDim2.new(0.5,0,0.5,0), Size=winSize, Parent=gui,
	}, { Corner(10), Stroke(Theme.Stroke,1) })
	Window.Root = root
	local header = Create("Frame", {
		BackgroundColor3=Theme.CardHeader, BorderSizePixel=0, Size=UDim2.new(1,0,0,HeaderHeight), Parent=root,
	}, { Corner(10), Stroke(Theme.Stroke,1) })
	Create("Frame", { BackgroundColor3=Theme.CardHeader, BorderSizePixel=0, Position=UDim2.new(0,0,0.5,0), Size=UDim2.new(1,0,0.5,0), Parent=header })
	local logoHolder = Create("Frame", { AnchorPoint=Vector2.new(0,0.5), BackgroundTransparency=1, Position=UDim2.new(0,16,0.5,0), Size=UDim2.fromOffset(22,22), Parent=header })
	MakeLeafMark(logoHolder, 22)
	local titleLabel = Create("TextLabel", {
		AnchorPoint=Vector2.new(0,0.5), BackgroundTransparency=1, Font=FontBold,
		Position=UDim2.new(0,52,0.5,0), Size=UDim2.new(0,200,0,18),
		Text=cfg.Title or "Emerald GAG2", TextColor3=Theme.Text, TextSize=14,
		TextXAlignment=Enum.TextXAlignment.Left, Parent=header,
	})
	local versionLabel = Create("TextLabel", {
		AnchorPoint=Vector2.new(0,0.5), BackgroundTransparency=1, Font=FontBold,
		Position=UDim2.new(0,52,0.5,2), Size=UDim2.new(0,60,0,12),
		Text=cfg.Version or "", TextColor3=Theme.Accent, TextSize=10,
		TextXAlignment=Enum.TextXAlignment.Left, Parent=header,
	})
	RegisterAccent(versionLabel, "TextColor3")
	local function LayoutVersion()
		local bounds = titleLabel.TextBounds
		versionLabel.Position = UDim2.new(0, 52+bounds.X+8, 0, 1)
	end
	titleLabel:GetPropertyChangedSignal("TextBounds"):Connect(LayoutVersion)
	versionLabel.Text = cfg.Version or ""
	local dateLabel = Create("TextLabel", {
		AnchorPoint=Vector2.new(1,0.5), BackgroundTransparency=1, Font=FontMain,
		Position=UDim2.new(1,-16,0.5,0), Size=UDim2.new(0,160,0,14),
		Text=DateText(), TextColor3=Theme.Accent, TextSize=11,
		TextXAlignment=Enum.TextXAlignment.Right, Parent=header,
	})
	RegisterAccent(dateLabel, "TextColor3")
	function Window:SetTitle(text) titleLabel.Text = text or "" end
	function Window:SetVersion(text) versionLabel.Text = text or "" end
	function Window:SetSubTitle(text) dateLabel.Text = text or DateText() end
	function Window:SetLogo(icon)
		if icon then
			logoHolder:ClearAllChildren()
			Create("ImageLabel", { AnchorPoint=Vector2.new(0.5,0.5), BackgroundTransparency=1, Image=ResolveIcon(icon), Position=UDim2.new(0.5,0,0.5,0), Size=UDim2.fromOffset(22,22), Parent=logoHolder })
		end
	end
	local sidebar = Create("Frame", {
		BackgroundTransparency=1, BorderSizePixel=0,
		Position=UDim2.new(0,0,0,HeaderHeight), Size=UDim2.new(0,SidebarWidth,1,-HeaderHeight), Parent=root,
	})
	local sidebarList = Create("ScrollingFrame", {
		Active=true, AutomaticCanvasSize=Enum.AutomaticSize.Y, BackgroundTransparency=1,
		BorderSizePixel=0, CanvasSize=UDim2.new(0,0,0,0), ScrollBarImageColor3=Theme.Accent,
		ScrollBarThickness=0, Size=UDim2.new(1,0,1,0), Parent=sidebar,
	}, {
		Create("UIListLayout", { FillDirection=Enum.FillDirection.Vertical, SortOrder=Enum.SortOrder.LayoutOrder, Padding=UDim.new(0,2) }),
		Padding(0,4,4,8,8),
	})
	local divider = Create("Frame", {
		BackgroundColor3=Theme.Divider, BorderSizePixel=0,
		Position=UDim2.new(0,SidebarWidth,0,HeaderHeight), Size=UDim2.new(0,1,1,-HeaderHeight), Parent=root,
	})
	local content = Create("Frame", {
		BackgroundTransparency=1, BorderSizePixel=0,
		Position=UDim2.new(0,SidebarWidth+1,0,HeaderHeight), Size=UDim2.new(1,-SidebarWidth-1,1,-HeaderHeight), Parent=root,
	})
	local popupLayer = Create("Frame", {
		BackgroundTransparency=1, BorderSizePixel=0, Size=UDim2.new(1,0,1,0), ZIndex=100, Parent=root,
	})
	local popupBackdrop = Create("TextButton", {
		AutoButtonColor=false, BackgroundTransparency=1, BorderSizePixel=0,
		Size=UDim2.new(1,0,1,0), Text="", ZIndex=100, Parent=popupLayer,
	})
	local currentPopup = nil
	local function ClosePopup()
		if currentPopup then
			Tween(currentPopup, { BackgroundTransparency=1, Size=UDim2.new(0,currentPopup.Size.X.Offset,0,0) }, 0.12)
			task.delay(0.13, function() if currentPopup then currentPopup:Destroy(); currentPopup=nil end end)
		end
		popupBackdrop.Visible = false
	end
	local function OpenPopup(anchor, width, height, onClosed)
		ClosePopup()
		local ap = anchor.AbsolutePosition; local rp = root.AbsolutePosition
		local lx = ap.X - rp.X; local ly = ap.Y - rp.Y + anchor.AbsoluteSize.Y + 4
		local popup = Create("Frame", {
			BackgroundColor3=Theme.Popup, BorderSizePixel=0, ClipsDescendants=true,
			Position=UDim2.new(0,lx,0,ly), Size=UDim2.new(0,width,0,0), ZIndex=101, Parent=popupLayer,
		}, { Corner(6), Stroke(Theme.Stroke,1) })
		Tween(popup, { Size=UDim2.new(0,width,0,height) }, 0.14)
		currentPopup = popup
		popupBackdrop.Visible = true
		return popup
	end
	popupBackdrop.MouseButton1Click:Connect(ClosePopup)
	local dragging, di, dp = false, nil, nil
	header.InputBegan:Connect(function(input)
		if input.UserInputType==Enum.UserInputType.MouseButton1 or input.UserInputType==Enum.UserInputType.Touch then
			dragging=true; di=input.Position; dp=root.Position
		end
	end)
	TrackConnection(UserInputServiceUI.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType==Enum.UserInputType.MouseMovement or input.UserInputType==Enum.UserInputType.Touch) then
			local d = input.Position - di
			root.Position = UDim2.new(dp.X.Scale,dp.X.Offset+d.X, dp.Y.Scale,dp.Y.Offset+d.Y)
		end
	end))
	TrackConnection(UserInputServiceUI.InputEnded:Connect(function(input)
		if input.UserInputType==Enum.UserInputType.MouseButton1 or input.UserInputType==Enum.UserInputType.Touch then dragging=false end
	end))
	function Window:SetVisible(visible)
		Window.Visible = visible
		if visible then
			root.Visible = true
			Tween(root, { Position=UDim2.new(0.5,0,0.5,0) }, 0.22, Enum.EasingStyle.Back)
		else
			local t = Tween(root, { Position=UDim2.new(0.5,0,0.6,0) }, 0.18)
			t.Completed:Once(function() if not Window.Visible then root.Visible=false end end)
		end
	end
	function Window:Toggle() Window:SetVisible(not Window.Visible) end
	function Window:SetToggleKey(key) toggleKey = key end
	function Window:SetGamepadToggleKey(key) gamepadToggle = key end
	TrackConnection(UserInputServiceUI.InputBegan:Connect(function(input, gpe)
		if gpe then return end
		if input.UserInputType==Enum.UserInputType.Keyboard and input.KeyCode==toggleKey then Window:Toggle()
		elseif IsGamepadButton(input) and input.KeyCode==gamepadToggle then Window:Toggle() end
	end))

	local allTabs = {}
	local function SelectTab(tab)
		if Window.CurrentTab == tab then return end
		Window.CurrentTab = tab
		for i = 1, #allTabs do
			local t = allTabs[i]; local selected = (t==tab)
			Tween(t.SideIcon, { ImageColor3=selected and Theme.Accent or Theme.TextFaint }, 0.15)
			Tween(t.SideLabel, { TextColor3=selected and Theme.Accent or Theme.TextFaint }, 0.15)
			Tween(t.SideBar, { BackgroundTransparency=selected and 0 or 1 }, 0.15)
			t.Frame.Visible = selected
		end
		ClosePopup()
	end

	local function SetFlag(flag, value) if flag then Emerald.Flags[flag]=value end end
	local function RegisterElement(flag, api) if flag then Emerald.Elements[flag]=api end end

	local function BuildCheckbox(parent, state)
		local box = Create("TextButton", {
			AutoButtonColor=false, BackgroundColor3=state and Theme.Accent or Theme.TrackOff,
			BorderSizePixel=0, Size=UDim2.fromScale(1,1), Text="", Parent=parent,
		}, { Corner(4), Stroke(state and Theme.Accent or Theme.Stroke, 1) })
		local checkImg = Create("ImageLabel", {
			AnchorPoint=Vector2.new(0.5,0.5), BackgroundTransparency=1, Image=CheckIcon,
			ImageColor3=Color3.new(1,1,1), ImageTransparency=state and 0 or 1,
			Position=UDim2.new(0.5,0,0.5,0), Size=UDim2.fromOffset(10,10), Parent=box,
		})
		local function render(v)
			Tween(box, { BackgroundColor3=v and Theme.Accent or Theme.TrackOff }, 0.15)
			local s = box:FindFirstChildOfClass("UIStroke"); if s then Tween(s, { Color=v and Theme.Accent or Theme.Stroke }, 0.15) end
			Tween(checkImg, { ImageTransparency=v and 0 or 1 }, 0.1)
		end
		table.insert(AccentRefreshers, function()
			if box:FindFirstChildOfClass("UIStroke") then
				local v = checkImg.ImageTransparency == 0
				box:FindFirstChildOfClass("UIStroke").Color = v and Theme.Accent or Theme.Stroke
				if v then box.BackgroundColor3 = Theme.Accent end
			end
		end)
		return box, render
	end

	local function BuildColorpicker(cfg3, parent, order)
		cfg3 = cfg3 or {}
		local state = cfg3.Default or Color3.new(1,1,1)
		local swatch = Create("TextButton", {
			AutoButtonColor=false, BackgroundColor3=state, BorderSizePixel=0,
			LayoutOrder=order or 1, Size=UDim2.fromOffset(16,16), Text="", Parent=parent,
		}, { Corner(4), Stroke(Theme.Stroke,1) })
		RegisterAccent(swatch:FindFirstChildOfClass("UIStroke"), "Color")
		local api = { Value=state }
		function api:Set(color)
			state=color; api.Value=color; swatch.BackgroundColor3=color
			SetFlag(cfg3.Flag, color)
			if cfg3.Callback then task.spawn(cfg3.Callback, color) end
		end
		swatch.MouseButton1Click:Connect(function()
			local ph, ps, pv = Color3.toHSV(state)
			local ph2, ps2, pv2 = ph, ps, pv
			local pw, ph3 = 220, 260
			local popup = OpenPopup(swatch, pw, ph3)
			local sv = Create("Frame", { BackgroundColor3=Color3.fromHSV(ph2,1,1), BorderSizePixel=0, Position=UDim2.new(0,8,0,8), Size=UDim2.new(1,-16,0,130), ZIndex=102, Parent=popup }, { Corner(6) })
			Create("Frame", { BackgroundColor3=Color3.new(1,1,1), BorderSizePixel=0, Size=UDim2.fromScale(1,1), ZIndex=103, Parent=sv }, { Corner(6), Create("UIGradient", { Color=ColorSequence.new(Color3.new(1,1,1),Color3.new(1,1,1)), Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,0),NumberSequenceKeypoint.new(1,1)}) }) })
			Create("Frame", { BackgroundColor3=Color3.new(0,0,0), BorderSizePixel=0, Size=UDim2.fromScale(1,1), ZIndex=104, Parent=sv }, { Corner(6), Create("UIGradient", { Color=ColorSequence.new(Color3.new(0,0,0),Color3.new(0,0,0)), Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,1),NumberSequenceKeypoint.new(1,0)}), Rotation=90 }) })
			local svDot = Create("Frame", { AnchorPoint=Vector2.new(0.5,0.5), BackgroundColor3=Color3.new(1,1,1), BorderSizePixel=0, Position=UDim2.new(ps2,0,1-pv2,0), Size=UDim2.fromOffset(10,10), ZIndex=105, Parent=sv }, { RoundCorner(), Stroke(Color3.new(0,0,0),1.5) })
			local hueBar = Create("Frame", { BackgroundColor3=Color3.new(1,1,1), BorderSizePixel=0, Position=UDim2.new(0,8,0,148), Size=UDim2.new(1,-16,0,12), ZIndex=102, Parent=popup }, { Corner(6), Create("UIGradient", { Color=ColorSequence.new({ ColorSequenceKeypoint.new(0,Color3.fromHSV(0,1,1)), ColorSequenceKeypoint.new(0.17,Color3.fromHSV(0.17,1,1)), ColorSequenceKeypoint.new(0.33,Color3.fromHSV(0.33,1,1)), ColorSequenceKeypoint.new(0.5,Color3.fromHSV(0.5,1,1)), ColorSequenceKeypoint.new(0.67,Color3.fromHSV(0.67,1,1)), ColorSequenceKeypoint.new(0.83,Color3.fromHSV(0.83,1,1)), ColorSequenceKeypoint.new(1,Color3.fromHSV(1,1,1)) }) }) })
			local hueKnob = Create("Frame", { AnchorPoint=Vector2.new(0.5,0.5), BackgroundColor3=Color3.new(1,1,1), BorderSizePixel=0, Position=UDim2.new(ph2,0,0.5,0), Size=UDim2.fromOffset(8,18), ZIndex=103, Parent=hueBar }, { Corner(4), Stroke(Color3.new(0,0,0),1) })
			local previewRow = Create("Frame", { BackgroundTransparency=1, Position=UDim2.new(0,8,0,170), Size=UDim2.new(1,-16,0,30), ZIndex=102, Parent=popup })
			local previewSwatch = Create("Frame", { BackgroundColor3=state, BorderSizePixel=0, Size=UDim2.fromOffset(30,24), ZIndex=103, Parent=previewRow }, { Corner(5) })
			local applyBtn = Create("TextButton", { AnchorPoint=Vector2.new(1,0), AutoButtonColor=false, BackgroundColor3=Theme.Element, BorderSizePixel=0, Font=FontBold, Position=UDim2.new(1,0,0,0), Size=UDim2.new(1,-38,0,24), Text="Apply", TextColor3=Theme.Accent, TextSize=11, ZIndex=103, Parent=previewRow }, { Corner(5), Stroke(Theme.Stroke,1) })
			RegisterAccent(applyBtn:FindFirstChildOfClass("UIStroke"), "Color")
			local function updateColor()
				local col = Color3.fromHSV(ph2,ps2,pv2)
				previewSwatch.BackgroundColor3 = col
				sv.BackgroundColor3 = Color3.fromHSV(ph2,1,1)
				svDot.Position = UDim2.new(ps2,0,1-pv2,0)
				hueKnob.Position = UDim2.new(ph2,0,0.5,0)
			end
			updateColor()
			local svDrag, hueDrag = false, false
			sv.InputBegan:Connect(function(i) if i.UserInputType==Enum.UserInputType.MouseButton1 then svDrag=true end end)
			hueBar.InputBegan:Connect(function(i) if i.UserInputType==Enum.UserInputType.MouseButton1 then hueDrag=true end end)
			TrackConnection(UserInputServiceUI.InputChanged:Connect(function(i)
				if i.UserInputType~=Enum.UserInputType.MouseMovement then return end
				if svDrag then
					local ap=sv.AbsolutePosition; local sz=sv.AbsoluteSize
					ps2=math.clamp((i.Position.X-ap.X)/sz.X,0,1)
					pv2=math.clamp(1-(i.Position.Y-ap.Y)/sz.Y,0,1)
					updateColor()
				end
				if hueDrag then
					local ap=hueBar.AbsolutePosition; local sz=hueBar.AbsoluteSize.X
					ph2=math.clamp((i.Position.X-ap.X)/sz,0,0.9999)
					updateColor()
				end
			end))
			TrackConnection(UserInputServiceUI.InputEnded:Connect(function(i) if i.UserInputType==Enum.UserInputType.MouseButton1 then svDrag=false; hueDrag=false end end))
			applyBtn.MouseButton1Click:Connect(function() api:Set(Color3.fromHSV(ph2,ps2,pv2)); ClosePopup() end)
		end)
		SetFlag(cfg3.Flag, state); RegisterElement(cfg3.Flag, api)
		return api
	end

	local function BuildKeybind(cfg3, parent, order, onFire)
		cfg3 = cfg3 or {}
		local state = cfg3.Default
		local pill = Create("TextButton", {
			AutoButtonColor=false, BackgroundColor3=Theme.Element, BorderSizePixel=0,
			Font=FontBold, LayoutOrder=order or 2, Size=UDim2.fromOffset(32,16),
			Text=KeyName(state), TextColor3=Theme.TextDim, TextSize=9, ZIndex=2, Parent=parent,
		}, { Corner(4), Stroke(Theme.Stroke,1) })
		local listening = false
		local api = { Value=state }
		function api:Set(bind)
			state=bind; api.Value=bind; pill.Text=KeyName(bind)
			SetFlag(cfg3.Flag, bind)
			if cfg3.OnChanged then task.spawn(cfg3.OnChanged, bind) end
		end
		pill.MouseButton1Click:Connect(function()
			if listening then return end
			listening=true; pill.Text="..."; pill.TextColor3=Theme.Accent
			local conn; conn=UserInputServiceUI.InputBegan:Connect(function(input, gpe)
				if gpe then return end
				local bind
				if input.UserInputType==Enum.UserInputType.Keyboard and input.KeyCode~=Enum.KeyCode.Unknown then
					bind=input.KeyCode
				elseif input.UserInputType==Enum.UserInputType.MouseButton1 or input.UserInputType==Enum.UserInputType.MouseButton2 then
					bind=input.UserInputType
				elseif IsGamepadButton(input) then
					bind=input.KeyCode
				end
				if bind then
					api:Set(bind); pill.TextColor3=Theme.TextDim; listening=false; conn:Disconnect()
				end
			end)
		end)
		if onFire then
			TrackConnection(UserInputServiceUI.InputBegan:Connect(function(input, gpe)
				if gpe or not state then return end
				local match = (typeof(state)=="EnumItem" and state==input.KeyCode) or (state==input.UserInputType)
				if match then task.spawn(onFire, true) end
			end))
			TrackConnection(UserInputServiceUI.InputEnded:Connect(function(input)
				if not state then return end
				local match = (typeof(state)=="EnumItem" and state==input.KeyCode) or (state==input.UserInputType)
				if match then task.spawn(onFire, false) end
			end))
		end
		SetFlag(cfg3.Flag, state); RegisterElement(cfg3.Flag, api)
		return api
	end

	local function MakeSection(column, cfg3)
		cfg3 = cfg3 or {}
		local Section = {}
		local sectionFrame = Create("Frame", {
			AutomaticSize=Enum.AutomaticSize.Y, BackgroundColor3=Theme.Card,
			BorderSizePixel=0, LayoutOrder=cfg3.LayoutOrder or 0, Parent=column,
			Size=UDim2.new(1,0,0,0),
		}, { Corner(8), Stroke(Theme.Stroke,1) })
		local hasToggle = cfg3.Toggle ~= false and cfg3.Flag ~= nil
		local headerFrame = Create("Frame", {
			BackgroundColor3=Theme.CardHeader, BorderSizePixel=0,
			Size=UDim2.new(1,0,0,cfg3.Title and 32 or 0), Parent=sectionFrame,
		}, { Corner(8) })
		if cfg3.Title then
			Create("TextLabel", {
				BackgroundTransparency=1, Font=FontBold, Position=UDim2.new(0,12,0,0),
				Size=UDim2.new(1,-48,1,0), Text=cfg3.Title, TextColor3=Theme.Text,
				TextSize=11, TextXAlignment=Enum.TextXAlignment.Left, Parent=headerFrame,
			})
		end
		Create("Frame", { BackgroundColor3=Theme.CardHeader, BorderSizePixel=0, Position=UDim2.new(0,0,0.5,0), Size=UDim2.new(1,0,0.5,0), Parent=headerFrame })
		local body = Create("Frame", {
			AutomaticSize=Enum.AutomaticSize.Y, BackgroundTransparency=1, BorderSizePixel=0,
			Position=UDim2.new(0,0,0,cfg3.Title and 32 or 0), Size=UDim2.new(1,0,0,0), Parent=sectionFrame,
		}, {
			Create("UIListLayout", { FillDirection=Enum.FillDirection.Vertical, SortOrder=Enum.SortOrder.LayoutOrder, Padding=UDim.new(0,2) }),
			Padding(0,10,10,6,8),
		})
		if hasToggle then
			local togState = cfg3.Default == true
			local boxH = Create("Frame", { AnchorPoint=Vector2.new(1,0.5), BackgroundTransparency=1, Position=UDim2.new(1,-12,0.5,0), Size=UDim2.fromOffset(17,17), Parent=headerFrame })
			local _, render = BuildCheckbox(boxH, togState)
			local function flip()
				togState=not togState; render(togState)
				body.Visible=togState
				SetFlag(cfg3.Flag, togState)
				if cfg3.Callback then task.spawn(cfg3.Callback, togState) end
			end
			headerFrame.InputBegan:Connect(function(i) if i.UserInputType==Enum.UserInputType.MouseButton1 then flip() end end)
			body.Visible = togState
			SetFlag(cfg3.Flag, togState)
		end

		function Section:AddLabel(text)
			local label = Create("TextLabel", {
				AutomaticSize=Enum.AutomaticSize.Y, BackgroundTransparency=1, Font=FontMain,
				Size=UDim2.new(1,0,0,14), Text=text or "", TextColor3=Theme.TextDim,
				TextSize=11, TextWrapped=true, TextXAlignment=Enum.TextXAlignment.Left, Parent=body,
			})
			local api = { Frame=label }
			function api:Set(newText) label.Text = newText or "" end
			return api
		end

		function Section:AddButton(cfg3b)
			cfg3b = cfg3b or {}
			local btn = Create("TextButton", {
				AutoButtonColor=false, BackgroundColor3=Theme.Element, Font=FontBold,
				Size=UDim2.new(1,0,0,30), Text=cfg3b.Text or "Button",
				TextColor3=Theme.Text, TextSize=11, Parent=body,
			}, { Corner(5), Stroke(Theme.Stroke,1) })
			btn.MouseEnter:Connect(function() Tween(btn,{BackgroundColor3=Theme.Stroke},0.12) end)
			btn.MouseLeave:Connect(function() Tween(btn,{BackgroundColor3=Theme.Element},0.12) end)
			btn.MouseButton1Click:Connect(function() if cfg3b.Callback then task.spawn(cfg3b.Callback) end end)
			return btn
		end

		function Section:AddToggle(cfg3b)
			cfg3b = cfg3b or {}
			local state = cfg3b.Default == true
			local row = Create("TextButton", { AutoButtonColor=false, BackgroundTransparency=1, Size=UDim2.new(1,0,0,20), Text="", Parent=body })
			local boxHolder = Create("Frame", { AnchorPoint=Vector2.new(0,0.5), BackgroundTransparency=1, Position=UDim2.new(0,0,0.5,0), Size=UDim2.fromOffset(17,17), Parent=row })
			local box, render = BuildCheckbox(boxHolder, state)
			local label = Create("TextLabel", {
				BackgroundTransparency=1, Font=FontBold, Position=UDim2.new(0,27,0,0),
				Size=UDim2.new(1,-90,1,0), Text=cfg3b.Text or "Toggle",
				TextColor3=state and Theme.Text or Theme.TextDim, TextSize=11,
				TextXAlignment=Enum.TextXAlignment.Left, Parent=row,
			})
			local tray = Create("Frame", { AnchorPoint=Vector2.new(1,0.5), BackgroundTransparency=1, Position=UDim2.new(1,0,0.5,0), Size=UDim2.new(0,60,1,0), Parent=row }, {
				Create("UIListLayout", { FillDirection=Enum.FillDirection.Horizontal, HorizontalAlignment=Enum.HorizontalAlignment.Right, VerticalAlignment=Enum.VerticalAlignment.Center, SortOrder=Enum.SortOrder.LayoutOrder, Padding=UDim.new(0,8) }),
			})
			local api = { Value=state }
			local function Render()
				render(state)
				Tween(label,{TextColor3=state and Theme.Text or Theme.TextDim},0.15)
			end
			function api:Set(value)
				state=value==true; api.Value=state; Render()
				SetFlag(cfg3b.Flag, state)
				if cfg3b.Callback then task.spawn(cfg3b.Callback, state) end
			end
			local function Flip() api:Set(not state) end
			row.MouseButton1Click:Connect(Flip); box.MouseButton1Click:Connect(Flip)
			table.insert(AccentRefreshers, Render)
			function api:AddKeybind(cfg4)
				BuildKeybind(cfg4, tray, 2, function(pressed)
					if cfg4 and cfg4.Mode=="Hold" then api:Set(pressed)
					elseif pressed then api:Set(not api.Value) end
				end)
				return api
			end
			SetFlag(cfg3b.Flag, state); RegisterElement(cfg3b.Flag, api)
			return api
		end

		function Section:AddSlider(cfg3b)
			cfg3b = cfg3b or {}
			local mn = cfg3b.Min or 0; local mx2 = cfg3b.Max or 100
			local decimals = cfg3b.Decimals or 0; local suffix = cfg3b.Suffix or ""
			local state = math.clamp(cfg3b.Default or mn, mn, mx2)
			local holder = Create("Frame", { BackgroundTransparency=1, Size=UDim2.new(1,0,0,34), Parent=body })
			Create("TextLabel", { BackgroundTransparency=1, Font=FontMain, Size=UDim2.new(1,-70,0,14), Text=cfg3b.Text or "Slider", TextColor3=Theme.TextDim, TextSize=11, TextXAlignment=Enum.TextXAlignment.Left, Parent=holder })
			local valueLabel = Create("TextLabel", { AnchorPoint=Vector2.new(1,0), BackgroundTransparency=1, Font=FontBold, Position=UDim2.new(1,0,0,0), Size=UDim2.new(0,90,0,14), Text="", TextColor3=Theme.Text, TextSize=11, TextXAlignment=Enum.TextXAlignment.Right, Parent=holder })
			local track = Create("TextButton", { AnchorPoint=Vector2.new(0,1), AutoButtonColor=false, BackgroundTransparency=1, Position=UDim2.new(0,0,1,0), Size=UDim2.new(1,0,0,16), Text="", Parent=holder })
			local bar = Create("Frame", { AnchorPoint=Vector2.new(0,0.5), BackgroundColor3=Theme.TrackOff, BorderSizePixel=0, Position=UDim2.new(0,0,0.5,0), Size=UDim2.new(1,0,0,5), Parent=track }, { RoundCorner() })
			local fill = Create("Frame", { BackgroundColor3=Theme.Accent, BorderSizePixel=0, Size=UDim2.new(0,0,1,0), Parent=bar }, { RoundCorner() })
			Create("UIGradient", { Color=ColorSequence.new(Theme.AccentDark, Theme.Accent), Parent=fill })
			local knob = Create("Frame", { AnchorPoint=Vector2.new(0.5,0.5), BackgroundColor3=Theme.Knob, Position=UDim2.new(0,0,0.5,0), Size=UDim2.fromOffset(12,12), ZIndex=2, Parent=track }, { RoundCorner() })
			local api = { Value=state }
			local function FormatValue(v) if cfg3b.Format then return "( "..cfg3b.Format(v).." )" end return "( "..tostring(v)..suffix.." )" end
			local function Render(instant)
				local alpha = (mx2>mn) and ((state-mn)/(mx2-mn)) or 0
				valueLabel.Text = FormatValue(state)
				if instant then fill.Size=UDim2.new(alpha,0,1,0); knob.Position=UDim2.new(alpha,0,0.5,0)
				else Tween(fill,{Size=UDim2.new(alpha,0,1,0)},0.12); Tween(knob,{Position=UDim2.new(alpha,0,0.5,0)},0.12) end
			end
			function api:Set(value, instant)
				state=math.clamp(Round(value,decimals),mn,mx2); api.Value=state; Render(instant)
				SetFlag(cfg3b.Flag, state)
				if cfg3b.Callback then task.spawn(cfg3b.Callback, state) end
			end
			local dragging2 = false
			local function UpdateFromInput(inputPos)
				local alpha2 = math.clamp((inputPos.X-bar.AbsolutePosition.X)/math.max(1,bar.AbsoluteSize.X),0,1)
				api:Set(mn+(mx2-mn)*alpha2, true)
			end
			track.InputBegan:Connect(function(input) if input.UserInputType==Enum.UserInputType.MouseButton1 or input.UserInputType==Enum.UserInputType.Touch then dragging2=true; UpdateFromInput(input.Position) end end)
			TrackConnection(UserInputServiceUI.InputChanged:Connect(function(input) if dragging2 and (input.UserInputType==Enum.UserInputType.MouseMovement or input.UserInputType==Enum.UserInputType.Touch) then UpdateFromInput(input.Position) end end))
			TrackConnection(UserInputServiceUI.InputEnded:Connect(function(input) if input.UserInputType==Enum.UserInputType.MouseButton1 or input.UserInputType==Enum.UserInputType.Touch then dragging2=false end end))
			api:Set(state, true); RegisterElement(cfg3b.Flag, api)
			return api
		end

		function Section:AddDropdown(cfg3b)
			cfg3b = cfg3b or {}
			local options = cfg3b.Options or {}
			local multi = cfg3b.Multi == true
			local holder = Create("Frame", { BackgroundTransparency=1, Size=UDim2.new(1,0,0,cfg3b.Label and 52 or 32), Parent=body })
			if cfg3b.Label then Create("TextLabel", { BackgroundTransparency=1, Font=FontMain, Size=UDim2.new(1,0,0,14), Text=cfg3b.Label, TextColor3=Theme.TextDim, TextSize=11, TextXAlignment=Enum.TextXAlignment.Left, Parent=holder }) end
			local box = Create("TextButton", { AnchorPoint=Vector2.new(0,1), AutoButtonColor=false, BackgroundColor3=Theme.Element, Position=UDim2.new(0,0,1,0), Size=UDim2.new(1,0,0,30), Text="", Parent=holder }, { Corner(5) })
			local boxStroke = Stroke(Theme.Stroke,1); boxStroke.Parent=box
			local valueLabel = Create("TextLabel", { BackgroundTransparency=1, Font=FontMain, Position=UDim2.new(0,10,0,0), Size=UDim2.new(1,-36,1,0), Text="", TextColor3=Theme.Text, TextSize=11, TextTruncate=Enum.TextTruncate.AtEnd, TextXAlignment=Enum.TextXAlignment.Left, Parent=box })
			Create("ImageLabel", { AnchorPoint=Vector2.new(1,0.5), BackgroundTransparency=1, Image=ArrowDownIcon, ImageColor3=Theme.TextDim, Position=UDim2.new(1,-10,0.5,0), Size=UDim2.fromOffset(12,12), Parent=box })
			local api = {}
			if multi then api.Value={}; local defaults=cfg3b.Default or {}; for i=1,#defaults do api.Value[defaults[i]]=true end
			else api.Value=cfg3b.Default end
			local function DisplayText()
				if multi then local picked={} for i=1,#options do if api.Value[options[i]] then table.insert(picked,options[i]) end end return (#picked>0) and table.concat(picked,", ") or (cfg3b.Placeholder or "None") end
				return api.Value or cfg3b.Placeholder or "Select"
			end
			local function Render() valueLabel.Text=DisplayText(); valueLabel.TextColor3=(multi or api.Value) and Theme.Text or Theme.TextDim end
			Render()
			function api:Set(value)
				if multi and type(value)=="table" then if value[1]~=nil then api.Value={} for i=1,#value do api.Value[value[i]]=true end else api.Value=value end
				else api.Value=value end
				Render(); SetFlag(cfg3b.Flag, api.Value)
				if cfg3b.Callback then task.spawn(cfg3b.Callback, api.Value) end
			end
			function api:SetOptions(newOptions) options=newOptions or {} end
			box.MouseEnter:Connect(function() Tween(boxStroke,{Color=Theme.Accent},0.12) end)
			box.MouseLeave:Connect(function() Tween(boxStroke,{Color=Theme.Stroke},0.12) end)
			box.MouseButton1Click:Connect(function()
				if cfg3b.GetOptions then options=cfg3b.GetOptions() or {} end
				local itemHeight=26; local height=math.clamp(#options*itemHeight+12,38,178)
				local popup=OpenPopup(box, box.AbsoluteSize.X, height)
				local scroll=Create("ScrollingFrame", { Active=true, BackgroundTransparency=1, BorderSizePixel=0, CanvasSize=UDim2.new(0,0,0,#options*itemHeight), Position=UDim2.new(0,6,0,6), ScrollBarImageColor3=Theme.Accent, ScrollBarThickness=3, Size=UDim2.new(1,-12,1,-12), ZIndex=102, Parent=popup }, { Create("UIListLayout",{FillDirection=Enum.FillDirection.Vertical,SortOrder=Enum.SortOrder.LayoutOrder}) })
				for i=1,#options do
					local opt=options[i]; local isPicked=multi and api.Value[opt] or (api.Value==opt)
					local item=Create("TextButton",{AutoButtonColor=false,BackgroundTransparency=1,Size=UDim2.new(1,0,0,itemHeight),Text="",ZIndex=103,Parent=scroll})
					local itemLabel=Create("TextLabel",{BackgroundTransparency=1,Font=FontMain,Position=UDim2.new(0,8,0,0),Size=UDim2.new(1,-16,1,0),Text=opt,TextColor3=isPicked and Theme.Accent or Theme.TextDim,TextSize=11,TextXAlignment=Enum.TextXAlignment.Left,ZIndex=103,Parent=item})
					item.MouseEnter:Connect(function() if itemLabel.TextColor3~=Theme.Accent then Tween(itemLabel,{TextColor3=Theme.Text},0.1) end end)
					item.MouseLeave:Connect(function() local picked2=multi and api.Value[opt] or (api.Value==opt); Tween(itemLabel,{TextColor3=picked2 and Theme.Accent or Theme.TextDim},0.1) end)
					item.MouseButton1Click:Connect(function()
						if multi then api.Value[opt]=not api.Value[opt] or nil; itemLabel.TextColor3=api.Value[opt] and Theme.Accent or Theme.TextDim; api:Set(api.Value)
						else api:Set(opt); ClosePopup() end
					end)
				end
			end)
			SetFlag(cfg3b.Flag, api.Value); RegisterElement(cfg3b.Flag, api)
			return api
		end

		function Section:AddTextbox(cfg3b)
			cfg3b = cfg3b or {}
			local holder = Create("Frame", { BackgroundTransparency=1, Size=UDim2.new(1,0,0,cfg3b.Text and 52 or 32), Parent=body })
			if cfg3b.Text then Create("TextLabel",{BackgroundTransparency=1,Font=FontMain,Size=UDim2.new(1,0,0,14),Text=cfg3b.Text,TextColor3=Theme.TextDim,TextSize=11,TextXAlignment=Enum.TextXAlignment.Left,Parent=holder}) end
			local box2=Create("TextButton",{AnchorPoint=Vector2.new(0,1),AutoButtonColor=false,BackgroundColor3=Theme.Element,Position=UDim2.new(0,0,1,0),Size=UDim2.new(1,0,0,30),Text="",Parent=holder},{Corner(5),Stroke(Theme.Stroke,1)})
			local tb=Create("TextBox",{BackgroundTransparency=1,ClearTextOnFocus=false,Font=FontMain,Position=UDim2.new(0,10,0,0),Size=UDim2.new(1,-20,1,0),Text=cfg3b.Default or "",PlaceholderText=cfg3b.Placeholder or "",PlaceholderColor3=Theme.TextFaint,TextColor3=Theme.Text,TextSize=11,TextXAlignment=Enum.TextXAlignment.Left,TextTruncate=Enum.TextTruncate.AtEnd,Parent=box2})
			local api={Value=tb.Text}
			tb:GetPropertyChangedSignal("Text"):Connect(function() api.Value=tb.Text; SetFlag(cfg3b.Flag,tb.Text); if cfg3b.Callback then task.spawn(cfg3b.Callback,tb.Text) end end)
			function api:Set(value) tb.Text=value or ""; api.Value=tb.Text end
			SetFlag(cfg3b.Flag,tb.Text); RegisterElement(cfg3b.Flag,api)
			return api
		end

		function Section:AddKeybind(cfg3b)
			cfg3b = cfg3b or {}
			local holder=Create("Frame",{BackgroundTransparency=1,Size=UDim2.new(1,0,0,20),Parent=body})
			Create("TextLabel",{BackgroundTransparency=1,Font=FontMain,Position=UDim2.new(0,0,0,0),Size=UDim2.new(1,-40,1,0),Text=cfg3b.Text or "Keybind",TextColor3=Theme.TextDim,TextSize=11,TextXAlignment=Enum.TextXAlignment.Left,Parent=holder})
			local pillParent=Create("Frame",{AnchorPoint=Vector2.new(1,0.5),BackgroundTransparency=1,Position=UDim2.new(1,0,0.5,0),Size=UDim2.fromOffset(36,16),Parent=holder})
			return BuildKeybind(cfg3b, pillParent, 1, cfg3b.OnFire)
		end

		function Section:AddColorpicker(cfg3b)
			cfg3b = cfg3b or {}
			local holder=Create("Frame",{BackgroundTransparency=1,Size=UDim2.new(1,0,0,20),Parent=body})
			Create("TextLabel",{BackgroundTransparency=1,Font=FontMain,Position=UDim2.new(0,0,0,0),Size=UDim2.new(1,-28,1,0),Text=cfg3b.Text or "Color",TextColor3=Theme.TextDim,TextSize=11,TextXAlignment=Enum.TextXAlignment.Left,Parent=holder})
			local swatchParent=Create("Frame",{AnchorPoint=Vector2.new(1,0.5),BackgroundTransparency=1,Position=UDim2.new(1,0,0.5,0),Size=UDim2.fromOffset(20,20),Parent=holder})
			return BuildColorpicker(cfg3b, swatchParent, 1)
		end

		return Section
	end

	function Window:AddTab(cfg2)
		cfg2 = cfg2 or {}
		local Tab = { Name=cfg2.Name or "Tab", Pages={}, CurrentPage=nil }
		local sideBtn=Create("TextButton",{AutoButtonColor=false,BackgroundTransparency=1,Size=UDim2.new(1,0,0,54),Text="",Parent=sidebarList})
		local sideIcon=Create("ImageLabel",{AnchorPoint=Vector2.new(0.5,0),BackgroundTransparency=1,Image=ResolveIcon(cfg2.Icon) or GearIcon,ImageColor3=Theme.TextFaint,Position=UDim2.new(0.5,0,0,8),Size=UDim2.fromOffset(18,18),Parent=sideBtn})
		local sideLabel=Create("TextLabel",{AnchorPoint=Vector2.new(0.5,0),BackgroundTransparency=1,Font=FontBold,Position=UDim2.new(0.5,0,0,30),Size=UDim2.new(1,-4,0,12),Text=Tab.Name,TextColor3=Theme.TextFaint,TextSize=10,Parent=sideBtn})
		local sideBar=Create("Frame",{AnchorPoint=Vector2.new(0.5,1),BackgroundColor3=Theme.Accent,BackgroundTransparency=1,BorderSizePixel=0,Position=UDim2.new(0.5,0,1,-2),Size=UDim2.fromOffset(22,2),Parent=sideBtn},{RoundCorner()})
		RegisterAccent(sideBar,"BackgroundColor3")
		local frame=Create("Frame",{Name=Tab.Name,BackgroundTransparency=1,Size=UDim2.new(1,0,1,0),Visible=false,Parent=content})
		local tabBar=Create("Frame",{Name="TabBar",BackgroundTransparency=1,Size=UDim2.new(1,0,0,TabBarHeight),Parent=frame},{Padding(0,18,18,0,0),Create("UIListLayout",{FillDirection=Enum.FillDirection.Horizontal,VerticalAlignment=Enum.VerticalAlignment.Center,SortOrder=Enum.SortOrder.LayoutOrder,Padding=UDim.new(0,22)})})
		local pageHolder=Create("Frame",{Name="Pages",BackgroundTransparency=1,Position=UDim2.new(0,0,0,TabBarHeight),Size=UDim2.new(1,0,1,-TabBarHeight),Parent=frame})
		Tab.Frame=frame; Tab.SideIcon=sideIcon; Tab.SideLabel=sideLabel; Tab.SideBar=sideBar
		local function SelectPage(page)
			if Tab.CurrentPage==page then return end
			Tab.CurrentPage=page
			for i=1,#Tab.Pages do
				local p=Tab.Pages[i]; local selected=(p==page)
				if selected then p.Frame.Visible=true; p.Frame.Position=UDim2.new(0,0,0,12); Tween(p.Frame,{Position=UDim2.new(0,0,0,0)},0.25,Enum.EasingStyle.Quint)
				else p.Frame.Visible=false end
				Tween(p.TabLabel,{TextColor3=selected and Theme.Text or Theme.TextFaint},0.15)
				Tween(p.TabLine,{BackgroundTransparency=selected and 0 or 1},0.15)
			end
			ClosePopup()
		end
		Tab.SelectPage=SelectPage
		function Tab:AddPage(name)
			local Page={Name=name or "Page"}
			local tabBtn=Create("TextButton",{AutoButtonColor=false,BackgroundTransparency=1,AutomaticSize=Enum.AutomaticSize.X,Size=UDim2.new(0,0,1,0),Text="",Parent=tabBar})
			local tabLabel=Create("TextLabel",{BackgroundTransparency=1,Font=FontBold,AutomaticSize=Enum.AutomaticSize.X,Size=UDim2.new(0,0,1,0),Text=Page.Name,TextColor3=Theme.TextFaint,TextSize=12,Parent=tabBtn})
			local tabLine=Create("Frame",{AnchorPoint=Vector2.new(0.5,1),BackgroundColor3=Theme.Accent,BackgroundTransparency=1,BorderSizePixel=0,Position=UDim2.new(0.5,0,1,-6),Size=UDim2.new(0.6,0,0,2),Parent=tabBtn},{RoundCorner()})
			RegisterAccent(tabLine,"BackgroundColor3")
			local pageFrame=Create("ScrollingFrame",{Active=true,AutomaticCanvasSize=Enum.AutomaticSize.Y,BackgroundTransparency=1,BorderSizePixel=0,CanvasSize=UDim2.new(0,0,0,0),ScrollBarImageColor3=Theme.Accent,ScrollBarThickness=5,Size=UDim2.new(1,0,1,0),Visible=false,Parent=pageHolder})
			local leftColumn=Create("Frame",{BackgroundTransparency=1,Position=UDim2.new(0,18,0,0),Size=UDim2.new(0.5,-26,0,0),AutomaticSize=Enum.AutomaticSize.Y,Parent=pageFrame},{Create("UIListLayout",{FillDirection=Enum.FillDirection.Vertical,SortOrder=Enum.SortOrder.LayoutOrder,Padding=UDim.new(0,14)}),Padding(0,0,0,2,18)})
			local rightColumn=Create("Frame",{AnchorPoint=Vector2.new(1,0),BackgroundTransparency=1,Position=UDim2.new(1,-18,0,0),Size=UDim2.new(0.5,-26,0,0),AutomaticSize=Enum.AutomaticSize.Y,Parent=pageFrame},{Create("UIListLayout",{FillDirection=Enum.FillDirection.Vertical,SortOrder=Enum.SortOrder.LayoutOrder,Padding=UDim.new(0,14)}),Padding(0,0,0,2,18)})
			Page.Frame=pageFrame; Page.TabLabel=tabLabel; Page.TabLine=tabLine
			function Page:AddSection(cfg3)
				cfg3=cfg3 or {}
				local column=(cfg3.Side=="Right") and rightColumn or leftColumn
				return MakeSection(column, cfg3)
			end
			tabBtn.MouseButton1Click:Connect(function() SelectPage(Page) end)
			tabBtn.MouseEnter:Connect(function() if Tab.CurrentPage~=Page then Tween(tabLabel,{TextColor3=Theme.TextDim},0.12) end end)
			tabBtn.MouseLeave:Connect(function() if Tab.CurrentPage~=Page then Tween(tabLabel,{TextColor3=Theme.TextFaint},0.12) end end)
			table.insert(Tab.Pages,Page)
			if #Tab.Pages==1 then SelectPage(Page) end
			return Page
		end
		sideBtn.MouseButton1Click:Connect(function() SelectTab(Tab) end)
		sideBtn.MouseEnter:Connect(function() if Window.CurrentTab~=Tab then Tween(sideIcon,{ImageColor3=Theme.TextDim},0.12); Tween(sideLabel,{TextColor3=Theme.TextDim},0.12) end end)
		sideBtn.MouseLeave:Connect(function() if Window.CurrentTab~=Tab then Tween(sideIcon,{ImageColor3=Theme.TextFaint},0.12); Tween(sideLabel,{TextColor3=Theme.TextFaint},0.12) end end)
		table.insert(allTabs,Tab); table.insert(Window.Tabs,Tab)
		if #allTabs==1 then SelectTab(Tab) end
		return Tab
	end

	function Window:AddSettingsPage(scfg)
		scfg=scfg or {}
		if scfg.Folder then Emerald:SetConfigFolder(scfg.Folder) end
		local ConfigTab=Window:AddTab({Name=scfg.Name or "Config",Icon=scfg.Icon})
		local ConfigPage=ConfigTab:AddPage("General")
		local MenuBox=ConfigPage:AddSection({Side="Left",Title="Menu",Toggle=false})
		MenuBox:AddColorpicker({Text="Accent color",Default=Theme.Accent,Flag="MenuAccentColor",Callback=function(color) Window:SetAccent(color) end})
		MenuBox:AddKeybind({Text="Hide menu",Default=toggleKey,Flag="MenuToggleKey",OnChanged=function(bind) Window:SetToggleKey(bind) end})
		MenuBox:AddButton({Text="Unload menu",Callback=function() Window:Unload() end})
		local SaveBox=ConfigPage:AddSection({Side="Right",Title="Save Config",Toggle=false})
		local NameBox=SaveBox:AddTextbox({Text="Config name",Placeholder="my config"})
		local SaveStatus=SaveBox:AddLabel("")
		SaveBox:AddButton({Text="Save",Callback=function()
			local ok,err=Emerald:SaveConfig(NameBox.Value)
			SaveStatus:Set(ok and ("Saved '"..NameBox.Value.."'") or ("Error: "..tostring(err)))
		end})
		local LoadBox=ConfigPage:AddSection({Side="Right",Title="Load Config",Toggle=false})
		local ConfigDropdown=LoadBox:AddDropdown({Label="Saved configs",Options=Emerald:GetConfigs(),Placeholder="Select a config",GetOptions=function() return Emerald:GetConfigs() end})
		local LoadStatus=LoadBox:AddLabel("")
		LoadBox:AddButton({Text="Load",Callback=function()
			local name=ConfigDropdown.Value
			if not name then LoadStatus:Set("Pick a config first"); return end
			local ok,err=Emerald:LoadConfig(name)
			LoadStatus:Set(ok and ("Loaded '"..name.."'") or ("Error: "..tostring(err)))
		end})
		LoadBox:AddButton({Text="Delete",Callback=function()
			local name=ConfigDropdown.Value
			if not name then LoadStatus:Set("Pick a config first"); return end
			local ok=Emerald:DeleteConfig(name)
			LoadStatus:Set(ok and ("Deleted '"..name.."'") or "Could not delete")
		end})
		return ConfigTab
	end

	function Window:Destroy() pcall(function() gui:Destroy() end) end
	function Window:Unload()
		for i=1,#Connections do pcall(function() Connections[i]:Disconnect() end) end
		table.clear(Connections)
		if cfg.OnUnload then pcall(cfg.OnUnload) end
		Window:Destroy()
	end
	function Window:SetAccent(color)
		Theme.Accent=color
		for i=1,#AccentTargets do local t=AccentTargets[i]; pcall(function() t.inst[t.prop]=color end) end
		for i=1,#AccentRefreshers do pcall(AccentRefreshers[i]) end
	end

	table.insert(Emerald.Windows, Window)
	return Window
end

local Icons = {
	Farm     = 6035067836,
	Shop     = 6034509993,
	Steal    = 6034684949,
	Defense  = 6034287594,
	Event    = 6034509993,
	Timers   = 6031280882,
	Items    = 6035047409,
	Pets     = 6034509993,
	Stats    = 6034287594,
	Teleport = 6035047409,
	Player   = 6034509993,
	Misc     = 6031280882,
	Server   = 6035067836,
	Config   = 6035047409,
}

local Window = Emerald:CreateWindow({
	Title   = "Emerald GAG2",
	Version = "1.0.0",
	Size    = UDim2.fromOffset(780, 560),
	ToggleKeybind = Enum.KeyCode.RightShift,
	OnUnload = function()
		Hub.running = false
		for _, c in ipairs(Hub.conns) do pcall(function() c:Disconnect() end) end
		if Hub.stopFly then pcall(Hub.stopFly) end
		local h = humanoid(); if h then h.WalkSpeed=16; h.UseJumpPower=true; h.JumpPower=50; h.PlatformStand=false end
		saveSettings()
	end,
})

local FarmTab = Window:AddTab({ Name="Farm", Icon=Icons.Farm })
local FarmPage = FarmTab:AddPage("Planting & Harvest")

local PlantL = FarmPage:AddSection({ Side="Left", Title="Auto Plant", Toggle=false })
PlantL:AddToggle({ Text="Auto Plant", Flag="autoPlant", Default=S.autoPlant, Callback=function(v) S.autoPlant=v; saveSettings() end })
PlantL:AddToggle({ Text="Smart Replant (best seed only)", Flag="smartReplant", Default=S.smartReplant, Callback=function(v) S.smartReplant=v; saveSettings() end })
PlantL:AddToggle({ Text="Auto Expand Garden", Flag="autoExpand", Default=S.autoExpand, Callback=function(v) S.autoExpand=v; saveSettings() end })
PlantL:AddDropdown({ Label="Plant Pattern", Options=PLANT_PATTERNS, Default=S.plantPattern, Callback=function(v) S.plantPattern=v; saveSettings() end })
PlantL:AddDropdown({ Label="Seeds To Plant", Options=getOwnedSeedOptions(), GetOptions=getOwnedSeedOptions, Placeholder="All seeds", Callback=function(v) S.plantSeeds={}; if v then S.plantSeeds[v]=true end; saveSettings() end })
PlantL:AddSlider({ Text="Reserve Per Seed", Min=0, Max=25, Default=S.plantReserve, Callback=function(v) S.plantReserve=v; saveSettings() end })
PlantL:AddSlider({ Text="Max Plants / Cycle", Min=1, Max=80, Default=S.maxPerCycle, Callback=function(v) S.maxPerCycle=v; saveSettings() end })
PlantL:AddSlider({ Text="Plant Delay (s)", Min=0.05, Max=1, Default=S.plantDelay, Decimals=2, Callback=function(v) S.plantDelay=v; saveSettings() end })
PlantL:AddSlider({ Text="Loop Delay (s)", Min=0.5, Max=10, Default=S.plantLoop, Decimals=1, Callback=function(v) S.plantLoop=v; saveSettings() end })
PlantL:AddButton({ Text="Plant Once Now", Callback=function()
	local plot=myPlot(); if not plot then return end
	local d=getData(); local seeds=d and d.Inventory and d.Inventory.Seeds; if not seeds then return end
	local useF=next(S.plantSeeds)~=nil; local tp={}
	for n,c in pairs(seeds) do if (not useF) or S.plantSeeds[n] then for _=1,math.min(c or 0,40) do tp[#tp+1]=n end end end
	local free=freePlantPositions(plot)
	for i=1,math.min(#free,#tp) do fire(Net.Plant.PlantSeed,free[i],tp[i],plot) task.wait(S.plantDelay) end
end})
PlantL:AddButton({ Text="Expand Garden Now", Callback=function() fire(Net.Actions.ExpandGarden) end })

local HarvestR = FarmPage:AddSection({ Side="Right", Title="Auto Harvest", Toggle=false })
HarvestR:AddToggle({ Text="Auto Harvest", Flag="autoCollect", Default=S.autoCollect, Callback=function(v) S.autoCollect=v; saveSettings() end })
HarvestR:AddToggle({ Text="Mutated Only", Flag="harvestMutsOnly", Default=S.harvestMutsOnly, Callback=function(v) S.harvestMutsOnly=v; saveSettings() end })
HarvestR:AddSlider({ Text="Per-Fruit Delay (s)", Min=0.02, Max=0.5, Default=S.perFruitDelay, Decimals=2, Callback=function(v) S.perFruitDelay=v; saveSettings() end })
HarvestR:AddSlider({ Text="Loop Delay (s)", Min=0.5, Max=10, Default=S.harvestLoop, Decimals=1, Callback=function(v) S.harvestLoop=v; saveSettings() end })
HarvestR:AddButton({ Text="Harvest Now", Callback=function() harvestAll(false) end })

local SellR = FarmPage:AddSection({ Side="Right", Title="Auto Sell", Toggle=false })
SellR:AddToggle({ Text="Auto Sell (timed)", Flag="autoSell", Default=S.autoSell, Callback=function(v) S.autoSell=v; saveSettings() end })
SellR:AddToggle({ Text="Sell When Backpack Full", Flag="sellOnFull", Default=S.sellOnFull, Callback=function(v) S.sellOnFull=v; saveSettings() end })
SellR:AddSlider({ Text="Sell Interval (s)", Min=5, Max=120, Default=S.sellInterval, Callback=function(v) S.sellInterval=v; saveSettings() end })
SellR:AddButton({ Text="Sell All Now", Callback=function() fire(Net.NPCS.SellAll) end })

local ShopTab = Window:AddTab({ Name="Shop", Icon=Icons.Shop })
local ShopPage = ShopTab:AddPage("Seeds & Gear")

local SeedL = ShopPage:AddSection({ Side="Left", Title="Auto Buy Seeds", Toggle=false })
SeedL:AddToggle({ Text="Auto Buy Seeds", Flag="autoBuySeed", Default=S.autoBuySeed, Callback=function(v) S.autoBuySeed=v; saveSettings() end })
SeedL:AddDropdown({ Label="Seeds To Buy", Options=getSeedOptions(), GetOptions=getSeedOptions, Placeholder="All seeds", Callback=function(v) S.buySeeds={}; if v then S.buySeeds[v]=true end; saveSettings() end })
SeedL:AddButton({ Text="Buy Seeds Now", Callback=function()
	local it=seedStockItems(); if not it then return end
	local anySel=next(S.buySeeds)~=nil
	for _,sv in ipairs(it:GetChildren()) do if sv:IsA("ValueBase") and sv.Value>0 and ((not anySel) or S.buySeeds[sv.Name]==true) then fire(Net.SeedShop.PurchaseSeed, sv.Name) task.wait(0.08) end end
end})

local GearR = ShopPage:AddSection({ Side="Right", Title="Auto Buy Gear", Toggle=false })
GearR:AddToggle({ Text="Auto Buy Gears", Flag="autoBuyGear", Default=S.autoBuyGear, Callback=function(v) S.autoBuyGear=v; saveSettings() end })
GearR:AddToggle({ Text="Auto Buy Crates", Flag="autoBuyCrate", Default=S.autoBuyCrate, Callback=function(v) S.autoBuyCrate=v; saveSettings() end })
GearR:AddDropdown({ Label="Gear To Buy", Options=getGearOptions(), GetOptions=getGearOptions, Placeholder="All gear", Callback=function(v) S.buyGears={}; if v then S.buyGears[v]=true end; saveSettings() end })

local StealTab = Window:AddTab({ Name="Steal", Icon=Icons.Steal })
local StealPage = StealTab:AddPage("Night Raiding")

local StealL = StealPage:AddSection({ Side="Left", Title="Auto Steal", Toggle=false })
StealL:AddToggle({ Text="Auto Steal (night only)", Flag="autoSteal", Default=S.autoSteal, Callback=function(v) S.autoSteal=v; saveSettings() end })
StealL:AddToggle({ Text="Return Home After Pass", Flag="stealReturn", Default=S.stealReturn, Callback=function(v) S.stealReturn=v; saveSettings() end })
StealL:AddSlider({ Text="Fruits Per Steal", Min=1, Max=10, Default=S.stealMult, Callback=function(v) S.stealMult=v; saveSettings() end })
StealL:AddButton({ Text="Steal Most Valuable Now", Callback=function()
	if not isNight() then return end
	local t=stealTargets(); if t[1] then stealModel(t[1].model, S.stealMult) end
end})

local DefR = StealPage:AddSection({ Side="Right", Title="Defense", Toggle=false })
DefR:AddToggle({ Text="Panic Harvest At Night", Flag="panicHarvest", Default=S.panicHarvest, Callback=function(v) S.panicHarvest=v; saveSettings() end })
DefR:AddToggle({ Text="Retaliate (shovel intruders)", Flag="retaliate", Default=S.retaliate, Callback=function(v) S.retaliate=v; saveSettings() end })
DefR:AddButton({ Text="Harvest Everything Now", Callback=function() harvestAll(false) end })

local EventTab = Window:AddTab({ Name="Event", Icon=Icons.Event })
local EventPage = EventTab:AddPage("Seed Packs")

local EvL = EventPage:AddSection({ Side="Left", Title="Seed Pack Grabber", Toggle=false })
EvL:AddToggle({ Text="Auto Grab Seed Packs", Flag="autoGrabPacks", Default=S.autoGrabPacks, Callback=function(v) S.autoGrabPacks=v; saveSettings() end })
EvL:AddToggle({ Text="Rare Only (Gold/Rainbow)", Flag="grabRareOnly", Default=S.grabRareOnly, Callback=function(v) S.grabRareOnly=v; saveSettings() end })
EvL:AddToggle({ Text="Return When Event Ends", Flag="packReturn", Default=S.packReturn, Callback=function(v) S.packReturn=v; saveSettings() end })
EvL:AddToggle({ Text="Notify On Rare Spawn", Flag="notifyRare", Default=S.notifyRare, Callback=function(v) S.notifyRare=v; saveSettings() end })
EvL:AddButton({ Text="Grab Nearest Pack Now", Callback=function()
	local root=hrp(); if not root then return end
	local locs=packLocations(); if #locs==0 then return end
	local best,bestD
	for _,loc in ipairs(locs) do local d=(loc.Position-root.Position).Magnitude if d<(bestD or math.huge) then best,bestD=loc,d end end
	if best then task.spawn(function() grabPack(best) end) end
end})

local TimerR = EventPage:AddSection({ Side="Right", Title="Timers & Restock", Toggle=false })
local evLabel    = TimerR:AddLabel("Event: -")
local seedLabel  = TimerR:AddLabel("Seed Shop: -")
local gearLabel  = TimerR:AddLabel("Gear Shop: -")
local crateLabel = TimerR:AddLabel("Crate Shop: -")
task.spawn(function()
	while Hub.running do
		task.wait(1)
		local raw,_,endsAt=currentEvent()
		evLabel:Set("Event: "..eventNameOf(raw).." "..(endsAt and fmtClock(endsAt-os.time()) or "-"))
		local s,g,c=restockIn("SeedShop"),restockIn("GearShop"),restockIn("CrateShop")
		seedLabel:Set("Seed Shop: "..(s and fmtClock(s) or "-"))
		gearLabel:Set("Gear Shop: "..(g and fmtClock(g) or "-"))
		crateLabel:Set("Crate Shop: "..(c and fmtClock(c) or "-"))
	end
end)

local ItemsTab = Window:AddTab({ Name="Items", Icon=Icons.Items })
local ItemsPage = ItemsTab:AddPage("Inventory")

local OpenL = ItemsPage:AddSection({ Side="Left", Title="Auto Open", Toggle=false })
OpenL:AddToggle({ Text="Auto Open Eggs", Flag="autoEggs", Default=S.autoEggs, Callback=function(v) S.autoEggs=v; saveSettings() end })
OpenL:AddToggle({ Text="Auto Open Crates", Flag="autoCrates", Default=S.autoCrates, Callback=function(v) S.autoCrates=v; saveSettings() end })
OpenL:AddToggle({ Text="Auto Open Seed Packs", Flag="autoPacks", Default=S.autoPacks, Callback=function(v) S.autoPacks=v; saveSettings() end })
OpenL:AddButton({ Text="Open All Eggs Now", Callback=function() local d=getData() local b=d and d.Inventory and d.Inventory.Eggs if b then for n in pairs(b) do task.spawn(function() fire(Net.Egg.OpenEgg,n) end) task.wait(0.15) end end end})
OpenL:AddButton({ Text="Open All Crates Now", Callback=function() local d=getData() local b=d and d.Inventory and d.Inventory.Crates if b then for n in pairs(b) do task.spawn(function() fire(Net.Crate.OpenCrate,n) end) task.wait(0.15) end end end})
OpenL:AddButton({ Text="Open All Seed Packs Now", Callback=function() local d=getData() local b=d and d.Inventory and d.Inventory.SeedPacks if b then for n in pairs(b) do task.spawn(function() fire(Net.SeedPack.OpenSeedPack,n) end) task.wait(0.15) end end end})

local SnapR = ItemsPage:AddSection({ Side="Right", Title="Garden Snapshots", Toggle=false })
local snapNameBox = SnapR:AddTextbox({ Text="Snapshot Name", Default="Snapshot 1", Placeholder="Snapshot 1" })
SnapR:AddButton({ Text="Capture This Garden", Callback=function()
	local n = snapNameBox.Value or "Snapshot 1"
	captureSnapshot(n)
end})
SnapR:AddDropdown({ Label="Plant Source", Options={"My Seeds"}, GetOptions=function() local t={"My Seeds"} for _,n in ipairs(snapshotNames()) do t[#t+1]=n end return t end, Default="My Seeds", Callback=function(v) S.plantSource=v end })
SnapR:AddToggle({ Text="Auto Build Snapshot", Flag="autoBuild", Default=S.autoBuild, Callback=function(v) S.autoBuild=v; saveSettings() end })
SnapR:AddButton({ Text="Build Snapshot Now", Callback=function() buildSnapshot() end })

local CleanupR = ItemsPage:AddSection({ Side="Right", Title="Garden Cleanup", Toggle=false })
CleanupR:AddDropdown({ Label="Crops To Remove", Options={}, GetOptions=getPlantedOptions, Placeholder="Select crops", Callback=function(v) S.removeCrops={}; if v then S.removeCrops[v]=true end end })
CleanupR:AddButton({ Text="Remove Selected Plants", Callback=function() task.spawn(function() removeSelectedPlants() end) end })
CleanupR:AddButton({ Text="Remove All Plants", Callback=function() task.spawn(function() removeAllPlants() end) end })
CleanupR:AddButton({ Text="Remove All Buildings", Callback=function() task.spawn(function() removeAllBuildings() end) end })

local PetsTab = Window:AddTab({ Name="Pets", Icon=Icons.Pets })
local PetsPage = PetsTab:AddPage("Tame & Equip")

local TameL = PetsPage:AddSection({ Side="Left", Title="Auto Tame", Toggle=false })
TameL:AddToggle({ Text="Auto Tame Wild Animals", Flag="autoTame", Default=S.autoTame, Callback=function(v) S.autoTame=v; saveSettings() end })
TameL:AddDropdown({ Label="Animals To Tame", Options={}, GetOptions=getAnimalOptions, Placeholder="All animals", Callback=function(v) S.tameAnimals={}; if v then S.tameAnimals[v]=true end; saveSettings() end })

local EquipR = PetsPage:AddSection({ Side="Right", Title="Auto Equip", Toggle=false })
EquipR:AddToggle({ Text="Auto Equip Pets", Flag="autoEquipPets", Default=S.autoEquipPets, Callback=function(v) S.autoEquipPets=v; saveSettings() end })
EquipR:AddDropdown({ Label="Pets To Equip", Options={}, GetOptions=getPetOptions, Placeholder="Select pets", Callback=function(v) S.equipPets={}; if v then S.equipPets[v]=true end; saveSettings() end })
EquipR:AddButton({ Text="Equip Now", Callback=function()
	local n,mx2=0,maxEquip()
	for name in pairs(S.equipPets) do if n>=mx2 then break end fire(Net.Pets.RequestEquipByName,tostring(name)); n=n+1; task.wait(0.12) end
end})

local StatsTab = Window:AddTab({ Name="Stats", Icon=Icons.Stats })
local StatsPage = StatsTab:AddPage("Tracker")

local ProfL = StatsPage:AddSection({ Side="Left", Title="Profit Tracker", Toggle=false })
local perMinLabel  = ProfL:AddLabel("Per Minute: -")
local perHrLabel   = ProfL:AddLabel("Per Hour: -")
local sessLabel    = ProfL:AddLabel("Session: -")

local InvR = StatsPage:AddSection({ Side="Right", Title="Inventory", Toggle=false })
local invValLabel  = InvR:AddLabel("Backpack Value: -")
local fruitCntLabel= InvR:AddLabel("Fruit Count: -")
local bestLabel    = InvR:AddLabel("Best Owned Seed: -")
InvR:AddButton({ Text="Rescan Inventory", Callback=function()
	local v,n=inventoryValue()
	invValLabel:Set("Backpack Value: "..money(v))
	fruitCntLabel:Set("Fruit Count: "..n.."x")
end})
task.spawn(function()
	while Hub.running do
		task.wait(2)
		perMinLabel:Set("Per Minute: "..money(Profit.perMin))
		perHrLabel:Set("Per Hour: "..money(Profit.perHr))
		sessLabel:Set("Session: "..money(Profit.session))
		local v,n=inventoryValue()
		invValLabel:Set("Backpack Value: "..money(v))
		fruitCntLabel:Set("Fruit Count: "..n.."x")
		local best=bestOwnedSeed()
		local d=getData(); local cnt=(best and d and d.Inventory and d.Inventory.Seeds and d.Inventory.Seeds[best]) or 0
		bestLabel:Set("Best Seed: "..(best and (best.."  "..cnt.."x") or "-"))
	end
end)

local PlayerTab = Window:AddTab({ Name="Player", Icon=Icons.Player })
local PlayerPage = PlayerTab:AddPage("Movement")

local MovL = PlayerPage:AddSection({ Side="Left", Title="Movement", Toggle=false })
MovL:AddSlider({ Text="Walk Speed", Min=16, Max=120, Default=S.walkSpeed, Callback=function(v) S.walkSpeed=v; saveSettings() end })
MovL:AddSlider({ Text="Jump Power", Min=50, Max=250, Default=S.jumpPower, Callback=function(v) S.jumpPower=v; saveSettings() end })
MovL:AddToggle({ Text="Infinite Jump", Flag="infJump", Default=S.infJump, Callback=function(v) S.infJump=v; saveSettings() end })
MovL:AddToggle({ Text="Noclip", Flag="noclip", Default=S.noclip, Callback=function(v) S.noclip=v; if not v then local c=char() if c then for _,pp in ipairs(c:GetDescendants()) do if pp:IsA("BasePart") then pp.CanCollide=true end end end end; saveSettings() end })

local FlyR = PlayerPage:AddSection({ Side="Right", Title="Fly", Toggle=false })
FlyR:AddToggle({ Text="Fly (W/A/S/D, Space, Ctrl)", Flag="fly", Default=S.fly, Callback=function(v) S.fly=v; if not v and Hub.stopFly then Hub.stopFly() end; saveSettings() end })
FlyR:AddSlider({ Text="Fly Speed", Min=20, Max=150, Default=S.flySpeed, Callback=function(v) S.flySpeed=v; saveSettings() end })
FlyR:AddButton({ Text="Go To My Garden", Callback=function() local plot=myPlot() local sp=plot and plot:FindFirstChild("SpawnPoint") if sp then reach(sp.Position) end end })

local TeleportPage = PlayerTab:AddPage("Teleport")
local TpL = TeleportPage:AddSection({ Side="Left", Title="Quick Travel", Toggle=false })
local function tpBtn(section, label, pad)
	section:AddButton({ Text=label, Callback=function()
		local t=Workspace:FindFirstChild("Teleports"); local d=t and t:FindFirstChild(pad)
		if d and d:IsA("BasePart") then reach(d.Position) end
	end})
end
tpBtn(TpL,"Seed Shop","Seeds"); tpBtn(TpL,"Gear Shop","Gears"); tpBtn(TpL,"Sell NPC","Sell"); tpBtn(TpL,"Props Shop","Props")
local TpR = TeleportPage:AddSection({ Side="Right", Title="Garden", Toggle=false })
TpR:AddButton({ Text="My Garden", Callback=function() local plot=myPlot() local sp=plot and plot:FindFirstChild("SpawnPoint") if sp then reach(sp.Position) end end })

local MiscTab = Window:AddTab({ Name="Misc", Icon=Icons.Misc })
local MiscPage = MiscTab:AddPage("Utility")

local UtilL = MiscPage:AddSection({ Side="Left", Title="Automation", Toggle=false })
UtilL:AddToggle({ Text="Auto Progress (hands-off)", Flag="autoProgress", Default=S.autoProgress, Callback=function(v) S.autoProgress=v; saveSettings() end })
UtilL:AddToggle({ Text="Anti-AFK", Flag="antiAfk", Default=S.antiAfk, Callback=function(v) S.antiAfk=v; saveSettings() end })
UtilL:AddToggle({ Text="Optimize (FPS boost)", Flag="optimize", Default=S.optimize, Callback=function(v) S.optimize=v; setOptimize(v); saveSettings() end })
UtilL:AddToggle({ Text="Rare Seed Restock Alert", Flag="rareNotify", Default=S.rareNotify, Callback=function(v) S.rareNotify=v; saveSettings() end })
UtilL:AddToggle({ Text="Highlight Ready Crops", Flag="highlightReady", Default=S.highlightReady, Callback=function(v) S.highlightReady=v; saveSettings() end })

local ServerR = MiscPage:AddSection({ Side="Right", Title="Server", Toggle=false })
ServerR:AddButton({ Text="Server Hop", Callback=function() serverHop(false) end })
ServerR:AddButton({ Text="Low-Pop Hop", Callback=function() serverHop(true) end })
ServerR:AddToggle({ Text="Auto-Hop Until Rare Seed", Flag="autoHopRare", Default=S.autoHopRare, Callback=function(v) S.autoHopRare=v; saveSettings() end })
ServerR:AddButton({ Text="Rejoin Server", Callback=function() pcall(function() game:GetService("TeleportService"):Teleport(game.PlaceId, LocalPlayer) end) end })

local WebhookR = MiscPage:AddSection({ Side="Right", Title="Webhook", Toggle=false })
local wbBox = WebhookR:AddTextbox({ Text="Discord Webhook URL", Placeholder="https://discord.com/api/webhooks/...", Default=S.webhookUrl })
WebhookR:AddToggle({ Text="Notify: Rare Seed In Stock", Flag="whRareSeed", Default=S.whRareSeed, Callback=function(v) S.whRareSeed=v; S.webhookUrl=wbBox.Value; saveSettings() end })
WebhookR:AddButton({ Text="Send Test Message", Callback=function() S.webhookUrl=wbBox.Value; sendWebhook("Test from Emerald GAG2 - webhook working!") end })

Window:AddSettingsPage({ Name="Config", Folder="EmeraldGAG2", Icon=Icons.Config })

local UIScale = Instance.new("UIScale")
UIScale.Scale = 0.78
UIScale.Parent = Window.Root
TweenService:Create(UIScale, TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale=1 }):Play()

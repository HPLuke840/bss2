--==================================================
-- NECTAR | Bee Swarm suite | v6.0
--==================================================

local Players = game:GetService("Players")
local CoreGui = game:GetService("CoreGui")
local UIS = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")

local VirtualInputManager
pcall(function()
    VirtualInputManager = game:GetService("VirtualInputManager")
end)

local Player = Players.LocalPlayer
local HUB_NAME = "NECTAR"
local TAGLINE = "BEE SWARM SUITE"
local VERSION = "v6.1"

print("[" .. HUB_NAME .. "] loading...")

--==================================================
-- THEME
--==================================================
local C = {
    bg = Color3.fromRGB(11, 12, 16),
    bg2 = Color3.fromRGB(17, 18, 25),
    side = Color3.fromRGB(14, 15, 20),
    panel = Color3.fromRGB(22, 24, 32),
    panel2 = Color3.fromRGB(31, 34, 45),
    line = Color3.fromRGB(52, 56, 72),
    text = Color3.fromRGB(244, 245, 248),
    muted = Color3.fromRGB(124, 132, 150),
    accent = Color3.fromRGB(255, 184, 44),
    accent2 = Color3.fromRGB(255, 130, 52),
    accentHover = Color3.fromRGB(255, 214, 110),
    good = Color3.fromRGB(98, 226, 148),
    bad = Color3.fromRGB(255, 96, 110),
}

local WIN_W, WIN_H = 680, 440

--==================================================
-- DATA
--==================================================
-- drop = studs above the spot you fly to before dropping onto the ground (0 = fly straight there)
local FIELDS = {
    { name = "PINE",     coords = Vector3.new(-330, 50, -150), drop = 30 },
    { name = "ROSE",     coords = Vector3.new(-300, 10, 100),  drop = 30 },
    { name = "CACTUS",   coords = Vector3.new(-230, 50, -130), drop = 30 },
    { name = "MOUNTAIN", coords = Vector3.new(82, 190, -180),  drop = 0 },
    { name = "CLOVER",   coords = Vector3.new(170, 50, 160),   drop = 30 },
    { name = "SPIDER",   coords = Vector3.new(0, 50, 0),       drop = 30 },
}

local BASE_SPOT = { name = "BASE", coords = Vector3.new(-115, 10, 330), drop = 0 }

local PATTERNS = { "SPIRAL", "ZIGZAG", "RANDOM" }

-- settings (saved between runs when your executor allows files)
local CFG = {
    flySpeed = 190,
    farmRadius = 25,
    tokenRange = 70,
    farmSpeed = 60,
    walkBoost = 50,
    pattern = "SPIRAL",
    honey = true,
    remoteTouch = true,
    field = 1,
    hunt = 30,
}

local CFG_FILE = "nectar_config.json"
local PRIO_FILE = "nectar_priorities.json"
local saveQueued = {}

local function loadJson(file)
    local ok, data = pcall(function()
        if readfile and isfile and isfile(file) then
            return HttpService:JSONDecode(readfile(file))
        end
        return nil
    end)
    if ok then return data end
    return nil
end

local function saveJson(file, build)
    if saveQueued[file] then return end
    saveQueued[file] = true
    task.delay(1, function()
        saveQueued[file] = nil
        pcall(function()
            if writefile then
                writefile(file, HttpService:JSONEncode(build()))
            end
        end)
    end)
end

do
    local saved = loadJson(CFG_FILE)
    if type(saved) == "table" then
        for k, v in pairs(saved) do
            if CFG[k] ~= nil and type(v) == type(CFG[k]) then
                CFG[k] = v
            end
        end
    end
    CFG.field = math.clamp(math.floor(CFG.field), 1, #FIELDS)
    local okPattern = false
    for _, p in ipairs(PATTERNS) do
        if p == CFG.pattern then okPattern = true end
    end
    if not okPattern then CFG.pattern = "SPIRAL" end
end

local function saveConfig()
    saveJson(CFG_FILE, function() return CFG end)
end

--==================================================
-- STATE
--==================================================
local State = { farm = false, dig = false, bubble = false, hunt = false, speedOn = false, collect = true }
local Stats = { farmTime = 0, collected = 0 }

local farmOrigin = nil
local mode = "field" -- "field" = farming, "hive" = going to / making honey
local goingToField = false
local hiveStart = 0
local huntNext = 0

local flying = false
local currentTween
local noclipConn
local conns = {}

local BUBBLE_RANGE = 60
local MAX_TOUCH = 8

-- UI references that logic needs (filled in later)
local UI = {}
local lastStatus = ""
UI.notify = function() end

local function notify(str, color)
    UI.notify(str, color)
end

local function setStatus(str, color)
    if str == lastStatus then return end
    lastStatus = str
    if UI.status then
        UI.status.Text = "● " .. str
        UI.status.TextColor3 = color or C.muted
    end
end

local function getRoot()
    local c = Player.Character
    return c and c:FindFirstChild("HumanoidRootPart")
end

local function getHum()
    local c = Player.Character
    return c and c:FindFirstChildOfClass("Humanoid")
end

--==================================================
-- GUI HOLDER + CLEANUP
--==================================================
local function guiParent()
    local ok, h = pcall(function() return gethui() end)
    if ok and typeof(h) == "Instance" then return h end
    return CoreGui
end

local PARENT = guiParent()
for _, holder in ipairs({ CoreGui, PARENT }) do
    for _, name in ipairs({ "Nectar", "Hivemind", "TPAimbot" }) do
        pcall(function()
            local old = holder:FindFirstChild(name)
            if old then old:Destroy() end
        end)
    end
end

local GUI = Instance.new("ScreenGui")
GUI.Name = "Nectar"
GUI.ResetOnSpawn = false
GUI.IgnoreGuiInset = true
GUI.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
GUI.Parent = PARENT

--==================================================
-- FLY + NOCLIP
--==================================================
local function startNoclip()
    if noclipConn then return end
    noclipConn = RunService.Stepped:Connect(function()
        local char = Player.Character
        if char then
            for _, part in ipairs(char:GetDescendants()) do
                if part:IsA("BasePart") then
                    part.CanCollide = false
                end
            end
        end
    end)
end

local function stopNoclip()
    if noclipConn then
        noclipConn:Disconnect()
        noclipConn = nil
    end
end

local function finishFlight(root)
    stopNoclip()
    flying = false
    currentTween = nil
    if root and root.Parent then
        root.Anchored = false
        root.AssemblyLinearVelocity = Vector3.zero
    end
end

local function cancelFlight()
    if currentTween then
        currentTween:Cancel()
    end
end

-- onDone(result): "arrived", "cancelled" or "nochar"
local function flyTo(position, onDone, dropHeight)
    dropHeight = dropHeight or 0
    local char = Player.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    local hum = char and char:FindFirstChildOfClass("Humanoid")

    if not root then
        onDone("nochar")
        return
    end

    -- fly to a point above the target, then drop onto the real ground
    local finalPos = position
    local target = Vector3.new(position.X, position.Y + dropHeight, position.Z)

    flying = true
    startNoclip()
    root.Anchored = true

    local distance = (root.Position - target).Magnitude
    local duration = math.max(distance / CFG.flySpeed, 0.1)

    local tween = TweenService:Create(
        root,
        TweenInfo.new(duration, Enum.EasingStyle.Linear),
        { CFrame = CFrame.new(target) }
    )
    currentTween = tween

    local diedConn
    if hum then
        diedConn = hum.Died:Connect(function()
            tween:Cancel()
        end)
    end

    tween.Completed:Connect(function(state)
        if diedConn then diedConn:Disconnect() end
        finishFlight(root)
        if state == Enum.PlaybackState.Completed then
            -- rescue: if you end up under the target, lift back up and drop once more
            task.spawn(function()
                task.wait(4)
                local r = getRoot()
                if dropHeight > 0 and r and r.Position.Y < finalPos.Y - 60 then
                    r.CFrame = CFrame.new(finalPos.X, finalPos.Y + dropHeight, finalPos.Z)
                end
            end)
            onDone("arrived")
        else
            onDone("cancelled")
        end
    end)

    tween:Play()
end

-- fly to a spot, wait to land, then run `after`
local function flyToLocation(spot, after)
    if goingToField or flying then return end
    goingToField = true
    setStatus("Flying to " .. spot.name, C.accent)

    flyTo(spot.coords, function(result)
        if result ~= "arrived" then
            goingToField = false
            setStatus("Could not reach " .. spot.name, C.bad)
            return
        end

        task.wait(1.5) -- let the drop finish
        goingToField = false
        if after then after() end
    end, spot.drop)
end

--==================================================
-- TOKENS + PRIORITY
--==================================================
local tried = setmetatable({}, { __mode = "k" })
local idCache = setmetatable({}, { __mode = "k" })

local function getTokenId(part)
    local cached = idCache[part]
    if cached ~= nil then
        return cached
    end
    for _, d in ipairs(part:GetChildren()) do
        if d:IsA("Decal") or d:IsA("Texture") then
            idCache[part] = d.Texture
            return d.Texture
        end
    end
    return nil
end

-- priority per token type: 100 = grab first, 0 = ignore. New token types start at 50.
local priorities = {}
local tokenOrder = {}
local addTokenRow = function() end

local function savePriorities()
    saveJson(PRIO_FILE, function()
        return { order = tokenOrder, values = priorities }
    end)
end

do
    local data = loadJson(PRIO_FILE)
    if type(data) == "table" and type(data.order) == "table" and type(data.values) == "table" then
        for _, id in ipairs(data.order) do
            local v = data.values[id]
            if type(id) == "string" and type(v) == "number" then
                priorities[id] = math.clamp(math.floor(v), 0, 100)
                tokenOrder[#tokenOrder + 1] = id
            end
        end
    end
end

local function priorityOf(id)
    return priorities[id or "unknown"] or 50
end

local function registerToken(id)
    id = id or "unknown"
    if priorities[id] == nil then
        priorities[id] = 50
        tokenOrder[#tokenOrder + 1] = id
        addTokenRow(id)
        savePriorities()
    end
end

-- spot new token types, and count tokens you pick up
local collectedHooked = false
task.spawn(function()
    while GUI.Parent do
        task.wait(1.5)
        local folder = workspace:FindFirstChild("Collectibles")
        if folder then
            for _, p in ipairs(folder:GetChildren()) do
                if p:IsA("BasePart") then
                    registerToken(getTokenId(p))
                end
            end

            if not collectedHooked then
                collectedHooked = true
                folder.ChildRemoved:Connect(function(child)
                    if not GUI.Parent or not State.farm then return end
                    local root = getRoot()
                    if root and child:IsA("BasePart") and (child.Position - root.Position).Magnitude < 14 then
                        Stats.collected = Stats.collected + 1
                    end
                end)
            end
        end
    end
end)

-- tokens in range. Score = priority*2 - distance, so a 100 beats a 50 even if it is further away.
-- Priority 0 is never picked.
local function getTokens(center, range, fromPos)
    local list = {}
    local folder = workspace:FindFirstChild("Collectibles")
    if not folder then return list end

    local now = tick()
    for _, p in ipairs(folder:GetChildren()) do
        if p:IsA("BasePart") and (p.Position - center).Magnitude <= range then
            local t = tried[p]
            if not t or now - t > 1.2 then
                local prio = priorityOf(getTokenId(p))
                if prio > 0 then
                    local dist = (p.Position - fromPos).Magnitude
                    list[#list + 1] = { part = p, prio = prio, dist = dist, score = prio * 2 - dist }
                end
            end
        end
    end

    table.sort(list, function(a, b)
        return a.score > b.score
    end)
    return list
end

--==================================================
-- FARM ROUTES (field <-> hive)
--==================================================
local vicButtons = {}

local function refreshField()
    if UI.fieldName then
        UI.fieldName.Text = FIELDS[CFG.field].name
    end
    for i, b in pairs(vicButtons) do
        b.TextColor3 = (i == CFG.field) and C.accent or C.text
    end
end

local goToField, goToBase

goToField = function()
    mode = "field"
    farmOrigin = nil
    local f = FIELDS[CFG.field]
    flyToLocation(f, function()
        local root = getRoot()
        if State.farm and root then
            farmOrigin = root.Position
            huntNext = tick() + CFG.hunt
            setStatus("Farming " .. f.name, C.good)
        end
    end)
end

goToBase = function()
    mode = "hive"
    farmOrigin = nil
    hiveStart = tick()
    flyToLocation(BASE_SPOT, function()
        if State.farm then
            setStatus("At hive, waiting for the prompt", C.accent)
        end
    end)
end

-- switch to a different field (used by the arrows, the VIC buttons and hunt mode)
local function retarget()
    refreshField()
    saveConfig()
    farmOrigin = nil
    huntNext = tick() + CFG.hunt
    if State.farm then
        local delay = goingToField and 0.4 or 0
        if goingToField then cancelFlight() end
        task.delay(delay, function()
            if State.farm then goToField() end
        end)
    end
end

--==================================================
-- SPEED
--==================================================
-- farming walks faster, and the speed boost tab can go higher still
local function desiredSpeed()
    local v = 16
    if State.speedOn then v = CFG.walkBoost end
    if State.farm and mode == "field" and farmOrigin then
        v = math.max(v, CFG.farmSpeed)
    end
    return v
end

local function applySpeed()
    local hum = getHum()
    if hum then
        hum.WalkSpeed = desiredSpeed()
    end
end

local wasBoosted = false
local speedConn
speedConn = RunService.Heartbeat:Connect(function()
    if not GUI.Parent then
        speedConn:Disconnect()
        return
    end

    local boosted = State.speedOn or (State.farm and mode == "field" and farmOrigin ~= nil)
    local hum = getHum()

    if boosted then
        local want = desiredSpeed()
        if hum and hum.WalkSpeed ~= want then
            hum.WalkSpeed = want
        end
    elseif wasBoosted and hum then
        hum.WalkSpeed = 16
    end
    wasBoosted = boosted
end)

--==================================================
-- AUTO FARM ENGINE
--==================================================
-- Walking routes that sweep the whole field so you collect pollen as you go
local function buildPath(origin)
    local pts = {}
    local r = CFG.farmRadius

    if CFG.pattern == "SPIRAL" then
        local n = 36
        for i = 0, n do
            local a = i * (math.pi * 2 / 12)
            local rad = r * (i / n)
            pts[#pts + 1] = origin + Vector3.new(math.cos(a) * rad, 0, math.sin(a) * rad)
        end
        for i = n, 0, -1 do
            local a = i * (math.pi * 2 / 12)
            local rad = r * (i / n)
            pts[#pts + 1] = origin + Vector3.new(math.cos(a) * rad, 0, math.sin(a) * rad)
        end
    elseif CFG.pattern == "ZIGZAG" then
        local lanes = 6
        for j = 0, lanes - 1 do
            local x = -r + (2 * r) * (j / (lanes - 1))
            local half = math.sqrt(math.max(r * r - x * x, 1))
            local a = Vector3.new(x, 0, -half)
            local b = Vector3.new(x, 0, half)
            if j % 2 == 1 then a, b = b, a end
            pts[#pts + 1] = origin + a
            pts[#pts + 1] = origin + b
        end
    else
        for i = 1, 24 do
            local ang = math.random() * math.pi * 2
            local d = math.random() * r
            pts[#pts + 1] = origin + Vector3.new(math.cos(ang) * d, 0, math.sin(ang) * d)
        end
    end
    return pts
end

local target = nil
local lastScan = 0
local pathPoints, pathIdx, pathKey = {}, 1, ""
local wpSince = 0
local stuckPos, stuckSince = nil, 0
local lastTick = tick()

local farmConn
farmConn = RunService.Heartbeat:Connect(function()
    if not GUI.Parent then
        farmConn:Disconnect()
        return
    end

    local now = tick()
    local dt = now - lastTick
    lastTick = now
    if State.farm then
        Stats.farmTime = Stats.farmTime + dt
    end

    local root = getRoot()
    local hum = getHum()
    if not (State.farm and root and hum and hum.Health > 0 and not flying and mode == "field") then
        target = nil
        return
    end

    -- died or got moved far away? fly back to the field
    if farmOrigin and (root.Position - farmOrigin).Magnitude > 150 then
        farmOrigin = nil
    end
    if not farmOrigin then
        if not goingToField then
            goToField()
        end
        return
    end

    -- look for tokens a few times a second
    if now - lastScan > 0.08 then
        lastScan = now
        local list = State.collect and getTokens(farmOrigin, CFG.tokenRange, root.Position) or {}

        -- touch nearby tokens without moving at all (only if the executor supports it)
        if CFG.remoteTouch and firetouchinterest then
            for i = 1, math.min(#list, MAX_TOUCH) do
                local e = list[i]
                if e.dist <= 40 then
                    pcall(function()
                        firetouchinterest(root, e.part, 0)
                        firetouchinterest(root, e.part, 1)
                    end)
                end
            end
        end

        target = list[1] and list[1].part or nil
    end

    if target and target.Parent then
        local pos = target.Position
        local flat = Vector3.new(root.Position.X - pos.X, 0, root.Position.Z - pos.Z).Magnitude
        local dy = pos.Y - root.Position.Y
        setStatus("Collecting tokens", C.accent)

        if flat < 3 and math.abs(dy) < 8 then
            tried[target] = now
            target = nil
        else
            if dy > 4 and flat < 12 then hum.Jump = true end
            hum:MoveTo(pos)
        end
    else
        target = nil
        local key = tostring(farmOrigin) .. CFG.pattern .. CFG.farmRadius
        if pathKey ~= key then
            pathPoints = buildPath(farmOrigin)
            pathIdx = 1
            pathKey = key
        end

        local wp = pathPoints[pathIdx]
        if wp then
            setStatus("Farming " .. FIELDS[CFG.field].name, C.good)
            local flat = Vector3.new(root.Position.X - wp.X, 0, root.Position.Z - wp.Z).Magnitude
            if flat < 4 or now - wpSince > 3 then
                pathIdx = pathIdx % #pathPoints + 1
                wpSince = now
            end
            hum:MoveTo(wp)
        end
    end

    -- anti-stuck: if we barely moved in a second, jump and pick something else
    if now - stuckSince > 1 then
        if stuckPos and (root.Position - stuckPos).Magnitude < 1.2 then
            hum.Jump = true
            if target then
                tried[target] = now
                target = nil
            elseif #pathPoints > 0 then
                pathIdx = pathIdx % #pathPoints + 1
            end
        end
        stuckPos = root.Position
        stuckSince = now
    end
end)

--==================================================
-- BACKGROUND LOOPS
--==================================================

-- AUTO DIG
task.spawn(function()
    while GUI.Parent do
        task.wait(0.04)
        if State.dig then
            local char = Player.Character
            local tool = char and char:FindFirstChildOfClass("Tool")
            if tool then
                pcall(function() tool:Activate() end)
            end
            pcall(function()
                ReplicatedStorage.Events.ToolCollect:FireServer()
            end)
        end
    end
end)

-- AUTO BUBBLE: finds see-through bluish balls (or anything named "bubble")
local bubbleSet = {}
local bubbleLogged = 0

local function looksLikeBubble(d)
    if not d:IsA("BasePart") then return false end

    local col = workspace:FindFirstChild("Collectibles")
    if col and d:IsDescendantOf(col) then return false end

    local model = d:FindFirstAncestorOfClass("Model")
    if model and Players:GetPlayerFromCharacter(model) then return false end

    if d.Name:lower():find("bubble") then return true end

    local isBall = d:IsA("Part") and d.Shape == Enum.PartType.Ball
    if not isBall then
        local mesh = d:FindFirstChildOfClass("SpecialMesh")
        isBall = mesh ~= nil and mesh.MeshType == Enum.MeshType.Sphere
    end
    if not isBall then return false end

    local c = d.Color
    return d.Transparency >= 0.15 and d.Transparency <= 0.95
        and c.B >= c.R and c.B >= 0.45
        and d.Size.X >= 2 and d.Size.X <= 40
end

local function trackBubble(d)
    if looksLikeBubble(d) then
        bubbleSet[d] = true
        if bubbleLogged < 8 then
            bubbleLogged = bubbleLogged + 1
            print("[" .. HUB_NAME .. "] bubble candidate:", d:GetFullName())
        end
    end
end

local bubbleConn
bubbleConn = workspace.DescendantAdded:Connect(function(d)
    if not GUI.Parent then
        bubbleConn:Disconnect()
        return
    end
    if d:IsA("BasePart") then
        task.defer(trackBubble, d)
    end
end)

task.spawn(function()
    local n = 0
    for _, d in ipairs(workspace:GetDescendants()) do
        if d:IsA("BasePart") then
            trackBubble(d)
        end
        n = n + 1
        if n % 500 == 0 then task.wait() end
    end
end)

task.spawn(function()
    while GUI.Parent do
        task.wait(0.2)
        if State.bubble and not flying and mode == "field" then
            local root = getRoot()
            if root then
                local best, bestDist
                for d in pairs(bubbleSet) do
                    if not d.Parent then
                        bubbleSet[d] = nil
                    else
                        local dist = (d.Position - root.Position).Magnitude
                        if dist <= BUBBLE_RANGE and (not best or dist < bestDist) then
                            best, bestDist = d, dist
                        end
                    end
                end

                if best then
                    if firetouchinterest then
                        pcall(function()
                            firetouchinterest(root, best, 0)
                            firetouchinterest(root, best, 1)
                        end)
                    else
                        root.CFrame = CFrame.new(best.Position)
                    end
                end
            end
        end
    end
end)

-- HONEY WATCHER ------------------------------------------------
-- Keeps a list of every on-screen text so checking the messages is cheap (good for phones).
local textObjs = setmetatable({}, { __mode = "k" })

local function trackText(d)
    if d:IsA("TextLabel") or d:IsA("TextButton") then
        textObjs[d] = true
    end
end

task.spawn(function()
    local pg = Player:WaitForChild("PlayerGui", 10)
    if not pg then return end
    for _, d in ipairs(pg:GetDescendants()) do
        trackText(d)
    end
    pg.DescendantAdded:Connect(trackText)
end)

local function isShown(obj)
    local o = obj
    while o and o ~= game do
        if o:IsA("GuiObject") and not o.Visible then return false end
        if o:IsA("ScreenGui") and not o.Enabled then return false end
        o = o.Parent
    end
    return true
end

-- true if a visible label contains `match` (or equals it, when exact is true)
local function screenText(match, exact)
    for d in pairs(textObjs) do
        if d.Parent then
            local t = d.Text
            if t ~= "" then
                t = t:lower()
                t = t:gsub("<[^>]+>", "")
                t = t:gsub("^%s+", ""):gsub("%s+$", "")

                local hit
                if exact then
                    hit = (t == match)
                else
                    hit = (t:find(match, 1, true) ~= nil)
                end

                if hit and isShown(d) then
                    return true
                end
            end
        end
    end
    return false
end

local honeyPrompts, honeyScanAt = {}, 0

local function nearestHoneyPrompt(root)
    if tick() - honeyScanAt > 15 or #honeyPrompts == 0 then
        honeyScanAt = tick()
        honeyPrompts = {}
        for _, d in ipairs(workspace:GetDescendants()) do
            if d:IsA("ProximityPrompt") and tostring(d.ActionText):lower():find("honey") then
                honeyPrompts[#honeyPrompts + 1] = d
            end
        end
    end

    local best, bestDist
    for _, pr in ipairs(honeyPrompts) do
        local par = pr.Parent
        local pos = par and (par:IsA("BasePart") and par.Position or (par:IsA("Attachment") and par.WorldPosition))
        if pos then
            local d = (pos - root.Position).Magnitude
            if not best or d < bestDist then
                best, bestDist = pr, d
            end
        end
    end
    return best
end

-- uses the prompt directly when the executor allows it (phones have no E key), else presses E
local function pressE()
    local root = getRoot()
    if fireproximityprompt and root then
        local pr = nearestHoneyPrompt(root)
        if pr then
            pcall(function() fireproximityprompt(pr) end)
            return
        end
    end
    pcall(function()
        VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.E, false, game)
        task.wait(0.15)
        VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.E, false, game)
    end)
end

local lastE = 0
task.spawn(function()
    while GUI.Parent do
        task.wait(0.5)
        if State.farm and CFG.honey and not flying and not goingToField then
            if mode == "field" then
                -- "Pollen container full. Go to your hive to make honey."
                if farmOrigin and screenText("pollen container full") then
                    goToBase()
                end
            elseif mode == "hive" then
                -- "To Make Honey, Collect Pollen From Flower Fields"
                if screenText("collect pollen from flower fields") or tick() - hiveStart > 360 then
                    goToField()
                -- the "E | Make Honey" prompt
                elseif screenText("make honey", true) and tick() - lastE > 2 then
                    lastE = tick()
                    setStatus("Making honey", C.accent)
                    pressE()
                end
            end
        end
    end
end)

-- VIC HUNT: moves to the next field every few seconds
task.spawn(function()
    while GUI.Parent do
        task.wait(1)

        if State.hunt and State.farm and mode == "field" and farmOrigin and not flying and not goingToField then
            if tick() >= huntNext then
                CFG.field = CFG.field % #FIELDS + 1
                notify("Hunt: " .. FIELDS[CFG.field].name .. " (" .. CFG.field .. "/" .. #FIELDS .. ")", C.accent)
                retarget()
            end
        end

        if UI.huntInfo then
            if State.hunt then
                local left = math.max(0, math.floor(huntNext - tick()))
                UI.huntInfo.Text = "Now: " .. FIELDS[CFG.field].name .. "    |    next in " .. left .. "s    |    field " .. CFG.field .. "/" .. #FIELDS
            else
                UI.huntInfo.Text = "Hunt is off"
            end
        end
    end
end)

--==================================================
-- UI HELPERS
--==================================================
local function new(class, props, parent)
    local o = Instance.new(class)
    if props then
        for k, v in pairs(props) do
            o[k] = v
        end
    end
    if parent then o.Parent = parent end
    return o
end

local function round(o, r)
    return new("UICorner", { CornerRadius = UDim.new(0, r) }, o)
end

local function outline(o, color, transparency, thickness)
    return new("UIStroke", {
        Color = color or C.line,
        Transparency = transparency or 0,
        Thickness = thickness or 1,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
    }, o)
end

local function gradient(o, c1, c2, rotation)
    return new("UIGradient", { Color = ColorSequence.new(c1, c2), Rotation = rotation or 0 }, o)
end

local function makeText(parent, str, pos, size, color, font, ts, align)
    return new("TextLabel", {
        Position = pos,
        Size = size,
        BackgroundTransparency = 1,
        Text = str,
        TextColor3 = color or C.text,
        Font = font or Enum.Font.Gotham,
        TextSize = ts or 13,
        TextXAlignment = align or Enum.TextXAlignment.Left,
    }, parent)
end

-- a soft dark card
local function makeCard(parent, pos, size)
    local f = new("Frame", {
        Position = pos,
        Size = size,
        BackgroundColor3 = C.panel,
        BorderSizePixel = 0,
    }, parent)
    round(f, 12)
    outline(f, C.line, 0.55)
    gradient(f, Color3.fromRGB(255, 255, 255), Color3.fromRGB(226, 228, 236), 90)
    return f
end

-- style: nil (normal), "accent" or "danger". Buttons grow on hover and shrink when pressed.
local function makeButton(parent, str, pos, size, style)
    local b = new("TextButton", {
        Position = pos,
        Size = size,
        Text = str,
        Font = Enum.Font.GothamBold,
        TextSize = 12,
        AutoButtonColor = false,
        BorderSizePixel = 0,
    }, parent)
    round(b, 10)
    local sc = new("UIScale", { Scale = 1 }, b)

    local base, hover
    if style == "accent" then
        b.BackgroundColor3 = Color3.new(1, 1, 1)
        b.TextColor3 = C.bg
        gradient(b, C.accentHover, C.accent2, 20)
        base, hover = Color3.new(1, 1, 1), Color3.new(1, 1, 1)
    elseif style == "danger" then
        b.BackgroundColor3 = Color3.fromRGB(44, 26, 33)
        b.TextColor3 = C.bad
        outline(b, C.bad, 0.7)
        base, hover = Color3.fromRGB(44, 26, 33), Color3.fromRGB(62, 32, 41)
    else
        b.BackgroundColor3 = C.panel2
        b.TextColor3 = C.text
        outline(b, C.line, 0.5)
        base, hover = C.panel2, C.line
    end

    local function grow(s) TweenService:Create(sc, TweenInfo.new(0.12, Enum.EasingStyle.Quad), { Scale = s }):Play() end

    b.MouseEnter:Connect(function()
        grow(1.04)
        if base ~= hover then TweenService:Create(b, TweenInfo.new(0.12), { BackgroundColor3 = hover }):Play() end
    end)
    b.MouseLeave:Connect(function()
        grow(1)
        if base ~= hover then TweenService:Create(b, TweenInfo.new(0.12), { BackgroundColor3 = base }):Play() end
    end)
    b.MouseButton1Down:Connect(function() grow(0.95) end)
    b.MouseButton1Up:Connect(function() grow(1.04) end)
    return b
end

-- a row with a title, a description and an on/off switch. Returns a setter: set(true/false)
local function toggleRow(parent, y, title, desc, onChange, initial)
    local row = makeCard(parent, UDim2.fromOffset(0, y), UDim2.new(1, 0, 0, 42))

    makeText(row, title, UDim2.fromOffset(14, 5), UDim2.new(1, -90, 0, 18), C.text, Enum.Font.GothamBold, 13)
    makeText(row, desc, UDim2.fromOffset(14, 23), UDim2.new(1, -90, 0, 14), C.muted, Enum.Font.Gotham, 10)

    local track = new("Frame", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -14, 0.5, 0),
        Size = UDim2.fromOffset(44, 24),
        BackgroundColor3 = C.line,
        BorderSizePixel = 0,
    }, row)
    round(track, 12)
    local trackGrad = gradient(track, C.accentHover, C.accent2, 0)
    trackGrad.Enabled = false

    local knob = new("Frame", {
        Position = UDim2.fromOffset(3, 3),
        Size = UDim2.fromOffset(18, 18),
        BackgroundColor3 = C.text,
        BorderSizePixel = 0,
    }, track)
    round(knob, 9)

    local hit = new("TextButton", {
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        Text = "",
    }, row)

    local on = false
    local function paint(animate)
        local info = TweenInfo.new(animate and 0.15 or 0)
        trackGrad.Enabled = on
        TweenService:Create(track, info, { BackgroundColor3 = on and Color3.new(1, 1, 1) or C.line }):Play()
        TweenService:Create(knob, info, {
            Position = on and UDim2.fromOffset(23, 3) or UDim2.fromOffset(3, 3),
            BackgroundColor3 = on and C.bg or C.text,
        }):Play()
    end

    local function set(v)
        if v == on then return end
        on = v
        paint(true)
        if onChange then onChange(on) end
    end

    if initial then
        on = true
        paint(false)
    end

    hit.MouseButton1Click:Connect(function() set(not on) end)
    return set
end

-- a row with - value + buttons. Returns the value label.
local function stepper(parent, y, title, initial, onStep)
    local row = makeCard(parent, UDim2.fromOffset(0, y), UDim2.new(1, 0, 0, 42))
    makeText(row, title, UDim2.fromOffset(14, 0), UDim2.new(0.5, 0, 1, 0), C.text, Enum.Font.GothamBold, 13)

    local minus = makeButton(row, "-", UDim2.new(1, -164, 0.5, -14), UDim2.fromOffset(32, 28))
    local val = makeText(row, initial, UDim2.new(1, -126, 0, 0), UDim2.fromOffset(80, 42), C.accent, Enum.Font.GothamBold, 15, Enum.TextXAlignment.Center)
    local plus = makeButton(row, "+", UDim2.new(1, -44, 0.5, -14), UDim2.fromOffset(32, 28), "accent")

    minus.MouseButton1Click:Connect(function() onStep(-1) end)
    plus.MouseButton1Click:Connect(function() onStep(1) end)
    return val
end

-- a row with < value > buttons. Returns the value label.
local function selectorRow(parent, y, title, initial, onStep)
    local row = makeCard(parent, UDim2.fromOffset(0, y), UDim2.new(1, 0, 0, 42))
    makeText(row, title, UDim2.fromOffset(14, 0), UDim2.new(0.4, 0, 1, 0), C.text, Enum.Font.GothamBold, 13)

    local prev = makeButton(row, "<", UDim2.new(1, -196, 0.5, -14), UDim2.fromOffset(32, 28))
    local val = makeText(row, initial, UDim2.new(1, -160, 0, 0), UDim2.fromOffset(110, 42), C.accent, Enum.Font.GothamBold, 14, Enum.TextXAlignment.Center)
    local nxt = makeButton(row, ">", UDim2.new(1, -44, 0.5, -14), UDim2.fromOffset(32, 28), "accent")

    prev.MouseButton1Click:Connect(function() onStep(-1) end)
    nxt.MouseButton1Click:Connect(function() onStep(1) end)
    return val
end

local function pageHeader(page, title, subtitle)
    makeText(page, title, UDim2.fromOffset(0, 0), UDim2.new(1, 0, 0, 26), C.text, Enum.Font.GothamBold, 20)
    makeText(page, subtitle, UDim2.fromOffset(0, 26), UDim2.new(1, 0, 0, 16), C.muted, Enum.Font.Gotham, 11)
end

local function coordText(v)
    return string.format("%.0f, %.0f, %.0f", v.X, v.Y, v.Z)
end

local function clockText(sec)
    sec = math.floor(sec)
    local h = math.floor(sec / 3600)
    local m = math.floor((sec % 3600) / 60)
    local s = sec % 60
    if h > 0 then
        return string.format("%d:%02d:%02d", h, m, s)
    end
    return string.format("%02d:%02d", m, s)
end

-- shrink the window on small screens (phones)
local function fitScale()
    local cam = workspace.CurrentCamera
    local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
    return math.clamp(math.min((vp.X - 24) / WIN_W, (vp.Y - 24) / WIN_H), 0.5, 1)
end

--==================================================
-- MAIN WINDOW
--==================================================
local Main = new("Frame", {
    Name = "Main",
    AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.fromScale(0.5, 0.5),
    Size = UDim2.fromOffset(WIN_W, WIN_H),
    BackgroundColor3 = C.bg,
    BorderSizePixel = 0,
    ClipsDescendants = true,
    Visible = false,
}, GUI)
round(Main, 18)
outline(Main, C.accent, 0.7, 1.5)
gradient(Main, Color3.fromRGB(255, 255, 255), Color3.fromRGB(208, 210, 220), 90)
new("UIScale", { Scale = fitScale() }, Main)

-- header
local Header = new("Frame", {
    Size = UDim2.new(1, 0, 0, 58),
    BackgroundColor3 = C.panel,
    BorderSizePixel = 0,
}, Main)
round(Header, 18)
new("Frame", {
    Position = UDim2.fromOffset(0, 40),
    Size = UDim2.new(1, 0, 0, 18),
    BackgroundColor3 = C.panel,
    BorderSizePixel = 0,
}, Header)

local accentLine = new("Frame", {
    Position = UDim2.fromOffset(0, 58),
    Size = UDim2.new(1, 0, 0, 2),
    BackgroundColor3 = Color3.new(1, 1, 1),
    BorderSizePixel = 0,
}, Main)
new("UIGradient", {
    Color = ColorSequence.new(C.accent, C.accent2),
    Transparency = NumberSequence.new({
        NumberSequenceKeypoint.new(0, 0),
        NumberSequenceKeypoint.new(0.6, 0.35),
        NumberSequenceKeypoint.new(1, 1),
    }),
}, accentLine)

-- logo: a tilted rounded square with an N
local logo = new("Frame", {
    Position = UDim2.fromOffset(18, 14),
    Size = UDim2.fromOffset(30, 30),
    BackgroundColor3 = Color3.new(1, 1, 1),
    BorderSizePixel = 0,
    Rotation = 45,
}, Header)
round(logo, 9)
gradient(logo, C.accentHover, C.accent2, 90)
local logoN = makeText(Header, "N", UDim2.fromOffset(18, 14), UDim2.fromOffset(30, 30), C.bg, Enum.Font.GothamBlack, 17, Enum.TextXAlignment.Center)

makeText(Header, HUB_NAME, UDim2.fromOffset(60, 8), UDim2.fromOffset(200, 26), C.text, Enum.Font.GothamBlack, 21)
makeText(Header, TAGLINE, UDim2.fromOffset(61, 34), UDim2.fromOffset(160, 14), C.muted, Enum.Font.GothamMedium, 10)

-- version pill
local pill = new("Frame", {
    Position = UDim2.fromOffset(160, 13),
    Size = UDim2.fromOffset(40, 18),
    BackgroundColor3 = C.panel2,
    BorderSizePixel = 0,
}, Header)
round(pill, 9)
outline(pill, C.accent, 0.6)
makeText(pill, VERSION, UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), C.accent, Enum.Font.GothamBold, 10, Enum.TextXAlignment.Center)

local MinBtn = makeButton(Header, "-", UDim2.new(1, -90, 0, 13), UDim2.fromOffset(32, 32))
local CloseBtn = makeButton(Header, "x", UDim2.new(1, -52, 0, 13), UDim2.fromOffset(32, 32), "danger")

-- body (sidebar + content + footer)
local Body = new("Frame", {
    Position = UDim2.fromOffset(0, 60),
    Size = UDim2.new(1, 0, 1, -60),
    BackgroundTransparency = 1,
}, Main)

local Sidebar = new("Frame", {
    Size = UDim2.new(0, 156, 1, -30),
    BackgroundColor3 = C.side,
    BorderSizePixel = 0,
}, Body)
new("Frame", {
    Position = UDim2.new(1, -1, 0, 0),
    Size = UDim2.new(0, 1, 1, 0),
    BackgroundColor3 = C.line,
    BackgroundTransparency = 0.5,
    BorderSizePixel = 0,
}, Sidebar)

local Content = new("Frame", {
    Position = UDim2.fromOffset(172, 14),
    Size = UDim2.new(1, -188, 1, -54),
    BackgroundTransparency = 1,
}, Body)

local Footer = new("Frame", {
    Position = UDim2.new(0, 0, 1, -30),
    Size = UDim2.new(1, 0, 0, 30),
    BackgroundColor3 = C.panel,
    BorderSizePixel = 0,
}, Body)

UI.status = makeText(Footer, "● Idle", UDim2.fromOffset(14, 0), UDim2.new(0.5, 0, 1, 0), C.muted, Enum.Font.GothamMedium, 11)
local fpsLabel = makeText(Footer, "-- FPS", UDim2.new(1, -330, 0, 0), UDim2.fromOffset(60, 30), C.muted, Enum.Font.GothamMedium, 10, Enum.TextXAlignment.Right)
makeText(Footer, "tap N to hide / show", UDim2.new(1, -250, 0, 0), UDim2.fromOffset(236, 30), C.muted, Enum.Font.Gotham, 10, Enum.TextXAlignment.Right)

-- toast notifications
local toast = new("TextLabel", {
    AnchorPoint = Vector2.new(0.5, 1),
    Position = UDim2.new(0.5, 0, 1, -28),
    Size = UDim2.fromOffset(300, 38),
    BackgroundColor3 = C.panel,
    Text = "",
    TextColor3 = C.text,
    Font = Enum.Font.GothamBold,
    TextSize = 13,
    Visible = false,
    ZIndex = 20,
}, GUI)
round(toast, 12)
outline(toast, C.accent, 0.5)
local toastBar = new("Frame", {
    Position = UDim2.fromOffset(0, 8),
    Size = UDim2.new(0, 4, 1, -16),
    BackgroundColor3 = C.accent,
    BorderSizePixel = 0,
    ZIndex = 21,
}, toast)
round(toastBar, 2)

local toastId = 0
UI.notify = function(str, color)
    toastId = toastId + 1
    local mine = toastId
    toast.Text = str
    toast.TextColor3 = C.text
    toastBar.BackgroundColor3 = color or C.accent
    toast.Position = UDim2.new(0.5, 0, 1, -8)
    toast.Visible = true
    TweenService:Create(toast, TweenInfo.new(0.2, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
        Position = UDim2.new(0.5, 0, 1, -28),
    }):Play()
    task.delay(2.2, function()
        if mine == toastId then
            toast.Visible = false
        end
    end)
end

-- pages + tabs
local pages = {}
local tabButtons = {}

local function makePage(id)
    local f = new("Frame", {
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        Visible = false,
    }, Content)
    pages[id] = f
    return f
end

local function switchTab(id)
    for pid, page in pairs(pages) do
        page.Visible = (pid == id)
    end
    local activeTab = id
    for tid, t in pairs(tabButtons) do
        local on = (tid == activeTab)
        t.bar.Visible = on
        t.label.TextColor3 = on and C.accent or C.muted
        TweenService:Create(t.btn, TweenInfo.new(0.15), { BackgroundTransparency = on and 0 or 1 }):Play()
    end
end

local TABS = {
    { "home", "HOME", "🏠" },
    { "farm", "FARM", "🌻" },
    { "prio", "COLLECT", "🎯" },
    { "fields", "FIELDS", "🧭" },
    { "vic", "VIC", "⚔" },
    { "speed", "SPEED", "⚡" },
    { "settings", "SETTINGS", "⚙" },
}

for i, t in ipairs(TABS) do
    local b = new("TextButton", {
        Position = UDim2.fromOffset(10, 12 + (i - 1) * 38),
        Size = UDim2.new(1, -22, 0, 34),
        BackgroundColor3 = C.panel2,
        BackgroundTransparency = 1,
        Text = "",
        AutoButtonColor = false,
        BorderSizePixel = 0,
    }, Sidebar)
    round(b, 10)

    local bar = new("Frame", {
        Position = UDim2.fromOffset(0, 7),
        Size = UDim2.fromOffset(3, 20),
        BackgroundColor3 = C.accent,
        BorderSizePixel = 0,
        Visible = false,
    }, b)
    round(bar, 2)

    makeText(b, t[3], UDim2.fromOffset(12, 0), UDim2.fromOffset(24, 34), C.text, Enum.Font.GothamBold, 15, Enum.TextXAlignment.Center)
    local label = makeText(b, t[2], UDim2.fromOffset(42, 0), UDim2.new(1, -42, 1, 0), C.muted, Enum.Font.GothamBold, 12)
    b.MouseButton1Click:Connect(function() switchTab(t[1]) end)
    tabButtons[t[1]] = { btn = b, bar = bar, label = label }
end

-- player card at the bottom of the sidebar
do
    local me = makeCard(Sidebar, UDim2.new(0, 10, 1, -58), UDim2.new(1, -22, 0, 46))
    local av = new("ImageLabel", {
        Position = UDim2.fromOffset(8, 7),
        Size = UDim2.fromOffset(32, 32),
        BackgroundColor3 = C.panel2,
        BorderSizePixel = 0,
        Image = "",
    }, me)
    round(av, 16)
    makeText(me, Player.DisplayName, UDim2.fromOffset(46, 7), UDim2.new(1, -52, 0, 16), C.text, Enum.Font.GothamBold, 11)
    makeText(me, "ready to farm", UDim2.fromOffset(46, 23), UDim2.new(1, -52, 0, 14), C.muted, Enum.Font.Gotham, 9)

    task.spawn(function()
        local ok, img = pcall(function()
            return Players:GetUserThumbAsync(Player.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size100x100)
        end)
        if ok and img and av.Parent then
            av.Image = img
        end
    end)
end

-- toggle setters (filled in by the pages below)
local setFarmUI, setDigUI, setBubbleUI, setHuntUI, setSpeedUI

--==================================================
-- HOME PAGE
--==================================================
local Home = makePage("home")
pageHeader(Home, "Welcome, " .. Player.DisplayName, "Your farm at a glance")

local function statCard(x, y, icon, title)
    local card = makeCard(Home, UDim2.fromOffset(x, y), UDim2.fromOffset(156, 66))
    local ib = new("Frame", {
        Position = UDim2.fromOffset(10, 12),
        Size = UDim2.fromOffset(30, 30),
        BackgroundColor3 = C.accent,
        BackgroundTransparency = 0.85,
        BorderSizePixel = 0,
    }, card)
    round(ib, 9)
    makeText(ib, icon, UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), C.accent, Enum.Font.GothamBold, 14, Enum.TextXAlignment.Center)
    makeText(card, title, UDim2.fromOffset(48, 10), UDim2.new(1, -54, 0, 14), C.muted, Enum.Font.GothamBold, 9)
    return makeText(card, "-", UDim2.fromOffset(48, 26), UDim2.new(1, -54, 0, 28), C.text, Enum.Font.GothamBold, 16)
end

local statState = statCard(0, 54, "●", "STATE")
local statField = statCard(168, 54, "🌻", "FIELD")
local statSpeed = statCard(336, 54, "⚡", "WALK SPEED")
local statTime = statCard(0, 130, "⏱", "SESSION")
local statCollected = statCard(168, 130, "✦", "TOKENS GOT")
local statRate = statCard(336, 130, "↗", "PER MINUTE")

local homeStart = makeButton(Home, "START FARM", UDim2.fromOffset(0, 212), UDim2.new(0.5, -6, 0, 44), "accent")
local homeStop = makeButton(Home, "STOP EVERYTHING", UDim2.new(0.5, 6, 0, 212), UDim2.new(0.5, -6, 0, 44), "danger")
homeStart.TextSize = 14
homeStop.TextSize = 14

local tipCard = makeCard(Home, UDim2.fromOffset(0, 268), UDim2.new(1, 0, 0, 46))
makeText(tipCard, "TIP", UDim2.fromOffset(14, 6), UDim2.fromOffset(60, 14), C.accent, Enum.Font.GothamBold, 10)
makeText(tipCard, "Open the COLLECT tab to pick which tokens matter most.", UDim2.fromOffset(14, 22), UDim2.new(1, -28, 0, 16), C.muted, Enum.Font.Gotham, 11)

--==================================================
-- FARM PAGE
--==================================================
local Farm = makePage("farm")
pageHeader(Farm, "Auto farm", "Flies to your field, collects tokens and makes honey")

setFarmUI = toggleRow(Farm, 50, "Auto farm", "Fly to the field and farm it", function(on)
    State.farm = on
    if on then
        notify("Auto farm on", C.good)
        goToField()
    else
        farmOrigin = nil
        mode = "field"
        if goingToField then cancelFlight() end
        setStatus("Idle", C.muted)
        notify("Auto farm off", C.muted)
    end
end)

setDigUI = toggleRow(Farm, 98, "Auto dig", "Keeps using your equipped tool", function(on)
    State.dig = on
end)

setBubbleUI = toggleRow(Farm, 146, "Auto bubble", "Pops bubbles near you", function(on)
    State.bubble = on
end)

UI.fieldName = selectorRow(Farm, 196, "Farm field", FIELDS[CFG.field].name, function(d)
    CFG.field = (CFG.field - 1 + d) % #FIELDS + 1
    retarget()
end)

local openPrio = makeButton(Farm, "AUTO COLLECT  >", UDim2.fromOffset(0, 246), UDim2.new(2 / 3, -4, 0, 38), "accent")
openPrio.TextSize = 13
local setBase = makeButton(Farm, "SET BASE", UDim2.new(2 / 3, 4, 0, 246), UDim2.new(1 / 3, -4, 0, 38))
openPrio.MouseButton1Click:Connect(function() switchTab("prio") end)

makeText(Farm, "Stand on your hive pad and tap SET BASE so honey runs go to the right spot.", UDim2.fromOffset(0, 292), UDim2.new(1, 0, 0, 16), C.muted, Enum.Font.Gotham, 10)

local baseCoordsLabel -- set on the FIELDS page

setBase.MouseButton1Click:Connect(function()
    local root = getRoot()
    if not root then
        notify("Character not found", C.bad)
        return
    end
    BASE_SPOT.coords = root.Position
    if baseCoordsLabel then
        baseCoordsLabel.Text = coordText(BASE_SPOT.coords)
    end
    notify("Base set to this spot", C.good)
end)

--==================================================
-- TOKEN PRIORITY PAGE
--==================================================
local Prio = makePage("prio")
pageHeader(Prio, "Auto collect", "Choose which tokens to grab. 100 = first, 0 = ignore.")

local setCollectUI = toggleRow(Prio, 48, "Auto collect", "Walk to tokens while auto farm is on", function(on)
    State.collect = on
    notify(on and "Auto collect on" or "Auto collect off", on and C.good or C.muted)
end, true)

makeText(Prio, "TOKEN PRIORITY", UDim2.fromOffset(0, 102), UDim2.fromOffset(120, 16), C.muted, Enum.Font.GothamBold, 10)

local chipZero = makeButton(Prio, "ALL 0", UDim2.new(1, -186, 0, 98), UDim2.fromOffset(56, 24), "danger")
local chipMid = makeButton(Prio, "ALL 50", UDim2.new(1, -124, 0, 98), UDim2.fromOffset(56, 24))
local chipMax = makeButton(Prio, "ALL 100", UDim2.new(1, -62, 0, 98), UDim2.fromOffset(56, 24), "accent")
chipZero.TextSize = 10
chipMid.TextSize = 10
chipMax.TextSize = 10

local prioList = new("ScrollingFrame", {
    Position = UDim2.fromOffset(0, 130),
    Size = UDim2.new(1, 0, 1, -130),
    BackgroundTransparency = 1,
    BorderSizePixel = 0,
    ScrollBarThickness = 4,
    ScrollBarImageColor3 = C.line,
    CanvasSize = UDim2.new(0, 0, 0, 0),
    AutomaticCanvasSize = Enum.AutomaticSize.Y,
}, Prio)
new("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, prioList)

local emptyLabel = makeText(Prio, "No tokens seen yet. Stand in a field and they will appear here.", UDim2.fromOffset(0, 150), UDim2.new(1, 0, 0, 20), C.muted, Enum.Font.Gotham, 12)

-- slider dragging works for mouse and touch (one shared handler for every slider)
local activeSlider = nil

conns[#conns + 1] = UIS.InputChanged:Connect(function(input)
    if activeSlider and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
        activeSlider.move(input.Position.X)
    end
end)

conns[#conns + 1] = UIS.InputEnded:Connect(function(input)
    if activeSlider and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
        local s = activeSlider
        activeSlider = nil
        s.release()
    end
end)

local rowsById = {}
local tokenNumber = 0

addTokenRow = function(id)
    if rowsById[id] then return end
    emptyLabel.Visible = false
    tokenNumber = tokenNumber + 1

    local row = makeCard(prioList, UDim2.fromOffset(0, 0), UDim2.new(1, -8, 0, 64))
    row.LayoutOrder = 1000 - (priorities[id] or 50)

    -- token picture straight from the game
    local icon = new("ImageLabel", {
        Position = UDim2.fromOffset(12, 12),
        Size = UDim2.fromOffset(40, 40),
        BackgroundColor3 = C.panel2,
        BorderSizePixel = 0,
        Image = (id ~= "unknown") and id or "",
        ScaleType = Enum.ScaleType.Fit,
    }, row)
    round(icon, 10)

    local title = (id == "unknown") and "Other tokens" or ("Token " .. tokenNumber)
    makeText(row, title, UDim2.fromOffset(62, 12), UDim2.fromOffset(100, 18), C.text, Enum.Font.GothamBold, 13)
    makeText(row, (id == "unknown") and "no picture" or string.sub(id, -9), UDim2.fromOffset(62, 32), UDim2.fromOffset(100, 14), C.muted, Enum.Font.Gotham, 10)

    -- slider
    local track = new("Frame", {
        Position = UDim2.fromOffset(172, 28),
        Size = UDim2.new(1, -296, 0, 8),
        BackgroundColor3 = C.line,
        BorderSizePixel = 0,
    }, row)
    round(track, 4)

    local fill = new("Frame", {
        Size = UDim2.fromScale(0, 1),
        BackgroundColor3 = Color3.new(1, 1, 1),
        BorderSizePixel = 0,
    }, track)
    round(fill, 4)
    gradient(fill, C.accentHover, C.accent2, 0)

    local knob = new("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0, 0, 0.5, 0),
        Size = UDim2.fromOffset(20, 20),
        BackgroundColor3 = C.text,
        BorderSizePixel = 0,
    }, track)
    round(knob, 10)
    outline(knob, C.accent, 0)

    local valLabel = makeText(row, "50", UDim2.new(1, -118, 0, 0), UDim2.fromOffset(48, 64), C.accent, Enum.Font.GothamBlack, 16, Enum.TextXAlignment.Center)

    local function setVal(v, commit)
        v = math.clamp(math.floor(v + 0.5), 0, 100)
        priorities[id] = v
        fill.Size = UDim2.fromScale(v / 100, 1)
        knob.Position = UDim2.new(v / 100, 0, 0.5, 0)
        valLabel.Text = (v == 0) and "OFF" or tostring(v)
        valLabel.TextColor3 = (v == 0) and C.bad or C.accent
        if commit then
            row.LayoutOrder = 1000 - v
            savePriorities()
        end
    end
    setVal(priorities[id] or 50, false)

    local function fromX(x)
        local rel = (x - track.AbsolutePosition.X) / math.max(track.AbsoluteSize.X, 1)
        return math.clamp(rel, 0, 1) * 100
    end

    -- big invisible touch area around the slider
    local hit = new("TextButton", {
        Position = UDim2.new(0, -10, 0, -18),
        Size = UDim2.new(1, 20, 1, 36),
        BackgroundTransparency = 1,
        Text = "",
        AutoButtonColor = false,
    }, track)

    hit.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            prioList.ScrollingEnabled = false
            setVal(fromX(input.Position.X), false)
            activeSlider = {
                move = function(x) setVal(fromX(x), false) end,
                release = function()
                    setVal(priorities[id], true)
                    prioList.ScrollingEnabled = true
                end,
            }
        end
    end)

    -- quick buttons
    local offBtn = makeButton(row, "OFF", UDim2.new(1, -66, 0, 8), UDim2.fromOffset(54, 22), "danger")
    local maxBtn = makeButton(row, "MAX", UDim2.new(1, -66, 0, 34), UDim2.fromOffset(54, 22), "accent")
    offBtn.TextSize = 10
    maxBtn.TextSize = 10
    offBtn.MouseButton1Click:Connect(function() setVal(0, true) end)
    maxBtn.MouseButton1Click:Connect(function() setVal(100, true) end)

    rowsById[id] = { set = setVal }
end

local function setAllTokens(v)
    local n = 0
    for _, r in pairs(rowsById) do
        r.set(v, true)
        n = n + 1
    end
    if n == 0 then
        notify("No tokens seen yet", C.muted)
    else
        notify("All tokens set to " .. v, C.muted)
    end
end

chipZero.MouseButton1Click:Connect(function() setAllTokens(0) end)
chipMid.MouseButton1Click:Connect(function() setAllTokens(50) end)
chipMax.MouseButton1Click:Connect(function() setAllTokens(100) end)

-- rows for tokens loaded from the save file
for _, id in ipairs(tokenOrder) do
    addTokenRow(id)
end

--==================================================
-- FIELDS PAGE (fly to)
--==================================================
local Fields = makePage("fields")
pageHeader(Fields, "Fields", "Fly to any field with noclip on. It switches off when you land.")

local cancelBtn = makeButton(Fields, "CANCEL FLIGHT", UDim2.new(1, -116, 0, 0), UDim2.fromOffset(116, 26), "danger")
cancelBtn.TextSize = 11
cancelBtn.MouseButton1Click:Connect(function()
    if flying then
        cancelFlight()
        notify("Flight cancelled", C.muted)
    end
end)

local list = new("ScrollingFrame", {
    Position = UDim2.fromOffset(0, 50),
    Size = UDim2.new(1, 0, 1, -50),
    BackgroundTransparency = 1,
    BorderSizePixel = 0,
    ScrollBarThickness = 4,
    ScrollBarImageColor3 = C.line,
    CanvasSize = UDim2.new(0, 0, 0, 0),
    AutomaticCanvasSize = Enum.AutomaticSize.Y,
}, Fields)
new("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, list)

local function manualFly(spot)
    if flying or goingToField then
        notify("Already flying", C.bad)
        return
    end
    notify("Flying to " .. spot.name, C.accent)
    setStatus("Flying to " .. spot.name, C.accent)

    flyTo(spot.coords, function(result)
        if result == "arrived" then
            setStatus("Arrived at " .. spot.name, C.good)
        elseif result == "cancelled" then
            setStatus("Flight cancelled", C.muted)
        else
            setStatus("Character not found", C.bad)
        end
    end, spot.drop)
end

local function spotCard(spot, order)
    local card = makeCard(list, UDim2.fromOffset(0, 0), UDim2.new(1, -8, 0, 54))
    card.LayoutOrder = order

    local dot = new("Frame", {
        Position = UDim2.fromOffset(12, 15),
        Size = UDim2.fromOffset(4, 24),
        BackgroundColor3 = Color3.new(1, 1, 1),
        BorderSizePixel = 0,
    }, card)
    round(dot, 2)
    gradient(dot, C.accentHover, C.accent2, 90)

    makeText(card, spot.name, UDim2.fromOffset(28, 8), UDim2.new(1, -150, 0, 20), C.text, Enum.Font.GothamBold, 14)
    local coords = makeText(card, coordText(spot.coords), UDim2.fromOffset(28, 29), UDim2.new(1, -150, 0, 16), C.muted, Enum.Font.Gotham, 10)

    local go = makeButton(card, "FLY", UDim2.new(1, -92, 0.5, -15), UDim2.fromOffset(80, 30), "accent")
    go.MouseButton1Click:Connect(function() manualFly(spot) end)
    return coords
end

for i, f in ipairs(FIELDS) do
    spotCard(f, i)
end
baseCoordsLabel = spotCard(BASE_SPOT, #FIELDS + 1)

--==================================================
-- VIC PAGE (field hunt)
--==================================================
local Vic = makePage("vic")
pageHeader(Vic, "Vicious hunt", "Pick a field to go to, or let hunt mode cycle through them all")

setHuntUI = toggleRow(Vic, 50, "Hunt mode", "Visits each field in turn while farming", function(on)
    State.hunt = on
    if on then
        huntNext = tick() + CFG.hunt
        notify("Hunt started", C.good)
        if not State.farm then
            setFarmUI(true)
        end
    else
        notify("Hunt stopped", C.muted)
    end
end)

local timeLabel
timeLabel = stepper(Vic, 98, "Time per field", CFG.hunt .. "s", function(d)
    CFG.hunt = math.clamp(CFG.hunt + d * 5, 10, 180)
    timeLabel.Text = CFG.hunt .. "s"
    saveConfig()
end)

makeText(Vic, "GO TO A SPECIFIC FIELD", UDim2.fromOffset(0, 148), UDim2.new(1, 0, 0, 14), C.muted, Enum.Font.GothamBold, 10)

-- go to one field and farm it (stops hunt mode). If auto farm is off it just flies there.
local function pickField(i)
    CFG.field = i
    if State.hunt then
        setHuntUI(false)
    end
    if State.farm then
        retarget()
        notify("Going to " .. FIELDS[i].name, C.accent)
    else
        refreshField()
        saveConfig()
        manualFly(FIELDS[i])
    end
end

for i, f in ipairs(FIELDS) do
    local col = (i - 1) % 3
    local row = math.floor((i - 1) / 3)
    local b = makeButton(
        Vic,
        f.name,
        UDim2.new(col / 3, (col == 0) and 0 or (col * 3), 0, 166 + row * 44),
        UDim2.new(1 / 3, -6, 0, 38)
    )
    b.TextSize = 13
    b.MouseButton1Click:Connect(function() pickField(i) end)
    vicButtons[i] = b
end
refreshField()

local skipBtn = makeButton(Vic, "SKIP TO NEXT FIELD", UDim2.fromOffset(0, 258), UDim2.new(1, 0, 0, 34), "accent")
skipBtn.MouseButton1Click:Connect(function()
    if not State.hunt then
        notify("Turn hunt mode on first", C.bad)
        return
    end
    CFG.field = CFG.field % #FIELDS + 1
    notify("Hunt: " .. FIELDS[CFG.field].name, C.accent)
    retarget()
end)

UI.huntInfo = makeText(Vic, "Hunt is off", UDim2.fromOffset(0, 298), UDim2.new(1, 0, 0, 18), C.text, Enum.Font.GothamMedium, 12)

--==================================================
-- SPEED PAGE
--==================================================
local Speed = makePage("speed")
pageHeader(Speed, "Movement speed", "Normal walk speed is 16")

setSpeedUI = toggleRow(Speed, 50, "Speed boost", "Applies the walk speed below", function(on)
    State.speedOn = on
    applySpeed()
    notify(on and ("Speed " .. CFG.walkBoost) or "Speed back to normal", on and C.good or C.muted)
end)

local function setWalk(v)
    CFG.walkBoost = math.clamp(v, 16, 200)
    if UI.walkVal then UI.walkVal.Text = tostring(CFG.walkBoost) end
    if State.speedOn then applySpeed() end
    saveConfig()
end

UI.walkVal = stepper(Speed, 98, "Walk speed", tostring(CFG.walkBoost), function(d)
    setWalk(CFG.walkBoost + d * 10)
end)

local presets = { 50, 100, 150, 200 }
for i, v in ipairs(presets) do
    local b = makeButton(
        Speed,
        tostring(v),
        UDim2.new((i - 1) / #presets, (i == 1) and 0 or 3, 0, 148),
        UDim2.new(1 / #presets, -5, 0, 34)
    )
    b.MouseButton1Click:Connect(function() setWalk(v) end)
end

local farmSpeedLabel
farmSpeedLabel = stepper(Speed, 194, "Farm speed", tostring(CFG.farmSpeed), function(d)
    CFG.farmSpeed = math.clamp(CFG.farmSpeed + d * 10, 16, 200)
    farmSpeedLabel.Text = tostring(CFG.farmSpeed)
    if State.farm then applySpeed() end
    saveConfig()
end)

makeText(Speed, "Farm speed is how fast you walk to tokens while auto farm is on.", UDim2.fromOffset(0, 246), UDim2.new(1, 0, 0, 16), C.muted, Enum.Font.Gotham, 11)
makeText(Speed, "High speeds are easier for the game to notice. Try 50 to 80 first.", UDim2.fromOffset(0, 264), UDim2.new(1, 0, 0, 16), C.muted, Enum.Font.Gotham, 11)

--==================================================
-- SETTINGS PAGE
--==================================================
local Settings = makePage("settings")
pageHeader(Settings, "Settings", "Tune how the farm moves. Saved automatically.")

local setScroll = new("ScrollingFrame", {
    Position = UDim2.fromOffset(0, 50),
    Size = UDim2.new(1, 0, 1, -50),
    BackgroundTransparency = 1,
    BorderSizePixel = 0,
    ScrollBarThickness = 3,
    ScrollBarImageColor3 = C.line,
    CanvasSize = UDim2.new(0, 0, 0, 300),
}, Settings)

local flyLabel
flyLabel = stepper(setScroll, 0, "Fly speed", tostring(CFG.flySpeed), function(d)
    CFG.flySpeed = math.clamp(CFG.flySpeed + d * 20, 60, 400)
    flyLabel.Text = tostring(CFG.flySpeed)
    saveConfig()
end)

local radiusLabel
radiusLabel = stepper(setScroll, 48, "Field radius", tostring(CFG.farmRadius), function(d)
    CFG.farmRadius = math.clamp(CFG.farmRadius + d * 5, 10, 60)
    radiusLabel.Text = tostring(CFG.farmRadius)
    saveConfig()
end)

local rangeLabel
rangeLabel = stepper(setScroll, 96, "Token range", tostring(CFG.tokenRange), function(d)
    CFG.tokenRange = math.clamp(CFG.tokenRange + d * 10, 30, 150)
    rangeLabel.Text = tostring(CFG.tokenRange)
    saveConfig()
end)

local patternLabel
patternLabel = selectorRow(setScroll, 144, "Path pattern", CFG.pattern, function(d)
    local idx = 1
    for i, p in ipairs(PATTERNS) do
        if p == CFG.pattern then idx = i end
    end
    idx = (idx - 1 + d) % #PATTERNS + 1
    CFG.pattern = PATTERNS[idx]
    patternLabel.Text = CFG.pattern
    saveConfig()
end)

toggleRow(setScroll, 192, "Auto honey", "Go to the hive when the pollen bag is full", function(on)
    CFG.honey = on
    saveConfig()
end, CFG.honey)

toggleRow(setScroll, 240, "Touch tokens", "Grab nearby tokens without moving (if supported)", function(on)
    CFG.remoteTouch = on
    saveConfig()
end, CFG.remoteTouch)

--==================================================
-- HOME BUTTONS + STATS
--==================================================
homeStart.MouseButton1Click:Connect(function()
    setFarmUI(true)
end)

homeStop.MouseButton1Click:Connect(function()
    setHuntUI(false)
    setFarmUI(false)
    setDigUI(false)
    setBubbleUI(false)
    notify("Everything stopped", C.muted)
end)

-- fps counter
local fpsFrames, fpsStart = 0, tick()
local fpsConn
fpsConn = RunService.Heartbeat:Connect(function()
    if not GUI.Parent then
        fpsConn:Disconnect()
        return
    end
    fpsFrames = fpsFrames + 1
end)

task.spawn(function()
    while GUI.Parent do
        task.wait(0.5)

        local now = tick()
        fpsLabel.Text = math.floor(fpsFrames / math.max(now - fpsStart, 0.01) + 0.5) .. " FPS"
        fpsFrames, fpsStart = 0, now

        statField.Text = FIELDS[CFG.field].name

        if flying then
            statState.Text = "FLYING"
        elseif State.farm then
            statState.Text = (mode == "hive") and "AT HIVE" or "FARMING"
        else
            statState.Text = "IDLE"
        end

        local hum = getHum()
        statSpeed.Text = hum and tostring(math.floor(hum.WalkSpeed + 0.5)) or "-"

        statTime.Text = clockText(Stats.farmTime)
        statCollected.Text = tostring(Stats.collected)
        local mins = Stats.farmTime / 60
        statRate.Text = (mins > 0.2) and tostring(math.floor(Stats.collected / mins + 0.5)) or "-"
    end
end)

--==================================================
-- WINDOW CONTROLS
--==================================================
-- dragging (mouse and touch)
local dragging = false
local dragStart, startPos

Header.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        dragging = true
        dragStart = input.Position
        startPos = Main.Position
    end
end)

conns[#conns + 1] = UIS.InputChanged:Connect(function(input)
    if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
        local delta = input.Position - dragStart
        Main.Position = UDim2.new(
            startPos.X.Scale, startPos.X.Offset + delta.X,
            startPos.Y.Scale, startPos.Y.Offset + delta.Y
        )
    end
end)

conns[#conns + 1] = UIS.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        dragging = false
    end
end)

-- minimize
local minimized = false
MinBtn.MouseButton1Click:Connect(function()
    minimized = not minimized
    Body.Visible = not minimized
    TweenService:Create(Main, TweenInfo.new(0.2, Enum.EasingStyle.Quad), {
        Size = minimized and UDim2.fromOffset(WIN_W, 60) or UDim2.fromOffset(WIN_W, WIN_H),
    }):Play()
end)

-- close
CloseBtn.MouseButton1Click:Connect(function()
    State.farm = false
    State.dig = false
    State.bubble = false
    State.hunt = false
    State.speedOn = false
    applySpeed()
    cancelFlight()
    stopNoclip()
    for _, c in ipairs(conns) do
        pcall(function() c:Disconnect() end)
    end
    GUI:Destroy()
end)

-- floating N button (phones have no keyboard)
local Fab = new("TextButton", {
    AnchorPoint = Vector2.new(1, 0.5),
    Position = UDim2.new(1, -12, 0.35, 0),
    Size = UDim2.fromOffset(46, 46),
    BackgroundColor3 = Color3.new(1, 1, 1),
    Text = "N",
    TextColor3 = C.bg,
    Font = Enum.Font.GothamBlack,
    TextSize = 19,
    AutoButtonColor = false,
    ZIndex = 30,
    Visible = false,
}, GUI)
round(Fab, 23)
gradient(Fab, C.accentHover, C.accent2, 45)
outline(Fab, C.bg, 0.2, 2)

local uiReady = false

Fab.MouseButton1Click:Connect(function()
    if uiReady then
        Main.Visible = not Main.Visible
    end
end)

-- RightShift also hides / shows the window (PC)
conns[#conns + 1] = UIS.InputBegan:Connect(function(input)
    if uiReady and input.KeyCode == Enum.KeyCode.RightShift then
        Main.Visible = not Main.Visible
    end
end)

pcall(function()
    conns[#conns + 1] = workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
        local sc = Main:FindFirstChildOfClass("UIScale")
        if uiReady and sc then
            sc.Scale = fitScale()
        end
    end)
end)

switchTab("home")

--==================================================
-- LOADING SCREEN
--==================================================
task.spawn(function()
    local L = new("Frame", {
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = C.bg,
        BorderSizePixel = 0,
        Active = true,
        ZIndex = 50,
    }, GUI)
    new("UIGradient", {
        Rotation = 90,
        Color = ColorSequence.new(Color3.fromRGB(26, 24, 34), Color3.fromRGB(9, 10, 13)),
    }, L)

    -- floating sparks
    local alive = true
    task.spawn(function()
        while alive and L.Parent do
            local size = math.random(4, 10)
            local x = math.random()
            local p = new("Frame", {
                AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.new(x, 0, 1.05, 0),
                Size = UDim2.fromOffset(size, size),
                BackgroundColor3 = (math.random() > 0.5) and C.accent or C.accent2,
                BackgroundTransparency = 0.55,
                BorderSizePixel = 0,
                ZIndex = 50,
            }, L)
            round(p, size)
            local t = math.random(25, 45) / 10
            TweenService:Create(p, TweenInfo.new(t, Enum.EasingStyle.Linear), {
                Position = UDim2.new(x, 0, -0.05, 0),
                BackgroundTransparency = 1,
            }):Play()
            task.delay(t, function() p:Destroy() end)
            task.wait(0.1)
        end
    end)

    -- spinning ring with the logo letter inside
    local ring = new("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.3),
        Size = UDim2.fromOffset(78, 78),
        BackgroundTransparency = 1,
        ZIndex = 51,
    }, L)
    round(ring, 39)
    local ringStroke = new("UIStroke", { Thickness = 5, Color = Color3.new(1, 1, 1) }, ring)
    local ringGrad = new("UIGradient", {
        Color = ColorSequence.new(C.accentHover, C.accent2),
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0),
            NumberSequenceKeypoint.new(0.55, 0.1),
            NumberSequenceKeypoint.new(0.56, 1),
            NumberSequenceKeypoint.new(1, 1),
        }),
    }, ringStroke)
    TweenService:Create(ringGrad, TweenInfo.new(1.1, Enum.EasingStyle.Linear, Enum.EasingDirection.In, -1), { Rotation = 360 }):Play()

    new("TextLabel", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        Text = "N",
        TextColor3 = C.accent,
        Font = Enum.Font.GothamBlack,
        TextSize = 34,
        ZIndex = 52,
    }, ring)

    local title = new("TextLabel", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.46),
        Size = UDim2.fromOffset(520, 70),
        BackgroundTransparency = 1,
        Text = HUB_NAME,
        TextColor3 = Color3.new(1, 1, 1),
        Font = Enum.Font.GothamBlack,
        TextSize = 62,
        ZIndex = 51,
    }, L)
    gradient(title, C.accentHover, C.accent2, 0)

    new("TextLabel", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.54),
        Size = UDim2.fromOffset(420, 20),
        BackgroundTransparency = 1,
        Text = TAGLINE .. "   " .. VERSION,
        TextColor3 = C.muted,
        Font = Enum.Font.GothamMedium,
        TextSize = 13,
        ZIndex = 51,
    }, L)

    local track = new("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.64),
        Size = UDim2.fromOffset(340, 8),
        BackgroundColor3 = C.panel2,
        BorderSizePixel = 0,
        ZIndex = 51,
    }, L)
    round(track, 4)

    local fill = new("Frame", {
        Size = UDim2.fromScale(0, 1),
        BackgroundColor3 = Color3.new(1, 1, 1),
        BorderSizePixel = 0,
        ZIndex = 52,
    }, track)
    round(fill, 4)
    gradient(fill, C.accentHover, C.accent2, 0)

    local stat = new("TextLabel", {
        AnchorPoint = Vector2.new(0, 0),
        Position = UDim2.new(0.5, -170, 0.64, 14),
        Size = UDim2.fromOffset(260, 18),
        BackgroundTransparency = 1,
        Text = "Starting...",
        TextColor3 = C.text,
        Font = Enum.Font.GothamMedium,
        TextSize = 12,
        TextXAlignment = Enum.TextXAlignment.Left,
        ZIndex = 51,
    }, L)

    local pct = new("TextLabel", {
        Position = UDim2.new(0.5, 90, 0.64, 14),
        Size = UDim2.fromOffset(80, 18),
        BackgroundTransparency = 1,
        Text = "0%",
        TextColor3 = C.accent,
        Font = Enum.Font.GothamBold,
        TextSize = 12,
        TextXAlignment = Enum.TextXAlignment.Right,
        ZIndex = 51,
    }, L)

    local tipLabel = new("TextLabel", {
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0.64, 50),
        Size = UDim2.fromOffset(420, 18),
        BackgroundTransparency = 1,
        Text = "",
        TextColor3 = C.muted,
        Font = Enum.Font.Gotham,
        TextSize = 12,
        ZIndex = 51,
    }, L)

    local steps = {
        "Loading modules...",
        "Reading the map...",
        "Finding your fields...",
        "Calibrating the farm...",
        "Ready",
    }
    local tips = {
        "Tip: set a token to 0 in Token Priority to ignore it.",
        "Tip: stand on your hive pad and tap SET BASE.",
        "Tip: Hunt mode cycles every field for the Vicious Bee.",
        "Tip: tap the N button to hide or show the menu.",
        "Tip: your settings save automatically.",
    }

    local lastStep = 0
    for i = 0, 100 do
        fill.Size = UDim2.fromScale(i / 100, 1)
        pct.Text = i .. "%"
        local stepIdx = math.min(#steps, math.floor(i / 100 * #steps) + 1)
        if stepIdx ~= lastStep then
            lastStep = stepIdx
            stat.Text = steps[stepIdx]
            tipLabel.Text = tips[stepIdx]
        end
        task.wait(0.028)
    end
    task.wait(0.25)

    -- fade out
    alive = false
    for _, d in ipairs(L:GetDescendants()) do
        if d:IsA("TextLabel") then
            TweenService:Create(d, TweenInfo.new(0.4), { TextTransparency = 1 }):Play()
        elseif d:IsA("Frame") then
            TweenService:Create(d, TweenInfo.new(0.4), { BackgroundTransparency = 1 }):Play()
        elseif d:IsA("UIStroke") then
            TweenService:Create(d, TweenInfo.new(0.4), { Transparency = 1 }):Play()
        end
    end
    TweenService:Create(L, TweenInfo.new(0.4), { BackgroundTransparency = 1 }):Play()
    task.wait(0.45)
    L:Destroy()

    -- show the window
    local scale = Main:FindFirstChildOfClass("UIScale")
    local target = fitScale()
    scale.Scale = target * 0.88
    Main.Visible = true
    Fab.Visible = true
    TweenService:Create(scale, TweenInfo.new(0.4, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = target }):Play()
    uiReady = true
    notify(HUB_NAME .. " ready", C.accent)
end)

print("[" .. HUB_NAME .. "] " .. VERSION .. " LOADED")

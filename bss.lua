--==================================================
-- HIVEMIND | Bee Swarm toolkit | v5.0
--==================================================

local Players = game:GetService("Players")
local CoreGui = game:GetService("CoreGui")
local UIS = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local VirtualInputManager
pcall(function()
    VirtualInputManager = game:GetService("VirtualInputManager")
end)

local Player = Players.LocalPlayer
local VERSION = "v5.1"

print("[HIVEMIND] loading...")

--==================================================
-- THEME
--==================================================
local C = {
    bg = Color3.fromRGB(13, 14, 18),
    side = Color3.fromRGB(17, 18, 23),
    panel = Color3.fromRGB(23, 25, 32),
    panel2 = Color3.fromRGB(32, 35, 44),
    line = Color3.fromRGB(46, 50, 62),
    text = Color3.fromRGB(240, 242, 245),
    muted = Color3.fromRGB(128, 135, 150),
    accent = Color3.fromRGB(255, 190, 52),
    accentHover = Color3.fromRGB(255, 213, 112),
    good = Color3.fromRGB(100, 225, 145),
    bad = Color3.fromRGB(255, 105, 105),
}

--==================================================
-- SETTINGS (change these if you want)
--==================================================
local SETTINGS = {
    flySpeed = 190,     -- studs per second when flying
    farmRadius = 25,    -- how far from the field centre it wanders
    tokenRange = 70,    -- how far from the field centre it looks for tokens
    bubbleRange = 60,   -- how far it looks for bubbles
    maxPerPass = 8,     -- tokens touched per pass (only if your executor supports it)
    remoteTouch = true, -- touch nearby tokens without moving (needs firetouchinterest)
    landWait = 1.5,     -- seconds to wait after landing
}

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

-- Token priority, first = most wanted.
-- Easiest way to fill this: stand next to a token and press ADD TOKEN on the FARM tab.
-- The finished list prints in the console (F9) so you can paste it here and keep it.
local PRIORITY_IDS = {
    -- "rbxassetid://0000000",
}

--==================================================
-- STATE
--==================================================
local State = { farm = false, dig = false, bubble = false, hunt = false, speedOn = false }
local speedValue = 50
local farmSpeed = 60 -- walk speed used while auto farming
local farmFieldIdx = 1
local farmOrigin = nil
local mode = "field" -- "field" = farming, "hive" = going to / making honey
local goingToField = false
local hiveStart = 0
local huntSeconds = 30
local huntNext = 0

local flying = false
local currentTween
local noclipConn
local conns = {}

-- UI references that logic needs (filled in later)
local statusLabel, fieldNameLabel, huntInfo, speedValLabel
local lastStatus = ""
local notify = function() end

local function setStatus(str, color)
    if str == lastStatus then return end
    lastStatus = str
    if statusLabel then
        statusLabel.Text = "● " .. str
        statusLabel.TextColor3 = color or C.muted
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
    for _, name in ipairs({ "Hivemind", "TPAimbot" }) do
        pcall(function()
            local old = holder:FindFirstChild(name)
            if old then old:Destroy() end
        end)
    end
end

local GUI = Instance.new("ScreenGui")
GUI.Name = "Hivemind"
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
    local duration = math.max(distance / SETTINGS.flySpeed, 0.1)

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

        task.wait(SETTINGS.landWait)
        goingToField = false
        if after then after() end
    end, spot.drop)
end

--==================================================
-- TOKENS
--==================================================
local tried = setmetatable({}, { __mode = "k" })
local idCache = setmetatable({}, { __mode = "k" })

local function getTokenId(part)
    local cached = idCache[part]
    if cached ~= nil then
        return cached or nil
    end
    for _, d in ipairs(part:GetChildren()) do
        if d:IsA("Decal") or d:IsA("Texture") then
            idCache[part] = d.Texture
            return d.Texture
        end
    end
    return nil
end

local function rankOf(id)
    for i, v in ipairs(PRIORITY_IDS) do
        if v == id then return i end
    end
    return #PRIORITY_IDS + 1 -- tokens not in your list come last
end

-- tokens in range, best first (priority list order, then closest)
local function getTokens(center, range, fromPos)
    local list = {}
    local folder = workspace:FindFirstChild("Collectibles")
    if not folder then return list end

    local now = tick()
    for _, p in ipairs(folder:GetChildren()) do
        if p:IsA("BasePart") and (p.Position - center).Magnitude <= range then
            local t = tried[p]
            if not t or now - t > 1.2 then
                list[#list + 1] = {
                    part = p,
                    rank = rankOf(getTokenId(p)),
                    dist = (p.Position - fromPos).Magnitude,
                }
            end
        end
    end

    table.sort(list, function(a, b)
        if a.rank ~= b.rank then return a.rank < b.rank end
        return a.dist < b.dist
    end)
    return list
end

local function hasToken(center, range)
    local folder = workspace:FindFirstChild("Collectibles")
    if not folder then return false end
    local now = tick()
    for _, p in ipairs(folder:GetChildren()) do
        if p:IsA("BasePart") and (p.Position - center).Magnitude <= range then
            local t = tried[p]
            if not t or now - t > 1.2 then
                return true
            end
        end
    end
    return false
end

local function nearestToken(fromPos, range)
    local folder = workspace:FindFirstChild("Collectibles")
    if not folder then return nil end
    local best, bestDist
    for _, p in ipairs(folder:GetChildren()) do
        if p:IsA("BasePart") then
            local d = (p.Position - fromPos).Magnitude
            if d <= range and (not best or d < bestDist) then
                best, bestDist = p, d
            end
        end
    end
    return best
end

-- walk to one token (no teleporting). Stops when we reach it, it disappears, or time runs out.
local function chaseToken(hum, root, token, timeout)
    tried[token] = tick()
    local t0 = tick()
    while token.Parent and State.farm and not flying and tick() - t0 < timeout do
        local pos = token.Position
        local flat = Vector3.new(root.Position.X - pos.X, 0, root.Position.Z - pos.Z).Magnitude
        local dy = pos.Y - root.Position.Y
        if flat < 3 and math.abs(dy) < 8 then break end
        if dy > 4 and flat < 12 then hum.Jump = true end -- token is up in the air
        hum:MoveTo(pos)
        task.wait(0.03)
    end
end

local function collectPass(root, hum, list)
    -- optional: touch nearby tokens without moving at all
    if SETTINGS.remoteTouch and firetouchinterest then
        for i = 1, math.min(#list, SETTINGS.maxPerPass) do
            local e = list[i]
            if e.part.Parent and e.dist <= 40 then
                pcall(function()
                    firetouchinterest(root, e.part, 0)
                    firetouchinterest(root, e.part, 1)
                end)
            end
        end
    end

    -- then walk to the best token
    local first = list[1].part
    if first.Parent then
        chaseToken(hum, root, first, 1.5)
    end
end

-- walk to a spot, stopping early if a token shows up or farming is turned off
local function walkTo(hum, root, pos, timeout)
    hum:MoveTo(pos)
    local t0 = tick()
    local i = 0
    repeat
        task.wait(0.05)
        i = i + 1
        if i % 4 == 0 and farmOrigin and hasToken(farmOrigin, SETTINGS.tokenRange) then
            return
        end
        local flat = Vector3.new(root.Position.X - pos.X, 0, root.Position.Z - pos.Z).Magnitude
    until flat < 4 or tick() - t0 > timeout or not State.farm or flying
end

local function printList()
    local items = {}
    for _, v in ipairs(PRIORITY_IDS) do
        items[#items + 1] = '"' .. v .. '"'
    end
    print("[HIVEMIND] PRIORITY_IDS = { " .. table.concat(items, ", ") .. " }")
end

--==================================================
-- FARM ROUTES (field <-> hive)
--==================================================
local vicButtons = {}

local function refreshField()
    if fieldNameLabel then
        fieldNameLabel.Text = FIELDS[farmFieldIdx].name
    end
    for i, b in pairs(vicButtons) do
        b.TextColor3 = (i == farmFieldIdx) and C.accent or C.text
    end
end

local goToField, goToBase

goToField = function()
    mode = "field"
    farmOrigin = nil
    local f = FIELDS[farmFieldIdx]
    flyToLocation(f, function()
        local root = getRoot()
        if State.farm and root then
            farmOrigin = root.Position
            huntNext = tick() + huntSeconds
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

-- switch to a different field (used by the arrows and by the hunt)
local function retarget()
    refreshField()
    farmOrigin = nil
    huntNext = tick() + huntSeconds
    if State.farm then
        local wait = goingToField and 0.4 or 0
        if goingToField then cancelFlight() end
        task.delay(wait, function()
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
    if State.speedOn then v = speedValue end
    if State.farm and mode == "field" and farmOrigin then
        v = math.max(v, farmSpeed)
    end
    return v
end

local function applySpeed()
    local hum = getHum()
    if hum then
        hum.WalkSpeed = desiredSpeed()
    end
end

local function setSpeed(v)
    speedValue = math.clamp(v, 16, 200)
    if speedValLabel then
        speedValLabel.Text = tostring(speedValue)
    end
    if State.speedOn then applySpeed() end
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
            print("[HIVEMIND] bubble candidate:", d:GetFullName())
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
                        if dist <= SETTINGS.bubbleRange and (not best or dist < bestDist) then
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

-- AUTO FARM
task.spawn(function()
    while GUI.Parent do
        task.wait(0.03)
        local root = getRoot()
        local hum = getHum()

        if State.farm and root and hum and hum.Health > 0 and not flying and mode == "field" then
            -- died or got moved far away? fly back to the field
            if farmOrigin and (root.Position - farmOrigin).Magnitude > 150 then
                farmOrigin = nil
            end

            if not farmOrigin then
                if not goingToField then
                    goToField()
                end
            else
                local list = getTokens(farmOrigin, SETTINGS.tokenRange, root.Position)
                if #list > 0 then
                    setStatus("Collecting tokens", C.accent)
                    collectPass(root, hum, list)
                else
                    setStatus("Farming " .. FIELDS[farmFieldIdx].name, C.good)
                    local angle = math.random() * math.pi * 2
                    local dist = math.random() * SETTINGS.farmRadius
                    local spot = farmOrigin + Vector3.new(math.cos(angle) * dist, 0, math.sin(angle) * dist)
                    walkTo(hum, root, spot, 2)
                end
            end
        end
    end
end)

-- HONEY WATCHER: reads on-screen messages and switches between the field and the hive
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
    local pg = Player:FindFirstChild("PlayerGui")
    if not pg then return false end

    for _, d in ipairs(pg:GetDescendants()) do
        if d:IsA("TextLabel") or d:IsA("TextButton") then
            local t = d.Text or ""
            if t ~= "" and not d:IsDescendantOf(GUI) then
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

local function pressE()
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
        if State.farm and not flying and not goingToField then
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
                farmFieldIdx = farmFieldIdx % #FIELDS + 1
                notify("Hunt: " .. FIELDS[farmFieldIdx].name .. " (" .. farmFieldIdx .. "/" .. #FIELDS .. ")", C.accent)
                retarget()
            end
        end

        if huntInfo then
            if State.hunt then
                local left = math.max(0, math.floor(huntNext - tick()))
                huntInfo.Text = "Now: " .. FIELDS[farmFieldIdx].name .. "    |    next in " .. left .. "s    |    field " .. farmFieldIdx .. "/" .. #FIELDS
            else
                huntInfo.Text = "Hunt is off"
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

local function outline(o, color, transparency)
    return new("UIStroke", {
        Color = color or C.line,
        Transparency = transparency or 0,
        Thickness = 1,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
    }, o)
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

-- style: nil (normal), "accent", or "danger"
local function makeButton(parent, str, pos, size, style)
    local base = (style == "accent") and C.accent or C.panel2
    local hover = (style == "accent") and C.accentHover or C.line
    local textColor = C.text
    if style == "accent" then textColor = C.bg end
    if style == "danger" then textColor = C.bad end

    local b = new("TextButton", {
        Position = pos,
        Size = size,
        BackgroundColor3 = base,
        Text = str,
        TextColor3 = textColor,
        Font = Enum.Font.GothamBold,
        TextSize = 12,
        AutoButtonColor = false,
        BorderSizePixel = 0,
    }, parent)
    round(b, 8)

    b.MouseEnter:Connect(function()
        TweenService:Create(b, TweenInfo.new(0.12), { BackgroundColor3 = hover }):Play()
    end)
    b.MouseLeave:Connect(function()
        TweenService:Create(b, TweenInfo.new(0.12), { BackgroundColor3 = base }):Play()
    end)
    return b
end

-- a row with a title, a description and an on/off switch. Returns a setter: set(true/false)
local function toggleRow(parent, y, title, desc, onChange)
    local row = new("Frame", {
        Position = UDim2.fromOffset(0, y),
        Size = UDim2.new(1, 0, 0, 46),
        BackgroundColor3 = C.panel,
        BorderSizePixel = 0,
    }, parent)
    round(row, 10)

    makeText(row, title, UDim2.fromOffset(14, 6), UDim2.new(1, -90, 0, 18), C.text, Enum.Font.GothamBold, 13)
    makeText(row, desc, UDim2.fromOffset(14, 24), UDim2.new(1, -90, 0, 16), C.muted, Enum.Font.Gotham, 10)

    local track = new("Frame", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -14, 0.5, 0),
        Size = UDim2.fromOffset(44, 24),
        BackgroundColor3 = C.line,
        BorderSizePixel = 0,
    }, row)
    round(track, 12)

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
    local function set(v)
        if v == on then return end
        on = v
        TweenService:Create(track, TweenInfo.new(0.15), { BackgroundColor3 = on and C.accent or C.line }):Play()
        TweenService:Create(knob, TweenInfo.new(0.15), {
            Position = on and UDim2.fromOffset(23, 3) or UDim2.fromOffset(3, 3),
            BackgroundColor3 = on and C.bg or C.text,
        }):Play()
        if onChange then onChange(on) end
    end

    hit.MouseButton1Click:Connect(function() set(not on) end)
    return set
end

-- a row with - value + buttons. Returns the value label.
local function stepper(parent, y, title, initial, onStep)
    local row = new("Frame", {
        Position = UDim2.fromOffset(0, y),
        Size = UDim2.new(1, 0, 0, 46),
        BackgroundColor3 = C.panel,
        BorderSizePixel = 0,
    }, parent)
    round(row, 10)

    makeText(row, title, UDim2.fromOffset(14, 0), UDim2.new(0.5, 0, 1, 0), C.text, Enum.Font.GothamBold, 13)

    local minus = makeButton(row, "-", UDim2.new(1, -164, 0.5, -14), UDim2.fromOffset(32, 28))
    local val = makeText(row, initial, UDim2.new(1, -126, 0, 0), UDim2.fromOffset(80, 46), C.accent, Enum.Font.GothamBold, 15, Enum.TextXAlignment.Center)
    local plus = makeButton(row, "+", UDim2.new(1, -44, 0.5, -14), UDim2.fromOffset(32, 28), "accent")

    minus.MouseButton1Click:Connect(function() onStep(-1) end)
    plus.MouseButton1Click:Connect(function() onStep(1) end)
    return val
end

local function pageHeader(page, title, subtitle)
    makeText(page, title, UDim2.fromOffset(0, 0), UDim2.new(1, 0, 0, 26), C.text, Enum.Font.GothamBold, 20)
    makeText(page, subtitle, UDim2.fromOffset(0, 26), UDim2.new(1, 0, 0, 16), C.muted, Enum.Font.Gotham, 11)
end

local function coordText(v)
    return string.format("%.0f, %.0f, %.0f", v.X, v.Y, v.Z)
end

--==================================================
-- MAIN WINDOW
--==================================================
local Main = new("Frame", {
    Name = "Main",
    AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.fromScale(0.5, 0.5),
    Size = UDim2.fromOffset(660, 430),
    BackgroundColor3 = C.bg,
    BorderSizePixel = 0,
    ClipsDescendants = true,
    Visible = false,
}, GUI)
round(Main, 16)
outline(Main, C.accent, 0.75)
new("UIScale", { Scale = 1 }, Main)

-- header
local Header = new("Frame", {
    Size = UDim2.new(1, 0, 0, 56),
    BackgroundColor3 = C.panel,
    BorderSizePixel = 0,
}, Main)
round(Header, 16)
new("Frame", {
    Position = UDim2.fromOffset(0, 40),
    Size = UDim2.new(1, 0, 0, 16),
    BackgroundColor3 = C.panel,
    BorderSizePixel = 0,
}, Header)

local accentLine = new("Frame", {
    Position = UDim2.fromOffset(0, 56),
    Size = UDim2.new(1, 0, 0, 2),
    BackgroundColor3 = C.accent,
    BorderSizePixel = 0,
}, Main)
new("UIGradient", {
    Transparency = NumberSequence.new({
        NumberSequenceKeypoint.new(0, 0),
        NumberSequenceKeypoint.new(1, 1),
    }),
}, accentLine)

local logo = new("Frame", {
    Position = UDim2.fromOffset(18, 15),
    Size = UDim2.fromOffset(26, 26),
    BackgroundColor3 = C.accent,
    BorderSizePixel = 0,
}, Header)
round(logo, 8)
makeText(logo, "H", UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), C.bg, Enum.Font.GothamBlack, 15, Enum.TextXAlignment.Center)

makeText(Header, "HIVEMIND", UDim2.fromOffset(54, 9), UDim2.fromOffset(200, 24), C.text, Enum.Font.GothamBlack, 19)
makeText(Header, "BEE SWARM TOOLKIT  " .. VERSION, UDim2.fromOffset(55, 32), UDim2.fromOffset(240, 14), C.muted, Enum.Font.GothamMedium, 10)

local MinBtn = makeButton(Header, "-", UDim2.new(1, -88, 0, 12), UDim2.fromOffset(32, 32))
local CloseBtn = makeButton(Header, "x", UDim2.new(1, -50, 0, 12), UDim2.fromOffset(32, 32), "danger")

-- body (sidebar + content + footer)
local Body = new("Frame", {
    Position = UDim2.fromOffset(0, 58),
    Size = UDim2.new(1, 0, 1, -58),
    BackgroundTransparency = 1,
}, Main)

local Sidebar = new("Frame", {
    Size = UDim2.new(0, 150, 1, -30),
    BackgroundColor3 = C.side,
    BorderSizePixel = 0,
}, Body)

local Content = new("Frame", {
    Position = UDim2.fromOffset(166, 12),
    Size = UDim2.new(1, -182, 1, -52),
    BackgroundTransparency = 1,
}, Body)

local Footer = new("Frame", {
    Position = UDim2.new(0, 0, 1, -30),
    Size = UDim2.new(1, 0, 0, 30),
    BackgroundColor3 = C.panel,
    BorderSizePixel = 0,
}, Body)

statusLabel = makeText(Footer, "● Idle", UDim2.fromOffset(14, 0), UDim2.new(0.7, 0, 1, 0), C.muted, Enum.Font.GothamMedium, 11)
makeText(Footer, "RightShift = hide", UDim2.new(1, -150, 0, 0), UDim2.fromOffset(136, 30), C.muted, Enum.Font.Gotham, 10, Enum.TextXAlignment.Right)

-- toast notifications
local toast = new("TextLabel", {
    AnchorPoint = Vector2.new(0.5, 1),
    Position = UDim2.new(0.5, 0, 1, -28),
    Size = UDim2.fromOffset(300, 36),
    BackgroundColor3 = C.panel,
    Text = "",
    TextColor3 = C.text,
    Font = Enum.Font.GothamBold,
    TextSize = 13,
    Visible = false,
    ZIndex = 20,
}, GUI)
round(toast, 10)
outline(toast, C.accent, 0.5)

local toastId = 0
notify = function(str, color)
    toastId = toastId + 1
    local mine = toastId
    toast.Text = str
    toast.TextColor3 = color or C.text
    toast.Visible = true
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
    for tid, t in pairs(tabButtons) do
        local on = (tid == id)
        t.bar.Visible = on
        t.label.TextColor3 = on and C.accent or C.muted
        TweenService:Create(t.btn, TweenInfo.new(0.15), { BackgroundTransparency = on and 0 or 1 }):Play()
    end
end

local TABS = {
    { "home", "HOME" },
    { "farm", "FARM" },
    { "fields", "FIELDS" },
    { "vic", "VIC" },
    { "speed", "SPEED" },
}

for i, t in ipairs(TABS) do
    local b = new("TextButton", {
        Position = UDim2.fromOffset(10, 12 + (i - 1) * 44),
        Size = UDim2.new(1, -20, 0, 38),
        BackgroundColor3 = C.panel2,
        BackgroundTransparency = 1,
        Text = "",
        AutoButtonColor = false,
        BorderSizePixel = 0,
    }, Sidebar)
    round(b, 9)

    local bar = new("Frame", {
        Position = UDim2.fromOffset(0, 9),
        Size = UDim2.fromOffset(3, 20),
        BackgroundColor3 = C.accent,
        BorderSizePixel = 0,
        Visible = false,
    }, b)
    round(bar, 2)

    local label = makeText(b, t[2], UDim2.fromOffset(16, 0), UDim2.new(1, -16, 1, 0), C.muted, Enum.Font.GothamBold, 12)
    b.MouseButton1Click:Connect(function() switchTab(t[1]) end)
    tabButtons[t[1]] = { btn = b, bar = bar, label = label }
end

-- toggle setters (filled in by the pages below)
local setFarmUI, setDigUI, setBubbleUI, setHuntUI, setSpeedUI

--==================================================
-- HOME PAGE
--==================================================
local Home = makePage("home")
pageHeader(Home, "Welcome back", "Farm, fly, hunt and speed up. Everything in one place.")

local function statCard(x, y, title)
    local card = new("Frame", {
        Position = UDim2.fromOffset(x, y),
        Size = UDim2.fromOffset(233, 64),
        BackgroundColor3 = C.panel,
        BorderSizePixel = 0,
    }, Home)
    round(card, 10)
    makeText(card, title, UDim2.fromOffset(14, 9), UDim2.new(1, -28, 0, 14), C.muted, Enum.Font.GothamBold, 10)
    return makeText(card, "-", UDim2.fromOffset(14, 26), UDim2.new(1, -28, 0, 28), C.text, Enum.Font.GothamBold, 18)
end

local statField = statCard(0, 58, "FARM FIELD")
local statState = statCard(245, 58, "STATE")
local statSpeed = statCard(0, 134, "WALK SPEED")
local statTokens = statCard(245, 134, "TOKENS IN THE AREA")

local homeStart = makeButton(Home, "START FARM", UDim2.fromOffset(0, 220), UDim2.new(0.5, -6, 0, 40), "accent")
local homeStop = makeButton(Home, "STOP EVERYTHING", UDim2.new(0.5, 6, 0, 220), UDim2.new(0.5, -6, 0, 40), "danger")
homeStart.TextSize = 13
homeStop.TextSize = 13

makeText(Home, "Tip: pick your field on the FARM tab, then press START FARM.", UDim2.fromOffset(0, 274), UDim2.new(1, 0, 0, 16), C.muted, Enum.Font.Gotham, 11)

--==================================================
-- FARM PAGE
--==================================================
local Farm = makePage("farm")
pageHeader(Farm, "Auto farm", "Flies to your field, collects tokens and makes honey")

setFarmUI = toggleRow(Farm, 52, "Auto farm", "Fly to the field and farm it", function(on)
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

setDigUI = toggleRow(Farm, 102, "Auto dig", "Keeps using your equipped tool", function(on)
    State.dig = on
end)

setBubbleUI = toggleRow(Farm, 152, "Auto bubble", "Pops bubbles near you", function(on)
    State.bubble = on
end)

-- field selector
local fieldRow = new("Frame", {
    Position = UDim2.fromOffset(0, 204),
    Size = UDim2.new(1, 0, 0, 40),
    BackgroundColor3 = C.panel,
    BorderSizePixel = 0,
}, Farm)
round(fieldRow, 10)
makeText(fieldRow, "Farm field", UDim2.fromOffset(14, 0), UDim2.new(0.4, 0, 1, 0), C.text, Enum.Font.GothamBold, 13)

local fieldPrev = makeButton(fieldRow, "<", UDim2.new(1, -196, 0.5, -14), UDim2.fromOffset(32, 28))
fieldNameLabel = makeText(fieldRow, FIELDS[farmFieldIdx].name, UDim2.new(1, -160, 0, 0), UDim2.fromOffset(110, 40), C.accent, Enum.Font.GothamBold, 14, Enum.TextXAlignment.Center)
local fieldNext = makeButton(fieldRow, ">", UDim2.new(1, -44, 0.5, -14), UDim2.fromOffset(32, 28))

local function changeField(d)
    farmFieldIdx = (farmFieldIdx - 1 + d) % #FIELDS + 1
    retarget()
end
fieldPrev.MouseButton1Click:Connect(function() changeField(-1) end)
fieldNext.MouseButton1Click:Connect(function() changeField(1) end)

-- token priority + base buttons
local addToken = makeButton(Farm, "ADD TOKEN", UDim2.fromOffset(0, 252), UDim2.new(1 / 3, -6, 0, 30))
local resetList = makeButton(Farm, "RESET LIST", UDim2.new(1 / 3, 3, 0, 252), UDim2.new(1 / 3, -6, 0, 30), "danger")
local setBase = makeButton(Farm, "SET BASE", UDim2.new(2 / 3, 6, 0, 252), UDim2.new(1 / 3, -6, 0, 30))

addToken.MouseButton1Click:Connect(function()
    local root = getRoot()
    if not root then
        notify("Character not found", C.bad)
        return
    end

    local token = nearestToken(root.Position, 30)
    local id = token and getTokenId(token)
    if not id then
        notify("No token near you", C.bad)
        return
    end

    for _, v in ipairs(PRIORITY_IDS) do
        if v == id then
            notify("Already in the list", C.muted)
            return
        end
    end

    table.insert(PRIORITY_IDS, id)
    notify("Added token #" .. #PRIORITY_IDS, C.good)
    printList()
end)

resetList.MouseButton1Click:Connect(function()
    table.clear(PRIORITY_IDS)
    notify("Priority list cleared", C.muted)
end)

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
-- FIELDS PAGE (fly to)
--==================================================
local Fields = makePage("fields")
pageHeader(Fields, "Fields", "Fly to any field with noclip on. It switches off when you land.")

local cancelBtn = makeButton(Fields, "CANCEL FLIGHT", UDim2.new(1, -116, 0, 4), UDim2.fromOffset(116, 28), "danger")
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
    local card = new("Frame", {
        Size = UDim2.new(1, -8, 0, 52),
        BackgroundColor3 = C.panel,
        BorderSizePixel = 0,
        LayoutOrder = order,
    }, list)
    round(card, 10)

    local dot = new("Frame", {
        Position = UDim2.fromOffset(12, 14),
        Size = UDim2.fromOffset(4, 24),
        BackgroundColor3 = C.accent,
        BorderSizePixel = 0,
    }, card)
    round(dot, 2)

    makeText(card, spot.name, UDim2.fromOffset(28, 7), UDim2.new(1, -150, 0, 20), C.text, Enum.Font.GothamBold, 14)
    local coords = makeText(card, coordText(spot.coords), UDim2.fromOffset(28, 28), UDim2.new(1, -150, 0, 16), C.muted, Enum.Font.Gotham, 10)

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

setHuntUI = toggleRow(Vic, 48, "Hunt mode", "Visits each field in turn while farming", function(on)
    State.hunt = on
    if on then
        huntNext = tick() + huntSeconds
        notify("Hunt started", C.good)
        if not State.farm then
            setFarmUI(true)
        end
    else
        notify("Hunt stopped", C.muted)
    end
end)

local timeLabel
timeLabel = stepper(Vic, 98, "Time per field", huntSeconds .. "s", function(d)
    huntSeconds = math.clamp(huntSeconds + d * 5, 10, 180)
    timeLabel.Text = huntSeconds .. "s"
end)

makeText(Vic, "GO TO A SPECIFIC FIELD", UDim2.fromOffset(0, 152), UDim2.new(1, 0, 0, 14), C.muted, Enum.Font.GothamBold, 10)

-- go to one field and farm it (stops hunt mode). If auto farm is off it just flies there.
local function pickField(i)
    farmFieldIdx = i
    if State.hunt then
        setHuntUI(false)
    end
    if State.farm then
        retarget()
        notify("Going to " .. FIELDS[i].name, C.accent)
    else
        refreshField()
        manualFly(FIELDS[i])
    end
end

for i, f in ipairs(FIELDS) do
    local col = (i - 1) % 3
    local row = math.floor((i - 1) / 3)
    local b = makeButton(
        Vic,
        f.name,
        UDim2.new(col / 3, (col == 0) and 0 or (col * 3), 0, 170 + row * 44),
        UDim2.new(1 / 3, -6, 0, 38)
    )
    b.TextSize = 13
    b.MouseButton1Click:Connect(function() pickField(i) end)
    vicButtons[i] = b
end
refreshField()

local skipBtn = makeButton(Vic, "SKIP TO NEXT FIELD", UDim2.fromOffset(0, 262), UDim2.new(1, 0, 0, 30), "accent")
skipBtn.MouseButton1Click:Connect(function()
    if not State.hunt then
        notify("Turn hunt mode on first", C.bad)
        return
    end
    farmFieldIdx = farmFieldIdx % #FIELDS + 1
    notify("Hunt: " .. FIELDS[farmFieldIdx].name, C.accent)
    retarget()
end)

huntInfo = makeText(Vic, "Hunt is off", UDim2.fromOffset(0, 298), UDim2.new(1, 0, 0, 18), C.text, Enum.Font.GothamMedium, 12)

--==================================================
-- SPEED PAGE
--==================================================
local Speed = makePage("speed")
pageHeader(Speed, "Movement speed", "Normal walk speed is 16")

setSpeedUI = toggleRow(Speed, 52, "Speed boost", "Applies the walk speed below", function(on)
    State.speedOn = on
    applySpeed()
    notify(on and ("Speed " .. speedValue) or "Speed back to normal", on and C.good or C.muted)
end)

speedValLabel = stepper(Speed, 102, "Walk speed", tostring(speedValue), function(d)
    setSpeed(speedValue + d * 10)
end)

local presets = { 50, 100, 150, 200 }
for i, v in ipairs(presets) do
    local b = makeButton(
        Speed,
        tostring(v),
        UDim2.new((i - 1) / #presets, (i == 1) and 0 or 3, 0, 158),
        UDim2.new(1 / #presets, -5, 0, 34)
    )
    b.MouseButton1Click:Connect(function() setSpeed(v) end)
end

local farmSpeedLabel
farmSpeedLabel = stepper(Speed, 204, "Farm speed", tostring(farmSpeed), function(d)
    farmSpeed = math.clamp(farmSpeed + d * 10, 16, 200)
    farmSpeedLabel.Text = tostring(farmSpeed)
    if State.farm then applySpeed() end
end)

makeText(Speed, "Farm speed is how fast you walk to tokens while auto farm is on.", UDim2.fromOffset(0, 258), UDim2.new(1, 0, 0, 16), C.muted, Enum.Font.Gotham, 11)
makeText(Speed, "High speeds are easier for the game to notice. Try 50 to 80 first.", UDim2.fromOffset(0, 276), UDim2.new(1, 0, 0, 16), C.muted, Enum.Font.Gotham, 11)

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

task.spawn(function()
    while GUI.Parent do
        task.wait(0.5)

        statField.Text = FIELDS[farmFieldIdx].name

        if flying then
            statState.Text = "FLYING"
        elseif State.farm then
            statState.Text = (mode == "hive") and "AT HIVE" or "FARMING"
        else
            statState.Text = "IDLE"
        end

        local hum = getHum()
        statSpeed.Text = hum and tostring(math.floor(hum.WalkSpeed + 0.5)) or "-"

        local folder = workspace:FindFirstChild("Collectibles")
        statTokens.Text = folder and tostring(#folder:GetChildren()) or "-"
    end
end)

--==================================================
-- WINDOW CONTROLS
--==================================================
-- dragging
local dragging = false
local dragStart, startPos

Header.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 then
        dragging = true
        dragStart = input.Position
        startPos = Main.Position
    end
end)

conns[#conns + 1] = UIS.InputChanged:Connect(function(input)
    if dragging and input.UserInputType == Enum.UserInputType.MouseMovement then
        local delta = input.Position - dragStart
        Main.Position = UDim2.new(
            startPos.X.Scale, startPos.X.Offset + delta.X,
            startPos.Y.Scale, startPos.Y.Offset + delta.Y
        )
    end
end)

conns[#conns + 1] = UIS.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 then
        dragging = false
    end
end)

-- minimize
local minimized = false
MinBtn.MouseButton1Click:Connect(function()
    minimized = not minimized
    Body.Visible = not minimized
    TweenService:Create(Main, TweenInfo.new(0.2, Enum.EasingStyle.Quad), {
        Size = minimized and UDim2.fromOffset(660, 58) or UDim2.fromOffset(660, 430),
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

-- RightShift hides / shows the window
local uiReady = false
conns[#conns + 1] = UIS.InputBegan:Connect(function(input)
    if uiReady and input.KeyCode == Enum.KeyCode.RightShift then
        Main.Visible = not Main.Visible
    end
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
        Color = ColorSequence.new(Color3.fromRGB(24, 26, 35), Color3.fromRGB(10, 11, 14)),
    }, L)

    local title = new("TextLabel", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.42),
        Size = UDim2.fromOffset(520, 72),
        BackgroundTransparency = 1,
        Text = "HIVEMIND",
        TextColor3 = Color3.new(1, 1, 1),
        Font = Enum.Font.GothamBlack,
        TextSize = 60,
        ZIndex = 51,
    }, L)
    new("UIGradient", { Color = ColorSequence.new(C.accentHover, C.accent) }, title)

    new("TextLabel", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(400, 20),
        BackgroundTransparency = 1,
        Text = "BEE SWARM TOOLKIT  " .. VERSION,
        TextColor3 = C.muted,
        Font = Enum.Font.GothamMedium,
        TextSize = 13,
        ZIndex = 51,
    }, L)

    local track = new("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.6),
        Size = UDim2.fromOffset(320, 6),
        BackgroundColor3 = C.panel2,
        BorderSizePixel = 0,
        ZIndex = 51,
    }, L)
    round(track, 3)

    local fill = new("Frame", {
        Size = UDim2.fromScale(0, 1),
        BackgroundColor3 = C.accent,
        BorderSizePixel = 0,
        ZIndex = 52,
    }, track)
    round(fill, 3)

    local stat = new("TextLabel", {
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0.6, 18),
        Size = UDim2.fromOffset(320, 18),
        BackgroundTransparency = 1,
        Text = "Starting...",
        TextColor3 = C.muted,
        Font = Enum.Font.Gotham,
        TextSize = 12,
        ZIndex = 51,
    }, L)

    local steps = {
        { 0.28, "Loading modules..." },
        { 0.55, "Mapping fields..." },
        { 0.82, "Preparing auto farm..." },
        { 1, "Ready" },
    }
    for _, s in ipairs(steps) do
        stat.Text = s[2]
        TweenService:Create(fill, TweenInfo.new(0.45, Enum.EasingStyle.Quad), { Size = UDim2.fromScale(s[1], 1) }):Play()
        task.wait(0.55)
    end
    task.wait(0.2)

    -- fade out
    for _, d in ipairs(L:GetDescendants()) do
        if d:IsA("TextLabel") then
            TweenService:Create(d, TweenInfo.new(0.4), { TextTransparency = 1 }):Play()
        elseif d:IsA("Frame") then
            TweenService:Create(d, TweenInfo.new(0.4), { BackgroundTransparency = 1 }):Play()
        end
    end
    TweenService:Create(L, TweenInfo.new(0.4), { BackgroundTransparency = 1 }):Play()
    task.wait(0.45)
    L:Destroy()

    -- show the window
    local scale = Main:FindFirstChildOfClass("UIScale")
    scale.Scale = 0.9
    Main.Visible = true
    TweenService:Create(scale, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
    uiReady = true
    notify("HIVEMIND ready", C.accent)
end)

print("[HIVEMIND] " .. VERSION .. " LOADED")

--==================================================
-- TP AIMBOT V3 | PINE SYSTEM (FLY VERSION)
--==================================================

local Players = game:GetService("Players")
local CoreGui = game:GetService("CoreGui")
local UIS = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")

local Player = Players.LocalPlayer

print("[TP AIMBOT] loading...")

-- SETTINGS
local Green = Color3.fromRGB(65, 220, 145)
local Dark = Color3.fromRGB(15, 18, 22)
local Panel = Color3.fromRGB(23, 27, 32)
local Text = Color3.fromRGB(235, 240, 240)
local Muted = Color3.fromRGB(130, 145, 140)
local Active = Color3.fromRGB(30, 85, 60)

local flySpeed = 170 -- studs per second

-- CLEANUP
pcall(function()
    CoreGui:FindFirstChild("TPAimbot"):Destroy()
end)

--==================================================
-- FLY + NOCLIP
--==================================================
local flying = false
local currentTween
local noclipConn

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

-- Finds the ground above/below the target so you land ON it, not inside it
local GROUND_OFFSET = 6 -- (unused now)
local DROP_HEIGHT = 150 -- studs above the target you fly to before dropping down

local function getSafePosition(position, char)
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = { char }

    -- shoot a ray straight down from high above the target
    local origin = Vector3.new(position.X, position.Y + 500, position.Z)
    local result = workspace:Raycast(origin, Vector3.new(0, -1500, 0), params)

    if result then
        return result.Position + Vector3.new(0, GROUND_OFFSET, 0)
    end

    -- no ground found, use the original coords
    return position
end

-- onDone(result): "arrived", "cancelled", or "nochar"
local function flyTo(position, onDone, dropHeight)
    dropHeight = dropHeight or 0
    local char = Player.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    local hum = char and char:FindFirstChildOfClass("Humanoid")

    if not root then
        onDone("nochar")
        return
    end

    -- fly to a point high ABOVE the target, then drop onto the real ground
    local finalPos = position
    position = Vector3.new(position.X, position.Y + dropHeight, position.Z)

    flying = true
    startNoclip()
    root.Anchored = true

    local distance = (root.Position - position).Magnitude
    local duration = math.max(distance / flySpeed, 0.1)

    local tween = TweenService:Create(
        root,
        TweenInfo.new(duration, Enum.EasingStyle.Linear),
        { CFrame = CFrame.new(position) }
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
                local r = Player.Character and Player.Character:FindFirstChild("HumanoidRootPart")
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

local function cancelFlight()
    if currentTween then
        currentTween:Cancel()
    end
end

--==================================================
-- GUI
--==================================================
local GUI = Instance.new("ScreenGui")
GUI.Name = "TPAimbot"
GUI.ResetOnSpawn = false
GUI.Parent = CoreGui

-- MAIN WINDOW
local Main = Instance.new("Frame")
Main.Name = "Main"
Main.Size = UDim2.fromOffset(570, 390)
Main.Position = UDim2.new(0.5, -285, 0.5, -195)
Main.BackgroundColor3 = Dark
Main.BorderSizePixel = 0
Main.Parent = GUI

Instance.new("UICorner", Main).CornerRadius = UDim.new(0, 14)

local Border = Instance.new("UIStroke")
Border.Color = Green
Border.Transparency = 0.8
Border.Parent = Main

-- HEADER
local Header = Instance.new("Frame")
Header.Size = UDim2.new(1, 0, 0, 65)
Header.BackgroundColor3 = Panel
Header.BorderSizePixel = 0
Header.Parent = Main

Instance.new("UICorner", Header).CornerRadius = UDim.new(0, 14)

local Title = Instance.new("TextLabel")
Title.Position = UDim2.fromOffset(20, 8)
Title.Size = UDim2.new(1, -100, 0, 30)
Title.BackgroundTransparency = 1
Title.Text = "TP AIMBOT"
Title.TextColor3 = Text
Title.Font = Enum.Font.GothamBold
Title.TextSize = 21
Title.TextXAlignment = Enum.TextXAlignment.Left
Title.Parent = Header

local Subtitle = Instance.new("TextLabel")
Subtitle.Position = UDim2.fromOffset(21, 36)
Subtitle.Size = UDim2.new(1, -100, 0, 18)
Subtitle.BackgroundTransparency = 1
Subtitle.Text = "ADVANCED MOVEMENT SYSTEM"
Subtitle.TextColor3 = Muted
Subtitle.Font = Enum.Font.Gotham
Subtitle.TextSize = 10
Subtitle.TextXAlignment = Enum.TextXAlignment.Left
Subtitle.Parent = Header

-- CLOSE BUTTON
local Close = Instance.new("TextButton")
Close.Size = UDim2.fromOffset(35, 35)
Close.Position = UDim2.new(1, -48, 0, 15)
Close.BackgroundColor3 = Color3.fromRGB(45, 35, 38)
Close.Text = "×"
Close.TextColor3 = Color3.fromRGB(255, 110, 110)
Close.TextSize = 23
Close.Font = Enum.Font.GothamBold
Close.Parent = Header

Instance.new("UICorner", Close).CornerRadius = UDim.new(0, 9)

Close.MouseButton1Click:Connect(function()
    cancelFlight()
    stopNoclip()
    GUI:Destroy()
end)

-- DRAGGING
local dragging = false
local dragStart
local startPos

Header.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 then
        dragging = true
        dragStart = input.Position
        startPos = Main.Position
    end
end)

UIS.InputChanged:Connect(function(input)
    if dragging and input.UserInputType == Enum.UserInputType.MouseMovement then
        local delta = input.Position - dragStart
        Main.Position = UDim2.new(
            startPos.X.Scale,
            startPos.X.Offset + delta.X,
            startPos.Y.Scale,
            startPos.Y.Offset + delta.Y
        )
    end
end)

UIS.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 then
        dragging = false
    end
end)

-- SIDEBAR
local Sidebar = Instance.new("Frame")
Sidebar.Position = UDim2.fromOffset(0, 65)
Sidebar.Size = UDim2.new(0, 155, 1, -65)
Sidebar.BackgroundColor3 = Color3.fromRGB(19, 22, 26)
Sidebar.BorderSizePixel = 0
Sidebar.Parent = Main

-- BUTTON CREATOR
local function makeButton(parent, name, pos, size)
    local b = Instance.new("TextButton")
    b.Position = pos
    b.Size = size
    b.BackgroundColor3 = Panel
    b.Text = name
    b.TextColor3 = Text
    b.Font = Enum.Font.GothamMedium
    b.TextSize = 13
    b.BorderSizePixel = 0
    b.AutoButtonColor = false
    b.Parent = parent

    Instance.new("UICorner", b).CornerRadius = UDim.new(0, 9)

    b.MouseEnter:Connect(function()
        TweenService:Create(b, TweenInfo.new(0.15), {
            BackgroundColor3 = Color3.fromRGB(35, 65, 50)
        }):Play()
    end)

    b.MouseLeave:Connect(function()
        TweenService:Create(b, TweenInfo.new(0.15), {
            BackgroundColor3 = b:GetAttribute("BaseColor") or Panel
        }):Play()
    end)

    return b
end

local AimTab = makeButton(Sidebar, "AIMBOT", UDim2.fromOffset(12, 22), UDim2.new(1, -24, 0, 43))
local TPTab = makeButton(Sidebar, "FLY TO", UDim2.fromOffset(12, 75), UDim2.new(1, -24, 0, 43))
local FarmTab = makeButton(Sidebar, "AUTO FARM", UDim2.fromOffset(12, 128), UDim2.new(1, -24, 0, 43))
local SpeedTab = makeButton(Sidebar, "SPEED", UDim2.fromOffset(12, 181), UDim2.new(1, -24, 0, 43))

local SideLabel = Instance.new("TextLabel")
SideLabel.Position = UDim2.new(0, 15, 1, -40)
SideLabel.Size = UDim2.new(1, -20, 0, 20)
SideLabel.BackgroundTransparency = 1
SideLabel.Text = "VERSION 4.5"
SideLabel.TextColor3 = Muted
SideLabel.Font = Enum.Font.Gotham
SideLabel.TextSize = 10
SideLabel.TextXAlignment = Enum.TextXAlignment.Left
SideLabel.Parent = Sidebar

-- CONTENT
local Content = Instance.new("Frame")
Content.Position = UDim2.fromOffset(175, 82)
Content.Size = UDim2.new(1, -195, 1, -100)
Content.BackgroundTransparency = 1
Content.Parent = Main

-- LABEL CREATOR
local function makeLabel(parent, value, pos, size, color, font, textSize)
    local l = Instance.new("TextLabel")
    l.Position = pos
    l.Size = size
    l.BackgroundTransparency = 1
    l.Text = value
    l.TextColor3 = color or Text
    l.Font = font or Enum.Font.Gotham
    l.TextSize = textSize or 14
    l.TextXAlignment = Enum.TextXAlignment.Left
    l.Parent = parent
    return l
end

--==================================================
-- AIMBOT PAGE
--==================================================
local AimPage = Instance.new("Frame")
AimPage.Size = UDim2.fromScale(1, 1)
AimPage.BackgroundTransparency = 1
AimPage.Parent = Content

makeLabel(AimPage, "Aimbot", UDim2.fromOffset(0, 5), UDim2.new(1, 0, 0, 30), Text, Enum.Font.GothamBold, 20)
makeLabel(AimPage, "Aimbot module ready", UDim2.fromOffset(0, 48), UDim2.new(1, 0, 0, 25), Muted)
makeLabel(AimPage, "Target scanner: Standby", UDim2.fromOffset(0, 80), UDim2.new(1, 0, 0, 25), Muted)

--==================================================
-- FLY PAGE
--==================================================
local TPPage = Instance.new("Frame")
TPPage.Size = UDim2.fromScale(1, 1)
TPPage.BackgroundTransparency = 1
TPPage.Visible = false
TPPage.Parent = Content

makeLabel(TPPage, "Fly locations", UDim2.fromOffset(0, 0), UDim2.new(1, 0, 0, 30), Text, Enum.Font.GothamBold, 20)
makeLabel(TPPage, "Fly with noclip until you arrive", UDim2.fromOffset(0, 30), UDim2.new(1, 0, 0, 20), Muted, Enum.Font.Gotham, 11)

local Status = makeLabel(
    TPPage,
    "● READY",
    UDim2.new(0, 0, 1, -30),
    UDim2.new(1, -110, 0, 25),
    Green,
    Enum.Font.GothamMedium,
    12
)

-- CANCEL BUTTON
local Cancel = makeButton(TPPage, "CANCEL", UDim2.new(1, -105, 1, -32), UDim2.fromOffset(100, 28))
Cancel.TextSize = 11
Cancel.TextColor3 = Color3.fromRGB(255, 110, 110)

Cancel.MouseButton1Click:Connect(function()
    if flying then
        cancelFlight()
    end
end)

-- LOCATIONS
local locations = {
    -- drop = studs above the spot you fly to before dropping down (0 = fly straight there)
    { name = "PINE",    coords = Vector3.new(-330, 50, -150), drop = 30 },
    { name = "MOUNTIN", coords = Vector3.new(82, 190, -180),  drop = 0 },
    { name = "BASE",    coords = Vector3.new(-115, 10, 330),  drop = 0 },
}

-- CARD CREATOR
local function createCard(data, y)
    local Card = Instance.new("Frame")
    Card.Position = UDim2.fromOffset(0, y)
    Card.Size = UDim2.new(1, -5, 0, 65)
    Card.BackgroundColor3 = Panel
    Card.BorderSizePixel = 0
    Card.Parent = TPPage

    Instance.new("UICorner", Card).CornerRadius = UDim.new(0, 10)

    local Accent = Instance.new("Frame")
    Accent.Size = UDim2.new(0, 3, 1, -20)
    Accent.Position = UDim2.fromOffset(0, 10)
    Accent.BackgroundColor3 = Green
    Accent.BorderSizePixel = 0
    Accent.Parent = Card

    makeLabel(Card, data.name, UDim2.fromOffset(15, 10), UDim2.new(0, 150, 0, 22), Text, Enum.Font.GothamBold, 14)

    makeLabel(
        Card,
        tostring(data.coords.X) .. ", " .. tostring(data.coords.Y) .. ", " .. tostring(data.coords.Z),
        UDim2.fromOffset(15, 34),
        UDim2.new(0, 180, 0, 18),
        Muted,
        Enum.Font.Gotham,
        10
    )

    local Go = makeButton(Card, "FLY  >", UDim2.new(1, -120, 0.5, -17), UDim2.fromOffset(108, 34))
    Go:SetAttribute("BaseColor", Active)
    Go.BackgroundColor3 = Active
    Go.TextColor3 = Green
    Go.TextSize = 11

    Go.MouseButton1Click:Connect(function()
        if flying then
            Status.Text = "● ALREADY FLYING"
            return
        end

        Status.Text = "● FLYING TO " .. data.name

        flyTo(data.coords, function(result)
            if result == "arrived" then
                Status.Text = "● ARRIVED AT " .. data.name
            elseif result == "cancelled" then
                Status.Text = "● FLIGHT CANCELLED"
            else
                Status.Text = "● CHARACTER NOT FOUND"
            end
        end, data.drop)
    end)
end

createCard(locations[1], 65)
createCard(locations[2], 140)
createCard(locations[3], 215)

--==================================================
-- AUTO FARM PAGE
--==================================================
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local farm = { farm = false, dig = false, bubble = false }
local farmOrigin = nil

local FARM_RADIUS = 25   -- how far from your starting spot it wanders
local TOKEN_RANGE = 60   -- how far from your starting spot it looks for tokens
local TURBO_COLLECT = false -- true = jump straight onto tokens (fastest), false = walk to them
local BUBBLE_RANGE = 60

-- Auto Farm flies here first, then farms around it
local FARM_LOCATION = locations[1] -- PINE
local BASE_LOCATION = locations[3] -- BASE (use SET BASE HERE to change it)
local goToPine, goToBase
local goingToField = false
local mode = "field" -- "field" = farming Pine, "hive" = going to / making honey
local hiveStart = 0
local VirtualInputManager
pcall(function()
    VirtualInputManager = game:GetService("VirtualInputManager")
end)

-- Token priority, first = most wanted.
-- Easiest way to fill this: stand next to a token and press ADD NEAREST TOKEN.
-- Add them in the order you want (image 2 tokens first, then image 1, then 3, 4, 5...).
-- The GUI prints the finished list in the console (F9) so you can paste it here and keep it.
local PRIORITY_IDS = {
    -- "rbxassetid://0000000",
}

local FarmPage = Instance.new("Frame")
FarmPage.Size = UDim2.fromScale(1, 1)
FarmPage.BackgroundTransparency = 1
FarmPage.Visible = false
FarmPage.Parent = Content

makeLabel(FarmPage, "Auto farm", UDim2.fromOffset(0, 0), UDim2.new(1, 0, 0, 30), Text, Enum.Font.GothamBold, 20)
makeLabel(FarmPage, "Turn on to fly to Pine and farm there", UDim2.fromOffset(0, 30), UDim2.new(1, 0, 0, 20), Muted, Enum.Font.Gotham, 11)

local FarmStatus = makeLabel(FarmPage, "● IDLE", UDim2.new(0, 0, 1, -30), UDim2.new(1, 0, 0, 25), Green, Enum.Font.GothamMedium, 12)

local function makeToggle(label, y, key)
    local b = makeButton(FarmPage, label .. ": OFF", UDim2.fromOffset(0, y), UDim2.new(1, -5, 0, 38))
    b.MouseButton1Click:Connect(function()
        farm[key] = not farm[key]
        local on = farm[key]
        b.Text = label .. (on and ": ON" or ": OFF")
        b:SetAttribute("BaseColor", on and Active or Panel)
        b.BackgroundColor3 = on and Active or Panel
        b.TextColor3 = on and Green or Text

        if key == "farm" then
            if on then
                goToPine()
            else
                farmOrigin = nil
                mode = "field"
                FarmStatus.Text = "● IDLE"
            end
        end
    end)
    return b
end

makeToggle("AUTO FARM", 58, "farm")
makeToggle("AUTO DIG", 102, "dig")
makeToggle("AUTO BUBBLE", 146, "bubble")

-- helpers
local function getTokenId(part)
    for _, d in ipairs(part:GetChildren()) do
        if d:IsA("Decal") or d:IsA("Texture") then
            return d.Texture
        end
    end
    return nil
end

local function rankOf(id)
    for i, v in ipairs(PRIORITY_IDS) do
        if v == id then return i end
    end
    return #PRIORITY_IDS + 1 -- unknown tokens come after the ones in your list
end

-- lowest rank first, then closest
local function bestToken(root, center, range)
    local folder = workspace:FindFirstChild("Collectibles")
    if not folder then return nil end

    local best, bestRank, bestDist
    for _, p in ipairs(folder:GetChildren()) do
        if p:IsA("BasePart") and (p.Position - center).Magnitude <= range then
            local d = (p.Position - root.Position).Magnitude
            local r = rankOf(getTokenId(p))
            if not best or r < bestRank or (r == bestRank and d < bestDist) then
                best, bestRank, bestDist = p, r, d
            end
        end
    end
    return best
end

local function printList()
    local items = {}
    for _, v in ipairs(PRIORITY_IDS) do
        items[#items + 1] = '"' .. v .. '"'
    end
    print("[TP AIMBOT] PRIORITY_IDS = { " .. table.concat(items, ", ") .. " }")
end

-- teach buttons
local AddToken = makeButton(FarmPage, "ADD NEAREST TOKEN", UDim2.fromOffset(0, 196), UDim2.new(0.62, -4, 0, 34))
AddToken.TextSize = 11

local ResetList = makeButton(FarmPage, "RESET LIST", UDim2.new(0.62, 0, 0, 196), UDim2.new(0.38, -5, 0, 34))
ResetList.TextSize = 11
ResetList.TextColor3 = Color3.fromRGB(255, 110, 110)

AddToken.MouseButton1Click:Connect(function()
    local char = Player.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if not root then
        FarmStatus.Text = "● CHARACTER NOT FOUND"
        return
    end

    local token = bestToken(root, root.Position, 30)
    local id = token and getTokenId(token)
    if not id then
        FarmStatus.Text = "● NO TOKEN NEAR YOU"
        return
    end

    for _, v in ipairs(PRIORITY_IDS) do
        if v == id then
            FarmStatus.Text = "● ALREADY IN LIST"
            return
        end
    end

    table.insert(PRIORITY_IDS, id)
    FarmStatus.Text = "● ADDED #" .. #PRIORITY_IDS .. " TO PRIORITY"
    printList()
end)

ResetList.MouseButton1Click:Connect(function()
    table.clear(PRIORITY_IDS)
    FarmStatus.Text = "● PRIORITY LIST CLEARED"
end)

-- SET PINE HERE: saves the spot you're standing on as the farm location
local SetSpot = makeButton(FarmPage, "SET PINE HERE (STAND IN THE FIELD)", UDim2.fromOffset(0, 234), UDim2.new(1, -5, 0, 24))
SetSpot.TextSize = 10

SetSpot.MouseButton1Click:Connect(function()
    local char = Player.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if not root then
        FarmStatus.Text = "● CHARACTER NOT FOUND"
        return
    end

    local p = root.Position
    FARM_LOCATION.coords = Vector3.new(math.floor(p.X), math.floor(p.Y), math.floor(p.Z))
    FARM_LOCATION.drop = 0
    farmOrigin = FARM_LOCATION.coords

    FarmStatus.Text = "● PINE SET TO YOUR SPOT"
    print(string.format(
        '[TP AIMBOT] { name = "PINE", coords = Vector3.new(%d, %d, %d), drop = 0 },',
        FARM_LOCATION.coords.X, FARM_LOCATION.coords.Y, FARM_LOCATION.coords.Z
    ))
end)

local SetBase = makeButton(FarmPage, "SET BASE HERE (stand on your hive)", UDim2.fromOffset(0, 236), UDim2.new(1, -5, 0, 24))
SetBase.TextSize = 10

SetBase.MouseButton1Click:Connect(function()
    local char = Player.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if not root then
        FarmStatus.Text = "● CHARACTER NOT FOUND"
        return
    end
    BASE_LOCATION = { name = "BASE", coords = root.Position, drop = 0 }
    FarmStatus.Text = "● BASE SET TO THIS SPOT"
end)

-- walk to a spot (stops early if you turn the farm off)
local function walkTo(hum, root, pos, timeout)
    hum:MoveTo(pos)
    local t = tick()
    repeat
        task.wait(0.05)
        local flat = Vector3.new(root.Position.X - pos.X, 0, root.Position.Z - pos.Z).Magnitude
    until flat < 4 or tick() - t > timeout or not farm.farm or flying
end

-- fly to a location, wait to land, then run `after`
local function flyToLocation(loc, after)
    if goingToField or flying then return end
    goingToField = true
    FarmStatus.Text = "● FLYING TO " .. loc.name

    flyTo(loc.coords, function(result)
        if result ~= "arrived" then
            goingToField = false
            FarmStatus.Text = "● COULD NOT REACH " .. loc.name
            return
        end

        task.wait(2) -- let the drop finish
        goingToField = false
        if after then after() end
    end, loc.drop)
end

-- go to Pine and start farming around the spot you land on
goToPine = function()
    mode = "field"
    farmOrigin = nil
    flyToLocation(FARM_LOCATION, function()
        local char = Player.Character
        local root = char and char:FindFirstChild("HumanoidRootPart")
        if farm.farm and root then
            farmOrigin = root.Position
            FarmStatus.Text = "● FARMING " .. FARM_LOCATION.name
            print("[TP AIMBOT] farming at", root.Position)
        end
    end)
end

-- go to your hive to make honey
goToBase = function()
    mode = "hive"
    farmOrigin = nil
    hiveStart = tick()
    flyToLocation(BASE_LOCATION, function()
        if farm.farm then
            FarmStatus.Text = "● AT HIVE, WAITING FOR PROMPT"
        end
    end)
end

-- AUTO DIG loop
task.spawn(function()
    while GUI.Parent do
        task.wait(0.05)
        if farm.dig then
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

-- AUTO BUBBLE
-- Finds bubbles by how they look: a see-through bluish ball (or anything named "bubble"),
-- anywhere in the workspace except tokens and player characters.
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
            print("[TP AIMBOT] bubble candidate:", d:GetFullName())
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
        if farm.bubble and not flying and mode == "field" then
            local char = Player.Character
            local root = char and char:FindFirstChild("HumanoidRootPart")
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
                        -- no touch support in this executor: jump onto the bubble instead
                        root.CFrame = CFrame.new(best.Position)
                    end
                end
            end
        end
    end
end)

-- AUTO FARM loop
task.spawn(function()
    while GUI.Parent do
        task.wait(0.05)
        -- died or got moved far away? fly back to Pine
        do
            local c = Player.Character
            local r = c and c:FindFirstChild("HumanoidRootPart")
            if farm.farm and mode == "field" and farmOrigin and r and not flying
                and (r.Position - farmOrigin).Magnitude > 150 then
                farmOrigin = nil
            end
        end

        if farm.farm and mode == "field" and not farmOrigin and not goingToField and not flying then
            goToPine()
        end

        if farm.farm and farmOrigin and not flying then
            local char = Player.Character
            local root = char and char:FindFirstChild("HumanoidRootPart")
            local hum = char and char:FindFirstChildOfClass("Humanoid")

            if root and hum and hum.Health > 0 then
                local token = bestToken(root, farmOrigin, TOKEN_RANGE)
                if token then
                    FarmStatus.Text = "● COLLECTING TOKEN"
                    if TURBO_COLLECT then
                        root.CFrame = CFrame.new(token.Position + Vector3.new(0, 3, 0))
                        task.wait(0.1)
                    else
                        walkTo(hum, root, token.Position, 2)
                    end
                else
                    FarmStatus.Text = "● FARMING"
                    local angle = math.random() * math.pi * 2
                    local dist = math.random() * FARM_RADIUS
                    local spot = farmOrigin + Vector3.new(math.cos(angle) * dist, 0, math.sin(angle) * dist)
                    walkTo(hum, root, spot, 2)
                end
            end
        end
    end
end)

-- HONEY WATCHER: reads the on-screen messages and switches between Pine and the hive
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
        task.wait(0.6)
        if farm.farm and not flying and not goingToField then
            if mode == "field" then
                -- "Pollen container full. Go to your hive to make honey."
                if farmOrigin and screenText("pollen container full") then
                    goToBase()
                end
            elseif mode == "hive" then
                -- "To Make Honey, Collect Pollen From Flower Fields"
                if screenText("collect pollen from flower fields") or tick() - hiveStart > 360 then
                    goToPine()
                -- "E | Make Honey" prompt
                elseif screenText("make honey", true) and tick() - lastE > 2 then
                    lastE = tick()
                    FarmStatus.Text = "● MAKING HONEY"
                    pressE()
                end
            end
        end
    end
end)

--==================================================
-- SPEED PAGE
--==================================================
local speedOn = false
local speedValue = 50

local SpeedPage = Instance.new("Frame")
SpeedPage.Size = UDim2.fromScale(1, 1)
SpeedPage.BackgroundTransparency = 1
SpeedPage.Visible = false
SpeedPage.Parent = Content

makeLabel(SpeedPage, "Movement speed", UDim2.fromOffset(0, 0), UDim2.new(1, 0, 0, 30), Text, Enum.Font.GothamBold, 20)
makeLabel(SpeedPage, "Normal walk speed is 16", UDim2.fromOffset(0, 30), UDim2.new(1, 0, 0, 20), Muted, Enum.Font.Gotham, 11)

local SpeedToggle = makeButton(SpeedPage, "SPEED: OFF", UDim2.fromOffset(0, 62), UDim2.new(1, -5, 0, 40))
local SpeedLabel = makeLabel(SpeedPage, "Walk speed: 50", UDim2.fromOffset(0, 116), UDim2.new(1, 0, 0, 24), Green, Enum.Font.GothamBold, 15)
local SpeedMinus = makeButton(SpeedPage, "-  10", UDim2.fromOffset(0, 148), UDim2.new(0.5, -6, 0, 38))
local SpeedPlus = makeButton(SpeedPage, "+  10", UDim2.new(0.5, 0, 0, 148), UDim2.new(0.5, -5, 0, 38))

local function applySpeed()
    local char = Player.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if hum then
        hum.WalkSpeed = speedOn and speedValue or 16
    end
end

local function setSpeed(v)
    speedValue = math.clamp(v, 16, 200)
    SpeedLabel.Text = "Walk speed: " .. speedValue
    if speedOn then applySpeed() end
end

SpeedToggle.MouseButton1Click:Connect(function()
    speedOn = not speedOn
    SpeedToggle.Text = "SPEED: " .. (speedOn and "ON" or "OFF")
    SpeedToggle:SetAttribute("BaseColor", speedOn and Active or Panel)
    SpeedToggle.BackgroundColor3 = speedOn and Active or Panel
    SpeedToggle.TextColor3 = speedOn and Green or Text
    applySpeed()
end)

SpeedMinus.MouseButton1Click:Connect(function() setSpeed(speedValue - 10) end)
SpeedPlus.MouseButton1Click:Connect(function() setSpeed(speedValue + 10) end)

-- quick presets
for i, v in ipairs({ 50, 100, 150 }) do
    local b = makeButton(SpeedPage, tostring(v), UDim2.new((i - 1) / 3, (i == 1) and 0 or 3, 0, 198), UDim2.new(1 / 3, -5, 0, 34))
    b.TextSize = 12
    b.MouseButton1Click:Connect(function() setSpeed(v) end)
end

-- keep the speed applied (the game resets it, and it changes when you respawn)
local speedConn
speedConn = RunService.Heartbeat:Connect(function()
    if not GUI.Parent then
        speedConn:Disconnect()
        return
    end
    if speedOn then
        local char = Player.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if hum and hum.WalkSpeed ~= speedValue then
            hum.WalkSpeed = speedValue
        end
    end
end)

--==================================================
-- TAB SWITCHING
--==================================================
local function switchTab(page)
    AimPage.Visible = page == "aim"
    TPPage.Visible = page == "tp"
    FarmPage.Visible = page == "farm"
    SpeedPage.Visible = page == "speed"

    local tabs = { aim = AimTab, tp = TPTab, farm = FarmTab, speed = SpeedTab }
    for name, btn in pairs(tabs) do
        local color = (name == page) and Active or Panel
        btn:SetAttribute("BaseColor", color)
        btn.BackgroundColor3 = color
    end
end

AimTab.MouseButton1Click:Connect(function() switchTab("aim") end)
TPTab.MouseButton1Click:Connect(function() switchTab("tp") end)
FarmTab.MouseButton1Click:Connect(function() switchTab("farm") end)
SpeedTab.MouseButton1Click:Connect(function() switchTab("speed") end)

switchTab("tp")

print("[TP AIMBOT] V4.5 LOADED")
print("[TP AIMBOT] 3 LOCATIONS READY")

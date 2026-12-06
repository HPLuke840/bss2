--==================================================
-- TP AIMBOT V3 | PINE SYSTEM (FLY VERSION)
--==================================================

local Players = game:GetService("Players")
local CoreGui = game:GetService("CoreGui")
local UIS = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")

local Player = Players.LocalPlayer

-- SETTINGS
local Green = Color3.fromRGB(65, 220, 145)
local Dark = Color3.fromRGB(15, 18, 22)
local Panel = Color3.fromRGB(23, 27, 32)
local Text = Color3.fromRGB(235, 240, 240)
local Muted = Color3.fromRGB(130, 145, 140)
local Active = Color3.fromRGB(30, 85, 60)

local flySpeed = 120 -- studs per second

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

local SideLabel = Instance.new("TextLabel")
SideLabel.Position = UDim2.new(0, 15, 1, -40)
SideLabel.Size = UDim2.new(1, -20, 0, 20)
SideLabel.BackgroundTransparency = 1
SideLabel.Text = "VERSION 3.2"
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
-- TAB SWITCHING
--==================================================
local function switchTab(page)
    AimPage.Visible = page == "aim"
    TPPage.Visible = page == "tp"

    AimTab:SetAttribute("BaseColor", page == "aim" and Active or Panel)
    TPTab:SetAttribute("BaseColor", page == "tp" and Active or Panel)

    AimTab.BackgroundColor3 = page == "aim" and Active or Panel
    TPTab.BackgroundColor3 = page == "tp" and Active or Panel
end

AimTab.MouseButton1Click:Connect(function() switchTab("aim") end)
TPTab.MouseButton1Click:Connect(function() switchTab("tp") end)

switchTab("tp")

print("[TP AIMBOT] V3.2 LOADED")
print("[TP AIMBOT] 3 LOCATIONS READY")

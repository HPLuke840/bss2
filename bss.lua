
--==================================================
-- TP AIMBOT V3 | PINE SYSTEM
--==================================================

local Players = game:GetService("Players")
local CoreGui = game:GetService("CoreGui")
local UIS = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")

local Player = Players.LocalPlayer

-- SETTINGS
local Green = Color3.fromRGB(65, 220, 145)
local Dark = Color3.fromRGB(15, 18, 22)
local Panel = Color3.fromRGB(23, 27, 32)
local Text = Color3.fromRGB(235, 240, 240)
local Muted = Color3.fromRGB(130, 145, 140)

-- CLEANUP
pcall(function()
    CoreGui:FindFirstChild("TPAimbot"):Destroy()
end)

-- GUI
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
            BackgroundColor3 = Panel
        }):Play()
    end)

    return b
end

local AimTab = makeButton(
    Sidebar,
    "AIMBOT",
    UDim2.fromOffset(12, 22),
    UDim2.new(1, -24, 0, 43)
)

local TPTab = makeButton(
    Sidebar,
    "TELEPORT",
    UDim2.fromOffset(12, 75),
    UDim2.new(1, -24, 0, 43)
)

local SideLabel = Instance.new("TextLabel")
SideLabel.Position = UDim2.new(0, 15, 1, -40)
SideLabel.Size = UDim2.new(1, -20, 0, 20)
SideLabel.BackgroundTransparency = 1
SideLabel.Text = "VERSION 3.0"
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

-- AIMBOT PAGE
local AimPage = Instance.new("Frame")
AimPage.Size = UDim2.fromScale(1, 1)
AimPage.BackgroundTransparency = 1
AimPage.Parent = Content

makeLabel(
    AimPage,
    "Aimbot",
    UDim2.fromOffset(0, 5),
    UDim2.new(1, 0, 0, 30),
    Text,
    Enum.Font.GothamBold,
    20
)

makeLabel(
    AimPage,
    "Aimbot module ready",
    UDim2.fromOffset(0, 48),
    UDim2.new(1, 0, 0, 25),
    Muted
)

makeLabel(
    AimPage,
    "Target scanner: Standby",
    UDim2.fromOffset(0, 80),
    UDim2.new(1, 0, 0, 25),
    Muted
)

-- TELEPORT PAGE
local TPPage = Instance.new("Frame")
TPPage.Size = UDim2.fromScale(1, 1)
TPPage.BackgroundTransparency = 1
TPPage.Visible = false
TPPage.Parent = Content

makeLabel(
    TPPage,
    "Teleport locations",
    UDim2.fromOffset(0, 0),
    UDim2.new(1, 0, 0, 30),
    Text,
    Enum.Font.GothamBold,
    20
)

makeLabel(
    TPPage,
    "Select a destination below",
    UDim2.fromOffset(0, 30),
    UDim2.new(1, 0, 0, 20),
    Muted,
    Enum.Font.Gotham,
    11
)

local Status = makeLabel(
    TPPage,
    "● READY",
    UDim2.new(0, 0, 1, -30),
    UDim2.new(1, 0, 0, 25),
    Green,
    Enum.Font.GothamMedium,
    12
)

-- TELEPORT LOCATIONS
local locations = {
    {
        name = "PINE",
        coords = Vector3.new(-330, 50, -150)
    },
    {
        name = "MOUNTIN",
        coords = Vector3.new(82, 190, -180)
    },
    {
        name = "BASE",
        coords = Vector3.new(-115, 10, 330)
    }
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

    makeLabel(
        Card,
        data.name,
        UDim2.fromOffset(15, 10),
        UDim2.new(0, 150, 0, 22),
        Text,
        Enum.Font.GothamBold,
        14
    )

    makeLabel(
        Card,
        tostring(data.coords.X) .. ", " ..
        tostring(data.coords.Y) .. ", " ..
        tostring(data.coords.Z),
        UDim2.fromOffset(15, 34),
        UDim2.new(0, 180, 0, 18),
        Muted,
        Enum.Font.Gotham,
        10
    )

    local Go = makeButton(
        Card,
        "TELEPORT  >",
        UDim2.new(1, -120, 0.5, -17),
        UDim2.fromOffset(108, 34)
    )

    Go.BackgroundColor3 = Color3.fromRGB(30, 85, 60)
    Go.TextColor3 = Green
    Go.TextSize = 11

    Go.MouseButton1Click:Connect(function()
        Status.Text = "● TELEPORTING TO " .. data.name

        local character = Player.Character
        local root = character and character:FindFirstChild("HumanoidRootPart")

        if root then
            root.CFrame = CFrame.new(data.coords)
            Status.Text = "● ARRIVED AT " .. data.name
        else
            Status.Text = "● CHARACTER NOT FOUND"
        end
    end)
end

createCard(locations[1], 65)
createCard(locations[2], 140)
createCard(locations[3], 215)

-- TAB SWITCHING
local function switchTab(page)
    AimPage.Visible = page == "aim"
    TPPage.Visible = page == "tp"

    AimTab.BackgroundColor3 = page == "aim"
        and Color3.fromRGB(30, 85, 60) or Panel

    TPTab.BackgroundColor3 = page == "tp"
        and Color3.fromRGB(30, 85, 60) or Panel
end

AimTab.MouseButton1Click:Connect(function()
    switchTab("aim")
end)

TPTab.MouseButton1Click:Connect(function()
    switchTab("tp")
end)

switchTab("tp")

print("[TP AIMBOT] V3 LOADED")
print("[TP AIMBOT] 3 LOCATIONS READY")

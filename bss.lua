--==================================================
-- NECTAR | Bee Swarm suite | v6.5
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
local VERSION = "v6.5"

print("[" .. HUB_NAME .. "] loading...")

--==================================================
-- THEME
--==================================================
local C = {
    -- Flat charcoal palette with a restrained honey-gold accent.
    bg = Color3.fromRGB(18, 20, 23),
    bg2 = Color3.fromRGB(22, 24, 27),
    side = Color3.fromRGB(20, 22, 25),
    panel = Color3.fromRGB(27, 30, 34),
    panel2 = Color3.fromRGB(36, 40, 45),
    line = Color3.fromRGB(56, 61, 68),
    text = Color3.fromRGB(231, 233, 236),
    muted = Color3.fromRGB(145, 152, 160),
    accent = Color3.fromRGB(211, 166, 78),
    accent2 = Color3.fromRGB(190, 145, 62),
    accentHover = Color3.fromRGB(229, 190, 112),
    good = Color3.fromRGB(116, 190, 139),
    bad = Color3.fromRGB(208, 104, 104),
}

local WIN_W, WIN_H = 680, 440

do -- key system lives in its own block (keeps the main script under Roblox's 200-variable limit)
--==================================================
-- KEY SYSTEM
--==================================================
-- Edit this block to control who can use the hub.
local KEY_SETTINGS = {
    enabled = true,          -- false = nobody needs a key

    -- DAILY KEY: a new key every day (changes at midnight UTC = midnight UK time
    -- in winter, 1am in summer). The GitHub job posts the same key to Discord.
    -- dailySecret MUST match the KEY_SECRET you set on GitHub. Make it long and random.
    dailyKey = true,
    dailySecret = "BlueTiger_Cloud47_Moon91",
    dailyPrefix = "NECTAR",

    -- ADMIN KEYS: never expire. Give these only to yourself / people you trust.
    adminKeys = {
        "CHANGE-THIS-ADMIN-KEY",
    },

    -- extra keys that never expire (leave empty if you only want the daily key)
    keys = {},

    -- people who skip the key screen entirely
    whitelistIds = {         -- Roblox UserIds (best: these never change)
        1990608997,
        3329059488,
        12099800674,
    },
    whitelistNames = {       -- usernames (not display names), any capitals
        -- "YourFriendName",
    },

    -- OPTIONAL: a raw text link (GitHub raw, Pastebin raw...) so you can change
    -- keys and the whitelist without re-sending the script. One entry per line:
    --   MY-KEY-123        <- a key
    --   id:12345678       <- a UserId that skips the key
    --   user:SomeName     <- a username that skips the key
    --   # comment         <- ignored
    keyUrl = "",

    -- link copied to the clipboard when someone taps GET KEY (Discord invite etc.)
    getKeyLink = "",

    remember = true,         -- remember a working key so it isn't asked again
}

local KEY_FILE = "nectar_key.txt"

-- FNV-1a 32-bit hash, written so it gives exactly the same numbers as the Python bot
local function fnv1a(s)
    local h = 2166136261
    for i = 1, #s do
        h = bit32.bxor(h, string.byte(s, i))
        h = ((h % 256) * 16777216 + h * 403) % 4294967296
    end
    return h
end

local KEY_ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"

local function utcDateString(t)
    local d = os.date("!*t", t or os.time())
    return string.format("%04d-%02d-%02d", d.year, d.month, d.day)
end

-- today's key, e.g. NECTAR-7KQ2-M9XD
local function dailyKeyFor(dateStr)
    local seed = KEY_SETTINGS.dailySecret .. "|" .. dateStr
    local out = {}
    for part = 1, 2 do
        local h = fnv1a(seed .. "#" .. part)
        local chunk = ""
        for _ = 1, 4 do
            local idx = h % 32 + 1
            chunk = chunk .. KEY_ALPHABET:sub(idx, idx)
            h = math.floor(h / 32)
        end
        out[part] = chunk
    end
    return KEY_SETTINGS.dailyPrefix .. "-" .. out[1] .. "-" .. out[2]
end

local function keyGate()
    if not KEY_SETTINGS.enabled then return true end

    local function trim(s)
        return (tostring(s):gsub("^%s+", ""):gsub("%s+$", ""))
    end

    local keys, ids, names = {}, {}, {}
    local function addKey(k)
        k = trim(k)
        if k ~= "" then keys[k] = true end
    end
    for _, k in ipairs(KEY_SETTINGS.keys) do addKey(k) end
    for _, k in ipairs(KEY_SETTINGS.adminKeys) do addKey(k) end
    if KEY_SETTINGS.dailyKey then
        addKey(dailyKeyFor(utcDateString()))
    end
    for _, id in ipairs(KEY_SETTINGS.whitelistIds) do
        local n = tonumber(id)
        if n then ids[n] = true end
    end
    for _, n in ipairs(KEY_SETTINGS.whitelistNames) do
        names[trim(n):lower()] = true
    end

    -- pull extra keys / whitelist from the online list
    if KEY_SETTINGS.keyUrl ~= "" then
        local ok, body = pcall(function()
            return game:HttpGet(KEY_SETTINGS.keyUrl)
        end)
        if ok and type(body) == "string" then
            for line in body:gmatch("[^\r\n]+") do
                line = trim(line)
                local lower = line:lower()
                if line == "" or line:sub(1, 1) == "#" then
                    -- skip
                elseif lower:sub(1, 3) == "id:" then
                    local n = tonumber(trim(line:sub(4)))
                    if n then ids[n] = true end
                elseif lower:sub(1, 5) == "user:" then
                    names[trim(line:sub(6)):lower()] = true
                else
                    addKey(line)
                end
            end
        else
            warn("[" .. HUB_NAME .. "] could not load the online key list")
        end
    end

    -- whitelisted? straight in
    if ids[Player.UserId] or names[Player.Name:lower()] then
        print("[" .. HUB_NAME .. "] whitelisted, skipping key")
        return true
    end

    -- saved key still valid? straight in
    if KEY_SETTINGS.remember then
        local ok, saved = pcall(function()
            if readfile and isfile and isfile(KEY_FILE) then
                return trim(readfile(KEY_FILE))
            end
        end)
        if ok and saved and keys[saved] then
            return true
        end
    end

    -- key screen ------------------------------------------------
    local function mk(class, props, parent)
        local o = Instance.new(class)
        for k, v in pairs(props or {}) do o[k] = v end
        if parent then o.Parent = parent end
        return o
    end
    local function corner(o, r) mk("UICorner", { CornerRadius = UDim.new(0, r) }, o) end
    local function stroke(o, col) mk("UIStroke", { Color = col, Transparency = 0.2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, o) end

    local holder = CoreGui
    pcall(function()
        local h = gethui()
        if typeof(h) == "Instance" then holder = h end
    end)
    for _, h in ipairs({ CoreGui, holder }) do
        pcall(function()
            local old = h:FindFirstChild("NectarKey")
            if old then old:Destroy() end
        end)
    end

    local kGui = mk("ScreenGui", {
        Name = "NectarKey",
        ResetOnSpawn = false,
        IgnoreGuiInset = true,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
    }, holder)

    local panel = mk("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(340, 206),
        BackgroundColor3 = C.panel,
        BorderSizePixel = 0,
    }, kGui)
    corner(panel, 8)
    stroke(panel, C.line)

    local cam = workspace.CurrentCamera
    local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
    mk("UIScale", { Scale = math.clamp(math.min((vp.X - 24) / 340, (vp.Y - 24) / 206), 0.6, 1) }, panel)

    local function label(text, pos, size, col, font, ts, align)
        return mk("TextLabel", {
            Position = pos, Size = size, BackgroundTransparency = 1, Text = text,
            TextColor3 = col, Font = font, TextSize = ts,
            TextXAlignment = align or Enum.TextXAlignment.Left,
        }, panel)
    end
    local function button(text, pos, size, bg, fg)
        local b = mk("TextButton", {
            Position = pos, Size = size, BackgroundColor3 = bg, Text = text,
            TextColor3 = fg, Font = Enum.Font.GothamMedium, TextSize = 12,
            AutoButtonColor = true, BorderSizePixel = 0,
        }, panel)
        corner(b, 6)
        return b
    end

    label(HUB_NAME .. "  /  KEY", UDim2.fromOffset(18, 14), UDim2.fromOffset(250, 24), C.text, Enum.Font.GothamSemibold, 18)
    local sub = "Enter your key to continue"
    if KEY_SETTINGS.dailyKey then
        local d = os.date("!*t")
        local left = 86400 - (d.hour * 3600 + d.min * 60 + d.sec)
        sub = string.format("Daily key from the Discord  |  resets in %dh %dm", math.floor(left / 3600), math.floor((left % 3600) / 60))
    end
    label(sub, UDim2.fromOffset(18, 38), UDim2.fromOffset(300, 14), C.muted, Enum.Font.Gotham, 10)

    local closeK = button("x", UDim2.new(1, -44, 0, 14), UDim2.fromOffset(28, 28), Color3.fromRGB(54, 34, 38), C.bad)

    local box = mk("TextBox", {
        Position = UDim2.fromOffset(18, 66),
        Size = UDim2.new(1, -36, 0, 38),
        BackgroundColor3 = C.bg,
        BorderSizePixel = 0,
        Text = "",
        PlaceholderText = "Paste key here",
        PlaceholderColor3 = C.muted,
        TextColor3 = C.text,
        Font = Enum.Font.GothamMedium,
        TextSize = 13,
        ClearTextOnFocus = false,
    }, panel)
    corner(box, 6)
    stroke(box, C.line)

    local check = button("CHECK KEY", UDim2.fromOffset(18, 114), UDim2.new(0.5, -22, 0, 36), C.accent, C.bg)
    local getKey = button("GET KEY", UDim2.new(0.5, 4, 0, 114), UDim2.new(0.5, -22, 0, 36), C.panel2, C.text)

    local msg = label("", UDim2.fromOffset(18, 160), UDim2.new(1, -36, 0, 30), C.muted, Enum.Font.Gotham, 11)
    msg.TextWrapped = true

    local result = nil
    local lastTry = 0

    local function tryKey()
        if tick() - lastTry < 1 then return end
        lastTry = tick()
        local k = trim(box.Text)
        if keys[k] then
            msg.TextColor3 = C.good
            msg.Text = "Key accepted, loading..."
            if KEY_SETTINGS.remember then
                pcall(function()
                    if writefile then writefile(KEY_FILE, k) end
                end)
            end
            task.wait(0.4)
            result = true
        else
            msg.TextColor3 = C.bad
            msg.Text = (k == "") and "Type a key first." or "Wrong key, try again."
        end
    end

    check.MouseButton1Click:Connect(tryKey)
    box.FocusLost:Connect(function(enter)
        if enter then tryKey() end
    end)

    getKey.MouseButton1Click:Connect(function()
        if KEY_SETTINGS.getKeyLink == "" then
            msg.TextColor3 = C.muted
            msg.Text = "Get today's key in the Discord server."
            return
        end
        local copied = pcall(function() setclipboard(KEY_SETTINGS.getKeyLink) end)
        msg.TextColor3 = C.accent
        msg.Text = copied and "Link copied to your clipboard." or KEY_SETTINGS.getKeyLink
    end)

    closeK.MouseButton1Click:Connect(function()
        result = false
    end)

    repeat task.wait(0.1) until result ~= nil or not kGui.Parent
    pcall(function() kGui:Destroy() end)
    return result == true
end

-- USE AT YOUR OWN RISK screen (shown every time the script runs)
local DISCLAIMER = table.concat({
    "Using scripts in Roblox breaks Roblox's Terms of Use and can get your account warned, banned or reset.",
    "",
    "You choose to run this script and you use it entirely at your own risk. The creator of " .. HUB_NAME .. " is not responsible for any ban, lost items, lost progress or anything else that happens to your account.",
    "",
    "Use an alt account. If you do not agree, press DECLINE.",
}, "\n")

local function disclaimerGate()
    local holder = CoreGui
    pcall(function()
        local h = gethui()
        if typeof(h) == "Instance" then holder = h end
    end)

    local g = Instance.new("ScreenGui")
    g.Name = "NectarTerms"
    g.ResetOnSpawn = false
    g.IgnoreGuiInset = true
    g.Parent = holder

    local panel = Instance.new("Frame")
    panel.AnchorPoint = Vector2.new(0.5, 0.5)
    panel.Position = UDim2.fromScale(0.5, 0.5)
    panel.Size = UDim2.fromOffset(380, 290)
    panel.BackgroundColor3 = C.panel
    panel.BorderSizePixel = 0
    panel.Parent = g
    Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 8)
    local st = Instance.new("UIStroke", panel)
    st.Color = C.line
    st.Transparency = 0.2

    local cam = workspace.CurrentCamera
    local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
    Instance.new("UIScale", panel).Scale = math.clamp(math.min((vp.X - 24) / 380, (vp.Y - 24) / 290), 0.6, 1)

    local title = Instance.new("TextLabel")
    title.Position = UDim2.fromOffset(18, 14)
    title.Size = UDim2.new(1, -36, 0, 24)
    title.BackgroundTransparency = 1
    title.Text = "USE AT YOUR OWN RISK"
    title.TextColor3 = C.bad
    title.Font = Enum.Font.GothamBold
    title.TextSize = 17
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.Parent = panel

    local body = Instance.new("TextLabel")
    body.Position = UDim2.fromOffset(18, 46)
    body.Size = UDim2.new(1, -36, 0, 176)
    body.BackgroundTransparency = 1
    body.Text = DISCLAIMER
    body.TextColor3 = C.text
    body.Font = Enum.Font.Gotham
    body.TextSize = 12
    body.TextWrapped = true
    body.TextXAlignment = Enum.TextXAlignment.Left
    body.TextYAlignment = Enum.TextYAlignment.Top
    body.Parent = panel

    local function btn(text, x, bg, fg)
        local b = Instance.new("TextButton")
        b.Position = UDim2.new(x, x == 0 and 18 or 4, 1, -54)
        b.Size = UDim2.new(0.5, -22, 0, 38)
        b.BackgroundColor3 = bg
        b.TextColor3 = fg
        b.Text = text
        b.Font = Enum.Font.GothamBold
        b.TextSize = 13
        b.BorderSizePixel = 0
        b.Parent = panel
        Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
        return b
    end
    local agreeBtn = btn("I AGREE", 0, C.accent, C.bg)
    local declineBtn = btn("DECLINE", 0.5, Color3.fromRGB(54, 34, 38), C.bad)

    local result = nil
    agreeBtn.MouseButton1Click:Connect(function()
        result = true
    end)
    declineBtn.MouseButton1Click:Connect(function()
        result = false
    end)

    repeat task.wait(0.1) until result ~= nil or not g.Parent
    pcall(function() g:Destroy() end)
    return result == true
end

if not disclaimerGate() then
    print("[" .. HUB_NAME .. "] terms declined, not loading")
    return
end

if not keyGate() then
    print("[" .. HUB_NAME .. "] no valid key, not loading")
    return
end
end -- key system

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
    convert = false,
    convertMins = 30,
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
            -- Walk toward the token without auto-jumping.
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

-- AUTO CONVERT (blessing balloon): every CFG.convertMins minutes, go to base,
-- press once to start, then wait until the "Blessing" counter is gone.
-- how many blessings are shown on screen right now (nil = not found)
local function blessingLeft()
    for d in pairs(textObjs) do
        if d.Parent then
            local t = d.Text
            if t ~= "" then
                t = t:lower():gsub("<[^>]+>", "")
                local n = t:match("blessing%s*x?%s*([%d,]+)")
                if n and isShown(d) then
                    return tonumber((n:gsub(",", ""))) or 0
                end
            end
        end
    end
    return nil
end

local convertNext = tick() + CFG.convertMins * 60
local converting = false

task.spawn(function()
    while GUI.Parent do
        task.wait(1)

        if UI.convertInfo then
            if CFG.convert then
                if converting then
                    UI.convertInfo.Text = "Converting now..."
                else
                    local left = math.max(0, math.floor(convertNext - tick()))
                    UI.convertInfo.Text = string.format("Next convert in %d:%02d", math.floor(left / 60), left % 60)
                end
            else
                UI.convertInfo.Text = "Auto convert is off"
            end
        end

        if CFG.convert and State.farm and not converting and not flying and not goingToField and tick() >= convertNext then
            converting = true
            task.spawn(function()
                -- go to base (the balloon is at your base)
                goToBase()
                local t0 = tick()
                while (flying or goingToField) and tick() - t0 < 25 do task.wait(0.2) end
                task.wait(0.8)

                -- press once to start converting
                setStatus("Converting blessings", C.accent)
                pressE()

                -- wait until the balloon is gone (or 6 min cap). If we can't read
                -- the counter at all, fall back to a 90s wait.
                local started = tick()
                local sawCount = false
                local goneSince = nil
                while State.farm and CFG.convert and tick() - started < 360 do
                    local left = blessingLeft()
                    if left ~= nil then
                        sawCount = true
                        if left <= 0 then
                            goneSince = goneSince or tick()
                            if tick() - goneSince > 2 then break end
                        else
                            goneSince = nil
                        end
                    else
                        if sawCount then
                            -- counter vanished after we saw it = finished
                            goneSince = goneSince or tick()
                            if tick() - goneSince > 2 then break end
                        elseif tick() - started > 90 then
                            break -- never found a counter, give up waiting
                        end
                    end
                    task.wait(1)
                end

                notify("Blessings converted", C.good)
                convertNext = tick() + CFG.convertMins * 60
                converting = false

                -- back to farming
                if State.farm then goToField() end
            end)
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

-- restrained card and button styling; no gradients or oversized hover effects.
local function makeCard(parent, pos, size)
    local f = new("Frame", {
        Position = pos,
        Size = size,
        BackgroundColor3 = C.panel,
        BorderSizePixel = 0,
    }, parent)
    round(f, 7)
    outline(f, C.line, 0.25)
    return f
end

-- style: nil (normal), "accent" or "danger".
local function makeButton(parent, str, pos, size, style)
    local b = new("TextButton", {
        Position = pos,
        Size = size,
        Text = str,
        Font = Enum.Font.GothamMedium,
        TextSize = 12,
        AutoButtonColor = false,
        BorderSizePixel = 0,
    }, parent)
    round(b, 6)

    local base, hover
    if style == "accent" then
        base, hover = C.accent, C.accentHover
        b.TextColor3 = C.bg
    elseif style == "danger" then
        base, hover = Color3.fromRGB(54, 34, 38), Color3.fromRGB(68, 40, 45)
        b.TextColor3 = C.bad
        outline(b, Color3.fromRGB(116, 67, 72), 0.35)
    else
        base, hover = C.panel2, Color3.fromRGB(46, 51, 57)
        b.TextColor3 = C.text
        outline(b, C.line, 0.3)
    end
    b.BackgroundColor3 = base

    b.MouseEnter:Connect(function()
        TweenService:Create(b, TweenInfo.new(0.1), { BackgroundColor3 = hover }):Play()
    end)
    b.MouseLeave:Connect(function()
        TweenService:Create(b, TweenInfo.new(0.1), { BackgroundColor3 = base }):Play()
    end)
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
    -- Solid switch track, no gradient.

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
        TweenService:Create(track, info, { BackgroundColor3 = on and C.accent or C.line }):Play()
        TweenService:Create(knob, info, {
            Position = on and UDim2.fromOffset(23, 3) or UDim2.fromOffset(3, 3),
            BackgroundColor3 = C.text,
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
    makeText(page, title, UDim2.fromOffset(0, 0), UDim2.new(1, 0, 0, 26), C.text, Enum.Font.GothamSemibold, 18)
    makeText(page, subtitle, UDim2.fromOffset(0, 26), UDim2.new(1, 0, 0, 16), C.muted, Enum.Font.Gotham, 10)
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
round(Main, 8)
outline(Main, C.line, 0.1, 1)
new("UIScale", { Scale = fitScale() }, Main)

-- header
local Header = new("Frame", {
    Size = UDim2.new(1, 0, 0, 58),
    BackgroundColor3 = C.panel,
    BorderSizePixel = 0,
}, Main)
round(Header, 8)
new("Frame", {
    Position = UDim2.fromOffset(0, 40),
    Size = UDim2.new(1, 0, 0, 18),
    BackgroundColor3 = C.panel,
    BorderSizePixel = 0,
}, Header)

local accentLine = new("Frame", {
    Position = UDim2.fromOffset(0, 58),
    Size = UDim2.new(1, 0, 0, 1),
    BackgroundColor3 = C.line,
    BorderSizePixel = 0,
}, Main)

-- Simple square mark and compact wordmark.
local logo = new("Frame", {
    Position = UDim2.fromOffset(17, 15),
    Size = UDim2.fromOffset(26, 26),
    BackgroundColor3 = C.accent,
    BorderSizePixel = 0,
}, Header)
round(logo, 5)
makeText(logo, "N", UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), C.bg, Enum.Font.GothamBold, 15, Enum.TextXAlignment.Center)

makeText(Header, HUB_NAME, UDim2.fromOffset(53, 7), UDim2.fromOffset(100, 25), C.text, Enum.Font.GothamSemibold, 18)
makeText(Header, TAGLINE, UDim2.fromOffset(54, 32), UDim2.fromOffset(160, 14), C.muted, Enum.Font.Gotham, 9)

local pill = new("Frame", {
    Position = UDim2.fromOffset(145, 16),
    Size = UDim2.fromOffset(42, 18),
    BackgroundColor3 = C.panel2,
    BorderSizePixel = 0,
}, Header)
round(pill, 5)
makeText(pill, VERSION, UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), C.accent, Enum.Font.GothamMedium, 9, Enum.TextXAlignment.Center)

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
round(toast, 6)
outline(toast, C.line, 0.2)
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
    { "home", "OVERVIEW" },
    { "farm", "FARM" },
    { "prio", "TOKENS" },
    { "fields", "FIELDS" },
    { "vic", "HUNT" },
    { "speed", "SPEED" },
    { "settings", "SETTINGS" },
}

for i, t in ipairs(TABS) do
    local b = new("TextButton", {
        Position = UDim2.fromOffset(10, 10 + (i - 1) * 36),
        Size = UDim2.new(1, -22, 0, 32),
        BackgroundColor3 = C.panel2,
        BackgroundTransparency = 1,
        Text = "",
        AutoButtonColor = false,
        BorderSizePixel = 0,
    }, Sidebar)
    round(b, 6)

    local bar = new("Frame", {
        Position = UDim2.fromOffset(0, 6),
        Size = UDim2.fromOffset(2, 20),
        BackgroundColor3 = C.accent,
        BorderSizePixel = 0,
        Visible = false,
    }, b)
    round(bar, 2)

    local label = makeText(b, t[2], UDim2.fromOffset(14, 0), UDim2.new(1, -22, 1, 0), C.muted, Enum.Font.GothamMedium, 11)
    b.MouseButton1Click:Connect(function() switchTab(t[1]) end)
    tabButtons[t[1]] = { btn = b, bar = bar, label = label }
end

-- player card at the bottom of the sidebar
do
    local me = makeCard(Sidebar, UDim2.new(0, 10, 1, -58), UDim2.new(1, -22, 0, 46))
    local av = new("ImageLabel", {
        Position = UDim2.fromOffset(8, 9),
        Size = UDim2.fromOffset(28, 28),
        BackgroundColor3 = C.panel2,
        BorderSizePixel = 0,
        Image = "",
    }, me)
    round(av, 14)
    makeText(me, Player.DisplayName, UDim2.fromOffset(44, 7), UDim2.new(1, -50, 0, 16), C.text, Enum.Font.GothamMedium, 10)
    makeText(me, "LOCAL PLAYER", UDim2.fromOffset(44, 23), UDim2.new(1, -50, 0, 12), C.muted, Enum.Font.Gotham, 8)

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
pageHeader(Home, "Overview", "Current session")

local function statCard(x, y, title)
    local card = makeCard(Home, UDim2.fromOffset(x, y), UDim2.fromOffset(156, 66))
    makeText(card, title, UDim2.fromOffset(13, 9), UDim2.new(1, -24, 0, 14), C.muted, Enum.Font.GothamMedium, 9)
    return makeText(card, "-", UDim2.fromOffset(13, 27), UDim2.new(1, -24, 0, 27), C.text, Enum.Font.GothamSemibold, 17)
end

local statState = statCard(0, 54, "STATE")
local statField = statCard(168, 54, "FIELD")
local statSpeed = statCard(336, 54, "WALK SPEED")
local statTime = statCard(0, 130, "SESSION")
local statCollected = statCard(168, 130, "TOKENS COLLECTED")
local statRate = statCard(336, 130, "TOKENS / MIN")

local homeStart = makeButton(Home, "START FARM", UDim2.fromOffset(0, 212), UDim2.new(0.5, -6, 0, 44), "accent")
local homeStop = makeButton(Home, "STOP EVERYTHING", UDim2.new(0.5, 6, 0, 212), UDim2.new(0.5, -6, 0, 44), "danger")
homeStart.TextSize = 14
homeStop.TextSize = 14

local tipCard = makeCard(Home, UDim2.fromOffset(0, 268), UDim2.new(1, 0, 0, 46))
makeText(tipCard, "NOTE", UDim2.fromOffset(14, 6), UDim2.fromOffset(60, 14), C.accent, Enum.Font.GothamMedium, 9)
makeText(tipCard, "Token preferences are available in the TOKENS tab.", UDim2.fromOffset(14, 22), UDim2.new(1, -28, 0, 16), C.muted, Enum.Font.Gotham, 10)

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
    fill.BackgroundColor3 = C.accent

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
    dot.BackgroundColor3 = C.accent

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
    CanvasSize = UDim2.new(0, 0, 0, 420),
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

toggleRow(setScroll, 288, "Auto convert", "Go to base and convert the blessing balloon", function(on)
    CFG.convert = on
    saveConfig()
    if on then notify("Auto convert on", C.good) else notify("Auto convert off", C.muted) end
end, CFG.convert)

local convertLabel
convertLabel = stepper(setScroll, 336, "Convert every (mins)", tostring(CFG.convertMins), function(d)
    CFG.convertMins = math.clamp(CFG.convertMins + d * 5, 5, 180)
    convertLabel.Text = tostring(CFG.convertMins)
    saveConfig()
end)

UI.convertInfo = makeText(setScroll, "Auto convert is off", UDim2.fromOffset(0, 386), UDim2.new(1, 0, 0, 16), C.muted, Enum.Font.Gotham, 11)
makeText(setScroll, "Stand on your base so SET BASE points at the balloon spot.", UDim2.fromOffset(0, 402), UDim2.new(1, 0, 0, 16), C.muted, Enum.Font.Gotham, 10)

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
round(Fab, 7)
Fab.BackgroundColor3 = C.accent
outline(Fab, C.line, 0.15, 1)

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

    local panel = new("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(360, 142),
        BackgroundColor3 = C.panel,
        BorderSizePixel = 0,
        ZIndex = 51,
    }, L)
    round(panel, 7)
    outline(panel, C.line, 0.15)

    makeText(panel, HUB_NAME, UDim2.fromOffset(18, 14), UDim2.fromOffset(180, 26), C.text, Enum.Font.GothamSemibold, 20)
    makeText(panel, VERSION .. "  /  " .. TAGLINE, UDim2.fromOffset(19, 41), UDim2.fromOffset(250, 16), C.muted, Enum.Font.Gotham, 9)

    local track = new("Frame", {
        Position = UDim2.fromOffset(19, 82),
        Size = UDim2.new(1, -38, 0, 5),
        BackgroundColor3 = C.line,
        BorderSizePixel = 0,
        ZIndex = 52,
    }, panel)
    round(track, 3)

    local fill = new("Frame", {
        Size = UDim2.fromScale(0, 1),
        BackgroundColor3 = C.accent,
        BorderSizePixel = 0,
        ZIndex = 53,
    }, track)
    round(fill, 3)

    local status = makeText(panel, "Starting", UDim2.fromOffset(19, 96), UDim2.new(1, -82, 0, 18), C.muted, Enum.Font.Gotham, 10)
    status.ZIndex = 52
    local pct = makeText(panel, "0%", UDim2.new(1, -58, 0, 96), UDim2.fromOffset(39, 18), C.accent, Enum.Font.GothamMedium, 10, Enum.TextXAlignment.Right)
    pct.ZIndex = 52

    local steps = {
        "Starting",
        "Loading interface",
        "Preparing controls",
        "Finishing setup",
        "Ready",
    }

    local lastStep = 0
    for i = 0, 100 do
        fill.Size = UDim2.fromScale(i / 100, 1)
        pct.Text = i .. "%"
        local stepIdx = math.min(#steps, math.floor(i / 100 * #steps) + 1)
        if stepIdx ~= lastStep then
            lastStep = stepIdx
            status.Text = steps[stepIdx]
        end
        task.wait(0.028)
    end
    task.wait(0.2)

    for _, d in ipairs(L:GetDescendants()) do
        if d:IsA("TextLabel") then
            TweenService:Create(d, TweenInfo.new(0.2), { TextTransparency = 1 }):Play()
        elseif d:IsA("Frame") then
            TweenService:Create(d, TweenInfo.new(0.2), { BackgroundTransparency = 1 }):Play()
        elseif d:IsA("UIStroke") then
            TweenService:Create(d, TweenInfo.new(0.2), { Transparency = 1 }):Play()
        end
    end
    TweenService:Create(L, TweenInfo.new(0.2), { BackgroundTransparency = 1 }):Play()
    task.wait(0.25)
    L:Destroy()

    -- show the window
    local scale = Main:FindFirstChildOfClass("UIScale")
    local target = fitScale()
    scale.Scale = target * 0.96
    Main.Visible = true
    Fab.Visible = true
    TweenService:Create(scale, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = target }):Play()
    uiReady = true
    notify(HUB_NAME .. " ready", C.accent)
end)
print("[" .. HUB_NAME .. "] " .. VERSION .. " LOADED")

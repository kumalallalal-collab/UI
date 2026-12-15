--=====================================================================
--  GrynX Hub - UI + World Events only
--  Stripped from the full script: just the window / sidebar / widgets / toasts /
--  search / config, and the Home tab (hero, stat tiles, World Events card).
--  Everything else (farms, sea, ESP, teleports, misc, side panel...) is gone,
--  so this is a clean base for reworking.
--  Re-executing it fully stops the old run.
--=====================================================================

-- Warm-up: let the game, the player and the GUI finish loading before the (big) script starts building.
-- (Running a tiny script first used to stop the crash, this gives the game that same head start.)
do
    if not game:IsLoaded() then game.Loaded:Wait() end
    local Pl = game:GetService("Players")
    while not Pl.LocalPlayer do task.wait() end
    Pl.LocalPlayer:WaitForChild("PlayerGui", 15)
    task.wait(2)
end

local Players           = game:GetService("Players")
local UIS               = game:GetService("UserInputService")
local TS                = game:GetService("TweenService")
local HttpService       = game:GetService("HttpService")

local CoreGui           = game:GetService("CoreGui")
local RunService        = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local player            = Players.LocalPlayer
local RS                = ReplicatedStorage

local env = (getgenv and getgenv()) or _G
if env.__ProjectUnload then pcall(env.__ProjectUnload); env.__ProjectUnload = nil end

-- per-run alive flag: every background loop checks Alive.on, so closing the
-- GUI (or re-executing) really stops everything from the old run
local Alive = { on = true }

-- forward declarations
local Notify
local Hooks = {}
local Reg   = {}
local stopBoatTween
local saveConfig
local State 


--=====================================================================
-- palette
--=====================================================================
local P = {
    bg       = Color3.fromRGB(30, 31, 34),
    bg2      = Color3.fromRGB(33, 34, 37),
    panel    = Color3.fromRGB(40, 42, 45),
    card     = Color3.fromRGB(47, 49, 53),
    row      = Color3.fromRGB(58, 60, 66),
    rowHover = Color3.fromRGB(68, 70, 77),
    track    = Color3.fromRGB(72, 74, 80),
    line     = Color3.fromRGB(58, 60, 65),
    text     = Color3.fromRGB(242, 243, 245),
    dim      = Color3.fromRGB(158, 163, 172),
    sub      = Color3.fromRGB(112, 117, 128),
    accent   = Color3.fromRGB(167, 139, 250),
    red      = Color3.fromRGB(230, 85, 85),
    green    = Color3.fromRGB(80, 200, 120),
}

local ACCENTS = {
    Grey=Color3.fromRGB(148,156,172), White=Color3.fromRGB(232,235,242),
    Slate=Color3.fromRGB(100,116,139), Lavender=Color3.fromRGB(167,139,250),
    Red=Color3.fromRGB(232,74,74), Blue=Color3.fromRGB(96,165,250),
    Purple=Color3.fromRGB(139,92,246), NeonPurple=Color3.fromRGB(186,66,255),
    NeonGreen=Color3.fromRGB(70,240,140), NeonPink=Color3.fromRGB(255,74,190),
    Cyan=Color3.fromRGB(64,220,226), Orange=Color3.fromRGB(255,148,48),
    Rainbow=Color3.fromRGB(255,90,200),
}



--=====================================================================
-- state + config
--=====================================================================
State = {}
local CONFIG_FILE = "project_config.json"

saveConfig = function()
    if not writefile then return false end
    return (pcall(function() writefile(CONFIG_FILE, HttpService:JSONEncode(State)) end))
end
local function loadConfig()
    if not (readfile and isfile) then return end
    if not isfile(CONFIG_FILE) then return end
    local ok, data = pcall(function() return HttpService:JSONDecode(readfile(CONFIG_FILE)) end)
    if ok and type(data) == "table" then
        for k, v in pairs(data) do State[k] = v end
    end
end
loadConfig()
if ACCENTS[State.Accent] then P.accent = ACCENTS[State.Accent] end

local saveToken = 0
local function scheduleSave()
    saveToken += 1
    local t = saveToken
    task.delay(1, function() if t == saveToken then saveConfig() end end)
end

--=====================================================================
-- utils
--=====================================================================
local Conns = {}
local function track(conn) Conns[#Conns + 1] = conn return conn end

local function c(class, props, parent)
    local o = Instance.new(class)
    local par
    if props then
        for k, v in pairs(props) do
            if k == "Parent" then par = v else o[k] = v end
        end
    end
    o.Parent = parent or par
    return o
end
local function round(o, r) c("UICorner", {CornerRadius = UDim.new(0, r or 8)}, o) return o end
local function stroke(o, col, th, tr)
    return c("UIStroke", {
        Color = col or P.line, Thickness = th or 1, Transparency = tr or 0,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
    }, o)
end
local function pad(o, t, b, l, r)
    c("UIPadding", {
        PaddingTop = UDim.new(0, t or 0), PaddingBottom = UDim.new(0, b or 0),
        PaddingLeft = UDim.new(0, l or 0), PaddingRight = UDim.new(0, r or 0),
    }, o)
    return o
end

local T_FAST = TweenInfo.new(0.15, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
local T_MED  = TweenInfo.new(0.26, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
local T_BACK = TweenInfo.new(0.32, Enum.EasingStyle.Back,  Enum.EasingDirection.Out)
local T_NOW  = TweenInfo.new(0)
local function tween(o, info, props)
    local t = TS:Create(o, info or T_FAST, props)
    t:Play()
    return t
end

local Themed = {}
local function themed(fn) Themed[#Themed + 1] = fn; fn(P.accent) end
local function setAccent(col)
    if not col then return end
    P.accent = col
    for _, fn in ipairs(Themed) do pcall(fn, col) end
end

local function isPress(i)
    return i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch
end
local function isMove(i)
    return i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch
end

local function chevron(parent, pos, col)
    local f = c("Frame", {
        Size = UDim2.fromOffset(12, 12), Position = pos, AnchorPoint = Vector2.new(0.5, 0.5),
        BackgroundTransparency = 1, Parent = parent,
    })
    for i = 1, 2 do
        round(c("Frame", {
            Size = UDim2.fromOffset(7, 2), AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromOffset(i == 1 and 4 or 8, 5), Rotation = i == 1 and 45 or -45,
            BackgroundColor3 = col or P.dim, BorderSizePixel = 0, Parent = f,
        }), 1)
    end
    return f
end

-- throttled toast so a failing loop can never spam the screen
local lastWarn = {}
local function notifyOnce(key, msg, kind, gap)
    local now = tick()
    if lastWarn[key] and now - lastWarn[key] < (gap or 5) then return end
    lastWarn[key] = now
    if Notify then Notify(msg, kind) end
end


--=====================================================================
-- utils
--=====================================================================
local Conns = {}
local function track(conn) Conns[#Conns + 1] = conn return conn end

local function c(class, props, parent)
    local o = Instance.new(class)
    local par
    if props then
        for k, v in pairs(props) do
            if k == "Parent" then par = v else o[k] = v end
        end
    end
    o.Parent = parent or par
    return o
end
local function round(o, r) c("UICorner", {CornerRadius = UDim.new(0, r or 8)}, o) return o end
local function stroke(o, col, th, tr)
    return c("UIStroke", {
        Color = col or P.line, Thickness = th or 1, Transparency = tr or 0,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
    }, o)
end
local function pad(o, t, b, l, r)
    c("UIPadding", {
        PaddingTop = UDim.new(0, t or 0), PaddingBottom = UDim.new(0, b or 0),
        PaddingLeft = UDim.new(0, l or 0), PaddingRight = UDim.new(0, r or 0),
    }, o)
    return o
end

local T_FAST = TweenInfo.new(0.15, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
local T_MED  = TweenInfo.new(0.26, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
local T_BACK = TweenInfo.new(0.32, Enum.EasingStyle.Back,  Enum.EasingDirection.Out)
local T_NOW  = TweenInfo.new(0)
local function tween(o, info, props)
    local t = TS:Create(o, info or T_FAST, props)
    t:Play()
    return t
end

local Themed = {}
local function themed(fn) Themed[#Themed + 1] = fn; fn(P.accent) end
local function setAccent(col)
    if not col then return end
    P.accent = col
    for _, fn in ipairs(Themed) do pcall(fn, col) end
end

local function isPress(i)
    return i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch
end
local function isMove(i)
    return i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch
end

local function chevron(parent, pos, col)
    local f = c("Frame", {
        Size = UDim2.fromOffset(12, 12), Position = pos, AnchorPoint = Vector2.new(0.5, 0.5),
        BackgroundTransparency = 1, Parent = parent,
    })
    for i = 1, 2 do
        round(c("Frame", {
            Size = UDim2.fromOffset(7, 2), AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromOffset(i == 1 and 4 or 8, 5), Rotation = i == 1 and 45 or -45,
            BackgroundColor3 = col or P.dim, BorderSizePixel = 0, Parent = f,
        }), 1)
    end
    return f
end

-- throttled toast so a failing loop can never spam the screen
local lastWarn = {}
local function notifyOnce(key, msg, kind, gap)
    local now = tick()
    if lastWarn[key] and now - lastWarn[key] < (gap or 5) then return end
    lastWarn[key] = now
    if Notify then Notify(msg, kind) end
end


--=====================================================================
-- special islands (used by the World Events card)
--=====================================================================
local STOP_SAIL_ISLANDS, findSpecialIsland

STOP_SAIL_ISLANDS = {
    Mirage       = { enabled = false, aliases = {"Mirage Island", "MysticIsland"},         display = "Mirage Island" },
    Prehistoric  = { enabled = false, aliases = {"Prehistoric Island", "PrehistoricIsland"}, display = "Prehistoric Island" },
    Frozen       = { enabled = false, aliases = {"Frozen Dimension", "FrozenDimension"},    display = "Frozen Dimension" },
    Kitsune      = { enabled = false, aliases = {"Kitsune Island", "KitsuneIsland"},         display = "Kitsune Island" },
}

findSpecialIsland = function(entry)
    local map = workspace:FindFirstChild("Map")
    if map then
        if entry.display == "Prehistoric Island" then
            local pi = map:FindFirstChild("PrehistoricIsland")
            if pi then return pi end
        elseif entry.display == "Mirage Island" then
            local mi = map:FindFirstChild("MysticIsland")
            if mi then return mi end
        elseif entry.display == "Frozen Dimension" then
            local fd = map:FindFirstChild("FrozenDimension")
            if fd then return fd end
        elseif entry.display == "Kitsune Island" then
            local ki = map:FindFirstChild("KitsuneIsland")
            if ki then return ki end
        end
    end
    if entry.display == "Kitsune Island" then
        local wk = workspace:FindFirstChild("KitsuneIsland")
        if wk then return wk end
    end

    local locs = workspace:FindFirstChild("_WorldOrigin")
    locs = locs and locs:FindFirstChild("Locations")
    if locs then
        for _, n in ipairs(entry.aliases) do
            local o = locs:FindFirstChild(n)
            if o then return o end
        end
    end

    if map then
        for _, n in ipairs(entry.aliases) do
            local o = map:FindFirstChild(n)
            if o then return o end
        end
    end
    return nil
end


--=====================================================================
-- screen gui
--=====================================================================
for _, parent in ipairs({CoreGui, player:FindFirstChild("PlayerGui"), gethui and gethui() or nil}) do
    pcall(function()
        local old = parent:FindFirstChild("Project")
        if old then old:Destroy() end
    end)
end

local Screen = c("ScreenGui", {
    Name = "Project", ResetOnSpawn = false, IgnoreGuiInset = true,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 100,
})
do
    local ok = false
    if gethui then pcall(function() Screen.Parent = gethui(); ok = true end) end
    if not ok then pcall(function() Screen.Parent = CoreGui; ok = true end) end
    if not ok then Screen.Parent = player:WaitForChild("PlayerGui") end
end

local function destroyAll()
    saveConfig()
    Alive.on = false
    
    for _, cn in ipairs(Conns) do pcall(function() cn:Disconnect() end) end
    Screen:Destroy()
    if env.__ProjectUnload == destroyAll then env.__ProjectUnload = nil end
end
env.__ProjectUnload = destroyAll

--=====================================================================
-- toasts
--=====================================================================
local ToastHolder = c("Frame", {
    AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -16, 1, -16),
    Size = UDim2.new(0, 260, 1, -32), BackgroundTransparency = 1, ZIndex = 500, Parent = Screen,
})
c("UIListLayout", {
    Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder,
    VerticalAlignment = Enum.VerticalAlignment.Bottom,
    HorizontalAlignment = Enum.HorizontalAlignment.Right, Parent = ToastHolder,
})

local toastN = 0
Notify = function(text, kind)
    if State.DisableNotifications and kind ~= "error" then return end
    toastN += 1
    local col = kind == "error" and P.red or kind == "ok" and P.green or P.accent
    local wrap = c("Frame", {
        Size = UDim2.new(1, 0, 0, 40), BackgroundTransparency = 1,
        LayoutOrder = toastN, Parent = ToastHolder,
    })
    local t = c("CanvasGroup", {
        Size = UDim2.new(1, 0, 1, 0), Position = UDim2.new(0, 40, 0, 0),
        BackgroundColor3 = P.panel, BorderSizePixel = 0, GroupTransparency = 1, Parent = wrap,
    })
    round(t, 10); stroke(t)
    round(c("Frame", {
        Size = UDim2.new(0, 3, 1, -16), Position = UDim2.new(0, 8, 0, 8),
        BackgroundColor3 = col, BorderSizePixel = 0, Parent = t,
    }), 2)
    c("TextLabel", {
        Size = UDim2.new(1, -28, 1, 0), Position = UDim2.new(0, 20, 0, 0),
        BackgroundTransparency = 1, Font = Enum.Font.Gotham, TextSize = 12,
        TextColor3 = P.text, TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd, Text = tostring(text), Parent = t,
    })
    tween(t, T_MED, {Position = UDim2.new(0, 0, 0, 0), GroupTransparency = 0})
    task.delay(2.4, function()
        if not t.Parent then return end
        tween(t, T_MED, {Position = UDim2.new(0, 30, 0, 0), GroupTransparency = 1})
        task.delay(0.3, function() if wrap.Parent then wrap:Destroy() end end)
    end)
end

--=====================================================================
-- window
--=====================================================================
local WIN_W, WIN_H = 800, 520

local Root = c("Frame", {
    Name = "Root", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, 0),
    Size = UDim2.fromOffset(WIN_W, WIN_H), BackgroundTransparency = 1, Parent = Screen,
})
local Scale = c("UIScale", {Scale = 0.88}, Root)
local function fit()
    local v = Screen.AbsoluteSize
    if v.X <= 0 or v.Y <= 0 then return 1 end
    local base = math.clamp(math.min(v.X / (WIN_W + 60), v.Y / (WIN_H + 60)), 0.45, 1)
    local mult = tonumber(State.UiScale) or 1
    return math.clamp(base * mult, 0.4, 1.6)
end

c("ImageLabel", {
    Name = "Shadow", BackgroundTransparency = 1, Image = "rbxassetid://6014261993",
    ImageColor3 = Color3.new(0, 0, 0), ImageTransparency = 0.55,
    ScaleType = Enum.ScaleType.Slice, SliceCenter = Rect.new(49, 49, 450, 450),
    Size = UDim2.new(1, 60, 1, 60), Position = UDim2.new(0, -30, 0, -26), ZIndex = 0, Parent = Root,
})

local Window = c("Frame", {
    Name = "Window", Size = UDim2.new(1, 0, 1, 0), BackgroundColor3 = P.bg,
    BorderSizePixel = 0, Active = true, ClipsDescendants = true, ZIndex = 1, Parent = Root,
})
round(Window, 14)
do
    local ws = stroke(Window, P.accent, 1, 0.55)
    themed(function(a) ws.Color = a end)
end

local PopupLayer = c("Frame", {
    Name = "Popups", Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, ZIndex = 50, Parent = Root,
})
local Blocker = c("TextButton", {
    Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, Text = "",
    AutoButtonColor = false, Visible = false, ZIndex = 1, Parent = PopupLayer,
})
local activePopup
local function closeActivePopup()
    local p = activePopup
    if not p then return end
    activePopup = nil
    Blocker.Visible = false
    if Hooks.SideBlocker then Hooks.SideBlocker.Visible = false end
    tween(p, T_FAST, {Size = UDim2.fromOffset(p.Size.X.Offset, 0), BackgroundTransparency = 1})
    local st = p:FindFirstChildOfClass("UIStroke")
    if st then tween(st, T_FAST, {Transparency = 1}) end
    task.delay(0.2, function() if p then p:Destroy() end end)
end
Blocker.Activated:Connect(closeActivePopup)

local function clampToScreen(t)
    local vs = Screen.AbsoluteSize
    local pos, size = t.AbsolutePosition, t.AbsoluteSize
    local dx, dy = 0, 0
    if pos.X + size.X < 80 then dx = 80 - (pos.X + size.X)
    elseif pos.X > vs.X - 80 then dx = vs.X - 80 - pos.X end
    if pos.Y < 0 then dy = -pos.Y
    elseif pos.Y > vs.Y - 40 then dy = vs.Y - 40 - pos.Y end
    if dx ~= 0 or dy ~= 0 then
        tween(t, T_MED, {Position = t.Position + UDim2.fromOffset(dx, dy)})
    end
end

local function makeDraggable(handle, target, onClick)
    local dragging, moved, startPos, origin = false, false, nil, nil
    handle.InputBegan:Connect(function(i)
        if isPress(i) then
            dragging, moved = true, false
            startPos, origin = i.Position, target.Position
            closeActivePopup()
        end
    end)
    track(UIS.InputChanged:Connect(function(i)
        if dragging and isMove(i) then
            local d = i.Position - startPos
            if d.Magnitude > 4 then moved = true end
            if moved then
                target.Position = UDim2.new(origin.X.Scale, origin.X.Offset + d.X, origin.Y.Scale, origin.Y.Offset + d.Y)
            end
        end
    end))
    track(UIS.InputEnded:Connect(function(i)
        if dragging and isPress(i) then
            dragging = false
            if moved then clampToScreen(target) elseif onClick then onClick() end
        end
    end))
end

local Header = c("Frame", {
    Size = UDim2.new(1, 0, 0, 48), BackgroundColor3 = P.panel, BorderSizePixel = 0, Parent = Window,
})
round(Header, 14)
c("Frame", {
    Size = UDim2.new(1, 0, 0, 24), Position = UDim2.new(0, 0, 1, -24),
    BackgroundColor3 = P.panel, BorderSizePixel = 0, Parent = Header,
})
do
    local hl = c("Frame", {
        Size = UDim2.new(1, 0, 0, 2), Position = UDim2.new(0, 0, 1, -2),
        BackgroundColor3 = P.accent, BorderSizePixel = 0, Parent = Header,
    })
    c("UIGradient", {
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0.1),
            NumberSequenceKeypoint.new(0.6, 0.65),
            NumberSequenceKeypoint.new(1, 1),
        }),
        Parent = hl,
    })
    themed(function(a) hl.BackgroundColor3 = a end)
end

do
local Brand = c("Frame", {
    Size = UDim2.fromOffset(26, 26), Position = UDim2.new(0, 16, 0.5, -13),
    BackgroundColor3 = P.accent, BackgroundTransparency = 1,
    BorderSizePixel = 0, Parent = Header,
})
round(Brand, 7)
stroke(Brand, Color3.new(1, 1, 1), 1.5, 0)

c("ImageLabel", {
    Size = UDim2.new(1, 0, 1, 0),
    BackgroundTransparency = 1,
    Image = "rbxassetid://86882341790051",
    ScaleType = Enum.ScaleType.Fit,
    Parent = Brand,
})
-- pressable: opens / closes the USELESS STUFF box
do
    local brandBtn = c("TextButton", {
        Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, Text = "", AutoButtonColor = false,
        ZIndex = 5, Parent = Brand,
    })
    local brandScale = c("UIScale", nil, Brand)
    brandBtn.MouseEnter:Connect(function() tween(brandScale, T_FAST, {Scale = 1.12}) end)
    brandBtn.MouseLeave:Connect(function() tween(brandScale, T_FAST, {Scale = 1}) end)
    brandBtn.Activated:Connect(function()
        if Hooks.ToggleSide then Hooks.ToggleSide() end
    end)
end

-- centred title: "GrynX Hub" with a starlight gradient, today's date
-- underneath and a few twinkling stars around it
local titleBox = c("Frame", {
    AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, -1),
    Size = UDim2.fromOffset(380, 44), BackgroundTransparency = 1, Parent = Header,
})
local titleLbl = c("TextLabel", {
    Size = UDim2.new(1, 0, 0, 28), Position = UDim2.new(0, 0, 0, 1),
    BackgroundTransparency = 1, Font = Enum.Font.Michroma, TextSize = 22,
    TextColor3 = Color3.new(1, 1, 1), Text = "GrynX Hub", Parent = titleBox,
})
local titleGrad = c("UIGradient", {Parent = titleLbl})
themed(function(a)
    titleGrad.Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0,   Color3.fromRGB(255, 255, 255)),
        ColorSequenceKeypoint.new(0.5, a),
        ColorSequenceKeypoint.new(1,   Color3.fromRGB(255, 255, 255)),
    })
end)
local dateLbl = c("TextLabel", {
    Size = UDim2.new(1, 0, 0, 13), Position = UDim2.new(0, 0, 0, 30),
    BackgroundTransparency = 1, Font = Enum.Font.Gotham, TextSize = 10,
    TextColor3 = P.dim, Text = os.date("%A, %d %B %Y"), Parent = titleBox,
})
local stars = {}
for _, sp in ipairs({{0.02, 6}, {0.10, 28}, {0.17, 12}, {0.84, 10}, {0.92, 30}, {0.98, 14}}) do
    local sz = (#stars % 2 == 0) and 3 or 2
    stars[#stars + 1] = round(c("Frame", {
        Size = UDim2.fromOffset(sz, sz), Position = UDim2.new(sp[1], 0, 0, sp[2]),
        BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.5,
        BorderSizePixel = 0, Parent = titleBox,
    }), 2)
end
task.spawn(function()
    local lastDay = dateLbl.Text
    local n = 0
    while Alive.on do
        local star = stars[math.random(#stars)]
        tween(star, TweenInfo.new(0.6, Enum.EasingStyle.Sine), {BackgroundTransparency = math.random() < 0.5 and 0.05 or 0.85})
        task.wait(0.35)
        n += 1
        if n % 40 == 0 then   -- refresh the date roughly every 14s (handles midnight)
            local today = os.date("%A, %d %B %Y")
            if today ~= lastDay then lastDay = today; dateLbl.Text = today end
        end
    end
end)
end -- brand

local function headerButton(xOff)
    local b = c("TextButton", {
        Size = UDim2.fromOffset(28, 28), Position = UDim2.new(1, xOff, 0.5, -14),
        BackgroundColor3 = P.row, BackgroundTransparency = 1, Text = "",
        AutoButtonColor = false, Parent = Header,
    })
    round(b, 6)
    return b
end
local MinBtn = headerButton(-70)
local minLine = round(c("Frame", {
    Size = UDim2.fromOffset(12, 2), Position = UDim2.new(0.5, -6, 0.5, -1),
    BackgroundColor3 = P.dim, BorderSizePixel = 0, Parent = MinBtn,
}), 1)
MinBtn.MouseEnter:Connect(function() tween(MinBtn, T_FAST, {BackgroundTransparency = 0}); minLine.BackgroundColor3 = P.text end)
MinBtn.MouseLeave:Connect(function() tween(MinBtn, T_FAST, {BackgroundTransparency = 1}); minLine.BackgroundColor3 = P.dim end)

local CloseBtn = headerButton(-34)
local xLines = {}
for i = 1, 2 do
    xLines[i] = round(c("Frame", {
        Size = UDim2.fromOffset(12, 2), Position = UDim2.new(0.5, -6, 0.5, -1),
        BackgroundColor3 = P.dim, BorderSizePixel = 0, Rotation = i == 1 and 45 or -45, Parent = CloseBtn,
    }), 1)
end
CloseBtn.MouseEnter:Connect(function()
    CloseBtn.BackgroundColor3 = P.red
    tween(CloseBtn, T_FAST, {BackgroundTransparency = 0})
    for _, l in ipairs(xLines) do l.BackgroundColor3 = Color3.new(1, 1, 1) end
end)
CloseBtn.MouseLeave:Connect(function()
    tween(CloseBtn, T_FAST, {BackgroundTransparency = 1})
    for _, l in ipairs(xLines) do l.BackgroundColor3 = P.dim end
end)

makeDraggable(Header, Root)

--=====================================================================
-- minimise / orb
--=====================================================================
local minimized = false
local Orb = c("TextButton", {
    Name = "Orb", Size = UDim2.fromOffset(52, 52), Position = UDim2.fromOffset(24, 120),
    BackgroundColor3 = P.accent, BackgroundTransparency = 1,
    BorderSizePixel = 0, Text = "",
    AutoButtonColor = false, ZIndex = 10, Parent = Screen,
})
c("UICorner", {CornerRadius = UDim.new(1, 0)}, Orb)
stroke(Orb, Color3.new(1, 1, 1), 1.5, 0)

do
local OrbImg = c("ImageLabel", {
    Name = "Icon",
    Size = UDim2.new(1, 0, 1, 0),
    Position = UDim2.new(0, 0, 0, 0),
    BackgroundTransparency = 1,
    Image = "rbxassetid://86882341790051",
    ScaleType = Enum.ScaleType.Crop,
    ZIndex = 11,
    Parent = Orb,
})
c("UICorner", {CornerRadius = UDim.new(1, 0)}, OrbImg)

local orbScale = c("UIScale", nil, Orb)
Orb.MouseEnter:Connect(function() tween(orbScale, T_FAST, {Scale = 1.1}) end)
Orb.MouseLeave:Connect(function() tween(orbScale, T_FAST, {Scale = 1}) end)
end -- orb icon

local function setMinimized(v)
    if v == minimized then return end
    minimized = v
    closeActivePopup()
    if v then
        tween(Scale, T_FAST, {Scale = fit() * 0.85})
        task.delay(0.15, function() if minimized then Root.Visible = false end end)
    else
        Root.Visible = true
        Scale.Scale = fit() * 0.85
        tween(Scale, T_BACK, {Scale = fit()})
    end
end

makeDraggable(Orb, Orb, function() setMinimized(not minimized) end)
MinBtn.Activated:Connect(function() setMinimized(true) end)

-- Menu key: any keyboard key, picked in Misc > Random Stuff > Menu Keybind
-- (saved as State.MenuKey, defaults to RightShift). We ignore gameProcessed on
-- purpose because the game binds some keys (e.g. Shift) and would swallow them.
Hooks.MenuKeyListeners = {}
Hooks.BindingMenuKey = false
Hooks.GetMenuKey = function()
    local ok, kc = pcall(function() return Enum.KeyCode[State.MenuKey or "RightShift"] end)
    if ok and kc then return kc end
    return Enum.KeyCode.RightShift
end
Hooks.SetMenuKey = function(kc)
    State.MenuKey = kc.Name
    saveConfig()
    for _, fn in ipairs(Hooks.MenuKeyListeners) do pcall(fn, kc.Name) end
end
track(UIS.InputBegan:Connect(function(i)
    if i.UserInputType ~= Enum.UserInputType.Keyboard then return end
    if Hooks.BindingMenuKey then return end
    if i.KeyCode ~= Hooks.GetMenuKey() then return end
    if UIS:GetFocusedTextBox() then return end
    setMinimized(not minimized)
end))
track(Screen:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
    if not minimized then Scale.Scale = fit() end
end))

--=====================================================================
-- close confirm
--=====================================================================
local confirmOpen = false
local function showCloseConfirm()
    if confirmOpen then return end
    confirmOpen = true
    closeActivePopup()

    local backdrop = c("TextButton", {
        Size = UDim2.new(1, 0, 1, 0), BackgroundColor3 = Color3.new(0, 0, 0),
        BackgroundTransparency = 1, Text = "", AutoButtonColor = false, BorderSizePixel = 0,
        ZIndex = 300, Parent = Screen,
    })
    local dialog = c("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, 0),
        Size = UDim2.fromOffset(340, 160), BackgroundColor3 = P.panel, BorderSizePixel = 0, Parent = backdrop,
    })
    local ds = c("UIScale", {Scale = 0.9}, dialog)
    round(dialog, 12); stroke(dialog)

    c("TextLabel", {
        Size = UDim2.new(1, -40, 0, 26), Position = UDim2.new(0, 20, 0, 24), BackgroundTransparency = 1,
        Font = Enum.Font.GothamBold, TextSize = 16, TextColor3 = P.text,
        TextXAlignment = Enum.TextXAlignment.Left, Text = "Close Project?", Parent = dialog,
    })
    c("TextLabel", {
        Size = UDim2.new(1, -40, 0, 18), Position = UDim2.new(0, 20, 0, 54), BackgroundTransparency = 1,
        Font = Enum.Font.Gotham, TextSize = 12, TextColor3 = P.dim,
        TextXAlignment = Enum.TextXAlignment.Left, Text = "Your settings will be saved.", Parent = dialog,
    })

    local function dialogButton(text, x, bg, fg)
        local b = c("TextButton", {
            Size = UDim2.new(0.5, -26, 0, 36), Position = x, BackgroundColor3 = bg,
            BorderSizePixel = 0, Text = text, Font = Enum.Font.GothamMedium, TextSize = 13,
            TextColor3 = fg, AutoButtonColor = false, Parent = dialog,
        })
        round(b, 8)
        return b
    end
    local stay  = dialogButton("Stay",  UDim2.new(0, 20, 1, -56), P.row, P.text)
    local leave = dialogButton("Leave", UDim2.new(0.5, 6, 1, -56), P.accent, Color3.new(1, 1, 1))

    local function dismiss()
        confirmOpen = false
        tween(backdrop, T_FAST, {BackgroundTransparency = 1})
        tween(ds, T_FAST, {Scale = 0.9})
        task.delay(0.18, function() backdrop:Destroy() end)
    end
    stay.Activated:Connect(dismiss)
    backdrop.Activated:Connect(dismiss)
    leave.Activated:Connect(destroyAll)

    tween(backdrop, T_MED, {BackgroundTransparency = 0.55})
    tween(ds, T_BACK, {Scale = 1})
end
CloseBtn.Activated:Connect(showCloseConfirm)

--=====================================================================
-- sidebar
--=====================================================================
local Sidebar = c("Frame", {
    Size = UDim2.new(0, 200, 1, -48), Position = UDim2.new(0, 0, 0, 48),
    BackgroundTransparency = 1, Parent = Window,
})
c("Frame", {
    Size = UDim2.new(0, 1, 1, 0), Position = UDim2.new(1, -1, 0, 0),
    BackgroundColor3 = P.line, BorderSizePixel = 0, Parent = Sidebar,
})

local searchBox = c("TextBox", {
    Size = UDim2.new(1, -20, 0, 30), Position = UDim2.new(0, 10, 0, 10),
    BackgroundColor3 = P.row, BorderSizePixel = 0, Font = Enum.Font.Gotham, TextSize = 12,
    TextColor3 = P.text, PlaceholderText = "Search", PlaceholderColor3 = P.sub, Text = "",
    ClearTextOnFocus = false, TextXAlignment = Enum.TextXAlignment.Left, Parent = Sidebar,
})
round(searchBox, 6); pad(searchBox, 0, 0, 10, 10)
local searchRing = stroke(searchBox, P.accent, 1, 1)
themed(function(a) searchRing.Color = a end)
searchBox.Focused:Connect(function() tween(searchRing, T_FAST, {Transparency = 0}) end)
searchBox.FocusLost:Connect(function() tween(searchRing, T_FAST, {Transparency = 1}) end)

local tabList = c("ScrollingFrame", {
    Size = UDim2.new(1, 0, 1, -122), Position = UDim2.new(0, 0, 0, 50),
    BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 0,
    CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, Parent = Sidebar,
})
c("UIListLayout", {Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder, Parent = tabList})
pad(tabList, 4, 4, 10, 10)

do
local UserCard = c("Frame", {
    Size = UDim2.new(1, -20, 0, 64), Position = UDim2.new(0, 10, 1, -74),
    BackgroundColor3 = P.panel, BorderSizePixel = 0, Parent = Sidebar,
})
round(UserCard, 8)

local Avatar = c("Frame", {
    Size = UDim2.fromOffset(40, 40), Position = UDim2.new(0, 10, 0.5, -20),
    BackgroundColor3 = P.accent, BorderSizePixel = 0, Parent = UserCard,
})
round(Avatar, 20)
themed(function(a) Avatar.BackgroundColor3 = a end)
local avatarLetter = c("TextLabel", {
    Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, Font = Enum.Font.GothamBold,
    TextSize = 16, TextColor3 = Color3.new(1, 1, 1),
    Text = string.upper(string.sub(player.DisplayName, 1, 1)), Parent = Avatar,
})
local avatarImg = round(c("ImageLabel", {
    Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, Visible = false, Parent = Avatar,
}), 20)
task.spawn(function()
    local ok, img = pcall(function()
        return Players:GetUserThumbnailAsync(player.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size48x48)
    end)
    if ok and img and Avatar.Parent then
        avatarImg.Image = img; avatarImg.Visible = true; avatarLetter.Visible = false
    end
end)
local statusRing = round(c("Frame", {
    Size = UDim2.fromOffset(16, 16), Position = UDim2.fromOffset(38, 40),
    BackgroundColor3 = P.panel, BorderSizePixel = 0, Parent = UserCard,
}), 8)
round(c("Frame", {
    Size = UDim2.fromOffset(10, 10), Position = UDim2.fromOffset(3, 3),
    BackgroundColor3 = P.green, BorderSizePixel = 0, Parent = statusRing,
}), 5)

c("TextLabel", {
    Size = UDim2.new(1, -70, 0, 18), Position = UDim2.new(0, 62, 0, 12), BackgroundTransparency = 1,
    Font = Enum.Font.GothamBold, TextSize = 15, TextColor3 = P.text,
    TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd,
    Text = player.DisplayName, Parent = UserCard,
})

-- 🎯 ROBUST ROLE SYSTEM
local ROLES = {
    ["soirmage"] = "DEVELOPER",
    ["fullbloxfruit_100"] = "TESTER",
}

local pName = string.lower(player.Name)
local pDisplay = string.lower(player.DisplayName)
local myRole = ROLES[pName] or ROLES[pDisplay] or "MEMBER"

local roleColor1 = P.accent
local roleColor2 = Color3.fromRGB(255, 100, 200)

if myRole == "TESTER" then
    roleColor1 = Color3.fromRGB(80, 200, 120) -- Green
    roleColor2 = Color3.fromRGB(64, 220, 226) -- Cyan
elseif myRole == "MEMBER" then
    roleColor1 = Color3.fromRGB(100, 116, 139) -- Slate Grey
    roleColor2 = Color3.fromRGB(148, 156, 172) -- Light Grey
end

local roleBadge = c("Frame", {
    Size = UDim2.new(0, 0, 0, 18),
    AutomaticSize = Enum.AutomaticSize.X,
    Position = UDim2.new(0, 62, 0, 34),
    BackgroundColor3 = roleColor1,
    BorderSizePixel = 0,
    Parent = UserCard,
})
round(roleBadge, 4)
pad(roleBadge, 0, 0, 6, 6)

local badgeGrad = c("UIGradient", {
    Color = ColorSequence.new(roleColor1, roleColor2),
    Rotation = 90,
    Parent = roleBadge
})

themed(function(accentColor)
    if myRole == "DEVELOPER" then
        roleBadge.BackgroundColor3 = accentColor
        if badgeGrad then
            badgeGrad.Color = ColorSequence.new(accentColor, roleColor2)
        end
    else
        roleBadge.BackgroundColor3 = roleColor1
    end
end)

c("TextLabel", {
    Size = UDim2.new(0, 0, 1, 0),
    AutomaticSize = Enum.AutomaticSize.X,
    BackgroundTransparency = 1,
    Font = Enum.Font.GothamBold,
    TextSize = 9,
    TextColor3 = Color3.new(1, 1, 1),
    TextXAlignment = Enum.TextXAlignment.Center,
    Text = "« " .. myRole .. " »", -- 🎯 This uses the dynamic role!
    Parent = roleBadge,
}) 
end -- closes the "do" from line 1616 (user card)
--=====================================================================
-- content + pages
--=====================================================================
local Content = c("Frame", {
    Size = UDim2.new(1, -200, 1, -48), Position = UDim2.new(0, 200, 0, 48),
    BackgroundTransparency = 1, Parent = Window,
})
local NoResults = c("TextLabel", {
    Size = UDim2.new(1, 0, 0, 30), Position = UDim2.new(0, 0, 0.5, -15), BackgroundTransparency = 1,
    Font = Enum.Font.Gotham, TextSize = 13, TextColor3 = P.sub, Text = "No results",
    Visible = false, Parent = Content,
})

local Pages, Groups = {}, {}
local BASE_POS = UDim2.new(0, 12, 0, 10)

local function newPage(name)
    local g = c("CanvasGroup", {
        Size = UDim2.new(1, -12, 1, -20), Position = BASE_POS, BackgroundTransparency = 1,
        GroupTransparency = 1, Visible = false, Parent = Content,
    })
    local sf = c("ScrollingFrame", {
        Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, BorderSizePixel = 0,
        ScrollBarThickness = 3, ScrollBarImageTransparency = 0.4, VerticalScrollBarInset = Enum.ScrollBarInset.None,
        CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, Parent = g,
    })
    themed(function(a) sf.ScrollBarImageColor3 = a end)
    c("UIListLayout", {Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder, Parent = sf})
    pad(sf, 2, 6, 0, 12)
    sf:GetPropertyChangedSignal("CanvasPosition"):Connect(closeActivePopup)
    Groups[name], Pages[name] = g, sf
end

local function showTab(name, instant)
    for n, g in pairs(Groups) do
        if n == name then
            g.Visible = true
            if instant then
                g.GroupTransparency = 0; g.Position = BASE_POS
            else
                g.GroupTransparency = 1; g.Position = UDim2.new(0, 12, 0, 22)
                tween(g, T_MED, {GroupTransparency = 0, Position = BASE_POS})
            end
        else
            g.Visible = false
        end
    end
end

--=====================================================================
-- value registry
--=====================================================================
local function link(key, default, coerce, set, cb)
    local e = Reg[key]
    if not e then e = {default = default, entries = {}}; Reg[key] = e end
    local cur = coerce(State[key])
    if cur == nil then cur = default end
    State[key] = cur
    local entry = {set = set, cb = cb}
    table.insert(e.entries, entry)
    local function commit(v)
        v = coerce(v)
        if v == nil then return end
        State[key] = v
        for _, en in ipairs(e.entries) do
            if en ~= entry and en.set then en.set(v) end
        end
        for _, en in ipairs(e.entries) do
            if en.cb then task.spawn(en.cb, v) end
        end
        if Hooks.Changed then task.spawn(Hooks.Changed, key, v) end
        scheduleSave()
    end
    return cur, commit
end

local function resetAll()
    for key, e in pairs(Reg) do
        State[key] = e.default
        for _, en in ipairs(e.entries) do
            if en.set then en.set(e.default) end
            if en.cb then task.spawn(en.cb, e.default) end
        end
    end
    if delfile and isfile and isfile(CONFIG_FILE) then pcall(delfile, CONFIG_FILE) end
    if Notify then Notify("Settings reset to defaults", "ok") end
end

--=====================================================================
-- widgets
--=====================================================================
local W = {}
local Sections = {}

function W.Section(pageName, title, order, customParent)
    local page = customParent or Pages[pageName]
    local s = c("Frame", {
        Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundColor3 = P.card, BorderSizePixel = 0, LayoutOrder = order or 0, Parent = page,
    })
    round(s, 12); stroke(s); pad(s, 8, 10, 12, 12)
    c("UIListLayout", {Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder, Parent = s})

    local head = c("TextButton", {
        Size = UDim2.new(1, 0, 0, 24), BackgroundTransparency = 1, Text = "",
        AutoButtonColor = false, LayoutOrder = 0, Parent = s,
    })
    local titleBar = round(c("Frame", {
        Size = UDim2.fromOffset(3, 12), Position = UDim2.new(0, 2, 0.5, -6),
        BackgroundColor3 = P.accent, BorderSizePixel = 0, Parent = head,
    }), 2)
    themed(function(a) titleBar.BackgroundColor3 = a end)
    local titleLbl = c("TextLabel", {
        Size = UDim2.new(1, -30, 1, 0), Position = UDim2.new(0, 12, 0, 0), BackgroundTransparency = 1,
        Font = Enum.Font.GothamBold, TextSize = 11, TextColor3 = P.sub,
        TextXAlignment = Enum.TextXAlignment.Left, Text = string.upper(title), Parent = head,
    })
    local chev = chevron(head, UDim2.new(1, -8, 0.5, 0), P.sub)
    head.MouseEnter:Connect(function() titleLbl.TextColor3 = P.text end)
    head.MouseLeave:Connect(function() titleLbl.TextColor3 = P.sub end)

    local body = c("Frame", {
        Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundTransparency = 1, LayoutOrder = 1, Parent = s,
    })
    local bodyLayout = c("UIListLayout", {Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder, Parent = body})

    local obj = {frame = s, body = body, title = title, page = pageName, scroll = page, rows = {}}
    Sections[#Sections + 1] = obj

    local function contentHeight()
        local h, n = 0, 0
        for _, r in ipairs(obj.rows) do
            if r.frame.Visible then h += r.frame.Size.Y.Offset; n += 1 end
        end
        return h + math.max(n - 1, 0) * bodyLayout.Padding.Offset
    end

    local open, busy = true, false
    head.Activated:Connect(function()
        if busy then return end
        busy = true
        closeActivePopup()
        open = not open
        body.ClipsDescendants = true
        if not open then
            body.AutomaticSize = Enum.AutomaticSize.None
            body.Size = UDim2.new(1, 0, 0, contentHeight())
            tween(body, T_MED, {Size = UDim2.new(1, 0, 0, 0)})
            tween(chev, T_MED, {Rotation = -90})
            task.delay(0.28, function() busy = false end)
        else
            body.AutomaticSize = Enum.AutomaticSize.None
            tween(body, T_MED, {Size = UDim2.new(1, 0, 0, contentHeight())})
            tween(chev, T_MED, {Rotation = 0})
            task.delay(0.28, function()
                body.Size = UDim2.new(1, 0, 0, 0)
                body.AutomaticSize = Enum.AutomaticSize.Y
                body.ClipsDescendants = false
                busy = false
            end)
        end
    end)
    return obj
end

local function rowBase(sec, label, height, noLabel)
    local r = c("Frame", {
        Size = UDim2.new(1, 0, 0, height or 36), BackgroundColor3 = P.rowHover,
        BackgroundTransparency = 1, BorderSizePixel = 0, Parent = sec.body,
    })
    round(r, 8)
    r.MouseEnter:Connect(function() tween(r, T_FAST, {BackgroundTransparency = 0.55}) end)
    r.MouseLeave:Connect(function() tween(r, T_FAST, {BackgroundTransparency = 1}) end)
    if not noLabel then
        c("TextLabel", {
            Size = UDim2.new(1, -190, 1, 0), Position = UDim2.new(0, 10, 0, 0), BackgroundTransparency = 1,
            Font = Enum.Font.Gotham, TextSize = 13, TextColor3 = P.text,
            TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd,
            Text = label, Parent = r,
        })
    end
    table.insert(sec.rows, {frame = r, label = string.lower(label)})
    return r
end

local function focusRing(box)
    local st = stroke(box, P.accent, 1, 1)
    themed(function(a) st.Color = a end)
    box.Focused:Connect(function() tween(st, T_FAST, {Transparency = 0}) end)
    box.FocusLost:Connect(function() tween(st, T_FAST, {Transparency = 1}) end)
end

function W.Label(sec, text)
    local r = rowBase(sec, text, 22, true)
    c("TextLabel", {
        Size = UDim2.new(1, -20, 1, 0), Position = UDim2.new(0, 10, 0, 0), BackgroundTransparency = 1,
        Font = Enum.Font.Gotham, TextSize = 12, TextColor3 = P.dim,
        TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd,
        Text = text, Parent = r,
    })
    return r
end

function W.Button(sec, label, cta, cb)
    local r = rowBase(sec, label)
    local b = c("TextButton", {
        Size = UDim2.fromOffset(84, 26), Position = UDim2.new(1, -94, 0.5, -13),
        BackgroundColor3 = P.row, BorderSizePixel = 0, Text = cta or "Execute",
        Font = Enum.Font.GothamMedium, TextSize = 12, TextColor3 = P.text,
        AutoButtonColor = false, Parent = r,
    })
    round(b, 6)
    local bs = c("UIScale", nil, b)
    b.MouseEnter:Connect(function() tween(b, T_FAST, {BackgroundColor3 = P.accent, TextColor3 = Color3.new(1, 1, 1)}) end)
    b.MouseLeave:Connect(function()
        tween(b, T_FAST, {BackgroundColor3 = P.row, TextColor3 = P.text}); tween(bs, T_FAST, {Scale = 1})
    end)
    b.MouseButton1Down:Connect(function() tween(bs, TweenInfo.new(0.08), {Scale = 0.94}) end)
    b.MouseButton1Up:Connect(function() tween(bs, T_BACK, {Scale = 1}) end)
    b.Activated:Connect(function()
        if not cb then return end
        local ok, err = pcall(cb)
        if not ok and Notify then Notify(tostring(err), "error") end
    end)
    return r
end

function W.StatusCard(sec, title, desc, iconId, defaultText, defaultColor)
    local r = c("Frame", {
        Size = UDim2.new(1, 0, 0, 54), BackgroundColor3 = P.row,
        BackgroundTransparency = 1, BorderSizePixel = 0, Parent = sec.body,
    })
    round(r, 8)

    local bg = c("Frame", {
        Size = UDim2.new(1, 0, 1, 0), BackgroundColor3 = P.card,
        BackgroundTransparency = 0.4, BorderSizePixel = 0, Parent = r,
    })
    round(bg, 8)
    stroke(bg, P.line, 1)

    local textX = 14
    if iconId ~= false then
        textX = 46
        c("ImageLabel", {
            Size = UDim2.fromOffset(24, 24), Position = UDim2.new(0, 12, 0.5, -12),
            BackgroundTransparency = 1, Image = iconId or "rbxassetid://6031075931",
            ScaleType = Enum.ScaleType.Fit, Parent = bg,
        })
    end

    c("TextLabel", {
        Size = UDim2.new(1, -120, 0, 16), Position = UDim2.new(0, textX, 0, 10),
        BackgroundTransparency = 1, Font = Enum.Font.GothamBold, TextSize = 13,
        TextColor3 = P.text, TextXAlignment = Enum.TextXAlignment.Left, Text = title, Parent = bg,
    })

    c("TextLabel", {
        Size = UDim2.new(1, -120, 0, 14), Position = UDim2.new(0, textX, 0, 28),
        BackgroundTransparency = 1, Font = Enum.Font.Gotham, TextSize = 11,
        TextColor3 = P.dim, TextXAlignment = Enum.TextXAlignment.Left, Text = desc, Parent = bg,
    })

    local statusLbl = c("TextLabel", {
        Size = UDim2.new(0, 100, 1, 0), Position = UDim2.new(1, -110, 0, 0),
        BackgroundTransparency = 1, Font = Enum.Font.GothamMedium, TextSize = 12,
        TextColor3 = defaultColor or P.red, TextXAlignment = Enum.TextXAlignment.Right,
        Text = defaultText or "None", Parent = bg,
    })

    local function update(newText, newColor)
        if newText then statusLbl.Text = newText end
        if newColor then statusLbl.TextColor3 = newColor end
    end

    table.insert(sec.rows, {frame = r, label = string.lower(title)})
    return update
end

function W.Toggle(sec, label, key, default, cb)
    local r = rowBase(sec, label)
    local track_ = round(c("Frame", {
        Size = UDim2.fromOffset(38, 20), Position = UDim2.new(1, -48, 0.5, -10),
        BackgroundColor3 = P.track, BorderSizePixel = 0, Parent = r,
    }), 10)
    local knob = round(c("Frame", {
        Size = UDim2.fromOffset(14, 14), Position = UDim2.new(0, 3, 0.5, -7),
        BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Parent = track_,
    }), 7)

    local on, commit
    local function apply(instant)
        local ti = instant and T_NOW or T_BACK
        tween(track_, instant and T_NOW or T_FAST, {BackgroundColor3 = on and P.accent or P.track})
        tween(knob, ti, {
            Size = UDim2.fromOffset(14, 14),
            Position = on and UDim2.new(1, -17, 0.5, -7) or UDim2.new(0, 3, 0.5, -7),
        })
    end
    on, commit = link(key, default == true,
        function(v) if type(v) == "boolean" then return v end end,
        function(v) on = v; apply(false) end, cb)
    apply(true)
    themed(function(a) if on then track_.BackgroundColor3 = a end end)

    local btn = c("TextButton", {
        Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, Text = "", Parent = r,
    })
    btn.MouseButton1Down:Connect(function()
        tween(knob, T_FAST, {
            Size = UDim2.fromOffset(18, 14),
            Position = on and UDim2.new(1, -21, 0.5, -7) or UDim2.new(0, 3, 0.5, -7),
        })
    end)
    btn.MouseLeave:Connect(function() apply(false) end)
    btn.Activated:Connect(function()
        on = not on; apply(false); commit(on)
    end)
    return r
end

function W.Slider(sec, label, key, min, max, default, cb, step)
    step = step or 1
    local decimals = step < 1 and math.max(1, math.ceil(-math.log10(step))) or 0
    local function fmt(n) return string.format("%." .. decimals .. "f", n) end

    local r = rowBase(sec, label, 54, true)
    c("TextLabel", {
        Size = UDim2.new(1, -90, 0, 18), Position = UDim2.new(0, 10, 0, 6), BackgroundTransparency = 1,
        Font = Enum.Font.Gotham, TextSize = 13, TextColor3 = P.text,
        TextXAlignment = Enum.TextXAlignment.Left, Text = label, Parent = r,
    })
    local box = c("TextBox", {
        Size = UDim2.fromOffset(56, 20), Position = UDim2.new(1, -66, 0, 5), BackgroundColor3 = P.row,
        BorderSizePixel = 0, Font = Enum.Font.GothamMedium, TextSize = 12, TextColor3 = P.dim,
        ClearTextOnFocus = false, Text = "", Parent = r,
    })
    round(box, 5); focusRing(box)

    local hit = c("TextButton", {
        Size = UDim2.new(1, -20, 0, 20), Position = UDim2.new(0, 10, 1, -26),
        BackgroundTransparency = 1, Text = "", AutoButtonColor = false, Parent = r,
    })
    local tr = round(c("Frame", {
        Size = UDim2.new(1, 0, 0, 4), Position = UDim2.new(0, 0, 0.5, -2),
        BackgroundColor3 = P.track, BorderSizePixel = 0, Parent = hit,
    }), 2)
    local fill = round(c("Frame", {Size = UDim2.new(0, 0, 1, 0), BackgroundColor3 = P.accent, BorderSizePixel = 0, Parent = tr}), 2)
    themed(function(a) fill.BackgroundColor3 = a end)
    local knob = round(c("Frame", {
        Size = UDim2.fromOffset(12, 12), Position = UDim2.new(0, -6, 0.5, -6),
        BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Parent = tr,
    }), 6)
    local knobScale = c("UIScale", nil, knob)

    local function coerce(n)
        n = tonumber(n)
        if not n then return nil end
        n = math.clamp(n, min, max)
        n = math.floor(n / step + 0.5) * step
        return tonumber(string.format("%." .. decimals .. "f", n))
    end

    local cur, commit
    local function render(n, mode)
        local a = (max == min) and 0 or (n - min) / (max - min)
        if mode == "now" then
            fill.Size = UDim2.new(a, 0, 1, 0)
            knob.Position = UDim2.new(a, -6, 0.5, -6)
        else
            tween(fill, T_FAST, {Size = UDim2.new(a, 0, 1, 0)})
            tween(knob, T_FAST, {Position = UDim2.new(a, -6, 0.5, -6)})
        end
        box.Text = fmt(n)
    end

    cur, commit = link(key, coerce(default) or min, coerce,
        function(v) cur = v; render(v) end, cb)
    render(cur, "now")

    local function fromInput(i)
        local a = math.clamp((i.Position.X - tr.AbsolutePosition.X) / math.max(tr.AbsoluteSize.X, 1), 0, 1)
        local nv = coerce(min + (max - min) * a)
        if nv ~= nil and nv ~= cur then
            cur = nv; render(nv, "now"); commit(nv)
        end
    end

    hit.InputBegan:Connect(function(i)
        if not isPress(i) then return end
        closeActivePopup()
        local canScroll = sec.scroll and sec.scroll:IsA("ScrollingFrame")
        if canScroll then sec.scroll.ScrollingEnabled = false end
        tween(knobScale, T_FAST, {Scale = 1.25})
        fromInput(i)
        local moveConn, endConn
        moveConn = UIS.InputChanged:Connect(function(m) if isMove(m) then fromInput(m) end end)
        endConn = UIS.InputEnded:Connect(function(e)
            if isPress(e) then
                moveConn:Disconnect(); endConn:Disconnect()
                if canScroll then sec.scroll.ScrollingEnabled = true end
                tween(knobScale, T_FAST, {Scale = 1})
            end
        end)
    end)

    box.FocusLost:Connect(function()
        local nv = coerce(box.Text)
        if nv == nil then render(cur, "now") return end
        cur = nv; render(nv); commit(nv)
    end)
    return r
end

function W.Textbox(sec, label, key, placeholder, default, cb)
    local r = rowBase(sec, label)
    local box = c("TextBox", {
        Size = UDim2.fromOffset(160, 26), Position = UDim2.new(1, -170, 0.5, -13),
        BackgroundColor3 = P.row, BorderSizePixel = 0, Font = Enum.Font.Gotham, TextSize = 12,
        TextColor3 = P.text, PlaceholderText = placeholder or "", PlaceholderColor3 = P.sub,
        Text = "", ClearTextOnFocus = false, TextXAlignment = Enum.TextXAlignment.Left, Parent = r,
    })
    round(box, 6); pad(box, 0, 0, 8, 8); focusRing(box)
    local cur, commit
    cur, commit = link(key, default or "",
        function(v) if v ~= nil then return tostring(v) end end,
        function(v) box.Text = v end, cb)
    box.Text = cur
    box.FocusLost:Connect(function() commit(box.Text) end)
    
    box:GetPropertyChangedSignal("Text"):Connect(function() commit(box.Text) end) 

    return r
end

function W.Dropdown(sec, label, key, options, default, cb, swatches)
    local r = rowBase(sec, label)
    local b = c("TextButton", {
        Size = UDim2.fromOffset(160, 26), Position = UDim2.new(1, -170, 0.5, -13),
        BackgroundColor3 = P.row, BorderSizePixel = 0, Text = "", AutoButtonColor = false, Parent = r,
    })
    round(b, 6)
    b.MouseEnter:Connect(function() tween(b, T_FAST, {BackgroundColor3 = P.rowHover}) end)
    b.MouseLeave:Connect(function() tween(b, T_FAST, {BackgroundColor3 = P.row}) end)

    local dot = round(c("Frame", {
        Size = UDim2.fromOffset(10, 10), Position = UDim2.new(0, 10, 0.5, -5),
        BorderSizePixel = 0, Visible = swatches ~= nil, Parent = b,
    }), 5)
    local lbl = c("TextLabel", {
        Size = UDim2.new(1, swatches and -48 or -32, 1, 0), Position = UDim2.new(0, swatches and 26 or 10, 0, 0),
        BackgroundTransparency = 1, Font = Enum.Font.Gotham, TextSize = 12, TextColor3 = P.text,
        TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Parent = b,
    })
    chevron(b, UDim2.new(1, -14, 0.5, 0), P.sub)

    local cur, commit
    local function show(v)
        lbl.Text = tostring(v)
        if swatches and swatches[v] then dot.BackgroundColor3 = swatches[v] end
    end
    cur, commit = link(key, default,
        function(v) for _, o in ipairs(options) do if o == v then return v end end end,
        function(v) cur = v; show(v) end, cb)
    show(cur)

    local function open()
        closeActivePopup()
        -- dropdowns inside the USELESS STUFF box open on their own layer above it (not inside the main window)
        local sideLayer = b:FindFirstAncestor("SidePanel") and Hooks.SidePopupLayer or nil
        local sc = sideLayer and 1 or Scale.Scale
        local bw, bh = b.AbsoluteSize.X / sc, b.AbsoluteSize.Y / sc
        local rel = (b.AbsolutePosition - (sideLayer and sideLayer.AbsolutePosition or Root.AbsolutePosition)) / sc
        local fullH = math.min(#options * 26 + 6, 208)
        local up = (b.AbsolutePosition.Y + b.AbsoluteSize.Y + (fullH + 8) * sc) > Screen.AbsoluteSize.Y

        local popup = c("Frame", {
            AnchorPoint = Vector2.new(0, up and 1 or 0),
            Position = UDim2.fromOffset(rel.X, up and rel.Y - 4 or rel.Y + bh + 4),
            Size = UDim2.fromOffset(bw, 0), BackgroundColor3 = P.card, BackgroundTransparency = 1,
            BorderSizePixel = 0, ClipsDescendants = true, ZIndex = 2, Parent = sideLayer or PopupLayer,
        })
        round(popup, 8)
        local st = stroke(popup, P.line, 1, 1)
        activePopup = popup
        if sideLayer then Hooks.SideBlocker.Visible = true else Blocker.Visible = true end

        local sf = c("ScrollingFrame", {
            Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, BorderSizePixel = 0,
            ScrollBarThickness = 2, ScrollBarImageColor3 = P.accent,
            CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, Parent = popup,
        })
        c("UIListLayout", {Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder, Parent = sf})
        pad(sf, 3, 3, 4, 4)

        local curIdx = 1
        for i, opt in ipairs(options) do
            local isCur = opt == cur
            if isCur then curIdx = i end
            local o = c("TextButton", {
                Size = UDim2.new(1, 0, 0, 24), LayoutOrder = i, Text = "", AutoButtonColor = false,
                BackgroundColor3 = isCur and P.accent or P.rowHover,
                BackgroundTransparency = isCur and 0 or 1, BorderSizePixel = 0, Parent = sf,
            })
            round(o, 5)
            if swatches and swatches[opt] then
                round(c("Frame", {
                    Size = UDim2.fromOffset(10, 10), Position = UDim2.new(0, 8, 0.5, -5),
                    BackgroundColor3 = swatches[opt], BorderSizePixel = 0, Parent = o,
                }), 5)
            end
            c("TextLabel", {
                Size = UDim2.new(1, swatches and -30 or -16, 1, 0), Position = UDim2.new(0, swatches and 24 or 8, 0, 0),
                BackgroundTransparency = 1, Font = Enum.Font.Gotham, TextSize = 12,
                TextColor3 = isCur and Color3.new(1, 1, 1) or P.text,
                TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd,
                Text = tostring(opt), Parent = o,
            })
            if not isCur then
                o.MouseEnter:Connect(function() tween(o, T_FAST, {BackgroundTransparency = 0}) end)
                o.MouseLeave:Connect(function() tween(o, T_FAST, {BackgroundTransparency = 1}) end)
            end
            o.Activated:Connect(function()
                cur = opt; show(opt)
                closeActivePopup()
                commit(opt)
            end)
        end

        tween(popup, T_MED, {Size = UDim2.fromOffset(bw, fullH), BackgroundTransparency = 0})
        tween(st, T_MED, {Transparency = 0})
        task.defer(function()
            if sf.Parent then sf.CanvasPosition = Vector2.new(0, math.max(0, (curIdx - 1) * 26 - 52)) end
        end)
    end
    b.Activated:Connect(open)
    return r
end

--=====================================================================
-- MultiDropdown
--=====================================================================
function W.MultiDropdown(sec, label, key, options, default, cb)
    local r = rowBase(sec, label)
    local b = c("TextButton", {
        Size = UDim2.fromOffset(160, 26), Position = UDim2.new(1, -170, 0.5, -13),
        BackgroundColor3 = P.row, BorderSizePixel = 0, Text = "", AutoButtonColor = false, Parent = r,
    })
    round(b, 6)
    b.MouseEnter:Connect(function() tween(b, T_FAST, {BackgroundColor3 = P.rowHover}) end)
    b.MouseLeave:Connect(function() tween(b, T_FAST, {BackgroundColor3 = P.row}) end)

    local lbl = c("TextLabel", {
        Size = UDim2.new(1, -32, 1, 0), Position = UDim2.new(0, 10, 0, 0),
        BackgroundTransparency = 1, Font = Enum.Font.Gotham, TextSize = 12, TextColor3 = P.sub,
        TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Parent = b,
    })
    chevron(b, UDim2.new(1, -14, 0.5, 0), P.sub)

    local nonAllOptions = {}
    for _, o in ipairs(options) do
        if o ~= "All" then table.insert(nonAllOptions, o) end
    end

    local selected = {}

    local function allOn()
        if #nonAllOptions == 0 then return false end
        for _, o in ipairs(nonAllOptions) do
            if not selected[o] then return false end
        end
        return true
    end

    local function isOn(opt)
        if opt == "All" then return allOn() end
        return selected[opt] == true
    end

    local function updateLabel()
        local picked = {}
        for _, opt in ipairs(nonAllOptions) do
            if selected[opt] then table.insert(picked, opt) end
        end

        if #picked == 0 then
            lbl.Text = "None selected"
            lbl.TextColor3 = P.sub
        else
            lbl.Text = table.concat(picked, ", ")
            lbl.TextColor3 = P.text
        end
    end

    local function coerce(v)
        if type(v) ~= "table" then return {} end
        local out = {}
        for k, val in pairs(v) do
            if val and type(k) == "string" and k ~= "All" then out[k] = true end
        end
        return out
    end

    local cur, commit
    cur, commit = link(key, coerce(default), coerce,
        function(v)
            selected = {}
            for k, val in pairs(v) do selected[k] = val end
            updateLabel()
        end, cb)
    selected = coerce(cur)
    updateLabel()

    local function pushCommit()
        local t = {}
        for k, v in pairs(selected) do if v then t[k] = true end end
        commit(t)
    end

    local function open()
        closeActivePopup()
        local sideLayer = b:FindFirstAncestor("SidePanel") and Hooks.SidePopupLayer or nil
        local sc = sideLayer and 1 or Scale.Scale
        local bw, bh = b.AbsoluteSize.X / sc, b.AbsoluteSize.Y / sc
        local rel = (b.AbsolutePosition - (sideLayer and sideLayer.AbsolutePosition or Root.AbsolutePosition)) / sc
        local fullH = math.min(#options * 24 + 6, 260)
        local up = (b.AbsolutePosition.Y + b.AbsoluteSize.Y + (fullH + 8) * sc) > Screen.AbsoluteSize.Y

        local popup = c("Frame", {
            AnchorPoint = Vector2.new(0, up and 1 or 0),
            Position = UDim2.fromOffset(rel.X, up and rel.Y - 4 or rel.Y + bh + 4),
            Size = UDim2.fromOffset(bw, 0), BackgroundColor3 = P.card, BackgroundTransparency = 1,
            BorderSizePixel = 0, ClipsDescendants = true, ZIndex = 2, Parent = sideLayer or PopupLayer,
        })
        round(popup, 8)
        local st = stroke(popup, P.line, 1, 1)
        activePopup = popup
        if sideLayer then Hooks.SideBlocker.Visible = true else Blocker.Visible = true end

        local sf = c("ScrollingFrame", {
            Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, BorderSizePixel = 0,
            ScrollBarThickness = 2, ScrollBarImageColor3 = P.accent,
            CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, Parent = popup,
        })
        c("UIListLayout", {Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder, Parent = sf})
        pad(sf, 3, 3, 4, 4)

        local rowRefs = {}

        local function renderRow(opt, animate)
            local refs = rowRefs[opt]
            if not refs then return end
            local on = isOn(opt)
            local bgCol   = on and P.accent or P.rowHover
            local bgAlpha = on and 0 or 1
            local txtCol  = on and Color3.new(1, 1, 1) or P.text

            if animate then
                tween(refs.btn, T_FAST, {BackgroundColor3 = bgCol, BackgroundTransparency = bgAlpha})
                tween(refs.lbl, T_FAST, {TextColor3 = txtCol})
            else
                refs.btn.BackgroundColor3 = bgCol
                refs.btn.BackgroundTransparency = bgAlpha
                refs.lbl.TextColor3 = txtCol
            end
        end

        for i, opt in ipairs(options) do
            local o = c("TextButton", {
                Size = UDim2.new(1, 0, 0, 24), LayoutOrder = i, Text = "", AutoButtonColor = false,
                BackgroundColor3 = P.accent, BackgroundTransparency = 1,
                BorderSizePixel = 0, Parent = sf,
            })
            round(o, 5)

            local textLbl = c("TextLabel", {
                Size = UDim2.new(1, -16, 1, 0), Position = UDim2.new(0, 8, 0, 0),
                BackgroundTransparency = 1, Font = Enum.Font.Gotham, TextSize = 12,
                TextColor3 = P.text, TextXAlignment = Enum.TextXAlignment.Left,
                TextTruncate = Enum.TextTruncate.AtEnd, Text = tostring(opt), Parent = o,
            })

            rowRefs[opt] = {btn = o, lbl = textLbl}
            renderRow(opt, false)

            o.MouseEnter:Connect(function()
                tween(o, T_FAST, {BackgroundTransparency = 0})
            end)
            o.MouseLeave:Connect(function()
                if isOn(opt) then
                    tween(o, T_FAST, {BackgroundTransparency = 0})
                else
                    tween(o, T_FAST, {BackgroundTransparency = 1})
                end
            end)

            o.Activated:Connect(function()
                if opt == "All" then
                    local target = not allOn()
                    for _, n in ipairs(nonAllOptions) do
                        selected[n] = target or nil
                    end
                else
                    if selected[opt] then
                        selected[opt] = nil
                    else
                        selected[opt] = true
                    end
                end
                for name, _ in pairs(rowRefs) do renderRow(name, true) end
                updateLabel()
                pushCommit()
            end)
        end

        tween(popup, T_MED, {Size = UDim2.fromOffset(bw, fullH), BackgroundTransparency = 0})
        tween(st, T_MED, {Transparency = 0})
    end
    b.Activated:Connect(open)
    return r
end

--=====================================================================
-- tabs
--=====================================================================
local TABS = {"Home"}
local tabButtons = {}
local currentTab = "Home"

local function refreshTabs()
    for n, t in pairs(tabButtons) do
        local act = n == currentTab
        t.button.BackgroundColor3 = P.accent
        tween(t.button, T_FAST, {BackgroundTransparency = act and 0.86 or 1})
        tween(t.bar, T_FAST, {Size = act and UDim2.fromOffset(3, 16) or UDim2.fromOffset(3, 0)})
        t.bar.BackgroundColor3 = P.accent
        t.dot.BackgroundColor3 = act and P.accent or P.sub
        t.label.TextColor3 = act and P.text or (t.dimmed and P.sub or P.dim)
    end
end

local function setActive(name, force)
    if name == currentTab and not force then return end
    currentTab = name
    refreshTabs()
    closeActivePopup()
    showTab(name, force)
end

for i, name in ipairs(TABS) do
    newPage(name)
    local b = c("TextButton", {
        Size = UDim2.new(1, 0, 0, 32), BackgroundColor3 = P.row, BackgroundTransparency = 1,
        Text = "", AutoButtonColor = false, LayoutOrder = i, Parent = tabList,
    })
    round(b, 8)
    local bar = round(c("Frame", {
        Size = UDim2.fromOffset(3, 0), Position = UDim2.new(0, 0, 0.5, 0), AnchorPoint = Vector2.new(0, 0.5),
        BackgroundColor3 = P.accent, BorderSizePixel = 0, Parent = b,
    }), 2)
    local dot = round(c("Frame", {
        Size = UDim2.fromOffset(6, 6), Position = UDim2.new(0, 14, 0.5, -3),
        BackgroundColor3 = P.sub, BorderSizePixel = 0, Parent = b,
    }), 3)
    local label = c("TextLabel", {
        Size = UDim2.new(1, -36, 1, 0), Position = UDim2.new(0, 30, 0, 0), BackgroundTransparency = 1,
        Font = Enum.Font.Gotham, TextSize = 13, TextColor3 = P.dim,
        TextXAlignment = Enum.TextXAlignment.Left, Text = name, Parent = b,
    })
    tabButtons[name] = {button = b, label = label, dot = dot, bar = bar, dimmed = false}

    b.MouseEnter:Connect(function()
        if currentTab ~= name then b.BackgroundColor3 = P.row; tween(b, T_FAST, {BackgroundTransparency = 0.5}); label.TextColor3 = P.text end
    end)
    b.MouseLeave:Connect(function()
        if currentTab ~= name then
            tween(b, T_FAST, {BackgroundTransparency = 1})
            label.TextColor3 = tabButtons[name].dimmed and P.sub or P.dim
        end
    end)
    b.Activated:Connect(function() setActive(name) end)
end
themed(function() refreshTabs() end)

--=====================================================================
-- search
--=====================================================================
local function applyFilter()
    local q = string.lower(searchBox.Text):match("^%s*(.-)%s*$")
    local perPage, total = {}, 0
    for _, s in ipairs(Sections) do
        local titleHit = q ~= "" and string.find(string.lower(s.title), q, 1, true) ~= nil
        local any = false
        for _, r in ipairs(s.rows) do
            local hit = q == "" or titleHit or string.find(r.label, q, 1, true) ~= nil
            r.frame.Visible = hit
            any = any or hit
        end
        s.frame.Visible = any
        if any then perPage[s.page] = true; total += 1 end
    end
    for n, t in pairs(tabButtons) do t.dimmed = q ~= "" and not perPage[n] end
    NoResults.Visible = q ~= "" and total == 0
    if q ~= "" and not perPage[currentTab] then
        for _, n in ipairs(TABS) do
            if perPage[n] then setActive(n) return end
        end
    end
    refreshTabs()
end
searchBox:GetPropertyChangedSignal("Text"):Connect(applyFilter)


--=====================================================================
-- helpers
--=====================================================================
local function currentSea()
    local a = workspace:GetAttribute("MAP")
    if typeof(a) == "string" then
        local n = a:match("^Sea(%d+)$")
        if n then return tonumber(n) end
    end
    return 1
end

--=====================================================================
-- Home (dashboard): hero, stat tiles, World Events
--=====================================================================
local function buildHome()
    local page = Pages["Home"]
    local Lighting = game:GetService("Lighting")
    local sessionStart = tick()
    local updaters = {}

    local SEA_NAMES = { "First Sea", "Second Sea", "Third Sea" }

    local function getMoonTimer()
        local Lighting = game:GetService("Lighting")
        local clock = Lighting.ClockTime
        local isNight = clock >= 18 or clock <= 5.5
        
        if Lighting:GetAttribute("IsBlueMoon") == true then
            return "Kitsune Shrine Active"
        end
        
        if isNight then
            local minsLeft = math.max(0, math.floor((clock <= 5.5 and 5.5 - clock or 24 - clock + 5.5) * 60))
            return string.format("Night Ends in %dm %02ds", math.floor(minsLeft / 60), minsLeft % 60)
        end
        
        local minsLeft = math.max(0, math.floor((18 - clock) * 60))
        return string.format("Next Night in %dm %02ds", math.floor(minsLeft / 60), minsLeft % 60)
    end

     local function checkMoon()
        local Lighting = game:GetService("Lighting")
        local phase = Lighting:GetAttribute("MoonPhase") or 1
        local sky = Lighting:FindFirstChild("FantasySky") or Lighting:FindFirstChild("Sky")
        local textureId = sky and tostring(sky.MoonTextureId) or ""
        local clock = Lighting.ClockTime
        local isNight = clock >= 18 or clock <= 5.5

        -- 1. Blue Moon (Kitsune)
        if Lighting:GetAttribute("IsBlueMoon") == true then
            return "BLUE MOON", Color3.fromRGB(96, 165, 250), "Kitsune Shrine Active", true
        end

        -- 2. Full Moon
        local isFullMoon = (phase == 5) or (textureId:find("9709149431") ~= nil)
        if isFullMoon then
            if isNight then
                return "FULL MOON", P.green, "Active Right Now", true
            else
                local minsLeft = math.max(0, math.floor((18 - clock) * 60))
                return "FULL MOON", Color3.fromRGB(255, 170, 0), string.format("Rises in %dm %02ds", math.floor(minsLeft / 60), minsLeft % 60), false
            end
        end

        -- 3. Phase 4 (Next Night Full Moon)
        if phase == 4 then
            if isNight then
                local minsLeft = math.max(0, math.floor((24 - clock + 18) * 60))
                return "PHASE 4", P.sub, string.format("Full Moon in %dh %dm", math.floor(minsLeft / 60), minsLeft % 60), false
            else
                local minsLeft = math.max(0, math.floor((18 - clock) * 60))
                return "PHASE 4", P.sub, string.format("Full Moon Tonight (%dm)", minsLeft), false
            end
        end

        -- 4. Other Phases
        local nightsLeft = (5 - phase) % 8
        return "PHASE " .. math.floor(phase), P.sub, string.format("Full Moon in %d nights", nightsLeft), false
    end

    local function fmtTime(sec)
        sec = math.max(0, math.floor(sec))
        return string.format("%02d:%02d:%02d", math.floor(sec / 3600), math.floor((sec % 3600) / 60), sec % 60)
    end

    local function label(parent, props)
        props.BackgroundTransparency = 1
        props.Font = props.Font or Enum.Font.Gotham
        props.TextXAlignment = props.TextXAlignment or Enum.TextXAlignment.Left
        props.Parent = parent
        return c("TextLabel", props)
    end

    local function myPos()
        local ch = player.Character
        local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
        return hrp and hrp.Position
    end

    local function posOf(o)
        if o:IsA("BasePart") then return o.Position end
        if o:IsA("PVInstance") then
            local ok, cf = pcall(o.GetPivot, o)
            if ok then return cf.Position end
        end
        local p = o:FindFirstChildWhichIsA("BasePart", true)
        return p and p.Position
    end

    local prev = {}
    local function edge(key, now, msg)
        local was = prev[key]
        prev[key] = now
        if was == nil then return end
        if now and not was and Notify then Notify(msg, "ok") end
    end

    local hero = c("Frame", {
        Size = UDim2.new(1, 0, 0, 190), BackgroundColor3 = P.card, BorderSizePixel = 0,
        ClipsDescendants = true, LayoutOrder = 1, Parent = page,
    })
    round(hero, 12); stroke(hero)
    c("ImageLabel", {
        Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1,
        Image = "rbxassetid://86882341790051", ScaleType = Enum.ScaleType.Crop, Parent = hero,
    })
    local shade = c("Frame", {
        Size = UDim2.new(1, 0, 0, 96), Position = UDim2.new(0, 0, 1, -96),
        BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, ZIndex = 2, Parent = hero,
    })
    c("UIGradient", {
        Rotation = 90,
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 1),
            NumberSequenceKeypoint.new(1, 0.08),
        }),
        Parent = shade,
    })
    label(hero, {
        Size = UDim2.new(1, -150, 0, 24), Position = UDim2.new(0, 16, 1, -56), ZIndex = 3,
        Font = Enum.Font.GothamBold, TextSize = 19, TextColor3 = Color3.new(1, 1, 1),
        TextTruncate = Enum.TextTruncate.AtEnd, Text = "Welcome back, " .. player.DisplayName,
    })
    label(hero, {
        Size = UDim2.new(1, -150, 0, 16), Position = UDim2.new(0, 16, 1, -30), ZIndex = 3,
        TextSize = 12, TextColor3 = Color3.fromRGB(205, 208, 216),
        Text = "GrynX Hub  -  press your menu key to hide / show",
    })
    local seaPill = c("TextLabel", {
        Size = UDim2.fromOffset(104, 24), Position = UDim2.new(1, -116, 0, 12), ZIndex = 3,
        BackgroundColor3 = P.accent, BackgroundTransparency = 0.15, BorderSizePixel = 0,
        Font = Enum.Font.GothamBold, TextSize = 11, TextColor3 = Color3.new(1, 1, 1),
        Text = "SEA", Parent = hero,
    })
    round(seaPill, 12)
    themed(function(a) seaPill.BackgroundColor3 = a end)

    local tiles = c("Frame", {
        Size = UDim2.new(1, 0, 0, 64), BackgroundTransparency = 1, LayoutOrder = 2, Parent = page,
    })
    c("UIGridLayout", {
        CellSize = UDim2.new(0.25, -7, 1, 0), CellPadding = UDim2.fromOffset(9, 0),
        SortOrder = Enum.SortOrder.LayoutOrder, Parent = tiles,
    })

    local function tile(order, title)
        local t = c("Frame", { BackgroundColor3 = P.card, BorderSizePixel = 0, LayoutOrder = order, Parent = tiles })
        round(t, 10); stroke(t)
        local bar = round(c("Frame", {
            Size = UDim2.new(0, 3, 1, -20), Position = UDim2.new(0, 0, 0, 10),
            BackgroundColor3 = P.accent, BorderSizePixel = 0, Parent = t,
        }), 2)
        themed(function(a) bar.BackgroundColor3 = a end)
        label(t, {
            Size = UDim2.new(1, -20, 0, 14), Position = UDim2.new(0, 12, 0, 10),
            Font = Enum.Font.GothamBold, TextSize = 10, TextColor3 = P.sub, Text = string.upper(title),
        })
        return label(t, {
            Size = UDim2.new(1, -20, 0, 24), Position = UDim2.new(0, 12, 0, 28),
            Font = Enum.Font.GothamBold, TextSize = 17, TextColor3 = P.text, Text = "--",
        })
    end

    local uptimeLbl  = tile(1, "Server Uptime")
    local sessionLbl = tile(2, "Session Time")
    local playersLbl = tile(3, "Players")
    local seaLbl     = tile(4, "Current Sea")

    local function card(order, title)
        local f = c("Frame", {
            Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
            BackgroundColor3 = P.card, BorderSizePixel = 0, LayoutOrder = order, Parent = page,
        })
        round(f, 10); stroke(f); pad(f, 10, 12, 12, 12)
        c("UIListLayout", { Padding = UDim.new(0, 5), SortOrder = Enum.SortOrder.LayoutOrder, Parent = f })
        label(f, {
            Size = UDim2.new(1, 0, 0, 18), LayoutOrder = 0,
            Font = Enum.Font.GothamBold, TextSize = 11, TextColor3 = P.sub, Text = string.upper(title),
        })
        return f
    end

    local function statusRow(parent, order, name)
        local r = c("Frame", {
            Size = UDim2.new(1, 0, 0, 36), BackgroundColor3 = P.row, BackgroundTransparency = 0.6,
            BorderSizePixel = 0, LayoutOrder = order, Parent = parent,
        })
        round(r, 8)
        local dot = round(c("Frame", {
            Size = UDim2.fromOffset(8, 8), Position = UDim2.new(0, 12, 0.5, -4),
            BackgroundColor3 = P.sub, BorderSizePixel = 0, Parent = r,
        }), 4)
        label(r, {
            Size = UDim2.new(1, -150, 0, 16), Position = UDim2.new(0, 28, 0, 3),
            TextSize = 13, TextColor3 = P.text, Text = name,
        })
        local sub = label(r, {
            Size = UDim2.new(1, -150, 0, 13), Position = UDim2.new(0, 28, 0, 20),
            TextSize = 10, TextColor3 = P.sub, TextTruncate = Enum.TextTruncate.AtEnd, Text = "",
        })
        local pill = c("TextLabel", {
            Size = UDim2.fromOffset(100, 20), Position = UDim2.new(1, -110, 0.5, -10),
            BackgroundColor3 = P.sub, BackgroundTransparency = 0.8, BorderSizePixel = 0,
            Font = Enum.Font.GothamBold, TextSize = 10, TextColor3 = P.sub, Text = "--", Parent = r,
        })
        round(pill, 10)
        return function(text, col, subText)
            col = col or P.sub
            pill.Text = text
            pill.TextColor3 = col
            pill.BackgroundColor3 = col
            dot.BackgroundColor3 = col
            sub.Text = subText or ""
        end
    end

    local ev = card(3, "World Events")
    local moonSet = statusRow(ev, 1, "Full Moon")

    local watch = {
        { name = "Mirage Island",      entry = STOP_SAIL_ISLANDS.Mirage },
        { name = "Frozen Dimension",   entry = STOP_SAIL_ISLANDS.Frozen },
        { name = "Prehistoric Island", entry = STOP_SAIL_ISLANDS.Prehistoric },
        { name = "Kitsune Island",     entry = { display = "Kitsune Island",
            aliases = { "KitsuneIsland", "Kitsune Island", "Kitsune" } } },
    }
    local islandSet = {}
    for i, w in ipairs(watch) do
        islandSet[i] = statusRow(ev, 1 + i, w.name)
    end
    local fruitSet = statusRow(ev, 6, "Fruit Spawn")

    local fruitN, fruitName, fruitDist, lastFruitScan = 0, nil, 0, 0

    local function scanFruits()
        local n, nearestName, nearestDist = 0, nil, math.huge
        local me = myPos()
        for _, obj in ipairs(workspace:GetChildren()) do
            if obj:IsA("Model") 
               and obj.Name:find("Fruit") 
               and not obj.Name:match("^Fruit%d+$") then
                local handle = obj:FindFirstChild("Handle") or obj.PrimaryPart
                if handle then
                    n += 1
                    local d = me and (handle.Position - me).Magnitude or 0
                    if d < nearestDist then nearestDist, nearestName = d, (env.__ResolveFruitName and env.__ResolveFruitName(obj)) or obj.Name end
                end
            end
        end
        fruitN, fruitName, fruitDist = n, nearestName, (n > 0) and nearestDist or 0
    end

    local function getServerUptime()
    local locs = workspace:FindFirstChild("_WorldOrigin")
    locs = locs and locs:FindFirstChild("Locations")
    if not locs then
        -- fallback if WorldOrigin hasn't loaded yet
        return math.floor(workspace.DistributedGameTime)
    end

    local oldest = nil
    for _, child in ipairs(locs:GetChildren()) do
        local t = child:GetAttribute("TimeIn")
        if typeof(t) == "number" and t > 1.7e9 then  -- filter garbage
            if oldest == nil or t < oldest then
                oldest = t
            end
        end
    end

    if not oldest then
        return math.floor(workspace.DistributedGameTime)
    end

    return math.max(0, os.time() - oldest)
end

    updaters[#updaters + 1] = function()
        local uptime = getServerUptime()
        uptimeLbl.Text  = fmtTime(uptime)
        sessionLbl.Text = fmtTime(tick() - sessionStart)
        playersLbl.Text = #Players:GetPlayers() .. "/" .. Players.MaxPlayers
        local sea = currentSea()
        seaLbl.Text = SEA_NAMES[sea] or ("Sea " .. sea)
        seaPill.Text = string.upper(SEA_NAMES[sea] or ("Sea " .. sea))

        local mText, mCol, mSub, mActive = checkMoon()
        moonSet(mText, mCol, mSub)
        edge("moon", mActive, mText == "BLUE MOON" and "Blue Moon is up!" or "Full Moon is up!")

        local me = myPos()
        for i, w in ipairs(watch) do
            local o = w.entry and findSpecialIsland(w.entry)
            if o then
                local p = posOf(o)
                local sub = (p and me) and string.format("%d studs away", math.floor((p - me).Magnitude)) or ""
                islandSet[i]("SPAWNED", P.green, sub)
            else
                islandSet[i]("NOT SPAWNED", P.sub, "")
            end
            edge(w.name, o ~= nil, w.name .. " spawned!")
        end

        if tick() - lastFruitScan > 2 then
            lastFruitScan = tick()
            scanFruits()
        end
        if fruitN > 0 then
            local nm = (fruitName == "Fruit") and "Spawned Fruit" or tostring(fruitName)
            fruitSet(fruitN .. " SPAWNED", Color3.fromRGB(255, 170, 0),
                string.format("%s  -  %d studs", nm, math.floor(fruitDist)))
        else
            fruitSet("NONE", P.sub, "")
        end
        edge("fruit", fruitN > 0, "A fruit spawned!")
    end

    task.spawn(function()
        while Alive.on and Screen.Parent do
            for _, fn in ipairs(updaters) do
                local ok, err = pcall(fn)
                if not ok then warn("[Project] home update: " .. tostring(err)) end
            end
            task.wait(1)
        end
    end)
end


--=====================================================================
-- init
--=====================================================================
do
    local wasRainbow = false
    task.spawn(function()
        local h = 0
        while Alive.on do
            task.wait(0.05)
            local st = Window:FindFirstChildOfClass("UIStroke")
            if State.Accent == "Rainbow" then
                wasRainbow = true
                h = (h + 0.008) % 1
                setAccent(Color3.fromHSV(h, 0.7, 1))
                if st then
                    st.Thickness = 2
                    st.Transparency = 0.3 + 0.2 * math.sin(os.clock() * 3)
                end
            elseif wasRainbow then
                wasRainbow = false
                if st then st.Thickness = 1; st.Transparency = 0.55 end
            end
        end
    end)
end

local function _secondHalf()
    Hooks.Booting = true
    buildHome(); task.wait()

    env.Project = {
        State = State,
        Hooks = Hooks,
        Notify = Notify,
        SetAccent = setAccent,
    }

    setActive("Home", true)
    Root.Visible = true
    tween(Scale, T_BACK, {Scale = fit()})

    task.defer(function()
        for key, e in pairs(Reg) do
            for _, en in ipairs(e.entries) do
                if en.cb then task.spawn(en.cb, State[key]) end
            end
        end
        Hooks.Booting = false
    end)
end
_secondHalf()

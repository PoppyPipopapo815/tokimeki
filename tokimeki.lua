-- TokiMeki Loader (was CherryLoader)
-- client-side tools · persona pink ui
-- needs the "cherryloader" folder (images + emotes.json) in Solara's workspace

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local CAS = game:GetService("ContextActionService")
local HttpService = game:GetService("HttpService")

local Player = Players.LocalPlayer

-- Clean up a previous run
local env = (getgenv and getgenv()) or _G
for _, key in ipairs({ "CherryLoader_Cleanup", "TherapyAntiTroll_Cleanup" }) do
    if type(env[key]) == "function" then pcall(env[key]) end
end

local Alive = true
local Connections = {}
local function Bind(signal, fn)
    local c = signal:Connect(fn)
    table.insert(Connections, c)
    return c
end

local S = {
    Shield = false,      -- blocks damage, kill parts, void, flings and forced animations
    AntiFling = false,
    AntiAfk = false,
    Freecam = false,
    HitLog = false,
    FpsSaver = false,
    Fly = false,
    VoidSafe = false,    -- don't die when you fall off the map
    Shaders = false,
    RespawnHere = false, -- after a death: checkpoint if you saved one, else the game's spawn
}

-- Fly, walk speed, checkpoint and the other extra tools keep their state and
-- functions in this one table: Luau allows only 200 locals in the main chunk.
local Cx = {
    version = "1.5",
    defaultFallY = workspace.FallenPartsDestroyHeight, -- read before void protection changes it
    flying = false,
    flySpeed = 50,
    flyParts = {},
    walk = nil,            -- walk speed you set (nil = the game's own)
    jump = nil,            -- jump power you set
    quickResetting = false, -- true from QuickReset until the new body loads
    checkpoint = nil,      -- saved spot you respawn at after dying
}

-- adds up the time our own every-frame code takes; HOME shows it as "script load"
Cx.spent = 0
function Cx.Timed(fn)
    return function(...)
        local t0 = os.clock()
        fn(...)
        Cx.spent += os.clock() - t0
    end
end

------------------------------------------------------------
-- Files (Solara workspace/cherryloader)
------------------------------------------------------------
local DIR = "cherryloader"

local function ReadJSON(name, default)
    if not (isfile and readfile) then return default end
    local ok, data = pcall(function()
        local path = DIR .. "/" .. name
        if not isfile(path) then return nil end
        return HttpService:JSONDecode(readfile(path))
    end)
    if ok and data ~= nil then return data end
    return default
end

local function WriteJSON(name, data)
    if not writefile then return end
    pcall(function()
        if makefolder and isfolder and not isfolder(DIR) then makefolder(DIR) end
        writefile(DIR .. "/" .. name, HttpService:JSONEncode(data))
    end)
end

-- Roblox caches custom images by file name for the whole session, so each image
-- is loaded through a copy whose name includes its size: a changed image gets a new name.
Cx.repo = "https://raw.githubusercontent.com/PoppyPipopapo815/tokimeki/main/assets/"
local function Asset(name)
    if not (getcustomasset and isfile and readfile) then return "" end
    local path = DIR .. "/" .. name
    local ok, url = pcall(function()
        -- first run on a new PC: get the missing image from our own GitHub repo
        if not isfile(path) and writefile then
            if makefolder and isfolder and not isfolder(DIR) then makefolder(DIR) end
            local png = game:HttpGet(Cx.repo .. name)
            if type(png) == "string" and png:sub(2, 4) == "PNG" then writefile(path, png) end
        end
        if not isfile(path) then return "" end
        local data = readfile(path)
        if writefile then
            if makefolder and isfolder and not isfolder(DIR .. "/cache") then makefolder(DIR .. "/cache") end
            local stamped = DIR .. "/cache/" .. #data .. "_" .. name
            if not isfile(stamped) then writefile(stamped, data) end
            return getcustomasset(stamped)
        end
        return getcustomasset(path)
    end)
    return ok and url or ""
end

local A = {
    logo = Asset("logo.png"),
    mark = Asset("mark.png"),
    slant = Asset("slant.png"),
    cut1 = Asset("cut1.png"),
    cut2 = Asset("cut2.png"),
    cut3 = Asset("cut3.png"),
    slash = Asset("slash.png"),
    burst = Asset("burst.png"),
    halftone = Asset("halftone.png"),
    star = Asset("star.png"),
    starOutline = Asset("star_outline.png"),
    dots = Asset("dots.png"),
    sakura = "", -- TokiMeki: no sakura
    petal = "",
    gear = Asset("info.png"), -- info "i" button (hidden)
    emblem = Asset("emblem.png"), -- TokiMeki emblem
    heart = Asset("heart.png"), -- hearts for the intro and outro
    heartHot = Asset("heart_hot.png"), -- outlined: black + white lines
    heartWhite = Asset("heart_white.png"),
    heartPink = Asset("heart_pink.png"),
}

------------------------------------------------------------
-- Theme
------------------------------------------------------------
local C = {
    Ink    = Color3.fromRGB(12, 10, 12),     -- black
    Ink2   = Color3.fromRGB(250, 205, 228),  -- light pink rows
    Ink3   = Color3.fromRGB(244, 178, 212),  -- row hover
    Hot    = Color3.fromRGB(204, 74, 139),   -- Poppy pink
    Cherry = Color3.fromRGB(158, 38, 102),   -- deep pink (hover on pink)
    Bubble = Color3.fromRGB(255, 236, 0),    -- Poppy yellow
    Blush  = Color3.fromRGB(255, 222, 238),  -- pale pink (hover)
    Pink2  = Color3.fromRGB(255, 140, 195),  -- bright light pink accent
    White  = Color3.new(1, 1, 1),
    Dim    = Color3.fromRGB(150, 88, 122),
    Base   = Color3.fromRGB(255, 240, 247),  -- pale pink window
    Card   = Color3.fromRGB(255, 255, 255),  -- content card
    Plum   = Color3.fromRGB(12, 10, 12),     -- header band: black
    Depth  = Color3.fromRGB(12, 10, 12),     -- hard offset shadows
    Baby   = Color3.fromRGB(255, 140, 195),  -- second card shadow: pink
    Sub    = Color3.fromRGB(140, 40, 95),    -- secondary text
    Title  = Color3.fromRGB(255, 79, 154),   -- first letter of row names
}

-- color themes: every pink above moves to another hue. Black, white and yellow stay.
-- The pick is saved in cherryloader/theme.json and loaded here, before anything is drawn.
do
    local KEYS = { "Ink2", "Ink3", "Hot", "Cherry", "Blush", "Pink2", "Dim", "Base", "Baby", "Sub", "Title" }
    local PINK = {}
    for _, k in ipairs(KEYS) do PINK[k] = C[k] end
    -- { name, hue in degrees, brightness of the strong colors (white text sits on them) }
    Cx.THEMES = {
        { "pink" }, { "red", 356, 1 }, { "orange", 20, 0.95 }, { "green", 145, 0.7 },
        { "teal", 182, 0.75 }, { "blue", 215, 1 }, { "purple", 270, 1 }, { "mono" },
    }
    local MONO = {
        Ink2 = 226, Ink3 = 208, Hot = 88, Cherry = 52, Blush = 238, Pink2 = 168,
        Dim = 120, Base = 246, Baby = 168, Sub = 70, Title = 100,
    }
    local DEEP = { Hot = true, Cherry = true, Sub = true, Dim = true, Title = true }
    function Cx.Palette(theme)
        local out = {}
        for _, k in ipairs(KEYS) do
            if theme[1] == "mono" then
                out[k] = Color3.fromRGB(MONO[k], MONO[k], MONO[k] + 4)
            elseif theme[2] then
                local h, s, v = PINK[k]:ToHSV()
                h = (h + (theme[2] - 330) / 360) % 1
                out[k] = Color3.fromHSV(h, s, DEEP[k] and v * theme[3] or v)
            else
                out[k] = PINK[k]
            end
        end
        return out
    end
    Cx.theme = "pink"
    local saved = ReadJSON("theme.json", nil)
    for _, theme in ipairs(Cx.THEMES) do
        if type(saved) == "table" and saved.name == theme[1] then
            Cx.theme = theme[1]
            for k, c in pairs(Cx.Palette(theme)) do C[k] = c end
        end
    end
end

local function MakeFont(family, weight)
    local ok, f = pcall(function()
        return Font.new("rbxasset://fonts/families/" .. family .. ".json", weight or Enum.FontWeight.Regular)
    end)
    if ok then return f end
    return Font.fromEnum(Enum.Font.GothamBold)
end

local F = {
    Display = MakeFont("Bangers"),
    Bold = MakeFont("BuilderSans", Enum.FontWeight.Bold),
    Body = MakeFont("BuilderSans", Enum.FontWeight.Medium),
}

------------------------------------------------------------
-- Helpers
------------------------------------------------------------
local function New(class, props, children)
    local o = Instance.new(class)
    for k, v in pairs(props or {}) do
        if k ~= "Parent" then o[k] = v end
    end
    for _, child in ipairs(children or {}) do
        child.Parent = o
    end
    if props and props.Parent then o.Parent = props.Parent end
    return o
end

-- Round(0) keeps a sharp box. Any other radius marks the box for a persona cut:
-- an uneven four-sided shape with a hard ink shadow (see Skin below).
local function Round(px)
    if px == 0 then
        return New("UICorner", { CornerRadius = UDim.new(0, 0) })
    end
    return New("Folder", { Name = "CherryCut" })
end

local function Label(props, font)
    local t = New("TextLabel", props)
    t.BackgroundTransparency = 1
    t.TextXAlignment = props.TextXAlignment or Enum.TextXAlignment.Left
    t.FontFace = font or F.Body
    return t
end

local Quick = TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local Smooth = TweenInfo.new(0.3, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
local Pop = TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local function Tween(obj, info, goal)
    local t = TweenService:Create(obj, info, goal)
    t:Play()
    return t
end

-- slanted parallelogram (image) with a plain-frame fallback
local function Shape(parent, color, props)
    local o
    if A.slant ~= "" then
        o = New("ImageLabel", {
            Image = A.slant,
            ImageColor3 = color,
            BackgroundTransparency = 1,
            ScaleType = Enum.ScaleType.Stretch,
        })
    else
        o = New("Frame", { BackgroundColor3 = color, BorderSizePixel = 0 })
    end
    o.Size = props and props.Size or UDim2.fromScale(1, 1)
    o.Position = props and props.Position or UDim2.new()
    o.AnchorPoint = props and props.AnchorPoint or Vector2.zero
    o.ZIndex = props and props.ZIndex or 1
    o.Parent = parent
    return o
end

local function DepthShape(parent, color)
    local d = Shape(parent, color or C.Depth, { Position = UDim2.fromOffset(3, 3), ZIndex = 0 })
    return d
end

local function ColorOf(shape)
    return shape:IsA("ImageLabel") and "ImageColor3" or "BackgroundColor3"
end

local function Paint(shape, color, animate)
    local prop = ColorOf(shape)
    if animate then
        Tween(shape, Quick, { [prop] = color })
    else
        shape[prop] = color
    end
end

-- tilted "ransom note" tile button
local TileChips = setmetatable({}, { __mode = "k" })

local function TileColor(b, bg, fg)
    local t = TileChips[b]
    if not t then return end
    t.base = bg
    t.hover = (bg == C.Hot) and C.Cherry or ((bg == C.White) and C.Blush or bg)
    Paint(t.chip, bg, true)
    if fg then b.TextColor3 = fg end
end

local function Tile(parent, text, width, primary)
    local b = New("TextButton", {
        Text = text,
        TextSize = 17,
        TextColor3 = primary and C.White or C.Ink,
        Size = UDim2.fromOffset(width, 28),
        BackgroundTransparency = 1,
        AutoButtonColor = false,
        Parent = parent,
    })
    b.FontFace = F.Display
    b.TextTransparency = 1 -- the real label sits above the chip image
    local chip = Shape(b, primary and C.Hot or C.White, { ZIndex = b.ZIndex })
    local label = Label({
        Text = b.Text,
        TextColor3 = b.TextColor3,
        TextSize = b.TextSize,
        TextXAlignment = Enum.TextXAlignment.Center,
        Size = UDim2.fromScale(1, 1),
        ZIndex = b.ZIndex + 1,
        Parent = b,
    }, F.Display)
    b:GetPropertyChangedSignal("Text"):Connect(function() label.Text = b.Text end)
    b:GetPropertyChangedSignal("TextColor3"):Connect(function() label.TextColor3 = b.TextColor3 end)
    b:GetPropertyChangedSignal("ZIndex"):Connect(function()
        chip.ZIndex = b.ZIndex
        label.ZIndex = b.ZIndex + 1
    end)
    local t = { chip = chip, base = primary and C.Hot or C.White }
    t.hover = primary and C.Cherry or C.Blush
    TileChips[b] = t
    b.MouseEnter:Connect(function() Paint(chip, t.hover, true) end)
    b.MouseLeave:Connect(function() Paint(chip, t.base, true) end)
    return b
end

local function GetParts()
    local char = Player.Character
    if not char then return end
    local root = char:FindFirstChild("HumanoidRootPart")
    local hum = char:FindFirstChildOfClass("Humanoid")
    if not root or not hum or hum.Health <= 0 then return end
    return char, root, hum
end

------------------------------------------------------------
-- ScreenGui
------------------------------------------------------------
local cutCount = 0
local function Skin(box)
    if not box:IsA("GuiObject") or box:GetAttribute("Cut") then return end
    if box:IsA("ScrollingFrame") or box:IsA("ViewportFrame") then return end
    if (box:IsA("ImageLabel") or box:IsA("ImageButton")) and box.Image ~= "" then return end
    if A.cut1 == "" then return end
    cutCount += 1
    local img = ({ A.cut1, A.cut2, A.cut3 })[cutCount % 3 + 1]
    box:SetAttribute("Cut", true)
    local shadow = New("ImageLabel", {
        Name = "CutShadow",
        Image = img,
        ImageColor3 = Color3.fromRGB(21, 17, 31),
        ImageTransparency = box.BackgroundTransparency,
        BackgroundTransparency = 1,
        ScaleType = Enum.ScaleType.Stretch,
        Size = UDim2.fromScale(1, 1),
        Position = UDim2.fromOffset(3, 3),
        ZIndex = 0,
        Parent = box,
    })
    local face = New("ImageLabel", {
        Name = "CutFace",
        Image = img,
        ImageColor3 = box.BackgroundColor3,
        ImageTransparency = box.BackgroundTransparency,
        BackgroundTransparency = 1,
        ScaleType = Enum.ScaleType.Stretch,
        Size = UDim2.fromScale(1, 1),
        ZIndex = 0,
        Parent = box,
    })
    box.BackgroundTransparency = 1
    -- hover tweens still change the box colour; carry it over to the cut
    box:GetPropertyChangedSignal("BackgroundColor3"):Connect(function()
        face.ImageColor3 = box.BackgroundColor3
    end)
    for _, c in ipairs(box:GetChildren()) do
        if c:IsA("UIStroke") then c.Enabled = false end
    end
    box.ChildAdded:Connect(function(c)
        if c:IsA("UIStroke") then c.Enabled = false end
    end)
end

local GUI = New("ScreenGui", {
    Name = "TokiMekiLoader",
    ResetOnSpawn = false,
    IgnoreGuiInset = true,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
    DisplayOrder = 50,
})

local parented = false
if gethui then
    parented = pcall(function() GUI.Parent = gethui() end)
end
if not parented then
    parented = pcall(function() GUI.Parent = game:GetService("CoreGui") end)
end
if not parented then
    GUI.Parent = Player:WaitForChild("PlayerGui")
end

------------------------------------------------------------
-- Window
------------------------------------------------------------
local W, H = 660, 420
local HEADER, SIDE = 70, 138 -- SIDE: width of the tab column on the left

local function SkinMarked(obj)
    if obj.Name == "CherryCut" and obj:IsA("Folder") and obj.Parent then
        Skin(obj.Parent)
    end
end
for _, d in ipairs(GUI:GetDescendants()) do SkinMarked(d) end
GUI.DescendantAdded:Connect(SkinMarked)

local Holder = New("Frame", {
    Size = UDim2.fromOffset(W, H),
    AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.fromScale(0.5, 0.5),
    BackgroundTransparency = 1,
    Visible = false,
    Parent = GUI,
})
local FitScale = New("UIScale", { Scale = 1, Parent = Holder })
-- shift lock / first person lock the mouse to the middle of the screen. A visible
-- Modal button frees it, so while the window is open you can always click it.
New("TextButton", {
    Name = "MouseFree", Text = "", Modal = true, BackgroundTransparency = 1,
    Size = UDim2.fromOffset(0, 0), Parent = Holder,
})
-- Modal isn't always honored for executor GUIs, so also free the mouse every frame
-- right after the camera locks it: while the window is open the camera can't spin
-- from mouse movement and the cursor moves freely (shift lock comes back on close)
RunService:BindToRenderStep("TokiMekiMouse", Enum.RenderPriority.Camera.Value + 1, function()
    -- only the shift-lock / first-person lock (LockCenter); right-click camera turning
    -- uses LockCurrentPosition and is left alone
    if Holder.Visible and Holder.Parent and UIS.MouseBehavior == Enum.MouseBehavior.LockCenter then
        UIS.MouseBehavior = Enum.MouseBehavior.Default
    end
end)

-- soft pink glow under the window (rounded, no hard edges)
local RADIUS = 0 -- sharp persona corners
local Shadow = New("Frame", {
    Size = UDim2.fromOffset(W, H),
    Position = UDim2.fromOffset(7, 7),
    BackgroundColor3 = C.Hot,
    BackgroundTransparency = 0,
    BorderSizePixel = 0,
    Parent = Holder,
}, { Round(RADIUS) })

local Main = New("Frame", {
    Size = UDim2.fromOffset(W, H),
    BackgroundColor3 = C.Base,
    BorderSizePixel = 0,
    ClipsDescendants = true,
    Parent = Holder,
}, {
    Round(RADIUS),
    New("UIStroke", { Color = C.Depth, Thickness = 2.5 }),
})

if A.halftone ~= "" then
    New("ImageLabel", {
        Image = A.halftone,
        ImageColor3 = C.Hot,
        ImageTransparency = 0.88,
        ScaleType = Enum.ScaleType.Tile,
        TileSize = UDim2.fromOffset(48, 48),
        BackgroundTransparency = 1,
        Size = UDim2.fromScale(1, 1),
        Parent = Main,
    }, { Round(RADIUS) })
end
-- Header: a plum band with a hot pink edge, so it stands apart from the pastel body
local Header = New("Frame", {
    Size = UDim2.new(1, 0, 0, HEADER),
    BackgroundColor3 = C.Plum,
    BorderSizePixel = 0,
    Active = true,
    Parent = Main,
})
if A.halftone ~= "" then
    New("ImageLabel", {
        Image = A.halftone,
        ImageColor3 = C.Hot,
        ImageTransparency = 0.82,
        ScaleType = Enum.ScaleType.Tile,
        TileSize = UDim2.fromOffset(36, 36),
        BackgroundTransparency = 1,
        Size = UDim2.fromScale(1, 1),
        Parent = Header,
    })
end
-- persona header: a slanted pink plate (with a white cut edge) carries the logo and
-- the name, pink halftone fades in on the right, two outlined hearts by the buttons
do
    if A.slant ~= "" then
        New("ImageLabel", { -- white cut edge peeking out behind the plate
            Image = A.slant, ImageColor3 = C.White, BackgroundTransparency = 1,
            ScaleType = Enum.ScaleType.Stretch,
            Size = UDim2.fromOffset(300, HEADER + 24), Position = UDim2.fromOffset(-30, -12),
            Parent = Header,
        })
        New("ImageLabel", { -- the pink plate
            Image = A.slant, ImageColor3 = C.Hot, BackgroundTransparency = 1,
            ScaleType = Enum.ScaleType.Stretch,
            Size = UDim2.fromOffset(282, HEADER + 24), Position = UDim2.fromOffset(-30, -12),
            Parent = Header,
        })
        New("ImageLabel", { -- a thin black slash across the plate
            Image = A.slant, ImageColor3 = C.Ink, ImageTransparency = 0.15, BackgroundTransparency = 1,
            ScaleType = Enum.ScaleType.Stretch,
            Size = UDim2.fromOffset(26, HEADER + 24), Position = UDim2.fromOffset(196, -12),
            Parent = Header,
        })
    else
        New("Frame", { BackgroundColor3 = C.Hot, BorderSizePixel = 0,
            Size = UDim2.fromOffset(250, HEADER), Parent = Header })
    end
    if A.halftone ~= "" then
        New("ImageLabel", { -- pink dots fading in towards the buttons
            Image = A.halftone, ImageColor3 = C.Hot, ImageTransparency = 0.35,
            ScaleType = Enum.ScaleType.Tile, TileSize = UDim2.fromOffset(16, 16),
            BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0),
            Size = UDim2.new(0, 300, 1, 0), Position = UDim2.fromScale(1, 0),
            Parent = Header,
        }, {
            New("UIGradient", {
                Transparency = NumberSequence.new({
                    NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0.2),
                }),
            }),
        })
    end
    if A.heartHot ~= "" then
        for _, h in ipairs({ { A.heartHot, 24, -126, 6, -14 }, { A.heartWhite, 16, -108, 44, 12 } }) do
            New("ImageLabel", {
                Image = h[1], BackgroundTransparency = 1,
                Size = UDim2.fromOffset(h[2], h[2]), Position = UDim2.new(1, h[3], 0, h[4]),
                Rotation = h[5], Parent = Header,
            })
        end
    end
end
New("Frame", { -- white line over the pink edge
    BackgroundColor3 = C.White,
    BorderSizePixel = 0,
    Size = UDim2.new(1, 0, 0, 2),
    Position = UDim2.new(0, 0, 1, -6),
    Parent = Header,
})
New("Frame", { -- hot pink edge
    BackgroundColor3 = C.Hot,
    BorderSizePixel = 0,
    Size = UDim2.new(1, 0, 0, 4),
    Position = UDim2.new(0, 0, 1, -4),
    Parent = Header,
})
New("Frame", { -- soft shadow the band casts on the window
    BackgroundColor3 = C.Plum,
    BackgroundTransparency = 0.85,
    BorderSizePixel = 0,
    Size = UDim2.new(1, 0, 0, 5),
    Position = UDim2.new(0, 0, 0, HEADER),
    Parent = Main,
})

if A.emblem ~= "" then
    New("ImageLabel", {
        Image = A.emblem,
        BackgroundTransparency = 1,
        ScaleType = Enum.ScaleType.Fit,
        Size = UDim2.fromOffset(64, 64),
        Position = UDim2.fromOffset(8, 3),
        Rotation = -8,
        Parent = Header,
    })
end
do
    -- the name as persona ransom-note cards: every letter on its own box,
    -- each box a different cut shape, size and tilt. TOKIMEKI on top, LOADER under it.
    local SH = {}
    for _, img in ipairs({ A.slant, A.cut1, A.cut2, A.cut3 }) do
        if img ~= "" then table.insert(SH, img) end
    end
    local PAL = {
        { C.Hot, C.Ink }, { C.Ink, C.White }, { C.Pink2, C.Ink }, { C.White, C.Hot },
        { C.Ink, C.Hot }, { C.White, C.Ink },
    }
    local function Word(text, x, y, w, h, size, seed)
        local rng = Random.new(seed)
        for i = 1, #text do
            local ch = text:sub(i, i)
            local first = i == 1
            local cw = math.floor(w * (first and 1.2 or rng:NextNumber(0.86, 1.12)))
            local chh = math.floor(h * (first and 1.15 or rng:NextNumber(0.85, 1.08)))
            local rot = rng:NextInteger(-10, 10)
            local lift = rng:NextInteger(-3, 3)
            local pal = PAL[rng:NextInteger(1, #PAL)]
            local holder = New("Frame", {
                BackgroundTransparency = 1, AnchorPoint = Vector2.new(0, 0.5),
                Size = UDim2.fromOffset(cw, chh),
                Position = UDim2.fromOffset(x, y + h / 2 + lift),
                Rotation = rot, Parent = Header,
            })
            local img = #SH > 0 and SH[rng:NextInteger(1, #SH)] or nil
            for _, layer in ipairs({ { C.Ink, 2 }, { pal[1], 0 } }) do
                if img then
                    New("ImageLabel", {
                        Image = img, ImageColor3 = layer[1], BackgroundTransparency = 1,
                        ScaleType = Enum.ScaleType.Stretch, Size = UDim2.fromScale(1, 1),
                        Position = UDim2.fromOffset(layer[2], layer[2]), Parent = holder,
                    })
                else
                    New("Frame", {
                        BackgroundColor3 = layer[1], BorderSizePixel = 0, Size = UDim2.fromScale(1, 1),
                        Position = UDim2.fromOffset(layer[2], layer[2]), Parent = holder,
                    })
                end
            end
            Label({
                Text = ch, TextColor3 = pal[2],
                TextSize = math.floor(size * (first and 1.15 or rng:NextNumber(0.9, 1.05))),
                TextXAlignment = Enum.TextXAlignment.Center,
                Size = UDim2.fromScale(1, 1), Rotation = rng:NextInteger(-5, 5), Parent = holder,
            }, F.Display)
            x += cw + 1
        end
    end
    Word("TOKIMEKI", 76, 4, 25, 30, 26, 7)
    Word("LOADER", 82, 38, 20, 24, 20, 11)
end

local Notice = Label({
    Text = "",
    TextColor3 = C.Blush,
    TextSize = 14,
    TextXAlignment = Enum.TextXAlignment.Center,
    TextTruncate = Enum.TextTruncate.AtEnd,
    -- centered in the free space between the name and the buttons
    Size = UDim2.new(1, -390, 0, 18),
    Position = UDim2.new(0, 255, 0.5, -11),
    Parent = Header,
}, F.Bold)

local noticeToken = 0
local function Notify(msg)
    noticeToken += 1
    local my = noticeToken
    Notice.Text = string.upper(msg)
    Notice.TextTransparency = 0
    task.delay(3.5, function()
        if my == noticeToken and Notice.Parent then
            Tween(Notice, Smooth, { TextTransparency = 1 })
        end
    end)
end

local MinBtn = Tile(Header, "-", 32, false)
MinBtn.Position = UDim2.new(1, -86, 0, 16)
local CloseBtn = Tile(Header, "X", 32, true)
CloseBtn.Position = UDim2.new(1, -46, 0, 16)

-- cogwheel: opens the about page
local GearBtn = New("ImageButton", {
    Image = A.gear,
    ImageColor3 = C.Blush,
    BackgroundTransparency = 1,
    Size = UDim2.fromOffset(28, 28),
    Position = UDim2.new(1, -126, 0, 18),
    Parent = Header,
})
if A.gear == "" then
    GearBtn.BackgroundTransparency = 0
    GearBtn.BackgroundColor3 = C.Hot
    Round(14).Parent = GearBtn
end
GearBtn.MouseEnter:Connect(function() Tween(GearBtn, Smooth, { Rotation = 90, ImageColor3 = C.Hot }) end)
GearBtn.MouseLeave:Connect(function() Tween(GearBtn, Smooth, { Rotation = 0, ImageColor3 = C.Blush }) end)
GearBtn.Visible = false -- ABOUT has its own tab now

-- Tabs: one column down the left side, the card with the pages to its right
local TabRow = New("Frame", {
    Size = UDim2.new(0, SIDE, 1, -(HEADER + 24)),
    Position = UDim2.fromOffset(12, HEADER + 16),
    BackgroundTransparency = 1,
    Parent = Main,
}, {
    New("UIListLayout", {
        FillDirection = Enum.FillDirection.Vertical,
        Padding = UDim.new(0, 6),
        SortOrder = Enum.SortOrder.LayoutOrder,
        HorizontalAlignment = Enum.HorizontalAlignment.Center,
    }),
})

-- the pages sit on a raised white card (left edge at 12 + SIDE + 12)
New("Frame", { -- card shadow 2: baby blue
    BackgroundColor3 = C.Baby,
    BorderSizePixel = 0,
    Size = UDim2.new(1, -(SIDE + 36), 1, -(HEADER + 22)),
    Position = UDim2.fromOffset(SIDE + 30, HEADER + 16),
    Parent = Main,
}, { Round(RADIUS) })
New("Frame", { -- card shadow 1: ink
    BackgroundColor3 = C.Depth,
    BorderSizePixel = 0,
    Size = UDim2.new(1, -(SIDE + 36), 1, -(HEADER + 22)),
    Position = UDim2.fromOffset(SIDE + 27, HEADER + 13),
    Parent = Main,
}, { Round(RADIUS) })
do
local Card = New("Frame", {
    BackgroundColor3 = C.Card,
    BorderSizePixel = 0,
    Size = UDim2.new(1, -(SIDE + 36), 1, -(HEADER + 22)),
    Position = UDim2.fromOffset(SIDE + 24, HEADER + 10),
    ClipsDescendants = true,
    Parent = Main,
}, {
    Round(RADIUS),
    New("UIStroke", { Color = C.Depth, Thickness = 2 }),
})
-- persona backdrop: two pink diagonal stripes and halftone dots in the corner
if A.slant ~= "" then
    New("ImageLabel", {
        Image = A.slant, ImageColor3 = C.Ink2, ImageTransparency = 0.35,
        BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Stretch,
        AnchorPoint = Vector2.new(0.5, 0.5),
        Size = UDim2.new(1.4, 0, 0, 70), Position = UDim2.fromScale(0.62, 0.78),
        Rotation = -12, Parent = Card,
    })
    New("ImageLabel", {
        Image = A.slant, ImageColor3 = C.Pink2, ImageTransparency = 0.55,
        BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Stretch,
        AnchorPoint = Vector2.new(0.5, 0.5),
        Size = UDim2.new(1.4, 0, 0, 22), Position = UDim2.fromScale(0.62, 0.62),
        Rotation = -12, Parent = Card,
    })
end
if A.halftone ~= "" then
    New("ImageLabel", {
        Image = A.halftone, ImageColor3 = C.Hot, ImageTransparency = 0.8,
        BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Tile,
        TileSize = UDim2.fromOffset(28, 28),
        AnchorPoint = Vector2.new(1, 1),
        Size = UDim2.fromOffset(170, 120), Position = UDim2.fromScale(1, 1),
        Parent = Card,
    })
end
end

local Body = New("Frame", {
    Size = UDim2.new(1, -(SIDE + 48), 1, -(HEADER + 32)),
    Position = UDim2.fromOffset(SIDE + 30, HEADER + 16),
    BackgroundTransparency = 1,
    ClipsDescendants = true,
    Parent = Main,
})

-- drifting sakura petals behind everything in the window
if A.petal ~= "" then
    task.spawn(function()
        while Alive and Main.Parent do
            if Holder.Visible then
                local size = math.random(10, 18)
                local petal = New("ImageLabel", {
                    Image = A.petal,
                    ImageColor3 = (math.random() < 0.5) and C.Hot or C.Bubble,
                    ImageTransparency = 0.35,
                    BackgroundTransparency = 1,
                    Size = UDim2.fromOffset(size, size),
                    Position = UDim2.new(math.random() * 0.9, 0, 0, -20),
                    Rotation = math.random(0, 360),
                    ZIndex = 0,
                    Parent = Main,
                })
                local dur = 6 + math.random() * 4
                Tween(petal, TweenInfo.new(dur, Enum.EasingStyle.Linear), {
                    Position = UDim2.new(petal.Position.X.Scale + (math.random() - 0.3) * 0.3, 0, 1, 20),
                    Rotation = petal.Rotation + math.random(-200, 200),
                })
                task.delay(dur, function() petal:Destroy() end)
            end
            task.wait(0.9)
        end
    end)
end

-- Minimized: the Poppy emblem as a floating icon. Drag it anywhere, corners
-- included; a tap (no drag) opens the window again with a small pop.
local Reopen = New("ImageButton", {
    Image = A.emblem ~= "" and A.emblem or A.mark,
    BackgroundColor3 = C.Hot,
    BackgroundTransparency = (A.emblem ~= "" or A.mark ~= "") and 1 or 0,
    AutoButtonColor = false,
    AnchorPoint = Vector2.new(0.5, 0.5),
    Size = UDim2.fromOffset(64, 64),
    Position = UDim2.new(0, 46, 0.5, 0),
    Visible = false,
    ZIndex = 40,
    Parent = GUI,
}, { Round(32), New("UIScale", { Name = "Pop" }) })

local function SetWindowVisible(v)
    Holder.Visible = v
    Reopen.Visible = not v
    if not v then
        -- the icon pops in
        local sc = Reopen:FindFirstChild("Pop")
        sc.Scale = 0
        Tween(sc, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 })
    end
end

do
    local pressing, moved, startPos, startIcon = false, false, nil, nil
    Reopen.InputBegan:Connect(function(input)
        local it = input.UserInputType
        if it ~= Enum.UserInputType.MouseButton1 and it ~= Enum.UserInputType.Touch then return end
        pressing, moved = true, false
        startPos = input.Position
        -- work in the parent's own coordinates so the icon stays right under the cursor
        local rel = Reopen.AbsolutePosition - Reopen.Parent.AbsolutePosition + Reopen.AbsoluteSize / 2
        Reopen.Position = UDim2.fromOffset(rel.X, rel.Y)
        startIcon = rel
        Tween(Reopen:FindFirstChild("Pop"), TweenInfo.new(0.1), { Scale = 0.9 })
    end)
    Bind(UIS.InputChanged, function(input)
        if not pressing then return end
        if input.UserInputType ~= Enum.UserInputType.MouseMovement
            and input.UserInputType ~= Enum.UserInputType.Touch then return end
        local d = input.Position - startPos
        if not moved and d.Magnitude < 6 then return end
        moved = true
        local screen = Reopen.Parent.AbsoluteSize
        local half = Vector2.new(32, 32)
        local p = startIcon + Vector2.new(d.X, d.Y)
        p = Vector2.new(math.clamp(p.X, half.X, screen.X - half.X), math.clamp(p.Y, half.Y, screen.Y - half.Y))
        Reopen.Position = UDim2.fromOffset(p.X, p.Y)
    end)
    Bind(UIS.InputEnded, function(input)
        if not pressing then return end
        local it = input.UserInputType
        if it ~= Enum.UserInputType.MouseButton1 and it ~= Enum.UserInputType.Touch then return end
        pressing = false
        local sc = Reopen:FindFirstChild("Pop")
        if moved then
            Tween(sc, TweenInfo.new(0.2, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 })
            return
        end
        -- tap: the icon shrinks away and the window pops open
        Tween(sc, TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Scale = 0 })
        task.wait(0.12)
        local at = Reopen.AbsolutePosition - Reopen.Parent.AbsolutePosition + Reopen.AbsoluteSize / 2
        SetWindowVisible(true)
        if Cx.PopWindow then Cx.PopWindow(at) end
    end)
end

------------------------------------------------------------
-- Responsive: scale to the screen and keep the window on it
------------------------------------------------------------
-- works from Holder.Position only (centre = scale * viewport + offset), no AbsolutePosition
local function ClampToScreen()
    local cam = workspace.CurrentCamera
    if not cam then return end
    local vp = cam.ViewportSize
    local s = FitScale.Scale
    local halfW, halfH = (W * s) / 2, (H * s) / 2
    local p = Holder.Position
    local cx = p.X.Scale * vp.X + p.X.Offset
    local cy = p.Y.Scale * vp.Y + p.Y.Offset
    cx = math.clamp(cx, halfW, math.max(halfW, vp.X - halfW))
    cy = math.clamp(cy, halfH, math.max(halfH, vp.Y - halfH))
    Holder.Position = UDim2.new(0.5, cx - vp.X / 2, 0.5, cy - vp.Y / 2)
end

local function Refit()
    local cam = workspace.CurrentCamera
    if not cam then return end
    local vp = cam.ViewportSize
    local s = math.min((vp.X - 24) / (W + 10), (vp.Y - 24) / (H + 10), 1.15)
    FitScale.Scale = math.max(s, 0.45)
    task.defer(ClampToScreen)
end

local function WatchViewport()
    local cam = workspace.CurrentCamera
    if cam then
        Bind(cam:GetPropertyChangedSignal("ViewportSize"), Refit)
    end
end
WatchViewport()
Bind(workspace:GetPropertyChangedSignal("CurrentCamera"), function()
    WatchViewport()
    Refit()
end)
Refit()

-- Drag (mouse + touch)
local dragging, dragStart, startPos = false, nil, nil
local function IsPress(i)
    return i.UserInputType == Enum.UserInputType.MouseButton1
        or i.UserInputType == Enum.UserInputType.Touch
end
Header.InputBegan:Connect(function(input)
    if IsPress(input) then
        dragging = true
        dragStart = input.Position
        startPos = Holder.Position
    end
end)
Bind(UIS.InputChanged, function(input)
    if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement
        or input.UserInputType == Enum.UserInputType.Touch) then
        local d = input.Position - dragStart
        Holder.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X,
            startPos.Y.Scale, startPos.Y.Offset + d.Y)
    end
end)
Bind(UIS.InputEnded, function(input)
    if IsPress(input) and dragging then
        dragging = false
        ClampToScreen()
    end
end)

Bind(UIS.InputBegan, function(input, processed)
    if not processed and input.KeyCode == Enum.KeyCode.RightShift then
        SetWindowVisible(not Holder.Visible)
    end
end)

local collapsed = false
local collapseToken = 0
-- everything under the header (tabs, card, pages) hides while folded, so nothing spills out
local function SetContentVisible(on)
    for _, c in ipairs(Main:GetChildren()) do
        if c:IsA("GuiObject") and c ~= Header then
            if on then
                if c:GetAttribute("FoldHidden") then
                    c.Visible = true
                    c:SetAttribute("FoldHidden", nil)
                end
            elseif c.Visible and not (c.Size.Y.Scale == 1 and c.Size.Y.Offset == 0) then
                c:SetAttribute("FoldHidden", true)
                c.Visible = false
            end
        end
    end
end
local function ToggleFold()
    collapsed = not collapsed
    collapseToken += 1
    local my = collapseToken
    local h = collapsed and HEADER or H
    if collapsed then SetContentVisible(false) end
    Tween(Main, Smooth, { Size = UDim2.fromOffset(W, h) })
    Tween(Shadow, Smooth, { Size = UDim2.fromOffset(W, h) })
    if not collapsed then
        task.delay(Smooth.Time, function()
            if my == collapseToken and not collapsed then SetContentVisible(true) end
        end)
    end
    MinBtn.Text = collapsed and "+" or "-"
end
-- minimize: the window shrinks away and the Poppy icon pops up in its place
MinBtn.MouseButton1Click:Connect(function()
    if not Holder.Visible then return end
    local s = FitScale.Scale
    Tween(FitScale, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.In), { Scale = s * 0.6 })
    task.wait(0.18)
    SetWindowVisible(false)
    FitScale.Scale = s
end)env.CherryLoader_Fold = ToggleFold

------------------------------------------------------------
-- Tabs + pages
------------------------------------------------------------
local Pages, Tabs, OnTabOpen = {}, {}, {}
local CurrentTab = nil

local function ScrollPage(name)
    local frame = New("ScrollingFrame", {
        Name = name,
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 4,
        ScrollBarImageColor3 = C.Hot,
        CanvasSize = UDim2.new(),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ScrollingDirection = Enum.ScrollingDirection.Y,
        Visible = false,
        Parent = Body,
    }, {
        New("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }),
        New("UIPadding", {
            PaddingLeft = UDim.new(0, 2),
            PaddingRight = UDim.new(0, 10),
            PaddingTop = UDim.new(0, 4),
            PaddingBottom = UDim.new(0, 10),
        }),
    })
    local order = 0
    local page = { Frame = frame }
    function page.Next()
        order += 1
        return order
    end
    Pages[name] = page
    return page
end

local OnTabClose = {}

-- persona-style swipe: a pink slash crosses the page while the new one slides in
local Wipe = Shape(Body, C.Hot, {
    Size = UDim2.new(0.5, 0, 1.2, 0),
    AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.fromScale(-0.5, 0.5),
    ZIndex = 30,
})
local Wipe2 = Shape(Body, C.Blush, {
    Size = UDim2.new(0.18, 0, 1.2, 0),
    AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.fromScale(-0.5, 0.5),
    ZIndex = 31,
})

local function SelectTab(name)
    local previous = CurrentTab
    CurrentTab = name
    if previous and previous ~= name and OnTabClose[previous] then task.spawn(OnTabClose[previous]) end
    for n, page in pairs(Pages) do
        page.Frame.Visible = (n == name)
    end
    local page = Pages[name]
    if page and previous and previous ~= name and Holder.Visible then
        page.Frame.Position = UDim2.fromOffset(46, 0)
        Tween(page.Frame, TweenInfo.new(0.38, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Position = UDim2.new() })
        Wipe.Position = UDim2.fromScale(-0.4, 0.5)
        Wipe2.Position = UDim2.fromScale(-0.2, 0.5)
        Tween(Wipe, TweenInfo.new(0.34, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), { Position = UDim2.fromScale(1.5, 0.5) })
        Tween(Wipe2, TweenInfo.new(0.42, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), { Position = UDim2.fromScale(1.4, 0.5) })
    end
    for n, t in pairs(Tabs) do
        local on = (n == name)
        Paint(t.Shape, on and C.Hot or C.White, true)
        Paint(t.Depth, on and C.Baby or C.Depth, true)
        t.Text.TextColor3 = on and C.White or C.Cherry
        t.Burst.Visible = on
        if on then
            t.Burst.Size = UDim2.fromOffset(30, 30)
            Tween(t.Burst, Pop, { Size = UDim2.fromOffset(70, 70) })
        end
    end
    if OnTabOpen[name] then task.spawn(OnTabOpen[name]) end
end

local function AddTab(name, order)
    local holder = New("TextButton", {
        Text = "",
        AutoButtonColor = false,
        BackgroundTransparency = 1,
        Size = UDim2.fromOffset(SIDE - 6, 33),
        LayoutOrder = order,
        Parent = TabRow,
    })
    local burst = New("ImageLabel", {
        Image = A.burst,
        ImageColor3 = C.White,
        ImageTransparency = 0.75,
        BackgroundTransparency = 1,
        AnchorPoint = Vector2.new(0.5, 0.5),
        Size = UDim2.fromOffset(70, 70),
        Position = UDim2.fromScale(0.12, 0.5),
        Visible = false,
        Parent = holder,
    })
    local depth = DepthShape(holder)
    local shape = Shape(holder, C.White)
    local text = Label({
        Text = string.upper(name),
        TextColor3 = C.Cherry,
        TextSize = 22,
        TextXAlignment = Enum.TextXAlignment.Center,
        Size = UDim2.fromScale(1, 1),
        ZIndex = 2,
        Parent = holder,
    }, F.Display)
    Tabs[name] = { Holder = holder, Shape = shape, Depth = depth, Text = text, Burst = burst }
    holder.MouseButton1Click:Connect(function() SelectTab(name) end)
    holder.MouseEnter:Connect(function()
        if CurrentTab ~= name then Paint(shape, C.Blush, true) end
    end)
    holder.MouseLeave:Connect(function()
        if CurrentTab ~= name then Paint(shape, C.White, true) end
    end)
end

-- Row building blocks
local function Section(page, text)
    local holder = New("Frame", {
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 36),
        LayoutOrder = page.Next(),
        Parent = page.Frame,
    })
    local w = 30 + #text * 14
    New("Frame", { -- rule running off to the right
        BackgroundColor3 = C.Hot,
        BorderSizePixel = 0,
        Size = UDim2.new(1, -(w + 10), 0, 3),
        Position = UDim2.new(0, w + 6, 0.5, 2),
        Parent = holder,
    })
    Shape(holder, C.Hot, { Size = UDim2.fromOffset(w, 28), Position = UDim2.fromOffset(9, 7) })
    Shape(holder, C.Plum, { Size = UDim2.fromOffset(w, 28), Position = UDim2.fromOffset(4, 3), ZIndex = 2 })
    if A.burst ~= "" then
        New("ImageLabel", {
            Image = A.burst,
            ImageColor3 = C.Hot,
            BackgroundTransparency = 1,
            AnchorPoint = Vector2.new(0.5, 0.5),
            Size = UDim2.fromOffset(28, 28),
            Position = UDim2.fromOffset(6, 8),
            ZIndex = 3,
            Parent = holder,
        })
    end
    return Label({
        Text = string.upper(text),
        TextColor3 = C.White,
        TextSize = 22,
        TextXAlignment = Enum.TextXAlignment.Center,
        Size = UDim2.fromOffset(w, 28),
        Position = UDim2.fromOffset(4, 3),
        ZIndex = 4,
        Parent = holder,
    }, F.Display)
end

local function RansomTitle(name, letterHex)
    local up = string.upper(name)
    return '<font color="#' .. letterHex .. '" size="27">' .. up:sub(1, 1) .. "</font>" .. up:sub(2)
end

local function RowText(row, name, desc, right)
    local n = Label({
        Text = RansomTitle(name, C.Title:ToHex()),
        RichText = true,
        TextColor3 = C.Ink,
        TextSize = 22,
        TextTruncate = Enum.TextTruncate.AtEnd,
        Size = UDim2.new(1, -(right + 30), 0, 24),
        Position = UDim2.fromOffset(24, 4),
        ZIndex = 2,
        Parent = row,
    }, F.Display)
    local d = Label({
        Text = desc,
        TextColor3 = C.Sub,
        TextSize = 14,
        TextTruncate = Enum.TextTruncate.AtEnd,
        Size = UDim2.new(1, -(right + 30), 0, 18),
        Position = UDim2.fromOffset(24, 28),
        ZIndex = 2,
        Parent = row,
    }, F.Body)
    return n, d
end

local ToggleRender = {}
local function ToggleRow(page, name, desc, key, onToggle)
    local row = New("TextButton", {
        Text = "",
        AutoButtonColor = false,
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 52),
        LayoutOrder = page.Next(),
        Parent = page.Frame,
    })
    DepthShape(row)
    local shape = Shape(row, C.Ink2)
    local n, d = RowText(row, name, desc, 70)

    local tag = New("Frame", {
        AnchorPoint = Vector2.new(1, 0.5),
        Size = UDim2.fromOffset(60, 28),
        Position = UDim2.new(1, -24, 0.5, 0),
        BackgroundTransparency = 1,
        ZIndex = 2,
        Parent = row,
    })
    local tagChip = Shape(tag, C.White, { ZIndex = 2 })
    local tagText = Label({
        Text = "OFF",
        TextColor3 = C.Ink,
        TextSize = 20,
        TextXAlignment = Enum.TextXAlignment.Center,
        Size = UDim2.fromScale(1, 1),
        ZIndex = 3,
        Parent = tag,
    }, F.Display)

    local function Render(animate)
        local on = S[key]
        Paint(shape, on and C.Hot or C.Ink2, animate)
        d.TextColor3 = on and C.White or C.Sub
        n.Text = RansomTitle(name, on and "FFFFFF" or C.Title:ToHex())
        Paint(tagChip, on and C.Ink or C.White, animate)
        tagText.Text = on and "ON" or "OFF"
        tagText.TextColor3 = on and C.Hot or C.Ink
    end
    ToggleRender[key] = Render

    row.MouseButton1Click:Connect(function()
        S[key] = not S[key]
        -- a short on/off note for every switch; a switch with its own message replaces it
        Notify(name .. (S[key] and " on" or " off"))
        if onToggle then onToggle(S[key]) end
        Render(true)
    end)
    row.MouseEnter:Connect(function()
        if not S[key] then Paint(shape, C.Ink3, true) end
    end)
    row.MouseLeave:Connect(function()
        if not S[key] then Paint(shape, C.Ink2, true) end
    end)
    Render(false)
    return row
end

local function SetToggle(key, value)
    if S[key] == value then return end
    S[key] = value
    if ToggleRender[key] then ToggleRender[key](true) end
end

local function ButtonRow(page, name, desc, buttonText, fn)
    local row = New("Frame", {
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 52),
        LayoutOrder = page.Next(),
        Parent = page.Frame,
    })
    DepthShape(row)
    Shape(row, C.Ink2)
    RowText(row, name, desc, 100)
    local b = Tile(row, buttonText, 84, true)
    b.AnchorPoint = Vector2.new(1, 0.5)
    b.Position = UDim2.new(1, -24, 0.5, 0)
    b.ZIndex = 2
    b.MouseButton1Click:Connect(fn)
    return row
end

-- a row with a small number box and a SET button: fn(number or nil)
function Cx.NumberRow(page, name, desc, placeholder, fn)
    local row = New("Frame", {
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 52),
        LayoutOrder = page.Next(),
        Parent = page.Frame,
    })
    DepthShape(row)
    Shape(row, C.Ink2)
    RowText(row, name, desc, 170)
    local boxHolder = New("Frame", {
        BackgroundTransparency = 1,
        AnchorPoint = Vector2.new(1, 0.5),
        Size = UDim2.fromOffset(72, 28),
        Position = UDim2.new(1, -116, 0.5, 0),
        ZIndex = 2,
        Parent = row,
    })
    Shape(boxHolder, C.White, { ZIndex = 2 })
    local box = New("TextBox", {
        Text = "",
        PlaceholderText = placeholder,
        PlaceholderColor3 = C.Dim,
        TextColor3 = C.Ink,
        TextSize = 16,
        ClearTextOnFocus = false,
        BackgroundTransparency = 1,
        Size = UDim2.fromScale(1, 1),
        ZIndex = 3,
        Parent = boxHolder,
    })
    box.FontFace = F.Bold
    local function Submit()
        fn(tonumber((box.Text:gsub("[^%d%.]", ""))))
    end
    local b = Tile(row, "SET", 84, true)
    b.AnchorPoint = Vector2.new(1, 0.5)
    b.Position = UDim2.new(1, -24, 0.5, 0)
    b.ZIndex = 2
    b.MouseButton1Click:Connect(Submit)
    box.FocusLost:Connect(function(enter) if enter then Submit() end end)
    return row, box
end

local function SearchBox(parent, placeholder, props)
    local holder = New("Frame", {
        BackgroundTransparency = 1,
        Size = props.Size,
        Position = props.Position or UDim2.new(),
        LayoutOrder = props.LayoutOrder or 0,
        Parent = parent,
    })
    Shape(holder, C.Hot, { Position = UDim2.fromOffset(3, 3), ZIndex = 0 })
    Shape(holder, C.Ink)
    Shape(holder, C.Blush, { Size = UDim2.new(1, -8, 1, -4), Position = UDim2.fromOffset(4, 2), ZIndex = 2 })
    local box = New("TextBox", {
        Text = "",
        PlaceholderText = placeholder,
        PlaceholderColor3 = C.Sub,
        TextColor3 = C.Ink,
        TextSize = 16,
        TextXAlignment = Enum.TextXAlignment.Left,
        ClearTextOnFocus = false,
        ClipsDescendants = true,
        BackgroundTransparency = 1,
        Size = UDim2.new(1, -60, 1, 0),
        Position = UDim2.fromOffset(32, 0),
        ZIndex = 3,
        Parent = holder,
    })
    box.FontFace = F.Bold
    return holder, box
end

------------------------------------------------------------
-- Protection state
------------------------------------------------------------
local MoverClasses = {
    BodyVelocity = true, BodyForce = true, BodyThrust = true,
    BodyAngularVelocity = true, BodyPosition = true,
    LinearVelocity = true, VectorForce = true,
    AngularVelocity = true, LineForce = true,
}

-- names of things that hurt or throw you, in any game (not just Therapy): weapons,
-- projectiles, explosives and the usual troll tools of hangout games
local ThreatWords = {
    "bomb", "mine", "c4", "tnt", "explos", "grenade", "dynamite", "nuke", "blast",
    "rocket", "missile", "bullet", "projectile", "fireball", "shockwave",
    "fling", "slap", "glove", "punch", "launcher", "cannon",
    "fish", "hammer", "laser", "trap",
}

local NoCollided = setmetatable({}, { __mode = "k" })  -- other players' parts (anti-fling)
local Touchless = setmetatable({}, { __mode = "k" })   -- my parts (full ghost)
local Ghosted = setmetatable({}, { __mode = "k" })     -- threats made pass-through

local function RestoreCollisions()
    for part in pairs(NoCollided) do
        if part and part.Parent then part.CanCollide = true end
    end
    table.clear(NoCollided)
end

local function RestoreMyTouch()
    for part in pairs(Touchless) do
        if part and part.Parent then part.CanTouch = true end
    end
    table.clear(Touchless)
end

local function RestoreThreats()
    Cx.scanId = (Cx.scanId or 0) + 1 -- stops a map scan that's still running
    for part, orig in pairs(Ghosted) do
        if part and part.Parent then
            part.CanCollide = orig[1]
            part.CanTouch = orig[2]
        end
    end
    table.clear(Ghosted)
end

-- furniture and doors are never touched, so sitting and walking into rooms keep working
local SafeWords = { "door", "gate", "seat", "chair", "couch", "sofa", "bench", "stool", "bed", "table" }
local function IsFurniture(part)
    if part:IsA("Seat") or part:IsA("VehicleSeat") then return true end
    local node = part
    for _ = 1, 4 do
        if not node or node == workspace then break end
        local n = string.lower(node.Name)
        for _, w in ipairs(SafeWords) do
            if n:find(w, 1, true) then return true end
        end
        if node:FindFirstChildWhichIsA("Seat") or node:FindFirstChildWhichIsA("VehicleSeat") then
            return true
        end
        node = node.Parent
    end
    return false
end

local function Ghost(part)
    if Ghosted[part] or not part:IsA("BasePart") then return end
    if IsFurniture(part) then return end
    Ghosted[part] = { part.CanCollide, part.CanTouch }
    part.CanCollide = false
    part.CanTouch = false
end

-- does a name contain one of these words? Maps reuse the same names thousands of
-- times, so each name is searched once and the answer is remembered.
function Cx.NameHas(memo, words, name, whole)
    local hit = memo.seen[name]
    if hit ~= nil then return hit end
    if memo.count > 5000 then -- games that make up random names: don't grow forever
        memo.seen, memo.count = {}, 0
    end
    hit = false
    local n = string.lower(whole and name:gsub("(%l)(%u)", "%1 %2") or name)
    for _, w in ipairs(words) do
        if whole then
            if n:find("%f[%a]" .. w .. "%f[%A]") then hit = true break end
        elseif n:find(w, 1, true) then
            hit = true
            break
        end
    end
    memo.seen[name] = hit
    memo.count += 1
    return hit
end
Cx.threatMemo = { seen = {}, count = 0 }
Cx.damageMemo = { seen = {}, count = 0 }
Cx.waterMemo = { seen = {}, count = 0 }
Cx.safeMemo = { seen = {}, count = 0 }
local function NameIsThreat(inst)
    return Cx.NameHas(Cx.threatMemo, ThreatWords, inst.Name)
end

local function IsThreat(part)
    if not part:IsA("BasePart") then return false end
    local char = Player.Character
    if char and part:IsDescendantOf(char) then return false end
    if NameIsThreat(part) then return true end
    local tool = part:FindFirstAncestorOfClass("Tool")
    if tool then return true end -- any tool that isn't yours: fish, hammers, guns, dropped bombs
    local model = part:FindFirstAncestorOfClass("Model")
    if model and model ~= workspace and NameIsThreat(model) then return true end
    return false
end

-- kill bricks, lava, spikes: they hurt you through Touched, which your own client
-- reports. With the shield up those parts stop counting touches on your screen,
-- so the game never hears you touched them. You can still stand on them.
Cx.DamageWords = { "kill", "lava", "damage", "hurt", "death", "deadly", "acid", "spike", "poison", "toxic", "burn", "fire", "magma", "void", "water", "ocean", "drown" }
-- short words that hide inside others ("sea" in "Seat", "river" in "DriverSeat"):
-- these only count as a whole word
Cx.WaterWords = { "sea", "lake", "pond", "river" }
function Cx.IsDamagePart(part)
    if not part:IsA("BasePart") then return false end
    local char = Player.Character
    if char and part:IsDescendantOf(char) then return false end
    if part:IsA("Seat") or part:IsA("VehicleSeat") then return false end
    if Cx.NameHas(Cx.safeMemo, SafeWords, part.Name) then return false end
    local node = part
    for _ = 1, 2 do
        if not node or node == workspace then break end
        if Cx.NameHas(Cx.damageMemo, Cx.DamageWords, node.Name)
            or Cx.NameHas(Cx.waterMemo, Cx.WaterWords, node.Name, true) then return true end
        node = node.Parent
    end
    return false
end
function Cx.NoTouch(part)
    if Ghosted[part] then return end
    Ghosted[part] = { part.CanCollide, part.CanTouch }
    part.CanTouch = false
end

local function ScanThreats()
    Cx.scanId = (Cx.scanId or 0) + 1
    local my = Cx.scanId
    local sliceEnd = os.clock() + 0.003
    for _, d in ipairs(workspace:GetDescendants()) do
        if d:IsA("BasePart") then
            if IsThreat(d) then Ghost(d) elseif Cx.IsDamagePart(d) then Cx.NoTouch(d) end
        end
        if os.clock() > sliceEnd then -- at most 3 ms of each frame, so big maps don't freeze
            task.wait()
            if my ~= Cx.scanId then return end
            sliceEnd = os.clock() + 0.003
        end
    end
end

-- a body's parts, listed once and reused. The list is rebuilt when something is
-- added to the body (a tool, an accessory) and about twice a second anyway.
Cx.bodies = setmetatable({}, { __mode = "k" })
function Cx.Body(char)
    local e = Cx.bodies[char]
    local now = os.clock()
    if e and now < e.at then return e end
    if not e then
        e = {}
        Cx.bodies[char] = e
        Bind(char.ChildAdded, function() e.at = 0 end)
    end
    e.at = now + 0.5 + math.random() * 0.2 -- spread out, so not every body lands on one frame
    e.parts, e.others, e.decals = {}, {}, {}
    for _, d in ipairs(char:GetDescendants()) do
        if d:IsA("BasePart") then
            table.insert(e.parts, d)
        elseif d:IsA("Decal") then
            table.insert(e.decals, d)
        elseif MoverClasses[d.ClassName] or d:IsA("Motor6D") or d:IsA("BallSocketConstraint") then
            table.insert(e.others, d)
        end
    end
    return e
end

local resetting = false -- true while you're resetting on purpose

-- shield on: no falling over, no ragdoll, and no death state. Your own client
-- decides when your character enters "Dead", so a hit that drops your health
-- can't finish you off while this is on.
local function ApplyFallStates(hum, on)
    pcall(function()
        hum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, not on)
        hum:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, not on)
        hum:SetStateEnabled(Enum.HumanoidStateType.Dead, not on)
        hum.RequiresNeck = not on
        hum.BreakJointsOnDeath = not on
    end)
end

-- remember your body's joints so a bomb or hit that breaks them can be undone
local JointSnap = {}
local function SnapshotJoints(char)
    table.clear(JointSnap)
    for _, m in ipairs(char:GetDescendants()) do
        if m:IsA("Motor6D") and m.Part0 and m.Part1 then
            table.insert(JointSnap, {
                name = m.Name, parent = m.Parent.Name,
                p0 = m.Part0.Name, p1 = m.Part1.Name, c0 = m.C0, c1 = m.C1,
            })
        end
    end
end

local function RepairJoints(char)
    local fixed = 0
    for _, j in ipairs(JointSnap) do
        local parent = char:FindFirstChild(j.parent)
        local p0, p1 = char:FindFirstChild(j.p0), char:FindFirstChild(j.p1)
        if parent and p0 and p1 then
            local m = parent:FindFirstChild(j.name)
            if not m then
                m = Instance.new("Motor6D")
                m.Name = j.name
                m.Part0, m.Part1, m.C0, m.C1 = p0, p1, j.c0, j.c1
                m.Parent = parent
                fixed += 1
            elseif m:IsA("Motor6D") and not m.Enabled then
                m.Enabled = true
            end
        end
    end
    return fixed
end

local function JointEnds(j)
    if j:IsA("Constraint") then
        local a0, a1 = j.Attachment0, j.Attachment1
        return a0 and a0.Parent, a1 and a1.Parent
    end
    local ok, a, b = pcall(function() return j.Part0, j.Part1 end)
    if ok then return a, b end
end

-- is this part someone else's body, a tool, or a threat (laser pin, fish, hammer)?
local function IsAttacker(part)
    if not part then return false end
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= Player and plr.Character and part:IsDescendantOf(plr.Character) then
            return true
        end
    end
    if part:FindFirstAncestorOfClass("Tool") then return true end
    return NameIsThreat(part)
end

-- onlyAttackers = true: leave chairs and the map alone (used by the shield every few frames)
local function BreakForeignJoints(onlyAttackers)
    local char = Player.Character
    if not char or not char:IsDescendantOf(workspace) then return 0 end
    local n = 0
    for _, p in ipairs(Cx.Body(char).parts) do
        if p:IsDescendantOf(workspace) then
            local ok, joints = pcall(function() return p:GetJoints() end)
            if ok then
                for _, j in ipairs(joints) do
                    if j.Name ~= "SeatWeld" then
                        local a, b = JointEnds(j)
                        local other = (a and not a:IsDescendantOf(char)) and a
                            or ((b and not b:IsDescendantOf(char)) and b) or nil
                        if other and (not onlyAttackers or IsAttacker(other))
                            and not IsFurniture(other) then
                            if pcall(function() j:Destroy() end) then n += 1 end
                        end
                    end
                end
            end
        end
    end
    return n
end

-- true when your body is joined to something that isn't you (a chair, a pin)
local function JoinedToWorld(root, char)
    if not root:IsDescendantOf(workspace) then return false end
    local ok, parts = pcall(function() return root:GetConnectedParts(true) end)
    if not ok then return false end
    for _, p in ipairs(parts) do
        if not p:IsDescendantOf(char) then return true end
    end
    return false
end

-- body / head size snapshot (hammer shrink)
local SizeSnap = { parts = {}, values = {} }
local function SnapshotSizes(char, hum)
    table.clear(SizeSnap.parts)
    table.clear(SizeSnap.values)
    for _, p in ipairs(char:GetChildren()) do
        if p:IsA("BasePart") then SizeSnap.parts[p] = p.Size end
    end
    local head = char:FindFirstChild("Head")
    local mesh = head and head:FindFirstChildOfClass("SpecialMesh")
    if mesh then SizeSnap.mesh = { mesh, mesh.Scale } else SizeSnap.mesh = nil end
    for _, v in ipairs(hum:GetChildren()) do
        if v:IsA("NumberValue") and v.Name:find("Scale") then
            SizeSnap.values[v] = v.Value
        end
    end
end

local function RestoreSizes()
    for v, val in pairs(SizeSnap.values) do
        if v.Parent and v.Value ~= val then v.Value = val end
    end
    for p, size in pairs(SizeSnap.parts) do
        if p.Parent and (p.Size - size).Magnitude > 0.05 then p.Size = size end
    end
    if SizeSnap.mesh then
        local mesh, scale = SizeSnap.mesh[1], SizeSnap.mesh[2]
        if mesh.Parent and (mesh.Scale - scale).Magnitude > 0.01 then mesh.Scale = scale end
    end
end

-- appearance lock (laser / effects other players put on you)
local EffectClasses = {
    Highlight = true, Fire = true, Smoke = true, Sparkles = true, ParticleEmitter = true,
    Beam = true, Trail = true, SelectionBox = true, BoxHandleAdornment = true,
    SphereHandleAdornment = true, CylinderHandleAdornment = true, ConeHandleAdornment = true,
    LineHandleAdornment = true, SurfaceGui = true, BillboardGui = true, PointLight = true,
    SpotLight = true, SurfaceLight = true, Explosion = true,
}
local LookSnap = {}
local lookReadyAt = math.huge
local function SnapshotLook(char)
    table.clear(LookSnap)
    for _, p in ipairs(char:GetDescendants()) do
        if p:IsA("BasePart") then
            LookSnap[p] = { p.Color, p.Material, p.Transparency, p.Reflectance }
        end
    end
    lookReadyAt = tick()
end
local function RestoreLook()
    for p, v in pairs(LookSnap) do
        if p.Parent then
            if p.Color ~= v[1] then p.Color = v[1] end
            if p.Material ~= v[2] then p.Material = v[2] end
            if p.Transparency ~= v[3] then p.Transparency = v[3] end
            if p.Reflectance ~= v[4] then p.Reflectance = v[4] end
        end
    end
end

local lastSafeCFrame = nil
local phaseUntil = 0

------------------------------------------------------------
-- Players: spectate / ride / teleport / copy avatar
------------------------------------------------------------
local spectating, riding = nil, nil -- riding = { plr, mode }
local UpdateBars

local function ResetCamera()
    local _, _, hum = GetParts()
    if hum then workspace.CurrentCamera.CameraSubject = hum end
end

local StopFreecam

local function StopSpectate()
    if not spectating then return end
    spectating = nil
    if not S.Freecam then ResetCamera() end
    if UpdateBars then UpdateBars() end
end

local function Spectate(plr)
    if S.Freecam then
        SetToggle("Freecam", false)
        StopFreecam()
    end
    spectating = plr
    local hum = plr.Character and plr.Character:FindFirstChildOfClass("Humanoid")
    if hum then workspace.CurrentCamera.CameraSubject = hum end
    if UpdateBars then UpdateBars() end
end

local function StopRide()
    if not riding then return end
    riding = nil
    local _, root, hum = GetParts()
    if hum then
        hum.Sit = false
        hum.Jump = true
    end
    if root then
        root.CFrame = root.CFrame + Vector3.new(0, 3, 0)
        lastSafeCFrame = root.CFrame
    end
    if UpdateBars then UpdateBars() end
end

local function Ride(plr, mode)
    if not (plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")) then
        Notify("can't reach them right now")
        return
    end
    if Cx.flying then Cx.StopFly() end
    riding = { plr = plr, mode = mode }
    if UpdateBars then UpdateBars() end
end

local function TeleportTo(plr)
    local troot = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
    local _, root = GetParts()
    if not troot or not root then
        Notify("can't reach them right now")
        return
    end
    StopRide()
    root.CFrame = troot.CFrame * CFrame.new(0, 0, 3)
    root.AssemblyLinearVelocity = Vector3.zero
    lastSafeCFrame = root.CFrame
end

-- Copy avatar 1:1: takes a full copy of their character (body type, scale,
-- accessories, clothes, face, skin) and wears it over yours. Your own body is
-- hidden and the copy follows every move and animation you make.
-- Only you see it: other players' screens still show your real avatar.
local copiedTemplate = nil -- a stripped clone of their character
local RememberCopy         -- set by the wardrobe tab
local mirror = nil         -- { model, root, pairs, dh }
local LookClasses = { Accessory = true, Shirt = true, Pants = true, ShirtGraphic = true, BodyColors = true }

local function StripClone(model)
    for _, d in ipairs(model:GetDescendants()) do
        if d:IsA("LuaSourceContainer") or d:IsA("Sound") or d:IsA("ForceField")
            or d:IsA("BillboardGui") or d:IsA("ProximityPrompt") or d:IsA("ClickDetector")
            or MoverClasses[d.ClassName] or d:IsA("Tool") then
            d:Destroy()
        elseif d:IsA("BasePart") then
            d.Anchored = false
            d.CanCollide = false
            d.CanTouch = false
            d.CanQuery = false
            d.Massless = true
        end
    end
    local hum = model:FindFirstChildOfClass("Humanoid")
    if hum then
        hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
        hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
        local animator = hum:FindFirstChildOfClass("Animator")
        if animator then animator:Destroy() end
    end
end

local function SetMineHidden(char, hidden)
    local want = hidden and 1 or 0
    local body = Cx.Body(char)
    for _, list in ipairs({ body.parts, body.decals }) do
        for _, d in ipairs(list) do
            if d.LocalTransparencyModifier ~= want then d.LocalTransparencyModifier = want end
        end
    end
end

local function StopMirror()
    pcall(function() RunService:UnbindFromRenderStep("CherryMirror") end)
    if mirror then
        if mirror.model then mirror.model:Destroy() end
        mirror = nil
    end
    local char = Player.Character
    if char then SetMineHidden(char, false) end
end

local function RootHeight(model)
    local hum = model:FindFirstChildOfClass("Humanoid")
    local root = model:FindFirstChild("HumanoidRootPart")
    if not (hum and root) then return 0 end
    if hum.RigType == Enum.HumanoidRigType.R15 then
        return hum.HipHeight + root.Size.Y / 2
    end
    return 3 -- R6
end

-- how far the root sits above the soles of the feet, measured on the real parts
local FootNames = { "LeftFoot", "RightFoot", "Left Leg", "Right Leg" }
local function RootAboveFeet(model, root)
    local low
    for _, n in ipairs(FootNames) do
        local p = model:FindFirstChild(n)
        if p and p:IsA("BasePart") then
            local bottom = p.Position.Y - p.Size.Y / 2
            low = low and math.min(low, bottom) or bottom
        end
    end
    return low and (root.Position.Y - low) or nil
end

local function StartMirror()
    StopMirror()
    local char = Player.Character
    local myHum = char and char:FindFirstChildOfClass("Humanoid")
    local myRoot = char and char:FindFirstChild("HumanoidRootPart")
    if not (copiedTemplate and myHum and myRoot) then return false end
    local model = copiedTemplate:Clone()
    local root = model:FindFirstChild("HumanoidRootPart")
    local hum = model:FindFirstChildOfClass("Humanoid")
    if not (root and hum) then
        model:Destroy()
        return false
    end
    if hum.RigType ~= myHum.RigType then
        model:Destroy()
        return false
    end
    root.Anchored = true
    root.Transparency = 1
    model.Name = "CherryMirror"
    model.Parent = workspace

    -- pair your joints with theirs by name
    local pairsList = {}
    for _, m in ipairs(char:GetDescendants()) do
        if m:IsA("Motor6D") and m.Parent then
            local part = model:FindFirstChild(m.Parent.Name, true)
            local theirs = part and part:FindFirstChild(m.Name)
            if theirs and theirs:IsA("Motor6D") then
                table.insert(pairsList, { m, theirs })
            end
        end
    end
    mirror = {
        model = model,
        root = root,
        pairs = pairsList,
        dh = RootHeight(model) - RootHeight(char),
    }
    local measureAt = 0
    RunService:BindToRenderStep("CherryMirror", Enum.RenderPriority.Character.Value + 1, function(dt)
        local c = Player.Character
        local r = c and c:FindFirstChild("HumanoidRootPart")
        if not (mirror and r and mirror.model.Parent) then return end
        -- both bodies share the same pose, so lining up the feet keeps the outfit on the ground
        measureAt -= dt
        if measureAt <= 0 then
            measureAt = 0.25
            local theirs = RootAboveFeet(mirror.model, mirror.root)
            local mine = RootAboveFeet(c, r)
            if theirs and mine then
                local target = theirs - mine
                mirror.dh = (math.abs(target - mirror.dh) > 1) and target or (mirror.dh + (target - mirror.dh) * 0.5)
            end
        end
        mirror.root.CFrame = r.CFrame * CFrame.new(0, mirror.dh, 0)
        for _, pr in ipairs(mirror.pairs) do
            pr[2].Transform = pr[1].Transform
        end
        SetMineHidden(c, true)
    end)
    return true
end

-- fallback for when the rigs don't match (R6 vs R15): clothes + accessories only
local function ApplyLookOnly(tchar)
    local char = Player.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not (char and hum) then return end
    for _, d in ipairs(char:GetChildren()) do
        if LookClasses[d.ClassName] then d:Destroy() end
    end
    for _, d in ipairs(tchar:GetChildren()) do
        if LookClasses[d.ClassName] then
            local c = d:Clone()
            if c:IsA("Accessory") then
                pcall(function() hum:AddAccessory(c) end)
            else
                c.Parent = char
            end
        end
    end
end

local function ApplyLook()
    if not copiedTemplate then return end
    if not StartMirror() then ApplyLookOnly(copiedTemplate) end
end

local function CopyAvatar(plr)
    local tchar = plr.Character
    if not tchar then
        Notify("can't see their avatar right now")
        return
    end
    local was = tchar.Archivable
    tchar.Archivable = true
    local ok, clone = pcall(function() return tchar:Clone() end)
    tchar.Archivable = was
    if not ok or not clone then
        Notify("couldn't copy @" .. plr.Name)
        return
    end
    StripClone(clone)
    if copiedTemplate then copiedTemplate:Destroy() end
    copiedTemplate = clone
    ApplyLook()
    if RememberCopy then pcall(RememberCopy, plr) end
    Notify("wearing @" .. plr.Name)
end

local function ClearLook()
    StopMirror()
    if copiedTemplate then copiedTemplate:Destroy() end
    copiedTemplate = nil
    Notify("back to your own avatar")
end

-- Quick reset: respawn and land right where you were
local returnTo = nil
local function QuickReset()
    local char, root, hum = GetParts()
    if not char then return end
    returnTo = root.CFrame
    Cx.quickResetting = true
    StopRide()
    resetting = true
    -- hide the old body so you don't watch it fall apart while the game respawns you
    StopMirror()
    SetMineHidden(char, true)
    local hideUntil = os.clock() + 12 -- if the game never respawns you, don't keep doing this forever
    RunService:BindToRenderStep("CherryResetHide", Enum.RenderPriority.Camera.Value + 2, function()
        if not char.Parent or os.clock() > hideUntil then
            pcall(function() RunService:UnbindFromRenderStep("CherryResetHide") end)
            return
        end
        SetMineHidden(char, true)
    end)
    local conn
    conn = Player.CharacterAdded:Connect(function()
        conn:Disconnect()
        pcall(function() RunService:UnbindFromRenderStep("CherryResetHide") end)
    end)
    ApplyFallStates(hum, false)
    hum.Health = 0
    pcall(function() hum:ChangeState(Enum.HumanoidStateType.Dead) end)
    Notify("resetting")
end

------------------------------------------------------------
-- Free cam
------------------------------------------------------------
local fc = { pos = Vector3.zero, yaw = 0, pitch = 0, speed = 30, anchored = nil }
local FreecamKeys = {
    Enum.KeyCode.W, Enum.KeyCode.A, Enum.KeyCode.S, Enum.KeyCode.D,
    Enum.KeyCode.Q, Enum.KeyCode.E, Enum.KeyCode.Space,
    Enum.KeyCode.Up, Enum.KeyCode.Down, Enum.KeyCode.Left, Enum.KeyCode.Right,
}

local function FreecamStep(dt)
    local cam = workspace.CurrentCamera
    if cam.CameraType ~= Enum.CameraType.Scriptable then
        cam.CameraType = Enum.CameraType.Scriptable
    end
    if UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then
        UIS.MouseBehavior = Enum.MouseBehavior.LockCurrentPosition
        local d = UIS:GetMouseDelta()
        fc.yaw -= d.X * 0.0045
        fc.pitch = math.clamp(fc.pitch - d.Y * 0.0045, -1.45, 1.45)
    else
        UIS.MouseBehavior = Enum.MouseBehavior.Default
    end
    local rot = CFrame.Angles(0, fc.yaw, 0) * CFrame.Angles(fc.pitch, 0, 0)
    if not UIS:GetFocusedTextBox() then
        local m = Vector3.zero
        if UIS:IsKeyDown(Enum.KeyCode.W) then m += Vector3.new(0, 0, -1) end
        if UIS:IsKeyDown(Enum.KeyCode.S) then m += Vector3.new(0, 0, 1) end
        if UIS:IsKeyDown(Enum.KeyCode.A) then m += Vector3.new(-1, 0, 0) end
        if UIS:IsKeyDown(Enum.KeyCode.D) then m += Vector3.new(1, 0, 0) end
        if UIS:IsKeyDown(Enum.KeyCode.E) then m += Vector3.new(0, 1, 0) end
        if UIS:IsKeyDown(Enum.KeyCode.Q) then m += Vector3.new(0, -1, 0) end
        if m.Magnitude > 0 then
            local boost = UIS:IsKeyDown(Enum.KeyCode.LeftShift) and 3 or 1
            fc.pos += rot:VectorToWorldSpace(m.Unit) * fc.speed * boost * dt
        end
    end
    cam.CFrame = CFrame.new(fc.pos) * rot
end

local function StartFreecam()
    StopSpectate()
    local cam = workspace.CurrentCamera
    local look = cam.CFrame.LookVector
    fc.pos = cam.CFrame.Position
    fc.yaw = math.atan2(-look.X, -look.Z)
    fc.pitch = math.asin(math.clamp(look.Y, -1, 1))
    cam.CameraType = Enum.CameraType.Scriptable
    -- freeze your body so WASD only moves the camera
    local _, root = GetParts()
    if root and not root.Anchored then
        root.Anchored = true
        fc.anchored = root
    end
    pcall(function()
        CAS:BindActionAtPriority("CherryFreecamSink", function()
            return Enum.ContextActionResult.Sink
        end, false, Enum.ContextActionPriority.High.Value + 100, table.unpack(FreecamKeys))
    end)
    pcall(function() RunService:UnbindFromRenderStep("CherryFreecam") end)
    RunService:BindToRenderStep("CherryFreecam", Enum.RenderPriority.Last.Value, FreecamStep)
    Notify("free cam on")
end

StopFreecam = function()
    pcall(function() RunService:UnbindFromRenderStep("CherryFreecam") end)
    pcall(function() CAS:UnbindAction("CherryFreecamSink") end)
    UIS.MouseBehavior = Enum.MouseBehavior.Default
    if fc.anchored and fc.anchored.Parent then fc.anchored.Anchored = false end
    fc.anchored = nil
    workspace.CurrentCamera.CameraType = Enum.CameraType.Custom
    ResetCamera()
end

Bind(UIS.InputChanged, function(input)
    if S.Freecam and input.UserInputType == Enum.UserInputType.MouseWheel then
        fc.speed = math.clamp(fc.speed * (1.15 ^ input.Position.Z), 4, 400)
    end
end)

------------------------------------------------------------
-- Fly, walk speed, jump power, void protection
------------------------------------------------------------
do
    -- Roblox's own controls give WASD and the mobile thumbstick in one vector
    local Controls
    task.spawn(function()
        pcall(function()
            local module = Player:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule", 10)
            Controls = require(module):GetControls()
        end)
    end)

    local function MoveInput()
        local mv = Vector3.zero
        if Controls then
            local ok, v = pcall(function() return Controls:GetMoveVector() end)
            if ok and v then mv = v end
        end
        local typing = UIS:GetFocusedTextBox() ~= nil
        if mv.Magnitude == 0 and not typing then
            if UIS:IsKeyDown(Enum.KeyCode.W) then mv += Vector3.new(0, 0, -1) end
            if UIS:IsKeyDown(Enum.KeyCode.S) then mv += Vector3.new(0, 0, 1) end
            if UIS:IsKeyDown(Enum.KeyCode.A) then mv += Vector3.new(-1, 0, 0) end
            if UIS:IsKeyDown(Enum.KeyCode.D) then mv += Vector3.new(1, 0, 0) end
        end
        local up = 0
        if not typing then
            if UIS:IsKeyDown(Enum.KeyCode.Space) then up += 1 end
            if UIS:IsKeyDown(Enum.KeyCode.LeftControl) or UIS:IsKeyDown(Enum.KeyCode.LeftShift) then up -= 1 end
        end
        return mv, up
    end

    function Cx.StopFly()
        pcall(function() RunService:UnbindFromRenderStep("CherryFly") end)
        if Cx.flying then
            Cx.flying = false
            local _, root, hum = GetParts()
            if hum then hum.PlatformStand = false end
            if root then
                root.AssemblyLinearVelocity = Vector3.zero
                lastSafeCFrame = root.CFrame
            end
        end
        SetToggle("Fly", false)
    end

    -- moves the body straight through its CFrame every frame: no BodyVelocity,
    -- so nothing the game or the shield does to movers can stop it
    function Cx.StartFly()
        local char, root = GetParts()
        if not (char and root) then
            Notify("no character to fly with")
            return false
        end
        if S.Freecam then
            SetToggle("Freecam", false)
            StopFreecam()
        end
        StopRide()
        pcall(function() RunService:UnbindFromRenderStep("CherryFly") end)
        Cx.flying = true
        S.Fly = true
        local speed = 0
        -- the spot you hover at is kept here, not read back from your body each frame,
        -- so gravity between frames can't pull you down: you stay exactly in the air
        Cx.flyHold = root.Position
        RunService:BindToRenderStep("CherryFly", Enum.RenderPriority.Camera.Value - 1, function(dt)
            local c, r, h = GetParts()
            if not (c and r and h) then
                Cx.StopFly()
                return
            end
            local cam = workspace.CurrentCamera.CFrame
            local mv, up = MoveInput()
            local dir = cam.RightVector * mv.X + cam.LookVector * -mv.Z + Vector3.yAxis * up
            -- something else moved you far (teleport, respawn): hover from the new spot
            if not Cx.flyHold or (r.Position - Cx.flyHold).Magnitude > 12 then Cx.flyHold = r.Position end
            local pos = Cx.flyHold
            if dir.Magnitude > 0 then
                speed = math.min(speed + Cx.flySpeed * 4 * dt, Cx.flySpeed)
                pos += dir.Unit * speed * dt
            else
                speed = 0
            end
            local flat = Vector3.new(cam.LookVector.X, 0, cam.LookVector.Z)
            if flat.Magnitude < 0.01 then flat = Vector3.new(r.CFrame.LookVector.X, 0, r.CFrame.LookVector.Z) end
            if flat.Magnitude < 0.01 then flat = Vector3.new(0, 0, -1) end
            Cx.flyHold = pos
            r.CFrame = CFrame.lookAt(pos, pos + flat.Unit)
            r.AssemblyLinearVelocity = Vector3.zero
            r.AssemblyAngularVelocity = Vector3.zero
            h.PlatformStand = true
        end)
        Notify("fly on")
        return true
    end
end

Bind(RunService.Heartbeat, function()
    if not (Cx.flying and Cx.flyHold) then return end
    local _, r = GetParts()
    if r then
        r.AssemblyLinearVelocity = Vector3.zero
        r.CFrame = CFrame.new(Cx.flyHold) * (r.CFrame - r.CFrame.Position)
    end
end)

function Cx.ApplyMove(hum)
    if Cx.walk then hum.WalkSpeed = Cx.walk end
    if Cx.jump then
        hum.UseJumpPower = true
        hum.JumpPower = Cx.jump
    end
end

-- part of the shield: the void can't delete you
function Cx.SetVoidSafe(on)
    pcall(function()
        -- not "never": pieces would fall forever and the physics would never rest.
        -- The shield brings you back long before this depth.
        workspace.FallenPartsDestroyHeight = on and -50000 or Cx.defaultFallY
    end)
end

-- part of the shield: your health snaps back to full whenever it drops
function Cx.ApplyGod(hum)
    if Cx.godConn then
        Cx.godConn:Disconnect()
        Cx.godConn = nil
    end
    if not (hum and S.Shield) then return end
    pcall(function() hum.Health = hum.MaxHealth end)
    Cx.godConn = hum.HealthChanged:Connect(function(h)
        if S.Shield and not resetting and h < hum.MaxHealth then
            pcall(function() hum.Health = hum.MaxHealth end)
        end
    end)
end

-- your own walk / run / idle / jump animations. Some games give these Action
-- priority, and the shield used to stop them, leaving you frozen while walking.
Cx.MoveAnimWords = { "walk", "run", "idle", "jump", "fall", "climb", "swim", "sit", "tool", "land", "sprint", "crouch", "move" }
function Cx.IsOwnMoveAnim(track, char)
    local anim = track.Animation
    if anim and anim:IsDescendantOf(char) then return true end -- from your Animate script
    local n = string.lower(track.Name .. " " .. (anim and anim.Name or ""))
    for _, w in ipairs(Cx.MoveAnimWords) do
        if n:find(w, 1, true) then return true end
    end
    return false
end
-- while the shield is up: full health, other people's animations on you stopped,
-- and if you drop below the map you're put back where you last stood
Bind(RunService.Heartbeat, Cx.Timed(function()
    if not S.Shield or resetting then return end
    local char, root, hum = GetParts()
    if not (root and hum) then return end
    if hum.Health < hum.MaxHealth then pcall(function() hum.Health = hum.MaxHealth end) end
    -- fall damage: most games measure how fast you hit the ground, so a hard fall
    -- gets slowed right before landing
    local v = root.AssemblyLinearVelocity
    if v.Y < -45 and not Cx.flying then
        Cx.fallRay = Cx.fallRay or RaycastParams.new()
        Cx.fallRay.FilterType = Enum.RaycastFilterType.Exclude
        Cx.fallRay.FilterDescendantsInstances = { char }
        local reach = math.clamp(-v.Y * 0.12, 6, 30)
        if workspace:Raycast(root.Position, Vector3.new(0, -(reach + hum.HipHeight + 3), 0), Cx.fallRay) then
            root.AssemblyLinearVelocity = Vector3.new(v.X, -12, v.Z)
        end
    end
    local floor = (Cx.defaultFallY == Cx.defaultFallY and Cx.defaultFallY) or -500
    if root.Position.Y < floor + 25 then
        root.AssemblyLinearVelocity = Vector3.zero
        root.CFrame = lastSafeCFrame or CFrame.new(0, 50, 0)
    end
    -- water: games like this one kill you from the server when you land in it, and
    -- that can't be blocked, so the shield pulls you out the moment you touch it
    local st = hum:GetState()
    if (st == Enum.HumanoidStateType.Swimming or hum.FloorMaterial == Enum.Material.Water) and lastSafeCFrame then
        root.AssemblyLinearVelocity = Vector3.zero
        root.CFrame = lastSafeCFrame + Vector3.new(0, 2, 0)
        if tick() - (Cx.waterNote or 0) > 3 then
            Cx.waterNote = tick()
            Notify("pulled out of water")
        end
    end
    -- a kill the server forces anyway: health stays at 0 even though we heal.
    -- Don't leave you frozen standing there; let the death happen so you respawn
    if hum.Health <= 0 then
        Cx.zeroSince = Cx.zeroSince or tick()
        if tick() - Cx.zeroSince > 0.6 then
            Cx.zeroSince = nil
            pcall(function()
                hum:SetStateEnabled(Enum.HumanoidStateType.Dead, true)
                hum:ChangeState(Enum.HumanoidStateType.Dead)
            end)
            return
        end
    else
        Cx.zeroSince = nil
    end
    -- forced poses (someone else's tool or script playing an animation on you):
    -- action-priority tracks that aren't your emote, while you hold no tool
    if os.clock() >= (Cx.poseAt or 0) and not char:FindFirstChildOfClass("Tool") then
        Cx.poseAt = os.clock() + 0.1
        local animator = hum:FindFirstChildOfClass("Animator")
        if animator and not (Cx.IsSitting and Cx.IsSitting(char, root, hum)) then
            -- anything that plays while you're walking, running, jumping or falling is
            -- your own movement animation: it's remembered and never stopped
            Cx.ownAnims = Cx.ownAnims or {}
            local st = hum:GetState()
            local moving = hum.MoveDirection.Magnitude > 0.05
                or st == Enum.HumanoidStateType.Running or st == Enum.HumanoidStateType.Jumping
                or st == Enum.HumanoidStateType.Freefall or st == Enum.HumanoidStateType.Climbing
                or st == Enum.HumanoidStateType.Landed
            for _, t in ipairs(animator:GetPlayingAnimationTracks()) do
                local id = t.Animation and t.Animation.AnimationId or t.Name
                if t ~= Cx.emoteTrack and not Cx.ownAnims[id]
                    and t.Priority.Value >= Enum.AnimationPriority.Action.Value
                    and not Cx.IsOwnMoveAnim(t, char) then
                    if moving then
                        Cx.ownAnims[id] = true
                    else
                        pcall(function() t:Stop(0.1) end)
                    end
                end
            end
        end
    end
end))

-- emote speed keys (rebind them on the EMOTES tab; saved to emotekeys.json)
Cx.EmoteDefaults = {
    { speed = -1, key = "Q" },  -- REVERSE: plays the emote backwards
    { speed = 0.3, key = "E" }, -- SLOW-MO
    { speed = 1, key = "R" },   -- NORMAL
    { speed = 2, key = "F" },   -- FAST
    { speed = 7, key = "Y" },   -- HYPER
}
Cx.EmoteBinds = {}
for i, d in ipairs(Cx.EmoteDefaults) do Cx.EmoteBinds[i] = { speed = d.speed, key = d.key } end
-- the mode's name comes from its speed, so editing the speed renames it
function Cx.ModeName(sp)
    if sp <= -1.5 then return "FAST REVERSE" end
    if sp < 0 then return "REVERSE" end
    if sp < 1 then return "SLOW-MO" end
    if sp == 1 then return "NORMAL" end
    if sp <= 3 then return "FAST" end
    return "HYPER"
end
function Cx.ModeShort(sp)
    local n = Cx.ModeName(sp)
    return ({ ["FAST REVERSE"] = "F-REV", REVERSE = "REV", ["SLOW-MO"] = "SLOW", NORMAL = "NORM" })[n] or n
end
do
    local function ValidKey(k)
        return type(k) == "string" and pcall(function() return Enum.KeyCode[k] end)
    end
    local saved = ReadJSON("emotemodes.json", nil)
    if type(saved) == "table" and type(saved[1]) == "table" then
        -- new format: a list of { speed, key }
        for i, b in ipairs(Cx.EmoteBinds) do
            local s = saved[i]
            if s then
                if type(s.speed) == "number" then b.speed = s.speed end
                b.key = ValidKey(s.key) and s.key or nil
            end
        end
    elseif type(saved) == "table" then
        -- old format: speed -> key
        for _, b in ipairs(Cx.EmoteBinds) do
            local k = saved[tostring(b.speed)]
            if k == false then b.key = nil elseif ValidKey(k) then b.key = k end
        end
    end
end
function Cx.SaveEmoteBinds()
    local out = {}
    for i, b in ipairs(Cx.EmoteBinds) do out[i] = { speed = b.speed, key = b.key or false } end
    WriteJSON("emotemodes.json", out)
end
-- "One" -> "1", "LeftShift" -> "LSHIFT" and so on, for buttons
Cx.KeyNames = {
    One = "1", Two = "2", Three = "3", Four = "4", Five = "5", Six = "6", Seven = "7",
    Eight = "8", Nine = "9", Zero = "0", LeftShift = "LSHIFT", RightShift = "RSHIFT",
    LeftControl = "LCTRL", RightControl = "RCTRL", LeftAlt = "LALT", RightAlt = "RALT",
    Minus = "-", Equals = "=", LeftBracket = "[", RightBracket = "]", Semicolon = ";",
    Quote = "'", Comma = ",", Period = ".", Slash = "/", BackSlash = "\\", Backquote = "`",
    Space = "SPACE", Tab = "TAB", CapsLock = "CAPS", Return = "ENTER",
    KeypadOne = "NUM1", KeypadTwo = "NUM2", KeypadThree = "NUM3", KeypadFour = "NUM4",
    KeypadFive = "NUM5", KeypadSix = "NUM6", KeypadSeven = "NUM7", KeypadEight = "NUM8",
    KeypadNine = "NUM9", KeypadZero = "NUM0",
}
function Cx.KeyLabel(name)
    if not name then return "-" end
    return Cx.KeyNames[name] or string.upper(name)
end
function Cx.SpeedLabel(sp)
    local s = string.format("%g", sp)
    return s .. "X"
end
function Cx.SetEmoteSpeed(sp)
    Cx.emoteSpeed = sp
    if Cx.emoteTrack then pcall(function() Cx.emoteTrack:AdjustSpeed(sp) end) end
    Notify(Cx.ModeName(sp) .. "  ·  " .. Cx.SpeedLabel(sp))
end
Cx.emoteSpeed = 1
Bind(UIS.InputBegan, function(input, processed)
    if Cx.capturing or processed or S.Freecam or UIS:GetFocusedTextBox() then return end
    if not Cx.emoteTrack or input.UserInputType ~= Enum.UserInputType.Keyboard then return end
    for _, b in ipairs(Cx.EmoteBinds) do
        if b.key and input.KeyCode.Name == b.key then
            Cx.SetEmoteSpeed(b.speed)
            return
        end
    end
end)

------------------------------------------------------------
-- Emotes
------------------------------------------------------------
local EmoteList = ReadJSON("emotes.json", {})
if #EmoteList == 0 then -- first run on a new PC: get the emote list from our GitHub repo
    pcall(function()
        EmoteList = HttpService:JSONDecode(game:HttpGet(Cx.repo .. "emotes.json"))
        WriteJSON("emotes.json", EmoteList)
    end)
end
local Favs = ReadJSON("favorites.json", {})
local AnimCache = ReadJSON("animcache.json", {})
local cacheDirty = false

local function SaveCacheSoon()
    if cacheDirty then return end
    cacheDirty = true
    task.delay(3, function()
        cacheDirty = false
        WriteJSON("animcache.json", AnimCache)
    end)
end

local function ResolveAnim(assetId)
    local key = tostring(assetId)
    if AnimCache[key] then return AnimCache[key] end
    local ok, objs = pcall(function() return game:GetObjects("rbxassetid://" .. key) end)
    if not ok or not objs or not objs[1] then return nil end
    local id
    for _, o in ipairs(objs) do
        if o:IsA("Animation") then id = id or o.AnimationId end
        for _, d in ipairs(o:GetDescendants()) do
            if d:IsA("Animation") then id = id or d.AnimationId end
        end
        pcall(function() o:Destroy() end)
    end
    if id then
        AnimCache[key] = id
        SaveCacheSoon()
    end
    return id
end

local currentTrack = nil
local function StopEmote()
    local track = currentTrack
    currentTrack = nil -- clear first so the auto-restart knows this stop was on purpose
    Cx.emoteTrack = nil
    if track then
        pcall(function() track:Stop(0.2) end)
    end
end

local function PlayOnMe(animId)
    local _, _, hum = GetParts()
    if not hum or not animId then return false end
    local animator = hum:FindFirstChildOfClass("Animator") or New("Animator", { Parent = hum })
    StopEmote()
    local anim = Instance.new("Animation")
    anim.AnimationId = animId
    local ok, track = pcall(function() return animator:LoadAnimation(anim) end)
    if ok and track then
        -- top priority + looped so it keeps going while you walk or jump
        track.Priority = Enum.AnimationPriority.Action4
        track.Looped = true
        track:Play(0.2)
        currentTrack = track
        Cx.emoteTrack = track
        if Cx.emoteSpeed ~= 1 then pcall(function() track:AdjustSpeed(Cx.emoteSpeed) end) end
        -- if the game's animation script stops it when you move, start it again
        track.Stopped:Connect(function()
            if currentTrack == track and hum.Parent and hum.Health > 0 then
                task.defer(function()
                    if currentTrack == track then pcall(function() track:Play(0.1, 1, Cx.emoteSpeed) end) end
                end)
            end
        end)
        return true
    end
    return false
end

------------------------------------------------------------
-- Character setup
------------------------------------------------------------
local CharConnections = {}

local function SetupCharacter(char)
    for _, c in ipairs(CharConnections) do c:Disconnect() end
    table.clear(CharConnections)
    lastSafeCFrame = nil
    currentTrack = nil
    Cx.emoteTrack = nil

    lookReadyAt = math.huge
    table.clear(JointSnap) -- the old body's joints; the new body's are read a second later
    table.insert(CharConnections, char.DescendantAdded:Connect(function(obj)
        if not S.Shield then return end
        -- effects added after you've loaded come from someone else's tool (laser etc.)
        local foreignEffect = EffectClasses[obj.ClassName] and tick() > lookReadyAt
            and not obj:FindFirstAncestorOfClass("Tool")
        local foreignMover = MoverClasses[obj.ClassName] and not obj:GetAttribute("CherryOwn")
        if foreignMover or foreignEffect then
            task.defer(function()
                if obj.Parent then obj:Destroy() end
            end)
        end
    end))

    local hum = char:WaitForChild("Humanoid", 10)
    local root = char:WaitForChild("HumanoidRootPart", 10)
    if not hum or not root then return end
    resetting = false
    ApplyFallStates(hum, S.Shield)

    -- fly ends with the old body; walk speed / jump power you set stay locked in
    if Cx.flying or S.Fly then Cx.StopFly() end
    Cx.ApplyMove(hum)
    Cx.SetVoidSafe(S.Shield)
    Cx.ApplyGod(hum)
    table.insert(CharConnections, hum:GetPropertyChangedSignal("WalkSpeed"):Connect(function()
        if Cx.walk and hum.WalkSpeed ~= Cx.walk then hum.WalkSpeed = Cx.walk end
    end))
    table.insert(CharConnections, hum:GetPropertyChangedSignal("JumpPower"):Connect(function()
        if Cx.jump and hum.JumpPower ~= Cx.jump then hum.JumpPower = Cx.jump end
    end))
    task.delay(1, function()
        if char.Parent then
            SnapshotSizes(char, hum)
            SnapshotJoints(char)
            SnapshotLook(char)
        end
    end)

    -- shield: top your health back up and rebuild broken joints right away
    table.insert(CharConnections, hum.HealthChanged:Connect(function(h)
        if S.Shield and not resetting and h < hum.MaxHealth then
            hum.Health = hum.MaxHealth
        end
    end))
    table.insert(CharConnections, char.DescendantRemoving:Connect(function(obj)
        if S.Shield and not resetting and obj:IsA("Motor6D") then
            task.defer(function()
                if char.Parent then RepairJoints(char) end
            end)
        end
    end))

    table.insert(CharConnections, hum.Died:Connect(function()
        if root.Parent and not returnTo then returnTo = root.CFrame end
        if S.HitLog then print("[cherry] you died") end
    end))

    -- hit log
    local function Log(...)
        if S.HitLog then print("[cherry]", ...) end
    end
    table.insert(CharConnections, char.DescendantAdded:Connect(function(obj)
        Log("added", obj.ClassName, obj.Name, "in", obj.Parent and obj.Parent.Name)
    end))
    table.insert(CharConnections, hum.StateChanged:Connect(function(_, new)
        Log("state", new.Name)
    end))
    table.insert(CharConnections, hum.HealthChanged:Connect(function(h)
        Log("health", math.floor(h))
    end))
    table.insert(CharConnections, root:GetPropertyChangedSignal("Anchored"):Connect(function()
        if root ~= fc.anchored then Log("anchored =", root.Anchored) end
    end))

    -- come back where you reset, died or changed avatar
    -- a saved checkpoint wins after a real death; quick reset still lands where you were
    local back = returnTo
    if Cx.checkpoint and not Cx.quickResetting then back = Cx.checkpoint end
    returnTo = nil
    local wasQuick = Cx.quickResetting
    Cx.quickResetting = false
    -- died in the void or far below the map: come back where you last stood instead
    local floorY = (Cx.defaultFallY == Cx.defaultFallY and Cx.defaultFallY) or -500
    if back and back.Position.Y <= floorY + 50 then back = Cx.lastStood end
    -- after a real death (not a quick reset or a checkpoint) come back on the last
    -- dry ground you stood on, not inside the water or kill zone that got you
    if back and not wasQuick and back ~= Cx.checkpoint and Cx.lastStood then back = Cx.lastStood end
    -- respawn-where-you-died switched off: only a checkpoint or a quick reset moves you
    if back and not S.RespawnHere and not wasQuick and back ~= Cx.checkpoint then back = nil end
    -- never put you back into water or onto a kill part
    if back then
        local rp = RaycastParams.new()
        rp.FilterType = Enum.RaycastFilterType.Exclude
        rp.FilterDescendantsInstances = { char }
        rp.IgnoreWater = false
        local hit = workspace:Raycast(back.Position + Vector3.new(0, 2, 0), Vector3.new(0, -14, 0), rp)
        if hit and (hit.Material == Enum.Material.Water or Cx.IsDamagePart(hit.Instance)) then
            back = nil
            Notify("unsafe spot · normal spawn")
        end
    end
    Cx.lastStood = nil
    -- spawn trap guard: if you die again within 25 seconds of being put back on the
    -- same spot, the spot is what's killing you, so this time you get the normal spawn
    if back and not wasQuick then
        local lr = Cx.lastReturn
        if lr and tick() - lr.t < 25 and (lr.pos - back.Position).Magnitude < 40 then
            back = nil
            Notify("spawn trap · normal spawn")
        end
    end
    Cx.lastReturn = back and { t = tick(), pos = back.Position } or nil
    if back then
        local target = back + Vector3.new(0, 3, 0)
        root.CFrame = target
        root.AssemblyLinearVelocity = Vector3.zero
        workspace.CurrentCamera.CFrame = target * CFrame.new(0, 2, 10)
        lastSafeCFrame = target
        -- for the next 3 seconds, if the game throws you to spawn (a big jump in one
        -- step), put you straight back. Walking away yourself isn't a big jump, so it's left alone.
        task.spawn(function()
            local last = root.Position
            local untilT = tick() + 3
            while tick() < untilT and root.Parent and char.Parent do
                task.wait(0.05)
                local now = root.Position
                if (now - last).Magnitude > 25 and (now - target.Position).Magnitude > 25 then
                    root.CFrame = target
                    root.AssemblyLinearVelocity = Vector3.zero
                    now = root.Position
                end
                last = now
            end
        end)
    end

    if copiedTemplate then
        -- put the outfit back on as soon as the body is built (no flash of your real avatar)
        SetMineHidden(char, true)
        task.delay(0.2, function()
            if char.Parent and copiedTemplate then ApplyLook() end
        end)
    end

    if S.Freecam then
        fc.anchored = nil
        root.Anchored = true
        fc.anchored = root
    elseif not spectating then
        workspace.CurrentCamera.CameraSubject = hum
    end
end

Bind(Player.CharacterRemoving, function(char)
    local hum = char:FindFirstChildOfClass("Humanoid")
    local root = char:FindFirstChild("HumanoidRootPart")
    -- any way the old body goes (death, a kill the game does on the server, avatar change)
    if root and not returnTo then returnTo = root.CFrame end
    Cx.lastStood = lastSafeCFrame -- SetupCharacter clears lastSafeCFrame, so keep a copy
end)
Bind(Player.CharacterAdded, SetupCharacter)
if Player.Character then task.spawn(SetupCharacter, Player.Character) end

-- anti-afk: Roblox fires Idled before the 20-minute kick; a fake click resets it
pcall(function()
    local VirtualUser = game:GetService("VirtualUser")
    Bind(Player.Idled, function()
        if S.AntiAfk then
            VirtualUser:CaptureController()
            VirtualUser:ClickButton2(Vector2.new())
        end
    end)
end)

-- hit log: also print what the game's server tells your client (fish / bomb events)
local spyOn = false
local function SpyArgs(...)
    local out = {}
    for i, v in ipairs({ ... }) do
        if i > 4 then break end
        local t = typeof(v)
        if t == "Instance" then
            table.insert(out, v.ClassName .. ":" .. v.Name)
        else
            table.insert(out, t .. ":" .. tostring(v):sub(1, 40))
        end
    end
    return table.concat(out, ", ")
end
local function StartRemoteSpy()
    if spyOn then return end
    spyOn = true
    local function Hook(r)
        if r:IsA("RemoteEvent") then
            Bind(r.OnClientEvent, function(...)
                if S.HitLog then print("[cherry] remote", r:GetFullName(), "<-", SpyArgs(...)) end
            end)
        end
    end
    for _, r in ipairs(game:GetDescendants()) do pcall(Hook, r) end
    Bind(game.DescendantAdded, function(r) pcall(Hook, r) end)
end

------------------------------------------------------------
-- PLAYER page
------------------------------------------------------------
-- HOME: who you are and where you are, the first thing cherry shows
do
    local page = ScrollPage("home")
    local Market = game:GetService("MarketplaceService")
    local Stats = game:GetService("Stats")

    -- profile card: headshot, display name, @username
    local card = New("Frame", {
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 112),
        LayoutOrder = page.Next(),
        Parent = page.Frame,
    })
    DepthShape(card)
    Shape(card, C.Hot)
    local head = New("ImageLabel", {
        BackgroundColor3 = C.White, BorderSizePixel = 0,
        Size = UDim2.fromOffset(84, 84), Position = UDim2.fromOffset(22, 14),
        ZIndex = 2, Parent = card,
    }, { New("UIStroke", { Color = C.Ink, Thickness = 2 }) })
    task.spawn(function()
        local ok, img = pcall(function()
            return Players:GetUserThumbnailAsync(Player.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size150x150)
        end)
        if ok and img then head.Image = img end
    end)
    local hello = Label({
        Text = "HI, " .. string.upper(Player.DisplayName) .. "!",
        TextColor3 = C.White, TextSize = 30,
        TextTruncate = Enum.TextTruncate.AtEnd,
        Size = UDim2.new(1, -140, 0, 34), Position = UDim2.fromOffset(122, 18),
        ZIndex = 2, Parent = card,
    }, F.Display)
    hello.TextStrokeColor3 = C.Ink
    hello.TextStrokeTransparency = 0.4
    Label({
        Text = "@" .. Player.Name,
        TextColor3 = C.White, TextSize = 14,
        TextTruncate = Enum.TextTruncate.AtEnd,
        Size = UDim2.new(1, -140, 0, 18), Position = UDim2.fromOffset(122, 56),
        ZIndex = 2, Parent = card,
    }, F.Bold)
    Label({
        Text = "TOKIMEKI LOADER " .. "V" .. Cx.version,
        TextColor3 = C.Ink, TextSize = 13,
        Size = UDim2.new(1, -140, 0, 16), Position = UDim2.fromOffset(122, 80),
        ZIndex = 2, Parent = card,
    }, F.Bold)

    -- one info line: name on top, value underneath (value can change later)
    local function Info(name, value)
        local row = New("Frame", {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 52),
            LayoutOrder = page.Next(),
            Parent = page.Frame,
        })
        DepthShape(row)
        Shape(row, C.Ink2)
        local _, d = RowText(row, name, value, 0)
        d.TextColor3 = C.Ink
        return d
    end

    local joined = os.date("%B %d, %Y", os.time() - Player.AccountAge * 86400)
    local years = Player.AccountAge / 365

    Section(page, "you")
    Info("display name", Player.DisplayName)
    Info("username", "@" .. Player.Name)
    Info("user id", tostring(Player.UserId))
    Info("joined roblox", string.format("%s · %d days (%.1f years)", joined, Player.AccountAge, years))
    Info("membership", Player.MembershipType == Enum.MembershipType.Premium and "premium" or "none")
    local country = Info("country", "checking...")
    task.spawn(function()
        local ok, c = pcall(function()
            return game:GetService("LocalizationService"):GetCountryRegionForPlayerAsync(Player)
        end)
        country.Text = ok and c or "unknown"
    end)

    Section(page, "this game")
    local gameName = Info("game", "loading...")
    task.spawn(function()
        local ok, info = pcall(function() return Market:GetProductInfo(game.PlaceId) end)
        gameName.Text = (ok and info and info.Name) or "unknown"
    end)
    Info("place id", tostring(game.PlaceId))
    local players = Info("players in server", "")
    Info("server id", (game.JobId ~= "" and game.JobId) or "studio / private")
    local played = Info("time in server", "")

    Section(page, "your connection")
    local ping = Info("ping", "")
    local fps = Info("fps", "")
    local load = Info("script load", "")
    local exec = "unknown"
    pcall(function()
        if identifyexecutor then
            local n, v = identifyexecutor()
            exec = tostring(n) .. (v and (" " .. tostring(v)) or "")
        end
    end)
    Info("executor", exec)

    -- live values, once a second while the tab is open
    local frames, started = 0, tick()
    Bind(RunService.RenderStepped, function() frames += 1 end)
    task.spawn(function()
        while Alive do
            local n = #Players:GetPlayers()
            players.Text = n .. " / " .. Players.MaxPlayers
            local t = math.floor(workspace.DistributedGameTime)
            played.Text = string.format("%d:%02d:%02d", t // 3600, (t % 3600) // 60, t % 60)
            local ms = nil
            pcall(function() ms = math.floor(Player:GetNetworkPing() * 1000 + 0.5) end)
            if not ms then
                pcall(function() ms = math.floor(Stats.Network.ServerStatsItem["Data Ping"]:GetValue() + 0.5) end)
            end
            ping.Text = ms and (ms .. " ms") or "unknown"
            local now = tick()
            fps.Text = tostring(math.floor(frames / math.max(now - started, 0.001) + 0.5))
            local cost = Cx.spent / math.max(frames, 1) * 1000
            load.Text = string.format("%.2f ms per frame  ·  %s", cost,
                cost < 1 and "light" or cost < 4 and "medium" or "heavy")
            Cx.spent = 0
            frames, started = 0, now
            task.wait(1)
        end
    end)
end

task.wait() -- a breath between pages: building them all in one frame made the game hitch
local PlayerPage = ScrollPage("protect")
-- character and misc pages live in Pages (no new locals: the main chunk is at its limit)
ScrollPage("character")
ScrollPage("misc")

Section(PlayerPage, "protection")
ToggleRow(PlayerPage, "shield", "blocks kill parts, void & ragdoll", "Shield", function(on)
    local _, _, hum = GetParts()
    if hum then ApplyFallStates(hum, on) end
    Cx.SetVoidSafe(on)
    Cx.ApplyGod(hum)
    if on then
        task.spawn(ScanThreats)
        Notify("shield on")
    else
        RestoreThreats()
    end
end)
ToggleRow(PlayerPage, "anti-fling", "no one can push or spin you", "AntiFling", function(on)
    if not on then RestoreCollisions() end
end)
ToggleRow(PlayerPage, "anti-afk", "never kicked for idling", "AntiAfk")
ButtonRow(PlayerPage, "unstick", "frees you when you're stuck", "FREE ME", function()
    local char, root, hum = GetParts()
    if not char then return end
    StopRide()
    -- stand up first so the chair stays where it is
    if hum.SeatPart then
        hum.Sit = false
        hum.Jump = true
        task.wait(0.1)
    end
    local n = BreakForeignJoints(false)
    for _, p in ipairs(char:GetDescendants()) do
        if p:IsA("BasePart") and p.Anchored and p ~= fc.anchored then p.Anchored = false end
    end
    hum:ChangeState(Enum.HumanoidStateType.GettingUp)
    RestoreSizes()
    -- only move if nothing else would be dragged along
    if JoinedToWorld(root, char) then
        Notify("still stuck · try reset")
        return
    end
    phaseUntil = tick() + 0.8
    root.AssemblyLinearVelocity = Vector3.zero
    root.CFrame = root.CFrame + Vector3.new(0, 4, 0)
    lastSafeCFrame = root.CFrame
    Notify(n > 0 and ("freed from " .. n .. " weld(s)") or "popped you free")
end)

task.wait()
Section(Pages.character, "movement")
Cx.NumberRow(Pages.character, "walk speed", "blank = game default", "16", function(n)
    Cx.walk = n
    local _, _, hum = GetParts()
    if hum then hum.WalkSpeed = n or 16 end
    Notify(n and ("walk speed " .. n) or "walk speed back to default")
end)
Cx.NumberRow(Pages.character, "jump power", "blank = game default", "50", function(n)
    Cx.jump = n
    local _, _, hum = GetParts()
    if hum then
        hum.UseJumpPower = true
        hum.JumpPower = n or 50
    end
    Notify(n and ("jump power " .. n) or "jump power back to default")
end)
ToggleRow(Pages.character, "fly", "wasd · space up · ctrl down", "Fly", function(on)
    if on then
        if not Cx.StartFly() then S.Fly = false end
    else
        Cx.StopFly()
    end
end)
Cx.NumberRow(Pages.character, "fly speed", "how fast you fly", "50", function(n)
    Cx.flySpeed = math.clamp(n or 50, 1, 1000)
    Notify("fly speed " .. Cx.flySpeed)
end)

Section(Pages.character, "respawn")
ButtonRow(Pages.character, "quick reset", "respawn where you stand", "RESET", QuickReset)
ButtonRow(Pages.character, "save checkpoint", "respawn here after dying", "SAVE", function()
    local _, root = GetParts()
    if not root then return end
    Cx.checkpoint = root.CFrame
    Notify("checkpoint saved")
end)
ButtonRow(Pages.character, "clear checkpoint", "respawn at the game's spawn", "CLEAR", function()
    Cx.checkpoint = nil
    Notify("checkpoint cleared")
end)

-- teleport tool: an item in your backpack; press 0 to hold it, then double-click
-- (or double-tap) a spot and you land there. Only moves you.
do
    local mouse = Player:GetMouse()
    local function Remove()
        for _, where in ipairs({ Player:FindFirstChildOfClass("Backpack"), Player.Character }) do
            if where then
                for _, t in ipairs(where:GetChildren()) do
                    if t:IsA("Tool") and t:GetAttribute("CherryTp") then t:Destroy() end
                end
            end
        end
    end
    local function Give()
        Remove()
        local bp = Player:FindFirstChildOfClass("Backpack") or Player:WaitForChild("Backpack", 5)
        if not bp then return end
        local tool = Instance.new("Tool")
        tool.Name = "Teleport"
        tool.ToolTip = "double-click a spot to teleport there"
        tool.RequiresHandle = false
        tool.CanBeDropped = false
        tool:SetAttribute("CherryTp", true)
        local last = 0
        tool.Activated:Connect(function()
            local now = tick()
            if now - last > 0.4 then
                last = now
                return
            end
            last = 0
            local _, root, hum = GetParts()
            local hit = mouse.Hit
            if not (root and hum and hit) then return end
            if Cx.flying then Cx.StopFly() end
            StopRide()
            local pos = hit.Position + Vector3.new(0, hum.HipHeight + root.Size.Y / 2 + 0.5, 0)
            local look = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
            if look.Magnitude < 0.01 then look = Vector3.new(0, 0, -1) end
            root.AssemblyLinearVelocity = Vector3.zero
            root.CFrame = CFrame.lookAt(pos, pos + look.Unit)
            lastSafeCFrame = root.CFrame
        end)
        tool.Parent = bp
        -- Roblox puts a new tool in the next free hotbar slot; tell you which key that is
        local n = 0
        for _, where in ipairs({ bp, Player.Character }) do
            for _, t in ipairs(where and where:GetChildren() or {}) do
                if t:IsA("Tool") and not t:GetAttribute("CherryTp") then n += 1 end
            end
        end
        local slot = n + 1
        Notify(slot <= 9 and ("teleport tool · press " .. slot) or slot == 10 and "teleport tool · press 0"
            or "teleport tool · in your backpack")
    end
    Cx.RemoveTpTool = Remove
    ToggleRow(Pages.character, "teleport tool", "equip it · double-click to go", "TpTool", function(on)
        if on then Give() else Remove() end
    end)
    Bind(Player.CharacterAdded, function()
        if S.TpTool then task.wait(0.5) Give() end
    end)
    -- disabled: the hotbar's own number key already equips it (see the note on turn-on)
    Bind(UIS.InputBegan, function(input, processed)
        if true then return end
        if processed or not S.TpTool or UIS:GetFocusedTextBox() then return end
        if input.KeyCode ~= Enum.KeyCode.Zero then return end
        local char, _, hum = GetParts()
        if not (char and hum) then return end
        local held = char:FindFirstChildOfClass("Tool")
        if held and held:GetAttribute("CherryTp") then
            hum:UnequipTools()
        else
            local bp = Player:FindFirstChildOfClass("Backpack")
            for _, t in ipairs(bp and bp:GetChildren() or {}) do
                if t:IsA("Tool") and t:GetAttribute("CherryTp") then hum:EquipTool(t) break end
            end
        end
    end)
end
-- color theme: recolors the open window right away and saves the pick
do
    local function Recolor(new)
        local map, hex = {}, {}
        for k, c in pairs(new) do
            map[C[k]:ToHex()] = c
            hex[C[k]:ToHex()] = c:ToHex()
        end
        for k, c in pairs(new) do C[k] = c end
        local function Swap(o, prop)
            local c = map[o[prop]:ToHex()]
            if c then o[prop] = c end
        end
        for _, o in ipairs(GUI:GetDescendants()) do
            if not o:GetAttribute("NoTheme") then
                if o:IsA("GuiObject") then
                    Swap(o, "BackgroundColor3")
                    if o:IsA("TextLabel") or o:IsA("TextButton") or o:IsA("TextBox") then
                        Swap(o, "TextColor3")
                        Swap(o, "TextStrokeColor3")
                        if o:IsA("TextBox") then Swap(o, "PlaceholderColor3") end
                        if o:IsA("TextLabel") and o.RichText then
                            o.Text = (o.Text:gsub("#(%x%x%x%x%x%x)", function(h)
                                local to = hex[h:lower()]
                                return to and ("#" .. to) or nil
                            end))
                        end
                    elseif o:IsA("ImageLabel") or o:IsA("ImageButton") then
                        Swap(o, "ImageColor3")
                    elseif o:IsA("ScrollingFrame") then
                        Swap(o, "ScrollBarImageColor3")
                    end
                elseif o:IsA("UIStroke") then
                    Swap(o, "Color")
                elseif o:IsA("UIGradient") then
                    local keys, changed = {}, false
                    for i, kp in ipairs(o.Color.Keypoints) do
                        local c = map[kp.Value:ToHex()]
                        changed = changed or c ~= nil
                        keys[i] = ColorSequenceKeypoint.new(kp.Time, c or kp.Value)
                    end
                    if changed then o.Color = ColorSequence.new(keys) end
                end
            end
        end
        -- buttons remember their normal and hover colors
        for _, chip in pairs(TileChips) do
            chip.base = map[chip.base:ToHex()] or chip.base
            chip.hover = map[chip.hover:ToHex()] or chip.hover
        end
    end

    Section(Pages.misc, "loader color")
    local grid = New("Frame", {
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        LayoutOrder = Pages.misc.Next(),
        Parent = Pages.misc.Frame,
    }, {
        New("UIGridLayout", {
            CellSize = UDim2.fromOffset(132, 32),
            CellPadding = UDim2.fromOffset(10, 10),
            SortOrder = Enum.SortOrder.LayoutOrder,
        }),
        New("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingTop = UDim.new(0, 2), PaddingBottom = UDim.new(0, 8) }),
    })
    local labels = {}
    local function Mark()
        for name, label in pairs(labels) do
            local up = string.upper(name)
            label.Text = (name == Cx.theme) and ("> " .. up .. " <") or up
        end
    end
    for i, theme in ipairs(Cx.THEMES) do
        local b = New("TextButton", {
            Text = "", AutoButtonColor = false, BackgroundTransparency = 1,
            LayoutOrder = i, Parent = grid,
        })
        Shape(b, C.Ink, { Position = UDim2.fromOffset(3, 3) })
        -- each swatch keeps its own color whatever the theme is
        Shape(b, Cx.Palette(theme).Hot, { ZIndex = 2 }):SetAttribute("NoTheme", true)
        labels[theme[1]] = Label({
            Text = "", TextColor3 = C.White, TextSize = 18,
            TextXAlignment = Enum.TextXAlignment.Center,
            Size = UDim2.fromScale(1, 1), ZIndex = 3, Parent = b,
        }, F.Display)
        b.MouseButton1Click:Connect(function()
            if Cx.theme == theme[1] then return end
            Cx.theme = theme[1]
            Recolor(Cx.Palette(theme))
            Mark()
            WriteJSON("theme.json", { name = theme[1] })
            Notify(theme[1] .. " saved")
        end)
    end
    Mark()
end

-- sky floor: one huge see-through floor, wider than any map, put right under your
-- feet when you press its key (default P, rebind below). Press again anywhere to
-- move it to your new height. Made on your screen only, so other players don't see it.
do
    local TILE, GRID = 2048, 7 -- 7 x 7 tiles of 2048 studs: about 14,000 studs across
    local COLORS = {
        { "pink", Color3.fromRGB(255, 79, 154) }, { "cyan", Color3.fromRGB(0, 230, 255) },
        { "white", Color3.fromRGB(255, 255, 255) }, { "purple", Color3.fromRGB(170, 90, 255) },
        { "green", Color3.fromRGB(70, 255, 140) }, { "yellow", Color3.fromRGB(255, 220, 60) },
        { "red", Color3.fromRGB(255, 60, 60) }, { "black", Color3.fromRGB(20, 20, 24) },
    }
    local saved = ReadJSON("platform.json", nil)
    local colorIndex = (type(saved) == "table" and tonumber(saved.color)) or 1
    if not COLORS[colorIndex] then colorIndex = 1 end
    local key = "P"
    if type(saved) == "table" and type(saved.key) == "string" and pcall(function() return Enum.KeyCode[saved.key] end) then
        key = saved.key
    end
    local function Save() WriteJSON("platform.json", { key = key, color = colorIndex }) end

    local folder, tiles = nil, {}
    function Cx.RemovePlatform()
        if folder then folder:Destroy() end
        folder, tiles = nil, {}
    end
    local function Paint()
        for _, p in ipairs(tiles) do p.Color = COLORS[colorIndex][2] end
    end
    local function Place()
        local _, root, hum = GetParts()
        if not (root and hum) then return end
        local y = root.Position.Y - (hum.HipHeight + root.Size.Y / 2) - 0.5
        if not (folder and folder.Parent) then
            folder = New("Folder", { Name = "CherrySkyFloor", Parent = workspace })
            tiles = {}
            for i = 1, GRID * GRID do
                table.insert(tiles, New("Part", {
                    Name = "CherryFloor", Anchored = true, CanCollide = true, CanTouch = false, CanQuery = false,
                    CastShadow = false, Size = Vector3.new(TILE, 1, TILE),
                    Material = Enum.Material.ForceField, Transparency = 0.55, Parent = folder,
                }))
            end
            Paint()
        end
        local half = (GRID - 1) / 2
        local centre = root.Position
        for i, p in ipairs(tiles) do
            local gx, gz = (i - 1) % GRID - half, math.floor((i - 1) / GRID) - half
            p.CFrame = CFrame.new(centre.X + gx * TILE, y, centre.Z + gz * TILE)
        end
        root.AssemblyLinearVelocity = Vector3.new(0, math.max(root.AssemblyLinearVelocity.Y, 0), 0)
        lastSafeCFrame = root.CFrame
    end


    Section(Pages.misc, "sky floor")
    ButtonRow(Pages.misc, "place floor", "floor under your feet", "PLACE", Place)
    local colorRow = ButtonRow(Pages.misc, "floor color", "tap to change", string.upper(COLORS[colorIndex][1]), function() end)
    local colorBtn = colorRow:FindFirstChildOfClass("TextButton")
    colorBtn.MouseButton1Click:Connect(function()
        colorIndex = colorIndex % #COLORS + 1
        colorBtn.Text = string.upper(COLORS[colorIndex][1])
        Paint()
        Save()
    end)
    ButtonRow(Pages.misc, "remove floor", "take the floor away", "REMOVE", function()
        Cx.RemovePlatform()
        Notify("floor removed")
    end)
end
Section(Pages.misc, "camera")
ToggleRow(Pages.misc, "free cam", "wasd + q/e · right-click look", "Freecam", function(on)
    if on then
        if Cx.flying then Cx.StopFly() end
        StartFreecam()
    else
        StopFreecam()
    end
end)

-- SHADERS page: NVIDIA-style filter with presets and live sliders, only on your screen.
-- Settings are saved to cherryloader/shaders.json and come back next time.
do
    local Lighting = game:GetService("Lighting")
    local page = ScrollPage("shaders")

    local FX = {
        exposure = 0, brightness = 0, contrast = 0, saturation = 0,
        warmth = 0, bloom = 0, sunrays = 0, blur = 0, depth = 0,
        vignette = 0, halftone = 0,
        glow = 0, glowtop = 270, glowlow = 25, -- sky glow: amount, and the hue at the top and bottom
        tint = 0, tinthue = 320,               -- a color over everything: amount and hue
        strength = 1, -- scales the whole filter; presets keep it
    }
    local BASE = table.clone(FX) -- every slider's resting value
    local stored = ReadJSON("shaders.json", nil)
    if type(stored) == "table" then
        for k, v in pairs(stored) do
            if FX[k] ~= nil and type(v) == "number" then FX[k] = v end
        end
    end

    if FX.strength < 0.5 then FX.strength = 1 end -- too low made every filter look off
    local fx = {}          -- effect instances while the filter is on
    local baseExposure = nil
    local redraw = {}      -- slider key -> redraw function
    local presetTiles = {} -- { tile, preset }

    local WARM, COOL, WHITE = Color3.fromRGB(255, 185, 120), Color3.fromRGB(130, 185, 255), Color3.new(1, 1, 1)
    local function Tint(w)
        if w >= 0 then return WHITE:Lerp(WARM, w) end
        return WHITE:Lerp(COOL, -w)
    end

    -- the effects sit on your camera, not in Lighting: games with weather or day
    -- cycles rebuild Lighting and used to wipe the filter. A watchdog below puts
    -- them back if anything still removes them.
    local EFFECTS = { "cc", "bloom", "rays", "blur", "dof" }
    local function Apply()
        if not S.Shaders then return end
        local cam = workspace.CurrentCamera
        if not cam then return end
        if fx.cc and fx.cc.Parent ~= cam then
            for _, k in ipairs(EFFECTS) do
                if fx[k] then pcall(function() fx[k]:Destroy() end) fx[k] = nil end
            end
        end
        for _, k in ipairs(EFFECTS) do
            if fx[k] and fx[k].Parent ~= cam then fx.cc = nil break end
        end
        if not fx.cc then
            for _, k in ipairs(EFFECTS) do
                if fx[k] then pcall(function() fx[k]:Destroy() end) fx[k] = nil end
            end
            baseExposure = baseExposure or Lighting.ExposureCompensation
            fx.cc = New("ColorCorrectionEffect", { Name = "CherryFx", Parent = cam })
            fx.bloom = New("BloomEffect", { Name = "CherryFx", Size = 24, Parent = cam })
            fx.rays = New("SunRaysEffect", { Name = "CherryFx", Spread = 0.8, Parent = cam })
            fx.blur = New("BlurEffect", { Name = "CherryFx", Parent = cam })
            fx.dof = New("DepthOfFieldEffect", {
                Name = "CherryFx", FocusDistance = 25, InFocusRadius = 40, NearIntensity = 0, Parent = cam,
            })
        end
        local m = FX.strength or 1
        Lighting.ExposureCompensation = baseExposure + FX.exposure * m
        fx.cc.Brightness = FX.brightness * m
        fx.cc.Contrast = FX.contrast * m
        fx.cc.Saturation = math.max(FX.saturation * m, -1)
        local glow = math.clamp(FX.glow * m, 0, 1)
        local tint = Tint(math.clamp(FX.warmth * m, -1, 1))
        local wash = WHITE:Lerp(Color3.fromHSV((FX.tinthue % 360) / 360, 0.45, 1), math.clamp(FX.tint * m, 0, 1))
        fx.cc.TintColor = Color3.new(tint.R * wash.R, tint.G * wash.G, tint.B * wash.B)
        fx.bloom.Intensity = FX.bloom * m
        fx.bloom.Threshold = math.max(1.5 - FX.bloom * m * 0.6, 0.6) -- only bright things glow, not every white wall
        fx.rays.Intensity = FX.sunrays * m
        fx.blur.Size = FX.blur * m
        fx.dof.FarIntensity = math.clamp(FX.depth * m, 0, 1)
        fx.dof.Enabled = FX.depth * m > 0
        fx.bloom.Enabled = FX.bloom * m > 0
        fx.rays.Enabled = FX.sunrays * m > 0
        fx.blur.Enabled = FX.blur * m > 0
        fx.cc.Enabled = FX.brightness ~= 0 or FX.contrast ~= 0 or FX.saturation ~= 0 or FX.warmth ~= 0
            or FX.tint > 0
        -- vignette + half tone are drawn over the screen, under cherry's window
        if not fx.screen then
            fx.screen = New("Frame", {
                Name = "CherryFxScreen", BackgroundTransparency = 1,
                Size = UDim2.fromScale(1, 1), ZIndex = 0, Active = false, Parent = GUI,
            })
            fx.edges = {}
            local sides = {
                { UDim2.new(1, 0, 0.35, 0), UDim2.fromScale(0, 0), 90 },
                { UDim2.new(1, 0, 0.35, 0), UDim2.fromScale(0, 0.65), -90 },
                { UDim2.new(0.3, 0, 1, 0), UDim2.fromScale(0, 0), 0 },
                { UDim2.new(0.3, 0, 1, 0), UDim2.fromScale(0.7, 0), 180 },
            }
            for _, sd in ipairs(sides) do
                local e = New("Frame", {
                    BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0,
                    Size = sd[1], Position = sd[2], ZIndex = 0, Parent = fx.screen,
                })
                local g = New("UIGradient", { Rotation = sd[3], Parent = e })
                table.insert(fx.edges, { frame = e, grad = g })
            end
            -- sky glow: the top color fades into the bottom color (colors set below)
            fx.sky = New("Frame", {
                BackgroundColor3 = WHITE, BorderSizePixel = 0,
                Size = UDim2.fromScale(1, 1), ZIndex = 0, Parent = fx.screen,
            })
            fx.skyFade = New("UIGradient", { Rotation = 90, Parent = fx.sky })
            fx.dots = New("ImageLabel", {
                Image = A.halftone, ImageColor3 = Color3.new(0, 0, 0),
                ScaleType = Enum.ScaleType.Tile, TileSize = UDim2.fromOffset(10, 10),
                BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 0,
                Parent = fx.screen,
            })
        end
        local v = math.clamp(FX.vignette * m, 0, 1)
        for _, e in ipairs(fx.edges) do
            e.frame.Visible = v > 0
            e.grad.Transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 1 - v * 0.85),
                NumberSequenceKeypoint.new(1, 1),
            })
        end
        fx.sky.Visible = glow > 0
        local h1, h2 = FX.glowtop % 360, FX.glowlow % 360
        local turn = (h2 - h1 + 180) % 360 - 180 -- the short way around the color wheel
        fx.skyFade.Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Color3.fromHSV(h1 / 360, 0.62, 0.72)),
            ColorSequenceKeypoint.new(0.55, Color3.fromHSV(((h1 + turn * 0.8) % 360) / 360, 0.55, 0.92)),
            ColorSequenceKeypoint.new(1, Color3.fromHSV(h2 / 360, 0.5, 1)),
        })
        fx.skyFade.Transparency = NumberSequence.new({ -- strongest in the sky, light near the ground
            NumberSequenceKeypoint.new(0, 1 - glow * 0.38),
            NumberSequenceKeypoint.new(0.55, 1 - glow * 0.4),
            NumberSequenceKeypoint.new(1, 1 - glow * 0.1),
        })
        fx.dots.Visible = FX.halftone * m > 0 and A.halftone ~= ""
        fx.dots.ImageTransparency = 1 - math.clamp(FX.halftone * m, 0, 1) * 0.55
    end

    local function Off()
        for k, o in pairs(fx) do
            if typeof(o) == "Instance" then o:Destroy() end
        end
        table.clear(fx)
        if baseExposure then
            Lighting.ExposureCompensation = baseExposure
            baseExposure = nil
        end
    end
    env.CherryLoader_Shaders = function(on)
        if on then Apply() else Off() end
    end
    task.spawn(function()
        while Alive do
            task.wait(0.5)
            if S.Shaders then
                local ok, err = pcall(Apply)
                if not ok and not Cx.fxWarned then -- say it once instead of failing silently
                    Cx.fxWarned = true
                    warn("[TokiMeki] shaders: " .. tostring(err))
                end
            end
        end
    end)

    local saveToken = 0
    local function SaveSoon()
        saveToken += 1
        local my = saveToken
        task.delay(1, function()
            if my ~= saveToken then return end
            local snap = table.clone(FX)
            snap.on = S.Shaders and 1 or 0 -- comes back on by itself next time
            WriteJSON("shaders.json", snap)
        end)
    end

    local function TurnOn()
        if not S.Shaders then SetToggle("Shaders", true) end
        Apply()
    end

    local function MarkPreset(chosen)
        for _, t in ipairs(presetTiles) do
            if chosen and t.preset == chosen then
                TileColor(t.tile, C.Hot, C.White)
            else
                TileColor(t.tile, C.Ink2, C.Ink)
            end
        end
    end

    -- seven looks, kept soft: the mood comes from the light, not from heavy saturation.
    -- Anything a look doesn't list stays at its resting value.
    local PRESETS = {
        { name = "normal", v = {} },
        { name = "vivid", v = { saturation = 0.15, contrast = 0.1, bloom = 0.15 } },
        { name = "noir", v = { saturation = -1, contrast = 0.25, vignette = 0.35, bloom = 0.15 } },
        { name = "sunset", v = { warmth = 0.35, saturation = 0.04, contrast = 0.08, bloom = 0.3, sunrays = 0.08,
            vignette = 0.06, glow = 1, glowtop = 285, glowlow = 30 } },
        { name = "miami", v = { tint = 0.3, tinthue = 325, saturation = 0.06, contrast = 0.12, bloom = 0.35, sunrays = 0.05,
            vignette = 0.08, glow = 1, glowtop = 272, glowlow = 340 } },
        { name = "frost", v = { warmth = -0.25, saturation = -0.22, contrast = 0.06, brightness = 0.02, bloom = 0.25,
            glow = 0.35, glowtop = 215, glowlow = 190 } },
        { name = "retro", v = { warmth = 0.35, saturation = -0.25, contrast = -0.06, brightness = 0.02,
            vignette = 0.2, glow = 0.4, glowtop = 25, glowlow = 45 } },
    }

    local function UsePreset(p)
        for k in pairs(FX) do
            if k ~= "strength" then FX[k] = p.v[k] or BASE[k] end
        end
        if p.v.strength then FX.strength = p.v.strength end -- your own saved looks keep theirs
        if not p.v.strength and (FX.strength < 1 or p == PRESETS[1]) then FX.strength = 1 end -- always visible; reset resets it too
        for _, draw in pairs(redraw) do draw() end
        TurnOn()
        MarkPreset(p)
        SaveSoon()
        Notify(p.name .. " filter")
    end

    Section(page, "filter")
    ToggleRow(page, "shaders", "only you see it", "Shaders", function(on)
        if on then Apply() else Off() end
        SaveSoon()
    end)
    if type(stored) == "table" and stored.on == 1 then
        task.defer(function() if Alive then TurnOn() end end)
    end

    Section(page, "presets")
    local grid = New("Frame", {
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        LayoutOrder = page.Next(),
        Parent = page.Frame,
    }, {
        New("UIGridLayout", {
            CellSize = UDim2.fromOffset(132, 30),
            CellPadding = UDim2.fromOffset(10, 10),
            SortOrder = Enum.SortOrder.LayoutOrder,
        }),
        New("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingTop = UDim.new(0, 2), PaddingBottom = UDim.new(0, 6) }),
    })
    for i, p in ipairs(PRESETS) do
        local tile = Tile(grid, string.upper(p.name), 132, false)
        tile.LayoutOrder = i
        tile.MouseButton1Click:Connect(function() UsePreset(p) end)
        DepthShape(tile)
        table.insert(presetTiles, { tile = tile, preset = p })
    end
    do
        local saved = ReadJSON("myfilters.json", {})
        if type(saved) ~= "table" then saved = {} end
        local saving = false
        Section(page, "my filters")
        local saveRow = ButtonRow(page, "save my filter", "press save, then pick a slot", "SAVE", function() end)
        local saveBtn = saveRow:FindFirstChildOfClass("TextButton")
        local function SetSaving(on)
            saving = on
            saveBtn.Text = on and "CANCEL" or "SAVE"
        end
        saveBtn.MouseButton1Click:Connect(function()
            SetSaving(not saving)
            if saving then Notify("pick a slot") end
        end)
        local slots = New("Frame", {
            BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
            LayoutOrder = page.Next(), Parent = page.Frame,
        }, {
            New("UIGridLayout", {
                CellSize = UDim2.fromOffset(132, 30), CellPadding = UDim2.fromOffset(10, 10),
                SortOrder = Enum.SortOrder.LayoutOrder,
            }),
            New("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingTop = UDim.new(0, 2), PaddingBottom = UDim.new(0, 6) }),
        })
        for i = 1, 3 do
            local id = tostring(i)
            local mine = { name = "my " .. id, v = {} }
            local filled = type(saved[id]) == "table"
            if filled then
                for k in pairs(FX) do
                    if type(saved[id][k]) == "number" then mine.v[k] = saved[id][k] end
                end
            end
            local tile = Tile(slots, filled and "MY " .. id or id .. " · EMPTY", 132, false)
            tile.LayoutOrder = i
            DepthShape(tile)
            local entry = { tile = tile, preset = filled and mine or nil }
            table.insert(presetTiles, entry)
            tile.MouseButton1Click:Connect(function()
                if saving then
                    SetSaving(false)
                    mine.v = table.clone(FX)
                    saved[id] = mine.v
                    filled, entry.preset = true, mine
                    tile.Text = "MY " .. id
                    WriteJSON("myfilters.json", saved)
                    MarkPreset(mine)
                    Notify("saved to my " .. id)
                elseif filled then
                    UsePreset(mine)
                else
                    Notify("empty · press save first")
                end
            end)
        end
    end
    do -- light up the preset that matches the saved sliders
        local match
        for _, p in ipairs(PRESETS) do
            local same = true
            for k, v in pairs(FX) do
                if k ~= "strength" and math.abs(v - (p.v[k] or BASE[k])) > 0.001 then same = false break end
            end
            if same then match = p end
        end
        MarkPreset(match)
    end

    -- a slider row: press anywhere on the right half of the row and drag.
    -- The page stops scrolling while you drag, values snap to a clean step,
    -- signed sliders show a mark at zero, and a double-click puts it back to default.
    local function Slider(name, key, min, max, fmt, step, default)
        step = step or 0.01
        default = default or BASE[key] or 0
        local rainbow = max == 360 -- a color slider: the track shows the colors themselves
        local row = New("Frame", {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 52),
            LayoutOrder = page.Next(),
            Parent = page.Frame,
        })
        DepthShape(row)
        Shape(row, C.Ink2)
        local _, valueText = RowText(row, name, "", 230)
        local track = New("Frame", {
            BackgroundColor3 = C.White,
            BorderSizePixel = 0,
            AnchorPoint = Vector2.new(1, 0.5),
            Size = UDim2.fromOffset(190, 8),
            Position = UDim2.new(1, -34, 0.5, 0),
            ZIndex = 2,
            Parent = row,
        }, { New("UIStroke", { Color = C.Ink, Thickness = 1.5 }) })
        local fill = New("Frame", {
            BackgroundColor3 = C.Hot,
            BorderSizePixel = 0,
            ZIndex = 3,
            Parent = track,
        })
        if rainbow then
            fill.Visible = false
            local keys = {}
            for i = 0, 6 do table.insert(keys, ColorSequenceKeypoint.new(i / 6, Color3.fromHSV((i / 6) % 1, 0.7, 1))) end
            New("UIGradient", { Color = ColorSequence.new(keys), Parent = track })
        end
        local zeroA = math.clamp((0 - min) / (max - min), 0, 1)
        if min < 0 and max > 0 then
            New("Frame", { -- the zero mark
                BackgroundColor3 = C.Ink, BorderSizePixel = 0,
                AnchorPoint = Vector2.new(0.5, 0.5),
                Size = UDim2.fromOffset(2, 16), Position = UDim2.fromScale(zeroA, 0.5),
                ZIndex = 3, Parent = track,
            })
        end
        local knob = New("Frame", {
            BackgroundColor3 = C.Plum,
            BorderSizePixel = 0,
            AnchorPoint = Vector2.new(0.5, 0.5),
            Size = UDim2.fromOffset(16, 26),
            Position = UDim2.fromScale(0, 0.5),
            ZIndex = 4,
            Parent = track,
        }, { New("UIStroke", { Color = C.Hot, Thickness = 2 }) })
        -- big invisible hit area over the slider side of the row
        local hit = New("TextButton", {
            Text = "",
            AutoButtonColor = false,
            BackgroundTransparency = 1,
            AnchorPoint = Vector2.new(1, 0),
            Size = UDim2.new(0, 230, 1, 0),
            Position = UDim2.new(1, -10, 0, 0),
            ZIndex = 5,
            Parent = row,
        })

        local function Draw()
            local a = math.clamp((FX[key] - min) / (max - min), 0, 1)
            -- fill grows out from zero on signed sliders, from the left on the rest
            local from = (min < 0 and max > 0) and zeroA or 0
            fill.Position = UDim2.fromScale(math.min(from, a), 0)
            fill.Size = UDim2.fromScale(math.abs(a - from), 1)
            knob.Position = UDim2.fromScale(a, 0.5)
            valueText.Text = fmt(FX[key])
        end
        redraw[key] = Draw

        local function Commit()
            Draw()
            MarkPreset(nil)
            TurnOn()
            SaveSoon()
        end
        local held = false
        local function SetFrom(x)
            local w = math.max(track.AbsoluteSize.X, 1)
            local a = math.clamp((x - track.AbsolutePosition.X) / w, 0, 1)
            local v = min + (max - min) * a
            v = math.floor(v / step + 0.5) * step
            -- a little pull towards zero so it's easy to land on
            if min < 0 and max > 0 and math.abs(v) < (max - min) * 0.02 then v = 0 end
            v = math.clamp(v, min, max)
            if v ~= FX[key] then
                FX[key] = v
                Commit()
            end
        end
        local lastPress = 0
        hit.InputBegan:Connect(function(input)
            if not IsPress(input) then return end
            if tick() - lastPress < 0.3 then -- double-click: back to default
                lastPress = 0
                held = false
                FX[key] = default
                Commit()
                return
            end
            lastPress = tick()
            held = true
            page.Frame.ScrollingEnabled = false
            SetFrom(input.Position.X)
        end)
        Bind(UIS.InputChanged, function(input)
            if held and (input.UserInputType == Enum.UserInputType.MouseMovement
                or input.UserInputType == Enum.UserInputType.Touch) then
                SetFrom(input.Position.X)
            end
        end)
        Bind(UIS.InputEnded, function(input)
            if held and IsPress(input) then
                held = false
                page.Frame.ScrollingEnabled = true
            end
        end)
        Draw()
    end

    local function Signed(v) return string.format("%+.2f", v) end
    local function Percent(v) return math.floor(v * 100 + 0.5) .. "%" end


    local HUES = { "red", "orange", "yellow", "lime", "green", "mint", "cyan", "sky", "blue", "purple", "magenta", "pink" }
    local function Hue(v) return HUES[math.floor((v % 360) / 30 + 0.5) % 12 + 1] end

    Section(page, "adjust")
    -- double-click any slider to put it back
    Slider("strength", "strength", 0.5, 2, Percent, 0.05, 1)
    Slider("exposure", "exposure", -1, 1, Signed, 0.05)
    Slider("brightness", "brightness", -0.2, 0.2, Signed, 0.01)
    Slider("contrast", "contrast", -0.5, 1, Signed, 0.02)
    Slider("saturation", "saturation", -1, 1, Signed, 0.02)
    Slider("warmth", "warmth", -1, 1, function(v)
        return (v > 0 and "warm " or v < 0 and "cool " or "") .. Percent(math.abs(v))
    end, 0.02)
    Slider("bloom", "bloom", 0, 1, Percent, 0.02)
    Slider("sun rays", "sunrays", 0, 0.4, function(v) return Percent(v / 0.4) end, 0.01)
    Slider("blur", "blur", 0, 8, function(v) return string.format("%.1f", v) end, 0.1)
    Slider("depth of field", "depth", 0, 1, Percent, 0.02)
    Slider("vignette", "vignette", 0, 1, Percent, 0.02)
    Slider("half tone", "halftone", 0, 1, Percent, 0.02)

    Section(page, "colors")
    Slider("sky glow", "glow", 0, 1, Percent, 0.02)
    Slider("glow top", "glowtop", 0, 360, Hue, 5)
    Slider("glow bottom", "glowlow", 0, 360, Hue, 5)
    Slider("tint", "tint", 0, 1, Percent, 0.02)
    Slider("tint color", "tinthue", 0, 360, Hue, 5)

    ButtonRow(page, "reset", "all sliders to normal", "RESET", function()
        UsePreset(PRESETS[1])
    end)
end

-- world: time of day (only on your screen)
do
    local Lighting = game:GetService("Lighting")
    Section(Pages.misc, "world")
    ButtonRow(Pages.misc, "day", "time to 2 pm", "DAY", function()
        Lighting.ClockTime = 14
    end)
    ButtonRow(Pages.misc, "night", "time to 7 pm", "NIGHT", function()
        Lighting.ClockTime = 19
    end)
end

------------------------------------------------------------
-- FPS SAVER, SERVER HOP
------------------------------------------------------------
do
    local Lighting = game:GetService("Lighting")
    local TeleportService = game:GetService("TeleportService")

    -- fps saver: hides particles, textures and shadows on your screen only
    Section(Pages.misc, "performance")
    local saved = {}       -- [instance] = { prop = original }
    local fpsConn
    local FxClasses = { ParticleEmitter = true, Trail = true, Smoke = true, Fire = true, Sparkles = true, Beam = true }
    local function Remember(o, prop, value)
        saved[o] = saved[o] or {}
        if saved[o][prop] == nil then saved[o][prop] = o[prop] end
        o[prop] = value
    end
    local function Lighten(o)
        if FxClasses[o.ClassName] then
            Remember(o, "Enabled", false)
        elseif o:IsA("Decal") or o:IsA("Texture") then
            Remember(o, "Transparency", 1)
        elseif o:IsA("BasePart") and o.Material ~= Enum.Material.SmoothPlastic then
            Remember(o, "Material", Enum.Material.SmoothPlastic)
            Remember(o, "CastShadow", false)
        end
    end
    local function SetFpsSaver(on)
        if on then
            Remember(Lighting, "GlobalShadows", false)
            for _, fx in ipairs(Lighting:GetChildren()) do
                if fx:IsA("PostEffect") then Remember(fx, "Enabled", false) end
            end
            local all = workspace:GetDescendants()
            for i, o in ipairs(all) do
                pcall(Lighten, o)
                if i % 400 == 0 then task.wait() end -- don't freeze the game on big maps
            end
            fpsConn = workspace.DescendantAdded:Connect(function(o)
                pcall(Lighten, o)
            end)
            Notify("fps saver on")
        else
            if fpsConn then fpsConn:Disconnect() fpsConn = nil end
            for o, props in pairs(saved) do
                for prop, v in pairs(props) do pcall(function() o[prop] = v end) end
            end
            table.clear(saved)
            Notify("fps saver off")
        end
    end
    ToggleRow(Pages.misc, "fps saver", "fewer effects, more fps", "FpsSaver", function(on)
        task.spawn(SetFpsSaver, on)
    end)

    -- server hop: HOP opens a pop-up list of this game's servers to join
    Section(Pages.misc, "server")
    local loading = false

    -- the pop-up: an ink-framed panel over the window body
    local Pop = New("Frame", {
        BackgroundTransparency = 1,
        Size = UDim2.new(1, -40, 1, -(HEADER + 30)),
        Position = UDim2.fromOffset(20, HEADER + 14),
        ZIndex = 50,
        Visible = false,
        Parent = Main,
    })
    local PopScale = New("UIScale", { Parent = Pop })
    New("Frame", { -- hot pink hard shadow
        BackgroundColor3 = C.Hot, BorderSizePixel = 0,
        Size = UDim2.fromScale(1, 1), Position = UDim2.fromOffset(7, 7),
        ZIndex = 50, Parent = Pop,
    })
    local PopBody = New("Frame", {
        BackgroundColor3 = C.Card, BorderSizePixel = 0,
        Size = UDim2.fromScale(1, 1), ZIndex = 51, Parent = Pop,
    }, { New("UIStroke", { Color = C.Ink, Thickness = 2.5 }) })
    local PopHead = New("Frame", {
        BackgroundColor3 = C.Plum, BorderSizePixel = 0,
        Size = UDim2.new(1, 0, 0, 40), ZIndex = 52, Parent = PopBody,
    })
    Label({
        Text = "SERVERS",
        TextColor3 = C.White,
        TextSize = 26,
        Size = UDim2.new(1, -60, 1, 0),
        Position = UDim2.fromOffset(16, 0),
        ZIndex = 53,
        Parent = PopHead,
    }, F.Display)
    local PopClose = New("TextButton", {
        Text = "X",
        TextColor3 = C.White,
        TextSize = 20,
        BackgroundColor3 = C.Hot,
        BorderSizePixel = 0,
        AnchorPoint = Vector2.new(1, 0.5),
        Size = UDim2.fromOffset(30, 26),
        Position = UDim2.new(1, -10, 0.5, 0),
        ZIndex = 53,
        Parent = PopHead,
    })
    PopClose.FontFace = F.Display
    local PopStatus = Label({
        Text = "",
        TextColor3 = C.Sub,
        TextSize = 16,
        TextXAlignment = Enum.TextXAlignment.Center,
        Size = UDim2.new(1, 0, 0, 30),
        Position = UDim2.fromOffset(0, 60),
        ZIndex = 53,
        Parent = PopBody,
    }, F.Bold)
    local PopList = New("ScrollingFrame", {
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Size = UDim2.new(1, -16, 1, -52),
        Position = UDim2.fromOffset(8, 46),
        CanvasSize = UDim2.new(),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ScrollBarThickness = 4,
        ScrollBarImageColor3 = C.Hot,
        ZIndex = 52,
        Parent = PopBody,
    }, {
        New("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }),
        New("UIPadding", { PaddingTop = UDim.new(0, 4), PaddingRight = UDim.new(0, 10) }),
    })

    local function ClosePop()
        Tween(PopScale, TweenInfo.new(0.12), { Scale = 0.9 })
        task.delay(0.12, function() Pop.Visible = false end)
    end
    PopClose.MouseButton1Click:Connect(ClosePop)

    local function Join(sv)
        Notify("joining server")
        local ok, err = pcall(function()
            TeleportService:TeleportToPlaceInstance(game.PlaceId, sv.id, Player)
        end)
        if not ok then Notify("join failed: " .. tostring(err):sub(1, 60)) end
    end

    local function Fill(servers)
        for _, c in ipairs(PopList:GetChildren()) do
            if c:IsA("GuiObject") then c:Destroy() end
        end
        for i, sv in ipairs(servers) do
            local row = New("Frame", {
                BackgroundTransparency = 1,
                Size = UDim2.new(1, 0, 0, 44),
                LayoutOrder = i,
                ZIndex = 53,
                Parent = PopList,
            })
            DepthShape(row)
            Shape(row, i % 2 == 0 and C.White or C.Ink2)
            local full = (sv.playing or 0) / math.max(sv.maxPlayers or 1, 1)
            RowText(row, ("%d / %d players"):format(sv.playing or 0, sv.maxPlayers or 0),
                ("ping %s ms  ·  %s"):format(sv.ping and tostring(sv.ping) or "?",
                    full < 0.34 and "quiet" or (full < 0.75 and "lively" or "almost full")), 110)
            local join = Tile(row, "JOIN", 72, true)
            join.AnchorPoint = Vector2.new(1, 0.5)
            join.Position = UDim2.new(1, -20, 0.5, 0)
            join.MouseButton1Click:Connect(function() Join(sv) end)
            for _, d in ipairs(row:GetDescendants()) do
                if d:IsA("GuiObject") then d.ZIndex = math.max(d.ZIndex, 1) + 52 end
            end
        end
    end

    local function LoadServers()
        Pop.Visible = true
        PopScale.Scale = 0.9
        Tween(PopScale, TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 })
        if loading then return end
        loading = true
        Fill({})
        PopStatus.Text = "loading servers..."
        task.spawn(function()
            local ok, res = pcall(function()
                local url = ("https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=Desc&limit=100&excludeFullGames=true")
                    :format(game.PlaceId)
                return HttpService:JSONDecode(game:HttpGet(url))
            end)
            if not ok then
                PopStatus.Text = "couldn't load servers, press HOP again"
            else
                local picks = {}
                for _, sv in ipairs(res.data or {}) do
                    if sv.id ~= game.JobId and (sv.playing or 0) >= 1 and (sv.playing or 0) < (sv.maxPlayers or 0) then
                        table.insert(picks, sv)
                        if #picks >= 25 then break end
                    end
                end
                PopStatus.Text = #picks == 0 and "no other servers right now" or ""
                Fill(picks)
            end
            loading = false
        end)
    end
    ButtonRow(Pages.misc, "server hop", "join another server", "HOP", LoadServers)
    ButtonRow(Pages.misc, "rejoin", "rejoin this server", "REJOIN", function()
        Notify("rejoining...")
        TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, Player)
    end)
    env.CherryLoader_LoadServers = LoadServers
    env.CherryLoader_CloseServers = ClosePop


    env.CherryLoader_FpsSaver = SetFpsSaver
end

Section(Pages.misc, "debug")
ToggleRow(Pages.misc, "hit log", "logs hits in the console", "HitLog", function(on)
    if on then task.spawn(StartRemoteSpy) end
end)

------------------------------------------------------------
-- PLAYERS page
-- fixed search on top, list in its own scroll, status bars docked at the bottom:
-- nothing above the list ever changes size, so your scroll position never jumps
------------------------------------------------------------
local PlayersFrame = New("Frame", {
    Name = "players",
    BackgroundTransparency = 1,
    Size = UDim2.fromScale(1, 1),
    Visible = false,
    Parent = Body,
})
Pages["players"] = { Frame = PlayersFrame }

local _, PlayerSearch = SearchBox(PlayersFrame, "SEARCH A NAME...", {
    Size = UDim2.new(1, -106, 0, 36), -- room for the PICK button on the right
})

local PlayerScroll = New("ScrollingFrame", {
    BackgroundTransparency = 1,
    BorderSizePixel = 0,
    Size = UDim2.new(1, 0, 1, -44),
    Position = UDim2.fromOffset(0, 44),
    ScrollBarThickness = 4,
    ScrollBarImageColor3 = C.Hot,
    CanvasSize = UDim2.new(),
    AutomaticCanvasSize = Enum.AutomaticSize.Y,
    ScrollingDirection = Enum.ScrollingDirection.Y,
    Parent = PlayersFrame,
}, {
    New("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }),
    New("UIPadding", { PaddingRight = UDim.new(0, 10), PaddingBottom = UDim.new(0, 8) }),
})

local EmptyLabel = Label({
    Text = "NO ONE ELSE HERE YET",
    TextColor3 = C.Dim,
    TextSize = 18,
    TextXAlignment = Enum.TextXAlignment.Center,
    Size = UDim2.new(1, 0, 0, 40),
    LayoutOrder = 0,
    Visible = false,
    Parent = PlayerScroll,
}, F.Display)

local Dock = New("Frame", {
    BackgroundTransparency = 1,
    AnchorPoint = Vector2.new(0, 1),
    Size = UDim2.new(1, -10, 0, 0),
    Position = UDim2.fromScale(0, 1),
    AutomaticSize = Enum.AutomaticSize.Y,
    ZIndex = 5,
    Parent = PlayersFrame,
}, {
    New("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }),
})

local function ActiveBar(order)
    local bar = New("Frame", {
        BackgroundColor3 = C.Hot,
        Size = UDim2.new(1, 0, 0, 38),
        Visible = false,
        LayoutOrder = order,
        ZIndex = 5,
        Parent = Dock,
    }, { Round(10) })
    local label = Label({
        Text = "",
        TextColor3 = C.White,
        TextSize = 19,
        TextTruncate = Enum.TextTruncate.AtEnd,
        Size = UDim2.new(1, -120, 1, 0),
        Position = UDim2.fromOffset(14, 0),
        ZIndex = 6,
        Parent = bar,
    }, F.Display)
    local b = Tile(bar, "STOP", 84, false)
    b.AnchorPoint = Vector2.new(1, 0.5)
    b.Position = UDim2.new(1, -10, 0.5, 0)
    b.ZIndex = 6
    return bar, label, b
end

local WatchBar, WatchLabel, WatchStop = ActiveBar(1)
local RideBar, RideLabel, RideStop = ActiveBar(2)
RideStop.Text = "GET OFF"
WatchStop.MouseButton1Click:Connect(StopSpectate)
RideStop.MouseButton1Click:Connect(StopRide)

UpdateBars = function()
    WatchBar.Visible = spectating ~= nil
    if spectating then WatchLabel.Text = "WATCHING @" .. string.upper(spectating.Name) end
    RideBar.Visible = riding ~= nil
    if riding then
        local who = string.upper(riding.plr.Name)
        RideLabel.Text = (riding.mode == "head" and "ON @" .. who .. "'S HEAD")
            or (riding.mode == "stand" and "STANDING BESIDE @" .. who)
            or ("ON @" .. who .. "'S BACK")
    end
    -- leave room under the list for the dock, without moving what you're looking at
    task.defer(function()
        local h = Dock.AbsoluteSize.Y / math.max(FitScale.Scale, 0.01)
        PlayerScroll.Size = UDim2.new(1, 0, 1, -44 - (h > 0 and h + 6 or 0))
    end)
end

-- popup menu
local MenuLayer = New("TextButton", {
    Text = "",
    AutoButtonColor = false,
    BackgroundTransparency = 1,
    Size = UDim2.fromScale(1, 1),
    Visible = false,
    ZIndex = 40,
    Parent = GUI,
})
local Menu = New("Frame", {
    BackgroundColor3 = C.Base,
    BorderSizePixel = 0,
    Size = UDim2.fromOffset(210, 0),
    AutomaticSize = Enum.AutomaticSize.Y,
    ZIndex = 41,
    Parent = MenuLayer,
}, {
    Round(12),
    New("UIStroke", { Color = C.Hot, Thickness = 1.5, Transparency = 0.2 }),
    New("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }),
    New("UIPadding", {
        PaddingTop = UDim.new(0, 10), PaddingBottom = UDim.new(0, 10),
        PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10),
    }),
})
local MenuScale = New("UIScale", { Parent = Menu })

local function CloseMenu()
    MenuLayer.Visible = false
end
MenuLayer.MouseButton1Click:Connect(CloseMenu)

-- TARGET panel: pick a player (row button or PICK in the world) and their profile
-- opens over the list: headshot, display name, @username, user ID, when they
-- joined Roblox, plus every action you can do to them in a two-column grid.
do
    local panel = New("Frame", {
        BackgroundColor3 = C.Card, BorderSizePixel = 0, Active = true,
        Size = UDim2.fromScale(1, 1), ZIndex = 20, Visible = false, Parent = PlayersFrame,
    }, { New("UIStroke", { Color = C.Ink, Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }) })
    New("Frame", { BackgroundColor3 = C.Hot, BorderSizePixel = 0,
        Size = UDim2.new(1, 0, 0, 4), ZIndex = 21, Parent = panel })
    New("Frame", { BackgroundColor3 = C.Pink2, BorderSizePixel = 0,
        Size = UDim2.new(1, 0, 0, 3), Position = UDim2.fromOffset(0, 4), ZIndex = 21, Parent = panel })

    -- BACK: black card with a hard pink shadow, like the PICK button's twin
    local back = New("TextButton", {
        Text = "", AutoButtonColor = false, BackgroundTransparency = 1,
        Size = UDim2.fromOffset(74, 30), Position = UDim2.fromOffset(12, 14),
        ZIndex = 21, Parent = panel,
    })
    Shape(back, C.Hot, { Position = UDim2.fromOffset(3, 3), ZIndex = 21 })
    local backFace = Shape(back, C.Ink, { ZIndex = 22 })
    Label({
        Text = "< BACK", TextColor3 = C.White, TextSize = 18,
        TextXAlignment = Enum.TextXAlignment.Center,
        Size = UDim2.fromScale(1, 1), ZIndex = 23, Parent = back,
    }, F.Display)
    back.MouseEnter:Connect(function() Paint(backFace, C.Hot, true) end)
    back.MouseLeave:Connect(function() Paint(backFace, C.Ink, true) end)
    Label({
        Text = "TARGET", TextColor3 = C.Hot, TextSize = 26,
        Size = UDim2.fromOffset(160, 28), Position = UDim2.fromOffset(94, 14),
        ZIndex = 21, Parent = panel,
    }, F.Display)

    -- profile
    local shot = New("ImageLabel", {
        BackgroundColor3 = C.Pink2, BorderSizePixel = 0,
        Size = UDim2.fromOffset(92, 92), Position = UDim2.fromOffset(14, 52),
        ZIndex = 21, Parent = panel,
    }, { New("UIStroke", { Color = C.Ink, Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }) })
    local nameL = Label({
        Text = "", TextColor3 = C.Ink, TextSize = 26, TextTruncate = Enum.TextTruncate.AtEnd,
        Size = UDim2.new(1, -134, 0, 28), Position = UDim2.fromOffset(120, 50),
        ZIndex = 21, Parent = panel,
    }, F.Display)
    local userL = Label({
        Text = "", TextColor3 = C.Hot, TextSize = 15, TextTruncate = Enum.TextTruncate.AtEnd,
        Size = UDim2.new(1, -134, 0, 18), Position = UDim2.fromOffset(120, 78),
        ZIndex = 21, Parent = panel,
    }, F.Bold)
    local info = {}
    for i = 1, 2 do
        info[i] = Label({
            Text = "", RichText = true, TextColor3 = C.Ink, TextSize = 13,
            TextTruncate = Enum.TextTruncate.AtEnd,
            Size = UDim2.new(1, -134, 0, 16), Position = UDim2.fromOffset(120, 84 + i * 20),
            ZIndex = 21, Parent = panel,
        }, F.Body)
    end
    local function Line(label, value)
        return '<font color="#' .. C.Sub:ToHex() .. '"><b>' .. label .. '</b></font>   ' .. value
    end

    -- actions
    local grid = New("ScrollingFrame", {
        BackgroundTransparency = 1, BorderSizePixel = 0,
        Size = UDim2.new(1, -24, 1, -162), Position = UDim2.fromOffset(12, 156),
        CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ScrollBarThickness = 4, ScrollBarImageColor3 = C.Hot,
        ZIndex = 21, Parent = panel,
    }, {
        New("UIGridLayout", {
            CellSize = UDim2.new(0.5, -8, 0, 36), CellPadding = UDim2.fromOffset(12, 10),
            SortOrder = Enum.SortOrder.LayoutOrder,
        }),
        New("UIPadding", { PaddingRight = UDim.new(0, 6), PaddingTop = UDim.new(0, 2), PaddingBottom = UDim.new(0, 4) }),
    })

    local current
    local Fill
    local function Action(order, text, fn, hot)
        local b = New("TextButton", {
            Text = "", AutoButtonColor = false, BackgroundTransparency = 1,
            LayoutOrder = order, ZIndex = 22, Parent = grid,
        })
        Shape(b, C.Ink, { Position = UDim2.fromOffset(3, 3), ZIndex = 22 })
        local face = Shape(b, hot and C.Hot or C.Ink2, { ZIndex = 23 })
        Label({
            Text = text, TextColor3 = hot and C.White or C.Ink, TextSize = 19,
            TextXAlignment = Enum.TextXAlignment.Center,
            Size = UDim2.fromScale(1, 1), ZIndex = 24, Parent = b,
        }, F.Display)
        local sc = New("UIScale", { Parent = b })
        b.MouseEnter:Connect(function()
            Paint(face, hot and C.Cherry or C.Ink3, true)
            Tween(sc, Quick, { Scale = 1.03 })
        end)
        b.MouseLeave:Connect(function()
            Paint(face, hot and C.Hot or C.Ink2, true)
            Tween(sc, Quick, { Scale = 1 })
        end)
        b.MouseButton1Click:Connect(function()
            fn()
            task.defer(function() if current then Fill(current) end end)
        end)
    end

    Fill = function(plr)
        current = plr
        for _, c in ipairs(grid:GetChildren()) do
            if c:IsA("GuiObject") then c:Destroy() end
        end
        nameL.Text = string.upper(plr.DisplayName)
        userL.Text = "@" .. plr.Name
        local days = plr.AccountAge
        local joined = os.date("%b %d, %Y", os.time() - days * 86400)
        info[1].Text = Line("USER ID", tostring(plr.UserId))
        info[2].Text = Line("JOINED", joined .. "  ·  " .. days .. " days")
        shot.Image = ""
        task.spawn(function()
            local ok, img = pcall(function()
                return Players:GetUserThumbnailAsync(plr.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size150x150)
            end)
            if ok and current == plr then shot.Image = img end
        end)

        Action(1, "TELEPORT", function() TeleportTo(plr) end, true)
        if spectating == plr then
            Action(2, "STOP VIEW", StopSpectate, true)
        else
            Action(2, "VIEW", function() Spectate(plr) end)
        end
        if riding and riding.plr == plr then
            Action(3, "GET OFF", StopRide, true)
        else
            Action(3, "HEADSIT", function() Ride(plr, "head") end)
            Action(4, "RIDE ON BACK", function() Ride(plr, "back") end)
            Action(5, "STAND", function() Ride(plr, "stand") end)
        end
        Action(6, "COPY AVATAR", function() CopyAvatar(plr) end)
    end

    function Cx.OpenTarget(plr)
        Fill(plr)
        panel.Visible = true
        if CurrentTab ~= "players" then SelectTab("players") end
    end
    back.MouseButton1Click:Connect(function()
        panel.Visible = false
        current = nil
    end)
    -- they left the server: close their profile
    Bind(Players.PlayerRemoving, function(plr)
        if current == plr then
            panel.Visible = false
            current = nil
        end
    end)
end

-- the row's button and PICK both open the TARGET panel now
local function OpenMenu(plr, anchor)
    CloseMenu()
    Cx.OpenTarget(plr)
end

-- PICK: tap or click a player in the world to open their TARGET panel
do
    local GuiService = game:GetService("GuiService")
    local picking = false
    local PickBtn = Tile(PlayersFrame, "PICK", 84, true)
    PickBtn.AnchorPoint = Vector2.new(1, 0)
    PickBtn.Position = UDim2.new(1, -10, 0, 4)

    local function SetPicking(on)
        picking = on
        PickBtn.Text = on and "CANCEL" or "PICK"
        if on then Notify("click a player in the world") end
    end
    PickBtn.MouseButton1Click:Connect(function() SetPicking(not picking) end)

    Bind(UIS.InputBegan, function(input, processed)
        if not picking or processed then return end
        local t = input.UserInputType
        if t ~= Enum.UserInputType.MouseButton1 and t ~= Enum.UserInputType.Touch then return end
        -- the GUI ignores the top bar inset, input positions don't
        local pos = Vector2.new(input.Position.X, input.Position.Y) + GuiService:GetGuiInset()
        local ray = workspace.CurrentCamera:ViewportPointToRay(pos.X, pos.Y)
        local params = RaycastParams.new()
        params.FilterType = Enum.RaycastFilterType.Exclude
        params.FilterDescendantsInstances = { Player.Character }
        local hit = workspace:Raycast(ray.Origin, ray.Direction * 1000, params)
        local model = hit and hit.Instance:FindFirstAncestorOfClass("Model")
        local plr = model and Players:GetPlayerFromCharacter(model)
        if plr and plr ~= Player then
            SetPicking(false)
            OpenMenu(plr, pos)
        end
    end)
end

local thumbCache = {}
local Rows = {} -- [player] = row frame

local function MakeRow(plr)
    local row = New("Frame", {
        BackgroundColor3 = C.Ink2,
        Size = UDim2.new(1, 0, 0, 50),
        Parent = PlayerScroll,
    }, { Round(10) })

    local avatar = New("ImageLabel", {
        Size = UDim2.fromOffset(34, 34),
        Position = UDim2.fromOffset(22, 8),
        BackgroundColor3 = C.Pink2,
        BorderSizePixel = 0,
        ZIndex = 2,
        Parent = row,
    }, { Round(0), New("UIStroke", { Color = C.Hot, Thickness = 1.5 }) })
    task.spawn(function()
        local img = thumbCache[plr.UserId]
        if not img then
            local ok, res = pcall(function()
                return Players:GetUserThumbnailAsync(plr.UserId,
                    Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size48x48)
            end)
            if ok then
                img = res
                thumbCache[plr.UserId] = res
            end
        end
        if img and avatar.Parent then avatar.Image = img end
    end)

    Label({
        Text = string.upper(plr.DisplayName),
        TextColor3 = C.Ink,
        TextSize = 20,
        TextTruncate = Enum.TextTruncate.AtEnd,
        Size = UDim2.new(1, -120, 0, 22),
        Position = UDim2.fromOffset(66, 4),
        ZIndex = 2,
        Parent = row,
    }, F.Display)
    Label({
        Text = "@" .. plr.Name,
        TextColor3 = C.Sub,
        TextSize = 14,
        TextTruncate = Enum.TextTruncate.AtEnd,
        Size = UDim2.new(1, -120, 0, 18),
        Position = UDim2.fromOffset(66, 26),
        ZIndex = 2,
        Parent = row,
    }, F.Body)

    -- the whole row is the button: tap it to open their TARGET panel
    local tap = New("TextButton", {
        Text = "", AutoButtonColor = false, BackgroundTransparency = 1,
        Size = UDim2.fromScale(1, 1), ZIndex = 5, Parent = row,
    })
    Label({ -- a small arrow so it reads as tappable
        Text = ">", TextColor3 = C.Hot, TextSize = 24,
        TextXAlignment = Enum.TextXAlignment.Center,
        AnchorPoint = Vector2.new(1, 0.5), Size = UDim2.fromOffset(24, 30),
        Position = UDim2.new(1, -16, 0.5, 0), ZIndex = 3, Parent = row,
    }, F.Display)
    tap.MouseButton1Click:Connect(function() OpenMenu(plr) end)
    tap.MouseEnter:Connect(function() Tween(row, Quick, { BackgroundColor3 = C.Ink3 }) end)
    tap.MouseLeave:Connect(function() Tween(row, Quick, { BackgroundColor3 = C.Ink2 }) end)
    Rows[plr] = row
    return row
end

-- updates rows in place (no rebuild), so the scroll position stays put
local function RefreshList()
    local q = string.lower(PlayerSearch.Text)
    local list = {}
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= Player then table.insert(list, plr) end
    end
    table.sort(list, function(a, b) return a.DisplayName:lower() < b.DisplayName:lower() end)
    local shown = 0
    for i, plr in ipairs(list) do
        local row = Rows[plr] or MakeRow(plr)
        row.LayoutOrder = i
        local dn, un = string.lower(plr.DisplayName), string.lower(plr.Name)
        local match = q == "" or dn:find(q, 1, true) ~= nil or un:find(q, 1, true) ~= nil
        row.Visible = match
        if match then shown += 1 end
    end
    for plr, row in pairs(Rows) do
        if plr.Parent ~= Players then
            row:Destroy()
            Rows[plr] = nil
        end
    end
    EmptyLabel.Visible = shown == 0
    EmptyLabel.Text = (#list == 0) and "NO ONE ELSE HERE YET" or "NO ONE MATCHES THAT NAME"
end

PlayerSearch:GetPropertyChangedSignal("Text"):Connect(RefreshList)
Bind(Players.PlayerAdded, function()
    task.defer(RefreshList)
end)
Bind(Players.PlayerRemoving, function(plr)
    if spectating == plr then StopSpectate() end
    if riding and riding.plr == plr then StopRide() end
    task.defer(RefreshList)
end)
OnTabOpen["players"] = RefreshList

------------------------------------------------------------
local FrameCamera
do
-- EMOTES page: every emote in one scrolling grid. Each tile on screen plays its
-- emote live; tiles scrolled out of view hand their dancer to the ones coming in,
-- so all 541 can be listed without lag.
------------------------------------------------------------
local EmotesFrame = New("Frame", {
    Name = "emotes",
    BackgroundTransparency = 1,
    Size = UDim2.fromScale(1, 1),
    Visible = false,
    Parent = Body,
})
Pages["emotes"] = { Frame = EmotesFrame }

local _, EmoteSearch = SearchBox(EmotesFrame, "SEARCH EMOTES...", { Size = UDim2.new(0.55, -6, 0, 34) })

local Bar = New("Frame", {
    BackgroundTransparency = 1,
    Size = UDim2.new(0.45, -6, 0, 34),
    Position = UDim2.new(0.55, 6, 0, 0),
    Parent = EmotesFrame,
}, {
    New("UIListLayout", {
        FillDirection = Enum.FillDirection.Horizontal,
        HorizontalAlignment = Enum.HorizontalAlignment.Right,
        VerticalAlignment = Enum.VerticalAlignment.Center,
        Padding = UDim.new(0, 6),
        SortOrder = Enum.SortOrder.LayoutOrder,
    }),
})
local CountLabel = Label({
    Text = "",
    TextColor3 = C.Dim,
    TextSize = 13,
    TextXAlignment = Enum.TextXAlignment.Right,
    Size = UDim2.fromOffset(50, 26),
    LayoutOrder = 0,
    Parent = Bar,
}, F.Bold)
local AllChip = Tile(Bar, "ALL", 46, true)
AllChip.LayoutOrder = 1
local FavChip = Tile(Bar, "FAVS", 54, false)
FavChip.LayoutOrder = 2
local StopBtn = Tile(Bar, "STOP", 54, false)
StopBtn.LayoutOrder = 3

-- speed strip: tap a chip to switch to that mode right away; EDIT opens the
-- settings, where every mode gets its own speed and key
do
    local strip = New("Frame", {
        BackgroundTransparency = 1,
        Size = UDim2.new(1, -8, 0, 30),
        Position = UDim2.fromOffset(0, 40),
        Parent = EmotesFrame,
    }, {
        New("UIListLayout", {
            FillDirection = Enum.FillDirection.Horizontal,
            VerticalAlignment = Enum.VerticalAlignment.Center,
            Padding = UDim.new(0, 5),
            SortOrder = Enum.SortOrder.LayoutOrder,
        }),
    })

    local function ChipText(b)
        return Cx.ModeShort(b.speed) .. " · " .. Cx.KeyLabel(b.key)
    end
    local chips = {}
    local rows = {}
    local function Refresh()
        for i, b in ipairs(Cx.EmoteBinds) do
            if chips[i] then chips[i].Text = ChipText(b) end
            local r = rows[i]
            if r then
                r.name.Text = Cx.ModeName(b.speed)
                r.box.Text = string.format("%g", b.speed)
                r.key.Text = Cx.KeyLabel(b.key)
            end
        end
    end
    for i, b in ipairs(Cx.EmoteBinds) do
        local chip = Tile(strip, ChipText(b), 70, false)
        chip.LayoutOrder = i
        chips[i] = chip
        chip.MouseButton1Click:Connect(function() Cx.SetEmoteSpeed(b.speed) end)
    end
    local editBtn = Tile(strip, "EDIT", 50, true)
    editBtn.LayoutOrder = 99

    -- settings panel, laid over the emote grid
    local panel = New("Frame", {
        BackgroundColor3 = C.Card,
        BorderSizePixel = 0,
        Active = true,
        Size = UDim2.new(1, -8, 1, -78),
        Position = UDim2.fromOffset(0, 76),
        ZIndex = 20,
        Visible = false,
        Parent = EmotesFrame,
    }, { New("UIStroke", { Color = C.Ink, Thickness = 2 }) })
    New("Frame", { -- yellow + pink bar on top, Poppy style
        BackgroundColor3 = C.Hot, BorderSizePixel = 0,
        Size = UDim2.new(1, 0, 0, 4), ZIndex = 21, Parent = panel,
    })
    New("Frame", {
        BackgroundColor3 = C.Pink2, BorderSizePixel = 0,
        Size = UDim2.new(1, 0, 0, 3), Position = UDim2.fromOffset(0, 4), ZIndex = 21, Parent = panel,
    })
    Label({
        Text = "EMOTE SPEED", TextColor3 = C.Hot, TextSize = 26,
        Size = UDim2.new(1, -200, 0, 28), Position = UDim2.fromOffset(14, 12),
        ZIndex = 21, Parent = panel,
    }, F.Display)
    Label({
        Text = "1 = normal  ·  0.5 = half  ·  2 = double  ·  -1 = reverse",
        TextColor3 = C.Sub, TextSize = 13,
        Size = UDim2.new(1, -28, 0, 16), Position = UDim2.fromOffset(14, 42),
        ZIndex = 21, Parent = panel,
    }, F.Bold)
    Label({
        Text = "tap a key to change it  ·  esc cancels  ·  backspace clears",
        TextColor3 = C.Dim, TextSize = 12,
        Size = UDim2.new(1, -28, 0, 15), Position = UDim2.fromOffset(14, 58),
        ZIndex = 21, Parent = panel,
    }, F.Body)
    local done = Tile(panel, "DONE", 66, true)
    done.AnchorPoint = Vector2.new(1, 0)
    done.Position = UDim2.new(1, -12, 0, 14)
    done.ZIndex = 21
    local reset = Tile(panel, "DEFAULTS", 90, false)
    reset.AnchorPoint = Vector2.new(1, 0)
    reset.Position = UDim2.new(1, -86, 0, 14)
    reset.ZIndex = 21

    local list = New("ScrollingFrame", {
        BackgroundTransparency = 1, BorderSizePixel = 0,
        Size = UDim2.new(1, -16, 1, -86), Position = UDim2.fromOffset(8, 80),
        CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ScrollBarThickness = 4, ScrollBarImageColor3 = C.Hot,
        ZIndex = 21, Parent = panel,
    }, {
        New("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }),
        New("UIPadding", { PaddingRight = UDim.new(0, 8) }),
    })

    for i, b in ipairs(Cx.EmoteBinds) do
        -- row: [ MODE NAME ........ | speed [ 1 ] | key [ R ] | TRY ]
        local row = New("Frame", {
            BackgroundColor3 = C.Ink2, BorderSizePixel = 0,
            Size = UDim2.new(1, 0, 0, 42), LayoutOrder = i, ZIndex = 22, Parent = list,
        })
        New("Frame", { -- pink tab on the left edge
            BackgroundColor3 = C.Hot, BorderSizePixel = 0,
            Size = UDim2.new(0, 5, 1, 0), ZIndex = 23, Parent = row,
        })
        local name = Label({
            Text = Cx.ModeName(b.speed), TextColor3 = C.Ink, TextSize = 20,
            TextTruncate = Enum.TextTruncate.AtEnd,
            Size = UDim2.new(0.34, -16, 1, 0), Position = UDim2.fromOffset(14, 0),
            ZIndex = 23, Parent = row,
        }, F.Display)
        local box = New("TextBox", {
            Text = string.format("%g", b.speed),
            PlaceholderText = "1",
            ClearTextOnFocus = false,
            TextColor3 = C.Ink, TextSize = 17,
            BackgroundColor3 = C.White, BorderSizePixel = 0,
            AnchorPoint = Vector2.new(0, 0.5),
            Size = UDim2.new(0.16, 0, 0, 28), Position = UDim2.new(0.34, 0, 0.5, 0),
            ZIndex = 23, Parent = row,
        }, {
            -- Border mode: the outline goes around the box. Without it the stroke was
            -- drawn around the digits themselves, which made them blobby and unreadable
            New("UIStroke", { Color = C.Ink, Thickness = 1.5, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }),
        })
        box.FontFace = F.Bold
        Label({
            Text = "x", TextColor3 = C.Sub, TextSize = 14,
            AnchorPoint = Vector2.new(0, 0.5),
            Size = UDim2.fromOffset(12, 20), Position = UDim2.new(0.5, 4, 0.5, 0),
            ZIndex = 23, Parent = row,
        }, F.Bold)
        local keyBtn = Tile(row, Cx.KeyLabel(b.key), 70, false)
        keyBtn.AnchorPoint = Vector2.new(0, 0.5)
        keyBtn.Position = UDim2.new(0.56, 0, 0.5, 0)
        keyBtn.ZIndex = 23
        local test = Tile(row, "TRY", 50, true)
        test.AnchorPoint = Vector2.new(1, 0.5)
        test.Position = UDim2.new(1, -8, 0.5, 0)
        test.ZIndex = 23
        rows[i] = { name = name, box = box, key = keyBtn }

        box.FocusLost:Connect(function()
            local n = tonumber(box.Text)
            if n and n ~= 0 then
                b.speed = math.clamp(math.floor(n * 100 + 0.5) / 100, -20, 20)
                Cx.SaveEmoteBinds()
            end
            Refresh()
        end)
        keyBtn.MouseButton1Click:Connect(function()
            if Cx.capturing then return end
            Cx.capturing = true
            keyBtn.Text = "PRESS..."
            local conn
            conn = UIS.InputBegan:Connect(function(input)
                if input.UserInputType ~= Enum.UserInputType.Keyboard then return end
                conn:Disconnect()
                local k = input.KeyCode
                if k == Enum.KeyCode.Backspace then
                    b.key = nil
                elseif k ~= Enum.KeyCode.Escape then
                    for _, other in ipairs(Cx.EmoteBinds) do
                        if other ~= b and other.key == k.Name then other.key = nil end
                    end
                    b.key = k.Name
                end
                Cx.SaveEmoteBinds()
                Refresh()
                task.defer(function() Cx.capturing = false end)
            end)
        end)
        test.MouseButton1Click:Connect(function() Cx.SetEmoteSpeed(b.speed) end)
    end

    reset.MouseButton1Click:Connect(function()
        for i, d in ipairs(Cx.EmoteDefaults) do
            Cx.EmoteBinds[i].speed, Cx.EmoteBinds[i].key = d.speed, d.key
        end
        Cx.SaveEmoteBinds()
        Refresh()
        Notify("speed keys back to default")
    end)
    editBtn.MouseButton1Click:Connect(function() panel.Visible = not panel.Visible end)
    done.MouseButton1Click:Connect(function() panel.Visible = false end)
end



local COLS, TILE_H = 5, 112
local EmoteScroll = New("ScrollingFrame", {
    BackgroundTransparency = 1,
    BorderSizePixel = 0,
    Size = UDim2.new(1, 0, 1, -76),
    Position = UDim2.fromOffset(0, 76),
    ScrollBarThickness = 4,
    ScrollBarImageColor3 = C.Hot,
    CanvasSize = UDim2.new(),
    AutomaticCanvasSize = Enum.AutomaticSize.Y,
    ScrollingDirection = Enum.ScrollingDirection.Y,
    Parent = EmotesFrame,
}, {
    New("UIGridLayout", {
        CellSize = UDim2.new(1 / COLS, -6, 0, TILE_H),
        CellPadding = UDim2.fromOffset(6, 6),
        SortOrder = Enum.SortOrder.LayoutOrder,
    }),
    New("UIPadding", { PaddingRight = UDim.new(0, 8), PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 16) }),
})

-- one light default avatar (no accessories, no effects) in pastel colors,
-- built once and cloned per tile: far less lag than copying your full avatar
local DancerTemplate = nil
local function BuildDancerTemplate()
    local _, _, myHum = GetParts()
    local rig = myHum and myHum.RigType or Enum.HumanoidRigType.R15
    local ok, model = pcall(function()
        local d = Instance.new("HumanoidDescription")
        local skin = Color3.fromRGB(255, 224, 233)
        d.HeadColor, d.LeftArmColor, d.RightArmColor = skin, skin, skin
        d.TorsoColor = Color3.fromRGB(255, 120, 175)
        d.LeftLegColor = Color3.fromRGB(255, 186, 212)
        d.RightLegColor = Color3.fromRGB(255, 186, 212)
        return Players:CreateHumanoidModelFromDescription(d, rig)
    end)
    if ok and model then return model end
    -- fallback: your own character
    local char = Player.Character
    if not char then return nil end
    local was = char.Archivable
    char.Archivable = true
    local ok2, clone = pcall(function() return char:Clone() end)
    char.Archivable = was
    return ok2 and clone or nil
end

local function MakeDancer()
    DancerTemplate = DancerTemplate or BuildDancerTemplate()
    if not DancerTemplate then return nil end
    local clone = DancerTemplate:Clone()
    for _, d in ipairs(clone:GetDescendants()) do
        if d:IsA("LuaSourceContainer") or d:IsA("Sound") or d:IsA("ForceField")
            or d:IsA("ParticleEmitter") or d:IsA("Sparkles")
            or MoverClasses[d.ClassName] then
            d:Destroy()
        elseif d:IsA("BasePart") then
            d.Anchored = false
            d.CanCollide = false
            d.LocalTransparencyModifier = 0
        end
    end
    local root = clone:FindFirstChild("HumanoidRootPart")
    if not root then
        clone:Destroy()
        return nil
    end
    root.Anchored = true
    clone:PivotTo(CFrame.new())
    local hum = clone:FindFirstChildOfClass("Humanoid")
    if hum then hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None end
    return clone
end

function FrameCamera(cam, model)
    local root = model:FindFirstChild("HumanoidRootPart")
    local hum = model:FindFirstChildOfClass("Humanoid")
    local tall = 5
    if hum and root and hum.RigType == Enum.HumanoidRigType.R15 then
        tall = hum.HipHeight + root.Size.Y / 2 + 2.2
    end
    local base = root and root.Position or Vector3.zero
    local center = base + Vector3.new(0, tall * 0.5 - (tall - 2.2), 0)
    cam.CFrame = CFrame.lookAt(center + Vector3.new(0, 0.3, -tall * 1.75), center)
end

local Filter
local favMode = false
local matches = {}
local TileByEmote = {} -- [emote id] = tile
local AllTiles = {}

-- A small pool of preview viewports moves between the tiles you can see.
-- The dancer models are built once and reused, and their animations are
-- stepped at 12 fps (a ViewportFrame only redraws when its model moves),
-- so scrolling stays smooth.
local POOL_SIZE = 1 -- only the tile under your mouse plays live
local Pool = {}
local resolving = 0

local function NewPoolEntry()
    local model = MakeDancer()
    if not model then return nil end
    local view = New("ViewportFrame", {
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 1, -26),
        Ambient = Color3.fromRGB(220, 190, 205),
        LightColor = Color3.new(1, 1, 1),
        LightDirection = Vector3.new(-1, -1, -1),
        ZIndex = 2,
    })
    local world = New("WorldModel", { Parent = view })
    local cam = New("Camera", { FieldOfView = 32, Parent = view })
    view.CurrentCamera = cam
    model.Parent = world
    FrameCamera(cam, model)
    local hum = model:FindFirstChildOfClass("Humanoid")
    local animator = hum and (hum:FindFirstChildOfClass("Animator") or New("Animator", { Parent = hum }))
    local entry = { View = view, Model = model, Animator = animator, Time = 0 }
    table.insert(Pool, entry)
    return entry
end

local function StopEntryTrack(entry)
    if entry.Track then
        pcall(function()
            entry.Track:Stop(0)
            entry.Track:Destroy()
        end)
        entry.Track = nil
    end
end

local function ReleaseDancer(t)
    local entry = t.Entry
    if not entry then return end
    StopEntryTrack(entry)
    entry.View.Parent = nil
    entry.Owner = nil
    t.Entry = nil
    if t.Thumb then t.Thumb.Visible = true end
end

local function GiveDancer(t)
    if t.Entry then return end
    local entry
    for _, e in ipairs(Pool) do
        if not e.Owner then entry = e break end
    end
    if not entry and #Pool < POOL_SIZE then entry = NewPoolEntry() end
    if not entry then return end
    entry.Owner = t
    t.Entry = entry
    entry.View.Parent = t.Frame
    t.Pop.Scale = 0.9
    Tween(t.Pop, Pop, { Scale = 1 })
    local e = t.Emote
    task.spawn(function()
        if not AnimCache[tostring(e.id)] then
            -- don't flood roblox with asset loads
            while resolving >= 2 do task.wait(0.05) end
            if entry.Owner ~= t then return end
        end
        resolving += 1
        local id = ResolveAnim(e.id)
        resolving -= 1
        if entry.Owner ~= t then return end
        if not id or not entry.Animator then
            t.Status.Text = "NO PREVIEW"
            return
        end
        local anim = Instance.new("Animation")
        anim.AnimationId = id
        local ok, track = pcall(function() return entry.Animator:LoadAnimation(anim) end)
        if ok and track and entry.Owner == t then
            track.Looped = true
            track:Play(0.1)
            entry.Track = track
            entry.Time = 0
            t.Status.Text = ""
        elseif ok and track then
            track:Destroy()
        end
    end)
end

local function SetStar(t)
    local fav = t.Emote and Favs[tostring(t.Emote.id)] ~= nil
    t.Star.Image = fav and A.star or A.starOutline
    t.Star.ImageColor3 = fav and C.Bubble or C.Dim
end

local function NewTile(e)
    local t = { Emote = e }
    t.Frame = New("TextButton", {
        Text = "",
        AutoButtonColor = false,
        BackgroundColor3 = C.Ink2,
        Parent = EmoteScroll,
    }, { Round(12) })
    t.Pop = New("UIScale", { Parent = t.Frame })
    t.Stroke = New("UIStroke", { Color = C.Hot, Thickness = 0, Parent = t.Frame })
    t.Thumb = New("ImageLabel", {
        BackgroundTransparency = 1,
        ScaleType = Enum.ScaleType.Fit,
        AnchorPoint = Vector2.new(0.5, 0),
        Size = UDim2.new(1, -16, 1, -32),
        Position = UDim2.new(0.5, 0, 0, 4),
        ZIndex = 2,
        Parent = t.Frame,
    })
    -- name band along the bottom of the tile: pink strip, white comic-font name,
    -- centered, shrinks to fit long names instead of being cut off
    local band = New("Frame", {
        BackgroundColor3 = C.Hot,
        BorderSizePixel = 0,
        AnchorPoint = Vector2.new(0, 1),
        Size = UDim2.new(1, 0, 0, 24),
        Position = UDim2.fromScale(0, 1),
        ZIndex = 3,
        Parent = t.Frame,
    }, { Round(12) })
    New("Frame", { -- squares off the band's top corners
        BackgroundColor3 = C.Hot, BorderSizePixel = 0,
        Size = UDim2.new(1, 0, 0, 12), ZIndex = 3, Parent = band,
    })
    local nm = Label({
        Text = string.upper(e.name),
        TextColor3 = C.White,
        TextScaled = true,
        TextXAlignment = Enum.TextXAlignment.Center,
        TextYAlignment = Enum.TextYAlignment.Center,
        AnchorPoint = Vector2.new(0.5, 0.5),
        Size = UDim2.new(1, -10, 1, -6),
        Position = UDim2.fromScale(0.5, 0.5),
        ZIndex = 4,
        Parent = band,
    }, F.Display)
    New("UITextSizeConstraint", { MaxTextSize = 15, MinTextSize = 8, Parent = nm })
    t.Status = Label({
        Text = "",
        TextColor3 = C.Dim,
        TextSize = 12,
        TextXAlignment = Enum.TextXAlignment.Center,
        Size = UDim2.new(1, 0, 0, 18),
        Position = UDim2.fromScale(0, 0.38),
        ZIndex = 3,
        Parent = t.Frame,
    }, F.Bold)
    t.Star = New("ImageButton", {
        BackgroundTransparency = 1,
        Size = UDim2.fromOffset(18, 18),
        Position = UDim2.new(1, -22, 0, 4),
        ZIndex = 4,
        Parent = t.Frame,
    })
    SetStar(t)
    t.Frame.MouseEnter:Connect(function()
        Tween(t.Frame, Quick, { BackgroundColor3 = C.Ink3 })
        Tween(t.Stroke, Quick, { Thickness = 2 })
        Tween(t.Pop, Quick, { Scale = 1.04 })
        -- live preview on the hovered tile only
        for _, entry in ipairs(Pool) do
            if entry.Owner and entry.Owner ~= t then
                entry.Owner.Thumb.Visible = true
                ReleaseDancer(entry.Owner)
            end
        end
        GiveDancer(t)
        t.Thumb.Visible = false
    end)
    t.Frame.MouseLeave:Connect(function()
        Tween(t.Frame, Quick, { BackgroundColor3 = C.Ink2 })
        Tween(t.Stroke, Quick, { Thickness = 0 })
        Tween(t.Pop, Quick, { Scale = 1 })
        ReleaseDancer(t)
        t.Thumb.Visible = true
        t.Status.Text = ""
    end)
    t.Frame.MouseButton1Click:Connect(function()
        t.Pop.Scale = 0.9
        Tween(t.Pop, Pop, { Scale = 1 })
        task.spawn(function()
            local id = ResolveAnim(e.id)
            if id and PlayOnMe(id) then
                Notify("playing " .. e.name)
            else
                Notify("couldn't play " .. e.name)
            end
        end)
    end)
    t.Star.MouseButton1Click:Connect(function()
        local key = tostring(e.id)
        Favs[key] = (not Favs[key]) or nil
        WriteJSON("favorites.json", Favs)
        SetStar(t)
        if favMode then task.defer(function() Filter() end) end
    end)
    TileByEmote[e.id] = t
    table.insert(AllTiles, t)
    return t
end

-- hand dancers to the tiles you can see
local function UpdateVisible()
    if CurrentTab ~= "emotes" then return end
    local top = EmoteScroll.CanvasPosition.Y
    local viewH = EmoteScroll.AbsoluteSize.Y / math.max(FitScale.Scale, 0.01)
    local rowH = TILE_H + 6
    local firstRow = math.floor(top / rowH)
    local lastRow = math.floor((top + viewH) / rowH) + 1 -- load one row ahead
    local want = {}
    for i = firstRow * COLS + 1, math.min(#matches, (lastRow + 1) * COLS) do
        local t = TileByEmote[matches[i].id]
        if t then want[t] = true end
    end
    for _, entry in ipairs(Pool) do
        if entry.Owner and not want[entry.Owner] then ReleaseDancer(entry.Owner) end
    end
    for i = firstRow * COLS + 1, math.min(#matches, (lastRow + 1) * COLS) do
        local t = TileByEmote[matches[i].id]
        if t and t.Thumb.Image == "" then
            t.Thumb.Image = "rbxthumb://type=Asset&id=" .. tostring(t.Emote.id) .. "&w=150&h=150"
        end
    end
end

Filter = function()
    local q = string.lower(EmoteSearch.Text)
    matches = {}
    for _, e in ipairs(EmoteList) do
        local show = (not favMode or Favs[tostring(e.id)])
            and (q == "" or string.lower(e.name):find(q, 1, true))
        local t = TileByEmote[e.id]
        if show then
            table.insert(matches, e)
            t = t or NewTile(e)
            t.Frame.LayoutOrder = #matches
            t.Frame.Visible = true
        elseif t then
            t.Frame.Visible = false
            ReleaseDancer(t)
        end
    end
    CountLabel.Text = #matches .. ""
    EmoteScroll.CanvasPosition = Vector2.zero
    task.defer(UpdateVisible)
end

-- only hand out previews once scrolling settles
local scrollToken = 0
EmoteScroll:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
    scrollToken += 1
    local my = scrollToken
    task.delay(0.15, function()
        if my == scrollToken then UpdateVisible() end
    end)
end)

local searchToken = 0
EmoteSearch:GetPropertyChangedSignal("Text"):Connect(function()
    searchToken += 1
    local my = searchToken
    task.delay(0.25, function()
        if my == searchToken then Filter() end
    end)
end)

local function SetFavMode(on)
    favMode = on
    TileColor(AllChip, on and C.White or C.Hot, on and C.Ink or C.White)
    TileColor(FavChip, on and C.Hot or C.White, on and C.White or C.Ink)
    Filter()
end
AllChip.MouseButton1Click:Connect(function() SetFavMode(false) end)
FavChip.MouseButton1Click:Connect(function() SetFavMode(true) end)
StopBtn.MouseButton1Click:Connect(StopEmote)

local emotesBuilt = false
OnTabOpen["emotes"] = function()
    if not emotesBuilt then
        emotesBuilt = true
        Filter()
    else
        task.defer(UpdateVisible)
    end
end
OnTabClose["emotes"] = function()
    for _, entry in ipairs(Pool) do
        if entry.Owner then ReleaseDancer(entry.Owner) end
    end
end

------------------------------------------------------------
end

do
------------------------------------------------------------
-- ABOUT page (cogwheel)
------------------------------------------------------------
local AboutFrame = New("ScrollingFrame", {
    Name = "about",
    BackgroundTransparency = 1,
    Size = UDim2.fromScale(1, 1),
    CanvasSize = UDim2.new(),
    ScrollBarThickness = 4,
    ScrollBarImageColor3 = C.Hot,
    BorderSizePixel = 0,
    Visible = false,
    Parent = Body,
})
Pages["about"] = { Frame = AboutFrame }

local AboutCard = New("Frame", {
    BackgroundColor3 = C.Blush,
    Size = UDim2.new(1, -10, 1, -6),
    Parent = AboutFrame,
}, { Round(14) })
if A.halftone ~= "" then
    New("ImageLabel", {
        Image = A.halftone,
        ImageColor3 = C.Hot,
        ImageTransparency = 0.8,
        ScaleType = Enum.ScaleType.Tile,
        TileSize = UDim2.fromOffset(40, 40),
        BackgroundTransparency = 1,
        Size = UDim2.fromScale(1, 1),
        Parent = AboutCard,
    }, { Round(14) })
end
local AboutBloom = New("ImageLabel", {
    Image = A.emblem,
    BackgroundTransparency = 1,
    AnchorPoint = Vector2.new(0.5, 0.5),
    Size = UDim2.fromOffset(150, 150),
    Position = UDim2.new(1, -70, 0.5, 0),
    ImageTransparency = 0.15,
    Parent = AboutCard,
})
do
    local t = Label({
        Text = "TOKIMEKI LOADER",
        TextColor3 = C.White,
        TextSize = 44,
        Size = UDim2.fromOffset(320, 50),
        Position = UDim2.fromOffset(20, 26),
        Parent = AboutCard,
    }, F.Display)
    t.TextStrokeColor3 = C.Ink
    t.TextStrokeTransparency = 0
end
Label({
    Text = "MADE BY",
    TextColor3 = C.Hot,
    TextSize = 26,
    Size = UDim2.fromOffset(300, 30),
    Position = UDim2.fromOffset(24, 100),
    Parent = AboutCard,
}, F.Display)
Label({
    Text = "Mochiii",
    TextColor3 = C.Plum,
    TextSize = 50,
    Size = UDim2.fromOffset(320, 54),
    Position = UDim2.fromOffset(22, 126),
    Parent = AboutCard,
}, F.Display)
Shape(AboutCard, C.Hot, { Size = UDim2.fromOffset(190, 44), Position = UDim2.fromOffset(28, 192) })
Shape(AboutCard, C.Plum, { Size = UDim2.fromOffset(190, 44), Position = UDim2.fromOffset(24, 188), ZIndex = 2 })
Label({
    Text = "CREATED",
    TextColor3 = C.Bubble,
    TextSize = 13,
    TextXAlignment = Enum.TextXAlignment.Center,
    Size = UDim2.fromOffset(190, 16),
    Position = UDim2.fromOffset(24, 191),
    ZIndex = 3,
    Parent = AboutCard,
}, F.Bold)
Label({
    Text = "DEC 21, 2026",
    TextColor3 = C.White,
    TextSize = 20,
    TextXAlignment = Enum.TextXAlignment.Center,
    Size = UDim2.fromOffset(190, 22),
    Position = UDim2.fromOffset(24, 207),
    ZIndex = 3,
    Parent = AboutCard,
}, F.Display)

-- version badge beside "created"
Shape(AboutCard, C.Hot, { Size = UDim2.fromOffset(150, 44), Position = UDim2.fromOffset(236, 192) })
Shape(AboutCard, C.Ink, { Size = UDim2.fromOffset(150, 44), Position = UDim2.fromOffset(232, 188), ZIndex = 2 })
Label({
    Text = "VERSION",
    TextColor3 = C.Bubble,
    TextSize = 13,
    TextXAlignment = Enum.TextXAlignment.Center,
    Size = UDim2.fromOffset(150, 16),
    Position = UDim2.fromOffset(232, 191),
    ZIndex = 3,
    Parent = AboutCard,
}, F.Bold)
Label({
    Text = "V" .. Cx.version,
    TextColor3 = C.White,
    TextSize = 20,
    TextXAlignment = Enum.TextXAlignment.Center,
    Size = UDim2.fromOffset(150, 22),
    Position = UDim2.fromOffset(232, 207),
    ZIndex = 3,
    Parent = AboutCard,
}, F.Display)

OnTabOpen["about"] = function()
    AboutFrame.CanvasPosition = Vector2.zero
    AboutBloom.Rotation = -40
    Tween(AboutBloom, TweenInfo.new(0.8, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Rotation = 0 })
end
GearBtn.MouseButton1Click:Connect(function()
    SelectTab(CurrentTab == "about" and "home" or "about")
end)

end

task.wait()
-- side column, top to bottom
AddTab("home", 0)
AddTab("protect", 1)
AddTab("character", 2)
AddTab("players", 3)
AddTab("emotes", 4)
AddTab("shaders", 5)
AddTab("misc", 6)
AddTab("about", 7)

------------------------------------------------------------
-- Main loops
------------------------------------------------------------
local BadStates = {
    [Enum.HumanoidStateType.FallingDown] = true,
    [Enum.HumanoidStateType.Ragdoll] = true,
    [Enum.HumanoidStateType.Physics] = true,
    [Enum.HumanoidStateType.PlatformStanding] = true,
}

local function GetJumpVelocity(hum)
    if hum.UseJumpPower then return hum.JumpPower end
    return math.sqrt(2 * workspace.Gravity * hum.JumpHeight)
end

-- sitting counts as: a real Seat, the Sit flag, or your body welded to furniture
-- (this game seats people with its own welds, so SeatPart alone misses it)
local seatCheckAt, seatCache = 0, false
local function IsSitting(char, root, hum)
    if hum.SeatPart or hum.Sit then return true end
    if root.Anchored and root ~= fc.anchored then
        -- held in place right next to a chair: that's the game sitting you down
        if Cx.overlapFor ~= char then
            Cx.overlapFor = char
            Cx.overlap.FilterDescendantsInstances = { char }
        end
        if tick() >= (Cx.chairAt or 0) then
            Cx.chairAt = tick() + 0.2
            Cx.nearChair = false
            for _, p in ipairs(workspace:GetPartBoundsInRadius(root.Position, 4, Cx.overlap)) do
                if p:IsA("Seat") or p:IsA("VehicleSeat") or (IsFurniture(p)
                    and not p:FindFirstAncestorOfClass("Tool")) then
                    Cx.nearChair = true
                    break
                end
            end
        end
        return Cx.nearChair
    end
    if tick() < seatCheckAt then return seatCache end
    seatCheckAt = tick() + 0.2
    seatCache = false
    if not root:IsDescendantOf(workspace) then return false end
    local ok, parts = pcall(function() return root:GetConnectedParts(true) end)
    if ok then
        for _, p in ipairs(parts) do
            if not p:IsDescendantOf(char) and IsFurniture(p) then
                seatCache = true
                break
            end
        end
    end
    return seatCache
end

Cx.IsSitting = IsSitting -- the shield's health loop further up needs it too

local function Clamp(root, hum)
    if not (S.Shield or S.AntiFling) then return false end
    local v = root.AssemblyLinearVelocity
    local w = root.AssemblyAngularVelocity
    local maxUp = GetJumpVelocity(hum) * 1.15 + 10
    local maxSide = hum.WalkSpeed * 1.4 + 20
    local horizontal = Vector3.new(v.X, 0, v.Z).Magnitude
    local tumble = Vector3.new(w.X, 0, w.Z).Magnitude

    if v.Y > maxUp or horizontal > maxSide or tumble > 40 then
        root.AssemblyLinearVelocity = Vector3.new(0, math.min(v.Y, 0), 0)
        root.AssemblyAngularVelocity = Vector3.zero
        if lastSafeCFrame then root.CFrame = lastSafeCFrame end
        return true
    end
    return false
end

Cx.overlap = OverlapParams.new() -- kept in Cx: the main chunk is at its 200-local limit
Cx.overlap.FilterType = Enum.RaycastFilterType.Exclude

-- new threats appearing (thrown fish, placed bombs, laser beams)
Bind(workspace.DescendantAdded, function(obj)
    if S.Shield then
        if obj:IsA("Explosion") then
            obj.BlastPressure = 0
            obj.DestroyJointRadiusPercent = 0
        elseif obj:IsA("BasePart") then
            task.defer(function()
                if not obj.Parent then return end
                if IsThreat(obj) then Ghost(obj) elseif Cx.IsDamagePart(obj) then Cx.NoTouch(obj) end
            end)
        end
    end
end)

-- before physics
Bind(RunService.Stepped, Cx.Timed(function()
    local char, root, hum = GetParts()
    if not char then return end

    local phasing = riding ~= nil or tick() < phaseUntil
    if phasing or S.Shield then
        local body = Cx.Body(char)
        local sitting = S.Shield and IsSitting(char, root, hum)
        for _, d in ipairs(body.parts) do
            if phasing and d.CanCollide then d.CanCollide = false end
            if S.Shield and not sitting and d.Anchored and d ~= fc.anchored then d.Anchored = false end
        end
        if S.Shield then
            for _, d in ipairs(body.others) do
                if MoverClasses[d.ClassName] then
                    if d.Parent and not d:GetAttribute("CherryOwn") then d:Destroy() end
                elseif d:IsA("Motor6D") then
                    if not d.Enabled then d.Enabled = true end
                elseif d.Enabled then
                    d.Enabled = false
                end
            end
        end
    end

    if S.Shield and os.clock() >= (Cx.nearAt or 0) then
        Cx.nearAt = os.clock() + 0.03
        -- anything flying at you passes through
        if Cx.overlapFor ~= char then
            Cx.overlapFor = char
            Cx.overlap.FilterDescendantsInstances = { char }
        end
        for _, p in ipairs(workspace:GetPartBoundsInRadius(root.Position, 12, Cx.overlap)) do
            if not Ghosted[p] and not p.Anchored
                and (p.AssemblyLinearVelocity.Magnitude > 10 or IsThreat(p)) then
                local model = p:FindFirstAncestorOfClass("Model")
                local isBody = model and model:FindFirstChildOfClass("Humanoid")
                    and not p:FindFirstAncestorOfClass("Tool")
                if not isBody then Ghost(p) end
            end
        end
    end

    if S.AntiFling then
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= Player and plr.Character then
                for _, part in ipairs(Cx.Body(plr.Character).parts) do
                    if part.CanCollide then
                        part.CanCollide = false
                        NoCollided[part] = true
                    end
                end
            end
        end
    end

    -- fly moves you faster than walking, so the speed clamp sits out while you fly
    if (S.Shield or S.AntiFling) and not riding and not Cx.flying and not fc.anchored
        and not IsSitting(char, root, hum) then
        Clamp(root, hum)
    end
end))

-- after physics
local slowTimer = 0
Bind(RunService.Heartbeat, Cx.Timed(function(dt)
    if spectating then
        if not spectating.Parent then
            StopSpectate()
        elseif not S.Freecam then
            local th = spectating.Character and spectating.Character:FindFirstChildOfClass("Humanoid")
            local cam = workspace.CurrentCamera
            if th and cam.CameraSubject ~= th then cam.CameraSubject = th end
        end
    end


    local char, root, hum = GetParts()
    if not char then return end


    -- riding on someone
    if riding then
        local tchar = riding.plr.Character
        local troot = tchar and tchar:FindFirstChild("HumanoidRootPart")
        if troot then
            local target
            if riding.mode == "head" then
                local head = tchar:FindFirstChild("Head")
                local top = head and (head.Position + Vector3.new(0, head.Size.Y / 2 + 1.4, 0))
                    or (troot.Position + Vector3.new(0, 4.5, 0))
                target = CFrame.new(top) * (troot.CFrame - troot.Position)
            elseif riding.mode == "stand" then
                target = troot.CFrame * CFrame.new(-3, 0, 0)
            else
                target = troot.CFrame * CFrame.new(0, 0.6, 1.4) * CFrame.Angles(0, math.pi, 0)
            end
            root.CFrame = target
            root.AssemblyLinearVelocity = troot.AssemblyLinearVelocity
            root.AssemblyAngularVelocity = Vector3.zero
            if riding.mode ~= "stand" and not hum.Sit then hum.Sit = true end
        end
        return
    end

    if fc.anchored or Cx.flying or IsSitting(char, root, hum) then return end

    local acted = Clamp(root, hum)
    if not acted and hum.FloorMaterial ~= Enum.Material.Air and hum.FloorMaterial ~= Enum.Material.Water
        and hum:GetState() ~= Enum.HumanoidStateType.Swimming then
        lastSafeCFrame = root.CFrame
    end

    if S.Shield then
        if hum.PlatformStand then hum.PlatformStand = false end
        if BadStates[hum:GetState()] then
            hum:ChangeState(Enum.HumanoidStateType.GettingUp)
        end
        local cf = root.CFrame
        if cf.UpVector.Y < 0.8 then
            local look = Vector3.new(cf.LookVector.X, 0, cf.LookVector.Z)
            if look.Magnitude < 0.1 then look = Vector3.new(0, 0, -1) end
            root.CFrame = CFrame.lookAt(cf.Position, cf.Position + look.Unit)
            root.AssemblyAngularVelocity = Vector3.zero
        end

        slowTimer += dt
        if slowTimer > 0.2 then
            slowTimer = 0
            BreakForeignJoints(true)
            RestoreSizes()
            if not mirror then RestoreLook() end
            if not resetting then RepairJoints(char) end
            if hum.Health < hum.MaxHealth and not resetting then hum.Health = hum.MaxHealth end
        end
    end
end))

------------------------------------------------------------
-- Cleanup / unload
------------------------------------------------------------
local function Cleanup()
    Alive = false
    pcall(function() RunService:UnbindFromRenderStep("TokiMekiMouse") end)
    pcall(function() RunService:UnbindFromRenderStep("CherryResetHide") end)
    StopRide()
    StopSpectate()
    if S.Freecam then StopFreecam() end
    Cx.StopFly()
    Cx.walk, Cx.jump = nil, nil
    Cx.SetVoidSafe(false)
    Cx.ApplyGod(nil)
    if Cx.RemoveTpTool then pcall(Cx.RemoveTpTool) end
    if Cx.RemovePlatform then pcall(Cx.RemovePlatform) end
    if S.Shaders then pcall(env.CherryLoader_Shaders, false) end
    env.CherryLoader_Shaders = nil
    StopEmote()
    StopMirror()
    if copiedTemplate then copiedTemplate:Destroy() end
    if cacheDirty then WriteJSON("animcache.json", AnimCache) end
    for _, c in ipairs(Connections) do pcall(function() c:Disconnect() end) end
    for _, c in ipairs(CharConnections) do pcall(function() c:Disconnect() end) end
    table.clear(Connections)
    table.clear(CharConnections)
    for k in pairs(S) do S[k] = false end
    RestoreCollisions()
    RestoreMyTouch()
    RestoreThreats()
    local _, _, hum = GetParts()
    if hum then ApplyFallStates(hum, false) end
    if GUI then GUI:Destroy() end
    env.CherryLoader_Cleanup = nil
    env.CherryLoader_SelectTab = nil
end
env.CherryLoader_Cleanup = Cleanup
env.CherryLoader_SelectTab = SelectTab -- lets you switch tabs from the executor
-- the beam: used by the intro and by the goodbye, Persona all-out-attack style.
--  1. impact frames (black, white), the screen darkens
--  2. a giant faded "TOKIMEKI" scrolls behind, halftone panel + slash slam in
--  3. the pink energy beam cuts across: white-hot core, double yellow edge,
--     speed lines, and hearts floating up out of it
--  4. the emblem comes in HUGE on the left side, tilted, half off the screen, with a
--     it pops in; on impact: black/white impact frames,
--     a beating heart behind it, heart shockwaves, hearts flying out, big screen shake
--  5. the small line fades in, the name slams down letter by letter on ransom cards
--  7. exit: the beam flares to fill the screen, shutters slam shut and open on the game
-- opts: small, big (text), hold (seconds)
function Cx.BeamShow(opts)
    local ease = function(t, style, dir)
        return TweenInfo.new(t, style or Enum.EasingStyle.Quint, dir or Enum.EasingDirection.Out)
    end
    local cam = workspace.CurrentCamera
    local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
    local k = math.clamp(vp.Y / 720, 0.75, 2)
    local TILT = -7
    local alive = true

    local root = New("Frame", {
        BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 50, Parent = GUI,
    })
    local layer = New("Frame", { -- everything that shakes
        BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 50, Parent = root,
    })
    local function Shake(power, steps)
        task.spawn(function()
            for i = 1, steps do
                local a = math.max(1, math.floor(power * (steps - i + 1) / steps))
                layer.Position = UDim2.fromOffset(math.random(-a, a), math.random(-a, a))
                task.wait(0.02)
            end
            layer.Position = UDim2.new()
        end)
    end
    local impact = New("Frame", {
        BackgroundColor3 = C.Ink, BackgroundTransparency = 1, BorderSizePixel = 0,
        Size = UDim2.fromScale(1, 1), ZIndex = 80, Parent = root,
    })
    local function Impact()
        -- two hard frames, black then white, then a fast fade: the anime "hit" look
        impact.BackgroundColor3 = C.Ink
        impact.BackgroundTransparency = 0
        task.wait(0.04)
        impact.BackgroundColor3 = Color3.new(1, 1, 1)
        task.wait(0.04)
        Tween(impact, ease(0.3), { BackgroundTransparency = 1 })
    end

    local dim = New("Frame", {
        BackgroundColor3 = C.Ink, BackgroundTransparency = 1, BorderSizePixel = 0,
        Size = UDim2.fromScale(1.1, 1.1), Position = UDim2.fromScale(-0.05, -0.05),
        ZIndex = 50, Parent = layer,
    })
    Tween(dim, ease(0.35), { BackgroundTransparency = 0.25 })
    task.spawn(Impact)

    -- 2. giant faded word + panels
    for row = 0, 2 do
        local w = Label({
            Text = string.rep("TOKIMEKI  ", 8), TextColor3 = (row == 1) and C.Pink2 or C.Hot,
            TextTransparency = 1, TextSize = math.floor(110 * k),
            AnchorPoint = Vector2.new(0, 0.5),
            Size = UDim2.new(4, 0, 0, math.floor(120 * k)),
            Position = UDim2.new(row % 2 == 0 and -0.3 or -1.6, 0, 0.18 + row * 0.32, 0),
            Rotation = TILT, ZIndex = 50, Parent = layer,
        }, F.Display)
        Tween(w, ease(0.5), { TextTransparency = 0.84 })
        Tween(w, TweenInfo.new(6, Enum.EasingStyle.Linear), {
            Position = w.Position + UDim2.fromScale(row % 2 == 0 and -0.6 or 0.6, 0),
        })
    end
    local panel
    if A.halftone ~= "" then
        panel = New("ImageLabel", {
            Image = A.halftone, ImageColor3 = C.Pink2, ImageTransparency = 0.2,
            ScaleType = Enum.ScaleType.Tile, TileSize = UDim2.fromOffset(30, 30),
            BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5),
            Size = UDim2.fromScale(0.6, 1.8), Position = UDim2.fromScale(1.7, 0.5),
            Rotation = 16, ZIndex = 52, Parent = layer,
        })
        Tween(panel, ease(0.4, Enum.EasingStyle.Quart), { Position = UDim2.fromScale(0.9, 0.5) })
    end
    local slash = New("Frame", {
        BackgroundColor3 = C.Ink, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5),
        Size = UDim2.new(0.3, 0, 1.9, 0), Position = UDim2.fromScale(-0.7, 0.5),
        Rotation = 16, ZIndex = 52, Parent = layer,
    })
    New("Frame", { BackgroundColor3 = C.Hot, BorderSizePixel = 0,
        Size = UDim2.new(0.14, 0, 1, 0), Position = UDim2.fromScale(0.86, 0), ZIndex = 52, Parent = slash })
    New("Frame", { BackgroundColor3 = C.Pink2, BorderSizePixel = 0,
        Size = UDim2.new(0.04, 0, 1, 0), Position = UDim2.fromScale(0.78, 0), ZIndex = 52, Parent = slash })
    Tween(slash, ease(0.4, Enum.EasingStyle.Quart), { Position = UDim2.fromScale(0.08, 0.5) })

    -- 3. the beam
    local H = math.floor(210 * k)
    local beam = New("Frame", {
        BackgroundColor3 = C.Hot, BorderSizePixel = 0,
        AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.new(1.7, 0, 0, 0), Rotation = TILT, ZIndex = 53, Parent = layer,
    })
    -- persona coloring: flat, hard-edged bands, no soft glow.
    -- light pink band on top, a solid white core, a black line under it
    New("Frame", {
        BackgroundColor3 = C.Pink2, BorderSizePixel = 0,
        Size = UDim2.fromScale(1, 0.14), Position = UDim2.fromScale(0, 0.12),
        ZIndex = 54, Parent = beam,
    })
    local core = New("Frame", {
        BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0,
        AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromScale(1, 0.2), ZIndex = 54, Parent = beam,
    })
    New("Frame", {
        BackgroundColor3 = C.Ink, BorderSizePixel = 0,
        Size = UDim2.fromScale(1, 0.045), Position = UDim2.fromScale(0, 0.66),
        ZIndex = 54, Parent = beam,
    })
    -- the core thumps a little, in hard steps like a comic panel
    task.spawn(function()
        local big = false
        while alive and root.Parent do
            big = not big
            core.Size = UDim2.fromScale(1, big and 0.24 or 0.2)
            task.wait(0.12)
        end
    end)
    local edges = {}
    -- thick black outline right on the beam, a white line outside it
    for _, spec in ipairs({ { -1, C.Ink, 9, 4 }, { 1, C.Ink, 9, 4 }, { -1, C.White, 3, 13 }, { 1, C.White, 3, 13 } }) do
        local e = New("Frame", {
            BackgroundColor3 = spec[2], BorderSizePixel = 0,
            AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.new(0, 0, 0, spec[3]), Rotation = TILT, ZIndex = 55, Parent = layer,
        })
        Tween(e, ease(0.45), {
            Size = UDim2.new(1.7, 0, 0, spec[3]),
            Position = UDim2.new(0.5, 0, 0.5, spec[1] * (H / 2 + spec[4])),
        })
        table.insert(edges, e)
    end
    Tween(beam, ease(0.38), { Size = UDim2.new(1.7, 0, 0, H) })

    -- persona layers on the beam:
    -- a black band offset behind it, a thin white one behind that (comic panel depth)
    for _, spec in ipairs({ { C.White, 46, 18 }, { C.Ink, 30, 10 } }) do
        local back = New("Frame", {
            BackgroundColor3 = spec[1], BorderSizePixel = 0,
            AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, spec[3]),
            Size = UDim2.new(1.7, 0, 0, 0), Rotation = TILT, ZIndex = 52, Parent = layer,
        })
        Tween(back, ease(0.42), { Size = UDim2.new(1.7, 0, 0, H + spec[2]) })
    end
    -- halftone dots inside the beam, sliding along it
    if A.halftone ~= "" then
        local dots = New("ImageLabel", {
            Image = A.halftone, ImageColor3 = C.Ink, ImageTransparency = 0.7,
            ScaleType = Enum.ScaleType.Tile, TileSize = UDim2.fromOffset(18, 18),
            BackgroundTransparency = 1, Size = UDim2.fromScale(1.3, 1),
            Position = UDim2.fromScale(0, 0), ZIndex = 54, Parent = beam,
        }, {
            New("UIGradient", {
                Rotation = 90,
                Transparency = NumberSequence.new({
                    NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(0.35, 1),
                    NumberSequenceKeypoint.new(0.65, 1), NumberSequenceKeypoint.new(1, 0.2),
                }),
            }),
        })
        Tween(dots, TweenInfo.new(4, Enum.EasingStyle.Linear), { Position = UDim2.fromScale(-0.3, 0) })
    end
    -- a white glint sweeps along the beam again and again
    task.spawn(function()
        task.wait(0.5)
        while alive and root.Parent do
            local glint = New("Frame", {
                BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0,
                Size = UDim2.new(0, math.floor(70 * k), 1, 0), Position = UDim2.fromScale(-0.05, 0),
                ZIndex = 55, Parent = beam,
            }, {
                New("UIGradient", {
                    Transparency = NumberSequence.new({
                        NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0.25),
                        NumberSequenceKeypoint.new(1, 1),
                    }),
                }),
            })
            Tween(glint, TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut), { Position = UDim2.fromScale(1, 0) })
            task.delay(0.6, function() glint:Destroy() end)
            task.wait(0.9)
        end
    end)

    -- speed lines inside the beam
    task.spawn(function()
        while alive and root.Parent do
            local w = math.random(140, 420)
            local line = New("Frame", {
                BackgroundColor3 = (math.random() < 0.6) and Color3.new(1, 1, 1) or C.Pink2,
                BackgroundTransparency = math.random() * 0.4, BorderSizePixel = 0,
                AnchorPoint = Vector2.new(0, 0.5),
                Size = UDim2.fromOffset(w, math.random(1, 4)),
                Position = UDim2.new(1.05, 0, math.random(5, 95) / 100, 0),
                ZIndex = 56, Parent = beam,
            })
            Tween(line, TweenInfo.new(0.2 + math.random() * 0.18, Enum.EasingStyle.Linear), {
                Position = UDim2.new(-0.3, -w, line.Position.Y.Scale, 0),
            })
            task.delay(0.5, function() line:Destroy() end)
            task.wait(0.05)
        end
    end)

    -- hearts float up out of the beam, pop and fade
    task.spawn(function()
        task.wait(0.35)
        while alive and root.Parent do
            if A.heart ~= "" then
                local sz = math.random(16, 44) * k
                local x = math.random(8, 92) / 100
                local h = New("ImageLabel", {
                    Image = ({ A.heartHot, A.heartWhite, A.heartPink, A.heartHot })[math.random(1, 4)],
                    ImageColor3 = Color3.new(1, 1, 1),
                    ImageTransparency = 0.05, BackgroundTransparency = 1,
                    AnchorPoint = Vector2.new(0.5, 0.5),
                    Position = UDim2.new(x, 0, 0.5, (math.random() - 0.5) * H * 0.8),
                    Size = UDim2.fromOffset(2, 2), Rotation = math.random(-25, 25),
                    ZIndex = 57, Parent = layer,
                })
                Tween(h, ease(0.25, Enum.EasingStyle.Back), { Size = UDim2.fromOffset(sz, sz) })
                Tween(h, TweenInfo.new(1.1, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), {
                    Position = h.Position + UDim2.fromOffset(math.random(-40, 40), -math.random(90, 200) * k),
                    Rotation = h.Rotation + math.random(-30, 30),
                })
                task.delay(0.7, function()
                    Tween(h, ease(0.4), { ImageTransparency = 1, Size = UDim2.fromOffset(sz * 1.4, sz * 1.4) })
                end)
                task.delay(1.2, function() h:Destroy() end)
            end
            task.wait(0.11)
        end
    end)
    -- 4. the emblem: huge, on the left side, tilted, half off the screen
    local ES = math.floor(340 * k)
    local pos = UDim2.new(0, math.floor(ES * 0.5 + 40 * k), 0.5, math.floor(10 * k))
    local emblem
    if A.emblem ~= "" then
        local burst
        if A.heart ~= "" then
            burst = New("ImageLabel", {
                Image = A.heartHot, ImageColor3 = Color3.new(1, 1, 1), ImageTransparency = 1,
                BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = pos,
                Size = UDim2.fromOffset(ES * 1.5, ES * 1.5), Rotation = -18, ZIndex = 60, Parent = layer,
            })
            -- heartbeat: two quick beats, a rest, again
            task.spawn(function()
                task.wait(0.7)
                local beat = New("UIScale", { Parent = burst })
                while alive and burst.Parent do
                    Tween(beat, TweenInfo.new(0.09, Enum.EasingStyle.Quad), { Scale = 1.12 })
                    task.wait(0.1)
                    Tween(beat, TweenInfo.new(0.12, Enum.EasingStyle.Quad), { Scale = 1 })
                    task.wait(0.14)
                    Tween(beat, TweenInfo.new(0.09, Enum.EasingStyle.Quad), { Scale = 1.08 })
                    task.wait(0.1)
                    Tween(beat, TweenInfo.new(0.2, Enum.EasingStyle.Quad), { Scale = 1 })
                    task.wait(0.45)
                end
            end)
        end
        -- the emblem just pops in: no roll, no spin
        emblem = New("ImageLabel", {
            Image = A.emblem, BackgroundTransparency = 1,
            AnchorPoint = Vector2.new(0.5, 0.5), Position = pos,
            Size = UDim2.fromOffset(ES, ES), Rotation = -8, ZIndex = 62, Parent = layer,
        })
        local popScale = New("UIScale", { Scale = 0, Parent = emblem })
        task.delay(0.12, function()
            Tween(popScale, ease(0.4, Enum.EasingStyle.Back), { Scale = 1 })
            task.wait(0.4)
            if not alive then return end
            task.spawn(Impact)
            Shake(16 * k, 14)
            if burst then
                burst.Size = UDim2.fromOffset(ES * 0.4, ES * 0.4)
                Tween(burst, ease(0.45, Enum.EasingStyle.Back), { ImageTransparency = 0.1, Size = UDim2.fromOffset(ES * 1.5, ES * 1.5) })
            end
            for n = 1, 3 do
                local ring = New("ImageLabel", {
                    Image = ({ A.heartPink, A.heartWhite, A.heartHot })[n], ImageColor3 = Color3.new(1, 1, 1), ImageTransparency = 0.2,
                    BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5),
                    Position = pos, Size = UDim2.fromOffset(60, 60), ZIndex = 59, Parent = layer,
                })
                local r = math.floor((1000 - n * 180) * k)
                task.delay((n - 1) * 0.07, function()
                    Tween(ring, ease(0.6), { Size = UDim2.fromOffset(r, r), ImageTransparency = 1 })
                end)
                task.delay(0.8, function() ring:Destroy() end)
            end
            if A.heart ~= "" then
                for n = 1, 16 do
                    local ang = math.rad(n * 22.5 + math.random(-10, 10))
                    local dist = math.random(220, 380) * k
                    local sz = math.random(20, 40) * k
                    local sparkle = New("ImageLabel", {
                        Image = (n % 2 == 0) and A.heartWhite or A.heartHot, ImageColor3 = Color3.new(1, 1, 1),
                        BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5),
                        Position = pos, Size = UDim2.fromOffset(4, 4),
                        Rotation = math.random(-25, 25), ZIndex = 63, Parent = layer,
                    })
                    Tween(sparkle, ease(0.5, Enum.EasingStyle.Back), {
                        Position = pos + UDim2.fromOffset(math.cos(ang) * dist, math.sin(ang) * dist),
                        Size = UDim2.fromOffset(sz, sz), Rotation = sparkle.Rotation + math.random(-20, 20),
                    })
                    task.delay(0.8 + math.random() * 0.6, function()
                        Tween(sparkle, ease(0.3), { ImageTransparency = 1, Size = UDim2.fromOffset(2, 2) })
                    end)
                end
            end

        end)
    end

    -- 5. text, pushed right so it clears the emblem
    local textX = math.floor(150 * k)
    local small = Label({
        Text = opts.small or "", TextColor3 = C.Ink, TextSize = math.floor(21 * k),
        TextXAlignment = Enum.TextXAlignment.Center, TextTransparency = 1,
        AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, textX, 0.5, -math.floor(60 * k)),
        Size = UDim2.fromOffset(math.floor(640 * k), math.floor(26 * k)), Rotation = TILT, ZIndex = 64, Parent = layer,
    }, F.Bold)

    local word = opts.big or ""
    local CARD_W, CARD_H = math.floor(44 * k), math.floor(64 * k)
    local cardsRow = New("Frame", {
        BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, textX, 0.5, (opts.small or "") == "" and 0 or math.floor(14 * k)),
        Size = UDim2.fromOffset(#word * (CARD_W + 6), CARD_H * 1.4), Rotation = TILT,
        ZIndex = 64, Parent = layer,
    }, {
        New("UIListLayout", {
            FillDirection = Enum.FillDirection.Horizontal,
            HorizontalAlignment = Enum.HorizontalAlignment.Center,
            VerticalAlignment = Enum.VerticalAlignment.Center,
            SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 2),
        }),
    })
    local palette = {
        { C.Hot, C.White }, { C.Ink, C.Hot }, { C.White, C.Hot }, { C.Pink2, C.Ink },
        { C.Ink, C.White }, { C.Hot, C.Ink },
    }

    task.wait(0.55)
    Tween(small, ease(0.3), { TextTransparency = 0, Position = small.Position + UDim2.fromOffset(0, -4) })
    local idx = 0
    -- persona ransom note: every card is a different shape, size and tilt,
    -- and the first letter of each word is bigger
    local SHAPES = {}
    for _, img in ipairs({ A.slant, A.cut1, A.cut2, A.cut3 }) do
        if img ~= "" then table.insert(SHAPES, img) end
    end
    for i = 1, #word do
        local ch = word:sub(i, i)
        local first = (i == 1) or word:sub(i - 1, i - 1) == " "
        local sw = first and 1.3 or (0.82 + math.random() * 0.36)
        local sh = first and 1.22 or (0.78 + math.random() * 0.34)
        local holder = New("Frame", {
            BackgroundTransparency = 1, LayoutOrder = i,
            Size = UDim2.fromOffset(ch == " " and math.floor(CARD_W * 0.45) or math.floor(CARD_W * sw), CARD_H),
            ZIndex = 64, Parent = cardsRow,
        })
        if ch ~= " " then
            idx += 1
            local pal = palette[math.random(1, #palette)]
            local rot = math.random(-13, 13)
            local lift = math.floor(math.random(-9, 9) * k)
            local img = SHAPES[math.random(1, math.max(#SHAPES, 1))]
            local inner = New("Frame", { -- the card drops in from above
                BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5),
                Size = UDim2.fromScale(1, sh),
                Position = UDim2.new(0.5, 0, 0.5, -math.floor(140 * k)), ZIndex = 64, Parent = holder,
            })
            local function Card(color, offset, z)
                if img then
                    return New("ImageLabel", {
                        Image = img, ImageColor3 = color, BackgroundTransparency = 1,
                        ScaleType = Enum.ScaleType.Stretch, AnchorPoint = Vector2.new(0.5, 0.5),
                        Size = UDim2.fromScale(1, 1), Position = UDim2.new(0.5, offset, 0.5, offset),
                        ZIndex = z, Parent = inner,
                    })
                end
                return Shape(inner, color, {
                    Size = UDim2.fromScale(1, 1), AnchorPoint = Vector2.new(0.5, 0.5),
                    Position = UDim2.new(0.5, offset, 0.5, offset), ZIndex = z,
                })
            end
            local shadow = Card(C.Ink, 4, 64)
            local card = Card(pal[1], 0, 65)
            shadow.Rotation, card.Rotation = rot - 40, rot - 40
            Label({
                Text = ch, TextColor3 = pal[2],
                TextSize = math.floor((first and 56 or (38 + math.random(0, 12))) * k),
                TextXAlignment = Enum.TextXAlignment.Center,
                Size = UDim2.fromScale(1, 1), Rotation = rot * 0.5 + math.random(-4, 4), ZIndex = 66, Parent = inner,
            }, F.Display)
            local drop = ease(0.22, Enum.EasingStyle.Back)
            Tween(inner, drop, { Position = UDim2.new(0.5, 0, 0.5, lift) })
            Tween(card, drop, { Rotation = rot })
            Tween(shadow, drop, { Rotation = rot })
            if idx % 3 == 0 then Shake(4 * k, 4) end
            task.wait(0.04)
        end
    end
    task.wait(0.15)
    Shake(9 * k, 10)
    task.wait(opts.hold or 1)

    -- 7. exit: the beam flares to fill the screen, shutters slam shut, then open
    Tween(beam, ease(0.22, Enum.EasingStyle.Quart, Enum.EasingDirection.In), { Size = UDim2.new(1.7, 0, 1.6, 0) })
    Tween(core, ease(0.22, Enum.EasingStyle.Quart, Enum.EasingDirection.In), { Size = UDim2.fromScale(1, 0.9) })
    task.wait(0.18)
    local left = New("Frame", {
        BackgroundColor3 = C.Hot, BorderSizePixel = 0, AnchorPoint = Vector2.new(1, 0.5),
        Size = UDim2.new(0.62, 0, 1.6, 0), Position = UDim2.fromScale(-0.05, 0.5),
        Rotation = TILT, ZIndex = 72, Parent = root,
    })
    local right = New("Frame", {
        BackgroundColor3 = C.Ink, BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0.5),
        Size = UDim2.new(0.62, 0, 1.6, 0), Position = UDim2.fromScale(1.05, 0.5),
        Rotation = TILT, ZIndex = 72, Parent = root,
    })
    New("Frame", { BackgroundColor3 = C.Pink2, BorderSizePixel = 0, AnchorPoint = Vector2.new(1, 0),
        Size = UDim2.new(0, math.floor(12 * k), 1, 0), Position = UDim2.fromScale(1, 0), ZIndex = 73, Parent = left })
    New("Frame", { BackgroundColor3 = C.Hot, BorderSizePixel = 0,
        Size = UDim2.new(0, math.floor(12 * k), 1, 0), ZIndex = 73, Parent = right })
    if A.emblem ~= "" then
        New("ImageLabel", { Image = A.emblem, BackgroundTransparency = 1, ImageTransparency = 0.8,
            AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -40, 0.5, 0), Rotation = -8,
            Size = UDim2.fromOffset(math.floor(280 * k), math.floor(280 * k)), ZIndex = 73, Parent = left })
    end
    local shut = ease(0.26, Enum.EasingStyle.Quart, Enum.EasingDirection.In)
    Tween(left, shut, { Position = UDim2.fromScale(0.52, 0.5) })
    Tween(right, shut, { Position = UDim2.fromScale(0.48, 0.5) })
    task.wait(0.26)
    alive = false
    layer.Visible = false
    task.spawn(Impact)
    task.wait(0.3)
    local open = ease(0.4, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
    Tween(left, open, { Position = UDim2.fromScale(-0.1, 0.5) })
    Tween(right, open, { Position = UDim2.fromScale(1.1, 0.5) })
    task.wait(0.42)
    root:Destroy()
end

-- goodbye: the window snaps away, then the beam says thanks
function Cx.Outro()
    local s = FitScale.Scale
    Tween(FitScale, TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.In), { Scale = s * 0.6 })
    task.wait(0.22)
    Holder.Visible = false
    Reopen.Visible = false
    Cx.BeamShow({ small = "", big = "TOKIMEKI LOADER", emblem = true, hold = 1.1 })
end

CloseBtn.MouseButton1Click:Connect(function()
    if Cx.closing then return end
    Cx.closing = true
    pcall(Cx.Outro)
    Cleanup()
end)


------------------------------------------------------------
-- Intro: the TokiMeki beam, then the window pops open
------------------------------------------------------------
local function ShowWindow()
    if not Alive then return end
    SelectTab("home")
    Refit()
    local s = FitScale.Scale
    FitScale.Scale = s * 0.85
    SetWindowVisible(true)
    Tween(FitScale, Pop, { Scale = s })
end

-- opening from the minimized icon: a small pop
function Cx.PopWindow(at)
    Refit()
    if at then
        -- center the window on the icon, then keep it on the screen
        local cam = workspace.CurrentCamera
        local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
        Holder.Position = UDim2.new(0.5, at.X - vp.X / 2, 0.5, at.Y - vp.Y / 2)
        ClampToScreen()
    end
    local s = FitScale.Scale
    FitScale.Scale = s * 0.8
    Tween(FitScale, Pop, { Scale = s })
end

-- intro: the same beam, with the emblem and the name, then the window pops open
task.spawn(function()
    local ok = pcall(Cx.BeamShow, { small = "", big = "TOKIMEKI LOADER", emblem = true, hold = 0.8 })
    if not ok then
        -- if anything in the animation fails, still open the window
        for _, c in ipairs(GUI:GetChildren()) do
            if c:IsA("Frame") and c.ZIndex == 50 then c:Destroy() end
        end
    end
    ShowWindow()
end)

print("TokiMeki Loader v" .. Cx.version .. " loaded")

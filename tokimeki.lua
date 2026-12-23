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

local env = (getgenv and getgenv()) or _G
-- Run was clicked again while a copy is still loading (or has only just opened): one is enough.
-- TokiMeki_Busy is the time until which new clicks are ignored. It's moved ahead while loading, so
-- if loading ever breaks, Run works again 20 seconds later.
do
    local left = (tonumber(env.TokiMeki_Busy) or 0) - os.clock()
    if left > 0 and left <= 20 then
        pcall(function()
            game:GetService("StarterGui"):SetCore("SendNotification", {
                Title = "TokiMeki Loader", Text = "Already opening, one moment.", Duration = 3,
            })
        end)
        return
    end
    env.TokiMeki_Busy = os.clock() + 20
end

-- Clean up a previous run
for _, key in ipairs({ "CherryLoader_Cleanup", "TherapyAntiTroll_Cleanup" }) do
    if type(env[key]) == "function" then pcall(env[key]) end
end
env.TokiMeki_Busy = os.clock() + 20 -- cleaning up cleared it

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
    NoWeather = false,   -- rain and snow hidden, on your screen only
    Fly = false,
    VoidSafe = false,    -- don't die when you fall off the map
    Shaders = false,
    SlowWalk = false,    -- the walk key works (tap or hold it to walk instead of run)
    LiteFx = false,      -- a lighter moving sky, for slow devices (goes on by itself when the FPS is low)
    SkyMove = true,      -- clouds float by, stars twinkle, petals fall
    RespawnHere = false, -- after a death: checkpoint if you saved one, else the game's spawn
}

-- Fly, walk speed, checkpoint and the other extra tools keep their state and
-- functions in this one table: Luau allows only 200 locals in the main chunk.
local Cx = {
    version = "1.5", build = 66,
    defaultFallY = workspace.FallenPartsDestroyHeight, -- read before void protection changes it
    flying = false,
    flySpeed = 50,
    flyParts = {},
    walk = nil,            -- walk speed you set (nil = the game's own)
    jump = nil,            -- jump power you set
    quickResetting = false, -- true from QuickReset until the new body loads
    checkpoint = nil,      -- saved spot you respawn at after dying
}

-- Runs a part of the script in a function of its own. Luau allows 200 locals per function, and
-- some executors (Xeno) count every one of them, so the main chunk must stay well below that.
function Cx.Part(fn) fn() end

-- adds up the time our own every-frame code takes; HOME shows it as "script load"
Cx.spent = 0
Cx.lite = 0 -- 0 = every effect, 1 = light effects, 2 = the sky also stands still
-- Goes through everything inside a place, at most 3 ms per frame. GetDescendants lists a whole map in
-- one go, which a slow phone feels as a hitch. each(o) may return false to stop.
function Cx.Walk(place, each)
    local stack, n = place:GetChildren(), 0
    n = #stack
    local stop = os.clock() + 0.003
    while n > 0 do
        local o = stack[n]
        stack[n] = nil
        n -= 1
        for _, c in ipairs(o:GetChildren()) do
            n += 1
            stack[n] = c
        end
        if each(o) == false then return end
        if os.clock() > stop then
            task.wait()
            stop = os.clock() + 0.003
        end
    end
end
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

-- Executors differ in what they offer, so nothing here counts on one of them.
function Cx.Folder(path) -- makes the folder when it isn't there
    if not makefolder then return end
    local ok, there = pcall(function() return isfolder(path) end)
    if not (ok and there) then pcall(makefolder, path) end
end
function Cx.Get(url) -- downloads text or a picture
    local ok, body = pcall(function() return game:HttpGet(url) end)
    if ok and type(body) == "string" then return body end
    local ask = request or http_request or (type(syn) == "table" and syn.request)
    if not ask then error("this executor can't download", 0) end
    local r = ask({ Url = url, Method = "GET" })
    if type(r) ~= "table" or r.StatusCode ~= 200 or type(r.Body) ~= "string" then error("download failed", 0) end
    return r.Body
end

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
        Cx.Folder(DIR)
        writefile(DIR .. "/" .. name, HttpService:JSONEncode(data))
    end)
end

-- Roblox caches custom images by file name for the whole session, so each image
-- is loaded through a copy whose name includes a version: raise Cx.art when an image changes.
Cx.art = "a1"
Cx.repo = "https://raw.githubusercontent.com/PoppyPipopapo815/tokimeki/main/assets/"
local function Asset(name)
    if not Cx.loaded then env.TokiMeki_Busy = os.clock() + 20 end -- still loading
    if not (getcustomasset and isfile and readfile) then return "" end
    local path = DIR .. "/" .. name
    local ok, url = pcall(function()
        -- first run on a new PC: get the missing image from our own GitHub repo
        if not isfile(path) and writefile then
            Cx.Folder(DIR)
            local png = Cx.Get(Cx.repo .. name)
            if type(png) == "string" and png:sub(2, 4) == "PNG" then writefile(path, png) end
        end
        if not isfile(path) then return "" end
        if writefile then
            local stamped = DIR .. "/cache/" .. Cx.art .. "_" .. name
            if not isfile(stamped) then
                Cx.Folder(DIR .. "/cache")
                writefile(stamped, readfile(path))
            end
            return getcustomasset(stamped)
        end
        return getcustomasset(path)
    end)
    return ok and url or ""
end

if isfile and writefile and getcustomasset then -- the first time here
    pcall(function()
        if isfile(DIR .. "/emblem.png") then return end
        game:GetService("StarterGui"):SetCore("SendNotification", {
            Title = "TokiMeki Loader", Text = "Getting the pictures. Only the first time takes this long.", Duration = 8,
        })
    end)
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
    wheel = Asset("wheel.png"), -- color wheel of the grading panel
    reset = Asset("reset.png"),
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
    -- the logo and the hearts are pictures, so every color has its own set (emblem_purple.png, ...).
    -- Gives back which picture became which, so an open window can swap them.
    Cx.themeFiles = { emblem = "emblem", heartHot = "heart_hot", heartPink = "heart_pink" }
    Cx.themeUrls = {} -- already loaded ones, so changing the color doesn't have to wait
    function Cx.ThemePicture(file, name)
        local full = file .. (name == "pink" and "" or "_" .. name) .. ".png"
        local url = Cx.themeUrls[full]
        if not url then
            url = Asset(full)
            if url ~= "" then Cx.themeUrls[full] = url end
        end
        return url
    end
    function Cx.ThemeArt(name)
        local new, map = {}, {}
        for key, file in pairs(Cx.themeFiles) do new[key] = Cx.ThemePicture(file, name) end
        if Cx.theme ~= name then return map end -- another color was picked while these were loading
        for key, url in pairs(new) do
            if url ~= "" and A[key] ~= "" and url ~= A[key] then
                map[A[key]] = url
                A[key] = url
            end
        end
        return map
    end
    if Cx.theme ~= "pink" then Cx.ThemeArt(Cx.theme) end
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
local TileChips = {}

local function TileColor(b, bg, fg)
    local t = TileChips[b]
    if not t then return end
    if bg == C.White then bg = C.Blush end -- white buttons vanished on the white page
    t.base = bg
    t.hover = (bg == C.Hot) and C.Cherry or C.Ink3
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
    local edge = Shape(b, C.Ink, { ZIndex = b.ZIndex }) -- the black outline
    local chip = Shape(b, primary and C.Hot or C.Blush, {
        Size = UDim2.new(1, -6, 1, -4), Position = UDim2.fromOffset(3, 2), ZIndex = b.ZIndex,
    })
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
        edge.ZIndex = b.ZIndex
        chip.ZIndex = b.ZIndex
        label.ZIndex = b.ZIndex + 1
    end)
    local t = { chip = chip, base = primary and C.Hot or C.Blush }
    t.hover = primary and C.Cherry or C.Ink3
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
    -- some executors have gethui but it gives nothing back: the window would be nowhere
    parented = pcall(function() GUI.Parent = gethui() end) and GUI.Parent ~= nil
end
if not parented then
    parented = pcall(function() GUI.Parent = game:GetService("CoreGui") end) and GUI.Parent ~= nil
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
    Name = "MouseFree", Text = "", Modal = UIS.MouseEnabled, -- a phone has no mouse to free
    BackgroundTransparency = 1,
    Size = UDim2.fromOffset(0, 0), Parent = Holder,
})
-- Modal isn't always honored for executor GUIs, so also free the mouse every frame
-- right after the camera locks it: while the window is open the camera can't spin
-- from mouse movement and the cursor moves freely (shift lock comes back on close)
RunService:BindToRenderStep("TokiMekiMouse", Enum.RenderPriority.Camera.Value + 1, function()
    -- only the shift-lock / first-person lock (LockCenter); right-click camera turning
    -- uses LockCurrentPosition and is left alone
    -- zoomed all the way in, holding right click turns the camera and needs the lock too
    if Holder.Visible and Holder.Parent and UIS.MouseBehavior == Enum.MouseBehavior.LockCenter
        and not UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then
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
    if os.clock() < (Cx.quietUntil or 0) then return end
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
    New("UIGridLayout", {
        CellSize = UDim2.fromOffset(SIDE - 6, 30),
        CellPadding = UDim2.fromOffset(8, 5),
        FillDirectionMaxCells = 1,
        SortOrder = Enum.SortOrder.LayoutOrder,
        HorizontalAlignment = Enum.HorizontalAlignment.Center,
    }),
})

-- the pages sit on a raised white card (left edge at 12 + SIDE + 12)
Cx.cards = {} -- the card, its two shadows and the page area: Cx.SetLayout moves them together
Cx.cards[1] = New("Frame", { -- card shadow 2: baby blue
    BackgroundColor3 = C.Baby,
    BorderSizePixel = 0,
    Size = UDim2.new(1, -(SIDE + 36), 1, -(HEADER + 22)),
    Position = UDim2.fromOffset(SIDE + 30, HEADER + 16),
    Parent = Main,
}, { Round(RADIUS) })
Cx.cards[2] = New("Frame", { -- card shadow 1: ink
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
Cx.cards[3] = Card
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
Cx.cards[4] = Body

-- drifting sakura petals behind everything in the window
if A.petal ~= "" then
    task.spawn(function()
        while Alive and Main.Parent do
            if Holder.Visible and Cx.lite == 0 then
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
    Position = UDim2.new(0, 46, UIS.MouseEnabled and 0.5 or 0.35, 0), -- higher on a phone: the walking thumb is below
    Visible = false,
    ZIndex = 40,
    Parent = GUI,
}, { New("UICorner", { CornerRadius = UDim.new(0.5, 0) }), New("UIScale", { Name = "Pop" }) })

-- opening: the window slides up a little. It used to grow from small to full size,
-- which made Roblox redraw every letter in it at a new size on every frame.
function Cx.SlideIn()
    Cx.mainHome = Cx.mainHome or Main.Position
    if Cx.slide then Cx.slide:Cancel() end
    Main.Position = Cx.mainHome + UDim2.fromOffset(0, 22)
    Cx.slide = Tween(Main, TweenInfo.new(0.22, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Position = Cx.mainHome })
end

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
        if pressing then return end
        pressing, moved = input, false
        startPos = input.Position
        -- work in the parent's own coordinates so the icon stays right under the cursor
        local rel = Reopen.AbsolutePosition - Reopen.Parent.AbsolutePosition + Reopen.AbsoluteSize / 2
        startIcon = rel
        Tween(Reopen:FindFirstChild("Pop"), TweenInfo.new(0.1), { Scale = 0.9 })
    end)
    Bind(UIS.InputChanged, function(input)
        if not pressing then return end
        if input.UserInputType ~= Enum.UserInputType.MouseMovement
            and input.UserInputType ~= Enum.UserInputType.Touch then return end
        if input.UserInputType == Enum.UserInputType.Touch and input ~= pressing then return end -- another finger
        local d = input.Position - startPos
        if not moved and d.Magnitude < 6 then return end
        moved = true
        local screen = Reopen.Parent.AbsoluteSize
        local half = Vector2.one * Reopen.Size.X.Offset / 2
        local p = startIcon + Vector2.new(d.X, d.Y)
        p = Vector2.new(math.clamp(p.X, half.X, screen.X - half.X), math.clamp(p.Y, half.Y, screen.Y - half.Y))
        Reopen.Position = UDim2.fromScale(p.X / screen.X, p.Y / screen.Y) -- same spot when the screen changes size
    end)
    Bind(UIS.InputEnded, function(input)
        if not pressing then return end
        local it = input.UserInputType
        if it ~= Enum.UserInputType.MouseButton1 and it ~= Enum.UserInputType.Touch then return end
        if it == Enum.UserInputType.Touch and input ~= pressing then return end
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
-- the part of the screen the loader can use: without a phone's notch
function Cx.Screen()
    local cam = workspace.CurrentCamera
    local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
    local g = GUI.AbsoluteSize
    if g.X > vp.X * 0.5 and g.Y > vp.Y * 0.5 and g.X <= vp.X + 1 and g.Y <= vp.Y + 1 then return g end
    return vp
end

-- how big the window is and which shape: grows with big monitors, leaves some game visible on
-- a phone, never bigger than the screen. pick: the player's own choice (MISC > window size).
-- wide = the normal one; short = a phone held sideways, less tall so everything in it is bigger;
-- tall = a phone held upright, the tabs go above the page. The pages are equally wide in all three.
function Cx.FitFor(screen, pick)
    local small = math.min(screen.X, screen.Y)
    local phone = small < 500
    local gap = phone and 8 or 24
    local roomX, roomY = screen.X - gap, (screen.Y - gap) * (phone and 0.9 or 1)
    local most = 1.15 * math.max(1, small / 1080)
    local shape, w, h = "wide", 660, 420
    local fit = math.min(roomX / (w + 10), roomY / (h + 10))
    if fit < 1 and screen.Y > screen.X then
        shape, w, h = "tall", 510, 525
    elseif fit < 1 and screen.X > screen.Y * 1.6 then
        shape, h = "short", 370
    end
    fit = math.min(roomX / (w + 10), roomY / (h + 10), most) * pick
    local s = math.max(math.min(fit, roomX / (w + 10), (screen.Y - gap) / (h + 10)), 0.3)
    if shape == "tall" then h = math.clamp(math.floor(screen.Y * 0.75 / s), 525, 780) end
    return s, shape, w, h
end

function Cx.SetLayout(shape, w, h)
    if Cx.shape == shape and W == w and H == h then return end
    Cx.shape, W, H = shape, w, h
    local tall = shape == "tall"
    local size = UDim2.fromOffset(W, H)
    Holder.Size, Main.Size, Shadow.Size = size, size, size
    -- tabs: a column on the left, or three rows of three above the page
    local grid = TabRow:FindFirstChildOfClass("UIGridLayout")
    grid.FillDirectionMaxCells = tall and 3 or 1
    grid.CellSize = tall and UDim2.fromOffset(156, 30) or UDim2.fromOffset(SIDE - 6, shape == "short" and 26 or 30)
    grid.CellPadding = UDim2.fromOffset(8, shape == "short" and 4 or 5)
    TabRow.Size = tall and UDim2.new(1, -24, 0, 100) or UDim2.new(0, SIDE, 1, -(HEADER + 24))
    TabRow.Position = UDim2.fromOffset(12, HEADER + (tall and 12 or 16))
    -- the page area starts beside the tabs, or below them
    local left, top = tall and -12 or SIDE, tall and HEADER + 110 or HEADER
    for i, spot in ipairs({ { 30, 16, 36, 22 }, { 27, 13, 36, 22 }, { 24, 10, 36, 22 }, { 30, 16, 48, 32 } }) do
        Cx.cards[i].Position = UDim2.fromOffset(left + spot[1], top + spot[2])
        Cx.cards[i].Size = UDim2.new(1, -(left + spot[3]), 1, -(top + spot[4]))
    end
    -- the narrow header has less room for notices: two short lines beside LOADER
    Notice.TextWrapped = tall
    Notice.TextSize = tall and 13 or 14
    Notice.Size = tall and UDim2.new(1, -384, 0, 32) or UDim2.new(1, -390, 0, 18)
    Notice.Position = tall and UDim2.fromOffset(254, 32) or UDim2.new(0, 255, 0.5, -11)
end

-- works from Holder.Position only (centre = scale * screen + offset), no AbsolutePosition
local function ClampToScreen()
    local vp = Cx.Screen()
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
    local vp = Cx.Screen()
    if vp.X < 50 or vp.Y < 50 then return end -- the game window is minimized
    local s, shape, w, h = Cx.FitFor(vp, Cx.windowPick or 1)
    Cx.SetLayout(shape, w, h)
    FitScale.Scale = s
    -- the round icon grows with the screen too, and stays on it
    local px = math.floor(64 * math.clamp(math.min(vp.X, vp.Y) / 1080, 0.85, 3))
    Reopen.Size = UDim2.fromOffset(px, px)
    local p, edge = Reopen.Position, px / 2 + 4
    local x = math.clamp(p.X.Scale * vp.X + p.X.Offset, edge, math.max(edge, vp.X - edge))
    local y = math.clamp(p.Y.Scale * vp.Y + p.Y.Offset, edge, math.max(edge, vp.Y - edge))
    Reopen.Position = UDim2.fromScale(x / vp.X, y / vp.Y)
    task.defer(ClampToScreen)
end
Cx.Refit = Refit
Cx.SIZES = { { "SMALL", 0.8 }, { "NORMAL", 1 }, { "BIG", 1.25 } }
do
    local saved = ReadJSON("window.json", nil)
    local pick = type(saved) == "table" and saved.size
    for _, size in ipairs(Cx.SIZES) do
        if size[1] == pick then
            Cx.windowName = size[1]
            Cx.windowPick = size[2]
        end
    end
end
Bind(GUI:GetPropertyChangedSignal("AbsoluteSize"), Refit)

local function WatchViewport()
    local cam = workspace.CurrentCamera
    if cam then
        if Cx.viewConn then Cx.viewConn:Disconnect() end
        Cx.viewConn = Bind(cam:GetPropertyChangedSignal("ViewportSize"), Refit)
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
    if IsPress(input) and not dragging then
        dragging = input
        dragStart = input.Position
        startPos = Holder.Position
    end
end)
Bind(UIS.InputChanged, function(input)
    if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement
        or input == dragging) then
        local d = input.Position - dragStart
        Holder.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X,
            startPos.Y.Scale, startPos.Y.Offset + d.Y)
    end
end)
Bind(UIS.InputEnded, function(input)
    if dragging and IsPress(input) and (input == dragging or input.UserInputType ~= Enum.UserInputType.Touch) then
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
    SetWindowVisible(false)
end)
env.CherryLoader_Fold = ToggleFold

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
        Size = UDim2.fromOffset(SIDE - 6, 30),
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

-- Every switch and number you set is kept in settings.json and put back the next time you run this.
-- Not kept on purpose: fly, free cam and the hit log. (Anti-afk, extra protection, shaders, colors
-- and animations have files of their own.)
Cx.KEEP = { "Shield", "AntiFling", "TpTool", "FpsSaver", "NoWeather", "SlowWalk", "LiteFx" }
Cx.onToggle = {}
Cx.numberRows = {}
Cx.numbers = {}
function Cx.SaveSettings()
    if not Cx.restored then return end -- never write over the file before it has been read
    local out = { switches = {}, numbers = Cx.numbers }
    for _, k in ipairs(Cx.KEEP) do out.switches[k] = S[k] == true end
    WriteJSON("settings.json", out)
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
    Cx.onToggle[key] = onToggle

    row.MouseButton1Click:Connect(function()
        S[key] = not S[key]
        -- a short on/off note for every switch; a switch with its own message replaces it
        Notify(name .. (S[key] and " on" or " off"))
        Cx.SaveSettings() -- first, so it's kept even if something below fails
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

-- puts back what you had, the same way as if you had clicked it
function Cx.RestoreSettings()
    local saved = ReadJSON("settings.json", nil)
    Cx.restored = true
    if type(saved) ~= "table" then return end
    Cx.quietUntil = os.clock() + 2 -- no pile of notices at the start
    local switches = type(saved.switches) == "table" and saved.switches or {}
    for _, k in ipairs(Cx.KEEP) do
        if type(switches[k]) == "boolean" and switches[k] ~= (S[k] == true) then
            SetToggle(k, switches[k])
            if Cx.onToggle[k] then task.spawn(Cx.onToggle[k], switches[k]) end
        end
    end
    for name, n in pairs(type(saved.numbers) == "table" and saved.numbers or {}) do
        local row = Cx.numberRows[name]
        if row and type(n) == "number" then
            Cx.numbers[name] = n
            row.box.Text = string.format("%g", n)
            task.spawn(row.fn, n)
        end
    end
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
        local n = tonumber((box.Text:gsub("[^%d%.]", "")))
        Cx.numbers[name] = n
        Cx.SaveSettings()
        fn(n)
    end
    Cx.numberRows[name] = { box = box, fn = fn }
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

-- Everything changed on your screen is written down so it can be put back. These lists hold on to what's
-- in them: with a weak list Roblox may forget a part that's still there, and it would stay changed for
-- good. What left the game is taken out here instead, one list a second.
Cx.kept = {}
function Cx.Keep(undo)
    local list = {}
    table.insert(Cx.kept, { list = list, undo = undo })
    return list
end
task.spawn(function()
    local turn = 0
    while Alive do
        task.wait(1)
        turn = turn % math.max(#Cx.kept, 1) + 1
        local k = Cx.kept[turn]
        for o, was in pairs(k and k.list or {}) do
            if not o:IsDescendantOf(game) then
                k.list[o] = nil
                if k.undo then pcall(k.undo, o, was) end -- the game may use it again later
            end
        end
    end
end)
local NoCollided = Cx.Keep(function(p) p.CanCollide = true end) -- other players' parts (anti-fling)
local Touchless = Cx.Keep(function(p) p.CanTouch = true end)    -- my parts (full ghost)
local Ghosted = Cx.Keep(function(p, was) p.CanCollide, p.CanTouch = was[1], was[2] end) -- threats made pass-through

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
-- is there a seat right inside this? A folder can hold thousands of raindrops, so what's found in a
-- group is remembered for a second instead of searched again for every drop in it
Cx.seatIn = setmetatable({}, { __mode = "k" })
function Cx.HasSeat(node, group)
    local e = group and Cx.seatIn[node]
    if e and os.clock() < e.at then return e.yes end
    local yes = node:FindFirstChildWhichIsA("Seat") ~= nil or node:FindFirstChildWhichIsA("VehicleSeat") ~= nil
    if group then Cx.seatIn[node] = { at = os.clock() + 1, yes = yes } end
    return yes
end
local function IsFurniture(part)
    if part:IsA("Seat") or part:IsA("VehicleSeat") then return true end
    local node = part
    for _ = 1, 4 do
        if not node or node == workspace then break end
        if Cx.NameHas(Cx.safeMemo, SafeWords, node.Name) then return true end
        if Cx.HasSeat(node, node ~= part) then return true end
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
    Cx.Walk(workspace, function(d)
        if my ~= Cx.scanId then return false end
        if d:IsA("BasePart") then
            if IsThreat(d) then Ghost(d) elseif Cx.IsDamagePart(d) then Cx.NoTouch(d) end
        end
    end)
end

-- a body's parts, listed once and reused. The list is rebuilt when something that counts is
-- added to the body (a tool, an accessory, a joint), and every 2 seconds or so anyway.
function Cx.DropBody(e)
    e.conn:Disconnect()
    for _, conns in pairs(e.watch or {}) do
        for _, c in ipairs(conns) do c:Disconnect() end
    end
    e.watch = nil
end
Cx.bodies = Cx.Keep(function(_, e) Cx.DropBody(e) end)
-- Your own body: true when a part got anchored or a joint was changed since the last time (or a quarter
-- of a second went by). Roblox says so by itself, so nothing has to be read again on every frame.
function Cx.BodyChanged(e)
    local now = os.clock()
    if e.watched ~= e.parts then -- a new list: listen to what's new in it
        e.watched = e.parts
        e.dirty = true
        local old, watch = e.watch or {}, {}
        local function Dirty() e.dirty = true end
        local function Listen(o, a, b)
            local conns = old[o]
            old[o] = nil
            if not conns then
                conns = { o:GetPropertyChangedSignal(a):Connect(Dirty) }
                if b then conns[2] = o:GetPropertyChangedSignal(b):Connect(Dirty) end
            end
            watch[o] = conns
        end
        for _, d in ipairs(e.parts) do Listen(d, "Anchored") end
        for _, d in ipairs(e.others) do
            if d:IsA("AnimationConstraint") then
                Listen(d, "Enabled", "IsKinematic")
            elseif d:IsA("Motor6D") or d:IsA("BallSocketConstraint") then
                Listen(d, "Enabled")
            end
        end
        for _, conns in pairs(old) do -- no longer part of you
            for _, c in ipairs(conns) do c:Disconnect() end
        end
        e.watch = watch
    end
    if not e.dirty and now < (e.lookAt or 0) then return false end
    e.dirty, e.lookAt = false, now + 0.25
    return true
end
function Cx.Body(char)
    local e = Cx.bodies[char]
    local now = os.clock()
    if e and now < e.at then return e end
    if not e then
        e = {}
        Cx.bodies[char] = e
        e.conn = char.DescendantAdded:Connect(function(d)
            if d:IsA("BasePart") or d:IsA("JointInstance") or d:IsA("Constraint") or d:IsA("Decal") or MoverClasses[d.ClassName] then
                e.at = math.min(e.at, e.made + 0.05) -- a tool brings many at once: one new list for all
            end
        end)
    end
    e.made = now
    e.at = now + 2 + math.random() -- spread out, so not every body lands on one frame
    e.parts, e.others, e.decals, e.legs = {}, {}, {}, {}
    for _, d in ipairs(char:GetDescendants()) do
        if d:IsA("BasePart") then
            table.insert(e.parts, d)
            if d.Parent == char and (d.Name:find("Leg", 1, true) or d.Name:find("Foot", 1, true)) then table.insert(e.legs, d) end
        elseif d:IsA("Decal") then
            table.insert(e.decals, d)
        elseif MoverClasses[d.ClassName] or d:IsA("Motor6D") or d:IsA("BallSocketConstraint")
            or d:IsA("AnimationConstraint") then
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
Cx.jointWas = Cx.Keep() -- how the newer joints were set while you were fine
local function SnapshotJoints(char)
    table.clear(JointSnap)
    for _, m in ipairs(char:GetDescendants()) do
        if m:IsA("AnimationConstraint") then
            Cx.jointWas[m] = { m.Enabled, m.IsKinematic }
            table.insert(JointSnap, { name = m.Name, parent = m.Parent.Name, copy = m:Clone() })
        elseif m:IsA("BallSocketConstraint") then
            Cx.jointWas[m] = { m.Enabled }
        end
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
        if j.copy and parent and not parent:FindFirstChild(j.name) then
            local a0, a1 = j.copy.Attachment0, j.copy.Attachment1
            if a0 and a1 and a0:IsDescendantOf(char) and a1:IsDescendantOf(char) then
                local m = j.copy:Clone()
                Cx.jointWas[m] = { m.Enabled, m.IsKinematic }
                m.Parent = parent
                fixed += 1
            end
        end
        local p0, p1 = j.p0 and char:FindFirstChild(j.p0), j.p1 and char:FindFirstChild(j.p1)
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
    if Cx.OwnerOf(part) then return true end
    if part:FindFirstAncestorOfClass("Tool") then return true end
    return NameIsThreat(part)
end

-- did YOU grab them (with your own item), or did they grab you? Decided when a joint is
-- first seen and remembered, so your own grabs are never undone.
Cx.jointMine = Cx.Keep()
function Cx.IsMyGrab(j, char, mySide, other)
    local known = Cx.jointMine[j]
    if known ~= nil then return known end
    local mine = false
    local tool = char:FindFirstChildOfClass("Tool")
    if tool then
        if j:IsDescendantOf(tool) or (mySide and mySide:IsDescendantOf(tool)) then
            mine = true
        elseif os.clock() - (Cx.clickedAt or -99) < 1.5 then -- you just used your item on someone without one
            local plr = Cx.OwnerOf(other)
            mine = plr ~= nil and plr.Character:FindFirstChildOfClass("Tool") == nil
        end
    end
    Cx.jointMine[j] = mine
    return mine
end
-- the other player whose body or held item this part belongs to
function Cx.OwnerOf(part)
    local node = part
    while node and node ~= workspace do
        local plr = node:IsA("Model") and Players:GetPlayerFromCharacter(node)
        if plr and plr ~= Player then return plr end
        node = node.Parent
    end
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
                            and not IsFurniture(other)
                            and not (onlyAttackers and Cx.IsMyGrab(j, char, other == a and b or a, other)) then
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
        elseif d:IsA("JointInstance") or d:IsA("WeldConstraint") then
            -- copied while sitting: still fastened to the chair or to somebody else
            local a, b = d.Part0, d.Part1
            if a and not a:IsDescendantOf(model) or b and not b:IsDescendantOf(model) then d:Destroy() end
        end
    end
    local hum = model:FindFirstChildOfClass("Humanoid")
    if hum then
        pcall(function()
            hum.Sit = false
            hum.EvaluateStateMachine = false -- or it makes its own torso and head solid again
        end)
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
        if mirror.soft then mirror.soft:Disconnect() end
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

-- pair your joints with theirs by name (newer bodies use AnimationConstraint instead of Motor6D)
function Cx.IsJoint(m)
    return m:IsA("Motor6D") or m:IsA("AnimationConstraint")
end
function Cx.PairJoints(list, model)
    local out = {}
    for _, m in ipairs(list) do
        if Cx.IsJoint(m) and m.Parent then
            local part = model:FindFirstChild(m.Parent.Name, true)
            local theirs = part and part:FindFirstChild(m.Name)
            if theirs and Cx.IsJoint(theirs) then table.insert(out, { m, theirs }) end
        end
    end
    return out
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

    local want = 0
    for _, m in ipairs(model:GetDescendants()) do
        if Cx.IsJoint(m) then want += 1 end
    end
    mirror = {
        model = model,
        root = root,
        pairs = Cx.PairJoints(char:GetDescendants(), model),
        want = want,
        dh = RootHeight(model) - RootHeight(char),
    }
    -- it stands inside your own body: one solid part in it would throw you through the air
    local solid = {}
    for _, p in ipairs(model:GetDescendants()) do
        if p:IsA("BasePart") then table.insert(solid, p) end
    end
    mirror.soft = Bind(RunService.Stepped, function()
        for _, p in ipairs(solid) do
            if p.CanCollide then p.CanCollide = false end
        end
    end)
    local measureAt = 0
    RunService:BindToRenderStep("CherryMirror", Enum.RenderPriority.Character.Value + 1, function(dt)
        local c = Player.Character
        local r = c and c:FindFirstChild("HumanoidRootPart")
        if not (mirror and r and mirror.model.Parent) then return end
        -- both bodies share the same pose, so lining up the feet keeps the outfit on the ground
        measureAt -= dt
        if measureAt <= 0 then
            measureAt = 0.25
            -- a bomb broke your joints and they were built again: follow the new ones,
            -- or the copy stays stuck in one pose while you walk
            local stale = #mirror.pairs < mirror.want
            for _, pr in ipairs(mirror.pairs) do
                if not pr[1]:IsDescendantOf(c) then stale = true end
            end
            if stale then mirror.pairs = Cx.PairJoints(Cx.Body(c).others, mirror.model) end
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

-- takes the copied clothes off and puts your own back on
function Cx.UndressCopy()
    local own = Cx.ownLook
    Cx.ownLook = nil
    if not own then return end
    for _, c in ipairs(own.copies) do c:Destroy() end
    local hum = own.char.Parent and own.char:FindFirstChildOfClass("Humanoid")
    for _, d in ipairs(own.mine) do
        if not hum then
            d:Destroy() -- that body is gone; the new one came with its own clothes
        else
            pcall(function()
                if d:IsA("Accessory") then hum:AddAccessory(d) else d.Parent = own.char end
            end)
        end
    end
end

-- fallback for when the rigs don't match (R6 vs R15): clothes + accessories only
local function ApplyLookOnly(tchar)
    local char = Player.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not (char and hum) then return end
    Cx.UndressCopy()
    local own = { char = char, mine = {}, copies = {} }
    for _, d in ipairs(char:GetChildren()) do
        if LookClasses[d.ClassName] then
            table.insert(own.mine, d)
            d.Parent = nil
        end
    end
    Cx.ownLook = own
    for _, d in ipairs(tchar:GetChildren()) do
        if LookClasses[d.ClassName] then
            local c = d:Clone()
            table.insert(own.copies, c)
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
    Cx.UndressCopy()
    Cx.wearing = plr.UserId
    ApplyLook()
    if RememberCopy then pcall(RememberCopy, plr) end
    Notify("wearing @" .. plr.Name)
end

local function ClearLook()
    StopMirror()
    if copiedTemplate then copiedTemplate:Destroy() end
    copiedTemplate = nil
    Cx.wearing = nil
    Cx.UndressCopy()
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
    local wait = math.max(12, Players.RespawnTime + 4)
    local hideUntil = os.clock() + wait -- if the game never respawns you, don't keep doing this forever
    RunService:BindToRenderStep("CherryResetHide", Enum.RenderPriority.Camera.Value + 2, function()
        if not char.Parent or os.clock() > hideUntil then
            pcall(function() RunService:UnbindFromRenderStep("CherryResetHide") end)
            return
        end
        SetMineHidden(char, true)
    end)
    local conn
    conn = Bind(Player.CharacterAdded, function()
        conn:Disconnect()
        pcall(function() RunService:UnbindFromRenderStep("CherryResetHide") end)
    end)
    task.delay(wait + 0.2, function()
        if not Alive or not resetting or Player.Character ~= char or not char.Parent then return end
        -- still the same body: this game said no. Back to normal, or your protection would stay off
        conn:Disconnect()
        resetting, returnTo, Cx.quickResetting = false, nil, false
        SetMineHidden(char, false)
        ApplyFallStates(hum, S.Shield)
        hum.Health = hum.MaxHealth
        pcall(function() hum:ChangeState(Enum.HumanoidStateType.GettingUp) end)
        ApplyLook()
        Notify("this game doesn't let you reset")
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
    -- (only loaded where there's a thumbstick: in some executors it starts a second copy of Roblox's
    -- controls and camera, and two of them fight over Shift Lock)
    local Controls
    task.spawn(function()
        if UIS.KeyboardEnabled and not UIS.TouchEnabled then return end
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

    Cx.MoveInput = MoveInput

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

-- what the game itself gave this body, so "blank" and closing the menu really go back to it
function Cx.Own(hum)
    if not (Cx.own and Cx.own.hum == hum) then
        Cx.own = { hum = hum, walk = hum.WalkSpeed, power = hum.UseJumpPower, jump = hum.JumpPower, height = hum.JumpHeight }
    end
    return Cx.own
end
function Cx.ApplyMove(hum)
    Cx.Own(hum)
    if Cx.walk then hum.WalkSpeed = Cx.walk end
    if Cx.jump then
        hum.UseJumpPower = true
        hum.JumpPower = Cx.jump
    end
end
function Cx.SetWalk(n)
    local _, _, hum = GetParts()
    local own = hum and Cx.Own(hum)
    if own and not Cx.walk then own.walk = hum.WalkSpeed end
    Cx.walk = n
    if own then hum.WalkSpeed = n or own.walk end
end
function Cx.SetJump(n)
    local _, _, hum = GetParts()
    local own = hum and Cx.Own(hum)
    if own and not Cx.jump then own.power, own.jump, own.height = hum.UseJumpPower, hum.JumpPower, hum.JumpHeight end
    local was = Cx.jump
    Cx.jump = n
    if not own then return end
    if n then
        hum.UseJumpPower = true
        hum.JumpPower = n
    elseif was then
        hum.JumpPower, hum.JumpHeight, hum.UseJumpPower = own.jump, own.height, own.power
    end
end

-- every time the script itself moves you, it writes down why (moves.json, the last 40)
function Cx.Why(why, root, hum)
    local now = os.clock()
    if why == Cx.whyLast and now - (Cx.whyAt or -99) < 1 then Cx.whyAt = now return end
    Cx.whyLast, Cx.whyAt = why, now
    Cx.moves = Cx.moves or {}
    local seat, tool = hum and hum.SeatPart, root.Parent and root.Parent:FindFirstChildOfClass("Tool")
    table.insert(Cx.moves, {
        at = os.date("%m-%d %H:%M:%S"), why = why, game = game.PlaceId, speed = math.floor(root.AssemblyLinearVelocity.Magnitude),
        seat = seat and seat.Name, tool = tool and tool.Name, y = math.floor(root.Position.Y),
        left = Cx.ownUntil and math.floor((Cx.ownUntil - now) * 10) / 10,
    })
    if #Cx.moves > 40 then table.remove(Cx.moves, 1) end
    if Cx.whySaving then return end
    Cx.whySaving = true
    task.delay(2, function()
        Cx.whySaving = false
        WriteJSON("moves.json", Cx.moves)
    end)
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
-- Walking with a frozen body. A bomb or a hit makes many games stop your animations and wait for
-- you to fall over. The shield doesn't let you fall, and Roblox's Animate script only starts the
-- walk again when your state changes, so your body stayed stuck in one pose while you walked.
Cx.hitPoses = {} -- [animation id] = true: froze you once, always stopped from then on
function Cx.Revive(char, hum, try)
    local script = char:FindFirstChild("Animate")
    if script and not script:IsA("LocalScript") then script = nil end
    local animator = hum:FindFirstChildOfClass("Animator")
    local note = { at = os.date("%m-%d %H:%M:%S"), game = game.PlaceId, try = try, shield = S.Shield,
        script = script and (script.Disabled and "off" or "on") or "none", animator = animator ~= nil, tracks = {} }
    RepairJoints(char)
    for _, t in ipairs(animator and animator:GetPlayingAnimationTracks() or {}) do
        local id = t.Animation and t.Animation.AnimationId or t.Name
        table.insert(note.tracks, string.format("%s %s speed %.1f %s", t.Name, id, t.Speed, t.Priority.Name))
        local fromScript = script and t.Animation and t.Animation:IsDescendantOf(script)
        if t ~= Cx.emoteTrack and not fromScript then
            if t.Priority.Value >= Enum.AnimationPriority.Action.Value and not Cx.IsOwnMoveAnim(t, char) then
                Cx.hitPoses[id] = true
                if Cx.ownAnims then Cx.ownAnims[id] = nil end
                t:Stop(0.1)
            elseif t.Speed == 0 then
                t:AdjustSpeed(1)
            elseif try >= 3 then
                t:Stop(0.1)
            end
        end
    end
    if try >= 2 and animator then -- the same Animator, plugged in again: it looks up your joints anew
        animator.Parent = nil
        animator.Parent = hum
    end
    -- the walking script starts over, but only if this game was using it
    if script and (Cx.poseScript or not script.Disabled) then
        script.Disabled = true
        for _, t in ipairs(animator and animator:GetPlayingAnimationTracks() or {}) do
            if t.Animation and t.Animation:IsDescendantOf(script) then t:Stop(0.1) end
        end
        script.Disabled = false
    end
    -- it only learns that you're walking from a change of state, so give it one
    task.delay(0.15, function()
        if Alive and char.Parent and hum.Health > 0 and not hum.Sit and not Cx.flying and not resetting then
            hum:ChangeState(try >= 3 and Enum.HumanoidStateType.GettingUp or Enum.HumanoidStateType.Landed)
        end
    end)
    Cx.freezes = Cx.freezes or {}
    table.insert(Cx.freezes, note) -- freeze.json: what was wrong, the last 12 times
    if #Cx.freezes > 12 then table.remove(Cx.freezes, 1) end
    WriteJSON("freeze.json", Cx.freezes)
end
-- ten times a second: are your legs moving while you walk?
function Cx.WatchPose(char, root, hum)
    local now = os.clock()
    if now < (Cx.poseNext or 0) then return end
    Cx.poseNext = now + 0.1
    if Cx.poseChar ~= char then
        Cx.poseChar = char
        Cx.poseLast = {}
        Cx.poseSeen = false -- have your legs ever moved in this body?
        Cx.poseStill = 0
        Cx.poseTry = 0
    end
    local legs = Cx.Body(char).legs
    local moved = false
    for _, leg in ipairs(legs) do
        local at = root.CFrame:PointToObjectSpace(leg.Position)
        local last = Cx.poseLast[leg]
        if last and (at - last).Magnitude > 0.02 then moved = true end
        Cx.poseLast[leg] = at
    end
    local v = root.AssemblyLinearVelocity
    if #legs == 0 or resetting or hum.Health <= 0 or hum.MoveDirection.Magnitude < 0.1
        or Vector3.new(v.X, 0, v.Z).Magnitude < 2 or hum:GetState() ~= Enum.HumanoidStateType.Running
        or (Cx.emoteTrack and Cx.emoteTrack.IsPlaying) then
        Cx.poseStill = 0
        return
    end
    if moved then
        local script = char:FindFirstChild("Animate")
        Cx.poseScript = script ~= nil and script:IsA("LocalScript") and not script.Disabled
        Cx.poseSeen = true
        Cx.poseStill = 0
        Cx.poseTry = 0
        return
    end
    Cx.poseStill += 0.1
    -- never seen moving = maybe this game's bodies just don't: wait longer, and give up sooner
    if Cx.poseStill < (Cx.poseSeen and 0.35 or 1.5) or Cx.poseTry >= (Cx.poseSeen and 6 or 2) then return end
    Cx.poseStill = -0.3 -- time for the fix to show
    Cx.poseTry += 1
    Cx.Revive(char, hum, Cx.poseTry)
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
        Cx.Why("fell below the map", root, hum)
        root.AssemblyLinearVelocity = Vector3.zero
        root.CFrame = lastSafeCFrame or CFrame.new(0, 50, 0)
    end
    -- water: games like this one kill you from the server when you land in it, and
    -- that can't be blocked, so the shield pulls you out the moment you touch it
    local st = hum:GetState()
    if (st == Enum.HumanoidStateType.Swimming or hum.FloorMaterial == Enum.Material.Water) and lastSafeCFrame
        and not Cx.IsSitting(char, root, hum) and not Cx.Carried(char, root) then
        Cx.Why("water", root, hum)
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
                    if moving and not Cx.hitPoses[id] then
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
-- emotes2.json: id, name and the animation inside (anim). Opening an emote in the game to find its
-- animation stops everything for almost half a second, so that was done once, beforehand.
local EmoteList = ReadJSON("emotes2.json", {})
if #EmoteList == 0 then -- the first time: get the emote list from our GitHub repo
    pcall(function()
        EmoteList = HttpService:JSONDecode(Cx.Get(Cx.repo .. "emotes2.json"))
        WriteJSON("emotes2.json", EmoteList)
    end)
    if #EmoteList == 0 then EmoteList = ReadJSON("emotes.json", {}) end
end
local Favs = ReadJSON("favorites.json", {})
local AnimCache = ReadJSON("animcache.json", {})
for _, e in ipairs(EmoteList) do
    if e.anim then AnimCache[tostring(e.id)] = "rbxassetid://" .. e.anim end
end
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
        if Cx.walk and hum.WalkSpeed ~= Cx.walk then
            Cx.Own(hum).walk = hum.WalkSpeed -- the game's newest number, for when you clear yours
            hum.WalkSpeed = Cx.walk
        end
    end))
    table.insert(CharConnections, hum:GetPropertyChangedSignal("JumpPower"):Connect(function()
        if Cx.jump and hum.JumpPower ~= Cx.jump then
            Cx.Own(hum).jump = hum.JumpPower
            hum.JumpPower = Cx.jump
        end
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
        if S.Shield and not resetting and (obj:IsA("Motor6D") or obj:IsA("AnimationConstraint")) then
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
        local cam = workspace.CurrentCamera -- you keep looking the way you looked
        cam.CFrame = CFrame.new(target.Position) * cam.CFrame.Rotation * CFrame.new(0, 2, 10)
        lastSafeCFrame = target
        -- for the next 3 seconds, if the game throws you to spawn (a big jump in one
        -- step), put you straight back. Walking away yourself isn't a big jump, so it's left alone.
        task.spawn(function()
            local last = root.Position
            local untilT = tick() + 3
            while tick() < untilT and root.Parent and char.Parent do
                task.wait(0.05)
                if hum.Sit or hum.SeatPart or Cx.Carried(char, root) then break end -- you took a seat: that may move you
                local now = root.Position
                if (now - last).Magnitude > 25 and (now - target.Position).Magnitude > 25 then
                    Cx.Why("just respawned", root, hum)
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

-- anti-afk, two layers:
--  1. Roblox's own 20-minute kick: answered the moment Roblox says you're idle
--  2. games with their own AFK check: after 4 minutes without any input from you, a
--     tap and a small hop, again every 4 minutes, until you touch something.
--     No hop while you sit, ride, fly, use free cam or dance.
do
    local lastInput, lastNudge = os.clock(), 0
    local tapping = false
    local function Tap()
        tapping = true
        pcall(function()
            local VirtualUser = game:GetService("VirtualUser")
            VirtualUser:CaptureController()
            VirtualUser:ClickButton2(Vector2.new())
        end)
        task.delay(0.3, function() tapping = false end) -- our own tap doesn't count as you
    end
    local function Active()
        if not tapping then lastInput = os.clock() end
    end
    Bind(UIS.InputBegan, Active)
    Bind(UIS.InputChanged, Active)
    Bind(Player.Idled, function()
        if S.AntiAfk then Tap() end
    end)
    task.spawn(function()
        while Alive do
            task.wait(10)
            local now = os.clock()
            if S.AntiAfk and now - lastInput > 240 and now - lastNudge > 240 then
                lastNudge = now
                Tap()
                local char, root, hum = GetParts()
                if char and not (riding or Cx.flying or S.Freecam or Cx.emoteTrack or resetting)
                    and not (Cx.IsSitting and Cx.IsSitting(char, root, hum)) then
                    hum.Jump = true
                end
            end
        end
    end)
end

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
    Bind(game.DescendantAdded, function(r)
        if r.ClassName == "RemoteEvent" then pcall(Hook, r) end
    end)
end

------------------------------------------------------------
-- PLAYER page
------------------------------------------------------------
-- HOME: who you are and where you are, the first thing cherry shows
Cx.Part(function()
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
end)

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
ToggleRow(PlayerPage, "anti-afk", "small hop every 4 min when away", "AntiAfk", function(on)
    WriteJSON("antiafk.json", { on = on })
    Notify(on and "anti-afk on" or "anti-afk off")
end)
do -- comes back on by itself if you left it on
    local saved = ReadJSON("antiafk.json", nil)
    if type(saved) == "table" and saved.on == true then SetToggle("AntiAfk", true) end
end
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
    Cx.Revive(char, hum, 2) -- a frozen body too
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

-- EXTRA PROTECTION: four switches, each works on its own and is remembered
Section(PlayerPage, "extra protection")
Cx.Part(function()
    local KEYS = { "AntiTp", "AntiTrap", "AntiSpam", "AutoRejoin" }
    local function Save()
        local out = {}
        for _, k in ipairs(KEYS) do out[k] = S[k] == true end
        WriteJSON("protect.json", out)
    end

    -- anti-spam: caps loud sounds and hides huge signs, heavy or giant particles, blinding lights,
    -- giant beams, trails, fire and smoke that other players carry. What was changed is remembered, so switching it off undoes it.
    local tamed = Cx.Keep(function(o, was) o[was[1]] = was[2] end) -- [object] = { property, old value }
    local function Tame(o, prop, value)
        if not tamed[o] then tamed[o] = { prop, o[prop] } end
        o[prop] = value
    end
    local function Untame()
        for o, was in pairs(tamed) do pcall(function() o[was[1]] = was[2] end) end
        table.clear(tamed)
    end
    local function IsNameTag(gui, plr)
        for _, d in ipairs(gui:GetDescendants()) do
            if d:IsA("TextLabel") then
                local text = d.Text:lower()
                if text:find(plr.Name:lower(), 1, true) or text:find(plr.DisplayName:lower(), 1, true) then return true end
            end
        end
        return false
    end
    local function Apart(o) -- how wide a trail is
        local a, b = o.Attachment0, o.Attachment1
        return a and b and (a.WorldPosition - b.WorldPosition).Magnitude or 0
    end
    local LOUD = { Sound = true, ParticleEmitter = true, PointLight = true, SpotLight = true, SurfaceLight = true,
        Beam = true, Trail = true, Fire = true, Smoke = true, BillboardGui = true }
    local function Quiet(char, plr)
        for _, o in ipairs(char:GetDescendants()) do
            if not LOUD[o.ClassName] then continue end -- nearly everything on a body
            if o:IsA("Sound") then
                if o.Volume > 1 then Tame(o, "Volume", 0.4) end
            elseif o:IsA("ParticleEmitter") then
                local big = 0
                for _, k in ipairs(o.Size.Keypoints) do big = math.max(big, k.Value) end
                if o.Enabled and (o.Rate > 150 or big > 15) then Tame(o, "Enabled", false) end
            elseif o:IsA("Light") then
                if o.Enabled and (o.Brightness > 6 or o.Range > 40) then Tame(o, "Enabled", false) end
            elseif o:IsA("Beam") then
                if o.Enabled and math.max(o.Width0, o.Width1) > 12 then Tame(o, "Enabled", false) end
            elseif o:IsA("Trail") then
                if o.Enabled and Apart(o) > 12 then Tame(o, "Enabled", false) end
            elseif o:IsA("Fire") or o:IsA("Smoke") then
                if o.Enabled and o.Size > 15 then Tame(o, "Enabled", false) end
            elseif o:IsA("BillboardGui") then
                local s = o.Size
                if o.Enabled and (s.X.Offset > 500 or s.Y.Offset > 400 or s.X.Scale > 14 or s.Y.Scale > 14)
                    and not IsNameTag(o, plr) then
                    Tame(o, "Enabled", false)
                end
            end
        end
    end

    ToggleRow(PlayerPage, "anti-teleport", "others can't take or move you", "AntiTp", function(on)
        if not on then Cx.tpHeld, Cx.tpFrom, Cx.freeSpot, Cx.holdOk = nil, nil, nil, nil end
        Save()
    end)
    ToggleRow(PlayerPage, "anti-trap", "frees you if someone grabs you", "AntiTrap", Save)
    ToggleRow(PlayerPage, "anti-spam", "softer sounds, no big effects", "AntiSpam", function(on)
        if not on then Untame() end
        Save()
    end)
    ToggleRow(PlayerPage, "auto rejoin", "comes back after a disconnect", "AutoRejoin", Save)
    Cx.Untame = Untame

    local saved = ReadJSON("protect.json", nil)
    if type(saved) == "table" then
        for _, k in ipairs(KEYS) do
            if saved[k] == true then SetToggle(k, true) end
        end
    end

    -- anti-trap: a seat that belongs to someone's tool or body, or their body / tool
    -- welded to you. Chairs on the map are left alone.
    local freedAt = -99
    local function FreeMe(hum)
        local seat = hum.SeatPart
        local item = seat and seat:FindFirstAncestorOfClass("Tool")
        local trapped = item ~= nil and not item:IsDescendantOf(Player.Character) -- your own item is fine
        if seat and not trapped then
            for _, plr in ipairs(Players:GetPlayers()) do
                if plr ~= Player and plr.Character and seat:IsDescendantOf(plr.Character) then trapped = true break end
            end
        end
        if trapped then
            hum.Sit = false
            hum.Jump = true
        end
        if (BreakForeignJoints(true) > 0 or trapped) and os.clock() - freedAt > 4 then
            freedAt = os.clock()
            Notify("broke out")
        end
    end

    task.spawn(function()
        local turn, warned = 0, false
        while Alive do
            task.wait(0.2)
            local ok, err = pcall(function()
                local _, root, hum = GetParts()
                if root and S.AntiTp then Cx.WatchOthers(root) end
                if root and S.AntiTrap and not riding then FreeMe(hum) end
                if S.AntiSpam then -- one player per step, so it never costs a frame
                    local all = Players:GetPlayers()
                    turn = turn % #all + 1
                    local plr = all[turn]
                    if plr and plr ~= Player and plr.Character then Quiet(plr.Character, plr) end
                end
            end)
            if not ok and not warned then
                warned = true
                warn("[TokiMeki] extra protection: " .. tostring(err))
            end
        end
    end)

    -- auto rejoin: only when the connection dropped or you idled out. If the game or a
    -- moderator kicked you, it stays out.
    local rejoining = false
    pcall(function()
        local GuiService = game:GetService("GuiService")
        local STAY_OUT = { "kick", "duplicate", "moder", "ban", "block", "security", "evict",
            "illegal", "cheat", "auth", "hash", "protocol" }
        Bind(GuiService.ErrorMessageChanged, function()
            if not S.AutoRejoin or rejoining then return end
            local ok, code = pcall(function() return GuiService:GetErrorCode().Name:lower() end)
            if not ok or code:sub(1, 10) ~= "disconnect" then return end
            for _, w in ipairs(STAY_OUT) do
                if code:find(w, 1, true) then return end
            end
            rejoining = true
            task.spawn(function()
                for _ = 1, 20 do -- the internet may be down for a while: keep trying for ~10 minutes
                    task.wait(5)
                    if not (Alive and S.AutoRejoin) then break end
                    pcall(function() game:GetService("TeleportService"):Teleport(game.PlaceId, Player) end)
                    task.wait(25)
                end
                rejoining = false
            end)
        end)
    end)
end)

-- anti-teleport, checked every frame before your last safe spot is updated. Our own
-- teleports always set that spot first, so they are never undone. The game's own
-- teleports are allowed too:
--  * you just used something: a prompt, a clickable, a game button, a chat command
--  * you were standing at a portal, door, elevator or teleport pad
--  * you land on a spawn point
--  * other players are moved at the same time (a round starting or ending)
Cx.tpOkUntil = 0
function Cx.UsedSomething() Cx.tpOkUntil = os.clock() + 4 end
pcall(function()
    Bind(game:GetService("ProximityPromptService").PromptTriggered, function(_, who)
        if who == nil or who == Player then Cx.UsedSomething() end
    end)
end)
Bind(UIS.InputBegan, function(input, processed)
    local it = input.UserInputType
    if it == Enum.UserInputType.MouseButton1 or it == Enum.UserInputType.Touch then
        Cx.clickedAt = os.clock()
        local target
        pcall(function() target = Player:GetMouse().Target end)
        Cx.grabLoose = target and not target.Anchored and not Cx.OwnerOf(target) and target or nil
    end
    if not S.AntiTp then return end
    if it == Enum.UserInputType.MouseButton1 or it == Enum.UserInputType.Touch then
        if processed then Cx.UsedSomething() return end
        pcall(function() -- a clickable part or model
            local node = Player:GetMouse().Target
            for _ = 1, 4 do
                if not node or node == workspace then return end
                if node:FindFirstChildOfClass("ClickDetector") then Cx.UsedSomething() return end
                node = node.Parent
            end
        end)
    elseif processed and input.KeyCode == Enum.KeyCode.Return then
        Cx.UsedSomething()
    end
end)

Cx.PortalWords = { "portal", "portals", "teleport", "teleporter", "tp", "warp", "door", "doors",
    "doorway", "elevator", "lift", "entrance", "exit", "enter", "gate", "pad" } -- whole words only
Cx.portalMemo = { seen = {}, count = 0 }
function Cx.GameMoves(char, from, pos)
    if os.clock() < Cx.tpOkUntil then return true end
    if Cx.overlapFor ~= char then
        Cx.overlapFor = char
        Cx.overlap.FilterDescendantsInstances = { char }
    end
    for _, p in ipairs(workspace:GetPartBoundsInRadius(from, 7, Cx.overlap)) do
        if Cx.NameHas(Cx.portalMemo, Cx.PortalWords, p.Name, true)
            or (p.Parent and p.Parent ~= workspace and Cx.NameHas(Cx.portalMemo, Cx.PortalWords, p.Parent.Name, true)) then
            return true
        end
    end
    for _, p in ipairs(workspace:GetPartBoundsInRadius(pos, 12, Cx.overlap)) do
        if p:IsA("SpawnLocation") then return true end
    end
    return os.clock() - (Cx.othersMovedAt or -99) < 2
end

-- did other players jump far too? Then it's the game moving everyone.
Cx.otherSpots = Cx.Keep() -- [their root] = position
function Cx.WatchOthers(root)
    local moved, seen = 0, 0
    for _, plr in ipairs(Players:GetPlayers()) do
        local r = plr ~= Player and plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
        if r then
            seen += 1
            local was = Cx.otherSpots[r]
            if was and (r.Position - was).Magnitude > 60 then moved += 1 end
            Cx.otherSpots[r] = r.Position
        end
    end
    -- two or more, or the only other one in the server
    if moved >= 2 or (moved == 1 and seen == 1) then
        Cx.othersMovedAt = os.clock()
        local held = Cx.tpHeld
        if held and os.clock() - held.at < 2.5 then -- we pulled you back a moment too early
            Cx.tpHeld = nil
            root.CFrame = held.to
            root.AssemblyLinearVelocity = Vector3.zero
            lastSafeCFrame = held.to
            Cx.tpFrom = held.to
            Notify("moved with everyone")
        end
    end
end

-- being carried: your body is joined to another player (their hands, their item, or a
-- vehicle they're in). You go back to where they took you, unless
--  * you're the one driving or holding the item
--  * you walked onto the seat yourself, or pressed something to accept
-- who has hold of this part: their body or item is part of it, or pulls it with a rope / drag
function Cx.HolderOf(part, links)
    local plr = Cx.OwnerOf(part)
    if plr then
        local h = plr.Character:FindFirstChildOfClass("Humanoid")
        local seat = h and h.SeatPart
        -- just sitting there too. A driver does take you along
        if seat and not seat:IsA("VehicleSeat") and not part:FindFirstAncestorOfClass("Tool") then return nil end
        return plr
    end
    for _, j in ipairs(links and part:GetJoints() or {}) do
        if j:IsA("Constraint") then
            local a, b = JointEnds(j)
            plr = (a and Cx.OwnerOf(a)) or (b and Cx.OwnerOf(b))
            if plr then return plr end
        end
    end
end
-- some games move a chair without any visible link. A plain chair that starts to fly while you
-- do nothing, with someone near it holding an item: that's them
function Cx.ChairPuller(char, root, hum, seat)
    local v = seat.AssemblyLinearVelocity
    if v.Magnitude < 25 or hum.MoveDirection.Magnitude > 0.1 or not IsFurniture(seat) then return nil end
    if Cx.grabLoose or char:FindFirstChildOfClass("Tool") then return nil end -- you may be doing it
    for i, p in ipairs(root:GetConnectedParts(true)) do
        if i > 200 then break end
        if p:IsA("VehicleSeat") then return nil end
    end
    local best, near
    for _, plr in ipairs(Players:GetPlayers()) do
        local r = plr ~= Player and plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
        if r and plr.Character:FindFirstChildOfClass("Tool") then
            local far = (r.Position - root.Position).Magnitude
            if far < (near or 40) then best, near = plr, far end
        end
    end
    return best
end

function Cx.CheckHeld(char, root, hum)
    local now = os.clock()
    local seat = hum.SeatPart
    if not seat and hum.MoveDirection.Magnitude > 0.1 then Cx.walkedAt = now end
    if not S.AntiTp then Cx.taken = nil return end
    if resetting or Cx.holdBusy or now < (Cx.holdNext or 0) then return end
    Cx.holdNext = now + 0.1

    local holder
    if not (seat and seat:IsA("VehicleSeat")) then
        for i, p in ipairs(root:GetConnectedParts(true)) do
            if i > 400 then break end
            if not p:IsDescendantOf(char) then
                holder = Cx.HolderOf(p, i <= 60) -- big builds: ropes only on the nearest parts
                if holder then break end
            end
        end
        local pulled = not holder and seat and Cx.ChairPuller(char, root, hum, seat)
        if pulled then holder, Cx.holdOk = pulled, false end -- sitting down there yourself isn't a yes to this
    end
    if not holder then
        Cx.holdOk, Cx.taken = nil, nil
        -- on a chair you move yourself, the way back moves along
        if not seat or seat.AssemblyLinearVelocity.Magnitude < 8 or Cx.OwnMove(char, hum) then Cx.freeSpot = root.CFrame end
        return
    end
    if Cx.holdOk == nil then
        Cx.holdOk = now < Cx.tpOkUntil or (seat ~= nil and now - (Cx.walkedAt or -99) < 0.7)
    end
    if Cx.holdOk then return end
    Cx.taken = holder

    local freed = BreakForeignJoints(true)
    if seat then
        hum.Sit = false
        hum.Jump = true
    elseif freed == 0 then
        Cx.taken = nil
        return -- your own grab
    end
    local spot = Cx.freeSpot
    Cx.holdBusy = true
    task.delay(0.1, function()
        Cx.holdBusy = false
        -- only once nothing is attached, or their item would be dragged along
        if not (S.AntiTp and spot and root.Parent and Player.Character == char) or JoinedToWorld(root, char) then return end
        root.AssemblyLinearVelocity = Vector3.zero
        Cx.Why("taken by a player", root, hum)
        root.CFrame = spot
        lastSafeCFrame = spot
        Cx.tpFrom, Cx.taken = spot, nil
        if os.clock() - (Cx.holdTold or -99) > 4 then
            Cx.holdTold = os.clock()
            Notify("@" .. holder.Name .. " tried to take you")
        end
    end)
end

function Cx.CheckMoved(char, root, dt)
    local now, pos = os.clock(), root.Position
    if Cx.tpChar ~= char then -- new body: games place you after a spawn, so wait 5 s
        Cx.tpChar, Cx.tpFrom, Cx.tpAfter, Cx.tpHeld = char, nil, now + 5, nil
        Cx.freeSpot, Cx.holdOk = nil, nil
    end
    local from = Cx.tpFrom
    if S.AntiTp and from and now > Cx.tpAfter and not resetting and not root.Anchored
        and (pos - from.Position).Magnitude > math.max(40, 250 * dt)
        and not (lastSafeCFrame and (lastSafeCFrame.Position - pos).Magnitude < 12)
        and not Cx.OwnMove(char, char:FindFirstChildOfClass("Humanoid"))
        and not Cx.GameMoves(char, from.Position, pos) then
        if now - (Cx.tpFirst or -99) > 5 then Cx.tpFirst, Cx.tpCount = now, 0 end
        Cx.tpCount += 1
        if Cx.tpCount <= 2 then
            Cx.tpHeld = { to = root.CFrame, at = now }
            Cx.Why("sudden teleport", root, char:FindFirstChildOfClass("Humanoid"))
            root.CFrame = from
            root.AssemblyLinearVelocity = Vector3.zero
            Notify("pulled you back")
            return
        end
        -- the game insists: let it, and leave it alone for a while
        Cx.tpAfter = now + 8
        Notify("teleport allowed")
    end
    Cx.tpFrom = root.CFrame
end

task.wait()
Section(Pages.character, "movement")
-- walk: on a phone a small push on the stick walks; a keyboard always runs, so the walk animation
-- never shows. This makes the push small. Your WalkSpeed itself isn't touched.
do
    local key = "LeftControl" -- not Shift: that's Roblox's Shift Lock key
    local saved = ReadJSON("walk.json", nil)
    if type(saved) == "table" then
        if saved.key == false then
            key = nil
        elseif type(saved.key) == "string" and pcall(function() return Enum.KeyCode[saved.key] end) then
            key = saved.key
        end
    end
    local function KeyText()
        return key == nil and "NONE" or key == "LeftControl" and "CTRL" or key == "LeftShift" and "SHIFT" or string.upper(Cx.KeyLabel(key))
    end

    -- the switch only decides whether the key works; the key starts and stops the walking
    local walking, downAt = false, nil
    local function Walk(on)
        walking = on
        pcall(function() RunService:UnbindFromRenderStep("TokiMekiSlow") end)
        if not on then return end
        -- after Roblox's own controls, so it has the last word
        RunService:BindToRenderStep("TokiMekiSlow", Enum.RenderPriority.Input.Value + 2, function()
            if Cx.flying or S.Freecam then return end
            local _, root, hum = GetParts()
            if not hum or hum.SeatPart then return end -- driving stays normal
            -- Roblox's Animate script shows only the walk up to 6.4 studs a second (less for a short body)
            local r15 = hum.RigType == Enum.HumanoidRigType.R15
            local slow = 6.2 * (r15 and math.clamp(hum.HipHeight / 2, 0.6, 1) or 1)
            if hum.WalkSpeed <= slow then return end
            local mv = Cx.MoveInput()
            local cam = workspace.CurrentCamera
            if mv.Magnitude < 0.01 or not cam then return end
            if mv.Magnitude > 1 then mv = mv.Unit end
            -- the direction is worked out from where the camera faces, never from how far it looks up or
            -- down: close behind you in Shift Lock that made the step too small to move
            local look = cam.CFrame.LookVector
            local ahead = Vector3.new(look.X, 0, look.Z)
            if ahead.Magnitude < 0.05 then ahead = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z) end
            if ahead.Magnitude < 0.05 then return end
            ahead = ahead.Unit
            Player:Move((ahead * -mv.Z + ahead:Cross(Vector3.yAxis) * mv.X) * (slow / hum.WalkSpeed), false)
        end)
    end
    function Cx.ShowWalk(on)
        downAt = nil
        Walk(false) -- switched on: waits for the key. Switched off: back to running, the key does nothing
        if on then Notify(key and "walk on · press " .. KeyText() or "walk on · choose a key") end
    end
    ToggleRow(Pages.character, "walk", "on = the walk key works", "SlowWalk", Cx.ShowWalk)

    -- If you choose Shift: SHIFT LOCK uses that key too. Then a tap belongs to Shift Lock, and only holding it walks:
    -- otherwise every switch of Shift Lock left you walking slowly, as if you were stuck.
    local flipAt, lockSeen, told, hits = -99, false, false, 0
    local locked = UIS.MouseBehavior == Enum.MouseBehavior.LockCenter
    Bind(UIS:GetPropertyChangedSignal("MouseBehavior"), function()
        local now = UIS.MouseBehavior == Enum.MouseBehavior.LockCenter
        if now ~= locked and not Holder.Visible then flipAt = os.clock() end -- (with the window open we free the mouse ourselves)
        locked = now
    end)
    local function SharesLock(processed)
        if lockSeen then return true end -- some games put their own shift lock on Ctrl
        if key ~= "LeftShift" and key ~= "RightShift" then return false end
        if processed then return true end
        local on = false
        pcall(function()
            on = Player.DevEnableMouseLock
                and UserSettings():GetService("UserGameSettings").ControlMode == Enum.ControlMode.MouseLockSwitch
        end)
        return on
    end
    -- tap the key = keep walking until the next tap, hold the key = only while you hold it
    Bind(UIS.InputBegan, function(input, processed)
        if not S.SlowWalk or not key or input.KeyCode.Name ~= key or Cx.capturing or UIS:GetFocusedTextBox() then return end
        if Cx.flying or S.Freecam then return end -- Shift goes down / faster there
        local my = os.clock()
        downAt = my
        if SharesLock(processed) then
            if walking then Walk(false) end
            if not told then
                told = true
                Notify("shift lock is on this key · hold it to walk")
            end
            task.delay(0.3, function()
                if downAt == my and S.SlowWalk then Walk(true) end
            end)
            return
        end
        Walk(not walking)
        Notify(walking and "walking" or "running")
        task.delay(0.15, function() -- a game's own shift lock: the mouse got locked or freed by this same key
            if math.abs(flipAt - my) >= 0.15 then hits = 0 return end
            hits += 1 -- Ctrl: twice in a row, or pressing Shift and Ctrl together once would count
            if hits >= 2 or key == "LeftShift" or key == "RightShift" then
                lockSeen = true
                if walking and downAt ~= my then Walk(false) end
            end
        end)
    end)
    Bind(UIS.InputEnded, function(input)
        if not downAt or input.KeyCode.Name ~= key then return end
        local held = os.clock() - downAt
        downAt = nil
        if walking and (held > 0.35 or SharesLock(false)) then -- it was held, not tapped
            Walk(false)
            Notify("running")
        end
    end)
    Bind(UIS.WindowFocusReleased, function() -- switched to another window with the key down: its release never comes
        if downAt then
            downAt = nil
            Walk(false)
        end
    end)

    local keyBtn
    local row = ButtonRow(Pages.character, "walk key", "tap or hold it · click to change", KeyText(), function()
        if Cx.capturing then return end
        Cx.capturing = true
        keyBtn.Text = "PRESS..."
        local conn
        conn = Bind(UIS.InputBegan, function(input)
            if input.UserInputType ~= Enum.UserInputType.Keyboard then return end
            conn:Disconnect()
            local k = input.KeyCode
            if k == Enum.KeyCode.Backspace then
                key = nil
            elseif k == Enum.KeyCode.RightShift then
                Notify("right shift opens the window")
            elseif k ~= Enum.KeyCode.Escape and k ~= Enum.KeyCode.Unknown then
                key = k.Name
                for _, b in ipairs(Cx.EmoteBinds) do
                    if b.key == key then Notify("also an emote speed key") end
                end
            end
            lockSeen, told, hits = false, false, 0 -- another key: find out again
            WriteJSON("walk.json", { key = key or false })
            keyBtn.Text = KeyText()
            task.defer(function() Cx.capturing = false end)
        end)
    end)
    keyBtn = row:FindFirstChildOfClass("TextButton")
end
Cx.NumberRow(Pages.character, "walk speed", "blank = game default", "16", function(n)
    Cx.SetWalk(n)
    Notify(n and ("walk speed " .. n) or "walk speed back to default")
end)
Cx.NumberRow(Pages.character, "jump power", "blank = game default", "50", function(n)
    Cx.SetJump(n)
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
ToggleRow(Pages.character, "free cam", "wasd + q/e · right-click look", "Freecam", function(on)
    if on then
        if Cx.flying then Cx.StopFly() end
        StartFreecam()
    else
        StopFreecam()
    end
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
end
-- color theme: recolors the open window right away and saves the pick
Cx.Part(function()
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

    -- the window already fits every screen by itself; this is for taste
    Section(Pages.misc, "window")
    local sizeBtn
    local sizeRow = ButtonRow(Pages.misc, "window size", "fits your screen · tap to change", Cx.windowName or "NORMAL", function()
        local at = 2
        for i, size in ipairs(Cx.SIZES) do
            if size[1] == (Cx.windowName or "NORMAL") then at = i end
        end
        local size = Cx.SIZES[at % #Cx.SIZES + 1]
        Cx.windowName = size[1]
        Cx.windowPick = size[2]
        sizeBtn.Text = size[1]
        WriteJSON("window.json", { size = size[1] })
        Cx.Refit()
    end)
    sizeBtn = sizeRow:FindFirstChildOfClass("TextButton")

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
    local labels, swatches = {}, {}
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
            task.spawn(function()
                local map = Cx.ThemeArt(theme[1])
                for _, o in ipairs(GUI:GetDescendants()) do
                    if (o:IsA("ImageLabel") or o:IsA("ImageButton")) and map[o.Image] and not o:GetAttribute("NoTheme") then
                        o.Image = map[o.Image]
                    end
                end
            end)
            Mark()
            WriteJSON("theme.json", { name = theme[1] })
            Notify(theme[1] .. " saved")
        end)
        swatches[theme[1]] = b
    end
    Mark()
    -- get every color's logo and hearts ready in the background, a little after the window opens.
    -- They sit hidden behind their own swatch, so Roblox keeps them loaded while you choose.
    task.spawn(function()
        task.wait(3)
        for _, theme in ipairs(Cx.THEMES) do
            local ready = {}
            for _, file in pairs(Cx.themeFiles) do
                if not Alive then return end
                local url = Cx.ThemePicture(file, theme[1])
                if url ~= "" then
                    local pic = New("ImageLabel", {
                        Image = url, BackgroundTransparency = 1, ZIndex = 1, ScaleType = Enum.ScaleType.Fit,
                        AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(20, 20),
                        Position = UDim2.fromScale(0.5, 0.5), Parent = swatches[theme[1]],
                    })
                    pic:SetAttribute("NoTheme", true)
                    table.insert(ready, pic)
                end
                task.wait()
            end
            pcall(function() game:GetService("ContentProvider"):PreloadAsync(ready) end)
        end
    end)
end)

-- sky floor: one huge see-through floor, wider than any map, put right under your
-- feet when you press its key (default P, rebind below). Press again anywhere to
-- move it to your new height. Made on your screen only, so other players don't see it.
Cx.Part(function()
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
end)

-- SHADERS page: NVIDIA-style filter with presets and live sliders, only on your screen.
-- Settings are saved to cherryloader/shaders.json and come back next time.
-- (its own function: Lua allows 200 active locals per function, and the main one is full)
function Cx.BuildShaders()
    local Lighting = game:GetService("Lighting")
    local page = ScrollPage("shaders")

    local FX = {
        exposure = 0, brightness = 0, contrast = 0, saturation = 0,
        warmth = 0, bloom = 0, sunrays = 0, blur = 0, depth = 0,
        haze = 0, sun = 0, -- fog in the distance, strength of the sunlight
        sky = 0, -- which of our painted skies (0 = the game's own)
        -- the four color wheels, each an amount and a hue
        shadow = 0, shadowhue = 210, -- colors the dark parts
        tint = 0, tinthue = 320,     -- colors the bright parts
        glow = 0, glowtop = 270,     -- top of the sky
        glowb = 0, glowlow = 25,     -- the sky near the horizon, haze and sunlight
        mid = 0, midhue = 40, off = 0, offhue = 210, -- the middle tones, everything
        liftm = 0, gammam = 0, gainm = 0, offm = 0, -- the wheels' master values: brightness
        strength = 1, -- scales the whole filter; presets keep it
    }
    local BASE = table.clone(FX) -- every slider's resting value
    local stored = ReadJSON("shaders.json", nil)
    if type(stored) == "table" then
        for k, v in pairs(stored) do
            if FX[k] ~= nil and type(v) == "number" then FX[k] = v end
        end
        if stored.glow and not stored.glowb then FX.glowb = FX.glow end -- saved before the wheels
    end

    FX.sky = math.max(math.floor(FX.sky), 0)
    if FX.strength < 0.5 then FX.strength = 1 end -- too low made every filter look off
    local V = table.clone(FX) -- what's on screen right now; fades towards FX
    local fx = {}          -- effect instances while the filter is on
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
    -- the game's own light and air settings we change. The game's value is remembered
    -- (and followed, if the game changes it: day cycles, weather) and put back afterwards.
    local owned = {} -- [object] = { [property] = { base, last } }
    local function Own(o, prop, amount, make)
        local slots = owned[o]
        if not slots then slots = {} owned[o] = slots end
        local now, s = o[prop], slots[prop]
        if not s then
            if amount == 0 then return end
            s = { base = now }
            if Cx.GameLight then s.base = Cx.GameLight(o, prop, now) end
            slots[prop] = s
        elseif now ~= s.last then
            s.base = now
        end
        local v = s.base
        if Cx.FairLight then v = Cx.FairLight(o, prop, v) end -- CLEAR WEATHER: start from the sunny value
        if amount ~= 0 then v = make(v) end
        s.busy = true
        if v ~= now then o[prop] = v end
        s.last = o[prop]
        s.busy = false
    end
    function Cx.OwnSlot(o, prop) return owned[o] and owned[o][prop] end
    local function GiveBack()
        local all = owned
        owned = {}
        for o, slots in pairs(all) do
            for prop, s in pairs(slots) do
                pcall(function() if o[prop] == s.last then o[prop] = s.base end end)
            end
        end
    end
    -- the map's own Atmosphere or Sky; ours only while it's needed and the map has none
    local function MapObject(class, key, needed, props)
        local theirs
        for _, o in ipairs(Lighting:GetChildren()) do
            if o:IsA(class) and o ~= fx[key] then theirs = o break end
        end
        if fx[key] and (theirs or not needed or fx[key].Parent ~= Lighting) then
            owned[fx[key]] = nil
            fx[key]:Destroy()
            fx[key] = nil
        end
        if theirs then return theirs end
        if needed and not fx[key] then
            props.Name, props.Parent = "CherryFx", Lighting
            fx[key] = New(class, props)
        end
        return fx[key]
    end

    -- Photo credits: Milky Way: ESO/S. Brunier (CC BY 4.0), recolored
    -- At night Roblox darkens the sky picture itself, so even the starry ones use a daytime clock;
    -- dim turns the sunlight down instead.
    -- PAINTED SKIES: a picture of the sky plus light that fits it: time of day (sun height),
    -- the light in open shade, indoors, on sunlit surfaces, and the color of the far haze
    local rgb = Color3.fromRGB
    -- up / low: its colors at the top and the horizon (the wheels start from these)
    -- look: the picture settings that go with it
    -- clouds: big clouds float past and change shape; the color is for the thin ones up high.
    -- curtains: aurora that ripples (which one, direction, height).
    -- stars / count: twinkling stars. shots: shooting stars, rain: how many at once.
    -- fixed: things that stay in one place and glow, sway or bob. birds / streams: flocks, petals far away.
    -- air: what floats in the wind around you
    -- six: every direction has its own picture. space: its own sun, moon and stars, clear air
    local SKIES = {
        { name = "sunset", six = true, space = true, up = rgb(92, 56, 150), low = rgb(255, 170, 116), clock = 17, out = rgb(150, 104, 130), amb = rgb(66, 44, 60),
            top = rgb(80, 34, 8), haze = rgb(255, 170, 124), look = { contrast = 0.05, bloom = 0.25 },
            clouds = rgb(255, 160, 152), stars = rgb(255, 232, 226), count = 20, shots = rgb(255, 226, 200), air = { "glow" }, glow = rgb(255, 190, 130) },
        { name = "golden", six = true, space = true, up = rgb(44, 116, 206), low = rgb(255, 232, 176), clock = 15.5, out = rgb(150, 146, 140), amb = rgb(66, 62, 58),
            top = rgb(54, 36, 6), haze = rgb(255, 228, 180), look = { warmth = 0.05, contrast = 0.05, bloom = 0.15 },
            clouds = rgb(255, 250, 240), air = { "glow" }, glow = rgb(255, 236, 170), birds = rgb(66, 78, 128),
            fixed = {
                { pic = "rays_1", az = 0, el = 24, wide = 120, color = rgb(255, 248, 222), sway = 5, pace = 0.16, dim = 0.55, wave = 0.3 },
                { pic = "rays_2", az = 0, el = 24, wide = 108, color = rgb(255, 238, 196), sway = -6, pace = 0.23, dim = 0.6, wave = 0.35 },
                { pic = "halo", az = 0, el = 24, wide = 62, color = rgb(255, 250, 226), pace = 0.5, dim = 0.35, wave = 0.3 },
            } },
        { name = "cherry", six = true, space = true, up = rgb(108, 130, 228), low = rgb(255, 222, 230), clock = 15, out = rgb(156, 134, 156), amb = rgb(72, 58, 70),
            top = rgb(40, 14, 28), haze = rgb(255, 214, 226), look = { contrast = 0.04, bloom = 0.18 },
            clouds = rgb(255, 236, 246), stars = rgb(255, 255, 255), count = 26, air = { "petals", "glow" }, glow = rgb(255, 214, 236), streams = true,
            fixed = {
                { pic = "halo", az = 0, el = 34, wide = 46, color = rgb(255, 246, 252), pace = 0.5, dim = 0.1, wave = 0.35 },
                { pic = "heart_cloud", az = 44, el = 29, wide = 19, bob = 0.8, pace = 0.45 },
            } },
        { name = "lavender", six = true, space = true, up = rgb(94, 64, 180), low = rgb(244, 214, 255), clock = 15, out = rgb(142, 122, 174), amb = rgb(64, 54, 84),
            top = rgb(34, 14, 50), haze = rgb(226, 194, 252), look = { contrast = 0.04, bloom = 0.2 },
            clouds = rgb(244, 230, 255), stars = rgb(255, 246, 255), count = 36, shots = rgb(246, 226, 255), air = { "hearts", "glow" }, glow = rgb(232, 206, 255),
            fixed = {
                { pic = "moon", az = 4, el = 34, wide = 30, sway = 4, bob = 0.5, pace = 0.4 },
            } },
        { name = "aurora", six = true, space = true, up = rgb(8, 16, 40), low = rgb(24, 84, 86), clock = 14, dim = 0.3, out = rgb(74, 128, 122),
            amb = rgb(30, 58, 58), top = rgb(0, 50, 34), haze = rgb(30, 92, 90), look = { contrast = 0.05, bloom = 0.3 },
            curtains = { { 1, 190, 34 }, { 2, 120, 34 }, { 3, 20, 34 }, { 1, 285, 34 } },
            air = { "snow", "glow" }, glow = rgb(170, 255, 226), stars = rgb(210, 255, 240), count = 50, shots = rgb(200, 255, 236) },
    }
    -- saved by name, so adding or removing skies doesn't change yours
    FX.sky = 0
    for i, sky in ipairs(SKIES) do
        if type(stored) == "table" and stored.skyname == sky.name then FX.sky = i end
    end
    V.sky = FX.sky
    -- the game's own day cycle keeps moving the clock: hold ours, remember theirs for later
    local clock = {}
    local function Clock(hour)
        if hour == clock.want then return end
        if clock.conn then clock.conn:Disconnect() clock.conn = nil end
        if not clock.want then clock.base = Lighting.ClockTime end
        clock.want = hour
        Lighting.ClockTime = hour or clock.base
        if not hour then return end
        clock.conn = Lighting:GetPropertyChangedSignal("ClockTime"):Connect(function()
            local now = Lighting.ClockTime
            if math.abs(now - hour) < 0.01 then return end
            clock.base = now
            Lighting.ClockTime = hour
        end)
    end

    local Apply
    -- a sky picture is used straight from its file, without reading it first: that's what made
    -- skies slow. A changed picture needs a new file name (sky6_ -> sky7_).
    -- Downloading and saving stops the game for a moment, longer for bigger files (600 KB: a quarter
    -- second). So the skies are small jpg files, and only one picture is saved per frame.
    local saved = 0 -- when the last one was saved
    local function SkyPicture(name)
        local path = DIR .. "/" .. name
        if not isfile(path) then
            Cx.Folder(DIR)
            local data = Cx.Get(Cx.repo .. name)
            assert(data:sub(2, 4) == "PNG" or data:sub(1, 3) == "\255\216\255", "download failed")
            repeat task.wait() until os.clock() - saved > 0.03
            saved = os.clock()
            writefile(path, data)
            saved = os.clock()
            task.wait()
        end
        return getcustomasset(path)
    end
    local LoadSky
    function LoadSky(sky) -- the first time you point at or pick a sky
        if sky.loading then return end
        sky.loading = true
        task.spawn(function()
            local parts, got, left = {}, {}, 0
            for _, f in ipairs({ "Ft", "Bk", "Lf", "Rt", "Up", "Dn" }) do
                -- six: every direction has its own picture. The others repeat one side four times
                parts[f] = sky.six and f:lower() or f == "Up" and "up" or f == "Dn" and "down" or "side"
            end
            for _, part in pairs(parts) do
                if got[part] == nil then
                    got[part] = false
                    left += 1
                    task.delay(left * 0.06, function() -- shortly after each other
                        local name = sky.name .. "_" .. part
                        name = sky.png and (sky.png .. name .. ".png") or ("sky6_" .. name .. ".jpg")
                        local ok, url = pcall(SkyPicture, name)
                        if ok and url then got[part] = url else warn("[TokiMeki] " .. name .. ": " .. tostring(url)) end
                        left -= 1
                    end)
                end
            end
            while left > 0 do task.wait() end
            local face, ids = {}, {}
            for f, part in pairs(parts) do face["Skybox" .. f] = got[part] end
            for part, url in pairs(got) do
                if not url then
                    sky.failed = true -- picking it again tries again
                    Notify("sky picture didn't load")
                    return
                end
                table.insert(ids, url)
            end
            -- swap it in once it's ready, so there's no empty sky in between
            local ready, bad = false, false
            task.spawn(function()
                pcall(function()
                    game:GetService("ContentProvider"):PreloadAsync(ids, function(id, status)
                        if status ~= Enum.AssetFetchStatus.Success then
                            bad = true
                            warn("[TokiMeki] " .. sky.name .. " sky: " .. tostring(status) .. " " .. tostring(id))
                        end
                    end)
                end)
                ready = true
            end)
            local t0, told = os.clock(), false
            while not ready and os.clock() - t0 < 4 do
                task.wait()
                if not told and os.clock() - t0 > 0.7 and SKIES[FX.sky] == sky then
                    told = true
                    Notify("loading " .. sky.name .. "...")
                end
            end
            task.spawn(function() -- skyload.json: how many seconds each sky took, to find slow ones
                while not ready and os.clock() - t0 < 60 do task.wait(0.1) end
                Cx.skyTook = Cx.skyTook or {}
                Cx.skyTook[sky.name] = math.floor((os.clock() - t0) * 10) / 10
                WriteJSON("skyload.json", Cx.skyTook)
            end)
            if bad and not sky.png then -- no jpg here: the same sky as png
                sky.png, sky.loading = sky.name == "aurora" and "sky5_" or "sky4_", false
                LoadSky(sky)
                return
            end
            sky.face = face
            if S.Shaders and SKIES[FX.sky] == sky then Apply() end
        end)
    end

    -- MOVING SKY: the picture itself stays still. In front of it, far behind the map, separate clouds
    -- float past in the wind, stars twinkle where they are and the aurora waves; petals or lights
    -- fall around you. All of it hangs on invisible parts that follow your camera, only on your screen.
    local FAR = 5000
    local move = {}
    local function StopMove()
        if move.conn then move.conn:Disconnect() end
        for _, part in ipairs(move.parts or {}) do part:Destroy() end
        move = {}
    end
    local function InOut(peak) -- invisible, visible, invisible again
        return NumberSequence.new({
            NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.25, peak),
            NumberSequenceKeypoint.new(0.75, peak), NumberSequenceKeypoint.new(1, 1),
        })
    end
    local function Ease(a, b, x)
        x = math.clamp((x - a) / (b - a), 0, 1)
        return x * x * (3 - 2 * x)
    end
    local function Toward(az, el)
        return Vector3.new(math.sin(az) * math.cos(el), math.sin(el), math.cos(az) * math.cos(el))
    end
    local function StartMove(sky)
        local m = { name = sky.name, parts = {}, lite = Cx.lite }
        move = m
        -- light: fewer pictures, and clouds keep one shape (six shapes each is most of the memory)
        local lite = Cx.lite > 0
        local shapes = lite and 1 or 6
        local function FlatPart(size)
            local part = New("Part", {
                Name = "CherryFx", Anchored = true, CanCollide = false, CanTouch = false, CanQuery = false,
                CastShadow = false, Transparency = 1, Size = size, Parent = workspace.CurrentCamera,
            })
            table.insert(m.parts, part)
            return part
        end
        local centre = FlatPart(Vector3.one)
        task.spawn(function()
            local names = { "twinkle.png" }
            local function Need(...)
                for _, name in ipairs({ ... }) do
                    if not table.find(names, name .. ".png") then table.insert(names, name .. ".png") end
                end
            end
            local function NeedReel(name)
                for k = 1, shapes do Need(name .. "_" .. k) end
            end
            if sky.clouds then
                for k = 1, 3 do NeedReel("cloud_" .. sky.name .. "_" .. k) end
                Need("wisp_1", "wisp_2")
            end
            for _, c in ipairs(sky.curtains or {}) do NeedReel("aurora_" .. c[1]) end
            for _, d in ipairs(sky.fixed or {}) do Need(d.pic) end
            if sky.birds then Need("birds") end
            if sky.streams then Need("petals_1", "petals_2") end
            for _, kind in ipairs(sky.air or {}) do
                if kind ~= "glow" then Need(kind == "snow" and "flake" or kind == "hearts" and "heart_soft" or "petal") end
            end
            local pic, ids = {}, {}
            for _, name in ipairs(names) do
                local ok, url = pcall(SkyPicture, name)
                if ok then
                    pic[name] = url
                    table.insert(ids, url)
                else
                    warn("[TokiMeki] " .. name .. ": " .. tostring(url))
                end
            end
            pcall(function() game:GetService("ContentProvider"):PreloadAsync(ids) end)
            if move ~= m or not Alive then return end

            local rnd = Random.new()
            local cam = workspace.CurrentCamera
            local flat = Vector3.new(cam.CFrame.LookVector.X, 0, cam.CFrame.LookVector.Z)
            flat = flat.Magnitude > 0.01 and flat.Unit or Vector3.new(0, 0, -1)
            local wind = Vector3.new(-flat.Z, 0, flat.X) -- blows across what you're looking at
            local function Floating(name, color)
                local at = New("Attachment", { Parent = centre })
                local gui = New("BillboardGui", { Adornee = at, LightInfluence = 0, AlwaysOnTop = false, Active = false, Parent = centre })
                local img = New("ImageLabel", {
                    Image = pic[name] or "", ImageColor3 = color, ImageTransparency = 1, BackgroundTransparency = 1,
                    Size = UDim2.fromScale(1, 1), Parent = gui,
                })
                return { at = at, gui = gui, img = img, on = true, size = 0 }
            end
            -- Every change to a picture makes Roblox work it out again, so nothing is written that
            -- nobody could see: pictures outside the screen are switched off, tiny steps are left out.
            local clear = {} -- [ImageLabel] = its transparency now
            local function Dim(img, v)
                local was = clear[img]
                if was and math.abs(was - v) < 0.004 and (v < 1 or was == 1) then return end
                clear[img] = v
                img.ImageTransparency = v
            end
            local function Seen(o, on)
                if o.on == on then return end
                o.on = on
                o.gui.Enabled = on
            end
            local edge = 1.6 -- how far from the middle of the screen its corners are (radians)
            -- a picture this wide (degrees) in that direction. Pictures always face the screen, which
            -- stretches them at its edges: this evens that out
            local eyeLook = cam.CFrame.LookVector
            local function Show(o, way, dist, wide, tall)
                local ahead = way:Dot(eyeLook)
                local on = ahead > 0.03 and math.acos(math.min(ahead, 1)) < edge + math.atan(wide * 0.71) + 0.12
                Seen(o, on)
                if not on then return end
                o.at.Position = way * dist
                local size = dist * wide * math.sqrt(ahead)
                if math.abs(size - o.size) > size * 0.002 then
                    o.size = size
                    o.gui.Size = UDim2.fromScale(size, size * tall)
                end
            end
            -- a picture in six shapes that melt into each other, round and round
            local function Reel(name, color)
                local o = Floating(name .. "_1.png", color)
                o.reel, o.start = { o.img }, rnd:NextNumber(0, 6)
                for k = 2, shapes do
                    o.reel[k] = New("ImageLabel", {
                        Image = pic[name .. "_" .. k .. ".png"] or "", ImageColor3 = color, ImageTransparency = 1, Visible = false,
                        BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = o.gui,
                    })
                end
                return o
            end
            local function Play(o, at, seen, solid)
                if not o.on then return end
                if shapes == 1 then Dim(o.img, 1 - seen) return end
                at = (at + o.start) % 6
                local this = math.floor(at) + 1
                local after, q = this % 6 + 1, at % 1
                if o.this ~= this then
                    o.this = this
                    for k, img in ipairs(o.reel) do
                        img.ZIndex = k == after and 2 or 1
                        img.Visible = k == this or k == after
                        Dim(img, 1)
                    end
                end
                -- a cloud must never turn see-through: the next shape covers this one before it goes. Light just blends
                local old = solid and math.min((1 - q) / 0.15, 1) or math.cos(q * math.pi / 2)
                local new = solid and math.min(q / 0.85, 1) or math.sin(q * math.pi / 2)
                Dim(o.reel[this], 1 - seen * old)
                Dim(o.reel[after], 1 - seen * new)
            end
            local passing, twinkles, curtains, fixed, birds = {}, {}, {}, {}, {}
            -- along: where it is on its way past you, side: how far off that way is, high: overhead
            local function Pass(name, color, k, count, speed, big, tall, high, side)
                local o = high and Floating(name .. ".png", color) or Reel(name, color)
                o.side = (k % 2 == 0 and 1 or -1) * side
                o.along = -2.6 + 5.2 * (k - rnd:NextNumber(0.2, 0.8)) / count
                o.speed, o.big, o.tall, o.high = speed, big, tall, high
                table.insert(passing, o)
                return o
            end
            if sky.clouds then
                local many, thin = lite and 7 or 10, lite and 4 or 8
                for k = 1, many do
                    Pass("cloud_" .. sky.name .. "_" .. (k % 3 + 1), WHITE, k, many, rnd:NextNumber(0.016, 0.024), rnd:NextNumber(1, 1.35), 0.5, nil, rnd:NextNumber(0.95, 1.6))
                end
                for k = 1, thin do
                    Pass("wisp_" .. (k % 2 + 1), sky.clouds, k, thin, rnd:NextNumber(0.02, 0.028), rnd:NextNumber(0.8, 1.3), 0.375, rnd:NextNumber(0.6, 0.9), rnd:NextNumber(0.5, 1.5))
                end
            end
            if sky.streams then
                for k = 1, lite and 2 or 4 do
                    local o = Pass("petals_" .. (k % 2 + 1), WHITE, k, lite and 2 or 4, rnd:NextNumber(0.07, 0.11), rnd:NextNumber(0.55, 0.9), 0.5, rnd:NextNumber(0.3, 0.75), rnd:NextNumber(0.7, 1.2))
                    o.near, o.phase = true, k * 1.3
                end
            end
            for k = 1, math.floor((sky.count or 0) * (lite and 0.4 or 1)) do
                local o = Floating("twinkle.png", sky.stars)
                o.way = Toward(rnd:NextNumber(0, 2 * math.pi), math.rad(rnd:NextNumber(12, 75)))
                o.at.Position = o.way * (FAR + 2500)
                o.size = (FAR + 2500) * (k % 5 == 0 and rnd:NextNumber(0.075, 0.1) or rnd:NextNumber(0.028, 0.055))
                o.pace, o.phase = rnd:NextNumber(0.9, 2.6), rnd:NextNumber(0, 6.28)
                twinkles[k] = o
            end
            for k, c in ipairs(sky.curtains or {}) do
                local o = Reel("aurora_" .. c[1], WHITE)
                o.az, o.el, o.pace, o.phase = c[2], c[3], rnd:NextNumber(0.5, 0.8), k * 1.7
                curtains[k] = o
            end
            for k, d in ipairs(sky.fixed or {}) do
                local o = Floating(d.pic .. ".png", d.color or WHITE)
                o.d, o.phase, o.wide = d, k * 2.1, 2 * math.tan(math.rad(d.wide / 2))
                fixed[k] = o
            end
            if sky.birds then -- a flock of five, flying in a V
                for flock = 1, 1 do
                    local lead = { along = -2 + flock * 1.1, side = (flock == 2 and -1 or 1) * rnd:NextNumber(0.8, 1.1), high = rnd:NextNumber(0.26, 0.42), speed = rnd:NextNumber(0.03, 0.04) }
                    for k = 1, 5 do
                        local o = Floating("birds.png", sky.birds)
                        o.img.ImageRectSize = Vector2.new(128, 64)
                        local row = math.floor(k / 2)
                        o.lead, o.first = lead, k == 1
                        o.back, o.out = row * rnd:NextNumber(0.045, 0.06), (k % 2 == 0 and 1 or -1) * row * rnd:NextNumber(0.022, 0.032)
                        o.wide, o.phase = rnd:NextNumber(0.034, 0.044), rnd:NextNumber(0, 8)
                        table.insert(birds, o)
                    end
                end
            end
            local shots = {}
            if sky.shots then
                for k = 1, sky.rain or 1 do
                    local tail, head = New("Attachment", { Parent = centre }), New("Attachment", { Parent = centre })
                    shots[k] = { tail = tail, head = head, at = os.clock() + 1.5 + (k - 1) * 0.35, beam = New("Beam", {
                        Attachment0 = tail, Attachment1 = head, FaceCamera = true, Segments = 1, Width0 = 0, Width1 = 8,
                        Color = ColorSequence.new(sky.shots), LightEmission = 1, LightInfluence = 0, Enabled = false,
                        Transparency = NumberSequence.new(1, 0), Parent = centre,
                    }) }
                end
            end
            local breezes, ray, roofAt, gustAt = {}, RaycastParams.new(), 0, os.clock() + 6
            ray.FilterType = Enum.RaycastFilterType.Exclude
            for _, kind in ipairs(sky.air or {}) do
                local falls = kind == "petals" or kind == "snow"
                local b = { kind = kind, lift = Vector3.new(0, falls and 22 or 4, 0), part = FlatPart(falls and Vector3.new(80, 1, 80) or Vector3.new(60, 18, 60)) }
                local set = kind == "petals" and {
                    Texture = pic["petal.png"] or "", LightInfluence = 0.4, Rate = 13, Lifetime = NumberRange.new(8, 11),
                    EmissionDirection = Enum.NormalId.Bottom, Speed = NumberRange.new(2, 4), SpreadAngle = Vector2.new(35, 35),
                    Acceleration = wind * 0.8 + Vector3.new(0, -0.15, 0), Rotation = NumberRange.new(0, 360), RotSpeed = NumberRange.new(-110, 110),
                    Size = NumberSequence.new(0.42, 0.34), Transparency = InOut(0.05),
                } or kind == "snow" and {
                    Texture = pic["flake.png"] or "", Color = ColorSequence.new(Color3.fromRGB(226, 255, 250)), LightEmission = 0.5, LightInfluence = 0,
                    Rate = 16, Lifetime = NumberRange.new(8, 12), EmissionDirection = Enum.NormalId.Bottom, Speed = NumberRange.new(1.6, 3),
                    SpreadAngle = Vector2.new(25, 25), Acceleration = wind * 0.25, Size = NumberSequence.new(0.2, 0.14), Transparency = InOut(0.15),
                } or kind == "hearts" and { -- a few small ones, rising like bubbles
                    Texture = pic["heart_soft.png"] or "", LightEmission = 0.3, LightInfluence = 0, Rate = 3, Lifetime = NumberRange.new(5, 8),
                    EmissionDirection = Enum.NormalId.Top, Speed = NumberRange.new(0.6, 1.4), SpreadAngle = Vector2.new(20, 20),
                    Acceleration = wind * 0.15, Rotation = NumberRange.new(-20, 20), RotSpeed = NumberRange.new(-12, 12),
                    Size = NumberSequence.new(0.22, 0.34), Transparency = InOut(0.2),
                } or {
                    Texture = pic["twinkle.png"] or "", Color = ColorSequence.new(sky.glow), LightEmission = 1, LightInfluence = 0,
                    Rate = 6, Lifetime = NumberRange.new(4, 7), Speed = NumberRange.new(0.2, 0.7), SpreadAngle = Vector2.new(180, 180),
                    Acceleration = wind * 0.1 + Vector3.new(0, 0.08, 0), Size = NumberSequence.new(0.28, 0.12), Transparency = InOut(0.25),
                }
                if lite then set.Rate *= 0.5 end
                set.Parent = b.part
                b.air = New("ParticleEmitter", set)
                table.insert(breezes, b)
            end

            local starsAt, held, half, eyeAt = 0, 0, 0, nil
            local calm, quick = lite and 0.05 or 0.032, lite and 0.032 or 0.015 -- seconds between two drawings
            m.conn = RunService.RenderStepped:Connect(Cx.Timed(function(dt)
                local view = workspace.CurrentCamera
                if not view or not centre.Parent then return end
                local now, eye = os.clock(), view.CFrame.Position
                -- the sky is so far away that two steps of yours don't show: moving it moves every picture on it
                local moved = not eyeAt or (eye - eyeAt).Magnitude > 2
                if moved then
                    eyeAt = eye
                    centre.CFrame = CFrame.new(eye)
                end
                local look = view.CFrame.LookVector
                -- it all drifts slowly: 30 times a second is enough, a little more while you turn the camera
                held += dt
                local draw = held >= calm or held >= quick and (look - eyeLook).Magnitude > 0.0005
                if draw then
                eyeLook, dt, held = look, held, 0
                local screen, tall = view.ViewportSize, math.tan(math.rad(view.FieldOfView / 2))
                edge = math.atan(tall * math.sqrt(1 + (screen.X / math.max(screen.Y, 1)) ^ 2))
                for _, o in ipairs(passing) do
                    o.along += o.speed * dt
                    if o.along > 2.6 then o.along -= 5.2 end -- gone in the distance: comes in again on the other side
                    local high = o.high or 0
                    if o.near then high += 0.05 * math.sin(now * 0.7 + o.phase) end
                    local spot = flat * o.side + wind * o.along + Vector3.new(0, high, 0)
                    local off = spot.Magnitude
                    local way = spot.Unit
                    if not o.high then way = (way + Vector3.new(0, 0.21 * o.big / off, 0)).Unit end -- clouds stand on the horizon
                    -- nearer ones in front, thin high ones behind
                    Show(o, way, FAR + (o.near and -400 or o.high and 1500 or 0) + off * 200, o.big * 1.68 / off, o.tall)
                    local seen = Ease(2.6, 1.7, math.abs(o.along))
                    if o.reel then
                        Play(o, now / 2.2, seen, true)
                    else
                        if o.on then Dim(o.img, 1 - seen) end
                    end
                end
                for _, o in ipairs(fixed) do
                    local d = o.d
                    local beat = math.sin(now * (d.pace or 0.3) + o.phase)
                    Show(o, Toward(math.rad(d.az), math.rad(d.el + (d.bob or 0) * beat)), FAR + 2200 + o.phase * 20, o.wide, 1)
                    if o.on then
                        Dim(o.img, (d.dim or 0) + (d.wave or 0) * (0.5 + 0.5 * math.sin(now * (d.pace or 0.3) * 1.7 + o.phase)))
                        if d.sway and math.abs(d.sway * beat - (o.turned or 99)) > 0.03 then
                            o.turned = d.sway * beat
                            o.img.Rotation = o.turned
                        end
                    end
                end
                for _, o in ipairs(birds) do
                    local lead = o.lead
                    if o.first then
                        lead.along += lead.speed * dt
                        if lead.along > 2.4 then lead.along -= 4.8 end
                    end
                    local spot = flat * (lead.side + o.out) + wind * (lead.along - o.back)
                        + Vector3.new(0, lead.high + 0.012 * math.sin(now * 0.8 + o.phase), 0)
                    Show(o, spot.Unit, FAR - 300, o.wide / spot.Magnitude, 0.5)
                    if o.on then
                        local glide = math.sin(now * 0.5 + o.phase) > 0.55 -- wings still for a moment
                        local wing = glide and 0 or math.floor(now * 9 + o.phase) % 8
                        if o.wing ~= wing then
                            o.wing = wing
                            o.img.ImageRectOffset = Vector2.new(wing * 128, 0)
                        end
                        Dim(o.img, 1 - 0.85 * Ease(2.4, 1.6, math.abs(lead.along)))
                    end
                end
                for _, o in ipairs(curtains) do
                    Show(o, Toward(math.rad(o.az), math.rad(o.el)), FAR + 3000 + o.phase, 2 * math.tan(math.rad(42)), 0.75)
                    Play(o, now / 1.8, 0.8 + 0.2 * math.sin(now * o.pace + o.phase))
                end
                end
                if now > starsAt then -- every other star each time: 15 times a second for each
                    starsAt = now + 0.033
                    half = 1 - half
                    local near = math.cos(math.min(edge + 0.2, 1.5))
                    for k = 1 + half, #twinkles, 2 do
                        local o = twinkles[k]
                        local on = o.way:Dot(eyeLook) > near
                        Seen(o, on)
                        if on then
                            local glow = (0.5 + 0.5 * math.sin(now * o.pace + o.phase)) ^ 2
                            local size = o.size * (0.45 + 0.55 * glow)
                            o.gui.Size = UDim2.fromScale(size, size)
                            Dim(o.img, 0.85 - 0.85 * glow)
                            o.img.Rotation = 10 * math.sin(now * o.pace * 0.5 + o.phase)
                        end
                    end
                end
                local roofed
                if now > roofAt then -- none of it indoors; your own hat isn't a roof
                    roofAt = now + 0.5
                    ray.FilterDescendantsInstances = { Player.Character }
                    roofed = workspace:Raycast(eye, Vector3.new(0, 60, 0), ray) ~= nil
                end
                local gust = now > gustAt
                if gust then gustAt = now + rnd:NextNumber(7, 13) end
                for _, b in ipairs(breezes) do
                    if moved then b.part.CFrame = CFrame.new(eye + b.lift) end
                    if roofed ~= nil then b.air.Enabled = not roofed end
                    if gust and b.kind == "petals" and b.air.Enabled then b.air:Emit(16) end -- a gust of wind
                end
                for k, shot in ipairs(shots) do
                    if now > shot.at then
                        if not shot.from then -- somewhere in the part of the sky you're looking at; the others follow the first
                            local lead = shots[1]
                            if k == 1 or not lead.az then
                                shot.az = math.atan2(eyeLook.X, eyeLook.Z) + math.rad(rnd:NextNumber(-40, 40))
                                shot.side = rnd:NextInteger(0, 1) * 2 - 1
                            else
                                shot.az, shot.side = lead.az + math.rad(rnd:NextNumber(-24, 24)), lead.side
                            end
                            shot.from = Toward(shot.az, math.rad(rnd:NextNumber(26, 52))) * 1500
                            shot.way = Vector3.new(math.cos(shot.az) * shot.side, -0.45, -math.sin(shot.az) * shot.side) * rnd:NextNumber(560, 900)
                            shot.beam.Enabled = true
                        end
                        local q = (now - shot.at) / 0.9
                        shot.head.Position = shot.from + shot.way * math.min(q * 1.3, 1)
                        shot.tail.Position = shot.from + shot.way * math.clamp(q * 1.3 - 0.35, 0, 1) -- the tail catches up at the end
                        shot.beam.Width1 = 8 * math.clamp((1.04 - q) * 4, 0, 1)
                        if q >= 1.04 then
                            shot.beam.Enabled, shot.from = false, nil
                            shot.at = k == 1 and now + rnd:NextNumber(2, 6) or shots[1].at + (k - 1) * rnd:NextNumber(0.2, 0.5)
                            if k > 1 and shot.at < now then shot.at = now + rnd:NextNumber(2, 6) end
                        end
                    end
                end
            end))
        end)
    end
    local function MoveSky(sky)
        local want = sky and sky.name and S.SkyMove and Cx.lite < 2
        if want and move.name == sky.name and move.lite == Cx.lite and move.parts[1].Parent then return end
        StopMove()
        if want then StartMove(sky) end
    end

    -- SKY PAINTER: makes a small PNG from a gradient (colors by height) and our cloud map
    local CRC = {}
    for n = 0, 255 do
        local c = n
        for _ = 1, 8 do
            if bit32.band(c, 1) == 1 then
                c = bit32.bxor(0xEDB88320, bit32.rshift(c, 1))
            else
                c = bit32.rshift(c, 1)
            end
        end
        CRC[n] = c
    end
    local function U32(b, at, v)
        buffer.writeu8(b, at, bit32.band(bit32.rshift(v, 24), 255))
        buffer.writeu8(b, at + 1, bit32.band(bit32.rshift(v, 16), 255))
        buffer.writeu8(b, at + 2, bit32.band(bit32.rshift(v, 8), 255))
        buffer.writeu8(b, at + 3, bit32.band(v, 255))
    end
    local function Seal(out, at, len) -- a chunk's length and checksum
        U32(out, at, len)
        local c = 0xFFFFFFFF
        for i = at + 4, at + 7 + len do
            c = bit32.bxor(CRC[bit32.band(bit32.bxor(c, buffer.readu8(out, i)), 255)], bit32.rshift(c, 8))
        end
        U32(out, at + 8 + len, bit32.bxor(c, 0xFFFFFFFF))
    end
    local function Png(size, raw)
        local n = buffer.len(raw)
        local zlen = 2 + math.ceil(n / 65535) * 5 + n + 4
        local out = buffer.create(57 + zlen)
        buffer.writestring(out, 0, "\137PNG\r\n\26\n")
        buffer.writestring(out, 12, "IHDR")
        U32(out, 16, size)
        U32(out, 20, size)
        buffer.writeu8(out, 24, 8)
        buffer.writeu8(out, 25, 2)
        Seal(out, 8, 13)
        buffer.writestring(out, 37, "IDAT")
        buffer.writeu8(out, 41, 120)
        buffer.writeu8(out, 42, 1)
        local p = 43
        local from = 0
        while from < n do
            local len = math.min(n - from, 65535)
            buffer.writeu8(out, p, from + len >= n and 1 or 0)
            buffer.writeu16(out, p + 1, len)
            buffer.writeu16(out, p + 3, 65535 - len)
            buffer.copy(out, p + 5, raw, from, len)
            p += 5 + len
            from += len
        end
        local a = 1
        local b = 0
        for i = 0, n - 1 do
            a = (a + buffer.readu8(raw, i)) % 65521
            b = (b + a) % 65521
        end
        U32(out, p, b * 65536 + a)
        Seal(out, 33, zlen)
        buffer.writestring(out, 45 + zlen + 4, "IEND")
        Seal(out, 45 + zlen, 0)
        return buffer.tostring(out)
    end
    -- kind: 0 = a side, 1 = up, -1 = down. lut: 512 colors from straight down to straight up
    local function PaintFace(size, kind, lut, mask, cloud)
        local raw = buffer.create(size * (size * 3 + 1))
        local at = 0
        for y = 0, size - 1 do
            at += 1
            local ty = 1 - (y + 0.5) / size * 2
            for x = 0, size - 1 do
                local tx = (x + 0.5) / size * 2 - 1
                local e = 0
                if kind == 0 then
                    e = math.atan2(ty, math.sqrt(tx * tx + 1))
                else
                    e = math.atan2(kind, math.sqrt(tx * tx + ty * ty))
                end
                local k = math.floor((math.deg(e) + 90) / 180 * 511 + 0.5) * 3
                local m = 0
                if mask then
                    m = buffer.readu8(mask, y * size + x) / 255 * 0.8
                end
                local grain = math.random()
                for q = 0, 2 do
                    local v = lut[k + q]
                    v += (cloud[q] - v) * m
                    buffer.writeu8(raw, at, math.clamp(math.floor(v + grain), 0, 255))
                    at += 1
                end
            end
        end
        return Png(size, raw)
    end
    local function MakeLut(stops) -- stops: { height in degrees, r, g, b }
        local lut = {}
        local s = 1
        for i = 0, 511 do
            local e = i / 511 * 180 - 90
            while s < #stops - 1 and e > stops[s + 1][1] do
                s += 1
            end
            local lo = stops[s]
            local hi = stops[s + 1]
            local f = math.clamp((e - lo[1]) / (hi[1] - lo[1]), 0, 1)
            for q = 0, 2 do
                lut[i * 3 + q] = lo[q + 2] + (hi[q + 2] - lo[q + 2]) * f
            end
        end
        return lut
    end

    -- WINDOWS: shiny parts mirror the sky, so our sky would be painted on every window.
    -- Their reflection is off while a sky of ours is on, and comes back after.
    local shiny = Cx.Keep(function(o, was) o.Reflectance = was end)
    local matte = false
    local function Dull(o)
        if o:IsA("BasePart") and o.Reflectance > 0 then
            if not shiny[o] then shiny[o] = o.Reflectance end
            o.Reflectance = 0
        end
    end
    local function Matte(on)
        if on == matte then return end
        matte = on
        task.spawn(function()
            if on then
                Cx.Walk(workspace, function(o)
                    if not matte then return false end
                    if o:IsA("BasePart") then pcall(Dull, o) end
                end)
            else
                for o, was in pairs(shiny) do pcall(function() o.Reflectance = was end) end
                table.clear(shiny)
            end
        end)
    end
    Bind(workspace.DescendantAdded, function(o)
        if matte then pcall(Dull, o) end
    end)

    -- WHEEL SKY: the SKY and HORIZON wheels paint a new sky with these colors. It is painted
    -- a moment after you stop dragging, and swapped in once it has loaded.
    local Made = { count = 0 }
    pcall(function() -- pictures left from earlier runs
        for _, file in ipairs(listfiles(DIR .. "/cache")) do
            if file:find("wheel_%d") then delfile(file) end
        end
    end)
    local function Blend(a, b, k) -- through the color wheel, so blue to orange passes pink, not grey
        local h1, s1, v1 = a:ToHSV()
        local h2, s2, v2 = b:ToHSV()
        return Color3.fromHSV((h1 + ((h2 - h1 + 0.5) % 1 - 0.5) * k) % 1, s1 + (s2 - s1) * k, v1 + (v2 - v1) * k)
    end
    local function CloudMap()
        if Made.mask ~= nil then return Made.mask end
        Made.mask = false
        pcall(function()
            local path = DIR .. "/clouds.bin"
            if not isfile(path) then
                local data = Cx.Get(Cx.repo .. "clouds.bin")
                if #data == 192 * 192 then writefile(path, data) end
            end
            local data = readfile(path)
            if #data == 192 * 192 then Made.mask = buffer.fromstring(data) end
        end)
        return Made.mask
    end
    local function PaintSky(up, low)
        local function Stop(e, k, light)
            local c = Blend(low, up, k)
            return { e, c.R * 255 * light, c.G * 255 * light, c.B * 255 * light }
        end
        local lut = MakeLut({
            Stop(-90, 0, 0.5), Stop(-8, 0, 0.82), Stop(0, 0, 1), Stop(6, 0.08, 1),
            Stop(16, 0.35, 1), Stop(32, 0.68, 1), Stop(58, 1, 1), Stop(90, 1, 0.82),
        })
        local cc = low:Lerp(WHITE, 0.35)
        local cloud = { [0] = cc.R * 255, [1] = cc.G * 255, [2] = cc.B * 255 }
        local mask = CloudMap()
        Made.count += 1
        Cx.Folder(DIR .. "/cache")
        local files, ids = {}, {}
        for i, f in ipairs({ { "side", 192, 0 }, { "up", 64, 1 }, { "down", 64, -1 } }) do
            local path = DIR .. "/cache/wheel_" .. math.floor(tick()) .. "_" .. Made.count .. "_" .. f[1] .. ".png"
            writefile(path, PaintFace(f[2], f[3], lut, f[3] == 0 and mask or nil, cloud))
            files[i], ids[i] = path, getcustomasset(path)
            task.wait()
        end
        pcall(function() game:GetService("ContentProvider"):PreloadAsync(ids) end)
        Made.face = {
            SkyboxFt = ids[1], SkyboxBk = ids[1], SkyboxLf = ids[1], SkyboxRt = ids[1], SkyboxUp = ids[2], SkyboxDn = ids[3],
        }
        Made.haze = low
        for _, path in ipairs(Made.files or {}) do pcall(function() delfile(path) end) end
        Made.files = files
    end
    local function WheelSky(up, low)
        local key = up:ToHex() .. low:ToHex()
        if Made.key == key then return end
        if Made.want ~= key then
            Made.want, Made.at = key, os.clock() + 0.2
            task.delay(0.22, function() Apply() end)
        end
        if Made.busy or os.clock() < Made.at then return end
        Made.busy = true
        task.spawn(function()
            local ok, err = pcall(PaintSky, up, low)
            Made.key, Made.busy = key, false
            if not ok then warn("[TokiMeki] sky wheel: " .. tostring(err)) end
            Apply()
        end)
    end

    function Apply()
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
            fx.cc = New("ColorCorrectionEffect", { Name = "CherryFx", Parent = cam })
            fx.bloom = New("BloomEffect", { Name = "CherryFx", Size = 24, Parent = cam })
            fx.rays = New("SunRaysEffect", { Name = "CherryFx", Spread = 0.8, Parent = cam })
            fx.blur = New("BlurEffect", { Name = "CherryFx", Parent = cam })
            fx.dof = New("DepthOfFieldEffect", {
                Name = "CherryFx", FocusDistance = 25, InFocusRadius = 40, NearIntensity = 0, Parent = cam,
            })
        end
        local m = Cx.fxBypass and 0 or V.strength or 1 -- bypass: COMPARE is held down
        local liftm, gammam, gainm, offm = V.liftm * m, V.gammam * m, V.gainm * m, V.offm * m
        local mid, off = math.clamp(V.mid * m, 0, 1), math.clamp(V.off * m, 0, 1)
        local expo = V.exposure * m + gammam * 0.9
        Own(Lighting, "ExposureCompensation", expo, function(b) return b + expo end)
        fx.cc.Brightness = V.brightness * m + offm * 0.25 + gainm * 0.04
        fx.cc.Contrast = V.contrast * m + gainm * 0.35 - liftm * 0.15 - gammam * 0.1
        fx.cc.Saturation = math.max(V.saturation * m, -1)
        local glow, glowb = math.clamp(V.glow * m, 0, 1), math.clamp(V.glowb * m, 0, 1)
        local tint = Tint(math.clamp(V.warmth * m, -1, 1))
        local wash = WHITE:Lerp(Color3.fromHSV((V.tinthue % 360) / 360, 0.45, 1), math.clamp(V.tint * m, 0, 1))
        local midc = Color3.fromHSV((V.midhue % 360) / 360, 0.75, 1)
        local offc = Color3.fromHSV((V.offhue % 360) / 360, 0.75, 1)
        local wash2, wash3 = WHITE:Lerp(midc, mid * 0.3), WHITE:Lerp(offc, off * 0.45)
        fx.cc.TintColor = Color3.new(
            tint.R * wash.R * wash2.R * wash3.R, tint.G * wash.G * wash2.G * wash3.G, tint.B * wash.B * wash2.B * wash3.B)
        fx.bloom.Intensity = V.bloom * m
        fx.bloom.Threshold = math.max(1.5 - V.bloom * m * 0.6, 0.6) -- only bright things glow, not every white wall
        fx.rays.Intensity = V.sunrays * m
        fx.blur.Size = V.blur * m
        fx.dof.FarIntensity = math.clamp(V.depth * m, 0, 1)
        fx.dof.Enabled = V.depth * m > 0
        fx.bloom.Enabled = V.bloom * m > 0
        fx.rays.Enabled = V.sunrays * m > 0
        fx.blur.Enabled = V.blur * m > 0
        if Cx.lite > 0 then -- these are drawn over the whole screen, hard work for a small graphics chip
            fx.dof.Enabled, fx.blur.Enabled, fx.rays.Enabled = false, false, false
            if Cx.lite > 1 then fx.bloom.Enabled = false end
        end
        fx.cc.Enabled = V.brightness ~= 0 or V.contrast ~= 0 or V.saturation ~= 0 or V.warmth ~= 0
            or V.tint + V.mid + V.off > 0 or liftm ~= 0 or gammam ~= 0 or gainm ~= 0 or offm ~= 0
        local picked = not Cx.fxBypass and SKIES[FX.sky]
        local dim = picked and picked.face and picked.dim or 1
        Own(Lighting, "Brightness", dim ~= 1 and 1 or V.sun * m, function(b) return math.max(b * dim * (1 + V.sun * m), 0) end)
        -- SHADOWS: the light that fills the dark areas takes the color
        local lift = math.clamp(V.shadow * m, 0, 1)
        local base = not Cx.fxBypass and SKIES[FX.sky] or nil -- the painted sky you picked
        local sky = base
        local low
        if glow + glowb > 0 then
            -- the wheels color that sky, or a plain blue one; brightness stays close to it, so night stays night
            local up = base and base.up or Color3.fromRGB(92, 146, 216)
            low = base and base.low or Color3.fromRGB(206, 226, 244)
            local _, _, v1 = up:ToHSV()
            local _, _, v2 = low:ToHSV()
            up = Blend(up, Color3.fromHSV((V.glowtop % 360) / 360, 0.6, 0.35 + v1 * 0.6), glow)
            low = Blend(low, Color3.fromHSV((V.glowlow % 360) / 360, 0.5, 0.4 + v2 * 0.6), glowb)
            WheelSky(up, low)
            if Made.face then
                sky = base and table.clone(base) or {}
                sky.face, sky.haze = Made.face, Made.haze
            end
        else
            Made.face, Made.key, Made.want = nil, nil, nil
        end
        if sky and not sky.face then
            LoadSky(base)
            sky = nil
        end
        local on = sky and 1 or 0
        Clock(sky and sky.clock)
        Matte(sky ~= nil)
        Own(Lighting, "EnvironmentSpecularScale", on, function() return 0 end)
        local space = sky and sky.space and 1 or 0
        local box = MapObject("Sky", "box", sky ~= nil, {})
        if box then
            for _, face in ipairs({ "SkyboxFt", "SkyboxBk", "SkyboxLf", "SkyboxRt", "SkyboxUp", "SkyboxDn" }) do
                Own(box, face, on, function() return sky.face[face] end)
            end
            Own(box, "CelestialBodiesShown", space, function() return false end) -- these bring their own moons and stars
            Own(box, "StarCount", space, function() return 0 end)
        end
        MoveSky(sky)
        local function Fill(b, light)
            if light then b = b:Lerp(light, 0.85) end
            local _, _, bright = b:ToHSV()
            local v = math.max(bright, 0.4)
            local c = b:Lerp(Color3.fromHSV((V.shadowhue % 360) / 360, 0.75, v), lift * 0.7)
            c = c:Lerp(Color3.new(midc.R * v, midc.G * v, midc.B * v), mid * 0.25)
            c = c:Lerp(Color3.new(offc.R * v, offc.G * v, offc.B * v), off * 0.3)
            return c:Lerp(liftm > 0 and WHITE or Color3.new(), math.min(math.abs(liftm) * 0.5, 1)) -- LIFT master
        end
        local dark = lift + mid + off + math.abs(liftm)
        Own(Lighting, "Ambient", dark + on, function(b) return Fill(b, sky and sky.amb) end)
        Own(Lighting, "OutdoorAmbient", dark + on, function(b) return Fill(b, sky and sky.out) end)
        Own(Lighting, "ColorShift_Top", on + mid, function(b) -- sunlit surfaces pick up the horizon and GAMMA
            return (sky and sky.top or b):Lerp(low or b, glowb * 0.25):Lerp(midc, mid * 0.3)
        end)
        local haze = math.clamp(V.haze * m, 0, 1)
        -- ours starts as pale sky blue: Roblox's default brown showed as a grey band past the map's edge
        local pale = Color3.fromRGB(190, 216, 245)
        local air = MapObject("Atmosphere", "air", haze + on > 0, {
            Density = 0, Offset = 0, Haze = 0, Glare = 0, Color = pale, Decay = pale,
        })
        if air then
            -- a thin haze ends in a hard line above the horizon, so it gets wide quickly
            local ramp = math.min(haze / 0.1, 1)
            Own(air, "Color", on, function() return sky.haze end)
            Own(air, "Decay", on, function() return sky.haze end)
            -- under a painted sky the air stays thin, or it would cover the picture
            Own(air, "Density", haze + on, function(b) return math.max(sky and (sky.space and 0.03 or 0.22) or b, ramp * 0.16 + haze * 0.35) end)
            Own(air, "Haze", haze + on, function(b) return math.max(sky and (sky.space and 0 or 0.35) or b, ramp * 0.8 + haze * 2) end)
            Own(air, "Glare", on, function() return sky.space and 0 or 0.2 end)
        end
    end

    local function Off()
        MoveSky(nil)
        GiveBack()
        Clock(nil)
        Matte(false)
        for k, o in pairs(fx) do
            if typeof(o) == "Instance" then o:Destroy() end
        end
        table.clear(fx)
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
            snap.skyname = SKIES[FX.sky] and SKIES[FX.sky].name
            snap.still = S.SkyMove and 0 or 1
            snap.on = S.Shaders and 1 or 0 -- comes back on by itself next time
            WriteJSON("shaders.json", snap)
        end)
    end

    local function TurnOn()
        if not S.Shaders then SetToggle("Shaders", true) end
        Apply()
    end

    local fadeId = 0
    local AMOUNT = { shadowhue = "shadow", tinthue = "tint", midhue = "mid", offhue = "off", glowtop = "glow", glowlow = "glowb" }
    local function Snap() -- show the values as they are, no fade
        fadeId += 1
        for k, v in pairs(FX) do V[k] = v end
    end
    local function Fade()
        fadeId += 1
        local my, from, t0 = fadeId, table.clone(V), os.clock()
        task.spawn(function()
            while Alive and my == fadeId do
                local a = math.min((os.clock() - t0) / 0.35, 1)
                local e = 1 - (1 - a) ^ 3
                for k, to in pairs(FX) do
                    local amount = AMOUNT[k]
                    if not amount then
                        V[k] = from[k] + (to - from[k]) * e
                    elseif from[amount] <= 0 then
                        V[k] = to -- wasn't visible: start on the new color
                    elseif FX[amount] > 0 then -- the short way around the color wheel
                        V[k] = from[k] + ((to - from[k] + 180) % 360 - 180) * e
                    end
                end
                Apply()
                if a >= 1 then Snap() return end
                task.wait()
            end
        end)
    end

    -- undo: the last 30 steps
    local undo = {}
    local function Remember()
        table.insert(undo, table.clone(FX))
        if #undo > 30 then table.remove(undo, 1) end
    end

    local function MarkPreset() -- light up the sky that's on
        for _, t in ipairs(presetTiles) do
            if (t.preset.v.sky or 0) == FX.sky then
                TileColor(t.tile, C.Hot, C.White)
            else
                TileColor(t.tile, C.Ink2, C.Ink)
            end
        end
    end

    -- one tile per sky; picking one also sets the picture settings that go with it
    local PRESETS = { { name = "game sky", v = {} } }
    for i, sky in ipairs(SKIES) do
        sky.look.sky = i
        table.insert(PRESETS, { name = sky.name, v = sky.look })
    end

    local function UsePreset(p)
        Remember()
        local sky = SKIES[p.v.sky]
        if sky and sky.failed then sky.failed, sky.loading = nil, nil end -- try again
        for k in pairs(FX) do
            if k ~= "strength" then FX[k] = p.v[k] or BASE[k] end
        end
        FX.strength = 1
        for _, draw in pairs(redraw) do draw() end
        Fade()
        TurnOn()
        MarkPreset()
        SaveSoon()
        Notify(p.name)
    end

    Section(page, "filter")
    ToggleRow(page, "shaders", "only you see it", "Shaders", function(on)
        if on then Apply() else Off() end
        SaveSoon()
    end)
    ToggleRow(page, "moving sky", "clouds float, stars twinkle", "SkyMove", function()
        if S.Shaders then Apply() end
        SaveSoon()
    end)
    if type(stored) == "table" and stored.still == 1 then SetToggle("SkyMove", false) end
    if type(stored) == "table" and stored.on == 1 then
        task.defer(function() if Alive then TurnOn() end end)
    end

    Section(page, "sky")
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
        tile.MouseEnter:Connect(function() -- a head start while you're about to click
            if p.v.sky then LoadSky(SKIES[p.v.sky]) end
        end)
        DepthShape(tile)
        table.insert(presetTiles, { tile = tile, preset = p })
    end
    MarkPreset()

    -- several controls can show the same value (both numbers of a wheel move one puck)
    local function OnRedraw(key, fn)
        local before = redraw[key]
        redraw[key] = before and function() before() fn() end or fn
    end
    local queued = false
    local function Changed(key)
        if redraw[key] then redraw[key]() end
        Snap()
        SaveSoon()
        if not S.Shaders then TurnOn() return end
        if queued then return end -- while dragging: once per frame is enough
        queued = true
        task.spawn(function()
            task.wait()
            queued = false
            if S.Shaders then Apply() end
        end)
    end

    -- COLOR GRADE: laid out like the Primaries in DaVinci Resolve. Drag anywhere on a wheel and its
    -- cross follows (direction = color, distance = how much); drag any number left and right.
    -- Double-click a wheel or number = back to normal.
    Section(page, "color grade")
    do
        local panel = New("Frame", {
            BackgroundColor3 = Color3.fromRGB(27, 22, 30), BorderSizePixel = 0,
            Size = UDim2.new(1, -4, 0, 326), LayoutOrder = page.Next(), Parent = page.Frame,
        }, { New("UIStroke", { Color = C.Ink, Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }) })
        local BOX, LINE, GREY = Color3.fromRGB(12, 9, 14), Color3.fromRGB(74, 60, 80), Color3.fromRGB(196, 182, 204)
        New("Frame", { -- pink line under the title bar
            BackgroundColor3 = C.Hot, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 2), Position = UDim2.fromOffset(0, 40), Parent = panel,
        })
        -- two pages of wheels: the four primaries, and the sky's
        local views, tabs = {}, {}
        local function Open(i)
            for k, v in ipairs(views) do
                v.Visible = k == i
                TileColor(tabs[k], k == i and C.Hot or C.Blush, k == i and C.White or C.Ink)
            end
        end
        for i, tab in ipairs({ { "PRIMARIES", 7, 90 }, { "SKY", 103, 48 } }) do
            views[i] = New("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = panel })
            tabs[i] = Tile(panel, tab[1], tab[3], false)
            tabs[i].Position, tabs[i].ZIndex = UDim2.fromOffset(tab[2], 6), 2
            tabs[i].MouseButton1Click:Connect(function() Open(i) end)
        end
        Open(1)

        -- a press-and-drag surface: down(), move(total dx, total dy), double()
        local function Drag(surface, down, move, double)
            local start, last, moved = nil, 0, false
            surface.InputBegan:Connect(function(input)
                if not IsPress(input) then return end
                if tick() - last < 0.3 then
                    last = 0
                    Remember()
                    double()
                    return
                end
                last = tick()
                start, moved = input.Position, false
                page.Frame.ScrollingEnabled = false
                down()
            end)
            Bind(UIS.InputChanged, function(input)
                if start and (input.UserInputType == Enum.UserInputType.MouseMovement
                    or input.UserInputType == Enum.UserInputType.Touch) then
                    local scale = math.max(FitScale.Scale, 0.01)
                    if not moved then -- a plain click changes nothing
                        if (input.Position - start).Magnitude < 3 then return end
                        moved = true
                        Remember()
                    end
                    move((input.Position.X - start.X) / scale, (input.Position.Y - start.Y) / scale)
                end
            end)
            Bind(UIS.InputEnded, function(input)
                if start and IsPress(input) then
                    start = nil
                    page.Frame.ScrollingEnabled = true
                end
            end)
        end

        local function SmallButton(text, x, width, primary)
            local b = Tile(panel, text, width, primary)
            b.AnchorPoint = Vector2.new(1, 0)
            b.Position = UDim2.new(1, x, 0, 6)
            b.ZIndex = 2
            return b
        end
        -- hold COMPARE to see the game without the grade
        local compare = SmallButton("HOLD COMPARE", -72, 116)
        local function Bypass(on)
            if (Cx.fxBypass or false) == on then return end
            Cx.fxBypass = on
            TileColor(compare, on and C.Hot or C.Blush, on and C.White or C.Ink)
            if S.Shaders then Apply() end
        end
        compare.InputBegan:Connect(function(input) if IsPress(input) then Bypass(true) end end)
        Bind(UIS.InputEnded, function(input) if IsPress(input) then Bypass(false) end end)

        local RED0, REACH = 104, 36 -- red sits near the top, like on a vectorscope; travel in pixels
        local function Number(parent, size, place, color) -- a dark value box you drag left and right
            local b = New("TextButton", {
                Text = "", Font = Enum.Font.GothamMedium, TextSize = 11, TextColor3 = C.White, AutoButtonColor = false,
                BackgroundColor3 = BOX, BorderSizePixel = 0, Size = size, Position = place, ZIndex = 2, Parent = parent,
            }, { New("UIStroke", { Color = LINE, Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }) })
            if color then
                New("Frame", {
                    BackgroundColor3 = color, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 2),
                    Position = UDim2.new(0, 0, 1, -2), ZIndex = 3, Parent = b,
                })
            end
            return b
        end
        -- page, place, name, then the settings: amount, hue, master
        local WHEELS = {
            { 1, 0, "LIFT", "shadow", "shadowhue", "liftm" }, { 1, 1, "GAMMA", "mid", "midhue", "gammam" },
            { 1, 2, "GAIN", "tint", "tinthue", "gainm" }, { 1, 3, "OFFSET", "off", "offhue", "offm" },
            { 2, 1, "SKY", "glow", "glowtop" }, { 2, 2, "HORIZON", "glowb", "glowlow" },
        }
        for _, w in ipairs(WHEELS) do
            local amount, hue, master = w[4], w[5], w[6]
            local cell = New("Frame", {
                BackgroundTransparency = 1, Size = UDim2.new(0.25, 0, 0, 168),
                Position = UDim2.new(w[2] * 0.25, 0, 0, 46), ZIndex = 2, Parent = views[w[1]],
            })
            Label({
                Text = w[3], TextColor3 = C.White, TextSize = 15, TextXAlignment = Enum.TextXAlignment.Center,
                Size = UDim2.new(1, 0, 0, 16), ZIndex = 3, Parent = cell,
            }, F.Display)
            local reset = New("ImageButton", {
                Image = A.reset, ImageColor3 = GREY, BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0),
                Size = UDim2.fromOffset(15, 15), Position = UDim2.new(1, -6, 0, 0), ZIndex = 4, Parent = cell,
            })
            reset.MouseEnter:Connect(function() reset.ImageColor3 = C.Hot end)
            reset.MouseLeave:Connect(function() reset.ImageColor3 = GREY end)
            local disc = New("ImageButton", {
                Image = A.wheel, BackgroundColor3 = BOX,
                BackgroundTransparency = A.wheel ~= "" and 1 or 0, AutoButtonColor = false,
                AnchorPoint = Vector2.new(0.5, 0), Size = UDim2.fromOffset(98, 98),
                Position = UDim2.new(0.5, 0, 0, 22), ZIndex = 2, Parent = cell,
            }, { New("UICorner", { CornerRadius = UDim.new(1, 0) }) })
            local puck = New("Frame", { -- a white cross marks the color you picked
                BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(13, 13), ZIndex = 4, Parent = disc,
            })
            for _, size in ipairs({ UDim2.new(1, 0, 0, 3), UDim2.new(0, 3, 1, 0) }) do
                New("Frame", {
                    BackgroundColor3 = C.White, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5),
                    Position = UDim2.fromScale(0.5, 0.5), Size = size, ZIndex = 4, Parent = puck,
                })
            end
            local tick_ = master and New("Frame", { -- runs around the ring with the master value
                BackgroundColor3 = C.Hot, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5),
                Size = UDim2.fromOffset(4, 9), ZIndex = 4, Parent = disc,
            }, { New("UIStroke", { Color = C.White, Thickness = 1 }) })
            local rgbs = {}
            for i, color in ipairs({ Color3.fromRGB(255, 72, 72), Color3.fromRGB(80, 220, 96), Color3.fromRGB(84, 132, 255) }) do
                rgbs[i] = Number(cell, UDim2.new(1 / 3, -6, 0, 18), UDim2.new((i - 1) / 3, 3, 0, 126), color)
            end
            local mbox
            if master then
                Label({
                    Text = "MASTER", TextColor3 = GREY, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Right,
                    Size = UDim2.new(0.5, -4, 0, 16), Position = UDim2.fromOffset(0, 149), ZIndex = 2, Parent = cell,
                }, F.Bold)
                mbox = Number(cell, UDim2.fromOffset(40, 16), UDim2.new(0.5, 4, 0, 149))
            end

            -- red, green and blue are the same setting seen another way: puck direction + distance + master
            local function Get()
                local a, h, m = FX[amount], math.rad(FX[hue]), master and FX[master] or 0
                return { a * math.cos(h) + m, a * math.cos(h - 2.0944) + m, a * math.cos(h + 2.0944) + m }
            end
            local function Set(v)
                local x, y = (2 * v[1] - v[2] - v[3]) / 3, (v[2] - v[3]) / 1.7321
                local r = math.min(math.sqrt(x * x + y * y), 1)
                FX[amount] = r < 0.005 and 0 or r
                if r >= 0.005 then FX[hue] = math.deg(math.atan2(y, x)) % 360 end
                if master then FX[master] = math.clamp((v[1] + v[2] + v[3]) / 3, -1, 1) end
                Changed(amount)
            end
            local function Clear()
                FX[amount], FX[hue] = 0, BASE[hue]
                if master then FX[master] = 0 end
                Changed(amount)
            end
            local function Draw()
                local a = math.rad(FX[hue] + RED0)
                local r = FX[amount] * REACH
                puck.Position = UDim2.new(0.5, math.cos(a) * r, 0.5, -math.sin(a) * r)
                for i, v in ipairs(Get()) do rgbs[i].Text = string.format("%.2f", math.abs(v) < 0.005 and 0 or v) end
                if master then
                    mbox.Text = string.format("%.2f", FX[master])
                    local turn = FX[master] * 150
                    local b = math.rad(turn)
                    tick_.Position = UDim2.new(0.5, math.sin(b) * 50, 0.5, -math.cos(b) * 50)
                    tick_.Rotation = turn
                end
            end
            OnRedraw(amount, Draw)
            OnRedraw(hue, Draw)
            if master then OnRedraw(master, Draw) end

            local x0, y0 = 0, 0
            Drag(disc, function()
                local a = math.rad(FX[hue] + RED0)
                x0, y0 = math.cos(a) * FX[amount] * REACH, math.sin(a) * FX[amount] * REACH
            end, function(dx, dy)
                -- the puck moves a bit slower than your hand, for fine control
                local x, y = x0 + dx * 0.6, y0 - dy * 0.6
                local r = math.min(math.sqrt(x * x + y * y) / REACH, 1)
                FX[amount] = r < 0.03 and 0 or r
                if r >= 0.03 then FX[hue] = (math.deg(math.atan2(y, x)) - RED0) % 360 end
                Changed(amount)
            end, Clear)
            for i, box in ipairs(rgbs) do
                local from
                Drag(box, function() from = Get() end, function(dx)
                    local v = table.clone(from)
                    v[i] = math.clamp(from[i] + dx / 150, -1, 1)
                    Set(v)
                end, Clear)
            end
            if master then
                local from = 0
                Drag(mbox, function() from = FX[master] end, function(dx)
                    FX[master] = math.clamp(from + dx / 150, -1, 1)
                    Changed(master)
                end, function()
                    FX[master] = 0
                    Changed(master)
                end)
            end
            reset.MouseButton1Click:Connect(function()
                Remember()
                Clear()
            end)
            Draw()
        end

        -- the number cards
        local FIELDS = {
            { "EXPOSURE", "exposure", -1, 1 }, { "BRIGHT", "brightness", -0.2, 0.2 }, { "CONTRAST", "contrast", -0.5, 1 },
            { "SAT", "saturation", -1, 1 }, { "TEMP", "warmth", -1, 1 }, { "MIX", "strength", 0.5, 2 },
            { "BLOOM", "bloom", 0, 1 }, { "RAYS", "sunrays", 0, 0.4 }, { "BLUR", "blur", 0, 8 },
            { "DEPTH", "depth", 0, 1 }, { "HAZE", "haze", 0, 1 }, { "SUN", "sun", -1, 1 },
        }
        for i, f in ipairs(FIELDS) do
            local key, min, max = f[2], f[3], f[4]
            local cell = New("TextButton", {
                Text = "", AutoButtonColor = false, BackgroundTransparency = 1,
                Size = UDim2.new(1 / 6, -4, 0, 48),
                Position = UDim2.new(((i - 1) % 6) / 6, 1, 0, i <= 6 and 220 or 272), ZIndex = 2, Parent = panel,
            })
            local card = New("Frame", {
                BackgroundColor3 = BOX, BorderSizePixel = 0, Size = UDim2.new(1, -2, 1, 0), ZIndex = 1, Parent = cell,
            })
            local edge = New("UIStroke", { Color = LINE, Thickness = 1, Parent = card })
            cell.MouseEnter:Connect(function() edge.Color = C.Hot end)
            cell.MouseLeave:Connect(function() edge.Color = LINE end)
            Label({
                Text = f[1], TextColor3 = GREY, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Center,
                Size = UDim2.new(1, 0, 0, 14), Position = UDim2.fromOffset(0, 3), ZIndex = 2, Parent = cell,
            }, F.Bold)
            local value = Label({
                Text = "", TextColor3 = C.White, TextSize = 18, TextXAlignment = Enum.TextXAlignment.Center,
                Size = UDim2.new(1, 0, 0, 18), Position = UDim2.fromOffset(0, 16), ZIndex = 2, Parent = cell,
            }, F.Display)
            local bar = New("Frame", {
                BackgroundColor3 = LINE, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0),
                Size = UDim2.new(1, -22, 0, 3), Position = UDim2.new(0.5, 0, 0, 38), ZIndex = 2, Parent = cell,
            })
            local mark = New("Frame", {
                BackgroundColor3 = C.Hot, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5),
                Size = UDim2.fromOffset(5, 10), ZIndex = 3, Parent = bar,
            }, { New("UIStroke", { Color = C.Ink, Thickness = 1.5 }) })
            local function Draw()
                value.Text = string.format("%.2f", FX[key])
                mark.Position = UDim2.fromScale(math.clamp((FX[key] - min) / (max - min), 0, 1), 0.5)
            end
            OnRedraw(key, Draw)
            local v0 = 0
            Drag(cell, function() v0 = FX[key] end, function(dx)
                FX[key] = math.clamp(math.floor((v0 + dx / 220 * (max - min)) * 100 + 0.5) / 100, min, max)
                Changed(key)
            end, function()
                FX[key] = BASE[key]
                Changed(key)
            end)
            Draw()
        end

        SmallButton("UNDO", -192, 58).MouseButton1Click:Connect(function()
            local was = table.remove(undo)
            if not was then Notify("nothing to undo") return end
            for k, v in pairs(was) do FX[k] = v end
            for _, draw in pairs(redraw) do draw() end
            Fade()
            MarkPreset()
            TurnOn()
            SaveSoon()
        end)
        SmallButton("RESET", -8, 60, true).MouseButton1Click:Connect(function() UsePreset(PRESETS[1]) end)
    end
end
Cx.BuildShaders()

------------------------------------------------------------
-- FPS SAVER, SERVER HOP
------------------------------------------------------------
Cx.Part(function()
    local Lighting = game:GetService("Lighting")
    local TeleportService = game:GetService("TeleportService")

    -- fps saver: hides particles, textures and shadows on your screen only
    Section(Pages.misc, "performance")
    local saved = Cx.Keep(function(o, props) -- [instance] = { prop = original }
        for prop, v in pairs(props) do o[prop] = v end
    end)
    local fpsConn
    local fpsTurn = 0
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
        fpsTurn += 1
        local my = fpsTurn -- switched again while it's still going through the map: the older turn stops
        if fpsConn then fpsConn:Disconnect() fpsConn = nil end
        if on then
            Remember(Lighting, "GlobalShadows", false)
            for _, fx in ipairs(Lighting:GetChildren()) do
                if fx:IsA("PostEffect") then Remember(fx, "Enabled", false) end
            end
            Cx.Walk(workspace, function(o)
                if my ~= fpsTurn then return false end
                pcall(Lighten, o)
            end)
            if my ~= fpsTurn then return end
            fpsConn = workspace.DescendantAdded:Connect(function(o)
                if o:IsA("BasePart") and (Cx.Flooding(o.Name) or not o.Anchored and o.Size.Magnitude < 8) then return end -- rain, debris
                pcall(Lighten, o)
            end)
            Notify("fps saver on")
        else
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
    -- LIGHT EFFECTS: the shaders with less work for the device. It also goes on by itself when the FPS stays
    -- low, and off again when that didn't help (then something else is slow, like the game itself).
    local byHand = false
    local function SetLite(level)
        if Cx.lite == level then return end
        Cx.lite = level
        if S.Shaders and env.CherryLoader_Shaders then pcall(env.CherryLoader_Shaders, true) end
    end
    ToggleRow(Pages.misc, "light effects", "simpler sky, for slow devices", "LiteFx", function(on)
        byHand = true -- your choice counts from now on
        SetLite(on and 1 or 0)
    end)
    task.spawn(function()
        local away = false
        Bind(UIS.WindowFocusReleased, function() away = true end)
        Bind(UIS.WindowFocused, function() away = false end)
        local n = 0
        Bind(RunService.RenderStepped, function() n += 1 end)
        local function Fps(secs) -- nil when it can't be judged
            local from, t0 = n, os.clock()
            while Alive and os.clock() - t0 < secs do
                task.wait(0.5)
                if away or byHand or not S.Shaders then return nil end
            end
            return (n - from) / (os.clock() - t0)
        end
        while Alive and not Cx.loaded do task.wait(1) end
        task.wait(10)
        local tried = 0
        while Alive and not byHand and tried < 2 do -- twice in vain: it's the game or an FPS limit
            local before = Fps(4)
            if before and before < 40 and Cx.lite < 2 and (S.SkyMove or Cx.lite == 0) then
                before = Fps(6)
                if before and before < 40 and (Cx.lite == 0 or before < 28) then
                    local was = Cx.lite
                    if was == 0 then
                        SetToggle("LiteFx", true)
                        Notify("low fps: light effects on")
                    end
                    SetLite(was + 1)
                    task.wait(5) -- time to load
                    local after = Fps(6)
                    if after and after < before * 1.08 then -- it wasn't the effects
                        SetLite(was)
                        if was == 0 then SetToggle("LiteFx", false) end
                        tried += 1
                        task.wait(120)
                    elseif after then
                        Cx.SaveSettings()
                    end
                end
            end
            task.wait(3)
        end
    end)
    ToggleRow(Pages.misc, "clear weather", "no rain, no rain sound, bright light, only for you", "NoWeather", function(on)
        Cx.SetClearWeather(on)
        Notify(on and "clear weather on" or "clear weather off")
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

    local popTurn = 0
    local function ClosePop()
        popTurn += 1
        local my = popTurn
        Tween(PopScale, TweenInfo.new(0.12), { Scale = 0.9 })
        task.delay(0.12, function()
            if my == popTurn then Pop.Visible = false end -- not when it was opened again right away
        end)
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
        popTurn += 1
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
                return HttpService:JSONDecode(Cx.Get(url))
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
        local ok, err = pcall(function()
            TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, Player)
        end)
        if not ok then Notify("rejoin failed: " .. tostring(err):sub(1, 60)) end
    end)
    env.CherryLoader_LoadServers = LoadServers
    env.CherryLoader_CloseServers = ClosePop


    env.CherryLoader_FpsSaver = SetFpsSaver
end)

Section(Pages.misc, "debug")
ToggleRow(Pages.misc, "hit log", "logs hits in the console", "HitLog", function(on)
    if on then task.spawn(StartRemoteSpy) end
end)

------------------------------------------------------------
-- PLAYERS page
-- fixed search on top, list in its own scroll, status bars docked at the bottom:
-- nothing above the list ever changes size, so your scroll position never jumps
------------------------------------------------------------
Cx.Part(function()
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
        -- tap again to get your own look back. If the one you copied left the server,
        -- anyone's profile can do it
        if Cx.wearing and (Cx.wearing == plr.UserId or not Players:GetPlayerByUserId(Cx.wearing)) then
            Action(6, "STOP COPY", ClearLook, true)
        else
            Action(6, "COPY AVATAR", function() CopyAvatar(plr) end)
        end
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
    OnTabClose["players"] = function() SetPicking(false) end -- or a click much later would open someone's panel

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
    local shown, built = 0, 0
    for i, plr in ipairs(list) do
        if not Rows[plr] then
            built += 1
            if built % 5 == 0 then task.wait() end -- full servers: don't build 40 rows in one frame
        end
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
end)

------------------------------------------------------------
local FrameCamera
Cx.Part(function()
-- EMOTES page: every emote in one scrolling grid. The tile under your mouse plays its emote live.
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
local FavChip = Tile(Bar, "FAVS", 56, false)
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
            conn = Bind(UIS.InputBegan, function(input)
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
    CanvasSize = UDim2.new(), -- set by Filter: as tall as the whole list, measured only once
    ScrollingDirection = Enum.ScrollingDirection.Y,
    Parent = EmotesFrame,
}, {
    New("Frame", { Name = "Spacer", BackgroundTransparency = 1, Size = UDim2.fromOffset(1, 1) }), -- marks the top
    New("UIPadding", { PaddingRight = UDim.new(0, 8), PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 16) }),
})

-- one light default avatar (no accessories, no effects) in pastel colors,
-- built once and cloned per tile: far less lag than copying your full avatar
local DancerTemplate = nil
local function BuildDancerTemplate(want)
    local _, _, myHum = GetParts()
    local rig = want or (myHum and myHum.RigType or Enum.HumanoidRigType.R15)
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

local function MakeDancer(want)
    local template
    if want then
        Cx.animDancer = Cx.animDancer or BuildDancerTemplate(want)
        template = Cx.animDancer
    else
        DancerTemplate = DancerTemplate or BuildDancerTemplate()
        template = DancerTemplate
    end
    if not template then return nil end
    local clone = template:Clone()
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

Cx.MakeDancer = MakeDancer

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

-- The grid. Only the tiles you can see exist: when a row scrolls out, its tiles are used again
-- for the row coming in. While you scroll nothing is downloaded and nothing dances; the live
-- dancer starts once your mouse rests on a tile.
local G = {
    bound = {},   -- [place in the list] = tile
    free = {},    -- tiles waiting to be used again
    seen = {},    -- [emote id] = true: its picture was loaded before
    spacer = EmoteScroll:FindFirstChild("Spacer"),
    ticket = 0,   -- goes up whenever the dancer has to stop
    scrolled = 0, -- when you last scrolled
    top = 0,
}

G.empty = Label({
    Text = "", TextColor3 = C.Dim, TextSize = 20, TextXAlignment = Enum.TextXAlignment.Center,
    Size = UDim2.new(1, 0, 0, 30), Position = UDim2.fromOffset(0, 120), Visible = false, Parent = EmotesFrame,
}, F.Display)

-- one dancer for the whole page, built the first time it's needed
function G.Dancer()
    if G.entry or G.making then return G.entry end
    G.making = true
    local ok, model = pcall(MakeDancer)
    G.making = false
    if not ok or not model then return nil end
    local view = New("ViewportFrame", {
        BackgroundTransparency = 1,
        Visible = false,
        Parent = EmotesFrame, -- it waits here, hidden: Roblox loads animations only for a body inside the game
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
    if not hum then
        view:Destroy()
        return nil
    end
    G.entry = {
        View = view,
        Animator = hum:FindFirstChildOfClass("Animator") or New("Animator", { Parent = hum }),
        Start = 0, Due = 0,
    }
    return G.entry
end

function G.Release()
    G.ticket += 1
    local entry, t = G.entry, G.owner
    G.owner = nil
    if entry then
        if entry.Track then
            local track = entry.Track
            entry.Track = nil
            pcall(function()
                track:Stop(0)
                track:Destroy()
            end)
        end
        entry.View.Visible = false
        entry.View.Parent = EmotesFrame -- its tile may be thrown away
    end
    if t then t.Thumb.Visible = true end
end

function G.Preview(t)
    if G.owner == t then return end
    G.Release()
    G.owner = t
    local my, e = G.ticket, t.Emote
    local function Gone() return my ~= G.ticket or not Alive end
    task.spawn(function()
        local first = not AnimCache[tostring(e.id)]
        if first then -- one download at a time (after 8 seconds a stuck one is ignored)
            while G.loading and os.clock() - G.loading < 8 do
                task.wait(0.05)
                if Gone() then return end
            end
            G.loading = os.clock()
        end
        local id = ResolveAnim(e.id)
        if first then G.loading = nil end
        while G.making do task.wait(0.05) end
        if Gone() or not id then return end
        local entry = G.Dancer()
        if Gone() or not entry then return end -- its picture simply stays
        local anim = Instance.new("Animation")
        anim.AnimationId = id
        local ok, track = pcall(function() return entry.Animator:LoadAnimation(anim) end)
        if not ok or not track then return end
        track.Looped = true
        track:Play(0, 1, 0) -- speed 0: the loop below moves it
        entry.Track, entry.Start, entry.Due = track, os.clock(), 0
    end)
end

-- moves the dancer 25 times a second. The little window is only drawn again when it moves
Bind(RunService.Heartbeat, function()
    local entry, t = G.entry, G.owner
    if not (entry and t and entry.Track) or CurrentTab ~= "emotes" or not Holder.Visible then return end
    local now = os.clock()
    if now < entry.Due then return end
    local length = entry.Track.Length
    if length <= 0 then return end -- still loading
    entry.Due = now + 0.04
    entry.Track.TimePosition = (now - entry.Start) % length
    if entry.View.Parent ~= t.Frame then
        entry.View.Parent = t.Frame
        entry.View.Visible = true
        t.Thumb.Visible = false
    end
end)

local function SetStar(t)
    local fav = t.Emote and Favs[tostring(t.Emote.id)] ~= nil
    t.Star.Image = fav and A.star or A.starOutline
    t.Star.ImageColor3 = fav and C.Bubble or C.Dim
end

function G.Light(t, on)
    if t.Lit == on then return end
    t.Lit = on
    Tween(t.Frame, Quick, { BackgroundColor3 = on and C.Ink3 or C.Ink2 })
    Tween(t.Stroke, Quick, { Thickness = on and 2 or 0 })
    Tween(t.Pop, Quick, { Scale = on and 1.04 or 1 })
end

-- the mouse has rested on a tile and the list stands still: light it up and let it dance
function G.Rest()
    local t = G.hover
    if not (t and t.Emote) or CurrentTab ~= "emotes" or os.clock() - G.scrolled < 0.15 then return end
    G.Light(t, true)
    G.Preview(t)
end

local function NewTile()
    local t = { Lit = false }
    t.Frame = New("TextButton", {
        Text = "",
        AutoButtonColor = false,
        BackgroundColor3 = C.Ink2,
        AnchorPoint = Vector2.new(0.5, 0.5),
        Size = UDim2.new(1 / COLS, -6, 0, TILE_H),
        Visible = false,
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
    t.Name = Label({
        Text = "",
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
    New("UITextSizeConstraint", { MaxTextSize = 15, MinTextSize = 8, Parent = t.Name })
    t.Star = New("ImageButton", {
        BackgroundTransparency = 1,
        Size = UDim2.fromOffset(18, 18),
        Position = UDim2.new(1, -22, 0, 4),
        ZIndex = 4,
        Parent = t.Frame,
    })
    t.Frame.MouseEnter:Connect(function()
        G.hover = t
        if os.clock() - G.scrolled < 0.15 then return end -- only passing by; G.Settle looks again
        G.Light(t, true)
        task.delay(0.2, function()
            if G.hover == t then G.Rest() end
        end)
    end)
    t.Frame.MouseLeave:Connect(function()
        if G.hover == t then G.hover = nil end
        G.Light(t, false)
        if G.owner == t then G.Release() end
    end)
    t.Frame.MouseButton1Click:Connect(function()
        local e = t.Emote
        if not e then return end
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
        if not t.Emote then return end
        local key = tostring(t.Emote.id)
        Favs[key] = (not Favs[key]) or nil
        WriteJSON("favorites.json", Favs)
        SetStar(t)
        if favMode then task.defer(function() Filter() end) end
    end)
    return t
end

function G.Picture(t)
    t.Waiting = false
    G.seen[t.Emote.id] = true
    t.Thumb.Image = "rbxthumb://type=Asset&id=" .. tostring(t.Emote.id) .. "&w=150&h=150"
end

-- puts emote number i on a tile
function G.Fill(t, i, slow)
    local e = matches[i]
    if G.owner == t then G.Release() end
    G.Light(t, false)
    G.bound[i] = t
    t.Frame.Position = UDim2.new(((i - 1) % COLS + 0.5) / COLS, -3, 0,
        math.floor((i - 1) / COLS) * (TILE_H + 6) + TILE_H / 2)
    if t.Emote ~= e then
        t.Emote = e
        t.Name.Text = string.upper(e.name)
        if slow or G.seen[e.id] then
            G.Picture(t)
        else
            t.Waiting = true -- flying past: its picture loads when the list stands still
            t.Thumb.Image = ""
        end
    end
    SetStar(t)
    if not t.Frame.Visible then t.Frame.Visible = true end
end

-- shows the tiles you can see, plus one row above and below
local function UpdateVisible()
    if CurrentTab ~= "emotes" then return end
    local scale = math.max(FitScale.Scale, 0.01)
    local rowH = TILE_H + 6
    local top = math.max((EmoteScroll.AbsolutePosition.Y - G.spacer.AbsolutePosition.Y) / scale, 0)
    local slow = math.abs(top - G.top) < rowH / 2
    G.top = top
    local first = math.max(math.floor(top / rowH) - 1, 0) * COLS + 1
    local last = math.min(#matches, (math.floor((top + EmoteScroll.AbsoluteSize.Y / scale) / rowH) + 2) * COLS)
    for i, t in pairs(G.bound) do
        if i < first or i > last or t.Emote ~= matches[i] then
            G.bound[i] = nil
            table.insert(G.free, t)
        end
    end
    local made = 0
    for i = first, last do
        if not G.bound[i] then
            local t = table.remove(G.free)
            if not t then
                if made >= 10 then -- the rest on the next frame, so opening the tab doesn't freeze
                    task.delay(0, UpdateVisible)
                    break
                end
                made += 1
                t = NewTile()
            end
            G.Fill(t, i, slow)
        end
    end
    for _, t in ipairs(G.free) do
        if t.Frame.Visible then
            if G.owner == t then G.Release() end
            t.Frame.Visible = false
        end
    end
end

Filter = function()
    local q = string.lower(EmoteSearch.Text)
    matches = {}
    for _, e in ipairs(EmoteList) do
        local show = (not favMode or Favs[tostring(e.id)])
            and (q == "" or string.lower(e.name):find(q, 1, true))
        if show then table.insert(matches, e) end
    end
    EmoteScroll.CanvasSize = UDim2.fromOffset(0, math.ceil(#matches / COLS) * (TILE_H + 6) + 20)
    CountLabel.Text = #matches .. ""
    G.empty.Visible = #matches == 0
    G.empty.Text = q ~= "" and "NO EMOTE WITH THAT NAME" or "NO FAVORITES YET  ·  TAP A STAR"
    EmoteScroll.CanvasPosition = Vector2.zero
    task.defer(UpdateVisible)
end

-- runs once per scroll, when the list has stood still for a moment
function G.Settle()
    if G.settling then return end
    G.settling = true
    task.spawn(function()
        repeat task.wait(0.05) until os.clock() - G.scrolled >= 0.15
        G.settling = false
        UpdateVisible()
        for _, t in pairs(G.bound) do
            if t.Waiting then G.Picture(t) end
        end
        G.Rest()
    end)
end

-- while scrolling: refresh the visible tiles at most every 0.03 s
EmoteScroll:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
    G.scrolled = os.clock()
    if G.owner then G.Release() end
    G.Settle()
    if G.busy then return end
    G.busy = true
    task.delay(0.03, function()
        G.busy = false
        UpdateVisible()
    end)
end)

EmoteScroll:GetPropertyChangedSignal("AbsoluteSize"):Connect(function() task.defer(UpdateVisible) end)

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
    G.Release()
end

------------------------------------------------------------
end)

-- YOUR ANIMATIONS: Roblox's own animation packs on your own body. They're played by your character
-- itself, and Roblox sends those to everyone, so other players see them too.
function Cx.BuildAnims()
    -- name, idle, looking around, walk, run, jump, climb, fall, swim, floating
    local PACKS = {
        { "default", 507766388, 507766666, 507777826, 507767714, 507765000, 507765644, 507767968, 507784897, 507785072 },
        { "old school", 5319828216, 5319831086, 5319847204, 5319844329, 5319841935, 5319816685, 5319839762, 5319850266, 5319852613 },
        { "rthro", 2510196951, 2510197257, 2510202577, 2510198475, 2510197830, 2510192778, 2510195892, 2510199791, 2510201162 },
        { "adidas sports", 18537376492, 18537371272, 18537392113, 18537384940, 18537380791, 18537363391, 18537367238, 18537389531, 18537387180 },
        { "adidas community", 122257458498464, 102357151005774, 122150855457006, 82598234841035, 75290611992385, 88763136693023, 98600215928904, 133308483266208, 109346520324160 },
        { "adidas aura", 110211186840347, 114191137265065, 83842218823011, 118320322718866, 109996626521204, 97824616490448, 95603166884636, 134530128383903, 94922130551805 },
        { "wicked popular", 118832222982049, 76049494037641, 92072849924640, 72301599441680, 104325245285198, 131326830509784, 121152442762481, 99384245425157, 113199415118199 },
        { "wicked dance", 92849173543269, 132238900951109, 73718308412641, 135515454877967, 78508480717326, 129447497744818, 78147885297412, 110657013921774, 129183123083281 },
        { "bold", 16738333868, 16738334710, 16738340646, 16738337225, 16738336650, 16738332169, 16738333171, 16738339158, 16738339817 },
        { "catwalk glam", 133806214992291, 94970088341563, 109168724482748, 81024476153754, 116936326516985, 119377220967554, 92294537340807, 134591743181628, 98854111361360 },
        { "unboxed", 98281136301627, 138183121662404, 90478085024465, 134824450619865, 121454505477205, 121145883950231, 94788218468396, 105962919001086, 129126268464847 },
        { "ninja", 656117400, 656118341, 656121766, 656118852, 656117878, 656114359, 656115606, 656119721, 656121397 },
        { "vampire", 1083445855, 1083450166, 1083473930, 1083462077, 1083455352, 1083439238, 1083443587, 1083464683, 1083467779 },
        { "princess", 941003647, 941013098, 941028902, 941015281, 941008832, 940996062, 941000007, 941018893, 941025398 },
        { "stylish", 616136790, 616138447, 616146177, 616140816, 616139451, 616133594, 616134815, 616143378, 616144772 },
        { "popstar", 1212900985, 1212900985, 1212980338, 1212980348, 1212954642, 1213044953, 1212900995, 1212852603, 1151221899 },
        { "bubbly", 910004836, 910009958, 910034870, 910025107, 910016857, 909997997, 910001910, 910028158, 910030921 },
        { "superhero", 616111295, 616113536, 616122287, 616117076, 616115533, 616104706, 616108001, 616119360, 616120861 },
        { "mage", 707742142, 707855907, 707897309, 707861613, 707853694, 707826056, 707829716, 707876443, 707894699 },
        { "levitation", 616006778, 616008087, 616013216, 616010382, 616008936, 616003713, 616005863, 616011509, 616012453 },
        { "astronaut", 891621366, 891633237, 891667138, 891636393, 891627522, 891609353, 891617961, 891639666, 891663592 },
        { "knight", 657595757, 657568135, 657552124, 657564596, 658409194, 658360781, 657600338, 657560551, 657557095 },
        { "pirate", 750781874, 750782770, 750785693, 750783738, 750782230, 750779899, 750780242, 750784579, 750785176 },
        { "robot", 616088211, 616089559, 616095330, 616091570, 616090535, 616086039, 616087089, 616092998, 616094091 },
        { "toy", 782841498, 782845736, 782843345, 782842708, 782847020, 782843869, 782846423, 782844582, 782845186 },
        { "cartoony", 742637544, 742638445, 742640026, 742638842, 742637942, 742636889, 742637151, 742639220, 742639812 },
        { "cowboy", 1014390418, 1014398616, 1014421541, 1014401683, 1014394726, 1014380606, 1014384571, 1014406523, 1014411816 },
        { "elder", 845397899, 845400520, 845403856, 845386501, 845398858, 845392038, 845396048, 845401742, 845403127 },
        { "werewolf", 1083195517, 1083214717, 1083178339, 1083216690, 1083218792, 1083182000, 1083189019, 1083222527, 1083225406 },
        { "zombie", 616158929, 616160636, 616168032, 616163682, 616161997, 616156119, 616157476, 616165109, 616166655 },
        { "patrol", 1149612882, 1150842221, 1151231493, 1150967949, 1150944216, 1148811837, 1148863382, 1151204998, 1151221899 },
        -- made by other players and brands. shop = the items their pictures come from (walk, run, fall, jump, swim, climb, idle).
        -- Never look the animations up while playing: opening one shop item stops the whole game for almost half a second.
        { "katseye", 108187809145790, 72329200359275, 99182913548783, 73117360545482, 103632305262747, 106213237973858, 127802717128367, 134148268480210, 138619485942849, shop = { 105967194765350, 140179859838109, 84737112249504, 121868657321572, 87465102258861, 130399277423748, 125286451593779 } },
        { "billie eilish", 102934602884410, 92151291669373, 81877886552514, 100920560634123, 117602630922781, 117873469361430, 81072141180299, 121824746242877, 78535650384589, shop = { 74056522836252, 107895705891639, 132771121298158, 114806832298003, 78340083978503, 95937554524959, 82009039247070 } },
        { "glow motion", 137764781910579, 96439737641086, 85809016093530, 101925097435036, 74159004634379, 108236155509584, 98070939608691, 83003487432457, 112946194103503, shop = { 124733969277188, 91745899537026, 76868289213402, 126137138096765, 78813763153341, 122281742555667, 72213510878866 } },
        { "cute kawaii", 72311682331639, 117622707854191, 118582510545072, 107212872423561, 112952548321695, 126383408493776, 83307333809322, 106190456017627, 74021888138270, shop = { 134893286312907, 114496981964667, 78668034869322, 78753669029804, 77472834006636, 114544880037945, 87378581612013 } },
        { "jolly", 89394075596712, 136145727878709, 83277136078444, 124419804298310, 122115816220842, 107190574095036, 85263802503331, 88312156888529, 99765898988753, shop = { 83096586914276, 71971990553119, 83063007119941, 86777047181866, 71637541197973, 73563861115457, 121468276202179 } },
        { "aura float", 133226513780673, 86910986368891, 84782014405060, 85232146719894, 140300561900880, 94364927317793, 129591520941189, 117741052845105, 133871172755161, shop = { 131290152729043, 77610456891399, 74203422263286, 74451563346167, 110044773049875, 116293937663140, 75638427965557 } },
        { "victoria model", 132069965396465, 96056370055847, 84814915379579, 84814915379579, 78163261581163, 87772134905508, 110073924253388, 106190456017627, 78912734510185, shop = { 116254697237169, 123079125703048, 74672131231886, 91133124065771, 121980654863805, 72034200995655, 103718214826066 } },
        { "cyberpsycho", 94418987590225, 132444039427764, 112262361794986, 110912029838914, 70769003518234, 127709985221077, 121487470881993, 80243731911055, 113596531758055, shop = { 100111337369366, 80582666965985, 100284631246078, 101553124918760, 73932254515337, 91302282894680, 119746358129482 } },
        { "doll", 83032187271383, 115529157356739, 78434960966537, 129768396663808, 75369057994828, 112371892133970, 81027444073311, 112410424297158, 95530922515936, shop = { 73488864835464, 90126309265051, 99977942446739, 118036998124357, 133772806040245, 86104031977265, 109401010312897 } },
        { "cute bouncy", 88464649697812, 120712697072374, 98713727778027, 133955346539948, 124147147418885, 95542189442725, 128620818122982, 98638030176770, 134165122649587, shop = { 105398643971664, 81980688988481, 91206221270256, 95845383984913, 137674505873151, 77455242814172, 112758171987743 } },
        { "angel float", 97116579805117, 90292885241272, 85536883688667, 72582265422296, 134001381385845, 129249610186292, 89775297951588, 107621999858970, 130753657210751, shop = { 98178584535094, 120880326870608, 98791635084597, 140709061221147, 133193009842625, 132683235998205, 138791542100078 } },
        { "cute wave", 138772183299685, 132471610123742, 104224852261651, 132041825611003, 75191400131435, 107405177948245, 95038162135687, 86720293845304, 76282514549219, shop = { 105983703270796, 132565671235504, 88582791671646, 75211096170063, 72620812593886, 134283157573581, 110604733161954 } },
        { "mini me", 95740666194832, 95740666194832, 83682154404268, 86046103059668, 75710495467494, 95003197762953, 139409132577179, 77815733207740, 70471674713701, shop = { 123499402060535, 108064018869475, 81914368217933, 77719056586289, 133063333973854, 122736580472463, 118862283492023 } },
        { "competent", 125658827625997, 96433331967523, 129637720447430, 72670835133159, 124696493648027, 114950089291867, 120754868575573, 71646297058121, 97164547183015, shop = { 123321628856372, 121093676807537, 93095471463296, 97770192168063, 76929827202134, 97137023603110, 119086399545479 } },
        { "it girl", 132232079260125, 102440789796215, 86579666661215, 83336349930143, 103382156539106, 77385815954046, 127262648208409, 88445879299574, 118823170499759, shop = { 90277175857099, 111476936032056, 125665759397426, 112646876784472, 114352975745413, 129595215811160, 120992094851618 } },
        { "cute joy", 137426886866275, 125627081294873, 120410457392704, 120410457392704, 79711205914160, 122467805830338, 136048375901165, 117549548333275, 96749602395962, shop = { 84929464233480, 136095340410517, 99857206072384, 91003269917350, 83689554087147, 92360639959809, 106422977106635 } },
        { "chibi", 97384777119919, 128055646531003, 111012968948132, 87544781988481, 85629495208423, 70774577087790, 85731989945385, 97153834582507, 109521754177979, shop = { 103849563001453, 136485344017634, 110743159760232, 85211239912050, 121372042956337, 140486275218961, 103179664605636 } },
        { "bicycle", 126390120399173, 136791517336633, 98707881660541, 102775737211919, 129144847881258, 88267082364595, 110684787086498, 116700888013068, 87621024705272, shop = { 78201729008814, 82563400820481, 116348378285841, 107759406184171, 77327275394482, 106713991255001, 110301614683999 } },
        { "cute sit", 115262191824432, 115262191824432, 83633687614676, 122029335804025, 80979665819804, 98012061791076, 99503507671879, 139811880233736, 127869021418278, shop = { 118167050072619, 113254670339077, 99664258493491, 124327113511763, 112149520105094, 125102831404256, 110542674051174 } },
        { "joyful", 134833459307654, 134833459307654, 125245850476471, 79578044953763, 127388879475111, 108040677200379, 95151439435699, 133187862209477, 108932447473312, shop = { 139313407695532, 79320869574382, 131117498790057, 131930671650999, 126095360657826, 96747830207189, 115993266440776 } },
        { "r6 survivor", 71280785180715, 82646507334095, 100258502351639, 94027322797812, 77942222245322, 120814603821685, 120008857480878, 129357462596876, 120615177548920, shop = { 127283838990258, 132471521372294, 107615688046955, 137934973717401, 138445851536606, 111862482779638, 79575948465396 } },
        { "fairy", 117086336235203, 126081566479327, 104155388409994, 85214521829644, 101319668376661, 92601441790709, 78205337706161, 81730236977194, 129566463958031, shop = { 70694340291974, 121135476621722, 87787512377012, 124909042161301, 117829242170557, 140475232307421, 89083151597904 } },
        { "r6 modern", 101793141637116, 125921160688941, 77528393221674, 86891955109302, 110846938084197, 82533816982803, 73058134172796, 91921965295268, 116996856605537, shop = { 124988819613327, 99901926147031, 129580654694779, 116343198036897, 99928806802401, 110907985002120, 104406060298008 } },
        { "anime girl", 100377807632073, 105586685075125, 93828368820377, 75442382813780, 73324941504105, 89766836536131, 135186520846995, 118113777434800, 109390528872010, shop = { 118460778792477, 92063337157472, 86578079037041, 131413728351657, 130983280832971, 98643530987165, 78183721668320 } },
        { "sleepy zombie", 86480251359194, 86480251359194, 129767194333946, 72050477908546, 80176655854953, 96190263234418, 100853596755700, 81301932844591, 80033525345010, shop = { 107449839532520, 104584436783768, 86816538631152, 87268353516404, 92739431698158, 132818206237851, 119892349337465 } },
        { "swordsman", 75275070779061, 76822069490432, 119363166663846, 108884751408994, 114408948572123, 119463765803442, 106540921729382, 122151480009235, 112427170428500, shop = { 94592212795048, 112472072663118, 111518283525040, 134760817926751, 73916168921479, 140192747449146, 101628587972724 } },
        { "korblox", 73818392067500, 125317157975000, 102760076615125, 71367329967940, 117632150266751, 119724581997660, 98867351547425, 130173724925468, 84341116116900, shop = { 96668730060111, 87958459715797, 115448742289675, 90348684874438, 137429619170103, 133693211721131, 99387492322287 } },
        { "glitch", 118195246541519, 118195246541519, 70532084598346, 133291236719695, 87784517289295, 99974229390885, 88817521039352, 70788156947773, 124314548544388, shop = { 128190163643941, 121934531969232, 108245427497486, 115414916728373, 90839362430731, 95898854434873, 107245650589762 } },
        { "tsundere", 125412247640432, 73863111554008, 138264960882007, 81491380235469, 76863699885193, 123549161014254, 78408655256405, 102383503166361, 79016968431902, shop = { 108526601061721, 76151663022671, 94236133353214, 83923174202568, 81953883148936, 73379865259884, 114875140433256 } },
        { "emo aura", 94863578638953, 94863578638953, 116960177386260, 96914887481017, 102726115142727, 89711428523939, 133421423620600, 113323629989256, 124934251857705, shop = { 91102198537347, 77210591876650, 95117093930538, 123882301747791, 95685828345272, 131813760681065, 127580418054168 } },
        { "vibing", 93532456075003, 71875154033693, 136334389067738, 101599997089392, 71959485120414, 89306083810999, 87115292517162, 140029146515627, 124905755350577, shop = { 78358136553727, 89671418002934, 95160187466407, 121746049115978, 133326424619130, 137813014236039, 83722924052224 } },
        { "secret agent", 90920017167930, 90920017167930, 122439328945106, 90462353358125, 131672978701545, 90050677242216, 103709361109080, 114107506033488, 115288905141929, shop = { 104724130283444, 86044573374946, 102469518998022, 90413927505422, 120149490597139, 78168066364210, 92218190346839 } },
        { "dizzy", 132806359718468, 103572794348956, 110106034100313, 138305342272849, 108564434408211, 93550710314258, 138967706335414, 120870384477970, 106771870638345, shop = { 81054479341998, 105873418863090, 78281355074909, 121811306911133, 97259493650901, 117513930450845, 137255148783720 } },
        { "nonchalant", 98485460652889, 133778657817563, 78999489338983, 121063851088879, 131467045077224, 103588829648163, 135694727101792, 82965045568101, 74346787147495, shop = { 125611743000994, 88865794201668, 118450647827858, 107221788639672, 96444605185114, 119095716889455, 107123120166007 } },
        { "realistic", 128667162266929, 124366149420254, 71715888050370, 125200286119976, 77118344739408, 112352635949570, 129665683058922, 102157093300185, 112656229060978, shop = { 139525865069063, 130062168996362, 88683402647046, 90526784917601, 83944244201171, 94323572155517, 114822686413694 } },
        { "spider hero", 87722152938224, 121619775156126, 119802088850397, 97619860065816, 100489525375356, 107399238368839, 98539846382858, 84071038652577, 134596146214715, shop = { 89415990707521, 94788684136734, 74735559532482, 122116140777779, 91804560705435, 81017611230610, 98498958085614 } },
        { "ghoul", 137943975473724, 78462389459527, 85228462533261, 138192130075569, 85032132059814, 138737297107273, 132606394890009, 83141635426664, 72202151487393, shop = { 116022874958585, 112734296077543, 80620104261118, 71865240269363, 130029645154775, 133899475603776, 76989014478397 } },
        { "r6 classic", 94166452341856, 94166452341856, 117695128103872, 110721574762074, 124384575411732, 124343044723062, 81200656715197, 116006787940544, 77282314957357, shop = { 81418689285592, 136312347048580, 75362328318455, 78528539300829, 74692454929935, 92902598283305, 107510976901968 } },
        { "r6 think", 77943023928454, 71374122142959, 110376969855395, 130316627494431, 86602718468982, 138285798677131, 99778737832990, 100764544474061, 128066363334013, shop = { 93952528577974, 70841708593861, 93811344606236, 79534551779955, 99559196758012, 114158755065309, 137273817835971 } },
        { "gyaru", 112092901654776, 100355898283427, 139794248592398, 97066471177455, 134762007520750, 101394281051963, 126771966159095, 100392733476571, 106458280843934, shop = { 134475730682161, 76990605488118, 87497678199524, 77117607881594, 81891537510998, 102628481691065, 93285939059101 } },
        { "chill boy", 106185312673337, 106185312673337, 89374309350091, 117411622009281, 114137798854281, 113640874103441, 76592360126232, 82412898672679, 117648189628888, shop = { 125935884379030, 140668178711040, 90121153486837, 121044668035612, 74464049474878, 107026478538282, 79638430446468 } },
        { "flying aura", 102324346108249, 116165801315562, 127849587655543, 93953168479026, 74620313439473, 103840985932336, 103818782308217, 91361899741303, 99018186741524, shop = { 92930058986667, 101026325251832, 132303258335826, 91252889953188, 74308699327957, 108889451290135, 73989458214808 } },
        { "animatronic", 97650029202269, 97650029202269, 71514490374486, 96833751762678, 135710632447570, 120258967697341, 124589942537101, 115067548488464, 123458841041158, shop = { 134168450460030, 90846537286775, 103651923804354, 93439028227818, 90773108715760, 91870702348480, 101544755943444 } },
        { "sans", 100882509347535, 91775014506081, 106932383325706, 135169158481655, 81687708257710, 78209645550238, 110951440254500, 85898217404527, 140389148673061, shop = { 133278416896063, 92706100850185, 89136705428977, 111618306974792, 75168138059254, 70913664505920, 116495170219410 } },
        { "retro 2010", 117020822828785, 117020822828785, 119745149199557, 102076347465949, 108800605300757, 112873882789117, 115660890387556, 104311371122365, 136322696283152, shop = { 129749410696991, 126167863102982, 84245697389145, 96428781605971, 102026332503955, 85473106449902, 125766793339975 } },
    }
    local STATES = { idle = { 2, 3 }, walk = { 4 }, run = { 5 }, jump = { 6 }, climb = { 7 }, fall = { 8 }, swim = { 9 }, swimidle = { 10 } }
    local PARTS = {
        all = { "idle", "walk", "run", "jump", "climb", "fall", "swim", "swimidle" },
        walk = { "walk" }, run = { "run" }, fall = { "fall" }, jump = { "jump" },
        swim = { "swim", "swimidle" }, climb = { "climb" }, idle = { "idle" },
    }
    local ORDER = { "all", "walk", "run", "fall", "jump", "swim", "climb", "idle" }
    local byName = {}
    for _, p in ipairs(PACKS) do byName[p[1]] = p end
    local function IdOf(pack, state, i)
        local columns = STATES[state]
        return "rbxassetid://" .. pack[columns[math.min(i, #columns)]]
    end

    local pick = {} -- [state] = pack name
    local saved = ReadJSON("animations.json", nil)
    if type(saved) == "table" then
        for state in pairs(STATES) do
            if byName[saved[state]] then pick[state] = saved[state] end
        end
        if not saved.v then -- saved before swimming was here: one style for everything includes it
            local same = pick.idle
            for _, state in ipairs({ "walk", "run", "jump", "climb", "fall" }) do
                if pick[state] ~= same then same = nil end
            end
            pick.swim, pick.swimidle = same, same
        end
    end

    local normal, ours = {}, {} -- [Animation] = what it was before / what we put there; emptied with every new body
    local tries = 0
    local turn = 0
    -- the game's walking script only looks at these when it starts, so it's started again
    local function Swap(script, hum, list)
        if #list == 0 then return end
        script.Disabled = true
        local animator = hum:FindFirstChildOfClass("Animator")
        for _, t in ipairs(animator and animator:GetPlayingAnimationTracks() or {}) do
            if t.Animation and t.Animation:IsDescendantOf(script) then t:Stop(0.15) end
        end
        for _, c in ipairs(list) do
            c[1].AnimationId = c[2]
            ours[c[1]] = c[2]
        end
        script.Disabled = false
    end
    local function Apply(char, tell)
        turn += 1
        local my = turn
        local hum = char:WaitForChild("Humanoid", 10)
        local script = char:WaitForChild("Animate", 5)
        local function Current() return Alive and my == turn and char.Parent and hum and hum.Parent end
        if not Current() then return end
        if hum.RigType ~= Enum.HumanoidRigType.R15 then
            if tell then Notify("needs an r15 body") end
            return
        end
        if not script or not script:IsA("LocalScript") or script.Disabled then
            if tell then Notify("this game has its own animations") end
            return
        end
        if hum.Sit then -- it would make you stand up inside the chair
            if tell then Notify("changes when you stand up") end
            repeat task.wait(0.3) until not Current() or not hum.Sit
            if not Current() then return end
        end
        local list = {}
        for state in pairs(STATES) do
            local folder = script:FindFirstChild(state)
            local anims = {}
            for _, a in ipairs(folder and folder:GetChildren() or {}) do
                if a:IsA("Animation") then table.insert(anims, a) end
            end
            table.sort(anims, function(a, b) return a.Name < b.Name end)
            for i, a in ipairs(anims) do
                if a.AnimationId ~= ours[a] then normal[a] = a.AnimationId end -- your avatar's own, also when the game sets it late
                local pack = byName[pick[state]]
                local id = pack and IdOf(pack, state, i) or normal[a]
                if a.AnimationId ~= id then table.insert(list, { a, id }) end
            end
        end
        Swap(script, hum, list)
    end
    local function Use(tell)
        local char = Player.Character
        if char then task.spawn(Apply, char, tell) end
    end
    Bind(Player.CharacterAdded, function(char)
        table.clear(normal)
        table.clear(ours)
        tries = 0
        if next(pick) then
            task.wait(0.6) -- let the game finish dressing you first
            if char.Parent then Apply(char, false) end
        end
    end)
    -- some games put your avatar's animations back a little after you spawn: yours goes on again,
    -- at most 8 times per body, so it never fights with a game that keeps insisting
    task.spawn(function()
        while Alive do
            task.wait(2)
            local char = Player.Character
            if char and next(pick) and tries < 8 then
                for a, id in pairs(ours) do
                    if a:IsDescendantOf(char) and a.AnimationId ~= id then
                        tries += 1
                        Use(false)
                        break
                    end
                end
            end
        end
    end)
    function Cx.ResetAnims() -- when the menu closes: your choice stays saved, your body goes back to normal
        turn += 1
        local char = Player.Character
        local script, hum = char and char:FindFirstChild("Animate"), char and char:FindFirstChildOfClass("Humanoid")
        if not (script and hum) or script.Disabled then return end
        local list = {}
        for a, id in pairs(normal) do
            if a:IsDescendantOf(script) and a.AnimationId ~= id then table.insert(list, { a, id }) end
        end
        Swap(script, hum, list)
    end

    local function Save()
        local out = { v = 2 }
        for state, name in pairs(pick) do out[state] = name end
        WriteJSON("animations.json", out)
    end

    -- THE PAGE: like the emotes, every style is a tile with Roblox's own picture of the move, and only
    -- the tile under your mouse plays it. Nothing else on the page moves, so it costs no fps.
    local PICS = { -- walk, run, fall, jump, swim, climb, idle
        ["old school"] = { 5319909330, 5319900634, 5319914476, 5319917561, 5319927054, 5319931619, 5319922112 },
        rthro = { 2510242378, 2510238627, 2510233257, 2510236649, 2510240941, 2510230574, 2510235063 },
        ["adidas sports"] = { 18538146480, 18538133604, 18538164337, 18538153691, 18538158932, 18538170170, 18538150608 },
        ["adidas community"] = { 106810508343012, 124765145869332, 93993406355955, 115715495289805, 106537993816942, 123695349157584, 126354114956642 },
        ["adidas aura"] = { 75183215343859, 123973978164540, 99457463463495, 129527230938281, 119007025452432, 140398319728398, 73137983344853 },
        ["wicked popular"] = { 133304526526319, 136276875045281, 83937116921114, 130373407996664, 128475661806875, 135810009801094, 101839542383818 },
        ["wicked dance"] = { 94133616443608, 79789194522561, 124742764102674, 111157411630082, 135050138303161, 123509187015792, 82682578794949 },
        bold = { 16744219182, 16744214662, 16744207822, 16744212581, 16744217055, 16744204409, 16744209868 },
        ["catwalk glam"] = { 103190462987721, 75036746190467, 72706690305027, 138641066989023, 112231179705221, 104741822987331, 101279640971758 },
        unboxed = { 128339543796138, 114998633936467, 125108870423182, 110418911914024, 137392271797713, 117011755848398, 82219139681769 },
        ninja = { 658831143, 658830056, 658831500, 658832070, 658832807, 658833139, 658832408 },
        vampire = { 1113741192, 1113740510, 1113742092, 1113742359, 1113742944, 1113743239, 1113742618 },
        stylish = { 619512767, 619512153, 619511417, 619511974, 619512450, 619509955, 619511648 },
        bubbly = { 1018549681, 1018548665, 1018552770, 1018553240, 1018554245, 1018554668, 1018553897 },
        superhero = { 619529601, 619528716, 619527817, 619528412, 619529095, 619527470, 619528125 },
        mage = { 754636298, 754635032, 754636589, 754637084, 754638471, 754639239, 754637456 },
        levitation = { 619544080, 619543231, 619541867, 619542888, 619543721, 619541458, 619542203 },
        astronaut = { 1090131576, 1090130630, 1090132063, 1090132507, 1090133583, 1090134016, 1090133099 },
        knight = { 734326330, 734325948, 734326679, 734326930, 734327363, 734329002, 734327140 },
        pirate = { 837023892, 837023444, 837024147, 837024350, 837025054, 837025325, 837024662 },
        robot = { 619522849, 619522386, 619521521, 619522088, 619522642, 619521311, 619521748 },
        toy = { 973767371, 973766674, 973768058, 973770652, 973772659, 973773170, 973771666 },
        cartoony = { 837010234, 837009922, 837010685, 837011171, 837012509, 837013990, 837011741 },
        elder = { 892267099, 892265784, 892267521, 892267917, 892268710, 892269341, 892268340 },
        werewolf = { 1113751657, 1113750642, 1113751889, 1113752285, 1113752975, 1113754738, 1113752682 },
        zombie = { 619537468, 619536621, 619535616, 619536283, 619537096, 619535091, 619535834 },
    }
    local COLS, TILE_H = 4, 130
    local Page = New("Frame", {
        Name = "animation", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Visible = false, Parent = Body,
    })
    Pages["animation"] = { Frame = Page }
    local strip = New("Frame", {
        BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 34), Parent = Page,
    }, {
        New("UIListLayout", {
            FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center,
            Padding = UDim.new(0, 5), SortOrder = Enum.SortOrder.LayoutOrder,
        }),
    })
    local scroll = New("ScrollingFrame", {
        BackgroundTransparency = 1, BorderSizePixel = 0,
        Size = UDim2.new(1, 0, 1, -80), Position = UDim2.fromOffset(0, 80),
        ScrollBarThickness = 4, ScrollBarImageColor3 = C.Hot,
        ScrollingDirection = Enum.ScrollingDirection.Y, Parent = Page,
    })
    local _, search = SearchBox(Page, "SEARCH ANIMATIONS...", { Size = UDim2.new(0.55, -6, 0, 34), Position = UDim2.fromOffset(0, 40) })
    local count = Label({
        Text = "", TextColor3 = C.Dim, TextSize = 14, Size = UDim2.new(0.45, -12, 0, 34), Position = UDim2.new(0.55, 8, 0, 40), Parent = Page,
    }, F.Bold)
    local part, chips, tiles = "all", {}, {} -- tiles: [name], "" = your avatar's own

    local function Chosen(name) -- name = nil: your avatar's own
        for _, state in ipairs(PARTS[part]) do
            if pick[state] ~= name then return false end
        end
        return true
    end
    local function MarkOne(t)
        local on = Chosen(t.name)
        t.frame.BackgroundColor3 = on and C.Ink3 or C.Ink2
        t.stroke.Thickness = on and 3 or 0
        t.on.Visible = on
    end
    local function Mark()
        for name, c in pairs(chips) do
            TileColor(c, name == part and C.Hot or C.White, name == part and C.White or C.Ink)
        end
        for _, t in pairs(tiles) do MarkOne(t) end
    end
    local function OwnId(state) -- what your avatar came with
        local script = Player.Character and Player.Character:FindFirstChild("Animate")
        local folder = script and script:FindFirstChild(state)
        local first
        for _, a in ipairs(folder and folder:GetChildren() or {}) do
            if a:IsA("Animation") and (not first or a.Name < first.Name) then first = a end
        end
        local id = first and (normal[first] or first.AnimationId)
        return id ~= "" and id or nil
    end
    -- a stage = one dancer in a little window. The tiles with a picture share one; the few styles
    -- Roblox has no picture of keep their own, standing still in the middle of the move.
    local shared, stages = nil, {}
    local function NewStage(parent)
        local model = Cx.MakeDancer(Enum.HumanoidRigType.R15)
        local hum = model and model:FindFirstChildOfClass("Humanoid")
        if not hum then return nil end
        local colors = model:FindFirstChildOfClass("BodyColors")
        if colors then colors:Destroy() end
        for _, p in ipairs(model:GetDescendants()) do -- the same look as Roblox's pictures
            if p:IsA("BasePart") then
                p.Color = p.Name:find("Torso") and Color3.fromRGB(214, 106, 28) or Color3.fromRGB(226, 226, 226)
            end
        end
        local view = New("ViewportFrame", {
            BackgroundTransparency = 1, Size = UDim2.new(1, 0, 1, -26), Visible = false, ZIndex = 2,
            Ambient = Color3.fromRGB(170, 170, 170), LightColor = Color3.new(1, 1, 1),
            LightDirection = Vector3.new(-1, -1, 1), Parent = parent,
        })
        local cam = New("Camera", { FieldOfView = 42, Parent = view })
        view.CurrentCamera = cam
        model.Parent = New("WorldModel", { Parent = view })
        FrameCamera(cam, model)
        cam.CFrame += Vector3.new(0, 0.3, 0) -- room for the head
        local stage = {
            view = view, cam = cam, model = model,
            animator = hum:FindFirstChildOfClass("Animator") or New("Animator", { Parent = hum }),
        }
        table.insert(stages, stage)
        return stage
    end
    local function Clear(stage)
        stage.view.Visible = false
        if stage.track then
            stage.track:Stop(0)
            stage.track:Destroy()
            stage.track = nil
        end
    end
    local function Play(t)
        local stage = t.stage
        if not t.pic then
            stage = stage or NewStage(t.frame)
            t.stage = stage
        else
            if not shared and not t.making then
                t.making = true
                local new = NewStage(t.frame)
                t.making = nil
                if shared and new then -- two were made at once: one is enough
                    table.remove(stages, table.find(stages, new))
                    new.view:Destroy()
                else
                    shared = shared or new
                end
            end
            stage = shared
            if not t.hot then return end -- the mouse has already left
        end
        if not stage or not t.want then return end
        Clear(stage)
        stage.view.Parent = t.frame
        stage.owner, stage.posed = t, false
        -- turned a little so you can see the steps; swimming lies flat, so it needs more room
        stage.model:PivotTo(CFrame.Angles(0, math.rad(part == "idle" and 15 or part == "swim" and 60 or 38), 0))
        stage.cam.FieldOfView = part == "swim" and 50 or 42
        local anim = Instance.new("Animation")
        anim.AnimationId = t.want
        local ok, track = pcall(function() return stage.animator:LoadAnimation(anim) end)
        if not ok or not track then return end
        track.Looped = true
        track:Play(0, 1, 0) -- speed 0: the loop below moves it
        stage.track, stage.start, stage.due = track, os.clock(), 0
    end
    local function Leave(t)
        if t.hot then Tween(t.pop, Quick, { Scale = 1 }) end
        t.hot = false
        if t.pic and shared and shared.owner == t then
            Clear(shared)
            shared.owner = nil
            t.pic.Visible = true
        end
    end

    Bind(RunService.Heartbeat, function()
        if CurrentTab ~= "animation" or not Holder.Visible then return end
        local now = os.clock()
        for _, stage in ipairs(stages) do
            local t, track = stage.owner, stage.track
            if t and track and (t.hot or not stage.posed) and now >= stage.due then
                local length = track.Length
                if length > 0 then
                    stage.due = now + 0.03
                    if t.hot then
                        track.TimePosition = (now - stage.start) % length
                    else
                        track.TimePosition = length * 0.3
                        stage.posed = true
                    end
                    if not stage.view.Visible then
                        stage.view.Visible = true
                        if t.pic then t.pic.Visible = false end
                        t.status.Text = ""
                    end
                end
            end
        end
    end)

    local filling = false
    local function Fill() -- the styles without a picture get their pose, one at a time, once you can see them
        if filling then return end
        filling = true
        task.spawn(function()
            while Alive and CurrentTab == "animation" do
                local todo
                for _, t in pairs(tiles) do
                    if not t.pic and t.have ~= t.want and t.frame.Parent then todo = t break end
                end
                if not todo then break end
                todo.have = todo.want
                pcall(Play, todo)
                task.wait()
            end
            filling = false
        end)
    end
    -- While the list moves nothing is downloaded and nothing dances: a picture that wasn't shown before
    -- waits until the list stands still.
    local V = { scrolled = 0, seen = {}, list = {}, at = {} } -- list = the names that are shown, at = [name] = its place
    V.spacer = New("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(1, 1), Parent = scroll }) -- marks the top
    local function Picture(t, now)
        if not t.pic or t.shown == t.url then return end
        if now or V.seen[t.url] then
            V.seen[t.url] = true
            t.shown = t.url
            t.pic.Image = t.url
        elseif t.shown then
            t.shown = nil
            t.pic.Image = ""
        end
    end
    local function WantOne(t) -- which move this tile should show
        local move = part == "all" and "run" or part
        local pack = t.name and byName[t.name]
        t.move = move
        if pack then t.want = IdOf(pack, move, 1) else t.want = OwnId(move) end
        if not t.pic then
            if t.have ~= t.want then t.status.Text = "LOADING" end
        elseif t.name then
            t.url = "rbxthumb://type=Asset&id=" .. (pack.shop or PICS[t.name])[table.find(ORDER, move) - 1] .. "&w=150&h=150"
        else
            t.url = "rbxthumb://type=Avatar&id=" .. Player.UserId .. "&w=352&h=352"
        end
    end
    local function Want()
        for _, t in pairs(tiles) do
            WantOne(t)
            if t.frame.Parent then Picture(t, true) end
        end
    end
    -- the mouse has rested on a tile and the list stands still: now it may dance
    local function Rest()
        local t = V.hover
        if not t or t.hot or not t.frame.Parent or CurrentTab ~= "animation" or os.clock() - V.scrolled < 0.15 then return end
        for _, other in pairs(tiles) do
            if other.hot then Leave(other) end
        end
        t.hot = true
        Tween(t.pop, Quick, { Scale = 1.04 })
        if t.pic then Play(t) elseif t.stage then t.stage.start = os.clock() end
    end

    local function Place(t, i)
        if t.i == i then return end
        t.i = i
        t.frame.Position = UDim2.new(((i - 1) % COLS + 0.5) / COLS, -3, 0, math.floor((i - 1) / COLS) * (TILE_H + 6) + TILE_H / 2 + 4)
    end
    local function AddTile(key)
        local name = key ~= "" and key or nil
        local t = { name = name }
        t.frame = New("TextButton", {
            Text = "", AutoButtonColor = false, BackgroundColor3 = C.Ink2, AnchorPoint = Vector2.new(0.5, 0.5),
            Size = UDim2.new(1 / COLS, -10, 0, TILE_H - 2),
            Parent = scroll,
        }, { Round(12) })
        t.pop = New("UIScale", { Parent = t.frame })
        t.stroke = New("UIStroke", { Color = C.Hot, Thickness = 0, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = t.frame })
        local band = New("Frame", {
            BackgroundColor3 = name and C.Hot or C.Plum, BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 1),
            Size = UDim2.new(1, 0, 0, 24), Position = UDim2.fromScale(0, 1), ZIndex = 3, Parent = t.frame,
        }, { Round(12) })
        New("Frame", { -- squares off the band's top corners
            BackgroundColor3 = band.BackgroundColor3, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 12), ZIndex = 3, Parent = band,
        })
        Label({
            Text = string.upper(name or "my avatar"), TextColor3 = C.White, TextSize = 15,
            TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1), ZIndex = 4, Parent = band,
        }, F.Display)
        t.status = Label({
            Text = "", TextColor3 = C.Dim, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Center,
            Size = UDim2.new(1, 0, 0, 18), Position = UDim2.fromScale(0, 0.36), ZIndex = 3, Parent = t.frame,
        }, F.Bold)
        if not name or PICS[name] or byName[name].shop then
            t.pic = New("ImageLabel", {
                BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Fit, AnchorPoint = Vector2.new(0.5, 0),
                Size = UDim2.new(1, -16, 1, -34), Position = UDim2.new(0.5, 0, 0, 5), ZIndex = 2, Parent = t.frame,
            })
        end
        t.on = New("Frame", {
            BackgroundTransparency = 1, Size = UDim2.fromOffset(36, 20), Position = UDim2.new(1, -40, 0, 4),
            ZIndex = 4, Visible = false, Parent = t.frame,
        })
        Shape(t.on, C.Ink, { ZIndex = 4 })
        Label({
            Text = "ON", TextColor3 = C.White, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Center,
            Size = UDim2.fromScale(1, 1), ZIndex = 5, Parent = t.on,
        }, F.Display)
        WantOne(t)
        MarkOne(t)
        t.frame.MouseEnter:Connect(function()
            V.hover = t
            if os.clock() - V.scrolled < 0.15 then return end -- only passing by; Settle looks again
            task.delay(0.15, function()
                if V.hover == t then Rest() end
            end)
        end)
        t.frame.MouseLeave:Connect(function()
            if V.hover == t then V.hover = nil end
            Leave(t)
        end)
        t.frame.MouseButton1Click:Connect(function()
            t.pop.Scale = 0.9
            Tween(t.pop, Pop, { Scale = 1 })
            local off = name and Chosen(name) -- the same one again = back to your avatar's own
            for _, state in ipairs(PARTS[part]) do pick[state] = not off and name or nil end
            Save()
            Mark()
            Notify(part .. " · " .. (not off and name or "my avatar"))
            Use(true)
        end)
        tiles[key] = t
        return t
    end

    -- Only the rows you can see (plus one above and below) are in the list; the others are made when
    -- you get there, and taken out again when you pass.
    local function Refresh()
        if CurrentTab ~= "animation" then return end
        local scale, rowH = math.max(FitScale.Scale, 0.01), TILE_H + 6
        local top = math.max((scroll.AbsolutePosition.Y - V.spacer.AbsolutePosition.Y) / scale, 0)
        local first = math.max(math.floor(top / rowH) - 1, 0) * COLS + 1
        local last = math.min(#V.list, (math.floor((top + scroll.AbsoluteSize.Y / scale) / rowH) + 2) * COLS)
        local still, made = os.clock() - V.scrolled >= 0.15, 0
        for key, t in pairs(tiles) do
            local i = V.at[key]
            if (not i or i < first or i > last) and t.frame.Parent then
                if V.hover == t then V.hover = nil end
                Leave(t)
                t.frame.Parent = nil
            end
        end
        for i = first, last do
            local key = V.list[i]
            local t = tiles[key]
            if not t then
                if made >= 6 then -- the rest on the next frame
                    if not V.more then
                        V.more = true
                        task.delay(0, function()
                            V.more = false
                            Refresh()
                        end)
                    end
                    break
                end
                made += 1
                t = AddTile(key)
            end
            Place(t, i)
            if not t.frame.Parent then t.frame.Parent = scroll end
            Picture(t, still)
        end
        if still then Fill() end
    end
    local function Filter() -- every word you type has to be in the name, in any order
        local words = {}
        for w in string.lower(search.Text):gmatch("%S+") do table.insert(words, w) end
        table.clear(V.list)
        table.clear(V.at)
        local function Add(key, name)
            for _, w in ipairs(words) do
                if not name:find(w, 1, true) then return end
            end
            table.insert(V.list, key)
            V.at[key] = #V.list
        end
        Add("", "my avatar")
        for _, p in ipairs(PACKS) do Add(p[1], string.lower(p[1])) end
        count.Text = #V.list == 0 and "NO MATCH" or #words > 0 and #V.list .. " FOUND" or ""
        scroll.CanvasSize = UDim2.fromOffset(0, math.ceil(#V.list / COLS) * (TILE_H + 6) + 12)
        scroll.CanvasPosition = Vector2.zero
        Refresh()
    end
    Filter()
    local typed = 0
    search:GetPropertyChangedSignal("Text"):Connect(function()
        typed += 1
        local my = typed
        task.delay(0.15, function()
            if my == typed then Filter() end
        end)
    end)
    -- once per scroll, when the list has stood still for a moment
    local function Settle()
        if V.settling then return end
        V.settling = true
        task.spawn(function()
            repeat task.wait(0.05) until os.clock() - V.scrolled >= 0.15
            V.settling = false
            Refresh()
            Rest()
        end)
    end

    for i, name in ipairs(ORDER) do
        local c = Tile(strip, string.upper(name), 54, false)
        c.LayoutOrder = i
        c.MouseButton1Click:Connect(function()
            if part == name then return end
            part = name
            Want()
            Mark()
            Fill()
        end)
        chips[name] = c
    end
    scroll:GetPropertyChangedSignal("CanvasPosition"):Connect(function() -- at most every 0.03 s
        V.scrolled = os.clock()
        if shared and shared.owner then Leave(shared.owner) end
        Settle()
        if V.busy then return end
        V.busy = true
        task.delay(0.03, function()
            V.busy = false
            Refresh()
        end)
    end)
    scroll:GetPropertyChangedSignal("AbsoluteSize"):Connect(function() task.defer(Refresh) end)
    OnTabOpen["animation"] = function()
        Want()
        Mark()
        local _, _, hum = GetParts()
        if hum and hum.RigType ~= Enum.HumanoidRigType.R15 then Notify("needs an r15 body") end
        task.wait() -- the page needs one frame to get its size
        Refresh()
    end
    OnTabClose["animation"] = function()
        V.hover = nil
        for _, t in pairs(tiles) do
            if t.hot then Leave(t) end
        end
    end
    if next(pick) then Use(false) end
end
Cx.BuildAnims()

Cx.Part(function()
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

end)

task.wait()
-- side column, top to bottom
AddTab("home", 0)
AddTab("protect", 1)
AddTab("character", 2)
AddTab("players", 3)
AddTab("emotes", 4)
AddTab("animation", 5)
AddTab("shaders", 6)
AddTab("misc", 7)
AddTab("about", 8)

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

-- joined to something that isn't a player, a tool or a threat: a cart, a chair you drag, a ride.
-- It moves you, so its speed isn't a fling.
function Cx.Carried(char, root)
    if os.clock() < (Cx.carriedAt or 0) and Cx.carriedFor == root then return Cx.carried end
    Cx.carriedAt, Cx.carriedFor, Cx.carried = os.clock() + 0.2, root, false
    pcall(function()
        for i, p in ipairs(root:GetConnectedParts(true)) do
            if i > 200 then break end
            if not p:IsDescendantOf(char) then
                if IsAttacker(p) then Cx.carried = false break end
                Cx.carried = true
            end
        end
    end)
    return Cx.carried
end

-- while a chair or ride moves you, your safe spot moves along (it used to stay where you sat
-- down, so getting off somewhere else pulled you all the way back)
function Cx.SeatSpot(char, root, hum)
    if os.clock() < (Cx.seatSpotAt or 0) then return end
    Cx.seatSpotAt = os.clock() + 0.3
    Cx.seatRay = Cx.seatRay or RaycastParams.new()
    Cx.seatRay.FilterType = Enum.RaycastFilterType.Exclude
    Cx.seatRay.FilterDescendantsInstances = { char, hum.SeatPart }
    Cx.seatRay.IgnoreWater = false
    local hit = workspace:Raycast(root.Position, Vector3.new(0, -20, 0), Cx.seatRay)
    if not hit or hit.Material == Enum.Material.Water then return end
    local look = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
    if look.Magnitude < 0.1 then look = Vector3.new(0, 0, -1) end
    local pos = root.Position + Vector3.new(0, 2, 0)
    lastSafeCFrame = CFrame.lookAt(pos, pos + look.Unit)
end

-- are YOU the one moving yourself? You were just on a chair or ride, or you're dragging something
-- loose with the mouse or an item. Your own speed is never a fling, however fast it is.
function Cx.OwnMove(char, hum)
    local now = os.clock()
    if (hum.Sit or hum.SeatPart) and not Cx.taken then
        Cx.ownUntil = math.max(Cx.ownUntil or 0, now + 2)
    elseif (Cx.grabLoose or char:FindFirstChildOfClass("Tool"))
        and (UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) or now - (Cx.clickedAt or -99) < 1) then
        Cx.ownUntil = math.max(Cx.ownUntil or 0, now + 1.5)
    end
    return now < (Cx.ownUntil or 0)
end

-- someone right next to you who spins or shoots around like a flinger (people in chairs don't count)
function Cx.FlingerNear(root)
    local now = os.clock()
    if now < (Cx.flingerAt or 0) then return Cx.flinger end
    Cx.flingerAt, Cx.flinger = now + 0.1, false
    for _, plr in ipairs(Players:GetPlayers()) do
        local r = plr ~= Player and plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
        if r and (r.Position - root.Position).Magnitude < 16 then
            local h = plr.Character:FindFirstChildOfClass("Humanoid")
            local v = r.AssemblyLinearVelocity
            if not (h and (h.Sit or h.SeatPart)) and (r.AssemblyAngularVelocity.Magnitude > 60
                or Vector3.new(v.X, 0, v.Z).Magnitude > math.max(120, h and h.WalkSpeed * 3 or 0)) then
                Cx.flinger = true
                break
            end
        end
    end
    return Cx.flinger
end

-- ANTI-FLING: other bodies pass through you. Roblox turns the collision of a few body parts back on
-- every frame, so it has to be turned off again every frame. Doing that for every part of everyone in
-- the server was the lag. Now only bodies that can reach you count (close by, or coming fast), and
-- every frame only the parts that were ever solid; all of their parts 4 times a second.
Cx.foes = Cx.Keep(function(_, e) e.conn:Disconnect() end)
function Cx.Foe(char, r)
    local e = Cx.foes[char]
    local now = os.clock()
    if e and now < e.at then return e end
    if not e then
        e = {}
        Cx.foes[char] = e
        e.conn = char.ChildAdded:Connect(function() e.at = 0 end) -- took out an item
    end
    e.at = now + 2 + math.random() -- spread out, so not every body lands on one frame
    e.all, e.solid, e.known, e.full, e.reach = {}, {}, {}, 0, 4
    for _, d in ipairs(char:GetDescendants()) do
        if d:IsA("BasePart") then
            table.insert(e.all, d)
            if r then e.reach = math.max(e.reach, (d.Position - r.Position).Magnitude + d.Size.Magnitude / 2) end
        end
    end
    e.reach = math.min(e.reach, 60)
    return e
end
function Cx.PassThrough(root)
    local now, here = os.clock(), root.Position
    for _, plr in ipairs(Players:GetPlayers()) do
        local char = plr ~= Player and plr.Character
        if char then
            local r = char:FindFirstChild("HumanoidRootPart")
            -- how close they are, minus how far they get in a quarter of a second
            local gap = r and (r.Position - here).Magnitude - r.AssemblyLinearVelocity.Magnitude * 0.25 or 0
            if gap < 75 then
                local e = Cx.Foe(char, r)
                if gap < e.reach + 15 then
                    local list = e.solid
                    if now >= e.full then
                        e.full = now + 0.25
                        list = e.all
                    end
                    for _, part in ipairs(list) do
                        if part.CanCollide then
                            part.CanCollide = false
                            NoCollided[part] = true
                            if not e.known[part] then
                                e.known[part] = true
                                table.insert(e.solid, part)
                            end
                        end
                    end
                end
            end
        end
    end
end

local function Clamp(root, hum)
    if not (S.Shield or S.AntiFling) then return false end
    local v = root.AssemblyLinearVelocity
    local w = root.AssemblyAngularVelocity
    local maxUp = GetJumpVelocity(hum) * 1.15 + 40
    local maxSide = math.max(hum.WalkSpeed * 2 + 30, 90) -- dashes and slides are fine, flings are far faster
    local horizontal = Vector3.new(v.X, 0, v.Z).Magnitude
    local tumble = Vector3.new(w.X, 0, w.Z).Magnitude

    if v.Y > maxUp or horizontal > maxSide or tumble > 40 then
        if Cx.OwnMove(root.Parent, hum) and not Cx.FlingerNear(root) then
            Cx.ownUntil = math.max(Cx.ownUntil, os.clock() + 0.3) -- until you've slowed down by yourself
            return false
        end
        local now, go = os.clock(), hum.MoveDirection
        if now < (Cx.letGo or 0) and not Cx.FlingerNear(root) then return false end
        -- a dash: fast, but exactly where you're heading, and no flinger around
        if go.Magnitude > 0.1 and horizontal > maxSide and horizontal < 250 and v.Y <= maxUp and tumble <= 40
            and (v.X * go.X + v.Z * go.Z) / (horizontal * go.Magnitude) > 0.8 and not Cx.FlingerNear(root) then
            return false
        end
        -- stopping you for more than half a second in a row while you try to walk means the game itself is
        -- moving you. Holding on would only keep you stuck, so let go for a moment
        if now - (Cx.clampLast or -99) > 0.15 then Cx.clampFrom = now end
        Cx.clampLast = now
        if now - Cx.clampFrom > 0.5 and go.Magnitude > 0.1 and not Cx.FlingerNear(root) then
            Cx.letGo, Cx.clampFrom = now + 1.5, now
            Cx.Why("let go: not a fling", root, hum)
            return false
        end
        Cx.Why("stopped a fling", root, hum)
        root.AssemblyLinearVelocity = Vector3.new(0, math.min(v.Y, 0), 0)
        root.AssemblyAngularVelocity = Vector3.zero
        -- back to where you were one frame ago, never to an old spot. If you're further away than
        -- that speed explains, the game (or you) teleported: stay there.
        local prev = Cx.prevRoot == root and Cx.prevCF
        if prev and (root.Position - prev.Position).Magnitude < v.Magnitude * 0.12 + 6 then
            -- only the place goes back. You keep facing where you face now: turning you back as well
            -- fought with Shift Lock, which turns you along with the camera
            local at = root.CFrame
            root.CFrame = (tumble <= 40 and at.UpVector.Y > 0.9) and (at - at.Position + prev.Position) or prev
        end
        return true
    end
    return false
end

Cx.overlap = OverlapParams.new() -- kept in Cx: the main chunk is at its 200-local limit
Cx.overlap.FilterType = Enum.RaycastFilterType.Exclude

-- NEW THINGS IN THE MAP: threats for the shield (thrown fish, placed bombs, laser beams) and weather
-- for CLEAR WEATHER. Rain can add hundreds of parts a second: the first few of a frame are looked at
-- right away, the rest wait in line and get at most 1 ms per frame.
Cx.WeatherWords = { "rain", "rains", "raining", "raindrop", "raindrops", "rainfall", "rainstorm", "drizzle", "downpour",
    "snow", "snowing", "snowfall", "snowflake", "snowflakes", "snowstorm", "blizzard", "hail", "sleet",
    "weather", "thunderstorm", "precipitation", "droplet", "droplets" } -- whole words only: "train" isn't rain
Cx.weatherMemo = { seen = {}, count = 0 }
Cx.Part(function()
    local EFFECT = { ParticleEmitter = true, Beam = true, Trail = true, Sound = true }
    local queue, head, tail, burst = {}, 1, 0, 0
    local hidden = {} -- [part] = how it was
    local off = {} -- [effect] = { property, value }: switched off, and kept off when the game turns it on again
    local flood, second, total = {}, os.clock(), 0 -- how many of each name were added this second
    local often = {} -- [name] = until when: added so often that it may be rain without a telling name
    local best, cleared, wrote = 0, 0, 0
    local pulled = {} -- [drop, or the folder of splashes] = where it belongs: taken out of the game world on your screen
    local wet = -100 -- when a part that's surely weather was last seen
    local frames, fps, marks, found = 0, 0, {}, {} -- for weather.json: did it help?
    -- RAIN WITHOUT A TELLING NAME (Therapy's drops are all just called "Part"): what comes in a flood is
    -- watched for a moment. A kind of part that falls, or that's gone again within 2 seconds, is weather, and
    -- from then on it's hidden the moment it appears. The map itself loading in stays, so it isn't touched.
    local kinds = {} -- [what it looks like] = { seen, fell, gone, stayed, weather = true / false, note = for weather.json }
    local kindCount = 0
    -- WHAT THIS GAME'S RAIN IS MADE OF is remembered (rain.json, per game), so the next shower is gone the
    -- moment it starts: kinds and drops of parts, and the ids of its sounds
    local raining = false
    local known = { kinds = {}, drops = {}, sounds = {} }
    local rains = ReadJSON("rain.json", nil)
    if type(rains) ~= "table" then rains = {} end
    pcall(function()
        for what, list in pairs(rains[tostring(game.PlaceId)] or {}) do
            for _, id in ipairs(list) do known[what][id] = true end
        end
    end)
    local saving = false
    local function Learn(what, id, yes)
        yes = yes or nil
        if known[what][id] == yes then return end
        known[what][id] = yes
        if saving then return end
        saving = true
        task.delay(2, function()
            saving = false
            local mine = {}
            for name, ids in pairs(known) do
                mine[name] = {}
                for one in pairs(ids) do
                    if #mine[name] < 40 then table.insert(mine[name], one) end
                end
            end
            rains[tostring(game.PlaceId)] = mine
            WriteJSON("rain.json", rains)
        end)
    end
    local function TellsRain(text) -- "RainySky", "Heavy_Rain_Loop", "play rain music"; not "train" or "rainbow"
        local n = string.lower((text:gsub("(%l)(%u)", "%1 %2"))):gsub("rainbow", "")
        return n:find("%f[%a]rain") ~= nil or n:find("%f[%a]storm") ~= nil or n:find("%f[%a]thunder") ~= nil
            or n:find("%f[%a]drizzl") ~= nil or n:find("%f[%a]downpour") ~= nil or n:find("%f[%a]blizzard") ~= nil
    end
    function Cx.Flooding(name) return (often[name] or 0) > os.clock() end
    local function Kind(o)
        local home = o.Parent
        local id = o.Name .. "|" .. (home and home.Name or "") .. "|" .. o.ClassName .. "|" .. o.Material.Name
            .. (o.Anchored and "|a" or "|") .. (o.CanCollide and "c" or "")
        local k = kinds[id]
        if not k then
            if kindCount >= 300 then kinds, kindCount = {}, 0 end
            k = { seen = 0, fell = 0, gone = 0, stayed = 0, id = id, weather = known.kinds[id] }
            kinds[id] = k
            kindCount += 1
        end
        return k
    end
    local function Judge(k)
        if k.weather == false then return end
        if k.stayed >= 4 and k.stayed > k.gone * 0.25 then
            k.weather, k.again = false, os.clock() + 60 -- these stay: a piece of the map. Looked at again in a minute
            Learn("kinds", k.id, false)
        elseif k.fell >= 6 and k.fell > k.seen * 0.4 or k.gone >= 12 and k.gone > k.stayed * 6 then
            k.weather = true
        end
    end

    -- drops, long streaks and flakes; snowy ground and roofs stay. What comes in a flood and can't be
    -- bumped into may be longer
    local function TooBig(o, loose)
        local size = o.Size
        return size.Magnitude > (loose and 80 or 25) or size.X * size.Y * size.Z > (loose and 400 or 8)
    end
    local function Named(o) -- it, or the folder it's in, is called rain, snow, weather...
        local node = o
        for _ = 1, 3 do
            if not node or node == workspace or node:IsA("Camera") or node:IsA("Terrain") then return false end
            if Cx.NameHas(Cx.weatherMemo, Cx.WeatherWords, node.Name, true) then return true end
            node = node.Parent
        end
        return false
    end
    local function Someones(o) -- a body, or an item anyone holds
        local char = Player.Character
        return (char and o:IsDescendantOf(char)) or o:FindFirstAncestorOfClass("Tool") ~= nil or Cx.OwnerOf(o) ~= nil
    end
    -- a wide invisible sheet near your camera that pours particles down
    local function Pours(o)
        local sheet = o.Parent
        if not (sheet and sheet:IsA("BasePart")) or sheet.Name == "CherryFx" then return false end
        local size, cam = sheet.Size, workspace.CurrentCamera
        if sheet.Transparency < 1 or size.X < 20 or size.Z < 20 or o.Rate < 30 or not cam then return false end
        if o.EmissionDirection ~= Enum.NormalId.Bottom and o.Acceleration.Y > -10 then return false end
        local away = sheet.Position - cam.CFrame.Position
        return Vector3.new(away.X, 0, away.Z).Magnitude < 60 and away.Y > -5
    end
    local mutes = {} -- [sound] = its connections
    local function Unmute(o)
        local was = off[o]
        for _, conn in ipairs(mutes[o] or {}) do conn:Disconnect() end
        mutes[o], off[o] = nil, nil
        if was then pcall(function() o.Volume = was[2] end) end
    end
    local function SwitchOff(o)
        if off[o] then return end
        if o:IsA("Sound") then
            local was = { "Volume", o.Volume }
            off[o] = was
            o.Volume = 0
            mutes[o] = {
                o:GetPropertyChangedSignal("Volume"):Connect(function() -- the game fades it in: never heard
                    if o.Volume > 0 then was[2] = o.Volume o.Volume = 0 end
                end),
                o:GetPropertyChangedSignal("SoundId"):Connect(function() -- the same player goes on with something else
                    if not known.sounds[o.SoundId] and not Named(o) then Unmute(o) end
                end),
            }
        else
            off[o] = { "Enabled", o.Enabled }
            o.Enabled = false
            if o:IsA("ParticleEmitter") then o:Clear() end
        end
        cleared += 1
    end
    local function HidePart(p, kind)
        if hidden[p] then return end
        hidden[p] = { p.LocalTransparencyModifier, p.CanQuery, p.CanCollide, p.CanTouch, os.clock(), kind }
        p.LocalTransparencyModifier = 1
        for _, c in ipairs(p:GetChildren()) do -- splashes are pictures on a part
            if c:IsA("Decal") then
                c.LocalTransparencyModifier = 1
            elseif EFFECT[c.ClassName] or c:IsA("LayerCollector") then
                SwitchOff(c)
            end
        end
        p.CanCollide = false
        p.CanTouch = false
        p.CanQuery = false -- the shield's search around you doesn't even find it anymore
        cleared += 1
    end
    local function ShowPart(p, was)
        p.LocalTransparencyModifier, p.CanQuery, p.CanCollide, p.CanTouch = was[1], was[2], was[3], was[4]
        for _, c in ipairs(p:GetChildren()) do
            if c:IsA("Decal") then c.LocalTransparencyModifier = 0 end
        end
    end
    -- true = it was weather, and it's hidden now. fresh = added while you play, not part of the map
    local function Clear(o, fresh)
        if o:IsA("BasePart") then
            if not (fresh or not o.Anchored) or TooBig(o, fresh and not o.CanCollide and (raining or Cx.Flooding(o.Name))) then return false end
            local kind
            if not Named(o) then
                local flooding = Cx.Flooding(o.Name)
                if not (fresh and (raining or flooding)) then return false end
                kind = Kind(o)
                if kind.weather then
                    wet = os.clock()
                    if not (kind.home and kind.home.Parent) and kind.home ~= o.Parent then kind.home, kind.tried = o.Parent, nil end
                elseif not flooding or o.Anchored or o.AssemblyLinearVelocity.Y > -15 then
                    return false
                end
            end
            if IsThreat(o) or Someones(o) then return false end
            HidePart(o, kind)
            return true
        elseif EFFECT[o.ClassName] then
            if not Named(o) and not (o:IsA("ParticleEmitter") and Pours(o)) and not (o:IsA("Sound") and known.sounds[o.SoundId]) then return false end
            if Someones(o) then return false end
            SwitchOff(o)
            return true
        end
        return false
    end
    local watching = 0
    local function Watch(o) -- does it fall? is it gone soon?
        if watching >= 60 or TooBig(o, not o.CanCollide) then return end
        local k = Kind(o)
        if k.weather == false and os.clock() > k.again then k.weather, k.seen, k.fell, k.gone, k.stayed = nil, 0, 0, 0, 0 end
        if k.weather ~= nil then return end
        watching += 1
        k.seen += 1
        k.home = o.Parent
        if not k.note then
            local held = {}
            for _, c in ipairs(o:GetChildren()) do table.insert(held, c.ClassName) end
            k.note = { name = o.Name, home = o.Parent:GetFullName(), what = o.ClassName, size = tostring(o.Size), stuck = o.Anchored,
                solid = o.CanCollide, clear = math.floor(o.Transparency * 100) / 100, holds = table.concat(held, " "), speed = math.floor(o.AssemblyLinearVelocity.Y) }
        end
        local y = o.Position.Y
        task.spawn(function()
            for _, pause in ipairs({ 0.05, 0.1, 0.15 }) do
                task.wait(pause)
                if not o:IsDescendantOf(workspace) then break end
                if o.Position.Y < y - 1.5 or o.AssemblyLinearVelocity.Y < -15 then
                    k.fell += 1
                    if S.NoWeather then pcall(Clear, o, true) end
                    break
                end
            end
            local untilT = os.clock() + 1.7
            while o:IsDescendantOf(workspace) and os.clock() < untilT do task.wait(0.1) end
            if o:IsDescendantOf(workspace) then k.stayed += 1 else k.gone += 1 end
            watching -= 1
            Judge(k)
        end)
        Judge(k)
    end
    local function Check(o)
        if not o.Parent then return end
        if S.NoWeather and Clear(o, true) then return end
        if S.Shield and o:IsA("BasePart") then
            if IsThreat(o) then Ghost(o) elseif Cx.IsDamagePart(o) then Cx.NoTouch(o) end
        end
        if S.NoWeather and o:IsA("BasePart") and Cx.Flooding(o.Name) then Watch(o) end
    end

    Bind(workspace.DescendantAdded, Cx.Timed(function(o)
        if not (S.Shield or S.NoWeather) then return end
        local part = o:IsA("BasePart")
        if not part then
            if S.Shield and o:IsA("Explosion") then
                o.BlastPressure = 0
                o.DestroyJointRadiusPercent = 0
            end
            if not (S.NoWeather and EFFECT[o.ClassName]) then return end
        end
        if part then
            local name = o.Name
            total += 1
            local n = (flood[name] or 0) + 1
            flood[name] = n
            if n == 40 then often[name] = os.clock() + 20 end
        end
        burst += 1
        if burst <= 20 or (part and S.Shield and NameIsThreat(o)) then
            task.defer(function() pcall(Check, o) end)
        else
            tail += 1
            queue[tail] = o
        end
    end))
    Bind(game:GetService("SoundService").DescendantAdded, function(o)
        if S.NoWeather and o:IsA("Sound") then task.defer(function() pcall(Clear, o, true) end) end
    end)

    -- weather.json: the busiest second so far, so rain that isn't recognized can be looked up later
    local function Write()
        local list = {}
        for name, n in pairs(flood) do table.insert(list, { name = name, n = n }) end
        table.sort(list, function(x, y) return x.n > y.n end)
        for i = #list, 9, -1 do list[i] = nil end
        local seen = {}
        for _, k in pairs(kinds) do
            if k.note and #seen < 12 then
                table.insert(seen, { part = k.note, seen = k.seen, fell = k.fell, gone = k.gone, stayed = k.stayed, weather = k.weather, folder = k.why })
            end
        end
        wrote = os.clock()
        WriteJSON("weather.json", { at = os.date("%m-%d %H:%M:%S"), game = game.PlaceId, added = total, names = list,
            waiting = tail - head + 1, clear = S.NoWeather, hidden = cleared, kinds = seen, fps = marks, look = found, light = Cx.lightNote, sounds = Cx.soundNote })
    end
    Bind(RunService.Heartbeat, Cx.Timed(function()
        burst = 0
        frames += 1
        if head <= tail then
            local stop = os.clock() + 0.001
            while head <= tail do
                local o = queue[head]
                queue[head] = nil
                head += 1
                if o.Parent then pcall(Check, o) end -- many drops are gone again by now
                if os.clock() > stop then break end
            end
            if head > tail then head, tail = 1, 0 end
        end
        if os.clock() - second >= 1 then
            if total > 60 and (total > best * 1.3 or S.NoWeather and os.clock() - wrote > 10) then
                best = math.max(best, total)
                pcall(Write)
            end
            fps = math.floor(frames / (os.clock() - second) + 0.5)
            second, total, frames = os.clock(), 0, 0
            table.clear(flood)
        end
    end))

    local function Mark(what) -- the FPS two seconds after each step
        task.delay(2.2, function()
            table.insert(marks, what .. ": " .. fps .. " fps")
            if #marks > 12 then table.remove(marks, 1) end
            pcall(Write)
        end)
    end
    local function Pull(o)
        if pulled[o] or not o.Parent then return end
        pulled[o] = o.Parent
        o.Parent = nil -- the game can go on moving it, but nothing is drawn or worked out anymore
        cleared += 1
    end
    -- DROPS THAT ARE USED AGAIN AND AGAIN (Therapy): nothing is added, the same parts jump back up and fall
    -- again. So look at everything small that can't be bumped into, in groups that look the same: when many
    -- of a group race straight down, the whole group is rain.
    local drops, looking, looked, caught = {}, false, -100, false
    for id in pairs(known.drops) do drops[id] = true end
    local function FindDrops(my, raining)
        looking, looked = true, os.clock()
        local groups, emitters, beams = {}, {}, 0
        local stop = os.clock() + 0.003
        local function Breathe()
            if os.clock() > stop then
                task.wait()
                stop = os.clock() + 0.003
            end
        end
        Cx.Walk(workspace, function(o)
            if o:IsA("BasePart") then
                if o.Parent and o.Name ~= "CherryFx" and not hidden[o] and not TooBig(o, true) then
                    local home = o.Parent
                    local id = o.Name .. "|" .. o.ClassName .. "|" .. home.Name .. "|" .. (home.Parent and home.Parent.Name or "") .. (o.CanCollide and "|solid" or "")
                    local g = groups[id]
                    if not g then
                        g = { id = id, solid = o.CanCollide } -- solid ones are only written down, never taken out
                        groups[id] = g
                    end
                    table.insert(g, o)
                end
            elseif raining and o.ClassName == "ParticleEmitter" and o.Enabled then
                table.insert(emitters, o)
            elseif o.ClassName == "Beam" and o.Enabled then
                beams += 1
            end
        end)
        stop = os.clock() + 0.003
        table.clear(found)
        table.insert(found, (raining and "raining" or "dry") .. ", beams " .. beams)
        -- particles: only while it's surely raining, and only what pours down around you
        for _, e in ipairs(emitters) do
            pcall(function()
                local at = e.Parent:IsA("Attachment") and e.Parent.WorldCFrame or e.Parent.CFrame
                local away = at.Position - workspace.CurrentCamera.CFrame.Position
                local down = at:VectorToWorldSpace(Vector3.fromNormalId(e.EmissionDirection)).Y * e.Speed.Max
                    + e.Acceleration.Y * e.Lifetime.Max / 2
                local flat = Vector3.new(away.X, 0, away.Z).Magnitude
                if flat > 80 or e.Parent.Name == "CherryFx" then return end
                local rain = down < -12 and e.Rate >= 20 and not Someones(e)
                if #found < 24 then
                    table.insert(found, "emitter " .. e:GetFullName():sub(-70) .. " rate " .. math.floor(e.Rate) .. " down " .. math.floor(down)
                        .. " away " .. math.floor(flat) .. (rain and " RAIN" or ""))
                end
                if rain then SwitchOff(e) end
            end)
        end
        local list = {}
        for id, g in pairs(groups) do
            if drops[id] then
                caught = true
                for _, o in ipairs(g) do
                    if my() then return end
                    pcall(Pull, o)
                    Breathe()
                end
            elseif #g >= 8 then
                local sample = {}
                local step = math.max(1, math.floor(#g / 40))
                for i = 1, #g, step do
                    local o = g[i]
                    local model = o:FindFirstAncestorOfClass("Model")
                    if #sample < 40 and not (model and model:FindFirstChildOfClass("Humanoid")) and not Someones(o) then
                        table.insert(sample, { o = o, at = o.Position })
                    end
                end
                if #sample >= 6 then
                    g.sample, g.fell = sample, 0
                    table.insert(list, g)
                end
                Breathe()
            end
        end
        for _ = 1, 8 do
            local t0 = os.clock()
            task.wait(0.1)
            local took = os.clock() - t0
            if my() then looking = false return end
            for _, g in ipairs(list) do
                for _, s in ipairs(g.sample) do
                    if not s.fell then
                        local now = s.o.Position
                        local by = now - s.at
                        s.at = now
                        if by.Y < -15 * took and Vector3.new(by.X, 0, by.Z).Magnitude < -by.Y * 0.7 then
                            s.fell = true
                            g.fell += 1
                        end
                    end
                end
            end
        end
        local got = 0
        for _, g in ipairs(list) do
            if g.fell > 0 and #found < 40 then
                table.insert(found, "parts " .. g.id .. " x" .. #g .. ", looked at " .. #g.sample .. ", fell " .. g.fell
                    .. ", size " .. tostring(g[1].Size) .. ", in " .. (g[1].Parent and g[1].Parent:GetFullName():sub(-60) or "?"))
            end
            if not g.solid and g.fell >= 5 and g.fell >= #g.sample * 0.4 then
                drops[g.id], caught = true, true
                if raining then Learn("drops", g.id, true) end
                stop = os.clock() + 0.003
                for _, o in ipairs(g) do
                    if my() then looking = false return end
                    pcall(Pull, o)
                    got += 1
                    Breathe()
                end
            end
        end
        looking = false
        Mark(got > 0 and "took out " .. got .. " drops" or "looked, no drops")
    end
    -- a folder with nothing but splashes in it: taken out whole, so the hundreds a second never reach your screen
    local function PullHomes()
        for _, k in pairs(kinds) do
            local home = k.home
            if k.weather and home and not k.tried and home.Parent and home ~= workspace and not home:IsA("Camera") and not home:IsA("Terrain") then
                k.tried = true
                local all, other = home:GetChildren(), 0
                for _, o in ipairs(all) do
                    if not o:IsA("BasePart") or o.CanCollide then other += 1 end
                end
                -- never anything with a script, a body or a door in it
                local only = #all >= 3 and other <= #all * 0.1 and not home:FindFirstChildWhichIsA("LuaSourceContainer", true)
                    and not home:FindFirstChildWhichIsA("Humanoid", true) and not Someones(home)
                k.why = home.ClassName .. " with " .. #all .. ", other " .. other .. (only and ", taken out" or ", stays")
                if #all < 3 then k.tried = nil end -- between two showers: look again
                if only then
                    Pull(home)
                    Mark("took out " .. home.Name)
                    -- a game that looks the folder up by name every time would complain: then it goes right back
                    local conn
                    conn = Bind(game:GetService("LogService").MessageOut, function(text, kind)
                        if (kind == Enum.MessageType.MessageError or kind == Enum.MessageType.MessageWarning)
                            and pulled[home] and text:find(home.Name, 1, true) and not text:find("TokiMeki", 1, true) then
                            conn:Disconnect()
                            local where = pulled[home]
                            pulled[home] = nil
                            pcall(function() home.Parent = where end)
                            Mark("put back " .. home.Name)
                        end
                    end)
                end
            end
        end
    end

    -- THE LIGHT: rain makes a game dark too. The light from before the rain is remembered (light.json, per
    -- game) and kept while it rains. A game never seen dry gets plain daylight instead. The game's own
    -- values are followed all the time and put back when the rain is over.
    local Lighting = game:GetService("Lighting")
    local LIGHT = {
        Lighting = { "Brightness", "Ambient", "OutdoorAmbient", "ExposureCompensation", "ColorShift_Top", "ColorShift_Bottom",
            "EnvironmentDiffuseScale", "EnvironmentSpecularScale", "FogColor", "FogStart", "FogEnd" },
        Atmosphere = { "Density", "Offset", "Color", "Decay", "Glare", "Haze" },
        ColorCorrectionEffect = { "Brightness", "Contrast", "Saturation", "TintColor" },
        Clouds = { "Cover", "Density", "Color" },
        Sky = { "SkyboxFt", "SkyboxBk", "SkyboxLf", "SkyboxRt", "SkyboxUp", "SkyboxDn" },
    }
    local function Lift(c, least)
        local h, s, v = c:ToHSV()
        return v < least and Color3.fromHSV(h, s * 0.5, least) or c
    end
    local SUNNY = { -- only when it isn't known what this game looks like without rain
        Lighting = {
            Brightness = function(v) return math.max(v, 2) end, ExposureCompensation = function(v) return math.max(v, 0) end,
            Ambient = function(v) return Lift(v, 0.4) end, OutdoorAmbient = function(v) return Lift(v, 0.55) end,
            FogEnd = function(v) return math.max(v, 5000) end,
        },
        Atmosphere = { Density = function(v) return math.min(v, 0.3) end, Haze = function(v) return math.min(v, 1) end },
        ColorCorrectionEffect = {
            Brightness = function(v) return math.max(v, 0) end, Saturation = function(v) return math.max(v, 0) end,
            TintColor = function(v) return Lift(v, 1) end,
        },
        Clouds = { Cover = function(v) return math.min(v, 0.5) end, Color = function(v) return Lift(v, 1) end },
    }
    local NEUTRAL = { Brightness = 0, Contrast = 0, Saturation = 0, TintColor = Color3.new(1, 1, 1) }
    local held = {} -- [object] = { [property] = { was = the game's, put = ours, dry = from before the rain } }
    local dry, before, drySince, drySnap, drySaved = nil, {}, os.clock(), 0, false
    local lightNote = {}
    Cx.lightNote = lightNote
    local function Lights() -- { object, key }
        local list, n = { { Lighting, "Lighting" } }, {}
        for _, place in ipairs({ Lighting, workspace.CurrentCamera, workspace:FindFirstChildOfClass("Terrain") }) do
            for _, o in ipairs(place:GetChildren()) do
                if LIGHT[o.ClassName] and o.Name ~= "CherryFx" then
                    local key = o.ClassName .. "|" .. o.Name
                    n[key] = (n[key] or 0) + 1
                    table.insert(list, { o, n[key] > 1 and key .. "|" .. n[key] or key })
                end
            end
        end
        return list
    end
    local function Real(o, prop) -- the game's own value, also while SHADERS or this one changed it
        local now, slot, h = o[prop], Cx.OwnSlot(o, prop), held[o] and held[o][prop]
        if slot then return now == slot.last and slot.base or now end
        if h and now == h.put then return h.was end
        return now
    end
    local function Snap()
        local out = {}
        for _, l in ipairs(Lights()) do
            local t = {}
            if l[1].ClassName ~= "ColorCorrectionEffect" or l[1].Enabled then -- one that's off changes nothing: NEUTRAL
                for _, prop in ipairs(LIGHT[l[1].ClassName]) do t[prop] = Real(l[1], prop) end
            end
            out[l[2]] = t
        end
        return out
    end
    local function Glow(snap) -- how bright it is, roughly
        local l = snap.Lighting
        if not (l and l.Brightness and l.OutdoorAmbient) then return -1 end
        local _, _, v = l.OutdoorAmbient:ToHSV()
        return l.Brightness + v * 2 + (l.ExposureCompensation or 0)
    end
    local function Pack(snap, back) -- colors as three numbers, for the file
        local out = {}
        for key, t in pairs(snap) do
            out[key] = {}
            for prop, v in pairs(t) do
                if back then
                    out[key][prop] = type(v) == "table" and Color3.new(v[1], v[2], v[3]) or v
                else
                    out[key][prop] = typeof(v) == "Color3" and { v.R, v.G, v.B } or v
                end
            end
        end
        return out
    end
    local lights = ReadJSON("light.json", nil)
    if type(lights) ~= "table" then lights = {} end
    pcall(function()
        local mine = lights[tostring(game.PlaceId)]
        if mine then dry = Pack(mine, true) end
    end)
    local function DryOf(o, key, prop)
        if not dry then return nil end
        local t = dry[key]
        if not t and o.ClassName ~= "ColorCorrectionEffect" then -- the game swapped its sky or air for a rainy one
            for k, other in pairs(dry) do
                if k:match("^[^|]+") == o.ClassName then t = other break end
            end
        end
        if t and t[prop] ~= nil then return t[prop] end
        if o.ClassName == "ColorCorrectionEffect" then return NEUTRAL[prop] end -- it came with the rain
        return nil
    end
    -- never exactly the value itself: when the game goes back to it after the rain, that has to be noticed
    local function Nudge(v)
        if type(v) == "number" then
            local by = math.max(math.abs(v), 1) * 0.0002
            return v > 0.5 and v - by or v + by
        elseif typeof(v) == "Color3" then
            return Color3.new(v.R > 0.5 and v.R - 0.004 or v.R + 0.004, v.G, v.B)
        end
        return v
    end
    local function Fair(o, prop, h, v)
        local want = h.dry
        if want == nil then
            local make = SUNNY[o.ClassName] and SUNNY[o.ClassName][prop]
            want = make and make(v) or v
        end
        return want == v and v or Nudge(want)
    end
    local function Put(o, prop, h)
        if h.busy then return end
        h.busy = true
        pcall(function()
            local now, slot = o[prop], Cx.OwnSlot(o, prop)
            if slot then -- SHADERS work on this one: they start from the sunny value (FairLight)
                if not slot.busy and now ~= slot.last then
                    slot.base = now
                    o[prop] = slot.last
                end
            elseif now ~= h.put then
                h.was = now
                local want = Fair(o, prop, h, now)
                if want ~= now then o[prop] = want end
                h.put = o[prop]
            end
        end)
        h.busy = false
    end
    function Cx.FairLight(o, prop, v)
        local h = held[o] and held[o][prop]
        if h then return Fair(o, prop, h, v) end
        return v
    end
    function Cx.GameLight(o, prop, now)
        local h = held[o] and held[o][prop]
        if h and now == h.put then return h.was end
        return now
    end
    local function HoldLight()
        for _, l in ipairs(Lights()) do
            local o, key = l[1], l[2]
            if not held[o] then
                local slots = {}
                held[o] = slots
                for _, prop in ipairs(LIGHT[o.ClassName]) do
                    local want = DryOf(o, key, prop)
                    if want ~= nil or SUNNY[o.ClassName] and SUNNY[o.ClassName][prop] then
                        local h = { dry = want, same = dry ~= nil and dry[key] ~= nil }
                        slots[prop] = h
                        Put(o, prop, h)
                        h.conn = o:GetPropertyChangedSignal(prop):Connect(function() Put(o, prop, h) end)
                    end
                end
            end
        end
    end
    local function FreeLight(over) -- over: the rain has stopped
        local all = held
        held = {}
        for o, slots in pairs(all) do
            for prop, h in pairs(slots) do
                h.busy = true
                if h.conn then h.conn:Disconnect() end
                pcall(function()
                    -- a sky picture can't be nudged: after the rain it's simply the dry one
                    if over and h.same and type(h.dry) == "string" then h.was = h.dry end
                    local slot = Cx.OwnSlot(o, prop)
                    if slot then
                        if type(h.was) == "string" then slot.base = h.was end
                    elseif h.was ~= nil and o[prop] == h.put then
                        o[prop] = h.was
                    end
                end)
            end
        end
    end
    local function NoteLight() -- weather.json: what the rain changed in this game
        table.clear(lightNote)
        table.insert(lightNote, dry and "known" or "never seen dry")
        for _, l in ipairs(Lights()) do
            local t = dry and dry[l[2]]
            if not t then table.insert(lightNote, "new " .. l[2]) end
            for _, prop in ipairs(LIGHT[l[1].ClassName]) do
                local now, was = Real(l[1], prop), t and t[prop]
                if now ~= was and #lightNote < 40 then
                    table.insert(lightNote, l[2] .. "." .. prop .. " " .. tostring(was) .. " > " .. tostring(now))
                end
            end
        end
        table.insert(lightNote, "clock " .. math.floor(Lighting.ClockTime * 100) / 100)
    end
    local noted = false
    local function Light(raining, now)
        if raining then
            table.clear(before)
            drySince = now
            HoldLight()
            if not noted then
                noted = true
                task.delay(10, function() pcall(NoteLight) end)
            end
            return
        end
        if next(held) then FreeLight(true) end
        noted = false
        -- the light from 25 seconds ago is the dry one: many games get dark a little before the rain
        if now - drySince < 30 or now - drySnap < 5 then return end
        drySnap = now
        table.insert(before, Snap())
        if #before > 6 then table.remove(before, 1) end
        if #before < 6 then return end
        dry = before[1]
        if not drySaved then
            drySaved = true
            local id = tostring(game.PlaceId)
            local old = lights[id] and Pack(lights[id], true)
            if not old or Glow(dry) >= Glow(old) then
                lights[id] = Pack(dry)
                WriteJSON("light.json", lights)
            end
        end
    end

    -- THE START OF A SHOWER is noticed at once: a rainy sky comes into Lighting, the game writes something
    -- about rain, or known drops and splashes appear.
    local run, lastWet, rainAt, said = 0, -100, -100, -100
    local sharp = false -- the start itself was seen, not just "it's raining already"
    local skies = {} -- [rainy sky] = since when; one that came while you play counts as long as it's there
    local function RainySky(now)
        for _, o in ipairs(Lighting:GetChildren()) do
            if o.Name ~= "CherryFx" and TellsRain(o.Name) then
                skies[o] = skies[o] or now
                -- one that was there from the start may just belong to the map: it needs drops too
                if now - skies[o] < 60 or now - wet < 30 then return true end
            end
        end
        return false
    end

    -- THE SOUND: muted when it's called rain, when Roblox's own name of the sound says so, or when it's a
    -- long one that began together with the rain
    local heard, asked, guessed = {}, 0, {}
    local soundNote = {}
    Cx.soundNote = soundNote
    local function SoundSays(id)
        if heard[id] == nil then
            local n = tonumber(id:match("rbxassetid://(%d+)") or id:match("id=(%d+)"))
            if not n or asked >= 60 then return false end
            asked += 1
            heard[id] = false
            local ok, info = pcall(function() return game:GetService("MarketplaceService"):GetProductInfo(n) end)
            if ok and type(info) == "table" and type(info.Name) == "string" then
                heard[id] = TellsRain(info.Name)
                if #soundNote < 30 then table.insert(soundNote, id .. " = " .. info.Name) end
            end
        end
        return heard[id]
    end
    local function Listen()
        local my, began, sure = run, rainAt, sharp
        for _, name in ipairs({ "SoundService", "PlayerGui", "Lighting", "ReplicatedStorage", "ReplicatedFirst", "PlayerScripts", "Workspace" }) do
            local place = Player:FindFirstChild(name) or game:FindFirstChild(name)
            local ask = {}
            if place then
                Cx.Walk(place, function(o)
                    if my ~= run then return false end
                    if o.ClassName ~= "Sound" or off[o] or not o.IsPlaying or o:IsDescendantOf(GUI) then return end
                    if known.sounds[o.SoundId] or TellsRain(o.Name) or Named(o) then
                        if not Someones(o) then SwitchOff(o) end
                    elseif (o.Looped or o.TimeLength > 15) and not Someones(o) then
                        table.insert(ask, o)
                    end
                end)
            end
            for _, o in ipairs(ask) do
                local says = SoundSays(o.SoundId)
                if my ~= run then return end
                local age = os.clock() - began
                if says then
                    Learn("sounds", o.SoundId, true)
                    SwitchOff(o)
                elseif sure and age < 10 and o.TimeLength > 15 and o.IsPlaying and o.TimePosition < age + 1
                    and not o:FindFirstAncestorWhichIsA("BasePart") then
                    guessed[o] = true
                    SwitchOff(o)
                end
                if #soundNote < 30 then
                    table.insert(soundNote, math.floor(age) .. " s: " .. o:GetFullName():sub(-60) .. " " .. o.SoundId .. " at " .. math.floor(o.TimePosition)
                        .. " of " .. math.floor(o.TimeLength) .. " vol " .. math.floor(o.Volume * 100) / 100 .. (off[o] and " MUTED" or ""))
                end
            end
        end
    end

    local function Look()
        if looking then return end
        local my = run
        task.spawn(function()
            local ok, err = pcall(FindDrops, function() return my ~= run or not Alive end, raining)
            looking = false
            if not ok then warn("[TokiMeki] clear weather: " .. tostring(err)) end
        end)
    end
    local function Begin(now)
        lastWet = now
        if raining then return end
        raining, rainAt, caught = true, now, false
        table.clear(soundNote)
        pcall(Light, true, now)
        if looking then looked = -100 else Look() end
        local my = run
        for _, after in ipairs({ 0, 1.5, 5, 9, 25 }) do
            task.delay(after, function()
                if my == run and raining and rainAt == now then pcall(Listen) end
            end)
        end
    end
    Bind(Lighting.ChildAdded, function(o)
        if o.Name == "CherryFx" then return end
        if TellsRain(o.Name) then
            skies[o] = math.huge
            if S.NoWeather then
                sharp = sharp or not raining
                Begin(os.clock())
            end
        end
        if raining and S.NoWeather then pcall(HoldLight) end
    end)
    Bind(Lighting.ChildRemoved, function(o) skies[o] = nil end)
    Bind(game:GetService("LogService").MessageOut, function(text, kind)
        if not S.NoWeather or kind ~= Enum.MessageType.MessageOutput or #text > 60 or text:find("TokiMeki", 1, true) then return end
        if not TellsRain(text) or text:lower():find("stop") or text:lower():find("end") then return end
        said = os.clock()
        sharp = sharp or not raining
        Begin(said)
    end)

    function Cx.SetClearWeather(on)
        run += 1
        local my = run
        raining, sharp, lastWet, said = false, false, -100, -100
        if not on then
            pcall(FreeLight)
            table.clear(before)
            drySince = os.clock()
            for p, was in pairs(hidden) do pcall(ShowPart, p, was) end
            for o, was in pairs(off) do
                if mutes[o] then Unmute(o) else pcall(function() o[was[1]] = was[2] end) end
            end
            for o, home in pairs(pulled) do pcall(function() o.Parent = home end) end
            table.clear(hidden)
            table.clear(off)
            table.clear(pulled)
            table.clear(guessed)
            for _, k in pairs(kinds) do k.tried = nil end
            return
        end
        task.spawn(function()
            for _, place in ipairs({ workspace, game:GetService("SoundService") }) do
                Cx.Walk(place, function(o) -- what's there already
                    if my ~= run then return false end
                    if EFFECT[o.ClassName] or o:IsA("BasePart") then pcall(Clear, o, false) end
                end)
                if my ~= run then return end
            end
        end)
        task.spawn(function()
            Mark("before")
            looked = os.clock() - 58 -- the first look: at once when it rains, else in 2 seconds
            while Alive and my == run do -- the game turns its rain on again: off it goes
                local now = os.clock()
                local wetNow = now - wet < 4 or now - said < 8 or RainySky(now)
                for o in pairs(pulled) do -- splashes still come into the folder that was taken out
                    if not o:IsA("BasePart") and #o:GetChildren() > 0 then wetNow = true end
                end
                if wetNow then
                    Begin(now)
                elseif raining and now - lastWet >= 12 then
                    raining, sharp = false, false
                    for o in pairs(guessed) do -- goes on after the rain: it was just music
                        if o.IsPlaying then Unmute(o) end
                    end
                    table.clear(guessed)
                end
                pcall(Light, raining, now)
                -- not found yet: every 4 seconds in the first 20, then now and then
                if not looking and now - looked > (raining and (not caught and now - rainAt < 20 and 4 or 15) or 60) then
                    Look()
                elseif not looking then
                    pcall(PullHomes)
                end
                if raining and (sharp or caught) then
                    for id, k in pairs(kinds) do
                        if k.weather then Learn("kinds", id, true) end
                    end
                end
                for o in pairs(pulled) do -- the game put it back
                    if o.Parent then pulled[o] = o.Parent o.Parent = nil end
                end
                for p, was in pairs(hidden) do
                    if not p:IsDescendantOf(workspace) then
                        hidden[p] = nil
                        if was[1] ~= 1 then p.LocalTransparencyModifier = was[1] end -- some games use their drops again
                    elseif was[6] and now - was[5] > 6 then -- rain doesn't stay this long: it was something else
                        hidden[p] = nil
                        pcall(ShowPart, p, was)
                        was[6].stayed += 4
                        Judge(was[6])
                    end
                end
                for o, was in pairs(off) do
                    if not o:IsDescendantOf(game) then
                        if mutes[o] then Unmute(o) else off[o] = nil end
                    elseif was[1] == "Enabled" and o.Enabled then
                        was[2] = true
                        o.Enabled = false
                        if o:IsA("ParticleEmitter") then o:Clear() end
                    end
                end
                task.wait(0.5)
            end
        end)
    end
end)

-- before physics
Bind(RunService.Stepped, Cx.Timed(function()
    local char, root, hum = GetParts()
    if not char then return end

    local phasing = riding ~= nil or tick() < phaseUntil
    if phasing or S.Shield then
        local body = Cx.Body(char)
        if phasing then
            for _, d in ipairs(body.parts) do
                if d.CanCollide then d.CanCollide = false end
            end
        end
        if S.Shield and Cx.BodyChanged(body) then
            if not IsSitting(char, root, hum) then
                for _, d in ipairs(body.parts) do
                    if d.Anchored and d ~= fc.anchored then d.Anchored = false end
                end
            end
            for _, d in ipairs(body.others) do
                if MoverClasses[d.ClassName] then
                    if d.Parent and not d:GetAttribute("CherryOwn") then d:Destroy() end
                elseif d:IsA("Motor6D") then
                    if not d.Enabled then d.Enabled = true end
                else -- newer joints go back to how they were; a ragdoll's own extra ones go off
                    local was = Cx.jointWas[d]
                    if d:IsA("AnimationConstraint") then
                        if was and d.Enabled ~= was[1] then d.Enabled = was[1] end
                        if was and d.IsKinematic ~= was[2] then d.IsKinematic = was[2] end
                    elseif #JointSnap > 0 and d.Enabled ~= (was ~= nil and was[1]) then -- once your joints are remembered
                        d.Enabled = was ~= nil and was[1]
                    end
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
        -- what a part is gets looked up once and remembered for a second:
        -- "skip" = somebody's body or furniture, "calm" = only a threat once it moves
        if os.clock() >= (Cx.nearFresh or 0) then
            Cx.nearFresh, Cx.nearIs = os.clock() + 1, {}
        end
        local is, stop = Cx.nearIs, os.clock() + 0.0015
        for _, p in ipairs(workspace:GetPartBoundsInRadius(root.Position, 12, Cx.overlap)) do
            if os.clock() > stop then break end -- heavy rain: the rest is next, 30 ms later
            local what = is[p]
            if what ~= "skip" and not Ghosted[p] and not p.Anchored
                and (p.AssemblyLinearVelocity.Magnitude > 10 or (what ~= "calm" and IsThreat(p))) then
                local model = p:FindFirstAncestorOfClass("Model")
                local isBody = model and model:FindFirstChildOfClass("Humanoid")
                    and not p:FindFirstAncestorOfClass("Tool")
                -- not what you're sitting on, attached to or dragging: it would sink through the floor with you
                local base = p.AssemblyRootPart
                local yours = base ~= nil and (base == root.AssemblyRootPart
                    or (Cx.grabLoose ~= nil and Cx.grabLoose.Parent ~= nil and base == Cx.grabLoose.AssemblyRootPart))
                if isBody then
                    is[p] = "skip"
                elseif not yours then
                    Ghost(p)
                    if not Ghosted[p] then is[p] = "skip" end -- furniture
                end
            elseif what == nil and not Ghosted[p] and not p.Anchored then
                is[p] = "calm"
            end
        end
    end

    if S.AntiFling then Cx.PassThrough(root) end

    -- fly moves you faster than walking, so the speed clamp sits out while you fly
    if (S.Shield or S.AntiFling) and not riding and not Cx.flying and not fc.anchored
        and not IsSitting(char, root, hum) and not Cx.Carried(char, root) then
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
            Cx.prevRoot, Cx.prevCF = root, target
            if riding.mode ~= "stand" and not hum.Sit then hum.Sit = true end
        end
        Cx.tpFrom = nil
        return
    end

    if not fc.anchored and not Cx.flying then Cx.CheckHeld(char, root, hum) end
    local held = not fc.anchored and not Cx.flying and (IsSitting(char, root, hum) or Cx.Carried(char, root))
    if held or fc.anchored or Cx.flying then
        if held then
            Cx.SeatSpot(char, root, hum)
            if not Cx.taken then Cx.ownUntil = os.clock() + 2 end -- getting off at speed is your own doing
        end
        Cx.tpFrom = nil
        Cx.prevRoot, Cx.prevCF = root, root.CFrame
        return
    end
    Cx.CheckMoved(char, root, dt)

    local acted = Clamp(root, hum)
    Cx.prevRoot, Cx.prevCF = root, root.CFrame
    if not acted and hum.FloorMaterial ~= Enum.Material.Air and hum.FloorMaterial ~= Enum.Material.Water
        and hum:GetState() ~= Enum.HumanoidStateType.Swimming then
        lastSafeCFrame = root.CFrame
    end

    Cx.WatchPose(char, root, hum)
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
        if slowTimer > 0.05 then -- one of these four each time, so they never land on the same frame
            slowTimer = 0
            Cx.slowTurn = (Cx.slowTurn or 0) % 4 + 1
            if Cx.slowTurn == 1 then
                BreakForeignJoints(true)
            elseif Cx.slowTurn == 2 then
                RestoreSizes()
            elseif Cx.slowTurn == 3 then
                if not mirror then RestoreLook() end
            elseif not resetting then
                RepairJoints(char)
            end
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
    pcall(Cx.SetWalk, nil)
    pcall(Cx.SetJump, nil)
    Cx.walk, Cx.jump = nil, nil
    Cx.SetVoidSafe(false)
    Cx.ApplyGod(nil)
    if Cx.RemoveTpTool then pcall(Cx.RemoveTpTool) end
    if Cx.Untame then pcall(Cx.Untame) end
    if Cx.ResetAnims then pcall(Cx.ResetAnims) end
    if Cx.RemovePlatform then pcall(Cx.RemovePlatform) end
    if Cx.ShowWalk then pcall(Cx.ShowWalk, false) end
    if S.Shaders then pcall(env.CherryLoader_Shaders, false) end
    env.CherryLoader_Shaders = nil
    StopEmote()
    StopMirror()
    pcall(Cx.UndressCopy)
    if copiedTemplate then copiedTemplate:Destroy() end
    if cacheDirty then WriteJSON("animcache.json", AnimCache) end
    for _, c in ipairs(Connections) do pcall(function() c:Disconnect() end) end
    for _, c in ipairs(CharConnections) do pcall(function() c:Disconnect() end) end
    for _, bodies in ipairs({ Cx.bodies, Cx.foes }) do
        for _, e in pairs(bodies) do pcall(Cx.DropBody, e) end
        table.clear(bodies)
    end
    table.clear(Connections)
    table.clear(CharConnections)
    for k in pairs(S) do S[k] = false end
    pcall(Cx.SetClearWeather, false)
    RestoreCollisions()
    RestoreMyTouch()
    RestoreThreats()
    local _, _, hum = GetParts()
    if hum then ApplyFallStates(hum, false) end
    if GUI then GUI:Destroy() end
    env.CherryLoader_Cleanup = nil
    env.CherryLoader_SelectTab = nil
    env.TokiMeki_Busy = nil -- closed: Run may open it again right away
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
    local vp = Cx.Screen()
    local k = math.clamp(math.min(vp.Y / 720, vp.X / 1280), 0.28, 3) -- the emblem and the name always fit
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
    SetWindowVisible(true)
    Cx.SlideIn()
end

-- opening from the minimized icon: a small pop
function Cx.PopWindow(at)
    Refit()
    if at then
        -- center the window on the icon, then keep it on the screen
        local vp = Cx.Screen()
        Holder.Position = UDim2.new(0.5, at.X - vp.X / 2, 0.5, at.Y - vp.Y / 2)
        ClampToScreen()
    end
    Cx.SlideIn()
end

Cx.RestoreSettings()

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

Cx.loaded = true
env.TokiMeki_Busy = os.clock() + 3 -- a few late clicks don't start it over
print("TokiMeki Loader v" .. Cx.version .. " (build " .. Cx.build .. ") loaded")

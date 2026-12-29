--[[
============================================================
  DROPZONE BATTLE ROYALE — HUB cho Delta Executor
  (ESP người + khung xương + ESP đồ vật + Aimbot + Magic Bullet)

  Cách dùng:
    1. Mở Delta -> attach vào Roblox
    2. Dán toàn bộ script này vào ô executor -> Execute
    3. Bấm nút tròn "DZ" (hoặc phím RightShift) để ẩn/hiện menu
    4. Bật/tắt từng chức năng trong menu

  Lưu ý: Magic Bullet hoạt động bằng cách sửa tham số RemoteEvent
  khi bắn (FireServer). Nếu game dùng hoàn toàn server-side hit
  detection thì có thể không ăn — khi đó bật "Triggerbot" + Aimbot.
============================================================
]]

if getgenv and getgenv().DZ_HUB_UNLOAD then
    pcall(getgenv().DZ_HUB_UNLOAD)
end

local Players           = game:GetService("Players")
local RunService        = game:GetService("RunService")
local UserInputService  = game:GetService("UserInputService")
local Workspace         = workspace
local LP                = Players.LocalPlayer

local GEN = 1
if getgenv then
    GEN = (tonumber(getgenv().DZ_HUB_GEN) or 0) + 1
    getgenv().DZ_HUB_GEN = GEN
end

local function getCamera()
    return Workspace.CurrentCamera
end

-- ============================================================
--  CẤU HÌNH (chỉnh ở đây nếu muốn)
-- ============================================================
local Config = {
    -- ESP người
    ESP               = true,
    ESPBox            = true,
    ESPName           = true,
    ESPHealth         = true,
    ESPDistance       = true,
    ESPSkeleton       = true,
    ESPTracer         = false,
    ESPMaxDistance    = 400,
    ESPMaxCount       = 24,
    ESPTeamCheck      = true,

    -- ESP đồ vật
    ItemESP           = true,
    ItemMaxDistance   = 300,

    -- Aimbot
    Aimbot            = true,
    AimOnHoldKey      = false,          -- true = chỉ ngắm khi giữ phím bên dưới
    AimHoldKey        = Enum.KeyCode.E,
    AimTeamCheck      = true,
    AimPart           = "Head",          -- "Head" hoặc "HumanoidRootPart"
    AimFOV            = 260,             -- bán kính vòng FOV (pixel) - màn điện thoại rộng nên để lớn
    AimSmooth         = 55,              -- 1..100, càng cao càng nhanh/khoá
    AimPredict        = 5,               -- dự đoán vị trí (đơn vị 0.01 giây, 5 = 0.05s)
    AimVisibleOnly    = false,           -- chỉ ngắm khi nhìn thấy (không bị tường che)
    AimFOVCircle      = true,
    Triggerbot        = false,           -- tự bắn khi mục tiêu vào FOV

    -- Magic Bullet
    MagicBullet       = true,
    MagicMulti        = false,           -- bắn tất cả mục tiêu trong 1 phát (dễ bị anti-cheat kick)
    MagicMaxTargets   = 3,
    MagicLoose        = false,           -- true = thử sửa MỌI remote ngay sau khi bấm bắn (rủi ro hơn)
    MagicAutoLearn    = false,           -- tự học remote lạ khi bắn (chỉ sửa sau khi remote lặp lại)
    MagicSpy          = false,           -- ghi lại tên remote + tham số mỗi lần bắn (để xem game dùng remote gì)
    MagicTeamCheck    = true,            -- bỏ qua đồng đội
    MagicFOV          = 220,             -- bán kính pixel quanh tâm ngắm để ưu tiên mục tiêu
    MagicPredict      = 3,               -- dự đoán vị trí mục tiêu (đơn vị 0.01 giây)
    MagicFallbackNear = true,            -- không có ai trong FOV thì lấy địch gần nhất
    MagicRequireShot  = true,            -- chỉ sửa remote khi vừa bấm bắn (giảm rủi ro anti-cheat)

    -- Tiện ích
    SpeedHack         = false,
    SpeedValue        = 40,
    JumpHack          = false,
    JumpValue         = 70,
    AntiAFK           = true,
}

-- Từ khoá tên vật phẩm (không phân biệt hoa thường)
Config.ItemKeywords = {
    "item", "loot", "weapon", "gun", "rifle", "pistol", "shotgun", "sniper", "smg",
    "ammo", "medkit", "med", "bandage", "syringe", "health", "armor", "helmet",
    "vest", "backpack", "crate", "box", "airdrop", "supply", "drop", "chest",
    "kit", "scope", "grenade", "bomb", "potion", "coin", "upgrade", "pickup",
    "cartridge", "bullet", "shield", "bag",
    "súng", "đạn", "vật phẩm", "hộp", "thuốc", "giáp", "mũ", "băng", "y tế",
}

-- Từ khoá tên Remote để Magic Bullet sửa tham số
local MAGIC_REMOTE_KEYWORDS = {
    "shoot", "fire", "bullet", "shot", "attack", "hit", "damage", "ray", "projectile",
    "gun", "weapon", "tracer", "arrow", "stab", "slash", "punch", "melee", "swing",
    "kill", "hurt", "pvp", "blast", "explode",
}

-- ============================================================
--  HỆ THỐNG VẼ (ưu tiên Drawing của executor, fallback GUI)
-- ============================================================
local FallbackGui
local usingDrawing = (type(Drawing) == "table" and type(Drawing.new) == "function")

if not usingDrawing then
    pcall(function()
        FallbackGui = Instance.new("ScreenGui")
        FallbackGui.Name = "DZ_FallbackDraw"
        FallbackGui.IgnoreGuiInset = true
        FallbackGui.ResetOnSpawn = false
        FallbackGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
        local parent = (gethui and gethui()) or game:GetService("CoreGui")
        FallbackGui.Parent = parent
    end)
end

local function newObj(kind)
    if usingDrawing then
        if kind == "Square" then
            local ok, o = pcall(Drawing.new, "Square")
            if ok then return o end
            return Drawing.new("Rectangle")
        end
        return Drawing.new(kind)
    end

    local gui, stroke
    if kind == "Text" then
        gui = Instance.new("TextLabel")
        gui.BackgroundTransparency = 1
        gui.Font = Enum.Font.GothamBold
        gui.TextSize = 13
        gui.TextXAlignment = Enum.TextXAlignment.Center
        gui.TextYAlignment = Enum.TextYAlignment.Center
        gui.Size = UDim2.fromOffset(320, 20)
        gui.TextColor3 = Color3.new(1, 1, 1)
        gui.Text = ""
    elseif kind == "Square" then
        gui = Instance.new("Frame")
        gui.BorderSizePixel = 0
        gui.BackgroundColor3 = Color3.new(1, 1, 1)
        stroke = Instance.new("UIStroke")
        stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
        stroke.Parent = gui
    elseif kind == "Circle" then
        gui = Instance.new("Frame")
        gui.BorderSizePixel = 0
        gui.BackgroundTransparency = 1
        local c = Instance.new("UICorner")
        c.CornerRadius = UDim.new(1, 0)
        c.Parent = gui
        stroke = Instance.new("UIStroke")
        stroke.Parent = gui
    else -- Line
        gui = Instance.new("Frame")
        gui.BorderSizePixel = 0
        gui.BackgroundColor3 = Color3.new(1, 1, 1)
        gui.Size = UDim2.fromOffset(1, 1)
    end
    gui.Visible = false
    gui.Parent = FallbackGui

    local data = {
        Visible = false,
        Color = Color3.new(1, 1, 1),
        Transparency = 0,
        Thickness = 1,
        Filled = false,
        From = Vector2.new(0, 0),
        To = Vector2.new(0, 0),
        Position = Vector2.new(0, 0),
        Size = (kind == "Text") and 13 or Vector2.new(10, 10),
        Text = "",
        Center = false,
        Radius = 10,
    }

    local function apply()
        if not gui then return end
        gui.Visible = data.Visible and true or false
        if kind == "Line" then
            local from, to = data.From, data.To
            local dx, dy = to.X - from.X, to.Y - from.Y
            local len = math.sqrt(dx * dx + dy * dy)
            local th = math.max(data.Thickness or 1, 1)
            gui.BackgroundColor3 = data.Color
            gui.BackgroundTransparency = data.Transparency
            gui.Size = UDim2.fromOffset(math.max(len, 1), th)
            gui.Position = UDim2.fromOffset((from.X + to.X) / 2 - math.max(len, 1) / 2, (from.Y + to.Y) / 2 - th / 2)
            gui.Rotation = math.deg(math.atan2(dy, dx))
        elseif kind == "Text" then
            local p = data.Position
            gui.Text = data.Text
            gui.TextColor3 = data.Color
            gui.TextTransparency = data.Transparency
            gui.TextSize = data.Size
            local w, h = 320, 20
            gui.Size = UDim2.fromOffset(w, h)
            if data.Center then
                gui.Position = UDim2.fromOffset(p.X - w / 2, p.Y - h / 2)
            else
                gui.Position = UDim2.fromOffset(p.X, p.Y - h / 2)
            end
            if stroke then
                stroke.Enabled = true
                stroke.Color = Color3.new(0, 0, 0)
                stroke.Thickness = 1
            end
        elseif kind == "Square" then
            local p, s = data.Position, data.Size
            gui.Position = UDim2.fromOffset(p.X, p.Y)
            gui.Size = UDim2.fromOffset(s.X, s.Y)
            gui.BackgroundColor3 = data.Color
            if data.Filled then
                gui.BackgroundTransparency = data.Transparency
                if stroke then stroke.Enabled = false end
            else
                gui.BackgroundTransparency = 1
                if stroke then
                    stroke.Enabled = true
                    stroke.Color = data.Color
                    stroke.Thickness = data.Thickness
                    stroke.Transparency = data.Transparency
                end
            end
        elseif kind == "Circle" then
            local p, r = data.Position, data.Radius
            gui.Position = UDim2.fromOffset(p.X - r, p.Y - r)
            gui.Size = UDim2.fromOffset(r * 2, r * 2)
            gui.BackgroundColor3 = data.Color
            gui.BackgroundTransparency = data.Filled and data.Transparency or 1
            if stroke then
                stroke.Enabled = not data.Filled
                stroke.Color = data.Color
                stroke.Thickness = data.Thickness
                stroke.Transparency = data.Transparency
            end
        end
    end

    local proxy = {}
    setmetatable(proxy, {
        __index = function(_, k)
            return data[k]
        end,
        __newindex = function(_, k, v)
            data[k] = v
            apply()
        end,
    })
    return proxy
end

local function setLine(obj, from, to, color, thickness, transparency, visible)
    obj.From = from
    obj.To = to
    obj.Color = color
    obj.Thickness = thickness or 1
    obj.Transparency = transparency or 0
    obj.Visible = visible ~= false
end

local function hideObj(o)
    o.Visible = false
end

-- ============================================================
--  DỮ LIỆU ESP NGƯỜI
-- ============================================================
local COL_WHITE = Color3.fromRGB(255, 255, 255)
local COL_SKEL  = Color3.fromRGB(255, 255, 255)
local COL_TRACER = Color3.fromRGB(255, 255, 255)
local COL_ITEM  = Color3.fromRGB(255, 220, 60)

local function healthColor(f)
    f = math.clamp(f, 0, 1)
    -- 0 = đỏ, 0.5 = vàng, 1 = xanh
    local h = f * 0.33
    local r, g, b = Color3.fromHSV(h, 0.9, 1):ToHSV()
    local c = Color3.fromHSV(h, 0.85, 1)
    return c
end

local espStore = setmetatable({}, { __mode = "k" })

local function getEspEntry(plr)
    local e = espStore[plr]
    if e then return e end
    e = { box = {}, skel = {} }

    -- nền box mờ để chữ/khung nổi trên nền tuyết trắng
    e.bg = newObj("Square")
    pcall(function() e.bg.Filled = true end)
    e.bg.Color = COL_WHITE
    e.bg.Transparency = 0.85
    e.bg.Visible = false

    for i = 1, 4 do
        local l = newObj("Line")
        l.Color = COL_WHITE
        l.Thickness = 1.6
        l.Transparency = 0
        l.Visible = false
        e.box[i] = l
    end
    -- bóng đổ (viền tối phía ngoài) để box nổi rõ trên nền tuyết trắng
    e.shadow = {}
    for i = 1, 4 do
        local l = newObj("Line")
        l.Color = Color3.new(0, 0, 0)
        l.Thickness = 3
        l.Transparency = 0.55
        l.Visible = false
        e.shadow[i] = l
    end
    -- 8 vạch góc nhấn (2 vạch mỗi góc) cho box trông gọn và sắc
    e.tick = {}
    for i = 1, 8 do
        local l = newObj("Line")
        l.Color = COL_WHITE
        l.Thickness = 2.4
        l.Transparency = 0
        l.Visible = false
        e.tick[i] = l
    end
    for i = 1, 20 do
        local l = newObj("Line")
        l.Color = COL_SKEL
        l.Thickness = 1
        l.Transparency = 0.15
        l.Visible = false
        e.skel[i] = l
    end
    e.nameText = newObj("Text")
    pcall(function()
        e.nameText.Center = true
        e.nameText.Size = 13
        e.nameText.Outline = true
        e.nameText.OutlineColor = Color3.new(0, 0, 0)
    end)
    e.nameText.Visible = false

    e.distText = newObj("Text")
    pcall(function()
        e.distText.Center = true
        e.distText.Size = 12
        e.distText.Outline = true
        e.distText.OutlineColor = Color3.new(0, 0, 0)
    end)
    e.distText.Visible = false

    e.healthBg = newObj("Square")
    pcall(function() e.healthBg.Filled = true end)
    e.healthBg.Color = Color3.new(0, 0, 0)
    e.healthBg.Transparency = 0.35
    e.healthBg.Visible = false

    e.healthBar = newObj("Square")
    pcall(function() e.healthBar.Filled = true end)
    e.healthBar.Color = Color3.new(0, 1, 0)
    e.healthBar.Visible = false

    e.healthBorder = newObj("Square")
    pcall(function() e.healthBorder.Filled = false end)
    e.healthBorder.Color = Color3.new(0, 0, 0)
    e.healthBorder.Thickness = 1
    e.healthBorder.Transparency = 0.15
    e.healthBorder.Visible = false

    e.tracer = newObj("Line")
    e.tracer.Color = COL_TRACER
    e.tracer.Thickness = 1
    e.tracer.Transparency = 0.2
    e.tracer.Visible = false

    espStore[plr] = e
    return e
end

local function hideEspEntry(e)
    for i = 1, 4 do
        if e.box[i] then e.box[i].Visible = false end
        if e.shadow and e.shadow[i] then e.shadow[i].Visible = false end
    end
    if e.tick then
        for i = 1, 8 do
            if e.tick[i] then e.tick[i].Visible = false end
        end
    end
    if e.healthBorder then e.healthBorder.Visible = false end
    for i = 1, 20 do
        if e.skel[i] then e.skel[i].Visible = false end
    end
    if e.bg then e.bg.Visible = false end
    if e.nameText then e.nameText.Visible = false end
    if e.distText then e.distText.Visible = false end
    if e.healthBg then e.healthBg.Visible = false end
    if e.healthBar then e.healthBar.Visible = false end
    if e.tracer then e.tracer.Visible = false end
end

local R15_BONES = {
    { "Head", "UpperTorso" },
    { "UpperTorso", "LowerTorso" },
    { "LowerTorso", "LeftUpperLeg" },
    { "LeftUpperLeg", "LeftLowerLeg" },
    { "LeftLowerLeg", "LeftFoot" },
    { "LowerTorso", "RightUpperLeg" },
    { "RightUpperLeg", "RightLowerLeg" },
    { "RightLowerLeg", "RightFoot" },
    { "UpperTorso", "LeftUpperArm" },
    { "LeftUpperArm", "LeftLowerArm" },
    { "LeftLowerArm", "LeftHand" },
    { "UpperTorso", "RightUpperArm" },
    { "RightUpperArm", "RightLowerArm" },
    { "RightLowerArm", "RightHand" },
}
local R6_BONES = {
    { "Head", "Torso" },
    { "Torso", "Left Arm" },
    { "Torso", "Right Arm" },
    { "Torso", "Left Leg" },
    { "Torso", "Right Leg" },
}

local function isSameTeam(plr)
    local myTeam = LP.Team
    return myTeam ~= nil and plr.Team == myTeam
end

local espCandidates = {}

-- Tên các bộ phận cơ thể (R6 + R15) — dùng để tính khung bao chính xác,
-- tránh vẽ cả ba lô / súng / tóc làm box phình sai.
local BODY_PART_NAMES = {
    Head = true, Torso = true, UpperTorso = true, LowerTorso = true,
    LeftUpperLeg = true, LeftLowerLeg = true, LeftFoot = true,
    RightUpperLeg = true, RightLowerLeg = true, RightFoot = true,
    LeftUpperArm = true, LeftLowerArm = true, LeftHand = true,
    RightUpperArm = true, RightLowerArm = true, RightHand = true,
    ["Left Arm"] = true, ["Right Arm"] = true,
    ["Left Leg"] = true, ["Right Leg"] = true,
}

local bodyPartCache = setmetatable({}, { __mode = "k" })

local function getBodyParts(char)
    local cached = bodyPartCache[char]
    if cached then return cached end
    local parts = {}
    local ok, desc = pcall(function() return char:GetDescendants() end)
    if ok and desc then
        for i = 1, #desc do
            local o = desc[i]
            if o:IsA("BasePart") and BODY_PART_NAMES[o.Name] then
                parts[#parts + 1] = o
            end
        end
    end
    if #parts == 0 then
        -- rig lạ (custom character): lấy tất cả BasePart trừ HumanoidRootPart
        local ok2, kids = pcall(function() return char:GetChildren() end)
        if ok2 and kids then
            for i = 1, #kids do
                local o = kids[i]
                if o:IsA("BasePart") and o.Name ~= "HumanoidRootPart" then
                    parts[#parts + 1] = o
                end
            end
        end
    end
    bodyPartCache[char] = parts
    return parts
end

-- Tính khung bao (AABB thế giới) của nhân vật rồi chiếu 8 góc lên màn hình.
-- Trả về: x1, y1, x2, y2, khoảng cách — nil nếu có góc nằm sau camera.
local function computeScreenBox(cam, char, camPos)
    local parts = getBodyParts(char)
    if #parts == 0 then return nil end

    local mnX, mnY, mnZ = math.huge, math.huge, math.huge
    local mxX, mxY, mxZ = -math.huge, -math.huge, -math.huge
    local used = 0

    for i = 1, #parts do
        local p = parts[i]
        local cf = p.CFrame
        local size = p.Size
        local hx, hy, hz = size.X * 0.5, size.Y * 0.5, size.Z * 0.5
        local px, py, pz, r00, r01, r02, r10, r11, r12, r20, r21, r22 = cf:GetComponents()
        local ex = math.abs(r00) * hx + math.abs(r01) * hy + math.abs(r02) * hz
        local ey = math.abs(r10) * hx + math.abs(r11) * hy + math.abs(r12) * hz
        local ez = math.abs(r20) * hx + math.abs(r21) * hy + math.abs(r22) * hz
        if px - ex < mnX then mnX = px - ex end
        if py - ey < mnY then mnY = py - ey end
        if pz - ez < mnZ then mnZ = pz - ez end
        if px + ex > mxX then mxX = px + ex end
        if py + ey > mxY then mxY = py + ey end
        if pz + ez > mxZ then mxZ = pz + ez end
        used = used + 1
    end

    if used == 0 then return nil end

    local minSX, minSY = math.huge, math.huge
    local maxSX, maxSY = -math.huge, -math.huge

    for ix = 0, 1 do
        local wx = (ix == 0) and mnX or mxX
        for iy = 0, 1 do
            local wy = (iy == 0) and mnY or mxY
            for iz = 0, 1 do
                local wz = (iz == 0) and mnZ or mxZ
                local sp, on = cam:WorldToViewportPoint(Vector3.new(wx, wy, wz))
                if not on or sp.Z <= 0 then
                    -- có góc nằm sau camera -> bỏ qua, để hàm gọi fallback
                    return nil
                end
                if sp.X < minSX then minSX = sp.X end
                if sp.X > maxSX then maxSX = sp.X end
                if sp.Y < minSY then minSY = sp.Y end
                if sp.Y > maxSY then maxSY = sp.Y end
            end
        end
    end

    local center = Vector3.new((mnX + mxX) * 0.5, (mnY + mxY) * 0.5, (mnZ + mxZ) * 0.5)
    local dist = (center - camPos).Magnitude
    return minSX, minSY, maxSX, maxSY, dist
end

local function renderPlayerESP()
    local cam = getCamera()
    if not cam then return end
    local vp = cam.ViewportSize
    local cx = vp.X / 2
    local camPos = cam.CFrame.Position

    local list = espCandidates
    for i = #list, 1, -1 do list[i] = nil end

    if Config.ESP then
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= LP and not (Config.ESPTeamCheck and isSameTeam(plr)) then
                local char = plr.Character
                local hum = char and char:FindFirstChildOfClass("Humanoid")
                local head = char and char:FindFirstChild("Head")
                local root = char and (char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso"))
                if char and hum and hum.Health > 0 and head and root then
                    local dist = (camPos - head.Position).Magnitude
                    if dist <= Config.ESPMaxDistance then
                        local x1, y1, x2, y2, boxDist = computeScreenBox(cam, char, camPos)
                        if x1 then
                            dist = boxDist or dist
                            if dist <= Config.ESPMaxDistance then
                                local yt, yb = y1, y2
                                if yb < yt then yt, yb = yb, yt end
                                local xm = (x1 + x2) * 0.5
                                local bw = x2 - x1
                                if yb > -40 and yt < vp.Y + 40 and x2 > -60 and x1 < vp.X + 60 and bw >= 0 then
                                    list[#list + 1] = {
                                        plr = plr, char = char, hum = hum,
                                        dist = dist, x = xm, yt = yt, yb = yb, bw = bw,
                                    }
                                end
                            end
                        else
                            -- fallback kiểu cũ khi nhân vật bị cắt bởi camera
                            local topV, topOn = cam:WorldToViewportPoint(head.Position + Vector3.new(0, 0.8, 0))
                            local footOff = (hum.RigType == Enum.HumanoidRigType.R6) and 2.2 or 3.0
                            local botV, botOn = cam:WorldToViewportPoint(root.Position - Vector3.new(0, footOff, 0))
                            if topOn and botOn and topV.Z > 0 and botV.Z > 0 then
                                local yt, yb = topV.Y, botV.Y
                                if yb < yt then yt, yb = yb, yt end
                                local xm = (topV.X + botV.X) * 0.5
                                if yb > -40 and yt < vp.Y + 40 and xm > -60 and xm < vp.X + 60 then
                                    list[#list + 1] = {
                                        plr = plr, char = char, hum = hum,
                                        dist = dist, x = xm, yt = yt, yb = yb, bw = math.max(yb - yt, 10) * 0.55,
                                    }
                                end
                            end
                        end
                    end
                end
            end
        end
        table.sort(list, function(a, b) return a.dist < b.dist end)
    end

    local maxShow = math.clamp(Config.ESPMaxCount or 24, 1, 64)
    local count = math.min(#list, maxShow)

    local shown = {}
    for i = 1, count do shown[list[i].plr] = true end
    for _, plr in ipairs(Players:GetPlayers()) do
        if not shown[plr] then
            local e = espStore[plr]
            if e then hideEspEntry(e) end
        end
    end

    -- chống chữ đè lên nhau khi nhiều mục tiêu trùng hướng nhìn
    local labelRects = {}
    local function reserveLabel(x, y, w, h)
        for i = 1, #labelRects do
            local r = labelRects[i]
            if math.abs(x - r.x) < (w + r.w) * 0.5 and math.abs(y - r.y) < (h + r.h) * 0.5 then
                return false
            end
        end
        labelRects[#labelRects + 1] = { x = x, y = y, w = w, h = h }
        return true
    end

    for i = 1, count do
        local c = list[i]
        local e = getEspEntry(c.plr)
        local yt = c.yt
        local h = math.clamp(c.yb - c.yt, 12, 1400)
        local yb = yt + h
        -- bề ngang lấy theo khung bao thật, kẹp min/max để khỏi mỏng/dẹt
        local w = math.clamp(c.bw or (h * 0.5), 8, 900)
        local x1 = c.x
        local bx = x1 - w / 2

        local frac = math.clamp(c.hum.Health / math.max(c.hum.MaxHealth, 1), 0, 1)
        local col = healthColor(frac)

        if Config.ESPBox then
            local lw = 1.8
            -- viền tối lệch ra ngoài 1px cho dễ nhìn
            setLine(e.shadow[1], Vector2.new(bx - 1, yt - 1), Vector2.new(bx + w + 1, yt - 1), Color3.new(0, 0, 0), 3, 0.55)
            setLine(e.shadow[2], Vector2.new(bx - 1, yb + 1), Vector2.new(bx + w + 1, yb + 1), Color3.new(0, 0, 0), 3, 0.55)
            setLine(e.shadow[3], Vector2.new(bx - 1, yt - 1), Vector2.new(bx - 1, yb + 1), Color3.new(0, 0, 0), 3, 0.55)
            setLine(e.shadow[4], Vector2.new(bx + w + 1, yt - 1), Vector2.new(bx + w + 1, yb + 1), Color3.new(0, 0, 0), 3, 0.55)

            setLine(e.box[1], Vector2.new(bx, yt), Vector2.new(bx + w, yt), col, lw, 0.1)
            setLine(e.box[2], Vector2.new(bx, yb), Vector2.new(bx + w, yb), col, lw, 0.1)
            setLine(e.box[3], Vector2.new(bx, yt), Vector2.new(bx, yb), col, lw, 0.1)
            setLine(e.box[4], Vector2.new(bx + w, yt), Vector2.new(bx + w, yb), col, lw, 0.1)

            -- 4 vạch góc nhấn
            local tl = math.clamp(math.min(w, h) * 0.22, 4, 20)
            local tk = e.tick
            setLine(tk[1], Vector2.new(bx, yt), Vector2.new(bx + tl, yt), col, 2.6, 0)
            setLine(tk[2], Vector2.new(bx, yt), Vector2.new(bx, yt + tl), col, 2.6, 0)
            setLine(tk[3], Vector2.new(bx + w, yt), Vector2.new(bx + w - tl, yt), col, 2.6, 0)
            setLine(tk[4], Vector2.new(bx + w, yt), Vector2.new(bx + w, yt + tl), col, 2.6, 0)
            setLine(tk[5], Vector2.new(bx, yb), Vector2.new(bx + tl, yb), col, 2.6, 0)
            setLine(tk[6], Vector2.new(bx, yb), Vector2.new(bx, yb - tl), col, 2.6, 0)
            setLine(tk[7], Vector2.new(bx + w, yb), Vector2.new(bx + w - tl, yb), col, 2.6, 0)
            setLine(tk[8], Vector2.new(bx + w, yb), Vector2.new(bx + w, yb - tl), col, 2.6, 0)
        else
            for k = 1, 4 do
                e.box[k].Visible = false
                e.shadow[k].Visible = false
            end
            for k = 1, 8 do e.tick[k].Visible = false end
        end

        -- thanh máu
        if Config.ESPHealth then
            local hbW = math.clamp(w * 0.035, 3, 5)
            local hbX = bx - hbW - 3
            if hbX < 2 then hbX = bx + w + 3 end
            e.healthBg.Position = Vector2.new(hbX, yt)
            e.healthBg.Size = Vector2.new(hbW, h)
            e.healthBg.Color = Color3.new(0, 0, 0)
            e.healthBg.Transparency = 0.35
            e.healthBg.Visible = true
            local bh = math.max(h * frac, 1)
            e.healthBar.Position = Vector2.new(hbX, yb - bh)
            e.healthBar.Size = Vector2.new(hbW, bh)
            e.healthBar.Color = col
            e.healthBar.Transparency = 0
            e.healthBar.Visible = true
            e.healthBorder.Position = Vector2.new(hbX, yt)
            e.healthBorder.Size = Vector2.new(hbW, h)
            e.healthBorder.Color = Color3.new(0, 0, 0)
            e.healthBorder.Thickness = 1
            e.healthBorder.Transparency = 0.1
            e.healthBorder.Visible = true
        else
            e.healthBg.Visible = false
            e.healthBar.Visible = false
            e.healthBorder.Visible = false
        end

        local textSize = (h >= 80 and 15) or (h >= 34 and 13) or 11

        -- tên
        if Config.ESPName then
            local nm = c.plr.DisplayName
            if nm == nil or nm == "" then nm = c.plr.Name end
            local tw = math.min(#nm * textSize * 0.6, 260)
            local ny = yt - textSize - 4
            if reserveLabel(x1, ny, tw, textSize + 4) then
                e.nameText.Text = nm
                e.nameText.Size = textSize
                e.nameText.Position = Vector2.new(x1, ny)
                e.nameText.Color = COL_WHITE
                e.nameText.Visible = true
            else
                e.nameText.Visible = false
            end
        else
            e.nameText.Visible = false
        end

        -- khoảng cách
        if Config.ESPDistance then
            local dy = yb + textSize - 2
            if reserveLabel(x1, dy, 64, 14) then
                e.distText.Text = string.format("%dm", math.floor(c.dist + 0.5))
                e.distText.Size = (h >= 34) and 12 or 11
                e.distText.Position = Vector2.new(x1, dy)
                e.distText.Color = Color3.fromRGB(235, 235, 235)
                e.distText.Visible = true
            else
                e.distText.Visible = false
            end
        else
            e.distText.Visible = false
        end

        -- tracer
        if Config.ESPTracer then
            e.tracer.From = Vector2.new(cx, vp.Y)
            e.tracer.To = Vector2.new(x1, yb)
            e.tracer.Color = col
            e.tracer.Visible = true
        else
            e.tracer.Visible = false
        end

        -- khung xương: chỉ vẽ khi box đủ lớn (xa quá thì thành đám nhiễu)
        if Config.ESPSkeleton and h >= 28 then
            local bones = (c.hum.RigType == Enum.HumanoidRigType.R6) and R6_BONES or R15_BONES
            local idx = 0
            for _, pair in ipairs(bones) do
                local pa = c.char:FindFirstChild(pair[1])
                local pb = c.char:FindFirstChild(pair[2])
                if pa and pb and pa:IsA("BasePart") and pb:IsA("BasePart") then
                    local va, onA = cam:WorldToViewportPoint(pa.Position)
                    local vb, onB = cam:WorldToViewportPoint(pb.Position)
                    if onA and onB and va.Z > 0 and vb.Z > 0 then
                        idx = idx + 1
                        if idx <= 20 then
                            setLine(e.skel[idx], Vector2.new(va.X, va.Y), Vector2.new(vb.X, vb.Y), COL_SKEL, 1.2, 0.1)
                        end
                    end
                end
            end
            for k = idx + 1, 20 do
                e.skel[k].Visible = false
            end
        else
            for k = 1, 20 do e.skel[k].Visible = false end
        end
    end
end

-- ============================================================
--  ESP ĐỒ VẬT
-- ============================================================
local itemScan = {}
local itemPool = {}

local function getItemSlot(i)
    local s = itemPool[i]
    if s then return s end
    s = {}
    s.marker = newObj("Square")
    pcall(function() s.marker.Filled = false end)
    s.marker.Thickness = 1.3
    s.marker.Transparency = 0
    s.marker.Visible = false
    s.label = newObj("Text")
    pcall(function()
        s.label.Center = true
        s.label.Size = 12
        s.label.Outline = true
        s.label.OutlineColor = Color3.new(0, 0, 0)
    end)
    s.label.Visible = false
    itemPool[i] = s
    return s
end

local function hideItemSlot(s)
    s.marker.Visible = false
    s.label.Visible = false
end

local function isInCharacter(obj)
    local anc = obj
    while anc and anc ~= Workspace do
        local hum = anc:FindFirstChildOfClass("Humanoid")
        if hum then return true end
        anc = anc.Parent
    end
    return false
end

local function scanItemsNow()
    local list = {}
    local matched = {}
    local ok, desc = pcall(function() return Workspace:GetDescendants() end)
    if not ok or not desc then return list end

    local keywords = Config.ItemKeywords
    local count = 0

    for i = 1, #desc do
        if i > 25000 then break end
        local obj = desc[i]
        local cls = obj.ClassName
        if cls == "Model" or cls == "Part" or cls == "MeshPart" or cls == "UnionOperation" or cls == "Tool" or cls == "Accessory" then
            -- bỏ qua nếu đã có cha/ông nội từng match
            local skip = false
            local anc = obj.Parent
            while anc and anc ~= Workspace do
                if matched[anc] then skip = true break end
                anc = anc.Parent
            end
            if not skip then
                local low = string.lower(obj.Name)
                local hit = (cls == "Tool")
                if not hit then
                    for k = 1, #keywords do
                        if string.find(low, keywords[k], 1, true) then
                            hit = true
                            break
                        end
                    end
                end
                if hit and isInCharacter(obj) then hit = false end
                if hit then
                    local part
                    if obj:IsA("BasePart") then
                        part = obj
                    else
                        part = obj.PrimaryPart or obj:FindFirstChildWhichIsA("BasePart", true)
                    end
                    if part and part.Parent then
                        matched[obj] = true
                        count = count + 1
                        if count <= 200 then
                            table.insert(list, { part = part, name = obj.Name })
                        end
                    end
                end
            end
        end
    end
    return list
end

local function itemScanLoop()
    while true do
        if Config.ItemESP then
            local ok, res = pcall(scanItemsNow)
            if ok then itemScan = res end
        else
            itemScan = {}
        end
        task.wait(1.5)
    end
end

local function renderItemESP()
    local cam = getCamera()
    if not cam then return end
    if not Config.ItemESP then
        for i = 1, #itemPool do hideItemSlot(itemPool[i]) end
        return
    end

    local camPos = cam.CFrame.Position
    local visible = {}
    for _, it in ipairs(itemScan) do
        local part = it.part
        if part and part.Parent then
            local d = (camPos - part.Position).Magnitude
            if d <= Config.ItemMaxDistance then
                table.insert(visible, { it = it, d = d })
            end
        end
    end
    table.sort(visible, function(a, b) return a.d < b.d end)

    local maxShow = 40
    for i = 1, maxShow do
        local v = visible[i]
        local slot = getItemSlot(i)
        if v then
            local pos, on = cam:WorldToViewportPoint(v.it.part.Position)
            if on and pos.Z > 0 then
                slot.marker.Position = Vector2.new(pos.X - 5, pos.Y - 5)
                slot.marker.Size = Vector2.new(10, 10)
                slot.marker.Color = COL_ITEM
                slot.marker.Visible = true
                slot.label.Text = string.format("%s [%dm]", v.it.name, math.floor(v.d))
                slot.label.Position = Vector2.new(pos.X, pos.Y - 16)
                slot.label.Color = COL_ITEM
                slot.label.Visible = true
            else
                hideItemSlot(slot)
            end
        else
            hideItemSlot(slot)
        end
    end
    for i = maxShow + 1, #itemPool do
        hideItemSlot(itemPool[i])
    end
end

-- ============================================================
--  AIMBOT
-- ============================================================
local aimFovCircle = newObj("Circle")
pcall(function()
    aimFovCircle.Color = Color3.fromRGB(90, 170, 255)
    aimFovCircle.Thickness = 1.5
    aimFovCircle.Transparency = 0.25
    aimFovCircle.Filled = false
end)
aimFovCircle.Radius = Config.AimFOV
aimFovCircle.Position = Vector2.new(0, 0)
aimFovCircle.Visible = false

-- Vòng FOV của Magic Bullet (vùng tâm ngắm ưu tiên chọn mục tiêu)
local magicFovCircle = newObj("Circle")
pcall(function()
    magicFovCircle.Color = Color3.fromRGB(255, 150, 60)
    magicFovCircle.Thickness = 1.5
    magicFovCircle.Transparency = 0.3
    magicFovCircle.Filled = false
end)
magicFovCircle.Radius = Config.MagicFOV
magicFovCircle.Position = Vector2.new(0, 0)
magicFovCircle.Visible = false

local function renderMagicFov()
    local cam = getCamera()
    if not cam then return end
    local vp = cam.ViewportSize
    magicFovCircle.Position = Vector2.new(vp.X / 2, vp.Y / 2)
    magicFovCircle.Radius = Config.MagicFOV
    magicFovCircle.Visible = Config.MagicBullet
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude

local function getAimTarget(cam)
    local camPos = cam.CFrame.Position
    local vp = cam.ViewportSize
    local center = Vector2.new(vp.X / 2, vp.Y / 2)
    local fov = Config.AimFOV

    local best, bestScore = nil, math.huge

    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LP then
            local skipTeam = Config.AimTeamCheck and isSameTeam(plr)
            if not skipTeam then
                local char = plr.Character
                local hum = char and char:FindFirstChildOfClass("Humanoid")
                if char and hum and hum.Health > 0 then
                    local part = char:FindFirstChild(Config.AimPart) or char:FindFirstChild("Head") or char:FindFirstChild("HumanoidRootPart")
                    if part and part:IsA("BasePart") then
                        local pos = part.Position
                        if Config.AimPredict > 0 then
                            pos = pos + part.AssemblyLinearVelocity * (Config.AimPredict / 100)
                        end
                        local sp, on = cam:WorldToViewportPoint(pos)
                        if on and sp.Z > 0 then
                            local d = (Vector2.new(sp.X, sp.Y) - center).Magnitude
                            if d <= fov and d < bestScore then
                                local visibleOk = true
                                if Config.AimVisibleOnly then
                                    local dir = pos - camPos
                                    rayParams.FilterDescendantsInstances = { LP.Character }
                                    local res = Workspace:Raycast(camPos, dir, rayParams)
                                    if res and res.Instance and not res.Instance:IsDescendantOf(char) then
                                        visibleOk = false
                                    end
                                end
                                if visibleOk then
                                    best = { plr = plr, char = char, part = part, pos = pos, screen = Vector2.new(sp.X, sp.Y) }
                                    bestScore = d
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    return best, center
end

local lastTrigger = 0
local aimDirBlend = nil        -- hướng ngắm đang làm mượt (Vector3 unit)

local function aimbotStep(dt)
    local cam = getCamera()
    if not cam then return end

    local vp = cam.ViewportSize
    aimFovCircle.Position = Vector2.new(vp.X / 2, vp.Y / 2)
    aimFovCircle.Radius = Config.AimFOV
    aimFovCircle.Visible = Config.Aimbot and Config.AimFOVCircle
    aimFovCircle.Color = Color3.fromRGB(90, 170, 255)

    if not Config.Aimbot then
        aimDirBlend = nil
        return
    end

    local holdOk = true
    if Config.AimOnHoldKey then
        holdOk = UserInputService:IsKeyDown(Config.AimHoldKey)
    end

    local target = holdOk and getAimTarget(cam) or nil
    if not target then
        aimDirBlend = nil
        return
    end

    local camPos = cam.CFrame.Position
    local wantDir = target.pos - camPos
    if wantDir.Magnitude < 0.5 then return end
    wantDir = wantDir.Unit

    -- Làm mượt theo hướng, KHÔNG dùng cam.CFrame mỗi frame vì camera mặc định
    -- của Roblox ghi đè lại CFrame liên tục -> lerp sẽ không bao giờ bám tới đích.
    local cur = aimDirBlend or cam.CFrame.LookVector
    local alpha = math.clamp(Config.AimSmooth / 100, 0.05, 1)
    alpha = 1 - (1 - alpha) ^ (math.clamp(dt * 60, 0.2, 3))

    local dir = cur:Lerp(wantDir, alpha)
    if dir.Magnitude < 0.001 then dir = wantDir else dir = dir.Unit end
    aimDirBlend = dir

    -- CFrame.lookAt từ vị trí camera hiện tại -> bám đúng đầu mục tiêu
    cam.CFrame = CFrame.lookAt(camPos, camPos + dir)

    if Config.Triggerbot then
        local now = os.clock()
        if now - lastTrigger > 0.09 then
            lastTrigger = now
            if type(mouse1click) == "function" then
                pcall(mouse1click)
            elseif type(mousemoveabs) == "function" then
                pcall(function()
                    local mt = (type(mousemoverel) == "function") and mousemoverel or nil
                end)
            end
        end
    end
end

-- ============================================================
--  MAGIC BULLET (hook __namecall)
-- ============================================================
local lastShotTime = -1e9
local SHOT_WINDOW = 1.2

local function localHasTool()
    local char = LP.Character
    if not char then return false end
    local ok, tool = pcall(function() return char:FindFirstChildOfClass("Tool") end)
    return ok and tool ~= nil
end

local function markShot()
    lastShotTime = os.clock()
end

-- Bộ lọc chạm vào GUI của chính hub (bấm menu không bị tính là bắn)
local ownGuiFrames = {}
local touchHeld = 0

local function isOverOwnGui(pos)
    if not pos then return false end
    for i = 1, #ownGuiFrames do
        local f = ownGuiFrames[i]
        if f and f.Visible then
            local ap, as = f.AbsolutePosition, f.AbsoluteSize
            if pos.X >= ap.X and pos.X <= ap.X + as.X and pos.Y >= ap.Y and pos.Y <= ap.Y + as.Y then
                return true
            end
        end
    end
    return false
end

-- KHÔNG lọc tham số "processed": trên mobile nút bắn là GUI nên processed = true.
-- Nhưng chỉ tính là bắn khi đang cầm vũ khí (Tool), tránh chạm UI / dù / nút đáp
-- bị tính nhầm thành "vừa bắn" -> auto-learn sửa remote bừa -> anti-cheat kick.
UserInputService.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.Touch then
        if isOverOwnGui(input.Position) then return end
        touchHeld = touchHeld + 1
        if localHasTool() then markShot() end
        return
    end
    if not localHasTool() then return end
    if input.UserInputType == Enum.UserInputType.MouseButton1 then
        markShot()
    end
end)

UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.Touch then
        touchHeld = math.max(touchHeld - 1, 0)
    end
end)

-- Giữ nút bắn (chuột trái / chạm màn hình) -> liên tục cập nhật thời điểm bắn
local function updateShotHold()
    if not localHasTool() then return end
    local holding = touchHeld > 0
    if not holding then
        local ok, down = pcall(function()
            return UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1)
        end)
        if ok and down then
            local okm, mp = pcall(function() return UserInputService:GetMouseLocation() end)
            if not (okm and mp and isOverOwnGui(mp)) then
                holding = true
            end
        end
    end
    if holding then markShot() end
end

-- Trong __namecall hook TUYỆT ĐỐI không được gọi method của Instance
-- (obj:IsA, obj:GetChildren, ...) trước khi gọi oldNamecall: namecall method hiện tại
-- sẽ bị đổi sang method vừa gọi -> lỗi "argument #1 expects a string, but table was passed".
-- Vì vậy mọi dữ liệu cho Magic Bullet được dựng sẵn ở RenderStepped, hook chỉ tra bảng.

local magicTargets = {}
local magicOwner = setmetatable({}, { __mode = "k" })
local magicPlayerMap = setmetatable({}, { __mode = "k" })
local magicNameSet = {}
-- tập instance của chính người chơi (LP / nhân vật / bộ phận cơ thể) để auto-learn
-- không sửa nhầm remote di chuyển / vị trí của bản thân
local magicLocalSet = setmetatable({}, { __mode = "k" })

local magicStats = {
    patched = 0,
    learned = 0,
    lastRemote = "-",
    hookOK = false,
}

local spyLog = {}
local spyDirty = false

local function spyAdd(line)
    table.insert(spyLog, 1, line)
    if #spyLog > 14 then table.remove(spyLog) end
    spyDirty = true
end

local function readClassName(obj)
    return obj.ClassName
end

local function safeClassName(obj)
    local ok, cls = pcall(readClassName, obj)
    return ok and cls or nil
end

local function readName(obj)
    return obj.Name
end

local function safeName(obj)
    local ok, nm = pcall(readName, obj)
    return ok and nm or nil
end

local function nameMatchesMagic(name)
    local low = string.lower(name)
    for i = 1, #MAGIC_REMOTE_KEYWORDS do
        if string.find(low, MAGIC_REMOTE_KEYWORDS[i], 1, true) then
            return true
        end
    end
    return false
end

-- Remote nào chắc chắn không liên quan tới bắn (để khỏi patch nhầm khi tự học)
local MAGIC_SKIP_KEYWORDS = {
    "ping", "heartbeat", "pong", "time", "clock",
    "move", "walk", "sprint", "jump", "crouch", "prone", "slide", "fall", "land",
    "spawn", "respawn", "ragdoll", "teleport", "glide", "parachute", "chute",
    "position", "pos", "cframe", "velocity", "vel", "orientation", "rotation",
    "camera", "zoom", "emote", "chat", "typing", "whisper",
    "inventory", "equip", "unequip", "pickup", "loot", "shop", "buy", "sell",
    "claim", "reward", "quest", "daily", "login", "join", "leave", "ready",
    "spectate", "report", "admin", "anticheat", "verify",
    "setting", "settings", "menu", "open", "close", "toggle", "dance",
}

local function nameSkippedForMagic(name)
    local low = string.lower(name)
    for i = 1, #MAGIC_SKIP_KEYWORDS do
        if string.find(low, MAGIC_SKIP_KEYWORDS[i], 1, true) then
            return true
        end
    end
    return false
end

-- Mục tiêu ưu tiên cho Magic: gần TÂM NGẮM nhất trong FOV (không phải gần camera nhất)
local magicBest = nil
local magicCamPos = Vector3.new(0, 0, 0)
local magicSnapAt = 0
local MAGIC_SNAP_INTERVAL = 0.2

local function rebuildMagicMembership()
    local owner = setmetatable({}, { __mode = "k" })
    local playerMap = setmetatable({}, { __mode = "k" })
    local nameSet = {}
    local list = {}

    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LP then
            local char = plr.Character
            local hum = char and char:FindFirstChildOfClass("Humanoid")
            if char and hum and hum.Health > 0 then
                local head = char:FindFirstChild("Head")
                local hrp = char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso")
                if head or hrp then
                    owner[char] = char
                    owner[hum] = char
                    playerMap[plr] = true
                    if plr.Name and plr.Name ~= "" then nameSet[plr.Name] = true end
                    if plr.DisplayName and plr.DisplayName ~= "" then nameSet[plr.DisplayName] = true end
                    if char.Name and char.Name ~= "" then nameSet[char.Name] = true end
                    local parts = {}
                    local okc, kids = pcall(function() return char:GetChildren() end)
                    if okc and kids then
                        for i = 1, #kids do
                            local k = kids[i]
                            owner[k] = char
                            if k.Name then parts[k.Name] = k end
                        end
                    end
                    if not (Config.MagicTeamCheck and isSameTeam(plr)) then
                        table.insert(list, {
                            plr = plr,
                            pname = plr.Name,
                            char = char,
                            hum = hum,
                            head = head,
                            hrp = hrp,
                            parts = parts,
                            pos = (head or hrp).Position,
                            sd = 1e9,
                            dist = 1e9,
                        })
                    end
                end
            end
        end
    end

    magicTargets = list
    magicOwner = owner
    magicPlayerMap = playerMap
    magicNameSet = nameSet

    local localSet = setmetatable({}, { __mode = "k" })
    localSet[LP] = true
    local myChar = LP.Character
    if myChar then
        localSet[myChar] = true
        local okc, kids = pcall(function() return myChar:GetChildren() end)
        if okc and kids then
            for i = 1, #kids do
                local k = kids[i]
                local okIs, isBody = pcall(function()
                    return k:IsA("BasePart") or k:IsA("Humanoid")
                end)
                if okIs and isBody then localSet[k] = true end
            end
        end
    end
    magicLocalSet = localSet
end

-- Chọn mục tiêu: ưu tiên địch gần tâm ngắm nhất nằm trong bán kính MagicFOV,
-- không có ai trong FOV thì (nếu bật) lấy địch gần nhất. Cập nhật mỗi frame.
local function updateMagicSnap()
    local cam = Workspace.CurrentCamera

    if not Config.MagicBullet then
        magicTargets = {}
        magicBest = nil
        magicOwner = setmetatable({}, { __mode = "k" })
        magicPlayerMap = setmetatable({}, { __mode = "k" })
        magicNameSet = {}
        magicLocalSet = setmetatable({}, { __mode = "k" })
        magicCamPos = cam and cam.CFrame.Position or magicCamPos
        return
    end

    local now = os.clock()
    if now - magicSnapAt >= MAGIC_SNAP_INTERVAL then
        magicSnapAt = now
        rebuildMagicMembership()
    end

    local camPos = cam and cam.CFrame.Position or Vector3.new(0, 0, 0)
    magicCamPos = camPos
    local vp = cam and cam.ViewportSize or Vector2.new(0, 0)
    local cx, cy = vp.X / 2, vp.Y / 2
    local fov = Config.MagicFOV
    local predict = (Config.MagicPredict or 0) / 100

    local targets = magicTargets
    local best, bestScore = nil, math.huge
    local nearest, nearestDist = nil, math.huge

    for i = 1, #targets do
        local t = targets[i]
        local base = t.head or t.hrp
        if base and t.hum and t.hum.Health > 0 then
            local p = base.Position
            if predict > 0 then
                p = p + base.AssemblyLinearVelocity * predict
            end
            t.pos = p
            local d = (p - camPos).Magnitude
            t.dist = d
            if d < nearestDist then
                nearestDist = d
                nearest = t
            end
            local sd = 1e9
            if cam then
                local sp, on = cam:WorldToViewportPoint(p)
                if on and sp.Z > 0 then
                    sd = math.sqrt((sp.X - cx) ^ 2 + (sp.Y - cy) ^ 2)
                end
            end
            t.sd = sd
            if sd <= fov and sd < bestScore then
                bestScore = sd
                best = t
            end
        else
            t.sd = 1e9
        end
    end

    if best then
        magicBest = best
    elseif Config.MagicFallbackNear and nearest then
        magicBest = nearest
    else
        magicBest = nil
    end

    -- sắp xếp theo độ gần tâm ngắm (dùng cho MagicMulti)
    table.sort(targets, function(a, b) return a.sd < b.sd end)
end

local function vecIsDir(v)
    local m = v.Magnitude
    return m > 0.05 and m < 3
end

local function dirFromCamTo(pos)
    local d = pos - magicCamPos
    if d.Magnitude < 0.01 then
        return Vector3.new(0, 0, -1)
    end
    return d.Unit
end

local function pointCFrameAt(cf, pos)
    local d = pos - cf.Position
    if d.Magnitude < 0.05 then
        return cf
    end
    local ok, res = pcall(CFrame.lookAt, cf.Position, pos)
    if ok then return res end
    return cf
end

local function patchArgValue(v, tgt, depth, origin)
    depth = depth or 0
    local t = typeof(v)
    if t == "Instance" then
        if magicPlayerMap[v] then
            return tgt.plr or v
        end
        local owner = magicOwner[v]
        if owner then
            if owner == tgt.char then
                return v
            end
            if v == owner then
                return tgt.char
            end
            if safeClassName(v) == "Humanoid" then
                return tgt.hum or v
            end
            local nm = safeName(v)
            local same = nm and tgt.parts and tgt.parts[nm]
            if same then return same end
            return tgt.head or tgt.hrp or v
        end
        return v
    elseif t == "string" then
        if magicNameSet[v] then
            return tgt.pname or v
        end
        return v
    elseif t == "Vector3" then
        if vecIsDir(v) then
            local base = origin or magicCamPos
            local d = tgt.pos - base
            if d.Magnitude > 0.01 then
                return d.Unit * math.max(v.Magnitude, 1)
            end
            return dirFromCamTo(tgt.pos) * math.max(v.Magnitude, 1)
        end
        return tgt.pos
    elseif t == "CFrame" then
        return pointCFrameAt(v, tgt.pos)
    elseif t == "table" and depth < 4 then
        local copy = {}
        for k, val in pairs(v) do
            copy[k] = patchArgValue(val, tgt, depth + 1, origin)
        end
        return copy
    end
    return v
end

local function patchArgs(args, n, tgt)
    local out = table.pack(table.unpack(args, 1, n))
    local camPos = magicCamPos

    -- Tìm "điểm gốc bắn" (vị trí súng / camera) trong các Vector3 toạ độ
    local origin = camPos
    local originIdx = nil
    for i = 1, n do
        local v = out[i]
        if typeof(v) == "Vector3" and not vecIsDir(v) then
            if (v - camPos).Magnitude < 25 then
                origin = v
                originIdx = i
                break
            end
        end
    end

    local dirToTarget = tgt.pos - origin
    if dirToTarget.Magnitude > 0.01 then
        dirToTarget = dirToTarget.Unit
    else
        dirToTarget = dirFromCamTo(tgt.pos)
    end

    for i = 1, n do
        if i ~= originIdx then
            local v = out[i]
            local tv = typeof(v)
            if tv == "Vector3" then
                if vecIsDir(v) then
                    out[i] = dirToTarget * math.max(v.Magnitude, 1)
                else
                    out[i] = tgt.pos
                end
            elseif tv == "CFrame" or tv == "Instance" or tv == "string" or tv == "table" then
                out[i] = patchArgValue(v, tgt, 0, origin)
            end
        end
    end

    return out
end

local function hasMagicRelevantArg(args, n)
    for i = 1, n do
        local t = typeof(args[i])
        if t == "Vector3" or t == "CFrame" or t == "Instance" or t == "table" then
            return true
        end
    end
    return false
end

local function argSummary(args, n)
    local parts = {}
    for i = 1, math.min(n, 8) do
        local v = args[i]
        local t = typeof(v)
        if t == "string" then
            local s = v
            if #s > 16 then s = string.sub(s, 1, 16) .. "~" end
            parts[#parts + 1] = '"' .. s .. '"'
        elseif t == "number" or t == "boolean" then
            parts[#parts + 1] = tostring(v)
        elseif t == "Vector3" then
            parts[#parts + 1] = string.format("V3(%.0f,%.0f,%.0f)", v.X, v.Y, v.Z)
        elseif t == "CFrame" then
            local p = v.Position
            parts[#parts + 1] = string.format("CF(%.0f,%.0f,%.0f)", p.X, p.Y, p.Z)
        elseif t == "Instance" then
            parts[#parts + 1] = "Inst(" .. tostring(safeName(v)) .. ")"
        elseif t == "table" then
            local cnt = 0
            for _ in pairs(v) do cnt = cnt + 1 end
            parts[#parts + 1] = "tbl[" .. tostring(cnt) .. "]"
        else
            parts[#parts + 1] = t
        end
    end
    return table.concat(parts, ", ")
end

local magicHandling = false
local hasSetNamecallMethod = (type(setnamecallmethod) == "function")
local learnedRemotes = setmetatable({}, { __mode = "k" })
local namecallOriginal = nil

local function callOriginal(original, method, remote, ...)
    if hasSetNamecallMethod then
        pcall(setnamecallmethod, method)
    end
    return original(remote, ...)
end

-- chỉ so sánh bằng, KHÔNG gọi method Instance nào trong hook
local function argsTouchLocal(args, n, depth)
    depth = depth or 0
    for i = 1, n do
        local v = args[i]
        local t = typeof(v)
        if t == "Instance" then
            if magicLocalSet[v] then
                return true
            end
        elseif t == "table" and depth < 2 then
            if argsTouchLocal(v, #v, depth + 1) then
                return true
            end
        end
    end
    return false
end

local function handleMagic(remote, method, original, ...)
    local args = table.pack(...)
    local n = args.n or select("#", ...)
    if n == 0 then
        return callOriginal(original, method, remote, ...)
    end
    if not hasMagicRelevantArg(args, n) then
        return callOriginal(original, method, remote, ...)
    end

    local t = magicBest or magicTargets[1]
    if not t then
        return callOriginal(original, method, remote, ...)
    end

    if not Config.MagicMulti then
        local patched = patchArgs(args, n, t)
        return callOriginal(original, method, remote, table.unpack(patched, 1, n))
    end

    local targets = magicTargets
    local maxT = math.clamp(Config.MagicMaxTargets, 1, #targets)
    local firstResult
    for i = 1, maxT do
        local tg = targets[i]
        local patched = patchArgs(args, n, tg)
        if i == 1 then
            local ok, res = pcall(callOriginal, original, method, remote, table.unpack(patched, 1, n))
            firstResult = ok and res or nil
        else
            -- các phát phụ gửi rải ra từng đợt (0.06s), không dồn cùng 1 frame -> đỡ bị anti-cheat
            task.delay(0.06 * (i - 1), function()
                if not Config.MagicBullet or not Config.MagicMulti then return end
                pcall(function()
                    local cc = namecallOriginal or original
                    callOriginal(cc, method, remote, table.unpack(patched, 1, n))
                end)
            end)
        end
    end
    return firstResult
end

local hookOK = false
if type(hookmetamethod) == "function" and type(getnamecallmethod) == "function" then
    local okHook = pcall(function()
        local oldNamecall
        oldNamecall = hookmetamethod(game, "__namecall", function(self, ...)
            if getgenv and getgenv().DZ_HUB_GEN ~= GEN then
                return oldNamecall(self, ...)
            end
            local method = getnamecallmethod()
            if method == "FireServer" or method == "InvokeServer" then
                local cls = safeClassName(self)
                if cls == "RemoteEvent" or cls == "UnreliableRemoteEvent" or cls == "RemoteFunction" then
                    local nm = safeName(self)
                    if nm then
                        local recentShot = (os.clock() - lastShotTime) < SHOT_WINDOW

                        if Config.MagicSpy and recentShot then
                            local a0 = table.pack(...)
                            spyAdd(string.format("%s %s(%s)",
                                nm, method, argSummary(a0, a0.n or 0)))
                        end

                        local skipped = nameSkippedForMagic(nm)
                        local isMagic = false
                        if Config.MagicBullet then
                            if nameMatchesMagic(nm) then
                                -- remote tên bắn rõ ràng: chỉ sửa khi vừa bấm bắn
                                -- (tắt "Chỉ sửa khi vừa bắn" thì sửa mọi lúc như bản cũ)
                                isMagic = recentShot or not Config.MagicRequireShot
                            elseif not skipped and recentShot then
                                local lc = learnedRemotes[self]
                                if type(lc) == "number" and lc >= 3 then
                                    -- remote đã được học đủ 3 lần -> mới sửa
                                    isMagic = true
                                elseif Config.MagicLoose or Config.MagicAutoLearn then
                                    local a1 = table.pack(...)
                                    local n1 = a1.n or 0
                                    if hasMagicRelevantArg(a1, n1) and not argsTouchLocal(a1, n1) then
                                        if Config.MagicAutoLearn then
                                            local n0 = (type(lc) == "number" and lc or 0) + 1
                                            learnedRemotes[self] = n0
                                            if n0 == 3 then
                                                magicStats.learned = magicStats.learned + 1
                                            end
                                        end
                                        if Config.MagicLoose then
                                            isMagic = true
                                        elseif Config.MagicAutoLearn and (learnedRemotes[self] or 0) >= 3 then
                                            isMagic = true
                                        end
                                    end
                                end
                            end
                        end

                        if isMagic and not magicHandling then
                            magicHandling = true
                            local ok, res = pcall(handleMagic, self, method, oldNamecall, ...)
                            magicHandling = false
                            if ok then
                                magicStats.patched = magicStats.patched + 1
                                magicStats.lastRemote = nm
                                return res
                            end
                            if hasSetNamecallMethod then
                                pcall(setnamecallmethod, method)
                            end
                        end
                    end
                end
            end
            return oldNamecall(self, ...)
        end)
        namecallOriginal = oldNamecall
    end)
    hookOK = okHook
end
magicStats.hookOK = hookOK

-- ============================================================
--  TIỆN ÍCH: TỐC ĐỘ / NHẢY / ANTI-AFK / TP
-- ============================================================
local origSpeed = setmetatable({}, { __mode = "k" })
local origJump = setmetatable({}, { __mode = "k" })

local function applyMovement()
    local char = LP.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not hum then return end

    if Config.SpeedHack then
        if origSpeed[hum] == nil then origSpeed[hum] = hum.WalkSpeed end
        if hum.WalkSpeed ~= Config.SpeedValue then
            pcall(function() hum.WalkSpeed = Config.SpeedValue end)
        end
    else
        if origSpeed[hum] then
            pcall(function() hum.WalkSpeed = origSpeed[hum] end)
            origSpeed[hum] = nil
        end
    end

    if Config.JumpHack then
        if origJump[hum] == nil then origJump[hum] = hum.JumpPower end
        pcall(function()
            hum.UseJumpPower = true
            if hum.JumpPower ~= Config.JumpValue then
                hum.JumpPower = Config.JumpValue
            end
        end)
    else
        if origJump[hum] then
            pcall(function() hum.JumpPower = origJump[hum] end)
            origJump[hum] = nil
        end
    end
end

-- Anti-AFK
pcall(function()
    local VirtualUser = game:GetService("VirtualUser")
    LP.Idled:Connect(function()
        if Config.AntiAFK then
            pcall(function()
                VirtualUser:CaptureController()
                VirtualUser:ClickButton2(Vector2.new())
            end)
        end
    end)
end)

local function getLocalRoot()
    local char = LP.Character
    if not char then return nil end
    return char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Torso") or char:FindFirstChild("UpperTorso")
end

local function tpTo(pos)
    local root = getLocalRoot()
    if root then
        root.CFrame = CFrame.new(pos + Vector3.new(0, 3, 0))
    end
end

local function tpNearestItem()
    local root = getLocalRoot()
    if not root then return end
    local bestPos, bestD
    for _, it in ipairs(itemScan) do
        if it.part and it.part.Parent then
            local d = (root.Position - it.part.Position).Magnitude
            if not bestD or d < bestD then
                bestD = d
                bestPos = it.part.Position
            end
        end
    end
    if bestPos then tpTo(bestPos) end
end

local function tpNearestEnemy()
    local root = getLocalRoot()
    if not root then return end
    local bestPos, bestD
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LP then
            local char = plr.Character
            local hrp = char and (char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Head"))
            local hum = char and char:FindFirstChildOfClass("Humanoid")
            if hrp and hum and hum.Health > 0 then
                local d = (root.Position - hrp.Position).Magnitude
                if not bestD or d < bestD then
                    bestD = d
                    bestPos = hrp.Position
                end
            end
        end
    end
    if bestPos then tpTo(bestPos) end
end

local function dumpNearbyNames()
    local root = getLocalRoot()
    if not root then return "..." end
    local names = {}
    local seen = {}
    local ok, desc = pcall(function() return Workspace:GetDescendants() end)
    if ok and desc then
        for i = 1, math.min(#desc, 8000) do
            local obj = desc[i]
            if obj:IsA("Model") or obj:IsA("BasePart") then
                local d = (root.Position - obj:GetPivot().Position).Magnitude
                if d < 60 and not isInCharacter(obj) then
                    if not seen[obj.Name] then
                        seen[obj.Name] = true
                        table.insert(names, obj.Name)
                    end
                end
            end
        end
    end
    local out = table.concat(names, ", ")
    if type(setclipboard) == "function" then
        pcall(setclipboard, out)
    end
    if type(print) == "function" then
        print("[DZ HUB] Tên object gần (đã copy clipboard): " .. out)
    end
    return out
end

-- ============================================================
--  GIAO DIỆN
-- ============================================================
local Gui = Instance.new("ScreenGui")
Gui.Name = "DZ_HubGUI"
Gui.ResetOnSpawn = false
Gui.IgnoreGuiInset = true
Gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
local parentOK = pcall(function()
    Gui.Parent = (gethui and gethui()) or game:GetService("CoreGui")
end)
if not parentOK then
    Gui.Parent = LP:WaitForChild("PlayerGui")
end

local Panel = Instance.new("Frame")
Panel.Size = UDim2.fromOffset(318, 470)
Panel.Position = UDim2.new(0, 70, 0, 60)
Panel.BackgroundColor3 = Color3.fromRGB(18, 20, 26)
Panel.BorderSizePixel = 0
Panel.ClipsDescendants = true
Panel.Parent = Gui

local cornerP = Instance.new("UICorner")
cornerP.CornerRadius = UDim.new(0, 10)
cornerP.Parent = Panel

local strokeP = Instance.new("UIStroke")
strokeP.Color = Color3.fromRGB(70, 130, 255)
strokeP.Thickness = 1.5
strokeP.Parent = Panel

local header = Instance.new("Frame")
header.Size = UDim2.new(1, 0, 0, 34)
header.BackgroundColor3 = Color3.fromRGB(28, 32, 44)
header.BorderSizePixel = 0
header.Parent = Panel

local headerCorner = Instance.new("UICorner")
headerCorner.CornerRadius = UDim.new(0, 10)
headerCorner.Parent = header

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, -68, 1, 0)
title.Position = UDim2.fromOffset(12, 0)
title.BackgroundTransparency = 1
title.Text = "DROPZONE HUB"
title.Font = Enum.Font.GothamBold
title.TextSize = 15
title.TextColor3 = Color3.fromRGB(120, 180, 255)
title.TextXAlignment = Enum.TextXAlignment.Left
title.Parent = header

local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.fromOffset(30, 24)
closeBtn.Position = UDim2.new(1, -38, 0, 5)
closeBtn.BackgroundColor3 = Color3.fromRGB(60, 30, 30)
closeBtn.Text = "X"
closeBtn.TextColor3 = Color3.fromRGB(255, 120, 120)
closeBtn.Font = Enum.Font.GothamBold
closeBtn.TextSize = 14
closeBtn.BorderSizePixel = 0
closeBtn.Parent = header
local cc = Instance.new("UICorner")
cc.CornerRadius = UDim.new(0, 5)
cc.Parent = closeBtn

local Scroll = Instance.new("ScrollingFrame")
Scroll.Size = UDim2.new(1, -12, 1, -42)
Scroll.Position = UDim2.fromOffset(6, 38)
Scroll.BackgroundTransparency = 1
Scroll.BorderSizePixel = 0
Scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
Scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
Scroll.ScrollBarThickness = 3
Scroll.ScrollBarImageColor3 = Color3.fromRGB(80, 120, 255)
Scroll.Parent = Panel

local List = Instance.new("UIListLayout")
List.Padding = UDim.new(0, 4)
List.SortOrder = Enum.SortOrder.LayoutOrder
List.Parent = Scroll

local order = 0
local function nextOrder()
    order = order + 1
    return order
end

local function addSection(text)
    local f = Instance.new("Frame")
    f.Size = UDim2.new(1, 0, 0, 22)
    f.BackgroundTransparency = 1
    f.LayoutOrder = nextOrder()
    f.Parent = Scroll

    local l = Instance.new("TextLabel")
    l.Size = UDim2.new(1, 0, 1, 0)
    l.BackgroundTransparency = 1
    l.Text = text
    l.Font = Enum.Font.GothamBold
    l.TextSize = 12
    l.TextColor3 = Color3.fromRGB(90, 150, 255)
    l.TextXAlignment = Enum.TextXAlignment.Left
    l.Parent = f
end

local function makeToggle(label, key, onChange)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(1, 0, 0, 26)
    btn.BackgroundColor3 = Color3.fromRGB(32, 36, 48)
    btn.BorderSizePixel = 0
    btn.Text = ""
    btn.AutoButtonColor = true
    btn.LayoutOrder = nextOrder()
    btn.Parent = Scroll

    local l = Instance.new("TextLabel")
    l.Size = UDim2.new(1, -66, 1, 0)
    l.Position = UDim2.fromOffset(8, 0)
    l.BackgroundTransparency = 1
    l.Text = label
    l.Font = Enum.Font.Gotham
    l.TextSize = 13
    l.TextColor3 = Color3.fromRGB(230, 232, 240)
    l.TextXAlignment = Enum.TextXAlignment.Left
    l.Parent = btn

    local v = Instance.new("TextLabel")
    v.Size = UDim2.fromOffset(54, 26)
    v.Position = UDim2.new(1, -58, 0, 0)
    v.BackgroundTransparency = 1
    v.Font = Enum.Font.GothamBold
    v.TextSize = 12
    v.Parent = btn

    local function refresh()
        if Config[key] then
            v.Text = "BẬT"
            v.TextColor3 = Color3.fromRGB(90, 230, 140)
            btn.BackgroundColor3 = Color3.fromRGB(26, 58, 42)
        else
            v.Text = "TẮT"
            v.TextColor3 = Color3.fromRGB(230, 100, 100)
            btn.BackgroundColor3 = Color3.fromRGB(32, 36, 48)
        end
    end

    btn.MouseButton1Click:Connect(function()
        Config[key] = not Config[key]
        refresh()
        if onChange then pcall(onChange, Config[key]) end
    end)

    refresh()
    return btn
end

local activeSlider = nil

UserInputService.InputChanged:Connect(function(input)
    if activeSlider then
        local t = input.UserInputType
        if t == Enum.UserInputType.MouseMovement or t == Enum.UserInputType.Touch then
            pcall(activeSlider, input.Position.X)
        end
    end
end)

UserInputService.InputEnded:Connect(function(input)
    if activeSlider then
        local t = input.UserInputType
        if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then
            activeSlider = nil
        end
    end
end)

local function makeSlider(label, key, minV, maxV, fmt)
    local f = Instance.new("Frame")
    f.Size = UDim2.new(1, 0, 0, 40)
    f.BackgroundColor3 = Color3.fromRGB(32, 36, 48)
    f.BorderSizePixel = 0
    f.LayoutOrder = nextOrder()
    f.Parent = Scroll

    local l = Instance.new("TextLabel")
    l.Size = UDim2.new(1, -60, 0, 18)
    l.Position = UDim2.fromOffset(8, 1)
    l.BackgroundTransparency = 1
    l.Text = label
    l.Font = Enum.Font.Gotham
    l.TextSize = 12
    l.TextColor3 = Color3.fromRGB(230, 232, 240)
    l.TextXAlignment = Enum.TextXAlignment.Left
    l.Parent = f

    local val = Instance.new("TextLabel")
    val.Size = UDim2.fromOffset(52, 18)
    val.Position = UDim2.new(1, -56, 0, 1)
    val.BackgroundTransparency = 1
    val.Text = tostring(Config[key])
    val.Font = Enum.Font.GothamBold
    val.TextSize = 12
    val.TextColor3 = Color3.fromRGB(120, 180, 255)
    val.TextXAlignment = Enum.TextXAlignment.Right
    val.Parent = f

    local bar = Instance.new("Frame")
    bar.Size = UDim2.new(1, -16, 0, 8)
    bar.Position = UDim2.fromOffset(8, 25)
    bar.BackgroundColor3 = Color3.fromRGB(60, 66, 84)
    bar.BorderSizePixel = 0
    bar.Parent = f
    local bc = Instance.new("UICorner")
    bc.CornerRadius = UDim.new(0, 4)
    bc.Parent = bar

    local fill = Instance.new("Frame")
    fill.Size = UDim2.new(0, 0, 1, 0)
    fill.BackgroundColor3 = Color3.fromRGB(80, 140, 255)
    fill.BorderSizePixel = 0
    fill.Parent = bar
    local fc = Instance.new("UICorner")
    fc.CornerRadius = UDim.new(0, 4)
    fc.Parent = fill

    local function refresh()
        local ratio = 0
        if maxV > minV then
            ratio = math.clamp((Config[key] - minV) / (maxV - minV), 0, 1)
        end
        fill.Size = UDim2.new(ratio, 0, 1, 0)
        if fmt then
            val.Text = string.format(fmt, Config[key])
        else
            val.Text = tostring(Config[key])
        end
    end

    local function apply(x)
        local ratio = math.clamp((x - bar.AbsolutePosition.X) / math.max(bar.AbsoluteSize.X, 1), 0, 1)
        local v = math.floor(minV + ratio * (maxV - minV) + 0.5)
        Config[key] = v
        refresh()
    end

    local hit = Instance.new("TextButton")
    hit.Size = UDim2.new(1, 0, 1, 0)
    hit.BackgroundTransparency = 1
    hit.Text = ""
    hit.Parent = f

    hit.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            activeSlider = apply
            apply(input.Position.X)
        end
    end)

    refresh()
    return f
end

local function makeButton(label, callback)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(1, 0, 0, 28)
    btn.BackgroundColor3 = Color3.fromRGB(42, 60, 110)
    btn.BorderSizePixel = 0
    btn.Text = label
    btn.Font = Enum.Font.GothamBold
    btn.TextSize = 12
    btn.TextColor3 = Color3.fromRGB(230, 238, 255)
    btn.LayoutOrder = nextOrder()
    btn.Parent = Scroll
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, 6)
    c.Parent = btn
    btn.MouseButton1Click:Connect(function()
        pcall(callback)
    end)
    return btn
end

-- Nội dung menu
addSection("ESP")
makeToggle("ESP người", "ESP")
makeToggle("Khung xương", "ESPSkeleton")
makeToggle("Khung (box)", "ESPBox")
makeToggle("Tên", "ESPName")
makeToggle("Máu", "ESPHealth")
makeToggle("Khoảng cách", "ESPDistance")
makeToggle("Tracer", "ESPTracer")
makeToggle("Bỏ qua đồng đội", "ESPTeamCheck")
makeSlider("Khoảng cách ESP", "ESPMaxDistance", 100, 2000)

addSection("VẬT PHẨM")
makeToggle("ESP đồ vật", "ItemESP")
makeSlider("Khoảng cách đồ", "ItemMaxDistance", 50, 800)
makeButton("TP tới đồ gần nhất", function()
    if not Config.ItemESP then Config.ItemESP = true end
    tpNearestItem()
end)
makeButton("Quét tên object gần (copy clipboard)", function()
    dumpNearbyNames()
end)

addSection("AIMBOT")
makeToggle("Aimbot", "Aimbot")
makeToggle("Chỉ ngắm khi giữ phím", "AimOnHoldKey")
makeToggle("Chỉ ngắm khi thấy", "AimVisibleOnly")
makeToggle("Bỏ qua đồng đội", "AimTeamCheck")
makeToggle("Vòng FOV", "AimFOVCircle")
makeToggle("Triggerbot (tự bắn)", "Triggerbot")
makeSlider("Bán kính FOV", "AimFOV", 20, 400)
makeSlider("Độ mượt (cao = nhanh)", "AimSmooth", 1, 100)
makeSlider("Dự đoán (0.00 - 0.30)", "AimPredict", 0, 30)
makeButton("TP tới địch gần nhất", tpNearestEnemy)

addSection("MAGIC BULLET")
makeToggle("Magic Bullet", "MagicBullet")
makeToggle("Bắn tất cả mục tiêu", "MagicMulti")
makeToggle("Không ai trong FOV -> lấy gần nhất", "MagicFallbackNear")
makeToggle("Bỏ qua đồng đội", "MagicTeamCheck")
makeToggle("Chỉ sửa remote khi vừa bắn", "MagicRequireShot")
makeToggle("Quét mọi remote khi bắn (rủi ro)", "MagicLoose")
makeToggle("Tự học remote khi bắn", "MagicAutoLearn")
makeToggle("Ghi log remote khi bắn", "MagicSpy")
makeSlider("Bán kính FOV magic", "MagicFOV", 40, 600)
makeSlider("Dự đoán (magic)", "MagicPredict", 0, 20)
makeSlider("Số mục tiêu tối đa", "MagicMaxTargets", 1, 20)

-- Trạng thái Magic: hook OK?, số lần patch, số remote học được, remote cuối + log remote
local magicStateLabel
local spyLabel
do
    magicStateLabel = Instance.new("TextLabel")
    magicStateLabel.Size = UDim2.new(1, 0, 0, 34)
    magicStateLabel.BackgroundTransparency = 1
    magicStateLabel.Text = "Magic: chưa có dữ liệu"
    magicStateLabel.Font = Enum.Font.Gotham
    magicStateLabel.TextSize = 11
    magicStateLabel.TextColor3 = Color3.fromRGB(140, 220, 160)
    magicStateLabel.TextWrapped = true
    magicStateLabel.LayoutOrder = nextOrder()
    magicStateLabel.Parent = Scroll

    spyLabel = Instance.new("TextLabel")
    spyLabel.Size = UDim2.new(1, 0, 0, 110)
    spyLabel.BackgroundColor3 = Color3.fromRGB(20, 22, 28)
    spyLabel.BackgroundTransparency = 0.15
    spyLabel.Text = ""
    spyLabel.Font = Enum.Font.Code
    spyLabel.TextSize = 11
    spyLabel.TextColor3 = Color3.fromRGB(230, 230, 240)
    spyLabel.TextWrapped = true
    spyLabel.TextXAlignment = Enum.TextXAlignment.Left
    spyLabel.Visible = false
    spyLabel.LayoutOrder = nextOrder()
    spyLabel.Parent = Scroll

    task.spawn(function()
        while true do
            task.wait(0.3)
            pcall(function()
                magicStateLabel.Text = string.format(
                    "Magic: hook %s | patch %d | remote học %d | cuối: %s",
                    magicStats.hookOK and "OK" or "LỖI",
                    magicStats.patched,
                    magicStats.learned,
                    magicStats.lastRemote or "-"
                )
                magicStateLabel.TextColor3 = magicStats.hookOK
                    and Color3.fromRGB(140, 220, 160)
                    or Color3.fromRGB(255, 120, 120)
                if Config.MagicSpy then
                    spyLabel.Visible = true
                    if #spyLog == 0 then
                        spyLabel.Text = "(chưa ghi được remote nào - bắn thử 1 phát rồi xem lại)"
                    else
                        spyLabel.Text = table.concat(spyLog, "\n")
                    end
                else
                    spyLabel.Visible = false
                end
            end)
        end
    end)
end

addSection("TIỆN ÍCH")
makeToggle("Speed Hack", "SpeedHack")
makeSlider("Tốc độ đi", "SpeedValue", 16, 200)
makeToggle("Jump Hack", "JumpHack")
makeSlider("Lực nhảy", "JumpValue", 50, 300)
makeToggle("Anti-AFK", "AntiAFK")

-- Ghi chú trạng thái Magic
if not hookOK then
    local warn = Instance.new("TextLabel")
    warn.Size = UDim2.new(1, 0, 0, 30)
    warn.BackgroundTransparency = 1
    warn.Text = "Magic Bullet: executor này không hỗ trợ hookmetamethod"
    warn.Font = Enum.Font.Gotham
    warn.TextSize = 11
    warn.TextColor3 = Color3.fromRGB(255, 160, 80)
    warn.TextWrapped = true
    warn.LayoutOrder = nextOrder()
    warn.Parent = Scroll
end

-- Nút tròn bật/tắt menu (dùng cho mobile)
local openBtn = Instance.new("TextButton")
openBtn.Size = UDim2.fromOffset(42, 42)
openBtn.Position = UDim2.new(0, 8, 0.25, 0)
openBtn.BackgroundColor3 = Color3.fromRGB(40, 90, 230)
openBtn.Text = "DZ"
openBtn.TextColor3 = Color3.new(1, 1, 1)
openBtn.Font = Enum.Font.GothamBold
openBtn.TextSize = 14
openBtn.BorderSizePixel = 0
openBtn.Parent = Gui
local oc = Instance.new("UICorner")
oc.CornerRadius = UDim.new(1, 0)
oc.Parent = openBtn

ownGuiFrames[#ownGuiFrames + 1] = Panel
ownGuiFrames[#ownGuiFrames + 1] = openBtn

local function togglePanel()
    Panel.Visible = not Panel.Visible
end

openBtn.MouseButton1Click:Connect(togglePanel)
closeBtn.MouseButton1Click:Connect(function() Panel.Visible = false end)

UserInputService.InputBegan:Connect(function(input, processed)
    if processed then return end
    if input.KeyCode == Enum.KeyCode.RightShift then
        togglePanel()
    end
end)

-- Kéo panel
local dragging = false
local dragStart, startPos
header.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        dragging = true
        dragStart = input.Position
        startPos = Panel.Position
        input.Changed:Connect(function()
            if input.UserInputState == Enum.UserInputState.End then
                dragging = false
            end
        end)
    end
end)

UserInputService.InputChanged:Connect(function(input)
    if dragging then
        local t = input.UserInputType
        if t == Enum.UserInputType.MouseMovement or t == Enum.UserInputType.Touch then
            local delta = input.Position - dragStart
            Panel.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
        end
    end
end)

-- ============================================================
--  KẾT NỐI & VÒNG LẶP
-- ============================================================
local connections = {}
local function addConn(conn)
    table.insert(connections, conn)
    return conn
end

addConn(RunService.RenderStepped:Connect(function(dt)
    pcall(updateShotHold)
    pcall(updateMagicSnap)
    pcall(renderMagicFov)
    pcall(renderPlayerESP)
    pcall(renderItemESP)
end))

-- Aimbot phải chạy SAU camera (Camera ưu tiên 200) — nếu chạy trong RenderStepped
-- thì game ghi đè CFrame camera xong là mất tác dụng (đây là lý do aim không ăn).
local aimBound = false
if type(RunService.BindToRenderStep) == "function" then
    local okBind = pcall(function()
        RunService:BindToRenderStep("DZ_AIM_BIND", Enum.RenderPriority.Camera.Value + 1, function(dt)
            pcall(aimbotStep, dt)
        end)
    end)
    aimBound = okBind
end
if not aimBound then
    addConn(RunService.RenderStepped:Connect(function(dt)
        pcall(aimbotStep, dt)
    end))
end

addConn(RunService.Heartbeat:Connect(function()
    pcall(applyMovement)
end))

task.spawn(itemScanLoop)

local unloadFn
unloadFn = function()
    Config.ESP = false
    Config.ItemESP = false
    Config.Aimbot = false
    Config.MagicBullet = false
    for _, c in ipairs(connections) do
        pcall(function() c:Disconnect() end)
    end
    pcall(function()
        if type(RunService.UnbindFromRenderStep) == "function" then
            RunService:UnbindFromRenderStep("DZ_AIM_BIND")
        end
    end)
    pcall(function() Gui:Destroy() end)
    pcall(function() if FallbackGui then FallbackGui:Destroy() end end)
    if getgenv then
        getgenv().DZ_HUB_UNLOAD = nil
    end
end

if getgenv then
    getgenv().DZ_HUB_UNLOAD = unloadFn
end

print("[DZ HUB] Đã load. Bấm RightShift hoặc nút 'DZ' để mở menu.")

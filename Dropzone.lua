--[[
    KOBALT HUB  —  place 116409709288055 (universe 10769850944)

    Visuals : enemy ESP (box, health bar, skeleton, name, distance, tracer, head dot,
              visibility colour green = exposed / red = occluded) and Chams (filled
              body-part silhouettes per enemy, through-walls toggle, transparency);
              plus item ESP and vehicle ESP.
    Aim     : mouse-only assist (Hold RMB / Toggle RMB / Always), smoothing, FOV radius,
              max distance, target part (Head / Torso / Root / Left Arm / Right Arm /
              Left Leg / Right Leg / Auto), priority (Crosshair / Distance / Lowest
              Health), sticky lock, prediction + drop helper, wall / team / forcefield
              checks, FOV circle, target line to the locked entity; Trigger Bot
              (radius, delay, only-with-aim-key, cooldown) fires native mouse1.
    Menu    : RightCtrl.  Tabs Visuals / Items / Vehicles / Aim / Colors / Config.
              Dark + green theme, every colour editable on the Colors tab.
    Config  : KobaltHub_config.json in the executor workspace.

    Read-only overlay: Drawing objects + a ScreenGui under gethui(). No remotes, no writes
    into the game DataModel. Teardown is complete on reload / cleanup().
    Teleport: re-queues its own source (KobaltHub.luau) via queue_on_teleport, or the
    raw GitHub loader when started with loadstring(game:HttpGet(url))(), so the script
    comes back up after every lobby <-> match teleport.
]]

-- ─────────────────────────────────────────────────────────────── previous run ──
do
    local env = getgenv()
    local prev = rawget(env, "__KobaltHubCleanup")
    if type(prev) == "function" then pcall(prev) end
    env.__KobaltHubCleanup = nil
    env.KobaltHub = nil
end

-- ───────────────────────────────────────────────── teleport resurrection ──
local SELF_FILE = "KobaltHub.luau"
local SELF_URL = "https://raw.githubusercontent.com/leduymanh678/Dropzone-Hub-Delta/refs/heads/main/Dropzone.lua"
local teleportQueued = false
do
    local ok = pcall(function()
        if type(queue_on_teleport) ~= "function" then return end
        -- Prefer the local copy when it exists; otherwise re-queue the GitHub loader
        -- so a script started with loadstring(game:HttpGet(SELF_URL))() survives teleport.
        local src = nil
        if type(readfile) == "function" then
            local okR, data = pcall(readfile, SELF_FILE)
            if okR and type(data) == "string" and #data > 0 then src = data end
        end
        if not src then
            src = string.format('loadstring(game:HttpGet("%s", true))()', SELF_URL)
        end
        if type(clear_teleport_queue) == "function" then pcall(clear_teleport_queue) end
        queue_on_teleport(src)
        teleportQueued = true
    end)
    if not ok then teleportQueued = false end
end

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local HttpService = game:GetService("HttpService")

local LP = Players.LocalPlayer
local Camera = workspace.CurrentCamera

local METERS_PER_STUD = 0.36
local STUDS_PER_METER = 1 / METERS_PER_STUD
local WEAPON_GRAVITY = 27.25 -- studs/s^2, game Units.Gravity (WeaponConfig.GravityMps2 = 9.81)
local CONFIG_FILE = "KobaltHub_config.json"

-- ────────────────────────────────────────────── game services (read-only) ──
-- CameraClientService owns the mouse-lock decision (applyMouse): registering a key in
-- its cursor-unlock set is the native way to free the cursor without fighting the game.
-- SettingsClientService holds the sensitivity + InvertY that CameraClientService.sens() uses.
local cameraSvc, settingsSvc
do
    local ok, rel = pcall(function()
        return game:GetService("ReplicatedStorage"):FindFirstChild("RELOCATED_MODULES")
    end)
    if ok and rel then
        local function req(name)
            local m = rel:FindFirstChild(name, true)
            if not m then return nil end
            local ok2, r = pcall(require, m)
            if ok2 and type(r) == "table" then return r end
            return nil
        end
        cameraSvc = req("CameraClientService")
        settingsSvc = req("SettingsClientService")
    end
end
local hasNativeCursor = cameraSvc ~= nil and type(cameraSvc.setCursorUnlocked) == "function"
local hasGameSettings = settingsSvc ~= nil and type(settingsSvc.get) == "function"
local MENU_CURSOR_KEY = "KobaltMenu"

-- Mirror of CameraConfig.Sensitivity.BaseDegPerPixel / TPP.HorizontalFov (CameraConfig doc)
local CAM_BASE_DEG_PER_PX = 0.22
local CAM_REF_HFOV_DEG = 80
local CAM_REF_MAX_ASPECT = 16 / 9

-- ───────────────────────────────────────────────────────────── colour palette ──
-- Every rendered element pulls its colour from cfg via C(key), so the Colors tab
-- (R/G/B sliders) and KobaltHub_config.json both drive the live overlay and menu.
local COLOR_DEFAULTS = {
    espExposed = "#00FF7F",
    espOccluded = "#FF4040",
    espNeutral = "#00E676",
    espText = "#F0F4F2",
    healthHigh = "#00E676",
    healthLow = "#FF3737",
    chamExposed = "#00FF7F",
    chamOccluded = "#FF4040",
    itemWeapon = "#FF6060",
    itemAmmo = "#FFCD50",
    itemAttach = "#BE96FF",
    itemArmor = "#6EBEFF",
    itemMedical = "#5AF096",
    itemThrow = "#FF963C",
    itemOther = "#DCE1DC",
    vehEmpty = "#96EBB9",
    vehOccupied = "#FFB432",
    vehDestroyed = "#D25050",
    aimFovRing = "#00E676",
    aimLineIdle = "#007846",
    aimDot = "#F0F4F2",
    uiAccent = "#00E676",
    uiBg = "#0C0E0D",
    uiSidebar = "#090B0A",
    uiRow = "#141716",
    uiTrack = "#262D2A",
    uiText = "#ECF1EE",
    uiMuted = "#707C76",
    uiBorder = "#1C2421",
}

local COLOR_DEFS = {
    { key = "espExposed", label = "Enemy Exposed" },
    { key = "espOccluded", label = "Enemy Occluded" },
    { key = "espNeutral", label = "Enemy No Vis" },
    { key = "espText", label = "Name / Distance" },
    { key = "healthHigh", label = "Health High" },
    { key = "healthLow", label = "Health Low" },
    { key = "chamExposed", label = "Cham Exposed" },
    { key = "chamOccluded", label = "Cham Occluded" },
    { key = "itemWeapon", label = "Item Weapon" },
    { key = "itemAmmo", label = "Item Ammo" },
    { key = "itemAttach", label = "Item Attach" },
    { key = "itemArmor", label = "Item Armor" },
    { key = "itemMedical", label = "Item Medical" },
    { key = "itemThrow", label = "Item Throwable" },
    { key = "itemOther", label = "Item Other" },
    { key = "vehEmpty", label = "Vehicle Empty" },
    { key = "vehOccupied", label = "Vehicle Occupied" },
    { key = "vehDestroyed", label = "Vehicle Destroyed" },
    { key = "aimFovRing", label = "Aim FOV / Active" },
    { key = "aimLineIdle", label = "Aim Line Idle" },
    { key = "aimDot", label = "Aim Point Dot" },
    { key = "uiAccent", label = "Menu Accent" },
    { key = "uiBg", label = "Menu Background" },
    { key = "uiSidebar", label = "Menu Sidebar" },
    { key = "uiRow", label = "Menu Row" },
    { key = "uiTrack", label = "Menu Track" },
    { key = "uiText", label = "Menu Text" },
    { key = "uiMuted", label = "Menu Muted" },
    { key = "uiBorder", label = "Menu Border" },
}

local function parseHex(s)
    if type(s) ~= "string" then return nil end
    local r, g, b = s:match("^#(%x%x)(%x%x)(%x%x)$")
    if not r then return nil end
    return Color3.fromRGB(tonumber(r, 16), tonumber(g, 16), tonumber(b, 16))
end

local function rgbToHex(r, g, b)
    return string.format("#%02X%02X%02X",
        math.clamp(math.floor(r + 0.5), 0, 255),
        math.clamp(math.floor(g + 0.5), 0, 255),
        math.clamp(math.floor(b + 0.5), 0, 255))
end

-- ───────────────────────────────────────────────────────────────────── config ──
local DEFAULTS = {
    -- Visuals
    espEnabled = true,
    espBoxes = true,
    espHealth = true,
    espSkeleton = true,
    espNames = true,
    espDistance = true,
    espTracers = false,
    espHeadDot = true,
    espVisCheck = true,
    espTeamCheck = true,
    espMaxDist = 500,
    -- Chams
    chamEnabled = true,
    chamThroughWalls = true,
    chamTransparency = 0.45,
    -- Items
    itemEsp = true,
    itemMaxDist = 120,
    itemCatWeapons = true,
    itemCatAmmo = true,
    itemCatAttach = true,
    itemCatArmor = true,
    itemCatMedical = true,
    itemCatThrow = true,
    itemCatOther = true,
    -- Vehicles
    vehEsp = true,
    vehMaxDist = 300,
    vehDriver = true,
    vehHealth = true,
    -- Aim
    aimEnabled = true,
    aimKeyMode = "Hold RMB",
    aimSmooth = 0.15,
    aimFov = 120,
    aimMaxDist = 500,
    aimPrediction = true,
    aimBulletSpeed = 750,
    aimDrop = false,
    aimDropMult = 1.0,
    aimPart = "Head",
    aimPriority = "Crosshair",
    aimSticky = false,
    aimFovCircle = true,
    aimWallCheck = true,
    aimTeamCheck = true,
    aimThirdPerson = true,
    aimIgnoreForceField = true,
    aimRequireFocus = true,
    -- Trigger Bot
    triggerEnabled = false,
    triggerOnlyAim = true,
    triggerRadius = 6,
    triggerDelay = 60,
}
for k, v in pairs(COLOR_DEFAULTS) do DEFAULTS[k] = v end

-- min, max, step for numeric settings
local SLIDER = {
    espMaxDist = { 50, 1000, 10 },
    chamTransparency = { 0.1, 0.9, 0.05 },
    itemMaxDist = { 10, 300, 5 },
    vehMaxDist = { 50, 1000, 10 },
    aimSmooth = { 0.05, 1.0, 0.01 },
    aimFov = { 20, 400, 5 },
    aimMaxDist = { 50, 1000, 10 },
    aimBulletSpeed = { 300, 1000, 10 },
    aimDropMult = { 0.5, 3.0, 0.1 },
    triggerRadius = { 1, 30, 1 },
    triggerDelay = { 0, 300, 10 },
}

local SELECTOR = {
    aimKeyMode = { "Hold RMB", "Toggle RMB", "Always" },
    aimPart = { "Head", "Torso", "Root", "Left Arm", "Right Arm", "Left Leg", "Right Leg", "Auto" },
    aimPriority = { "Crosshair", "Distance", "Lowest Health" },
}

local function copyDefaults()
    local t = {}
    for k, v in pairs(DEFAULTS) do t[k] = v end
    return t
end

local function sanitize(key, value)
    local def = DEFAULTS[key]
    if def == nil or type(value) ~= type(def) then return nil end
    if type(def) == "boolean" then return value end
    if type(def) == "number" then
        local s = SLIDER[key]
        if s then
            if value ~= value then return nil end
            value = math.clamp(value, s[1], s[2])
            value = math.floor(value / s[3] + 0.5) * s[3]
            value = math.clamp(value, s[1], s[2])
            value = tonumber(string.format("%.4f", value))
            return value
        end
        return value
    end
    if type(def) == "string" then
        if COLOR_DEFAULTS[key] then
            if type(value) ~= "string" then return nil end
            local v = value:upper()
            if parseHex(v) then return v end
            return nil
        end
        local opts = SELECTOR[key]
        if opts then
            for _, o in ipairs(opts) do
                if o == value then return value end
            end
            return nil
        end
        return value
    end
    return nil
end

local cfg = copyDefaults()

-- Cached hex -> Color3 lookup keyed by cfg field; re-parses only when cfg changes.
local colCache = {}
local function C(key)
    local s = cfg[key]
    local hit = colCache[key]
    if hit and hit.s == s then return hit.c end
    local c = parseHex(s) or parseHex(COLOR_DEFAULTS[key]) or Color3.fromRGB(255, 255, 255)
    colCache[key] = { s = s, c = c }
    return c
end

local function applyConfig(data)
    for key, def in pairs(DEFAULTS) do
        local v = nil
        if type(data) == "table" then v = sanitize(key, data[key]) end
        if v == nil then v = def end
        cfg[key] = v
    end
end

local function loadConfig()
    local ok, raw = pcall(readfile, CONFIG_FILE)
    if not ok or type(raw) ~= "string" then return false end
    local ok2, data = pcall(HttpService.JSONDecode, HttpService, raw)
    if not ok2 or type(data) ~= "table" then return false end
    applyConfig(data)
    return true
end

local function saveConfig()
    local ok, err = pcall(writefile, CONFIG_FILE, HttpService:JSONEncode(cfg))
    return ok, err
end

loadConfig()

-- ─────────────────────────────────────────────────────── connections + drawing ──
local conns = {}
local function bind(signal, fn)
    local c = signal:Connect(fn)
    table.insert(conns, c)
    return c
end

local allDraw = {}
local quadState = {} -- [quad] = last written {vis, ax..dy, col, alpha} so static quads skip writes
local function newDraw(class)
    local ok, obj = pcall(Drawing.new, class)
    if ok and obj then
        allDraw[obj] = true
        return obj
    end
    return nil
end
local function killDraw(obj)
    if not obj then return end
    allDraw[obj] = nil
    quadState[obj] = nil
    pcall(function() obj:Remove() end)
end

-- Filled quad covering an axis-aligned screen rect (nil rect hides the quad).
-- Writes to the Drawing object only when a corner, colour, alpha or visibility changed.
local function setQuad(q, rect, col, alpha)
    if not q then return end
    local st = quadState[q]
    if not st then
        st = { vis = false }
        quadState[q] = st
    end
    if rect and rect.maxX - rect.minX >= 1 and rect.maxY - rect.minY >= 1 then
        local ax, ay = rect.minX, rect.minY
        local bx, by = rect.maxX, rect.minY
        local cx, cy = rect.maxX, rect.maxY
        local dx, dy = rect.minX, rect.maxY
        if st.vis and st.col == col and st.alpha == alpha
            and st.ax == ax and st.ay == ay and st.bx == bx and st.by == by
            and st.cx == cx and st.cy == cy and st.dx == dx and st.dy == dy then
            return
        end
        q.PointA = Vector2.new(ax, ay)
        q.PointB = Vector2.new(bx, by)
        q.PointC = Vector2.new(cx, cy)
        q.PointD = Vector2.new(dx, dy)
        if st.col ~= col then q.Color = col end
        if st.alpha ~= alpha then q.Transparency = alpha end
        if not st.vis then q.Visible = true end
        st.vis = true
        st.col, st.alpha = col, alpha
        st.ax, st.ay, st.bx, st.by, st.cx, st.cy, st.dx, st.dy = ax, ay, bx, by, cx, cy, dx, dy
    elseif st.vis then
        st.vis = false
        q.Visible = false
    end
end

-- ─────────────────────────────────────────────────────────────────── colours ──
-- Fixed neutrals only; every user-tunable colour comes from cfg via C(key).
local COL = {
    white = Color3.fromRGB(240, 244, 242),
    black = Color3.fromRGB(0, 0, 0),
}

local function healthColor(pct)
    pct = math.clamp(pct or 1, 0, 1)
    return C("healthLow"):Lerp(C("healthHigh"), pct)
end

-- ──────────────────────────────────────────────────────── world / raycast cache ──
local localChar, localRoot, localHead, localTeam
local rayExclude = {}

local function refreshLocal()
    local ch = LP.Character
    local changed = ch ~= localChar
    localChar = ch
    if localChar then
        localRoot = localChar:FindFirstChild("HumanoidRootPart")
        localHead = localChar:FindFirstChild("Head")
        localTeam = localChar:GetAttribute("TeamId")
    else
        localRoot, localHead, localTeam = nil, nil, nil
    end
    return changed
end

local RAY_FOLDER_NAMES = { "FX", "Loot", "ZoneFX", "ArenaFX", "DeployFX", "FootstepFX", "GlassShards", "Projectiles" }

-- One shared RaycastParams: FilterDescendantsInstances is refreshed in place instead of
-- allocating a new params object (and copying settings) on every raycast.
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.IgnoreWater = true
rayParams.RespectCanCollide = false

local function refreshRayExclude()
    local list = {}
    if localChar then table.insert(list, localChar) end
    for _, name in ipairs(RAY_FOLDER_NAMES) do
        local f = workspace:FindFirstChild(name)
        if f then table.insert(list, f) end
    end
    rayExclude = list
    rayParams.FilterDescendantsInstances = list
end

local function rayBlocked(origin, dest, targetModel)
    local dir = dest - origin
    if dir.X * dir.X + dir.Y * dir.Y + dir.Z * dir.Z < 0.0025 then return false end
    local hit = workspace:Raycast(origin, dir, rayParams)
    if not hit then return false end
    if targetModel and hit.Instance:IsDescendantOf(targetModel) then return false end
    return true
end

local FF_KEYS = { "ForceField", "Invulnerable", "SpawnProtection", "God" }
local function hasForceField(model)
    if model:FindFirstChildOfClass("ForceField") then return true end
    for _, k in ipairs(FF_KEYS) do
        local v = model:GetAttribute(k)
        if v == true or (type(v) == "number" and v > 0) then return true end
    end
    return false
end

local CORNER_OFFSETS = {
    Vector3.new(-1, -1, -1), Vector3.new(1, -1, -1), Vector3.new(-1, 1, -1), Vector3.new(1, 1, -1),
    Vector3.new(-1, -1, 1), Vector3.new(1, -1, 1), Vector3.new(-1, 1, 1), Vector3.new(1, 1, 1),
}

-- Projects the 8 corners of an oriented box (cf, half extents) into rect. False if any
-- corner is behind the camera (rect is left invalid by the caller).
local function projectPart(cf, half, rect, cam)
    local hx, hy, hz = half.X, half.Y, half.Z
    local minX, maxX, minY, maxY = math.huge, -math.huge, math.huge, -math.huge
    for i = 1, 8 do
        local o = CORNER_OFFSETS[i]
        local sp = cam:WorldToViewportPoint(cf * Vector3.new(o.X * hx, o.Y * hy, o.Z * hz))
        if sp.Z <= 0 then return false end
        local x, y = sp.X, sp.Y
        if x < minX then minX = x end
        if x > maxX then maxX = x end
        if y < minY then minY = y end
        if y > maxY then maxY = y end
    end
    rect.minX, rect.maxX, rect.minY, rect.maxY = minX, maxX, minY, maxY
    return true
end

-- ────────────────────────────────────────────────────────────── enemy ESP pool ──
local enemies = {} -- [model] = state

local CHAM_PARTS = 6 -- head, torso, left arm, right arm, left leg, right leg

local function createEnemyKit()
    local d = {}
    -- chams first so the ESP strokes and text draw above the filled silhouettes
    d.cham = {}
    for i = 1, CHAM_PARTS do
        local q = newDraw("Quad")
        if q then
            q.Filled = true
            q.Color = C("chamExposed")
            q.Transparency = cfg.chamTransparency
            q.Visible = false
            d.cham[i] = q
        end
    end
    d.box = newDraw("Square")
    if d.box then
        d.box.Filled = false
        d.box.Thickness = 1
        d.box.Transparency = 0
        d.box.Visible = false
    end
    d.hbBg = newDraw("Square")
    if d.hbBg then
        d.hbBg.Filled = true
        d.hbBg.Color = COL.black
        d.hbBg.Transparency = 0.35
        d.hbBg.Visible = false
    end
    d.hbFg = newDraw("Square")
    if d.hbFg then
        d.hbFg.Filled = true
        d.hbFg.Visible = false
    end
    d.name = newDraw("Text")
    if d.name then
        d.name.Size = 14
        d.name.Font = Drawing.Fonts.UI
        d.name.Center = true
        d.name.Outline = true
        d.name.OutlineColor = COL.black
        d.name.Visible = false
    end
    d.dist = newDraw("Text")
    if d.dist then
        d.dist.Size = 12
        d.dist.Font = Drawing.Fonts.UI
        d.dist.Center = true
        d.dist.Outline = true
        d.dist.OutlineColor = COL.black
        d.dist.Color = COL.white
        d.dist.Visible = false
    end
    d.tracer = newDraw("Line")
    if d.tracer then
        d.tracer.Thickness = 1
        d.tracer.Transparency = 0.15
        d.tracer.Visible = false
    end
    d.head = newDraw("Circle")
    if d.head then
        d.head.Filled = true
        d.head.Radius = 2.5
        d.head.Visible = false
    end
    d.skel = {}
    for i = 1, 5 do
        local ln = newDraw("Line")
        if ln then
            ln.Thickness = 1
            ln.Transparency = 0.2
            ln.Visible = false
        end
        d.skel[i] = ln
    end
    return { draw = d, hidden = false, v = { vis = {} }, chamOn = false }
end

local function destroyEnemyKit(kit)
    if not kit then return end
    local d = kit.draw
    if not d then return end
    for k, v in pairs(d) do
        if k == "skel" or k == "cham" then
            for _, ln in ipairs(v) do killDraw(ln) end
        else
            killDraw(v)
        end
    end
    kit.draw = nil
end

-- Hides every object once; repeat calls are a no-op until the kit is shown again.
local function hideEnemyKit(kit)
    if not kit or kit.hidden then return end
    kit.hidden = true
    kit.v = { vis = {} }
    kit.chamOn = false
    local d = kit.draw
    if not d then return end
    for k, v in pairs(d) do
        if k == "cham" then
            for _, q in ipairs(v) do
                if q then
                    q.Visible = false
                    quadState[q] = nil
                end
            end
        elseif k == "skel" then
            for _, ln in ipairs(v) do if ln then ln.Visible = false end end
        elseif v then
            v.Visible = false
        end
    end
end

-- Kits are pooled when an enemy leaves so a respawn / new spawn does not pay
-- Drawing.new for ~20 objects mid-frame.
local kitPool = {}
local KIT_POOL_MAX = 12
local function acquireEnemyKit()
    local kit = table.remove(kitPool)
    if kit then
        kit.hidden = false
        kit.v = { vis = {} }
        kit.chamOn = false
        return kit
    end
    return createEnemyKit()
end
local function releaseEnemyKit(kit)
    if not kit then return end
    hideEnemyKit(kit)
    if #kitPool < KIT_POOL_MAX then
        table.insert(kitPool, kit)
    else
        destroyEnemyKit(kit)
    end
end

-- ──────────────────────────────────────────────────────────────── item ESP data ──
local ITEM_NAMES = {
    Ammo_556 = "5.56 Ammo", Ammo_762 = "7.62 Ammo", Ammo_9mm = "9mm Ammo", Ammo_300 = ".300 Ammo", Ammo_12g = "12g Ammo",
    AKM = "AKM", AUG = "AUG", AWM = "AWM", Groza = "Groza", HK416 = "HK416", M24 = "M24", Mini14 = "Mini-14", Mk14 = "Mk-14",
    P18C = "P18C", P92 = "P92", S1897 = "S1897", S686 = "S686", Vector = "Vector", Bolt_Crossbow = "Crossbow",
    Bandage = "Bandage", FirstAid = "First Aid Kit", MedKit = "Med Kit", Painkiller = "Painkiller", Adrenaline = "Adrenaline", EnergyDrink = "Energy Drink",
    Frag = "Frag Grenade", Smoke = "Smoke Grenade", Stun = "Stun Grenade", Molotov = "Molotov", GasCan = "Gas Can",
    Ghillie = "Ghillie Suit", Pan = "Pan",
    Helmet1 = "Helmet Lv1", Helmet2 = "Helmet Lv2", Helmet3 = "Helmet Lv3",
    Vest1 = "Vest Lv1", Vest2 = "Vest Lv2", Vest3 = "Vest Lv3",
    Backpack1 = "Backpack Lv1", Backpack2 = "Backpack Lv2", Backpack3 = "Backpack Lv3",
    ExtMag_AR = "Ext. Mag AR", ExtMag_SMG = "Ext. Mag SMG", ExtMag_SR = "Ext. Mag SR", ExtMag_DMR = "Ext. Mag DMR",
    ExtMag_SG = "Ext. Mag SG", ExtMag_Pistol = "Ext. Mag Pistol", ExtMag_Sniper = "Ext. Mag Sniper",
    Scope_2x = "2x Scope", Scope_4x = "4x Scope", Scope_8x = "8x Scope", Scope_15x = "15x Scope",
    Silencer_AR = "Suppressor AR", Silencer_SMG = "Suppressor SMG", Silencer_Pistol = "Suppressor Pistol", Silencer_SR = "Suppressor SR",
    Compensator_AR = "Compensator AR", Compensator_SMG = "Compensator SMG", Compensator_DMR = "Compensator DMR",
    RedDot = "Red Dot", Holo = "Holographic", Grip_Angled = "Angled Grip", Grip_Vertical = "Vertical Grip",
    QuickMag_AR = "Quick Mag AR", QuickMag_SMG = "Quick Mag SMG", QuickMag_SR = "Quick Mag SR",
    ExtQuickMag_AR = "Ext. Quick Mag AR", ExtQuickMag_SMG = "Ext. Quick Mag SMG", ExtQuickMag_SR = "Ext. Quick Mag SR",
    Comp_AR = "Compensator AR", Comp_SMG = "Compensator SMG", Comp_SR = "Compensator SR",
    Suppressor_AR = "Suppressor AR", Suppressor_SMG = "Suppressor SMG", Suppressor_SR = "Suppressor SR",
    FlashHider_AR = "Flash Hider AR", FlashHider_SMG = "Flash Hider SMG", FlashHider_SR = "Flash Hider SR",
    MuzzleBrake = "Muzzle Brake", Choke = "Choke", Duckbill = "Duckbill",
    Scope2x = "2x Scope", Scope3x = "3x Scope", Scope4x = "4x Scope", Scope6x = "6x Scope", Scope8x = "8x Scope",
    Canted = "Canted Sight", HalfGrip = "Half Grip", LightGrip = "Light Grip", ThumbGrip = "Thumb Grip",
    TiltedGrip = "Tilted Grip", VerticalGrip = "Vertical Grip", Laser = "Laser Sight",
    BulletLoops = "Bullet Loops", CheekPad = "Cheek Pad", HeavyStock = "Heavy Stock", TacticalStock = "Tactical Stock",
    BerylM762 = "Beryl M762", Crossbow = "Crossbow", Crowbar = "Crowbar", DBS = "DBS", FlareGun = "Flare Gun",
    Kar98k = "Kar98k", M16A4 = "M16A4", M249 = "M249", Machete = "Machete", MicroUZI = "Micro UZI",
    R1895 = "R1895", S12K = "S12K", SCARL = "SCAR-L", SKS = "SKS", SLR = "SLR", Sickle = "Sickle",
    Tommy = "Tommy Gun", UMP45 = "UMP45", VSS = "VSS",
}

local function prettifyItem(id)
    local mapped = ITEM_NAMES[id]
    if mapped then return mapped end
    local s = tostring(id):gsub("_", " ")
    s = s:gsub("(%l)(%u)", "%1 %2")
    return s
end

local function itemCategory(id, model)
    if id:match("^Ammo_") or id == "Ammo" then return "Ammo" end
    if id:match("^Helmet") or id:match("^Vest") or id:match("^Backpack") or id == "Ghillie" or id == "Pan" then return "Armor" end
    -- attachments are tagged by Slot / AttachmentId on the model; QuickMag / ExtMag carry neither
    if (model ~= nil and (model:GetAttribute("Slot") ~= nil or model:GetAttribute("AttachmentId") ~= nil))
        or id:match("^ExtMag") or id:match("^ExtQuickMag") or id:match("^QuickMag")
        or id:match("^Scope") or id:match("^Silencer") or id:match("^Suppressor")
        or id:match("^Comp") or id:match("^Muzzle") or id:match("^Flash")
        or id:match("^Grip") or id:match("Grip$") or id:match("^Stock") or id:match("Stock$")
        or id:match("^Laser") or id == "RedDot" or id == "Holo" or id == "Choke"
        or id == "Duckbill" or id == "Canted" or id == "CheekPad" or id == "BulletLoops" then
        return "Attachment"
    end
    if id == "Bandage" or id == "FirstAid" or id == "MedKit" or id == "Painkiller" or id == "Adrenaline" or id == "EnergyDrink" then
        return "Medical"
    end
    if id == "Frag" or id == "Smoke" or id == "Stun" or id == "Molotov" or id == "GasCan" then return "Throwable" end
    if ITEM_NAMES[id] then return "Weapon" end
    return "Other"
end

local CAT_FLAG = {
    Weapon = "itemCatWeapons",
    Ammo = "itemCatAmmo",
    Attachment = "itemCatAttach",
    Armor = "itemCatArmor",
    Medical = "itemCatMedical",
    Throwable = "itemCatThrow",
    Other = "itemCatOther",
}

local CAT_COLOR_KEY = {
    Weapon = "itemWeapon",
    Ammo = "itemAmmo",
    Attachment = "itemAttach",
    Armor = "itemArmor",
    Medical = "itemMedical",
    Throwable = "itemThrow",
    Other = "itemOther",
}

local items = {}    -- [model] = { model, id, name, cat, part, label, lastSeen }
local itemArr = {}  -- dense snapshot of items for sliced rendering
local itemArrDirty = false
local itemCursor = 0
local ITEM_SLICE = 32
local vehicles = {} -- [model] = { model, lastSeen, name, health, maxHealth, driverId, destroyed, primary, draw }

-- ────────────────────────────────────────────────────────────────────── scanning ──
local function scanEnemies(now)
    local live = workspace:FindFirstChild("Live")
    if live then
        for _, m in ipairs(live:GetChildren()) do
            if m:IsA("Model") and m ~= localChar then
                local e = enemies[m]
                if not e then
                    local hum = m:FindFirstChildOfClass("Humanoid")
                    local head = m:FindFirstChild("Head")
                    local torso = m:FindFirstChild("Torso") or m:FindFirstChild("UpperTorso") or m:FindFirstChild("HumanoidRootPart")
                    if hum and hum.Health > 0 and not (m:GetAttribute("Eliminated") == true) and (head or torso) then
                        e = {
                            model = m, vis = true, visAt = 0, lastSeen = now,
                            rects = { {}, {}, {}, {}, {}, {} },
                            cfs = {}, parts = {}, projOk = false,
                        }
                        enemies[m] = e
                    end
                end
                if e then
                    e.lastSeen = now
                    if not e.hum or not e.hum.Parent then e.hum = m:FindFirstChildOfClass("Humanoid") end
                    if not e.head or not e.head.Parent then e.head = m:FindFirstChild("Head") end
                    if not e.torso or not e.torso.Parent then
                        e.torso = m:FindFirstChild("Torso") or m:FindFirstChild("UpperTorso") or e.torso
                    end
                    if not e.root or not e.root.Parent then e.root = m:FindFirstChild("HumanoidRootPart") end
                    if not e.la or not e.la.Parent then
                        e.la = m:FindFirstChild("Left Arm") or m:FindFirstChild("LeftUpperArm")
                    end
                    if not e.ra or not e.ra.Parent then
                        e.ra = m:FindFirstChild("Right Arm") or m:FindFirstChild("RightUpperArm")
                    end
                    if not e.ll or not e.ll.Parent then
                        e.ll = m:FindFirstChild("Left Leg") or m:FindFirstChild("LeftLowerLeg")
                    end
                    if not e.rl or not e.rl.Parent then
                        e.rl = m:FindFirstChild("Right Leg") or m:FindFirstChild("RightLowerLeg")
                    end
                    e.team = m:GetAttribute("TeamId")
                    e.disp = m:GetAttribute("DisplayName") or m.Name
                    e.elim = m:GetAttribute("Eliminated") == true
                    e.ff = hasForceField(m)
                    local parts = e.parts
                    parts[1], parts[2], parts[3], parts[4], parts[5], parts[6] =
                        e.head, e.torso, e.la, e.ra, e.ll, e.rl
                end
            end
        end
    end
    for m, e in pairs(enemies) do
        if now - e.lastSeen > 0.9 or not m.Parent or m == localChar then
            if e.draw then
                releaseEnemyKit(e.draw)
                e.draw = nil
            end
            enemies[m] = nil
        end
    end
end

local function scanItems(now)
    local loot = workspace:FindFirstChild("Loot")
    if loot then
        for _, m in ipairs(loot:GetChildren()) do
            if m:IsA("Model") then
                local it = items[m]
                if not it then
                    -- id lives on ItemId / WeaponId / AttachmentId; several weapons and mags
                    -- ship with only LootUid and their model name, so fall back to the name
                    local id = m:GetAttribute("ItemId") or m:GetAttribute("WeaponId") or m:GetAttribute("AttachmentId")
                    if id == nil then id = m.Name end
                    id = tostring(id)
                    it = {
                        model = m,
                        id = id,
                        name = prettifyItem(id),
                        cat = itemCategory(id, m),
                        part = m:FindFirstChild("PickBox") or m:FindFirstChild("Root") or m:FindFirstChild("Body"),
                        label = nil,
                        lastSeen = now,
                    }
                    items[m] = it
                    itemArrDirty = true
                end
                if it then
                    it.lastSeen = now
                    if not it.part or not it.part.Parent then
                        it.part = m:FindFirstChild("PickBox") or m:FindFirstChild("Root") or m:FindFirstChild("Body")
                    end
                end
            end
        end
    end
    for m, it in pairs(items) do
        if now - it.lastSeen > 1.5 or not m.Parent then
            killDraw(it.label)
            items[m] = nil
            itemArrDirty = true
        end
    end
end

local function destroyVehKit(kit)
    if not kit or not kit.draw then return end
    for _, v in pairs(kit.draw) do killDraw(v) end
    kit.draw = nil
end

local function createVehKit()
    local d = {}
    d.box = newDraw("Square")
    if d.box then
        d.box.Filled = false
        d.box.Thickness = 1
        d.box.Visible = false
    end
    d.hbBg = newDraw("Square")
    if d.hbBg then
        d.hbBg.Filled = true
        d.hbBg.Color = COL.black
        d.hbBg.Transparency = 0.35
        d.hbBg.Visible = false
    end
    d.hbFg = newDraw("Square")
    if d.hbFg then
        d.hbFg.Filled = true
        d.hbFg.Visible = false
    end
    d.name = newDraw("Text")
    if d.name then
        d.name.Size = 14
        d.name.Font = Drawing.Fonts.UI
        d.name.Center = true
        d.name.Outline = true
        d.name.OutlineColor = COL.black
        d.name.Visible = false
    end
    d.dist = newDraw("Text")
    if d.dist then
        d.dist.Size = 12
        d.dist.Font = Drawing.Fonts.UI
        d.dist.Center = true
        d.dist.Outline = true
        d.dist.OutlineColor = COL.black
        d.dist.Color = COL.white
        d.dist.Visible = false
    end
    d.driver = newDraw("Text")
    if d.driver then
        d.driver.Size = 11
        d.driver.Font = Drawing.Fonts.UI
        d.driver.Center = true
        d.driver.Outline = true
        d.driver.OutlineColor = COL.black
        d.driver.Visible = false
    end
    return { draw = d, hidden = false, v = { vis = {} } }
end

local function hideVehKit(kit)
    if not kit or kit.hidden then return end
    kit.hidden = true
    kit.v = { vis = {} }
    for _, obj in pairs(kit.draw) do
        if obj then obj.Visible = false end
    end
end

local function scanVehicles(now)
    local folder = workspace:FindFirstChild("Vehicles")
    if folder then
        for _, m in ipairs(folder:GetChildren()) do
            if m:IsA("Model") then
                local v = vehicles[m]
                if not v then
                    v = { model = m, lastSeen = now, bbAt = -math.huge }
                    vehicles[m] = v
                end
                v.lastSeen = now
                v.name = m:GetAttribute("DisplayName") or m.Name
                v.health = tonumber(m:GetAttribute("Health")) or 0
                v.maxHealth = tonumber(m:GetAttribute("MaxHealth")) or 1
                v.driverId = tonumber(m:GetAttribute("DriverUserId")) or 0
                v.destroyed = m:GetAttribute("Destroyed") == true
                local primary = m.PrimaryPart or m:FindFirstChild("Chassis")
                if primary ~= v.primary or now - v.bbAt >= 2 then
                    v.primary = primary
                    v.bbAt = now
                    v.bbRel, v.bbSize = nil, nil
                    if primary and primary.Parent then
                        local ok, cf, size = pcall(function() return m:GetBoundingBox() end)
                        if ok and cf and size then
                            v.bbRel = primary.CFrame:ToObjectSpace(cf)
                            v.bbSize = size
                        end
                    end
                end
            end
        end
    end
    for m, v in pairs(vehicles) do
        if now - v.lastSeen > 1.2 or not m.Parent then
            destroyVehKit(v.draw)
            vehicles[m] = nil
        end
    end
end


-- ─────────────────────────────────────────────────────────────────── rendering ──
-- Writing a Drawing property crosses into C++ and costs far more than a Lua table
-- compare, so every visibility flag and vector is cached and only written on change.

-- Visibility cache: writes .Visible only when the wanted state flips.
local function kitVis(v, slot, obj, on)
    if obj == nil then return false end
    local vis = v.vis
    if on then
        if not vis[slot] then
            vis[slot] = true
            obj.Visible = true
        end
        return true
    end
    if vis[slot] then
        vis[slot] = false
        obj.Visible = false
    end
    return false
end

-- Vector2 write cache: v[slot] holds the last written { x, y }.
local function setVec(v, slot, obj, prop, x, y)
    local c = v[slot]
    if c then
        if c.x == x and c.y == y then return end
        c.x, c.y = x, y
    else
        c = { x = x, y = y }
        v[slot] = c
    end
    obj[prop] = Vector2.new(x, y)
end

-- Scalar property write cache (strings, colours, text).
local function setScalar(v, slot, obj, prop, val)
    if v[slot] == val then return end
    v[slot] = val
    obj[prop] = val
end

local SKEL_IDS = { 1, 3, 4, 5, 6 } -- head, left arm, right arm, left leg, right leg
local SK_ON = { "sk1", "sk2", "sk3", "sk4", "sk5" }

local function renderEnemy(e, cam, now, vp, center, camPos, camMoved)
    local kit = e.draw
    local hum = e.hum
    local alive = (not e.elim) and hum ~= nil and hum.Health > 0 and hum.Parent ~= nil
    local espOn = cfg.espEnabled == true
    local chamOn = cfg.chamEnabled == true
    local show = (espOn or chamOn) and alive
    if show and cfg.espTeamCheck and localTeam ~= nil and e.team == localTeam then show = false end

    local refPart = e.head or e.torso or e.root
    local distM = 0
    if show and refPart then
        distM = (refPart.Position - camPos).Magnitude * METERS_PER_STUD
        if distM > cfg.espMaxDist then show = false end
    else
        show = false
    end

    -- Per-part projection cache: re-project only when the camera moved or a part's
    -- CFrame changed. Rects are reused in place (e.rects[i]).
    local parts, rects, cfs = e.parts, e.rects, e.cfs
    local minX, maxX, minY, maxY = math.huge, -math.huge, math.huge, -math.huge
    if show then
        local reuse = e.projOk and not camMoved
        if reuse then
            for i = 1, CHAM_PARTS do
                local p = parts[i]
                if p ~= nil and p.Parent ~= nil then
                    if cfs[i] ~= p.CFrame then reuse = false break end
                elseif cfs[i] ~= nil then
                    reuse = false break
                end
            end
        end
        if reuse then
            for i = 1, CHAM_PARTS do
                local r = rects[i]
                if r.on then
                    if r.minX < minX then minX = r.minX end
                    if r.maxX > maxX then maxX = r.maxX end
                    if r.minY < minY then minY = r.minY end
                    if r.maxY > maxY then maxY = r.maxY end
                end
            end
            if minX == math.huge then show = false end
        else
            e.projOk = false
            local okAll, any = true, false
            for i = 1, CHAM_PARTS do
                local p = parts[i]
                local r = rects[i]
                if p ~= nil and p.Parent ~= nil then
                    local cf = p.CFrame
                    cfs[i] = cf
                    if not projectPart(cf, p.Size * 0.5, r, cam) then
                        r.on = false
                        okAll = false
                        break
                    end
                    r.on = true
                    any = true
                    if r.minX < minX then minX = r.minX end
                    if r.maxX > maxX then maxX = r.maxX end
                    if r.minY < minY then minY = r.minY end
                    if r.maxY > maxY then maxY = r.maxY end
                else
                    cfs[i] = nil
                    r.on = false
                end
            end
            if okAll and any then
                e.projOk = true
            else
                show = false
            end
        end
        if show and (maxX < -30 or minX > vp.X + 30 or maxY < -30 or minY > vp.Y + 30) then
            show = false
        end
    end

    if not show then
        if kit then hideEnemyKit(kit) end
        return
    end

    if not kit then
        kit = acquireEnemyKit()
        e.draw = kit
    elseif kit.hidden then
        kit.hidden = false
    end
    local d = kit.draw
    local v = kit.v

    local visKnown = cfg.espVisCheck == true
    local col = visKnown and (e.vis and C("espExposed") or C("espOccluded")) or C("espNeutral")
    if v.col ~= col then
        v.col = col
        if d.box then d.box.Color = col end
        if d.tracer then d.tracer.Color = col end
        if d.name then d.name.Color = col end
        if d.head then d.head.Color = col end
        for i = 1, 5 do
            local ln = d.skel[i]
            if ln then ln.Color = col end
        end
    end

    -- chams: filled silhouette quad per body part, drawn below the ESP strokes
    local chamCol = (visKnown and not e.vis) and C("chamOccluded") or C("chamExposed")
    local drawCham = chamOn and (cfg.chamThroughWalls == true or not visKnown or e.vis)
    local alpha = cfg.chamTransparency
    for i = 1, CHAM_PARTS do
        local r = rects[i]
        if drawCham and r.on then
            setQuad(d.cham[i], r, chamCol, alpha)
        else
            setQuad(d.cham[i], nil, chamCol, alpha)
        end
    end

    local x, y = minX, minY
    local w = math.max(maxX - minX, 1)
    local h = math.max(maxY - minY, 1)
    local cx = x + w * 0.5

    -- box
    if kitVis(v, "box", d.box, espOn and cfg.espBoxes == true) then
        setVec(v, "boxPos", d.box, "Position", x, y)
        setVec(v, "boxSize", d.box, "Size", w, h)
    end

    -- health bar (left of box, anchored bottom)
    local hbOn = espOn and cfg.espHealth == true and hum ~= nil
    if kitVis(v, "hbBg", d.hbBg, hbOn) then
        local bx = x - 6
        setVec(v, "hbBgPos", d.hbBg, "Position", bx, y)
        setVec(v, "hbBgSize", d.hbBg, "Size", 3, h)
        local pct = math.clamp(hum.Health / math.max(hum.MaxHealth, 1), 0, 1)
        if kitVis(v, "hbFg", d.hbFg, pct > 0) then
            local hcol = healthColor(pct)
            if v.hbCol ~= hcol then
                v.hbCol = hcol
                d.hbFg.Color = hcol
            end
            setVec(v, "hbFgPos", d.hbFg, "Position", bx, y + h * (1 - pct))
            setVec(v, "hbFgSize", d.hbFg, "Size", 3, math.max(h * pct, 1))
        end
    else
        kitVis(v, "hbFg", d.hbFg, false)
    end

    -- name
    if kitVis(v, "name", d.name, espOn and cfg.espNames == true) then
        setScalar(v, "nameText", d.name, "Text", tostring(e.disp or e.model.Name))
        setVec(v, "namePos", d.name, "Position", cx, y - 10)
    end

    -- distance
    if kitVis(v, "dist", d.dist, espOn and cfg.espDistance == true) then
        local dm = math.floor(distM + 0.5)
        if v.distInt ~= dm then
            v.distInt = dm
            d.dist.Text = string.format("%dm", dm)
        end
        setVec(v, "distPos", d.dist, "Position", cx, y + h + 9)
        setScalar(v, "distCol", d.dist, "Color", C("espText"))
    end

    -- tracer from bottom-centre
    if kitVis(v, "tracer", d.tracer, espOn and cfg.espTracers == true) then
        setVec(v, "trFrom", d.tracer, "From", center.X, vp.Y)
        setVec(v, "trTo", d.tracer, "To", cx, y + h)
    end

    -- head dot (centre of the projected head rect; no extra raycast/projection)
    local r1 = rects[1]
    if kitVis(v, "head", d.head, espOn and cfg.espHeadDot == true and parts[1] ~= nil and r1.on == true) then
        setVec(v, "headPos", d.head, "Position", (r1.minX + r1.maxX) * 0.5, (r1.minY + r1.maxY) * 0.5)
    end

    -- skeleton: torso rect centre to head/arms/legs rect centres
    local r2 = rects[2]
    local skelOn = espOn and cfg.espSkeleton == true and parts[2] ~= nil and r2.on == true
    if skelOn then
        local tx = (r2.minX + r2.maxX) * 0.5
        local ty = (r2.minY + r2.maxY) * 0.5
        local sf, st = v.skFrom, v.skTo
        if not sf then
            sf, st = {}, {}
            v.skFrom, v.skTo = sf, st
        end
        for i = 1, 5 do
            local ln = d.skel[i]
            local idx = SKEL_IDS[i]
            local r = rects[idx]
            local on = ln ~= nil and parts[idx] ~= nil and r.on == true
            if kitVis(v, SK_ON[i], ln, on) then
                local px = (r.minX + r.maxX) * 0.5
                local py = (r.minY + r.maxY) * 0.5
                local cf = sf[i]
                if not cf then cf = { x = 0, y = 0 }; sf[i] = cf end
                if cf.x ~= tx or cf.y ~= ty then
                    cf.x, cf.y = tx, ty
                    ln.From = Vector2.new(tx, ty)
                end
                local ct = st[i]
                if not ct then ct = { x = 0, y = 0 }; st[i] = ct end
                if ct.x ~= px or ct.y ~= py then
                    ct.x, ct.y = px, py
                    ln.To = Vector2.new(px, py)
                end
            end
        end
    else
        for i = 1, 5 do
            kitVis(v, SK_ON[i], d.skel[i], false)
        end
    end
end

-- Items are rendered in slices (ITEM_SLICE per frame, rotating) so a dense loot
-- field costs a bounded number of projections per frame. Text / position / colour
-- writes are cached per item.
local function renderItems(cam, vp, camPos)
    local n = #itemArr
    if itemArrDirty then
        itemArrDirty = false
        n = 0
        for _, it in pairs(items) do
            n += 1
            itemArr[n] = it
        end
        for i = n + 1, #itemArr do itemArr[i] = nil end
    end
    if n == 0 then return end
    if cfg.itemEsp ~= true then
        for i = 1, n do
            local it = itemArr[i]
            if it.shown then
                it.shown = false
                if it.label then it.label.Visible = false end
            end
        end
        return
    end
    local count = n > ITEM_SLICE and ITEM_SLICE or n
    local cur = itemCursor
    if cur >= n then cur = 0 end
    local last = cur + count
    if last > n then last = n end
    itemCursor = last >= n and 0 or last
    local maxDist = cfg.itemMaxDist
    local vpX, vpY = vp.X, vp.Y
    for idx = cur + 1, last do
        local it = itemArr[idx]
        local part = it.part
        local show = part ~= nil and part.Parent ~= nil and cfg[CAT_FLAG[it.cat] or "itemCatOther"] == true
        local posX, posY, distM
        if show then
            local world = part.Position + Vector3.new(0, 0.7, 0)
            local sp = cam:WorldToViewportPoint(world)
            if sp.Z <= 0 then
                show = false
            else
                distM = (world - camPos).Magnitude * METERS_PER_STUD
                posX, posY = sp.X, sp.Y
                if distM > maxDist or posX < -60 or posX > vpX + 60 or posY < -40 or posY > vpY + 40 then
                    show = false
                end
            end
        end
        if show then
            local label = it.label
            if not label then
                label = newDraw("Text")
                if label then
                    label.Size = 13
                    label.Font = Drawing.Fonts.UI
                    label.Center = false
                    label.Outline = true
                    label.OutlineColor = COL.black
                    it.label = label
                end
            end
            if label then
                local dm = math.floor(distM + 0.5)
                if it.dInt ~= dm then
                    it.dInt = dm
                    label.Text = string.format("%s [%dm]", it.name, dm)
                end
                local lx, ly = posX + 8, posY - 7
                if it.px ~= lx or it.py ~= ly then
                    it.px, it.py = lx, ly
                    label.Position = Vector2.new(lx, ly)
                end
                local col = C(CAT_COLOR_KEY[it.cat] or "itemOther")
                if it.ckey ~= col then
                    it.ckey = col
                    label.Color = col
                end
                if not it.shown then
                    it.shown = true
                    label.Visible = true
                end
            end
        elseif it.shown then
            it.shown = false
            if it.label then it.label.Visible = false end
        end
    end
end

-- Vehicle bounding box = primary.CFrame * v.bbRel (cached in scanVehicles); projection
-- is skipped while the camera and the box transform are unchanged.
local function renderVehicles(cam, vp, camPos, camMoved)
    local vehOn = cfg.vehEsp == true
    for m, v in pairs(vehicles) do
        local kit = v.draw
        local primary = v.primary
        local show = vehOn and primary ~= nil and primary.Parent ~= nil and m.Parent ~= nil and v.bbRel ~= nil
        local distM = 0
        if show then
            distM = (primary.Position - camPos).Magnitude * METERS_PER_STUD
            if distM > cfg.vehMaxDist then show = false end
        end
        local rect = v.rect
        if not rect then rect = {}; v.rect = rect end
        if show then
            local pcf = primary.CFrame
            local reuse = v.projOk == true and not camMoved
                and v.projPrimary == pcf and v.projSize == v.bbSize and v.projRel == v.bbRel
            if reuse then
                -- cached rect still valid
            else
                v.projOk = false
                local cf = pcf * v.bbRel
                if projectPart(cf, v.bbSize * 0.5, rect, cam) then
                    v.projOk = true
                    v.projPrimary, v.projSize, v.projRel = pcf, v.bbSize, v.bbRel
                else
                    show = false
                end
            end
            if show and (rect.maxX < -40 or rect.minX > vp.X + 40 or rect.maxY < -40 or rect.minY > vp.Y + 40) then
                show = false
            end
        end

        if not show then
            if kit then hideVehKit(kit) end
        else
            if not kit then
                kit = createVehKit()
                v.draw = kit
            elseif kit.hidden then
                kit.hidden = false
            end
            local d = kit.draw
            local kv = kit.v
            local col
            if v.destroyed then
                col = C("vehDestroyed")
            elseif v.driverId ~= 0 then
                col = C("vehOccupied")
            else
                col = C("vehEmpty")
            end
            local x, y = rect.minX, rect.minY
            local w = math.max(rect.maxX - rect.minX, 1)
            local h = math.max(rect.maxY - rect.minY, 1)
            local cx = x + w * 0.5

            if kv.col ~= col then
                kv.col = col
                if d.box then d.box.Color = col end
                if d.name then d.name.Color = col end
            end
            if kitVis(kv, "box", d.box, true) then
                setVec(kv, "boxPos", d.box, "Position", x, y)
                setVec(kv, "boxSize", d.box, "Size", w, h)
            end
            if kitVis(kv, "name", d.name, true) then
                setScalar(kv, "nameText", d.name, "Text", tostring(v.name or m.Name))
                setVec(kv, "namePos", d.name, "Position", cx, y - 10)
            end
            if kitVis(kv, "dist", d.dist, true) then
                local dm = math.floor(distM + 0.5)
                if kv.distInt ~= dm then
                    kv.distInt = dm
                    d.dist.Text = string.format("%dm", dm)
                end
                setVec(kv, "distPos", d.dist, "Position", cx, y + h + 9)
                setScalar(kv, "distCol", d.dist, "Color", C("espText"))
            end
            if kitVis(kv, "driver", d.driver, cfg.vehDriver == true) then
                local driverText = "Empty"
                if v.driverId ~= 0 then
                    local plr = Players:GetPlayerByUserId(v.driverId)
                    driverText = plr and plr.DisplayName or ("User " .. tostring(v.driverId))
                end
                setScalar(kv, "drvText", d.driver, "Text", "Driver: " .. driverText)
                setVec(kv, "drvPos", d.driver, "Position", cx, y + h + 23)
                setScalar(kv, "drvCol", d.driver, "Color", v.driverId ~= 0 and C("vehOccupied") or C("espText"))
            end
            if kitVis(kv, "hbBg", d.hbBg, cfg.vehHealth == true) then
                local pct = math.clamp((v.health or 0) / math.max(v.maxHealth or 1, 1), 0, 1)
                local bx = x - 6
                setVec(kv, "hbBgPos", d.hbBg, "Position", bx, y)
                setVec(kv, "hbBgSize", d.hbBg, "Size", 3, h)
                if kitVis(kv, "hbFg", d.hbFg, pct > 0) then
                    local hcol = healthColor(pct)
                    if kv.hbCol ~= hcol then
                        kv.hbCol = hcol
                        d.hbFg.Color = hcol
                    end
                    setVec(kv, "hbFgPos", d.hbFg, "Position", bx, y + h * (1 - pct))
                    setVec(kv, "hbFgSize", d.hbFg, "Size", 3, math.max(h * pct, 1))
                end
            else
                kitVis(kv, "hbFg", d.hbFg, false)
            end
        end
    end
end

-- ─────────────────────────────────────────────────────────────────────────── aim ──
local fovCircle = newDraw("Circle")
if fovCircle then
    fovCircle.Filled = false
    fovCircle.Thickness = 1.5
    fovCircle.Color = C("aimFovRing")
    fovCircle.Transparency = 0.35
    fovCircle.Visible = false
end
local aimLine = newDraw("Line")
if aimLine then
    aimLine.Thickness = 1.5
    aimLine.Color = C("aimFovRing")
    aimLine.Visible = false
end
local aimPointCircle = newDraw("Circle")
if aimPointCircle then
    aimPointCircle.Filled = false
    aimPointCircle.Thickness = 1.5
    aimPointCircle.Color = C("aimFovRing")
    aimPointCircle.Visible = false
end
local aimPointDot = newDraw("Circle")
if aimPointDot then
    aimPointDot.Filled = true
    aimPointDot.Radius = 2
    aimPointDot.Color = C("aimDot")
    aimPointDot.Visible = false
end

local aimToggled = false
local aimAccX, aimAccY = 0, 0
local currentTarget = nil -- { e, part, partName, world, screen, distM, pix, health }
local currentTargetActive = false

-- Trigger bot state: one native press held for TRIGGER_HOLD_S, then released.
local TRIGGER_COOLDOWN = 0.12
local TRIGGER_HOLD_S = 0.04
local triggerHeld = false
local triggerReleaseAt = nil
local triggerSince = nil
local triggerTarget = nil
local triggerLast = -math.huge
local triggerCount = 0

local function releaseTrigger()
    if triggerHeld then
        if type(mouse1release) == "function" then pcall(mouse1release) end
        triggerHeld = false
    end
    triggerReleaseAt = nil
    triggerSince = nil
    triggerTarget = nil
end

local menuOpen = false -- forward declaration (set by menu section)

local function aimKeyHeld()
    local mode = cfg.aimKeyMode
    if mode == "Always" then return true end
    if mode == "Hold RMB" then return UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) end
    if mode == "Toggle RMB" then return aimToggled end
    return false
end

local AIM_PART_KEYS = {
    ["Head"] = "head",
    ["Torso"] = "torso",
    ["Root"] = "root",
    ["Left Arm"] = "la",
    ["Right Arm"] = "ra",
    ["Left Leg"] = "ll",
    ["Right Leg"] = "rl",
}
local AIM_PART_ORDER = { "Head", "Torso", "Root", "Left Arm", "Right Arm", "Left Leg", "Right Leg" }

-- Projects one body part with prediction / drop compensation into the reusable
-- `out` slot. Returns nil when the part is missing, beyond aimMaxDist, behind the
-- camera, or outside the FOV radius.
local function aimCandidate(e, part, partName, cam, center, localVel, speedStuds, camPos, out)
    if part == nil or part.Parent == nil then return nil end
    local world = part.Position
    local distStuds = (world - camPos).Magnitude
    local distM = distStuds * METERS_PER_STUD
    if distM > cfg.aimMaxDist then return nil end
    local t = distStuds / speedStuds
    if cfg.aimPrediction then
        world = world + (part.AssemblyLinearVelocity - localVel) * t
    end
    if cfg.aimDrop then
        world = world + Vector3.new(0, 0.5 * WEAPON_GRAVITY * t * t * cfg.aimDropMult, 0)
    end
    local sp = cam:WorldToViewportPoint(world)
    if sp.Z <= 0 then return nil end
    local sx, sy = sp.X, sp.Y
    local dx, dy = sx - center.X, sy - center.Y
    local pix = math.sqrt(dx * dx + dy * dy)
    if pix > cfg.aimFov then return nil end
    out.e = e
    out.part = part
    out.partName = partName
    out.world = world
    out.screenX = sx
    out.screenY = sy
    out.distM = distM
    out.pix = pix
    out.health = e.hum.Health
    return out
end

-- Best-first target search: score every on-screen candidate first, sort by the
-- configured priority, then raycast wall checks in that order until one is visible.
-- Sticky target is evaluated first. Candidate tables are pooled per enemy so a scan
-- allocates nothing after warm-up.
local aimPicks = {}
local function aimByPix(a, b)
    return a.pix < b.pix
end

local function findAimTarget(cam, center)
    local camPos = cam.CFrame.Position
    local origin = camPos
    if cfg.aimThirdPerson and localHead and localHead.Parent then
        origin = localHead.Position
    end
    local localVel = Vector3.zero
    if localRoot and localRoot.Parent then
        localVel = localRoot.AssemblyLinearVelocity
    end
    local speedStuds = math.max(cfg.aimBulletSpeed, 1) * STUDS_PER_METER
    local auto = cfg.aimPart == "Auto"
    local fixedKey = AIM_PART_KEYS[cfg.aimPart] or "head"
    local priority = cfg.aimPriority
    local teamCheck = cfg.aimTeamCheck == true and localTeam ~= nil
    local ffCheck = cfg.aimIgnoreForceField == true
    local stickyE = (cfg.aimSticky == true and currentTarget ~= nil) and currentTarget.e or nil
    local stickySeen = false
    local picks, np = aimPicks, 0
    local partCount = #AIM_PART_ORDER
    -- Hard cap on visibility raycasts per call so a full server stays smooth.
    local wallBudget = 24

    for _, e in pairs(enemies) do
        local hum = e.hum
        if (not e.elim) and hum ~= nil and hum.Health > 0 and hum.Parent ~= nil
            and not (teamCheck and e.team == localTeam)
            and not (ffCheck and e.ff) then
            local sub = e.aimCands
            if not sub then sub = {}; e.aimCands = sub end
            local pool = e.aimPool
            if not pool then pool = {}; e.aimPool = pool end
            local n = 0
            if auto then
                for idx = 1, partCount do
                    local slot = pool[idx]
                    if not slot then slot = {}; pool[idx] = slot end
                    local name = AIM_PART_ORDER[idx]
                    local c = aimCandidate(e, e[AIM_PART_KEYS[name]], name, cam, center, localVel, speedStuds, camPos, slot)
                    if c then
                        n += 1
                        sub[n] = c
                    end
                end
            else
                local part = e[fixedKey]
                if part == nil and fixedKey == "head" then part = e.torso
                elseif part == nil and fixedKey == "torso" then part = e.head end
                local slot = pool[1]
                if not slot then slot = {}; pool[1] = slot end
                local c = aimCandidate(e, part, cfg.aimPart, cam, center, localVel, speedStuds, camPos, slot)
                if c then
                    n = 1
                    sub[1] = c
                end
            end
            sub[n + 1] = nil
            if n > 1 then table.sort(sub, aimByPix) end
            if n > 0 then
                if stickyE ~= nil and stickyE == e then
                    stickySeen = true
                else
                    local chosen = sub[1]
                    local score
                    if priority == "Distance" then score = chosen.distM
                    elseif priority == "Lowest Health" then score = chosen.health
                    else score = chosen.pix end
                    np += 1
                    local pick = picks[np]
                    if not pick then pick = {}; picks[np] = pick end
                    pick.cands = sub
                    pick.e = e
                    pick.score = score
                    pick.pix = chosen.pix
                end
            end
        end
    end

    local wallCheck = cfg.aimWallCheck == true
    if stickySeen then
        local sc = stickyE.aimCands
        if not wallCheck then return sc[1] end
        for i = 1, #sc do
            if wallBudget <= 0 then break end
            wallBudget -= 1
            if not rayBlocked(origin, sc[i].world, stickyE.model) then return sc[i] end
        end
    end
    if np == 0 then return nil end
    if np > 1 then
        table.sort(picks, function(a, b)
            if a.score ~= b.score then return a.score < b.score end
            return a.pix < b.pix
        end)
    end
    if not wallCheck then return picks[1].cands[1] end
    for i = 1, np do
        local cands = picks[i].cands
        if cands ~= nil then
            local model = picks[i].e.model
            for j = 1, #cands do
                if wallBudget <= 0 then return nil end
                wallBudget -= 1
                local c = cands[j]
                if not rayBlocked(origin, c.world, model) then return c end
            end
        end
    end
    return nil
end

local AIM_DEADZONE_PX = 0.75
local IDLE_SCAN_INTERVAL = 0.1 -- idle target refresh cadence; live scan runs every frame
local lastIdleScan = -math.huge
local aimSens = 50
local aimVertMul = 1
local aimInvertY = false
local aimSettingsAt = -math.huge

-- Pull the player's live look settings; same keys CameraClientService.sens()/readDelta() read.
local function refreshAimSettings(now)
    if now - aimSettingsAt < 0.25 then return end
    aimSettingsAt = now
    if not hasGameSettings then return end
    local ok, sens, vmul, inv = pcall(function()
        local s = tonumber(settingsSvc.get("Sensitivity")) or 50
        if settingsSvc.get("UniversalSensitivity") == false and cameraSvc and type(cameraSvc.getMode) == "function" then
            local mode = cameraSvc.getMode()
            if mode == "Aim" then
                s = tonumber(settingsSvc.get("SensAim")) or s
            elseif mode == "FPP" then
                s = tonumber(settingsSvc.get("SensFPP")) or s
            elseif mode == "Free" then
                s = tonumber(settingsSvc.get("SensFreeLook")) or s
            end
        end
        return s, tonumber(settingsSvc.get("VerticalMultiplier")) or 1, settingsSvc.get("InvertY") == true
    end)
    if ok then
        aimSens = math.clamp(sens, 1, 100)
        aimVertMul = (vmul > 0.05) and vmul or 1
        aimInvertY = inv == true
    end
end

-- Degrees of camera rotation per mouse pixel for the current FOV, aspect and sensitivity.
-- Mirrors CameraClientService.sens(): BaseDegPerPixel * (Sens/50) * clamp(tan(vFov/2) /
-- (tan(rad(80)/2) / min(aspect, 16/9)), 0.02, 1.5).
local function degPerMousePx(cam, vp)
    local fov = tonumber(cam.FieldOfView) or 70
    local aspect = math.clamp(vp.X / math.max(vp.Y, 1), 0.01, CAM_REF_MAX_ASPECT)
    local tanHalf = math.tan(math.rad(fov) * 0.5)
    local refTanHalf = math.tan(math.rad(CAM_REF_HFOV_DEG) * 0.5) / aspect
    local factor = math.clamp(tanHalf / math.max(refTanHalf, 1e-4), 0.02, 1.5)
    return CAM_BASE_DEG_PER_PX * (aimSens / 50) * factor
end

local function focusReady()
    return isrbxactive() and UIS:GetFocusedTextBox() == nil
end

local function updateAim(cam, center, dt, vp)
    local now = os.clock()
    local canScan = (cfg.aimEnabled == true or cfg.triggerEnabled == true) and not menuOpen
    local target = nil
    local keyHeld = false
    if canScan then
        keyHeld = aimKeyHeld()
        -- live scan every frame only when the aim key / trigger path can act now;
        -- otherwise refresh the highlight target at IDLE_SCAN_INTERVAL (10 Hz)
        local live = (cfg.aimEnabled == true and keyHeld)
            or (cfg.triggerEnabled == true and (cfg.triggerOnlyAim ~= true or keyHeld))
        if live or (now - lastIdleScan) >= IDLE_SCAN_INTERVAL then
            lastIdleScan = now
            target = findAimTarget(cam, center)
            currentTarget = target
        else
            target = currentTarget
            if target ~= nil then
                local e = target.e
                local hum = e.hum
                if hum == nil or hum.Health <= 0 or hum.Parent == nil or e.elim or enemies[e.model] ~= e then
                    target = nil
                    currentTarget = nil
                end
            end
        end
    else
        currentTarget = nil
    end

    -- Aim assist (mouse nudge) follows the aim key; trigger bot fires on its own.
    local active = cfg.aimEnabled == true and target ~= nil and keyHeld
    if active and cfg.aimRequireFocus and not focusReady() then active = false end
    currentTargetActive = active

    if active then
        refreshAimSettings(now)
        local dx = target.screenX - center.X
        local dy = target.screenY - center.Y
        local sensPx = degPerMousePx(cam, vp)
        if math.abs(dx) <= AIM_DEADZONE_PX and math.abs(dy) <= AIM_DEADZONE_PX then
            aimAccX, aimAccY = 0, 0
        else
            local halfX = math.max(vp.X * 0.5, 1)
            local halfY = math.max(vp.Y * 0.5, 1)
            local tanHalfV = math.tan(math.rad(cam.FieldOfView) * 0.5)
            local tanHalfH = tanHalfV * (vp.X / math.max(vp.Y, 1))
            -- screen-pixel error -> angles at the viewport edge -> game mouse pixels
            local angX = math.deg(math.atan((dx / halfX) * tanHalfH))
            local angY = math.deg(math.atan((dy / halfY) * tanHalfV))
            local moveX = angX / math.max(sensPx, 1e-4)
            local moveY = angY / math.max(sensPx * aimVertMul, 1e-4)
            if aimInvertY then moveY = -moveY end
            local sdt = math.min(math.max(dt, 0), 0.05)
            local alpha = 1 - math.exp(-sdt * 60 * math.clamp(cfg.aimSmooth, 0.01, 1))
            aimAccX += moveX * alpha
            aimAccY += moveY * alpha
            local ix = aimAccX >= 0 and math.floor(aimAccX) or math.ceil(aimAccX)
            local iy = aimAccY >= 0 and math.floor(aimAccY) or math.ceil(aimAccY)
            if ix ~= 0 or iy ~= 0 then
                aimAccX -= ix
                aimAccY -= iy
                if type(mousemoverel) == "function" then
                    pcall(mousemoverel, ix, iy)
                end
            end
        end
    else
        aimAccX, aimAccY = 0, 0
    end

    -- Trigger Bot: dwell inside triggerRadius, optional aim-key gate, cooldown, then
    -- one native left click. A held press is released after TRIGGER_HOLD_S.
    if triggerHeld and triggerReleaseAt ~= nil and now >= triggerReleaseAt then
        if type(mouse1release) == "function" then pcall(mouse1release) end
        triggerHeld = false
        triggerReleaseAt = nil
    end
    local tFire = cfg.triggerEnabled == true and not menuOpen and target ~= nil
    if tFire then
        local tdx, tdy = target.screenX - center.X, target.screenY - center.Y
        if math.sqrt(tdx * tdx + tdy * tdy) > cfg.triggerRadius then tFire = false end
    end
    if tFire and cfg.aimRequireFocus and not focusReady() then tFire = false end
    if tFire and cfg.triggerOnlyAim and not keyHeld then tFire = false end
    if tFire then
        if triggerSince == nil or triggerTarget ~= target.e then
            triggerSince = now
            triggerTarget = target.e
        end
        local dwell = math.clamp(tonumber(cfg.triggerDelay) or 0, 0, 300) / 1000
        local userHolding = UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton1)
        if not triggerHeld and not userHolding
            and (now - triggerSince) >= dwell
            and (now - triggerLast) >= TRIGGER_COOLDOWN then
            local fired = false
            if type(mouse1press) == "function" then
                pcall(mouse1press)
                triggerHeld = true
                triggerReleaseAt = now + TRIGGER_HOLD_S
                fired = true
            elseif type(mouse1click) == "function" then
                pcall(mouse1click)
                fired = true
            end
            if fired then
                triggerLast = now
                triggerCount += 1
            end
        end
    else
        triggerSince = nil
        triggerTarget = nil
    end

    if fovCircle then
        fovCircle.Position = center
        fovCircle.Radius = cfg.aimFov
        fovCircle.Color = C("aimFovRing")
        fovCircle.Visible = canScan and cfg.aimFovCircle == true
    end

    if target ~= nil and canScan then
        local scr = Vector2.new(target.screenX, target.screenY)
        local col = active and C("aimFovRing") or C("aimLineIdle")
        if aimLine then
            aimLine.From = center
            aimLine.To = scr
            aimLine.Color = col
            aimLine.Transparency = active and 0 or 0.35
            aimLine.Visible = true
        end
        if aimPointCircle then
            aimPointCircle.Position = scr
            aimPointCircle.Radius = 7
            aimPointCircle.Color = col
            aimPointCircle.Visible = true
        end
        if aimPointDot then
            aimPointDot.Position = scr
            aimPointDot.Color = C("aimDot")
            aimPointDot.Visible = true
        end
    else
        if aimLine then aimLine.Visible = false end
        if aimPointCircle then aimPointCircle.Visible = false end
        if aimPointDot then aimPointDot.Visible = false end
    end
end


-- ──────────────────────────────────────────────────────────────── menu (GUI) ──
local UI_BG, UI_SIDEBAR, UI_ROW, UI_TRACK, UI_ACCENT, UI_TEXT, UI_MUTED, UI_BORDER
local UI_DARK_TEXT = Color3.fromRGB(6, 16, 11)
local UI_FONT = Enum.Font.Gotham
local UI_FONT_MED = Enum.Font.GothamMedium
local UI_FONT_BOLD = Enum.Font.GothamBold

local function refreshUITheme()
    UI_BG = C("uiBg")
    UI_SIDEBAR = C("uiSidebar")
    UI_ROW = C("uiRow")
    UI_TRACK = C("uiTrack")
    UI_ACCENT = C("uiAccent")
    UI_TEXT = C("uiText")
    UI_MUTED = C("uiMuted")
    UI_BORDER = C("uiBorder")
end
refreshUITheme()

local guiParent = nil
do
    local ok, res = pcall(gethui)
    if ok and res then guiParent = res end
    if not guiParent then
        local ok2, cg = pcall(function() return game:GetService("CoreGui") end)
        if ok2 and cg then guiParent = cg end
    end
    if not guiParent then guiParent = LP:WaitForChild("PlayerGui") end
end

local root = Instance.new("ScreenGui")
root.Name = "KobaltOverlay"
root.ResetOnSpawn = false
root.IgnoreGuiInset = true
root.DisplayOrder = 1000
root.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
root.Enabled = false
local parentOk = pcall(function() root.Parent = guiParent end)
if not parentOk then root.Parent = LP:WaitForChild("PlayerGui") end

local function mk(class, props, parent)
    local o = Instance.new(class)
    for k, v in pairs(props or {}) do o[k] = v end
    if parent then o.Parent = parent end
    return o
end

local function corner(o, r)
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, r)
    c.Parent = o
    return c
end

local function stroke(o, color, thick)
    local s = Instance.new("UIStroke")
    s.Color = color
    s.Thickness = thick or 1
    s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    s.Parent = o
    return s
end

local PANEL_W, PANEL_H = 720, 528
local SIDEBAR_W = 156
local PANEL_X, PANEL_Y = 168, 54
local CONTENT_W = PANEL_W - PANEL_X - 16 -- 536
local CONTENT_H = PANEL_H - PANEL_Y - 10  -- 464

local initVp = Camera.ViewportSize
if initVp.X < 100 or initVp.Y < 100 then initVp = Vector2.new(800, 599) end
local panelPos = Vector2.new(
    math.clamp(math.floor((initVp.X - PANEL_W) / 2), 0, math.max(initVp.X - PANEL_W, 0)),
    math.clamp(math.floor((initVp.Y - PANEL_H) / 2), 0, math.max(initVp.Y - PANEL_H, 0))
)

local panel = mk("Frame", {
    Name = "Panel",
    Position = UDim2.fromOffset(panelPos.X, panelPos.Y),
    Size = UDim2.fromOffset(PANEL_W, PANEL_H),
    BackgroundColor3 = UI_BG,
    BorderSizePixel = 0,
}, root)
corner(panel, 10)
local panelStroke = stroke(panel, UI_BORDER, 1)

-- title bar
local titleLabel = mk("TextLabel", {
    BackgroundTransparency = 1,
    Position = UDim2.fromOffset(18, 0),
    Size = UDim2.fromOffset(320, 44),
    Font = UI_FONT_BOLD,
    TextSize = 20,
    TextXAlignment = Enum.TextXAlignment.Left,
    RichText = true,
    Text = string.format('<font color="%s">KOBALT</font> <font color="%s">HUB</font>', cfg.uiText, cfg.uiAccent),
}, panel)

local closeBtn = mk("TextLabel", {
    BackgroundColor3 = UI_ROW,
    BorderSizePixel = 0,
    Position = UDim2.fromOffset(PANEL_W - 44, 10),
    Size = UDim2.fromOffset(28, 24),
    Font = UI_FONT_BOLD,
    TextSize = 16,
    TextColor3 = UI_MUTED,
    Text = "x",
}, panel)
corner(closeBtn, 6)

local keyHint = mk("TextLabel", {
    BackgroundTransparency = 1,
    Position = UDim2.fromOffset(PANEL_W - 140, 12),
    Size = UDim2.fromOffset(88, 20),
    Font = UI_FONT,
    TextSize = 12,
    TextColor3 = UI_MUTED,
    TextXAlignment = Enum.TextXAlignment.Right,
    Text = "RightCtrl",
}, panel)

-- sidebar
local sidebar = mk("Frame", {
    BackgroundColor3 = UI_SIDEBAR,
    BorderSizePixel = 0,
    Position = UDim2.fromOffset(0, 44),
    Size = UDim2.fromOffset(SIDEBAR_W, PANEL_H - 44),
}, panel)
corner(sidebar, 10)

local TABS = {
    { id = "Visuals", label = "Visuals" },
    { id = "Items", label = "Items" },
    { id = "Vehicles", label = "Vehicles" },
    { id = "Aim", label = "Aim" },
    { id = "Colors", label = "Colors" },
    { id = "Config", label = "Config" },
}
local activeTab = "Visuals"
local sidebarTabs = {}
local pages = {}
local regions = {}
local updaters = {}

local function updateSidebar()
    for _, t in ipairs(sidebarTabs) do
        local on = t.id == activeTab
        t.frame.BackgroundColor3 = on and UI_ROW or UI_SIDEBAR
        t.label.TextColor3 = on and UI_TEXT or UI_MUTED
        t.bar.Visible = on
    end
end

for i, t in ipairs(TABS) do
    local y = 12 + (i - 1) * 40
    local frame = mk("Frame", {
        BackgroundColor3 = UI_SIDEBAR,
        BorderSizePixel = 0,
        Position = UDim2.fromOffset(10, y),
        Size = UDim2.fromOffset(SIDEBAR_W - 20, 34),
    }, sidebar)
    corner(frame, 6)
    local bar = mk("Frame", {
        BackgroundColor3 = UI_ACCENT,
        BorderSizePixel = 0,
        Position = UDim2.fromOffset(0, 8),
        Size = UDim2.fromOffset(3, 18),
        Visible = false,
    }, frame)
    corner(bar, 2)
    local label = mk("TextLabel", {
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(14, 0),
        Size = UDim2.new(1, -14, 1, 0),
        Font = UI_FONT_MED,
        TextSize = 14,
        TextColor3 = UI_MUTED,
        TextXAlignment = Enum.TextXAlignment.Left,
        Text = t.label,
    }, frame)
    table.insert(sidebarTabs, { id = t.id, frame = frame, label = label, bar = bar, y = y, h = 34 })
end

-- content host
local content = mk("Frame", {
    BackgroundTransparency = 1,
    Position = UDim2.fromOffset(PANEL_X, PANEL_Y),
    Size = UDim2.fromOffset(CONTENT_W, CONTENT_H),
}, panel)

local function setTab(id)
    activeTab = id
    for pid, pg in pairs(pages) do
        pg.Visible = (pid == id)
    end
    updateSidebar()
end

-- row builders -------------------------------------------------------------
local ROW_H = 36
local ROW_STEP = 40

local function makeRow(page, rx, ry, rw)
    local row = mk("Frame", {
        BackgroundColor3 = UI_ROW,
        BorderSizePixel = 0,
        Position = UDim2.fromOffset(rx, ry),
        Size = UDim2.fromOffset(rw, ROW_H),
    }, page)
    corner(row, 6)
    return row
end

local function addToggle(page, tab, key, label, rx, ry, rw)
    local row = makeRow(page, rx, ry, rw)
    mk("TextLabel", {
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(12, 0),
        Size = UDim2.new(1, -66, 1, 0),
        Font = UI_FONT_MED,
        TextSize = 13,
        TextColor3 = UI_TEXT,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
        Text = label,
    }, row)
    local pill = mk("Frame", {
        BackgroundColor3 = UI_TRACK,
        BorderSizePixel = 0,
        Position = UDim2.new(1, -50, 0.5, -10),
        Size = UDim2.fromOffset(38, 20),
    }, row)
    corner(pill, 10)
    local knob = mk("Frame", {
        BackgroundColor3 = UI_TEXT,
        BorderSizePixel = 0,
        Position = UDim2.fromOffset(3, 3),
        Size = UDim2.fromOffset(14, 14),
    }, pill)
    corner(knob, 7)
    local function refresh()
        local on = cfg[key] == true
        pill.BackgroundColor3 = on and UI_ACCENT or UI_TRACK
        knob.Position = UDim2.fromOffset(on and 21 or 3, 3)
        knob.BackgroundColor3 = on and Color3.fromRGB(255, 255, 255) or Color3.fromRGB(200, 208, 204)
    end
    refresh()
    updaters[key] = refresh
    table.insert(regions, { tab = tab, x = rx, y = ry, w = rw, h = ROW_H, kind = "toggle", key = key })
end

local function addSlider(page, tab, key, label, min, max, step, fmt, rx, ry, rw)
    local row = makeRow(page, rx, ry, rw)
    mk("TextLabel", {
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(12, 3),
        Size = UDim2.new(1, -80, 0, 16),
        Font = UI_FONT_MED,
        TextSize = 12,
        TextColor3 = UI_TEXT,
        TextXAlignment = Enum.TextXAlignment.Left,
        Text = label,
    }, row)
    local valueLabel = mk("TextLabel", {
        BackgroundTransparency = 1,
        Position = UDim2.new(1, -72, 0, 3),
        Size = UDim2.fromOffset(60, 16),
        Font = UI_FONT_BOLD,
        TextSize = 12,
        TextColor3 = UI_ACCENT,
        TextXAlignment = Enum.TextXAlignment.Right,
        Text = "",
    }, row)
    local trackW = rw - 24
    local track = mk("Frame", {
        BackgroundColor3 = UI_TRACK,
        BorderSizePixel = 0,
        Position = UDim2.fromOffset(12, 25),
        Size = UDim2.fromOffset(trackW, 4),
    }, row)
    corner(track, 2)
    local fill = mk("Frame", {
        BackgroundColor3 = UI_ACCENT,
        BorderSizePixel = 0,
        Position = UDim2.fromOffset(0, 0),
        Size = UDim2.fromOffset(0, 4),
    }, track)
    corner(fill, 2)
    local knob = mk("Frame", {
        BackgroundColor3 = Color3.fromRGB(255, 255, 255),
        BorderSizePixel = 0,
        Position = UDim2.fromOffset(0, 0),
        Size = UDim2.fromOffset(10, 10),
        ZIndex = 2,
    }, track)
    corner(knob, 5)
    local function refresh()
        local v = tonumber(cfg[key]) or min
        local pct = math.clamp((v - min) / (max - min), 0, 1)
        local px = math.floor(trackW * pct)
        fill.Size = UDim2.fromOffset(px, 4)
        knob.Position = UDim2.fromOffset(px - 5, -3)
        valueLabel.Text = fmt(v)
    end
    refresh()
    updaters[key] = refresh
    table.insert(regions, {
        tab = tab, x = rx, y = ry, w = rw, h = ROW_H, kind = "slider", key = key,
        min = min, max = max, step = step, trackX = 12, trackW = trackW,
    })
end

local function addSelector(page, tab, key, label, options, rx, ry, rw)
    local row = makeRow(page, rx, ry, rw)
    mk("TextLabel", {
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(12, 0),
        Size = UDim2.fromOffset(84, ROW_H),
        Font = UI_FONT_MED,
        TextSize = 12,
        TextColor3 = UI_TEXT,
        TextXAlignment = Enum.TextXAlignment.Left,
        Text = label,
    }, row)
    local n = #options
    local segW = math.min(60, math.floor((rw - 12 - 84 - 8) / n))
    local totalW = segW * n
    local sx = rw - 8 - totalW
    local segs = {}
    for i, opt in ipairs(options) do
        local seg = mk("Frame", {
            BackgroundColor3 = UI_TRACK,
            BorderSizePixel = 0,
            Position = UDim2.fromOffset(sx + (i - 1) * segW, 9),
            Size = UDim2.fromOffset(segW - 2, 18),
        }, row)
        corner(seg, 4)
        local lbl = mk("TextLabel", {
            BackgroundTransparency = 1,
            Size = UDim2.fromScale(1, 1),
            Font = UI_FONT_MED,
            TextSize = 11,
            TextColor3 = UI_MUTED,
            Text = opt,
        }, seg)
        segs[i] = { seg = seg, lbl = lbl, opt = opt }
        table.insert(regions, {
            tab = tab, x = rx + sx + (i - 1) * segW, y = ry + 9, w = segW - 2, h = 18,
            kind = "select", key = key, value = opt,
        })
    end
    local function refresh()
        local cur = cfg[key]
        for _, s in ipairs(segs) do
            local on = s.opt == cur
            s.seg.BackgroundColor3 = on and UI_ACCENT or UI_TRACK
            s.lbl.TextColor3 = on and UI_DARK_TEXT or UI_MUTED
        end
    end
    refresh()
    updaters[key] = refresh
end

-- Click-to-cycle row: the whole row is a hit target that advances cfg[key] to the
-- next option. Used where a segmented selector would not fit (Target Part, Priority).
local function addCycle(page, tab, key, label, options, rx, ry, rw)
    local row = makeRow(page, rx, ry, rw)
    mk("TextLabel", {
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(12, 0),
        Size = UDim2.fromOffset(rw - 160, ROW_H),
        Font = UI_FONT_MED,
        TextSize = 12,
        TextColor3 = UI_TEXT,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
        Text = label,
    }, row)
    local pill = mk("Frame", {
        BackgroundColor3 = UI_TRACK,
        BorderSizePixel = 0,
        Position = UDim2.new(1, -148, 0.5, -10),
        Size = UDim2.fromOffset(140, 20),
    }, row)
    corner(pill, 5)
    mk("TextLabel", {
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(6, 0),
        Size = UDim2.fromOffset(12, 20),
        Font = UI_FONT_BOLD,
        TextSize = 12,
        TextColor3 = UI_MUTED,
        Text = "<",
    }, pill)
    local valueLabel = mk("TextLabel", {
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(18, 0),
        Size = UDim2.fromOffset(104, 20),
        Font = UI_FONT_MED,
        TextSize = 12,
        TextColor3 = UI_ACCENT,
        TextTruncate = Enum.TextTruncate.AtEnd,
        Text = "",
    }, pill)
    mk("TextLabel", {
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(122, 0),
        Size = UDim2.fromOffset(12, 20),
        Font = UI_FONT_BOLD,
        TextSize = 12,
        TextColor3 = UI_MUTED,
        Text = ">",
    }, pill)
    local function refresh()
        local cur = cfg[key]
        local shown = options[1]
        for _, o in ipairs(options) do
            if o == cur then shown = o break end
        end
        valueLabel.Text = tostring(shown)
    end
    refresh()
    updaters[key] = refresh
    table.insert(regions, {
        tab = tab, x = rx, y = ry, w = rw, h = ROW_H, kind = "cycle", key = key, values = options,
    })
end

local function addButton(page, tab, label, rx, ry, rw, rh, primary, onClick)
    local btn = mk("Frame", {
        BackgroundColor3 = primary and UI_ACCENT or UI_ROW,
        BorderSizePixel = 0,
        Position = UDim2.fromOffset(rx, ry),
        Size = UDim2.fromOffset(rw, rh),
    }, page)
    corner(btn, 6)
    if not primary then stroke(btn, UI_BORDER, 1) end
    mk("TextLabel", {
        BackgroundTransparency = 1,
        Size = UDim2.fromScale(1, 1),
        Font = UI_FONT_BOLD,
        TextSize = 13,
        TextColor3 = primary and UI_DARK_TEXT or UI_TEXT,
        Text = label,
    }, btn)
    table.insert(regions, { tab = tab, x = rx, y = ry, w = rw, h = rh, kind = "button", fn = onClick })
end

local function addLabel(page, text, rx, ry, rw, rh, color, size)
    return mk("TextLabel", {
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(rx, ry),
        Size = UDim2.fromOffset(rw, rh),
        Font = UI_FONT,
        TextSize = size or 12,
        TextColor3 = color or UI_MUTED,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Top,
        TextWrapped = true,
        RichText = true,
        Text = text,
    }, page)
end

-- page assembly ------------------------------------------------------------
-- Visuals: ESP + Chams in two 256 px columns (colX 0 / 268, rows of 40 px, 11 rows
-- max in the 464 px content area). Cham controls live here, not on their own tab.
local COL_X2 = { 0, 268 }
local COL_W2 = 256

local function ROW_Y2(i)
    return (i - 1) * ROW_STEP
end

local function buildVisuals(page)
    local cx1, cx2, cw = COL_X2[1], COL_X2[2], COL_W2
    -- column 1: ESP Master + enemy ESP elements + max distance
    addToggle(page, "Visuals", "espEnabled", "ESP Master", cx1, ROW_Y2(1), cw)
    addToggle(page, "Visuals", "espBoxes", "Boxes", cx1, ROW_Y2(2), cw)
    addToggle(page, "Visuals", "espHealth", "Health Bars", cx1, ROW_Y2(3), cw)
    addToggle(page, "Visuals", "espSkeleton", "Skeleton", cx1, ROW_Y2(4), cw)
    addToggle(page, "Visuals", "espNames", "Names", cx1, ROW_Y2(5), cw)
    addToggle(page, "Visuals", "espDistance", "Distance", cx1, ROW_Y2(6), cw)
    addToggle(page, "Visuals", "espTracers", "Tracers", cx1, ROW_Y2(7), cw)
    addSlider(page, "Visuals", "espMaxDist", "Max Distance (m)", 50, 1000, 10, function(v)
        return string.format("%dm", math.floor(v + 0.5))
    end, cx1, ROW_Y2(8), cw)
    -- column 2: remaining ESP toggles + Chams block
    addToggle(page, "Visuals", "espHeadDot", "Head Dot", cx2, ROW_Y2(1), cw)
    addToggle(page, "Visuals", "espVisCheck", "Visibility Check", cx2, ROW_Y2(2), cw)
    addToggle(page, "Visuals", "espTeamCheck", "Team Check", cx2, ROW_Y2(3), cw)
    addToggle(page, "Visuals", "chamEnabled", "Chams", cx2, ROW_Y2(4), cw)
    addToggle(page, "Visuals", "chamThroughWalls", "Through Walls", cx2, ROW_Y2(5), cw)
    addSlider(page, "Visuals", "chamTransparency", "Cham Transparency", 0.1, 0.9, 0.05, function(v)
        return string.format("%.2f", v)
    end, cx2, ROW_Y2(6), cw)
    -- footnote: one info block under both columns (col 1 ends at 316, col 2 at 236)
    local exposedHex = cfg.espExposed
    local occludedHex = cfg.espOccluded
    addLabel(page,
        "<font color=\"" .. exposedHex .. "\">Exposed</font> = clear line of sight, "
        .. "<font color=\"" .. occludedHex .. "\">occluded</font> = blocked by cover.\n"
        .. "Chams fills each enemy body part (head, torso, arms, legs) with a\n"
        .. "translucent quad drawn under the ESP strokes and shows through walls.\n"
        .. "Cham Exposed / Cham Occluded colours are on the Colors tab. Chams runs\n"
        .. "with ESP Master off and shares Team Check + Max Distance (m).",
        0, 330, CONTENT_W, 126, UI_MUTED, 12)
end

local function buildItems(page)
    local rows = {
        { "toggle", "itemEsp", "Item ESP" },
        { "toggle", "itemCatWeapons", "Weapons" },
        { "toggle", "itemCatAmmo", "Ammo" },
        { "toggle", "itemCatAttach", "Attachments" },
        { "toggle", "itemCatArmor", "Armor & Backpacks" },
        { "toggle", "itemCatMedical", "Medical" },
        { "toggle", "itemCatThrow", "Throwables" },
        { "toggle", "itemCatOther", "Other" },
    }
    for i, r in ipairs(rows) do
        addToggle(page, "Items", r[2], r[3], 0, (i - 1) * ROW_STEP, CONTENT_W)
    end
    addSlider(page, "Items", "itemMaxDist", "Max Distance (m)", 10, 300, 5, function(v)
        return string.format("%dm", math.floor(v + 0.5))
    end, 0, #rows * ROW_STEP, CONTENT_W)
end

local function buildVehicles(page)
    local rows = {
        { "toggle", "vehEsp", "Vehicle ESP (amber = occupied, green = empty, red = destroyed)" },
        { "toggle", "vehDriver", "Show Driver" },
        { "toggle", "vehHealth", "Health Bars" },
    }
    for i, r in ipairs(rows) do
        addToggle(page, "Vehicles", r[2], r[3], 0, (i - 1) * ROW_STEP, CONTENT_W)
    end
    addSlider(page, "Vehicles", "vehMaxDist", "Max Distance (m)", 50, 1000, 10, function(v)
        return string.format("%dm", math.floor(v + 0.5))
    end, 0, #rows * ROW_STEP, CONTENT_W)
end

-- Aim: two 256 px columns, 11 rows each (last row ends at y = 436 < 464).
local function buildAim(page)
    local cx1, cx2, cw = COL_X2[1], COL_X2[2], COL_W2
    local y = ROW_Y2
    -- column 1: aim assist core, target selection, ballistics
    addToggle(page, "Aim", "aimEnabled", "Aim Assist", cx1, y(1), cw)
    addSelector(page, "Aim", "aimKeyMode", "Aim Key", SELECTOR.aimKeyMode, cx1, y(2), cw)
    addSlider(page, "Aim", "aimSmooth", "Smoothness", 0.05, 1.0, 0.01, function(v)
        return string.format("%.2f", v)
    end, cx1, y(3), cw)
    addSlider(page, "Aim", "aimFov", "FOV Radius", 20, 400, 5, function(v)
        return string.format("%dpx", math.floor(v + 0.5))
    end, cx1, y(4), cw)
    addSlider(page, "Aim", "aimMaxDist", "Max Distance", 50, 1000, 10, function(v)
        return string.format("%dm", math.floor(v + 0.5))
    end, cx1, y(5), cw)
    addCycle(page, "Aim", "aimPart", "Target Part", SELECTOR.aimPart, cx1, y(6), cw)
    addCycle(page, "Aim", "aimPriority", "Priority", SELECTOR.aimPriority, cx1, y(7), cw)
    addToggle(page, "Aim", "aimSticky", "Sticky Target", cx1, y(8), cw)
    addToggle(page, "Aim", "aimPrediction", "Prediction", cx1, y(9), cw)
    addSlider(page, "Aim", "aimBulletSpeed", "Bullet Speed (m/s)", 300, 1000, 10, function(v)
        return string.format("%d", math.floor(v + 0.5))
    end, cx1, y(10), cw)
    addToggle(page, "Aim", "aimDrop", "Bullet Drop Helper", cx1, y(11), cw)

    -- column 2: drop tuning, checks, FOV circle, Trigger Bot block
    addSlider(page, "Aim", "aimDropMult", "Drop Multiplier", 0.5, 3.0, 0.1, function(v)
        return string.format("%.1f", v)
    end, cx2, y(1), cw)
    addToggle(page, "Aim", "aimWallCheck", "Wall Check", cx2, y(2), cw)
    addToggle(page, "Aim", "aimTeamCheck", "Team Check", cx2, y(3), cw)
    addToggle(page, "Aim", "aimThirdPerson", "3rd Person Mode", cx2, y(4), cw)
    addToggle(page, "Aim", "aimIgnoreForceField", "Ignore ForceField", cx2, y(5), cw)
    addToggle(page, "Aim", "aimRequireFocus", "Require Focus", cx2, y(6), cw)
    addToggle(page, "Aim", "aimFovCircle", "FOV Circle", cx2, y(7), cw)
    addToggle(page, "Aim", "triggerEnabled", "Trigger Bot", cx2, y(8), cw)
    addToggle(page, "Aim", "triggerOnlyAim", "Only With Aim Key", cx2, y(9), cw)
    addSlider(page, "Aim", "triggerRadius", "Trigger Radius", 1, 30, 1, function(v)
        return string.format("%dpx", math.floor(v + 0.5))
    end, cx2, y(10), cw)
    addSlider(page, "Aim", "triggerDelay", "Trigger Delay", 0, 300, 10, function(v)
        return string.format("%dms", math.floor(v + 0.5))
    end, cx2, y(11), cw)
end

-- colors page ----------------------------------------------------------------
local selectedColorKey = "espExposed"
local editorRefs = nil
local themeDirty = false

local function colorLabel(key)
    for _, def in ipairs(COLOR_DEFS) do
        if def.key == key then return def.label end
    end
    return key
end

local function rgbOf(key)
    local c = parseHex(cfg[key]) or parseHex(COLOR_DEFAULTS[key]) or Color3.fromRGB(255, 255, 255)
    return math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5), c
end

local function buildColors(page)
    editorRefs = nil
    if not COLOR_DEFAULTS[selectedColorKey] then selectedColorKey = "espExposed" end
    local key = selectedColorKey
    local r, g, b, base = rgbOf(key)
    local vals = { R = r, G = g, B = b }

    -- editor card
    local card = mk("Frame", {
        BackgroundColor3 = UI_ROW,
        BorderSizePixel = 0,
        Position = UDim2.fromOffset(0, 0),
        Size = UDim2.fromOffset(CONTENT_W, 104),
    }, page)
    corner(card, 6)
    stroke(card, UI_BORDER, 1)
    local swatch = mk("Frame", {
        BackgroundColor3 = base,
        BorderSizePixel = 0,
        Position = UDim2.fromOffset(12, 14),
        Size = UDim2.fromOffset(64, 64),
    }, card)
    corner(swatch, 8)
    stroke(swatch, UI_BORDER, 1)
    mk("TextLabel", {
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(88, 8),
        Size = UDim2.fromOffset(300, 18),
        Font = UI_FONT_BOLD,
        TextSize = 14,
        TextColor3 = UI_TEXT,
        TextXAlignment = Enum.TextXAlignment.Left,
        Text = colorLabel(key),
    }, card)
    local hexLabel = mk("TextLabel", {
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(88, 27),
        Size = UDim2.fromOffset(120, 16),
        Font = UI_FONT_MED,
        TextSize = 13,
        TextColor3 = UI_ACCENT,
        TextXAlignment = Enum.TextXAlignment.Left,
        Text = string.format("#%02X%02X%02X", r, g, b),
    }, card)
    mk("TextLabel", {
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(210, 27),
        Size = UDim2.fromOffset(300, 16),
        Font = UI_FONT,
        TextSize = 11,
        TextColor3 = UI_MUTED,
        TextXAlignment = Enum.TextXAlignment.Left,
        Text = "Pick a swatch below, drag R / G / B to edit.",
    }, card)
    editorRefs = { swatch = swatch, hex = hexLabel }

    local chNames = { "R", "G", "B" }
    local colW = 132
    for i, ch in ipairs(chNames) do
        local cx = 88 + (i - 1) * 146
        local lbl = mk("TextLabel", {
            BackgroundTransparency = 1,
            Position = UDim2.fromOffset(cx, 48),
            Size = UDim2.fromOffset(colW, 16),
            Font = UI_FONT_MED,
            TextSize = 12,
            TextColor3 = UI_TEXT,
            TextXAlignment = Enum.TextXAlignment.Left,
            Text = ch .. "  " .. tostring(vals[ch]),
        }, card)
        local track = mk("Frame", {
            BackgroundColor3 = UI_TRACK,
            BorderSizePixel = 0,
            Position = UDim2.fromOffset(cx, 72),
            Size = UDim2.fromOffset(colW, 4),
        }, card)
        corner(track, 2)
        local fill = mk("Frame", {
            BackgroundColor3 = UI_ACCENT,
            BorderSizePixel = 0,
            Position = UDim2.fromOffset(0, 0),
            Size = UDim2.fromOffset(0, 4),
        }, track)
        corner(fill, 2)
        local knob = mk("Frame", {
            BackgroundColor3 = Color3.fromRGB(255, 255, 255),
            BorderSizePixel = 0,
            Position = UDim2.fromOffset(0, -3),
            Size = UDim2.fromOffset(10, 10),
            ZIndex = 2,
        }, track)
        corner(knob, 5)
        local function refresh()
            local rr, gg, bb = rgbOf(key)
            local v = ch == "R" and rr or (ch == "G" and gg or bb)
            local px = math.floor(colW * (v / 255))
            fill.Size = UDim2.fromOffset(px, 4)
            knob.Position = UDim2.fromOffset(px - 5, -3)
            lbl.Text = ch .. "  " .. tostring(v)
            if editorRefs then
                editorRefs.hex.Text = cfg[key]
                editorRefs.swatch.BackgroundColor3 = C(key)
            end
        end
        refresh()
        updaters["ch:" .. ch] = refresh
        table.insert(regions, {
            tab = "Colors", x = cx, y = 60, w = colW, h = 22, kind = "channel",
            key = key, ch = ch, min = 0, max = 255, step = 1,
            trackX = cx, trackW = colW,
        })
    end

    -- swatch grid: 2 columns, 22 px rows (29 colours -> 15 rows, ends at y = 440)
    local cellW, cellH, stepY = 264, 20, 22
    local gridY = 112
    for i, def in ipairs(COLOR_DEFS) do
        local gx = ((i - 1) % 2) * (cellW + 8)
        local gy = gridY + math.floor((i - 1) / 2) * stepY
        local row = mk("Frame", {
            BackgroundColor3 = UI_ROW,
            BorderSizePixel = 0,
            Position = UDim2.fromOffset(gx, gy),
            Size = UDim2.fromOffset(cellW, cellH),
        }, page)
        corner(row, 6)
        if def.key == key then stroke(row, UI_ACCENT, 1) end
        local sw = mk("Frame", {
            BackgroundColor3 = C(def.key),
            BorderSizePixel = 0,
            Position = UDim2.fromOffset(6, 3),
            Size = UDim2.fromOffset(14, 14),
        }, row)
        corner(sw, 3)
        mk("TextLabel", {
            BackgroundTransparency = 1,
            Position = UDim2.fromOffset(26, 0),
            Size = UDim2.fromOffset(150, cellH),
            Font = UI_FONT_MED,
            TextSize = 11,
            TextColor3 = (def.key == key) and UI_TEXT or UI_MUTED,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
            Text = def.label,
        }, row)
        mk("TextLabel", {
            BackgroundTransparency = 1,
            Position = UDim2.fromOffset(176, 0),
            Size = UDim2.fromOffset(cellW - 182, cellH),
            Font = UI_FONT,
            TextSize = 10,
            TextColor3 = UI_MUTED,
            TextXAlignment = Enum.TextXAlignment.Right,
            Text = cfg[def.key],
        }, row)
        table.insert(regions, {
            tab = "Colors", x = gx, y = gy, w = cellW, h = cellH,
            kind = "colorSelect", key = def.key,
        })
    end
end

local lastStatus = nil
local rebuildUI
local setMenu

local function buildConfig(page)
    local statusLabel = addLabel(page, "", 0, 144, CONTENT_W, 24, UI_ACCENT, 13)
    statusLabel.Text = lastStatus or ("Config file: " .. CONFIG_FILE)

    addButton(page, "Config", "Save Config", 0, 0, 256, 38, true, function()
        local ok, err = saveConfig()
        lastStatus = ok and ("Saved -> " .. CONFIG_FILE) or ("Save failed: " .. tostring(err))
        statusLabel.Text = lastStatus
        statusLabel.TextColor3 = ok and UI_ACCENT or C("espOccluded")
    end)
    addButton(page, "Config", "Load Config", 0, 48, 256, 38, false, function()
        local ok = loadConfig()
        lastStatus = ok and ("Loaded <- " .. CONFIG_FILE) or "Load failed: no valid config file"
        applyTheme()
    end)
    addButton(page, "Config", "Reset Defaults", 0, 96, 256, 38, false, function()
        applyConfig(nil)
        lastStatus = "Defaults restored"
        applyTheme()
    end)

    addLabel(page,
        "<font color=\"" .. cfg.uiText .. "\">Keybinds</font>\n"
        .. "RightCtrl  -  open / close this menu\n"
        .. "RMB  -  aim key when Aim Key is Hold RMB / Toggle RMB\n"
        .. "Colors tab  -  click a swatch, drag R / G / B, live overlay updates\n"
        .. "Visuals tab  -  ESP + Chams (through-walls toggle, transparency)\n"
        .. "Aim tab  -  Target Part / Priority cycle on click, Sticky Target, Trigger Bot\n\n"
        .. "<font color=\"" .. cfg.uiText .. "\">How it works</font>\n"
        .. "Read-only overlay (Drawing + ScreenGui). Aim assist only nudges the native mouse\n"
        .. "and Trigger Bot fires native mouse1; no remotes are fired, nothing is written.\n"
        .. "ESP visibility: exposed / occluded use their own palette colours.\n"
        .. "Config (including every colour) is stored as JSON in (" .. CONFIG_FILE .. ").",
        0, 180, CONTENT_W, 240, UI_MUTED, 12)
end

rebuildUI = function()
    table.clear(regions)
    table.clear(updaters)
    for _, pg in pairs(pages) do pg:Destroy() end
    table.clear(pages)
    for _, t in ipairs(TABS) do
        local page = mk("Frame", {
            BackgroundTransparency = 1,
            Position = UDim2.fromOffset(0, 0),
            Size = UDim2.fromOffset(CONTENT_W, CONTENT_H),
            Visible = false,
        }, content)
        pages[t.id] = page
        if t.id == "Visuals" then buildVisuals(page)
        elseif t.id == "Items" then buildItems(page)
        elseif t.id == "Vehicles" then buildVehicles(page)
        elseif t.id == "Aim" then buildAim(page)
        elseif t.id == "Colors" then buildColors(page)
        elseif t.id == "Config" then buildConfig(page)
        end
    end
    setTab(activeTab)
end

-- Re-reads cfg colours into the UI locals, repaints the static frame, then
-- rebuilds the tab pages so every control picks up the new palette.
function applyTheme()
    refreshUITheme()
    panel.BackgroundColor3 = UI_BG
    if panelStroke then panelStroke.Color = UI_BORDER end
    titleLabel.Text = string.format('<font color="%s">KOBALT</font> <font color="%s">HUB</font>', cfg.uiText, cfg.uiAccent)
    closeBtn.BackgroundColor3 = UI_ROW
    closeBtn.TextColor3 = UI_MUTED
    keyHint.TextColor3 = UI_MUTED
    sidebar.BackgroundColor3 = UI_SIDEBAR
    updateSidebar()
    rebuildUI()
    themeDirty = false
end

-- cursor frame + input -------------------------------------------------------
local cursorFrame = mk("Frame", {
    Name = "Cursor",
    BackgroundColor3 = Color3.fromRGB(255, 255, 255),
    BorderSizePixel = 0,
    Position = UDim2.fromOffset(-50, -50),
    Size = UDim2.fromOffset(10, 10),
    ZIndex = 50,
    Visible = false,
}, root)
corner(cursorFrame, 5)
stroke(cursorFrame, Color3.fromRGB(0, 0, 0), 1)

local dragging = nil
local sliderDrag = nil
local channelDrag = nil

local function cursorPos()
    return UIS:GetMouseLocation()
end

local function applySlider(reg, absX)
    local rel = absX - (panelPos.X + PANEL_X) - reg.trackX
    local pct = math.clamp(rel / reg.trackW, 0, 1)
    local raw = reg.min + (reg.max - reg.min) * pct
    local v = math.floor(raw / reg.step + 0.5) * reg.step
    v = math.clamp(v, reg.min, reg.max)
    v = tonumber(string.format("%.4f", v))
    if cfg[reg.key] ~= v then
        cfg[reg.key] = v
        local up = updaters[reg.key]
        if up then up() end
    end
end

-- Channel slider for the Colors tab: writes an #RRGGBB string into cfg[key].
local function applyChannel(reg, absX)
    local rel = absX - (panelPos.X + PANEL_X) - reg.trackX
    local pct = math.clamp(rel / reg.trackW, 0, 1)
    local val = math.floor(pct * 255 + 0.5)
    local key = reg.key
    local r, g, b = rgbOf(key)
    if reg.ch == "R" then r = val elseif reg.ch == "G" then g = val else b = val end
    local hex = rgbToHex(r, g, b)
    if cfg[key] ~= hex then
        cfg[key] = hex
        themeDirty = true
    end
    local up = updaters["ch:" .. reg.ch]
    if up then up() end
end

local function handlePressAt(cx, cy)
    local px, py = cx - panelPos.X, cy - panelPos.Y
    -- close button
    if px >= PANEL_W - 44 and px <= PANEL_W - 16 and py >= 10 and py <= 34 then
        setMenu(false)
        return
    end
    -- title bar drag
    if px >= 0 and px <= PANEL_W - 150 and py >= 0 and py <= 44 then
        dragging = { dx = cx - panelPos.X, dy = cy - panelPos.Y }
        return
    end
    -- sidebar tabs
    if px >= 0 and px <= SIDEBAR_W and py >= 44 then
        local ry = py - 44
        for _, t in ipairs(sidebarTabs) do
            if ry >= t.y and ry <= t.y + t.h then
                setTab(t.id)
                return
            end
        end
        return
    end
    -- content rows
    if px >= PANEL_X and py >= PANEL_Y then
        local rx, ry = px - PANEL_X, py - PANEL_Y
        if rx > CONTENT_W or ry > CONTENT_H then return end
        for _, reg in ipairs(regions) do
            if reg.tab == activeTab
                and rx >= reg.x and rx <= reg.x + reg.w
                and ry >= reg.y and ry <= reg.y + reg.h then
                if reg.kind == "toggle" then
                    cfg[reg.key] = not cfg[reg.key]
                    local up = updaters[reg.key]
                    if up then up() end
                elseif reg.kind == "select" then
                    cfg[reg.key] = reg.value
                    local up = updaters[reg.key]
                    if up then up() end
                elseif reg.kind == "cycle" then
                    local opts = reg.values
                    local idx = 1
                    for i, o in ipairs(opts) do
                        if o == cfg[reg.key] then idx = i break end
                    end
                    cfg[reg.key] = opts[(idx % #opts) + 1]
                    local up = updaters[reg.key]
                    if up then up() end
                elseif reg.kind == "slider" then
                    sliderDrag = reg
                    applySlider(reg, cx)
                elseif reg.kind == "channel" then
                    channelDrag = reg
                    applyChannel(reg, cx)
                elseif reg.kind == "colorSelect" then
                    selectedColorKey = reg.key
                    rebuildUI()
                elseif reg.kind == "button" then
                    reg.fn()
                end
                return
            end
        end
    end
end

local function setGameCursor(open)
    if hasNativeCursor then
        local ok = pcall(cameraSvc.setCursorUnlocked, MENU_CURSOR_KEY, open == true)
        if ok then return true end
    end
    return false
end
-- clear a stale unlock key left by a crashed prior VM in the same DataModel
setGameCursor(false)

setMenu = function(open)
    menuOpen = open == true
    root.Enabled = menuOpen
    local native = setGameCursor(menuOpen)
    if menuOpen then
        sliderDrag = nil
        channelDrag = nil
        dragging = nil
        releaseTrigger()
        activeTab = activeTab or "Visuals"
        setTab(activeTab)
        local cur = cursorPos()
        cursorFrame.Position = UDim2.fromOffset(cur.X - 5, cur.Y - 5)
        cursorFrame.Visible = true
        if not native then
            pcall(function()
                UIS.MouseBehavior = Enum.MouseBehavior.Default
                UIS.MouseIconEnabled = true
            end)
        end
    else
        sliderDrag = nil
        channelDrag = nil
        dragging = nil
        if themeDirty then applyTheme() end
        cursorFrame.Visible = false
        aimToggled = false
        if not native then
            pcall(function()
                UIS.MouseBehavior = Enum.MouseBehavior.LockCenter
                UIS.MouseIconEnabled = false
            end)
        end
    end
end

rebuildUI()


-- ───────────────────────────────────────────────────────────────── main loop ──
local CAMERA_PRIORITY = Enum.RenderPriority.Camera.Value + 1
local scanAcc = 0
local warnedErr = false
local VIS_INTERVAL = 0.15 -- per-enemy visibility ray refresh cadence
local VIS_BUDGET = 8      -- max visibility raycasts per frame
local lastCamCF, lastCamFov, lastVpX, lastVpY = nil, nil, nil, nil
local stepMs, stepPeak, stepCount = 0, 0, 0

local function step(dt)
    local t0 = os.clock()
    local now = t0
    local cam = workspace.CurrentCamera
    if not cam then return end
    Camera = cam
    local vp = cam.ViewportSize
    if vp.X <= 0 or vp.Y <= 0 then return end
    local center = Vector2.new(vp.X * 0.5, vp.Y * 0.5)
    local camCF = cam.CFrame
    local camFov = cam.FieldOfView

    if menuOpen then
        -- with the native unlock key the game's own applyMouse frees the cursor every frame
        if not hasNativeCursor then
            if UIS.MouseBehavior ~= Enum.MouseBehavior.Default then
                UIS.MouseBehavior = Enum.MouseBehavior.Default
            end
            if not UIS.MouseIconEnabled then
                UIS.MouseIconEnabled = true
            end
        end
        local cur = UIS:GetMouseLocation()
        cursorFrame.Position = UDim2.fromOffset(cur.X - 5, cur.Y - 5)
        cursorFrame.Visible = true
        if UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) then
            if dragging then
                local px = math.clamp(cur.X - dragging.dx, -PANEL_W + 140, math.max(vp.X - 140, 0))
                local py = math.clamp(cur.Y - dragging.dy, 0, math.max(vp.Y - 44, 0))
                panelPos = Vector2.new(px, py)
                panel.Position = UDim2.fromOffset(px, py)
            elseif sliderDrag then
                applySlider(sliderDrag, cur.X)
            elseif channelDrag then
                applyChannel(channelDrag, cur.X)
            end
        else
            dragging = nil
            sliderDrag = nil
            channelDrag = nil
            if themeDirty then applyTheme() end
        end
    elseif cursorFrame.Visible then
        cursorFrame.Visible = false
    end

    scanAcc += dt
    if scanAcc >= 0.4 then
        scanAcc = 0
        refreshLocal()
        refreshRayExclude()
        scanEnemies(now)
        scanItems(now)
        scanVehicles(now)
    end

    local camPos = camCF.Position
    -- camera change flag gates the per-part / per-vehicle projection caches
    local camMoved = lastCamCF ~= camCF or lastCamFov ~= camFov or lastVpX ~= vp.X or lastVpY ~= vp.Y
    if camMoved then
        lastCamCF, lastCamFov, lastVpX, lastVpY = camCF, camFov, vp.X, vp.Y
    end

    -- visibility raycasts: staggered cadence + per-frame budget, in-range alive enemies only
    if (cfg.espEnabled == true or cfg.chamEnabled == true) and cfg.espVisCheck == true then
        local budget = VIS_BUDGET
        for _, e in pairs(enemies) do
            if budget <= 0 then break end
            local hum = e.hum
            if hum ~= nil and hum.Health > 0 and not e.elim and e.torso ~= nil and e.torso.Parent ~= nil
                and now - e.visAt >= VIS_INTERVAL then
                local distM = (e.torso.Position - camPos).Magnitude * METERS_PER_STUD
                if distM <= cfg.espMaxDist then
                    budget -= 1
                    e.vis = not rayBlocked(camPos, e.torso.Position, e.model)
                    e.visAt = now
                end
            end
        end
    end

    for _, e in pairs(enemies) do
        renderEnemy(e, cam, now, vp, center, camPos, camMoved)
    end
    renderItems(cam, vp, camPos)
    renderVehicles(cam, vp, camPos, camMoved)

    updateAim(cam, center, dt, vp)
    local el = (os.clock() - t0) * 1000
    stepMs = stepMs + (el - stepMs) * 0.05
    if el > stepPeak then stepPeak = el end
    stepCount += 1
end

local function onRender(dt)
    local ok, err = pcall(step, dt)
    if not ok and not warnedErr then
        warnedErr = true
        warn("[KobaltHub] render error: " .. tostring(err))
    end
end

refreshLocal()
refreshRayExclude()
scanEnemies(os.clock())
scanItems(os.clock())
scanVehicles(os.clock())

RunService:BindToRenderStep("KobaltHub_Render", CAMERA_PRIORITY, onRender)

bind(UIS.InputBegan, function(input, gameProcessed)
    local ut = input.UserInputType
    if ut == Enum.UserInputType.Keyboard and input.KeyCode == Enum.KeyCode.RightControl then
        setMenu(not menuOpen)
        return
    end
    if menuOpen then
        if ut == Enum.UserInputType.MouseButton1 then
            local cur = cursorPos()
            handlePressAt(cur.X, cur.Y)
        end
        return
    end
    if ut == Enum.UserInputType.MouseButton2 and cfg.aimKeyMode == "Toggle RMB" then
        aimToggled = not aimToggled
    end
end)

-- ────────────────────────────────────────────────────────────────── teardown ──
local cleanup
local api
local cleaned = false

cleanup = function()
    if cleaned then return end
    cleaned = true
    pcall(releaseTrigger)
    pcall(RunService.UnbindFromRenderStep, RunService, "KobaltHub_Render")
    for _, c in ipairs(conns) do
        pcall(function() c:Disconnect() end)
    end
    table.clear(conns)
    for _, e in pairs(enemies) do
        if e.draw then destroyEnemyKit(e.draw) end
    end
    table.clear(enemies)
    for _, kit in ipairs(kitPool) do destroyEnemyKit(kit) end
    table.clear(kitPool)
    for _, it in pairs(items) do
        killDraw(it.label)
    end
    table.clear(items)
    table.clear(itemArr)
    for _, v in pairs(vehicles) do
        destroyVehKit(v.draw)
    end
    table.clear(vehicles)
    aimPicks = {}
    killDraw(fovCircle)
    killDraw(aimLine)
    killDraw(aimPointCircle)
    killDraw(aimPointDot)
    fovCircle, aimLine, aimPointCircle, aimPointDot = nil, nil, nil, nil
    for obj in pairs(allDraw) do
        pcall(function() obj:Remove() end)
    end
    table.clear(allDraw)
    pcall(function() root:Destroy() end)
    local wasOpen = menuOpen
    if menuOpen then
        menuOpen = false
    end
    setGameCursor(false)
    if wasOpen then
        pcall(function() UIS.MouseBehavior = Enum.MouseBehavior.Default end)
        pcall(function() UIS.MouseIconEnabled = true end)
    end
    local env = getgenv()
    if rawget(env, "KobaltHub") == api then env.KobaltHub = nil end
    if rawget(env, "__KobaltHubCleanup") == cleanup then env.__KobaltHubCleanup = nil end
end

-- ─────────────────────────────────────────────────────────────────────── API ──
local function count(t)
    local n = 0
    for _ in pairs(t) do n += 1 end
    return n
end

api = {
    cfg = cfg,
    setMenu = function(open, tab)
        if tab then
            activeTab = tab
            rebuildUI()
        end
        setMenu(open)
    end,
    toggleMenu = function() setMenu(not menuOpen) end,
    setTab = function(tab) setTab(tab) end,
    clickAt = function(x, y) handlePressAt(x, y) end,
    getPanelPos = function() return panelPos end,
    setPanelPos = function(x, y)
        panelPos = Vector2.new(x, y)
        panel.Position = UDim2.fromOffset(x, y)
    end,
    layout = function()
        return {
            panelW = PANEL_W, panelH = PANEL_H, panelX = PANEL_X, panelY = PANEL_Y,
            rowH = ROW_H, rowStep = ROW_STEP, contentW = CONTENT_W,
            regions = regions, sidebarTabs = sidebarTabs, activeTab = activeTab,
        }
    end,
    getActiveTab = function() return activeTab end,
    saveConfig = saveConfig,
    loadConfig = function()
        local ok = loadConfig()
        applyTheme()
        return ok
    end,
    resetConfig = function()
        applyConfig(nil)
        applyTheme()
    end,
    isMenuOpen = function() return menuOpen end,
    state = function()
        return {
            menuOpen = menuOpen,
            activeTab = activeTab,
            enemies = count(enemies),
            items = count(items),
            vehicles = count(vehicles),
            drawingObjects = count(allDraw),
            hasTarget = currentTarget ~= nil,
            aimActive = currentTargetActive,
            targetName = currentTarget and (currentTarget.e.disp or currentTarget.e.model.Name) or nil,
            targetPart = currentTarget and currentTarget.partName or nil,
            targetScreen = currentTarget and Vector2.new(currentTarget.screenX, currentTarget.screenY) or nil,
            stepMs = stepMs,
            stepPeak = stepPeak,
            stepCount = stepCount,
            targetDistM = currentTarget and currentTarget.distM or nil,
            aimPart = cfg.aimPart,
            aimPriority = cfg.aimPriority,
            aimSticky = cfg.aimSticky,
            triggerEnabled = cfg.triggerEnabled,
            triggerHeld = triggerHeld,
            triggerCount = triggerCount,
            triggerRadius = cfg.triggerRadius,
            triggerDelay = cfg.triggerDelay,
            aimToggled = aimToggled,
            mouseBehavior = tostring(UIS.MouseBehavior),
            mouseIcon = UIS.MouseIconEnabled,
            panelPos = panelPos,
            nativeCursor = hasNativeCursor,
            gameSens = aimSens,
            gameInvertY = aimInvertY,
            degPerPx = degPerMousePx(Camera, Camera.ViewportSize),
            teleportQueued = teleportQueued,
        }
    end,
    cleanup = cleanup,
}

getgenv().KobaltHub = api
getgenv().__KobaltHubCleanup = cleanup

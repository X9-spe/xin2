--[[ AFK SUITE v3.8 · 三地图专属功能套 · 幽灵之海秒钓 · 冰冻深渊遗物密室 · 补图鉴三模式（轮换/主世界/传奇之海） · 自动出售仅运行期间 · 寻找神秘动物的鱼！ ]]
-- 功能：主世界/传奇之海/冰冻深渊 各一套独立配置(CFG.sets)，首页选择功能套 + 「传送」按钮直达该地图
--       主世界：自动钓鱼(完美25) / 快速钓鱼(删动画) / 双倍气泡 / 自动农场 / 自动出售(多选稀有度) / 自动购买 / 自动锻炼 / 自动孵蛋 / 补图鉴+自动重生
--       传奇之海：钓鱼 / 快速钓鱼 / 出售 / 购买 / 装备 / 锻炼 / 孵蛋
--       冰冻深渊：自动撒网 / 跳过铺网 / 扩大井范围(异地撒网) / 传送卖鱼回井 / 出售数量(100-1000,步进100) / 自动升级钻机 / 遗物自动放密室 / 自动孵蛋
local genv = (getgenv and getgenv()) or _G
if genv.AFK_SUITE and type(genv.AFK_SUITE.destroy) == "function" then pcall(genv.AFK_SUITE.destroy) end
-- 旧版(2.x)可能残留 doNet 钩子：能还原就还原，避免旧闭包继续持有旧配置
do
    local FR = genv.__AFK_FROZEN
    if type(FR) == "table" and FR.holder and FR.orig and FR.slot then
        local ok = pcall(function()
            if type(setupvalue) == "function" then setupvalue(FR.holder, FR.slot, FR.orig)
            elseif debug and debug.setupvalue then debug.setupvalue(FR.holder, FR.slot, FR.orig) end
        end)
        if ok then genv.__AFK_FROZEN = nil end
    end
end
genv.__AFK_FAST_ON = false
genv.__AFK_FAST_NET = false
local alive = true
-- 代号闸门：旧版若在挂载中途报错，destroy 不会被调用、旧常驻循环会残留并互抢 State/配置；每次挂载递增代号，旧循环自动退出
genv.__AFK_GEN = (tonumber(genv.__AFK_GEN) or 0) + 1
local myGen = genv.__AFK_GEN
local fireSafe

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local UIS = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local LP = Players.LocalPlayer
local Config = require(RS.Shared.Config)
local Net = require(LP.PlayerScripts.Client.Net)

-- v3.1：清掉历史残留的 AFK_SUITE_GUI。
-- 旧 destroy 在 Net 调用后的同一恢复步里 gui:Destroy() 会因 capability 受限静默失败，
-- 导致 gethui 里叠着多个旧窗口：点顶层窗口的 × 时 genv.AFK_SUITE 已被置空 → 删不掉、也关不掉功能。
local function sweepGuis()
    local roots = {}
    if type(gethui) == "function" then
        local okh, h = pcall(gethui)
        if okh and h then roots[#roots + 1] = h end
    end
    local okc, cg = pcall(function() return game:GetService("CoreGui") end)
    if okc and cg then roots[#roots + 1] = cg end
    local pg = LP:FindFirstChild("PlayerGui")
    if pg then roots[#roots + 1] = pg end
    for _, root in ipairs(roots) do
        for _, c in ipairs(root:GetChildren()) do
            if c.Name == "AFK_SUITE_GUI" then
                pcall(function() c.Enabled = false end)
                pcall(function() c:Destroy() end)
                pcall(function() if c.Parent then c.Parent = nil end end)
            end
        end
    end
end
-- 旧 destroy 可能刚在同一个恢复步里调过 Net.fire（capability 受限），先让出一帧再扫
for _ = 1, 3 do
    if pcall(sweepGuis) then break end
    task.wait(0.1)
end

-- ============================== 1. 配置（三地图各一套） ==============================
local SET_KEYS = { "world", "legend", "frozen", "ghost" }
local SET_NAME = { world = "主世界", legend = "传奇之海", frozen = "冰冻深渊", ghost = "幽灵之海" }

local function newSet()
    -- v3.1u：默认全部功能关闭（开启脚本后需要手动打开；防挂机内置常开不在开关内）
    return {
        sell = { on = false, mask = 63, interval = 5, batch = 100 },
        equip = { on = false, interval = 1 },
        skip = { on = false },
        fish = { on = false, perfectAt = 0.985, aimFallback = 1.08 },
        fast = { on = false, anim = false, bubble = false },
        store = { on = false },
        luck = { on = false, priority = { "NeptunePearl", "RainbowWorm" } },
        buy = { rod = false, bar = false, bait = false, trails = false, pen = false, baitKeep = 500, every = 1.5 },
        train = { auto = false, double = false },
        hatch = { on = false },
        farm = { on = false, catches = 25, trainFor = 30 },
        frozen = { net = false, netGap = 3.3, drill = false, drillTarget = 2, fastNet = false, placeRelics = false, wideRange = false, hire = false, sanctMode = 0, sanctEvery = 5 },
        misc = { index = false, rebirth = false, rotate = 20, gate = false, gateQi = 2, antiAfk = true, indexMode = 1 },
        -- v3.1u 海钓（world / legend）：on=海上自动抛竿(官方)  fast=秒海钓(远程直连)  auto=自动出海  pick=自动选最佳坐骑
        -- returnFar=TOO FAR 自动回岸重出  cycle=够 cycleN 条回岸补贴再出海  afkResume=AFK 醒来恢复  bubble=双倍气泡  autoOff=岸边/换坐骑自动下座
        sea = { on = false, fast = false, auto = false, pick = false, returnFar = false, cycle = false, cycleN = 10,
            gap = 1.5, fastGap = 0.5, afkResume = false, bubble = false, autoOff = false,
            -- v3.1y 海域传送（骑坐骑时传送到所选海域 X 带）：zoneOn=开启  zoneMask=多选海域位图  zoneCasts=每区抛竿次数
            zoneOn = false, zoneMask = 0, zoneCasts = 10 },
        -- v3.1v 钓区传送（world / legend）：on=开启轮换  mask=多选钓区位图(1..N 对应 Config.Biomes / Legend.Biomes 顺序)  casts=每区抛竿次数
        zone = { on = false, mask = 0, casts = 10 },
        -- v3.2 幽灵之海：秒钓(固定x2幸运) / 自动停续 / 掉落统计 / 自动进出场 / 档位策略 / 效率报告
        ghost = { on = false, maxCatches = 0, stopLegend = true, notify = true, autoEnter = false, autoLeave = false, resumeDelay = 0,
            petOn = false, petEvery = 2 },
    }
end

local SETS = {}
SETS.world = newSet()
SETS.legend = newSet()
do
    -- 传奇之海：只用 钓鱼/出售/购买/装备/锻炼/孵蛋（不做农场、不补图鉴）
    local s = newSet()
    s.farm.on = false
    s.misc.index = false
    s.misc.rebirth = false
    s.frozen.net = false
    s.frozen.drill = false
    SETS.legend = s
end
SETS.frozen = newSet()
do
    local s = SETS.frozen
    s.fish.on = false
    s.fast.on = false
    s.equip.on = false
    s.store.on = false
    s.buy.rod, s.buy.bar, s.buy.bait, s.buy.trails = false, false, false, false
    s.train.auto, s.train.double = false, false
    s.farm.on = false
    s.misc.index = false
    s.misc.rebirth = false
    s.sell = { on = false, mask = 0, interval = 4, batch = 100 }  -- 冰冻深渊：batch = 每次出售数量/自动出售阈值(100..1000)
    s.frozen = { net = true, netGap = 3.3, drill = false, drillTarget = 2, fastNet = true, placeRelics = true, wideRange = true, hire = true, sanctMode = 0, sanctEvery = 5 }
end
-- v3.3 幽灵之海独立套：只有幽灵之海秒钓相关配置（ghost 段），不与三张旧地图共用
SETS.ghost = newSet()

local activeKey = "world"
local CFG = {}
setmetatable(CFG, {
    __index = function(_, k) return SETS[activeKey][k] end,
    __newindex = function(_, k, v) SETS[activeKey][k] = v end,
})
setActive = function(key)
    if SETS[key] then activeKey = key end
end
activeSetKey = function() return activeKey end
getSet = function(key) return SETS[key] or SETS.world end

local CFG_PATH = "afk_suite_cfg.txt"
local function loadCfg()
    local ok, txt = pcall(readfile, CFG_PATH)
    if not ok or type(txt) ~= "string" then return end
    for line in string.gmatch(txt, "[^\r\n]+") do
        local k, v = string.match(line, "^([%w%.]+)=(.*)$")
        if k and v then
            local val = v == "true" and true or (v == "false" and false or tonumber(v) or v)
            local path = {}
            for part in string.gmatch(k, "[^%.]+") do path[#path + 1] = part end
            if #path == 3 and SETS[path[1]] then
                local t = SETS[path[1]]
                for i = 2, #path - 1 do t = t[path[i]]; if type(t) ~= "table" then t = nil break end end
                if t and path[#path] and type(t[path[#path]]) ~= "table" then t[path[#path]] = val end
            end
        end
    end
end
local function saveCfg()
    local out = {}
    for _, sk in ipairs(SET_KEYS) do
        for sec, t in pairs(SETS[sk]) do
            if type(t) == "table" then
                for k, v in pairs(t) do
                    if type(v) == "boolean" or type(v) == "number" then
                        out[#out + 1] = sk .. "." .. sec .. "." .. k .. "=" .. tostring(v)
                    end
                end
            end
        end
    end
    table.sort(out)
    pcall(writefile, CFG_PATH, table.concat(out, "\n"))
end
loadCfg()
-- v3.4 迁移修正：只有老配置（cfg 无 ghost.ghost.* 行）才从 world.ghost.* 搬；已有独立套配置则以 ghost.ghost.* 为准，不被旧值覆盖
;(function()
    local raw = ""
    pcall(function() raw = readfile(CFG_PATH) or "" end)
    if not string.find(raw, "ghost.ghost.", 1, true) then
        for k, v in pairs(SETS.ghost.ghost) do if type(v) ~= "table" then SETS.ghost.ghost[k] = v end end
    end
end)()
for _, sk in ipairs(SET_KEYS) do
    local S = SETS[sk]
    S.fish.perfectAt = math.clamp(tonumber(S.fish.perfectAt) or 0.985, 0.98, 1)
    S.fish.aimFallback = math.clamp(tonumber(S.fish.aimFallback) or 1.08, 0.5, 1.09)
    S.sell.mask = math.floor(tonumber(S.sell.mask) or 63) % 1024
    if S.sell.mask < 0 then S.sell.mask = 0 end
    S.sell.batch = math.clamp(math.floor((tonumber(S.sell.batch) or 100) / 100 + 0.5) * 100, 100, 1000)
    S.frozen.drillTarget = math.clamp(S.frozen.drillTarget or 2, 1, 6)
    S.frozen.netGap = math.clamp(tonumber(S.frozen.netGap) or 3.3, 3.2, 10)
    S.misc.rotate = math.clamp(S.misc.rotate or 20, 1, 100)
    S.misc.indexMode = math.clamp(math.floor(tonumber(S.misc.indexMode) or 1), 1, 3)
    S.sea.gap = math.clamp(tonumber(S.sea.gap) or 1.5, 0.4, 10)
    S.sea.fastGap = math.clamp(tonumber(S.sea.fastGap) or 0.5, 0.15, 5)
    S.sea.cycleN = math.clamp(math.floor(tonumber(S.sea.cycleN) or 10), 1, 200)
    S.sea.zoneCasts = math.clamp(math.floor(tonumber(S.sea.zoneCasts) or 10), 1, 100)
    S.sea.zoneMask = math.floor(math.max(0, tonumber(S.sea.zoneMask) or 0)) % 1048576
    S.zone.casts = math.clamp(math.floor(tonumber(S.zone.casts) or 10), 1, 100)
    S.zone.mask = math.floor(math.max(0, tonumber(S.zone.mask) or 0)) % 1048576
    S.ghost.maxCatches = math.clamp(math.floor(tonumber(S.ghost.maxCatches) or 0), 0, 500)
    S.ghost.resumeDelay = math.clamp(math.floor(tonumber(S.ghost.resumeDelay) or 0), 0, 300)
    S.ghost.petEvery = math.clamp(math.floor(tonumber(S.ghost.petEvery) or 2), 1, 30)
    S.frozen.sanctMode = math.clamp(math.floor(tonumber(S.frozen.sanctMode) or 0), 0, 2)
    S.frozen.sanctEvery = math.clamp(math.floor(tonumber(S.frozen.sanctEvery) or 5), 1, 20)
end
-- v3.1u：开启脚本时默认所有功能全关（不继承旧配置里保存的开关值，参数数值仍保留）；防挂机为内置功能常开
for _, sk in ipairs(SET_KEYS) do
    local S = SETS[sk]
    S.sell.on, S.equip.on, S.skip.on = false, false, false
    S.fish.on, S.fast.on, S.fast.anim, S.fast.bubble, S.store.on, S.luck.on = false, false, false, false, false, false
    S.buy.rod, S.buy.bar, S.buy.bait, S.buy.trails, S.buy.pen = false, false, false, false, false
    S.train.auto, S.train.double, S.hatch.on, S.farm.on = false, false, false, false
    S.frozen.net, S.frozen.drill, S.frozen.fastNet, S.frozen.placeRelics, S.frozen.wideRange, S.frozen.hire = false, false, false, false, false, false
    S.misc.index, S.misc.rebirth, S.misc.gate = false, false, false
    S.misc.antiAfk = true
    S.sea.on, S.sea.fast, S.sea.auto, S.sea.pick, S.sea.returnFar, S.sea.cycle = false, false, false, false, false, false
    S.sea.afkResume, S.sea.bubble, S.sea.autoOff = false, false, false
    S.sea.zoneOn = false
    S.zone.on = false
    S.ghost.on = false
    S.ghost.petOn = false
    S.frozen.sanctMode = 0
end
saveCfg()

-- ============================== 2. 主题 & 工具 ==============================
local T = {
    bg = Color3.fromRGB(13, 11, 26), side = Color3.fromRGB(18, 14, 36),
    card = Color3.fromRGB(23, 19, 44), card2 = Color3.fromRGB(30, 25, 56),
    line = Color3.fromRGB(52, 42, 96),
    purple = Color3.fromRGB(139, 92, 246), pink = Color3.fromRGB(236, 72, 153),
    accent = Color3.fromRGB(236, 170, 255), light = Color3.fromRGB(240, 171, 252),
    txt = Color3.fromRGB(240, 238, 250), dim = Color3.fromRGB(150, 140, 185),
    track = Color3.fromRGB(38, 32, 70),
}
local FONT_B = Enum.Font.GothamBold
local FONT_M = Enum.Font.Gotham
local function mk(class, parent, props)
    local inst = Instance.new(class)
    for k, v in pairs(props) do inst[k] = v end
    inst.Parent = parent
    return inst
end
local function corner(p, r) return mk("UICorner", p, { CornerRadius = UDim.new(0, r) }) end
local function stroke(p, c, t, th) return mk("UIStroke", p, { Color = c, Transparency = t or 0.4, Thickness = th or 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }) end
local function label(parent, text, size, color, bold, props)
    local p = { BackgroundTransparency = 1, Text = text, TextSize = size or 12, TextColor3 = color or T.txt,
        Font = bold and FONT_B or FONT_M, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Center, TextTruncate = Enum.TextTruncate.AtEnd }
    if props then for k, v in pairs(props) do p[k] = v end end
    return mk("TextLabel", parent, p)
end
local function parentGui()
    local ok, hui = pcall(function() return gethui and gethui() end)
    if ok and hui then return hui end
    local ok2, hui2 = pcall(function() return game:GetService("CoreGui") end)
    if ok2 and hui2 then return hui2 end
    return LP:WaitForChild("PlayerGui")
end
local gui = mk("ScreenGui", parentGui(), { Name = "AFK_SUITE_GUI", ResetOnSpawn = false, DisplayOrder = 999, ZIndexBehavior = Enum.ZIndexBehavior.Sibling })
if syn and syn.protect_gui then pcall(syn.protect_gui, gui) end
-- ============================== 2.5 面板布局（侧边栏 + 分页，按地图功能套重建） ==============================
local WIN_W, WIN_H, SIDE_W, HEAD_H = 660, 470, 148, 52
local win = mk("Frame", gui, { Name = "Window", Size = UDim2.fromOffset(WIN_W, WIN_H), Position = UDim2.fromOffset(70, 60),
    BackgroundColor3 = T.bg, BorderSizePixel = 0, ClipsDescendants = true })
corner(win, 16); stroke(win, T.purple, 0.45, 1.3)
local side = mk("Frame", win, { Name = "Side", Size = UDim2.fromOffset(SIDE_W, WIN_H), BackgroundColor3 = T.side, BorderSizePixel = 0, ZIndex = 2 })
corner(side, 16)
mk("Frame", side, { Size = UDim2.fromOffset(SIDE_W - 16, 1), Position = UDim2.fromOffset(8, 52), BackgroundColor3 = T.line, BorderSizePixel = 0, BackgroundTransparency = 0.4, ZIndex = 3 })
local logo = mk("Frame", side, { Size = UDim2.fromOffset(28, 28), Position = UDim2.fromOffset(12, 12), BackgroundColor3 = T.pink, BorderSizePixel = 0, ZIndex = 3 })
corner(logo, 8); mk("UIGradient", logo, { Rotation = 135, Color = ColorSequence.new(T.purple, T.pink) })
label(logo, "🎣", 15, Color3.new(1, 1, 1), true, { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 4 })
label(side, "AFK SUITE", 13, T.light, true, { Position = UDim2.fromOffset(46, 10), Size = UDim2.fromOffset(96, 16), ZIndex = 3 })
label(side, "神秘动物的鱼 · v3.8", 9, T.dim, false, { Position = UDim2.fromOffset(46, 25), Size = UDim2.fromOffset(98, 12), ZIndex = 3 })
local rightW = WIN_W - SIDE_W
local pageTitle = label(win, "首页", 16, T.txt, true, { Position = UDim2.fromOffset(SIDE_W + 18, 14), Size = UDim2.fromOffset(300, 24), ZIndex = 3 })
local miniBtn = mk("TextButton", win, { Size = UDim2.fromOffset(26, 26), Position = UDim2.new(1, -64, 0, 13), BackgroundColor3 = T.card2, Text = "–", TextColor3 = T.light, Font = FONT_B, TextSize = 14, AutoButtonColor = true, BorderSizePixel = 0, ZIndex = 4 })
corner(miniBtn, 8); stroke(miniBtn, T.line, 0.4)
local closeBtn = mk("TextButton", win, { Size = UDim2.fromOffset(26, 26), Position = UDim2.new(1, -34, 0, 13), BackgroundColor3 = Color3.fromRGB(120, 32, 72), Text = "×", TextColor3 = Color3.fromRGB(255, 220, 235), Font = FONT_B, TextSize = 16, AutoButtonColor = true, BorderSizePixel = 0, ZIndex = 4 })
corner(closeBtn, 8)
local content = mk("ScrollingFrame", win, { Name = "Content", Position = UDim2.fromOffset(SIDE_W, HEAD_H), Size = UDim2.new(1, -SIDE_W, 1, -HEAD_H),
    BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 2, ScrollBarImageColor3 = T.purple, ScrollBarImageTransparency = 0.35,
    CanvasSize = UDim2.new(0, 0, 0, 0), AutomaticCanvasSize = Enum.AutomaticSize.Y, ZIndex = 2 })
local pages, navBtns = {}, {}
local viewKey = "world"
local currentPage = "home"
local PAGE_TITLE = { home = "首页", fish = "钓鱼", sea = "海钓", sell = "出售", up = "升级", train = "训练", misc = "杂项", net = "撒网", drill = "钻机", ghost = "幽灵之海", stats = "统计" }

switchPage = function(key)
    if not pages[key] then key = "home" end
    currentPage = key
    local keep = pages[key]
    for k, pg in pairs(pages) do pg.Visible = (k == key) end
    -- 防御：任何不属于当前页表的残留 Page_* 一律隐藏，避免旧页盖在新页上
    for _, c in ipairs(content:GetChildren()) do
        if c ~= keep and c:IsA("Frame") and string.sub(c.Name, 1, 5) == "Page_" then c.Visible = false end
    end
    for k, n in pairs(navBtns) do
        local on = (k == key)
        n.gr.Enabled = on
        n.btn.BackgroundTransparency = on and 0 or 1
        n.lb.TextColor3 = on and Color3.new(1, 1, 1) or T.dim
        n.lb.Font = on and FONT_B or FONT_M
    end
    pageTitle.Text = (PAGE_TITLE[key] or key) .. "  ·  " .. (SET_NAME[viewKey] or "")
    content.CanvasPosition = Vector2.new(0, 0)
end

local function clearPages()
    for _, pg in pairs(pages) do pcall(function() pg:Destroy() end) end
    -- 兜底：Real 在部分线程里 Destroy 可能静默失败，或页表被重入覆盖，未追踪的旧页会叠层卡住 UI
    -- → 直接按容器扫描，把所有 Page_* 页帧和 Nav_* 导航按钮清干净（不只依赖 pages 引用表）
    pcall(function()
        for _, c in ipairs(content:GetChildren()) do
            if c:IsA("Frame") and string.sub(c.Name, 1, 5) == "Page_" then
                pcall(function() c.Visible = false end)
                pcall(function() c:Destroy() end)
                pcall(function() if c.Parent then c.Parent = nil end end)
            end
        end
        for _, b in ipairs(side:GetChildren()) do
            if b:IsA("TextButton") and string.sub(b.Name, 1, 4) == "Nav_" then
                pcall(function() b:Destroy() end)
                pcall(function() if b.Parent then b.Parent = nil end end)
            end
        end
    end)
    pages = {}
    for _, n in pairs(navBtns) do pcall(function() n.btn:Destroy() end) end
    navBtns = {}
end
local function makePage(key)
    local pg = mk("Frame", content, { Name = "Page_" .. key, Size = UDim2.new(1, -18, 0, 0), Position = UDim2.fromOffset(10, 2),
        BackgroundTransparency = 1, AutomaticSize = Enum.AutomaticSize.Y, Visible = false, ZIndex = 2 })
    mk("UIListLayout", pg, { Padding = UDim.new(0, 7), SortOrder = Enum.SortOrder.LayoutOrder })
    mk("UIPadding", pg, { PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 10), PaddingRight = UDim.new(0, 6) })
    pages[key] = pg
    return pg
end
local function buildNav(list)
    for i, it in ipairs(list) do
        local key, ico, text = it[1], it[2], it[3]
        local btn = mk("TextButton", side, { Name = "Nav_" .. key, Size = UDim2.new(1, -16, 0, 30), Position = UDim2.fromOffset(8, 62 + (i - 1) * 34), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 1, Text = "", AutoButtonColor = false, BorderSizePixel = 0, ZIndex = 3 })
        corner(btn, 8)
        local gr = mk("UIGradient", btn, { Rotation = 0, Color = ColorSequence.new(Color3.fromRGB(96, 62, 190), Color3.fromRGB(168, 62, 150)), Enabled = false })
        local lb = label(btn, ico .. "  " .. text, 12, T.dim, false, { Position = UDim2.fromOffset(10, 0), Size = UDim2.new(1, -10, 1, 0), ZIndex = 4 })
        btn.Activated:Connect(function() switchPage(key) end)
        navBtns[key] = { btn = btn, lb = lb, gr = gr }
    end
end
-- 由 n2 赋值：按功能套重建 侧栏 + 分页
buildSet = function(key) end
switchSet = function(key)
    if not SETS[key] then key = "world" end
    viewKey = key
    clearPages()
    buildSet(key)
    switchPage(pages[currentPage] and currentPage or "home")
    if updateWorldChips then pcall(updateWorldChips) end
end

label(side, "v3.8 · 四地图功能套", 9, T.dim, false, { Position = UDim2.fromOffset(12, WIN_H - 22), Size = UDim2.fromOffset(130, 14), ZIndex = 3 })

-- 折叠（只留侧栏 + 标题栏）/ 关闭
local minimal = false
miniBtn.Activated:Connect(function()
    minimal = not minimal
    content.Visible = not minimal
    win.Size = minimal and UDim2.fromOffset(SIDE_W + rightW, HEAD_H) or UDim2.fromOffset(WIN_W, WIN_H)
end)
closeBtn.Activated:Connect(function()
    pcall(function() gui.Enabled = false end)
    if genv.AFK_SUITE and genv.AFK_SUITE.destroy then pcall(genv.AFK_SUITE.destroy) end
    pcall(function() gui:Destroy() end)
    pcall(function() if gui.Parent then gui.Parent = nil end end)
end)
do
    local dragging, startPos, startInput = false, nil, nil
    pageTitle.InputBegan:Connect(function(inp)
        if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
            dragging, startPos, startInput = true, win.Position, inp.Position
        end
    end)
    side.InputBegan:Connect(function(inp)
        if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
            dragging, startPos, startInput = true, win.Position, inp.Position
        end
    end)
    UIS.InputChanged:Connect(function(inp)
        if dragging and (inp.UserInputType == Enum.UserInputType.MouseMovement or inp.UserInputType == Enum.UserInputType.Touch) then
            local d = inp.Position - startInput
            win.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
        end
    end)
    UIS.InputEnded:Connect(function(inp)
        if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then dragging = false end
    end)
end

-- ============================== 2.6 控件工厂 ==============================
local cardIndex = 0
local function card(page, icon, name, height, valueText)
    cardIndex = cardIndex + 1
    local c = mk("Frame", page, { Name = "Card_" .. name, Size = UDim2.new(1, 0, 0, height), LayoutOrder = cardIndex,
        BackgroundColor3 = T.card, BackgroundTransparency = 0.05, BorderSizePixel = 0, ClipsDescendants = false })
    corner(c, 12); stroke(c, T.line, 0.35, 1)
    local ico = mk("Frame", c, { Size = UDim2.fromOffset(28, 28), Position = UDim2.fromOffset(12, 10), BackgroundColor3 = Color3.fromRGB(46, 34, 92), BorderSizePixel = 0 })
    corner(ico, 8)
    label(ico, icon, 14, T.light, true, { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center })
    local nm = label(c, name, 13.5, T.txt, true, { Position = UDim2.fromOffset(48, 12), Size = UDim2.fromOffset(250, 24) })
    local val = label(c, valueText or "", 11, T.accent, true, { Position = UDim2.new(1, -200, 0, 12), Size = UDim2.fromOffset(140, 24), TextXAlignment = Enum.TextXAlignment.Right })
    return c, nm, val
end
local function rowText(parent, y, text, subtext, width)
    local lb = label(parent, text, 12.5, T.txt, false, { Position = UDim2.fromOffset(14, y), Size = UDim2.fromOffset(width or 300, 18) })
    local sb = label(parent, subtext or "", 10, T.dim, false, { Position = UDim2.fromOffset(14, y + 15), Size = UDim2.fromOffset(width or 320, 13) })
    return lb, sb
end
local function toggle(parent, x, y, on, changed)
    local w, h = 42, 23
    local btn = mk("TextButton", parent, { Size = UDim2.fromOffset(w, h), Position = UDim2.fromOffset(x, y), BackgroundColor3 = T.track, Text = "", AutoButtonColor = false, BorderSizePixel = 0, ZIndex = 5 })
    corner(btn, 99)
    local onGrad = mk("UIGradient", btn, { Rotation = 0, Color = ColorSequence.new(T.purple, T.pink), Enabled = false })
    local knob = mk("Frame", btn, { Size = UDim2.fromOffset(17, 17), Position = UDim2.fromOffset(3, 3), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, ZIndex = 6 })
    corner(knob, 99)
    local state = on and true or false
    local function apply()
        if state then
            btn.BackgroundColor3 = Color3.new(1, 1, 1); onGrad.Enabled = true
            knob.Position = UDim2.fromOffset(w - 20, 3)
        else
            onGrad.Enabled = false; btn.BackgroundColor3 = T.track
            knob.Position = UDim2.fromOffset(3, 3)
        end
    end
    apply()
    local function set(v)
        state = v and true or false
        apply()
        if changed then changed(state) end
    end
    btn.Activated:Connect(function() set(not state) end)
    return btn, set, function() return state end
end
local function slider(parent, y, titleText, minv, maxv, value, labelFn, changed, step)
    step = step or 1
    local row = mk("Frame", parent, { Size = UDim2.new(1, -24, 0, 46), Position = UDim2.fromOffset(12, y), BackgroundTransparency = 1 })
    label(row, titleText, 12, T.txt, false, { Position = UDim2.fromOffset(0, 2), Size = UDim2.new(0.7, 0, 0, 16) })
    local val = label(row, labelFn(value), 12, T.accent, true, { Position = UDim2.new(0.5, 0, 0, 2), Size = UDim2.new(0.5, 0, 0, 16), TextXAlignment = Enum.TextXAlignment.Right })
    local track = mk("Frame", row, { Size = UDim2.new(1, 0, 0, 6), Position = UDim2.fromOffset(0, 26), BackgroundColor3 = T.track, BorderSizePixel = 0 })
    corner(track, 99)
    local fill = mk("Frame", track, { Size = UDim2.new(0, 0, 1, 0), BackgroundColor3 = T.pink, BorderSizePixel = 0 })
    corner(fill, 99)
    mk("UIGradient", fill, { Color = ColorSequence.new(T.accent, T.pink) })
    local knob = mk("Frame", row, { Size = UDim2.fromOffset(16, 16), Position = UDim2.fromOffset(0, 21), BackgroundColor3 = Color3.fromRGB(245, 235, 255), BorderSizePixel = 0, ZIndex = 7 })
    corner(knob, 99); stroke(knob, T.bg, 0, 2.5)
    local function render(v)
        local a = (v - minv) / math.max(1e-9, maxv - minv)
        a = math.clamp(a, 0, 1)
        fill.Size = UDim2.new(a, 0, 1, 0)
        knob.Position = UDim2.new(a, -8, 0, 21)
        val.Text = labelFn(v)
    end
    render(value)
    local cur = value
    local function setFromX(x)
        local abs = track.AbsolutePosition.X
        local size = math.max(1, track.AbsoluteSize.X)
        local a = math.clamp((x - abs) / size, 0, 1)
        local raw = minv + a * (maxv - minv)
        local v = math.floor((raw - minv) / step + 0.5) * step + minv
        v = math.clamp(v, minv, maxv)
        if v ~= cur then
            cur = v
            render(cur)
            if changed then changed(cur) end
        end
    end
    local holding = false
    track.InputBegan:Connect(function(inp)
        if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
            holding = true
            setFromX(UIS:GetMouseLocation().X)
        end
    end)
    UIS.InputEnded:Connect(function(inp)
        if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then holding = false end
    end)
    RunService.RenderStepped:Connect(function()
        if holding and alive then
            local m = LP:GetMouse()
            setFromX(m.X)
        end
    end)
    return row, function(v) cur = v; render(v) end, function() return cur end
end
local function pillBtn(parent, x, y, w, h, text, onClick, fontSize)
    local b = mk("TextButton", parent, { Size = UDim2.fromOffset(w, h), Position = UDim2.fromOffset(x, y), BackgroundColor3 = Color3.new(1, 1, 1), Text = "", AutoButtonColor = false, BorderSizePixel = 0, ZIndex = 6 })
    corner(b, 9); mk("UIGradient", b, { Rotation = 0, Color = ColorSequence.new(T.purple, T.pink) })
    label(b, text, fontSize or 12, Color3.new(1, 1, 1), true, { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 7 })
    if onClick then b.Activated:Connect(onClick) end
    return b
end

-- ============================== 2.7 状态 ==============================
State = { cast = "idle", luckBait = "-", lastBuy = "", nextRod = "", buyNote = "", err = "", sold = 0,
    mode = "fish", farmCount = 0, bubbles = 0, hatched = 0, hatchReady = 0, hatchTotal = 0, drill = 0, coins = 0,
    lastMsg = "", hook = "-", netHook = "-", netRange = "-", fastHits = 0, phaseSites = 0,
    idxGot = nil, idxTotal = nil, prestige = nil, idxMsg = "", relicsPending = 0, frozenBusy = false, fisherHired = false, netSends = 0,
    -- v3.5 遗物密室 / 轮换状态
    sanctPhase = "hole", sanctPhaseN = 0, sanctNets = 0, sanctHoleNets = 0, sanctPoolOpen = nil, sanctMsg = "",
    leviAt = 0, leviTryAt = 0, leviCaught = 0, sanctTrips = 0,
    afkPokes = 0, afkBlocked = 0,
    -- v3.1u 海钓状态
    seaAtSea = false, seaRiding = "-", seaFar = false, seaMargin = 0, seaDist = 0, seaState = "-", seaMsg = "",
    seaCatches = 0, seaCasts = 0, seaFastCount = 0, seaFastFails = 0, seaFarFixes = 0, seaAfkResumes = 0,
    seaStuckFixes = 0, seaShoreTrips = 0, seaLast = "", idleAt = 0,
    -- v3.1v 钓区传送状态
    zoneTarget = "-", zonePower = 0, zoneDone = 0, zoneNeed = 10, zoneSelected = 0, zoneSwitches = 0, zoneMsg = "",
    -- v3.1y 海钓 · 海域传送状态
    seaZoneTarget = "-", seaZoneX = 0, seaZoneDone = 0, seaZoneNeed = 10, seaZoneSelected = 0, seaZoneSwitches = 0, seaZoneMsg = "",
    -- v3.1z 自动补图鉴（海钓版）状态
    idxSeaOn = false, idxSeaTarget = "-", idxSeaX = 0, idxSeaDone = 0, idxSeaNeed = 5, idxSeaSwitches = 0, idxSeaFar = false,
    idxSeaMaxX = 0, idxSeaReach = 0, idxSeaMissing = 0, idxSeaMsg = "", idxSeaFarWraps = 0 }
function bit(m, i) return math.floor((m or 0) / 2 ^ (i - 1)) % 2 == 1 end
function setBit(m, i, on)
    local v = 2 ^ (i - 1)
    local has = math.floor((m or 0) / v) % 2 == 1
    if on and not has then return (m or 0) + v elseif (not on) and has then return (m or 0) - v end
    return m or 0
end
-- ============================== 3. 各分页卡片（三套：world / legend / frozen） ==============================
local TX = 438
local sellLevels = Config.AutoSellLevels or { "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythic", "Secret", "Divine", "Godly", "Eternal" }

local function buildHome(pg, S)
    local c = card(pg, "🌍", "当前地图 / 功能套", 310, "")
    local locVal = label(c, "-", 11, T.accent, true, { Position = UDim2.new(1, -200, 0, 12), Size = UDim2.fromOffset(186, 24), TextXAlignment = Enum.TextXAlignment.Right })
    local chips = {}
    local cw = 108
    local function wchip(text, idx, key)
        local b = mk("TextButton", c, { Size = UDim2.fromOffset(cw, 30), Position = UDim2.fromOffset(14 + (idx - 1) * (cw + 8), 44), BackgroundColor3 = T.card2, Text = "", AutoButtonColor = false, BorderSizePixel = 0, ZIndex = 5 })
        corner(b, 9); stroke(b, T.purple, 0.65, 1)
        local gr = mk("UIGradient", b, { Color = ColorSequence.new(T.purple, T.pink), Enabled = false })
        local lb = label(b, text, 12, T.dim, true, { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 6 })
        b.Activated:Connect(function() switchSet(key) end)
        chips[key] = { btn = b, lb = lb, gr = gr }
    end
    wchip("主世界", 1, "world"); wchip("传奇之海", 2, "legend"); wchip("冰冻深渊", 3, "frozen"); wchip("幽灵之海", 4, "ghost")
    local teleBtn = pillBtn(c, 14, 82, 462, 32, "🚀 传送到「主世界」", function()
        local a = genv.AFK_SUITE
        if a and a.actions and a.actions.teleport then task.spawn(a.actions.teleport) end
    end, 12)
    local l1 = label(c, "位置 -", 11, T.txt, false, { Position = UDim2.fromOffset(14, 122), Size = UDim2.new(1, -28, 0, 18) })
    local l2 = label(c, "现金 -", 11, T.txt, false, { Position = UDim2.fromOffset(14, 142), Size = UDim2.new(1, -28, 0, 18) })
    local l3 = label(c, "图鉴 -", 11, T.txt, false, { Position = UDim2.fromOffset(14, 162), Size = UDim2.new(1, -28, 0, 18) })
    local l4 = label(c, "状态 idle", 11, T.dim, false, { Position = UDim2.fromOffset(14, 182), Size = UDim2.new(1, -28, 0, 18) })
    local l5 = label(c, "上方四个按钮切换 每个地图专属的功能套 · 点「传送」直达该地图", 10, T.dim, false, { Position = UDim2.fromOffset(14, 206), Size = UDim2.new(1, -28, 0, 16) })
    local afkTitle, afkSub = rowText(c, 228, "🛡️ 防挂机（内置功能 · 常开）", "Idled 时自动保活并拦截游戏自带的 AfkRejoin", 440)
    local offAllBtn = pillBtn(c, 14, 260, 462, 34, "🛑 一键关闭所有功能", function()
        task.spawn(function() if allOff then allOff() end end)
    end, 12)
    homeUI = { locVal = locVal, chips = chips, teleBtn = teleBtn, l1 = l1, l2 = l2, l3 = l3, l4 = l4, l5 = l5, afkTitle = afkTitle, afkSub = afkSub, offAllBtn = offAllBtn }
end

local function buildHatchCard(pg, S)
    local c; c, _, hatchVal = card(pg, "🥚", "自动孵蛋", 90, "")
    hatchSw = toggle(c, TX, 11, S.hatch.on, function(v) S.hatch.on = v; saveCfg() end)
    rowText(c, 44, "准备好了就自动孵化", "巢里蛋 Ready → NestHatch（免动画）", 380)
end

local function buildEquipCard(pg, S)
    local c; c, _, equipVal = card(pg, "🐟", "自动装备最好的鱼", 88, "Equip Best")
    equipSw = toggle(c, TX, 11, S.equip.on, function(v) S.equip.on = v; saveCfg() end)
    equipSl = slider(c, 40, "触发间隔（1–30 秒）", 1, 30, S.equip.interval, function(v) return "每 " .. v .. " 秒" end, function(v) S.equip.interval = v; saveCfg() end)
end

local function buildFishCard(pg, S)
    local c; c, _, fishVal = card(pg, "🎣", "自动钓鱼 · 最高幸运", 116, "idle")
    fishSw = toggle(c, TX, 11, S.fish.on, function(v) S.fish.on = v; saveCfg() end)
    rowText(c, 44, "最高幸运", "力度条 25 点(PERFECT)自动点 · 饵用持有最高 Lucky", 360)
    fishLuckVal = label(c, "-", 11, T.accent, true, { Position = UDim2.new(1, -150, 0, 44), Size = UDim2.fromOffset(120, 18), TextXAlignment = Enum.TextXAlignment.Right })
    rowText(c, 80, "钓到的鱼自动进家（鱼护）", "新鱼优先进鱼护(家)；满了把最差的换去背包，新鱼太差则自己进背包", 360)
    storeSw = toggle(c, TX, 80, S.store.on, function(v) S.store.on = v; saveCfg() end)
end

local function buildFastCard(pg, S)
    local c; c, _, fastVal = card(pg, "⚡", "秒捕鱼", 110, "")
    fastSw = toggle(c, TX, 11, S.fast.on, function(v) S.fast.on = v; saveCfg(); refreshUI() end)
    rowText(c, 44, "秒捕鱼 · 直接连发远程", "CastBegin→Cast→ClaimCatch 秒结算，跳过整段抛竿/收杆动画（约 3 秒/条）", 360)
    rowText(c, 78, "双倍幸运气泡自动点", "x2 LUCK / x100 LUCK 气泡一出现就 Pop", 360)
    bubbleSw = toggle(c, TX, 78, S.fast.bubble, function(v) S.fast.bubble = v; saveCfg() end)
end

-- v3.1v 钓区传送（多选钓区 + 每区抛竿次数）：选中的钓区按顺序轮换，抛满 N 杆自动切到下一个钓区
local ZONE_CN = {
    Pond = "池塘", ["Savanna Watering Hole"] = "稀树草原水塘", ["Jungle River"] = "丛林之河", ["Coral Reef"] = "珊瑚礁",
    ["Desert Oasis"] = "沙漠绿洲", ["Frozen Lake"] = "冰封湖", ["Neon Pool"] = "霓虹池", ["Lava Lake"] = "熔岩湖",
    ["Cyber Sea"] = "赛博海", ["Prehistoric Swamp"] = "史前沼泽", ["Mythic Lagoon"] = "神话泻湖", ["Shadow Depths"] = "暗影深渊",
    ["The Abyss"] = "深渊", ["Celestial Heaven"] = "天界", ["Cosmic Sea"] = "宇宙之海", ["Titan Graveyard"] = "泰坦墓地",
    ["Lost Atlantis"] = "失落亚特兰蒂斯", ["Anomaly Sea"] = "异常海", ["Pirate Cove"] = "海盗湾", ["Cartoon Sea"] = "卡通海",
    PhantomHarbor = "幻影港", DrownedArmada = "沉没舰队", SirenIsles = "塞壬群岛", ThroneDeep = "王座深渊",
    KrakenDeep = "海妖深渊", StormSea = "风暴海", SkySea = "天空海", GodsSea = "众神之海",
}
local function zoneBiomes()
    if LP:GetAttribute("World") == 2 and Config.Legend and type(Config.Legend.Biomes) == "table" then return Config.Legend.Biomes end
    return Config.Biomes or {}
end
local zoneOpen = {}   -- 按功能套记住列表是展开还是收回（默认收回）
local function buildZoneCard(pg, S)
    local biomes = zoneBiomes()
    local n = #biomes
    local collapsedH = 120
    local listH = n * 32 + 58
    local cardZ; cardZ, _, zoneVal = card(pg, "📡", "钓区传送（多选钓区 + 抛竿次数）", collapsedH, "Off")
    zoneCard = cardZ
    zoneSw = toggle(cardZ, TX, 11, S.zone.on, function(v) S.zone.on = v; saveCfg(); refreshUI() end)
    zoneBtn = pillBtn(cardZ, 14, 42, 150, 26, "📡 传送到所选", function()
        task.spawn(function()
            local a = genv.AFK_SUITE
            if a and a.actions and a.actions.zoneApply then a.actions.zoneApply() end
        end)
    end, 11)
    zoneAllBtn = pillBtn(cardZ, 172, 42, 110, 26, "全选 / 全不选", function()
        local full = 0
        for bi = 1, n do full = full + 2 ^ (bi - 1) end
        S.zone.mask = (S.zone.mask == full) and 0 or full
        saveCfg()
        if zoneRows then for i = 1, #zoneRows do zoneRows[i]() end end
        refreshUI()
    end, 11)
    zoneFoldBtn = pillBtn(cardZ, 290, 42, 132, 26, "展开列表 ▼", nil, 11)
    zoneStatusLb = label(cardZ, "当前: - ｜ 每区 10 杆 ｜ 已选 0 个钓区", 11, T.txt, false, { Position = UDim2.fromOffset(14, 74), Size = UDim2.new(1, -28, 0, 16) })
    label(cardZ, "选多个钓区 → 每区抛 N 杆后自动切到下一个（例：池塘 10 杆 → 丛林之河 10 杆 → …）", 10, T.dim, false, { Position = UDim2.fromOffset(14, 96), Size = UDim2.new(1, -28, 0, 14) })
    local holder = mk("Frame", cardZ, { Name = "ZoneList", Size = UDim2.new(1, 0, 0, listH), Position = UDim2.fromOffset(0, 116), BackgroundTransparency = 1, Visible = false })
    zoneListHolder = holder
    zoneRows = {}
    for i = 1, n do
        local b = biomes[i]
        local id = tostring(b.Id or b.Name or ("B" .. i))
        local cn = ZONE_CN[id] or ZONE_CN[tostring(b.Name or "")] or ""
        local text = ((b.Icon or "🌊") .. " " .. tostring(b.Name or id) .. (cn ~= "" and (" · " .. cn) or ""))
        local btn = mk("TextButton", holder, { Size = UDim2.new(1, -24, 0, 28), Position = UDim2.fromOffset(12, (i - 1) * 32), BackgroundColor3 = T.track, BackgroundTransparency = 0.25, Text = "", AutoButtonColor = false, BorderSizePixel = 0, ZIndex = 5 })
        corner(btn, 9)
        local gr = mk("UIGradient", btn, { Rotation = 0, Color = ColorSequence.new(Color3.fromRGB(96, 62, 190), Color3.fromRGB(168, 62, 150)), Enabled = false })
        local lb = label(btn, "", 12, T.dim, false, { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 6 })
        local function render()
            local on = bit(S.zone.mask, i)
            gr.Enabled = on
            btn.BackgroundTransparency = on and 0.0 or 0.25
            btn.BackgroundColor3 = on and Color3.new(1, 1, 1) or T.track
            lb.TextColor3 = on and Color3.new(1, 1, 1) or T.dim
            lb.Font = on and FONT_B or FONT_M
            lb.Text = (on and "✓ " or "") .. text
        end
        btn.Activated:Connect(function()
            S.zone.mask = setBit(S.zone.mask, i, not bit(S.zone.mask, i))
            saveCfg(); render(); refreshUI()
        end)
        zoneRows[i] = render
        render()
    end
    zoneCastsSl = slider(holder, n * 32 + 4, "每个钓区抛竿次数（1–100）", 1, 100, S.zone.casts, function(v) return v .. " 杆" end, function(v) S.zone.casts = v; saveCfg(); refreshUI() end)
    local function applyFold()
        local open = zoneOpen[S] == true
        holder.Visible = open
        cardZ.Size = UDim2.new(1, 0, 0, collapsedH + (open and listH or 0))
        zoneAllBtn.Visible = open   -- 展开后才能选择（含全选/全不选）
        local t = zoneFoldBtn:FindFirstChildOfClass("TextLabel")
        if t then t.Text = open and "收回列表 ▲" or "展开列表 ▼" end
    end
    zoneFold = function()
        zoneOpen[S] = not (zoneOpen[S] == true)
        applyFold()
    end
    zoneFoldBtn.Activated:Connect(zoneFold)
    applyFold()
end

-- v3.2 幽灵之海（Ghost Sea）秒钓模块：运行时状态/逻辑统一放全局表 SGHOST（主 chunk 局部变量接近 200 上限，0 新增 local）
SGHOST = {
    waits = { [8] = 2.05, [12] = 2.35, [16] = 2.70, [24] = 3.80 },   -- 实测：Cast 返回后到 Reel 命中的最短等待（+余量）
    defaultWait = 2.8,
    hintTier = { Pouch = "Common", Chest = "Uncommon", Worm = "Uncommon", Luck = "Rare", Jackpot = "Rare",
        Hoard = "Rare", Egg = "Rare", Kaiju = "Rare", GhostKraken = "Legend", GhostLeviathan = "Legend", BoneLeviathan = "Legend" },
    st = { task = false, active = false, state = "idle", logs = {},
        ok = 0, fail = 0, gold = 0, cycles = 0, activeTime = 0, byId = {},
        runOk = 0, runFail = 0, runGold = 0, runElapsed = 0,
        lastHit = "", lastGold = 0, lastTier = "", lastCycle = 0, bestCycle = 0, worstCycle = 0,
        lastStop = "", resumeAt = 0, startAt = 0, enters = 0, leaves = 0, lastBoard = 0, err = "", syncing = false,
        lastPet = 0, petTries = 0, petEquips = 0, petOn = false },
}
function SGHOST.inSea()
    local ch = LP.Character
    return LP:GetAttribute("GhostSea") == true or (ch ~= nil and ch:GetAttribute("InGhostSea") == true)
end
function SGHOST.base()
    local b = genv.__AFK_NET_TRIP_BASE
    if type(b) == "function" then return b end
    b = genv.__AFK_NET_ORIG
    if type(b) == "function" then return b end
    return Net.invoke
end
-- 统一走 GhostSea 远程；包装层（installNetInvokeTrip）对 GhostSea 返回 nil，所以上面优先取原函数
function SGHOST.call(action, ...)
    local base = SGHOST.base()
    local ok, r = pcall(base, "GhostSea", action, ...)
    if ok then return r end
    return nil
end
function SGHOST.meta(id, name)
    local gs = Config and Config.GhostSea
    local e = gs and gs.CatchById and gs.CatchById[tostring(id or "")]
    if not e and gs and type(gs.Catches) == "table" then
        for _, v in ipairs(gs.Catches) do
            if (id and v.Id == id) or (name and v.Name == name) then e = v break end
        end
    end
    if e then return tostring(e.Tier or "?"), (e.Beast ~= nil and e.Beast ~= false), tostring(e.Name or id or "?") end
    return SGHOST.hintTier[tostring(id or "")] or "?", false, tostring(name or id or "?")
end
function SGHOST.log(line)
    local st = SGHOST.st
    st.logs[#st.logs + 1] = line
    if #st.logs > 400 then table.remove(st.logs, 1) end
    pcall(writefile, "ghost_sea_suite.log", table.concat(st.logs, "\n"))
end
function SGHOST.toast(msg)
    State.lastMsg = tostring(msg)
    pcall(function()
        game:GetService("StarterGui"):SetCore("SendNotification", { Title = "幽灵之海", Text = tostring(msg), Duration = 4 })
    end)
end
function SGHOST.avg()
    local st = SGHOST.st
    return (st.activeTime or 0) / math.max(1, st.cycles or 0)
end
function SGHOST.goldPerHour()
    local st = SGHOST.st
    if (st.activeTime or 0) < 1 then return 0 end
    return (st.gold or 0) / st.activeTime * 3600
end
function SGHOST.catchesPerHour()
    local st = SGHOST.st
    if (st.activeTime or 0) < 1 then return 0 end
    return (st.ok or 0) / st.activeTime * 3600
end
function SGHOST.reset()
    local st = SGHOST.st
    st.ok, st.fail, st.gold, st.cycles, st.activeTime, st.byId = 0, 0, 0, 0, 0, {}
    st.runOk, st.runFail, st.runGold, st.runElapsed = 0, 0, 0, 0
    st.lastHit, st.lastGold, st.lastTier, st.lastCycle, st.bestCycle, st.worstCycle = "", 0, "", 0, 0, 0
    st.startAt = os.clock()
    SGHOST.log("[reset] stats cleared")
end
-- 只清掉落统计（保留会话成功/金币/效率）
function SGHOST.resetDrops()
    local st = SGHOST.st
    st.byId = {}
    st.lastHit, st.lastGold, st.lastTier = "", 0, ""
    SGHOST.log("[reset] drops cleared")
end
-- 自动装备最好的宠物：Net.invoke("PetEquip", "Best") 返回 (ok, n)：n>0 = 换了几只，n==0 = 已经是最佳组合
function SGHOST.petTick(now)
    local G = SETS.ghost.ghost
    if not G.petOn then return end
    now = now or os.clock()
    local st = SGHOST.st
    if now - (st.lastPet or 0) < math.max(0.5, tonumber(G.petEvery) or 2) then return end
    st.lastPet = now
    st.petTries = (st.petTries or 0) + 1
    local base = SGHOST.base()
    local ok, r1, r2 = pcall(base, "PetEquip", "Best")
    if not ok then return end
    if r1 == true and (tonumber(r2) or 0) > 0 then
        st.petEquips = (st.petEquips or 0) + 1
        st.petOn = true
        State.lastMsg = "已装备最佳宠物 ×" .. tostring(r2)
        SGHOST.log(string.format("[pet] PetEquip Best -> swapped=%d (total swaps=%d)", tonumber(r2) or 0, st.petEquips))
    elseif r1 == true then
        st.petOn = true
    end
end
function SGHOST.enter()
    local r = SGHOST.call("Board")
    SGHOST.st.enters = SGHOST.st.enters + 1
    SGHOST.log("[enter] Board -> " .. tostring(r))
    return r
end
function SGHOST.leave()
    local r = SGHOST.call("Leave")
    SGHOST.st.leaves = SGHOST.st.leaves + 1
    SGHOST.log("[leave] Leave -> " .. tostring(r))
    return r
end
-- 自动停：关开关并记停因；resumeDelay>0 时到点由 step 重新打开（自动续）；autoLeave 时退出幽灵之海
function SGHOST.pause(reason)
    local G = SETS.ghost.ghost
    local st = SGHOST.st
    local now = os.clock()
    local reasonTxt = tostring(reason or "")
    G.on = false
    st.active = false
    st.state = "stopped"
    st.lastStop = reasonTxt
    st.resumeAt = ((tonumber(G.resumeDelay) or 0) > 0) and (now + G.resumeDelay) or 0
    saveCfg()
    SGHOST.log(string.format("[stop] %s | run ok=%d fail=%d gold=%d | avg=%.2fs gold/h=%.0f catch/h=%.0f",
        reasonTxt, st.runOk or 0, st.runFail or 0, st.runGold or 0, SGHOST.avg(), SGHOST.goldPerHour(), SGHOST.catchesPerHour()))
    if G.notify then
        SGHOST.toast(string.format("幽灵之海已自动停止（%s）%s", reasonTxt,
            st.resumeAt > 0 and string.format("，%d 秒后自动继续", tonumber(G.resumeDelay) or 0) or ""))
    end
    if G.autoLeave and SGHOST.inSea() then
        task.spawn(function() task.wait(0.2); pcall(SGHOST.leave) end)
    end
    pcall(refreshUI)
end
-- 秒钓主状态机（由 SGHOST.loop 的独立协程反复调用，可 yield）
function SGHOST.step()
    local G = SETS.ghost.ghost
    local st = SGHOST.st
    local now = os.clock()
    -- 自动续：自动停之后 resumeDelay 到点重新打开
    if not G.on and st.resumeAt > 0 and now >= st.resumeAt then
        st.resumeAt = 0
        G.on = true
        st.runOk, st.runFail, st.runGold, st.runElapsed = 0, 0, 0, 0
        st.lastStop = ""
        st.state = "resumed"
        saveCfg()
        SGHOST.log("[resume] auto continue")
    end
    if not G.on then
        if st.active then st.active = false; st.state = "idle" end
        task.wait(0.1)
        return
    end
    if not st.active then
        -- 新一轮开始（用户手动开 / 自动续 / actions.ghostStart）：本轮计数清零，否则旧的 runOk 会让上限判断立刻触发
        st.active = true
        st.runOk, st.runFail, st.runGold, st.runElapsed = 0, 0, 0, 0
        st.state = "running"
        st.resumeAt = 0
        st.startAt = st.startAt ~= 0 and st.startAt or now
        SGHOST.log(string.format("[start] power=1 maxCatches=%d stopLegend=%s autoEnter=%s autoLeave=%s resumeDelay=%s",
            tonumber(G.maxCatches) or 0, tostring(G.stopLegend), tostring(G.autoEnter), tostring(G.autoLeave), tostring(G.resumeDelay)))
    end
    -- 不在幽灵之海：autoEnter 时自动 Board（节流 2s）
    if not SGHOST.inSea() then
        st.state = "away"
        if G.autoEnter and now - (st.lastBoard or 0) >= 2.0 then
            st.lastBoard = now
            local r = SGHOST.call("Board")
            if r ~= nil and r ~= false then
                st.enters = st.enters + 1
                SGHOST.log("[enter] Board -> " .. tostring(r))
            end
        end
        task.wait(0.25)
        return
    end
    -- 本轮已达上限
    if (tonumber(G.maxCatches) or 0) > 0 and (st.runOk or 0) >= G.maxCatches then
        SGHOST.pause("maxCatches")
        return
    end
    -- 抛竿：power=1 力度拉满 → 幸运 = 1+(CastLuck-1)*1 = 2（Config.GhostSea.CastLuck=2）；nil=冷却中，轮询 5s
    st.state = "casting"
    local r, t0 = nil, os.clock()
    while os.clock() - t0 < 5 do
        if not G.on then return end
        r = SGHOST.call("Cast", 1)
        if type(r) == "table" then break end
        task.wait(0.05)
    end
    if type(r) ~= "table" then
        st.fail = st.fail + 1
        st.runFail = st.runFail + 1
        st.state = "cast-timeout"
        SGHOST.log("[miss] cast timeout (5s)")
        task.wait(0.4)
        return
    end
    local T = tonumber(r.Taps) or 8
    local w = SGHOST.waits[T] or SGHOST.defaultWait
    st.state = "wait T=" .. tostring(T)
    task.wait(w)
    if not G.on then return end
    local a = SGHOST.call("Reel", T)
    local dt = os.clock() - t0
    st.cycles = st.cycles + 1
    st.activeTime = st.activeTime + dt
    if a and a.Ok == true then
        local id = tostring(a.Id or "?")
        local gold = tonumber(a.Gold) or 0
        st.ok = st.ok + 1
        st.runOk = st.runOk + 1
        st.runGold = st.runGold + gold
        st.runElapsed = st.runElapsed + dt
        st.gold = st.gold + gold
        st.byId[id] = (st.byId[id] or 0) + 1
        st.lastHit = tostring(a.Name or id)
        st.lastGold = gold
        st.lastCycle = dt
        if st.bestCycle == 0 or dt < st.bestCycle then st.bestCycle = dt end
        if dt > st.worstCycle then st.worstCycle = dt end
        local tier, beast, name = SGHOST.meta(id, a.Name)
        st.lastTier = tier
        st.state = "hit " .. tier
        SGHOST.log(string.format("[hit #%d] T=%d w=%.2f %.2fs Tier=%s got=%s Id=%s Gold=%d%s | run %d",
            st.ok, T, w, dt, tostring(r.Tier), tostring(a.Name or "?"), id, gold, beast and " (LEGEND)" or "", st.runOk))
        if (tier == "Rare" or tier == "Legend" or beast) and G.notify then
            SGHOST.toast(string.format("稀有掉落！%s（%s）%s", name, tier, gold > 0 and (" +$" .. gold) or ""))
        end
        if G.stopLegend and (tier == "Legend" or beast) then
            SGHOST.pause("Legend:" .. id)
            return
        end
        if (tonumber(G.maxCatches) or 0) > 0 and st.runOk >= G.maxCatches then
            SGHOST.pause("maxCatches")
            return
        end
        task.wait(0.08)
    else
        st.fail = st.fail + 1
        st.runFail = st.runFail + 1
        st.runElapsed = st.runElapsed + dt
        st.state = "miss T=" .. tostring(T)
        SGHOST.log(string.format("[miss] T=%d w=%.2f %.2fs res=%s", T, w, dt, tostring(a and a.Ok)))
    end
end
function SGHOST.loop()
    if SGHOST.st.task then return end
    SGHOST.st.task = true
    task.spawn(function()
        while alive and genv.__AFK_GEN == myGen do
            local ok, err = xpcall(SGHOST.step, debug.traceback)
            if not ok then
                SGHOST.st.state = "err"
                SGHOST.st.err = tostring(err)
                pcall(SGHOST.log, "[err] " .. tostring(err):sub(1, 240))
            end
            task.wait(0.05)
        end
        SGHOST.st.task = false
        SGHOST.st.active = false
    end)
end

-- v3.1y 海钓 · 海域传送（多选海域 + 每区抛竿次数）：骑着坐骑时把角色传送到所选海域的 X 带，抛满 N 杆自动切下一个海域
-- 注意：主 chunk 局部变量已接近 Lua 200 上限，新增状态统一放全局表 SZONE（0 个主 chunk local）
SZONE = { open = {}, st = { target = nil, pos = 0, base = 0, switches = 0, lastJump = 0, lastFix = 0 }, cache = { key = nil, at = 0, bands = {} } }
function buildSeaZoneCard(pg, S)
    local biomes = zoneBiomes()
    local n = #biomes
    local collapsedH = 120
    local listH = n * 32 + 58
    local cardZ; cardZ, _, seaZoneVal = card(pg, "🌊", "海域传送（多选海域 + 抛竿次数）", collapsedH, "Off")
    seaZoneCard = cardZ
    seaZoneSw = toggle(cardZ, TX, 11, S.sea.zoneOn, function(v) S.sea.zoneOn = v; saveCfg(); refreshUI() end)
    seaZoneBtn = pillBtn(cardZ, 14, 42, 150, 26, "🌊 传送到所选", function()
        task.spawn(function()
            local a = genv.AFK_SUITE
            if a and a.actions and a.actions.seaZoneApply then a.actions.seaZoneApply() end
        end)
    end, 11)
    seaZoneAllBtn = pillBtn(cardZ, 172, 42, 110, 26, "全选 / 全不选", function()
        local full = 0
        for bi = 1, n do full = full + 2 ^ (bi - 1) end
        S.sea.zoneMask = (S.sea.zoneMask == full) and 0 or full
        saveCfg()
        if seaZoneRows then for i = 1, #seaZoneRows do seaZoneRows[i]() end end
        refreshUI()
    end, 11)
    seaZoneFoldBtn = pillBtn(cardZ, 290, 42, 132, 26, "展开列表 ▼", nil, 11)
    seaZoneStatusLb = label(cardZ, "当前: - ｜ 每区 10 杆 ｜ 已选 0 个海域", 11, T.txt, false, { Position = UDim2.fromOffset(14, 74), Size = UDim2.new(1, -28, 0, 16) })
    label(cardZ, "选多个海域 → 骑着坐骑时自动传送到该海域，每区抛 N 杆后切下一个（例：幻影港 10 杆 → 沉没舰队 10 杆 → …）", 10, T.dim, false, { Position = UDim2.fromOffset(14, 96), Size = UDim2.new(1, -28, 0, 14) })
    local holder = mk("Frame", cardZ, { Name = "SeaZoneList", Size = UDim2.new(1, 0, 0, listH), Position = UDim2.fromOffset(0, 116), BackgroundTransparency = 1, Visible = false })
    seaZoneListHolder = holder
    seaZoneRows = {}
    for i = 1, n do
        local b = biomes[i]
        local id = tostring(b.Id or b.Name or ("B" .. i))
        local cn = ZONE_CN[id] or ZONE_CN[tostring(b.Name or "")] or ""
        local text = ((b.Icon or "🌊") .. " " .. tostring(b.Name or id) .. (cn ~= "" and (" · " .. cn) or ""))
        local btn = mk("TextButton", holder, { Size = UDim2.new(1, -24, 0, 28), Position = UDim2.fromOffset(12, (i - 1) * 32), BackgroundColor3 = T.track, BackgroundTransparency = 0.25, Text = "", AutoButtonColor = false, BorderSizePixel = 0, ZIndex = 5 })
        corner(btn, 9)
        local gr = mk("UIGradient", btn, { Rotation = 0, Color = ColorSequence.new(Color3.fromRGB(96, 62, 190), Color3.fromRGB(168, 62, 150)), Enabled = false })
        local lb = label(btn, "", 12, T.dim, false, { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 6 })
        local function render()
            local on = bit(S.sea.zoneMask, i)
            gr.Enabled = on
            btn.BackgroundTransparency = on and 0.0 or 0.25
            btn.BackgroundColor3 = on and Color3.new(1, 1, 1) or T.track
            lb.TextColor3 = on and Color3.new(1, 1, 1) or T.dim
            lb.Font = on and FONT_B or FONT_M
            lb.Text = (on and "✓ " or "") .. text
        end
        btn.Activated:Connect(function()
            S.sea.zoneMask = setBit(S.sea.zoneMask, i, not bit(S.sea.zoneMask, i))
            saveCfg(); render(); refreshUI()
        end)
        seaZoneRows[i] = render
        render()
    end
    seaZoneCastsSl = slider(holder, n * 32 + 4, "每个海域抛竿次数（1–100）", 1, 100, S.sea.zoneCasts, function(v) return v .. " 杆" end, function(v) S.sea.zoneCasts = v; saveCfg(); refreshUI() end)
    local function applyFold()
        local open = SZONE.open[S] == true
        holder.Visible = open
        cardZ.Size = UDim2.new(1, 0, 0, collapsedH + (open and listH or 0))
        seaZoneAllBtn.Visible = open   -- 展开后才能选择（含全选/全不选）
        local t = seaZoneFoldBtn:FindFirstChildOfClass("TextLabel")
        if t then t.Text = open and "收回列表 ▲" or "展开列表 ▼" end
    end
    seaZoneFold = function()
        SZONE.open[S] = not (SZONE.open[S] == true)
        applyFold()
    end
    seaZoneFoldBtn.Activated:Connect(seaZoneFold)
    applyFold()
end

-- 普通地图出售页（世界 / 传奇）：多选稀有度，无数量滑块（几百条批量只属于冰冻深渊）
local function buildSellCards(pg, S)
    local SELL_H = 470
    local cardSell; cardSell, _, sellVal = card(pg, "💰", "自动出售（多选稀有度）", SELL_H, "")
    sellSw = toggle(cardSell, TX, 11, S.sell.on, function(v) S.sell.on = v; saveCfg(); applyAutoSell(); refreshUI() end)
    oneSellBtn = pillBtn(cardSell, 336, 10, 100, 26, "一键出售", function() task.spawn(function() if oneClickSell then oneClickSell() end end) end, 11)
    sellVal.Position = UDim2.new(1, -300, 0, 12); sellVal.Size = UDim2.fromOffset(110, 24)
    sellRows = {}
    local all = mk("TextButton", cardSell, { Size = UDim2.new(1, -24, 0, 28), Position = UDim2.fromOffset(12, 42), BackgroundColor3 = T.card2, BackgroundTransparency = 0.1, Text = "", AutoButtonColor = false, BorderSizePixel = 0, ZIndex = 5 })
    corner(all, 9); stroke(all, T.purple, 0.6, 1)
    label(all, "全选 / 全不选", 12, T.txt, true, { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 6 })
    all.Activated:Connect(function()
        S.sell.mask = (S.sell.mask == 1023) and 0 or 1023
        saveCfg(); applyAutoSell()
        for i = 1, 10 do if sellRows[i] then sellRows[i]() end end
        refreshUI()
    end)
    for i = 1, 10 do
        local y = 76 + (i - 1) * 32
        local btn = mk("TextButton", cardSell, { Size = UDim2.new(1, -24, 0, 28), Position = UDim2.fromOffset(12, y), BackgroundColor3 = T.track, BackgroundTransparency = 0.25, Text = "", AutoButtonColor = false, BorderSizePixel = 0, ZIndex = 5 })
        corner(btn, 9)
        local gr = mk("UIGradient", btn, { Rotation = 0, Color = ColorSequence.new(Color3.fromRGB(96, 62, 190), Color3.fromRGB(168, 62, 150)), Enabled = false })
        local lb = label(btn, "", 12, T.dim, false, { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 6 })
        local name = tostring(sellLevels[i] or ("R" .. i))
        local function render()
            local on = bit(S.sell.mask, i)
            gr.Enabled = on
            btn.BackgroundTransparency = on and 0.0 or 0.25
            btn.BackgroundColor3 = on and Color3.new(1, 1, 1) or T.track
            lb.TextColor3 = on and Color3.new(1, 1, 1) or T.dim
            lb.Font = on and FONT_B or FONT_M
            lb.Text = (on and "✓ " or "") .. name
        end
        btn.Activated:Connect(function()
            S.sell.mask = setBit(S.sell.mask, i, not bit(S.sell.mask, i))
            saveCfg(); applyAutoSell(); render(); refreshUI()
        end)
        sellRows[i] = render
        render()
    end
    sellIntSl = slider(cardSell, 76 + 10 * 32 + 4, "出售扫描间隔（1–30 秒）", 1, 30, S.sell.interval, function(v) return "每 " .. v .. " 秒" end, function(v) S.sell.interval = v; saveCfg(); refreshUI() end)
end

local function buildUpPage(pg, S)
    local cardBuy; cardBuy, _, buyVal = card(pg, "🛒", "自动购买（钱够就买）", 240, "")
    buyRodSw = toggle(cardBuy, TX, 44, S.buy.rod, function(v) S.buy.rod = v; saveCfg() end)
    buyBarSw = toggle(cardBuy, TX, 78, S.buy.bar, function(v) S.buy.bar = v; saveCfg() end)
    buyBaitSw = toggle(cardBuy, TX, 112, S.buy.bait, function(v) S.buy.bait = v; saveCfg() end)
    buyTrailSw = toggle(cardBuy, TX, 146, S.buy.trails, function(v) S.buy.trails = v; saveCfg() end)
    buyPenSw = toggle(cardBuy, TX, 180, S.buy.pen, function(v) S.buy.pen = v; saveCfg() end)
    rowText(cardBuy, 44, "鱼竿", "按 Index 顺序买下一把未拥有的", 360)
    rowText(cardBuy, 78, "杠杆", "BuyTier Bar", 360)
    rowText(cardBuy, 112, "鱼饵", "补货至 " .. tostring(S.buy.baitKeep) .. " · 买得起的最高幸运", 360)
    rowText(cardBuy, 146, "踪迹", "按价格买未拥有的现金踪迹（Trails Buy）", 360)
    rowText(cardBuy, 180, "围栏（鱼护容量）", "主世界 BuyTier Pen / 传奇之海 Legends Pen，钱够就升下一级", 360)
    buyNoteLb = label(cardBuy, "", 10, T.light, false, { Position = UDim2.fromOffset(14, 212), Size = UDim2.new(1, -28, 0, 16) })
end

local function buildTrainPage(pg, S)
    local cardTrain; cardTrain, _, trainVal = card(pg, "🏋️", "锻炼", 110, "Auto")
    trainSw = toggle(cardTrain, TX, 44, S.train.auto, function(v) S.train.auto = v; saveCfg() end)
    dblSw = toggle(cardTrain, TX, 78, S.train.double, function(v) S.train.double = v; saveCfg() end)
    rowText(cardTrain, 44, "自动训练", "传送到单杠并 StartTraining；关掉开关自动 Stop 并离开单杠", 360)
    rowText(cardTrain, 78, "自动点 2x 气泡", "DoubleRep 气泡一出现就秒点（不看界面，属性为真即点）", 360)
end

-- v3.1u 海钓页（world / legend 专属）：卡1 状态面板+按钮 / 卡2 官方抛竿 / 卡3 秒海钓 / 卡4 自动化·自愈
local function buildSeaPage(pg, S)
    local c; c, _, seaVal = card(pg, "🚤", "海钓 · 骑宠出海", 212, "")
    seaStatLb = label(c, "坐骑 - ｜ - ｜ 余量 - ｜ 海速 -", 11, T.accent, true, { Position = UDim2.fromOffset(14, 42), Size = UDim2.new(1, -28, 0, 18) })
    seaMsgLb = label(c, "未出海 · 成功 0 · 秒钓 0", 10, T.dim, false, { Position = UDim2.fromOffset(14, 60), Size = UDim2.new(1, -28, 0, 14) })
    seaOutBtn = pillBtn(c, 14, 80, 146, 30, "🚤 骑宠出海", function()
        task.spawn(function()
            local a = genv.AFK_SUITE
            if a and a.actions and a.actions.seaGoOut then a.actions.seaGoOut() end
        end)
    end, 12)
    seaBackBtn = pillBtn(c, 166, 80, 138, 30, "🏝️ 回岸", function()
        task.spawn(function()
            local a = genv.AFK_SUITE
            if a and a.actions and a.actions.seaGoShore then a.actions.seaGoShore(true) end
        end)
    end, 12)
    seaPickBtn = pillBtn(c, 310, 80, 154, 30, "🏆 换最佳坐骑", function()
        task.spawn(function()
            local a = genv.AFK_SUITE
            if a and a.actions and a.actions.seaSwapBest then a.actions.seaSwapBest() end
        end)
    end, 12)
    seaRideLb = label(c, "可骑坐骑：-", 11, T.txt, false, { Position = UDim2.fromOffset(14, 120), Size = UDim2.new(1, -28, 0, 18) })
    seaFarLb = label(c, "抛竿距离 - ｜ 余量 -", 11, T.txt, false, { Position = UDim2.fromOffset(14, 140), Size = UDim2.new(1, -28, 0, 18) })
    seaSpeedLb = label(c, "海速 - ｜ 官方抛竿 - ｜ 秒海钓 -", 11, T.txt, false, { Position = UDim2.fromOffset(14, 160), Size = UDim2.new(1, -28, 0, 18) })
    label(c, "出海=按最高加成坐骑一步下海；回岸=回岸并下座；换最佳=下座→按最佳加成重新出海", 10, T.dim, false, { Position = UDim2.fromOffset(14, 184), Size = UDim2.new(1, -28, 0, 14) })

    local c2; c2, _, seaVal2 = card(pg, "🎣", "海上自动抛竿（官方流程）", 136, "")
    local function seaNudgeOut(v)
        -- 打开海钓开关时若还在岸上，立刻骑宠出海一次，免得「开了没反应」
        if not v then return end
        task.spawn(function()
            task.wait(0.05)
            local a = genv.AFK_SUITE
            if not (a and a.actions and a.actions.seaNow) then return end
            local _, atSea = a.actions.seaNow()
            if atSea then return end
            local ok2, err2 = a.actions.seaGoOut()
            if not ok2 then a.state.seaMsg = "自动出海失败: " .. tostring(err2) end
        end)
    end
    seaSw = toggle(c2, TX, 11, S.sea.on, function(v) S.sea.on = v; saveCfg(); refreshUI(); seaNudgeOut(v) end)
    rowText(c2, 44, "自动抛竿 · Cast.rideFish", "在海上且未 TOO FAR 时按间隔抛竿（含完整动画）；关掉即停止发竿", 380)
    seaGapSl = slider(c2, 82, "抛竿间隔（0.4–5 秒，步进 0.1）", 0.4, 5, S.sea.gap, function(v) return string.format("%.1f 秒", v) end, function(v) S.sea.gap = math.floor(v * 10 + 0.5) / 10; saveCfg(); refreshUI() end, 0.1)

    local c3; c3, _, seaVal3 = card(pg, "⚡", "秒海钓（远程直连）", 136, "")
    seaFastSw = toggle(c3, TX, 11, S.sea.fast, function(v) S.sea.fast = v; saveCfg(); refreshUI(); seaNudgeOut(v) end)
    rowText(c3, 44, "秒海钓 · 跳过整段抛竿动画", "CastBegin(\"ride\") → Cast(nil,nil) → ClaimCatch(Id) → CastEnd，直接结算", 380)
    seaFastGapSl = slider(c3, 82, "秒钓间隔（0.15–3 秒，步进 0.05）", 0.15, 3, S.sea.fastGap, function(v) return string.format("%.2f 秒", v) end, function(v) S.sea.fastGap = math.floor(v * 100 + 0.5) / 100; saveCfg(); refreshUI() end, 0.05)

    local c4; c4, _, seaVal4 = card(pg, "🧭", "海钓自动化 · 自愈", 342, "")
    seaAutoSw = toggle(c4, TX, 44, S.sea.auto, function(v) S.sea.auto = v; saveCfg(); refreshUI() end)
    rowText(c4, 44, "自动出海", "开着抛竿/秒海钓时，在岸上自动骑最佳坐骑出海（不用手动点按钮）", 380)
    seaPickSw = toggle(c4, TX, 78, S.sea.pick, function(v) S.sea.pick = v; saveCfg(); refreshUI() end)
    rowText(c4, 78, "自动选最佳坐骑", "按宠物加成排序（Luck 优先，其次 Cash · 闪光优先）；出海前骑着更差的先换", 380)
    seaFarSw = toggle(c4, TX, 112, S.sea.returnFar, function(v) S.sea.returnFar = v; saveCfg(); refreshUI() end)
    rowText(c4, 112, "TOO FAR 自动回岸重出", "坐骑太靠外抛不到鱼时：回岸 → 立刻重新出海回近岸位，再继续抛竿", 380)
    seaCycleSw = toggle(c4, TX, 146, S.sea.cycle, function(v) S.sea.cycle = v; saveCfg(); refreshUI() end)
    rowText(c4, 146, "全自动循环（够 N 条回岸再出海）", "海上钓满 N 条 → 回岸下座约 3.5 秒（自动出售/买饵/装备照跑）→ 再出海", 380)
    seaAfkSw = toggle(c4, TX, 180, S.sea.afkResume, function(v) S.sea.afkResume = v; saveCfg(); refreshUI() end)
    rowText(c4, 180, "AFK 后自动恢复海钓", "Idled 保活后 / 游戏 AfkRejoin 标记 / Cast 卡死超时 → 自动复位并重新抛竿", 380)
    seaBubbleSw = toggle(c4, TX, 214, S.sea.bubble, function(v) S.sea.bubble = v; saveCfg(); refreshUI() end)
    rowText(c4, 214, "海钓双倍气泡自动点", "x2 LUCK / x100 LUCK 气泡一出现就秒点（海钓期间同样生效）", 380)
    seaOffSw = toggle(c4, TX, 248, S.sea.autoOff, function(v) S.sea.autoOff = v; saveCfg(); refreshUI() end)
    rowText(c4, 248, "回岸自动下座 / 换坐骑先下座", "岸上不需要出海时自动 Ride off；换坐骑时先下座再按最佳重新上", 380)
    seaCycleSl = slider(c4, 282, "回岸条数（1–100）", 1, 100, S.sea.cycleN, function(v) return v .. " 条" end, function(v) S.sea.cycleN = v; saveCfg(); refreshUI() end)
    -- v3.1y 海钓页专属：海域传送（骑坐骑传送到所选海域）；岸钓的「钓区传送」回钓鱼页
    buildSeaZoneCard(pg, S)
    buildZoneCard(pg, S)
end

-- v3.2 幽灵之海（Ghost Sea）卡片：挂在主世界套「海钓」页末尾（world 套专属，逻辑固定读 SETS.ghost.ghost）
function buildGhostCard(pg, S)
    local GH_H = 492
    local c; c, _, ghostVal = card(pg, "👻", "幽灵之海 · 秒钓（固定 x2 幸运）", GH_H, "Off")
    ghostSw, ghostSwSet, ghostSwGet = toggle(c, TX, 11, S.ghost.on, function(v)
        S.ghost.on = v
        -- syncing：refreshUI 把自动停/自动续的状态同步到开关外观，不是用户手动关，不能清掉停因和续时
        if not v and not SGHOST.st.syncing then
            SGHOST.st.resumeAt = 0
            SGHOST.st.lastStop = ""
            SGHOST.st.state = "idle"
            SGHOST.st.active = false
            SGHOST.log("[off] user toggled off")
        end
        saveCfg(); refreshUI()
    end)
    rowText(c, 44, "秒钓 · Cast(1)+Reel · 幸运固定 x2", "满力度 Cast(1) → 幸运 = 1+(CastLuck-1)×1 = 2；按档位等待后 Reel(Taps) 一击命中", 380)
    pillBtn(c, 14, 82, 136, 28, "🚪 进幽灵之海", function()
        task.spawn(function() pcall(SGHOST.enter); pcall(refreshUI) end)
    end, 11)
    pillBtn(c, 158, 82, 100, 28, "🏝️ 离开", function()
        task.spawn(function() pcall(SGHOST.leave); pcall(refreshUI) end)
    end, 11)
    pillBtn(c, 266, 82, 116, 28, "🔄 重置统计", function()
        SGHOST.reset(); pcall(refreshUI)
    end, 11)
    ghostStatLb = label(c, "状态 idle ｜ 本轮 0/∞ ｜ 会话 0 成功 · 0 失败", 11, T.accent, true, { Position = UDim2.fromOffset(14, 118), Size = UDim2.new(1, -28, 0, 18) })
    ghostRateLb = label(c, "均耗 - ｜ 金币/时 - ｜ 条/时 -", 11, T.txt, false, { Position = UDim2.fromOffset(14, 138), Size = UDim2.new(1, -28, 0, 18) })
    ghostDropLb = label(c, "掉落: -", 10, T.dim, false, { Position = UDim2.fromOffset(14, 158), Size = UDim2.new(1, -28, 0, 32), TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, TextTruncate = Enum.TextTruncate.None })
    ghostPoseLb = label(c, "位置: 不在幽灵之海", 10, T.txt, false, { Position = UDim2.fromOffset(14, 196), Size = UDim2.new(1, -28, 0, 16) })
    ghostCountSl = slider(c, 222, "每轮上限（0–200，0=无限；达到后自动停，续等>0 则到点自动续）", 0, 200, S.ghost.maxCatches, function(v) return v == 0 and "无限" or (v .. " 条") end, function(v) S.ghost.maxCatches = v; saveCfg(); refreshUI() end)
    ghostDelaySl = slider(c, 268, "自动续等待（0–120 秒，0=不自动续）", 0, 120, S.ghost.resumeDelay, function(v) return v == 0 and "不自动续" or (v .. " 秒后继续") end, function(v) S.ghost.resumeDelay = v; saveCfg(); refreshUI() end)
    ghostStopLegSw = toggle(c, TX, 318, S.ghost.stopLegend, function(v) S.ghost.stopLegend = v; saveCfg(); refreshUI() end)
    rowText(c, 318, "遇 Legend 自动停", "钓到 Legend 稀有度（Ghost Kraken / Ghost Leviathan 等）立即停；配合自动续等待到点继续", 380)
    ghostAutoEnterSw = toggle(c, TX, 352, S.ghost.autoEnter, function(v) S.ghost.autoEnter = v; saveCfg(); refreshUI() end)
    rowText(c, 352, "不在幽灵之海自动进场", "离开幽灵之海后自动 GhostSea/Board 传送回来继续钓", 380)
    ghostAutoLeaveSw = toggle(c, TX, 386, S.ghost.autoLeave, function(v) S.ghost.autoLeave = v; saveCfg(); refreshUI() end)
    rowText(c, 386, "停止后自动离开", "达到上限 / 遇 Legend 停下后自动 GhostSea/Leave 回主世界", 380)
    ghostNotifySw = toggle(c, TX, 420, S.ghost.notify, function(v) S.ghost.notify = v; saveCfg(); refreshUI() end)
    rowText(c, 420, "稀有掉落提醒", "Rare / Legend 掉落时屏幕通知 + 首页状态提示", 380)
    label(c, "档位策略（实测）：Taps 8→等 2.05s · 12→2.35s · 16→2.70s · 24→3.80s；提前或 Taps 不对会 miss", 10, T.dim, false, { Position = UDim2.fromOffset(14, 458), Size = UDim2.new(1, -28, 0, 14) })
end

-- v3.4 幽灵之海 · 统计页（全部 11 种可钓物品：Config.GhostSea.Catches 顺序 + 中文名 + 稀有度 + 数量 + 占比）
GHOST_CN = { Pouch = "一袋黄金", Chest = "黄金宝箱", Worm = "彩虹蠕虫", Luck = "X2 运气（15 分钟）", Jackpot = "头奖诱饵",
    Hoard = "船长的宝藏", Egg = "海盗蛋", Kaiju = "凯杰乌药剂", GhostKraken = "幽灵克拉肯", GhostLeviathan = "幽灵巨兽", BoneLeviathan = "海盗骨之巨兽" }
GHOST_ORDER = { "Pouch", "Chest", "Worm", "Luck", "Jackpot", "Hoard", "Egg", "Kaiju", "GhostKraken", "GhostLeviathan", "BoneLeviathan" }
GHOST_TIER_COLOR = { Common = Color3.fromRGB(232, 232, 242), Uncommon = Color3.fromRGB(120, 214, 255), Rare = Color3.fromRGB(255, 206, 70), Legend = Color3.fromRGB(150, 255, 200) }
GHOST_ODDS_TXT = "参考几率（短距｜远距）：一袋黄金 1/1｜1/1 · 黄金宝箱 1/7｜1/7 · 彩虹蠕虫 1/25｜1/26 · X2 运气 1/400｜1/210 · 头奖诱饵 1/50｜1/26 · 船长的宝藏 1/67｜1/35 · 海盗蛋 1/100｜1/52 · 凯杰乌药剂 1/667｜1/350 · 幽灵克拉肯 1/2000｜1/1050 · 幽灵巨兽 1/5000｜1/2624 · 海盗骨之巨兽 1/10000｜1/5249"
function buildGhostStats(pg, S)
    local gs = Config and Config.GhostSea
    local list, seen = {}, {}
    if gs and type(gs.Catches) == "table" then
        for _, v in ipairs(gs.Catches) do
            local id = tostring(v.Id or "?")
            if not seen[id] then
                seen[id] = true
                list[#list + 1] = { id = id, name = tostring(v.Name or id), tier = tostring(v.Tier or "?"), w = tonumber(v.Weight) or 0 }
            end
        end
    end
    for _, id in ipairs(GHOST_ORDER) do
        if not seen[id] then
            seen[id] = true
            list[#list + 1] = { id = id, name = id, tier = (SGHOST.hintTier or {})[id] or "?", w = 0 }
        end
    end
    local n = #list
    local ST_H = 150 + n * 30 + 44
    local c; c, _, ghostStatVal = card(pg, "📊", "统计 · 幽灵之海（全部可钓物品）", ST_H, "")
    pillBtn(c, 14, 42, 120, 26, "🔄 重置统计", function() SGHOST.reset(); pcall(refreshUI) end, 11)
    pillBtn(c, 142, 42, 120, 26, "🧹 只清掉落", function() SGHOST.resetDrops(); pcall(refreshUI) end, 11)
    ghostSumLb = label(c, "会话成功 0 ｜ 失败 0 ｜ 金币 0 ｜ 均耗 - ｜ 金币/时 - ｜ 条/时 -", 11, T.accent, true, { Position = UDim2.fromOffset(14, 76), Size = UDim2.new(1, -28, 0, 18) })
    ghostEffLb = label(c, "本轮 0 成功 · 0 失败 ｜ 最佳 - ｜ 最慢 - ｜ 进出场 0/0 ｜ 累计活跃 0s", 10, T.dim, false, { Position = UDim2.fromOffset(14, 96), Size = UDim2.new(1, -28, 0, 16) })
    label(c, "物品", 10, T.dim, false, { Position = UDim2.fromOffset(20, 120), Size = UDim2.fromOffset(200, 14) })
    label(c, "稀有度", 10, T.dim, false, { Position = UDim2.fromOffset(244, 120), Size = UDim2.fromOffset(76, 14) })
    label(c, "数量", 10, T.dim, false, { Position = UDim2.fromOffset(320, 120), Size = UDim2.fromOffset(54, 14), TextXAlignment = Enum.TextXAlignment.Right })
    label(c, "占比", 10, T.dim, false, { Position = UDim2.fromOffset(378, 120), Size = UDim2.fromOffset(56, 14), TextXAlignment = Enum.TextXAlignment.Right })
    ghostStatRows = {}
    for i, it in ipairs(list) do
        local y = 140 + (i - 1) * 30
        local row = mk("Frame", c, { Size = UDim2.new(1, -24, 0, 26), Position = UDim2.fromOffset(12, y), BackgroundColor3 = T.card2, BackgroundTransparency = 0.35, BorderSizePixel = 0, ZIndex = 4 })
        corner(row, 8)
        local tc = GHOST_TIER_COLOR[it.tier] or T.txt
        local cn = GHOST_CN[it.id] or it.name
        local mark = (it.tier == "Legend" and "👑 ") or (it.tier == "Rare" and "★ ") or ""
        label(row, mark .. cn, 12, tc, true, { Position = UDim2.fromOffset(8, 0), Size = UDim2.fromOffset(228, 26), ZIndex = 5 })
        label(row, it.tier, 10, tc, false, { Position = UDim2.fromOffset(232, 0), Size = UDim2.fromOffset(72, 26), ZIndex = 5 })
        local num = label(row, "0", 12, T.dim, true, { Position = UDim2.fromOffset(304, 0), Size = UDim2.fromOffset(56, 26), TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 5 })
        local pct = label(row, "0.0%", 10, T.dim, false, { Position = UDim2.fromOffset(362, 0), Size = UDim2.fromOffset(56, 26), TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 5 })
        local barc = mk("Frame", row, { Size = UDim2.new(0, 0, 0, 2), Position = UDim2.fromOffset(8, 23), BackgroundColor3 = tc, BorderSizePixel = 0, ZIndex = 6 })
        ghostStatRows[it.id] = { num = num, pct = pct, bar = barc, tier = it.tier, name = cn }
    end
    label(c, GHOST_ODDS_TXT, 9, T.dim, false, { Position = UDim2.fromOffset(14, 140 + n * 30 + 2), Size = UDim2.new(1, -28, 0, 40), TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, TextTruncate = Enum.TextTruncate.None })
end

-- v3.4 幽灵之海 · 自动装备最好的宠物（PetEquip Best）
function buildGhostPetCard(pg, S)
    local c; c, _, ghostPetVal = card(pg, "🐾", "自动装备最好的宠物", 92, "")
    ghostPetSw = toggle(c, TX, 11, S.ghost.petOn, function(v) S.ghost.petOn = v; saveCfg(); refreshUI() end)
    rowText(c, 44, "自动装备最好的宠物 · PetEquip Best", "每隔几秒调用 PetEquip(\"Best\")：有更好的就换上，已是最佳组合时无操作", 380)
end

-- 冰冻深渊：撒网页 / 出售页 / 钻机页
local function buildFrozenPages(key, S)
    -- 撒网
    local pgNet = makePage("net")
    do
        local c = card(pgNet, "🕸️", "撒网 · 雪洞", 228, "")
        local netStat = label(c, "", 10, T.accent, true, { Position = UDim2.new(1, -230, 0, 14), Size = UDim2.fromOffset(216, 20), TextXAlignment = Enum.TextXAlignment.Right })
        frozenNetSw = toggle(c, TX, 44, S.frozen.net, function(v) S.frozen.net = v; saveCfg() end)
        rowText(c, 44, "自动撒网捕鱼", "按下方间隔自动 Frozen Net（受服务端 NetGap 3.2s 冷却限制）", 400)
        fastNetSw = toggle(c, TX, 78, S.frozen.fastNet, function(v) S.frozen.fastNet = v; saveCfg(); refreshUI() end)
        rowText(c, 78, "跳过铺网动画", "不播 3.8 秒铺网过场，直接发 Frozen Net", 400)
        wideRangeSw = toggle(c, TX, 112, S.frozen.wideRange, function(v) S.frozen.wideRange = v; saveCfg(); applyNetRange() end)
        rowText(c, 112, "扩大井的有效范围", "离开冰洞也不置灰：按钮常亮，撒网自动回洞完成", 400)
        label(c, "范围扩大后,撒网请求会在瞬间回洞发出再把你传回原位", 10, T.dim, false, { Position = UDim2.fromOffset(14, 150), Size = UDim2.new(1, -28, 0, 16) })
        netGapSl = slider(c, 170, "撒网间隔（3.2–10 秒，步进 0.1）", 3.2, 10, tonumber(S.frozen.netGap) or 3.3, function(v) return string.format("%.1f 秒", v) end, function(v) S.frozen.netGap = math.floor(v * 10 + 0.5) / 10; saveCfg(); refreshUI() end, 0.1)
        netStatLb = netStat
    end
    do
        local c; c, _, relicVal = card(pgNet, "🏺", "遗物自动放密室", 90, "")
        relicSw = toggle(c, TX, 11, S.frozen.placeRelics, function(v) S.frozen.placeRelics = v; saveCfg() end)
        rowText(c, 44, "捞出遗物自动放密室", "检测到未放置遗物 → Frozen Place / 传送到 Place 提示点", 400)
    end
    do
        local c; c, _, hireVal = card(pgNet, "🎣", "自动雇佣渔夫（Frozen Fisher）", 90, "")
        hireSw = toggle(c, TX, 44, S.frozen.hire, function(v) S.frozen.hire = v; saveCfg() end)
        rowText(c, 44, "自动购买渔夫", "未雇佣且冰霜币 ≥ 10,000 → Frozen Hire", 400)
    end
    do
        local c; c, _, sanctVal = card(pgNet, "🧜", "遗物密室 · 自动撒网", 214, "")
        sanctSw, sanctSwSet, sanctSwGet = toggle(c, TX, 44, (tonumber(S.frozen.sanctMode) or 0) > 0, function(v)
            local cur = tonumber(S.frozen.sanctMode) or 0
            S.frozen.sanctMode = v and (cur > 0 and cur or 1) or 0
            if S.frozen.sanctMode == 0 then State.sanctPhase = "hole"; State.sanctPhaseN = 0 end
            if S.frozen.sanctMode == 2 then State.sanctPhase = "sanct" end
            State.leviAt = 0
            saveCfg(); refreshUI()
        end)
        rowText(c, 44, "遗物密室自动捕鱼", "圣所水池撒网：固定最高深度×1.5（12 条/网）· 有概率咬钩暴风雪龙", 390)
        sanctModeBtn = pillBtn(c, 14, 84, 210, 26, "模式：轮换（外洞 ⇄ 密室）", function()
            local cur = tonumber(S.frozen.sanctMode) or 0
            if cur == 1 then S.frozen.sanctMode = 2 elseif cur == 2 then S.frozen.sanctMode = 1 end
            State.sanctPhase = (tonumber(S.frozen.sanctMode) or 0) == 2 and "sanct" or "hole"
            State.sanctPhaseN = 0
            saveCfg(); refreshUI()
        end, 11)
        label(c, "打开后点按钮切换：轮换 / 仅密室", 10, T.dim, false, { Position = UDim2.fromOffset(234, 84), Size = UDim2.fromOffset(260, 26) })
        sanctEverySl = slider(c, 116, "轮换：每边撒网次数（1–20 网）", 1, 20, tonumber(S.frozen.sanctEvery) or 5, function(v) return v .. " 网" end, function(v) S.frozen.sanctEvery = math.floor(v + 0.5); saveCfg(); refreshUI() end)
        sanctStatLb = label(c, "遗物密室：未开启", 11, T.accent, true, { Position = UDim2.fromOffset(14, 166), Size = UDim2.new(1, -28, 0, 18) })
        label(c, "直接传送往返外洞 ⇄ 密室（瞬移到位）；密室固定最高深度，不受钻机等级限制", 10, T.dim, false, { Position = UDim2.fromOffset(14, 188), Size = UDim2.new(1, -28, 0, 16) })
    end
    -- 出售
    local pgSell = makePage("sell")
    do
        local c; c, _, frozenVal = card(pgSell, "💰", "出售冰冻鱼获（传送卖鱼 → 回井）", 300, "")
        frozenVal.Position = UDim2.new(1, -260, 0, 12); frozenVal.Size = UDim2.fromOffset(230, 24)
        frozenSellBtn = pillBtn(c, 384, 10, 96, 26, "一键出售", function() task.spawn(function() if frozenSellTrip then frozenSellTrip() end end) end, 11)
        sellSw = toggle(c, TX, 44, S.sell.on, function(v) S.sell.on = v; saveCfg() end)
        rowText(c, 44, "捕到指定数量自动去卖", "传送到出售圈 → Frozen Sell 卖光鱼袋 → 传回冰洞继续撒网", 400)
        sellBatchSl = slider(c, 78, "每次出售数量（100–1000，步进 100）", 100, 1000, S.sell.batch, function(v) return v .. " 条" end, function(v) S.sell.batch = v; saveCfg(); refreshUI() end, 100)
        sellIntSl = slider(c, 124, "出售检查间隔（1–30 秒）", 1, 30, S.sell.interval, function(v) return "每 " .. v .. " 秒" end, function(v) S.sell.interval = v; saveCfg() end)
        label(c, "鱼袋里的鱼 ≥ 上面数量时触发：传送到出售点卖出全部,再传回自己的冰洞", 10, T.dim, false, { Position = UDim2.fromOffset(14, 176), Size = UDim2.new(1, -28, 0, 16) })
        label(c, "「一键出售」= 立即传送去卖再回井", 10, T.dim, false, { Position = UDim2.fromOffset(14, 196), Size = UDim2.new(1, -28, 0, 16) })
    end
    -- 钻机
    local pgDrill = makePage("drill")
    do
        local c; c, _, drillVal = card(pgDrill, "⛏️", "自动升级钻机", 160, "")
        drillSw = toggle(c, TX, 44, S.frozen.drill, function(v) S.frozen.drill = v; saveCfg() end)
        rowText(c, 44, "自动升级钻机", "Frozen Drill 升到目标等级（冰霜币够就升）", 400)
        drillMax = 6
        do local okD, n = pcall(function() return #(Config.Frozen and Config.Frozen.Drills or {}) end); if okD and type(n) == "number" and n > 0 then drillMax = n end end
        S.frozen.drillTarget = math.clamp(tonumber(S.frozen.drillTarget) or 2, 1, drillMax)
        drillSl = slider(c, 78, "钻机目标等级", 1, drillMax, S.frozen.drillTarget, function(v) return "Lv." .. v end, function(v) S.frozen.drillTarget = v; saveCfg(); refreshUI() end)
    end
    -- 杂项
    local pgMisc = makePage("misc")
    buildHatchCard(pgMisc, S)
end

-- v3.8 补图鉴卡片（主世界 / 传奇之海 两个杂项页共用；配置以主世界套 SETS.world.misc 为准，legend.misc.index/indexMode 镜像）
local function buildIndexCard(pg, S)
    local M = SETS.world.misc
    local c
    c = card(pg, "🧩", "杂项 · 自动补图鉴 / 重生", 352, "功能1")
    local featBtn = pillBtn(c, 14, 42, 150, 26, "① 补图鉴 + 自动重生", function()
        M.index, M.rebirth = true, true
        if M.indexMode ~= 2 and M.indexMode ~= 3 then M.indexMode = 1 end
        M.index = true
        SETS.legend.misc.index = true
        SETS.legend.misc.indexMode = M.indexMode
        M.rotate = 25
        if rotateSlSet then pcall(rotateSlSet, 25) end
        (S or SETS.world).train.double = true
        saveCfg()
        State.lastMsg = "已开启 补图鉴 + 自动重生"
        switchSet("world")
        if refreshUI then pcall(refreshUI) end
    end, 11)
    indexSw = toggle(c, TX, 74, M.index, function(v)
        M.index = v
        SETS.world.misc.index = v
        SETS.legend.misc.index = v
        SETS.legend.misc.indexMode = tonumber(M.indexMode) or 1
        saveCfg(); refreshUI()
    end)
    rowText(c, 74, "自动补满图鉴（海钓版 · 三种模式）", "① 轮换：两图换着来 ② 只去主世界 ③ 只去传奇之海；遇「太远了」/钓完最后一片 按模式从第 1 片重来", 380)
    do
        local modeBtns = {}
        local function paintMode()
            local curMode = SIDX.mode()
            for i = 1, 3 do
                local b = modeBtns[i]
                if b then
                    local on = (curMode == i)
                    b.BackgroundColor3 = on and Color3.new(1, 1, 1) or T.track
                    local gr = b:FindFirstChildOfClass("UIGradient")
                    if gr then gr.Enabled = on end
                    local lb = b:FindFirstChildOfClass("TextLabel")
                    if lb then lb.TextColor3 = on and Color3.new(1, 1, 1) or T.dim; lb.Font = on and FONT_B or FONT_M end
                end
            end
        end
        local modeOpts = { { 1, "① 轮换（两图）" }, { 2, "② 只去主世界" }, { 3, "③ 只去传奇之海" } }
        for i2, o in ipairs(modeOpts) do
            modeBtns[i2] = pillBtn(c, 14 + (i2 - 1) * 118, 108, 112, 26, o[2], function()
                M.indexMode = o[1]
                SETS.world.misc.indexMode = o[1]
                SETS.legend.misc.indexMode = o[1]
                saveCfg()
                pcall(paintMode)
                State.lastMsg = "补图鉴模式：" .. o[2]
                if refreshUI then pcall(refreshUI) end
            end, 11)
        end
        pcall(paintMode)
    end
    rebirthSw = toggle(c, TX, 144, M.rebirth, function(v) M.rebirth = v; saveCfg() end)
    rowText(c, 144, "达标自动重生", "图鉴达标(Prestige Ready)时自动 Prestige，保留最好的鱼", 380)
    idxStatLb = label(c, "当前地图图鉴 -", 11, T.accent, true, { Position = UDim2.fromOffset(14, 180), Size = UDim2.new(1, -28, 0, 18) })
    gateSw = toggle(c, TX, 214, M.gate, function(v) M.gate = v; saveCfg(); refreshUI() end)
    rowText(c, 214, "重生后力量判定", "Prestige 后力量低于门槛：暂停钓鱼/图鉴，自动训练+点 2x 气泡，达标自动恢复", 380)
    gateQiSl = slider(c, 248, "所需气能量（Qi = 10^18）", 1, 100, tonumber(M.gateQi) or 2, function(v) return tostring(v) .. " Qi" end, function(v) M.gateQi = v; saveCfg(); refreshUI() end)
    rotateSl, rotateSlSet = slider(c, 294, "每区抛竿次数（抛满自动换区）", 1, 100, tonumber(M.rotate) or 25, function(v) return v .. " 杆" end, function(v) M.rotate = v; saveCfg() end)
end

buildSet = function(key)
    local S = getSet(key)
    -- 清掉旧控件句柄，刷新线程只认当前套的控件
    equipVal, equipSw, equipSl, fishVal, fishSw, fishLuckVal, storeSw, fastVal, fastSw, fastAnimSw, bubbleSw = nil
    farmVal, farmSw, farmCatchSl, farmTimeSl, sellVal, sellSw, sellRows, oneSellBtn, sellBatchSl, sellIntSl = nil
    buyRodSw, buyBarSw, buyBaitSw, buyTrailSw, buyPenSw, rodSub, barSub, buyNoteLb = nil
    trainVal, trainSw, dblSw, idxVal, idxStatLb, indexSw, rebirthSw, gateSw, gateQiSl, rotateSl, rotateSlSet, hatchSw, hatchVal = nil
    frozenVal, frozenNetSw, frozenSellBtn, fastNetSw, wideRangeSw, relicSw, drillSw, drillSl, drillVal, relicVal, netStatLb, hireSw, hireVal, netGapSl = nil
    sanctSw, sanctSwSet, sanctSwGet, sanctModeBtn, sanctEverySl, sanctVal, sanctStatLb = nil
    seaVal, seaVal2, seaVal3, seaVal4, seaStatLb, seaMsgLb, seaOutBtn, seaBackBtn, seaPickBtn, seaRideLb, seaFarLb, seaSpeedLb = nil
    seaSw, seaGapSl, seaFastSw, seaFastGapSl, seaAutoSw, seaPickSw, seaFarSw, seaCycleSw, seaAfkSw, seaBubbleSw, seaOffSw, seaCycleSl = nil
    zoneCard, zoneVal, zoneSw, zoneBtn, zoneAllBtn, zoneFoldBtn, zoneFold, zoneStatusLb, zoneCastsSl, zoneRows, zoneListHolder = nil
    seaZoneCard, seaZoneVal, seaZoneSw, seaZoneBtn, seaZoneAllBtn, seaZoneFoldBtn, seaZoneFold, seaZoneStatusLb, seaZoneCastsSl, seaZoneRows, seaZoneListHolder = nil
    ghostVal, ghostSw, ghostSwSet, ghostSwGet, ghostStatLb, ghostRateLb, ghostDropLb, ghostPoseLb = nil
    ghostCountSl, ghostDelaySl, ghostStopLegSw, ghostAutoEnterSw, ghostAutoLeaveSw, ghostNotifySw = nil
    ghostStatVal, ghostSumLb, ghostEffLb, ghostStatRows, ghostPetVal, ghostPetSw = nil
    homeUI = nil
    cardIndex = 0
    local pgHome = makePage("home")
    buildHome(pgHome, S)
    if key == "ghost" then
        -- v3.4 幽灵之海专属套：首页 / 幽灵之海（秒钓 + 自动装备宠物 + 自动孵蛋）/ 统计（全部 11 种可钓物品）
        buildNav({ {"home", "🏠", "首页"}, {"ghost", "👻", "幽灵之海"}, {"stats", "📊", "统计"} })
        local pgG = makePage("ghost")
        buildGhostCard(pgG, S)
        buildGhostPetCard(pgG, S)
        buildHatchCard(pgG, S)
        buildGhostStats(makePage("stats"), S)
    elseif key == "frozen" then
        buildNav({ {"home", "🏠", "首页"}, {"net", "🕸️", "撒网"}, {"sell", "💰", "出售"}, {"drill", "⛏️", "钻机"}, {"misc", "🥚", "杂项"} })
        buildFrozenPages(key, S)
    elseif key == "legend" then
        buildNav({ {"home", "🏠", "首页"}, {"fish", "🎣", "钓鱼"}, {"sea", "🚤", "海钓"}, {"sell", "💰", "出售"}, {"up", "🛒", "升级"}, {"train", "🏋️", "训练"}, {"misc", "🧩", "杂项"} })
        local pgFish = makePage("fish")
        buildEquipCard(pgFish, S); buildFishCard(pgFish, S); buildFastCard(pgFish, S)
        buildSeaPage(makePage("sea"), S)
        buildSellCards(makePage("sell"), S)
        buildUpPage(makePage("up"), S)
        buildTrainPage(makePage("train"), S)
        buildIndexCard(makePage("misc"), S)
        buildHatchCard(makePage("misc"), S)
    else
        buildNav({ {"home", "🏠", "首页"}, {"fish", "🎣", "钓鱼"}, {"sea", "🚤", "海钓"}, {"sell", "💰", "出售"}, {"up", "🛒", "升级"}, {"train", "🏋️", "训练"}, {"misc", "🧩", "杂项"} })
        local pgFish = makePage("fish")
        buildEquipCard(pgFish, S); buildFishCard(pgFish, S); buildFastCard(pgFish, S)
        buildSeaPage(makePage("sea"), S)
        -- 自动农场（主世界专属）
        do
            local c; c, _, farmVal = card(pgFish, "🔁", "自动农场（钓鱼 ⇄ 锻炼）", 130, "Off")
            farmSw = toggle(c, TX, 11, S.farm.on, function(v) S.farm.on = v; State.mode = "fish"; State.trainUntil = nil; State.farmNeedFish = false; saveCfg(); refreshUI() end)
            farmCatchSl = slider(c, 42, "钓多少条鱼后去锻炼", 1, 100, S.farm.catches, function(v) return v .. " 条" end, function(v) S.farm.catches = v; saveCfg() end)
            farmTimeSl = slider(c, 82, "每次锻炼多久", 5, 120, S.farm.trainFor, function(v) return v .. " 秒" end, function(v) S.farm.trainFor = v; saveCfg() end)
        end
        buildSellCards(makePage("sell"), S)
        buildUpPage(makePage("up"), S)
        buildTrainPage(makePage("train"), S)
        local pgMisc = makePage("misc")
        buildIndexCard(pgMisc, S)
        buildHatchCard(pgMisc, S)
    end
end
-- ============================== 4. 核心逻辑 ==============================
local Fmt = nil
pcall(function() Fmt = require(RS.Shared.Format) end)
local function short(n)
    if Fmt and Fmt.short then
        local ok, s = pcall(Fmt.short, n)
        if ok then return s end
    end
    return tostring(n)
end

local CastM
local function castModule()
    if CastM == nil then
        local ok, m = pcall(require, LP.PlayerScripts.Client.Cast)
        if ok and type(m) == "table" then CastM = m end
    end
    return CastM
end

-- ---------- 世界 / 地图定位 ----------
local function worldNo() return LP:GetAttribute("World") == 2 and 2 or 1 end
local function inFrozen() return LP:GetAttribute("InFrozen") == true end
local function legendDx()
    if worldNo() == 2 then
        local ok, dx = pcall(function() return (Config.Legend and Config.Legend.DX) or 20000 end)
        if ok and type(dx) == "number" then return dx end
        return 20000
    end
    return 0
end
local function zonePos() return Vector3.new(-124 + legendDx(), 87.5, 40) end
local function inZone(pos)
    if not pos then return false end
    local dx = legendDx()
    return pos.X >= (Config.CastLineX + dx) and pos.X <= (Config.LedgeX - 0.3 + dx)
        and pos.Z >= Config.CastZ0 and pos.Z <= Config.CastZ1
        and pos.Y < Config.WaterY + Config.LaneDrop + 12
end
local function cash() return tonumber(LP:GetAttribute("Cash")) or 0 end

-- ---------- 重生后力量门槛（仅主世界；1 Qi 气能量 = 1e18） ----------
-- Prestige 后 Power 会被重置：低于门槛时停掉秒捕鱼/钓鱼/补图鉴，自动去单杠训练并点 2x 气泡，
-- 力量回到门槛（默认 2 Qi）就自动恢复。传奇之海有自己的 LegendPower 标尺，不受此门槛影响。
local function gateQiNeed() return math.max(1, math.min(tonumber(CFG.misc.gateQi) or 2, 1000)) end
local function gatePowerNow() return tonumber(LP:GetAttribute("Power")) or 0 end
local function gateLocked()
    if not CFG.misc.gate then return false end
    if LP:GetAttribute("World") == 2 or LP:GetAttribute("InFrozen") == true then return false end
    if (tonumber(LP:GetAttribute("Prestige")) or 0) < 1 then return false end
    return gatePowerNow() < gateQiNeed() * 1e18
end
local function gateMsg()
    return string.format("重生门槛 力量 %.2f/%.0f Qi · 训练中", gatePowerNow() / 1e18, gateQiNeed())
end

-- Real 执行器：同一恢复步里 FireServer / InvokeServer 之后访问 Instance 会报 lacking capability Plugin；
-- 让出一次即可恢复，所以所有 Net 调用都经此包装并 yield 一帧
fireSafe = function(...)
    pcall(Net.fire, ...)
    task.wait()
end
local function safeInvoke(...)
    local r = table.pack(pcall(Net.invoke, ...))
    task.wait()
    if not r[1] then return nil end
    return table.unpack(r, 2, r.n)
end

-- ---------- Cast 点按（u504 / u911 上值） ----------
local lastTap = 0
local tapFn, skipFn, tapUpIdx, skipUpIdx = nil, nil, nil, nil
local function resolveUpvals()
    local m = CastM
    if not (m and type(m.kit) == "table") then return end
    if tapFn == nil then
        local f = m.kit.tapped or m.kit.untap
        if type(f) == "function" then tapFn, tapUpIdx = f, 1 end
    end
    if skipFn == nil then
        local f = m.kit.skipped
        if type(f) == "function" then skipFn, skipUpIdx = f, 1 end
    end
end
local function setUp(f, idx, v)
    if type(setupvalue) == "function" then
        return (pcall(setupvalue, f, idx, v))
    elseif debug and debug.setupvalue then
        return (pcall(debug.setupvalue, f, idx, v))
    end
    return false
end
local function setTap(v)
    if tapFn == nil then resolveUpvals(); if tapFn == nil then return false end end
    local ok = setUp(tapFn, tapUpIdx, v and true or false)
    if ok and v then lastTap = os.clock() end
    return ok
end
local function setSkipped(v)
    if skipFn == nil then resolveUpvals() end
    if skipFn then setUp(skipFn, skipUpIdx, v and true or false) end
end
local function tap() return setTap(true) end

-- 力度条：Aim.Body.Marker.Position.Y.Offset = 9 + (1-a)*372；a=1 → 25 点 PERFECT
local function markerPower()
    local cg = LP.PlayerGui:FindFirstChild("CastGui")
    local aim = cg and cg:FindFirstChild("Aim")
    if not aim then return nil end
    local m = aim:FindFirstChild("Marker", true)
    if not m then return nil end
    local ok, off = pcall(function() return m.Position.Y.Offset end)
    if not ok or type(off) ~= "number" then return nil end
    return math.clamp(1 - (off - 9) / 372, 0, 1)
end

-- ---------- v3.1：撤销旧「快速钓鱼」的 phase 压缩钩子 ----------
-- v3.0 把 Cast 模块里的 phase(a1, 时长, pred) 时长压到 0.02s，实测破坏了状态机节拍：
-- 游戏反复弹「The line got tangled」并停在 aiming 自循环。这里只保留还原能力：
-- 挂载时把被换成 wrap 的上值槽恢复成原始 phase 函数，之后不再安装任何 phase 钩子。
local function castUps(f)
    local o, t = pcall(getupvalues, f)
    if o and type(t) == "table" then return t end
    return {}
end
uninstallPhaseHook = function()
    State.hook = "off"; State.phaseSites = 0
    local FAST = genv.__AFK_FAST
    if type(FAST) ~= "table" then return 0 end
    local orig, wrap, old = FAST.orig, FAST.wrap, FAST.old
    if type(orig) ~= "function" or type(wrap) ~= "function" then genv.__AFK_FAST = nil; return 0 end
    local m = castModule()
    if not m then return 0 end
    local seen, fixed = {}, 0
    local function walk(f, depth)
        if type(f) ~= "function" or seen[f] then return end
        seen[f] = true
        local u = castUps(f)
        for i, x in pairs(u) do
            if x == wrap or (type(old) == "table" and old[x]) then
                if setUp(f, i, orig) then fixed = fixed + 1 end
            elseif type(x) == "function" and depth < 8 then
                walk(x, depth + 1)
            elseif type(x) == "table" and depth < 4 then
                local n = 0
                for _, y in pairs(x) do
                    n = n + 1
                    if n > 220 then break end
                    if type(y) == "function" and not seen[y] then walk(y, depth + 2) end
                end
            end
        end
    end
    for _, v in pairs(m) do if type(v) == "function" then walk(v, 0) end end
    if type(m.kit) == "table" then
        for _, v in pairs(m.kit) do if type(v) == "function" then walk(v, 0) end end
    end
    genv.__AFK_FAST = nil
    return fixed
end

-- ---------- 秒捕鱼（直接远程链） ----------
-- 正常钓鱼: CastBegin → 等点击(力度25) → Cast → 收杆动画 → ClaimCatch → CastEnd，一轮十几秒。
-- 秒捕鱼发同样的远程但跳过一切动画与点击：
--   CastBegin → Cast(1, CastPower) → ClaimCatch(Id) → CastEnd
-- 实测约束：
--   1) ClaimCatch 会把角色送回岸边(钓区外)，每轮都要 goFish() 站回钓位；
--   2) 每次结算后服务端约 3 秒内 Cast 返回 nil → 短间隔轮询重试，直到 Cast 返回鱼。
local fastState = { holdSet = false, holdOrig = nil, lastTry = 0, fails = 0, count = 0 }

local function fastFishStop()
    local m = castModule()
    if fastState.holdSet then
        pcall(function() Net.fire("CastEnd") end)
        task.wait(0.05)   -- Real: 远程调用后同一恢复步里再 Instance.new 会报 lacking capability Plugin，先让出一帧
        if m and type(m.kit) == "table" and type(m.kit.finish) == "function" then
            pcall(function() m.kit.finish() end)      -- 复位游戏状态机，避免停下后它自己接一轮瞄准
        end
        if m then pcall(function() m.hold = fastState.holdOrig end) end
        fastState.holdSet = false
    end
end

local function fastFishStart(m)
    if fastState.holdSet then return end
    fastState.holdOrig = m.hold
    -- hold=true 让 Cast 模块心跳不再自己 spawn runCast，避免和秒捕鱼抢同一个 Cast 会话
    m.hold = function() return true end
    m.landAuto = false
    fastState.holdSet = true
end

local function fastFishTry(m)
    if SETS.ghost.ghost.on then return "stop" end
    local ch = LP.Character
    if not ch then return "retry" end
    -- 自动训练期间秒捕鱼/图鉴必须让位：下面 goFish() 会把角色从单杠拉回岸边，trainTick 又拉回单杠 → 来回瞬移死循环
    if CFG.train.auto and not CFG.farm.on then return "stop" end
    -- v3.1z 自动补图鉴改走海钓版（SIDX）：岸上秒捕鱼只服务 CFG.fast.on，补图鉴在海上另有链路
    if CFG.misc.index then return "stop" end
    local cp = tonumber(LP:GetAttribute("CastPower")) or 1
    local inz = false
    pcall(function() inz = inZone(ch:GetPivot().Position) end)
    if not inz then pcall(function() m.goFish() end); task.wait(0.20) end
    if not CFG.fast.on or inFrozen() or State.seaAtSea or State.teleporting or gateLocked()
        or (CFG.train.auto and not CFG.farm.on) then return "stop" end
    pcall(function() Net.fire("CastEnd") end)
    task.wait(0.10)
    pcall(function() m.goFish() end)
    task.wait(0.12)
    local okb, b1 = pcall(function() return Net.invoke("CastBegin") end)
    if not (okb and b1 == true) then return "retry" end
    local okc, rec = pcall(function() return Net.invoke("Cast", 1, cp) end)
    if not (okc and type(rec) == "table" and rec.Id) then return "retry" end
    local okk, k = pcall(function() return Net.invoke("ClaimCatch", rec.Id) end)
    pcall(function() Net.fire("CastEnd") end)
    if okk and k == true then
        fastState.count = fastState.count + 1
        State.instantCount = fastState.count
        State.instantLast = tostring(rec.Name or "?") .. " · " .. tostring(rec.Rarity or "") .. " · +" .. tostring(rec.Value or "?")
        State.lastMsg = "秒捕鱼 " .. State.instantLast
        fastState.fails = 0
        if type(onCatch) == "function" then pcall(onCatch, rec) end   -- 鱼护/背包去向（定义在 n4）
        return "ok"
    end
    return "retry"
end

local fastFishTask = false
fastFishLoop = function()
    if fastFishTask then return end
    fastFishTask = true
    task.spawn(function()
        while alive and genv.__AFK_GEN == myGen do
            local ok, err = xpcall(function()
                local m = castModule()
                local want = CFG.fast.on and not SETS.ghost.ghost.on and not CFG.misc.index and not inFrozen() and not State.seaAtSea and not State.teleporting and not gateLocked()
                    and not (CFG.train.auto and not CFG.farm.on)
                    and m and type(m.goFish) == "function" and type(m.kit) == "table"
                if want then
                    -- 残留训练状态会挡住 goFish（goFish 要求 Character.Training ~= true）：先停掉
                    local tch = LP.Character
                    if tch and tch:GetAttribute("Training") == true and os.clock() - (fastState.lastStop or 0) > 1 then
                        fastState.lastStop = os.clock()
                        pcall(function() Net.fire("StopTraining") end)
                        task.wait(0.12)
                    end
                    if not fastState.holdSet then
                        if m.busy and m.busy() == true then pcall(function() m.kit.finish() end); task.wait(0.15) end
                        fastFishStart(m)
                    end
                    local r = fastFishTry(m)
                    if r == "stop" then fastFishStop() end
                    task.wait(r == "ok" and 0.05 or 0.22)
                else
                    if fastState.holdSet then fastFishStop() end
                    task.wait(0.12)
                end
            end, debug.traceback)
            if not ok then State.err = tostring(err) end
        end
        fastFishTask = false
        if fastState.holdSet then fastFishStop() end
    end)
end

-- ---------- 自动出售 ----------
local autoSellApplied = nil
local function maskPrefix(m)
    if m == 0 then return 0 end
    local k = 0
    for i = 1, 10 do
        if bit(m, i) then k = i else break end
    end
    if k == 0 then return 0 end
    for i = 1, k do if not bit(m, i) then return 0 end end
    for i = k + 1, 10 do if bit(m, i) then return 0 end end
    return k
end
applyAutoSell = function()
    -- v3.7：不动游戏自带的持久 AutoSell（存档在服务端：设成稀有度后，脚本关掉/执行器停掉它还会继续卖宠）
    -- 这里只把游戏 AutoSell 清成 OFF；脚本里的「自动出售」只在挂载运行期间由 sellScan 自己卖
    if autoSellApplied ~= "" then
        autoSellApplied = ""
        fireSafe("SetSetting", "AutoSell", "")
    end
end

local sellFail = {}
local function sellScan(maxN)
    local S = Net.State
    if not (S and type(S.Beasts) == "table" and CFG.sell.mask ~= 0) then return 0 end
    local sold, now, tries = 0, os.clock(), 0
    for _, b in ipairs(S.Beasts) do
        if sold >= (maxN or CFG.sell.batch or 100) then break end
        if b.L ~= true and b.Id and not (sellFail[b.Id] and now - sellFail[b.Id] < 45) then
            local bd = Config.BeastById[b.K]
            local guarded = false
            if bd then
                if bd.Exclusive or bd.BestTimes or bd.Lane or bd.Legend then guarded = true end
                local tm = tostring(b.M or "")
                if not guarded and tm ~= "" then
                    for tok in string.gmatch(tm, "[^,]+") do
                        if tok == "Shiny" or tok == "Kaiju" or tok == "King" or tok == "Omnipotent" or tok == "Phantom" or tok == "Infinite" then guarded = true; break end
                    end
                end
            end
            if bd and not guarded then
                local eff = bd.Label
                if not eff then
                    local ladder = Config.RarityLadder and Config.RarityLadder[bd.Biome]
                    eff = (ladder and ladder[bd.Rarity]) or bd.Rarity
                end
                local rar = Config.RarityById[eff]
                if rar and bit(CFG.sell.mask, rar.Index) then
                    local ok, res = pcall(function() return Net.invoke("SellBeast", b.Id) end)
                    tries = tries + 1
                    if tries % 20 == 0 then task.wait() end
                    if ok and res then sold = sold + 1 else sellFail[b.Id] = now end
                end
            end
        end
    end
    return sold
end

oneClickSell = function()
    if inFrozen() then
        if frozenSellTrip then frozenSellTrip() end
        return
    end
    local ok, amount, count = safeInvoke("SellAll")
    if ok then State.lastMsg = "一键出售 +$" .. short(amount or 0) .. " ×" .. tostring(count or 0) else State.lastMsg = "一键出售失败" end
end

-- ---------- 最高幸运鱼饵 ----------
local function bestLuckBait()
    local owned = (Net.State and Net.State.Baits) or {}
    for _, id in ipairs(CFG.luck.priority or {}) do
        if (tonumber(owned[id]) or 0) > 0 and Config.BaitById[id] then return id end
    end
    local best, bestL = nil, -1
    for _, b in ipairs(Config.Baits) do
        if (tonumber(owned[b.Id]) or 0) > 0 and (b.Luck or 0) > bestL then
            best, bestL = b.Id, b.Luck or 0
        end
    end
    return best
end

-- ---------- 自动购买 ----------
local buyFail = {}
local function buyRod()
    local S = Net.State; if not S then return end
    local owned = S.OwnedRods or {}
    local list = {}
    for _, r in ipairs(Config.Rods) do list[#list + 1] = r end
    table.sort(list, function(a, b) return (a.Index or 0) < (b.Index or 0) end)
    local now, c = os.clock(), cash()
    for _, r in ipairs(list) do
        if not owned[r.Id] then
            local price = tonumber(r.Price) or 0
            if price > 0 then
                State.nextRod = tostring(r.Name) .. " · $" .. short(price)
                if price <= c and now - (buyFail[r.Id] or 0) > 30 then
                    local ok, res, msg = safeInvoke("Buy", "Rod", r.Id, nil)
                    if ok and res then
                        State.buyNote = "鱼竿 " .. tostring(r.Name)
                        buyFail[r.Id] = nil
                    else
                        buyFail[r.Id] = now
                        State.buyNote = "鱼竿失败:" .. tostring(msg or res)
                    end
                end
            end
        end
    end
end

local function buyBar()
    local tier = tonumber(LP:GetAttribute("BarTier")) or 0
    local nxt = Config.BarTiers[tier + 1]
    if nxt then
        local price = tonumber(nxt.Price) or math.huge
        if cash() >= price then
            safeInvoke("BuyTier", "Bar")
        end
    end
end

local function buyBait()
    local S = Net.State; if not S then return end
    local owned = S.Baits or {}
    local c = cash()
    local best, bestL = nil, -1
    for _, b in ipairs(Config.Baits) do
        local price = tonumber(b.Price) or 0
        if price > 0 and price <= c and not b.RobuxOnly and not b.OffSale then
            if (b.Luck or 0) > bestL then best, bestL = b, b.Luck or 0 end
        end
    end
    if best and (tonumber(owned[best.Id]) or 0) < (CFG.buy.baitKeep or 500) then
        local ok, res, msg = safeInvoke("Buy", "Bait", best.Id, nil)
        if ok and res then State.buyNote = "鱼饵 " .. tostring(best.Name); buyFail[best.Id] = nil
        else buyFail[best.Id] = os.clock(); State.buyNote = "鱼饵失败:" .. tostring(msg or res) end
    end
end

local function trailsOwned()
    local a = LP:GetAttribute("TrailsOwned")
    local set = {}
    if type(a) == "string" then for id in string.gmatch(a, "[^,]+") do set[id] = true end end
    return set
end
local function buyTrails()
    local owned = trailsOwned(); local c = cash(); local now = os.clock()
    for _, t in ipairs(Config.Trails or {}) do
        if t.Id and not owned[t.Id] and not t.Robux then
            local price = tonumber(t.Price) or 0
            if price > 0 and price <= c and now - (buyFail["trail:" .. t.Id] or 0) > 30 then
                local ok, res, msg = safeInvoke("Trails", "Buy", t.Id)
                if ok and res then
                    State.buyNote = "踪迹 " .. tostring(t.Name)
                    buyFail["trail:" .. t.Id] = nil
                else
                    buyFail["trail:" .. t.Id] = now
                    State.buyNote = "踪迹失败:" .. tostring(msg or res)
                end
            end
        end
    end
end

-- ---------- 自动购买围栏（主世界 BuyTier "Pen" / 传奇之海 Legends "Pen"） ----------
-- Pens.txt:1136 buyPen()：主世界 Net.invoke("BuyTier","Pen")；传奇之海 Remotes.Legends:InvokeServer("Pen")
-- 价格：主世界 Config.PenTiers[PenTier+1].Price；传奇 Config.Legend.Pen.Prices[LegendPenTier]（当前档买下一档）
local penFail = 0
local function buyPen(now)
    if inFrozen() then return end
    if worldNo() == 2 then
        local tier = tonumber(LP:GetAttribute("LegendPenTier")) or 1
        local prices = (Config.Legend and Config.Legend.Pen and Config.Legend.Pen.Prices) or {}
        local price = tonumber(prices[tier])
        local coins = tonumber(LP:GetAttribute("LegendCoins")) or 0
        if price and coins >= price and now - penFail > 6 then
            penFail = now
            local ok, res, msg = safeInvoke("Legends", "Pen")
            if ok and res then
                local ns = tostring(LP:GetAttribute("LegendPenSlots") or "?")
                State.buyNote = "传奇围栏升级 → " .. ns .. " 位"
                State.lastMsg = "传奇围栏升级 → " .. ns .. " 位"
            elseif type(res) == "string" or type(msg) == "string" then
                State.buyNote = "传奇围栏失败:" .. tostring(msg or res)
            end
        end
    else
        local tier = tonumber(LP:GetAttribute("PenTier")) or 1
        local nxt = Config.PenTiers and Config.PenTiers[tier + 1]
        if nxt then
            local price = tonumber(nxt.Price) or math.huge
            if cash() >= price and now - penFail > 6 then
                penFail = now
                local ok, res, msg = safeInvoke("BuyTier", "Pen")
                if ok and res then
                    State.buyNote = "围栏升级 → " .. tostring(nxt.Slots) .. " 位"
                    State.lastMsg = "围栏升级 → " .. tostring(nxt.Slots) .. " 位"
                elseif type(msg) == "string" then
                    State.buyNote = "围栏失败:" .. msg
                end
            end
        end
    end
end

-- ---------- 孵蛋（NestHatch） ----------
local hatchFail = {}
local function hatchTick(now)
    if not (CFG.hatch.on or (SETS.ghost.hatch and SETS.ghost.hatch.on)) then return end
    local S = Net.State
    if not (S and type(S.NestEggs) == "table") then return end
    local srv = workspace:GetServerTimeNow()
    local ready, total = 0, 0
    local pick = nil
    for _, e in ipairs(S.NestEggs) do
        if e.T then
            total = total + 1
            if e.N and e.N ~= 0 then
                local r = (e.I == true) or ((tonumber(e.R) or 0) <= srv)
                if r then
                    ready = ready + 1
                    if pick == nil and e.Id ~= nil and now - (hatchFail[e.Id] or 0) > 4 then pick = e end
                end
            end
        end
    end
    State.hatchReady, State.hatchTotal = ready, total
    if pick then
        local ok, res, msg = safeInvoke("NestHatch", pick.Id)
        if ok and type(res) == "table" then
            State.hatched = (State.hatched or 0) + 1
            State.lastMsg = "孵蛋 " .. tostring(res.Name or "?")
            hatchFail[pick.Id] = nil
        else
            hatchFail[pick.Id] = now
            if type(msg) == "string" then State.lastMsg = "孵蛋失败:" .. msg end
        end
    end
end

-- ---------- 双倍幸运气泡自动点 ----------
local bubbleMod, bubbleTbl = nil, nil
local function bubbleTable()
    if bubbleMod == nil then
        local ok, m = pcall(require, LP.PlayerScripts.Client.Bubbles)
        if ok and type(m) == "table" then bubbleMod = m end
    end
    if not bubbleMod then return nil end
    if bubbleTbl == nil then
        local ok, u = pcall(getupvalues, bubbleMod.xTaken)
        if ok and type(u) == "table" then
            for _, v in pairs(u) do if type(v) == "table" then bubbleTbl = v break end end
        end
    end
    return bubbleTbl
end
local lastBubblePop = 0
local function popBubbles(now)
    -- v3.1u：海钓页有自己的「海钓双倍气泡」开关，与秒捕鱼页的 bubble 任一开启即点
    if not (CFG.fast.bubble or (CFG.sea and CFG.sea.bubble and not inFrozen())) or now - lastBubblePop < 0.1 then return end
    local t = bubbleTable(); if not t then return end
    local Remotes = RS:FindFirstChild("Remotes")
    local ev = Remotes and Remotes:FindFirstChild("Bubbles")
    if not ev then return end
    for _, v in pairs(t) do
        if type(v) == "table" and not v.popping and not v.auto and v.id ~= nil then
            lastBubblePop = now
            v.popping = true
            v.sentAt = os.clock()
            pcall(function()
                if v.part then v.part.Transparency = 1 end
                if v.board then v.board.Enabled = false end
            end)
            pcall(function() ev:FireServer("Pop", v.id) end)
            State.bubbles = (State.bubbles or 0) + 1
            task.wait()
            return
        end
    end
end

-- ---------- v3.1u 海钓（骑宠出海 · world / legend 专属） ----------
-- 机制来源 client_all.txt：
--   * 骑乘：Net.invoke("Ride","sea",物种) 未骑时一步骑上并出海；岸上骑着 → ("Ride","sea",nil)；
--     ("Ride","shore",nil) 回岸；("Ride","off",nil) 下座；("Ride","mount",物种) 仅上座。
--   * 官方海上抛竿：Cast.rideFish()（要求 Cast 状态机 idle，含完整动画）。
--   * 秒海钓 remote 链：CastBegin("ride") → Cast(nil,nil) → ClaimCatch(rec.Id) → CastEnd。
--   * TOO FAR（Ride 模块同款）：CastDistanceFor(Power/LegendPower,1,PowerBarMax) < 坐骑.PrimaryPart.X + FishAhead - Config.LedgeX。
--   * 坐骑加成 = Config.Pets.Bonus[物种].Luck/Cash；持有 = Net.State.NestRides[物种] > 0；闪光 = Net.State.NestShinies[物种] > 0。
local seaT = { lastCast = 0, lastFast = 0, lastAuto = 0, lastFar = 0, lastAfkFix = 0, lastStuckFix = 0, lastCatch = 0,
    shoreWaitUntil = 0, castAt = 0, fail = 0, fastFail = 0, cycleCount = 0, stickyId = nil, farTries = 0, afkSeen = 0, castKind = "-" }

local function seaNow()
    local ch = LP.Character
    if not ch then return nil, false, nil end
    local okr, r = pcall(function() return ch:GetAttribute("Riding") end)
    local oks, s = pcall(function() return ch:GetAttribute("RideSea") end)
    if not okr or r == false then r = nil end
    if not oks then s = false end
    return ch, s == true, r
end

local function seaFarCalc(ch)
    local power = nil
    pcall(function()
        local a = (worldNo() == 2) and "LegendPower" or "Power"
        power = tonumber(LP:GetAttribute(a))
    end)
    if power == nil then power = tonumber(Config.StartPower) or 1 end
    local dist = 0
    if type(Config.CastDistanceFor) == "function" then
        local ok, d = pcall(Config.CastDistanceFor, power, 1, Config.PowerBarMax)
        if ok and type(d) == "number" then dist = d end
    end
    local ledge = tonumber(Config.LedgeX) or -117.2
    local ahead = (Config.Ride and tonumber(Config.Ride.FishAhead)) or 18
    local x = nil
    if ch then
        local rm = ch:FindFirstChild("Ride")
        local pp = rm and rm.PrimaryPart
        if pp then x = pp.Position.X end
        if x == nil then
            local hrp = ch:FindFirstChild("HumanoidRootPart")
            if hrp then x = hrp.Position.X end
        end
    end
    if x == nil then return false, 0, 0, 0 end
    local need = x + ahead - ledge
    return dist < need, dist - need, dist, need
end

local function seaRides()
    local out = {}
    local st = Net and Net.State
    local nr = st and st.NestRides
    if type(nr) ~= "table" then return out end
    local byId = (Config and Config.NestRideById) or {}
    local bonus = (Config and Config.Pets and Config.Pets.Bonus) or {}
    local sh = (st.NestShinies and type(st.NestShinies) == "table") and st.NestShinies or {}
    for sp, cnt in pairs(nr) do
        local n = tonumber(cnt) or 0
        if n > 0 and byId[sp] then
            local b = bonus[sp] or {}
            out[#out + 1] = { id = sp, n = n, luck = tonumber(b.Luck) or 0, cash = tonumber(b.Cash) or 0,
                mut = tonumber(b.Mutation) or 0, shiny = (tonumber(sh[sp]) or 0) > 0 }
        end
    end
    table.sort(out, function(a, b)
        if a.luck ~= b.luck then return a.luck > b.luck end
        if a.cash ~= b.cash then return a.cash > b.cash end
        if a.shiny ~= b.shiny then return a.shiny end
        if a.mut ~= b.mut then return a.mut > b.mut end
        return a.id < b.id
    end)
    return out
end

local function seaPickForOut()
    local list = seaRides()
    if #list == 0 then return nil end
    if CFG.sea.pick then return list[1] end
    if seaT.stickyId then
        for _, r in ipairs(list) do if r.id == seaT.stickyId then return r end end
    end
    return list[1]
end

local function seaRide(action, arg)
    local r1, r2 = safeInvoke("Ride", action, arg)
    if r1 == true then return true end
    if type(r2) == "string" then return false, r2 end
    return false, (r1 == nil) and "invoke error" or tostring(r1)
end

local function seaAbortCast()
    local m = castModule()
    if not (m and type(m.busy) == "function" and m.busy() == true) then return end
    pcall(function() Net.fire("CastEnd") end)
    task.wait(0.06)   -- Real: Net 调用后同一步访问 Instance 会 lacking capability Plugin
    if type(m.kit) == "table" and type(m.kit.finish) == "function" then pcall(function() m.kit.finish() end) end
    task.wait(0.05)
end

local function seaSetMsg(s)
    State.seaMsg = s
    State.lastMsg = s
end

local function seaApproachWater()
    -- 服务端要求「Ride up to the water first!」：按官方 AfkRejoin.resume 的落点，先站到岸边（CastLineX-10, 岸道中线）
    local ch = LP.Character
    if not ch then return false end
    local spot = nil
    local ok = pcall(function()
        local base = ch:GetPivot().Position
        local x = (tonumber(Config.CastLineX) or -129.2) - 10
        local z0 = tonumber(Config.CastZ0) or -6.8
        local z1 = tonumber(Config.CastZ1) or 85.5
        spot = Vector3.new(x, base.Y, (z0 + z1) / 2)
    end)
    if not ok or not spot then return false end
    local p = ch:GetPivot().Position
    if math.abs(p.X - spot.X) > 4 or math.abs(p.Z - spot.Z) > 6 then
        pcall(function() ch:PivotTo(CFrame.new(spot)) end)
        task.wait(0.25)
    end
    return true
end

local function seaGoOut()
    local ch, atSea, riding = seaNow()
    if atSea then return true end
    if not ch then return false, "无角色" end
    if inFrozen() then return false, "冰冻深渊不支持海钓" end
    seaAbortCast()
    local want = seaPickForOut()
    if riding and CFG.sea.pick and CFG.sea.autoOff and want and tostring(riding) ~= tostring(want.id) then
        seaRide("off", nil)
        task.wait(0.22)
        riding = nil
    end
    if riding then
        seaApproachWater()
        local ok, err = seaRide("sea", nil)
        if ok then
            task.wait(0.40)
            local _, s2 = seaNow()
            if s2 then seaT.stickyId = tostring(riding); seaSetMsg("出海（" .. tostring(riding) .. "）"); return true end
        end
        seaRide("off", nil)
        task.wait(0.20)
        want = seaPickForOut()
        if not want then return false, tostring(err or "没有可骑乘宠物") end
    end
    if not want then return false, "没有可骑乘宠物" end
    seaApproachWater()
    local ok, err = seaRide("sea", want.id)
    if ok then
        task.wait(0.40)
        local _, s2 = seaNow()
        if s2 then seaT.stickyId = want.id; seaSetMsg("出海（" .. tostring(want.id) .. "）"); return true end
    end
    -- 兜底：分两步 mount → sea
    local okm, errm = seaRide("mount", want.id)
    if okm then
        task.wait(0.22)
        seaApproachWater()
        local oks, errs = seaRide("sea", nil)
        if oks then
            task.wait(0.40)
            local _, s2 = seaNow()
            if s2 then seaT.stickyId = want.id; seaSetMsg("出海（两步 " .. tostring(want.id) .. "）"); return true end
        end
        err = err or errs
    else
        err = err or errm
    end
    return false, tostring(err or "出海失败")
end

local function seaGoShore(alsoOff)
    local ch, atSea, riding = seaNow()
    if not ch then return false, "无角色" end
    seaAbortCast()
    local ok, err = true, nil
    if atSea then
        ok, err = seaRide("shore", nil)
        if ok then task.wait(0.40) end
    end
    local _, _, r2 = seaNow()
    if alsoOff and r2 then
        seaRide("off", nil)
        task.wait(0.22)
    end
    if ok then
        seaT.lastCast = 0; seaT.lastFast = 0; seaT.castAt = 0
        seaSetMsg(alsoOff and "已回岸并下座" or "已回岸")
        return true
    end
    seaSetMsg("回岸失败: " .. tostring(err))
    return false, err
end

local function seaOff()
    local ch, atSea, riding = seaNow()
    if not ch or not riding then return false, "未骑乘" end
    seaAbortCast()
    if atSea then seaRide("shore", nil); task.wait(0.35) end
    local ok, err = seaRide("off", nil)
    task.wait(0.22)
    seaSetMsg(ok and "已下座" or ("下座失败: " .. tostring(err)))
    return ok, err
end

local function seaSwapBest()
    local list = seaRides()
    if #list == 0 then seaSetMsg("没有可骑乘宠物"); return false end
    local best = list[1]
    seaT.stickyId = best.id
    local _, atSea, riding = seaNow()
    if atSea or riding then
        seaGoShore(true)
        task.wait(0.25)
    end
    if CFG.sea.on or CFG.sea.fast or CFG.sea.auto or CFG.sea.cycle then
        local ok, err = seaGoOut()
        if not ok then seaSetMsg("换坐骑失败: " .. tostring(err)) end
        return ok
    end
    local ok, err = seaRide("mount", best.id)
    task.wait(0.25)
    seaSetMsg(ok and ("已上座 " .. tostring(best.id)) or ("上座失败: " .. tostring(err)))
    return ok
end

local seaGmod = nil
local function gameUI()
    if seaGmod == nil then
        local ok, m = pcall(require, LP.PlayerScripts.Client.UI)
        if ok and type(m) == "table" then seaGmod = m end
    end
    return seaGmod
end

local function seaCastOfficial()
    local m = castModule()
    if not m then return false, "Cast 模块未加载" end
    if type(m.rideFish) ~= "function" then return false, "无 rideFish" end
    if type(m.busy) == "function" and m.busy() == true then return false, nil end
    if type(m.aiming) == "function" and m.aiming() == true then return false, nil end
    local ok, res = pcall(m.rideFish)
    if ok and res == true then
        local ch, atSea = seaNow()
        if atSea then return true end
        return false, "not_sea"
    end
    return false, ok and "Cast 状态机忙" or tostring(res)
end

local function seaFastTry(now)
    local m = castModule()
    if m and type(m.busy) == "function" and m.busy() == true then return "busy" end
    local okb, b1, bmsg = pcall(function() return Net.invoke("CastBegin", "ride") end)
    if not (okb and b1 == true) then
        return "retry", (okb and type(bmsg) == "string") and bmsg or nil
    end
    task.wait(0.06)
    local okc, rec = pcall(function() return Net.invoke("Cast", nil, nil) end)
    if not (okc and type(rec) == "table" and rec.Id ~= nil) then
        pcall(function() Net.fire("CastEnd") end)
        return "retry"
    end
    local okk, k = pcall(function() return Net.invoke("ClaimCatch", rec.Id) end)
    pcall(function() Net.fire("CastEnd") end)
    if okk and k == true then
        State.seaFastCount = (State.seaFastCount or 0) + 1
        State.seaLast = tostring(rec.Name or "?") .. " · " .. tostring(rec.Rarity or "-") .. " · +" .. tostring(rec.Value or "?")
        seaT.lastCatch = now
        return "ok"
    end
    return "retry"
end

local function seaTick(now)
    local ch, atSea, riding = seaNow()
    State.seaAtSea = atSea and true or false
    State.seaRiding = riding and tostring(riding) or "-"
    local far, margin, dist = false, 0, 0
    if ch and atSea then far, margin, dist = seaFarCalc(ch) end
    State.seaFar = far and true or false
    State.seaMargin = margin
    State.seaDist = dist
    if inFrozen() then State.seaState = "冰冻深渊"; return end
    if not ch then State.seaState = "无角色"; return end

    local m = castModule()
    local busy = (m and type(m.busy) == "function" and m.busy() == true) and true or false
    local wantSea = (CFG.sea.on or CFG.sea.fast or CFG.sea.cycle) and not State.teleporting and not gateLocked()
    local autoOut = wantSea and (CFG.sea.auto or CFG.sea.cycle)

    -- 1) AFK 恢复：Idled 保活后写 State.idleAt；或游戏自己的 AfkRejoin 标记 UI.afkBack
    if CFG.sea.afkResume and State.idleAt and State.idleAt ~= seaT.afkSeen and now - State.idleAt < 8 then
        seaT.afkSeen = State.idleAt
        if atSea or wantSea then
            if busy and now - (seaT.castAt or 0) > 8 then seaAbortCast(); busy = false end
            seaT.lastCast = 0; seaT.lastFast = 0; seaT.lastAuto = 0
            State.seaAfkResumes = (State.seaAfkResumes or 0) + 1
            seaSetMsg("AFK 保活后恢复海钓")
        end
    end
    local gui = gameUI()
    if CFG.sea.afkResume and gui and gui.afkBack == true and now - (seaT.lastAfkFix or 0) > 12 then
        seaT.lastAfkFix = now
        local stuckAfk = busy and ((m and type(m.aiming) == "function" and m.aiming() == true) or now - (seaT.castAt or 0) > 10)
        if stuckAfk then seaAbortCast(); busy = false end
        seaT.lastCast = 0; seaT.lastFast = 0; seaT.lastAuto = 0
        State.seaAfkResumes = (State.seaAfkResumes or 0) + 1
        if atSea then seaSetMsg("AfkRejoin 标记 → 重置抛竿") end
    end

    -- v3.1z 自动补图鉴（海钓版）接管海上抛竿/传送：海钓页自带抛竿、回岸循环与 Cast 自愈全部让位
    if CFG.misc.index then
        State.seaState = atSea and (far and "TOO FAR" or "海上") or (riding and "岸上(骑乘)" or "陆地")
        return
    end

    -- 2) Cast 卡死自愈（仅针对本脚本发起的海钓抛竿；castAt=0 表示不是我们的轮次，绝不能抢杀官方 play 的 u503）
    local seaWant = (CFG.sea.on or CFG.sea.fast) and not State.teleporting and not gateLocked()
    if busy and seaWant and (seaT.castAt or 0) > 0 and now - (seaT.lastStuckFix or 0) > 2 then
        local aiming = m and type(m.aiming) == "function" and m.aiming() == true
        local limit = aiming and 3.0 or 32.0   -- 官方 ride 流程 Cast→动画→ClaimCatch 约 18s，阈值必须高于它
        if now - (seaT.castAt or 0) > limit then
            seaT.lastStuckFix = now
            seaAbortCast()
            busy = false
            seaT.lastCast = 0; seaT.lastFast = 0; seaT.castAt = 0
            State.seaStuckFixes = (State.seaStuckFixes or 0) + 1
            seaSetMsg("Cast 卡住 → 已复位，重新抛竿")
        end
    end

    -- 3) 全自动循环：钓满 N 条 → 回岸下座等 3.5 秒（自动出售/买饵照跑）→ 再出海
    if CFG.sea.cycle and atSea and not busy then
        local needN = math.max(1, tonumber(CFG.sea.cycleN) or 10)
        if (seaT.cycleCount or 0) >= needN then
            if seaGoShore(true) then
                seaT.cycleCount = 0
                seaT.shoreWaitUntil = os.clock() + 3.5
                State.seaShoreTrips = (State.seaShoreTrips or 0) + 1
                seaSetMsg("海钓满 " .. tostring(needN) .. " 条 → 回岸补贴/出售")
                atSea, riding = false, nil
            end
        end
    end

    -- 4) 不在海上
    if not atSea then
        if riding and CFG.sea.autoOff then
            local aboutToGo = autoOut and now >= (seaT.shoreWaitUntil or 0)
            if not aboutToGo and not State.teleporting then
                seaRide("off", nil)
                task.wait(0.15)
                riding = nil
            end
        end
        if autoOut and now >= (seaT.shoreWaitUntil or 0) then
            if now - (seaT.lastAuto or 0) > 2.0 then
                seaT.lastAuto = now
                local ok, err = seaGoOut()
                if ok then
                    atSea = true
                    seaT.lastCast = 0; seaT.lastFast = 0; seaT.castAt = 0; seaT.fail = 0; seaT.farTries = 0
                    seaT.lastAuto = 0
                    local ch2, s2, r2 = seaNow()
                    if not s2 then atSea = false else riding = r2; far = seaFarCalc(ch2) end
                else
                    seaSetMsg("出海失败: " .. tostring(err))
                end
            end
        end
        if not atSea then
            local _, _, r3 = seaNow()
            State.seaState = r3 and "岸上(骑乘)" or "陆地"
            State.seaAtSea = false
            return
        end
    end

    -- 5) 海上：TOO FAR 处理（回岸再出海回到近岸位）
    if far then
        State.seaState = "TOO FAR"
        if CFG.sea.returnFar and not busy and now - (seaT.lastFar or 0) > 2.5 then
            seaT.lastFar = now
            if (seaT.farTries or 0) >= 3 then
                seaSetMsg("TOO FAR 连续 3 次：抛竿距离不足，需升级/换坐骑")
            else
                seaT.farTries = (seaT.farTries or 0) + 1
                seaGoShore(false)
                task.wait(0.25)
                local okO, errO = seaGoOut()
                if okO then
                    seaT.lastCast = 0; seaT.lastFast = 0; seaT.castAt = 0
                    State.seaFarFixes = (State.seaFarFixes or 0) + 1
                    seaSetMsg("TOO FAR → 回岸重出")
                    local ch3, s3 = seaNow()
                    if s3 then atSea = true; far = seaFarCalc(ch3) end
                else
                    seaSetMsg("TOO FAR 重出失败: " .. tostring(errO))
                end
            end
        end
        if far then return end
    end
    seaT.farTries = 0
    seaT.shoreWaitUntil = 0
    State.seaState = "海上"

    -- 6) 抛竿：秒海钓优先（remote 直连），否则官方 Cast.rideFish
    if CFG.sea.fast then
        local gap = math.max(0.15, tonumber(CFG.sea.fastGap) or 0.5)
        if not busy and now - (seaT.lastFast or 0) >= gap then
            seaT.lastFast = now
            seaT.castAt = now
            seaT.castKind = "秒海钓"
            local r, emsg = seaFastTry(now)
            if r == "ok" then
                seaT.fastFail = 0
            elseif r == "retry" then
                seaT.fastFail = (seaT.fastFail or 0) + 1
                State.seaFastFails = (State.seaFastFails or 0) + 1
                if emsg then seaSetMsg("秒海钓: " .. tostring(emsg)) end
                if seaT.fastFail >= 5 then
                    seaT.fastFail = 0
                    seaAbortCast()
                    seaT.castAt = 0
                end
            else
                seaT.castAt = 0
            end
        end
    elseif CFG.sea.on then
        local gap = math.max(0.4, tonumber(CFG.sea.gap) or 1.5)
        if not busy and now - (seaT.lastCast or 0) >= gap then
            local ok, emsg = seaCastOfficial()
            if ok then
                seaT.lastCast = now
                seaT.castAt = now
                seaT.castKind = "官方抛竿"
                State.seaCasts = (State.seaCasts or 0) + 1
            elseif emsg then
                seaT.lastCast = now - gap + 0.5
                seaSetMsg("抛竿: " .. tostring(emsg))
            else
                seaT.lastCast = now
                seaT.castAt = 0
            end
        end
    else
        seaT.castAt = 0
    end
end

-- ---------- 冰冻深渊：撒网 / 钻机 ----------
local frozenCache = { t = 0, s = nil }
local lastNet, lastDrill, lastHire = 0, 0, 0
local function findHoleWater(holeId)
    if holeId == nil then return nil end
    local targetName = "Hole" .. tostring(holeId)
    for _, d in ipairs(workspace:GetDescendants()) do
        if d.Name == targetName and d:IsA("Model") then
            local w = d:FindFirstChild("Water", true)
            if w and w:IsA("BasePart") then return w end
        end
    end
    return nil
end
local function frozenState()
    local a, b = safeInvoke("Frozen", "State")
    if type(a) == "table" then return a end
    if type(b) == "table" then return b end
    return nil
end
local lastPlace = 0
local function findPlacePrompt()
    for _, d in ipairs(workspace:GetDescendants()) do
        if d:IsA("ProximityPrompt") and d:GetAttribute("FrozenAction") == "Place" then return d end
    end
    return nil
end
local function placeRelicsTick(now, st)
    if not CFG.frozen.placeRelics then return end
    if type(st.Relics) ~= "table" then return end
    local placed = type(st.Placed) == "table" and st.Placed or {}
    local n = 0
    for id, v in pairs(st.Relics) do
        if v and not placed[id] then n = n + 1 end
    end
    State.relicsPending = n
    if n <= 0 or now - lastPlace < 3 then return end
    lastPlace = now
    local ch = LP.Character
    -- 先直接 Invoke；服务端要求靠近时再传送到 Relic Chamber 的 Place prompt 触发
    local r1, r2 = safeInvoke("Frozen", "Place")
    local res = type(r1) == "table" and r1 or (type(r2) == "table" and r2 or nil)
    if res and res.Ok then State.lastMsg = "遗物已放入密室"; return end
    local pr = findPlacePrompt()
    if pr then
        local part = pr.Parent
        while part and not part:IsA("BasePart") do part = part.Parent end
        if part and ch then
            pcall(function() ch:PivotTo(CFrame.new(part.Position + Vector3.new(0, 3, 0))) end)
            task.wait(0.25)
        end
        if type(fireproximityprompt) == "function" then
            pcall(fireproximityprompt, pr)
        else
            pcall(function() pr:InputHoldBegin(); task.wait(0.1); pr:InputHoldEnd() end)
        end
        task.wait(0.5)
        r1, r2 = safeInvoke("Frozen", "Place")
        res = type(r1) == "table" and r1 or (type(r2) == "table" and r2 or nil)
        if res and res.Ok then State.lastMsg = "遗物已放入密室" end
    end
end
-- ---------- 冰冻深渊：扩大井范围 / 传送到出售圈卖鱼再回井 ----------
local netReachOrig = nil
applyNetRange = function()
    local F = Config and Config.Frozen
    if type(F) ~= "table" then State.netRange = "nofg"; return end
    if netReachOrig == nil then netReachOrig = tonumber(F.Reach) or 11 end
    local want = (inFrozen() and CFG.frozen and CFG.frozen.wideRange) and 100000 or netReachOrig
    if tonumber(F.Reach) ~= want then pcall(function() F.Reach = want end) end
    State.netRange = (tonumber(F.Reach) == want) and (want > 1000 and "wide" or "orig") or "err"
end

local function bagCountFrozen(st)
    local n = 0
    for k, v in pairs((st and st.Bag) or {}) do
        if type(v) == "number" and k ~= "Value" then n = n + v end
    end
    return n
end

local function frozenSellPart()
    local fc = workspace:FindFirstChild("FrozenCavern")
    local marks = fc and fc:FindFirstChild("Marks")
    local s = marks and marks:FindFirstChild("Sell")
    if s and s:IsA("BasePart") then return s end
    for _, d in ipairs(workspace:GetDescendants()) do
        if d:IsA("BasePart") and d.Name == "Sell" and d.Position.X < -2000 then return d end
    end
    return nil
end

frozenSellTrip = function()
    if State.frozenBusy or not inFrozen() then return end
    State.frozenBusy = true
    local ok, err = pcall(function()
        local ch = LP.Character
        local sell = frozenSellPart()
        local st = frozenState()
        local holeId = (type(st) == "table" and st.Hole) or 1
        local w = findHoleWater(holeId)
        if not ch then State.lastMsg = "出售:无角色"; return end
        if not sell then State.lastMsg = "出售:没找到出售圈"; return end
        local returnPivot = ch:GetPivot()
        pcall(function() ch:PivotTo(CFrame.new(sell.Position + Vector3.new(0, 4, 0))) end)
        task.wait(0.55)
        local r, coins, cnt
        for i = 1, 4 do
            local a, b = safeInvoke("Frozen", "Sell")
            r = type(a) == "table" and a or (type(b) == "table" and b or nil)
            if type(r) == "table" then
                coins, cnt = tonumber(r.Coins), tonumber(r.Count)
                if r.Ok or (coins and coins > 0) then break end
                if r.Why and tostring(r.Why):lower():find("empty") then break end
            end
            task.wait(0.35)
        end
        if type(r) == "table" and (r.Ok or (coins and coins > 0)) then
            State.lastMsg = "出售 +" .. tostring(coins or 0) .. " 币 · " .. tostring(cnt or 0) .. " 条"
        elseif type(r) == "table" and r.Why then
            State.lastMsg = "出售:" .. tostring(r.Why)
        else
            State.lastMsg = "出售:无响应"
        end
        task.wait(0.25)
        -- v3.5：卖完回卖鱼前的位置（外洞或遗物密室岸边）；没有记录才回冰洞
        if returnPivot then pcall(function() ch:PivotTo(returnPivot) end)
        elseif w then pcall(function() ch:PivotTo(CFrame.new(w.Position + Vector3.new(0, 2.5, 0))) end) end
        task.wait(0.25)
        frozenCache.t = 0
    end)
    if not ok then State.lastMsg = "出售出错:" .. tostring(err) end
    State.frozenBusy = false
end

-- 远处撒网：服务端会校验与冰洞的距离 → 在 Net.invoke("Frozen","Net") 外层做「回洞→发请求→回原位」
local netTripInstalled = false
installNetInvokeTrip = function()
    if netTripInstalled then return end
    -- v3.1y 防套娃：重复挂载时先还原到第一次保存的原始 Net.invoke，再只包一层（旧版没存 base 的现场先用 cmd_unwrap_net 拆）
    local base = genv.__AFK_NET_TRIP_BASE
    if type(base) == "function" and Net.invoke ~= base then Net.invoke = base end
    local origInvoke = Net.invoke
    if type(origInvoke) ~= "function" then return end
    if genv.__AFK_NET_TRIP_BASE == nil then genv.__AFK_NET_TRIP_BASE = origInvoke end
    local ok = pcall(function()
        Net.invoke = function(a1, a2, ...)
            if a1 == "Frozen" and a2 == "Net" and inFrozen() and CFG.frozen and CFG.frozen.wideRange and State.sanctPhase ~= "sanct" then
                local ch = LP.Character
                local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
                local st = frozenCache.s
                if not (type(st) == "table" and st.Hole) then
                    st = frozenState()
                    if type(st) == "table" then frozenCache.s = st end
                end
                local w = (type(st) == "table" and st.Hole) and findHoleWater(st.Hole) or nil
                if ch and hrp and w and Vector3.new(hrp.Position.X - w.Position.X, 0, hrp.Position.Z - w.Position.Z).Magnitude > 6 then
                    local saved = ch:GetPivot()
                    State.netTrips = (State.netTrips or 0) + 1
                    pcall(function() ch:PivotTo(CFrame.new(w.Position + Vector3.new(0, 2.5, 0))) end)
                    task.wait(0.55)
                    local r1, r2, okC, lastErr
                    for attempt = 1, 3 do
                        local res = table.pack(pcall(origInvoke, a1, a2, ...))
                        if not res[1] then
                            okC, r1, r2, lastErr = false, nil, nil, tostring(res[2]); break
                        end
                        okC, r1, r2 = true, res[2], res[3]
                        if type(r1) == "table" and r1.Ok then break end
                        if type(r1) == "table" and type(r1.Why) == "string" and r1.Why:find("Stand") and attempt < 3 then
                            pcall(function() ch:PivotTo(CFrame.new(w.Position + Vector3.new(0, 2.5, 0))) end)
                            task.wait(0.35)
                        else
                            break
                        end
                    end
                    State.netTripRes = okC and (type(r1) == "table" and (r1.Ok and "ok" or tostring(r1.Why)) or tostring(r1)) or tostring(lastErr)
                    task.wait(0.12)
                    pcall(function() ch:PivotTo(saved) end)
                    -- 捕获结算动画会把角色拉回冰洞：稍后若发现还在洞口就再传回原位
                    task.delay(0.75, function()
                        local c2 = LP.Character
                        if c2 and alive and inFrozen() then
                            local p2 = c2:GetPivot().Position
                            local farFromSaved = Vector3.new(p2.X - saved.Position.X, 0, p2.Z - saved.Position.Z).Magnitude > 8
                            local nearHole = Vector3.new(p2.X - w.Position.X, 0, p2.Z - w.Position.Z).Magnitude < 9
                            if farFromSaved and nearHole then pcall(function() c2:PivotTo(saved) end) end
                        end
                    end)
                    if okC then return r1, r2 end
                    return nil
                end
            end
            -- v3.1u：海钓成功计数（官方 play 与秒海钓都经 Net.invoke("ClaimCatch", Id)）
            if a1 == "ClaimCatch" and State.seaAtSea then
                if genv.__AFK_CLAIM_BUSY then return origInvoke(a1, a2, ...) end   -- 嵌套包装里只让最外层计一次
                genv.__AFK_CLAIM_BUSY = true
                local r = table.pack(pcall(origInvoke, a1, a2, ...))
                genv.__AFK_CLAIM_BUSY = nil
                if not r[1] then error(r[2], 0) end
                task.wait()
                if r[2] == true then   -- ClaimCatch 第一返回值=成功（第二返回值随去向变化: "sold"/"store"/...）
                    State.seaCatches = (State.seaCatches or 0) + 1
                    seaT.cycleCount = (seaT.cycleCount or 0) + 1
                    seaT.lastCatch = os.clock()
                    State.lastMsg = "海钓成功 #" .. tostring(State.seaCatches)
                end
                return table.unpack(r, 2, r.n)
            end
            return origInvoke(a1, a2, ...)
        end
        genv.__AFK_NET_ORIG = origInvoke
    end)
    netTripInstalled = ok
end

local lastSellTrip = 0
local function frozenTick(now)
    if not inFrozen() then return end
    applyNetRange()
    if now - frozenCache.t > 2 and not State.frozenBusy then
        frozenCache.t = now
        local st = frozenState()
        if type(st) == "table" then frozenCache.s = st end
    end
    local st = frozenCache.s
    if type(st) ~= "table" then return end
    State.drill = tonumber(st.Drill) or State.drill
    State.coins = tonumber(st.Coins) or State.coins
    State.bagCount = bagCountFrozen(st)
    placeRelicsTick(now, st)
    local ch = LP.Character
    if not ch then return end
    if State.frozenBusy then return end
    -- 自动出售：鱼袋 >= 每次出售数量(batch) → 传送出售圈卖光 → 回冰洞
    if CFG.sell.on and now - lastSellTrip >= math.max(1, tonumber(CFG.sell.interval) or 4)
        and (State.bagCount or 0) >= (tonumber(CFG.sell.batch) or 100) then
        lastSellTrip = now
        task.spawn(frozenSellTrip)
        return
    end
    local netGap = math.clamp(tonumber(CFG.frozen.netGap) or 3.3, 3.2, 10)
    -- v3.5 遗物密室：返回 true = 本轮撒网由 SANCT 接管（赶路 / 密室撒网 / 拉龙）
    local sanctTake = SANCT.tick(now, st, netGap, lastNet)
    if sanctTake then
        -- 密室/轮换阶段：跳过外洞撒网
    elseif (CFG.frozen.net or (tonumber(CFG.frozen.sanctMode) or 0) > 0) and st.Hole and now - lastNet >= netGap then
        local w = findHoleWater(st.Hole)
        if w then
            if not CFG.frozen.wideRange then
                local hrp = ch:FindFirstChild("HumanoidRootPart")
                if hrp then
                    local p = w.Position
                    if Vector3.new(hrp.Position.X - p.X, 0, hrp.Position.Z - p.Z).Magnitude > 4 then
                        pcall(function() ch:PivotTo(CFrame.new(p.X, p.Y + 2.5, p.Z)) end)
                    end
                end
            end
            lastNet = now
            State.netSends = (State.netSends or 0) + 1
            local okN, resN = pcall(function() return Net.invoke("Frozen", "Net", tonumber(st.Drill) or 1) end)
            task.wait()
            if okN then
                local whyN = type(resN) == "table" and type(resN.Why) == "string" and resN.Why:lower() or ""
                if type(resN) == "table" and resN.Ok == false and (whyN:find("stand") or whyN:find("far")) then
                    -- 传送刚落点服务端位置还没同步：1.0 秒后重试，别白等一整轮 netGap
                    lastNet = now - netGap + 1.0
                    State.lastMsg = "撒网:" .. tostring(resN.Why)
                else
                    State.lastMsg = "撒网"
                    SANCT.afterHoleNet(resN)
                end
            end
            frozenCache.t = 0
        end
    end
    if CFG.frozen.drill then
        local cur = tonumber(st.Drill) or 1
        local target = math.clamp(tonumber(CFG.frozen.drillTarget) or 2, 1, drillMax)
        if cur < target and now - lastDrill > 1.5 then
            local nxt = (Config.Frozen and Config.Frozen.Drills or {})[cur + 1]
            local price = (nxt and tonumber(nxt.Price)) or math.huge
            if (tonumber(st.Coins) or 0) >= price then
                lastDrill = now
                local okD, r = pcall(function() return Net.invoke("Frozen", "Drill") end)
                task.wait()
                if okD and type(r) == "table" and r.Ok then State.lastMsg = "钻机 Lv." .. tostring(r.Drill or (cur + 1)) end
                frozenCache.t = 0
            end
        end
    end
    -- 自动雇佣渔夫：State.Fisher.Hired=false 且冰霜币够 → Frozen Hire（一次性，雇好后不再发）
    local fish = type(st.Fisher) == "table" and st.Fisher or nil
    State.fisherHired = fish ~= nil and fish.Hired == true
    if CFG.frozen.hire and not State.fisherHired and now - lastHire > 2 then
        local price = tonumber(Config.Frozen and Config.Frozen.Fisher and Config.Frozen.Fisher.Price) or 10000
        if (tonumber(st.Coins) or 0) >= price then
            lastHire = now
            local a, b = safeInvoke("Frozen", "Hire")
            local r = type(a) == "table" and a or (type(b) == "table" and b or nil)
            if r and r.Ok then State.lastMsg = "已雇佣渔夫"
            elseif r and r.Why then State.lastMsg = "渔夫:" .. tostring(r.Why) end
            frozenCache.t = 0
        end
    end
end

-- ===== v3.5 遗物密室（Sanctuary）自动撒网 / 外洞轮换 / 自动拉暴风雪龙 =====
-- 全局表（避免占用主 chunk 的 200 个 local 槽位）；引用定义在它之前的外层 local：findHoleWater / frozenCache
SANCT = {}
SANCT.at = 0
SANCT.tr = nil
SANCT.arriveAt = 0

SANCT.log = function(line)
    pcall(appendfile, "frozen_suite.log", os.date("%m-%d %H:%M:%S ") .. tostring(line) .. "\n")
end

SANCT.pool = function()
    local fc = workspace:FindFirstChild("FrozenCavern")
    local san = fc and fc:FindFirstChild("Sanctuary")
    return san and san:FindFirstChild("Pool", true)
end

SANCT.spot = function(pool)
    -- 站到水池南岸（朝 1 号冰洞那侧）的岸沿：离池心约 19.8 格，落在服务端 SanctuaryReach=25 内
    local base = nil
    local hw = findHoleWater(1)
    if hw then base = hw.Position end
    if not base then base = pool.Position + Vector3.new(0, 0, -90) end
    local dir = Vector3.new(base.X - pool.Position.X, 0, base.Z - pool.Position.Z)
    if dir.Magnitude < 1 then dir = Vector3.new(0, 0, -1) end
    dir = dir.Unit * 19.8
    return Vector3.new(pool.Position.X + dir.X, pool.Position.Y + 3.65, pool.Position.Z + dir.Z)
end

SANCT.d2 = function(a, b)
    return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
end

SANCT.raw = function()
    -- 绕开 wideRange 的「回洞代发」包装，直接在当前位置发 Frozen 远程
    local genv = (getgenv and getgenv()) or _G
    local rawFn = genv.__AFK_NET_TRIP_BASE or genv.__AFK_NET_ORIG
    if type(rawFn) == "function" then return rawFn end
    return Net.invoke
end

SANCT.travel = function(now, target, tol, ch, hum, root)
    -- 传送 = 短跳爆发：18 格/跳、间隔 0.12s，整段约 0.5 秒到位。
    -- 实测单次 89 格大跳会在 0.6 秒内被服务端弹回原位；拆成 18 格短跳的服务端不弹（p15b/p16）。
    local p = root.Position
    local d = SANCT.d2(p, target)
    if d <= tol then return true end
    local tr = SANCT.tr
    if not tr then tr = { at = 0, n = 0 }; SANCT.tr = tr end
    if now - (tr.at or 0) >= 0.35 then
        tr.at = now
        tr.n = (tr.n or 0) + 1
        local hops = 0
        local p0 = root.Position
        local cur = p0
        for _ = 1, 8 do
            local dir = Vector3.new(target.X - cur.X, 0, target.Z - cur.Z)
            local rem = dir.Magnitude
            if rem <= math.min(tol, 2.5) then break end
            local step = math.min(18, rem)
            local np = Vector3.new(cur.X + dir.Unit.X * step, cur.Y, cur.Z + dir.Unit.Z * step)
            pcall(function() ch:PivotTo(CFrame.lookAt(np, np + dir.Unit)) end)
            cur = np   -- 不用回读 root.Position：同帧内读到的还是旧坐标
            hops = hops + 1
            if rem - step > 0.5 then task.wait(0.12) end
        end
        pcall(function() hum:MoveTo(Vector3.new(target.X, p0.Y, target.Z)) end)   -- 清掉残留的 MoveTo，免得人物自己接着走
        task.wait()   -- 让最后一跳落地后再回读坐标
        State.sanctTrips = (State.sanctTrips or 0) + 1
        SANCT.log(string.format("[sanct] blink -> %.1f,%.1f,%.1f (burst %d hops, d=%.1f)", target.X, target.Y, target.Z, hops, d))
    end
    return SANCT.d2(root.Position, target) <= tol
end

SANCT.busy = function()
    return SANCT.tr ~= nil
end

SANCT.afterHoleNet = function(res)
    local G = SETS.frozen.frozen
    local m = tonumber(G.sanctMode) or 0
    if m <= 0 then return end
    if type(res) == "table" and res.Ok == false then return end
    State.sanctHoleNets = (State.sanctHoleNets or 0) + 1
    if State.sanctPhase == "hole" and m == 1 then
        State.sanctPhaseN = (State.sanctPhaseN or 0) + 1
        local every = math.clamp(math.floor(tonumber(G.sanctEvery) or 5), 1, 20)
        if State.sanctPhaseN >= every then
            State.sanctPhase = "sanct"; State.sanctPhaseN = 0
            State.lastMsg = "轮换：去遗物密室"
            SANCT.at = 0
            SANCT.tr = nil
            SANCT.arriveAt = 0
            SANCT.log(string.format("[sanct] phase hole->sanct (every=%d)", every))
        end
    end
end

SANCT.tick = function(now, st, netGap, holeLastNet)
    local G = SETS.frozen.frozen
    local mode = math.clamp(math.floor(tonumber(G.sanctMode) or 0), 0, 2)
    if mode == 0 then
        if State.sanctPhase ~= "hole" or (State.sanctPhaseN or 0) ~= 0 then State.sanctPhase = "hole"; State.sanctPhaseN = 0 end
        State.leviAt = 0
        SANCT.tr = nil
        SANCT.arriveAt = 0
        return false
    end
    local opened = (type(st) == "table" and st.Open == true)
    State.sanctPoolOpen = opened and true or false
    if not opened then
        State.sanctMsg = "遗物密室未开启"
        State.sanctPhase = "hole"; State.sanctPhaseN = 0
        return false
    end
    local pool = SANCT.pool()
    if not pool then State.sanctMsg = "没找到水池"; return false end
    local ch = LP.Character
    local hum = ch and ch:FindFirstChildOfClass("Humanoid")
    local root = ch and ch:FindFirstChild("HumanoidRootPart")
    if not (ch and hum and root) then return false end
    if mode == 2 then State.sanctPhase = "sanct" end
    if State.sanctPhase ~= "sanct" then
        -- 轮换·外洞阶段：刚切回时人还在密室岸边 → 直接传送回自己的冰洞；落点后等 0.9 秒让服务端同步位置再撒网
        if mode == 1 and st.Hole then
            local w = findHoleWater(st.Hole)
            if w then
                if SANCT.d2(root.Position, w.Position) > 4.6 then
                    if SANCT.travel(now, w.Position, 4.0, ch, hum, root) then
                        SANCT.tr = nil
                        SANCT.arriveAt = now
                    else
                        State.sanctMsg = "轮换：传送回外洞"
                        return true
                    end
                elseif SANCT.tr then
                    SANCT.tr = nil
                    SANCT.arriveAt = now
                end
                if (SANCT.arriveAt or 0) > 0 and now - SANCT.arriveAt < 1.2 then
                    State.sanctMsg = "轮换：回外洞"
                    return true
                end
                SANCT.arriveAt = 0
            end
        end
        return false
    end
    -- ===== 遗物密室阶段 =====
    -- 1) 暴风雪龙上钩：等 3.3 秒（服务端 MinSeconds=3~5）后反复 Levi,true 拉起
    if (State.leviAt or 0) > 0 then
        if now - State.leviAt >= 3.3 and now - (State.leviTryAt or 0) >= 0.55 then
            State.leviTryAt = now
            local rawFn = SANCT.raw()
            local okL, rL = pcall(function() return rawFn("Frozen", "Levi", true) end)
            if okL and type(rL) == "table" and rL.Ok and rL.Leviathan then
                State.leviCaught = (State.leviCaught or 0) + 1
                State.leviAt = 0
                State.lastMsg = "密室：捕获暴风雪龙!"
                State.sanctMsg = ""
                SANCT.log(string.format("[sanct] Leviathan caught total=%d", State.leviCaught or 0))
            elseif okL and type(rL) == "table" then
                State.sanctMsg = "拉龙:" .. tostring(rL.Why or "retry")
                local w = tostring(rL.Why or ""):lower()
                if w:find("not") or w:find("no ") or w:find("nothing") or w:find("gone") or w:find("lost") then
                    State.leviAt = 0
                end
            else
                State.sanctMsg = "拉龙err:" .. tostring(rL)
            end
        end
        return true
    end
    local pp = root.Position
    local d2 = SANCT.d2(pp, pool.Position)
    if d2 > 23.8 then
        local spot = SANCT.spot(pool)
        if SANCT.travel(now, spot, 2.0, ch, hum, root) then
            SANCT.tr = nil
        else
            State.sanctMsg = "传送去遗物密室"
        end
        -- 传送后等服务端同步位置 1.1 秒再撒网（太快会被判 Stand at your ice hole 并被弹回冰洞）
        SANCT.at = now - netGap + 2.0
        return true
    end
    SANCT.tr = nil
    if now - (SANCT.at or 0) >= netGap then
        SANCT.at = now
        local rawFn = SANCT.raw()
        local drill = tonumber(st.Drill) or 1
        local ok1, res = pcall(function() return rawFn("Frozen", "Net", drill) end)
        if ok1 and type(res) == "table" and res.Ok then
            State.sanctNets = (State.sanctNets or 0) + 1
            State.sanctPhaseN = (State.sanctPhaseN or 0) + 1
            State.lastMsg = "密室撒网"
            State.sanctMsg = ""
            if type(res.Leviathan) == "table" and res.Leviathan.Hook then
                State.leviAt = os.clock()
                State.leviTryAt = 0
                State.lastMsg = "暴风雪龙咬钩!"
                SANCT.log(string.format("[sanct] Leviathan hooked beast=%s", tostring(res.Leviathan.Beast or "?")))
            end
            if mode == 1 and State.sanctPhaseN >= math.clamp(math.floor(tonumber(G.sanctEvery) or 5), 1, 20) then
                State.sanctPhase = "hole"; State.sanctPhaseN = 0
                State.lastMsg = "轮换：回外洞"
                SANCT.tr = nil
                SANCT.log("[sanct] phase sanct->hole")
            end
            frozenCache.t = 0
        elseif ok1 and type(res) == "table" and res.Why then
            State.sanctMsg = "密室:" .. tostring(res.Why)
            local w = tostring(res.Why):lower()
            if w:find("stand") or w:find("far") then
                SANCT.tr = nil
                SANCT.at = now - netGap + 1.2   -- 刚落岸时服务端位置还没更新：1.2 秒后重试，别白等一整轮
            end
        else
            State.sanctMsg = "密室无响应"
            SANCT.at = now - netGap + 1.0
        end
    end
    return true
end

-- ---------- 跳过铺网动画：把 Frozen 内部的 doNet 换成瞬时 Invoke ----------
local function installFrozenHook()
    if type(getupvalues) ~= "function" or type(setupvalue) ~= "function" then return end
    local ok = pcall(function()
        local m = require(LP.PlayerScripts.Client.Frozen)
        if type(m) ~= "table" or type(m.init) ~= "function" then return end
        if genv.__AFK_FROZEN and genv.__AFK_FROZEN.wrap then
            genv.__AFK_FROZEN.holder = genv.__AFK_FROZEN.holder
            return
        end
        local function ups(f) local o, t = pcall(getupvalues, f); if o and type(t) == "table" then return t end return {} end
        local function score(f)
            local n, hasNet = 0, false
            for _, v in pairs(ups(f)) do n = n + 1; if v == Net then hasNet = true end end
            return n, hasNet
        end
        local store = genv.__AFK_FROZEN or {}
        genv.__AFK_FROZEN = store
        for _, f in pairs(ups(m.init)) do
            if type(f) == "function" and not store.holder then
                local n, hasNet = score(f)
                if hasNet and n >= 30 and n <= 40 then
                    for j, v in pairs(ups(f)) do
                        if type(v) == "function" and v ~= f then
                            local n2, hasNet2 = score(v)
                            if hasNet2 and n2 >= 35 then
                                if not store.wrap then
                                    local orig = v
                                    store.orig = orig
                                    store.wrap = function(...)
                                        if CFG.frozen.fastNet and inFrozen() then
                                            local st = frozenState()
                                            local drill = type(st) == "table" and tonumber(st.Drill) or 1
                                            pcall(function() Net.invoke("Frozen", "Net", drill or 1) end)
                                            return
                                        end
                                        return orig(...)
                                    end
                                end
                                store.holder, store.slot = f, j
                                local done = pcall(setupvalue, f, j, store.wrap)
                                store.ok = done
                            end
                        end
                    end
                end
            end
        end
    end)
    State.netHook = ok and (genv.__AFK_FROZEN and genv.__AFK_FROZEN.holder and genv.__AFK_FROZEN.ok) and "on" or "off"
end

-- ---------- 杂项：自动补图鉴 + 自动重生 ----------
local uiMod
local function getUI()
    if uiMod == nil then
        local ok, m = pcall(require, LP.PlayerScripts.Client.UI)
        if ok and type(m) == "table" then uiMod = m end
    end
    return uiMod
end
local idx = { target = nil, power = nil, powerBase = nil, t = 0, lastGot = nil, lastPrestige = 0, info = nil, catAt = 0, lastCaught = nil, tried = {} }
local function currentBiomes()
    if inFrozen() then return nil end
    if worldNo() == 2 then return Config.Legend and Config.Legend.Biomes or nil end
    return Config.Biomes
end
local function biomeKey(b) return tostring(b.Id or b.Area or "?") end
local function beastKey(bs) return bs.Id or bs.Name or bs.Model end
local function indexStats()
    local biomes = currentBiomes(); if not biomes then return nil end
    local idxset = (Net.State and Net.State.Index) or {}
    local list, total, got, missing = {}, 0, 0, 0
    for _, b in ipairs(biomes) do
        local miss = {}
        for _, bs in ipairs(b.Beasts or {}) do
            local id = beastKey(bs)
            if id then
                total = total + 1
                if idxset[id] then got = got + 1 else miss[#miss + 1] = id; missing = missing + 1 end
            end
        end
        list[#list + 1] = { id = biomeKey(b), b = b, miss = miss, n = #miss }
    end
    return { list = list, total = total, got = got, missing = missing }
end
local function curPowerAttr()
    local w = worldNo() == 2 and "LegendPower" or "Power"
    return tonumber(LP:GetAttribute(w)) or tonumber(Config.StartPower) or 0
end
local function powerForBiome(want)
    local UI = getUI()
    if not (UI and UI.biomeAtDistance and Config.CastDistanceFor) then return nil end
    local Power = curPowerAttr()
    local pmin = tonumber(Config.MinCastPower) or 0.1
    local lo, hi = nil, nil
    for i = 0, 400 do
        local p = pmin + (1 - pmin) * i / 400
        local okd, d = pcall(Config.CastDistanceFor, Power, p, 0)
        if okd and type(d) == "number" then
            local okb, biome = pcall(UI.biomeAtDistance, d)
            if okb and biome and tostring(biome.Id) == tostring(want) then
                if not lo then lo = p end
                hi = p
            end
        end
    end
    if lo then return (lo + hi) / 2 end
    return nil
end
local function setCastPower(p)
    local UI = getUI(); local done = false
    if UI and UI.aimCastPower then done = pcall(UI.aimCastPower, p) end
    if not done then fireSafe("SetSetting", "CastPower", p) end
end
-- v3.1v 钓区传送：和出售多选一个原理——选多个钓区 + 每区抛竿次数，抛满就自动把落点切到下一个钓区
local zoneSt = { target = nil, power = nil, base = nil, pos = 0, lastSet = 0, switches = 0 }
local function zoneSelectedList()
    local out = {}
    local mask = tonumber(CFG.zone.mask) or 0
    for i, b in ipairs(zoneBiomes()) do
        if bit(mask, i) then
            out[#out + 1] = { idx = i, id = tostring(b.Id or b.Name or ("B" .. i)), b = b }
        end
    end
    return out
end
local function zoneNameOf(b)
    local id = tostring(b.Id or b.Name or "?")
    local cn = ZONE_CN[id] or ZONE_CN[tostring(b.Name or "")] or ""
    return tostring(b.Name or id) .. (cn ~= "" and ("·" .. cn) or "")
end
local function zoneApplyTarget(pick)
    if not pick then return false end
    local p = powerForBiome(pick.id)
    if not p then State.zoneMsg = "抛不到 " .. zoneNameOf(pick.b) .. "（力量不足）"; return false end
    setCastPower(p)
    zoneSt.target, zoneSt.power, zoneSt.pos = pick.id, p, pick.idx
    zoneSt.base = tonumber(LP:GetAttribute("Caught")) or 0
    zoneSt.lastSet = os.clock()
    State.zoneTarget = zoneNameOf(pick.b)
    State.zonePower = p
    State.zoneDone = 0
    State.zoneMsg = "目标 " .. State.zoneTarget
    return true
end
local function zoneTick(now)
    if CFG.misc.index and CFG.zone.on then
        zoneSt.target, zoneSt.power = nil, nil
        State.zoneTarget = "-"
        State.zoneDone = 0
        State.zoneMsg = "自动补图鉴运行中（岸钓传送暂停）"
        return
    end
    if not CFG.zone.on or inFrozen() then
        zoneSt.target, zoneSt.power = nil, nil
        State.zoneTarget = "-"
        State.zoneDone = 0
        State.zoneMsg = (CFG.zone.on and inFrozen()) and "冰冻深渊不适用" or ""
        return
    end
    do
        local _, atSeaNow = seaNow()
        if atSeaNow then   -- v3.1y 海钓中暂停岸钓切区（避免把海钓的 ClaimCatch 算进岸钓抛竿数、CastPower 也被乱改）
            zoneSt.target, zoneSt.power = nil, nil
            State.zoneTarget = "-"
            State.zoneDone = 0
            State.zoneMsg = "海钓中（岸钓传送暂停）"
            return
        end
    end
    local list = zoneSelectedList()
    State.zoneSelected = #list
    local need = math.max(1, tonumber(CFG.zone.casts) or 10)
    State.zoneNeed = need
    if #list == 0 then
        zoneSt.target, zoneSt.power = nil, nil
        State.zoneTarget = "-"
        State.zoneMsg = "未选择钓区（点「展开列表」勾选）"
        return
    end
    local cur, curPos
    for i, it in ipairs(list) do if it.id == zoneSt.target then cur, curPos = it, i end end
    if not cur then
        local picked = nil
        for _, it in ipairs(list) do if it.idx > (zoneSt.pos or 0) and powerForBiome(it.id) then picked = it; break end end
        if not picked then
            for _, it in ipairs(list) do if powerForBiome(it.id) then picked = it; break end end
        end
        if not picked then
            State.zoneTarget = "-"
            State.zoneMsg = "所选钓区都抛不到（力量不足）"
            return
        end
        zoneApplyTarget(picked)
        cur = picked
    end
    local caughtNow = tonumber(LP:GetAttribute("Caught")) or 0
    if zoneSt.base == nil or caughtNow < zoneSt.base then zoneSt.base = caughtNow end
    local done = caughtNow - zoneSt.base
    State.zoneDone = done
    -- 每 0.5s 校正一次 CastPower，别被其它模块或设置改回去
    if now - (zoneSt.lastSet or 0) > 0.5 then
        zoneSt.lastSet = now
        local cp = tonumber(LP:GetAttribute("CastPower")) or -1
        if zoneSt.power and math.abs(cp - zoneSt.power) > 0.01 then setCastPower(zoneSt.power) end
    end
    if done >= need then
        local nxt = nil
        local fromIdx = zoneSt.pos or 0
        for _, it in ipairs(list) do
            if it.id ~= zoneSt.target and it.idx > fromIdx and powerForBiome(it.id) then nxt = it; break end
        end
        if not nxt then
            for _, it in ipairs(list) do
                if it.id ~= zoneSt.target and powerForBiome(it.id) then nxt = it; break end
            end
        end
        if nxt then
            local prevName = zoneNameOf(cur.b)
            local prevDone = done
            zoneApplyTarget(nxt)
            zoneSt.switches = (zoneSt.switches or 0) + 1
            State.zoneSwitches = zoneSt.switches
            State.zoneMsg = string.format("传送 → %s（%s 已钓 %d 杆）", State.zoneTarget, prevName, prevDone)
        else
            zoneSt.base = caughtNow
            State.zoneDone = 0
            State.zoneMsg = "已满 " .. done .. " 杆（只有一个可达钓区）"
        end
    end
end
local function zoneApplyFirst()
    zoneSt.pos = 0
    zoneSt.target, zoneSt.power = nil, nil
    zoneTick(os.clock())
end

-- ---------- v3.1y 海钓 · 海域传送（骑坐骑时把角色传送到所选海域） ----------
-- 实测（cmd_seaarea1/5）：RideSea=true 时把角色 PivotTo 到海域 X 带，之后海钓结算的 Biome 就是这条带：
--   X=27 Pond→Loch Ness / 325 Jungle→Crocodile / 530 Reef→Great White Shark / 996 Frozen→Yeti
--   X=2203 Prehistoric→Pterodactyl / 3424 Abyss→Megalodon（海钓用的是坐骑所在 X 带，不消耗 CastPower；CastPower 只用于岸钓）
-- 海域带坐标：主世界 = Map.Areas[Area].WaterX0..WaterX1（绝对 X）；传奇之海 = Config.Legend.Biomes[i].X0..X1（DX=20000 后绝对 X）
-- 所有状态/函数挂在全局表 SZONE 上（主 chunk 局部变量接近 Lua 200 上限）
function SZONE.key()
    return (LP:GetAttribute("World") == 2 and "legend" or "world") .. ":" .. tostring(LP:GetAttribute("InFrozen") == true and "f" or "n")
end
function SZONE.bands(now)
    now = now or os.clock()
    local key = SZONE.key()
    local cache = SZONE.cache
    if cache.key == key and now - cache.at < 4 and #cache.bands > 0 then return cache.bands end
    local out = {}
    local biomes = zoneBiomes()
    local isLegend = LP:GetAttribute("World") == 2
    local areas = nil
    if not isLegend then
        local ok, Map = pcall(function() return workspace:FindFirstChild("Map") end)
        areas = ok and Map and Map:FindFirstChild("Areas") or nil
    end
    for i, b in ipairs(biomes) do
        local x0, x1 = nil, nil
        if isLegend then
            x0, x1 = tonumber(b.X0), tonumber(b.X1)
        else
            local ar = areas and areas:FindFirstChild(tostring(b.Area or b.Id or ""))
            if ar then x0, x1 = tonumber(ar:GetAttribute("WaterX0")), tonumber(ar:GetAttribute("WaterX1")) end
        end
        if x0 and x1 and x1 > x0 then
            out[#out + 1] = { idx = i, id = tostring(b.Id or b.Name or ("B" .. i)), b = b, x0 = x0, x1 = x1, cx = (x0 + x1) / 2 }
        end
    end
    if #out > 0 then cache.key, cache.at, cache.bands = key, now, out end
    return (#out > 0) and out or cache.bands
end
function SZONE.selected(now)
    local out = {}
    local mask = tonumber(CFG.sea.zoneMask) or 0
    for _, it in ipairs(SZONE.bands(now)) do
        if bit(mask, it.idx) then out[#out + 1] = it end
    end
    return out
end
function SZONE.applyTo(it, now)
    if not it then return false end
    local ch = LP.Character
    local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
    if not (ch and hrp) then return false end
    local p = ch:GetPivot().Position
    local dx = it.cx - p.X
    if math.abs(dx) > 0.5 then pcall(function() ch:PivotTo(ch:GetPivot() + Vector3.new(dx, 0, 0)) end) end
    local st = SZONE.st
    st.target, st.pos = it.id, it.idx
    st.base = tonumber(LP:GetAttribute("Caught")) or 0   -- 用 Caught 属性计数（每条海钓结算 +1，不受 Net 包装层数影响）
    st.lastJump = now or os.clock()
    State.seaZoneTarget = zoneNameOf(it.b)
    State.seaZoneX = it.cx
    State.seaZoneDone = 0
    return true
end
function SZONE.tick(now)
    local st = SZONE.st
    if CFG.misc.index then
        st.target = nil
        State.seaZoneTarget = "-"
        State.seaZoneDone = 0
        State.seaZoneMsg = "自动补图鉴运行中（海域传送让位）"
        return
    end
    if not CFG.sea.zoneOn or inFrozen() then
        st.target = nil
        State.seaZoneTarget = "-"
        State.seaZoneDone = 0
        State.seaZoneMsg = (CFG.sea.zoneOn and inFrozen()) and "冰冻深渊不适用" or ""
        return
    end
    local list = SZONE.selected(now)
    State.seaZoneSelected = #list
    local need = math.max(1, tonumber(CFG.sea.zoneCasts) or 10)
    State.seaZoneNeed = need
    if #list == 0 then
        st.target = nil
        State.seaZoneTarget = "-"
        State.seaZoneMsg = "未选择海域（点「展开列表」勾选）"
        return
    end
    local ch, atSea, riding = seaNow()
    if not (atSea and riding) then
        st.target = nil
        State.seaZoneTarget = "-"
        State.seaZoneMsg = "未出海（骑坐骑出海后自动传送）"
        return
    end
    local m = castModule()
    local busy = (m and type(m.busy) == "function" and m.busy() == true) and true or false
    local cur
    for _, it in ipairs(list) do if it.id == st.target then cur = it end end
    if not cur then
        if busy or now - (st.lastJump or 0) < 0.8 then return end
        local picked
        for _, it in ipairs(list) do if it.idx > (st.pos or 0) then picked = it; break end end
        if not picked then picked = list[1] end
        if SZONE.applyTo(picked, now) then
            State.seaZoneMsg = "传送到 " .. tostring(State.seaZoneTarget)
        end
        return
    end
    -- 人不在当前海域带里（回岸重出/被拉走）→ 拉回带中心（0.8s 节流）
    local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
    if hrp and not busy and now - (st.lastFix or 0) > 0.8 then
        local x = hrp.Position.X
        if x < cur.x0 + 6 or x > cur.x1 - 6 then
            st.lastFix = now
            local dx = cur.cx - x
            pcall(function() ch:PivotTo(ch:GetPivot() + Vector3.new(dx, 0, 0)) end)
            st.lastJump = now
            return
        end
    end
    local caughtNow = tonumber(LP:GetAttribute("Caught")) or 0
    local done = caughtNow - (st.base or 0)
    if done < 0 then st.base = caughtNow; done = 0 end
    State.seaZoneDone = done
    if done >= need then
        if busy then return end   -- 等这一竿结算/动画结束再传送
        local nxt
        for _, it in ipairs(list) do
            if it.id ~= st.target and it.idx > (st.pos or 0) then nxt = it; break end
        end
        if not nxt then
            for _, it in ipairs(list) do
                if it.id ~= st.target then nxt = it; break end
            end
        end
        if nxt then
            local prevName = State.seaZoneTarget or "-"
            local prevDone = done
            SZONE.applyTo(nxt, now)
            st.switches = (st.switches or 0) + 1
            State.seaZoneSwitches = st.switches
            State.seaZoneMsg = string.format("传送 → %s（%s 已钓 %d 杆）", tostring(State.seaZoneTarget), prevName, prevDone)
        else
            st.base = caughtNow
            State.seaZoneDone = 0
            State.seaZoneMsg = "已满 " .. done .. " 杆（只选了一个海域）"
        end
    end
end
function SZONE.applyFirst()
    local st = SZONE.st
    st.pos = 0
    st.target = nil
    st.lastJump = 0
    SZONE.tick(os.clock())
end

local function prestigeTick(now)
    if not CFG.misc.rebirth then idx.rebirthHold = false; return end
    local hold = idx.rebirthHold == true
    local gap = hold and 1.2 or 6
    if now - idx.lastPrestige < gap then return end
    idx.lastPrestige = now
    local function readInfo()
        local ok, r1, info = pcall(function() return Net.invoke("Prestige", "info") end)
        if not ok then return nil end
        if type(r1) == "table" then info = r1 end
        if type(info) ~= "table" then return nil end
        return info
    end
    local info = readInfo()
    if not info then return end
    idx.info = info
    State.prestige = tostring(info.Got or 0) .. "/" .. tostring(info.Need or 0)
    State.prestigePct = tonumber(info.Percent) or 0
    if not info.Ready then
        idx.rebirthHold = false
        return
    end
    -- v3.1z2 达标即重生：info.Busy 是字符串（fishing / out at sea），不能写成 not info.Busy 一次性判断；
    -- 必须先暂停海钓、回岸下座、等 Busy 清掉，再发 Prestige go（海上/钓鱼中服务端会拒绝）
    idx.rebirthHold = true
    local _, atSeaP, ridingP = seaNow()
    if atSeaP or ridingP or info.Busy then
        State.idxSeaMsg = "图鉴达标 → 回岸重生中"
        State.idxMsg = "图鉴达标 → 回岸重生中（暂停海钓）"
        if atSeaP or ridingP then
            pcall(seaGoShore, true)
            task.wait(0.35)
        end
        local m = castModule()
        if m and type(m.busy) == "function" and m.busy() == true then pcall(seaAbortCast); task.wait(0.15) end
        -- 训练也会挡住重生（"You can't prestige while you're training."）：先离开单杠再 StopTraining
        local cq = LP.Character
        if (cq and cq:GetAttribute("Training") == true) or tostring(info.Busy) == "training" then
            State.idxMsg = "图鉴达标 → 停止训练中…"
            pcall(function() Net.fire("StopTraining") end)
            task.wait(0.12)
            if cq then pcall(function() cq:PivotTo(CFrame.new(zonePos())) end) end
            task.wait(0.22)
            pcall(function() Net.fire("StopTraining") end)
            task.wait(0.15)
        end
        task.wait(0.25)
        local info2 = readInfo()
        if info2 then
            info = info2
            idx.info = info
            State.prestige = tostring(info.Got or 0) .. "/" .. tostring(info.Need or 0)
            State.prestigePct = tonumber(info.Percent) or 0
        end
        local _, atSeaQ, ridingQ = seaNow()
        if info.Busy or atSeaQ or ridingQ then
            local why = tostring(info.Busy or (atSeaQ and "out at sea" or "riding"))
            local cqq = LP.Character
            if cqq and cqq:GetAttribute("Training") == true then why = "training" end
            State.lastMsg = "重生等待：" .. why
            State.idxMsg = "图鉴达标 → 重生等待（" .. why .. "）"
            idx.lastPrestige = now - gap + 1.0   -- 约 1 秒后重试（hold 保持，不继续钓鱼）
            return
        end
    end
    local picks = {}
    local keep = math.min(tonumber(info.KeepBest) or 10, #(info.Choices or {}))
    for i = 1, keep do local c = info.Choices[i]; if c and c.Id then picks[#picks + 1] = c.Id end end
    local okG, g1, g2 = pcall(function() return Net.invoke("Prestige", "go", picks) end)
    task.wait(0.4)
    if okG and g1 then
        local lvl = type(g2) == "table" and g2.Level or "?"
        State.lastMsg = "已重生 P" .. tostring(lvl)
        idx.rebirthHold = false
        idx.target, idx.power, idx.lastGot, idx.powerBase = nil, nil, nil, nil
        idx.tried = {}; State.idxPower = nil
        SIDX.target, SIDX.pos, SIDX.base = nil, 0, 0   -- 重生后力量/图鉴重置：海域补图鉴从鱼塘重选
        SIDX.switches, SIDX.farWraps = 0, 0
        SIDX.lastCaught, SIDX.lastGot = nil, nil
        State.idxSeaTarget, State.idxSeaDone = "-", 0
        idx.lastPrestige = now
    elseif type(g1) == "string" then
        State.lastMsg = "重生失败:" .. g1:sub(1, 40)
        State.idxMsg = "重生失败:" .. g1:sub(1, 30)
        idx.lastPrestige = now - gap + 1.5   -- 仍保持 hold：不钓鱼，1.5 秒后重试
    else
        idx.lastPrestige = now - gap + 2.0
    end
end
local function indexTick(now)
    -- v3.1z：补图鉴改成「海钓快速钓鱼 + 海域自动传送」——逻辑在 SIDX（全局表，0 个新增主 chunk local）
    -- v3.6 跨世界：切到传奇之海后 activeKey 变 legend 套、CFG.misc.index 读 legend 套；开启时已镜像同步，
    -- 这里再兜底（传奇之海内只要主世界套开着就算开），避免切世界瞬间或 cfg 不同步导致 SIDX 停摆
    local idxOn = CFG.misc.index == true or (worldNo() == 2 and SETS.world and SETS.world.misc and SETS.world.misc.index == true)
    if not idxOn then
        idx.target, idx.power = nil, nil
        State.idxPower = nil
        State.idxSeaOn = false
        State.idxSeaTarget = "-"
        State.idxSeaDone = 0
        State.idxSeaMsg = ""
        State.idxMsg = ""
        idx.rebirthHold = false
        return
    end
    if CFG.misc.rebirth and not inFrozen() and not gateLocked() and not (CFG.train.auto and not CFG.farm.on) then prestigeTick(now) end
    SIDX.tick(now)
end

-- ---------- v3.1z 自动补图鉴（海钓版） · v3.6 跨世界轮换 ----------
-- 用户需求（v3.6 更新）：
--   * 主世界钓到下一片海域「太远了」(TOO FAR / 底部 FISH 按钮变灰)：不要原地从头，
--     直接传送到传奇之海，从传奇之海第 1 片（缺鱼的）海域开始钓；
--   * 传奇之海也遇到 TOO FAR（按钮变灰）：传回主世界，从主世界第 1 片重新开始；
--   * 传奇之海一路顺利、没遇到 TOO FAR 把最后一片也钓满：同样传回主世界，从第 1 片重新开始；
--   * 主世界顺利钓完最后一片（没遇到 TOO FAR）：原地回主世界第 1 片（原有行为）。
-- 切世界走游戏自己的 Legends 远程（实测：Go 0.66s 落到传奇之海出生点 19846.6,86.9,179.5，Back 0.30s 回主世界枢纽；
-- Config.CastLineX/LedgeX、World 属性、activeKey/viewKey 都随 World 属性自动切换）；远程失败时退回提示点 switchTo。
-- 传奇之海套（legend）没有「自动补图鉴」卡，开启主世界开关时由 UI 回调镜像 SETS.legend.misc.index，
-- 所以切过去后 CFG.misc.index 仍为 true，indexTick/SIDX 不会停摆；legend.misc.rebirth 保持 false（Prestige 只在主世界跑）。
-- 与训练/家园/图鉴集齐的互斥与旧版一致；仍在主 chunk 上 0 新增 local。
SIDX = { target = nil, pos = 0, base = 0, switches = 0, lastJump = 0, lastTry = 0, lastOut = 0, lastCatchAt = 0,
    lastCaught = nil, lastGot = nil, farWraps = 0, failN = 0, crossBusy = false, crossAt = 0, crossTo = nil, crossFrom = nil,
    allFarWorld = nil, allFarAt = 0 }

function SIDX.worldName()
    return (LP:GetAttribute("World") == 2) and "传奇之海" or "主世界"
end

-- v3.8 补图鉴三种模式（SETS.world.misc.indexMode，镜像到 legend）：
--   1 = 轮换（默认，v3.6 行为：主世界遇「太远了」→ 传奇之海；传奇之海遇「太远了」或钓完最后一片 → 主世界）；
--   2 = 只去主世界（当前不在主世界先切回；遇「太远了」/钓完最后一片 都在主世界第 1 片重来，不切传奇之海）；
--   3 = 只去传奇之海（当前不在传奇之海先切过去；遇「太远了」/钓完最后一片 都在传奇之海第 1 片重来，不回主世界）。
function SIDX.mode()
    local m = tonumber(SETS.world and SETS.world.misc and SETS.world.misc.indexMode)
    if not m then m = tonumber(CFG.misc.indexMode) end
    m = math.floor(tonumber(m) or 1)
    if m ~= 2 and m ~= 3 then m = 1 end
    return m
end

-- 轮换节奏以主世界套（唯一有「每区抛竿次数 / 秒海钓间隔」滑块的套）为准：切到传奇之海后 activeKey 变 legend 套、
-- CFG 跟着变，但补图鉴是同一个跨世界循环，必须保持同一节奏（否则 legend 套默认 25 杆 / 0.5s 会拖慢一倍）
function SIDX.needN()
    local n = tonumber(SETS.world and SETS.world.misc and SETS.world.misc.rotate)
    if not n then n = tonumber(CFG.misc.rotate) or 5 end
    return math.max(1, math.min(n, 100))
end
function SIDX.fastGap()
    local g = tonumber(SETS.world and SETS.world.sea and SETS.world.sea.fastGap)
    if not g then g = tonumber(CFG.sea.fastGap) or 0.5 end
    return math.max(0.15, math.min(g, 5))
end
-- 某界图鉴还缺多少种（用于「本界已集齐时要不要切去另一界」判断）
function SIDX.missIn(list)
    local idxset = (Net.State and Net.State.Index) or {}
    local n = 0
    for _, b in ipairs(list or {}) do
        for _, bs in ipairs(b.Beasts or {}) do
            local id = bs.Id or bs.Name or bs.Model
            if id and not idxset[id] then n = n + 1 end
        end
    end
    return n
end

function SIDX.maxX()
    local power = tonumber(LP:GetAttribute((worldNo() == 2) and "LegendPower" or "Power")) or tonumber(Config.StartPower) or 1
    local dist = 0
    if type(Config.CastDistanceFor) == "function" then
        local ok, d = pcall(Config.CastDistanceFor, power, 1, Config.PowerBarMax)
        if ok and type(d) == "number" then dist = d end
    end
    local ledge = tonumber(Config.LedgeX) or -117.2
    local ahead = (Config.Ride and tonumber(Config.Ride.FishAhead)) or 18
    -- 与游戏 TOO FAR 同式：far = dist < x + ahead - ledge；留 2 stud 余量
    return dist - ahead + ledge - 2, dist
end

function SIDX.bandX(it, maxX)
    local lo, hi = it.x0 + 3, it.x1 - 3
    if maxX and maxX < hi then hi = maxX end
    if hi < lo then return nil end
    local x = it.cx
    if x < lo then x = lo elseif x > hi then x = hi end
    return x
end

function SIDX.candidates(now)
    local bands = SZONE.bands(now)
    local st = indexStats()
    local maxX, dist = SIDX.maxX()
    local out = {}
    if type(st) ~= "table" or type(st.list) ~= "table" then return out, maxX, dist end
    local byId = {}
    for _, row in ipairs(st.list) do byId[tostring(row.id)] = row end
    for _, it in ipairs(bands) do
        local row = byId[tostring(it.id)]
        if row and (tonumber(row.n) or 0) > 0 then
            local bx = SIDX.bandX(it, maxX)
            out[#out + 1] = { it = it, n = row.n, x = bx, far = (bx == nil) }
        end
    end
    return out, maxX, dist
end

function SIDX.teleportTo(it, x, now, why)
    local ch = LP.Character
    if not (it and ch and x) then return false end
    local p = ch:GetPivot().Position
    local dx = x - p.X
    if math.abs(dx) > 0.5 then pcall(function() ch:PivotTo(ch:GetPivot() + Vector3.new(dx, 0, 0)) end) end
    SIDX.target, SIDX.pos = it.id, it.idx
    SIDX.base = tonumber(LP:GetAttribute("Caught")) or 0
    SIDX.lastJump = now
    SIDX.lastTry = 0
    SIDX.failN = 0
    State.idxSeaTarget = zoneNameOf(it.b)
    State.idxSeaX = x
    State.idxSeaDone = 0
    State.idxSeaNeed = SIDX.needN()
    if why then State.idxSeaMsg = why end
    return true
end

-- 切到另一个世界（toWorld = "legend" 进传奇之海 / "world" 回主世界）：异步执行，期间 SIDX.tick 只显示状态不出手
function SIDX.cross(toWorld, now, why)
    if SIDX.crossBusy or State.teleporting then return false end
    if now - (SIDX.crossAt or 0) < 1.5 then return false end
    SIDX.crossBusy = true
    SIDX.crossAt = now
    SIDX.crossFrom = (LP:GetAttribute("World") == 2) and "legend" or "world"
    SIDX.crossTo = toWorld
    SIDX.target, SIDX.pos, SIDX.base = nil, 0, 0
    SIDX.lastJump, SIDX.lastTry, SIDX.failN = now, 0, 0
    SIDX.lastCaught = nil
    SIDX.lastGot = nil   -- 换界后图鉴总进度基准不同，别把两界差值报成「图鉴 +N」
    State.idxSeaTarget, State.idxSeaDone = "-", 0
    if why then State.idxSeaMsg = why; State.idxMsg = "海钓图鉴: " .. tostring(why) end
    task.spawn(function()
        local ok, err = pcall(function()
            local function atTarget()
                local w2 = (LP:GetAttribute("World") == 2)
                return (toWorld == "legend") and w2 or (not w2)
            end
            -- 1) 海上/骑乘状态先回岸下座（切世界后角色会被重置到出生点，先断干净再走，避免服务端还挂着海钓状态）
            local _, atSea, riding = seaNow()
            if atSea or riding then pcall(seaGoShore, true); task.wait(0.35) end
            -- 2) 游戏原生 Legends 远程：Go = 进传奇之海，Back = 回主世界枢纽（实测直接 InvokeServer 即可，无需跑到传送门）
            local fn = (toWorld == "legend") and "Go" or "Back"
            pcall(function() return Net.invoke("Legends", fn) end)
            task.wait(0.25)
            local reached = atTarget()
            if not reached then
                -- 远程被拒/没反应 → 退回提示点传送（switchTo 自己 set State.teleporting）
                if type(switchTo) == "function" and not State.teleporting then pcall(switchTo, toWorld) end
                local t0 = os.clock()
                while os.clock() - t0 < 9 do
                    task.wait(0.2)
                    if atTarget() then reached = true; break end
                end
            end
            if reached then
                -- 等 refreshUI 把 activeKey / viewKey / 控件跟到新世界，角色落点稳定后再让 SIDX 继续
                task.wait(0.9)
                State.lastMsg = (toWorld == "legend") and "切到 传奇之海 · 从第 1 片重新开始" or "切回 主世界 · 从第 1 片重新开始"
            else
                State.lastMsg = "切世界失败:" .. tostring(fn)
            end
            SIDX.crossAt = os.clock()
        end)
        SIDX.crossBusy = false
        if not ok then
            local tb2 = tostring(err)
            if debug and debug.traceback then pcall(function() tb2 = debug.traceback(tb2, 2) end) end
            State.err = tb2
        end
    end)
    return true
end

function SIDX.tick(now)
    local ch, atSea, riding = seaNow()
    local need = SIDX.needN()
    State.idxSeaOn = true
    State.idxSeaNeed = need
    if inFrozen() then
        SIDX.target = nil; State.idxSeaTarget = "-"; State.idxSeaDone = 0
        State.idxMsg = "冰冻深渊内不适用（图鉴）"
        return
    end
    if idx.rebirthHold then
        State.idxSeaTarget = "-"; State.idxSeaDone = 0
        State.idxMsg = "图鉴达标 → 自动重生中（暂停海钓）"
        return
    end
    if State.mode == "train" and not CFG.farm.on then
        SIDX.target = nil; State.idxSeaTarget = "-"; State.idxSeaDone = 0
        State.idxMsg = "训练中（图鉴暂停）"
        return
    end
    -- 与自动训练互斥：图鉴暂停并回岸（避免海上/单杠来回拉）
    if CFG.train.auto and not CFG.farm.on then
        SIDX.target = nil; SIDX.pos = 0; State.idxSeaTarget = "-"; State.idxSeaDone = 0; State.idxPower = nil
        State.idxMsg = "自动训练中（图鉴暂停）"
        if atSea or riding then
            if now - (SIDX.lastOut or 0) > 3 then SIDX.lastOut = now; pcall(seaGoShore, true) end
        end
        return
    end
    if gateLocked() then
        State.idxMsg = gateMsg() .. "（图鉴暂停）"; State.idxPower = nil
        return
    end
    -- 0) 正在切世界（Go/Back 异步期间）：只显示状态，不传送不抛竿
    if SIDX.crossBusy then
        State.idxSeaTarget = "-"; State.idxSeaDone = 0
        State.idxMsg = "切世界 → " .. ((SIDX.crossTo == "legend") and "传奇之海" or "主世界") .. " · 从头开始"
        return
    end
    -- 0.5) v3.8 模式固定世界：② 只去主世界 / ③ 只去传奇之海 —— 当前不在目标世界就先切过去
    local mode = SIDX.mode()
    local wn0 = worldNo()
    if mode == 2 or mode == 3 then
        local wantLegend = (mode == 3)
        if ((wn0 == 2) ~= wantLegend) then
            local to = wantLegend and "legend" or "world"
            local why = wantLegend and "模式「只去传奇之海」→ 传送到传奇之海从头开始" or "模式「只去主世界」→ 回主世界从头开始"
            State.idxSeaMsg = why
            if SIDX.cross(to, now, why) then
                State.idxMsg = "海钓图鉴: " .. tostring(State.idxSeaMsg)
                return
            end
            State.idxSeaTarget = "-"; State.idxSeaDone = 0
            State.idxMsg = "海钓图鉴: " .. why
            return
        end
    end
    local st = indexStats()
    if st then
        State.idxGot, State.idxTotal, State.idxMissing = st.got, st.total, st.missing
        if SIDX.lastGot and st.got > SIDX.lastGot then State.lastMsg = "图鉴 +" .. (st.got - SIDX.lastGot) end
        SIDX.lastGot = st.got
    end
    local cands, maxX, dist = SIDX.candidates(now)
    local totalMiss, reachMiss = 0, 0
    for _, c in ipairs(cands) do
        totalMiss = totalMiss + c.n
        if not c.far then reachMiss = reachMiss + c.n end
    end
    State.idxSeaMissing = totalMiss
    State.idxSeaMaxX = maxX
    State.idxSeaReach = reachMiss
    local wn = worldNo()
    if #cands == 0 or totalMiss == 0 then
        -- 海域带/图鉴状态还没加载完（界内还有缺鱼但候选为 0）：等下一轮，不误判成已集齐去切世界
        if #cands == 0 and (not st or (tonumber(st.total) or 0) == 0 or (tonumber(st.missing) or 0) > 0) then
            State.idxSeaMsg = "等待图鉴/海域数据…"
            State.idxMsg = "海钓图鉴: " .. State.idxSeaMsg
            return
        end
        SIDX.target = nil; State.idxSeaTarget = "-"; State.idxSeaDone = 0
        -- v3.6 轮换模式：本界图鉴已集齐 → 另一界还缺鱼就切过去从头开始；两界都齐才停
        -- v3.8 模式 ②/③（只去某一界）：本界集齐就停，不去另一界
        if mode == 1 then
            local other = (wn == 2) and SIDX.missIn(Config.Biomes) or SIDX.missIn((Config.Legend and Config.Legend.Biomes) or {})
            if other > 0 then
                local to = (wn == 2) and "world" or "legend"
                local why
                if wn == 2 then
                    why = "传奇之海图鉴已集齐（主世界还缺 " .. tostring(other) .. " 种）→ 回主世界从头开始"
                else
                    why = "主世界图鉴已集齐（传奇之海还缺 " .. tostring(other) .. " 种）→ 传送到传奇之海从头开始"
                end
                if SIDX.cross(to, now, why) then
                    State.idxMsg = "海钓图鉴: " .. tostring(State.idxSeaMsg)
                    return
                end
            end
        end
        State.idxSeaMsg = "本图鉴已集齐"
        State.idxMsg = "本图鉴已集齐（海钓）"
        return
    end
    local function firstReach()
        for _, c in ipairs(cands) do if not c.far then return c end end
        return nil
    end
    local first = firstReach()
    if first then SIDX.allFarWorld = nil end
    if not first then
        -- v3.6 轮换模式：本界整片都够不着（TOO FAR）→ 切另一界从第 1 片开始；两界都够不着时不要无限 ping-pong
        -- v3.8 模式 ②/③：不切界，原地等力量提升（报太远了）
        if mode == 1 then
            local to = (wn == 2) and "world" or "legend"
            if not (SIDX.allFarWorld == wn and now - (SIDX.allFarAt or 0) < 25) then
                SIDX.allFarWorld, SIDX.allFarAt = wn, now
                local why = string.format("太远了（力量不足）：%s 还差 %d 种 → 切到 %s 从头开始", SIDX.worldName(), totalMiss,
                    (to == "legend") and "传奇之海" or "主世界")
                if SIDX.cross(to, now, why) then
                    State.idxMsg = "海钓图鉴: " .. tostring(State.idxSeaMsg)
                    return
                end
            end
        end
        SIDX.target = nil; State.idxSeaTarget = "-"; State.idxSeaDone = 0
        State.idxSeaMsg = string.format("太远了（力量不足）：还差 %d 种，均在够不着的海域", totalMiss)
        State.idxMsg = "海钓图鉴: " .. State.idxSeaMsg
        return
    end
    -- 1) 出海：骑坐骑自动出海（复用海钓的自动出海：选最佳坐骑 + 贴岸 Ride sea）
    if not atSea then
        if now - (SIDX.lastOut or 0) > 2.5 and not State.teleporting then
            SIDX.lastOut = now
            local okO, errO = seaGoOut()
            State.idxSeaMsg = okO and "已出海（骑坐骑）" or ("出海失败: " .. tostring(errO))
        end
        State.idxSeaTarget = "-"; State.idxSeaDone = 0
        State.idxMsg = "海钓补图鉴 · 准备出海…"
        return
    end
    -- 2) 当前位置实时 TOO FAR 自检：按钮变灰 → 切另一个世界从头开始（主世界→传奇之海 / 传奇之海→主世界）
    local far, margin, d2, needD = false, 0, 0, 0
    if ch then far, margin, d2, needD = seaFarCalc(ch) end
    State.idxSeaFar = far and true or false
    if far then
        if now - (SIDX.lastJump or 0) > 0.8 then
            SIDX.lastJump = now
            SIDX.pos = 0
            SIDX.switches = (SIDX.switches or 0) + 1
            State.idxSeaSwitches = SIDX.switches
            SIDX.farWraps = (SIDX.farWraps or 0) + 1
            State.idxSeaFarWraps = SIDX.farWraps
            if mode == 1 then
                if wn == 2 then
                    State.idxSeaMsg = "太远了（传奇之海按钮变灰）→ 回主世界从头开始"
                    SIDX.cross("world", now, State.idxSeaMsg)
                else
                    State.idxSeaMsg = "太远了（主世界按钮变灰）→ 传送到传奇之海从头开始"
                    SIDX.cross("legend", now, State.idxSeaMsg)
                end
            else
                -- v3.8 模式 ②/③：不切界，回到本界第 1 片可达海域从头开始
                State.idxSeaMsg = "太远了（" .. SIDX.worldName() .. " 按钮变灰）→ 从第 1 片起从头开始"
                SIDX.teleportTo(first.it, first.x, now, State.idxSeaMsg)
            end
        end
        State.idxMsg = "海钓图鉴: " .. tostring(State.idxSeaMsg)
        return
    end
    -- 3) 目标选择 / 换目标：当前目标没了 → 顺序取下一个可达缺鱼海域；当前目标变 far → 切世界
    local cur = nil
    for _, c in ipairs(cands) do if c.it.id == SIDX.target then cur = c end end
    if not cur or cur.far then
        local picked = nil
        if cur and cur.far then
            SIDX.farWraps = (SIDX.farWraps or 0) + 1
            State.idxSeaFarWraps = SIDX.farWraps
            SIDX.switches = (SIDX.switches or 0) + 1
            State.idxSeaSwitches = SIDX.switches
            if mode == 1 then
                if wn == 2 then
                    State.idxSeaMsg = "太远了（" .. tostring(zoneNameOf(cur.it.b)) .. " 够不着）→ 回主世界从头开始"
                    SIDX.cross("world", now, State.idxSeaMsg)
                else
                    State.idxSeaMsg = "太远了（" .. tostring(zoneNameOf(cur.it.b)) .. " 够不着）→ 传送到传奇之海从头开始"
                    SIDX.cross("legend", now, State.idxSeaMsg)
                end
            else
                State.idxSeaMsg = "太远了（" .. tostring(zoneNameOf(cur.it.b)) .. " 够不着）→ 从第 1 片起从头开始"
                SIDX.teleportTo(first.it, first.x, now, State.idxSeaMsg)
            end
            State.idxMsg = "海钓图鉴: " .. tostring(State.idxSeaMsg)
            return
        end
        for _, c in ipairs(cands) do
            if (not c.far) and c.it.idx > (SIDX.pos or 0) then picked = c break end
        end
        if not picked then picked = first end
        if not (picked and SIDX.teleportTo(picked.it, picked.x, now,
            "传送到 " .. tostring(zoneNameOf(picked.it.b)))) then
            State.idxMsg = "海钓图鉴: 传送失败"
            return
        end
        cur = picked
    end
    -- 4) 被拉出带外 → 拉回带内目标点
    local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
    if hrp and now - (SIDX.lastJump or 0) > 0.8 then
        local x = hrp.Position.X
        if x < cur.it.x0 + 1 or x > cur.it.x1 - 1 or (cur.x and math.abs(x - cur.x) > 8) then
            SIDX.teleportTo(cur.it, cur.x, now, "拉回 " .. tostring(zoneNameOf(cur.it.b)) .. " 海域带")
        end
    end
    local caughtNow = tonumber(LP:GetAttribute("Caught")) or 0
    if caughtNow < (SIDX.base or 0) then SIDX.base = caughtNow end
    local done = caughtNow - (SIDX.base or 0)
    State.idxSeaDone = done
    if SIDX.lastCaught and caughtNow > SIDX.lastCaught then State.lastMsg = "海钓补图鉴 +" .. (caughtNow - SIDX.lastCaught) end
    SIDX.lastCaught = caughtNow
    local curName = zoneNameOf(cur.it.b)
    -- 5) 抛满 N 杆 → 切下一片缺鱼海域；下一片 TOO FAR → 切另一个世界从头；
    --    传奇之海顺利钓完最后一片（没遇到 TOO FAR）→ 同样回主世界从头开始
    local m = castModule()
    local busy = (m and type(m.busy) == "function" and m.busy() == true) and true or false
    if done >= need then
        if busy then return end
        local nxt, hitFar = nil, nil
        for _, c in ipairs(cands) do
            if c.it.id ~= cur.it.id and c.it.idx > cur.it.idx then
                if c.far then hitFar = c else nxt = c end
                break
            end
        end
        if hitFar then
            SIDX.farWraps = (SIDX.farWraps or 0) + 1
            State.idxSeaFarWraps = SIDX.farWraps
            SIDX.switches = (SIDX.switches or 0) + 1
            State.idxSeaSwitches = SIDX.switches
            if mode == 1 then
                if wn == 2 then
                    State.idxSeaMsg = "太远了（" .. tostring(zoneNameOf(hitFar.it.b)) .. " 按钮变灰）→ 回主世界从头开始"
                    SIDX.cross("world", now, State.idxSeaMsg)
                else
                    State.idxSeaMsg = "太远了（" .. tostring(zoneNameOf(hitFar.it.b)) .. " 按钮变灰）→ 传送到传奇之海从头开始"
                    SIDX.cross("legend", now, State.idxSeaMsg)
                end
            else
                -- v3.8 模式 ②/③：不切界，回到本界第 1 片可达海域从头开始
                State.idxSeaMsg = "太远了（" .. tostring(zoneNameOf(hitFar.it.b)) .. " 按钮变灰）→ 从第 1 片起从头开始"
                SIDX.teleportTo(first.it, first.x, now, State.idxSeaMsg)
            end
            State.idxMsg = "海钓图鉴: " .. tostring(State.idxSeaMsg)
            return
        end
        if not nxt then
            if mode == 1 and wn == 2 then
                SIDX.switches = (SIDX.switches or 0) + 1
                State.idxSeaSwitches = SIDX.switches
                State.idxSeaMsg = string.format("传奇之海已顺利钓完最后一片（%s 满 %d 杆）→ 回主世界从头开始", curName, done)
                SIDX.cross("world", now, State.idxSeaMsg)
                State.idxMsg = "海钓图鉴: " .. tostring(State.idxSeaMsg)
                return
            end
            nxt = first
        end
        SIDX.switches = (SIDX.switches or 0) + 1
        State.idxSeaSwitches = SIDX.switches
        if nxt.it.id == cur.it.id then
            SIDX.teleportTo(nxt.it, nxt.x, now, string.format("已钓满 %d 杆（只有一片可达海域）· 从头继续", done))
        else
            if SIDX.teleportTo(nxt.it, nxt.x, now, nil) then
                State.idxSeaMsg = string.format("传送 → %s（%s 已钓 %d 杆）", tostring(State.idxSeaTarget), curName, done)
            end
        end
        State.idxMsg = string.format("海钓 %s %d/%d · 剩%d种 · 缺%d/%d可达", curName, math.min(done, need), need, cur.n, reachMiss, totalMiss)
        return
    end
    -- 6) 快速海钓（秒海钓链），间隔用主世界海钓页的秒海钓间隔
    local gap = SIDX.fastGap()
    if busy then
        if now - (SIDX.lastTry or 0) > 6 then SIDX.lastTry = now; pcall(seaAbortCast) end
    elseif now - (SIDX.lastTry or 0) >= gap then
        SIDX.lastTry = now
        local r, emsg = seaFastTry(now)
        if r == "ok" then
            SIDX.failN = 0
        elseif r == "retry" then
            SIDX.failN = (SIDX.failN or 0) + 1
            State.seaFastFails = (State.seaFastFails or 0) + 1
            if (SIDX.failN or 0) >= 6 then SIDX.failN = 0; pcall(seaAbortCast) end
        end
    end
    State.idxMsg = string.format("海钓 %s %d/%d · 剩%d种 · 缺%d/%d可达", curName, math.min(done, need), need, cur.n, reachMiss, totalMiss)
end

-- ---------- 锻炼 / 自动农场 ----------
-- 实测（Training.txt / 探针 32·34）：
--   * 游戏心跳在角色靠近 PullUpBar_<PlotIndex> 且 BarTier>=1 时会自己发 StartTraining，所以只要瞬移到杠边；
--   * 杠旁停不下来：StopTraining 之后心跳会立刻重新开训，必须先离开单杠再 Stop；
--   * 2x 气泡 = LocalPlayer 属性 DoubleRep==true，直接 Net.fire("DoubleRep") 与点按钮是同一条远程。
local function gymBar()
    local plot = LP:GetAttribute("PlotIndex")
    if not plot then return nil end
    local ok, World = pcall(require, LP.PlayerScripts.Client.World)
    if not ok or type(World) ~= "table" or not World.hub then return nil end
    local ok2, Gym = pcall(World.hub, "Gym")
    if not ok2 or not Gym then return nil end
    local bar = Gym:FindFirstChild("PullUpBar_" .. tostring(plot))
    if bar and bar:IsA("Model") then
        local root = bar:FindFirstChild("Root")
        if root and root:IsA("BasePart") then return root.Position end
        return bar:GetPivot().Position
    end
    return nil
end
local lastTrainTry, lastRepClick = 0, 0

local function leaveTraining()
    local ch = LP.Character
    pcall(function() Net.fire("StopTraining") end)
    if ch then
        pcall(function() ch:PivotTo(CFrame.new(zonePos())) end)   -- 先离开单杠，否则游戏心跳立刻重新 StartTraining
        task.wait(0.22)
        pcall(function() Net.fire("StopTraining") end)
        task.wait(0.12)
    end
end

local function goTrain(now)
    local ch = LP.Character
    local barPos = gymBar()
    if not (ch and barPos) then return false end
    local hrp = ch:FindFirstChild("HumanoidRootPart")
    local stand = barPos + Vector3.new(0, 2.6, 0)
    if hrp and (hrp.Position - stand).Magnitude > 4 then pcall(function() ch:PivotTo(CFrame.new(stand)) end) end
    if ch:GetAttribute("Training") ~= true and now - lastTrainTry > 0.6 then
        lastTrainTry = now
        fireSafe("StartTraining")
    end
    return true
end

local function trainTick(now)
    -- 2x 气泡：不看 GUI 可见性，DoubleRep 属性为 true 就是气泡在场
    if (CFG.train.double or gateLocked()) and LP:GetAttribute("DoubleRep") == true and now - lastRepClick > 0.25 then
        lastRepClick = now
        State.repClicks = (State.repClicks or 0) + 1
        pcall(function() Net.fire("DoubleRep") end)
        local tg = LP.PlayerGui:FindFirstChild("TrainingGui")
        local dbl = tg and tg:FindFirstChild("Double")
        if dbl then dbl.Visible = false end
    end
    local ch = LP.Character
    if not ch then return end
    if (CFG.train.auto or gateLocked()) and (gateLocked() or not CFG.farm.on) and not inFrozen() and not State.teleporting then
        State.autoTrainOn = true
        if ch:GetAttribute("Training") ~= true then goTrain(now) end
        return
    end
    if State.autoTrainOn and not (CFG.farm.on and State.mode == "train") and not gateLocked() then
        State.autoTrainOn = false
        if not inFrozen() and ch:GetAttribute("Training") == true then leaveTraining() end
    end
end

local function farmTick(now)
    local ch = LP.Character
    if not ch then return end
    if not CFG.farm.on or inFrozen() then
        State.mode = "fish"; State.trainUntil = nil; State.farmNeedFish = false
        return
    end
    if State.teleporting then return end
    if gateLocked() then
        -- 重生门槛期间：农场不钓鱼，一直在杠上练到力量达标
        State.mode = "train"; State.gateTraining = true; State.trainUntil = nil; State.farmNeedFish = false
        if ch:GetAttribute("Training") ~= true then goTrain(now) end
        return
    end
    if State.mode == "train" then
        -- 门槛训练：达标即下杠回钓位，不等农场 trainFor 计时
        if State.gateTraining then
            State.gateTraining = false
            State.mode = "fish"; State.trainUntil = nil; State.autoTrainOn = false
            State.caughtBase = tonumber(LP:GetAttribute("Caught")) or 0
            State.farmCount = 0
            if ch:GetAttribute("Training") == true then leaveTraining() end
            return
        end
        if ch:GetAttribute("Training") ~= true then
            if State.trainUntil and now >= State.trainUntil then
                State.mode = "fish"; State.trainUntil = nil
                State.caughtBase = tonumber(LP:GetAttribute("Caught")) or 0
                State.farmCount = 0
                pcall(function() ch:PivotTo(CFrame.new(zonePos())) end)
            else
                goTrain(now)
            end
        else
            if not State.trainUntil then State.trainUntil = now + (tonumber(CFG.farm.trainFor) or 30) end
            if now >= State.trainUntil then
                leaveTraining()
                State.mode = "fish"; State.trainUntil = nil
                State.caughtBase = tonumber(LP:GetAttribute("Caught")) or 0
                State.farmCount = 0
            end
        end
        return
    end
    -- 钓鱼计数：自动钓鱼 / 秒捕鱼 / 图鉴都算；一个都没开就别傻等
    if not (CFG.fast.on or CFG.fish.on or CFG.misc.index) then
        State.farmNeedFish = true; State.farmCount = 0
        return
    end
    State.farmNeedFish = false
    local c = tonumber(LP:GetAttribute("Caught")) or 0
    if State.caughtBase == nil or c < State.caughtBase then State.caughtBase = c end
    State.farmCount = c - State.caughtBase
    if State.farmCount >= (tonumber(CFG.farm.catches) or 25) then
        State.mode = "train"
        State.trainTryAt = 0
        State.trainUntil = nil
        goTrain(now)
    end
end
-- ============================== 5. 刷新 UI / 世界切换 / 主循环 ==============================
local loc = function()
    if SGHOST.inSea() then return "ghost" end   -- v3.2 幽灵之海：Board 进入后 World 属性为 nil，必须先判
    if inFrozen() then return "frozen" end
    return worldNo() == 2 and "legend" or "world"
end
local LOC_NAME = { world = "主世界", legend = "传奇之海", frozen = "冰冻深渊", ghost = "幽灵之海" }
local buildingSet = false
local lastLoc = nil   -- 上一次看到的所在地图：只有它变了才把功能套页跟着切，别每帧覆盖玩家手选的页
updateWorldChips = function()
    local cur = loc()
    local h = homeUI
    if h then
        local vk = viewKey
        h.locVal.Text = "当前:" .. (LOC_NAME[cur] or "?")
        if h.chips then
            for key, c in pairs(h.chips) do
                local on = (key == vk)
                c.gr.Enabled = on
                c.btn.BackgroundColor3 = on and Color3.new(1, 1, 1) or T.card2
                c.lb.TextColor3 = on and Color3.new(1, 1, 1) or T.dim
            end
        end
        if h.teleBtn then
            local lb = h.teleBtn:FindFirstChildOfClass("TextLabel")
            if lb then
                lb.Text = (vk == cur) and ("✓ 已在此地图 · 点击重新传送") or ("🚀 传送到「" .. (LOC_NAME[vk] or "?") .. "」")
            end
        end
    end
end
local function tb(err)
    if debug and debug.traceback then
        local ok, s = pcall(debug.traceback, tostring(err), 2)
        if ok and type(s) == "string" then return s end
    end
    return tostring(err)
end

-- ---------- 地图传送（v3.1） ----------
-- 实测（探针 35·37·38）：
--   * 提示点挂在 Attachment 下时，要按 Attachment.WorldPosition 落点；按 Part.Position 会站偏，far fire 无效
--   * fireproximityprompt 只有人站在提示点旁（≤14）才会触发；离得远直接调用没有反应
--   * 切图后 1 秒内角色可能被落点拉回一次，所以到达后等 0.6s 再放开 State.teleporting
local function findPrompt(kind)
    local Map = workspace:FindFirstChild("Map")
    if not Map then return nil end
    if kind == "legend" then
        local gate = Map:FindFirstChild("LegendGate")
        if gate then local p = gate:FindFirstChild("LegendPrompt", true); if p then return p end end
        return nil
    elseif kind == "world" then
        local L = Map:FindFirstChild("Legends")
        local hub = L and L:FindFirstChild("Hub")
        local gate = hub and hub:FindFirstChild("ReturnGate")
        if gate then return gate:FindFirstChild("LegendPrompt", true) end
        return nil
    elseif kind == "frozen" then
        if worldNo() == 2 then
            local L = Map:FindFirstChild("Legends")
            local hub = L and L:FindFirstChild("Hub")
            local s = hub and hub:FindFirstChild("FrozenHubStand")
            return s and s:FindFirstChild("FrozenPrompt", true) or nil
        end
        local s = workspace:FindFirstChild("FrozenHubStand") or Map:FindFirstChild("FrozenHubStand")
        return s and s:FindFirstChild("FrozenPrompt", true) or nil
    end
    return nil
end
local function promptWorldPos(p)
    if not p then return nil end
    local par = p.Parent
    if par and par:IsA("Attachment") then
        local ok, w = pcall(function() return par.WorldPosition end)
        if ok and typeof(w) == "Vector3" then return w end
    end
    local x = par
    while x and not x:IsA("BasePart") do x = x.Parent end
    if x then return x.Position end
    return nil
end
local function firePrompt(p)
    if type(fireproximityprompt) == "function" then
        if pcall(fireproximityprompt, p) then return true end
    end
    return pcall(function() p:InputHoldBegin(); task.wait(0.12); p:InputHoldEnd() end)
end
local function usePrompt(p)
    local w = promptWorldPos(p)
    local ch = LP.Character
    if not (w and ch) then return false end
    for _ = 1, 2 do
        pcall(function() ch:PivotTo(CFrame.new(w + Vector3.new(0, 2.5, 0))) end)
        task.wait(0.42)
        if p.Enabled then
            firePrompt(p)
            return true
        end
    end
    return false
end
switchTo = function(kind)
    if State.teleporting then return end
    State.teleporting = true
    task.spawn(function()
        local ok, err = xpcall(function()
            local vk0 = viewKey
            local cur = loc()
            if cur == kind then State.lastMsg = "已在该地图"; return end
            State.lastMsg = "传送中…"
            local ch = LP.Character
            -- 训练状态会挡住 goFish / 钓区判定，换图前先停掉
            if ch and ch:GetAttribute("Training") == true then
                pcall(function() Net.fire("StopTraining") end)
                task.wait(0.2)
            end
            -- v3.2 幽灵之海：Board 可从任意位置直接进；去别的地图先 Leave 回主世界
            if kind == "ghost" then
                local r = SGHOST.call("Board")
                local t0 = os.clock()
                while not SGHOST.inSea() and os.clock() - t0 < 5 do task.wait(0.2) end
                if SGHOST.inSea() then
                    State.lastMsg = "已到 幽灵之海"
                    task.wait(0.6)
                else
                    State.lastMsg = "进入幽灵之海失败 " .. tostring(r)
                end
                if loc() ~= viewKey and viewKey == vk0 then pcall(function() switchSet(loc()) end) end
                return
            elseif cur == "ghost" then
                SGHOST.call("Leave")
                local t0 = os.clock()
                while SGHOST.inSea() and os.clock() - t0 < 5 do task.wait(0.2) end
                cur = loc()
                if cur == kind then State.lastMsg = "已到 " .. (LOC_NAME[kind] or ""); return end
            end
            if cur == "frozen" then
                pcall(function() Net.invoke("Frozen", "Back") end)
                local t0 = os.clock()
                while inFrozen() and os.clock() - t0 < 5 do task.wait(0.25) end
                cur = loc()
                if cur == kind then State.lastMsg = "已到 " .. (LOC_NAME[kind] or ""); return end
            end
            local reached = false
            for _ = 1, 3 do
                local p = findPrompt(kind)
                if p and usePrompt(p) then
                    local t0 = os.clock()
                    while os.clock() - t0 < 2.2 do
                        task.wait(0.2)
                        if loc() == kind then reached = true; break end
                    end
                end
                if reached then break end
                task.wait(0.3)
            end
            if reached then
                State.lastMsg = "已到 " .. (LOC_NAME[kind] or "")
                task.wait(0.6)
            else
                State.lastMsg = "传送未完成"
            end
            if loc() ~= viewKey and viewKey == vk0 then pcall(function() switchSet(loc()) end) end
        end, debug.traceback)
        State.teleporting = false
        if not ok then State.err = tb(err) end
    end)
end

refreshUI = function()
    local cur = loc()
    setActive(cur)
    if lastLoc == nil then lastLoc = cur end
    if cur ~= lastLoc then
        lastLoc = cur
        if not buildingSet and cur ~= viewKey then pcall(function() switchSet(cur) end) end
    end
    genv.__AFK_FAST_NET = CFG.frozen.fastNet and true or false
    local cnt = 0
    local mm = CFG.sell.mask
    for i = 1, 10 do if bit(mm, i) then cnt = cnt + 1 end end
    if sellVal then
        if cur == "frozen" then
            sellVal.Text = tostring(CFG.sell.batch) .. " 条/次"
        else
            sellVal.Text = (cnt == 0 and "未选择" or (cnt .. " 项选中"))
        end
    end
    local lb = State.luckBait
    if lb == "-" or lb == nil then lb = bestLuckBait() or "-" end
    State.luckBait = lb
    if fishLuckVal then fishLuckVal.Text = tostring(lb) end
    if fishVal then fishVal.Text = State.cast .. (State.mode == "train" and " ·训练" or "") end
    if fastVal then
        if CFG.fast.on or CFG.misc.index then
            fastVal.Text = State.teleporting and "传送中" or ("已捕 " .. tostring(State.instantCount or 0) .. " 条")
        else
            fastVal.Text = "OFF"
        end
    end
    if farmVal then
        if CFG.farm.on then
            if State.farmNeedFish then
                farmVal.Text = "先开秒捕鱼/钓鱼"
            else
                farmVal.Text = (State.mode == "train") and "去锻炼" or (tostring(State.farmCount or 0) .. "/" .. tostring(CFG.farm.catches))
            end
        else
            farmVal.Text = "Off"
        end
    end
    local tier = tonumber(LP:GetAttribute("BarTier")) or 0
    local nxt = Config.BarTiers[tier + 1]
    if barSub then
        if nxt then barSub.Text = string.format("BuyTier Bar · %d/%d · 下一级 $%s", tier, #Config.BarTiers, short(tonumber(nxt.Price) or 0))
        else barSub.Text = string.format("BuyTier Bar · %d/%d MAX", tier, #Config.BarTiers) end
    end
    if rodSub and State.nextRod ~= "" then rodSub.Text = "下一把: " .. State.nextRod end
    if buyNoteLb then buyNoteLb.Text = State.buyNote end
    if hatchVal then hatchVal.Text = tostring(State.hatchReady or 0) .. " 就绪/" .. tostring(State.hatchTotal or 0) end
    if frozenVal then frozenVal.Text = "袋 " .. tostring(State.bagCount or 0) .. " 条 · " .. short(State.coins or 0) .. " 币" end
    if drillVal then drillVal.Text = "Lv." .. tostring(State.drill or 0) .. " → Lv." .. tostring(CFG.frozen.drillTarget or 2) end
    if hireVal then hireVal.Text = State.fisherHired and "已雇佣" or "未雇佣" end
    if netStatLb then netStatLb.Text = string.format("间隔 %.1fs · ", tonumber(CFG.frozen.netGap) or 3.3) .. "撒网钩子 " .. tostring(State.netHook) .. " · 范围 " .. tostring(State.netRange) .. " · 秒捕鱼 " .. (CFG.fast.on and ("已捕 " .. tostring(State.instantCount or 0)) or "OFF") end
    if sanctVal then
        if sanctSwGet and sanctSwSet then
            local wantOn = (tonumber(CFG.frozen.sanctMode) or 0) > 0
            if sanctSwGet() ~= wantOn then sanctSwSet(wantOn) end
        end
        local m = tonumber(CFG.frozen.sanctMode) or 0
        sanctVal.Text = m == 1 and "轮换" or (m == 2 and "仅密室" or "Off")
        if sanctModeBtn then
            local lb = sanctModeBtn:FindFirstChildOfClass("TextLabel")
            if lb then lb.Text = "模式：" .. ((m == 2) and "仅密室（圣所水池）" or "轮换（外洞 ⇄ 密室）") end
        end
        if sanctStatLb then
            if m == 0 then
                sanctStatLb.Text = "遗物密室：未开启"
            elseif State.sanctPoolOpen == false then
                sanctStatLb.Text = "遗物密室：未开启（游戏内密室门未开）"
            else
                local ph = (m == 2) and "sanct" or tostring(State.sanctPhase or "hole")
                local n = tonumber(State.sanctPhaseN) or 0
                local every = tonumber(CFG.frozen.sanctEvery) or 5
                local phN = (m == 2) and "" or string.format(" %d/%d", n, every)
                local leviTxt = (State.leviAt or 0) > 0 and "咬钩待拉!" or ((State.leviCaught or 0) > 0 and ("已捕 " .. tostring(State.leviCaught)) or "-")
                sanctStatLb.Text = string.format("阶段 %s%s ｜ 密室 %d 网 · 外洞 %d 网 ｜ 龙 %s%s", (ph == "sanct") and "遗物密室" or "外洞", phN,
                    State.sanctNets or 0, State.sanctHoleNets or 0, leviTxt, (State.sanctMsg ~= "" and (" ｜ " .. tostring(State.sanctMsg)) or ""))
            end
        end
    end
    if equipVal then equipVal.Text = "每 " .. tostring(CFG.equip.interval) .. " 秒" end
    if trainVal then trainVal.Text = CFG.train.auto and (State.autoTrainOn and "Auto·训练中" or "Auto") or (CFG.train.double and "2x" or "Off") end
    if idxVal then idxVal.Text = CFG.misc.index and "ON" or "OFF" end
    if idxStatLb then
        local extra = State.idxMsg or ""
        if State.prestige then extra = (extra ~= "" and (extra .. " · ") or "") .. "重生 " .. State.prestige end
        idxStatLb.Text = "本图鉴 " .. tostring(State.idxGot or "-") .. "/" .. tostring(State.idxTotal or "-") .. (extra ~= "" and (" · " .. extra) or "")
    end
    -- v3.1u 海钓页状态
    if seaVal then
        seaVal.Text = tostring(State.seaState or "-")
        if seaStatLb then
            local atSea = State.seaAtSea == true
            local marginTxt = atSea and string.format("余量 %+.0f", tonumber(State.seaMargin) or 0) or "余量 -"
            local spd = 0
            local okS, sv = pcall(function()
                local isLeg = worldNo() == 2
                local pw = tonumber(LP:GetAttribute(isLeg and "LegendPower" or "Power")) or 0
                local r = Config.Ride or {}
                local v = (tonumber(r.SeaSpeed) or 40) + (tonumber(r.SeaPerPower) or 12) * math.log10(math.max(1, pw))
                local okd, d = pcall(Config.CastDistanceFor, pw, 1, Config.PowerBarMax)
                if okd and type(d) == "number" then
                    v = math.max(v, math.min(d, tonumber(Config.LaneLength) or 3772) / (tonumber(r.SeaTrip) or 16))
                end
                return math.min(v, tonumber(r.SeaMax) or 420)
            end)
            if okS and type(sv) == "number" then spd = sv end
            seaStatLb.Text = string.format("坐骑 %s ｜ %s ｜ %s ｜ 海速 %.0f", tostring(State.seaRiding or "-"), tostring(State.seaState or "-"), marginTxt, spd)
        end
        if seaMsgLb then
            local extra = (State.seaMsg ~= "" and (" · " .. tostring(State.seaMsg)) or "") .. (State.seaLast ~= "" and (" · 最近: " .. tostring(State.seaLast)) or "")
            seaMsgLb.Text = string.format("成功 %d · 秒钓 %d · 回岸 %d · AFK恢复 %d · 官方抛竿 %d%s",
                tonumber(State.seaCatches) or 0, tonumber(State.seaFastCount) or 0, tonumber(State.seaShoreTrips) or 0,
                tonumber(State.seaAfkResumes) or 0, tonumber(State.seaCasts) or 0, extra)
        end
        if seaRideLb then
            local list = seaRides()
            local names = {}
            for i = 1, math.min(#list, 6) do names[#names + 1] = string.format("%s(%d)", tostring(list[i].id), tonumber(list[i].luck) or 0) end
            seaRideLb.Text = string.format("可骑 %d 种 ｜ 加成排序: %s", #list, #names > 0 and table.concat(names, " > ") or "-")
        end
        if seaFarLb then
            local d = tonumber(State.seaDist) or 0
            local mg = tonumber(State.seaMargin) or 0
            seaFarLb.Text = string.format("抛竿距离 %.0f ｜ 需求 %.0f ｜ 余量 %+.0f ｜ %s", d, d - mg, mg, State.seaFar and "TOO FAR" or "可抛竿")
        end
        if seaSpeedLb then
            seaSpeedLb.Text = string.format("官方抛竿 %s(%d) ｜ 秒海钓 %s(%d 条/失败 %d) ｜ 回岸等待 %.1fs",
                CFG.sea.on and "ON" or "OFF", tonumber(State.seaCasts) or 0, CFG.sea.fast and "ON" or "OFF",
                tonumber(State.seaFastCount) or 0, tonumber(State.seaFastFails) or 0,
                math.max(0, (seaT.shoreWaitUntil or 0) - os.clock()))
        end
    end
    if seaVal2 then seaVal2.Text = CFG.sea.on and ("ON · 已抛 " .. tostring(State.seaCasts or 0)) or "OFF" end
    if seaVal3 then seaVal3.Text = CFG.sea.fast and ("ON · 秒钓 " .. tostring(State.seaFastCount or 0) .. " 条") or "OFF" end
    if seaVal4 then seaVal4.Text = (CFG.sea.auto and "自动出海" or "手动") .. (CFG.sea.cycle and " · 循环" or "") .. (CFG.sea.pick and " · 最佳" or "") end
    if zoneVal then
        local need = tonumber(CFG.zone.casts) or 10
        if CFG.zone.on and State.zoneTarget ~= "-" then
            zoneVal.Text = tostring(State.zoneTarget) .. " " .. tostring(State.zoneDone or 0) .. "/" .. need .. " 杆"
        else
            zoneVal.Text = CFG.zone.on and "ON" or "Off"
        end
    end
    if zoneStatusLb then
        local names = {}
        for _, it in ipairs(zoneSelectedList()) do names[#names + 1] = tostring(it.b.Name or it.id) end
        zoneStatusLb.Text = string.format("当前: %s (%d/%d 杆) ｜ 已选 %d 区: %s ｜ 传送 %d 次%s",
            tostring(State.zoneTarget or "-"), tonumber(State.zoneDone) or 0, tonumber(CFG.zone.casts) or 10, #names,
            #names > 0 and table.concat(names, " → ") or "未选", tonumber(State.zoneSwitches) or 0,
            (State.zoneMsg and State.zoneMsg ~= "" and (" ｜ " .. tostring(State.zoneMsg)) or ""))
    end
    -- v3.1y 海钓 · 海域传送
    if seaZoneVal then
        local need = tonumber(CFG.sea.zoneCasts) or 10
        if CFG.sea.zoneOn and State.seaZoneTarget ~= "-" then
            seaZoneVal.Text = tostring(State.seaZoneTarget) .. " " .. tostring(State.seaZoneDone or 0) .. "/" .. need .. " 杆"
        else
            seaZoneVal.Text = CFG.sea.zoneOn and "ON" or "Off"
        end
    end
    if seaZoneStatusLb then
        local names = {}
        for _, it in ipairs(SZONE.selected()) do names[#names + 1] = tostring(it.b.Name or it.id) end
        seaZoneStatusLb.Text = string.format("当前: %s (%d/%d 杆) ｜ 已选 %d 区: %s ｜ 传送 %d 次%s",
            tostring(State.seaZoneTarget or "-"), tonumber(State.seaZoneDone) or 0, tonumber(CFG.sea.zoneCasts) or 10, #names,
            #names > 0 and table.concat(names, " → ") or "未选", tonumber(State.seaZoneSwitches) or 0,
            (State.seaZoneMsg and State.seaZoneMsg ~= "" and (" ｜ " .. tostring(State.seaZoneMsg)) or ""))
    end
    -- v3.2 幽灵之海
    if ghostVal then
        local G = SETS.ghost.ghost
        local st = SGHOST.st
        if ghostSwGet and ghostSwSet then
            local curOn = ghostSwGet()
            if curOn ~= (G.on == true) then
                SGHOST.st.syncing = true
                ghostSwSet(G.on == true)
                SGHOST.st.syncing = false
            end
        end
        ghostVal.Text = G.on and ("ON · " .. tostring(st.state or "")) or "Off"
        if ghostStatLb then
            local maxC = tonumber(G.maxCatches) or 0
            local runTxt = string.format("本轮 %d/%s", st.runOk or 0, maxC > 0 and tostring(maxC) or "∞")
            if not G.on and st.resumeAt > 0 then runTxt = runTxt .. string.format(" · %d秒后续", math.max(0, math.ceil(st.resumeAt - os.clock()))) end
            ghostStatLb.Text = string.format("状态 %s ｜ %s ｜ 会话 %d 成功 · %d 失败%s", tostring(st.state or "-"), runTxt, st.ok or 0, st.fail or 0, (st.lastStop ~= "" and (" ｜ 停因 " .. tostring(st.lastStop)) or ""))
        end
        if ghostRateLb then
            ghostRateLb.Text = string.format("均耗 %.2fs/条 ｜ %.2f 金币/时 ｜ %.0f 条/时 ｜ 本会话 +%d 金币", SGHOST.avg(), SGHOST.goldPerHour(), SGHOST.catchesPerHour(), st.gold or 0)
        end
        if ghostDropLb then
            local parts = {}
            for id, n in pairs(st.byId or {}) do parts[#parts + 1] = tostring(id) .. "×" .. tostring(n) end
            table.sort(parts)
            ghostDropLb.Text = "掉落: " .. (#parts > 0 and table.concat(parts, " · ") or "-") .. (st.lastHit ~= "" and ("  最近: " .. tostring(st.lastHit) .. ((st.lastGold or 0) > 0 and (" +$" .. tostring(st.lastGold)) or "")) or "")
        end
        if ghostPoseLb then
            local ch = LP.Character
            ghostPoseLb.Text = string.format("位置: %s ｜ 进出场 %d/%d ｜ 本轮 %.1fs", SGHOST.inSea() and "幽灵之海内" or "不在幽灵之海", st.enters or 0, st.leaves or 0, st.runElapsed or 0)
        end
    end
    if ghostStatRows and ghostSumLb then
        local st = SGHOST.st
        ghostSumLb.Text = string.format("会话成功 %d ｜ 失败 %d ｜ 金币 %d ｜ 均耗 %.2fs ｜ %.0f 金币/时 ｜ %.0f 条/时", st.ok or 0, st.fail or 0, st.gold or 0, SGHOST.avg(), SGHOST.goldPerHour(), SGHOST.catchesPerHour())
        ghostEffLb.Text = string.format("本轮 %d 成功 · %d 失败 ｜ 最佳 %.2fs ｜ 最慢 %.2fs ｜ 进出场 %d/%d ｜ 累计活跃 %.0fs", st.runOk or 0, st.runFail or 0, st.bestCycle or 0, st.worstCycle or 0, st.enters or 0, st.leaves or 0, st.activeTime or 0)
        local total = 0
        for _, nn in pairs(st.byId or {}) do total = total + (tonumber(nn) or 0) end
        for id, row in pairs(ghostStatRows) do
            local cnt = tonumber((st.byId or {})[id]) or 0
            row.num.Text = tostring(cnt)
            row.pct.Text = total > 0 and string.format("%.1f%%", cnt * 100 / total) or "0.0%"
            row.num.TextColor3 = cnt > 0 and T.accent or T.dim
            local frac = total > 0 and math.clamp(cnt / total, 0, 1) or 0
            row.bar.Size = UDim2.new(frac, -16 * frac, 0, 2)
        end
    end
    if ghostPetVal then
        ghostPetVal.Text = (SETS.ghost.ghost.petOn and "ON" or "Off") .. ((SGHOST.st.petEquips or 0) > 0 and (" · 已换 " .. tostring(SGHOST.st.petEquips) .. " 次") or "")
    end
    local h = homeUI
    if h then
        local ch = LP.Character
        local pos = ch and ch:GetPivot().Position
        h.l1.Text = string.format("位置 %s · %s", LOC_NAME[cur] or "?", pos and string.format("%.0f,%.0f,%.0f", pos.X, pos.Y, pos.Z) or "-")
        h.l2.Text = "现金 $" .. short(cash()) .. " · 已卖 " .. tostring(State.sold or 0) .. (cur == "frozen" and (" · 冰霜币 " .. short(State.coins or 0)) or "")
        h.l3.Text = "图鉴 " .. tostring(State.idxGot or "-") .. "/" .. tostring(State.idxTotal or "-") .. " · 蛋 " .. tostring(State.hatchReady or 0) .. "/" .. tostring(State.hatchTotal or 0) .. " · 遗物 " .. tostring(State.relicsPending or 0)
        h.l4.Text = (State.lastMsg ~= "" and State.lastMsg or (State.cast .. " · 秒捕鱼 " .. (CFG.fast.on and "ON" or "OFF") .. " · netHook " .. tostring(State.netHook or "-"))) .. (State.err ~= "" and " !err" or "")
        if h.afkSub then
            h.afkSub.Text = string.format("内置常开 · Idled 保活 %d 次 · 已拦截 AfkRejoin %d 次", State.afkPokes or 0, State.afkBlocked or 0)
        end
    end
    updateWorldChips()
end

-- ---------- 钓获去向（家=鱼护 pen，满了=背包 storage） ----------
-- 实测（探针 33）：
--   * 鱼护有空位时服务器直接把鱼放进鱼护；
--   * 鱼护满了 ClaimCatch 会把新鱼留在手里(S="carry")，不会自动进背包；
--   * PickUp(鱼护里的鱼) → 手里的那条自动进背包；StoreBeast(手里的) → 进背包；FillPen → 把背包里最好的补进空位鱼护
local function penInfo()
    local w2 = worldNo() == 2
    local pc = tonumber(LP:GetAttribute(w2 and "LegendPenCount" or "PenCount")) or 0
    local ps = tonumber(LP:GetAttribute(w2 and "LegendPenSlots" or "PenSlots")) or 0
    return pc, ps
end
local function worstPenFish()
    local w = nil
    for _, b in ipairs((Net.State and Net.State.Beasts) or {}) do
        if b.S == "pen" and b.L ~= true then
            if not w or (tonumber(b.V) or 0) < (tonumber(w.V) or 0) then w = b end
        end
    end
    return w
end
local function swapOutWorst(w)
    pcall(function() Net.fire("PickUp", w.Id) end)
    task.wait(0.25)
    pcall(function() Net.fire("StoreBeast", w.Id) end)
    task.wait(0.25)
    pcall(function() Net.fire("FillPen") end)
    task.wait(0.3)
end
onCatch = function(rec)
    if not (CFG.store and CFG.store.on) or inFrozen() or State.teleporting then return end
    if type(rec) ~= "table" or not rec.Id then return end
    local newB = nil
    for _ = 1, 6 do
        for _, b in ipairs((Net.State and Net.State.Beasts) or {}) do
            if b.Id == rec.Id then newB = b; break end
        end
        if newB then break end
        task.wait(0.12)
    end
    if not newB or newB.S == "pen" then return end      -- 没看到/已经在家
    local pc, ps = penInfo()
    if newB.S == "store" and pc < ps then
        pcall(function() Net.fire("FillPen") end)        -- 鱼护还有空位：把背包里的补回家
        return
    end
    local newV = tonumber(newB.V) or 0
    local w = worstPenFish()
    if w and newV > (tonumber(w.V) or 0) then
        swapOutWorst(w)                                   -- 新鱼比鱼护里最差的更好：把最差的挪去背包，新鱼补进鱼护
        State.lastMsg = "入护 " .. tostring(rec.Name or "?") .. (rec.Rarity and (" · " .. tostring(rec.Rarity)) or "")
    elseif newB.S == "carry" then
        pcall(function() Net.fire("StoreBeast", newB.Id) end)   -- 鱼护满 → 新鱼进背包
        task.wait(0.15)
        State.lastMsg = "鱼护满 → 背包 " .. tostring(rec.Name or "?")
    end
end
local lastHome = 0
local function homeTick(now)
    if not (CFG.store and CFG.store.on) or inFrozen() then return end
    if now - lastHome < 1.0 then return end
    lastHome = now
    local pc, ps = penInfo()
    if pc >= ps then return end
    local hasStore = false
    for _, b in ipairs((Net.State and Net.State.Beasts) or {}) do if b.S == "store" then hasStore = true; break end end
    if hasStore then pcall(function() Net.fire("FillPen") end) end
end

-- ---------- 防挂机（Anti-AFK） ----------
-- 游戏 Client.AfkRejoin 监听 LocalPlayer.Idled：闲置够久会 Net.fire("AfkRejoin")，由服务端把角色拉回主城/重进（会清掉执行器环境）。
-- 两件事：① Idled 时用 VirtualUser 模拟一次右键输入，重置 Roblox 的闲置计时，避免 20 分钟被断开；
--         ② 在 Net.fire 外层拦截 "AfkRejoin"，不让游戏自己的 AFK 救援把角色传走。
local VU = nil
do
    local ok, v = pcall(function() return game:GetService("VirtualUser") end)
    if ok then VU = v end
end
local function antiAfkPoke()
    if not VU then return false end
    local cam = workspace.CurrentCamera
    local cf = cam and cam.CFrame or CFrame.new()
    return (pcall(function()
        VU:Button2Down(Vector2.new(0, 0), cf)
        task.wait(0.08)
        VU:Button2Up(Vector2.new(0, 0), cf)
    end))
end
local antiAfkConn = nil
local antiAfkFireHooked = false
local function installAntiAfk()
    if not antiAfkConn then
        pcall(function()
            antiAfkConn = LP.Idled:Connect(function()
                State.afkPokes = (State.afkPokes or 0) + 1
                State.afkPokeAt = os.time()
                State.idleAt = os.clock()   -- v3.1u：海钓页据此做 AFK 后恢复
                task.spawn(function()
                    local ok = antiAfkPoke()
                    State.afkPokeRes = ok and "ok" or "fail"
                    State.lastMsg = ok and "防挂机: 已发送保活输入" or "防挂机: 保活输入失败"
                end)
            end)
        end)
    end
    if not antiAfkFireHooked and type(Net.fire) == "function" then
        local origFire = Net.fire
        local ok = pcall(function()
            Net.fire = function(a1, ...)
                if a1 == "AfkRejoin" then
                    State.afkBlocked = (State.afkBlocked or 0) + 1
                    State.lastMsg = "防挂机: 已拦截游戏 AfkRejoin"
                    return
                end
                return origFire(a1, ...)
            end
            genv.__AFK_NET_FIRE_ORIG = origFire
            antiAfkFireHooked = true
        end)
        if not ok then antiAfkFireHooked = false end
    end
end

-- ---------- 一键关闭所有功能 ----------
allOff = function()
    for _, sk in ipairs(SET_KEYS) do
        local S = SETS[sk]
        S.fish.on, S.fast.on, S.fast.anim, S.fast.bubble = false, false, false, false
        S.equip.on, S.sell.on, S.hatch.on, S.farm.on, S.store.on = false, false, false, false, false
        S.train.auto, S.train.double = false, false
        S.misc.index, S.misc.rebirth, S.misc.gate, S.luck.on, S.skip.on = false, false, false, false, false
        -- 防挂机为内置功能，一键关闭不关它（v3.1t）
        S.buy.rod, S.buy.bar, S.buy.bait, S.buy.trails, S.buy.pen = false, false, false, false, false
        S.frozen.net, S.frozen.drill, S.frozen.fastNet, S.frozen.placeRelics, S.frozen.wideRange, S.frozen.hire = false, false, false, false, false, false
        S.sea.on, S.sea.fast, S.sea.auto, S.sea.cycle, S.sea.returnFar, S.sea.afkResume, S.sea.bubble, S.sea.autoOff = false, false, false, false, false, false, false, false
        S.sea.zoneOn = false
        S.zone.on = false
        S.ghost.on = false
        S.ghost.petOn = false
        S.frozen.sanctMode = 0
    end
    State.sanctPhase, State.sanctPhaseN, State.leviAt = "hole", 0, 0
    SGHOST.st.resumeAt = 0
    SGHOST.st.lastStop = ""
    SGHOST.st.state = "idle"
    saveCfg()
    -- 海钓：如果在海上/骑着坐骑，一键关闭时回岸下座
    pcall(function()
        local _, atSea, riding = seaNow()
        if atSea or riding then seaGoShore(true) end
    end)
    pcall(function() fastFishStop() end)
    if State.autoTrainOn then
        State.autoTrainOn = false
        local ch = LP.Character
        if ch and ch:GetAttribute("Training") == true then pcall(leaveTraining) end
    end
    State.mode = "fish"; State.trainUntil = nil; State.farmNeedFish = false
    pcall(applyAutoSell)
    setSkipped(false)
    setTap(false)
    State.lastMsg = "已关闭全部功能"
    pcall(function() switchSet(viewKey) end)
    pcall(refreshUI)
end

-- 逐帧：Cast 状态 / 幸运饵 / 完美 25 力度点按（v3.1 不再压 phase、不再强制 FastReveal）
local aimLocked, aimRef, lastLuckTry, prevP = false, nil, 0, nil
RunService.RenderStepped:Connect(function()
    if not (alive and genv.__AFK_GEN == myGen) then return end
    local ok, err = xpcall(function()
        local m = CastM
        if m == nil then return end
        local aiming = (m.aiming and m.aiming() == true)
        local busy = (m.busy and m.busy() == true)
        State.cast = aiming and "aiming" or (busy and "busy" or "idle")
        local now = os.clock()
        local fishActive = (CFG.fish.on or CFG.misc.index) and not SETS.ghost.ghost.on and not State.seaAtSea and not State.teleporting and not gateLocked()
            and not (CFG.farm.on and State.mode == "train")
            and not (CFG.train.auto and not CFG.farm.on)
        if aiming then
            aimRef = aimRef or now
            if CFG.luck.on and now - lastLuckTry > 0.5 then
                local want = bestLuckBait()
                if want then
                    State.luckBait = want
                    if LP:GetAttribute("Bait") ~= want then
                        lastLuckTry = now
                        task.spawn(function() pcall(function() Net.invoke("Equip", "Bait", want) end) end)
                    end
                end
            end
            local p = markerPower()
            if fishActive and State.mode ~= "train" and not aimLocked then
                local ready = false
                if p ~= nil then
                    -- 游戏锁定使用的是本帧 autoV(==marker 读数)；>=0.98 才是 25 PERFECT，点早了就是 23/24
                    ready = (p >= CFG.fish.perfectAt)
                else
                    ready = (now - aimRef) >= (CFG.fish.aimFallback or 1.08)
                end
                if ready and now - lastTap > 0.2 then
                    tap()
                    aimLocked = true
                    State.lastTapP = p
                end
            end
            prevP = p
        else
            aimRef, aimLocked, prevP = nil, false, nil
            setTap(false)                       -- 清掉残留点击，避免下一次抛竿 0 帧锁低分
        end
    end, debug.traceback)
    if not ok then State.err = tb(err) end
end)

-- 慢循环：出售 / 装备 / 购买 / 孵蛋 / 气泡 / 冰冻 / 杂项图鉴 / 农场 / 训练 / 鱼护
local lastEquip, lastSell, lastBuy, lastTeleport = 0, 0, 0, 0
local lastNetHookTry, lastRangeSet = 0, 0
task.spawn(function()
    while alive and genv.__AFK_GEN == myGen do
        local ok, err = xpcall(function()
            local now = os.clock()
            pcall(SGHOST.petTick, now)
            if SETS.ghost.ghost.on then popBubbles(now); hatchTick(now); return end
            applyAutoSell()
            popBubbles(now)
            hatchTick(now)
            frozenTick(now)
            farmTick(now)
            trainTick(now)
            indexTick(now)
            zoneTick(now)
            homeTick(now)
            seaTick(now)
            SZONE.tick(now)
            if CFG.frozen.fastNet and (State.netHook ~= "on") and now - lastNetHookTry > 5 then
                lastNetHookTry = now
                installFrozenHook()
            end
            if now - lastRangeSet > 1 then
                lastRangeSet = now
                pcall(applyNetRange)
            end

            -- 只有普通自动钓鱼才需要把人薅回钓区；秒捕鱼自己 goFish，不跟它抢
            local fishActive = (CFG.fish.on or CFG.misc.index) and not (CFG.fast.on or CFG.misc.index)
                and not State.seaAtSea and not State.teleporting and not gateLocked() and not (CFG.farm.on and State.mode == "train")
                and not (CFG.train.auto and not CFG.farm.on)
            if fishActive and not inFrozen() then
                local ch = LP.Character
                if State.mode ~= "train" then
                    if ch and ch:GetAttribute("Training") == true and not CFG.farm.on then
                        fireSafe("StopTraining")
                    end
                    local m = CastM
                    local busy = m and m.busy and m.busy() == true
                    local pos = ch and ch:GetPivot().Position
                    if not busy and pos and not inZone(pos) and now - lastTeleport > 3 then
                        lastTeleport = now
                        pcall(function() ch:PivotTo(CFrame.new(zonePos())) end)
                    end
                end
            end

            if CFG.equip.on and now - lastEquip >= CFG.equip.interval then
                lastEquip = now
                fireSafe("FillPen")
            end

            -- 世界 / 传奇：自动出售按稀有度逐个卖（没有批量数量概念）；冰冻深渊在 frozenTick 里走传送卖出
            if CFG.sell.on and CFG.sell.mask ~= 0 and not inFrozen() and now - lastSell >= CFG.sell.interval then
                lastSell = now
                local okS, sold = pcall(sellScan, 9999)
                if okS and type(sold) == "number" then State.sold = State.sold + sold end
            end

            if now - lastBuy >= (CFG.buy.every or 1.5) then
                lastBuy = now
                if CFG.buy.rod then pcall(buyRod) end
                if CFG.buy.bar then pcall(buyBar) end
                if CFG.buy.bait then pcall(buyBait) end
                if CFG.buy.trails then pcall(buyTrails) end
                if CFG.buy.pen then pcall(buyPen, now) end
            end
        end, debug.traceback)
        if not ok then State.err = tb(err) end
        task.wait(0.15)
    end
end)

-- 独立刷新线程：避免与 Net 调用共享线程导致 Instance capability 错误
task.spawn(function()
    while alive and genv.__AFK_GEN == myGen do
        local ok, err = xpcall(refreshUI, debug.traceback)
        if not ok then State.err = tb(err) end
        task.wait(0.2)
    end
end)

local restoredSlots = uninstallPhaseHook()
installFrozenHook()
installNetInvokeTrip()
installAntiAfk()
applyNetRange()
fastFishLoop()
SGHOST.loop()
setActive(loc())
buildingSet = true
switchSet(loc())
buildingSet = false

genv.AFK_SUITE = {
    cfg = CFG, sets = SETS, state = State, gui = gui, win = win,
    activeSet = function() return activeKey end,
    viewSet = function() return viewKey end,
    switchSet = function(k) switchSet(k) end,
    destroy = function()
        alive = false
        pcall(sweepGuis)   -- 先收掉所有 AFK_SUITE_GUI（含历史残留）；这一步不碰 Net，不受 capability 影响
        genv.__AFK_FAST_ON = false
        genv.__AFK_FAST_NET = false
        pcall(function() fastFishStop() end)
        pcall(uninstallPhaseHook)
        pcall(applyNetRange)  -- 还原井范围
        -- v3.7：停用脚本时把游戏自带 AutoSell 清成 OFF（保证不用脚本时不会自动卖宠）
        pcall(function() (genv.__AFK_NET_FIRE_ORIG or Net.fire)("SetSetting", "AutoSell", "") end)
        task.wait(0.05)
        if netReachOrig and Config and Config.Frozen then pcall(function() Config.Frozen.Reach = netReachOrig end) end
        if genv.__AFK_NET_ORIG then pcall(function() Net.invoke = genv.__AFK_NET_ORIG end) end
        if antiAfkConn then pcall(function() antiAfkConn:Disconnect() end); antiAfkConn = nil end
        if genv.__AFK_NET_FIRE_ORIG then pcall(function() Net.fire = genv.__AFK_NET_FIRE_ORIG end); genv.__AFK_NET_FIRE_ORIG = nil end
        -- 还原 Frozen.doNet 原函数并清掉钩子记录，便于下次挂载重新识别
        local FR = genv.__AFK_FROZEN
        if type(FR) == "table" and FR.holder and FR.orig and FR.slot then
            pcall(function() setUp(FR.holder, FR.slot, FR.orig) end)
        end
        genv.__AFK_FROZEN = nil
        task.wait(0.05)   -- 上面对 Net 的调用会限制本恢复步的 Instance 访问，让出一帧再销毁
        pcall(function() gui.Enabled = false end)
        pcall(function() gui:Destroy() end)
        pcall(function() if gui.Parent then gui.Parent = nil end end)
        for _ = 1, 3 do
            if pcall(sweepGuis) then break end
            task.wait(0.05)
        end
        genv.AFK_SUITE = nil
    end,
    actions = {
        sellNow = function() return (not inFrozen()) and sellScan(9999) or nil end,
        sellAll = function() return oneClickSell() end,
        equipBest = function() fireSafe("FillPen") end,
        tapNow = tap,
        setSkipNow = setSkipped,
        hasTapFn = function() return tapFn ~= nil, skipFn ~= nil end,
        bubblePop = popBubbles,
        hatchNow = hatchTick,
        frozenSell = function() return frozenSellTrip() end,
        frozenSellTrip = frozenSellTrip,
        switchTo = switchTo,
        teleport = function() return switchTo(viewKey) end,
        switchSet = function(k) switchSet(k) end,
        switchPage = switchPage,
        hook = function() return State.hook end,
        netHook = function() return State.netHook end,
        uninstallPhaseHook = function() return uninstallPhaseHook() end,
        fastFishStop = function() fastFishStop() end,
        allOff = function() allOff() end,
        afkPoke = function() local ok = antiAfkPoke(); State.afkPokes = (State.afkPokes or 0) + 1; State.afkPokeRes = ok and "ok" or "fail"; return ok, State.afkPokes end,
        antiAfk = function() return true, State.afkPokes or 0, State.afkBlocked or 0, antiAfkFireHooked, antiAfkConn ~= nil, VU ~= nil end,
        gate = function() return gateLocked(), gatePowerNow() / 1e18, gateQiNeed(), tostring(CFG.misc.gate), tostring(CFG.misc.gateQi), tostring(LP:GetAttribute("Prestige")), tostring(LP:GetAttribute("World")), tostring(activeKey) end,
        netRange = applyNetRange,
        -- v3.5 遗物密室
        frozenSanctInfo = function()
            local G = SETS.frozen.frozen
            return { mode = tonumber(G.sanctMode) or 0, every = tonumber(G.sanctEvery) or 5, phase = State.sanctPhase or "hole",
                phaseN = State.sanctPhaseN or 0, nets = State.sanctNets or 0, holeNets = State.sanctHoleNets or 0,
                poolOpen = State.sanctPoolOpen, msg = State.sanctMsg or "", leviAt = State.leviAt or 0, leviCaught = State.leviCaught or 0,
                traveling = SANCT.busy(), trips = State.sanctTrips or 0, lastMsg = State.lastMsg }
        end,
        frozenSanctSet = function(mode, every)
            local G = SETS.frozen.frozen
            if mode ~= nil then G.sanctMode = math.clamp(math.floor(tonumber(mode) or 0), 0, 2) end
            if every ~= nil then G.sanctEvery = math.clamp(math.floor(tonumber(every) or 5), 1, 20) end
            local m = tonumber(G.sanctMode) or 0
            if m == 0 then State.sanctPhase = "hole"; State.sanctPhaseN = 0; State.leviAt = 0 end
            if m == 2 then State.sanctPhase = "sanct" end
            saveCfg(); pcall(refreshUI)
            return m, tonumber(G.sanctEvery) or 5
        end,
        -- v3.1u 海钓
        seaGoOut = function() return seaGoOut() end,
        seaGoShore = function(alsoOff) return seaGoShore(alsoOff) end,
        seaOff = function() return seaOff() end,
        seaSwapBest = function() return seaSwapBest() end,
        seaTick = function() seaTick(os.clock()) end,
        seaRides = seaRides,
        seaNow = seaNow,
        seaFastTry = function() return seaFastTry(os.clock()) end,
        seaAbortCast = seaAbortCast,
        -- v3.1v 钓区传送
        zoneApply = function() zoneApplyFirst(); return State.zoneTarget, State.zonePower end,
        zoneFold = function() if zoneFold then zoneFold() end; return zoneCard and zoneCard.Size.Y.Offset or -1, zoneListHolder and zoneListHolder.Visible end,
        zoneInfo = function()
            local sel = zoneSelectedList()
            local names = {}
            for _, it in ipairs(sel) do names[#names + 1] = tostring(it.id) end
            return { on = CFG.zone.on == true, mask = tonumber(CFG.zone.mask) or 0, selected = table.concat(names, ","),
                target = State.zoneTarget, power = State.zonePower, done = State.zoneDone, need = State.zoneNeed,
                switches = State.zoneSwitches, msg = State.zoneMsg, cardH = zoneCard and zoneCard.Size.Y.Offset or -1,
                listVisible = zoneListHolder and zoneListHolder.Visible or false }
        end,
        -- v3.1y 海钓 · 海域传送
        seaZoneApply = function() SZONE.applyFirst(); return State.seaZoneTarget, State.seaZoneX end,
        seaZoneFold = function() if seaZoneFold then seaZoneFold() end; return seaZoneCard and seaZoneCard.Size.Y.Offset or -1, seaZoneListHolder and seaZoneListHolder.Visible end,
        seaZoneGoto = function(id)
            local now = os.clock()
            for _, it in ipairs(SZONE.bands(now)) do
                if it.id == id then SZONE.applyTo(it, now); return State.seaZoneTarget, State.seaZoneX end
            end
            return nil
        end,
        seaZoneInfo = function()
            local sel = SZONE.selected()
            local names = {}
            for _, it in ipairs(sel) do names[#names + 1] = tostring(it.id) end
            return { on = CFG.sea.zoneOn == true, mask = tonumber(CFG.sea.zoneMask) or 0, selected = table.concat(names, ","),
                target = State.seaZoneTarget, x = State.seaZoneX, done = State.seaZoneDone, need = State.seaZoneNeed,
                switches = State.seaZoneSwitches, msg = State.seaZoneMsg, cardH = seaZoneCard and seaZoneCard.Size.Y.Offset or -1,
                listVisible = seaZoneListHolder and seaZoneListHolder.Visible or false, bands = #SZONE.bands() }
        end,
        seaInfo = function()
            local ch, atSea, riding = seaNow()
            local far, margin, dist, need = false, 0, 0, 0
            if ch then far, margin, dist, need = seaFarCalc(ch) end
            return { atSea = atSea, riding = riding, far = far, margin = margin, dist = dist, need = need,
                state = State.seaState, msg = State.seaMsg, catches = State.seaCatches, casts = State.seaCasts,
                fastCount = State.seaFastCount, fastFails = State.seaFastFails, farFixes = State.seaFarFixes,
                afkResumes = State.seaAfkResumes, stuckFixes = State.seaStuckFixes, shoreTrips = State.seaShoreTrips,
                last = State.seaLast, cycleCount = seaT.cycleCount }
        end,
        -- v3.1z 自动补图鉴（海钓版）
        idxSeaInfo = function()
            local ch, atSea, riding = seaNow()
            local far, margin, dist, needD = false, 0, 0, 0
            if ch then far, margin, dist, needD = seaFarCalc(ch) end
            return { on = CFG.misc.index == true, active = State.idxSeaOn == true, target = State.idxSeaTarget,
                x = State.idxSeaX, done = State.idxSeaDone, need = State.idxSeaNeed, switches = State.idxSeaSwitches,
                far = far, farWraps = SIDX.farWraps or 0, maxX = State.idxSeaMaxX, reach = State.idxSeaReach,
                missing = State.idxSeaMissing, msg = State.idxSeaMsg, idxMsg = State.idxMsg,
                atSea = atSea, riding = riding, got = State.idxGot, total = State.idxTotal,
                posX = ch and ch:FindFirstChild("HumanoidRootPart") and ch.HumanoidRootPart.Position.X or 0,
                bands = #SZONE.bands(), rotate = CFG.misc.rotate, fastCount = State.seaFastCount,
                caught = tonumber(LP:GetAttribute("Caught")) or 0, err = State.err }
        end,
        -- v3.2 幽灵之海
        ghostInfo = function()
            local G = SETS.ghost.ghost
            local st = SGHOST.st
            local parts = {}
            for id, n in pairs(st.byId or {}) do parts[#parts + 1] = tostring(id) .. "x" .. tostring(n) end
            table.sort(parts)
            return { on = G.on == true, inSea = SGHOST.inSea(), state = st.state, active = st.active == true,
                ok = st.ok, fail = st.fail, gold = st.gold, cycles = st.cycles, activeTime = st.activeTime,
                avg = SGHOST.avg(), goldPerHour = SGHOST.goldPerHour(), catchPerHour = SGHOST.catchesPerHour(),
                runOk = st.runOk, runFail = st.runFail, runGold = st.runGold, maxCatches = G.maxCatches,
                stopLegend = G.stopLegend == true, autoEnter = G.autoEnter == true, autoLeave = G.autoLeave == true,
                notify = G.notify == true, resumeDelay = G.resumeDelay, resumeAt = st.resumeAt, lastStop = st.lastStop,
                lastHit = st.lastHit, lastTier = st.lastTier, lastCycle = st.lastCycle, lastGold = st.lastGold,
                enters = st.enters, leaves = st.leaves, drops = table.concat(parts, ","), err = st.err,
                petOn = G.petOn == true, petEvery = G.petEvery, petTries = st.petTries, petEquips = st.petEquips,
                hatchOn = SETS.ghost.hatch and SETS.ghost.hatch.on == true, hatchReady = State.hatchReady, hatchTotal = State.hatchTotal, hatched = State.hatched }
        end,
        ghostSet = function(k, v)
            local G = SETS.ghost.ghost
            if G[k] ~= nil then G[k] = v; saveCfg(); pcall(refreshUI); return true end
            return false
        end,
        ghostStart = function(maxN)
            local G = SETS.ghost.ghost
            if maxN then G.maxCatches = tonumber(maxN) or G.maxCatches end
            G.on = true
            SGHOST.st.resumeAt = 0
            SGHOST.st.lastStop = ""
            saveCfg(); pcall(refreshUI)
            return true
        end,
        ghostStop = function(reason) SGHOST.pause(reason or "manual"); return true end,
        ghostEnter = function() return SGHOST.enter() end,
        ghostLeave = function() return SGHOST.leave() end,
        ghostReset = function() SGHOST.reset(); return true end,
        ghostResetDrops = function() SGHOST.resetDrops(); return true end,
        ghostPetSet = function(on, every)
            local G = SETS.ghost.ghost
            if on ~= nil then G.petOn = on == true end
            if every ~= nil then G.petEvery = math.clamp(math.floor(tonumber(every) or 2), 1, 30) end
            saveCfg(); pcall(refreshUI); return true
        end,
        ghostHatchSet = function(on)
            if SETS.ghost.hatch then SETS.ghost.hatch.on = on == true; saveCfg(); pcall(refreshUI); return true end
            return false
        end,
        ghostStats = function()
            local st = SGHOST.st
            local rows = {}
            for id, row in pairs(ghostStatRows or {}) do rows[#rows + 1] = { id = id, name = row.name, tier = row.tier, num = row.num.Text, pct = row.pct.Text } end
            table.sort(rows, function(a, b) return a.id < b.id end)
            return { sum = ghostSumLb and ghostSumLb.Text or "", eff = ghostEffLb and ghostEffLb.Text or "", rows = rows }
        end,
    },
}

print("[AFK_SUITE] mounted v3.8:", #win:GetChildren(), "children; set=" .. tostring(viewKey) .. "; phase_restored=" .. tostring(restoredSlots) .. "; hook=" .. tostring(State.hook) .. "; netHook=" .. tostring(State.netHook) .. "; range=" .. tostring(State.netRange))

--[[ AFK SUITE v3.1 · 三地图专属功能套 · 侧边栏皮肤 · 寻找神秘动物的鱼！ ]]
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
local SET_KEYS = { "world", "legend", "frozen" }
local SET_NAME = { world = "主世界", legend = "传奇之海", frozen = "冰冻深渊" }

local function newSet()
    return {
        sell = { on = true, mask = 63, interval = 5, batch = 100 },
        equip = { on = true, interval = 1 },
        skip = { on = false },
        fish = { on = false, perfectAt = 0.985, aimFallback = 1.08 },
        fast = { on = false, anim = false, bubble = true },
        store = { on = true },
        luck = { on = true, priority = { "NeptunePearl", "RainbowWorm" } },
        buy = { rod = true, bar = true, bait = true, trails = true, pen = true, baitKeep = 500, every = 1.5 },
        train = { auto = false, double = true },
        hatch = { on = true },
        farm = { on = false, catches = 25, trainFor = 30 },
        frozen = { net = true, netGap = 3.3, drill = false, drillTarget = 2, fastNet = true, placeRelics = true, wideRange = true, hire = true },
        misc = { index = false, rebirth = true, rotate = 20, gate = true, gateQi = 2, antiAfk = true },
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
    s.frozen = { net = true, netGap = 3.3, drill = false, drillTarget = 2, fastNet = true, placeRelics = true, wideRange = true, hire = true }
end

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
end
-- v3.1t：防挂机内置常开，S.misc.antiAfk 不再作为开关（仅保留字段兼容旧配置）
for _, sk in ipairs(SET_KEYS) do
    local S = SETS[sk]
    S.skip.on = false
    S.fast.anim = false
    S.misc.antiAfk = true
end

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
label(side, "神秘动物的鱼 · v3.1", 9, T.dim, false, { Position = UDim2.fromOffset(46, 25), Size = UDim2.fromOffset(98, 12), ZIndex = 3 })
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
local PAGE_TITLE = { home = "首页", fish = "钓鱼", sell = "出售", up = "升级", train = "训练", misc = "杂项", net = "撒网", drill = "钻机" }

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

label(side, "v3.1 · 三地图功能套", 9, T.dim, false, { Position = UDim2.fromOffset(12, WIN_H - 22), Size = UDim2.fromOffset(130, 14), ZIndex = 3 })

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
    afkPokes = 0, afkBlocked = 0 }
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
    local cw = 140
    local function wchip(text, idx, key)
        local b = mk("TextButton", c, { Size = UDim2.fromOffset(cw, 30), Position = UDim2.fromOffset(14 + (idx - 1) * (cw + 8), 44), BackgroundColor3 = T.card2, Text = "", AutoButtonColor = false, BorderSizePixel = 0, ZIndex = 5 })
        corner(b, 9); stroke(b, T.purple, 0.65, 1)
        local gr = mk("UIGradient", b, { Color = ColorSequence.new(T.purple, T.pink), Enabled = false })
        local lb = label(b, text, 12, T.dim, true, { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 6 })
        b.Activated:Connect(function() switchSet(key) end)
        chips[key] = { btn = b, lb = lb, gr = gr }
    end
    wchip("主世界", 1, "world"); wchip("传奇之海", 2, "legend"); wchip("冰冻深渊", 3, "frozen")
    local teleBtn = pillBtn(c, 14, 82, 462, 32, "🚀 传送到「主世界」", function()
        local a = genv.AFK_SUITE
        if a and a.actions and a.actions.teleport then task.spawn(a.actions.teleport) end
    end, 12)
    local l1 = label(c, "位置 -", 11, T.txt, false, { Position = UDim2.fromOffset(14, 122), Size = UDim2.new(1, -28, 0, 18) })
    local l2 = label(c, "现金 -", 11, T.txt, false, { Position = UDim2.fromOffset(14, 142), Size = UDim2.new(1, -28, 0, 18) })
    local l3 = label(c, "图鉴 -", 11, T.txt, false, { Position = UDim2.fromOffset(14, 162), Size = UDim2.new(1, -28, 0, 18) })
    local l4 = label(c, "状态 idle", 11, T.dim, false, { Position = UDim2.fromOffset(14, 182), Size = UDim2.new(1, -28, 0, 18) })
    local l5 = label(c, "上方三个按钮切换 每个地图专属的功能套 · 点「传送」直达该地图", 10, T.dim, false, { Position = UDim2.fromOffset(14, 206), Size = UDim2.new(1, -28, 0, 16) })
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

buildSet = function(key)
    local S = getSet(key)
    -- 清掉旧控件句柄，刷新线程只认当前套的控件
    equipVal, equipSw, equipSl, fishVal, fishSw, fishLuckVal, storeSw, fastVal, fastSw, fastAnimSw, bubbleSw = nil
    farmVal, farmSw, farmCatchSl, farmTimeSl, sellVal, sellSw, sellRows, oneSellBtn, sellBatchSl, sellIntSl = nil
    buyRodSw, buyBarSw, buyBaitSw, buyTrailSw, buyPenSw, rodSub, barSub, buyNoteLb = nil
    trainVal, trainSw, dblSw, idxVal, idxStatLb, indexSw, rebirthSw, gateSw, gateQiSl, rotateSl, rotateSlSet, hatchSw, hatchVal = nil
    frozenVal, frozenNetSw, frozenSellBtn, fastNetSw, wideRangeSw, relicSw, drillSw, drillSl, drillVal, relicVal, netStatLb, hireSw, hireVal, netGapSl = nil
    homeUI = nil
    cardIndex = 0
    local pgHome = makePage("home")
    buildHome(pgHome, S)
    if key == "frozen" then
        buildNav({ {"home", "🏠", "首页"}, {"net", "🕸️", "撒网"}, {"sell", "💰", "出售"}, {"drill", "⛏️", "钻机"}, {"misc", "🥚", "杂项"} })
        buildFrozenPages(key, S)
    elseif key == "legend" then
        buildNav({ {"home", "🏠", "首页"}, {"fish", "🎣", "钓鱼"}, {"sell", "💰", "出售"}, {"up", "🛒", "升级"}, {"train", "🏋️", "训练"}, {"misc", "🧩", "杂项"} })
        local pgFish = makePage("fish")
        buildEquipCard(pgFish, S); buildFishCard(pgFish, S); buildFastCard(pgFish, S)
        buildSellCards(makePage("sell"), S)
        buildUpPage(makePage("up"), S)
        buildTrainPage(makePage("train"), S)
        buildHatchCard(makePage("misc"), S)
    else
        buildNav({ {"home", "🏠", "首页"}, {"fish", "🎣", "钓鱼"}, {"sell", "💰", "出售"}, {"up", "🛒", "升级"}, {"train", "🏋️", "训练"}, {"misc", "🧩", "杂项"} })
        local pgFish = makePage("fish")
        buildEquipCard(pgFish, S); buildFishCard(pgFish, S); buildFastCard(pgFish, S)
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
        -- 补图鉴 + 自动重生（主世界专属）
        do
            local c; c, _, idxVal = card(pgMisc, "🧩", "杂项 · 自动补图鉴 / 重生", 316, "功能1")
            local featBtn = pillBtn(c, 14, 42, 150, 26, "① 补图鉴 + 自动重生", function()
                S.misc.index, S.misc.rebirth = true, true
                S.misc.rotate = 25
                if rotateSlSet then pcall(rotateSlSet, 25) end
                S.train.double = true
                saveCfg()
                State.lastMsg = "已开启 补图鉴 + 自动重生"
                switchSet("world")
                if refreshUI then pcall(refreshUI) end
            end, 11)
            indexSw = toggle(c, TX, 74, S.misc.index, function(v) S.misc.index = v; saveCfg(); refreshUI() end)
            rowText(c, 74, "自动补满图鉴", "按当前地图各区域的鱼换落点（施放力量）自动钓未解锁种类", 380)
            rebirthSw = toggle(c, TX, 108, S.misc.rebirth, function(v) S.misc.rebirth = v; saveCfg() end)
            rowText(c, 108, "达标自动重生", "图鉴达标(Prestige Ready)时自动 Prestige，保留最好的鱼", 380)
            idxStatLb = label(c, "当前地图图鉴 -", 11, T.accent, true, { Position = UDim2.fromOffset(14, 144), Size = UDim2.new(1, -28, 0, 18) })
            gateSw = toggle(c, TX, 178, S.misc.gate, function(v) S.misc.gate = v; saveCfg(); refreshUI() end)
            rowText(c, 178, "重生后力量判定", "Prestige 后力量低于门槛：暂停钓鱼/图鉴，自动训练+点 2x 气泡，达标自动恢复", 380)
            gateQiSl = slider(c, 212, "所需气能量（Qi = 10^18）", 1, 100, tonumber(S.misc.gateQi) or 2, function(v) return tostring(v) .. " Qi" end, function(v) S.misc.gateQi = v; saveCfg(); refreshUI() end)
            rotateSl, rotateSlSet = slider(c, 258, "每区抛竿次数（抛满自动换区）", 1, 100, tonumber(S.misc.rotate) or 25, function(v) return v .. " 杆" end, function(v) S.misc.rotate = v; saveCfg() end)
        end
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
    local ch = LP.Character
    if not ch then return "retry" end
    local cp = tonumber(LP:GetAttribute("CastPower")) or 1
    -- 补图鉴时以图鉴算出的落点力量为准，不依赖 attribute 回传的时序
    if CFG.misc.index and type(State.idxPower) == "number" then cp = State.idxPower end
    local inz = false
    pcall(function() inz = inZone(ch:GetPivot().Position) end)
    if not inz then pcall(function() m.goFish() end); task.wait(0.20) end
    if not (CFG.fast.on or CFG.misc.index) or inFrozen() or State.teleporting or gateLocked() then return "stop" end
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
        while alive do
            local ok, err = xpcall(function()
                local m = castModule()
                local want = (CFG.fast.on or CFG.misc.index) and not inFrozen() and not State.teleporting and not gateLocked()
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
    local want = ""
    if CFG.sell.on and CFG.sell.mask ~= 0 then
        local k = maskPrefix(CFG.sell.mask)
        want = k > 0 and (Config.AutoSellLevels[k] or "") or ""
    end
    if want ~= autoSellApplied then
        autoSellApplied = want
        fireSafe("SetSetting", "AutoSell", want)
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
            if bd and not bd.Exclusive then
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
    if not CFG.hatch.on then return end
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
    if not CFG.fast.bubble or now - lastBubblePop < 0.1 then return end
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
        if w then pcall(function() ch:PivotTo(CFrame.new(w.Position + Vector3.new(0, 2.5, 0))) end) end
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
    local origInvoke = Net.invoke
    if type(origInvoke) ~= "function" then return end
    local ok = pcall(function()
        Net.invoke = function(a1, a2, ...)
            if a1 == "Frozen" and a2 == "Net" and inFrozen() and CFG.frozen and CFG.frozen.wideRange then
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
    if CFG.frozen.net and st.Hole and now - lastNet >= netGap then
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
            local okN = pcall(function() return Net.invoke("Frozen", "Net", tonumber(st.Drill) or 1) end)
            task.wait()
            if okN then State.lastMsg = "撒网" end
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
local function prestigeTick(now)
    if not CFG.misc.rebirth or now - idx.lastPrestige < 6 then return end
    idx.lastPrestige = now
    local ok, r1, info = pcall(function() return Net.invoke("Prestige", "info") end)
    if not ok then return end
    if type(r1) == "table" then info = r1 end
    if type(info) ~= "table" then return end
    idx.info = info
    State.prestige = tostring(info.Got or 0) .. "/" .. tostring(info.Need or 0)
    State.prestigePct = tonumber(info.Percent) or 0
    if info.Ready and not info.Busy then
        local picks = {}
        local keep = math.min(tonumber(info.KeepBest) or 10, #(info.Choices or {}))
        for i = 1, keep do local c = info.Choices[i]; if c and c.Id then picks[#picks + 1] = c.Id end end
        local okG, g1, g2 = pcall(function() return Net.invoke("Prestige", "go", picks) end)
        task.wait(0.4)
        if okG and g1 then
            local lvl = type(g2) == "table" and g2.Level or "?"
            State.lastMsg = "已重生 P" .. tostring(lvl)
            idx.target, idx.power, idx.lastGot, idx.powerBase = nil, nil, nil, nil
            idx.tried = {}; State.idxPower = nil
            idx.lastPrestige = now
        elseif type(g1) == "string" then
            State.lastMsg = "重生失败:" .. g1:sub(1, 24)
        end
    end
end
local function indexTick(now)
    if not CFG.misc.index then
        if idx.target then idx.target = nil; idx.power = nil; State.idxPower = nil; State.idxMsg = nil end
        return
    end
    if inFrozen() then State.idxMsg = "冰冻深渊内不适用"; return end
    if gateLocked() then State.idxMsg = gateMsg(); State.idxPower = nil; return end
    if State.mode == "train" then return end
    if now - idx.t < 0.5 then return end
    idx.t = now
    local st = indexStats(); if not st then return end
    State.idxGot, State.idxTotal, State.idxMissing = st.got, st.total, st.missing
    -- 力量变了(Prestige 后) → 重新绑定落点
    local pb = curPowerAttr()
    if idx.powerBase ~= pb then
        idx.powerBase = pb; idx.power = nil; idx.target = nil; State.idxPower = nil
        local UI = getUI(); if UI and UI.biomeAtDistance then pcall(UI.biomeAtDistance, 0) end
    end
    if idx.lastGot and st.got > idx.lastGot then State.lastMsg = "图鉴 +" .. (st.got - idx.lastGot) end
    idx.lastGot = st.got
    local cur, curPos
    for i, it in ipairs(st.list) do if it.id == idx.target then cur = it; curPos = i end end
    local caughtNow = tonumber(LP:GetAttribute("Caught")) or 0
    if idx.lastCaught and caughtNow < idx.lastCaught then
        idx.catAt = caughtNow; idx.target = nil; idx.power = nil; State.idxPower = nil
    end
    idx.lastCaught = caughtNow
    -- 每个区域固定抛 25 次，抛满自动切到列表里的下一个缺鱼区域（按区域顺序轮）
    local ROT_N = 25
    local rotN = math.max(1, math.min(tonumber(CFG.misc.rotate) or ROT_N, 100))
    local done = caughtNow - (idx.catAt or caughtNow)
    local wantRotate = (not cur) or cur.n == 0 or (done >= rotN)
    if wantRotate then
        local cands, candAt = {}, {}
        for i, it in ipairs(st.list) do
            if it.n > 0 then
                local p = powerForBiome(it.id)
                if p then cands[#cands + 1] = { it = it, p = p }; candAt[#cands] = i end
            end
        end
        if #cands == 0 then
            idx.target, idx.power = nil, nil; State.idxPower = nil
            State.idxMsg = "本图鉴已集齐/无可达区域"
            if CFG.misc.rebirth then prestigeTick(now) end
            return
        end
        local pick = cands[1]
        if curPos then
            for k = 1, #cands do
                if candAt[k] > curPos then pick = cands[k]; break end
            end
        end
        idx.target, idx.power = pick.it.id, pick.p
        State.idxPower = pick.p
        idx.catAt = caughtNow
        setCastPower(pick.p)
        State.idxMsg = "目标 " .. pick.it.id .. " 剩" .. pick.it.n .. " 力量" .. string.format("%.3f", pick.p) .. " (0/" .. rotN .. ")"
    elseif idx.power then
        State.idxPower = idx.power
        local cp = tonumber(LP:GetAttribute("CastPower")) or -1
        if math.abs(cp - idx.power) > 0.01 then setCastPower(idx.power) end
        if cur then
            State.idxMsg = "目标 " .. cur.id .. " 剩" .. cur.n .. " 力量" .. string.format("%.3f", idx.power) .. " (" .. math.min(rotN, done) .. "/" .. rotN .. ")"
        end
    end
    if CFG.misc.rebirth then prestigeTick(now) end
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
    if inFrozen() then return "frozen" end
    return worldNo() == 2 and "legend" or "world"
end
local LOC_NAME = { world = "主世界", legend = "传奇之海", frozen = "冰冻深渊" }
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
    if equipVal then equipVal.Text = "每 " .. tostring(CFG.equip.interval) .. " 秒" end
    if trainVal then trainVal.Text = CFG.train.auto and (State.autoTrainOn and "Auto·训练中" or "Auto") or (CFG.train.double and "2x" or "Off") end
    if idxVal then idxVal.Text = CFG.misc.index and "ON" or "OFF" end
    if idxStatLb then
        local extra = State.idxMsg or ""
        if State.prestige then extra = (extra ~= "" and (extra .. " · ") or "") .. "重生 " .. State.prestige end
        idxStatLb.Text = "本图鉴 " .. tostring(State.idxGot or "-") .. "/" .. tostring(State.idxTotal or "-") .. (extra ~= "" and (" · " .. extra) or "")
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
    end
    saveCfg()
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
    if not alive then return end
    local ok, err = xpcall(function()
        local m = CastM
        if m == nil then return end
        local aiming = (m.aiming and m.aiming() == true)
        local busy = (m.busy and m.busy() == true)
        State.cast = aiming and "aiming" or (busy and "busy" or "idle")
        local now = os.clock()
        local fishActive = (CFG.fish.on or CFG.misc.index) and not State.teleporting and not gateLocked()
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
    while alive do
        local ok, err = xpcall(function()
            local now = os.clock()
            applyAutoSell()
            popBubbles(now)
            hatchTick(now)
            frozenTick(now)
            farmTick(now)
            trainTick(now)
            indexTick(now)
            homeTick(now)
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
                and not State.teleporting and not gateLocked() and not (CFG.farm.on and State.mode == "train")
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
    while alive do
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
    },
}

print("[AFK_SUITE] mounted v3.1:", #win:GetChildren(), "children; set=" .. tostring(viewKey) .. "; phase_restored=" .. tostring(restoredSlots) .. "; hook=" .. tostring(State.hook) .. "; netHook=" .. tostring(State.netHook) .. "; range=" .. tostring(State.netRange))

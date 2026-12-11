-- egg_panel.lua
-- auto-farm de ovos (AreaEgg_*): voa ate o ovo, pega, volta pra base e entrega.
-- usa so sintaxe comum a lua 5.1+ e luau.

---------------------------------------------------------------- config
local CFG = {
    EGG_PREFIX   = "AreaEgg_",
    PROMPT_NAME  = "CarryAreaEgg",
    DROP_REMOTE  = "Eggs: RequestAreaEggDrop",
    CARRIED_NAME = "CarriedEgg",
    INCOME_ATTRS = { "PerSec", "PerSecond", "IncomePerSec", "Income" },
    SPEEDS       = { 200, 260, 350, 500 },
    PICK_DIST    = 5,     -- studs ate o ovo antes de acionar o prompt
    BASE_DIST    = 5,     -- studs ate a base antes de entregar
    PICK_TRIES   = 4,
    DROP_TRIES   = 6,
    MAX_FAILS    = 3,     -- falhas seguidas ate o auto desligar sozinho
    BLACKLIST_S  = 45,    -- segundos que um ovo que falhou fica de fora
    SCAN_EVERY   = 0.25,
}

local RANK = {
    common = 1, uncommon = 2, rare = 3, epic = 4,
    legendary = 5, mythic = 6, divine = 7, secret = 8,
}

local FILTERS = {
    { label = "min qualquer",  rank = 0 },
    { label = "min rare+",     rank = 3 },
    { label = "min epic+",     rank = 4 },
    { label = "min legendary+", rank = 5 },
    { label = "min mythic+",   rank = 6 },
    { label = "min divine+",   rank = 7 },
    { label = "min secret+",   rank = 8 },
}

---------------------------------------------------------------- servicos
local cloneref = cloneref or function(x) return x end

local function svc(name)
    local ok, s = pcall(function() return game:GetService(name) end)
    if ok and s then return cloneref(s) end
    return nil
end

local Players     = svc("Players")
local RunService  = svc("RunService")
local UIS         = svc("UserInputService")
local VirtualUser = svc("VirtualUser")
local RepStorage  = svc("ReplicatedStorage")
local lp = Players and Players.LocalPlayer
if not lp then
    warn("egg panel: LocalPlayer nao encontrado")
    return
end

local genv = (getgenv and getgenv()) or _G
if genv.EggCleanup then pcall(genv.EggCleanup) end

---------------------------------------------------------------- utils
local alive = true
local conns = {}
local function track(c) conns[#conns + 1] = c return c end

local lastWarn
local function safe(fn)
    return function(...)
        local ok, err = pcall(fn, ...)
        if not ok and err ~= lastWarn then
            lastWarn = err
            warn("egg panel: " .. tostring(err))
        end
    end
end

local function trim0(s)
    if string.find(s, ".", 1, true) then
        s = string.gsub(s, "0+$", "")
        s = string.gsub(s, "%.$", "")
    end
    return s
end

local function fmt(n)
    n = tonumber(n) or 0
    local units = { { 1e12, "T" }, { 1e9, "B" }, { 1e6, "M" }, { 1e3, "K" } }
    for _, u in ipairs(units) do
        if n >= u[1] then
            return trim0(string.format("%.2f", n / u[1])) .. u[2]
        end
    end
    return trim0(string.format("%.2f", n))
end

local function fmtPos(p)
    return string.format("(%.0f, %.0f, %.0f)", p.X, p.Y, p.Z)
end

---------------------------------------------------------------- estado
local state = {
    base = nil, auto = false, esp = false, busy = false,
    minIdx = 1, speedIdx = 1,
    delivered = 0, income = 0, fails = 0,
    runId = 0, eggs = {}, blacklist = {}, carryInfo = nil,
}

-- widgets (preenchidos em buildGui)
local gui, infoLbl, titleLbl, listFrame
local autoBtn, baseBtn, espBtn, minBtn, velBtn
local cleanup

local function cancelled(id)
    return (not alive) or state.runId ~= id
end

local function setInfo(t)
    if alive and infoLbl and infoLbl.Text ~= t then infoLbl.Text = t end
end

local function updateTitle()
    if alive and titleLbl then
        local t = string.format("egg panel | %d ovos | +%s/s", state.delivered, fmt(state.income))
        if titleLbl.Text ~= t then titleLbl.Text = t end
    end
end

local COL = {
    bg    = Color3.fromRGB(22, 22, 27),
    bar   = Color3.fromRGB(32, 32, 39),
    btn   = Color3.fromRGB(46, 46, 56),
    on    = Color3.fromRGB(44, 120, 88),
    row   = Color3.fromRGB(33, 33, 40),
    text  = Color3.fromRGB(235, 235, 240),
    muted = Color3.fromRGB(150, 150, 162),
}

local RCOL = {
    common    = Color3.fromRGB(190, 190, 195),
    uncommon  = Color3.fromRGB(110, 200, 120),
    rare      = Color3.fromRGB(80, 150, 255),
    epic      = Color3.fromRGB(175, 105, 255),
    legendary = Color3.fromRGB(255, 170, 50),
    mythic    = Color3.fromRGB(255, 85, 125),
    divine    = Color3.fromRGB(255, 230, 130),
    secret    = Color3.fromRGB(120, 235, 235),
}
local function rarityColor(r)
    return RCOL[string.lower(r or "")] or COL.muted
end

local function refreshButtons()
    if not alive then return end
    if autoBtn then
        autoBtn.Text = state.auto and "auto: on" or "auto: off"
        autoBtn.BackgroundColor3 = state.auto and COL.on or COL.btn
    end
    if espBtn then
        espBtn.Text = state.esp and "esp: on" or "esp: off"
        espBtn.BackgroundColor3 = state.esp and COL.on or COL.btn
    end
    if minBtn then minBtn.Text = FILTERS[state.minIdx].label end
    if velBtn then velBtn.Text = "vel " .. CFG.SPEEDS[state.speedIdx] end
end

local function filterSuffix()
    if state.minIdx > 1 then return " (" .. FILTERS[state.minIdx].label .. ")" end
    return ""
end

---------------------------------------------------------------- personagem
local function getRoot()
    local c = lp.Character
    return c and c:FindFirstChild("HumanoidRootPart")
end

local function getHum()
    local c = lp.Character
    return c and c:FindFirstChildOfClass("Humanoid")
end

local function carriedModel()
    local c = lp.Character
    if not c then return nil end
    local m = c:FindFirstChild(CFG.CARRIED_NAME)
    if m then return m end
    for _, ch in ipairs(c:GetChildren()) do
        if string.find(string.lower(ch.Name), "carried", 1, true) then return ch end
    end
    return nil
end

---------------------------------------------------------------- ovos
local function eggAlive(egg)
    return egg ~= nil and egg.Parent == workspace
end

local function parseEgg(egg)
    local info = { egg = egg, name = egg.Name }
    local area, slot = string.match(info.name, "^" .. CFG.EGG_PREFIX .. "%d+_(.-)_Slot_(%d+)$")
    info.area = area or "?"
    info.slot = tonumber(slot) or 0

    local vis
    for _, c in ipairs(egg:GetChildren()) do
        if c:IsA("Model") then vis = c break end
    end
    info.rname = vis and vis.Name or info.name

    local attrs = egg:GetAttributes() or {}
    local rar = type(attrs.Rarity) == "string" and attrs.Rarity or string.match(info.rname, "^(%a+)")
    info.rarity = rar or "?"
    info.rank = RANK[string.lower(info.rarity)] or 0
    info.label = (string.gsub(info.rname, "_", " "))

    info.income = 0
    for _, k in ipairs(CFG.INCOME_ATTRS) do
        if type(attrs[k]) == "number" then info.income = attrs[k] break end
    end

    local part = egg.PrimaryPart or egg:FindFirstChild("EggPart") or egg:FindFirstChildWhichIsA("BasePart", true)
    if not part then return nil end
    info.part = part
    info.pos = part.Position
    info.prompt = part:FindFirstChild(CFG.PROMPT_NAME)
        or part:FindFirstChildWhichIsA("ProximityPrompt", true)
        or egg:FindFirstChildWhichIsA("ProximityPrompt", true)
    return info
end

local function scanEggs()
    local list = {}
    local root = getRoot()
    local rp = root and root.Position
    local ok, kids = pcall(function() return workspace:GetChildren() end)
    if not ok then return list end
    local plen = #CFG.EGG_PREFIX
    for _, o in ipairs(kids) do
        if string.sub(o.Name, 1, plen) == CFG.EGG_PREFIX then
            local ok2, info = pcall(parseEgg, o)
            if ok2 and info then
                info.dist = rp and (info.pos - rp).Magnitude or 0
                list[#list + 1] = info
            end
        end
    end
    return list
end

-- ordem da lista: raridade, renda, nome (estavel)
local function byValue(a, b)
    if a.rank ~= b.rank then return a.rank > b.rank end
    if a.income ~= b.income then return a.income > b.income end
    return a.name < b.name
end

-- ordem de escolha: raridade, renda, mais perto
local function better(a, b)
    if a.rank ~= b.rank then return a.rank > b.rank end
    if a.income ~= b.income then return a.income > b.income end
    return a.dist < b.dist
end

local function pickBest()
    local t = os.clock()
    local minRank = FILTERS[state.minIdx].rank
    local best
    for _, e in ipairs(state.eggs) do
        local bl = state.blacklist[e.egg]
        if e.rank >= minRank and (not bl or bl <= t) and eggAlive(e.egg) then
            if not best or better(e, best) then best = e end
        end
    end
    return best
end

---------------------------------------------------------------- voo
local ZERO = Vector3.new(0, 0, 0)
local flight = { bv = nil, conn = nil, saved = {} }

local function noclipOn()
    if flight.conn or not RunService then return end
    flight.conn = RunService.Stepped:Connect(function()
        pcall(function()
            local ch = lp.Character
            if not ch then return end
            for _, p in ipairs(ch:GetDescendants()) do
                if p:IsA("BasePart") and p.CanCollide then
                    flight.saved[p] = true
                    p.CanCollide = false
                end
            end
        end)
    end)
end

local function noclipOff()
    if flight.conn then
        pcall(function() flight.conn:Disconnect() end)
        flight.conn = nil
    end
    for p in pairs(flight.saved) do
        pcall(function() if p.Parent then p.CanCollide = true end end)
    end
    flight.saved = {}
end

local function ensureBV(root)
    local bv = flight.bv
    if bv and bv.Parent == root then return bv end
    if bv then pcall(function() bv:Destroy() end) end
    bv = Instance.new("BodyVelocity")
    bv.MaxForce = Vector3.new(math.huge, math.huge, math.huge)
    bv.P = 10000
    bv.Velocity = ZERO
    bv.Parent = root
    flight.bv = bv
    return bv
end

local function setVel(v)
    if flight.bv then flight.bv.Velocity = v end
end

local function flightBegin()
    local root = getRoot()
    if not root then return nil end
    ensureBV(root)
    local hum = getHum()
    if hum then hum.PlatformStand = true end
    noclipOn()
    return root
end

local function flightEnd()
    if flight.bv then
        pcall(function() flight.bv:Destroy() end)
        flight.bv = nil
    end
    local hum = getHum()
    if hum then pcall(function() hum.PlatformStand = false end) end
    noclipOff()
end

-- "arrived" | "cancel" | "abort" | "nochar" | "timeout"
local function flyTo(id, getTarget, stopDist, abortFn)
    local root = flightBegin()
    if not root then return "nochar" end
    local last = os.clock()
    local t0 = getTarget()
    if not t0 then return "abort" end
    local spd0 = CFG.SPEEDS[state.speedIdx]
    local deadline = last + 12 + (t0 - root.Position).Magnitude / (spd0 * 0.4)
    while true do
        task.wait()
        if cancelled(id) then return "cancel" end
        root = getRoot()
        if not root then return "nochar" end
        ensureBV(root)
        if abortFn and abortFn() then setVel(ZERO) return "abort" end
        local tgt = getTarget()
        if not tgt then setVel(ZERO) return "abort" end
        local nowT = os.clock()
        local dt = math.min(math.max(nowT - last, 1 / 240), 0.1)
        last = nowT
        local delta = tgt - root.Position
        local d = delta.Magnitude
        if d <= stopDist then setVel(ZERO) return "arrived" end
        if nowT > deadline then setVel(ZERO) return "timeout" end
        setVel(delta.Unit * math.min(CFG.SPEEDS[state.speedIdx], d / dt))
    end
end

---------------------------------------------------------------- pegar / entregar
local function firePrompt(p)
    if not p then return false end
    pcall(function() p.HoldDuration = 0 end)
    if fireproximityprompt then
        if pcall(fireproximityprompt, p) then return true end
    end
    return pcall(function()
        p:InputHoldBegin()
        task.wait(0.1)
        p:InputHoldEnd()
    end)
end

-- "ok" | "gone" | "pickfail" | "cancel"
local function doPickup(id, info)
    if not info.prompt then return "pickfail" end
    for _ = 1, CFG.PICK_TRIES do
        if not eggAlive(info.egg) then
            if carriedModel() then return "ok" end
            return "gone"
        end
        firePrompt(info.prompt)
        task.wait(0.3)
        if cancelled(id) then return "cancel" end
        if carriedModel() then return "ok" end
    end
    if not eggAlive(info.egg) then return "gone" end
    return "pickfail"
end

local dropRF
local function dropRemote()
    if dropRF and dropRF.Parent then return dropRF end
    dropRF = RepStorage and RepStorage:FindFirstChild(CFG.DROP_REMOTE, true)
    return dropRF
end

-- "ok" | "dropfail" | "noremote" | "cancel"
local function deliver(id)
    local rf = dropRemote()
    if not rf then return "noremote" end
    for _ = 1, CFG.DROP_TRIES do
        if cancelled(id) then return "cancel" end
        local ok, res = pcall(function() return rf:InvokeServer() end)
        if ok and (res == true or (res ~= false and not carriedModel())) then return "ok" end
        task.wait(0.35)
    end
    return "dropfail"
end

-- uma viagem completa. info pode ser nil se ja estiver carregando um ovo.
local function cycle(id, info)
    local res
    if not carriedModel() then
        if not info then return "none" end
        setInfo("indo: " .. info.label)
        res = flyTo(id, function() return info.part.Position end, CFG.PICK_DIST,
            function() return not eggAlive(info.egg) end)
        if res == "cancel" then return "cancel" end
        if res == "abort" then return "gone" end
        if res == "nochar" then return "nochar" end
        if res ~= "arrived" then return "timeout" end
        setInfo("pegando: " .. info.label)
        res = doPickup(id, info)
        if res ~= "ok" then return res end
        state.carryInfo = info
    end
    setInfo("voltando pra base")
    res = flyTo(id, function() return state.base end, CFG.BASE_DIST)
    if res == "cancel" then return "cancel" end
    if res == "nochar" then return "nochar" end
    if res ~= "arrived" then return "timeout" end
    task.wait(0.1)
    if cancelled(id) then return "cancel" end
    setInfo("entregando...")
    res = deliver(id)
    if res == "ok" then
        local ci = state.carryInfo or info
        state.delivered = state.delivered + 1
        state.income = state.income + ((ci and ci.income) or 0)
        state.carryInfo = nil
        setInfo("entregue: " .. ((ci and ci.label) or "ovo"))
        updateTitle()
        return "ok"
    end
    return res
end

---------------------------------------------------------------- jobs
local function stopAll(msg)
    state.runId = state.runId + 1
    state.auto = false
    state.busy = false
    flightEnd()
    refreshButtons()
    if msg then setInfo(msg) end
end

local function autoLoop(id)
    while state.auto and not cancelled(id) do
        local info
        local carrying = carriedModel() ~= nil
        if not carrying then
            state.eggs = scanEggs()
            info = pickBest()
        end
        if carrying or info then
            local r = cycle(id, info)
            if r == "cancel" then return end
            flightEnd()
            if r == "ok" then
                state.fails = 0
            elseif r == "gone" then
                setInfo("ovo sumiu")
            elseif r == "nochar" then
                setInfo("sem personagem")
                task.wait(1)
            else
                state.fails = state.fails + 1
                if info then state.blacklist[info.egg] = os.clock() + CFG.BLACKLIST_S end
                setInfo("falhou (" .. r .. ") " .. state.fails .. "/" .. CFG.MAX_FAILS)
                if state.fails >= CFG.MAX_FAILS then
                    setInfo("auto parou: " .. state.fails .. " falhas seguidas")
                    state.auto = false
                    return
                end
            end
            task.wait(0.15)
        else
            setInfo("sem ovos" .. filterSuffix())
            task.wait(0.5)
        end
    end
end

local function startAuto()
    if not state.base then setInfo("salve a base primeiro") return end
    if state.busy then setInfo("ocupado, aguarde") return end
    state.auto, state.busy, state.fails = true, true, 0
    state.runId = state.runId + 1
    local id = state.runId
    refreshButtons()
    task.spawn(function()
        local ok, err = pcall(autoLoop, id)
        if not ok then
            warn("egg panel: " .. tostring(err))
            setInfo("erro: " .. string.sub(tostring(err), 1, 40))
        end
        if not cancelled(id) then
            state.auto, state.busy = false, false
            flightEnd()
            refreshButtons()
        end
    end)
end

local RESULT_MSG = {
    gone = "ovo sumiu",
    nochar = "sem personagem",
    pickfail = "nao consegui pegar o ovo",
    dropfail = "entrega recusada",
    noremote = "remote de entrega nao achado",
    timeout = "voo demorou demais",
    none = "nada pra fazer",
}

-- uma viagem so (botao "melhor" ou clique numa linha da lista)
local function fetchOnce(info)
    if not state.base then setInfo("salve a base primeiro") return end
    if state.busy then setInfo("ocupado, aguarde") return end
    state.eggs = scanEggs()
    local target = info or pickBest()
    if not target and not carriedModel() then
        setInfo("sem ovos" .. filterSuffix())
        return
    end
    state.busy = true
    state.runId = state.runId + 1
    local id = state.runId
    refreshButtons()
    task.spawn(function()
        local ok, r = pcall(cycle, id, target)
        if cancelled(id) then return end
        flightEnd()
        state.busy = false
        refreshButtons()
        if not ok then
            warn("egg panel: " .. tostring(r))
            setInfo("erro: " .. string.sub(tostring(r), 1, 40))
        elseif r ~= "ok" then
            setInfo(RESULT_MSG[r] or tostring(r))
        end
    end)
end

---------------------------------------------------------------- esp + lista
local espTags = {}
local rows = {}
local ROW_H = 24

local function clearEsp()
    for egg, t in pairs(espTags) do
        pcall(function() t.gui:Destroy() end)
        espTags[egg] = nil
    end
end

local function updateEsp(list)
    if not gui then return end
    local present = {}
    for _, e in ipairs(list) do
        present[e.egg] = true
        local t = espTags[e.egg]
        if not t then
            local bb = Instance.new("BillboardGui")
            bb.Name = "EggEsp"
            bb.AlwaysOnTop = true
            bb.Size = UDim2.new(0, 150, 0, 44)
            bb.StudsOffset = Vector3.new(0, 4, 0)
            bb.Adornee = e.part
            local lbl = Instance.new("TextLabel")
            lbl.BackgroundTransparency = 1
            lbl.Size = UDim2.new(1, 0, 1, 0)
            lbl.Font = Enum.Font.GothamBold
            lbl.TextSize = 11
            lbl.TextStrokeTransparency = 0.4
            lbl.TextColor3 = rarityColor(e.rarity)
            lbl.Parent = bb
            bb.Parent = gui
            t = { gui = bb, label = lbl }
            espTags[e.egg] = t
        end
        local text = e.label .. "\n" .. fmt(e.income) .. "/s\n" .. string.format("%.0f studs", e.dist or 0)
        if t.label.Text ~= text then t.label.Text = text end
    end
    for egg, t in pairs(espTags) do
        if not present[egg] then
            pcall(function() t.gui:Destroy() end)
            espTags[egg] = nil
        end
    end
end

local onRow  -- definido depois (precisa de fetchOnce)

local function makeRow(e)
    local b = Instance.new("TextButton")
    b.Text = ""
    b.BackgroundColor3 = COL.row
    b.BorderSizePixel = 0
    b.AutoButtonColor = true
    b.Size = UDim2.new(1, -6, 0, ROW_H - 2)
    b.Parent = listFrame
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, 5)
    c.Parent = b

    local n = Instance.new("TextLabel")
    n.BackgroundTransparency = 1
    n.Position = UDim2.new(0, 6, 0, 0)
    n.Size = UDim2.new(0.58, -6, 1, 0)
    n.Font = Enum.Font.GothamBold
    n.TextSize = 11
    n.TextXAlignment = Enum.TextXAlignment.Left
    n.TextTruncate = Enum.TextTruncate.AtEnd
    n.TextColor3 = rarityColor(e.rarity)
    n.Text = e.label
    n.Parent = b

    local d = Instance.new("TextLabel")
    d.BackgroundTransparency = 1
    d.Position = UDim2.new(0.58, 0, 0, 0)
    d.Size = UDim2.new(0.42, -6, 1, 0)
    d.Font = Enum.Font.Gotham
    d.TextSize = 11
    d.TextXAlignment = Enum.TextXAlignment.Right
    d.TextColor3 = COL.muted
    d.Text = ""
    d.Parent = b

    local egg = e.egg
    track(b.MouseButton1Click:Connect(safe(function() onRow(egg) end)))
    return { btn = b, name = n, info = d }
end

local function updateRows(list)
    if not listFrame then return end
    local present = {}
    local minRank = FILTERS[state.minIdx].rank
    for i, e in ipairs(list) do
        present[e.egg] = true
        local r = rows[e.egg]
        if not r then
            r = makeRow(e)
            rows[e.egg] = r
        end
        r.btn.Position = UDim2.new(0, 0, 0, (i - 1) * ROW_H)
        local txt = fmt(e.income) .. "/s  " .. string.format("%.0f", e.dist or 0)
        if r.info.Text ~= txt then r.info.Text = txt end
        r.name.TextTransparency = (e.rank >= minRank) and 0 or 0.55
    end
    for egg, r in pairs(rows) do
        if not present[egg] then
            pcall(function() r.btn:Destroy() end)
            rows[egg] = nil
        end
    end
    listFrame.CanvasSize = UDim2.new(0, 0, 0, #list * ROW_H)
end

local function refresh()
    local list = scanEggs()
    state.eggs = list
    table.sort(list, byValue)
    updateRows(list)
    if state.esp then updateEsp(list) end
    local t = os.clock()
    for egg, exp in pairs(state.blacklist) do
        if exp <= t or not eggAlive(egg) then state.blacklist[egg] = nil end
    end
    updateTitle()
end

onRow = function(egg)
    for _, e in ipairs(state.eggs) do
        if e.egg == egg then fetchOnce(e) return end
    end
end

---------------------------------------------------------------- dados (clipboard)
local function buildDump()
    local L = {}
    L[#L + 1] = "== egg panel: dados =="
    L[#L + 1] = "scan: filhos de workspace com prefixo " .. CFG.EGG_PREFIX
    L[#L + 1] = "base: " .. (state.base and fmtPos(state.base) or "nao salva")
    local rf = dropRemote()
    L[#L + 1] = "remote: " .. (rf and rf:GetFullName() or ("nao achado (" .. CFG.DROP_REMOTE .. ")"))
    L[#L + 1] = "vel: " .. CFG.SPEEDS[state.speedIdx] .. " | filtro: " .. FILTERS[state.minIdx].label
    L[#L + 1] = "entregues: " .. state.delivered
    local list = scanEggs()
    table.sort(list, byValue)
    L[#L + 1] = "ovos: " .. #list
    for _, e in ipairs(list) do
        L[#L + 1] = ""
        L[#L + 1] = e.egg:GetFullName()
        L[#L + 1] = string.format("  %s | rarity=%s rank=%d | %s/s | pos=%s | dist=%.0f",
            e.rname, e.rarity, e.rank, fmt(e.income), fmtPos(e.pos), e.dist or 0)
        local keys = {}
        for k in pairs(e.egg:GetAttributes() or {}) do keys[#keys + 1] = tostring(k) end
        table.sort(keys)
        local attrs = e.egg:GetAttributes() or {}
        for _, k in ipairs(keys) do
            L[#L + 1] = "  attr " .. k .. " = " .. tostring(attrs[k])
        end
        if e.prompt then
            local function prop(n)
                local ok, v = pcall(function() return e.prompt[n] end)
                return ok and tostring(v) or "?"
            end
            L[#L + 1] = "  prompt " .. e.prompt.Name .. " | action=" .. prop("ActionText")
                .. " | hold=" .. prop("HoldDuration") .. " | dist=" .. prop("MaxActivationDistance")
        else
            L[#L + 1] = "  prompt: nao achado"
        end
    end
    return table.concat(L, "\n")
end

---------------------------------------------------------------- gui
local function mk(class, props, parent)
    local o = Instance.new(class)
    for k, v in pairs(props) do o[k] = v end
    if parent then o.Parent = parent end
    return o
end

local function round(o, r)
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, r or 6)
    c.Parent = o
end

local function mountGui(g)
    local targets = {}
    if gethui then targets[#targets + 1] = function() return gethui() end end
    targets[#targets + 1] = function() return svc("CoreGui") end
    targets[#targets + 1] = function()
        return lp:FindFirstChildOfClass("PlayerGui") or lp:WaitForChild("PlayerGui")
    end
    for _, get in ipairs(targets) do
        local ok, p = pcall(get)
        if ok and p then
            local ok2 = pcall(function() g.Parent = p end)
            if ok2 and g.Parent then return true end
        end
    end
    return false
end

local function buildGui()
    local cam = workspace.CurrentCamera
    local vp = cam and cam.ViewportSize
    local vpH = (vp and vp.Y) or 400
    local PW = 250
    local listH = math.max(60, math.min(130, vpH - 230))
    local PH = 190 + listH

    gui = Instance.new("ScreenGui")
    gui.Name = "EggPanel"
    gui.ResetOnSpawn = false
    gui.DisplayOrder = 50
    gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    if not mountGui(gui) then
        warn("egg panel: nao consegui montar a gui")
        return false
    end

    local main = mk("Frame", {
        Name = "Main", BackgroundColor3 = COL.bg, BorderSizePixel = 0,
        Position = UDim2.new(0, 120, 0, 12), Size = UDim2.new(0, PW, 0, PH),
    }, gui)
    round(main, 8)

    -- barra de titulo (arrastavel)
    local bar = mk("Frame", {
        Name = "Bar", BackgroundColor3 = COL.bar, BorderSizePixel = 0, Active = true,
        Size = UDim2.new(1, 0, 0, 28),
    }, main)
    round(bar, 8)

    titleLbl = mk("TextLabel", {
        BackgroundTransparency = 1, Position = UDim2.new(0, 8, 0, 0), Size = UDim2.new(1, -64, 1, 0),
        Font = Enum.Font.GothamBold, TextSize = 13, TextColor3 = COL.text,
        TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd,
        Text = "egg panel | 0 ovos | +0/s",
    }, bar)

    local body = mk("Frame", {
        Name = "Body", BackgroundTransparency = 1, BorderSizePixel = 0,
        Position = UDim2.new(0, 0, 0, 28), Size = UDim2.new(1, 0, 1, -28),
    }, main)

    local function barBtn(text, x, cb)
        local b = mk("TextButton", {
            Text = text, Font = Enum.Font.GothamBold, TextSize = 13, TextColor3 = COL.text,
            BackgroundColor3 = COL.btn, BorderSizePixel = 0,
            Position = UDim2.new(1, x, 0, 4), Size = UDim2.new(0, 22, 0, 20),
        }, bar)
        round(b, 5)
        track(b.MouseButton1Click:Connect(safe(cb)))
        return b
    end

    local minimized = false
    barBtn("-", -52, function()
        minimized = not minimized
        body.Visible = not minimized
        main.Size = UDim2.new(0, PW, 0, minimized and 28 or PH)
    end)
    barBtn("x", -26, function() cleanup() end)

    infoLbl = mk("TextLabel", {
        BackgroundTransparency = 1, Position = UDim2.new(0, 8, 0, 6), Size = UDim2.new(1, -16, 0, 20),
        Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = COL.muted,
        TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd,
        Text = "salve a base primeiro",
    }, body)

    local function button(text, col, row, cb)
        local b = mk("TextButton", {
            Text = text, Font = Enum.Font.GothamMedium, TextSize = 12, TextColor3 = COL.text,
            BackgroundColor3 = COL.btn, BorderSizePixel = 0, AutoButtonColor = true,
            Position = UDim2.new(0, col == 1 and 8 or 127, 0, 32 + (row - 1) * 30),
            Size = UDim2.new(0, 115, 0, 26),
        }, body)
        round(b, 6)
        track(b.MouseButton1Click:Connect(safe(cb)))
        return b
    end

    autoBtn = button("auto: off", 1, 1, function()
        if state.auto then stopAll("auto desligado") else startAuto() end
    end)
    button("stop", 2, 1, function() stopAll("parado") end)

    baseBtn = button("salvar base", 1, 2, function()
        if state.busy then setInfo("pare antes de salvar a base") return end
        local root = getRoot()
        if not root then setInfo("sem personagem") return end
        state.base = root.Position
        baseBtn.Text = "base salva"
        setInfo("base salva: " .. fmtPos(state.base))
    end)
    button("melhor", 2, 2, function() fetchOnce(nil) end)

    espBtn = button("esp: off", 1, 3, function()
        state.esp = not state.esp
        refreshButtons()
        if state.esp then updateEsp(state.eggs) else clearEsp() end
    end)
    button("dados", 2, 3, function()
        local clip = setclipboard or toclipboard
        if not clip then setInfo("sem clipboard nesse executor") return end
        local ok = pcall(clip, buildDump())
        setInfo(ok and "dados copiados" or "falha ao copiar")
    end)

    minBtn = button(FILTERS[1].label, 1, 4, function()
        state.minIdx = state.minIdx % #FILTERS + 1
        refreshButtons()
    end)
    velBtn = button("vel " .. CFG.SPEEDS[1], 2, 4, function()
        state.speedIdx = state.speedIdx % #CFG.SPEEDS + 1
        refreshButtons()
    end)

    listFrame = mk("ScrollingFrame", {
        Name = "Eggs", BackgroundColor3 = COL.bar, BorderSizePixel = 0,
        Position = UDim2.new(0, 8, 0, 154), Size = UDim2.new(0, 234, 0, listH),
        ScrollBarThickness = 3, CanvasSize = UDim2.new(0, 0, 0, 0),
    }, body)
    round(listFrame, 6)

    -- arrastar pela barra
    if UIS then
        local dragging, dragStart, startPos
        local function isPress(i)
            return i.UserInputType == Enum.UserInputType.MouseButton1
                or i.UserInputType == Enum.UserInputType.Touch
        end
        track(bar.InputBegan:Connect(safe(function(i)
            if isPress(i) then
                dragging, dragStart, startPos = true, i.Position, main.Position
            end
        end)))
        track(UIS.InputChanged:Connect(safe(function(i)
            if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement
                or i.UserInputType == Enum.UserInputType.Touch) then
                local d = i.Position - dragStart
                main.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X,
                    startPos.Y.Scale, startPos.Y.Offset + d.Y)
            end
        end)))
        track(UIS.InputEnded:Connect(safe(function(i)
            if isPress(i) then dragging = false end
        end)))
    end
    return true
end

---------------------------------------------------------------- cleanup
cleanup = function()
    if not alive then return end
    alive = false
    state.auto = false
    state.busy = false
    state.runId = state.runId + 1
    pcall(flightEnd)
    pcall(clearEsp)
    for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
    conns = {}
    if gui then pcall(function() gui:Destroy() end) gui = nil end
end
genv.EggCleanup = cleanup

---------------------------------------------------------------- start
if not buildGui() then
    cleanup()
    return
end

-- anti-afk
if VirtualUser and lp.Idled then
    track(lp.Idled:Connect(safe(function()
        VirtualUser:CaptureController()
        VirtualUser:ClickButton2(Vector2.new(0, 0))
    end)))
end

-- varredura dos ovos (lista, esp, titulo)
task.spawn(function()
    while alive do
        local ok, err = pcall(refresh)
        if not ok and err ~= lastWarn then
            lastWarn = err
            warn("egg panel: " .. tostring(err))
        end
        task.wait(CFG.SCAN_EVERY)
    end
end)

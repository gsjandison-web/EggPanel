-- egg panel final | made by nexus | .gg/znwCgvzBgu
-- executor: delta | jogo: dinossauros e ovos
-- uso: salvar base > escolher aba > escolher ovo > buscar ovo escolhido
-- canto amarelo (embaixo a direita) redimensiona o painel

local ok, err = pcall(function()
    local Players = game:GetService("Players")
    local RS = game:GetService("ReplicatedStorage")
    local RunService = game:GetService("RunService")
    local UIS = game:GetService("UserInputService")
    local lp = Players.LocalPlayer
    local pg = lp:WaitForChild("PlayerGui")
    local G = getgenv()
    if G.EggCleanup then pcall(G.EggCleanup) end

    local running, busy = true, false
    local conns, tags = {}, {}
    local cfg = { esp = false, drop = true }
    local base, selKey, area, sig = nil, nil, "Todas", ""
    local ALT, ALT2 = 120, 260
    local speeds = { 140, 200, 260 }
    local si = 2
    local SPEED = speeds[si]
    local bv, bgy, info

    local C = {
        bg = Color3.fromRGB(20, 22, 30),
        card = Color3.fromRGB(34, 37, 50),
        on = Color3.fromRGB(70, 150, 100),
        acc = Color3.fromRGB(255, 205, 80),
        txt = Color3.fromRGB(235, 235, 240),
    }

    local function getRoot()
        local ch = lp.Character
        return ch and ch:FindFirstChild("HumanoidRootPart")
    end
    local function say(t) if info then info.Text = t end end

    local function stopFly()
        if bv then pcall(function() bv:Destroy() end) bv = nil end
        if bgy then pcall(function() bgy:Destroy() end) bgy = nil end
        local r = getRoot()
        if r then r.AssemblyLinearVelocity = Vector3.zero end
        local ch = lp.Character
        local h = ch and ch:FindFirstChildOfClass("Humanoid")
        if h then h.PlatformStand = false end
    end

    local gui = Instance.new("ScreenGui")
    gui.Name = "EggPanel"
    gui.ResetOnSpawn = false
    gui.IgnoreGuiInset = true
    gui.DisplayOrder = 999999
    gui.Parent = pg

    local function cleanup()
        running = false
        for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
        for _, t in pairs(tags) do pcall(function() t:Destroy() end) end
        pcall(stopFly)
        pcall(function() gui:Destroy() end)
    end
    G.EggCleanup = cleanup

    table.insert(conns, RunService.Stepped:Connect(function()
        if busy then
            local ch = lp.Character
            if ch then
                for _, p in ipairs(ch:GetDescendants()) do
                    if p:IsA("BasePart") then p.CanCollide = false end
                end
            end
        end
    end))

    -- ovos
    local function eggPart(m)
        if m:IsA("BasePart") then return m end
        return m.PrimaryPart or m:FindFirstChildWhichIsA("BasePart", true)
    end
    local function scanEggs()
        local out = {}
        for _, v in ipairs(workspace:GetChildren()) do
            if v:IsA("Model") and string.sub(v.Name, 1, 8) == "AreaEgg_" then
                table.insert(out, v)
            end
        end
        return out
    end
    local function areaOf(egg)
        return string.match(egg.Name, "AreaEgg_%d+_(%a+)_Slot") or "?"
    end
    local function keyOf(egg)
        local a, s = string.match(egg.Name, "AreaEgg_%d+_(%a+)_Slot_(%d+)")
        if a then return a .. "_" .. s end
        return egg.Name
    end
    local function resolve(key)
        if not key then return nil end
        for _, egg in ipairs(scanEggs()) do
            if keyOf(egg) == key then return egg end
        end
        return nil
    end

    local order = { "common", "uncommon", "rare", "epic", "legendary", "mythic", "divine", "secret", "exclusive" }
    local function rarityOf(egg)
        local n = "?"
        for _, c in ipairs(egg:GetChildren()) do
            if c:IsA("Model") then n = c.Name break end
        end
        local low = string.lower(n)
        local score = 0
        for i, r in ipairs(order) do
            if string.find(low, r, 1, true) then score = i end
        end
        return n, score
    end

    local keys = { "persec", "per_sec", "income", "money", "cash", "coin", "rate", "earn", "value" }
    local function incomeOf(egg)
        local best
        local function check(name, v)
            local lk = string.lower(name)
            for _, w in ipairs(keys) do
                if string.find(lk, w, 1, true) and (not best or v > best) then best = v end
            end
        end
        for k, v in pairs(egg:GetAttributes()) do
            if type(v) == "number" then check(k, v) end
        end
        for _, c in ipairs(egg:GetDescendants()) do
            if c:IsA("NumberValue") or c:IsA("IntValue") then check(c.Name, c.Value) end
        end
        return best
    end

    local function dumpEgg(egg)
        local out = { egg:GetFullName() }
        for k, v in pairs(egg:GetAttributes()) do
            table.insert(out, "attr " .. tostring(k) .. " = " .. tostring(v))
        end
        for _, d in ipairs(egg:GetDescendants()) do
            table.insert(out, d.ClassName .. " " .. d:GetFullName())
            for k, v in pairs(d:GetAttributes()) do
                table.insert(out, "  attr " .. tostring(k) .. " = " .. tostring(v))
            end
            if d:IsA("ValueBase") then
                table.insert(out, "  value = " .. tostring(d.Value))
            end
        end
        return table.concat(out, "\n")
    end

    -- esp
    local function makeTag(egg)
        local part = eggPart(egg)
        if not part then return end
        local bb = Instance.new("BillboardGui")
        bb.Size = UDim2.fromOffset(140, 40)
        bb.StudsOffset = Vector3.new(0, 4, 0)
        bb.AlwaysOnTop = true
        bb.Adornee = part
        local t = Instance.new("TextLabel")
        t.Size = UDim2.fromScale(1, 1)
        t.BackgroundTransparency = 1
        t.TextColor3 = C.acc
        t.TextStrokeTransparency = 0.3
        t.Font = Enum.Font.GothamBold
        t.TextSize = 12
        local inc = incomeOf(egg)
        t.Text = rarityOf(egg) .. "\n$/s " .. (inc and tostring(inc) or "?")
        t.Parent = bb
        bb.Parent = pg
        tags[egg] = bb
    end
    local function updateEsp()
        if not cfg.esp then
            for k, t in pairs(tags) do pcall(function() t:Destroy() end) tags[k] = nil end
            return
        end
        local alive = {}
        for _, egg in ipairs(scanEggs()) do
            alive[egg] = true
            if not tags[egg] then pcall(makeTag, egg) end
        end
        for egg, t in pairs(tags) do
            if not alive[egg] or not egg.Parent then
                pcall(function() t:Destroy() end)
                tags[egg] = nil
            end
        end
    end

    -- voo
    local function startFly()
        local root = getRoot()
        if not root then return end
        if bv and not bv.Parent then bv = nil end
        if bgy and not bgy.Parent then bgy = nil end
        if not bv then
            bv = Instance.new("BodyVelocity")
            bv.MaxForce = Vector3.new(1e9, 1e9, 1e9)
            bv.Velocity = Vector3.zero
            bv.Parent = root
        end
        if not bgy then
            bgy = Instance.new("BodyGyro")
            bgy.MaxTorque = Vector3.new(1e9, 1e9, 1e9)
            bgy.P = 1e5
            bgy.CFrame = root.CFrame
            bgy.Parent = root
        end
    end

    local function flyTo(target, speed, each)
        local root = getRoot()
        if not root then return false end
        startFly()
        local t0 = os.clock()
        local limit = (target - root.Position).Magnitude / speed * 2 + 3
        while running do
            root = getRoot()
            if not (root and bv and bv.Parent) then return false end
            local diff = target - root.Position
            if diff.Magnitude < 2.5 then bv.Velocity = Vector3.zero return true end
            if os.clock() - t0 > limit then bv.Velocity = Vector3.zero return false end
            bv.Velocity = diff.Unit * math.min(speed, diff.Magnitude * 10)
            if bgy and (diff.X * diff.X + diff.Z * diff.Z) > 4 then
                bgy.CFrame = CFrame.new(root.Position, root.Position + Vector3.new(diff.X, 0, diff.Z))
            end
            if each and each() then bv.Velocity = Vector3.zero return true end
            RunService.Heartbeat:Wait()
        end
        return false
    end

    local function findPrompt(pos)
        local best, bd
        for _, p in ipairs(workspace:GetDescendants()) do
            if p:IsA("ProximityPrompt") and p.Name == "CarryAreaEgg" then
                local par = p.Parent
                if par and par:IsA("BasePart") then
                    local d = (par.Position - pos).Magnitude
                    if not bd or d < bd then best, bd = p, d end
                end
            end
        end
        return best
    end

    local function fire(p)
        if p and p.Parent and fireproximityprompt then
            p.HoldDuration = 0
            p.RequiresLineOfSight = false
            p.MaxActivationDistance = 80
            pcall(fireproximityprompt, p)
        end
    end

    local function snap()
        local s = {}
        local ch = lp.Character
        if ch then for _, c in ipairs(ch:GetChildren()) do s[c] = true end end
        return s
    end

    local function holding(before, egg, part, epos)
        local ch = lp.Character
        if ch then
            for _, c in ipairs(ch:GetChildren()) do
                if not before[c] and (c:IsA("Tool") or c:IsA("Model")
                    or string.find(string.lower(c.Name), "egg", 1, true)) then
                    return true
                end
            end
        end
        if not egg.Parent or not part.Parent then return true end
        if (part.Position - epos).Magnitude > 6 then return true end
        return false
    end

    local function run(key)
        local egg = resolve(key)
        local root = getRoot()
        if not (base and egg and root) then say("ovo sumiu. escolha outro") return end
        local bpos = base.Position
        local hum = lp.Character and lp.Character:FindFirstChildOfClass("Humanoid")
        if hum then hum.PlatformStand = true end

        local part = eggPart(egg)
        local epos = part.Position
        flyTo(Vector3.new(root.Position.X, ALT, root.Position.Z), SPEED)
        flyTo(Vector3.new(epos.X, ALT, epos.Z), SPEED)

        local got = false
        for attempt = 1, 3 do
            egg = resolve(key)
            if not egg then break end
            part = eggPart(egg)
            if not part then break end
            epos = part.Position
            say("pegando " .. attempt .. "/3")
            local prompt = findPrompt(epos)
            local before = snap()
            local n = 0
            flyTo(epos + Vector3.new(0, 4, 0), SPEED, function()
                n = n + 1
                if n % 3 == 0 then fire(prompt) end
                if holding(before, egg, part, epos) then got = true return true end
                return false
            end)
            local t0 = os.clock()
            while not got and os.clock() - t0 < 1.2 and running do
                fire(prompt)
                if holding(before, egg, part, epos) then got = true break end
                task.wait(0.05)
            end
            if got then break end
            local r = getRoot()
            if r then flyTo(Vector3.new(r.Position.X, ALT, r.Position.Z), SPEED) end
        end

        local top = got and ALT2 or ALT
        local r2 = getRoot()
        if r2 then flyTo(Vector3.new(r2.Position.X, top, r2.Position.Z), SPEED) end
        say(got and "voltando alto com o ovo" or "sem ovo. voltando")
        flyTo(Vector3.new(bpos.X, top, bpos.Z), SPEED)
        say("descendo")
        flyTo(bpos + Vector3.new(0, 60, 0), 90)
        flyTo(bpos + Vector3.new(0, 3, 0), 45)
        stopFly()
        busy = false

        if got then
            task.wait(0.6)
            if cfg.drop then
                local net = RS:FindFirstChild("Network")
                local drop = net and net:FindFirstChild("Eggs: RequestAreaEggDrop")
                if drop and drop:IsA("RemoteFunction") then
                    pcall(function() drop:InvokeServer() end)
                end
            end
            task.wait(0.3)
        end
        local r3 = getRoot()
        if r3 and r3.Position.Y < bpos.Y - 4 then r3.CFrame = base end
        say(got and "entregue. escolha outro" or "falhou. escolha outro")
    end

    -- ui
    local W, H = 320, 420
    local MINW, MAXW, MINH, MAXH = 240, 640, 300, 760

    local frame = Instance.new("Frame")
    frame.Size = UDim2.fromOffset(W, H)
    frame.Position = UDim2.new(0.5, -W / 2, 0.1, 0)
    frame.BackgroundColor3 = C.bg
    frame.BorderSizePixel = 0
    frame.Active = true
    frame.ClipsDescendants = true
    frame.Parent = gui
    Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 12)
    local stroke = Instance.new("UIStroke")
    stroke.Color = C.acc
    stroke.Thickness = 1.5
    stroke.Transparency = 0.4
    stroke.Parent = frame

    local function btn(parent, text, pos, size, cb)
        local b = Instance.new("TextButton")
        b.Size = size
        b.Position = pos
        b.BackgroundColor3 = C.card
        b.TextColor3 = C.txt
        b.Font = Enum.Font.GothamMedium
        b.TextSize = 12
        b.Text = text
        b.BorderSizePixel = 0
        b.ZIndex = 5
        b.Parent = parent
        Instance.new("UICorner", b).CornerRadius = UDim.new(0, 8)
        table.insert(conns, b.MouseButton1Click:Connect(function() cb(b) end))
        return b
    end

    -- barra de arrastar (titulo)
    local dragBar = Instance.new("TextButton")
    dragBar.Size = UDim2.new(1, -90, 0, 28)
    dragBar.Position = UDim2.fromOffset(0, 0)
    dragBar.BackgroundTransparency = 1
    dragBar.Text = "  egg panel (arraste aqui)"
    dragBar.TextXAlignment = Enum.TextXAlignment.Left
    dragBar.TextColor3 = C.txt
    dragBar.Font = Enum.Font.GothamBold
    dragBar.TextSize = 13
    dragBar.AutoButtonColor = false
    dragBar.Parent = frame

    -- minimizar
    local mini = Instance.new("TextButton")
    mini.Size = UDim2.fromOffset(46, 46)
    mini.BackgroundColor3 = C.card
    mini.TextColor3 = C.acc
    mini.Font = Enum.Font.GothamBold
    mini.TextSize = 24
    mini.Text = "+"
    mini.Visible = false
    mini.BorderSizePixel = 0
    mini.Parent = gui
    Instance.new("UICorner", mini).CornerRadius = UDim.new(1, 0)
    local ms = Instance.new("UIStroke")
    ms.Color = C.acc
    ms.Parent = mini

    btn(frame, "-", UDim2.new(1, -76, 0, 3), UDim2.fromOffset(32, 24), function()
        mini.Position = UDim2.fromOffset(frame.AbsolutePosition.X, frame.AbsolutePosition.Y)
        frame.Visible = false
        mini.Visible = true
    end)
    btn(frame, "X", UDim2.new(1, -40, 0, 3), UDim2.fromOffset(32, 24), cleanup)
    table.insert(conns, mini.MouseButton1Click:Connect(function()
        frame.Position = UDim2.fromOffset(mini.AbsolutePosition.X, mini.AbsolutePosition.Y)
        mini.Visible = false
        frame.Visible = true
    end))

    -- linha de controles (rola de lado se o painel ficar estreito)
    local row = Instance.new("ScrollingFrame")
    row.Size = UDim2.new(1, -10, 0, 28)
    row.Position = UDim2.fromOffset(5, 30)
    row.BackgroundTransparency = 1
    row.BorderSizePixel = 0
    row.ScrollBarThickness = 0
    row.CanvasSize = UDim2.new()
    row.AutomaticCanvasSize = Enum.AutomaticSize.X
    row.ScrollingDirection = Enum.ScrollingDirection.X
    row.Parent = frame
    local rl = Instance.new("UIListLayout")
    rl.FillDirection = Enum.FillDirection.Horizontal
    rl.Padding = UDim.new(0, 5)
    rl.Parent = row

    local none = UDim2.new()
    btn(row, "salvar base", none, UDim2.fromOffset(85, 26), function(b)
        local r = getRoot()
        if r then
            base = r.CFrame
            b.Text = "base salva"
            b.BackgroundColor3 = C.on
            say("escolha um ovo")
        end
    end)
    btn(row, "esp: off", none, UDim2.fromOffset(70, 26), function(b)
        cfg.esp = not cfg.esp
        b.Text = "esp: " .. (cfg.esp and "on" or "off")
        b.BackgroundColor3 = cfg.esp and C.on or C.card
        updateEsp()
    end)
    btn(row, "vel " .. SPEED, none, UDim2.fromOffset(60, 26), function(b)
        si = si % #speeds + 1
        SPEED = speeds[si]
        b.Text = "vel " .. SPEED
    end)
    btn(row, "soltar: on", none, UDim2.fromOffset(80, 26), function(b)
        cfg.drop = not cfg.drop
        b.Text = "soltar: " .. (cfg.drop and "on" or "off")
        b.BackgroundColor3 = cfg.drop and C.card or Color3.fromRGB(150, 70, 70)
    end)

    -- abas por area
    local areas = { "Todas", "Sky", "Cosmic", "Snow", "Prehistoric", "AbyssOcean", "Volcano", "Lake", "Fairy", "Forest", "Desert", "Jungle", "CherryBlossom" }
    local tabs = Instance.new("ScrollingFrame")
    tabs.Size = UDim2.new(1, -10, 0, 30)
    tabs.Position = UDim2.fromOffset(5, 60)
    tabs.BackgroundTransparency = 1
    tabs.BorderSizePixel = 0
    tabs.ScrollBarThickness = 0
    tabs.CanvasSize = UDim2.new()
    tabs.AutomaticCanvasSize = Enum.AutomaticSize.X
    tabs.ScrollingDirection = Enum.ScrollingDirection.X
    tabs.Parent = frame
    local tl = Instance.new("UIListLayout")
    tl.FillDirection = Enum.FillDirection.Horizontal
    tl.Padding = UDim.new(0, 4)
    tl.Parent = tabs
    local tabBtns = {}
    for _, a in ipairs(areas) do
        local b = Instance.new("TextButton")
        b.Size = UDim2.fromOffset(#a * 7 + 20, 26)
        b.BackgroundColor3 = (a == area) and C.on or C.card
        b.TextColor3 = C.txt
        b.Font = Enum.Font.GothamMedium
        b.TextSize = 12
        b.Text = a
        b.BorderSizePixel = 0
        b.Parent = tabs
        Instance.new("UICorner", b).CornerRadius = UDim.new(0, 8)
        tabBtns[a] = b
        table.insert(conns, b.MouseButton1Click:Connect(function()
            area = a
            for n, tb in pairs(tabBtns) do
                tb.BackgroundColor3 = (n == area) and C.on or C.card
            end
            sig = ""
        end))
    end

    info = Instance.new("TextLabel")
    info.Size = UDim2.new(1, -10, 0, 20)
    info.Position = UDim2.fromOffset(5, 92)
    info.BackgroundTransparency = 1
    info.TextColor3 = C.acc
    info.Font = Enum.Font.GothamBold
    info.TextSize = 12
    info.TextXAlignment = Enum.TextXAlignment.Left
    info.TextTruncate = Enum.TextTruncate.AtEnd
    info.Text = "salve a base primeiro"
    info.Parent = frame

    -- lista (acompanha o tamanho do painel)
    local list = Instance.new("ScrollingFrame")
    list.Size = UDim2.new(1, -10, 1, -168)
    list.Position = UDim2.fromOffset(5, 114)
    list.BackgroundTransparency = 1
    list.BorderSizePixel = 0
    list.ScrollBarThickness = 4
    list.CanvasSize = UDim2.new()
    list.AutomaticCanvasSize = Enum.AutomaticSize.Y
    list.Parent = frame
    local lay = Instance.new("UIListLayout")
    lay.Padding = UDim.new(0, 4)
    lay.Parent = list

    -- botoes da base (acompanham o tamanho)
    local go = btn(frame, "buscar ovo escolhido",
        UDim2.new(0, 5, 1, -44), UDim2.new(1, -105, 0, 36), function()
        if busy then say("ocupado") return end
        if not base then say("salve a base primeiro") return end
        if not selKey then say("escolha um ovo") return end
        busy = true
        say("indo...")
        task.spawn(function()
            local ok2, e2 = pcall(run, selKey)
            busy = false
            stopFly()
            if not ok2 then
                say("erro no voo")
                warn("[egg] " .. tostring(e2))
            end
            sig = ""
        end)
    end)
    go.BackgroundColor3 = C.on
    go.Font = Enum.Font.GothamBold
    go.TextSize = 13

    btn(frame, "dados", UDim2.new(1, -95, 1, -44), UDim2.fromOffset(65, 36), function()
        local egg = resolve(selKey)
        if not egg then say("escolha um ovo") return end
        if setclipboard then
            setclipboard(dumpEgg(egg))
            say("dados copiados")
        else
            say("sem setclipboard")
        end
    end)

    -- canto de redimensionar
    local handle = Instance.new("TextButton")
    handle.Size = UDim2.fromOffset(24, 24)
    handle.Position = UDim2.new(1, -24, 1, -24)
    handle.BackgroundColor3 = C.acc
    handle.BackgroundTransparency = 0.2
    handle.Text = ""
    handle.AutoButtonColor = false
    handle.BorderSizePixel = 0
    handle.ZIndex = 10
    handle.Parent = frame
    Instance.new("UICorner", handle).CornerRadius = UDim.new(0, 8)

    local function viewport(egg, size)
        local vp = Instance.new("ViewportFrame")
        vp.Size = UDim2.fromOffset(size, size)
        vp.BackgroundColor3 = Color3.fromRGB(24, 26, 36)
        vp.BorderSizePixel = 0
        Instance.new("UICorner", vp).CornerRadius = UDim.new(0, 8)
        pcall(function()
            local src
            for _, c in ipairs(egg:GetChildren()) do
                if c:IsA("Model") then src = c break end
            end
            src = src or egg
            local m = src:Clone()
            for _, d in ipairs(m:GetDescendants()) do
                if d:IsA("BaseScript") then d:Destroy() end
            end
            m.Parent = vp
            local cf, sz = m:GetBoundingBox()
            m:PivotTo(m:GetPivot() * cf:Inverse())
            local cam = Instance.new("Camera")
            local d = math.max(sz.Magnitude * 0.9, 2)
            cam.CFrame = CFrame.new(Vector3.new(d * 0.5, d * 0.35, d), Vector3.zero)
            cam.Parent = vp
            vp.CurrentCamera = cam
        end)
        return vp
    end

    local function refresh()
        local rows, sg = {}, {}
        for _, egg in ipairs(scanEggs()) do
            local a = areaOf(egg)
            if area == "Todas" or a == area then
                local name, score = rarityOf(egg)
                local inc = incomeOf(egg)
                local k = keyOf(egg)
                table.insert(rows, { egg = egg, key = k, name = name, score = score, inc = inc or -1, area = a })
                table.insert(sg, k .. name .. tostring(inc))
            end
        end
        table.sort(rows, function(a, b)
            if a.score ~= b.score then return a.score > b.score end
            return a.inc > b.inc
        end)
        local s = area .. table.concat(sg, "|") .. tostring(selKey)
        if s == sig then return end
        sig = s

        for _, c in ipairs(list:GetChildren()) do
            if c:IsA("TextButton") then c:Destroy() end
        end
        for _, r in ipairs(rows) do
            local b = Instance.new("TextButton")
            b.Size = UDim2.new(1, -6, 0, 52)
            b.BackgroundColor3 = (selKey == r.key) and C.on or C.card
            b.Text = ""
            b.BorderSizePixel = 0
            b.Parent = list
            Instance.new("UICorner", b).CornerRadius = UDim.new(0, 8)
            local vp = viewport(r.egg, 44)
            vp.Position = UDim2.fromOffset(4, 4)
            vp.Parent = b
            local t = Instance.new("TextLabel")
            t.Size = UDim2.new(1, -58, 1, 0)
            t.Position = UDim2.fromOffset(54, 0)
            t.BackgroundTransparency = 1
            t.TextXAlignment = Enum.TextXAlignment.Left
            t.TextColor3 = C.txt
            t.Font = Enum.Font.GothamMedium
            t.TextSize = 12
            t.Text = r.name .. "\n" .. r.area .. "  |  $/s " .. (r.inc >= 0 and tostring(r.inc) or "?")
            t.Parent = b
            b.MouseButton1Click:Connect(function()
                selKey = r.key
                say("escolhido: " .. r.name .. " (" .. r.area .. ")")
                sig = ""
            end)
        end
    end

    -- arrastar e redimensionar
    local function isPress(i)
        return i.UserInputType == Enum.UserInputType.MouseButton1
            or i.UserInputType == Enum.UserInputType.Touch
    end
    local function isMove(i)
        return i.UserInputType == Enum.UserInputType.MouseMovement
            or i.UserInputType == Enum.UserInputType.Touch
    end

    local dragging, dStart, dPos
    local resizing, rStart, rW, rH

    table.insert(conns, dragBar.InputBegan:Connect(function(i)
        if isPress(i) then
            dragging, dStart, dPos = true, i.Position, frame.Position
        end
    end))
    table.insert(conns, handle.InputBegan:Connect(function(i)
        if isPress(i) then
            resizing, rStart = true, i.Position
            rW, rH = frame.AbsoluteSize.X, frame.AbsoluteSize.Y
        end
    end))
    table.insert(conns, UIS.InputChanged:Connect(function(i)
        if not isMove(i) then return end
        if dragging then
            local d = i.Position - dStart
            frame.Position = UDim2.new(dPos.X.Scale, dPos.X.Offset + d.X, dPos.Y.Scale, dPos.Y.Offset + d.Y)
        elseif resizing then
            local d = i.Position - rStart
            frame.Size = UDim2.fromOffset(
                math.clamp(rW + d.X, MINW, MAXW),
                math.clamp(rH + d.Y, MINH, MAXH)
            )
        end
    end))
    table.insert(conns, UIS.InputEnded:Connect(function(i)
        if isPress(i) then
            dragging, resizing = false, false
        end
    end))

    task.spawn(function()
        while running do
            if cfg.esp then pcall(updateEsp) end
            if not busy and frame.Visible then pcall(refresh) end
            task.wait(1)
        end
    end)

    print("[egg] tudo ok final")
end)

if not ok then
    warn("[egg] erro: " .. tostring(err))
    if setclipboard then pcall(setclipboard, tostring(err)) end
end

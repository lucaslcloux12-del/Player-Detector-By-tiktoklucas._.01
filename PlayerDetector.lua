--[[
    Player Detector By @tiktoklucas._.01
    Version: 2.0.5

    Client-side player scanner and ESP.
    This script does not inspect other players' private client memory,
    executors, scripts, or consoles. Suspicion levels are behavior heuristics,
    not proof of cheating.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local LogService = game:GetService("LogService")
local Stats = game:GetService("Stats")
local CoreGui = game:GetService("CoreGui")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local LocalPlayer = Players.LocalPlayer
if not LocalPlayer then
    warn("[Player Detector] LocalPlayer unavailable.")
    return
end

local TITLE = "Player Detector By @tiktoklucas._.01"
local VERSION = "2.0.6"
local ROBLOX_USERNAME = "LucaslcGamer12"
local ROBLOX_USER_ID = 2219130160
local TIKTOK_USERNAME = "@tiktoklucas._.01"
local LOGO_PATH = "PlayerDetectorByTikTokLucas_Logo_206.png"

local SETTINGS = {
    EspEnabled = true,
    SampleInterval = 0.55,
    UiRefreshInterval = 1.25,

    -- Brookhaven-aware thresholds.
    UnusualWalkSpeed = 60,
    FastHorizontalSpeed = 90,

    -- Teleports to houses/locations are treated as legitimate position resets,
    -- never as evidence by themselves.
    TeleportSnapDistance = 60,
    TeleportSnapWindow = 1.25,
    TeleportGracePeriod = 3.0,
}

local COLORS = {
    Background = Color3.fromRGB(7, 7, 11),
    Sidebar = Color3.fromRGB(12, 11, 17),
    Panel = Color3.fromRGB(18, 16, 23),
    Panel2 = Color3.fromRGB(25, 20, 29),
    Panel3 = Color3.fromRGB(34, 24, 32),
    Border = Color3.fromRGB(83, 57, 44),
    Gold = Color3.fromRGB(218, 174, 87),
    GoldBright = Color3.fromRGB(255, 215, 130),
    Ruby = Color3.fromRGB(147, 20, 48),
    RubyBright = Color3.fromRGB(225, 39, 72),
    Text = Color3.fromRGB(245, 239, 231),
    Muted = Color3.fromRGB(157, 145, 145),
    Green = Color3.fromRGB(0, 255, 105),
    Yellow = Color3.fromRGB(255, 205, 65),
    Orange = Color3.fromRGB(255, 137, 48),
    Red = Color3.fromRGB(255, 65, 76),
    Black = Color3.fromRGB(4, 4, 6),
    Success = Color3.fromRGB(72, 211, 135),
}

local running = true
local transitioning = false
local connections = {}
local entries = {}
local logEntries = {}
local espEnabled = SETTINGS.EspEnabled
local currentPage = "PLAYERS"
local localMemoryText = "Lendo memória local..."
local localFpsText = "--"
local latestReport = ""
local reportEditing = false
local main
local mainScale
local pageTitle, pageSubtitle
local miniButton
local pages = {}
local navButtons = {}
local statValues = {}
local playerScroll
local logScroll
local reportBox
local reportStatus
local logoStatusLabel
local memoryValue
local fpsValue
local espToggleButton
local loadingOverlay

local function connect(signal, callback)
    local connection = signal:Connect(callback)
    table.insert(connections, connection)
    return connection
end

local function disconnectAll()
    for _, connection in ipairs(connections) do
        pcall(function()
            connection:Disconnect()
        end)
    end
    table.clear(connections)
end

local function make(className, properties, parent)
    local object = Instance.new(className)
    for property, value in pairs(properties or {}) do
        object[property] = value
    end
    if parent then
        object.Parent = parent
    end
    return object
end

local function addCorner(object, radius)
    make("UICorner", { CornerRadius = UDim.new(0, radius or 10) }, object)
end

local function addStroke(object, color, transparency, thickness)
    make("UIStroke", {
        Color = color or COLORS.Border,
        Transparency = transparency or 0,
        Thickness = thickness or 1,
    }, object)
end

local function addGradient(object, colorA, colorB, rotation)
    make("UIGradient", {
        Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, colorA),
            ColorSequenceKeypoint.new(1, colorB),
        }),
        Rotation = rotation or 0,
    }, object)
end

local function tween(object, duration, properties, style, direction)
    local info = TweenInfo.new(
        duration,
        style or Enum.EasingStyle.Quint,
        direction or Enum.EasingDirection.Out
    )
    local animation = TweenService:Create(object, info, properties)
    animation:Play()
    return animation
end

local function addLog(message, category)
    table.insert(logEntries, {
        time = os.date("%H:%M:%S"),
        message = tostring(message),
        category = category or "INFO",
    })
    while #logEntries > 100 do
        table.remove(logEntries, 1)
    end
end

local function getState(entry)
    if entry and entry.serverConfirmed then
        return "CONFIRMADO"
    end
    local score = entry and entry.score or 0
    if score >= 65 then
        return "SUSPEITA ALTA"
    elseif score >= 45 then
        return "SUSPEITA MÉDIA"
    elseif score >= 25 then
        return "OBSERVAR"
    end
    return "NORMAL"
end

local function getStateColor(entry)
    local state = getState(entry)
    if state == "CONFIRMADO" then
        return COLORS.Black
    elseif state == "SUSPEITA ALTA" then
        return COLORS.Red
    elseif state == "SUSPEITA MÉDIA" then
        return COLORS.Orange
    elseif state == "OBSERVAR" then
        return COLORS.Yellow
    end
    return COLORS.Green
end

local function getReasons(entry)
    if not entry or not entry.reasons or #entry.reasons == 0 then
        return "Nenhum sinal fora do padrão observado"
    end
    return table.concat(entry.reasons, " • ")
end

local function createButton(parent, text, position, size, options)
    options = options or {}
    local button = make("TextButton", {
        Position = position,
        Size = size,
        BackgroundColor3 = options.background or COLORS.Panel2,
        BorderSizePixel = 0,
        AutoButtonColor = false,
        Text = text,
        TextColor3 = options.textColor or COLORS.Text,
        TextSize = options.textSize or 11,
        Font = options.font or Enum.Font.GothamBold,
        TextXAlignment = options.textXAlignment or Enum.TextXAlignment.Center,
        ZIndex = options.zIndex or 20,
    }, parent)
    addCorner(button, options.radius or 9)
    addStroke(button, options.stroke or COLORS.Border, options.strokeTransparency or 0.25, 1)

    connect(button.MouseEnter, function()
        if button.Parent then
            tween(button, 0.13, { BackgroundColor3 = options.hover or COLORS.Panel3 })
        end
    end)
    connect(button.MouseLeave, function()
        if button.Parent then
            tween(button, 0.13, { BackgroundColor3 = options.background or COLORS.Panel2 })
        end
    end)
    return button
end

local function createText(parent, text, position, size, options)
    options = options or {}
    return make("TextLabel", {
        Position = position,
        Size = size,
        BackgroundTransparency = 1,
        Text = text,
        TextColor3 = options.color or COLORS.Text,
        TextSize = options.textSize or 11,
        Font = options.font or Enum.Font.Gotham,
        TextXAlignment = options.align or Enum.TextXAlignment.Left,
        TextYAlignment = options.verticalAlign or Enum.TextYAlignment.Center,
        TextWrapped = options.wrapped or false,
        TextTruncate = options.truncate and Enum.TextTruncate.AtEnd or Enum.TextTruncate.None,
        ZIndex = options.zIndex or 20,
    }, parent)
end

local LOGO_LOAD_STATUS = "Preparando imagem original"

local LOGO_PART_URLS = {
    "https://raw.githubusercontent.com/lucaslcloux12-del/Player-Detector-By-tiktoklucas._.01/main/assets/logo-b64-01.txt?v=2.0.6",
    "https://raw.githubusercontent.com/lucaslcloux12-del/Player-Detector-By-tiktoklucas._.01/main/assets/logo-b64-02.txt?v=2.0.6",
    "https://raw.githubusercontent.com/lucaslcloux12-del/Player-Detector-By-tiktoklucas._.01/main/assets/logo-b64-03.txt?v=2.0.6",
    "https://raw.githubusercontent.com/lucaslcloux12-del/Player-Detector-By-tiktoklucas._.01/main/assets/logo-b64-03b.txt?v=2.0.6",
    "https://raw.githubusercontent.com/lucaslcloux12-del/Player-Detector-By-tiktoklucas._.01/main/assets/logo-b64-04.txt?v=2.0.6",
    "https://raw.githubusercontent.com/lucaslcloux12-del/Player-Detector-By-tiktoklucas._.01/main/assets/logo-b64-05.txt?v=2.0.6",
    "https://raw.githubusercontent.com/lucaslcloux12-del/Player-Detector-By-tiktoklucas._.01/main/assets/logo-b64-06.txt?v=2.0.6",
    "https://raw.githubusercontent.com/lucaslcloux12-del/Player-Detector-By-tiktoklucas._.01/main/assets/logo-b64-07.txt?v=2.0.6",
}

local function resolveExecutorAPI(name)
    local environment = {}

    if type(getgenv) == "function" then
        local ok, value = pcall(getgenv)
        if ok and type(value) == "table" then
            environment = value
        end
    end

    local candidate = environment[name]
    if type(candidate) == "function" then
        return candidate
    end

    local currentEnvironment = nil
    if type(getfenv) == "function" then
        local ok, value = pcall(getfenv)
        if ok and type(value) == "table" then
            currentEnvironment = value
        end
    end

    candidate = currentEnvironment and currentEnvironment[name]
    if type(candidate) == "function" then
        return candidate
    end

    candidate = _G and _G[name]
    if type(candidate) == "function" then
        return candidate
    end

    local synTable = environment.syn
        or (currentEnvironment and currentEnvironment.syn)
        or (_G and _G.syn)
    if type(synTable) == "table" then
        candidate = synTable[name]
        if type(candidate) == "function" then
            return candidate
        end

        if name == "getsynasset" and type(synTable.getcustomasset) == "function" then
            return synTable.getcustomasset
        end
    end

    return nil
end

local function decodeLogoBase64(data)
    local alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
    local values = {}
    for index = 1, #alphabet do
        values[string.sub(alphabet, index, index)] = index - 1
    end

    local output = {}
    local buffer = 0
    local bitCount = 0

    for index = 1, #data do
        local character = string.sub(data, index, index)
        if character == "=" then
            break
        end

        local value = values[character]
        if value ~= nil then
            buffer = buffer * 64 + value
            bitCount = bitCount + 6

            if bitCount >= 8 then
                bitCount = bitCount - 8
                local byte = math.floor(buffer / (2 ^ bitCount)) % 256
                output[#output + 1] = string.char(byte)
                buffer = buffer % (2 ^ bitCount)
            end
        end
    end

    return table.concat(output)
end

local function isPNG(data)
    if type(data) ~= "string" or #data < 1000 then
        return false
    end

    local hasSignature = string.sub(data, 1, 8)
        == string.char(137, 80, 78, 71, 13, 10, 26, 10)
    local hasEndChunk = string.sub(data, -12, -9) == string.char(0, 0, 0, 0)
        and string.sub(data, -8, -5) == "IEND"

    return hasSignature and hasEndChunk
end

local function fetchLogoBase64()
    local pieces = {}

    for index, url in ipairs(LOGO_PART_URLS) do
        local ok, content = pcall(function()
            return game:HttpGet(url)
        end)

        if not ok or type(content) ~= "string" or #content < 100 then
            error("não foi possível buscar o bloco " .. tostring(index))
        end

        pieces[index] = string.gsub(content, "%s+", "")
    end

    return table.concat(pieces)
end

local function loadLogoImage()
    local writeFile = resolveExecutorAPI("writefile")
    local readFile = resolveExecutorAPI("readfile")
    local isFile = resolveExecutorAPI("isfile")
    local assetGetter = resolveExecutorAPI("getcustomasset")
        or resolveExecutorAPI("getsynasset")

    if type(writeFile) ~= "function" then
        LOGO_LOAD_STATUS = "Executor sem writefile"
        warn("[Player Detector] Logo PNG: este executor não disponibiliza writefile.")
        return nil
    end

    if type(assetGetter) ~= "function" then
        LOGO_LOAD_STATUS = "Executor sem getcustomasset/getsynasset"
        warn("[Player Detector] Logo PNG: este executor não disponibiliza getcustomasset/getsynasset.")
        return nil
    end

    local pngBytes = nil
    if type(isFile) == "function" and type(readFile) == "function" then
        local checkOk, exists = pcall(isFile, LOGO_PATH)
        if checkOk and exists then
            local readOk, savedBytes = pcall(readFile, LOGO_PATH)
            if readOk and isPNG(savedBytes) then
                pngBytes = savedBytes
            end
        end
    end

    if not pngBytes then
        local encodedOk, encodedOrError = pcall(fetchLogoBase64)
        if not encodedOk then
            LOGO_LOAD_STATUS = "Falha ao buscar dados da logo: " .. tostring(encodedOrError)
            warn("[Player Detector] " .. LOGO_LOAD_STATUS)
            return nil
        end

        local decodeOk, decoded = pcall(decodeLogoBase64, encodedOrError)
        if not decodeOk or not isPNG(decoded) then
            LOGO_LOAD_STATUS = "PNG embutida/remota inválida"
            warn("[Player Detector] Os dados da PNG não passaram na validação.")
            return nil
        end
        pngBytes = decoded
    end

    if not isPNG(pngBytes) then
        LOGO_LOAD_STATUS = "PNG inválida"
        warn("[Player Detector] A PNG original não passou na validação.")
        return nil
    end

    local writeOk, writeError = pcall(writeFile, LOGO_PATH, pngBytes)
    if not writeOk then
        LOGO_LOAD_STATUS = "Falha ao gravar PNG: " .. tostring(writeError)
        warn("[Player Detector] Não foi possível gravar a PNG: " .. tostring(writeError))
        return nil
    end

    if type(readFile) == "function" then
        local readOk, savedBytes = pcall(readFile, LOGO_PATH)
        if not readOk or not isPNG(savedBytes) then
            LOGO_LOAD_STATUS = "PNG gravada, mas não pôde ser validada"
            warn("[Player Detector] O arquivo gravado não passou na validação.")
            return nil
        end
    end

    local assetOk, assetId = pcall(assetGetter, LOGO_PATH)
    if not assetOk or type(assetId) ~= "string" or assetId == "" then
        LOGO_LOAD_STATUS = "Executor não registrou a PNG: " .. tostring(assetId)
        warn("[Player Detector] Falha ao registrar PNG: " .. tostring(assetId))
        return nil
    end

    LOGO_LOAD_STATUS = "PNG original carregada como asset local"
    print("[Player Detector] Logo original carregada como asset local.")
    return assetId
end

local LOGO_IMAGE = loadLogoImage()

local function addLogoImage(parent, position, size, zIndex)
    local image = make("ImageLabel", {
        Name = "PlayerDetectorOriginalLogo",
        Position = position,
        Size = size,
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Image = LOGO_IMAGE or "",
        ScaleType = Enum.ScaleType.Fit,
        ImageTransparency = 0,
        ImageColor3 = Color3.new(1, 1, 1),
        Visible = LOGO_IMAGE ~= nil,
        ZIndex = zIndex or 21,
    }, parent)

    if LOGO_IMAGE then
        pcall(function()
            game:GetService("ContentProvider"):PreloadAsync({image})
        end)
    end

    return image
end

local function createLogo(parent, position, size, zIndex)
    local logo = make("Frame", {
        Position = position,
        Size = size,
        BackgroundColor3 = COLORS.Background,
        BorderSizePixel = 0,
        ZIndex = zIndex or 20,
    }, parent)
    addCorner(logo, math.max(8, math.floor(size.X.Offset * 0.22)))
    addStroke(logo, COLORS.Gold, 0.08, 1.5)
    addGradient(logo, Color3.fromRGB(31, 18, 23), Color3.fromRGB(7, 7, 11), 135)

    addLogoImage(
        logo,
        UDim2.fromOffset(3, 3),
        UDim2.new(1, -6, 1, -6),
        (zIndex or 20) + 1
    )
    return logo
end


-- UI container selection; no external assets are required for the logo.
local uiParent
pcall(function()
    if type(gethui) == "function" then
        uiParent = gethui()
    end
end)
if not uiParent then
    uiParent = CoreGui
end

pcall(function()
    local oldInterface = uiParent:FindFirstChild("PlayerDetectorByTikTokLucas")
    if oldInterface then
        oldInterface:Destroy()
    end
end)

local screenGui = make("ScreenGui", {
    Name = "PlayerDetectorByTikTokLucas",
    ResetOnSpawn = false,
    IgnoreGuiInset = true,
    DisplayOrder = 999990,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
})

local parented = pcall(function()
    screenGui.Parent = uiParent
end)
if not parented then
    screenGui.Parent = LocalPlayer:WaitForChild("PlayerGui")
end

main = make("Frame", {
    Name = "Main",
    AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.fromScale(0.5, 0.5),
    Size = UDim2.fromOffset(940, 570),
    BackgroundColor3 = COLORS.Background,
    BorderSizePixel = 0,
    ClipsDescendants = true,
    ZIndex = 10,
}, screenGui)
addCorner(main, 16)
addStroke(main, COLORS.Gold, 0.12, 1.3)
addGradient(main, Color3.fromRGB(21, 13, 19), COLORS.Background, 35)

mainScale = make("UIScale", { Scale = 1 }, main)

-- Left navigation rail.
local sidebar = make("Frame", {
    Name = "Sidebar",
    Size = UDim2.new(0, 210, 1, 0),
    BackgroundColor3 = COLORS.Sidebar,
    BorderSizePixel = 0,
    ZIndex = 11,
}, main)
addStroke(sidebar, COLORS.Border, 0.6, 1)

createLogo(sidebar, UDim2.new(0.5, -43, 0, 16), UDim2.fromOffset(86, 86), 15)
createText(sidebar, "PLAYER DETECTOR", UDim2.new(0, 12, 0, 109), UDim2.new(1, -24, 0, 22), {
    color = COLORS.GoldBright, textSize = 15, font = Enum.Font.GothamBlack, align = Enum.TextXAlignment.Center,
})
createText(sidebar, "BY @TIKTOKLUCAS._.01", UDim2.new(0, 12, 0, 133), UDim2.new(1, -24, 0, 16), {
    color = COLORS.Muted, textSize = 8, font = Enum.Font.GothamBold, align = Enum.TextXAlignment.Center,
})
make("Frame", {
    Position = UDim2.fromOffset(18, 158),
    Size = UDim2.new(1, -36, 0, 1),
    BackgroundColor3 = COLORS.Gold,
    BackgroundTransparency = 0.45,
    BorderSizePixel = 0,
    ZIndex = 14,
}, sidebar)
make("Frame", {
    Position = UDim2.fromOffset(18, 161),
    Size = UDim2.new(1, -36, 0, 2),
    BackgroundColor3 = COLORS.RubyBright,
    BackgroundTransparency = 0.3,
    BorderSizePixel = 0,
    ZIndex = 14,
}, sidebar)

local navSpecs = {
    { key = "PLAYERS", title = "Jogadores", number = "01" },
    { key = "REPORT", title = "Relatório", number = "02" },
    { key = "MONITOR", title = "Monitor", number = "03" },
    { key = "SETTINGS", title = "Configurações", number = "04" },
    { key = "ABOUT", title = "Créditos", number = "05" },
}

local function setPage(pageName)
    if not pages[pageName] then
        return
    end
    currentPage = pageName

    for name, page in pairs(pages) do
        page.Visible = name == pageName
    end

    for name, button in pairs(navButtons) do
        local selected = name == pageName
        button.BackgroundColor3 = selected and Color3.fromRGB(55, 27, 34) or COLORS.Sidebar
        button.TextColor3 = selected and COLORS.GoldBright or COLORS.Muted
        local marker = button:FindFirstChild("ActiveMarker")
        if marker then
            marker.Visible = selected
        end
        local numberLabel = button:FindFirstChild("Number")
        if numberLabel then
            numberLabel.TextColor3 = selected and COLORS.GoldBright or COLORS.Muted
        end
    end
end

for index, spec in ipairs(navSpecs) do
    local button = make("TextButton", {
        Name = "Nav_" .. spec.key,
        Position = UDim2.fromOffset(12, 178 + (index - 1) * 53),
        Size = UDim2.fromOffset(186, 46),
        BackgroundColor3 = COLORS.Sidebar,
        BorderSizePixel = 0,
        AutoButtonColor = false,
        Text = "",
        ZIndex = 15,
    }, sidebar)
    addCorner(button, 9)

    local marker = make("Frame", {
        Name = "ActiveMarker",
        Position = UDim2.fromOffset(0, 8),
        Size = UDim2.fromOffset(3, 28),
        BackgroundColor3 = COLORS.GoldBright,
        BorderSizePixel = 0,
        Visible = spec.key == "PLAYERS",
        ZIndex = 17,
    }, button)
    addCorner(marker, 3)

    createText(button, spec.number, UDim2.fromOffset(13, 0), UDim2.fromOffset(28, 44), {
        color = spec.key == "PLAYERS" and COLORS.GoldBright or COLORS.Muted,
        textSize = 11,
        font = Enum.Font.GothamBlack,
        zIndex = 17,
    }).Name = "Number"

    createText(button, spec.title, UDim2.fromOffset(48, 0), UDim2.new(1, -55, 1, 0), {
        color = spec.key == "PLAYERS" and COLORS.GoldBright or COLORS.Muted,
        textSize = 13,
        font = Enum.Font.GothamBold,
        zIndex = 17,
    })

    connect(button.Activated, function()
        setPage(spec.key)
    end)
    navButtons[spec.key] = button
end

-- Creator mini-profile in the bottom of the sidebar.
local creatorCard = make("Frame", {
    Position = UDim2.new(0, 12, 1, -91),
    Size = UDim2.fromOffset(186, 76),
    BackgroundColor3 = COLORS.Panel2,
    BorderSizePixel = 0,
    ZIndex = 15,
}, sidebar)
addCorner(creatorCard, 10)
addStroke(creatorCard, COLORS.Border, 0.35, 1)

local avatarThumb = "rbxthumb://type=AvatarHeadShot&id=" .. tostring(ROBLOX_USER_ID) .. "&w=150&h=150"
local avatarImage = make("ImageLabel", {
    Name = "CreatorAvatar",
    Position = UDim2.fromOffset(9, 12),
    Size = UDim2.fromOffset(52, 52),
    BackgroundColor3 = COLORS.Panel3,
    BorderSizePixel = 0,
    Image = avatarThumb,
    ScaleType = Enum.ScaleType.Crop,
    ZIndex = 17,
}, creatorCard)
addCorner(avatarImage, 24)
addStroke(avatarImage, COLORS.Gold, 0.15, 1.2)

createText(creatorCard, ROBLOX_USERNAME, UDim2.fromOffset(70, 12), UDim2.fromOffset(108, 19), {
    color = COLORS.Text, textSize = 11, font = Enum.Font.GothamBold, truncate = true,
})
createText(creatorCard, "CRIADOR DO SCRIPT", UDim2.fromOffset(70, 34), UDim2.fromOffset(108, 14), {
    color = COLORS.Gold, textSize = 7, font = Enum.Font.GothamBold, truncate = true,
})
createText(creatorCard, "ID " .. tostring(ROBLOX_USER_ID), UDim2.fromOffset(70, 51), UDim2.fromOffset(108, 12), {
    color = COLORS.Muted, textSize = 8, font = Enum.Font.Gotham, truncate = true,
})

-- Main topbar.
local topbar = make("Frame", {
    Name = "Topbar",
    Position = UDim2.fromOffset(225, 13),
    Size = UDim2.new(1, -240, 0, 66),
    BackgroundColor3 = COLORS.Panel,
    BorderSizePixel = 0,
    ZIndex = 12,
}, main)
addCorner(topbar, 11)
addStroke(topbar, COLORS.Border, 0.35, 1)
addGradient(topbar, Color3.fromRGB(39, 19, 30), COLORS.Panel, 0)

pageTitle = createText(topbar, "JOGADORES", UDim2.fromOffset(17, 8), UDim2.new(1, -120, 0, 25), {
    color = COLORS.GoldBright, textSize = 21, font = Enum.Font.GothamBlack,
})
pageSubtitle = createText(topbar, "Análise dos jogadores presentes na sessão", UDim2.fromOffset(18, 33), UDim2.new(1, -125, 0, 17), {
    color = COLORS.Muted, textSize = 11, font = Enum.Font.Gotham,
})

local minimizeButton = createButton(topbar, "—", UDim2.new(1, -76, 0, 14), UDim2.fromOffset(27, 27), {
    background = COLORS.Panel3, textColor = COLORS.GoldBright, textSize = 16, radius = 8,
})
local closeButton = createButton(topbar, "×", UDim2.new(1, -41, 0, 14), UDim2.fromOffset(27, 27), {
    background = Color3.fromRGB(66, 19, 34), textColor = COLORS.RubyBright, textSize = 17, radius = 8,
})

-- Page host.
local pageHost = make("Frame", {
    Name = "PageHost",
    Position = UDim2.fromOffset(225, 90),
    Size = UDim2.new(1, -240, 1, -143),
    BackgroundTransparency = 1,
    ZIndex = 12,
}, main)

local function createPage(name)
    local page = make("Frame", {
        Name = name,
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        Visible = false,
        ZIndex = 13,
    }, pageHost)
    pages[name] = page
    return page
end

-- PLAYERS PAGE.
local playersPage = createPage("PLAYERS")

local statsHolder = make("Frame", {
    Position = UDim2.fromOffset(0, 0),
    Size = UDim2.new(1, 0, 0, 78),
    BackgroundTransparency = 1,
    ZIndex = 14,
}, playersPage)

local statsDefinitions = {
    { title = "NORMAIS", color = COLORS.Green },
    { title = "OBSERVAR", color = COLORS.Yellow },
    { title = "SUSPEITA MÉDIA", color = COLORS.Orange },
    { title = "SUSPEITA ALTA", color = COLORS.Red },
}
for index, definition in ipairs(statsDefinitions) do
    local card = make("Frame", {
        Position = UDim2.new((index - 1) * 0.25, (index - 1) * 5, 0, 0),
        Size = UDim2.new(0.25, -5, 1, 0),
        BackgroundColor3 = COLORS.Panel,
        BorderSizePixel = 0,
        ZIndex = 14,
    }, statsHolder)
    addCorner(card, 10)
    addStroke(card, COLORS.Border, 0.38, 1)
    make("Frame", {
        Position = UDim2.fromOffset(10, 11),
        Size = UDim2.fromOffset(3, 49),
        BackgroundColor3 = definition.color,
        BorderSizePixel = 0,
        ZIndex = 15,
    }, card)
    local value = createText(card, "0", UDim2.fromOffset(21, 8), UDim2.new(1, -28, 0, 29), {
        color = definition.color, textSize = 26, font = Enum.Font.GothamBlack, zIndex = 16,
    })
    createText(card, definition.title, UDim2.fromOffset(22, 39), UDim2.new(1, -28, 0, 18), {
        color = COLORS.Muted, textSize = 9, font = Enum.Font.GothamBold, zIndex = 16, truncate = true,
    })
    statValues[index] = value
end

local playerPanel = make("Frame", {
    Position = UDim2.fromOffset(0, 88),
    Size = UDim2.new(1, 0, 1, -88),
    BackgroundColor3 = COLORS.Panel,
    BorderSizePixel = 0,
    ZIndex = 14,
}, playersPage)
addCorner(playerPanel, 11)
addStroke(playerPanel, COLORS.Border, 0.35, 1)

createText(playerPanel, "JOGADORES NA SESSÃO", UDim2.fromOffset(14, 9), UDim2.new(1, -28, 0, 19), {
    color = COLORS.GoldBright, textSize = 13, font = Enum.Font.GothamBlack, zIndex = 16,
})
createText(playerPanel, "Atualização automática • sinais de comportamento observáveis", UDim2.fromOffset(14, 28), UDim2.new(1, -120, 0, 15), {
    color = COLORS.Muted, textSize = 10, zIndex = 16,
})

local liveBadge = make("Frame", {
    AnchorPoint = Vector2.new(1, 0),
    Position = UDim2.new(1, -12, 0, 8),
    Size = UDim2.fromOffset(94, 24),
    BackgroundColor3 = Color3.fromRGB(18, 39, 29),
    BorderSizePixel = 0,
    ZIndex = 16,
}, playerPanel)
addCorner(liveBadge, 12)
local liveDot = make("Frame", {
    Position = UDim2.fromOffset(9, 8),
    Size = UDim2.fromOffset(7, 7),
    BackgroundColor3 = COLORS.Green,
    BorderSizePixel = 0,
    ZIndex = 17,
}, liveBadge)
addCorner(liveDot, 4)
createText(liveBadge, "EM TEMPO REAL", UDim2.fromOffset(22, 0), UDim2.new(1, -25, 1, 0), {
    color = COLORS.Green, textSize = 7, font = Enum.Font.GothamBlack, zIndex = 17,
})

playerScroll = make("ScrollingFrame", {
    Name = "PlayerList",
    Position = UDim2.fromOffset(10, 54),
    Size = UDim2.new(1, -20, 1, -64),
    BackgroundTransparency = 1,
    BorderSizePixel = 0,
    ScrollBarThickness = 3,
    ScrollBarImageColor3 = COLORS.Gold,
    CanvasSize = UDim2.new(0, 0, 0, 0),
    AutomaticCanvasSize = Enum.AutomaticSize.Y,
    ZIndex = 15,
}, playerPanel)
make("UIListLayout", { Padding = UDim.new(0, 5), SortOrder = Enum.SortOrder.LayoutOrder }, playerScroll)

-- REPORT PAGE.
local reportPage = createPage("REPORT")
local reportTop = make("Frame", {
    Size = UDim2.new(1, 0, 0, 60),
    BackgroundColor3 = COLORS.Panel,
    BorderSizePixel = 0,
    ZIndex = 14,
}, reportPage)
addCorner(reportTop, 10)
addStroke(reportTop, COLORS.Border, 0.4, 1)
createText(reportTop, "RELATÓRIO DE ANÁLISE", UDim2.fromOffset(14, 7), UDim2.new(1, -28, 0, 22), {
    color = COLORS.GoldBright, textSize = 13, font = Enum.Font.GothamBlack, zIndex = 16,
})
reportStatus = createText(reportTop, "Gere um relatório para revisar, editar e copiar.", UDim2.fromOffset(15, 31), UDim2.new(1, -30, 0, 17), {
    color = COLORS.Muted, textSize = 9, zIndex = 16,
})

local reportActions = make("Frame", {
    Position = UDim2.fromOffset(0, 70),
    Size = UDim2.new(1, 0, 0, 40),
    BackgroundTransparency = 1,
    ZIndex = 15,
}, reportPage)

local generateReportButton = createButton(reportActions, "GERAR RELATÓRIO", UDim2.fromOffset(0, 0), UDim2.fromOffset(150, 36), {
    background = Color3.fromRGB(66, 42, 18), textColor = COLORS.GoldBright, stroke = COLORS.Gold, hover = Color3.fromRGB(87, 55, 21),
})
local editReportButton = createButton(reportActions, "EDITAR RELATÓRIO", UDim2.fromOffset(159, 0), UDim2.fromOffset(145, 36), {
    background = COLORS.Panel2, textColor = COLORS.Text,
})
local copyReportButton = createButton(reportActions, "COPIAR TEXTO", UDim2.fromOffset(313, 0), UDim2.fromOffset(135, 36), {
    background = Color3.fromRGB(63, 19, 35), textColor = Color3.fromRGB(255, 177, 188), stroke = COLORS.Ruby,
})
local lockReportButton = createButton(reportActions, "BLOQUEADO", UDim2.new(1, -116, 0, 0), UDim2.fromOffset(116, 36), {
    background = COLORS.Panel2, textColor = COLORS.Muted,
})

reportBox = make("TextBox", {
    Name = "EditableReport",
    Position = UDim2.fromOffset(0, 119),
    Size = UDim2.new(1, 0, 1, -119),
    BackgroundColor3 = COLORS.Panel,
    BorderSizePixel = 0,
    ClearTextOnFocus = false,
    MultiLine = true,
    TextWrapped = true,
    TextXAlignment = Enum.TextXAlignment.Left,
    TextYAlignment = Enum.TextYAlignment.Top,
    TextEditable = false,
    Text = "Nenhum relatório gerado.\n\nClique em GERAR RELATÓRIO para criar uma fotografia da análise atual. Depois, você poderá revisar, editar e decidir se deseja copiar.",
    TextColor3 = COLORS.Text,
    TextSize = 10,
    Font = Enum.Font.Code,
    ZIndex = 15,
}, reportPage)
addCorner(reportBox, 10)
addStroke(reportBox, COLORS.Border, 0.35, 1)
make("UIPadding", {
    PaddingTop = UDim.new(0, 12),
    PaddingBottom = UDim.new(0, 10),
    PaddingLeft = UDim.new(0, 12),
    PaddingRight = UDim.new(0, 12),
}, reportBox)

-- MONITOR PAGE.
local monitorPage = createPage("MONITOR")
local monitorHeader = make("Frame", {
    Size = UDim2.new(1, 0, 0, 75),
    BackgroundTransparency = 1,
    ZIndex = 14,
}, monitorPage)

local memoryCard = make("Frame", {
    Position = UDim2.fromOffset(0, 0),
    Size = UDim2.new(0.5, -5, 1, 0),
    BackgroundColor3 = COLORS.Panel,
    BorderSizePixel = 0,
    ZIndex = 14,
}, monitorHeader)
addCorner(memoryCard, 10)
addStroke(memoryCard, COLORS.Border, 0.4, 1)
createText(memoryCard, "MEMÓRIA DO CLIENTE LOCAL", UDim2.fromOffset(13, 10), UDim2.new(1, -26, 0, 16), {
    color = COLORS.Muted, textSize = 8, font = Enum.Font.GothamBold,
})
memoryValue = createText(memoryCard, localMemoryText, UDim2.fromOffset(13, 30), UDim2.new(1, -26, 0, 27), {
    color = COLORS.GoldBright, textSize = 17, font = Enum.Font.GothamBlack,
})

local fpsCard = make("Frame", {
    Position = UDim2.new(0.5, 5, 0, 0),
    Size = UDim2.new(0.5, -5, 1, 0),
    BackgroundColor3 = COLORS.Panel,
    BorderSizePixel = 0,
    ZIndex = 14,
}, monitorHeader)
addCorner(fpsCard, 10)
addStroke(fpsCard, COLORS.Border, 0.4, 1)
createText(fpsCard, "FPS DESTE CLIENTE", UDim2.fromOffset(13, 10), UDim2.new(1, -26, 0, 16), {
    color = COLORS.Muted, textSize = 8, font = Enum.Font.GothamBold,
})
fpsValue = createText(fpsCard, localFpsText, UDim2.fromOffset(13, 30), UDim2.new(1, -26, 0, 27), {
    color = COLORS.GoldBright, textSize = 17, font = Enum.Font.GothamBlack,
})

local logPanel = make("Frame", {
    Position = UDim2.fromOffset(0, 85),
    Size = UDim2.new(1, 0, 1, -85),
    BackgroundColor3 = COLORS.Panel,
    BorderSizePixel = 0,
    ZIndex = 14,
}, monitorPage)
addCorner(logPanel, 10)
addStroke(logPanel, COLORS.Border, 0.4, 1)
createText(logPanel, "LOGS DISPONÍVEIS NESTE CLIENTE", UDim2.fromOffset(13, 8), UDim2.new(1, -26, 0, 19), {
    color = COLORS.GoldBright, textSize = 10, font = Enum.Font.GothamBlack,
})
createText(logPanel, "Não são os consoles privados dos outros jogadores.", UDim2.fromOffset(13, 27), UDim2.new(1, -26, 0, 15), {
    color = COLORS.Muted, textSize = 8,
})
logScroll = make("ScrollingFrame", {
    Name = "LogList",
    Position = UDim2.fromOffset(10, 48),
    Size = UDim2.new(1, -20, 1, -58),
    BackgroundTransparency = 1,
    BorderSizePixel = 0,
    ScrollBarThickness = 3,
    ScrollBarImageColor3 = COLORS.Gold,
    CanvasSize = UDim2.new(0, 0, 0, 0),
    AutomaticCanvasSize = Enum.AutomaticSize.Y,
    ZIndex = 15,
}, logPanel)
make("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, logScroll)

-- SETTINGS PAGE.
local settingsPage = createPage("SETTINGS")
local settingsPanel = make("Frame", {
    Size = UDim2.fromScale(1, 1),
    BackgroundColor3 = COLORS.Panel,
    BorderSizePixel = 0,
    ZIndex = 14,
}, settingsPage)
addCorner(settingsPanel, 11)
addStroke(settingsPanel, COLORS.Border, 0.35, 1)
createText(settingsPanel, "CONFIGURAÇÕES DO DETECTOR", UDim2.fromOffset(16, 13), UDim2.new(1, -32, 0, 23), {
    color = COLORS.GoldBright, textSize = 13, font = Enum.Font.GothamBlack,
})
createText(settingsPanel, "Ajuste os elementos visuais e consulte os critérios usados na análise.", UDim2.fromOffset(16, 39), UDim2.new(1, -32, 0, 18), {
    color = COLORS.Muted, textSize = 9,
})

espToggleButton = createButton(settingsPanel, "ESP: ATIVADO", UDim2.fromOffset(16, 77), UDim2.fromOffset(170, 38), {
    background = Color3.fromRGB(19, 55, 38), textColor = COLORS.Green, stroke = COLORS.Green,
})
createText(settingsPanel, "ESP mostra o contorno e o nome dos jogadores com a cor da classificação atual.", UDim2.fromOffset(199, 77), UDim2.new(1, -215, 0, 38), {
    color = COLORS.Text, textSize = 9, wrapped = true,
})

local palettePanel = make("Frame", {
    Position = UDim2.fromOffset(16, 132),
    Size = UDim2.new(1, -32, 0, 142),
    BackgroundColor3 = COLORS.Panel2,
    BorderSizePixel = 0,
    ZIndex = 15,
}, settingsPanel)
addCorner(palettePanel, 9)
createText(palettePanel, "LEGENDA DE CLASSIFICAÇÃO", UDim2.fromOffset(12, 8), UDim2.new(1, -24, 0, 18), {
    color = COLORS.GoldBright, textSize = 9, font = Enum.Font.GothamBlack,
})

local legendRows = {
    { text = "Verde  •  Normal", color = COLORS.Green },
    { text = "Amarelo  •  Observar", color = COLORS.Yellow },
    { text = "Laranja  •  Suspeita média", color = COLORS.Orange },
    { text = "Vermelho  •  Suspeita alta", color = COLORS.Red },
    { text = "Preto  •  Confirmação confiável do servidor", color = COLORS.Text },
}
for index, item in ipairs(legendRows) do
    make("Frame", {
        Position = UDim2.fromOffset(13, 32 + (index - 1) * 20),
        Size = UDim2.fromOffset(8, 8),
        BackgroundColor3 = item.color,
        BorderSizePixel = 0,
        ZIndex = 16,
    }, palettePanel)
    createText(palettePanel, item.text, UDim2.fromOffset(30, 27 + (index - 1) * 20), UDim2.new(1, -40, 0, 18), {
        color = COLORS.Text, textSize = 8, zIndex = 16,
    })
end

createText(settingsPanel,
    "PERFIL BROOKHAVEN: skate até cerca de 50 fica abaixo do limite; jogadores sentados em carros/aeronaves são ignorados; saltos e movimentos no ar não pontuam; teletransportes para casas/lugares e correções de posição reiniciam a amostragem em vez de gerar suspeita. Isso reduz falsos positivos, mas também pode deixar de marcar alguns voos por script. Não confirma executores nem lê scripts privados.",
    UDim2.fromOffset(16, 290), UDim2.new(1, -32, 0, 76), {
        color = COLORS.Muted, textSize = 9, wrapped = true, verticalAlign = Enum.TextYAlignment.Top,
    }
)

-- ABOUT / CREDITS PAGE.
local aboutPage = createPage("ABOUT")
local aboutPanel = make("Frame", {
    Size = UDim2.fromScale(1, 1),
    BackgroundColor3 = COLORS.Panel,
    BorderSizePixel = 0,
    ZIndex = 14,
}, aboutPage)
addCorner(aboutPanel, 11)
addStroke(aboutPanel, COLORS.Border, 0.35, 1)

createLogo(aboutPanel, UDim2.fromOffset(18, 20), UDim2.fromOffset(80, 80), 17)
createText(aboutPanel, "PLAYER DETECTOR", UDim2.fromOffset(114, 23), UDim2.new(1, -130, 0, 26), {
    color = COLORS.GoldBright, textSize = 18, font = Enum.Font.GothamBlack,
})
createText(aboutPanel, "By @tiktoklucas._.01", UDim2.fromOffset(115, 51), UDim2.new(1, -130, 0, 19), {
    color = COLORS.Muted, textSize = 10, font = Enum.Font.GothamBold,
})
createText(aboutPanel, "Versão " .. VERSION .. "  •  Interface RUBY / GOLD / BLACK", UDim2.fromOffset(115, 72), UDim2.new(1, -130, 0, 17), {
    color = COLORS.Gold, textSize = 8,
})

make("Frame", {
    Position = UDim2.fromOffset(17, 119),
    Size = UDim2.new(1, -34, 0, 1),
    BackgroundColor3 = COLORS.Border,
    BorderSizePixel = 0,
    ZIndex = 16,
}, aboutPanel)

local aboutAvatar = make("ImageLabel", {
    Position = UDim2.fromOffset(20, 140),
    Size = UDim2.fromOffset(76, 76),
    BackgroundColor3 = COLORS.Panel3,
    BorderSizePixel = 0,
    Image = avatarThumb,
    ScaleType = Enum.ScaleType.Crop,
    ZIndex = 17,
}, aboutPanel)
addCorner(aboutAvatar, 38)
addStroke(aboutAvatar, COLORS.Gold, 0.05, 2)

createText(aboutPanel, "CRIADOR", UDim2.fromOffset(112, 140), UDim2.fromOffset(120, 17), {
    color = COLORS.Gold, textSize = 8, font = Enum.Font.GothamBlack,
})
createText(aboutPanel, ROBLOX_USERNAME, UDim2.fromOffset(112, 160), UDim2.new(1, -130, 0, 23), {
    color = COLORS.Text, textSize = 15, font = Enum.Font.GothamBlack,
})
createText(aboutPanel, "Roblox User ID: " .. tostring(ROBLOX_USER_ID), UDim2.fromOffset(112, 185), UDim2.new(1, -130, 0, 17), {
    color = COLORS.Muted, textSize = 9,
})
createText(aboutPanel, "TikTok: " .. TIKTOK_USERNAME, UDim2.fromOffset(20, 235), UDim2.new(1, -40, 0, 22), {
    color = COLORS.GoldBright, textSize = 11, font = Enum.Font.GothamBold,
})
createText(aboutPanel, "Feito por Lucas. Obrigado por usar o Player Detector!", UDim2.fromOffset(20, 262), UDim2.new(1, -40, 0, 35), {
    color = COLORS.Muted, textSize = 9, wrapped = true, verticalAlign = Enum.TextYAlignment.Top,
})

local copyRobloxLinkButton = createButton(aboutPanel, "COPIAR LINK DO ROBLOX", UDim2.fromOffset(20, 315), UDim2.fromOffset(205, 37), {
    background = Color3.fromRGB(66, 42, 18), textColor = COLORS.GoldBright, stroke = COLORS.Gold,
})
local copyTikTokButton = createButton(aboutPanel, "COPIAR LINK DO TIKTOK", UDim2.fromOffset(237, 315), UDim2.fromOffset(190, 37), {
    background = Color3.fromRGB(63, 19, 35), textColor = Color3.fromRGB(255, 177, 188), stroke = COLORS.Ruby,
})

logoStatusLabel = createText(
    aboutPanel,
    LOGO_IMAGE and "LOGO: IMAGEM ORIGINAL CARREGADA" or ("LOGO: " .. LOGO_LOAD_STATUS),
    UDim2.fromOffset(20, 362),
    UDim2.new(1, -40, 0, 18),
    {
        color = LOGO_IMAGE and COLORS.Green or COLORS.Yellow,
        textSize = 8,
        font = Enum.Font.GothamBold,
    }
)

-- Footer.
local footer = make("Frame", {
    Position = UDim2.new(0, 225, 1, -40),
    Size = UDim2.new(1, -240, 0, 28),
    BackgroundColor3 = COLORS.Panel,
    BorderSizePixel = 0,
    ZIndex = 14,
}, main)
addCorner(footer, 8)
addStroke(footer, COLORS.Border, 0.55, 1)
addLogoImage(footer, UDim2.fromOffset(8, 4), UDim2.fromOffset(21, 21), 16)
createText(footer, TITLE .. "   •   Desenvolvido por " .. ROBLOX_USERNAME, UDim2.fromOffset(35, 0), UDim2.new(1, -45, 1, 0), {
    color = COLORS.Muted, textSize = 8, font = Enum.Font.GothamBold,
})

-- Minimized state: a single branded logo button.
miniButton = make("TextButton", {
    Name = "MiniLogo",
    AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.new(0, 55, 0.5, 0),
    Size = UDim2.fromOffset(68, 68),
    BackgroundColor3 = COLORS.Background,
    BorderSizePixel = 0,
    Text = "",
    Visible = false,
    AutoButtonColor = false,
    ZIndex = 100,
}, screenGui)
addCorner(miniButton, 18)
addStroke(miniButton, COLORS.GoldBright, 0, 2)
addStroke(miniButton, COLORS.RubyBright, 0.58, 4)
addGradient(miniButton, Color3.fromRGB(59, 23, 36), COLORS.Background, 45)
addLogoImage(miniButton, UDim2.fromOffset(4, 4), UDim2.new(1, -8, 1, -8), 102)

local miniScale = make("UIScale", { Scale = 0 }, miniButton)

-- Intro loading overlay, centered on the panel.
loadingOverlay = make("Frame", {
    Name = "LoadingScreen",
    Size = UDim2.fromScale(1, 1),
    BackgroundColor3 = COLORS.Background,
    BorderSizePixel = 0,
    ZIndex = 200,
}, main)
addGradient(loadingOverlay, Color3.fromRGB(31, 10, 22), COLORS.Background, 90)

local loadingLogo = createLogo(loadingOverlay, UDim2.new(0.5, -39, 0.5, -112), UDim2.fromOffset(78, 78), 202)
local spinner = make("Frame", {
    Name = "LoadingRing",
    Position = UDim2.new(0.5, -27, 0.5, -25),
    Size = UDim2.fromOffset(54, 54),
    BackgroundTransparency = 1,
    BorderSizePixel = 0,
    ZIndex = 205,
}, loadingOverlay)
addCorner(spinner, 27)
addStroke(spinner, COLORS.GoldBright, 0.08, 3)
local spinnerDot = make("Frame", {
    Position = UDim2.new(0.5, -4, 0, -2),
    Size = UDim2.fromOffset(8, 8),
    BackgroundColor3 = COLORS.RubyBright,
    BorderSizePixel = 0,
    ZIndex = 206,
}, spinner)
addCorner(spinnerDot, 4)
local loadingTitle = createText(loadingOverlay, "PLAYER DETECTOR", UDim2.new(0.5, -190, 0.5, 42), UDim2.fromOffset(380, 30), {
    color = COLORS.GoldBright, textSize = 18, font = Enum.Font.GothamBlack, align = Enum.TextXAlignment.Center, zIndex = 205,
})
local loadingSubtitle = createText(loadingOverlay, "By @tiktoklucas._.01", UDim2.new(0.5, -190, 0.5, 72), UDim2.fromOffset(380, 20), {
    color = COLORS.Muted, textSize = 10, font = Enum.Font.GothamBold, align = Enum.TextXAlignment.Center, zIndex = 205,
})
local loadingStatus = createText(loadingOverlay, "INICIALIZANDO SISTEMA...", UDim2.new(0.5, -190, 0.5, 106), UDim2.fromOffset(380, 18), {
    color = COLORS.Text, textSize = 8, font = Enum.Font.GothamBold, align = Enum.TextXAlignment.Center, zIndex = 205,
})

local loadingTrack = make("Frame", {
    Position = UDim2.new(0.5, -125, 0.5, 137),
    Size = UDim2.fromOffset(250, 4),
    BackgroundColor3 = COLORS.Panel3,
    BorderSizePixel = 0,
    ZIndex = 205,
}, loadingOverlay)
addCorner(loadingTrack, 4)
local loadingFill = make("Frame", {
    Size = UDim2.new(0, 0, 1, 0),
    BackgroundColor3 = COLORS.GoldBright,
    BorderSizePixel = 0,
    ZIndex = 206,
}, loadingTrack)
addCorner(loadingFill, 4)

local spinTween = TweenService:Create(
    spinner,
    TweenInfo.new(1.1, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1),
    { Rotation = 360 }
)
spinTween:Play()
tween(loadingFill, 1.8, { Size = UDim2.new(1, 0, 1, 0) }, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)

-- Scanner and ESP logic.
local function destroyCharacterVisuals(entry)
    if entry.highlight then
        pcall(function() entry.highlight:Destroy() end)
        entry.highlight = nil
    end
    if entry.billboard then
        pcall(function() entry.billboard:Destroy() end)
        entry.billboard = nil
    end
end

local function attachCharacter(player, character)
    local entry = entries[player]
    if not entry or not character then
        return
    end

    destroyCharacterVisuals(entry)
    entry.character = character
    entry.lastPosition = nil
    entry.lastSampleTime = nil
    entry.fastSamples = 0
    entry.walkSpeedSamples = 0
    entry.teleportGraceUntil = 0

    entry.highlight = make("Highlight", {
        Name = "PlayerDetectorHighlight",
        Adornee = character,
        Enabled = espEnabled,
        FillColor = getStateColor(entry),
        OutlineColor = getStateColor(entry),
        FillTransparency = 0.88,
        OutlineTransparency = 0,
        DepthMode = Enum.HighlightDepthMode.AlwaysOnTop,
    }, character)

    local billboard = make("BillboardGui", {
        Name = "PlayerDetectorTag",
        Adornee = character:FindFirstChild("Head") or character:FindFirstChild("HumanoidRootPart"),
        Size = UDim2.fromOffset(190, 31),
        StudsOffset = Vector3.new(0, 3.1, 0),
        AlwaysOnTop = true,
        MaxDistance = 2000,
        Enabled = espEnabled,
    }, character)

    local background = make("Frame", {
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = COLORS.Background,
        BackgroundTransparency = 0.10,
        BorderSizePixel = 0,
    }, billboard)
    addCorner(background, 7)
    addStroke(background, COLORS.Gold, 0.5, 1)

    local label = createText(background, player.DisplayName .. " • NORMAL", UDim2.fromOffset(5, 0), UDim2.new(1, -10, 1, 0), {
        color = COLORS.Green, textSize = 9, font = Enum.Font.GothamBold, align = Enum.TextXAlignment.Center,
    })

    entry.billboard = billboard
    entry.billboardText = label
end

local function removeEntry(player)
    local entry = entries[player]
    if not entry then return end
    destroyCharacterVisuals(entry)
    entries[player] = nil
end

local function setupPlayer(player)
    if player == LocalPlayer or entries[player] then return end

    local entry = {
        player = player,
        score = 0,
        reasons = {},
        lastPosition = nil,
        lastSampleTime = nil,
        fastSamples = 0,
        walkSpeedSamples = 0,
        teleportGraceUntil = 0,
        serverConfirmed = false,
        confirmationReason = nil,
    }
    entries[player] = entry

    connect(player.CharacterAdded, function(character)
        attachCharacter(player, character)
    end)

    if player.Character then
        attachCharacter(player, player.Character)
    end
end

local function analyzePlayer(player, entry, now)
    local character = player.Character
    if not character then
        entry.score, entry.reasons = 0, {}
        entry.lastPosition, entry.lastSampleTime = nil, nil
        entry.fastSamples, entry.walkSpeedSamples = 0, 0
        entry.teleportGraceUntil = 0
        return
    end

    local humanoid = character:FindFirstChildOfClass("Humanoid")
    local root = character:FindFirstChild("HumanoidRootPart")
    if not humanoid or not root or humanoid.Health <= 0 then
        entry.score, entry.reasons = 0, {}
        entry.lastPosition, entry.lastSampleTime = nil, nil
        entry.fastSamples, entry.walkSpeedSamples = 0, 0
        return
    end

    -- A seated character may be in a normal car, skateboard-like vehicle,
    -- aircraft, or another Brookhaven vehicle. Do not score its vehicle speed.
    if humanoid.SeatPart ~= nil then
        entry.score, entry.reasons = 0, {}
        entry.lastPosition, entry.lastSampleTime = nil, nil
        entry.fastSamples, entry.walkSpeedSamples = 0, 0
        entry.teleportGraceUntil = 0
        return
    end

    -- Trampolines and flying vehicles can leave a character airborne.
    -- Do not use airborne movement as a speed/teleport signal.
    local humanoidState = humanoid:GetState()
    local airborne = humanoid.FloorMaterial == Enum.Material.Air
        or humanoidState == Enum.HumanoidStateType.Jumping
        or humanoidState == Enum.HumanoidStateType.Freefall
        or humanoidState == Enum.HumanoidStateType.FallingDown
        or humanoidState == Enum.HumanoidStateType.Physics

    if airborne then
        entry.score, entry.reasons = 0, {}
        entry.lastPosition, entry.lastSampleTime = nil, nil
        entry.fastSamples, entry.walkSpeedSamples = 0, 0
        return
    end

    local position = root.Position
    entry.fastSamples = entry.fastSamples or 0
    entry.walkSpeedSamples = entry.walkSpeedSamples or 0
    entry.teleportGraceUntil = entry.teleportGraceUntil or 0

    -- Treat a sudden position snap as a possible Brookhaven house/location
    -- teleport (or a replication/lag correction), not as proof of an exploit.
    if entry.lastPosition and entry.lastSampleTime then
        local elapsed = math.max(now - entry.lastSampleTime, 0.05)
        local displacement = (position - entry.lastPosition).Magnitude

        if displacement >= SETTINGS.TeleportSnapDistance
            and elapsed <= SETTINGS.TeleportSnapWindow then
            entry.teleportGraceUntil = now + SETTINGS.TeleportGracePeriod
            entry.lastPosition = position
            entry.lastSampleTime = now
            entry.score, entry.reasons = 0, {}
            entry.fastSamples, entry.walkSpeedSamples = 0, 0
            return
        end
    end

    -- Ignore movement samples briefly after a house/place teleport.
    if now < entry.teleportGraceUntil then
        entry.lastPosition = position
        entry.lastSampleTime = now
        entry.score, entry.reasons = 0, {}
        entry.fastSamples, entry.walkSpeedSamples = 0, 0
        return
    end

    local reasons = {}
    local score = 0

    -- A normal Brookhaven skate can reach about 50; require a sustained
    -- character WalkSpeed above 60 before adding any score.
    if humanoid.WalkSpeed > SETTINGS.UnusualWalkSpeed then
        entry.walkSpeedSamples += 1
    else
        entry.walkSpeedSamples = math.max(entry.walkSpeedSamples - 1, 0)
    end

    if entry.walkSpeedSamples >= 2 then
        score += 30
        table.insert(reasons, "WalkSpeed elevado e persistente")
    end

    if entry.lastPosition and entry.lastSampleTime then
        local elapsed = math.max(now - entry.lastSampleTime, 0.05)
        local delta = position - entry.lastPosition
        local horizontalDistance = Vector3.new(delta.X, 0, delta.Z).Magnitude
        local horizontalSpeed = horizontalDistance / elapsed

        -- Only sustained, on-ground, unseated movement is considered.
        if horizontalSpeed > SETTINGS.FastHorizontalSpeed then
            entry.fastSamples += 1
        else
            entry.fastSamples = math.max(entry.fastSamples - 1, 0)
        end

        if entry.fastSamples >= 2 then
            score += 35
            table.insert(reasons, "Deslocamento horizontal muito rápido e sustentado")
        end
    else
        entry.fastSamples = 0
    end

    -- Jump height is not scored: trampolines and airborne vehicle mechanics
    -- are normal Brookhaven gameplay. Large position snaps are also never scored.
    entry.lastPosition = position
    entry.lastSampleTime = now
    entry.score = math.clamp(score, 0, 100)
    entry.reasons = reasons
end

local function updateEntryVisual(entry)
    local color = getStateColor(entry)

    if entry.highlight then
        entry.highlight.Enabled = espEnabled
        entry.highlight.FillColor = color
        entry.highlight.OutlineColor = color
    end

    if entry.billboard then
        entry.billboard.Enabled = espEnabled
        local character = entry.character
        if character then
            entry.billboard.Adornee = character:FindFirstChild("Head") or character:FindFirstChild("HumanoidRootPart")
        end
    end

    if entry.billboardText then
        entry.billboardText.Text = entry.player.DisplayName .. " • " .. getState(entry) .. " • " .. tostring(entry.score)
        entry.billboardText.TextColor3 = color
    end
end

local function updateEspButton()
    if not espToggleButton then return end
    espToggleButton.Text = espEnabled and "ESP: ATIVADO" or "ESP: DESATIVADO"
    espToggleButton.TextColor3 = espEnabled and COLORS.Green or COLORS.Muted
    espToggleButton.BackgroundColor3 = espEnabled and Color3.fromRGB(19, 55, 38) or COLORS.Panel2
    for _, entry in pairs(entries) do
        updateEntryVisual(entry)
    end
end

local function updateStats()
    local counts = { normal = 0, observe = 0, medium = 0, high = 0 }
    for _, entry in pairs(entries) do
        local state = getState(entry)
        if state == "NORMAL" then
            counts.normal += 1
        elseif state == "OBSERVAR" then
            counts.observe += 1
        elseif state == "SUSPEITA MÉDIA" then
            counts.medium += 1
        elseif state == "SUSPEITA ALTA" or state == "CONFIRMADO" then
            counts.high += 1
        end
    end

    statValues[1].Text = tostring(counts.normal)
    statValues[2].Text = tostring(counts.observe)
    statValues[3].Text = tostring(counts.medium)
    statValues[4].Text = tostring(counts.high)
end

local function refreshPlayerList()
    for _, child in ipairs(playerScroll:GetChildren()) do
        if child:IsA("GuiObject") then child:Destroy() end
    end

    local sorted = {}
    for _, entry in pairs(entries) do table.insert(sorted, entry) end
    table.sort(sorted, function(a, b)
        if a.score == b.score then
            return a.player.Name:lower() < b.player.Name:lower()
        end
        return a.score > b.score
    end)

    if #sorted == 0 then
        createText(playerScroll, "Nenhum outro jogador encontrado nesta sessão.", UDim2.fromOffset(8, 0), UDim2.new(1, -16, 0, 38), {
            color = COLORS.Muted, textSize = 10,
        })
        return
    end

    for index, entry in ipairs(sorted) do
        local color = getStateColor(entry)
        local row = make("Frame", {
            Size = UDim2.new(1, -6, 0, 58),
            BackgroundColor3 = COLORS.Panel2,
            BorderSizePixel = 0,
            LayoutOrder = index,
            ZIndex = 16,
        }, playerScroll)
        addCorner(row, 9)
        addStroke(row, COLORS.Border, 0.72, 1)

        make("Frame", {
            Position = UDim2.fromOffset(0, 9),
            Size = UDim2.fromOffset(3, 40),
            BackgroundColor3 = color,
            BorderSizePixel = 0,
            ZIndex = 17,
        }, row)

        local playerAvatar = make("ImageLabel", {
            Name = "PlayerAvatar",
            Position = UDim2.fromOffset(10, 7),
            Size = UDim2.fromOffset(44, 44),
            BackgroundColor3 = COLORS.Panel3,
            BorderSizePixel = 0,
            Image = "rbxthumb://type=AvatarHeadShot&id=" .. tostring(entry.player.UserId) .. "&w=100&h=100",
            ScaleType = Enum.ScaleType.Crop,
            ZIndex = 17,
        }, row)
        addCorner(playerAvatar, 20)
        addStroke(playerAvatar, COLORS.Gold, 0.55, 1)

        createText(row, entry.player.DisplayName, UDim2.fromOffset(64, 5), UDim2.new(0.48, -65, 0, 21), {
            color = COLORS.Text, textSize = 13, font = Enum.Font.GothamBold, truncate = true, zIndex = 17,
        })
        createText(row, "@" .. entry.player.Name .. "  |  " .. getReasons(entry), UDim2.fromOffset(64, 29), UDim2.new(0.62, -65, 0, 17), {
            color = COLORS.Muted, textSize = 10, truncate = true, zIndex = 17,
        })

        local statusPill = make("Frame", {
            AnchorPoint = Vector2.new(1, 0.5),
            Position = UDim2.new(1, -43, 0.5, 0),
            Size = UDim2.fromOffset(124, 30),
            BackgroundColor3 = Color3.fromRGB(27, 35, 30),
            BorderSizePixel = 0,
            ZIndex = 17,
        }, row)
        addCorner(statusPill, 14)
        local statusDot = make("Frame", {
            Position = UDim2.fromOffset(10, 11),
            Size = UDim2.fromOffset(8, 8),
            BackgroundColor3 = color,
            BorderSizePixel = 0,
            ZIndex = 18,
        }, statusPill)
        addCorner(statusDot, 4)
        createText(statusPill, getState(entry), UDim2.fromOffset(24, 0), UDim2.new(1, -29, 1, 0), {
            color = color, textSize = 9, font = Enum.Font.GothamBlack, truncate = true, zIndex = 18,
        })

        createText(row, tostring(entry.score), UDim2.new(1, -34, 0, 0), UDim2.fromOffset(25, 58), {
            color = color, textSize = 11, font = Enum.Font.GothamBlack, align = Enum.TextXAlignment.Right, zIndex = 17,
        })
    end
end

local function refreshLogList()
    for _, child in ipairs(logScroll:GetChildren()) do
        if child:IsA("GuiObject") then child:Destroy() end
    end

    if #logEntries == 0 then
        createText(logScroll, "Aguardando mensagens do LogService deste cliente...", UDim2.fromOffset(6, 0), UDim2.new(1, -12, 0, 32), {
            color = COLORS.Muted, textSize = 9,
        })
        return
    end

    for index = #logEntries, math.max(#logEntries - 45, 1), -1 do
        local item = logEntries[index]
        local tint = COLORS.Muted
        if item.category == "MessageError" then
            tint = COLORS.Red
        elseif item.category == "MessageWarning" then
            tint = COLORS.Yellow
        end

        local row = make("Frame", {
            Size = UDim2.new(1, -6, 0, 28),
            BackgroundColor3 = COLORS.Panel2,
            BorderSizePixel = 0,
            LayoutOrder = #logEntries - index,
            ZIndex = 16,
        }, logScroll)
        addCorner(row, 5)
        createText(row, item.time, UDim2.fromOffset(8, 0), UDim2.fromOffset(55, 28), {
            color = COLORS.Gold, textSize = 8, font = Enum.Font.GothamBold, zIndex = 17,
        })
        createText(row, "[" .. item.category .. "] " .. item.message, UDim2.fromOffset(64, 0), UDim2.new(1, -72, 1, 0), {
            color = tint, textSize = 8, truncate = true, zIndex = 17,
        })
    end
end

local function buildReport()
    local lines = {
        TITLE,
        "Versão: " .. VERSION,
        "Data: " .. os.date("%d/%m/%Y %H:%M:%S"),
        "Experiência: " .. tostring(game.Name),
        "PlaceId: " .. tostring(game.PlaceId),
        "JobId: " .. tostring(game.JobId),
        "Jogador que executou a análise: " .. LocalPlayer.Name,
        "",
        "JOGADORES ANALISADOS:",
    }

    local sorted = {}
    for _, entry in pairs(entries) do table.insert(sorted, entry) end
    table.sort(sorted, function(a, b) return a.score > b.score end)

    if #sorted == 0 then
        table.insert(lines, "Nenhum outro jogador encontrado.")
    end

    for _, entry in ipairs(sorted) do
        table.insert(lines, string.format(
            "- %s (@%s) | %s | Score %d/100 | %s",
            entry.player.DisplayName,
            entry.player.Name,
            getState(entry),
            entry.score,
            getReasons(entry)
        ))
    end

    table.insert(lines, "")
    table.insert(lines, "NOTA: classificação comportamental não comprova uso de executor ou script.")
    table.insert(lines, "O cliente não consegue ler o console, a memória ou os scripts privados de outros jogadores.")
    return table.concat(lines, "\n")
end

local function tryCopy(text)
    local clipboardFunction
    pcall(function() clipboardFunction = setclipboard end)
    if type(clipboardFunction) == "function" then
        return pcall(function() clipboardFunction(text) end)
    end
    return false
end

local function setPage(pageName)
    if not pages[pageName] then return end
    currentPage = pageName
    for name, page in pairs(pages) do
        page.Visible = name == pageName
    end
    for name, button in pairs(navButtons) do
        local selected = name == pageName
        tween(button, 0.16, {
            BackgroundColor3 = selected and Color3.fromRGB(55, 27, 34) or COLORS.Sidebar,
        }, Enum.EasingStyle.Quad)
        button.TextColor3 = selected and COLORS.GoldBright or COLORS.Muted
        local marker = button:FindFirstChild("ActiveMarker")
        if marker then marker.Visible = selected end
        local numberLabel = button:FindFirstChild("Number")
        if numberLabel then numberLabel.TextColor3 = selected and COLORS.GoldBright or COLORS.Muted end
    end

    local titles = {
        PLAYERS = { "JOGADORES", "Análise dos jogadores presentes na sessão" },
        REPORT = { "RELATÓRIO", "Gere, revise, edite e copie o resultado da análise" },
        MONITOR = { "MONITOR", "Logs e métricas disponíveis neste cliente" },
        SETTINGS = { "CONFIGURAÇÕES", "Preferências visuais e critérios do detector" },
        ABOUT = { "CRÉDITOS", "Conheça o criador do Player Detector" },
    }
    pageTitle.Text = titles[pageName][1]
    pageSubtitle.Text = titles[pageName][2]
end

-- Interactions: report is generated for review; copying is a separate action.
connect(generateReportButton.Activated, function()
    latestReport = buildReport()
    reportBox.Text = latestReport
    reportBox.TextEditable = false
    reportEditing = false
    editReportButton.Text = "EDITAR RELATÓRIO"
    lockReportButton.Text = "BLOQUEADO"
    lockReportButton.TextColor3 = COLORS.Muted
    reportStatus.Text = "Relatório gerado. Revise o conteúdo antes de copiar."
    reportStatus.TextColor3 = COLORS.Success
    addLog("Relatório gerado para revisão.", "INFO")
end)

connect(editReportButton.Activated, function()
    if reportBox.Text == "" then
        reportStatus.Text = "Gere um relatório antes de editá-lo."
        reportStatus.TextColor3 = COLORS.Yellow
        return
    end

    reportEditing = not reportEditing
    reportBox.TextEditable = reportEditing
    editReportButton.Text = reportEditing and "FINALIZAR EDIÇÃO" or "EDITAR RELATÓRIO"
    lockReportButton.Text = reportEditing and "EDITANDO" or "BLOQUEADO"
    lockReportButton.TextColor3 = reportEditing and COLORS.GoldBright or COLORS.Muted
    reportStatus.Text = reportEditing and "Edição liberada. Altere o texto diretamente no campo abaixo." or "Edição finalizada. O conteúdo está pronto para revisão ou cópia."
    reportStatus.TextColor3 = reportEditing and COLORS.GoldBright or COLORS.Success
end)

connect(copyReportButton.Activated, function()
    if reportBox.Text == "" or reportBox.Text:find("Nenhum relatório gerado", 1, true) then
        reportStatus.Text = "Nenhum relatório disponível para copiar."
        reportStatus.TextColor3 = COLORS.Yellow
        return
    end

    if tryCopy(reportBox.Text) then
        reportStatus.Text = "Relatório copiado para a área de transferência."
        reportStatus.TextColor3 = COLORS.Success
        addLog("Relatório copiado pelo usuário.", "INFO")
    else
        reportStatus.Text = "Cópia automática indisponível. O texto continua visível para seleção manual."
        reportStatus.TextColor3 = COLORS.Yellow
        addLog("Área de transferência não disponível neste ambiente.", "MessageWarning")
    end
end)

connect(espToggleButton.Activated, function()
    espEnabled = not espEnabled
    updateEspButton()
    addLog("ESP " .. (espEnabled and "ativado" or "desativado") .. ".", "INFO")
end)

connect(copyRobloxLinkButton.Activated, function()
    local url = "https://www.roblox.com/users/" .. tostring(ROBLOX_USER_ID) .. "/profile"
    if tryCopy(url) then
        addLog("Link do perfil Roblox copiado.", "INFO")
    else
        reportStatus.Text = url
        addLog("Link do perfil Roblox: " .. url, "INFO")
    end
end)

connect(copyTikTokButton.Activated, function()
    local tiktokUrl = "https://www.tiktok.com/" .. TIKTOK_USERNAME
    if tryCopy(tiktokUrl) then
        addLog("Link do TikTok copiado.", "INFO")
    else
        addLog("TikTok do criador: " .. tiktokUrl, "INFO")
    end
end)

-- Client log access only.
pcall(function()
    connect(LogService.MessageOut, function(message, messageType)
        local category = "INFO"
        pcall(function() category = messageType.Name end)
        addLog(message, category)
    end)
end)

connect(Players.PlayerAdded, function(player)
    setupPlayer(player)
    addLog("Jogador entrou: " .. player.Name, "INFO")
end)

connect(Players.PlayerRemoving, function(player)
    removeEntry(player)
    addLog("Jogador saiu: " .. player.Name, "INFO")
end)

-- Optional trusted-server integration for experiences controlled by the developer.
-- Brookhaven does not provide this custom RemoteEvent.
local confirmationRemote = ReplicatedStorage:FindFirstChild("PlayerDetectorServerConfirmed")
if confirmationRemote and confirmationRemote:IsA("RemoteEvent") then
    connect(confirmationRemote.OnClientEvent, function(userId, reason)
        local numericId = tonumber(userId)
        if not numericId then return end
        local confirmedPlayer = Players:GetPlayerByUserId(numericId)
        local entry = confirmedPlayer and entries[confirmedPlayer]
        if not entry then return end
        entry.serverConfirmed = true
        entry.confirmationReason = tostring(reason or "Confirmação recebida do servidor")
        entry.reasons = { "Confirmação confiável do servidor: " .. entry.confirmationReason }
        addLog("Confirmação de servidor para " .. confirmedPlayer.Name .. ".", "MessageWarning")
    end)
end

-- Window drag support.
do
    local dragging = false
    local dragStart
    local startPosition
    connect(topbar.InputBegan, function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragStart = input.Position
            startPosition = main.Position
        end
    end)
    connect(UserInputService.InputChanged, function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            local delta = input.Position - dragStart
            main.Position = UDim2.new(
                startPosition.X.Scale, startPosition.X.Offset + delta.X,
                startPosition.Y.Scale, startPosition.Y.Offset + delta.Y
            )
        end
    end)
    connect(UserInputService.InputEnded, function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = false
        end
    end)
end

-- Minimize: animate the full panel into its compact logo button.
local function minimize()
    if transitioning or not running or not main.Visible then return end
    transitioning = true
    tween(mainScale, 0.42, { Scale = 0.055 }, Enum.EasingStyle.Back, Enum.EasingDirection.In)
    tween(main, 0.42, { Position = UDim2.new(0, 49, 0.5, 0), Rotation = -5 }, Enum.EasingStyle.Quint, Enum.EasingDirection.In)
    task.wait(0.43)
    if not running then return end
    main.Visible = false
    main.Rotation = 0
    main.Position = UDim2.fromScale(0.5, 0.5)
    mainScale.Scale = 1
    miniButton.Visible = true
    miniScale.Scale = 0
    tween(miniScale, 0.34, { Scale = 1 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
    transitioning = false
end

local function restore()
    if transitioning or not running or main.Visible then return end
    transitioning = true
    miniButton.Visible = true
    miniScale.Scale = 1
    tween(miniScale, 0.18, { Scale = 0 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
    task.wait(0.19)
    if not running then return end
    miniButton.Visible = false
    main.Visible = true
    mainScale.Scale = 0.08
    main.Rotation = 4
    tween(mainScale, 0.46, { Scale = 1 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
    tween(main, 0.42, { Position = UDim2.fromScale(0.5, 0.5), Rotation = 0 }, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
    task.wait(0.46)
    transitioning = false
end

connect(minimizeButton.Activated, minimize)

local miniDragging = false
local miniWasDragged = false
local miniDragInput = nil
local miniDragStart = nil
local miniStartCenter = nil

connect(miniButton.InputBegan, function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        miniDragging = true
        miniWasDragged = false
        miniDragInput = input
        miniDragStart = input.Position
        miniStartCenter = Vector2.new(
            miniButton.AbsolutePosition.X + miniButton.AbsoluteSize.X / 2,
            miniButton.AbsolutePosition.Y + miniButton.AbsoluteSize.Y / 2
        )
    end
end)

connect(UserInputService.InputChanged, function(input)
    if not miniDragging or not miniDragStart or not miniStartCenter then
        return
    end

    if input.UserInputType == Enum.UserInputType.MouseMovement or input == miniDragInput then
        local delta = input.Position - miniDragStart
        if delta.Magnitude > 5 then
            miniWasDragged = true
        end

        if miniWasDragged then
            local viewport = screenGui.AbsoluteSize
            local halfW = miniButton.AbsoluteSize.X / 2
            local halfH = miniButton.AbsoluteSize.Y / 2
            local centerX = math.clamp(miniStartCenter.X + delta.X, halfW + 4, viewport.X - halfW - 4)
            local centerY = math.clamp(miniStartCenter.Y + delta.Y, halfH + 4, viewport.Y - halfH - 4)
            miniButton.Position = UDim2.fromOffset(centerX, centerY)
        end
    end
end)

connect(UserInputService.InputEnded, function(input)
    if miniDragging and (input.UserInputType == Enum.UserInputType.MouseButton1 or input == miniDragInput) then
        miniDragging = false
        miniDragInput = nil
    end
end)

connect(miniButton.Activated, function()
    if miniWasDragged then
        return
    end
    restore()
end)

local function cleanup()
    if not running then return end
    running = false
    pcall(function() spinTween:Cancel() end)
    disconnectAll()
    for player in pairs(entries) do
        removeEntry(player)
    end
    pcall(function() screenGui:Destroy() end)
end

connect(closeButton.Activated, function()
    if transitioning or not running then return end
    transitioning = true
    tween(mainScale, 0.27, { Scale = 0.05 }, Enum.EasingStyle.Back, Enum.EasingDirection.In)
    tween(main, 0.27, { Rotation = 8 }, Enum.EasingStyle.Quint, Enum.EasingDirection.In)
    task.wait(0.29)
    cleanup()
end)

-- Initial population.
for _, player in ipairs(Players:GetPlayers()) do
    setupPlayer(player)
end

updateEspButton()
updateStats()
refreshPlayerList()
refreshLogList()
setPage("PLAYERS")
addLog(TITLE .. " v" .. VERSION .. " iniciado.", "INFO")
refreshLogList()

-- Use a Roblox image asset ID, not a plain GitHub URL.
-- Roblox ImageLabel does not render arbitrary HTTP image URLs.
if LOGO_IMAGE then
    if logoStatusLabel and logoStatusLabel.Parent then
        logoStatusLabel.Text = "LOGO: IMAGEM ORIGINAL CARREGADA"
        logoStatusLabel.TextColor3 = COLORS.Green
    end
    addLog("Logo original carregada como asset local.", "INFO")
else
    if logoStatusLabel and logoStatusLabel.Parent then
        logoStatusLabel.Text = "LOGO: " .. LOGO_LOAD_STATUS
        logoStatusLabel.TextColor3 = COLORS.Yellow
    end
    addLog("Logo original não carregada: " .. LOGO_LOAD_STATUS, "MessageWarning")
end


-- Loading reveal: show a centered animated intro, then fade into the dashboard.
task.spawn(function()
    task.wait(2.0)
    if not running or not loadingOverlay then return end

    loadingStatus.Text = "VARREDURA PRONTA"
    tween(loadingOverlay, 0.4, { BackgroundTransparency = 1 }, Enum.EasingStyle.Quad)
    for _, object in ipairs(loadingOverlay:GetDescendants()) do
        if object:IsA("TextLabel") then
            tween(object, 0.25, { TextTransparency = 1 }, Enum.EasingStyle.Quad)
        elseif object:IsA("Frame") and object ~= loadingTrack and object ~= loadingFill then
            tween(object, 0.25, { BackgroundTransparency = 1 }, Enum.EasingStyle.Quad)
        end
    end
    task.wait(0.42)
    if loadingOverlay and loadingOverlay.Parent then
        loadingOverlay:Destroy()
    end
end)

-- Live scan and automatic UI updates.
task.spawn(function()
    local lastUiRefresh = 0
    while running do
        local now = os.clock()
        for player, entry in pairs(entries) do
            analyzePlayer(player, entry, now)
            updateEntryVisual(entry)
        end
        updateStats()

        if now - lastUiRefresh >= SETTINGS.UiRefreshInterval then
            if currentPage == "PLAYERS" then
                refreshPlayerList()
            elseif currentPage == "MONITOR" then
                refreshLogList()
            end
            lastUiRefresh = now
        end

        task.wait(SETTINGS.SampleInterval)
    end
end)

-- Local FPS and memory metrics.
connect(RunService.RenderStepped, function(deltaTime)
    if deltaTime > 0 then
        localFpsText = tostring(math.floor(1 / deltaTime + 0.5))
        if fpsValue and fpsValue.Parent then
            fpsValue.Text = localFpsText
        end
    end
end)

task.spawn(function()
    while running do
        local memoryMb
        local ok = pcall(function()
            memoryMb = Stats:GetMemoryUsageMbForTag(Enum.DeveloperMemoryTag.LuaHeap)
        end)
        if not ok or type(memoryMb) ~= "number" then
            ok = pcall(function()
                memoryMb = Stats:GetTotalMemoryUsageMb()
            end)
        end

        localMemoryText = (ok and type(memoryMb) == "number") and string.format("%.1f MB", memoryMb) or "Indisponível"
        if memoryValue and memoryValue.Parent then
            memoryValue.Text = localMemoryText
        end
        task.wait(2)
    end
end)

print("[" .. TITLE .. "] v" .. VERSION .. " carregado.")

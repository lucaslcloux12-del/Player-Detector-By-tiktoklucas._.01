--[[
    Player Detector By @tiktoklucas._.01
    Version: 1.0.0

    Client-side player scanner and ESP.

    IMPORTANT LIMITATIONS:
    - A client script cannot reliably detect which executor another player is using.
    - It cannot inspect another player's private client scripts, console, or memory.
    - Behavior scores are heuristics based on replicated character properties and movement.
    - Black ("CONFIRMADO") is reserved for a confirmation sent by a trusted game-server
      integration through ReplicatedStorage.PlayerDetectorServerConfirmed.
    - In Brookhaven, that server integration is not available, so black confirmation
      will normally remain unused. No behavior score is proof of executor use.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local LogService = game:GetService("LogService")
local Stats = game:GetService("Stats")
local CoreGui = game:GetService("CoreGui")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LocalPlayer = Players.LocalPlayer
if not LocalPlayer then
    warn("[Player Detector] LocalPlayer was not available.")
    return
end

local TITLE = "Player Detector By @tiktoklucas._.01"
local VERSION = "1.0.0"

local SETTINGS = {
    EspEnabled = true,
    TracersEnabled = true,
    SampleInterval = 0.55,
    UiRefreshInterval = 1.25,

    -- Conservative thresholds. Different games may legitimately use higher values.
    UnusualWalkSpeed = 36,
    UnusualJumpPower = 110,
    UnusualJumpHeight = 24,
    FastHorizontalSpeed = 72,
    LargeDisplacement = 130,
}

local COLORS = {
    Background = Color3.fromRGB(12, 15, 22),
    Panel = Color3.fromRGB(19, 23, 33),
    PanelLight = Color3.fromRGB(27, 33, 46),
    PanelHover = Color3.fromRGB(36, 44, 60),
    Stroke = Color3.fromRGB(49, 59, 77),
    Text = Color3.fromRGB(239, 243, 250),
    Muted = Color3.fromRGB(143, 154, 174),
    Accent = Color3.fromRGB(102, 146, 255),

    Normal = Color3.fromRGB(245, 247, 250),
    Yellow = Color3.fromRGB(255, 205, 65),
    Orange = Color3.fromRGB(255, 137, 48),
    Red = Color3.fromRGB(255, 65, 76),
    Black = Color3.fromRGB(10, 11, 14),
    Success = Color3.fromRGB(94, 214, 151),
}

local running = true
local connections = {}
local entries = {}
local logEntries = {}
local espEnabled = SETTINGS.EspEnabled
local tracersEnabled = SETTINGS.TracersEnabled
local currentPage = "PLAYERS"
local localMemoryText = "Indisponível"
local localFpsText = "--"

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
    make("UICorner", {
        CornerRadius = UDim.new(0, radius or 9),
    }, object)
end

local function addStroke(object, color, transparency, thickness)
    make("UIStroke", {
        Color = color or COLORS.Stroke,
        Transparency = transparency or 0,
        Thickness = thickness or 1,
    }, object)
end

local function addLog(message, category)
    local item = {
        time = os.date("%H:%M:%S"),
        message = tostring(message),
        category = category or "INFO",
    }

    table.insert(logEntries, item)
    while #logEntries > 120 do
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

    return COLORS.Normal
end

local function getReasons(entry)
    if not entry or not entry.reasons or #entry.reasons == 0 then
        return "Nenhum sinal fora do padrão observado"
    end

    return table.concat(entry.reasons, " • ")
end

-- UI parent: use the executor's private UI container when available,
-- otherwise try CoreGui, then fall back to the local PlayerGui.
local uiParent
pcall(function()
    if type(gethui) == "function" then
        uiParent = gethui()
    end
end)

if not uiParent then
    uiParent = CoreGui
end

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

local tracerLayer = make("Frame", {
    Name = "TracerLayer",
    BackgroundTransparency = 1,
    BorderSizePixel = 0,
    Size = UDim2.fromScale(1, 1),
    Position = UDim2.fromScale(0, 0),
    ZIndex = 1,
}, screenGui)

local main = make("Frame", {
    Name = "Main",
    AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.new(0.5, 0, 0.5, 0),
    Size = UDim2.fromOffset(690, 474),
    BackgroundColor3 = COLORS.Background,
    BorderSizePixel = 0,
    ZIndex = 10,
}, screenGui)
addCorner(main, 13)
addStroke(main, COLORS.Stroke, 0, 1)

local header = make("Frame", {
    Name = "Header",
    Size = UDim2.new(1, 0, 0, 57),
    BackgroundColor3 = COLORS.Panel,
    BorderSizePixel = 0,
    ZIndex = 11,
}, main)
addCorner(header, 13)

make("Frame", {
    Position = UDim2.new(0, 0, 1, -13),
    Size = UDim2.new(1, 0, 0, 13),
    BackgroundColor3 = COLORS.Panel,
    BorderSizePixel = 0,
    ZIndex = 11,
}, header)

make("Frame", {
    Position = UDim2.new(0, 18, 0, 15),
    Size = UDim2.fromOffset(4, 27),
    BackgroundColor3 = COLORS.Accent,
    BorderSizePixel = 0,
    ZIndex = 12,
}, header)

local titleLabel = make("TextLabel", {
    Name = "Title",
    Position = UDim2.new(0, 31, 0, 9),
    Size = UDim2.new(1, -142, 0, 25),
    BackgroundTransparency = 1,
    Text = TITLE,
    TextColor3 = COLORS.Text,
    TextSize = 16,
    Font = Enum.Font.GothamBold,
    TextXAlignment = Enum.TextXAlignment.Left,
    TextTruncate = Enum.TextTruncate.AtEnd,
    ZIndex = 12,
}, header)

local versionLabel = make("TextLabel", {
    Position = UDim2.new(0, 32, 0, 33),
    Size = UDim2.new(1, -150, 0, 14),
    BackgroundTransparency = 1,
    Text = "PLAYER INTELLIGENCE  •  CLIENT MONITOR  •  v" .. VERSION,
    TextColor3 = COLORS.Muted,
    TextSize = 9,
    Font = Enum.Font.GothamMedium,
    TextXAlignment = Enum.TextXAlignment.Left,
    ZIndex = 12,
}, header)

local function createButton(parent, text, position, size, background, textColor)
    local button = make("TextButton", {
        Position = position,
        Size = size,
        BackgroundColor3 = background or COLORS.PanelLight,
        BorderSizePixel = 0,
        AutoButtonColor = true,
        Text = text,
        TextColor3 = textColor or COLORS.Text,
        TextSize = 11,
        Font = Enum.Font.GothamBold,
        ZIndex = 14,
    }, parent)
    addCorner(button, 7)
    addStroke(button, COLORS.Stroke, 0.35, 1)
    return button
end

local minimizeButton = createButton(
    header,
    "—",
    UDim2.new(1, -82, 0, 13),
    UDim2.fromOffset(29, 29),
    COLORS.PanelLight,
    COLORS.Text
)
minimizeButton.TextSize = 17

local closeButton = createButton(
    header,
    "×",
    UDim2.new(1, -43, 0, 13),
    UDim2.fromOffset(29, 29),
    Color3.fromRGB(75, 35, 45),
    Color3.fromRGB(255, 130, 140)
)
closeButton.TextSize = 17

local toolbar = make("Frame", {
    Position = UDim2.fromOffset(16, 68),
    Size = UDim2.new(1, -32, 0, 38),
    BackgroundTransparency = 1,
    ZIndex = 12,
}, main)

local espButton = createButton(
    toolbar,
    "ESP: ON",
    UDim2.fromOffset(0, 0),
    UDim2.fromOffset(112, 34),
    Color3.fromRGB(32, 59, 53),
    COLORS.Success
)

local tracerButton = createButton(
    toolbar,
    "TRACERS: ON",
    UDim2.fromOffset(120, 0),
    UDim2.fromOffset(124, 34),
    Color3.fromRGB(32, 59, 53),
    COLORS.Success
)

local scanButton = createButton(
    toolbar,
    "SCANNING: LIVE",
    UDim2.fromOffset(252, 0),
    UDim2.fromOffset(126, 34),
    COLORS.PanelLight,
    COLORS.Accent
)

local reportButton = createButton(
    toolbar,
    "GERAR RELATÓRIO",
    UDim2.new(1, -139, 0, 0),
    UDim2.fromOffset(139, 34),
    Color3.fromRGB(38, 48, 72),
    Color3.fromRGB(175, 198, 255)
)

local statHolder = make("Frame", {
    Position = UDim2.fromOffset(16, 115),
    Size = UDim2.new(1, -32, 0, 60),
    BackgroundTransparency = 1,
    ZIndex = 12,
}, main)

local statCards = {}
local statValues = {}
local statNames = {
    { name = "NORMAIS", color = COLORS.Normal },
    { name = "OBSERVAR", color = COLORS.Yellow },
    { name = "SUSPEITA MÉDIA", color = COLORS.Orange },
    { name = "SUSPEITA ALTA", color = COLORS.Red },
}

for index, stat in ipairs(statNames) do
    local card = make("Frame", {
        Position = UDim2.fromOffset((index - 1) * 166, 0),
        Size = UDim2.fromOffset(160, 60),
        BackgroundColor3 = COLORS.Panel,
        BorderSizePixel = 0,
        ZIndex = 12,
    }, statHolder)
    addCorner(card, 8)
    addStroke(card, COLORS.Stroke, 0.45, 1)

    make("Frame", {
        Position = UDim2.fromOffset(10, 11),
        Size = UDim2.fromOffset(3, 37),
        BackgroundColor3 = stat.color,
        BorderSizePixel = 0,
        ZIndex = 13,
    }, card)

    local value = make("TextLabel", {
        Position = UDim2.fromOffset(21, 7),
        Size = UDim2.new(1, -27, 0, 28),
        BackgroundTransparency = 1,
        Text = "0",
        TextColor3 = stat.color,
        TextSize = 22,
        Font = Enum.Font.GothamBold,
        TextXAlignment = Enum.TextXAlignment.Left,
        ZIndex = 13,
    }, card)

    make("TextLabel", {
        Position = UDim2.fromOffset(22, 35),
        Size = UDim2.new(1, -27, 0, 15),
        BackgroundTransparency = 1,
        Text = stat.name,
        TextColor3 = COLORS.Muted,
        TextSize = 8,
        Font = Enum.Font.GothamBold,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
        ZIndex = 13,
    }, card)

    table.insert(statCards, card)
    table.insert(statValues, value)
end

local tabHolder = make("Frame", {
    Position = UDim2.fromOffset(16, 185),
    Size = UDim2.new(1, -32, 0, 33),
    BackgroundTransparency = 1,
    ZIndex = 12,
}, main)

local content = make("Frame", {
    Position = UDim2.fromOffset(16, 224),
    Size = UDim2.new(1, -32, 0, 210),
    BackgroundColor3 = COLORS.Panel,
    BorderSizePixel = 0,
    ZIndex = 12,
}, main)
addCorner(content, 9)
addStroke(content, COLORS.Stroke, 0.4, 1)

local footer = make("TextLabel", {
    Position = UDim2.new(0, 17, 1, -29),
    Size = UDim2.new(1, -34, 0, 18),
    BackgroundTransparency = 1,
    Text = "CLIENT-SIDE SCAN  •  Executor e scripts privados de terceiros não são verificáveis por este cliente.",
    TextColor3 = COLORS.Muted,
    TextSize = 9,
    Font = Enum.Font.Gotham,
    TextXAlignment = Enum.TextXAlignment.Left,
    TextTruncate = Enum.TextTruncate.AtEnd,
    ZIndex = 13,
}, main)

local pages = {}

local playersPage = make("Frame", {
    Name = "PlayersPage",
    Position = UDim2.fromOffset(8, 8),
    Size = UDim2.new(1, -16, 1, -16),
    BackgroundTransparency = 1,
    Visible = true,
    ZIndex = 13,
}, content)
pages.PLAYERS = playersPage

make("TextLabel", {
    Position = UDim2.fromOffset(8, 0),
    Size = UDim2.new(1, -16, 0, 20),
    BackgroundTransparency = 1,
    Text = "JOGADORES NA SESSÃO  •  classificação baseada em sinais observáveis",
    TextColor3 = COLORS.Muted,
    TextSize = 10,
    Font = Enum.Font.GothamBold,
    TextXAlignment = Enum.TextXAlignment.Left,
    ZIndex = 14,
}, playersPage)

local playerScroll = make("ScrollingFrame", {
    Name = "PlayerList",
    Position = UDim2.fromOffset(4, 26),
    Size = UDim2.new(1, -8, 1, -29),
    BackgroundTransparency = 1,
    BorderSizePixel = 0,
    ScrollBarThickness = 4,
    ScrollBarImageColor3 = COLORS.Accent,
    CanvasSize = UDim2.new(0, 0, 0, 0),
    AutomaticCanvasSize = Enum.AutomaticSize.Y,
    ZIndex = 14,
}, playersPage)

make("UIListLayout", {
    Padding = UDim.new(0, 5),
    SortOrder = Enum.SortOrder.LayoutOrder,
}, playerScroll)

local logsPage = make("Frame", {
    Name = "LogsPage",
    Position = UDim2.fromOffset(8, 8),
    Size = UDim2.new(1, -16, 1, -16),
    BackgroundTransparency = 1,
    Visible = false,
    ZIndex = 13,
}, content)
pages.LOGS = logsPage

make("TextLabel", {
    Position = UDim2.fromOffset(8, 0),
    Size = UDim2.new(1, -16, 0, 20),
    BackgroundTransparency = 1,
    Text = "LOGS DISPONÍVEIS NESTE CLIENTE  •  últimos eventos capturados",
    TextColor3 = COLORS.Muted,
    TextSize = 10,
    Font = Enum.Font.GothamBold,
    TextXAlignment = Enum.TextXAlignment.Left,
    ZIndex = 14,
}, logsPage)

local logScroll = make("ScrollingFrame", {
    Name = "LogList",
    Position = UDim2.fromOffset(4, 26),
    Size = UDim2.new(1, -8, 1, -29),
    BackgroundTransparency = 1,
    BorderSizePixel = 0,
    ScrollBarThickness = 4,
    ScrollBarImageColor3 = COLORS.Accent,
    CanvasSize = UDim2.new(0, 0, 0, 0),
    AutomaticCanvasSize = Enum.AutomaticSize.Y,
    ZIndex = 14,
}, logsPage)

make("UIListLayout", {
    Padding = UDim.new(0, 4),
    SortOrder = Enum.SortOrder.LayoutOrder,
}, logScroll)

local monitorPage = make("Frame", {
    Name = "MonitorPage",
    Position = UDim2.fromOffset(8, 8),
    Size = UDim2.new(1, -16, 1, -16),
    BackgroundTransparency = 1,
    Visible = false,
    ZIndex = 13,
}, content)
pages.MONITOR = monitorPage

local memoryCard = make("Frame", {
    Position = UDim2.fromOffset(5, 5),
    Size = UDim2.new(0.5, -8, 0, 68),
    BackgroundColor3 = COLORS.PanelLight,
    BorderSizePixel = 0,
    ZIndex = 14,
}, monitorPage)
addCorner(memoryCard, 8)

make("TextLabel", {
    Position = UDim2.fromOffset(12, 8),
    Size = UDim2.new(1, -24, 0, 15),
    BackgroundTransparency = 1,
    Text = "MEMÓRIA DO CLIENTE LOCAL",
    TextColor3 = COLORS.Muted,
    TextSize = 9,
    Font = Enum.Font.GothamBold,
    TextXAlignment = Enum.TextXAlignment.Left,
    ZIndex = 15,
}, memoryCard)

local memoryValue = make("TextLabel", {
    Position = UDim2.fromOffset(12, 27),
    Size = UDim2.new(1, -24, 0, 27),
    BackgroundTransparency = 1,
    Text = localMemoryText,
    TextColor3 = COLORS.Text,
    TextSize = 17,
    Font = Enum.Font.GothamBold,
    TextXAlignment = Enum.TextXAlignment.Left,
    ZIndex = 15,
}, memoryCard)

local fpsCard = make("Frame", {
    Position = UDim2.new(0.5, 3, 0, 5),
    Size = UDim2.new(0.5, -8, 0, 68),
    BackgroundColor3 = COLORS.PanelLight,
    BorderSizePixel = 0,
    ZIndex = 14,
}, monitorPage)
addCorner(fpsCard, 8)

make("TextLabel", {
    Position = UDim2.fromOffset(12, 8),
    Size = UDim2.new(1, -24, 0, 15),
    BackgroundTransparency = 1,
    Text = "FPS DESTE CLIENTE",
    TextColor3 = COLORS.Muted,
    TextSize = 9,
    Font = Enum.Font.GothamBold,
    TextXAlignment = Enum.TextXAlignment.Left,
    ZIndex = 15,
}, fpsCard)

local fpsValue = make("TextLabel", {
    Position = UDim2.fromOffset(12, 27),
    Size = UDim2.new(1, -24, 0, 27),
    BackgroundTransparency = 1,
    Text = localFpsText,
    TextColor3 = COLORS.Text,
    TextSize = 17,
    Font = Enum.Font.GothamBold,
    TextXAlignment = Enum.TextXAlignment.Left,
    ZIndex = 15,
}, fpsCard)

local limitations = make("TextLabel", {
    Position = UDim2.fromOffset(8, 83),
    Size = UDim2.new(1, -16, 1, -87),
    BackgroundColor3 = COLORS.PanelLight,
    BorderSizePixel = 0,
    Text = "LIMITAÇÕES E PRIVACIDADE\n\n" ..
        "• A memória exibida pertence somente a este cliente.\n" ..
        "• Os logs vêm do LogService disponível nesta sessão.\n" ..
        "• Não existe leitura da memória, do console ou dos scripts privados de outros jogadores.\n" ..
        "• O score indica comportamento atípico, não prova uso de executor.\n" ..
        "• Preto é reservado a uma confirmação confiável do servidor; Brookhaven não fornece essa integração.",
    TextColor3 = COLORS.Muted,
    TextSize = 10,
    Font = Enum.Font.Gotham,
    TextWrapped = true,
    TextXAlignment = Enum.TextXAlignment.Left,
    TextYAlignment = Enum.TextYAlignment.Top,
    ZIndex = 14,
}, monitorPage)
addCorner(limitations, 8)
make("UIPadding", {
    PaddingTop = UDim.new(0, 10),
    PaddingBottom = UDim.new(0, 8),
    PaddingLeft = UDim.new(0, 11),
    PaddingRight = UDim.new(0, 11),
}, limitations)

local tabButtons = {}

local function setPage(pageName)
    currentPage = pageName
    for name, page in pairs(pages) do
        page.Visible = (name == pageName)
    end

    for name, button in pairs(tabButtons) do
        local selected = name == pageName
        button.BackgroundColor3 = selected and Color3.fromRGB(42, 57, 88) or COLORS.PanelLight
        button.TextColor3 = selected and Color3.fromRGB(190, 208, 255) or COLORS.Muted
    end
end

for index, pageName in ipairs({ "PLAYERS", "LOGS", "MONITOR" }) do
    local width = pageName == "PLAYERS" and 105 or 96
    local button = createButton(
        tabHolder,
        pageName,
        UDim2.fromOffset((index - 1) * 105, 0),
        UDim2.fromOffset(width, 30),
        pageName == "PLAYERS" and Color3.fromRGB(42, 57, 88) or COLORS.PanelLight,
        pageName == "PLAYERS" and Color3.fromRGB(190, 208, 255) or COLORS.Muted
    )
    tabButtons[pageName] = button
    connect(button.Activated, function()
        setPage(pageName)
    end)
end

local function makeTracer()
    local line = make("Frame", {
        Name = "PlayerTracer",
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.fromOffset(0, 0),
        Size = UDim2.fromOffset(0, 2),
        BackgroundColor3 = COLORS.Normal,
        BorderSizePixel = 0,
        Visible = false,
        ZIndex = 2,
    }, tracerLayer)
    return line
end

local function destroyCharacterVisuals(entry)
    if entry.highlight then
        pcall(function()
            entry.highlight:Destroy()
        end)
        entry.highlight = nil
    end

    if entry.billboard then
        pcall(function()
            entry.billboard:Destroy()
        end)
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

    local highlight = make("Highlight", {
        Name = "PlayerDetectorHighlight",
        Adornee = character,
        Enabled = espEnabled,
        FillColor = getStateColor(entry),
        OutlineColor = getStateColor(entry),
        FillTransparency = 0.86,
        OutlineTransparency = 0,
        DepthMode = Enum.HighlightDepthMode.AlwaysOnTop,
    }, character)

    entry.highlight = highlight

    local billboard = make("BillboardGui", {
        Name = "PlayerDetectorTag",
        Adornee = character:FindFirstChild("Head") or character:FindFirstChild("HumanoidRootPart"),
        Size = UDim2.fromOffset(190, 34),
        StudsOffset = Vector3.new(0, 3.1, 0),
        AlwaysOnTop = true,
        MaxDistance = 2000,
        Enabled = espEnabled,
    }, character)

    local tagBackground = make("Frame", {
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = COLORS.Background,
        BackgroundTransparency = 0.12,
        BorderSizePixel = 0,
    }, billboard)
    addCorner(tagBackground, 6)
    addStroke(tagBackground, COLORS.Stroke, 0.15, 1)

    local tagText = make("TextLabel", {
        Size = UDim2.new(1, -8, 1, 0),
        Position = UDim2.fromOffset(4, 0),
        BackgroundTransparency = 1,
        Text = player.DisplayName .. "  •  NORMAL",
        TextColor3 = COLORS.Normal,
        TextSize = 10,
        Font = Enum.Font.GothamBold,
        TextTruncate = Enum.TextTruncate.AtEnd,
    }, tagBackground)

    entry.billboard = billboard
    entry.billboardText = tagText
end

local function removeEntry(player)
    local entry = entries[player]
    if not entry then
        return
    end

    destroyCharacterVisuals(entry)

    if entry.tracer then
        pcall(function()
            entry.tracer:Destroy()
        end)
    end

    entries[player] = nil
end

local function setupPlayer(player)
    if player == LocalPlayer or entries[player] then
        return
    end

    local entry = {
        player = player,
        score = 0,
        reasons = {},
        lastPosition = nil,
        lastSampleTime = nil,
        fastSamples = 0,
        serverConfirmed = false,
        confirmationReason = nil,
        tracer = makeTracer(),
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
        entry.score = 0
        entry.reasons = {}
        entry.lastPosition = nil
        entry.lastSampleTime = nil
        entry.fastSamples = 0
        return
    end

    local humanoid = character:FindFirstChildOfClass("Humanoid")
    local root = character:FindFirstChild("HumanoidRootPart")

    if not humanoid or not root or humanoid.Health <= 0 then
        entry.score = 0
        entry.reasons = {}
        entry.lastPosition = nil
        entry.lastSampleTime = nil
        entry.fastSamples = 0
        return
    end

    local reasons = {}
    local score = 0
    local seated = humanoid.SeatPart ~= nil

    if not seated and humanoid.WalkSpeed > SETTINGS.UnusualWalkSpeed then
        score += 30
        table.insert(reasons, "WalkSpeed acima do padrão")
    end

    if not seated then
        local unusualJump = false

        if humanoid.UseJumpPower then
            unusualJump = humanoid.JumpPower > SETTINGS.UnusualJumpPower
        else
            unusualJump = humanoid.JumpHeight > SETTINGS.UnusualJumpHeight
        end

        if unusualJump then
            score += 20
            table.insert(reasons, "Parâmetro de salto elevado")
        end
    end

    local position = root.Position
    local previousPosition = entry.lastPosition
    local previousTime = entry.lastSampleTime

    if not seated and previousPosition and previousTime then
        local elapsed = math.max(now - previousTime, 0.05)
        local difference = position - previousPosition
        local horizontalDistance = Vector3.new(difference.X, 0, difference.Z).Magnitude
        local horizontalSpeed = horizontalDistance / elapsed

        if horizontalSpeed > SETTINGS.FastHorizontalSpeed then
            entry.fastSamples += 1
        else
            entry.fastSamples = math.max(entry.fastSamples - 1, 0)
        end

        if entry.fastSamples >= 2 then
            score += 35
            table.insert(reasons, "Deslocamento rápido sustentado")
        end

        if horizontalDistance > SETTINGS.LargeDisplacement and elapsed < 1.5 then
            score += 30
            table.insert(reasons, "Deslocamento repentino; teleporte ou lag possível")
        end
    else
        entry.fastSamples = 0
    end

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
            entry.billboard.Adornee = character:FindFirstChild("Head")
                or character:FindFirstChild("HumanoidRootPart")
        end
    end

    if entry.billboardText then
        local state = getState(entry)
        local prefix = entry.serverConfirmed and "CONFIRMADO" or state
        entry.billboardText.Text = entry.player.DisplayName .. "  •  " .. prefix .. "  •  " .. tostring(entry.score)
        entry.billboardText.TextColor3 = color
    end
end

local function updateTracer(entry, camera)
    local line = entry.tracer
    if not line then
        return
    end

    if not tracersEnabled or not entry.player.Character then
        line.Visible = false
        return
    end

    local root = entry.player.Character:FindFirstChild("HumanoidRootPart")
    if not root or not camera then
        line.Visible = false
        return
    end

    local projected, onScreen = camera:WorldToViewportPoint(root.Position)
    if not onScreen or projected.Z <= 0 then
        line.Visible = false
        return
    end

    local viewport = camera.ViewportSize
    local startX = viewport.X / 2
    local startY = viewport.Y
    local deltaX = projected.X - startX
    local deltaY = projected.Y - startY
    local length = math.sqrt(deltaX * deltaX + deltaY * deltaY)

    line.Position = UDim2.fromOffset(startX, startY)
    line.Size = UDim2.fromOffset(length, 2)
    line.Rotation = math.deg(math.atan2(deltaY, deltaX))
    line.BackgroundColor3 = getStateColor(entry)
    line.Visible = true
end

local function updateEspButtons()
    espButton.Text = espEnabled and "ESP: ON" or "ESP: OFF"
    espButton.TextColor3 = espEnabled and COLORS.Success or COLORS.Muted
    espButton.BackgroundColor3 = espEnabled and Color3.fromRGB(32, 59, 53) or COLORS.PanelLight

    tracerButton.Text = tracersEnabled and "TRACERS: ON" or "TRACERS: OFF"
    tracerButton.TextColor3 = tracersEnabled and COLORS.Success or COLORS.Muted
    tracerButton.BackgroundColor3 = tracersEnabled and Color3.fromRGB(32, 59, 53) or COLORS.PanelLight
end

local function updateStats()
    local counts = {
        normal = 0,
        observe = 0,
        medium = 0,
        high = 0,
    }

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
        if child:IsA("GuiObject") then
            child:Destroy()
        end
    end

    local sortedEntries = {}
    for _, entry in pairs(entries) do
        table.insert(sortedEntries, entry)
    end

    table.sort(sortedEntries, function(a, b)
        if a.score == b.score then
            return a.player.Name:lower() < b.player.Name:lower()
        end
        return a.score > b.score
    end)

    if #sortedEntries == 0 then
        make("TextLabel", {
            Size = UDim2.new(1, -8, 0, 34),
            BackgroundTransparency = 1,
            Text = "Nenhum outro jogador encontrado nesta sessão.",
            TextColor3 = COLORS.Muted,
            TextSize = 11,
            Font = Enum.Font.Gotham,
            TextXAlignment = Enum.TextXAlignment.Left,
            ZIndex = 15,
        }, playerScroll)
        return
    end

    for index, entry in ipairs(sortedEntries) do
        local state = getState(entry)
        local color = getStateColor(entry)

        local row = make("Frame", {
            Name = "PlayerRow",
            Size = UDim2.new(1, -6, 0, 41),
            BackgroundColor3 = COLORS.PanelLight,
            BorderSizePixel = 0,
            LayoutOrder = index,
            ZIndex = 15,
        }, playerScroll)
        addCorner(row, 6)

        make("Frame", {
            Position = UDim2.fromOffset(0, 7),
            Size = UDim2.fromOffset(3, 27),
            BackgroundColor3 = color,
            BorderSizePixel = 0,
            ZIndex = 16,
        }, row)

        make("TextLabel", {
            Position = UDim2.fromOffset(11, 4),
            Size = UDim2.new(0.38, -10, 0, 16),
            BackgroundTransparency = 1,
            Text = entry.player.DisplayName .. "  (@" .. entry.player.Name .. ")",
            TextColor3 = COLORS.Text,
            TextSize = 10,
            Font = Enum.Font.GothamBold,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
            ZIndex = 16,
        }, row)

        make("TextLabel", {
            Position = UDim2.fromOffset(11, 21),
            Size = UDim2.new(0.73, -12, 0, 14),
            BackgroundTransparency = 1,
            Text = getReasons(entry),
            TextColor3 = COLORS.Muted,
            TextSize = 8,
            Font = Enum.Font.Gotham,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
            ZIndex = 16,
        }, row)

        make("TextLabel", {
            Position = UDim2.new(1, -170, 0, 0),
            Size = UDim2.fromOffset(125, 41),
            BackgroundTransparency = 1,
            Text = state,
            TextColor3 = color,
            TextSize = 9,
            Font = Enum.Font.GothamBold,
            TextXAlignment = Enum.TextXAlignment.Right,
            TextTruncate = Enum.TextTruncate.AtEnd,
            ZIndex = 16,
        }, row)

        make("TextLabel", {
            Position = UDim2.new(1, -39, 0, 0),
            Size = UDim2.fromOffset(31, 41),
            BackgroundTransparency = 1,
            Text = tostring(entry.score),
            TextColor3 = color,
            TextSize = 12,
            Font = Enum.Font.GothamBold,
            TextXAlignment = Enum.TextXAlignment.Right,
            ZIndex = 16,
        }, row)
    end
end

local function refreshLogList()
    for _, child in ipairs(logScroll:GetChildren()) do
        if child:IsA("GuiObject") then
            child:Destroy()
        end
    end

    if #logEntries == 0 then
        make("TextLabel", {
            Size = UDim2.new(1, -8, 0, 30),
            BackgroundTransparency = 1,
            Text = "Aguardando mensagens do LogService deste cliente...",
            TextColor3 = COLORS.Muted,
            TextSize = 10,
            Font = Enum.Font.Gotham,
            TextXAlignment = Enum.TextXAlignment.Left,
            ZIndex = 15,
        }, logScroll)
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
            Size = UDim2.new(1, -6, 0, 30),
            BackgroundColor3 = COLORS.PanelLight,
            BorderSizePixel = 0,
            LayoutOrder = #logEntries - index,
            ZIndex = 15,
        }, logScroll)
        addCorner(row, 5)

        make("TextLabel", {
            Position = UDim2.fromOffset(8, 0),
            Size = UDim2.fromOffset(58, 30),
            BackgroundTransparency = 1,
            Text = item.time,
            TextColor3 = COLORS.Accent,
            TextSize = 9,
            Font = Enum.Font.GothamBold,
            TextXAlignment = Enum.TextXAlignment.Left,
            ZIndex = 16,
        }, row)

        make("TextLabel", {
            Position = UDim2.fromOffset(65, 0),
            Size = UDim2.new(1, -73, 1, 0),
            BackgroundTransparency = 1,
            Text = "[" .. item.category .. "] " .. item.message,
            TextColor3 = tint,
            TextSize = 9,
            Font = Enum.Font.Gotham,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
            ZIndex = 16,
        }, row)
    end
end

local function buildReport()
    local lines = {
        TITLE,
        "Versão: " .. VERSION,
        "Horário local: " .. os.date("%d/%m/%Y %H:%M:%S"),
        "Experiência: " .. tostring(game.Name),
        "PlaceId: " .. tostring(game.PlaceId),
        "JobId: " .. tostring(game.JobId),
        "",
        "JOGADORES:",
    }

    for _, entry in pairs(entries) do
        table.insert(lines,
            string.format(
                "- %s (@%s) | %s | score %d/100 | %s",
                entry.player.DisplayName,
                entry.player.Name,
                getState(entry),
                entry.score,
                getReasons(entry)
            )
        )
    end

    table.insert(lines, "")
    table.insert(lines, "LIMITAÇÃO: score comportamental não confirma executor nem scripts privados.")

    return table.concat(lines, "\n")
end

local function tryCopy(text)
    local clipboardFunction
    pcall(function()
        clipboardFunction = setclipboard
    end)

    if type(clipboardFunction) == "function" then
        local ok = pcall(function()
            clipboardFunction(text)
        end)
        return ok
    end

    return false
end

connect(espButton.Activated, function()
    espEnabled = not espEnabled
    updateEspButtons()

    for _, entry in pairs(entries) do
        updateEntryVisual(entry)
    end

    addLog("ESP " .. (espEnabled and "ativado" or "desativado") .. ".", "INFO")
end)

connect(tracerButton.Activated, function()
    tracersEnabled = not tracersEnabled
    updateEspButtons()
    addLog("Tracers " .. (tracersEnabled and "ativados" or "desativados") .. ".", "INFO")
end)

connect(scanButton.Activated, function()
    addLog("Varredura manual solicitada.", "INFO")
    for player, entry in pairs(entries) do
        analyzePlayer(player, entry, os.clock())
        updateEntryVisual(entry)
    end
    updateStats()
    refreshPlayerList()
end)

connect(reportButton.Activated, function()
    local report = buildReport()
    if tryCopy(report) then
        addLog("Relatório copiado para a área de transferência.", "INFO")
    else
        print("----- PLAYER DETECTOR REPORT -----")
        print(report)
        addLog("Relatório enviado ao console local; cópia automática indisponível.", "MessageWarning")
        setPage("LOGS")
    end
    refreshLogList()
end)

pcall(function()
    connect(LogService.MessageOut, function(message, messageType)
        local category = "INFO"
        pcall(function()
            category = messageType.Name
        end)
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

-- Optional integration for experiences that have their own trusted server anti-cheat.
-- The game server must create this RemoteEvent and fire it only after server-side verification.
-- Brookhaven does not expose this integration, so it will not produce black labels there.
local confirmationRemote = ReplicatedStorage:FindFirstChild("PlayerDetectorServerConfirmed")
if confirmationRemote and confirmationRemote:IsA("RemoteEvent") then
    connect(confirmationRemote.OnClientEvent, function(userId, reason)
        local numericId = tonumber(userId)
        if not numericId then
            return
        end

        local confirmedPlayer = Players:GetPlayerByUserId(numericId)
        local entry = confirmedPlayer and entries[confirmedPlayer]
        if not entry then
            return
        end

        entry.serverConfirmed = true
        entry.confirmationReason = tostring(reason or "Confirmação recebida do servidor")
        entry.reasons = { "Confirmação confiável do servidor: " .. entry.confirmationReason }
        addLog("Confirmação do servidor para " .. confirmedPlayer.Name .. ".", "MessageWarning")
    end)
end

-- Create entries for players already in the session.
for _, player in ipairs(Players:GetPlayers()) do
    setupPlayer(player)
end

-- Minimize into a compact restore chip.
local miniButton = createButton(
    screenGui,
    "PD  •  ABRIR",
    UDim2.new(0, 22, 0, 180),
    UDim2.fromOffset(126, 34),
    COLORS.Panel,
    COLORS.Text
)
miniButton.Visible = false
miniButton.ZIndex = 30
addStroke(miniButton, COLORS.Accent, 0.15, 1)

connect(minimizeButton.Activated, function()
    main.Visible = false
    miniButton.Visible = true
end)

connect(miniButton.Activated, function()
    main.Visible = true
    miniButton.Visible = false
end)

-- Drag the main panel using its header.
do
    local dragging = false
    local dragStart
    local startPosition

    connect(header.InputBegan, function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragStart = input.Position
            startPosition = main.Position
        end
    end)

    connect(UserInputService.InputChanged, function(input)
        if not dragging then
            return
        end

        if input.UserInputType == Enum.UserInputType.MouseMovement
            or input.UserInputType == Enum.UserInputType.Touch then
            local delta = input.Position - dragStart
            main.Position = UDim2.new(
                startPosition.X.Scale,
                startPosition.X.Offset + delta.X,
                startPosition.Y.Scale,
                startPosition.Y.Offset + delta.Y
            )
        end
    end)

    connect(UserInputService.InputEnded, function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch then
            dragging = false
        end
    end)
end

-- Drag the minimized chip too.
do
    local dragging = false
    local dragStart
    local startPosition

    connect(miniButton.InputBegan, function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragStart = input.Position
            startPosition = miniButton.Position
        end
    end)

    connect(UserInputService.InputChanged, function(input)
        if not dragging then
            return
        end

        if input.UserInputType == Enum.UserInputType.MouseMovement
            or input.UserInputType == Enum.UserInputType.Touch then
            local delta = input.Position - dragStart
            miniButton.Position = UDim2.new(
                startPosition.X.Scale,
                startPosition.X.Offset + delta.X,
                startPosition.Y.Scale,
                startPosition.Y.Offset + delta.Y
            )
        end
    end)

    connect(UserInputService.InputEnded, function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch then
            dragging = false
        end
    end)
end

local function cleanup()
    if not running then
        return
    end

    running = false
    disconnectAll()

    for player in pairs(entries) do
        removeEntry(player)
    end

    pcall(function()
        screenGui:Destroy()
    end)
end

connect(closeButton.Activated, cleanup)

-- Main scanner and UI refresh loop.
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
            refreshPlayerList()
            refreshLogList()
            lastUiRefresh = now
        end

        task.wait(SETTINGS.SampleInterval)
    end
end)

-- ESP render loop: updates tracers and keeps visuals in sync with the camera.
connect(RunService.RenderStepped, function(deltaTime)
    if not running then
        return
    end

    local camera = workspace.CurrentCamera

    for _, entry in pairs(entries) do
        updateTracer(entry, camera)
    end

    if deltaTime > 0 then
        local fps = math.floor(1 / deltaTime + 0.5)
        localFpsText = tostring(fps)
        fpsValue.Text = localFpsText
    end
end)

-- Read only memory metrics exposed by the local Stats service.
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

        if ok and type(memoryMb) == "number" then
            localMemoryText = string.format("%.1f MB", memoryMb)
        else
            localMemoryText = "Indisponível"
        end

        memoryValue.Text = localMemoryText
        task.wait(2)
    end
end)

updateEspButtons()
updateStats()
refreshPlayerList()
refreshLogList()
addLog(TITLE .. " iniciado. Monitoramento local ativo.", "INFO")
refreshLogList()

print("[" .. TITLE .. "] v" .. VERSION .. " carregado.")

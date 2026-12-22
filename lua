-- Shader Saver with saved profile list
--
-- Profiles:
-- executor workspace/ShaderSaver/profiles/
--
-- Previous version:
-- executor workspace/ShaderSaver/settings.txt

local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local GUI_NAME = "ShaderSaverGUI"
local EFFECT_PREFIX = "ShaderSaver_"

local ROOT_FOLDER = "ShaderSaver"
local PROFILE_FOLDER = ROOT_FOLDER .. "/profiles"
local OLD_SETTINGS_FILE = ROOT_FOLDER .. "/settings.txt"

local defaults = {
    enabled = true,
    bloomIntensity = 0.5,
    bloomSize = 24,
    bloomThreshold = 1,
    brightness = 0.03,
    contrast = 0.12,
    saturation = 0.15,
}

local settings = {}

for key, value in pairs(defaults) do
    settings[key] = value
end

local function supportsFiles()
    return type(writefile) == "function"
        and type(readfile) == "function"
        and type(isfile) == "function"
        and type(isfolder) == "function"
        and type(makefolder) == "function"
        and type(listfiles) == "function"
end

local function prepareFolders()
    if not supportsFiles() then
        return false, "Your executor does not support the required file functions."
    end

    local ok, err = pcall(function()
        if not isfolder(ROOT_FOLDER) then
            makefolder(ROOT_FOLDER)
        end

        if not isfolder(PROFILE_FOLDER) then
            makefolder(PROFILE_FOLDER)
        end
    end)

    if not ok then
        return false, tostring(err)
    end

    return true
end

local function cleanName(name)
    name = name:match("^%s*(.-)%s*$") or ""
    name = name:gsub("[^%w_%- ]", "")
    name = name:sub(1, 40)

    return name
end

local function applyLoadedSettings(loaded)
    if type(loaded) ~= "table" then
        return false
    end

    for key, defaultValue in pairs(defaults) do
        local value = loaded[key]

        if type(value) == type(defaultValue) then
            if type(value) ~= "number"
                or (value == value and value > -math.huge and value < math.huge) then
                settings[key] = value
            end
        end
    end

    return true
end

local function getEffect(className, name)
    local effect = Lighting:FindFirstChild(name)

    if effect and not effect:IsA(className) then
        effect:Destroy()
        effect = nil
    end

    if not effect then
        effect = Instance.new(className)
        effect.Name = name
        effect.Parent = Lighting
    end

    return effect
end

local function applyShader()
    local bloom = getEffect("BloomEffect", EFFECT_PREFIX .. "Bloom")
    bloom.Enabled = settings.enabled
    bloom.Intensity = settings.bloomIntensity
    bloom.Size = settings.bloomSize
    bloom.Threshold = settings.bloomThreshold

    local color = getEffect(
        "ColorCorrectionEffect",
        EFFECT_PREFIX .. "Color"
    )

    color.Enabled = settings.enabled
    color.Brightness = settings.brightness
    color.Contrast = settings.contrast
    color.Saturation = settings.saturation
end

local function saveProfile(name)
    local ready, message = prepareFolders()

    if not ready then
        return false, message
    end

    name = cleanName(name)

    if name == "" then
        return false, "Enter a profile name first."
    end

    local ok, err = pcall(function()
        local path = PROFILE_FOLDER .. "/" .. name .. ".json"
        writefile(path, HttpService:JSONEncode(settings))
    end)

    if not ok then
        return false, "Could not save: " .. tostring(err)
    end

    return true, "Saved profile: " .. name
end

local function loadProfile(path)
    local ok, result = pcall(function()
        local contents = readfile(path)
        return HttpService:JSONDecode(contents)
    end)

    if not ok or not applyLoadedSettings(result) then
        return false, "Could not load that profile."
    end

    local applied = pcall(applyShader)

    if not applied then
        return false, "Profile loaded, but the effects could not be applied."
    end

    return true, "Profile loaded."
end

local function loadPreviousSettings()
    local ok, result = pcall(function()
        local loaded = {}
        local contents = readfile(OLD_SETTINGS_FILE)

        for line in contents:gmatch("[^\r\n]+") do
            local key, value = line:match("^([^=]+)=(.+)$")

            if key and defaults[key] ~= nil then
                if type(defaults[key]) == "boolean" then
                    if value == "true" or value == "false" then
                        loaded[key] = value == "true"
                    end
                else
                    loaded[key] = tonumber(value)
                end
            end
        end

        return loaded
    end)

    if not ok or not applyLoadedSettings(result) then
        return false, "Could not load previous settings."
    end

    local applied = pcall(applyShader)

    if not applied then
        return false, "Settings loaded, but the effects could not be applied."
    end

    return true, "Previous settings loaded."
end

-- Replace the previous GUI if this script is run again.
local oldGui = playerGui:FindFirstChild(GUI_NAME)

if oldGui then
    oldGui:Destroy()
end

local gui = Instance.new("ScreenGui")
gui.Name = GUI_NAME
gui.ResetOnSpawn = false
gui.Parent = playerGui

local frame = Instance.new("Frame")
frame.Name = "Window"
frame.Size = UDim2.fromOffset(320, 400)
frame.Position = UDim2.new(0.5, -160, 0.5, -200)
frame.BackgroundColor3 = Color3.fromRGB(30, 32, 40)
frame.BorderSizePixel = 0
frame.Parent = gui

local frameCorner = Instance.new("UICorner")
frameCorner.CornerRadius = UDim.new(0, 10)
frameCorner.Parent = frame

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, 0, 0, 42)
title.BackgroundColor3 = Color3.fromRGB(45, 48, 60)
title.BorderSizePixel = 0
title.Text = "Shader Saver  •  Drag here"
title.TextColor3 = Color3.new(1, 1, 1)
title.Font = Enum.Font.GothamBold
title.TextSize = 14
title.Active = true
title.Parent = frame

local titleCorner = Instance.new("UICorner")
titleCorner.CornerRadius = UDim.new(0, 10)
titleCorner.Parent = title

local toggle = Instance.new("TextButton")
toggle.Size = UDim2.new(1, -30, 0, 36)
toggle.Position = UDim2.fromOffset(15, 54)
toggle.BorderSizePixel = 0
toggle.TextColor3 = Color3.new(1, 1, 1)
toggle.Font = Enum.Font.GothamBold
toggle.TextSize = 14
toggle.Parent = frame

local toggleCorner = Instance.new("UICorner")
toggleCorner.CornerRadius = UDim.new(0, 7)
toggleCorner.Parent = toggle

local nameBox = Instance.new("TextBox")
nameBox.Size = UDim2.new(1, -115, 0, 36)
nameBox.Position = UDim2.fromOffset(15, 100)
nameBox.BackgroundColor3 = Color3.fromRGB(50, 53, 65)
nameBox.BorderSizePixel = 0
nameBox.PlaceholderText = "Profile name"
nameBox.PlaceholderColor3 = Color3.fromRGB(170, 175, 185)
nameBox.Text = ""
nameBox.TextColor3 = Color3.new(1, 1, 1)
nameBox.Font = Enum.Font.Gotham
nameBox.TextSize = 14
nameBox.ClearTextOnFocus = false
nameBox.Parent = frame

local nameCorner = Instance.new("UICorner")
nameCorner.CornerRadius = UDim.new(0, 7)
nameCorner.Parent = nameBox

local saveButton = Instance.new("TextButton")
saveButton.Size = UDim2.fromOffset(75, 36)
saveButton.Position = UDim2.new(1, -90, 0, 100)
saveButton.BackgroundColor3 = Color3.fromRGB(65, 100, 175)
saveButton.BorderSizePixel = 0
saveButton.Text = "Save"
saveButton.TextColor3 = Color3.new(1, 1, 1)
saveButton.Font = Enum.Font.GothamBold
saveButton.TextSize = 14
saveButton.Parent = frame

local saveCorner = Instance.new("UICorner")
saveCorner.CornerRadius = UDim.new(0, 7)
saveCorner.Parent = saveButton

local listTitle = Instance.new("TextLabel")
listTitle.Size = UDim2.new(1, -110, 0, 28)
listTitle.Position = UDim2.fromOffset(15, 145)
listTitle.BackgroundTransparency = 1
listTitle.Text = "Saved shaders"
listTitle.TextXAlignment = Enum.TextXAlignment.Left
listTitle.TextColor3 = Color3.fromRGB(230, 230, 235)
listTitle.Font = Enum.Font.GothamBold
listTitle.TextSize = 14
listTitle.Parent = frame

local refreshButton = Instance.new("TextButton")
refreshButton.Size = UDim2.fromOffset(75, 28)
refreshButton.Position = UDim2.new(1, -90, 0, 145)
refreshButton.BackgroundColor3 = Color3.fromRGB(70, 73, 85)
refreshButton.BorderSizePixel = 0
refreshButton.Text = "Refresh"
refreshButton.TextColor3 = Color3.new(1, 1, 1)
refreshButton.Font = Enum.Font.Gotham
refreshButton.TextSize = 12
refreshButton.Parent = frame

local refreshCorner = Instance.new("UICorner")
refreshCorner.CornerRadius = UDim.new(0, 7)
refreshCorner.Parent = refreshButton

local list = Instance.new("ScrollingFrame")
list.Size = UDim2.new(1, -30, 0, 155)
list.Position = UDim2.fromOffset(15, 180)
list.BackgroundColor3 = Color3.fromRGB(40, 42, 52)
list.BorderSizePixel = 0
list.ScrollBarThickness = 5
list.CanvasSize = UDim2.fromOffset(0, 0)
list.Parent = frame

local listCorner = Instance.new("UICorner")
listCorner.CornerRadius = UDim.new(0, 7)
listCorner.Parent = list

local padding = Instance.new("UIPadding")
padding.PaddingTop = UDim.new(0, 6)
padding.PaddingBottom = UDim.new(0, 6)
padding.PaddingLeft = UDim.new(0, 6)
padding.PaddingRight = UDim.new(0, 6)
padding.Parent = list

local layout = Instance.new("UIListLayout")
layout.Padding = UDim.new(0, 5)
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.Parent = list

local status = Instance.new("TextLabel")
status.Size = UDim2.new(1, -30, 0, 48)
status.Position = UDim2.fromOffset(15, 343)
status.BackgroundTransparency = 1
status.Text = "Click a saved shader to load it."
status.TextColor3 = Color3.fromRGB(200, 205, 220)
status.TextWrapped = true
status.Font = Enum.Font.Gotham
status.TextSize = 12
status.Parent = frame

local function updateToggle()
    toggle.Text = settings.enabled and "Shader: ON" or "Shader: OFF"
    toggle.BackgroundColor3 = settings.enabled
        and Color3.fromRGB(55, 145, 95)
        or Color3.fromRGB(145, 65, 65)
end

local function addProfileButton(label, callback)
    local button = Instance.new("TextButton")
    button.Size = UDim2.new(1, 0, 0, 32)
    button.BackgroundColor3 = Color3.fromRGB(65, 68, 82)
    button.BorderSizePixel = 0
    button.Text = label
    button.TextColor3 = Color3.new(1, 1, 1)
    button.Font = Enum.Font.Gotham
    button.TextSize = 13
    button.Parent = list

    local buttonCorner = Instance.new("UICorner")
    buttonCorner.CornerRadius = UDim.new(0, 6)
    buttonCorner.Parent = button

    button.MouseButton1Click:Connect(callback)
end

local function refreshProfiles()
    for _, child in ipairs(list:GetChildren()) do
        if child:IsA("TextButton") then
            child:Destroy()
        end
    end

    local ready, message = prepareFolders()

    if not ready then
        status.Text = message
        return
    end

    local ok, files = pcall(listfiles, PROFILE_FOLDER)

    if not ok or type(files) ~= "table" then
        status.Text = "Could not read the profiles folder."
        return
    end

    local profiles = {}

    for _, path in ipairs(files) do
        local filename = path:match("([^/\\]+)$")
        local name = filename and filename:match("^(.*)%.json$")

        if name then
            table.insert(profiles, {
                name = name,
                path = path,
            })
        end
    end

    table.sort(profiles, function(a, b)
        return a.name:lower() < b.name:lower()
    end)

    for _, profile in ipairs(profiles) do
        local selectedProfile = profile

        addProfileButton(selectedProfile.name, function()
            local loaded, result = loadProfile(selectedProfile.path)
            status.Text = loaded
                and ("Loaded: " .. selectedProfile.name)
                or result

            if loaded then
                nameBox.Text = selectedProfile.name
                updateToggle()
            end
        end)
    end

    local oldExists = false

    pcall(function()
        oldExists = isfile(OLD_SETTINGS_FILE)
    end)

    if oldExists then
        addProfileButton("Previous settings", function()
            local loaded, result = loadPreviousSettings()
            status.Text = result

            if loaded then
                updateToggle()
            end
        end)
    end

    if #profiles == 0 and not oldExists then
        status.Text = "No saved shaders yet. Enter a name and press Save."
    else
        status.Text = "Click a saved shader to load it."
    end

    list.CanvasSize = UDim2.fromOffset(
        0,
        layout.AbsoluteContentSize.Y + 12
    )
end

layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
    list.CanvasSize = UDim2.fromOffset(
        0,
        layout.AbsoluteContentSize.Y + 12
    )
end)

toggle.MouseButton1Click:Connect(function()
    settings.enabled = not settings.enabled
    updateToggle()
    applyShader()

    status.Text = "Shader updated. Press Save to update a profile."
end)

saveButton.MouseButton1Click:Connect(function()
    local ok, message = saveProfile(nameBox.Text)

    if ok then
        refreshProfiles()
    end

    status.Text = message
end)

refreshButton.MouseButton1Click:Connect(refreshProfiles)

-- Drag the window with a mouse or touchscreen.
local dragging = false
local dragInput
local dragStart
local startPosition

title.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then

        dragging = true
        dragStart = input.Position
        startPosition = frame.Position

        input.Changed:Connect(function()
            if input.UserInputState == Enum.UserInputState.End then
                dragging = false
            end
        end)
    end
end)

title.InputChanged:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseMovement
        or input.UserInputType == Enum.UserInputType.Touch then
        dragInput = input
    end
end)

local dragConnection

dragConnection = UserInputService.InputChanged:Connect(function(input)
    if dragging and input == dragInput then
        local delta = input.Position - dragStart

        frame.Position = UDim2.new(
            startPosition.X.Scale,
            startPosition.X.Offset + delta.X,
            startPosition.Y.Scale,
            startPosition.Y.Offset + delta.Y
        )
    end
end)

updateToggle()
applyShader()
refreshProfiles()

-- Restore the shader if the game removes or changes it.
local elapsed = 0
local restoreConnection

restoreConnection = RunService.Heartbeat:Connect(function(deltaTime)
    if not gui.Parent then
        restoreConnection:Disconnect()
        dragConnection:Disconnect()
        return
    end

    elapsed = elapsed + deltaTime

    if elapsed >= 1 then
        elapsed = 0
        pcall(applyShader)
    end
end)

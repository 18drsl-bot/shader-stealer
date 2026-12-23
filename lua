-- Shader Saver with saved profile list
--
-- Profiles are saved as Lua scripts you can run on their own:
-- executor workspace/ShaderSaver/profiles/<name>.lua
--
-- Previous version:
-- executor workspace/ShaderSaver/settings.txt

-- Needed when this runs from autoexec, before the game has loaded.
if not game:IsLoaded() then
    game.Loaded:Wait()
end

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

-- Each game remembers its own shader, so it never follows you to other games.
local LAST_FILE = ROOT_FOLDER .. "/last_" .. tostring(game.GameId) .. ".txt"
local OLD_SETTINGS_FILE = ROOT_FOLDER .. "/settings.txt"

-- Only used to read profiles made by the older version of this script.
local defaults = {
    enabled = true,
    bloomIntensity = 0.5,
    bloomSize = 24,
    bloomThreshold = 1,
    brightness = 0.03,
    contrast = 0.12,
    saturation = 0.15,
}

-- Everything that gets copied from a game.
local LIGHTING_PROPERTIES = {
    "Ambient", "OutdoorAmbient", "Brightness", "ClockTime",
    "ColorShift_Top", "ColorShift_Bottom", "EnvironmentDiffuseScale",
    "EnvironmentSpecularScale", "ExposureCompensation", "FogColor",
    "FogStart", "FogEnd", "GeographicLatitude", "GlobalShadows",
    "ShadowSoftness",
}

local EFFECT_PROPERTIES = {
    BloomEffect = { "Intensity", "Size", "Threshold" },
    BlurEffect = { "Size" },
    ColorCorrectionEffect = { "Brightness", "Contrast", "Saturation", "TintColor" },
    ColorGradingEffect = { "TonemapperPreset" },
    DepthOfFieldEffect = { "FarIntensity", "FocusDistance", "InFocusRadius", "NearIntensity" },
    SunRaysEffect = { "Intensity", "Spread" },
}

local SCENE_PROPERTIES = {
    Atmosphere = { "Density", "Offset", "Color", "Decay", "Glare", "Haze" },
    Sky = {
        "SkyboxBk", "SkyboxDn", "SkyboxFt", "SkyboxLf", "SkyboxRt", "SkyboxUp",
        "SunTextureId", "MoonTextureId", "SunAngularSize", "MoonAngularSize",
        "StarCount", "CelestialBodiesShown",
    },
}

-- Shared with the saved shader files, so only one shader runs at a time.
local env = type(getgenv) == "function" and getgenv() or _G
local restart = nil -- turns the last shader back on

-- This part is written into every saved file. It shows the shader.
local ENGINE = [==[
-- You do not need to change anything below this line.
if not game:IsLoaded() then
    game.Loaded:Wait()
end

local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local env = type(getgenv) == "function" and getgenv() or _G

local PREFIX = "ShaderSaver_"
local LOOP_NAME = "ShaderSaver_Keep"

local POST_EFFECTS = {
    BloomEffect = true, BlurEffect = true, ColorCorrectionEffect = true,
    ColorGradingEffect = true, DepthOfFieldEffect = true, SunRaysEffect = true,
}
local SCENE_OBJECTS = { Sky = true, Atmosphere = true }

local owned, original, disabled, removed = {}, {}, {}, {}

local function set(object, property, value)
    object[property] = value
end

local function hideGameShader(container)
    for _, object in ipairs(container:GetChildren()) do
        if object.Name:sub(1, #PREFIX) ~= PREFIX then
            if POST_EFFECTS[object.ClassName] and object.Enabled then
                disabled[object] = true
                object.Enabled = false
            elseif SCENE_OBJECTS[object.ClassName] then
                removed[object] = container
                object.Parent = nil
            end
        end
    end
end

local function showEffect(index, info)
    local object = owned[index]

    if not object or object.Parent ~= Lighting then
        object = Instance.new(info.class)
        object.Name = PREFIX .. index .. "_" .. info.class
        owned[index] = object
    end

    for property, value in pairs(info) do
        if property ~= "class" then
            pcall(set, object, property, value)
        end
    end

    if POST_EFFECTS[info.class] then
        object.Enabled = true
    end

    if object.Parent ~= Lighting then
        object.Parent = Lighting
    end
end

local function apply()
    if not keepGameShader then
        pcall(hideGameShader, Lighting)

        if workspace.CurrentCamera then
            pcall(hideGameShader, workspace.CurrentCamera)
        end

        for property, value in pairs(lighting) do
            pcall(set, Lighting, property, value)
        end
    end

    for index, info in ipairs(effects) do
        pcall(showEffect, index, info)
    end
end

-- Remember this shader for this game only, and bring it back after changing
-- servers. In a different game this finds nothing and does nothing.
local AFTER_TELEPORT = [[
if not game:IsLoaded() then
    game.Loaded:Wait()
end
local ok, name = pcall(readfile, "ShaderSaver/last_" .. tostring(game.GameId) .. ".txt")
if ok and name ~= "" then
    for _, extension in ipairs({ ".lua", ".txt" }) do
        local path = "ShaderSaver/profiles/" .. name .. extension
        if isfile(path) then
            loadstring(readfile(path))()
            break
        end
    end
end
]]

local function remember()
    pcall(function()
        writefile("ShaderSaver/last_" .. tostring(game.GameId) .. ".txt", shaderName)
    end)

    local queue = queue_on_teleport or queueonteleport
        or (type(syn) == "table" and syn.queue_on_teleport)

    if queue and not env.ShaderSaverQueued then
        env.ShaderSaverQueued = pcall(queue, AFTER_TELEPORT)
    end
end

local start

local function stop()
    pcall(function()
        RunService:UnbindFromRenderStep(LOOP_NAME)
    end)

    for _, object in pairs(owned) do
        pcall(object.Destroy, object)
    end

    for property, value in pairs(original) do
        pcall(set, Lighting, property, value)
    end

    for object in pairs(disabled) do
        pcall(set, object, "Enabled", true)
    end

    for object, container in pairs(removed) do
        pcall(set, object, "Parent", container)
    end

    owned, original, disabled, removed = {}, {}, {}, {}
    env.ShaderSaverStop = nil

    return start
end

function start()
    if env.ShaderSaverStop then
        env.ShaderSaverStop()
    end

    if not keepGameShader then
        for property in pairs(lighting) do
            pcall(function()
                original[property] = Lighting[property]
            end)
        end
    end

    env.ShaderSaverStop = stop

    apply()

    -- Put the shader back every frame, right before the screen is drawn.
    RunService:BindToRenderStep(LOOP_NAME, Enum.RenderPriority.Last.Value, apply)
    remember()
end

start()
]==]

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

local function isOurs(object)
    return object.Name:sub(1, #EFFECT_PREFIX) == EFFECT_PREFIX
end

local function readProperties(object, names, result)
    for _, property in ipairs(names) do
        pcall(function()
            result[property] = object[property]
        end)
    end

    return result
end

-- Copy the look of the game you are in right now.
local function captureShader()
    local data = {
        keepGameShader = false,
        lighting = readProperties(Lighting, LIGHTING_PROPERTIES, {}),
        effects = {},
    }

    -- Games can put effects in Lighting or in the camera.
    local containers = { Lighting }

    if workspace.CurrentCamera then
        table.insert(containers, workspace.CurrentCamera)
    end

    for _, container in ipairs(containers) do
        for _, object in ipairs(container:GetChildren()) do
            local class = object.ClassName
            local names = SCENE_PROPERTIES[class]

            if EFFECT_PROPERTIES[class] and object.Enabled then
                names = EFFECT_PROPERTIES[class]
            end

            if names and not isOurs(object) then
                table.insert(
                    data.effects,
                    readProperties(object, names, { class = class })
                )
            end
        end
    end

    return data
end

-- Turning a shader into Lua code ------------------------------------------

local function valueToLua(value)
    local kind = typeof(value)

    if kind == "Color3" then
        return string.format("Color3.new(%.6g, %.6g, %.6g)", value.R, value.G, value.B)
    elseif kind == "EnumItem" then
        return '"' .. value.Name .. '"'
    elseif kind == "number" and value == value then
        return string.format("%.6g", math.clamp(value, -1e9, 1e9))
    elseif kind == "boolean" then
        return tostring(value)
    elseif kind == "string" then
        local text = value:gsub("%c", ""):gsub("\\", "\\\\"):gsub('"', '\\"')
        return '"' .. text .. '"'
    end

    return nil
end

local function shaderToLua(data, name)
    local lines = {
        "-- Shader: " .. name:gsub("%c", ""),
        "-- Made with Shader Saver. Run this file in your executor to show it.",
        "",
        "local shaderName = " .. valueToLua(name),
        "local keepGameShader = " .. tostring(data.keepGameShader == true),
        "",
        "local lighting = {",
    }

    local function addProperties(values, names, indent)
        for _, property in ipairs(names) do
            local text = valueToLua(values[property])

            if text then
                table.insert(lines, indent .. property .. " = " .. text .. ",")
            end
        end
    end

    addProperties(data.lighting, LIGHTING_PROPERTIES, "    ")
    table.insert(lines, "}")
    table.insert(lines, "")
    table.insert(lines, "local effects = {")

    for _, info in ipairs(data.effects) do
        table.insert(lines, "    {")
        table.insert(lines, '        class = "' .. info.class .. '",')
        addProperties(
            info,
            EFFECT_PROPERTIES[info.class] or SCENE_PROPERTIES[info.class],
            "        "
        )
        table.insert(lines, "    },")
    end

    table.insert(lines, "}")
    table.insert(lines, "")

    return table.concat(lines, "\n") .. "\n" .. ENGINE
end

-- Reading a saved Lua file back. Only the values are read, so clicking a
-- profile in the list never runs unknown code from the file.
local function luaToValue(text)
    if text == "true" or text == "false" then
        return text == "true"
    end

    local quoted = text:match('^"(.*)"$')

    if quoted then
        return (quoted:gsub("\\(.)", "%1"))
    end

    local r, g, b = text:match("^Color3%.new%(([^,]+),([^,]+),([^,]+)%)$")

    if r and tonumber(r) and tonumber(g) and tonumber(b) then
        return Color3.new(tonumber(r), tonumber(g), tonumber(b))
    end

    return tonumber(text)
end

local function luaToShader(contents)
    local data = { keepGameShader = false, lighting = {}, effects = {} }
    local section
    local target
    local foundLighting, foundEffects = false, false

    for line in contents:gmatch("[^\r\n]+") do
        if line:match("^local keepGameShader = true") then
            data.keepGameShader = true
        elseif line:match("^local lighting = {") then
            section, target, foundLighting = "lighting", data.lighting, true
        elseif line:match("^local effects = {") then
            section, target, foundEffects = "effects", nil, true
        elseif line:match("^}") then
            if section == "effects" then
                break
            end
            section, target = nil, nil
        elseif section == "effects" and line:match("^%s+{%s*$") then
            target = {}
            table.insert(data.effects, target)
        elseif target then
            local key, text = line:match("^%s+([%w_]+)%s*=%s*(.-),?%s*$")

            if key then
                target[key] = luaToValue(text)
            end
        end
    end

    if not foundLighting or not foundEffects then
        return nil
    end

    for _, info in ipairs(data.effects) do
        if not info.class
            or not (EFFECT_PROPERTIES[info.class] or SCENE_PROPERTIES[info.class]) then
            return nil
        end
    end

    return data
end

-- Reading files from older versions of this script -------------------------

local function convertOldSettings(loaded)
    local values = {}

    for key, defaultValue in pairs(defaults) do
        values[key] = defaultValue

        if type(loaded[key]) == type(defaultValue) then
            values[key] = loaded[key]
        end
    end

    return {
        keepGameShader = true,
        lighting = {},
        effects = {
            {
                class = "BloomEffect",
                Intensity = values.bloomIntensity,
                Size = values.bloomSize,
                Threshold = values.bloomThreshold,
            },
            {
                class = "ColorCorrectionEffect",
                Brightness = values.brightness,
                Contrast = values.contrast,
                Saturation = values.saturation,
            },
        },
    }
end

local function decodeOldValues(values, result)
    for property, value in pairs(values) do
        if type(value) == "table" and value.color then
            result[property] = Color3.new(value.color[1], value.color[2], value.color[3])
        elseif type(value) == "table" then
            result[property] = value.enum
        else
            result[property] = value
        end
    end

    return result
end

local function jsonToShader(contents)
    local loaded = HttpService:JSONDecode(contents)

    if type(loaded) ~= "table" then
        return nil
    end

    if loaded.version ~= 2 then
        for key in pairs(defaults) do
            if loaded[key] ~= nil then
                return convertOldSettings(loaded)
            end
        end
        return nil
    end

    local data = {
        keepGameShader = loaded.overlay == true,
        lighting = decodeOldValues(loaded.lighting, {}),
        effects = {},
    }

    for _, info in ipairs(loaded.effects) do
        if not (EFFECT_PROPERTIES[info.class] or SCENE_PROPERTIES[info.class]) then
            return nil
        end

        table.insert(
            data.effects,
            decodeOldValues(info.properties, { class = info.class })
        )
    end

    return data
end

-- Saving, loading and deleting ---------------------------------------------

-- Write the code and check it is really there. Some executors block .lua
-- files, so use .txt (with the same code inside) if that happens.
local function writeShaderFile(name, code)
    local problem = "the file was not created"

    for _, extension in ipairs({ ".lua", ".txt" }) do
        local path = PROFILE_FOLDER .. "/" .. name .. extension
        local ok, result = pcall(function()
            writefile(path, code)
            return isfile(path) and #readfile(path) > 0
        end)

        if ok and result then
            return path, name .. extension
        elseif not ok then
            problem = tostring(result)
        end
    end

    error(problem, 0)
end

local function copyCode(path)
    local copy = type(setclipboard) == "function" and setclipboard
        or type(toclipboard) == "function" and toclipboard

    if not copy then
        return false, "Your executor does not support copying."
    end

    local ok = pcall(function()
        copy(readfile(path))
    end)

    if not ok then
        return false, "Could not copy the code."
    end

    return true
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

    -- Always copy the game's own shader. If a loaded shader is on, take it
    -- off for a moment (too short to see) and put it straight back.
    local turnBackOn = env.ShaderSaverStop and env.ShaderSaverStop()
    local captured, data = pcall(captureShader)

    if turnBackOn then
        turnBackOn()
    end

    if not captured then
        return false, "Could not copy the shader: " .. tostring(data)
    end

    local ok, err, filename = pcall(function()
        return writeShaderFile(name, shaderToLua(data, name))
    end)

    if not ok then
        return false, "Could not save: " .. tostring(err)
    end

    return true, "Saved this game's shader: " .. filename
end

local function deleteProfile(paths)
    if type(delfile) ~= "function" then
        return false, "Your executor does not support deleting files."
    end

    for _, path in ipairs(paths) do
        local ok, err = pcall(delfile, path)

        if not ok then
            return false, "Could not delete: " .. tostring(err)
        end
    end

    return true
end

local function showShader(data, name)
    if type(loadstring) ~= "function" then
        return false, "Your executor does not support loadstring."
    end

    local ok, err = pcall(function()
        assert(loadstring(shaderToLua(data, name)))()
    end)

    if not ok then
        return false, "Could not show the shader: " .. tostring(err)
    end

    return true, "Loaded: " .. name
end

local function loadProfile(path, name)
    local ok, data = pcall(function()
        local contents = readfile(path)

        if path:match("%.json$") then
            return jsonToShader(contents)
        end

        return luaToShader(contents)
    end)

    if not ok or not data then
        return false, "Could not read that profile."
    end

    return showShader(data, name)
end

local function loadPreviousSettings()
    local ok, data = pcall(function()
        local loaded = {}
        local contents = readfile(OLD_SETTINGS_FILE)

        for line in contents:gmatch("[^\r\n]+") do
            local key, value = line:match("^([^=]+)=(.+)$")

            if key and type(defaults[key]) == "number" then
                loaded[key] = tonumber(value)
            end
        end

        return convertOldSettings(loaded)
    end)

    if not ok then
        return false, "Could not load previous settings."
    end

    return showShader(data, "Previous settings")
end

-- Replace the previous GUI if this script is run again.
local oldGui = playerGui:FindFirstChild(GUI_NAME)

if oldGui then
    oldGui:Destroy()

    -- Give the old copy a moment to put the game's look back.
    RunService.Heartbeat:Wait()
    RunService.Heartbeat:Wait()
end

-- Clean up after older versions, but keep a shader that is still running.
if not env.ShaderSaverStop then
    for _, object in ipairs(Lighting:GetChildren()) do
        if isOurs(object) then
            object:Destroy()
        end
    end
end

local gui = Instance.new("ScreenGui")
gui.Name = GUI_NAME
gui.ResetOnSpawn = false
gui.Parent = playerGui

local frame = Instance.new("Frame")
frame.Name = "Window"
frame.Size = UDim2.fromOffset(320, 440)
frame.Position = UDim2.new(0.5, -160, 0.5, -220)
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
title.Text = "Shader Saver v6  •  Drag here"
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

local pathLabel = Instance.new("TextLabel")
pathLabel.Size = UDim2.new(1, -30, 0, 36)
pathLabel.Position = UDim2.fromOffset(15, 395)
pathLabel.BackgroundTransparency = 1
pathLabel.Text = "Files are saved in your executor's folder:\nworkspace/" .. PROFILE_FOLDER
pathLabel.TextColor3 = Color3.fromRGB(150, 190, 255)
pathLabel.TextWrapped = true
pathLabel.Font = Enum.Font.Gotham
pathLabel.TextSize = 12
pathLabel.Parent = frame

local function updateToggle()
    local active = env.ShaderSaverStop ~= nil

    toggle.Text = active and "Loaded shader: ON" or "Loaded shader: OFF"
    toggle.BackgroundColor3 = active
        and Color3.fromRGB(55, 145, 95)
        or Color3.fromRGB(145, 65, 65)
end

local function addProfileButton(label, callback, onDelete, onCopy)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, 0, 0, 32)
    row.BackgroundTransparency = 1
    row.BorderSizePixel = 0
    row.Parent = list

    local button = Instance.new("TextButton")
    button.Size = UDim2.new(1, onDelete and -98 or 0, 1, 0)
    button.TextTruncate = Enum.TextTruncate.AtEnd
    button.BackgroundColor3 = Color3.fromRGB(65, 68, 82)
    button.BorderSizePixel = 0
    button.Text = label
    button.TextColor3 = Color3.new(1, 1, 1)
    button.Font = Enum.Font.Gotham
    button.TextSize = 13
    button.Parent = row

    local buttonCorner = Instance.new("UICorner")
    buttonCorner.CornerRadius = UDim.new(0, 6)
    buttonCorner.Parent = button

    button.MouseButton1Click:Connect(callback)

    if not onDelete then
        return
    end

    local copyButton = Instance.new("TextButton")
    copyButton.Size = UDim2.new(0, 44, 1, 0)
    copyButton.Position = UDim2.new(1, -93, 0, 0)
    copyButton.BackgroundColor3 = Color3.fromRGB(65, 100, 175)
    copyButton.BorderSizePixel = 0
    copyButton.Text = "Copy"
    copyButton.TextColor3 = Color3.new(1, 1, 1)
    copyButton.Font = Enum.Font.GothamBold
    copyButton.TextSize = 12
    copyButton.Parent = row

    local copyCorner = Instance.new("UICorner")
    copyCorner.CornerRadius = UDim.new(0, 6)
    copyCorner.Parent = copyButton

    copyButton.MouseButton1Click:Connect(onCopy)

    local deleteButton = Instance.new("TextButton")
    deleteButton.Size = UDim2.new(0, 44, 1, 0)
    deleteButton.Position = UDim2.new(1, -44, 0, 0)
    deleteButton.BackgroundColor3 = Color3.fromRGB(145, 65, 65)
    deleteButton.BorderSizePixel = 0
    deleteButton.Text = "X"
    deleteButton.TextColor3 = Color3.new(1, 1, 1)
    deleteButton.Font = Enum.Font.GothamBold
    deleteButton.TextSize = 12
    deleteButton.Parent = row

    local deleteCorner = Instance.new("UICorner")
    deleteCorner.CornerRadius = UDim.new(0, 6)
    deleteCorner.Parent = deleteButton

    -- First click asks, second click deletes.
    local confirming = false

    deleteButton.MouseButton1Click:Connect(function()
        if confirming then
            onDelete()
            return
        end

        confirming = true
        deleteButton.Text = "Sure?"

        task.delay(3, function()
            confirming = false
            deleteButton.Text = "X"
        end)
    end)
end

local refreshProfiles

function refreshProfiles()
    for _, child in ipairs(list:GetChildren()) do
        if child:IsA("Frame") then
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
    local byName = {}

    for _, path in ipairs(files) do
        local filename = path:match("([^/\\]+)$") or ""
        local name, extension = filename:match("^(.*)%.(%a+)$")

        if name and (extension == "lua" or extension == "txt" or extension == "json") then
            local profile = byName[name]

            if not profile then
                profile = { name = name, files = {} }
                byName[name] = profile
                table.insert(profiles, profile)
            end

            table.insert(profile.files, path)

            if not profile.path or extension == "lua"
                or (extension == "txt" and profile.path:match("%.json$")) then
                profile.path = path
            end
        end
    end

    -- Update files from older versions so they have the newest code.
    for _, profile in ipairs(profiles) do
        if not profile.path:match("%.json$") then
            pcall(function()
                local contents = readfile(profile.path)
                local data = not contents:find("ShaderSaver/last_", 1, true)
                    and luaToShader(contents)

                if data then
                    writefile(profile.path, shaderToLua(data, profile.name))
                end
            end)
        elseif profile.path:match("%.json$") then
            pcall(function()
                local data = jsonToShader(readfile(profile.path))

                if data then
                    local newPath = writeShaderFile(
                        profile.name,
                        shaderToLua(data, profile.name)
                    )
                    table.insert(profile.files, newPath)
                    profile.path = newPath
                end
            end)
        end
    end

    table.sort(profiles, function(a, b)
        return a.name:lower() < b.name:lower()
    end)

    for _, profile in ipairs(profiles) do
        local selectedProfile = profile

        addProfileButton(selectedProfile.name, function()
            local _, result = loadProfile(selectedProfile.path, selectedProfile.name)
            status.Text = result

            updateToggle()
        end, function()
            local deleted, result = deleteProfile(selectedProfile.files)

            if deleted then
                refreshProfiles()
            end

            status.Text = deleted
                and ("Deleted: " .. selectedProfile.name)
                or result
        end, function()
            local copied, result = copyCode(selectedProfile.path)
            status.Text = copied
                and "Lua code copied! Paste it into your executor and run it."
                or result
        end)
    end

    local oldExists = false

    pcall(function()
        oldExists = isfile(OLD_SETTINGS_FILE)
    end)

    if oldExists then
        addProfileButton("Previous settings", function()
            local _, result = loadPreviousSettings()
            status.Text = result
            updateToggle()
        end)
    end

    if #profiles == 0 and not oldExists then
        status.Text = "Enter a name and press Save to copy this game's shader."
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
    if env.ShaderSaverStop then
        restart = env.ShaderSaverStop()
        pcall(writefile, LAST_FILE, "") -- do not bring it back next time
        status.Text = "Loaded shader is off."
    elseif restart then
        restart()
        status.Text = "Loaded shader is on."
    else
        status.Text = "Click a saved shader first."
    end

    updateToggle()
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

refreshProfiles()

-- Bring back the last shader that was on in this game.
if not env.ShaderSaverStop and supportsFiles() then
    local ok, name = pcall(readfile, LAST_FILE)

    if ok and name ~= "" then
        for _, extension in ipairs({ ".lua", ".txt" }) do
            local path = PROFILE_FOLDER .. "/" .. name .. extension
            local found, exists = pcall(isfile, path)

            if found and exists then
                local _, message = loadProfile(path, name)
                status.Text = message
                break
            end
        end
    end
end

updateToggle()

-- Keep the ON/OFF button correct. The shader itself keeps running even if
-- the game removes this window.
local elapsed = 0
local updateConnection

updateConnection = RunService.Heartbeat:Connect(function(deltaTime)
    if not gui.Parent then
        updateConnection:Disconnect()
        dragConnection:Disconnect()
        return
    end

    elapsed = elapsed + deltaTime

    if elapsed >= 0.5 then
        elapsed = 0
        updateToggle()
    end
end)


-- Services

local Players = game:GetService("Players")
local ReSt = game:GetService("ReplicatedStorage")
local RS = game:GetService("RunService")
local TS = game:GetService("TweenService")
local CG = game:GetService("CoreGui")

-- Variables

local Plr = Players.LocalPlayer
local Char = Plr.Character or Plr.CharacterAdded:Wait()
local Hum = Char:WaitForChild("Humanoid")
local Camera = workspace.CurrentCamera

local StaticRushSpeed = 60

local EntityConnections = {}
local Spawner = {}

local deathInProgress = false

-- Default Configuration

local DefaultConfig = {
    Speed = 100,
    DelayTime = 2,
    HeightOffset = 0,

    CanKill = true,
    KillRange = 50,

    BackwardsMovement = false,
    BreakLights = true,

    FlickerLights = {
        true,
        1,
    },

    Cycles = {
        Min = 1,
        Max = 1,
        WaitTime = 2,
    },

    CamShake = {
        true,
        {5, 15, 0.1, 1},
        100,
    },

    Jumpscare = {
        false,
        {},
    },

    CustomDialog = {},
}

-- Load Default Config

local configSuccess, loadedConfig = pcall(function()
    return loadstring(game:HttpGet(
        "https://raw.githubusercontent.com/DripCapybara/Test/main/Doors/Backup/DefaultConfig.lua"
    ))()
end)

if configSuccess and type(loadedConfig) == "table" then
    for i, v in pairs(loadedConfig) do
        DefaultConfig[i] = v
    end
end

-- Module Loading

local legacyhotelmodule =
    ReSt:FindFirstChild("ClientModules")
    or ReSt:FindFirstChild("ModulesClient")

local ModuleScripts = {}

if legacyhotelmodule then
    local events = legacyhotelmodule:FindFirstChild("Module_Events")

    if events then
        local success, result = pcall(require, events)

        if success then
            ModuleScripts.ModuleEvents = result
        else
            warn("Spawner: Module_Events failed:", result)
        end
    end
end

task.spawn(function()
    local playerGui = Plr:WaitForChild("PlayerGui")
    local mainUI = playerGui:WaitForChild("MainUI")
    local initiator = mainUI:WaitForChild("Initiator")
    local mainGame = initiator:WaitForChild("Main_Game")

    local success, result = pcall(require, mainGame)

    if success then
        ModuleScripts.MainGame = result
    else
        warn("Spawner: Main_Game failed:", result)
    end
end)

-- Safe Destroy

local function safeDestroy(object)
    if object and typeof(object) == "Instance" and object.Parent then
        object:Destroy()
    end
end

-- Character Handling

local function onCharacterAdded(char)
    Char = char
    Hum = char:WaitForChild("Humanoid")
    deathInProgress = false
end

local function getPlayerRoot()
    if not Char then
        return nil
    end

    return Char:FindFirstChild("HumanoidRootPart")
        or Char:FindFirstChild("Head")
end

-- Asset Loading

local function LoadCustomAsset(asset)
    if asset == nil then
        return ""
    end

    local assetString = tostring(asset)

    if assetString:find("rbxassetid://")
        or assetString:find("rbxasset://") then
        return assetString
    end

    if tonumber(assetString) then
        return "rbxassetid://" .. assetString
    end

    if assetString:match("^https?://") then
        local fileName = "CustomImage_" ..
            tostring(math.random(1, 100000000)) .. ".txt"

        local success, result = pcall(function()
            writefile(fileName, game:HttpGet(assetString))
        end)

        if success then
            local getAsset = getcustomasset or getsynasset

            if getAsset then
                local ok, customAsset = pcall(getAsset, fileName)

                if ok then
                    return customAsset
                end
            end
        else
            warn("Spawner: Image download failed:", result)
        end
    end

    return assetString
end

-- Model Loading

local function GetGitModel(ModelUrl, ModelName)
    ModelUrl = tostring(ModelUrl)

    -- Roblox Asset IDs

    local assetId =
        ModelUrl:match("^rbxassetid://(%d+)$")
        or ModelUrl:match("^(%d+)$")
        or ModelUrl:match("[?&]id=(%d+)")

    if assetId then
        local success, objects = pcall(function()
            return game:GetObjects("rbxassetid://" .. assetId)
        end)

        if not success then
            warn("Spawner: Roblox model loading failed:", objects)
            return nil
        end

        local model = objects and objects[1]

        if model then
            model.Name = ModelName
        end

        return model
    end

    -- GitHub Blob URL Conversion

    ModelUrl = ModelUrl:gsub(
        "https://github.com/([^/]+)/([^/]+)/blob/",
        "https://raw.githubusercontent.com/%1/%2/"
    )

    ModelUrl = ModelUrl:gsub("%?raw=true", "")

    -- Validate URL

    if not ModelUrl:match("^https?://") then
        warn("Spawner: Invalid model URL:", ModelUrl)
        return nil
    end

    -- Download Model

    local success, response = pcall(function()
        return game:HttpGet(ModelUrl)
    end)

    if not success then
        warn("Spawner: HTTP download failed:", response)
        return nil
    end

    -- Save Model

    local fileName = ModelName .. ".rbxm"

    local writeSuccess, writeError = pcall(function()
        writefile(fileName, response)
    end)

    if not writeSuccess then
        warn("Spawner: Model file saving failed:", writeError)
        return nil
    end

    -- Convert File Into Custom Asset

    local getAsset = getcustomasset or getsynasset

    if not getAsset then
        warn("Spawner: Missing custom asset function!")
        return nil
    end

    local assetSuccess, asset = pcall(getAsset, fileName)

    if not assetSuccess then
        warn("Spawner: Custom asset loading failed:", asset)
        return nil
    end

    -- Deserialize Model

    local loadSuccess, objects = pcall(function()
        return game:GetObjects(asset)
    end)

    if not loadSuccess then
        warn("Spawner: Model deserialization failed:", objects)
        return nil
    end

    local model = objects and objects[1]

    if model then
        model.Name = ModelName
    end

    return model
end

-- Sound Loading

local function loadSound(soundData)
    if type(soundData) ~= "table" or not soundData[1] then
        return nil
    end

    local sound = Instance.new("Sound")
    local soundId = tostring(soundData[1])
    local properties = soundData[2] or {}

    if soundId:find("rbxasset://") then
        sound.SoundId = soundId
    else
        local id = soundId:match("rbxassetid://(%d+)")
            or soundId:match("(%d+)")

        if not id then
            safeDestroy(sound)
            return nil
        end

        sound.SoundId = "rbxassetid://" .. id
    end

    for i, v in pairs(properties) do
        if i ~= "SoundId" and i ~= "Parent" then
            pcall(function()
                sound[i] = v
            end)
        end
    end

    sound.Parent = workspace

    return sound
end

-- Room Sorting

local function sortRooms(rooms)
    table.sort(rooms, function(a, b)
        local na = tonumber(a.Name)
        local nb = tonumber(b.Name)

        if na and nb then
            return na < nb
        elseif na then
            return true
        elseif nb then
            return false
        end

        return a.Name < b.Name
    end)

    return rooms
end

-- Current DOORS Node Sorting

local function sortPathfindNodes(nodes)
    table.sort(nodes, function(a, b)
        local na = tonumber(a.Name)
        local nb = tonumber(b.Name)

        if na and nb then
            return na < nb
        elseif na then
            return true
        elseif nb then
            return false
        end

        return a.Name < b.Name
    end)

    return nodes
end

-- Collect Room Nodes
-- Current DOORS: PathfindNodes
-- Hotel - Vision: Vynixu's original Nodes:GetChildren() sorting

local function collectRoomNodes(room)
    local roomNodes = {}

    -- Current DOORS

    local pathfindNodes = room:FindFirstChild("PathfindNodes")

    if pathfindNodes then
        for _, node in ipairs(pathfindNodes:GetDescendants()) do
            if node:IsA("BasePart") then
                roomNodes[#roomNodes + 1] = node
            end
        end

        sortPathfindNodes(roomNodes)

        if #roomNodes > 0 then
            return roomNodes
        end
    end

    -- Hotel - Vision (Vynixu)

    local hotelNodes = room:FindFirstChild("Nodes")

    if hotelNodes then
        roomNodes = hotelNodes:GetChildren()

        table.sort(roomNodes, function(a, b)
            return a.Name < b.Name
        end)

        for i = #roomNodes, 1, -1 do
            if not roomNodes[i]:IsA("BasePart") then
                table.remove(roomNodes, i)
            end
        end

        if #roomNodes > 0 then
            return roomNodes
        end
    end

    -- Fallback

    local startNode = room:FindFirstChild("RoomStart")
    local endNode = room:FindFirstChild("RoomEnd")

    if startNode and startNode:IsA("BasePart") then
        roomNodes[#roomNodes + 1] = startNode
    end

    if endNode and endNode:IsA("BasePart") then
        roomNodes[#roomNodes + 1] = endNode
    end

    return roomNodes
end

-- Collect Complete Route

local function collectRoute(currentRooms)
    local route = {}

    local rooms = sortRooms(currentRooms:GetChildren())

    for _, room in ipairs(rooms) do
        local roomNodes = collectRoomNodes(room)

        for _, node in ipairs(roomNodes) do
            if node.Parent and node:IsDescendantOf(currentRooms) then
                route[#route + 1] = node
            end
        end
    end

    return route
end

-- Movement
-- Vynixu-style RunService.Stepped movement.
-- Moves the complete model while preserving its rotation.

local function dragEntity(entityModel, destination, speed)
    if not entityModel or not entityModel.Parent
        or not entityModel.PrimaryPart then
        return false
    end

    speed = tonumber(speed) or 0

    if speed <= 0 then
        warn("Spawner: Invalid movement speed:", speed)
        return false
    end

    local connections = EntityConnections[entityModel]

    if not connections then
        return false
    end

    if connections.Drag then
        connections.Drag:Disconnect()
        connections.Drag = nil
    end

    local reached = false
    local valid = true

    connections.Drag = RS.Stepped:Connect(function(_, deltaTime)
        if not entityModel.Parent
            or not entityModel.PrimaryPart
            or entityModel:GetAttribute("NoAI") then

            valid = false
            reached = true

            if connections.Drag then
                connections.Drag:Disconnect()
                connections.Drag = nil
            end

            return
        end

        local primary = entityModel.PrimaryPart
        local currentPosition = primary.Position
        local difference = destination - currentPosition
        local distance = difference.Magnitude

        if distance <= 0.1 then
            reached = true

            if connections.Drag then
                connections.Drag:Disconnect()
                connections.Drag = nil
            end

            return
        end

        local stepDistance = math.min(
            deltaTime * speed,
            distance
        )

        local nextPosition = currentPosition
            + difference.Unit * stepDistance

        local rotation = primary.CFrame - primary.Position

        entityModel:SetPrimaryPartCFrame(
            CFrame.new(nextPosition) * rotation
        )
    end)

    repeat
        task.wait()
    until reached

    if connections.Drag then
        connections.Drag:Disconnect()
        connections.Drag = nil
    end

    return valid and entityModel.Parent ~= nil
end

-- Event Helper

local function runModuleEvent(names, ...)
    local events = ModuleScripts.ModuleEvents

    if not events then
        return
    end

    for _, name in ipairs(names) do
        local callback = events[name]

        if type(callback) == "function" then
            local success, err = pcall(callback, ...)

            if not success then
                warn("Spawner event error:", name, err)
            end

            return
        end
    end
end

-- Cleanup

local function cleanupEntity(entityModel, entityTable)
    local connections = EntityConnections[entityModel]

    if connections then
        for _, connection in pairs(connections) do
            if connection and connection.Connected then
                connection:Disconnect()
            end
        end

        EntityConnections[entityModel] = nil
    end

    if entityModel then
        safeDestroy(entityModel)
    end

    if entityTable and entityTable.Debug then
        task.spawn(entityTable.Debug.OnEntityDespawned)
    end
end

-- Create Entity

Spawner.createEntity = function(config)
    if type(config) ~= "table" then
        warn("Spawner: Config must be a table!")
        return nil
    end

    if config.Model == nil then
        warn("Spawner: No model specified!")
        return nil
    end

    -- Apply Defaults Without Modifying DefaultConfig

    for i, v in pairs(DefaultConfig) do
        if config[i] == nil then
            if type(v) == "table" then
                config[i] = table.clone(v)
            else
                config[i] = v
            end
        end
    end

    config.Speed = StaticRushSpeed / 100 * (tonumber(config.Speed) or 100)

    -- Load Model

    local entityModel = GetGitModel(
        config.Model,
        "CustomModel_" .. tostring(math.random(1, 100000000))
    )

    if not entityModel or not entityModel:IsA("Model") then
        warn("Spawner: Model failed to load!")
        safeDestroy(entityModel)
        return nil
    end

    -- PrimaryPart

    local primaryPart = entityModel.PrimaryPart
        or entityModel:FindFirstChildWhichIsA("BasePart", true)

    if not primaryPart then
        warn("Spawner: Model has no BasePart!")
        safeDestroy(entityModel)
        return nil
    end

    entityModel.PrimaryPart = primaryPart
    primaryPart.Anchored = true

    -- Entity Properties

    if config.CustomName then
        entityModel.Name = config.CustomName
    end

    for _, part in ipairs(entityModel:GetDescendants()) do
        if part:IsA("BasePart") then
            part.CanCollide = false
        end
    end

    entityModel:SetAttribute("IsCustomEntity", true)
    entityModel:SetAttribute("NoAI", false)

    -- Return Entity

    return {
        Model = entityModel,

        Config = config,

        Debug = {
            OnEntitySpawned = function() end,
            OnEntityDespawned = function() end,
            OnEntityStartMoving = function() end,
            OnEntityFinishedRebound = function() end,
            OnEntityEnteredRoom = function() end,
            OnLookAtEntity = function() end,
            OnDeath = function() end,
        }
    }
end

-- Run Entity

Spawner.runEntity = function(entityTable)
    if not entityTable or not entityTable.Model then
        warn("Spawner: Entity or model is nil!")
        return
    end

    local config = entityTable.Config
    local originalModel = entityTable.Model

    local currentRooms = workspace:FindFirstChild("CurrentRooms")

    if not currentRooms then
        warn("Spawner: CurrentRooms missing!")
        return
    end

    -- Collect Initial Route

    local nodes = collectRoute(currentRooms)

    if #nodes == 0 then
        warn("Spawner: No movement nodes found!")
        return
    end

    print("Spawner: Initial route contains", #nodes, "nodes.")

    -- Clone Entity

    local entityModel = originalModel:Clone()

    if not entityModel then
        return
    end

    entityModel.PrimaryPart = entityModel.PrimaryPart
        or entityModel:FindFirstChildWhichIsA("BasePart", true)

    if not entityModel.PrimaryPart then
        safeDestroy(entityModel)
        warn("Spawner: Entity has no PrimaryPart!")
        return
    end

    -- Backwards Movement

    local backwards = config.BackwardsMovement == true

    if backwards then
        local inverseNodes = {}

        for i = #nodes, 1, -1 do
            inverseNodes[#inverseNodes + 1] = nodes[i]
        end

        nodes = inverseNodes
    end

    local heightOffset = 3.5 + (config.HeightOffset or 0)

    -- Spawn At Latest Room's First Node
    -- Uses LatestRoom.Value instead of nodes[1].
    -- This prevents the entity from accidentally spawning at room 1.

    local gameData = ReSt:FindFirstChild("GameData")
    local latestRoom = gameData and gameData:FindFirstChild("LatestRoom")

    local spawnRoom = latestRoom
        and currentRooms:FindFirstChild(tostring(latestRoom.Value))

    if not spawnRoom then
        spawnRoom = currentRooms:FindFirstChild("0")
    end

    local spawnNodes = spawnRoom and collectRoomNodes(spawnRoom)

    if not spawnNodes or #spawnNodes == 0 then
        warn("Spawner: Could not find starting room nodes!")
        safeDestroy(entityModel)
        return
    end

    local spawnNode = backwards and spawnNodes[#spawnNodes] or spawnNodes[1]

    entityModel:SetPrimaryPartCFrame(
        spawnNode.CFrame
        + Vector3.new(0, heightOffset, 0)
    )

    entityModel.Parent = workspace

    EntityConnections[entityModel] = {}

    local connections = EntityConnections[entityModel]

    -- Debug

    task.spawn(entityTable.Debug.OnEntitySpawned)

    -- Death Screen Sound Protection

    local playerGui = Plr:FindFirstChildOfClass("PlayerGui")
    local mainUI = playerGui and playerGui:FindFirstChild("MainUI")
    local death = mainUI and mainUI:FindFirstChild("Death")
    local helpfulDialogue = death and death:FindFirstChild("HelpfulDialogue")
    local deathPanel = mainUI and mainUI:FindFirstChild("DeathPanelDead")

    local onDeathScreen = false

    if helpfulDialogue and helpfulDialogue:IsA("GuiObject")
        and deathPanel and deathPanel:IsA("GuiObject") then

        onDeathScreen = helpfulDialogue.Visible and not deathPanel.Visible
    end

    if CG:FindFirstChild("JumpscareGui") or onDeathScreen then
        for _, sound in ipairs(entityModel:GetDescendants()) do
            if sound:IsA("Sound") then
                sound:Stop()
            end
        end
    end

    -- Flicker Lights

    if config.FlickerLights and config.FlickerLights[1] then
        local gameData = ReSt:FindFirstChild("GameData")
        local latestRoom = gameData and gameData:FindFirstChild("LatestRoom")

        local flickerRoom = latestRoom
            and currentRooms:FindFirstChild(tostring(latestRoom.Value))

        if flickerRoom then
            runModuleEvent(
                {"flicker", "flickerLights"},
                flickerRoom,
                config.FlickerLights[2]
            )
        end
    end

    -- Delay

    task.wait(config.DelayTime or 0)

    if not entityModel.Parent then
        cleanupEntity(entityModel, entityTable)
        return
    end

    -- Movement Detection

    local enteredRooms = {}

    connections.Movement = RS.Stepped:Connect(function()
        if not entityModel.Parent
            or entityModel:GetAttribute("NoAI") then
            return
        end

        local playerRoot = getPlayerRoot()

        if not playerRoot or not entityModel.PrimaryPart then
            return
        end

        local entityPosition = entityModel.PrimaryPart.Position
        local playerPosition = playerRoot.Position

        -- Floor Detection

        local floorRay = workspace:FindPartOnRayWithIgnoreList(
            Ray.new(entityPosition, Vector3.new(0, -10, 0)),
            {entityModel, Char}
        )

        if floorRay then
            for _, room in ipairs(currentRooms:GetChildren()) do
                if floorRay:IsDescendantOf(room)
                    and not table.find(enteredRooms, room) then

                    if floorRay.Name == "Floor"
                        or floorRay.Name:find("Carpet") then

                        enteredRooms[#enteredRooms + 1] = room

                        task.spawn(
                            entityTable.Debug.OnEntityEnteredRoom,
                            room
                        )

                        if config.BreakLights then
                            runModuleEvent(
                                {"shatter", "breakLights"},
                                room
                            )
                        end
                    end

                    break
                end
            end
        end

        -- Player Visibility

        local hit = workspace:FindPartOnRayWithIgnoreList(
            Ray.new(
                entityPosition,
                playerPosition - entityPosition
            ),
            {entityModel, Char}
        )

        local playerInSight = hit == nil

        if playerInSight then
            local camera = workspace.CurrentCamera or Camera

            if camera then
                local _, onScreen = camera:WorldToViewportPoint(
                    entityPosition
                )

                if onScreen then
                    task.spawn(entityTable.Debug.OnLookAtEntity)
                end
            end

            -- Kill Player

            local humanoid = Char:FindFirstChildOfClass("Humanoid")

            local distance = (
                playerRoot.Position - entityModel.PrimaryPart.Position
            ).Magnitude

            if config.CanKill
                and not deathInProgress
                and humanoid
                and humanoid.Health > 0
                and not Char:GetAttribute("IsDead")
                and not Char:GetAttribute("Hiding")
                and distance <= (config.KillRange or 0) then

                deathInProgress = true

                task.spawn(function()
                    local floorReplicated = ReSt:FindFirstChild("FloorReplicated")
                    local seekMusic = floorReplicated
                        and floorReplicated:FindFirstChild("SeekMusic")

                    -- Existing entity exceptions

                    if workspace:FindFirstChild("SeekMovingNewClone")
                        or (
                            seekMusic
                            and seekMusic:IsA("Sound")
                            and seekMusic.Playing
                        )
                        or workspace:FindFirstChild("Blink")
                        or workspace:FindFirstChild("Atumalaca") then

                        deathInProgress = false
                        return
                    end

                    if not Char.Parent
                        or humanoid.Health <= 0
                        or humanoid.Parent ~= Char then

                        deathInProgress = false
                        return
                    end

                    Char:SetAttribute("IsDead", true)

                    -- Stop Entity Sounds

                    for _, sound in ipairs(entityModel:GetDescendants()) do
                        if sound:IsA("Sound") then
                            sound:Stop()
                        end
                    end

                    -- Jumpscare

                    if config.Jumpscare
                        and config.Jumpscare[1] then

                        Spawner.runJumpscare(config.Jumpscare[2])
                    end

                    -- Death Callback

                    task.spawn(entityTable.Debug.OnDeath)

                    -- Kill

                    if humanoid.Parent then
                        humanoid.Health = 0
                    end

                    -- Death Cause

                    local gameStats = ReSt:FindFirstChild("GameStats")
                    local playerStats = gameStats
                        and gameStats:FindFirstChild("Player_" .. Plr.Name)

                    local total = playerStats and playerStats:FindFirstChild("Total")
                    local deathCause = total and total:FindFirstChild("DeathCause")

                    if deathCause then
                        deathCause.Value = entityModel.Name
                    end

                    -- Custom Death Dialog

                    if config.CustomDialog
                        and #config.CustomDialog > 0 then

                        local entityInfo = ReSt:FindFirstChild("EntityInfo")
                        local deathHint = entityInfo
                            and entityInfo:FindFirstChild("DeathHint")

                        if deathHint and firesignal then
                            pcall(function()
                                firesignal(
                                    deathHint.OnClientEvent,
                                    config.CustomDialog,
                                    "Blue"
                                )
                            end)
                        end
                    end

                    -- Resume Entity Sounds After Death Screen

                    task.spawn(function()
                        local pg = Plr:WaitForChild("PlayerGui")
                        local ui = pg:WaitForChild("MainUI")
                        local panel = ui:WaitForChild("DeathPanelDead")

                        repeat
                            task.wait()
                        until panel.Visible or not entityModel.Parent

                        if not entityModel.Parent then
                            return
                        end

                        for _, sound in ipairs(entityModel:GetDescendants()) do
                            if sound:IsA("Sound") then
                                local oldVolume = sound.Volume

                                sound.Volume = 0
                                sound:Play()

                                TS:Create(
                                    sound,
                                    TweenInfo.new(2),
                                    {Volume = oldVolume}
                                ):Play()
                            end
                        end
                    end)
                end)
            end
        end

        -- Camera Shake

        local shakeConfig = config.CamShake

        if shakeConfig and shakeConfig[1] then
            local mainGame = ModuleScripts.MainGame
            local shaker = mainGame and mainGame.camShaker

            if shaker then
                local distance = (
                    playerRoot.Position - entityModel.PrimaryPart.Position
                ).Magnitude

                if distance <= shakeConfig[3] then
                    local shakeValues = table.clone(shakeConfig[2])

                    shakeValues[1] =
                        shakeConfig[2][1] / shakeConfig[3]
                        * (shakeConfig[3] - distance)

                    pcall(function()
                        shaker:ShakeOnce(table.unpack(shakeValues))
                    end)
                end
            end
        end
    end)

    task.spawn(entityTable.Debug.OnEntityStartMoving)

    -- Route Movement (Vynixu-style node traversal)

    local cyclesConfig = config.Cycles or {
        Min = 1,
        Max = 1,
        WaitTime = 0,
    }

    local minCycles = math.max(1, tonumber(cyclesConfig.Min) or 1)
    local maxCycles = math.max(minCycles, tonumber(cyclesConfig.Max) or minCycles)

    local totalCycles = math.random(minCycles, maxCycles)

    for cycle = 1, totalCycles do
        if not entityModel.Parent
            or entityModel:GetAttribute("NoAI") then
            break
        end

        -- Refresh route to include newly loaded rooms

        local updatedNodes = collectRoute(currentRooms)

        if #updatedNodes > 0 then
            nodes = updatedNodes

            if backwards then
                local inverseNodes = {}

                for i = #nodes, 1, -1 do
                    inverseNodes[#inverseNodes + 1] = nodes[i]
                end

                nodes = inverseNodes
            end
        end

        -- Vynixu's Forward Movement

        for i = 1, #nodes do
            if not entityModel.Parent
                or entityModel:GetAttribute("NoAI") then
                break
            end

            local node = nodes[i]

            if node and node.Parent then
                if config.BreakLights then
                    runModuleEvent(
                        {"breakLights", "shatter"},
                        node.Parent.Parent
                    )
                end

                dragEntity(
                    entityModel,
                    node.Position + Vector3.new(0, heightOffset, 0),
                    config.Speed
                )
            end
        end

        if not entityModel.Parent
            or entityModel:GetAttribute("NoAI") then
            break
        end

        -- Vynixu's Rebound Movement

        if maxCycles > 1 then
            for i = #nodes, 1, -1 do
                if not entityModel.Parent
                    or entityModel:GetAttribute("NoAI") then
                    break
                end

                local node = nodes[i]

                if node and node.Parent then
                    dragEntity(
                        entityModel,
                        node.Position + Vector3.new(0, heightOffset, 0),
                        config.Speed
                    )
                end
            end
        end

        task.spawn(entityTable.Debug.OnEntityFinishedRebound)

        if cycle < totalCycles then
            task.wait(tonumber(cyclesConfig.WaitTime) or 0)
        end
    end

    -- Cleanup

    cleanupEntity(entityModel, entityTable)
end

-- Jumpscare

Spawner.runJumpscare = function(config)
    if type(config) ~= "table" then
        return
    end

    local image1 = LoadCustomAsset(config.Image1)
    local image2 = LoadCustomAsset(config.Image2)

    local sound1, sound2

    -- Sounds

    if config.Tease and config.Tease[1] and config.Sound1 then
        sound1 = loadSound(config.Sound1)

        if sound1 then
            sound1:Play()
        end
    end

    if config.Sound2 then
        sound2 = loadSound(config.Sound2)
    end

    -- UI

    local JumpscareGui = Instance.new("ScreenGui")
    local Background = Instance.new("Frame")
    local Face = Instance.new("ImageLabel")

    JumpscareGui.Name = "JumpscareGui"
    JumpscareGui.IgnoreGuiInset = true
    JumpscareGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    JumpscareGui.DisplayOrder = 999999

    Background.Name = "Background"
    Background.BackgroundColor3 = Color3.new(0, 0, 0)
    Background.BorderSizePixel = 0
    Background.Size = UDim2.new(1, 0, 1, 0)
    Background.ZIndex = 999

    Face.Name = "Face"
    Face.AnchorPoint = Vector2.new(0.5, 0.5)
    Face.BackgroundTransparency = 1
    Face.Position = UDim2.new(0.5, 0, 0.5, 0)
    Face.ResampleMode = Enum.ResamplerMode.Pixelated
    Face.Size = UDim2.new(0, 150, 0, 150)
    Face.Image = image1
    Face.ZIndex = 1000

    Face.Parent = Background
    Background.Parent = JumpscareGui
    JumpscareGui.Parent = CG

    -- Tease

    local tease = config.Tease or {false, Min = 0, Max = 0}

    if tease[1] then
        local minTease = math.max(1, tonumber(tease.Min) or 1)
        local maxTease = math.max(minTease, tonumber(tease.Max) or minTease)

        local teaseAmount = math.random(minTease, maxTease)

        local minSize = 150
        local maxSize = 300

        for _ = 1, teaseAmount do
            if not JumpscareGui.Parent then
                break
            end

            task.wait(math.random(100, 200) / 100)

            local growFactor = (maxSize - minSize) / teaseAmount

            Face.Size = UDim2.new(
                0,
                Face.AbsoluteSize.X + growFactor,
                0,
                Face.AbsoluteSize.Y + growFactor
            )
        end

        task.wait(math.random(100, 200) / 100)
    end

    -- Flashing

    local flashing = config.Flashing or {false, Color3.new(1, 1, 1)}

    if flashing[1] then
        task.spawn(function()
            while JumpscareGui.Parent do
                Background.BackgroundColor3 = flashing[2]
                task.wait(math.random(25, 100) / 1000)

                if not JumpscareGui.Parent then
                    break
                end

                Background.BackgroundColor3 = Color3.new(0, 0, 0)
                task.wait(math.random(25, 100) / 1000)
            end
        end)
    end

    -- Shake

    if config.Shake then
        task.spawn(function()
            local origin = Face.Position

            while JumpscareGui.Parent do
                Face.Position = origin + UDim2.new(
                    0,
                    math.random(-10, 10),
                    0,
                    math.random(-10, 10)
                )

                Face.Rotation = math.random(-5, 5)

                task.wait()
            end
        end)
    end

    -- Main Jumpscare

    Face.Image = image2

    local screenHeight = JumpscareGui.AbsoluteSize.Y

    if screenHeight <= 0 then
        screenHeight = 720
    end

    Face.Size = UDim2.new(0, 300, 0, 300)

    if sound2 then
        sound2:Play()
    end

    local tween = TS:Create(
        Face,
        TweenInfo.new(0.75),
        {
            Size = UDim2.new(
                0,
                screenHeight * 3,
                0,
                screenHeight * 3
            ),
            ImageTransparency = 0.5,
        }
    )

    tween:Play()
    task.wait(0.75)

    -- Cleanup

    safeDestroy(JumpscareGui)
    safeDestroy(sound1)
    safeDestroy(sound2)
end

-- Setup

Plr.CharacterAdded:Connect(onCharacterAdded)

-- Prevent PathfindNodes from disappearing permanently

local executorEnv = getgenv and getgenv() or _G

if not executorEnv.SpawnerSetup then
    executorEnv.SpawnerSetup = true

    workspace.DescendantRemoving:Connect(function(des)
        if des.Name == "PathfindNodes" then
            local parent = des.Parent

            if parent then
                local clone = des:Clone()

                task.defer(function()
                    if parent.Parent and not parent:FindFirstChild("PathfindNodes") then
                        clone.Parent = parent
                    else
                        safeDestroy(clone)
                    end
                end)
            end
        end
    end)
end

return Spawner

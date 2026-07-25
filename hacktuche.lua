local Config = {
    Radius = 180,
    DecayRate = 0.15,
    Keybind = Enum.UserInputType.MouseButton2,
    MaxPlayersESP = 10,
    FirstRoundDuration = 15, -- Thời gian quét hiệp đầu tiên (10 giây chọn map + 10 giây hồi sinh)
    NormalRoundDuration = 6,  -- Thời gian quét các hiệp sau khi hồi sinh (6 giây)
    TeamDistanceThreshold = 45 
}

local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

local Camera = Workspace.CurrentCamera
local LocalPlayer = Players.LocalPlayer
local MousePosition = Vector2.zero
local IsRightMouseDown = false
local FakeCameraCFrame = Camera.CFrame
local ActiveEspLines = {}

local DynamicTeammates = {}
local StartTime = os.clock()
local CurrentScanDuration = Config.FirstRoundDuration -- Khởi đầu bằng thời gian quét dài cho hiệp một

local function ScanForTeammates()
    if not LocalPlayer.Character then return end
    local myRoot = LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
    if not myRoot then return end

    -- Sử dụng thời gian quét động (20 giây cho hiệp đầu, 6 giây cho hiệp sau)
    if os.clock() - StartTime <= CurrentScanDuration then
        for _, player in ipairs(Players:GetPlayers()) do
            if player == LocalPlayer or DynamicTeammates[player] then continue end
            
            local char = player.Character
            local root = char and char:FindFirstChild("HumanoidRootPart")
            if root then
                local dist = (root.Position - myRoot.Position).Magnitude
                if dist <= Config.TeamDistanceThreshold then
                    DynamicTeammates[player] = true
                end
            end
        end
    end
end

local function FindValidTargetPart(character)
    if not character then return nil end
    local standardHead = character:FindFirstChild("Head") or character:FindFirstChild("FakeHead")
    if standardHead and standardHead:IsA("BasePart") then
        return standardHead
    end
    for _, part in ipairs(character:GetDescendants()) do
        if part:IsA("BasePart") and (part.Name:lower():find("head") or part.Name:lower():find("torso") or part.Name == "HumanoidRootPart") then
            return part
        end
    end
    return nil
end

local function IsTargetVisible(targetPosition, targetCharacter)
    local origin = Camera.CFrame.Position
    local direction = targetPosition - origin
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = {Camera, LocalPlayer.Character, targetCharacter}
    local result = Workspace:Raycast(origin, direction, params)
    return result == nil
end

local FOVCircle = Drawing.new("Circle")
FOVCircle.Thickness = 1.5
FOVCircle.NumSides = 60
FOVCircle.Color = Color3.fromRGB(0, 255, 150)
FOVCircle.Filled = false
FOVCircle.Visible = true

local function ClearPlayerESP(player)
    if ActiveEspLines[player] then
        for _, obj in pairs(ActiveEspLines[player]) do
            obj:Remove()
        end
        ActiveEspLines[player] = nil
    end
end

local function ApplyAdaptiveESP(player, character, targetPart)
    if player == LocalPlayer then return end
    if not ActiveEspLines[player] then
        local lines = {
            Top = Drawing.new("Line"),
            Bottom = Drawing.new("Line"),
            Left = Drawing.new("Line"),
            Right = Drawing.new("Line")
        }
        for _, line in pairs(lines) do
            line.Thickness = 1.5
            line.Transparency = 1
            line.Visible = false
        end
        ActiveEspLines[player] = lines
    end

    local lines = ActiveEspLines[player]
    local camPos = Camera.CFrame.Position
    local isVisible = IsTargetVisible(targetPart.Position, character)
    local espColor = isVisible and Color3.fromRGB(0, 255, 100) or Color3.fromRGB(255, 50, 50)

    local screenPos, onScreen = Camera:WorldToViewportPoint(targetPart.Position)
    if onScreen then
        local distance = (targetPart.Position - camPos).Magnitude
        local boxSize = math.clamp((1000 / distance) * 2, 10, 150)
        
        lines.Top.From = Vector2.new(screenPos.X - boxSize/2, screenPos.Y - boxSize/2)
        lines.Top.To = Vector2.new(screenPos.X + boxSize/2, screenPos.Y - boxSize/2)
        lines.Bottom.From = Vector2.new(screenPos.X - boxSize/2, screenPos.Y + boxSize/2)
        lines.Bottom.To = Vector2.new(screenPos.X + boxSize/2, screenPos.Y + boxSize/2)
        lines.Left.From = Vector2.new(screenPos.X - boxSize/2, screenPos.Y - boxSize/2)
        lines.Left.To = Vector2.new(screenPos.X - boxSize/2, screenPos.Y + boxSize/2)
        lines.Right.From = Vector2.new(screenPos.X + boxSize/2, screenPos.Y - boxSize/2)
        lines.Right.To = Vector2.new(screenPos.X + boxSize/2, screenPos.Y + boxSize/2)

        for _, line in pairs(lines) do
            line.Color = espColor
            line.Visible = true
        end
    else
        for _, line in pairs(lines) do line.Visible = false end
    end
end

local function ProcessESP()
    local validPlayers = {}
    local myPos = Camera.CFrame.Position

    ScanForTeammates()

    for _, player in ipairs(Players:GetPlayers()) do
        if player == LocalPlayer then continue end
        
        if DynamicTeammates[player] then 
            ClearPlayerESP(player)
            continue 
        end

        local char = player.Character
        local targetPart = FindValidTargetPart(char)
        local humanoid = char and char:FindFirstChildOfClass("Humanoid")
        
        if char and targetPart and humanoid and humanoid.Health > 0 then
            local distance = (targetPart.Position - myPos).Magnitude
            if distance < 2000 then 
                table.insert(validPlayers, {Player = player, Char = char, Part = targetPart, Dist = distance})
            else
                ClearPlayerESP(player)
            end
        else
            ClearPlayerESP(player)
        end
    end

    table.sort(validPlayers, function(a, b) return a.Dist < b.Dist end)

    for i, data in ipairs(validPlayers) do
        if i <= Config.MaxPlayersESP then
            ApplyAdaptiveESP(data.Player, data.Char, data.Part)
        else
            ClearPlayerESP(data.Player)
        end
    end
end

-- Tự động kích hoạt khi bạn chết và hồi sinh sang hiệp mới
LocalPlayer.CharacterAdded:Connect(function()
    DynamicTeammates = {}
    StartTime = os.clock()
    CurrentScanDuration = Config.NormalRoundDuration -- Chuyển về 6 giây cho các hiệp sau
end)

Players.PlayerRemoving:Connect(ClearPlayerESP)

local function GetClosestPlayerToCursor()
    local closestPart = nil
    local shortestDistance = math.huge

    for _, player in ipairs(Players:GetPlayers()) do
        if player == LocalPlayer or DynamicTeammates[player] then continue end

        local char = player.Character
        local targetPart = FindValidTargetPart(char)
        local humanoid = char and char:FindFirstChildOfClass("Humanoid")

        if char and targetPart and humanoid and humanoid.Health > 0 then
            local screenPos, onScreen = Camera:WorldToViewportPoint(targetPart.Position)
            if onScreen then
                local screenPos2D = Vector2.new(screenPos.X, screenPos.Y)
                local mouseDistance = (screenPos2D - MousePosition).Magnitude

                if mouseDistance <= Config.Radius and mouseDistance < shortestDistance then
                    if IsTargetVisible(targetPart.Position, char) then
                        shortestDistance = mouseDistance
                        closestPart = targetPart
                    end
                end
            end
        end
    end
    return closestPart
end

RunService.RenderStepped:Connect(function()
    MousePosition = UIS:GetMouseLocation()
    FOVCircle.Position = MousePosition
    FOVCircle.Radius = Config.Radius
    
    ProcessESP()
    
    if IsRightMouseDown then
        local targetPart = GetClosestPlayerToCursor()
        if targetPart then
            local targetPos = targetPart.Position
            local targetRotation = CFrame.lookAt(Camera.CFrame.Position, targetPos)
            FakeCameraCFrame = FakeCameraCFrame:Lerp(targetRotation, 1 - Config.DecayRate)
            Camera.CFrame = FakeCameraCFrame
            return
        end
    end
    FakeCameraCFrame = Camera.CFrame
end)

UIS.InputBegan:Connect(function(input, processed)
    if processed then return end
    if input.UserInputType == Config.Keybind then
        IsRightMouseDown = true
    end
end)

UIS.InputEnded:Connect(function(input)
    if input.UserInputType == Config.Keybind then
        IsRightMouseDown = false
    end
end)

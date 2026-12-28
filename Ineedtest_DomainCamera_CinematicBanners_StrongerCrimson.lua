-- StarterPlayerScripts > LocalScript
-- Undefined Enhancement | Made by J.DOYUN

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")

local LocalPlayer = Players.LocalPlayer
local playerGui = LocalPlayer:WaitForChild("PlayerGui")
local visualsFolder = workspace:WaitForChild("Zombie_ClientVisuals")

local actionsFolder = ReplicatedStorage
	:WaitForChild("Events")
	:WaitForChild("Actions")

local zombieClientEvent = ReplicatedStorage
	:WaitForChild("Zombie_Remotes")
	:WaitForChild("Zombie_ClientEvent")

local fireRemote = actionsFolder:WaitForChild("Fire")
local fire2Remote = actionsFolder:WaitForChild("Fire_2")

-- GunData 모듈 로드 (기존 로직 유지)
local gunData: { [any]: any }? = nil
pcall(function()
	local sharedFolder = ReplicatedStorage:WaitForChild("Shared", 3)
	local modules = sharedFolder and sharedFolder:FindFirstChild("Modules")
	local mod = modules and modules:FindFirstChild("GunData")
	if mod and mod:IsA("ModuleScript") then
		gunData = require(mod)
	end
end)

----------------------------------------------------------------
-- 상태 변수
----------------------------------------------------------------
local SCRIPT_NAME = "Undefined Enhancement"
local state = {
	ragebot = false,
	ragebotDelay = 0.005,
	ragebotMaxTargets = 1,
	speed = false,
	speedVal = 32,
	fly = false,
	flyVal = 50,
	spin = false,
	spinVal = 30,
	noclip = false,
}

local shotCounter = 0
local currentPage = "Combat"
local isTransitioning = false
local isLoadingFinished = false
local isUiVisible = true
local isVisibilityAnimating = false
local isDomainExpanding = false
local domainToken = 0
local multiShotAlertToken = 0
local lastMultiShotAlertTime = 0

-- 매 프레임 생사 검증용 타겟 캐시
local aliveTargetCache: { [Instance]: boolean } = {}

----------------------------------------------------------------
-- 디자인 토큰
----------------------------------------------------------------
local COLORS = {
	Bg = Color3.fromRGB(13, 14, 20),
	Panel = Color3.fromRGB(20, 22, 31),
	Card = Color3.fromRGB(25, 28, 40),
	Stroke = Color3.fromRGB(52, 58, 82),
	Accent = Color3.fromRGB(88, 166, 255),
	Accent2 = Color3.fromRGB(155, 110, 255),
	Cyan = Color3.fromRGB(72, 236, 255),
	On = Color3.fromRGB(64, 214, 150),
	Off = Color3.fromRGB(58, 62, 80),
	Domain = Color3.fromRGB(168, 24, 34),
	Text = Color3.fromRGB(240, 244, 255),
	SubText = Color3.fromRGB(148, 156, 184),
}

local function addCorner(inst: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = inst
	return c
end

local function addStroke(inst: Instance, color: Color3, thickness: number, transparency: number?)
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thickness
	s.Transparency = transparency or 0
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = inst
	return s
end

local function createDiamond(parent: Instance, sizePx: number, color: Color3, zIndex: number?, transparency: number?)
	local d = Instance.new("Frame")
	d.Size = UDim2.fromOffset(sizePx, sizePx)
	d.AnchorPoint = Vector2.new(0.5, 0.5)
	d.Rotation = 45
	d.BackgroundColor3 = color
	d.BackgroundTransparency = transparency or 0
	d.BorderSizePixel = 0
	d.ZIndex = zIndex or 1
	d.Parent = parent
	addCorner(d, math.max(2, math.floor(sizePx * 0.16)))
	return d
end

local function tween(inst: Instance, time: number, props: { [string]: any }, style: Enum.EasingStyle?, dir: Enum.EasingDirection?)
	local t = TweenService:Create(
		inst,
		TweenInfo.new(time, style or Enum.EasingStyle.Quint, dir or Enum.EasingDirection.Out),
		props
	)
	t:Play()
	return t
end

local function bindTap(btn: GuiButton, callback: () -> ())
	local lastTrigger = 0
	local function fire()
		local now = os.clock()
		if now - lastTrigger < 0.15 then
			return
		end
		lastTrigger = now
		callback()
	end
	btn.MouseButton1Click:Connect(fire)
	btn.TouchTap:Connect(fire)
end

----------------------------------------------------------------
-- ScreenGui 생성 (중복 실행 시 기존 UI 제거)
----------------------------------------------------------------
local oldGui = playerGui:FindFirstChild("UndefinedEnhancementGui")
if oldGui then
	oldGui:Destroy()
end

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "UndefinedEnhancementGui"
screenGui.ResetOnSpawn = false
screenGui.IgnoreGuiInset = true
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screenGui.Parent = playerGui

----------------------------------------------------------------
-- 복마어주자 다중발사 경고 토스트 UI (2초 유지 후 자연스럽게 소멸)
----------------------------------------------------------------
local alertFrame = Instance.new("Frame")
alertFrame.Name = "DomainMultiShotAlert"
alertFrame.Size = UDim2.fromOffset(430, 74)
alertFrame.AnchorPoint = Vector2.new(0.5, 0)
alertFrame.Position = UDim2.new(0.5, 0, 0, 62)
alertFrame.BackgroundColor3 = Color3.fromRGB(36, 14, 18)
alertFrame.BackgroundTransparency = 1
alertFrame.BorderSizePixel = 0
alertFrame.ZIndex = 240
alertFrame.Visible = false
alertFrame.Parent = screenGui
addCorner(alertFrame, 12)
local alertStroke = addStroke(alertFrame, Color3.fromRGB(255, 85, 100), 1.6, 1)

local alertSizeConstraint = Instance.new("UISizeConstraint")
alertSizeConstraint.MaxSize = Vector2.new(540, 96)
alertSizeConstraint.MinSize = Vector2.new(260, 56)
alertSizeConstraint.Parent = alertFrame

local alertLabel = Instance.new("TextLabel")
alertLabel.Size = UDim2.new(1, -24, 1, -12)
alertLabel.Position = UDim2.fromOffset(12, 6)
alertLabel.BackgroundTransparency = 1
alertLabel.Text = "샷건 같은 다중발사 총 쓰지마세요.\nDo not use multi-bullets gun like shotgun."
alertLabel.Font = Enum.Font.GothamBold
alertLabel.TextSize = 14
alertLabel.TextColor3 = Color3.fromRGB(255, 238, 240)
alertLabel.TextTransparency = 1
alertLabel.TextWrapped = true
alertLabel.TextYAlignment = Enum.TextYAlignment.Center
alertLabel.ZIndex = 241
alertLabel.Parent = alertFrame

local function showMultiShotDomainAlert()
	local now = os.clock()
	if now - lastMultiShotAlertTime < 2.2 then
		return
	end
	lastMultiShotAlertTime = now

	multiShotAlertToken += 1
	local token = multiShotAlertToken

	alertFrame.Visible = true
	alertFrame.Position = UDim2.new(0.5, 0, 0, 52)
	alertFrame.BackgroundTransparency = 1
	alertStroke.Transparency = 1
	alertLabel.TextTransparency = 1

	tween(alertFrame, 0.22, {
		Position = UDim2.new(0.5, 0, 0, 68),
		BackgroundTransparency = 0.08,
	}, Enum.EasingStyle.Quint)
	tween(alertStroke, 0.22, { Transparency = 0.15 }, Enum.EasingStyle.Quint)
	tween(alertLabel, 0.22, { TextTransparency = 0 }, Enum.EasingStyle.Quint)

	task.delay(2.0, function()
		if multiShotAlertToken ~= token then
			return
		end
		local outTween = tween(alertFrame, 0.35, {
			Position = UDim2.new(0.5, 0, 0, 56),
			BackgroundTransparency = 1,
		}, Enum.EasingStyle.Quad)
		tween(alertStroke, 0.35, { Transparency = 1 }, Enum.EasingStyle.Quad)
		tween(alertLabel, 0.35, { TextTransparency = 1 }, Enum.EasingStyle.Quad)
		outTween.Completed:Wait()
		if multiShotAlertToken == token then
			alertFrame.Visible = false
		end
	end)
end

----------------------------------------------------------------
-- 기존 Ragebot 핵심 로직 (확장 호환 + 실시간 생사 판별)
----------------------------------------------------------------
local function normalizeShotCount(raw: any): number?
	if typeof(raw) == "number" and raw == raw and raw ~= math.huge and raw ~= -math.huge then
		return math.max(1, math.floor(raw))
	end
	return nil
end

local function inspectEquippedWeapon(): (string?, number, boolean)
	local char = LocalPlayer.Character
	if not char then
		return nil, 1, false
	end

	for _, child in ipairs(char:GetChildren()) do
		if child:IsA("Tool") then
			local weaponType = child.Name
			local info = gunData and gunData[weaponType]
			if gunData ~= nil and info == nil then
				continue
			end

			local shotCount = 1
			if typeof(info) == "table" then
				shotCount = normalizeShotCount(info.ShotCount)
					or normalizeShotCount(info.PelletCount)
					or normalizeShotCount(info.BulletsPerShot)
					or 1
			end

			for _, attrName in ipairs({ "ShotCount", "PelletCount", "BulletsPerShot" }) do
				local attrCount = normalizeShotCount(child:GetAttribute(attrName))
				if attrCount then
					shotCount = attrCount
					break
				end
			end

			local infoFolder = child:FindFirstChild("Info")
			if infoFolder then
				for _, valName in ipairs({ "ShotCount", "PelletCount", "BulletsPerShot" }) do
					local valObj = infoFolder:FindFirstChild(valName)
					if valObj and (valObj:IsA("NumberValue") or valObj:IsA("IntValue")) then
						local vCount = normalizeShotCount(valObj.Value)
						if vCount then
							shotCount = vCount
							break
						end
					end
				end
			end

			local isMultiShot = shotCount > 1
			if typeof(info) == "table" and info.Shotgun == true and shotCount == 1 then
				isMultiShot = true
			end

			return weaponType, shotCount, isMultiShot
		end
	end

	return nil, 1, false
end

local function getAnchorPosition(): Vector3?
	local char = LocalPlayer.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if hrp and hrp:IsA("BasePart") then
		return hrp.Position
	end
	local cam = workspace.CurrentCamera
	return cam and cam.CFrame.Position or nil
end

local function isZombieAlive(obj: Instance?): boolean
	if not obj or not obj.Parent then
		return false
	end
	if obj ~= visualsFolder and not obj:IsDescendantOf(visualsFolder) then
		return false
	end

	for _, attrName in ipairs({ "Dead", "IsDead", "Died" }) do
		if obj:GetAttribute(attrName) == true then
			return false
		end
	end
	if obj:GetAttribute("Alive") == false then
		return false
	end
	for _, hpAttr in ipairs({ "Health", "HP", "CurrentHealth" }) do
		local hp = obj:GetAttribute(hpAttr)
		if typeof(hp) == "number" and hp <= 0 then
			return false
		end
	end

	for _, hpName in ipairs({ "Health", "HP", "CurrentHealth" }) do
		local hpObj = obj:FindFirstChild(hpName)
		if hpObj and (hpObj:IsA("NumberValue") or hpObj:IsA("IntValue")) and hpObj.Value <= 0 then
			return false
		end
	end

	if obj:IsA("Model") then
		local hum = obj:FindFirstChildOfClass("Humanoid")
		if hum then
			if hum.Health <= 0 then
				return false
			end
			local okState, humState = pcall(function()
				return hum:GetState()
			end)
			if okState and humState == Enum.HumanoidStateType.Dead then
				return false
			end
		end

		local head = obj:FindFirstChild("Head", true)
		if head and head:IsA("BasePart") then
			return head.Parent ~= nil
		end

		local root = obj:FindFirstChild("HumanoidRootPart") or obj.PrimaryPart
		if root and root:IsA("BasePart") then
			return root.Parent ~= nil
		end

		local okPivot = pcall(function()
			obj:GetPivot()
		end)
		return okPivot
	elseif obj:IsA("BasePart") then
		return true
	end

	return false
end

local function getZombiePosition(obj: Instance): Vector3?
	if not isZombieAlive(obj) then
		return nil
	end
	if obj:IsA("Model") then
		local head = obj:FindFirstChild("Head", true)
		if head and head:IsA("BasePart") then
			return head.Position
		end
		local ok, pivot = pcall(function()
			return obj:GetPivot()
		end)
		if ok then
			return pivot.Position
		end
	elseif obj:IsA("BasePart") then
		return obj.Position
	end
	return nil
end

local function syncAliveTargetCache(): { Instance }
	local aliveList = {}
	for obj in pairs(aliveTargetCache) do
		if not isZombieAlive(obj) then
			aliveTargetCache[obj] = nil
		end
	end

	for _, child in ipairs(visualsFolder:GetChildren()) do
		if isZombieAlive(child) then
			aliveTargetCache[child] = true
			table.insert(aliveList, child)
		else
			aliveTargetCache[child] = nil
		end
	end

	return aliveList
end

visualsFolder.ChildRemoved:Connect(function(child)
	aliveTargetCache[child] = nil
end)

visualsFolder.DescendantRemoving:Connect(function(desc)
	if aliveTargetCache[desc] ~= nil then
		aliveTargetCache[desc] = nil
	end
	local parentModel = desc:FindFirstAncestorOfClass("Model")
	if parentModel and parentModel.Parent == visualsFolder and not isZombieAlive(parentModel) then
		aliveTargetCache[parentModel] = nil
	end
end)

local function extractZombieId(obj: Instance): number
	for _, attrName in ipairs({ "ZombieId", "ClientZombieId", "Id" }) do
		local attr = obj:GetAttribute(attrName)
		if typeof(attr) == "number" then
			return math.max(0, math.floor(attr))
		end
	end
	local num = string.match(obj.Name, "_(%d+)$") or string.match(obj.Name, "(%d+)$")
	return tonumber(num) or 0
end

local function collectNearestZombies(origin: Vector3, maxCount: number?): { { obj: Instance, pos: Vector3, id: number, distSq: number } }
	local candidates = {}
	local aliveChildren = syncAliveTargetCache()

	for _, child in ipairs(aliveChildren) do
		local pos = getZombiePosition(child)
		if pos then
			local delta = pos - origin
			local distSq = delta.X * delta.X + delta.Y * delta.Y + delta.Z * delta.Z
			table.insert(candidates, {
				obj = child,
				pos = pos,
				id = extractZombieId(child),
				distSq = distSq,
			})
		else
			aliveTargetCache[child] = nil
		end
	end

	if maxCount == nil or maxCount == math.huge then
		return candidates
	end

	table.sort(candidates, function(a, b)
		return a.distSq < b.distSq
	end)

	local limit = math.max(1, math.floor(maxCount))
	local result = {}
	for i = 1, math.min(limit, #candidates) do
		table.insert(result, candidates[i])
	end
	return result
end

local function buildClientShotBuffer(
	weaponId: string,
	origin: Vector3,
	targetPos: Vector3,
	zombieId: number,
	shotId: number
): buffer
	local idLen = math.clamp(#weaponId, 0, 255)
	local totalSize = 54 + idLen + 12
	local b = buffer.create(totalSize)

	local delta = targetPos - origin
	local dist = delta.Magnitude
	local dir = if dist > 1e-4 then delta / dist else Vector3.new(0, 0, -1)

	buffer.writeu8(b, 0, 7)
	buffer.writeu8(b, 1, 7)

	buffer.writef32(b, 2, origin.X)
	buffer.writef32(b, 6, origin.Y)
	buffer.writef32(b, 10, origin.Z)

	buffer.writef32(b, 14, dir.X)
	buffer.writef32(b, 18, dir.Y)
	buffer.writef32(b, 22, dir.Z)

	buffer.writef64(b, 26, workspace:GetServerTimeNow())
	buffer.writeu32(b, 34, shotId)
	buffer.writef32(b, 38, 650)
	buffer.writeu32(b, 42, zombieId)
	buffer.writeu8(b, 46, 2)

	local extra = { 8, 0, 1, 0, 0, 0 }
	for i, byteVal in ipairs(extra) do
		buffer.writeu8(b, 46 + i, byteVal)
	end

	buffer.writeu8(b, 53, idLen)
	if idLen > 0 then
		buffer.writestring(b, 54, string.sub(weaponId, 1, idLen))
	end

	local posOffset = 54 + idLen
	buffer.writef32(b, posOffset, targetPos.X)
	buffer.writef32(b, posOffset + 4, targetPos.Y)
	buffer.writef32(b, posOffset + 8, targetPos.Z)

	return b
end

local function fireShotAtTarget(
	weaponType: string,
	origin: Vector3,
	targetPos: Vector3,
	zombieId: number,
	isMultiShot: boolean,
	shotCount: number,
	isDomainActive: boolean
)
	local sendCount = if isMultiShot then shotCount else 1
	for _ = 1, sendCount do
		shotCounter += 1
		local packet = buildClientShotBuffer(weaponType, origin, targetPos, zombieId, shotCounter)
		zombieClientEvent:FireServer(packet)
	end

	if isDomainActive then
		fireRemote:FireServer(weaponType, {}, {}, 1, 8, 1)
	elseif isMultiShot then
		fire2Remote:FireServer(weaponType, {}, {}, 1, 8, 1)
	else
		fireRemote:FireServer(weaponType, {}, {}, 1, 8, 1)
	end
end

----------------------------------------------------------------
-- 화면 우측 상단 고정 UI Show / UI Hide 버튼 (Hide 상태에서도 유지)
----------------------------------------------------------------
local topRightToggleBtn = Instance.new("TextButton")
topRightToggleBtn.Name = "TopRightUiToggleBtn"
topRightToggleBtn.Size = UDim2.fromOffset(106, 36)
topRightToggleBtn.AnchorPoint = Vector2.new(1, 0)
topRightToggleBtn.Position = UDim2.new(1, -18, 0, 18)
topRightToggleBtn.BackgroundColor3 = COLORS.Panel
topRightToggleBtn.BackgroundTransparency = 0.12
topRightToggleBtn.Text = "UI Hide"
topRightToggleBtn.Font = Enum.Font.GothamBlack
topRightToggleBtn.TextSize = 12
topRightToggleBtn.TextColor3 = COLORS.Text
topRightToggleBtn.AutoButtonColor = false
topRightToggleBtn.ZIndex = 200
topRightToggleBtn.Parent = screenGui
addCorner(topRightToggleBtn, 10)
local topRightStroke = addStroke(topRightToggleBtn, COLORS.Accent, 1.4, 0.25)

local function syncTopRightToggleVisual()
	if isUiVisible then
		topRightToggleBtn.Text = "UI Hide"
		tween(topRightToggleBtn, 0.18, { BackgroundColor3 = COLORS.Panel })
		tween(topRightStroke, 0.18, { Color = COLORS.Accent, Transparency = 0.25 })
	else
		topRightToggleBtn.Text = "UI Show"
		tween(topRightToggleBtn, 0.18, { BackgroundColor3 = COLORS.Card })
		tween(topRightStroke, 0.18, { Color = COLORS.On, Transparency = 0.15 })
	end
end

----------------------------------------------------------------
-- 메인 프레임
----------------------------------------------------------------
local mainFrame = Instance.new("Frame")
mainFrame.Name = "MainFrame"
mainFrame.Size = UDim2.fromOffset(394, 368)
mainFrame.AnchorPoint = Vector2.new(0.5, 0.5)
mainFrame.Position = UDim2.fromScale(0.5, 0.5)
mainFrame.BackgroundColor3 = COLORS.Bg
mainFrame.BackgroundTransparency = 0.06
mainFrame.BorderSizePixel = 0
mainFrame.ClipsDescendants = true
mainFrame.Visible = false
mainFrame.Parent = screenGui

local mainSizeConstraint = Instance.new("UISizeConstraint")
mainSizeConstraint.MaxSize = Vector2.new(420, 420)
mainSizeConstraint.MinSize = Vector2.new(280, 50)
mainSizeConstraint.Parent = mainFrame

local mainScale = Instance.new("UIScale")
mainScale.Scale = 1
mainScale.Parent = mainFrame

addCorner(mainFrame, 14)
local mainStroke = addStroke(mainFrame, COLORS.Accent, 1.5, 0.35)

local strokeGrad = Instance.new("UIGradient")
strokeGrad.Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, COLORS.Accent),
	ColorSequenceKeypoint.new(0.5, COLORS.Accent2),
	ColorSequenceKeypoint.new(1, COLORS.Cyan),
})
strokeGrad.Rotation = 45
strokeGrad.Parent = mainStroke

-- 상단 헤더 (드래그 핸들)
local header = Instance.new("Frame")
header.Name = "Header"
header.Size = UDim2.new(1, 0, 0, 50)
header.BackgroundColor3 = COLORS.Panel
header.BackgroundTransparency = 0.2
header.BorderSizePixel = 0
header.Parent = mainFrame

addCorner(header, 14)
local headerCover = Instance.new("Frame")
headerCover.Size = UDim2.new(1, 0, 0, 16)
headerCover.Position = UDim2.new(0, 0, 1, -16)
headerCover.BackgroundColor3 = COLORS.Panel
headerCover.BackgroundTransparency = 0.2
headerCover.BorderSizePixel = 0
headerCover.Parent = header

local logoDiamond = createDiamond(header, 28, COLORS.Accent, 2, 0)
logoDiamond.Position = UDim2.fromOffset(27, 25)
local logoGrad = Instance.new("UIGradient")
logoGrad.Color = ColorSequence.new(COLORS.Accent, COLORS.Accent2)
logoGrad.Rotation = 45
logoGrad.Parent = logoDiamond

local logoText = Instance.new("TextLabel")
logoText.Size = UDim2.fromScale(1.3, 1.3)
logoText.AnchorPoint = Vector2.new(0.5, 0.5)
logoText.Position = UDim2.fromScale(0.5, 0.5)
logoText.Rotation = -45
logoText.BackgroundTransparency = 1
logoText.Text = "UE"
logoText.Font = Enum.Font.GothamBlack
logoText.TextSize = 11
logoText.TextColor3 = Color3.fromRGB(255, 255, 255)
logoText.ZIndex = 3
logoText.Parent = logoDiamond

local titleLabel = Instance.new("TextLabel")
titleLabel.Size = UDim2.new(1, -140, 0, 20)
titleLabel.Position = UDim2.fromOffset(52, 9)
titleLabel.BackgroundTransparency = 1
titleLabel.Text = SCRIPT_NAME
titleLabel.Font = Enum.Font.GothamBold
titleLabel.TextSize = 14
titleLabel.TextColor3 = COLORS.Text
titleLabel.TextXAlignment = Enum.TextXAlignment.Left
titleLabel.Parent = header

local authorLabel = Instance.new("TextLabel")
authorLabel.Size = UDim2.new(1, -140, 0, 14)
authorLabel.Position = UDim2.fromOffset(52, 28)
authorLabel.BackgroundTransparency = 1
authorLabel.Text = "Made by J.DOYUN"
authorLabel.Font = Enum.Font.GothamMedium
authorLabel.TextSize = 10
authorLabel.TextColor3 = COLORS.SubText
authorLabel.TextXAlignment = Enum.TextXAlignment.Left
authorLabel.Parent = header

-- 최소화 버튼
local minBtn = Instance.new("TextButton")
minBtn.Size = UDim2.fromOffset(28, 28)
minBtn.Position = UDim2.new(1, -40, 0.5, -14)
minBtn.BackgroundColor3 = COLORS.Card
minBtn.Text = "—"
minBtn.Font = Enum.Font.GothamBold
minBtn.TextSize = 12
minBtn.TextColor3 = COLORS.SubText
minBtn.AutoButtonColor = false
minBtn.Parent = header
addCorner(minBtn, 8)
addStroke(minBtn, COLORS.Stroke, 1, 0.4)

local isMinimized = false
bindTap(minBtn, function()
	isMinimized = not isMinimized
	if isMinimized then
		tween(mainFrame, 0.3, { Size = UDim2.fromOffset(394, 50) })
		minBtn.Text = "+"
	else
		tween(mainFrame, 0.3, { Size = UDim2.fromOffset(394, 368) })
		minBtn.Text = "—"
	end
end)

-- 부드러운 드래그 구현 (마우스 + 모바일 터치)
do
	local dragging = false
	local dragStart = Vector2.zero
	local startPos = mainFrame.Position

	header.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			dragStart = input.Position
			startPos = mainFrame.Position
		end
	end)

	UserInputService.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			local delta = input.Position - dragStart
			tween(mainFrame, 0.06, {
				Position = UDim2.new(
					startPos.X.Scale,
					startPos.X.Offset + delta.X,
					startPos.Y.Scale,
					startPos.Y.Offset + delta.Y
				),
			}, Enum.EasingStyle.Sine)
		end
	end)

	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = false
		end
	end)
end

----------------------------------------------------------------
-- 탭 바 (Combat / Player)
----------------------------------------------------------------
local tabBar = Instance.new("Frame")
tabBar.Size = UDim2.new(1, -24, 0, 36)
tabBar.Position = UDim2.fromOffset(12, 60)
tabBar.BackgroundColor3 = COLORS.Panel
tabBar.BorderSizePixel = 0
tabBar.Parent = mainFrame
addCorner(tabBar, 10)
addStroke(tabBar, COLORS.Stroke, 1, 0.5)

local tabIndicator = Instance.new("Frame")
tabIndicator.Size = UDim2.new(0.5, -4, 1, -6)
tabIndicator.Position = UDim2.fromOffset(3, 3)
tabIndicator.BackgroundColor3 = COLORS.Accent
tabIndicator.BorderSizePixel = 0
tabIndicator.Parent = tabBar
addCorner(tabIndicator, 8)

local tabIndGrad = Instance.new("UIGradient")
tabIndGrad.Color = ColorSequence.new(COLORS.Accent, COLORS.Accent2)
tabIndGrad.Parent = tabIndicator

local combatTabBtn = Instance.new("TextButton")
combatTabBtn.Size = UDim2.new(0.5, 0, 1, 0)
combatTabBtn.BackgroundTransparency = 1
combatTabBtn.Text = "COMBAT"
combatTabBtn.Font = Enum.Font.GothamBold
combatTabBtn.TextSize = 12
combatTabBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
combatTabBtn.ZIndex = 2
combatTabBtn.Parent = tabBar

local playerTabBtn = Instance.new("TextButton")
playerTabBtn.Size = UDim2.new(0.5, 0, 1, 0)
playerTabBtn.Position = UDim2.fromScale(0.5, 0)
playerTabBtn.BackgroundTransparency = 1
playerTabBtn.Text = "PLAYER"
playerTabBtn.Font = Enum.Font.GothamBold
playerTabBtn.TextSize = 12
playerTabBtn.TextColor3 = COLORS.SubText
playerTabBtn.ZIndex = 2
playerTabBtn.Parent = tabBar

----------------------------------------------------------------
-- 페이지 컨테이너 + 강화된 UE 다이아몬드 전환 오버레이 (NO SHAKE)
----------------------------------------------------------------
local contentArea = Instance.new("Frame")
contentArea.Size = UDim2.new(1, -24, 1, -116)
contentArea.Position = UDim2.fromOffset(12, 104)
contentArea.BackgroundTransparency = 1
contentArea.ClipsDescendants = true
contentArea.Parent = mainFrame

local combatPage = Instance.new("Frame")
combatPage.Name = "CombatPage"
combatPage.Size = UDim2.fromScale(1, 1)
combatPage.Position = UDim2.fromScale(0, 0)
combatPage.BackgroundTransparency = 1
combatPage.Parent = contentArea

local playerPage = Instance.new("ScrollingFrame")
playerPage.Name = "PlayerPage"
playerPage.Size = UDim2.fromScale(1, 1)
playerPage.Position = UDim2.fromScale(1, 0)
playerPage.BackgroundTransparency = 1
playerPage.BorderSizePixel = 0
playerPage.ScrollBarThickness = 3
playerPage.ScrollBarImageColor3 = COLORS.Accent
playerPage.AutomaticCanvasSize = Enum.AutomaticSize.Y
playerPage.CanvasSize = UDim2.new(0, 0, 0, 0)
playerPage.Visible = false
playerPage.Parent = contentArea

local playerList = Instance.new("UIListLayout")
playerList.Padding = UDim.new(0, 8)
playerList.SortOrder = Enum.SortOrder.LayoutOrder
playerList.Parent = playerPage

local playerPad = Instance.new("UIPadding")
playerPad.PaddingBottom = UDim.new(0, 8)
playerPad.Parent = playerPage

local transitionOverlay = Instance.new("Frame")
transitionOverlay.Size = UDim2.fromScale(1, 1)
transitionOverlay.BackgroundColor3 = COLORS.Bg
transitionOverlay.BackgroundTransparency = 1
transitionOverlay.ClipsDescendants = true
transitionOverlay.Visible = false
transitionOverlay.ZIndex = 20
transitionOverlay.Parent = contentArea
addCorner(transitionOverlay, 10)

local wipeLeft = Instance.new("Frame")
wipeLeft.Size = UDim2.new(0.5, 0, 1, 0)
wipeLeft.Position = UDim2.fromScale(-0.5, 0)
wipeLeft.BackgroundColor3 = COLORS.Panel
wipeLeft.BackgroundTransparency = 0.25
wipeLeft.BorderSizePixel = 0
wipeLeft.ZIndex = 21
wipeLeft.Parent = transitionOverlay

local wipeRight = Instance.new("Frame")
wipeRight.Size = UDim2.new(0.5, 0, 1, 0)
wipeRight.Position = UDim2.fromScale(1, 0)
wipeRight.BackgroundColor3 = COLORS.Panel
wipeRight.BackgroundTransparency = 0.25
wipeRight.BorderSizePixel = 0
wipeRight.ZIndex = 21
wipeRight.Parent = transitionOverlay

local centerBeam = Instance.new("Frame")
centerBeam.Size = UDim2.new(0, 0, 0, 2)
centerBeam.AnchorPoint = Vector2.new(0.5, 0.5)
centerBeam.Position = UDim2.fromScale(0.5, 0.5)
centerBeam.BackgroundColor3 = COLORS.Cyan
centerBeam.BorderSizePixel = 0
centerBeam.ZIndex = 22
centerBeam.Parent = transitionOverlay

local outerDiamond = createDiamond(transitionOverlay, 84, COLORS.Accent, 22, 1)
outerDiamond.Position = UDim2.fromScale(0.5, 0.5)
local outerStroke = addStroke(outerDiamond, COLORS.Cyan, 2, 1)
local outerScale = Instance.new("UIScale")
outerScale.Scale = 0.55
outerScale.Parent = outerDiamond

local innerDiamond = createDiamond(transitionOverlay, 60, COLORS.Panel, 23, 1)
innerDiamond.Position = UDim2.fromScale(0.5, 0.5)
local innerStroke = addStroke(innerDiamond, COLORS.Accent2, 1.5, 1)
local innerScale = Instance.new("UIScale")
innerScale.Scale = 0.5
innerScale.Parent = innerDiamond

local diamondLabel = Instance.new("TextLabel")
diamondLabel.Size = UDim2.fromScale(1.4, 1.4)
diamondLabel.AnchorPoint = Vector2.new(0.5, 0.5)
diamondLabel.Position = UDim2.fromScale(0.5, 0.5)
diamondLabel.Rotation = -45
diamondLabel.BackgroundTransparency = 1
diamondLabel.Text = "UE"
diamondLabel.Font = Enum.Font.GothamBlack
diamondLabel.TextSize = 24
diamondLabel.TextColor3 = COLORS.Text
diamondLabel.TextTransparency = 1
diamondLabel.ZIndex = 24
diamondLabel.Parent = innerDiamond

local cornerDiamonds = {
	createDiamond(transitionOverlay, 10, COLORS.Cyan, 23, 1),
	createDiamond(transitionOverlay, 10, COLORS.Accent2, 23, 1),
	createDiamond(transitionOverlay, 10, COLORS.Accent2, 23, 1),
	createDiamond(transitionOverlay, 10, COLORS.Cyan, 23, 1),
}
cornerDiamonds[1].Position = UDim2.fromOffset(22, 22)
cornerDiamonds[2].Position = UDim2.new(1, -22, 0, 22)
cornerDiamonds[3].Position = UDim2.new(0, 22, 1, -22)
cornerDiamonds[4].Position = UDim2.new(1, -22, 1, -22)

local function switchPage(targetPage: string)
	if isTransitioning or currentPage == targetPage then
		return
	end
	isTransitioning = true
	currentPage = targetPage

	if targetPage == "Combat" then
		tween(tabIndicator, 0.28, { Position = UDim2.fromOffset(3, 3) })
		tween(combatTabBtn, 0.2, { TextColor3 = Color3.fromRGB(255, 255, 255) })
		tween(playerTabBtn, 0.2, { TextColor3 = COLORS.SubText })
	else
		tween(tabIndicator, 0.28, { Position = UDim2.new(0.5, 1, 0, 3) })
		tween(playerTabBtn, 0.2, { TextColor3 = Color3.fromRGB(255, 255, 255) })
		tween(combatTabBtn, 0.2, { TextColor3 = COLORS.SubText })
	end

	wipeLeft.Position = UDim2.fromScale(-0.5, 0)
	wipeRight.Position = UDim2.fromScale(1, 0)
	centerBeam.Size = UDim2.new(0, 0, 0, 2)
	centerBeam.BackgroundTransparency = 0
	outerScale.Scale = 0.55
	innerScale.Scale = 0.5
	outerDiamond.BackgroundTransparency = 1
	innerDiamond.BackgroundTransparency = 1
	outerStroke.Transparency = 1
	innerStroke.Transparency = 1
	diamondLabel.TextTransparency = 1
	for _, cd in ipairs(cornerDiamonds) do
		cd.BackgroundTransparency = 1
	end

	transitionOverlay.Visible = true
	transitionOverlay.BackgroundTransparency = 0.28

	tween(wipeLeft, 0.22, { Position = UDim2.fromScale(0, 0) }, Enum.EasingStyle.Quart)
	tween(wipeRight, 0.22, { Position = UDim2.fromScale(0.5, 0) }, Enum.EasingStyle.Quart)
	tween(centerBeam, 0.24, { Size = UDim2.new(1, -24, 0, 2) }, Enum.EasingStyle.Quart)

	tween(outerDiamond, 0.22, { BackgroundTransparency = 0.72 })
	tween(innerDiamond, 0.22, { BackgroundTransparency = 0.12 })
	tween(outerStroke, 0.22, { Transparency = 0.1 })
	tween(innerStroke, 0.22, { Transparency = 0.1 })
	tween(outerScale, 0.28, { Scale = 1.08 }, Enum.EasingStyle.Quint)
	tween(innerScale, 0.26, { Scale = 1.0 }, Enum.EasingStyle.Quint)
	tween(diamondLabel, 0.2, { TextTransparency = 0 })

	for _, cd in ipairs(cornerDiamonds) do
		tween(cd, 0.22, { BackgroundTransparency = 0.15 })
	end

	task.wait(0.28)

	if targetPage == "Combat" then
		combatPage.Visible = true
		combatPage.Position = UDim2.fromOffset(-28, 0)
		playerPage.Visible = false
		tween(combatPage, 0.26, { Position = UDim2.fromOffset(0, 0) }, Enum.EasingStyle.Quart)
	else
		playerPage.Visible = true
		playerPage.Position = UDim2.fromOffset(28, 0)
		combatPage.Visible = false
		tween(playerPage, 0.26, { Position = UDim2.fromOffset(0, 0) }, Enum.EasingStyle.Quart)
	end

	tween(outerScale, 0.24, { Scale = 1.48 }, Enum.EasingStyle.Quart)
	tween(innerScale, 0.22, { Scale = 1.25 }, Enum.EasingStyle.Quart)
	tween(outerDiamond, 0.22, { BackgroundTransparency = 1 })
	tween(innerDiamond, 0.22, { BackgroundTransparency = 1 })
	tween(outerStroke, 0.22, { Transparency = 1 })
	tween(innerStroke, 0.22, { Transparency = 1 })
	tween(diamondLabel, 0.18, { TextTransparency = 1 })
	tween(centerBeam, 0.2, { Size = UDim2.new(0, 0, 0, 2), BackgroundTransparency = 1 })
	tween(wipeLeft, 0.24, { Position = UDim2.fromScale(-0.5, 0) }, Enum.EasingStyle.Quart)
	tween(wipeRight, 0.24, { Position = UDim2.fromScale(1, 0) }, Enum.EasingStyle.Quart)
	for _, cd in ipairs(cornerDiamonds) do
		tween(cd, 0.2, { BackgroundTransparency = 1 })
	end

	local hide = tween(transitionOverlay, 0.24, { BackgroundTransparency = 1 })
	hide.Completed:Wait()
	transitionOverlay.Visible = false
	isTransitioning = false
end

bindTap(combatTabBtn, function()
	switchPage("Combat")
end)

bindTap(playerTabBtn, function()
	switchPage("Player")
end)

----------------------------------------------------------------
-- 1) COMBAT 페이지: Ragebot ON/OFF + 영역전개 버튼
----------------------------------------------------------------
local rageCard = Instance.new("Frame")
rageCard.Size = UDim2.new(1, 0, 0, 184)
rageCard.Position = UDim2.fromOffset(0, 18)
rageCard.BackgroundColor3 = COLORS.Card
rageCard.BorderSizePixel = 0
rageCard.Parent = combatPage
addCorner(rageCard, 12)
local rageStroke = addStroke(rageCard, COLORS.Stroke, 1.2, 0.25)

local rageDiamond = createDiamond(rageCard, 10, COLORS.Accent, 2, 0)
rageDiamond.Position = UDim2.fromOffset(22, 28)

local rageTitle = Instance.new("TextLabel")
rageTitle.Size = UDim2.new(1, -48, 0, 24)
rageTitle.Position = UDim2.fromOffset(36, 16)
rageTitle.BackgroundTransparency = 1
rageTitle.Text = "RAGEBOT"
rageTitle.Font = Enum.Font.GothamBlack
rageTitle.TextSize = 18
rageTitle.TextColor3 = COLORS.Text
rageTitle.TextXAlignment = Enum.TextXAlignment.Left
rageTitle.Parent = rageCard

local rageSub = Instance.new("TextLabel")
rageSub.Size = UDim2.new(1, -32, 0, 16)
rageSub.Position = UDim2.fromOffset(16, 40)
rageSub.BackgroundTransparency = 1
rageSub.Text = "Status: OFF"
rageSub.Font = Enum.Font.GothamMedium
rageSub.TextSize = 12
rageSub.TextColor3 = COLORS.SubText
rageSub.TextXAlignment = Enum.TextXAlignment.Left
rageSub.Parent = rageCard

local rageBtn = Instance.new("TextButton")
rageBtn.Size = UDim2.new(1, -32, 0, 44)
rageBtn.Position = UDim2.fromOffset(16, 66)
rageBtn.BackgroundColor3 = COLORS.Off
rageBtn.Text = "OFF"
rageBtn.Font = Enum.Font.GothamBlack
rageBtn.TextSize = 15
rageBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
rageBtn.AutoButtonColor = false
rageBtn.Parent = rageCard
addCorner(rageBtn, 10)

local domainBtn = Instance.new("TextButton")
domainBtn.Name = "DomainExpansionBtn"
domainBtn.Size = UDim2.new(1, -32, 0, 44)
domainBtn.Position = UDim2.fromOffset(16, 120)
domainBtn.BackgroundColor3 = COLORS.Domain
domainBtn.Text = "영역전개  [J]"
domainBtn.Font = Enum.Font.GothamBlack
domainBtn.TextSize = 14
domainBtn.TextColor3 = Color3.fromRGB(255, 240, 240)
domainBtn.AutoButtonColor = false
domainBtn.Parent = rageCard
addCorner(domainBtn, 10)
addStroke(domainBtn, Color3.fromRGB(255, 90, 105), 1.2, 0.35)

local function syncDomainBtnVisual()
	if isDomainExpanding then
		domainBtn.Text = "영역전개 진행중..."
		tween(domainBtn, 0.2, { BackgroundColor3 = Color3.fromRGB(95, 16, 22) })
	elseif state.ragebot then
		domainBtn.Text = "영역전개 (RAGEBOT OFF 필요)"
		tween(domainBtn, 0.2, { BackgroundColor3 = COLORS.Off })
	else
		domainBtn.Text = "영역전개  [J]"
		tween(domainBtn, 0.2, { BackgroundColor3 = COLORS.Domain })
	end
end

local function setRagebotState(enabled: boolean, subOverride: string?)
	state.ragebot = enabled
	if enabled then
		rageBtn.Text = "ON"
		rageSub.Text = subOverride or "Status: ON (1 / 0.005s)"
		tween(rageBtn, 0.22, { BackgroundColor3 = COLORS.On })
		tween(rageStroke, 0.22, { Color = COLORS.On, Transparency = 0.1 })
		tween(rageDiamond, 0.22, { BackgroundColor3 = COLORS.On })
	else
		rageBtn.Text = "OFF"
		rageSub.Text = subOverride or "Status: OFF"
		tween(rageBtn, 0.22, { BackgroundColor3 = COLORS.Off })
		tween(rageStroke, 0.22, { Color = COLORS.Stroke, Transparency = 0.25 })
		tween(rageDiamond, 0.22, { BackgroundColor3 = COLORS.Accent })
	end
	syncDomainBtnVisual()
end

bindTap(rageBtn, function()
	if isDomainExpanding then
		return
	end
	local nextEnabled = not state.ragebot
	state.ragebotDelay = 0.005
	state.ragebotMaxTargets = 1
	setRagebotState(nextEnabled, if nextEnabled then "Status: ON (1 / 0.005s)" else "Status: OFF")
end)

----------------------------------------------------------------
-- 2) PLAYER 페이지: 토글 + (ON일 때만 표시되는 1~100 슬라이더)
----------------------------------------------------------------
local function createFeatureCard(
	order: number,
	title: string,
	hasSlider: boolean,
	defaultVal: number?,
	onToggle: (boolean) -> (),
	onValueChange: ((number) -> ())?
)
	local collapsedH = 48
	local expandedH = 92

	local card = Instance.new("Frame")
	card.LayoutOrder = order
	card.Size = UDim2.new(1, -6, 0, collapsedH)
	card.BackgroundColor3 = COLORS.Card
	card.BorderSizePixel = 0
	card.ClipsDescendants = true
	card.Parent = playerPage
	addCorner(card, 10)
	local cardStroke = addStroke(card, COLORS.Stroke, 1, 0.35)

	local topRow = Instance.new("Frame")
	topRow.Size = UDim2.new(1, 0, 0, collapsedH)
	topRow.BackgroundTransparency = 1
	topRow.Parent = card

	local tagDiamond = createDiamond(topRow, 8, COLORS.Accent, 2, 0.2)
	tagDiamond.Position = UDim2.fromOffset(18, collapsedH * 0.5)

	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, -104, 1, 0)
	label.Position = UDim2.fromOffset(32, 0)
	label.BackgroundTransparency = 1
	label.Text = title
	label.Font = Enum.Font.GothamBold
	label.TextSize = 14
	label.TextColor3 = COLORS.Text
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Parent = topRow

	local switchBg = Instance.new("TextButton")
	switchBg.Size = UDim2.fromOffset(48, 24)
	switchBg.Position = UDim2.new(1, -62, 0.5, -12)
	switchBg.BackgroundColor3 = COLORS.Off
	switchBg.Text = ""
	switchBg.AutoButtonColor = false
	switchBg.Parent = topRow
	addCorner(switchBg, 12)

	local knob = Instance.new("Frame")
	knob.Size = UDim2.fromOffset(18, 18)
	knob.Position = UDim2.fromOffset(3, 3)
	knob.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	knob.BorderSizePixel = 0
	knob.Parent = switchBg
	addCorner(knob, 9)

	local sliderArea: Frame? = nil
	if hasSlider then
		local val = math.clamp(defaultVal or 1, 1, 100)

		sliderArea = Instance.new("Frame")
		sliderArea.Size = UDim2.new(1, -28, 0, 36)
		sliderArea.Position = UDim2.fromOffset(14, 48)
		sliderArea.BackgroundTransparency = 1
		sliderArea.Visible = false
		sliderArea.Parent = card

		local valText = Instance.new("TextLabel")
		valText.Size = UDim2.new(1, 0, 0, 16)
		valText.BackgroundTransparency = 1
		valText.Text = ("Value: %d"):format(val)
		valText.Font = Enum.Font.GothamMedium
		valText.TextSize = 11
		valText.TextColor3 = COLORS.SubText
		valText.TextXAlignment = Enum.TextXAlignment.Right
		valText.Parent = sliderArea

		local bar = Instance.new("Frame")
		bar.Size = UDim2.new(1, 0, 0, 8)
		bar.Position = UDim2.fromOffset(0, 22)
		bar.BackgroundColor3 = COLORS.Panel
		bar.BorderSizePixel = 0
		bar.Parent = sliderArea
		addCorner(bar, 4)

		local fill = Instance.new("Frame")
		fill.Size = UDim2.fromScale((val - 1) / 99, 1)
		fill.BackgroundColor3 = COLORS.Accent
		fill.BorderSizePixel = 0
		fill.Parent = bar
		addCorner(fill, 4)

		local fillGrad = Instance.new("UIGradient")
		fillGrad.Color = ColorSequence.new(COLORS.Accent, COLORS.Accent2)
		fillGrad.Parent = fill

		local handle = createDiamond(bar, 14, Color3.fromRGB(255, 255, 255), 3, 0)
		handle.Position = UDim2.fromScale((val - 1) / 99, 0.5)

		local sliding = false
		local function updateSlider(inputX: number)
			local absPos = bar.AbsolutePosition.X
			local absSize = math.max(1, bar.AbsoluteSize.X)
			local alpha = math.clamp((inputX - absPos) / absSize, 0, 1)
			local newVal = math.clamp(math.floor(1 + alpha * 99 + 0.5), 1, 100)
			val = newVal
			local snapped = (newVal - 1) / 99
			fill.Size = UDim2.fromScale(snapped, 1)
			handle.Position = UDim2.fromScale(snapped, 0.5)
			valText.Text = ("Value: %d"):format(newVal)
			if onValueChange then
				onValueChange(newVal)
			end
		end

		bar.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				sliding = true
				updateSlider(input.Position.X)
			end
		end)

		UserInputService.InputChanged:Connect(function(input)
			if sliding and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
				updateSlider(input.Position.X)
			end
		end)

		UserInputService.InputEnded:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				sliding = false
			end
		end)
	end

	local enabled = false
	bindTap(switchBg, function()
		enabled = not enabled
		onToggle(enabled)
		if enabled then
			tween(switchBg, 0.2, { BackgroundColor3 = COLORS.On })
			tween(knob, 0.2, { Position = UDim2.fromOffset(27, 3) })
			tween(cardStroke, 0.2, { Color = COLORS.On, Transparency = 0.2 })
			tween(tagDiamond, 0.2, { BackgroundColor3 = COLORS.On, BackgroundTransparency = 0 })
			if sliderArea then
				sliderArea.Visible = true
				tween(card, 0.25, { Size = UDim2.new(1, -6, 0, expandedH) })
			end
		else
			tween(switchBg, 0.2, { BackgroundColor3 = COLORS.Off })
			tween(knob, 0.2, { Position = UDim2.fromOffset(3, 3) })
			tween(cardStroke, 0.2, { Color = COLORS.Stroke, Transparency = 0.35 })
			tween(tagDiamond, 0.2, { BackgroundColor3 = COLORS.Accent, BackgroundTransparency = 0.2 })
			if sliderArea then
				local t = tween(card, 0.22, { Size = UDim2.new(1, -6, 0, collapsedH) })
				t.Completed:Connect(function()
					if not enabled and sliderArea then
						sliderArea.Visible = false
					end
				end)
			end
		end
	end)
end

-- Fly 관리 객체
local flyBV: BodyVelocity? = nil
local flyBG: BodyGyro? = nil

local function stopFly()
	if flyBV then
		flyBV:Destroy()
		flyBV = nil
	end
	if flyBG then
		flyBG:Destroy()
		flyBG = nil
	end
end

createFeatureCard(1, "Speed", true, state.speedVal, function(on)
	state.speed = on
	if not on then
		local char = LocalPlayer.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if hum then
			hum.WalkSpeed = 16
		end
	end
end, function(v)
	state.speedVal = v
end)

createFeatureCard(2, "Fly", true, state.flyVal, function(on)
	state.fly = on
	if not on then
		stopFly()
	end
end, function(v)
	state.flyVal = v
end)

createFeatureCard(3, "Spin", true, state.spinVal, function(on)
	state.spin = on
end, function(v)
	state.spinVal = v
end)

createFeatureCard(4, "Noclip", false, nil, function(on)
	state.noclip = on
	if not on then
		local char = LocalPlayer.Character
		if char then
			for _, part in ipairs(char:GetDescendants()) do
				if part:IsA("BasePart") then
					part.CanCollide = true
				end
			end
		end
	end
end, nil)

----------------------------------------------------------------
-- 영역전개 [복마어주자] 연출 & 로컬 건축물 모듈
----------------------------------------------------------------
local domainLabel = Instance.new("TextLabel")
domainLabel.Name = "DomainBannerLabel"
domainLabel.Size = UDim2.new(0.86, 0, 0.16, 0)
domainLabel.AnchorPoint = Vector2.new(0.5, 0.5)
domainLabel.Position = UDim2.fromScale(0.5, 0.5)
domainLabel.BackgroundTransparency = 1
domainLabel.Text = ""
domainLabel.Font = Enum.Font.GothamBlack
domainLabel.TextScaled = true
domainLabel.TextColor3 = Color3.fromRGB(245, 245, 250)
domainLabel.TextTransparency = 1
domainLabel.TextStrokeTransparency = 0.15
domainLabel.TextStrokeColor3 = Color3.fromRGB(165, 0, 0)
domainLabel.ZIndex = 150
domainLabel.Visible = false
domainLabel.Parent = screenGui

local domainTextConstraint = Instance.new("UITextSizeConstraint")
domainTextConstraint.MinTextSize = 24
domainTextConstraint.MaxTextSize = 62
domainTextConstraint.Parent = domainLabel

local domainScale = Instance.new("UIScale")
domainScale.Scale = 0.85
domainScale.Parent = domainLabel

local function createDomainCinematic(text: string)
	local fx = Instance.new("Folder")
	fx.Name = "DomainCinematic_" .. tostring(math.floor(os.clock() * 1000))
	fx.Parent = screenGui

	local function makeFrame(name: string, size: UDim2, position: UDim2, color: Color3, transparency: number, z: number, rotation: number?)
		local frame = Instance.new("Frame")
		frame.Name = name
		frame.AnchorPoint = Vector2.new(0.5, 0.5)
		frame.Size = size
		frame.Position = position
		frame.BackgroundColor3 = color
		frame.BackgroundTransparency = transparency
		frame.BorderSizePixel = 0
		frame.Rotation = rotation or 0
		frame.ZIndex = z
		frame.Parent = fx
		return frame
	end

	local crimson = Color3.fromRGB(210, 28, 42)
	local pale = Color3.fromRGB(255, 218, 218)

	-- 중앙의 다중 원형 문양
	for i = 1, 3 do
		local ring = makeFrame("RitualRing" .. i, UDim2.fromOffset(90 + i * 78, 90 + i * 78),
			UDim2.fromScale(0.5, 0.5), crimson, 1, 148)
		ring.BackgroundTransparency = 1
		ring:SetAttribute("Decorative", true)
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(1, 0)
		corner.Parent = ring
		local stroke = Instance.new("UIStroke")
		stroke.Color = i == 2 and pale or crimson
		stroke.Thickness = i == 1 and 2.5 or 1.5
		stroke.Transparency = 1
		stroke.Parent = ring
		TweenService:Create(stroke, TweenInfo.new(0.28, Enum.EasingStyle.Quint), { Transparency = 0.18 }):Play()
		TweenService:Create(ring, TweenInfo.new(0.75 + i * 0.12, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
			{ Size = UDim2.fromOffset(150 + i * 100, 150 + i * 100), Rotation = (i % 2 == 0) and -32 or 32 }):Play()
	end

	-- 방사형 장식 파편 16개
	for i = 1, 16 do
		local angle = (i - 1) * 22.5
		local ray = makeFrame("RitualRay" .. i, UDim2.fromOffset(i % 2 == 0 and 34 or 22, 2),
			UDim2.fromScale(0.5, 0.5), i % 2 == 0 and pale or crimson, 0.12, 149, angle)
		TweenService:Create(ray, TweenInfo.new(0.34, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
			{ Position = UDim2.new(0.5, math.cos(math.rad(angle)) * 205, 0.5, math.sin(math.rad(angle)) * 205),
				BackgroundTransparency = 0.28 }):Play()
	end

	-- 화면 네 모서리의 프레임 장식
	for _, sx in ipairs({ -1, 1 }) do
		for _, sy in ipairs({ -1, 1 }) do
			local x = sx < 0 and 0.08 or 0.92
			local y = sy < 0 and 0.16 or 0.84
			local h = makeFrame("CornerH", UDim2.fromOffset(74, 3), UDim2.fromScale(x, y), pale, 0.12, 149)
			local v = makeFrame("CornerV", UDim2.fromOffset(3, 48), UDim2.fromScale(x, y), crimson, 0.12, 149)
			TweenService:Create(h, TweenInfo.new(0.32, Enum.EasingStyle.Quint), {
				Size = UDim2.fromOffset(108, 3), Position = UDim2.new(x, sx * -17, y, 0)
			}):Play()
			TweenService:Create(v, TweenInfo.new(0.32, Enum.EasingStyle.Quint), {
				Size = UDim2.fromOffset(3, 72), Position = UDim2.new(x, 0, y, sy * -12)
			}):Play()
		end
	end

	-- 타이틀을 감싸는 얇은 상하 라인과 작은 마름모
	for _, y in ipairs({ 0.405, 0.595 }) do
		local line = makeFrame("TitleRule", UDim2.new(0.58, 0, 0, 2), UDim2.fromScale(0.5, y),
			pale, 0.18, 149)
		TweenService:Create(line, TweenInfo.new(0.3, Enum.EasingStyle.Quint), {
			Size = UDim2.new(0.78, 0, 0, 2)
		}):Play()
	end
	for i = 1, 4 do
		local diamond = makeFrame("TitleDiamond" .. i, UDim2.fromOffset(8, 8),
			UDim2.new(0.5, (i - 2.5) * 48, 0.5, 48), pale, 0.08, 151, 45)
		TweenService:Create(diamond, TweenInfo.new(0.42, Enum.EasingStyle.Back), {
			Size = UDim2.fromOffset(13, 13), Rotation = 135
		}):Play()
	end

	return fx
end

local function showDomainBanner(text: string, duration: number, token: number)
	if domainToken ~= token then
		return
	end
	local cinematic = createDomainCinematic(text)
	domainLabel.Text = text
	domainLabel.Visible = true
	domainLabel.TextTransparency = 1
	domainScale.Scale = 0.62
	tween(domainLabel, 0.24, { TextTransparency = 0 }, Enum.EasingStyle.Quint)
	tween(domainScale, 0.42, { Scale = 1.08 }, Enum.EasingStyle.Back)

	-- duration은 페이드아웃까지 포함한 전체 표시 시간
	local fadeDuration = math.min(0.18, duration * 0.25)
	task.wait(math.max(0, duration - fadeDuration))
	if domainToken ~= token then
		cinematic:Destroy()
		return
	end

	local outT = tween(domainLabel, fadeDuration, { TextTransparency = 1 }, Enum.EasingStyle.Quad)
	tween(domainScale, fadeDuration, { Scale = 1.18 }, Enum.EasingStyle.Quad)
	outT.Completed:Wait()
	cinematic:Destroy()
	if domainToken == token then
		domainLabel.Visible = false
	end
end

local savedSkies: { { sky: Sky, parent: Instance? } } = {}
local savedLightingProps: { [string]: any }? = nil
local domainColorCorrection: ColorCorrectionEffect? = nil

local function removeExistingDomainSky()
	local existing = Lighting:FindFirstChild("MalevolentDomainSky")
	if existing then
		existing:Destroy()
	end
	local existingCC = Lighting:FindFirstChild("MalevolentDomainCC")
	if existingCC then
		existingCC:Destroy()
	end
end

local function clearSkiesAndSetZero()
	table.clear(savedSkies)
	removeExistingDomainSky()

	savedLightingProps = {
		Ambient = Lighting.Ambient,
		OutdoorAmbient = Lighting.OutdoorAmbient,
		ColorShift_Top = Lighting.ColorShift_Top,
		ColorShift_Bottom = Lighting.ColorShift_Bottom,
		FogColor = Lighting.FogColor,
	}

	for _, inst in ipairs(Lighting:GetChildren()) do
		if inst:IsA("Sky") then
			table.insert(savedSkies, { sky = inst, parent = inst.Parent })
			inst.Parent = nil
		end
	end

	local cc = Instance.new("ColorCorrectionEffect")
	cc.Name = "MalevolentDomainCC"
	cc.TintColor = Color3.fromRGB(165, 150, 150)
	cc.Contrast = 0.05
	cc.Saturation = -0.1
	cc.Parent = Lighting
	domainColorCorrection = cc

	Lighting.Ambient = Color3.fromRGB(70, 55, 55)
	Lighting.OutdoorAmbient = Color3.fromRGB(70, 55, 55)
	Lighting.ColorShift_Top = Color3.fromRGB(85, 60, 60)
	Lighting.ColorShift_Bottom = Color3.fromRGB(50, 45, 45)
	Lighting.FogColor = Color3.fromRGB(65, 45, 45)
end

local function tweenSkyColorToCrimson(duration: number)
	local cc = domainColorCorrection
	if not cc or not cc.Parent then
		cc = Instance.new("ColorCorrectionEffect")
		cc.Name = "MalevolentDomainCC"
		cc.TintColor = Color3.fromRGB(165, 150, 150)
		cc.Parent = Lighting
		domainColorCorrection = cc
	end

	local targetTint = Color3.fromRGB(255, 120, 120)
	local targetAmbient = Color3.fromRGB(165, 70, 70)
	local targetTop = Color3.fromRGB(195, 75, 75)

	local t1 = tween(cc, duration, {
		TintColor = targetTint,
		Contrast = 0.13,
		Saturation = 0.22,
	}, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
	tween(Lighting, duration, {
		Ambient = targetAmbient,
		OutdoorAmbient = targetAmbient,
		ColorShift_Top = targetTop,
		FogColor = Color3.fromRGB(135, 55, 55),
	}, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
	t1.Completed:Wait()
end

local function restoreSkiesAndLighting()
	if domainColorCorrection then
		domainColorCorrection:Destroy()
		domainColorCorrection = nil
	end
	removeExistingDomainSky()

	if savedLightingProps then
		Lighting.Ambient = savedLightingProps.Ambient
		Lighting.OutdoorAmbient = savedLightingProps.OutdoorAmbient
		Lighting.ColorShift_Top = savedLightingProps.ColorShift_Top
		Lighting.ColorShift_Bottom = savedLightingProps.ColorShift_Bottom
		Lighting.FogColor = savedLightingProps.FogColor
		savedLightingProps = nil
	end

	for _, entry in ipairs(savedSkies) do
		if entry.sky and entry.parent then
			pcall(function()
				entry.sky.Parent = entry.parent
			end)
		end
	end
	table.clear(savedSkies)
end

-- 캐릭터 고정 및 스쿠나 복마어주자 결인 포즈 (Humanoid Motor6D 변경)
local savedMotorC0: { { motor: Motor6D, c0: CFrame } } = {}
local savedWalkSpeed: number? = nil
local savedJumpPower: number? = nil
local savedUseJumpPower: boolean? = nil
local savedAnchored: boolean? = nil

local function applySukunaDomainPose(char: Model)
	table.clear(savedMotorC0)
	local hum = char:FindFirstChildOfClass("Humanoid")
	local hrp = char:FindFirstChild("HumanoidRootPart")

	if hum then
		savedWalkSpeed = hum.WalkSpeed
		savedUseJumpPower = hum.UseJumpPower
		savedJumpPower = hum.JumpPower
		hum.WalkSpeed = 0
		hum.UseJumpPower = true
		hum.JumpPower = 0
	end

	if hrp and hrp:IsA("BasePart") then
		savedAnchored = hrp.Anchored
		hrp.AssemblyLinearVelocity = Vector3.zero
		hrp.AssemblyAngularVelocity = Vector3.zero
		hrp.Anchored = true
	end

	for _, desc in ipairs(char:GetDescendants()) do
		if desc:IsA("Motor6D") then
			table.insert(savedMotorC0, { motor = desc, c0 = desc.C0 })
			local nameLower = string.lower(desc.Name)
			if nameLower == "neck" then
				desc.C0 = desc.C0 * CFrame.Angles(math.rad(-8), 0, 0)
			elseif string.find(nameLower, "left shoulder", 1, true) then
				desc.C0 = CFrame.new(desc.C0.Position) * CFrame.Angles(math.rad(78), math.rad(-25), math.rad(35))
			elseif string.find(nameLower, "right shoulder", 1, true) then
				desc.C0 = CFrame.new(desc.C0.Position) * CFrame.Angles(math.rad(78), math.rad(25), math.rad(-35))
			elseif string.find(nameLower, "left hip", 1, true) then
				desc.C0 = desc.C0 * CFrame.Angles(math.rad(-10), 0, math.rad(-6))
			elseif string.find(nameLower, "right hip", 1, true) then
				desc.C0 = desc.C0 * CFrame.Angles(math.rad(-10), 0, math.rad(6))
			end
		end
	end
end

local function releaseSukunaDomainPose(char: Model?)
	for _, entry in ipairs(savedMotorC0) do
		if entry.motor and entry.motor.Parent then
			entry.motor.C0 = entry.c0
		end
	end
	table.clear(savedMotorC0)

	if char then
		local hum = char:FindFirstChildOfClass("Humanoid")
		local hrp = char:FindFirstChild("HumanoidRootPart")

		if hum then
			if savedWalkSpeed ~= nil then
				hum.WalkSpeed = savedWalkSpeed
			end
			if savedUseJumpPower ~= nil then
				hum.UseJumpPower = savedUseJumpPower
			end
			if savedJumpPower ~= nil then
				hum.JumpPower = savedJumpPower
			end
		end

		if hrp and hrp:IsA("BasePart") and savedAnchored ~= nil then
			hrp.Anchored = savedAnchored
		end
	end

	savedWalkSpeed = nil
	savedJumpPower = nil
	savedUseJumpPower = nil
	savedAnchored = nil
end

-- 본인 화면에서만 생성되는 복마어주자 건축물 Part 모델
local localShrineModel: Model? = nil

local function destroyLocalShrine()
	if localShrineModel then
		localShrineModel:Destroy()
		localShrineModel = nil
	end
end

local function createPart(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material, transparency: number?)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.Transparency = transparency or 0
	p.Anchored = true
	p.CanCollide = false
	p.CastShadow = false
	p.Parent = parent
	return p
end

local function spawnMalevolentShrineLocal(originCF: CFrame)
	destroyLocalShrine()

	local model = Instance.new("Model")
	model.Name = "Client_MalevolentShrine"
	model.Parent = workspace

	local baseCF = originCF * CFrame.new(0, -3, -8)
	local darkWood = Color3.fromRGB(32, 12, 14)
	local crimsonTrim = Color3.fromRGB(135, 18, 22)
	local boneTone = Color3.fromRGB(185, 165, 155)

	createPart(model, "BasePlatform", Vector3.new(22, 1.4, 22), baseCF * CFrame.new(0, 0.7, 0), darkWood, Enum.Material.Slate)
	createPart(model, "UpperAltar", Vector3.new(12, 1.2, 12), baseCF * CFrame.new(0, 1.8, 0), crimsonTrim, Enum.Material.Marble)

	local pillarOffsets = {
		Vector3.new(-8.5, 9, -8.5),
		Vector3.new(8.5, 9, -8.5),
		Vector3.new(-8.5, 9, 8.5),
		Vector3.new(8.5, 9, 8.5),
	}
	for i, off in ipairs(pillarOffsets) do
		createPart(model, "Pillar_" .. i, Vector3.new(1.5, 16, 1.5), baseCF * CFrame.new(off), darkWood, Enum.Material.Wood)
	end

	createPart(model, "RoofCore", Vector3.new(24, 1.4, 24), baseCF * CFrame.new(0, 17.5, 0), darkWood, Enum.Material.Wood)
	createPart(model, "RoofEaveFront", Vector3.new(28, 0.7, 3.2), baseCF * CFrame.new(0, 18.2, 11.5) * CFrame.Angles(math.rad(14), 0, 0), crimsonTrim, Enum.Material.Wood)
	createPart(model, "RoofEaveBack", Vector3.new(28, 0.7, 3.2), baseCF * CFrame.new(0, 18.2, -11.5) * CFrame.Angles(math.rad(-14), 0, 0), crimsonTrim, Enum.Material.Wood)
	createPart(model, "RoofSpire", Vector3.new(3.2, 7.5, 3.2), baseCF * CFrame.new(0, 22, 0), boneTone, Enum.Material.SmoothPlastic, 0.15)
	createPart(model, "ShrineCore", Vector3.new(4.2, 4.2, 4.2), baseCF * CFrame.new(0, 5.2, 0), crimsonTrim, Enum.Material.Neon, 0.35)

	localShrineModel = model
end

-- [영역전개] 전용 시네마틱 카메라: 캐릭터 뒤 머리 높이에서 시작해
-- 캐릭터 주위를 180도 회전하며 정면 몸통 높이로 이동한다.
local function playDomainCameraAnimation(duration: number, token: number)
	local camera = workspace.CurrentCamera
	local char = LocalPlayer.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not camera or not hrp or not hrp:IsA("BasePart") then
		return
	end

	local previousType = camera.CameraType
	local previousSubject = camera.CameraSubject
	local previousFov = camera.FieldOfView
	local startTime = os.clock()
	local radius = 6.5
	local startHeight = 2.7
	local endHeight = 1.65

	camera.CameraType = Enum.CameraType.Scriptable

	while domainToken == token do
		local alpha = math.clamp((os.clock() - startTime) / math.max(duration, 0.01), 0, 1)
		-- 초반은 빠르고 끝으로 갈수록 부드럽게 감속
		local eased = 1 - ((1 - alpha) ^ 3)
		local angle = math.pi * eased
		local localOffset = Vector3.new(
			math.sin(angle) * radius,
			startHeight + (endHeight - startHeight) * eased,
			math.cos(angle) * radius
		)
		local focus = hrp.Position + Vector3.new(0, 1.25, 0)
		local cameraPosition = hrp.CFrame:PointToWorldSpace(localOffset)

		camera.CFrame = CFrame.lookAt(cameraPosition, focus)
		camera.FieldOfView = previousFov - (2 * math.sin(math.pi * alpha))
		if alpha >= 1 then
			break
		end
		RunService.RenderStepped:Wait()
	end

	-- 도중 취소되거나 카메라가 교체된 경우에도 기본 시점으로 복구
	if workspace.CurrentCamera == camera then
		camera.FieldOfView = previousFov
		camera.CameraSubject = previousSubject
		camera.CameraType = previousType
	end
end

local function triggerMalevolentShrineDomain()
	if state.ragebot or isDomainExpanding then
		return
	end

	isDomainExpanding = true
	syncDomainBtnVisual()
	domainToken += 1
	local token = domainToken

	local char = LocalPlayer.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	local shrineCF = if hrp and hrp:IsA("BasePart") then hrp.CFrame else CFrame.identity

	if char then
		applySukunaDomainPose(char)
	end

	-- 카메라 연출은 실행하지 않고 기존 플레이어 시점을 유지
	showDomainBanner("[영역전개]", 1.4, token)
	if domainToken ~= token then
		return
	end

	clearSkiesAndSetZero()
	task.spawn(function()
		showDomainBanner("[복마어주자]", 1.1, token)
	end)
	tweenSkyColorToCrimson(0.2)
	if domainToken ~= token then
		return
	end

	releaseSukunaDomainPose(LocalPlayer.Character)
	spawnMalevolentShrineLocal(shrineCF)

	state.ragebotMaxTargets = 7
	state.ragebotDelay = 0.005
	setRagebotState(true, "Status: DOMAIN (MAX 7 / 0.005s)")

	task.wait(14)
	if domainToken ~= token then
		return
	end

	destroyLocalShrine()
	restoreSkiesAndLighting()

	state.ragebotMaxTargets = 1
	state.ragebotDelay = 0.005
	isDomainExpanding = false
	setRagebotState(false, "Status: OFF")
end

bindTap(domainBtn, function()
	if not state.ragebot and not isDomainExpanding then
		task.spawn(triggerMalevolentShrineDomain)
	end
end)

----------------------------------------------------------------
-- UI Show / Hide 토글 (우측 상단 버튼 + RightShift) & J키 영역전개 트리거
----------------------------------------------------------------
local function setUiVisibility(visible: boolean)
	if not isLoadingFinished or isVisibilityAnimating or isUiVisible == visible then
		return
	end
	isVisibilityAnimating = true
	isUiVisible = visible
	syncTopRightToggleVisual()

	if visible then
		mainScale.Scale = 0.9
		mainFrame.Visible = true
		tween(mainScale, 0.28, { Scale = 1 }, Enum.EasingStyle.Quint)
		task.wait(0.28)
	else
		local t = tween(mainScale, 0.22, { Scale = 0.9 }, Enum.EasingStyle.Quint)
		t.Completed:Wait()
		mainFrame.Visible = false
	end

	isVisibilityAnimating = false
end

bindTap(topRightToggleBtn, function()
	setUiVisibility(not isUiVisible)
end)

UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if gameProcessed then
		return
	end
	if input.KeyCode == Enum.KeyCode.RightShift then
		setUiVisibility(not isUiVisible)
	elseif input.KeyCode == Enum.KeyCode.J then
		if not state.ragebot and not isDomainExpanding then
			task.spawn(triggerMalevolentShrineDomain)
		end
	end
end)

----------------------------------------------------------------
-- 매 프레임 Player 기능 루프 (Speed, Fly, Spin, Noclip) + 타겟 생사 검증
----------------------------------------------------------------
RunService.RenderStepped:Connect(function(dt)
	syncAliveTargetCache()

	local char = LocalPlayer.Character
	if not char then
		return
	end

	local hum = char:FindFirstChildOfClass("Humanoid")
	local hrp = char:FindFirstChild("HumanoidRootPart")

	if state.speed and hum and not isDomainExpanding then
		hum.WalkSpeed = state.speedVal
	end

	if state.fly and hrp and hrp:IsA("BasePart") and not isDomainExpanding then
		if not flyBV or flyBV.Parent ~= hrp then
			stopFly()
			flyBV = Instance.new("BodyVelocity")
			flyBV.MaxForce = Vector3.new(1e5, 1e5, 1e5)
			flyBV.Velocity = Vector3.zero
			flyBV.Parent = hrp

			flyBG = Instance.new("BodyGyro")
			flyBG.MaxTorque = Vector3.new(1e5, 1e5, 1e5)
			flyBG.P = 9e4
			flyBG.CFrame = hrp.CFrame
			flyBG.Parent = hrp
		end

		local cam = workspace.CurrentCamera
		if cam then
			local moveDir = Vector3.zero
			if UserInputService:IsKeyDown(Enum.KeyCode.W) then moveDir += cam.CFrame.LookVector end
			if UserInputService:IsKeyDown(Enum.KeyCode.S) then moveDir -= cam.CFrame.LookVector end
			if UserInputService:IsKeyDown(Enum.KeyCode.D) then moveDir += cam.CFrame.RightVector end
			if UserInputService:IsKeyDown(Enum.KeyCode.A) then moveDir -= cam.CFrame.RightVector end
			if UserInputService:IsKeyDown(Enum.KeyCode.Space) then moveDir += Vector3.yAxis end
			if UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) then moveDir -= Vector3.yAxis end

			if moveDir.Magnitude > 0 then
				moveDir = moveDir.Unit
			end
			flyBV.Velocity = moveDir * (state.flyVal * 1.5)
			if flyBG then
				flyBG.CFrame = cam.CFrame
			end
		end
	elseif flyBV or flyBG then
		stopFly()
	end

	if state.spin and hrp and hrp:IsA("BasePart") and not isDomainExpanding then
		hrp.CFrame = hrp.CFrame * CFrame.Angles(0, math.rad(state.spinVal * 12) * dt, 0)
	end

	if state.noclip then
		for _, part in ipairs(char:GetDescendants()) do
			if part:IsA("BasePart") and part.CanCollide then
				part.CanCollide = false
			end
		end
	end
end)

----------------------------------------------------------------
-- Ragebot 실행 루프 (기본: 1타겟 / 0.005s, 복마어주자: 최대 7타겟 / 0.005s)
----------------------------------------------------------------
task.spawn(function()
	while true do
		if state.ragebot then
			local weaponType, shotCount, isMultiShot = inspectEquippedWeapon()
			if weaponType then
				local isDomainActive = isDomainExpanding
				if isDomainActive and isMultiShot then
					showMultiShotDomainAlert()
				end

				local origin = getAnchorPosition()
				if origin then
					local targets = collectNearestZombies(origin, state.ragebotMaxTargets)
					for _, z in ipairs(targets) do
						if isZombieAlive(z.obj) then
							local latestPos = getZombiePosition(z.obj) or z.pos
							fireShotAtTarget(weaponType, origin, latestPos, z.id, isMultiShot, shotCount, isDomainActive)
						else
							aliveTargetCache[z.obj] = nil
						end
					end
				end
			end
		end
		task.wait(state.ragebotDelay)
	end
end)

----------------------------------------------------------------
-- 로딩 애니메이션 ("Undefined Enhancement\nMade by J.DOYUN")
----------------------------------------------------------------
task.spawn(function()
	local blur = Instance.new("BlurEffect")
	blur.Size = 0
	blur.Parent = Lighting

	local loaderBg = Instance.new("Frame")
	loaderBg.Size = UDim2.fromScale(1, 1)
	loaderBg.BackgroundColor3 = Color3.fromRGB(8, 9, 14)
	loaderBg.BackgroundTransparency = 1
	loaderBg.ZIndex = 100
	loaderBg.Parent = screenGui

	local center = Instance.new("Frame")
	center.Size = UDim2.fromOffset(380, 196)
	center.AnchorPoint = Vector2.new(0.5, 0.5)
	center.Position = UDim2.fromScale(0.5, 0.5)
	center.BackgroundTransparency = 1
	center.ZIndex = 101
	center.Parent = loaderBg

	local ueDiamond = createDiamond(center, 66, COLORS.Accent, 102, 1)
	ueDiamond.Position = UDim2.new(0.5, 0, 0, 38)
	local ueGrad = Instance.new("UIGradient")
	ueGrad.Color = ColorSequence.new(COLORS.Accent, COLORS.Accent2)
	ueGrad.Rotation = 45
	ueGrad.Parent = ueDiamond

	local ueScale = Instance.new("UIScale")
	ueScale.Scale = 0.25
	ueScale.Parent = ueDiamond

	local ueLabel = Instance.new("TextLabel")
	ueLabel.Size = UDim2.fromScale(1.35, 1.35)
	ueLabel.AnchorPoint = Vector2.new(0.5, 0.5)
	ueLabel.Position = UDim2.fromScale(0.5, 0.5)
	ueLabel.Rotation = -45
	ueLabel.BackgroundTransparency = 1
	ueLabel.Text = "UE"
	ueLabel.Font = Enum.Font.GothamBlack
	ueLabel.TextSize = 24
	ueLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	ueLabel.TextTransparency = 1
	ueLabel.ZIndex = 103
	ueLabel.Parent = ueDiamond

	local loadTitle = Instance.new("TextLabel")
	loadTitle.Size = UDim2.new(1, 0, 0, 56)
	loadTitle.Position = UDim2.fromOffset(0, 92)
	loadTitle.BackgroundTransparency = 1
	loadTitle.Text = SCRIPT_NAME .. "\nMade by J.DOYUN"
	loadTitle.Font = Enum.Font.GothamBlack
	loadTitle.TextSize = 20
	loadTitle.TextColor3 = COLORS.Text
	loadTitle.TextTransparency = 1
	loadTitle.ZIndex = 102
	loadTitle.Parent = center

	local barTrack = Instance.new("Frame")
	barTrack.Size = UDim2.fromOffset(240, 5)
	barTrack.AnchorPoint = Vector2.new(0.5, 0)
	barTrack.Position = UDim2.new(0.5, 0, 0, 162)
	barTrack.BackgroundColor3 = Color3.fromRGB(32, 36, 52)
	barTrack.BackgroundTransparency = 1
	barTrack.BorderSizePixel = 0
	barTrack.ZIndex = 102
	barTrack.Parent = center
	addCorner(barTrack, 3)

	local barFill = Instance.new("Frame")
	barFill.Size = UDim2.fromScale(0, 1)
	barFill.BackgroundColor3 = COLORS.Accent
	barFill.BorderSizePixel = 0
	barFill.ZIndex = 103
	barFill.Parent = barTrack
	addCorner(barFill, 3)

	local barGrad = Instance.new("UIGradient")
	barGrad.Color = ColorSequence.new(COLORS.Accent, COLORS.Accent2)
	barGrad.Parent = barFill

	tween(blur, 0.5, { Size = 18 })
	tween(loaderBg, 0.45, { BackgroundTransparency = 0.12 })
	tween(ueDiamond, 0.4, { BackgroundTransparency = 0 })
	tween(ueLabel, 0.4, { TextTransparency = 0 })
	tween(ueScale, 0.5, { Scale = 1 }, Enum.EasingStyle.Quint)
	task.wait(0.25)
	tween(loadTitle, 0.5, { TextTransparency = 0 })
	tween(barTrack, 0.3, { BackgroundTransparency = 0 })

	tween(barFill, 1.35, { Size = UDim2.fromScale(1, 1) }, Enum.EasingStyle.Quart, Enum.EasingDirection.InOut)
	task.wait(1.5)

	tween(ueScale, 0.35, { Scale = 1.35 }, Enum.EasingStyle.Quint)
	tween(ueDiamond, 0.3, { BackgroundTransparency = 1 })
	tween(ueLabel, 0.3, { TextTransparency = 1 })
	tween(loadTitle, 0.3, { TextTransparency = 1 })
	tween(barTrack, 0.25, { BackgroundTransparency = 1 })
	tween(barFill, 0.25, { BackgroundTransparency = 1 })
	tween(blur, 0.45, { Size = 0 })
	local bgOut = tween(loaderBg, 0.45, { BackgroundTransparency = 1 })
	bgOut.Completed:Wait()

	loaderBg:Destroy()
	blur:Destroy()

	mainScale.Scale = 0.88
	mainFrame.Visible = true
	isUiVisible = true
	syncTopRightToggleVisual()
	tween(mainScale, 0.36, { Scale = 1 }, Enum.EasingStyle.Quint)
	task.wait(0.36)
	isLoadingFinished = true
end)
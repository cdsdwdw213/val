local function clearChildren(frame)
	for _, child in ipairs(frame:GetChildren()) do
		if child:IsA("GuiObject") then child:Destroy() end
	end
end

local function buildTab(tabId)
	if not ui.content then return end
	for _, conn in ipairs(ui.rowConnections) do
		pcall(function() conn:Disconnect() end)
	end
	table.clear(ui.rowConnections)
	clearChildren(ui.content)
	ui.status = nil
	local def
	for _, t in ipairs(TABS) do
		if t.id == tabId then def = t break end
	end
	if not def then return end
	local list = {}
	def.build(list)
	for _, row in ipairs(list) do
		if row.kind == "section" then makeSection(ui.content, row.label)
		elseif row.kind == "status" then makeStatus(ui.content)
		elseif row.kind == "toggle" then makeToggle(ui.content, row)
		elseif row.kind == "slider" then makeSlider(ui.content, row)
		elseif row.kind == "keybind" then makeKeybind(ui.content, row)
		elseif row.kind == "button" then makeButton(ui.content, row)
		end
	end
end

refreshRows = function() buildTab(ui.currentTab) end

local function switchTab(tabId)
	ui.currentTab = tabId
	for id, tab in pairs(ui.tabs) do
		local active = id == tabId
		tween(tab.bg, { BackgroundColor3 = active and Color3.fromRGB(52, 52, 60) or SIDEBAR })
		tab.label.TextColor3 = active and TXT_MAIN or TXT_DIM
	end
	buildTab(tabId)
end

local function buildUI()
	local parentGui = (gethui and safeCall(gethui)) or game:GetService("CoreGui")
	gui = Instance.new("ScreenGui")
	gui.Name = "xdayoungx"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 9999
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	if not safeCall(function() gui.Parent = parentGui return true end) then
		gui.Parent = LP:WaitForChild("PlayerGui")
	end

	local viewport = camera and camera.ViewportSize or Vector2.new(1920, 1080)
	local scale = math.clamp(viewport.Y / 900, 0.72, 1)
	local W, H = math.floor(560 * scale), math.floor(392 * scale)

	local root = Instance.new("Frame")
	root.Name = "window"
	root.Size = UDim2.fromOffset(W, H)
	root.Position = UDim2.new(0.5, 0, 0.5, 0)
	root.AnchorPoint = Vector2.new(0.5, 0.5)
	root.BackgroundColor3 = PANEL
	root.BackgroundTransparency = 0.04
	root.BorderSizePixel = 0
	root.ClipsDescendants = true
	root.Parent = gui
	corner(root, 14)
	stroke(root, STROKE, 0.86, 1)
	ui.root = root

	local titleBar = Instance.new("Frame")
	titleBar.Size = UDim2.new(1, 0, 0, 42)
	titleBar.BackgroundTransparency = 1
	titleBar.Parent = root

	local lightRow = Instance.new("Frame")
	lightRow.Size = UDim2.fromOffset(66, 14)
	lightRow.Position = UDim2.fromOffset(14, 14)
	lightRow.BackgroundTransparency = 1
	lightRow.Parent = titleBar

	local lights = {
		{ color = Color3.fromRGB(255, 95, 87), action = function() root.Visible = false end },
		{ color = Color3.fromRGB(254, 188, 46), action = function() ui.contentHolder.Visible = not ui.contentHolder.Visible end },
		{ color = Color3.fromRGB(40, 200, 64), action = function() root.Position = UDim2.new(0.5, 0, 0.5, 0) end },
	}
	for i, spec in ipairs(lights) do
		local dot = Instance.new("TextButton")
		dot.Size = UDim2.fromOffset(12, 12)
		dot.Position = UDim2.fromOffset((i - 1) * 18, 1)
		dot.BackgroundColor3 = spec.color
		dot.BorderSizePixel = 0
		dot.Text = ""
		dot.AutoButtonColor = false
		corner(dot, 6)
		dot.Parent = lightRow
		dot.MouseButton1Click:Connect(spec.action)
	end

	local title = label(titleBar, "xdayoungx", 12, TXT_DIM, Enum.TextXAlignment.Center)
	title.Size = UDim2.new(0, 120, 0, 42)
	title.Position = UDim2.new(0.5, -60, 0, 0)

	local badge = label(titleBar, "hub", 11, Color3.fromRGB(110, 110, 118), Enum.TextXAlignment.Right)
	badge.Size = UDim2.fromOffset(90, 42)
	badge.Position = UDim2.new(1, -100, 0, 0)

	local divider = Instance.new("Frame")
	divider.Size = UDim2.new(1, 0, 0, 1)
	divider.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	divider.BackgroundTransparency = 0.92
	divider.BorderSizePixel = 0
	divider.Parent = root

	local holder = Instance.new("Frame")
	holder.Name = "contentHolder"
	holder.Size = UDim2.new(1, 0, 1, -74)
	holder.Position = UDim2.fromOffset(0, 43)
	holder.BackgroundTransparency = 1
	holder.Parent = root
	ui.contentHolder = holder

	local sidebar = Instance.new("Frame")
	sidebar.Size = UDim2.new(0, math.floor(140 * scale), 1, 0)
	sidebar.BackgroundColor3 = SIDEBAR
	sidebar.BorderSizePixel = 0
	sidebar.Parent = holder

	local sidePad = Instance.new("UIPadding")
	sidePad.PaddingTop = UDim.new(0, 10)
	sidePad.PaddingLeft = UDim.new(0, 10)
	sidePad.PaddingRight = UDim.new(0, 10)
	sidePad.Parent = sidebar

	local sideList = Instance.new("UIListLayout")
	sideList.Padding = UDim.new(0, 4)
	sideList.SortOrder = Enum.SortOrder.LayoutOrder
	sideList.Parent = sidebar

	for i, tab in ipairs(TABS) do
		local item = Instance.new("TextButton")
		item.Size = UDim2.new(1, 0, 0, 32)
		item.BackgroundColor3 = SIDEBAR
		item.BorderSizePixel = 0
		item.AutoButtonColor = false
		item.Text = ""
		item.LayoutOrder = i
		corner(item, 8)
		item.Parent = sidebar

		local icon = label(item, tab.glyph, 13, TXT_DIM)
		icon.Size = UDim2.fromOffset(26, 32)
		icon.Position = UDim2.fromOffset(8, 0)

		local text = label(item, tab.title, 12, TXT_DIM)
		text.Size = UDim2.new(1, -44, 0, 32)
		text.Position = UDim2.fromOffset(32, 0)

		ui.tabs[tab.id] = { bg = item, label = text, icon = icon }
		item.MouseButton1Click:Connect(function() switchTab(tab.id) end)
	end

	local content = Instance.new("ScrollingFrame")
	content.Size = UDim2.new(1, -math.floor(140 * scale), 1, 0)
	content.Position = UDim2.new(0, math.floor(140 * scale), 0, 0)
	content.BackgroundTransparency = 1
	content.BorderSizePixel = 0
	content.ScrollBarThickness = 3
	content.ScrollBarImageColor3 = Color3.fromRGB(255, 255, 255)
	content.ScrollBarImageTransparency = 0.85
	content.CanvasSize = UDim2.new(0, 0, 0, 0)
	content.AutomaticCanvasSize = Enum.AutomaticSize.Y
	content.ScrollingDirection = Enum.ScrollingDirection.Y
	content.Parent = holder
	ui.content = content

	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 6)
	pad.PaddingBottom = UDim.new(0, 12)
	pad.PaddingLeft = UDim.new(0, 16)
	pad.PaddingRight = UDim.new(0, 14)
	pad.Parent = content

	local list = Instance.new("UIListLayout")
	list.Padding = UDim.new(0, 2)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = content

	local footer = Instance.new("Frame")
	footer.Size = UDim2.new(1, 0, 0, 32)
	footer.Position = UDim2.new(0, 0, 1, -32)
	footer.BackgroundTransparency = 1
	footer.Parent = root

	local leftFoot = label(footer, "ready", 10, TXT_DIM)
	leftFoot.Size = UDim2.fromOffset(120, 32)
	leftFoot.Position = UDim2.fromOffset(16, 0)

	local rightFoot = label(footer, "", 10, TXT_DIM, Enum.TextXAlignment.Right)
	rightFoot.Size = UDim2.fromOffset(140, 32)
	rightFoot.Position = UDim2.new(1, -156, 0, 0)
	ui.foot = rightFoot

	local dragging, dragStart, startAbs = false, nil, nil
	titleBar.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			dragging = true
			dragStart = UIS:GetMouseLocation()
			startAbs = root.AbsolutePosition
		end
	end)
	UIS.InputChanged:Connect(function(input)
		if dragging and input.UserInputType == Enum.UserInputType.MouseMovement then
			local delta = UIS:GetMouseLocation() - dragStart
			local size = root.AbsoluteSize
			root.Position = UDim2.fromOffset(startAbs.X + delta.X + size.X / 2, startAbs.Y + delta.Y + size.Y / 2)
		end
	end)
	UIS.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then dragging = false end
	end)

	switchTab("visual")
end

local connections = {}
local function track(conn)
	connections[#connections + 1] = conn
	return conn
end

function unload()
	if not state.loaded then return end
	state.loaded = false
	C.esp = false
	C.silent = false
	C.autofire = false
	renderESP()
	for char in pairs(ESP.entries) do releaseEntry(char) end
	for char in pairs(CHAMS) do clearChams(char) end
	if chamsFolder then pcall(function() chamsFolder:Destroy() end) end
	for _, conn in ipairs(connections) do pcall(function() conn:Disconnect() end) end
	if gui then pcall(function() gui:Destroy() end) end
end

local function hookKeybinds()
	track(UIS.InputBegan:Connect(function(input, gpe)
		if input.UserInputType ~= Enum.UserInputType.Keyboard then return end
		if input.KeyCode.Name == C.menuKey then
			if ui.root then ui.root.Visible = not ui.root.Visible end
			return
		end
		if input.KeyCode.Name == C.unloadKey then unload() return end
		if input.KeyCode == Enum.KeyCode.Insert and not gpe then
			C.esp = not C.esp
			if refreshRows then refreshRows() end
		end
	end))
end

local frames = 0
local fpsClock = 0
local dbgClock = 0

local function statusLine()
	return string.format("hook=%s  aim=%s  targets=%d  seen=%d  rewrote=%d",
		hookMode, Aim.ok and "on" or "off", stats.targets, stats.seen, stats.rewrote)
end

track(RunService.RenderStepped:Connect(function(dt)
	if not state.loaded then return end
	camera = workspace.CurrentCamera
	refreshLocal()
	frames = frames + 1
	fpsClock = fpsClock + dt
	if fpsClock >= 0.5 then
		state.fps = math.floor(frames / fpsClock + 0.5)
		frames = 0
		fpsClock = 0
		if ui.foot then ui.foot.Text = string.format("%d fps - %.1f ms", state.fps, dt * 1000) end
		if ui.status then ui.status.Text = statusLine() end
	end
	pcall(renderESP)
end))

track(RunService.Heartbeat:Connect(function(dt)
	if not state.loaded then return end
	pcall(autofireStep, dt)
	if not C.debug then return end
	dbgClock = dbgClock + dt
	if dbgClock >= 2 then
		dbgClock = 0
		print(string.format("[xdayoungx] %s - rage=%s esp=%s", statusLine(), tostring(C.silent), tostring(C.esp)))
	end
end))

pcall(installHook)
pcall(buildUI)
pcall(hookKeybinds)
print(string.format("[xdayoungx] merged ready | hook=%s | drawing=%s", hookMode, hasDrawing and "on" or "off"))
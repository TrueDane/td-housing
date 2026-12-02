local Freecam

local COLORS = {
	line = { r = 6, g = 182, b = 212, a = 220 },
	cursor = { r = 34, g = 197, b = 94, a = 255 },
	delete = { r = 239, g = 68, b = 68, a = 255 },
	edit = { r = 245, g = 158, b = 11, a = 255 },
}

local DEFAULT_HEIGHT = 2.8
local MAX_CURSOR_DISTANCE = 100.0
local POINT_PADDING = 0.05
local MIN_POINTS = 3

local state = {
	active = false,
	points = {},
	minZ = nil,
	maxZ = nil,
	cursor = nil,
	nearestIndex = nil,
	editIndex = nil,
	helpText = nil,
}

local function getFreecam()
	if not Freecam then
		Freecam = exports["fivem-freecam"]
	end

	return Freecam
end

local function notify(description, notificationType)
	TD.Notify({
		title = "TD-Housing",
		description = description,
		type = notificationType or "inform",
	})
end

local function rotationToDirection(rotation)
	local rx = math.rad(rotation.x)
	local rz = math.rad(rotation.z)

	return vector3(-math.sin(rz) * math.abs(math.cos(rx)), math.cos(rz) * math.abs(math.cos(rx)), math.sin(rx))
end

local function raycastFromCamera(distance)
	local origin = getFreecam():GetPosition()
	local direction = rotationToDirection(getFreecam():GetRotation())
	local destination = origin + direction * distance
	local ray = StartShapeTestRay(
		origin.x,
		origin.y,
		origin.z,
		destination.x,
		destination.y,
		destination.z,
		-1,
		PlayerPedId(),
		0
	)
	local _, hit, endCoords = GetShapeTestResult(ray)

	return hit == 1, endCoords, origin
end

local function polygonArea(points)
	if #points < 3 then
		return 0.0
	end

	local area = 0.0

	for index = 1, #points do
		local current = points[index]
		local nextPoint = points[(index % #points) + 1]
		area = area + (current.x * nextPoint.y - nextPoint.x * current.y)
	end

	return math.abs(area) * 0.5
end

local function currentZone()
	local points = {}
	for index, point in ipairs(state.points) do
		points[index] = { x = point.x, y = point.y, z = point.z }
	end
	return PropertyZones.Normalize({ points = points, minZ = state.minZ, maxZ = state.maxZ })
end

local function copyZone()
	local input = TD.Input({
		title = "Kopiér boligzone",
		rows = {
			{ name = "id", label = "Housing-id", type = "number", required = true, min = 1 },
			{ name = "x", label = "X-forskydning", type = "number", required = true, default = 0 },
			{ name = "y", label = "Y-forskydning", type = "number", required = true, default = 0 },
			{ name = "z", label = "Z-forskydning", type = "number", required = true, default = 0 },
		},
	})
	if not input then
		return
	end

	local property = Property.Get(tostring(input.id))
	local zone = property and property.propertyData.zone_data
	if type(zone) == "string" then
		local ok, decoded = pcall(json.decode, zone)
		zone = ok and decoded or nil
	end
	local shifted = PropertyZones.Offset(zone, tonumber(input.x), tonumber(input.y), tonumber(input.z))
	if not shifted then
		notify("Boligzonen kunne ikke kopieres.", "error")
		return
	end

	state.points = {}
	for index, point in ipairs(shifted.points) do
		state.points[index] = vector3(point.x, point.y, shifted.minZ)
	end
	state.minZ, state.maxZ = shifted.minZ, shifted.maxZ
	state.editIndex = nil
end

local function nearestPoint(coords)
	local nearest
	local nearestDistance

	for index = 1, #state.points do
		local point = state.points[index]
		local distance = math.sqrt((coords.x - point.x) ^ 2 + (coords.y - point.y) ^ 2)

		if distance <= POINT_PADDING and (not nearestDistance or distance < nearestDistance) then
			nearest = index
			nearestDistance = distance
		end
	end

	return nearest
end

local function drawGeometry()
	if #state.points == 0 then
		return
	end

	local floorZ, topZ = state.minZ, state.maxZ

	for _, triangle in ipairs(state.triangles or {}) do
		local a, b, c = triangle[1], triangle[2], triangle[3]
		DrawPoly(a.x, a.y, floorZ, b.x, b.y, floorZ, c.x, c.y, floorZ, 6, 182, 212, 30)
		DrawPoly(a.x, a.y, topZ, b.x, b.y, topZ, c.x, c.y, topZ, 6, 182, 212, 22)
	end

	for index = 1, #state.points do
		local pointA = state.points[index]
		local pointB = state.points[(index % #state.points) + 1]
		local color = state.editIndex == index and COLORS.edit or COLORS.line

		DrawLine(pointA.x, pointA.y, floorZ, pointB.x, pointB.y, floorZ, color.r, color.g, color.b, color.a)
		DrawLine(pointA.x, pointA.y, topZ, pointB.x, pointB.y, topZ, color.r, color.g, color.b, color.a)
		DrawLine(pointA.x, pointA.y, floorZ, pointA.x, pointA.y, topZ, color.r, color.g, color.b, color.a)
		DrawMarker(
			28,
			pointA.x,
			pointA.y,
			floorZ,
			0.0,
			0.0,
			0.0,
			0.0,
			0.0,
			0.0,
			0.04,
			0.04,
			0.04,
			color.r,
			color.g,
			color.b,
			220,
			false,
			true,
			2,
			false,
			nil,
			nil,
			false
		)
	end
end

local function setFreecam(enabled)
	getFreecam():SetActive(enabled)

	if enabled then
		getFreecam():SetKeyboardSetting("BASE_MOVE_MULTIPLIER", 0.1)
		getFreecam():SetKeyboardSetting("FAST_MOVE_MULTIPLIER", 2)
		getFreecam():SetKeyboardSetting("SLOW_MOVE_MULTIPLIER", 2)
		getFreecam():SetFov(45.0)
		return
	end

	getFreecam():SetKeyboardSetting("BASE_MOVE_MULTIPLIER", 5)
	getFreecam():SetKeyboardSetting("FAST_MOVE_MULTIPLIER", 10)
	getFreecam():SetKeyboardSetting("SLOW_MOVE_MULTIPLIER", 10)
end

local function updateHelpText()
	local zone = currentZone()
	state.triangles = zone and PropertyZones.PreviewTriangles(zone) or nil
	state.helpText = table.concat({
		"GRUNDOPMÅLING",
		"[C] Tilføj / slet punkt",
		"[K] Flyt punkt",
		"[ENTER] Gem",
		"[BACKSPACE] Annuller",
		"[SCROLL OP/NED] Hæv/sænk loft (10 cm)",
		"[SHIFT + SCROLL OP/NED] Hæv/sænk gulv (10 cm)",
		"[H] Indtast præcis gulv- og loftshøjde",
		"[X] Kopiér eksisterende boligzone",
		("Punkter: %s/%s"):format(#state.points, MIN_POINTS),
		("Areal: %.2f m²"):format(polygonArea(state.points)),
		state.minZ
				and ("Gulv %.2f · Loft %.2f · Højde %.2f m"):format(state.minZ, state.maxZ, state.maxZ - state.minZ)
			or "Sæt første punkt ved gulvet.",
	}, "~n~")
end

local function drawHelpText()
	if not state.helpText then
		return
	end

	BeginTextCommandDisplayHelp("STRING")
	AddTextComponentSubstringPlayerName(state.helpText)
	EndTextCommandDisplayHelp(0, false, false, -1)
end

local function resetState()
	state.active = false
	state.points = {}
	state.minZ, state.maxZ = nil, nil
	state.cursor = nil
	state.nearestIndex = nil
	state.editIndex = nil
	state.helpText = nil
end

local function finish(cancelled)
	local result = not cancelled and currentZone() or nil

	state.active = false
	setFreecam(false)
	FreezeEntityPosition(PlayerPedId(), false)

	return result
end

local function runEditor()
	resetState()
	state.active = true

	FreezeEntityPosition(PlayerPedId(), true)
	setFreecam(true)
	updateHelpText()

	while state.active do
		Wait(0)

		DisableControlAction(0, 200, true)
		DisableControlAction(0, 24, true)
		DisableControlAction(0, 25, true)
		DisableControlAction(0, 73, true)
		DisableControlAction(0, 74, true)
		DisableControlAction(0, 241, true)
		DisableControlAction(0, 242, true)

		local hit, coords, origin = raycastFromCamera(MAX_CURSOR_DISTANCE)
		state.cursor = hit and coords or nil
		state.nearestIndex = state.cursor and nearestPoint(state.cursor) or nil

		drawHelpText()

		if state.cursor then
			local cursorColor = state.nearestIndex and COLORS.delete or COLORS.cursor

			DrawLine(
				origin.x,
				origin.y,
				origin.z,
				state.cursor.x,
				state.cursor.y,
				state.cursor.z,
				cursorColor.r,
				cursorColor.g,
				cursorColor.b,
				cursorColor.a
			)
			DrawMarker(
				28,
				state.cursor.x,
				state.cursor.y,
				state.cursor.z,
				0.0,
				0.0,
				0.0,
				0.0,
				0.0,
				0.0,
				0.025,
				0.025,
				0.025,
				cursorColor.r,
				cursorColor.g,
				cursorColor.b,
				220,
				false,
				true,
				2,
				false,
				nil,
				nil,
				false
			)
		end

		drawGeometry()

		local up = IsDisabledControlJustPressed(0, 241)
		local down = IsDisabledControlJustPressed(0, 242)
		if state.minZ and (up or down) then
			local step = up and 0.1 or -0.1
			if IsControlPressed(0, 21) or IsDisabledControlPressed(0, 21) then
				state.minZ = math.max(state.maxZ - 100, math.min(state.minZ + step, state.maxZ - 0.1))
			else
				state.maxZ = math.min(state.minZ + 100, math.max(state.maxZ + step, state.minZ + 0.1))
			end
			updateHelpText()
		end

		if IsDisabledControlJustPressed(0, 74) and state.minZ then
			local input = TD.Input({
				title = "Zonehøjde",
				rows = {
					{ name = "floor", label = "Gulv (minZ)", type = "number", required = true, default = state.minZ },
					{ name = "ceiling", label = "Loft (maxZ)", type = "number", required = true, default = state.maxZ },
				},
			})
			if input then
				local floor, ceiling = tonumber(input.floor), tonumber(input.ceiling)
				if
					floor
					and ceiling
					and math.abs(floor) <= 12000
					and math.abs(ceiling) <= 12000
					and ceiling - floor >= 0.1
					and ceiling - floor <= 100
				then
					state.minZ, state.maxZ = floor, ceiling
					updateHelpText()
				else
					notify("Loftet skal være 0,10 til 100 m over gulvet.", "error")
				end
			end
		end

		if IsDisabledControlJustPressed(0, 73) then
			copyZone()
			updateHelpText()
		end

		if IsDisabledControlJustPressed(0, 26) and state.cursor then
			if state.editIndex then
				state.points[state.editIndex] = state.cursor
				state.editIndex = nil
			elseif state.nearestIndex then
				table.remove(state.points, state.nearestIndex)
			elseif #state.points < 64 then
				state.minZ = state.minZ or state.cursor.z
				state.maxZ = state.maxZ or state.minZ + DEFAULT_HEIGHT
				state.points[#state.points + 1] = state.cursor
			end
			if #state.points == 0 then
				state.minZ, state.maxZ = nil, nil
			end

			updateHelpText()
		end

		if IsDisabledControlJustPressed(0, 311) and state.nearestIndex then
			state.editIndex = state.nearestIndex
			notify("Flyt markøren og tryk C for at gemme punktets nye placering.", "inform")
		end

		if IsDisabledControlJustPressed(0, 191) then
			if #state.points < MIN_POINTS then
				notify(("Der skal være mindst %s punkter."):format(MIN_POINTS), "error")
			elseif not currentZone() then
				notify("Polygonen eller højden er ugyldig.", "error")
			else
				return finish(false)
			end
		end

		if IsDisabledControlJustPressed(0, 177) then
			return finish(true)
		end
	end
end

local editorBusy = false

local function startZoneCreator()
	if editorBusy then
		return nil, "EDITOR_BUSY"
	end

	if GetResourceState("fivem-freecam") ~= "started" then
		return nil, "FREECAM_NOT_STARTED"
	end

	editorBusy = true

	local ok, result = pcall(runEditor)

	if state.active then
		finish(true)
	end

	editorBusy = false

	if not ok then
		print(("[td_housing] Zone editor error: %s"):format(result))
		return nil, "EDITOR_ERROR"
	end

	return result
end

exports("StartPropertyZoneEditor", startZoneCreator)

AddEventHandler("onClientResourceStop", function(resource)
	if resource == GetCurrentResourceName() and state.active then
		finish(true)
	end
end)

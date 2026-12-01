local repository = TDHousing.PropertyRepository
local busy = false
local release = {
	__close = function()
		busy = false
	end,
}

local function number(value, lower, upper)
	return type(value) == "number" and value >= lower and value <= upper
end

local function integer(value, lower, upper)
	return number(value, lower, upper) and math.tointeger(value) ~= nil
end

local function point(value, limit)
	if type(value) ~= "table" then
		return nil
	end
	if
		not number(value.x, -limit, limit)
		or not number(value.y, -limit, limit)
		or not number(value.z, -limit, limit)
	then
		return nil
	end
	return { x = value.x, y = value.y, z = value.z }
end

local function vector(coords)
	return vector3(coords.x, coords.y, coords.z)
end

local function decode(value)
	if type(value) ~= "string" then
		return value
	end
	local ok, decoded = pcall(json.decode, value)
	return ok and decoded or nil
end

local function turn(a, b, c)
	return (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)
end

local function onSegment(a, b, c)
	return c.x >= math.min(a.x, b.x)
		and c.x <= math.max(a.x, b.x)
		and c.y >= math.min(a.y, b.y)
		and c.y <= math.max(a.y, b.y)
end

local function intersects(a, b, c, d)
	local abc, abd, cda, cdb = turn(a, b, c), turn(a, b, d), turn(c, d, a), turn(c, d, b)
	return (abc * abd < 0 and cda * cdb < 0)
		or (abc == 0 and onSegment(a, b, c))
		or (abd == 0 and onSegment(a, b, d))
		or (cda == 0 and onSegment(c, d, a))
		or (cdb == 0 and onSegment(c, d, b))
end

local function isSimple(points)
	local count = #points
	for index = 1, count do
		local first, second = points[index], points[index % count + 1]
		if first.x == second.x and first.y == second.y then
			return false
		end
		for other = index + 2, count do
			if
				(index ~= 1 or other ~= count)
				and intersects(first, second, points[other], points[other % count + 1])
			then
				return false
			end
		end
	end
	return true
end

local function normalizeZone(value)
	if type(value) ~= "table" or type(value.points) ~= "table" or #value.points < 3 or #value.points > 64 then
		return nil
	end

	if not number(value.thickness, 0.1, 200) then
		return nil
	end

	local points, vectors = {}, {}
	local minX, minY, minZ = math.huge, math.huge, math.huge
	local maxX, maxY, maxZ = -math.huge, -math.huge, -math.huge
	local area = 0

	for index = 1, #value.points do
		local coords = point(value.points[index], 12000)
		if not coords then
			return nil
		end

		points[index] = coords
		vectors[index] = vector(coords)
		minX, maxX = math.min(minX, coords.x), math.max(maxX, coords.x)
		minY, maxY = math.min(minY, coords.y), math.max(maxY, coords.y)
		minZ, maxZ = math.min(minZ, coords.z), math.max(maxZ, coords.z)
	end

	for index, coords in ipairs(points) do
		local nextPoint = points[index % #points + 1]
		area = area + coords.x * nextPoint.y - nextPoint.x * coords.y
	end

	if math.abs(area) < 1 then
		return nil
	end

	return { points = points, thickness = value.thickness },
		{
			minX = minX,
			minY = minY,
			minZ = minZ - value.thickness / 2,
			maxX = maxX,
			maxY = maxY,
			maxZ = maxZ + value.thickness / 2,
		},
		vectors
end

local function overlaps(a, b)
	return a.minX < b.maxX
		and b.minX < a.maxX
		and a.minY < b.maxY
		and b.minY < a.maxY
		and a.minZ < b.maxZ
		and b.minZ < a.maxZ
end

local function furniture(placement, object, label, kind, zone)
	if type(placement) ~= "table" then
		return nil
	end

	local position = point(placement.position, 12000)
	local rotation = point(placement.rotation, 360)
	if not position or not rotation or not zone:contains(vector(position)) then
		return nil
	end

	return {
		id = "rental_" .. kind,
		object = object,
		label = label,
		type = kind,
		position = position,
		rotation = rotation,
	}
end

local function normalizeDraft(value, reception)
	local zone, bounds, vectors = normalizeZone(value.zone)
	if
		not zone
		or zone.thickness > 10
		or bounds.maxX - bounds.minX > 80
		or bounds.maxY - bounds.minY > 80
		or bounds.maxZ - bounds.minZ > 12
		or not isSimple(zone.points)
	then
		return nil, "INVALID_ZONE"
	end

	local poly = lib.zones.poly({ points = vectors, thickness = zone.thickness })
	if poly:contains(reception) then
		return nil, "RECEPTION_INSIDE_ZONE"
	end

	local storage = furniture(value.storage, "v_res_tre_storagebox", "Lager", "storage", poly)
	local wardrobe = furniture(value.wardrobe, "v_res_tre_wardrobe", "Garderobe", "clothing", poly)
	if not storage or not wardrobe or not integer(value.slots, 1, 1000) or not integer(value.weight, 1, 10000000) then
		return nil, "INVALID_FURNITURE_OR_STORAGE"
	end

	if type(value.doors) ~= "table" or #value.doors < 1 or #value.doors > 16 then
		return nil, "INVALID_DOORS"
	end

	local doors = {}
	for index = 1, #value.doors do
		local door = value.doors[index]
		local coords = type(door) == "table" and point(door.coords, 12000)
		if
			not coords
			or not integer(door.model, -2147483648, 4294967295)
			or door.model == 0
			or not number(door.heading, 0, 360)
			or coords.x < bounds.minX - 2
			or coords.x > bounds.maxX + 2
			or coords.y < bounds.minY - 2
			or coords.y > bounds.maxY + 2
			or coords.z < bounds.minZ - 1
			or coords.z > bounds.maxZ + 1
		then
			return nil, "INVALID_DOOR"
		end
		for _, other in ipairs(doors) do
			local existing = other.coords
			local dx, dy, dz = coords.x - existing.x, coords.y - existing.y, coords.z - existing.z
			if dx * dx + dy * dy + dz * dz < 0.0225 then
				return nil, "DUPLICATE_DOOR"
			end
		end
		doors[index] = { coords = coords, model = door.model, heading = door.heading }
	end

	return {
		zone = zone,
		doors = doors,
		furnitures = { storage, wardrobe },
		storage = {
			enabled = true,
			rental_managed = true,
			maxPlacements = 1,
			slots = value.slots,
			maxWeight = value.weight,
		},
	},
		nil,
		bounds
end

local function available(bounds)
	for _, entry in ipairs(repository.GetRentalZones(0)) do
		local draft = decode(entry.rental_draft)
		local _, existing = normalizeZone(draft and draft.zone or decode(entry.zone_data))
		if existing and overlaps(bounds, existing) then
			return false
		end
	end
	return true
end

local function providerAvailable()
	return TD.HasCapability("doorlock", "ensureRestricted") and type(TD.Door.EnsureRestricted) == "function"
end

local function provision(unitKey, label, placement, reception)
	if
		type(unitKey) ~= "string"
		or #unitKey > 100
		or not unitKey:match("^[%w_%-]+:[%w_%-]+$")
		or type(label) ~= "string"
		or #label < 1
		or #label > 100
		or type(placement) ~= "table"
		or type(reception) ~= "vector3"
	then
		return nil, "INVALID_RENTAL"
	end

	if busy or not TDHousing.IsPropertyRegistryReady() then
		return nil, "HOUSING_BUSY"
	end

	busy = true
	local lock <close> = setmetatable({}, release)
	local row = repository.GetRentalDraft(unitKey)
	if row and row.rental_provisioning == 0 then
		return TDHousing.LoadProvisionedRental(row)
	end

	if not providerAvailable() then
		return nil, "RESTRICTED_DOOR_PROVISIONING_UNAVAILABLE"
	end

	if TD.Inventory.IsRestrictedStashReady() ~= true then
		return nil, "RESTRICTED_STORAGE_UNAVAILABLE"
	end

	local draft
	if row then
		draft = decode(row.rental_draft)
	else
		local err, bounds
		draft, err, bounds = normalizeDraft(placement, reception)
		if not draft then
			return nil, err
		end
		if not available(bounds) then
			return nil, "ZONE_OVERLAP"
		end

		-- Stable names and stored geometry allow retries after an ambiguous provider result.
		row = repository.ReserveRentalDraft(unitKey, label, json.encode(draft))
		draft = row and decode(row.rental_draft)
	end

	if not draft or not draft.doors then
		return nil, "INVALID_PERSISTED_DRAFT"
	end

	local id = row.property_id
	if row.rental_provisioning == 1 and not repository.ClaimRentalDraft(unitKey, id) then
		return nil, "RENTAL_CLAIM_FAILED"
	end

	for index, door in ipairs(draft.doors) do
		local ok, err = TD.Door.EnsureRestricted({
			name = ("ps_mloproperty%s_%s"):format(id, index),
			model = door.model,
			heading = door.heading,
			coords = door.coords,
		})
		if ok ~= true then
			return nil, err or "RESTRICTED_DOOR_PROVISIONING_FAILED"
		end
	end

	if not repository.PublishRentalDraft(unitKey, id, draft) then
		return nil, "RENTAL_PUBLISH_FAILED"
	end

	return TDHousing.LoadProvisionedRental(repository.GetRentalDraft(unitKey))
end

exports("ProvisionRental", function(...)
	if GetInvokingResource() ~= "td_rentals" then
		return nil, "FORBIDDEN"
	end
	return provision(...)
end)

exports("ValidateRentalPlacement", function(placement, reception)
	if GetInvokingResource() ~= "td_rentals" or type(placement) ~= "table" or type(reception) ~= "vector3" then
		return nil, "INVALID_RENTAL"
	end
	if not providerAvailable() then
		return nil, "RESTRICTED_DOOR_PROVISIONING_UNAVAILABLE"
	end
	local draft, err, bounds = normalizeDraft(placement, reception)
	if not draft then
		return nil, err
	end
	if not available(bounds) then
		return nil, "ZONE_OVERLAP"
	end
	return true,
		{
			zone = draft.zone,
			doors = draft.doors,
			storage = { position = draft.furnitures[1].position, rotation = draft.furnitures[1].rotation },
			wardrobe = { position = draft.furnitures[2].position, rotation = draft.furnitures[2].rotation },
			slots = draft.storage.slots,
			weight = draft.storage.maxWeight,
		}
end)

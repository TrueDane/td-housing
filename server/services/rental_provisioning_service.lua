local repository = TDHousing.PropertyRepository
local zoneService = TDHousing.PropertyZoneService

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
	local zone, minZ, maxZ = PropertyZones.Normalize(value.zone)
	if not zone then
		return nil, "INVALID_ZONE"
	end
	local bounds =
		{ minX = math.huge, maxX = -math.huge, minY = math.huge, maxY = -math.huge, minZ = minZ, maxZ = maxZ }
	local vectors = {}
	for index, coords in ipairs(zone.points) do
		vectors[index] = vector(coords)
		bounds.minX, bounds.maxX = math.min(bounds.minX, coords.x), math.max(bounds.maxX, coords.x)
		bounds.minY, bounds.maxY = math.min(bounds.minY, coords.y), math.max(bounds.maxY, coords.y)
	end
	if
		not zone
		or zone.thickness > 10
		or bounds.maxX - bounds.minX > 80
		or bounds.maxY - bounds.minY > 80
		or bounds.maxZ - bounds.minZ > 12
	then
		return nil, "INVALID_ZONE"
	end

	local poly = PropertyZones.HasBounds(zone)
			and {
				contains = function(_, coords)
					return PropertyZones.Contains(zone, coords)
				end,
			}
		or lib.zones.poly({ points = vectors, thickness = zone.thickness })
	if poly:contains(reception) then
		return nil, "RECEPTION_INSIDE_ZONE"
	end

	if not integer(value.slots, 1, 1000) or not integer(value.weight, 1, 10000000) then
		return nil, "INVALID_FURNITURE_OR_STORAGE"
	end
	local fixtures = {}
	if value.fixedFixtures ~= false then
		local storage = furniture(value.storage, "v_res_tre_storagebox", "Lager", "storage", poly)
		local wardrobe = furniture(value.wardrobe, "v_res_tre_wardrobe", "Garderobe", "clothing", poly)
		if not storage or not wardrobe then
			return nil, "INVALID_FURNITURE_OR_STORAGE"
		end
		fixtures = { storage, wardrobe }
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
			or not PropertyZones.ContainsXY(zone.points, coords, 2)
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
		furnitures = fixtures,
		storage = {
			enabled = true,
			rental_managed = true,
			rental_assignable = value.fixedFixtures == false or nil,
			maxPlacements = 1,
			slots = value.slots,
			maxWeight = value.weight,
		},
	}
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

	if not TDHousing.IsPropertyRegistryReady() then
		return nil, "HOUSING_BUSY"
	end

	local lock <close> = zoneService.BeginRegistration()
	if not lock then
		return nil, "HOUSING_BUSY"
	end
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
		local err
		draft, err = normalizeDraft(placement, reception)
		if not draft then
			return nil, err
		end
		if not zoneService.Available(draft.zone) then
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

local function validateRentalPlacement(placement, reception)
	if type(placement) ~= "table" or type(reception) ~= "vector3" then
		return nil, "INVALID_RENTAL"
	end
	if not providerAvailable() then
		return nil, "RESTRICTED_DOOR_PROVISIONING_UNAVAILABLE"
	end
	local draft, err = normalizeDraft(placement, reception)
	if not draft then
		return nil, err
	end
	if not zoneService.Available(draft.zone) then
		return nil, "ZONE_OVERLAP"
	end
	local clean = {
		zone = draft.zone,
		doors = draft.doors,
		slots = draft.storage.slots,
		weight = draft.storage.maxWeight,
	}
	if draft.storage.rental_assignable then
		clean.fixedFixtures = false
	else
		clean.storage = { position = draft.furnitures[1].position, rotation = draft.furnitures[1].rotation }
		clean.wardrobe = { position = draft.furnitures[2].position, rotation = draft.furnitures[2].rotation }
	end
	return true, clean
end

exports("ValidateRentalPlacement", function(...)
	if GetInvokingResource() ~= "td_rentals" then
		return nil, "INVALID_RENTAL"
	end
	return validateRentalPlacement(...)
end)

-- A single return value preserves failure details across Cfx function references.
exports("ExecuteRentalProvisioning", function(operation, ...)
	if GetInvokingResource() ~= "td_rentals" then
		return { ok = false, code = "FORBIDDEN" }
	end

	local capability = TDHousing.PropertyCapabilityService
	local result, detail
	if operation == "ValidateRentalPlacement" then
		result, detail = validateRentalPlacement(...)
	elseif operation == "ProvisionRental" then
		result, detail = provision(...)
	elseif operation == "ConfigureRental" then
		result, detail = capability.ConfigureRental(...)
	elseif operation == "ConfirmRentalVacant" then
		result, detail = capability.ConfirmRentalVacant(...)
	else
		return { ok = false, code = "INVALID_RENTAL_OPERATION" }
	end

	if result == nil or result == false then
		return { ok = false, code = detail or "HOUSING_OPERATION_FAILED" }
	end
	return { ok = true, value = result, data = detail }
end)

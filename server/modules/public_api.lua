local PropertyCapabilityService = TDHousing.PropertyCapabilityService
local PropertyMutationService = TDHousing.PropertyMutationService
local PropertyRepository = TDHousing.PropertyRepository
local OwnershipService = TDHousing.OwnershipService

local function copySettings(propertyData)
	if type(propertyData) ~= "table" then
		return nil
	end

	if propertyData.settings then
		return propertyData.settings
	end

	if propertyData.furnitureMode or propertyData.storage or propertyData.wardrobe then
		return {
			furnitureMode = propertyData.furnitureMode,
			storage = propertyData.storage,
			wardrobe = propertyData.wardrobe,
		}
	end

	return nil
end

local function normalizeIdentifier(identifier)
	if type(identifier) ~= "string" then
		return nil
	end

	identifier = identifier:match("^%s*(.-)%s*$")

	if identifier == "" then
		return nil
	end

	return identifier
end

exports("RegisterProperty", function(propertyData, preventEnter, playerSource)
	if type(propertyData) ~= "table" then
		return nil, "INVALID_PROPERTY_DATA"
	end

	local settings = copySettings(propertyData)
	local propertyId, creationError = RegisterProperty(propertyData, preventEnter, playerSource)

	if not propertyId then
		return nil, creationError or "PROPERTY_CREATE_FAILED"
	end

	if settings then
		local success, errorCode = PropertyCapabilityService.ApplySettings(propertyId, settings)

		if not success then
			return nil, errorCode or "PROPERTY_SETTINGS_FAILED"
		end
	end

	return tostring(propertyId)
end)

exports("SetOwner", function(propertyId, identifier)
	return OwnershipService.SetOwner(propertyId, identifier)
end)

exports("GetProperty", function(propertyId)
	local property = Property.Get(propertyId)

	return property and property.propertyData or nil
end)

exports("GetOwnedProperties", function(identifier)
	identifier = normalizeIdentifier(identifier)

	if not identifier then
		return nil, "INVALID_IDENTIFIER"
	end

	return PropertyRepository.GetOwnedByIdentifier(identifier)
end)

local function copyMapCoordinates(coords)
	local coordsType = type(coords)
	if coordsType ~= "table" and coordsType ~= "vector3" and coordsType ~= "vector4" then
		return nil
	end

	local x, y = tonumber(coords.x), tonumber(coords.y)
	if not x or not y or not (math.abs(x) <= 10000 and math.abs(y) <= 10000) then
		return nil
	end

	local z = tonumber(coords.z)
	return { x = x, y = y, z = z and math.abs(z) <= 10000 and z or 0 }
end

local function resolveRegistryEntrance(entry)
	local apartments = Config and Config.Apartments
	local apartment = apartments and apartments[entry.apartment]
	if apartment then
		return copyMapCoordinates(apartment.door)
	end

	local metadata = entry.door_data
	if type(metadata) == "string" then
		local ok, decoded = pcall(json.decode, metadata)
		metadata = ok and decoded or nil
	end

	-- The property stores only the MLO door count. The provider owns the coordinates.
	local doorCount = type(metadata) == "table" and math.tointeger(tonumber(metadata.count))
	if not doorCount or doorCount < 1 then
		return nil
	end

	local door = TD.Door.Get(("ps_mloproperty%s_1"):format(entry.property_id))
	local data = door and door.raw
	if type(data) ~= "table" then
		return nil
	end

	local leaf = type(data.doors) == "table" and data.doors[1]
	return copyMapCoordinates(data.objCoords)
		or copyMapCoordinates(data.coords)
		or (type(leaf) == "table" and (copyMapCoordinates(leaf.coords) or copyMapCoordinates(leaf.objCoords)))
end

-- Server-only registry view with no owner identifiers or access details.
exports("GetPropertyMapEntries", function()
	local entries = PropertyRepository.GetMapEntries()
	for _, entry in ipairs(entries) do
		local coords = resolveRegistryEntrance(entry)
		if coords then
			entry.door_data = json.encode(coords)
		end
	end
	return entries
end)

-- Server-only owner registry for authorized product integrations.
exports("GetPropertyOwnerEntries", function()
	return PropertyRepository.GetOwnerRegistryEntries()
end)

exports("UpdateShell", function(propertyId, shell)
	return PropertyMutationService.UpdateShell(propertyId, shell)
end)

exports("UpdateGarage", function(propertyId, garage)
	return PropertyMutationService.UpdateGarage(propertyId, garage)
end)

exports("UpdateImages", function(propertyId, images)
	return PropertyMutationService.UpdateImages(propertyId, images)
end)

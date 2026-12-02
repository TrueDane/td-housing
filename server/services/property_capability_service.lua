TDHousing = TDHousing or {}
TDHousing.PropertyCapabilityService = TDHousing.PropertyCapabilityService or {}

local PropertyCapabilityService = TDHousing.PropertyCapabilityService
local PropertyCapabilities = TDHousing.PropertyCapabilities
local PropertyRepository = TDHousing.PropertyRepository

local legacyPropertyNew = Property.new
local legacyPlayerEnter = Property.PlayerEnter
local legacyRemoveFromDoorbellPool = Property.RemoveFromDoorbellPool
local legacyStartRaid = Property.StartRaid
local legacyAddMloDoorsAccess = Property.addMloDoorsAccess
local legacyRemoveMloDoorsAccess = Property.removeMloDoorsAccess
local legacyUpdateHasAccess = Property.UpdateHas_access

local entryAuthorizations = {}
local catalog = {}

local function notify(source, description, notificationType)
	if not source or source <= 0 then
		return
	end

	TD.Notify(source, {
		title = "TD-Housing",
		description = description,
		type = notificationType or "inform",
	})
end

local function isServerInvocation()
	local eventSource = tonumber(source)

	return not eventSource or eventSource <= 0 or eventSource == 65535
end

local function getIdentifier(playerSource)
	if not playerSource then
		return nil
	end

	return TD.Player.GetIdentifier(tonumber(playerSource))
end

local function getJobState(playerSource)
	local job = TD.Player.GetJob(playerSource)

	if type(job) ~= "table" then
		return nil, false, 0
	end

	local grade = job.grade

	if type(grade) == "table" then
		grade = grade.level or grade.grade
	end

	return job.name, job.is_on_duty == true or job.onduty == true or job.onDuty == true, tonumber(grade) or 0
end

local function authorizeEntry(propertyId, playerSource, durationSeconds)
	propertyId = tostring(propertyId)
	playerSource = tonumber(playerSource)

	if not playerSource then
		return
	end

	entryAuthorizations[propertyId] = entryAuthorizations[propertyId] or {}
	entryAuthorizations[propertyId][playerSource] = os.time() + (durationSeconds or 10)
end

local function consumeEntryAuthorization(propertyId, playerSource)
	local propertyAuthorizations = entryAuthorizations[tostring(propertyId)]

	if not propertyAuthorizations then
		return false
	end

	playerSource = tonumber(playerSource)
	local expiresAt = propertyAuthorizations[playerSource]

	if not expiresAt then
		return false
	end

	propertyAuthorizations[playerSource] = nil

	return expiresAt >= os.time()
end

local function canEnterTemporarily(property, playerSource)
	if consumeEntryAuthorization(property.property_id, playerSource) then
		return true
	end

	local jobName, onDuty, grade = getJobState(playerSource)

	if property.raiding and PoliceJobs[jobName] and onDuty and grade >= Config.MinGradeToRaid then
		return true
	end

	if not property.propertyData.owner and RealtorJobs[jobName] and onDuty then
		return true
	end

	return false
end

local function decodeRow(propertyData, row)
	if not row then
		return PropertyCapabilities.Normalize(propertyData)
	end

	propertyData.owner = row.owner_citizenid or propertyData.owner
	propertyData.has_access = row.has_access or propertyData.has_access
	propertyData.access_data = row.access_data
	propertyData.furniture_mode = row.furniture_mode
	propertyData.storage_data = row.storage_data
	propertyData.wardrobe_data = row.wardrobe_data

	return PropertyCapabilities.Normalize(propertyData)
end

local function hydrateProperty(propertyData)
	if not propertyData or not propertyData.property_id then
		return PropertyCapabilities.Normalize(propertyData)
	end

	local success, row = pcall(PropertyRepository.GetCapabilities, propertyData.property_id)

	if not success then
		return PropertyCapabilities.Normalize(propertyData)
	end

	return decodeRow(propertyData, row)
end

local function buildCatalog()
	catalog = {}

	for categoryIndex = 1, #Config.Furnitures do
		local category = Config.Furnitures[categoryIndex]

		for itemIndex = 1, #(category.items or {}) do
			local item = category.items[itemIndex]

			if type(item.object) == "string" and item.object ~= "" then
				local key = ("%s:%s"):format(item.object, item.type or "")

				if not catalog[key] then
					catalog[key] = {
						object = item.object,
						label = item.label or item.object,
						type = item.type,
						price = math.max(0, math.floor(tonumber(item.price) or 0)),
					}
				end
			end
		end
	end
end

local function getCatalogItem(object, itemType)
	if type(object) ~= "string" then
		return nil
	end

	return catalog[("%s:%s"):format(object, itemType or "")]
end

function PropertyCapabilityService.GetCatalogItem(object, itemType)
	return getCatalogItem(object, itemType)
end

local function finiteNumber(value)
	value = tonumber(value)

	if not value or value ~= value or value == math.huge or value == -math.huge then
		return nil
	end

	return value
end

local function normalizeVector(value)
	if type(value) ~= "table" then
		return nil
	end

	local x = finiteNumber(value.x)
	local y = finiteNumber(value.y)
	local z = finiteNumber(value.z)

	if not x or not y or not z then
		return nil
	end

	return {
		x = math.floor(x * 10000) / 10000,
		y = math.floor(y * 10000) / 10000,
		z = math.floor(z * 10000) / 10000,
	}
end

local function legacyStorageStashId(propertyId, furnitureIndex, furnitureId)
	local baseId = ("property_%s"):format(propertyId)

	if furnitureIndex == 1 then
		return baseId
	end

	return ("%s%s"):format(baseId, furnitureId)
end

local function ensureStorageStashIds(propertyData)
	local changed = false

	for index = 1, #(propertyData.furnitures or {}) do
		local furniture = propertyData.furnitures[index]

		if type(furniture) == "table" and furniture.type == "storage" then
			if type(furniture.stash_id) ~= "string" or furniture.stash_id == "" then
				furniture.stash_id = legacyStorageStashId(propertyData.property_id, index, furniture.id)
				changed = true
			end
		end
	end

	return changed
end

local function hasStorageFurniture(property)
	for index = 1, #property.propertyData.furnitures do
		if property.propertyData.furnitures[index].type == "storage" then
			return true
		end
	end

	return false
end

local function storageStashId(property, furnitureId)
	for index = 1, #property.propertyData.furnitures do
		local furniture = property.propertyData.furnitures[index]

		if furniture.type == "storage" and tostring(furniture.id) == tostring(furnitureId) then
			if type(furniture.stash_id) == "string" and furniture.stash_id ~= "" then
				return furniture.stash_id
			end

			return legacyStorageStashId(property.property_id, index, furniture.id)
		end
	end

	return nil
end

local function registerStorage(property, furniture)
	local stashId = storageStashId(property, furniture.id)

	if not stashId then
		return false
	end

	local storage = PropertyCapabilities.GetStorageConfig(property.propertyData)
	local label = property.propertyData.street
		or property.propertyData.apartment
		or ("Property #%s"):format(property.property_id)

	return TD.Inventory.RegisterStash(stashId, {
		label = ("Property: %s"):format(label),
		slots = storage.slots,
		max_weight = storage.maxWeight,
	}) == true
end

local function syncCapabilities(property)
	local data = PropertyCapabilities.Normalize(property.propertyData)
	local legacyAccess = PropertyCapabilities.BuildLegacyAccess(data)

	property.propertyData.has_access = legacyAccess

	local updated = PropertyRepository.UpdateCapabilities(property.property_id, {
		accessData = data.access_data,
		legacyAccess = legacyAccess,
		furnitureMode = data.furniture_mode,
		storage = data.storage_data,
		wardrobe = data.wardrobe_data,
	})

	if updated then
		TriggerClientEvent("td_housing:client:updateCapabilities", -1, property.property_id, {
			access_data = data.access_data,
			furniture_mode = data.furniture_mode,
			storage_data = data.storage_data,
			wardrobe_data = data.wardrobe_data,
			has_access = legacyAccess,
		})
		TriggerClientEvent(
			"ps-housing:client:updateProperty",
			-1,
			"UpdateHas_access",
			property.property_id,
			legacyAccess
		)
	end

	return updated and true or false
end

local function actorCanManageAccess(property)
	if property.propertyData.storage_data and property.propertyData.storage_data.rental_managed then
		return false
	end

	if isServerInvocation() then
		return true
	end

	return PropertyCapabilities.CanManageAccess(property.propertyData, getIdentifier(source))
end

local function findFurniture(property, furnitureId)
	for index = 1, #property.propertyData.furnitures do
		local furniture = property.propertyData.furnitures[index]

		if tostring(furniture.id) == tostring(furnitureId) then
			return furniture, index
		end
	end

	return nil
end

local function persistFurniture(property)
	local updated = PropertyRepository.UpdateFurniture(property.property_id, property.propertyData.furnitures)

	if not updated then
		return false
	end

	for playerSource in pairs(property.playersInside) do
		TriggerClientEvent(
			"ps-housing:client:updateFurniture",
			tonumber(playerSource),
			property.property_id,
			property.propertyData.furnitures
		)
	end

	return true
end

local function canPlaceCart(property, identifier, items)
	if not PropertyCapabilities.CanManageFeatures(property.propertyData, identifier) then
		return nil, "PROPERTY_MANAGE_FORBIDDEN"
	end

	local pendingCounts = {
		storage = 0,
		clothing = 0,
	}

	for index = 1, #items do
		local item = items[index]
		local catalogItem = getCatalogItem(item.object, item.type)

		if not catalogItem then
			return nil, "INVALID_FURNITURE_ITEM"
		end

		local itemType = catalogItem.type

		if PropertyCapabilities.IsSystemFurnitureType(itemType) then
			local limit = PropertyCapabilities.GetPlacementLimit(property.propertyData, itemType)
			local existing = PropertyCapabilities.CountFurnitureType(property.propertyData, itemType)
			local pending = pendingCounts[itemType] or 0

			if limit <= 0 or existing + pending >= limit then
				return nil, itemType == "storage" and "STORAGE_LIMIT_REACHED" or "WARDROBE_LIMIT_REACHED"
			end

			pendingCounts[itemType] = pending + 1
		else
			local allowed, errorCode = PropertyCapabilities.CanPlaceItem(property.propertyData, identifier, itemType)

			if not allowed then
				return nil, errorCode
			end
		end
	end

	return true
end

buildCatalog()

Property.new = function(self, propertyData)
	propertyData = hydrateProperty(propertyData)

	local storageIdsChanged = ensureStorageStashIds(propertyData)
	local inventoryProvider = Framework[Config.Inventory]
	local originalRegisterInventory = inventoryProvider and inventoryProvider.RegisterInventory
	local storageFurnitures = {}
	local storageRegistrationIndex = 0

	for index = 1, #propertyData.furnitures do
		if propertyData.furnitures[index].type == "storage" then
			storageFurnitures[#storageFurnitures + 1] = propertyData.furnitures[index]
		end
	end

	if originalRegisterInventory then
		inventoryProvider.RegisterInventory = function(stash, label)
			if propertyData.storage_data and propertyData.storage_data.rental_managed then
				return true
			end

			storageRegistrationIndex = storageRegistrationIndex + 1
			local furniture = storageFurnitures[storageRegistrationIndex]
			local stableStashId = furniture and furniture.stash_id or stash

			return originalRegisterInventory(stableStashId, label, PropertyCapabilities.GetStorageConfig(propertyData))
		end
	end

	local success, instance = pcall(legacyPropertyNew, self, propertyData)

	if originalRegisterInventory then
		inventoryProvider.RegisterInventory = originalRegisterInventory
	end

	if not success then
		error(instance)
	end

	if storageIdsChanged then
		PropertyRepository.UpdateFurniture(propertyData.property_id, propertyData.furnitures)
	end

	return instance
end

Property.CheckForAccess = function(self, identifier)
	return PropertyCapabilities.HasDoorAccess(self.propertyData, identifier)
end

Property.PlayerEnter = function(self, playerSource)
	local identifier = getIdentifier(playerSource)
	local rentalStorage = self.propertyData.storage_data
	if
		rentalStorage
		and rentalStorage.rental_managed
		and (self.rentalUpdating or not PropertyCapabilities.HasDoorAccess(self.propertyData, identifier))
	then
		return false
	end

	if
		not PropertyCapabilities.HasDoorAccess(self.propertyData, identifier)
		and not canEnterTemporarily(self, playerSource)
	then
		return false
	end

	legacyPlayerEnter(self, playerSource)
	return true
end

Property.RemoveFromDoorbellPool = function(self, playerSource)
	if self.playersDoorbell[tostring(playerSource)] then
		authorizeEntry(self.property_id, playerSource, 10)
	end

	return legacyRemoveFromDoorbellPool(self, playerSource)
end

Property.StartRaid = function(self, playerSource)
	if playerSource then
		authorizeEntry(self.property_id, playerSource, 10)
	end

	return legacyStartRaid(self)
end

Property.addMloDoorsAccess = function(self, identifier)
	if not actorCanManageAccess(self) then
		return false
	end

	legacyAddMloDoorsAccess(self, identifier)
	return true
end

Property.removeMloDoorsAccess = function(self, identifier)
	if not actorCanManageAccess(self) then
		return false
	end

	legacyRemoveMloDoorsAccess(self, identifier)
	return true
end

Property.UpdateHas_access = function(self, access)
	if not actorCanManageAccess(self) then
		return false
	end

	legacyUpdateHasAccess(self, access)

	local existingRoles = {}

	for index = 1, #self.propertyData.access_data do
		local entry = self.propertyData.access_data[index]
		existingRoles[entry.identifier] = entry.role
	end

	local normalizedAccess = {}

	for index = 1, #(access or {}) do
		local identifier = access[index]

		if type(identifier) == "string" and identifier ~= "" then
			normalizedAccess[#normalizedAccess + 1] = {
				identifier = identifier,
				role = existingRoles[identifier] or PropertyCapabilities.AccessRole.GUEST,
			}
		end
	end

	self.propertyData.access_data = normalizedAccess
	PropertyRepository.UpdateAccess(self.property_id, normalizedAccess, access or {})
	TriggerClientEvent("td_housing:client:updateCapabilities", -1, self.property_id, {
		access_data = normalizedAccess,
		has_access = access or {},
	})

	return true
end

function PropertyCapabilityService.GetCapabilities(propertyId, playerSource)
	local property = Property.Get(propertyId)

	if not property then
		return nil, "PROPERTY_NOT_FOUND"
	end

	local identifier = playerSource and getIdentifier(playerSource) or nil
	local data = PropertyCapabilities.Normalize(property.propertyData)

	return {
		propertyId = tostring(property.property_id),
		role = PropertyCapabilities.GetAccessRole(data, identifier),
		furnitureMode = data.furniture_mode,
		storage = data.storage_data,
		wardrobe = data.wardrobe_data,
	}
end

function PropertyCapabilityService.ApplySettings(propertyId, settings)
	local property = Property.Get(propertyId)

	if not property then
		return nil, "PROPERTY_NOT_FOUND"
	end

	if property.propertyData.storage_data and property.propertyData.storage_data.rental_managed then
		return nil, "PROPERTY_MANAGED_BY_RENTALS"
	end

	if type(settings) ~= "table" then
		return nil, "INVALID_SETTINGS"
	end

	local data = property.propertyData

	if settings.furnitureMode ~= nil then
		data.furniture_mode = settings.furnitureMode
	end

	if settings.storage ~= nil then
		data.storage_data = settings.storage
	end

	if settings.wardrobe ~= nil then
		data.wardrobe_data = settings.wardrobe
	end

	PropertyCapabilities.Normalize(data)

	if not syncCapabilities(property) then
		return nil, "SETTINGS_UPDATE_FAILED"
	end

	return true
end

function PropertyCapabilityService.GrantAccess(propertyId, identifier, role)
	local property = Property.Get(propertyId)

	if not property then
		return nil, "PROPERTY_NOT_FOUND"
	end

	if property.propertyData.storage_data and property.propertyData.storage_data.rental_managed then
		return nil, "PROPERTY_MANAGED_BY_RENTALS"
	end

	if type(identifier) ~= "string" or identifier == "" then
		return nil, "INVALID_IDENTIFIER"
	end

	if role ~= PropertyCapabilities.AccessRole.RESIDENT and role ~= PropertyCapabilities.AccessRole.GUEST then
		return nil, "INVALID_ACCESS_ROLE"
	end

	local accessData = property.propertyData.access_data
	local found = false

	for index = 1, #accessData do
		if accessData[index].identifier == identifier then
			accessData[index].role = role
			found = true
			break
		end
	end

	if not found then
		accessData[#accessData + 1] = {
			identifier = identifier,
			role = role,
		}
	end

	property.propertyData.access_data = accessData

	if not syncCapabilities(property) then
		return nil, "ACCESS_UPDATE_FAILED"
	end

	if property.propertyData.shell == "mlo" then
		legacyAddMloDoorsAccess(property, identifier)
	end

	return true
end

function PropertyCapabilityService.RevokeAccess(propertyId, identifier)
	local property = Property.Get(propertyId)

	if not property then
		return nil, "PROPERTY_NOT_FOUND"
	end

	if property.propertyData.storage_data and property.propertyData.storage_data.rental_managed then
		return nil, "PROPERTY_MANAGED_BY_RENTALS"
	end

	local accessData = property.propertyData.access_data
	local removed = false

	for index = #accessData, 1, -1 do
		if accessData[index].identifier == identifier then
			table.remove(accessData, index)
			removed = true
		end
	end

	if not removed then
		return true
	end

	property.propertyData.access_data = accessData

	if not syncCapabilities(property) then
		return nil, "ACCESS_UPDATE_FAILED"
	end

	if property.propertyData.shell == "mlo" then
		legacyRemoveMloDoorsAccess(property, identifier)
	end

	return true
end

local function rentalStashId(contractId)
	if type(contractId) == "string" and contractId:match("^[1-9]%d*$") and #contractId <= 20 then
		return "rental_" .. contractId
	end
end

local function rentalProperty(propertyId)
	local property = Property.Get(propertyId)

	if not property or property.propertyData.shell ~= "mlo" then
		return nil
	end

	local owner = property.propertyData.owner
	if owner and owner ~= "" then
		return nil
	end

	return property
end

local rentalUnlock = {
	__close = function(property)
		property.value.rentalUpdating = nil
	end,
}

local function beginRentalUpdate(property)
	if property.rentalUpdating then
		return nil
	end

	property.rentalUpdating = true
	return setmetatable({ value = property }, rentalUnlock)
end

local rentalZones = setmetatable({}, { __mode = "k" })

local function rentalZone(property)
	local zone = property.propertyData.zone_data
	if type(zone) == "string" then
		zone = json.decode(zone)
	end

	if
		type(zone) ~= "table"
		or type(zone.points) ~= "table"
		or #zone.points < 3
		or type(zone.thickness) ~= "number"
		or zone.thickness <= 0
	then
		return nil
	end

	local points = {}
	for index, point in ipairs(zone.points) do
		if not tonumber(point.x) or not tonumber(point.y) or not tonumber(point.z) then
			return nil
		end

		points[index] = vector3(tonumber(point.x), tonumber(point.y), tonumber(point.z))
	end

	if PropertyZones and PropertyZones.HasBounds(zone) then
		return {
			contains = function(_, coords)
				return PropertyZones.Contains(zone, coords)
			end,
		}
	end
	return lib.zones.poly({ points = points, thickness = zone.thickness })
end

function PropertyCapabilityService.ConfigureRental(propertyId, settings)
	local property = rentalProperty(propertyId)
	if not property or type(settings) ~= "table" then
		return nil, "RENTAL_CONFIGURATION_UNAVAILABLE"
	end

	local ready, errorCode = TD.Inventory.IsRestrictedStashReady()
	if ready ~= true then
		return nil, errorCode or "RENTAL_STORAGE_UNAVAILABLE"
	end

	local lock <close> = beginRentalUpdate(property)
	if not lock then
		return nil, "RENTAL_UPDATE_BUSY"
	end

	local data = property.propertyData
	local storageCount = 0
	for index = 1, #data.furnitures do
		local furniture = data.furnitures[index]
		if furniture.type == "storage" then
			storageCount = storageCount + 1
			if
				not data.storage_data.rental_managed
				and TD.Inventory.IsEmpty(storageStashId(property, furniture.id)) ~= true
			then
				return nil, "LEGACY_RENTAL_STORAGE_REQUIRES_RECONCILIATION"
			end
		end
	end

	if
		(not data.storage_data.rental_assignable and storageCount ~= 1)
		or not data.door_data
		or not math.tointeger(data.door_data.count)
		or data.door_data.count < 1
		or data.apartment and data.apartment ~= ""
	then
		return nil, "RENTAL_REQUIRES_STORAGE_AND_DOORS"
	end

	if not rentalZones[property] then
		rentalZones[property] = rentalZone(property)
		if not rentalZones[property] then
			return nil, "RENTAL_REQUIRES_MLO_ZONE"
		end
	end

	local storage = data.storage_data
	storage.rental_managed = true
	storage.enabled = true
	storage.slots = settings.slots
	storage.maxWeight = settings.max_weight
	storage.maxPlacements = 1
	data.wardrobe_data = { enabled = true, maxPlacements = 1 }
	data.furniture_mode = "fixed"

	return syncCapabilities(property)
end

local function evictRemovedPlayers(property, allowed, exit)
	local relocated = {}
	for _, player in ipairs(GetPlayers()) do
		local sourceId = tonumber(player)
		local identifier = getIdentifier(sourceId)
		local ped = GetPlayerPed(sourceId)
		local inside = property.playersInside[player]
		local inRoom = ped ~= 0
			and GetPlayerRoutingBucket(sourceId) == 0
			and rentalZones[property]:contains(GetEntityCoords(ped))

		if identifier and not allowed[identifier] and (inside or inRoom) then
			if TD.HasCapability("framework", "getMetadata") and TD.HasCapability("framework", "setMetadata") then
				local metadata = TD.Player.GetMetadata(sourceId, "inside")
				if type(metadata) == "table" and tostring(metadata.property_id) == tostring(property.property_id) then
					metadata.property_id = nil
					TD.Player.SetMetadata(sourceId, "inside", metadata)
				end
			end

			if getIdentifier(sourceId) == identifier and GetPlayerPed(sourceId) == ped then
				if inRoom and rentalZones[property]:contains(GetEntityCoords(ped)) then
					SetEntityCoords(ped, exit.x, exit.y, exit.z, false, false, false, false)
					relocated[sourceId] = identifier
				end

				TriggerClientEvent("td_housing:client:rentalAccessRevoked", sourceId, property.property_id)
				if inside then
					property:PlayerLeave(sourceId)
				end
			end
		end
	end

	if next(relocated) then
		Wait(50)
	end

	for sourceId, identifier in pairs(relocated) do
		local ped = GetPlayerPed(sourceId)
		if
			ped ~= 0
			and getIdentifier(sourceId) == identifier
			and GetPlayerRoutingBucket(sourceId) == 0
			and rentalZones[property]:contains(GetEntityCoords(ped))
		then
			return false
		end
	end

	return true
end

function PropertyCapabilityService.SyncRental(propertyId, contractId, tenant, guests, exit, furnitureAllowed)
	local property = rentalProperty(propertyId)
	local stashId = rentalStashId(contractId)
	if
		not property
		or not rentalZones[property]
		or not stashId
		or type(guests) ~= "table"
		or #guests > 63
		or type(exit) ~= "vector3"
		or rentalZones[property]:contains(exit)
	then
		return nil, "INVALID_RENTAL"
	end

	local lock <close> = beginRentalUpdate(property)
	if not lock then
		return nil, "RENTAL_UPDATE_BUSY"
	end

	local data = property.propertyData
	local storage = data.storage_data
	if
		not storage.rental_managed
		or (storage.rental_contract and storage.rental_contract ~= contractId)
		or (storage.rental_closing and tenant)
	then
		return nil, "RENTAL_CONTRACT_CONFLICT"
	end

	local access, identifiers, allowed = {}, {}, {}
	local function add(identifier, role)
		if type(identifier) ~= "string" or #identifier == 0 or #identifier > 100 or allowed[identifier] then
			return false
		end

		allowed[identifier] = true
		identifiers[#identifiers + 1] = identifier
		access[#access + 1] = { identifier = identifier, role = role }
		return true
	end

	if tenant then
		if not add(tenant, "resident") then
			return nil, "INVALID_RENTAL_TENANT"
		end

		for _, identifier in ipairs(guests) do
			if not add(identifier, "guest") then
				return nil, "INVALID_RENTAL_GUEST"
			end
		end
	else
		storage.rental_contract = contractId
		storage.rental_closing = true
		if not syncCapabilities(property) then
			return nil, "RENTAL_STATE_SAVE_FAILED"
		end
	end

	if
		not tenant
		and TDHousing.FurnitureItemService
		and TDHousing.FurnitureItemService.CloseRental(property, contractId) ~= true
	then
		return nil, "FURNITURE_ARCHIVE_FAILED"
	end

	if TD.Inventory.InvalidateRestrictedStash(stashId) ~= true then
		return nil, "RENTAL_STORAGE_INVALIDATION_FAILED"
	end

	if not property:SetRentalDoorAccess(identifiers) then
		return nil, "RENTAL_DOOR_VERIFICATION_FAILED"
	end

	if not evictRemovedPlayers(property, allowed, exit) then
		return nil, "RENTAL_EVICTION_UNCONFIRMED"
	end

	-- Normalize merges legacy access, so update both representations together.
	data.access_data = access
	data.has_access = identifiers
	storage = data.storage_data
	storage.rental_contract = tenant and contractId or nil
	storage.rental_furniture = tenant and furnitureAllowed == true or nil
	storage.rental_closing = nil
	if not tenant then
		storage.rental_storage_furniture = nil
		storage.rental_wardrobe_furniture = nil
	end

	if not syncCapabilities(property) then
		storage = data.storage_data
		storage.rental_contract = contractId
		storage.rental_closing = not tenant or nil
		return nil, "RENTAL_STATE_SAVE_FAILED"
	end

	return true
end

function PropertyCapabilityService.ConfirmRentalVacant(propertyId, exit)
	local property = rentalProperty(propertyId)
	if not property or not rentalZones[property] or type(exit) ~= "vector3" or rentalZones[property]:contains(exit) then
		return nil, "INVALID_RENTAL"
	end

	local lock <close> = beginRentalUpdate(property)
	if not lock then
		return nil, "RENTAL_UPDATE_BUSY"
	end

	local data = property.propertyData
	if not data.storage_data.rental_managed or data.storage_data.rental_contract then
		return nil, "RENTAL_CONTRACT_CONFLICT"
	end

	if not property:SetRentalDoorAccess({}) then
		return nil, "RENTAL_DOOR_VERIFICATION_FAILED"
	end

	if not evictRemovedPlayers(property, {}, exit) then
		return nil, "RENTAL_EVICTION_UNCONFIRMED"
	end

	data.access_data = {}
	data.has_access = {}
	return syncCapabilities(property)
end

function PropertyCapabilityService.ValidateNewRentalStash(contractId, slots, maxWeight)
	local stashId = rentalStashId(contractId)
	if not stashId then
		return nil, "STORAGE_NOT_FOUND"
	end

	return TD.Inventory.IsRestrictedStashEmpty(stashId, {
		label = "Lejemålets lager",
		slots = slots,
		max_weight = maxWeight,
	})
end

local function openRentalStash(sourceId, contractId, identifier, storage, withdrawOnly)
	local stashId = rentalStashId(contractId)
	if not stashId then
		return nil, "STORAGE_NOT_FOUND"
	end

	return TD.Inventory.OpenRestrictedStash(sourceId, stashId, {
		identifier = identifier,
		label = withdrawOnly and "Afhentning af ejendele" or "Lejemålets lager",
		slots = storage.slots,
		max_weight = storage.maxWeight,
		withdraw_only = withdrawOnly,
	})
end

function PropertyCapabilityService.OpenRentalPickup(sourceId, contractId, identifier, slots, maxWeight)
	if getIdentifier(sourceId) ~= identifier or type(identifier) ~= "string" then
		return nil, "STORAGE_ACCESS_DENIED"
	end

	return openRentalStash(sourceId, contractId, identifier, { slots = slots, maxWeight = maxWeight }, true)
end

function PropertyCapabilityService.GetRentalPickupState(sourceId, contractId, identifier, slots, maxWeight)
	if type(identifier) ~= "string" or getIdentifier(sourceId) ~= identifier or not rentalStashId(contractId) then
		return nil
	end
	local empty = PropertyCapabilityService.ValidateNewRentalStash(contractId, slots, maxWeight)
	if empty == false then
		return { available = true }
	end
	local archived = TDHousing.FurnitureItemRepository.HasArchivedItems(contractId, identifier)
	if archived or empty == true then
		return { available = archived }
	end
	return nil
end

local fixtureFields = {
	storage = "rental_storage_furniture",
	wardrobe = "rental_wardrobe_furniture",
}

local function rentalActor(property, source)
	local data = property.propertyData
	local storage = data.storage_data
	local identifier = getIdentifier(source)
	local ped = GetPlayerPed(source)
	if
		not identifier
		or not storage.rental_managed
		or not storage.rental_contract
		or storage.rental_closing
		or property.rentalUpdating
		or property.rentalAssignmentUnavailable
		or not property.playersInside[tostring(source)]
		or ped == 0
		or GetPlayerRoutingBucket(source) ~= 0
		or not rentalZones[property]
		or not rentalZones[property]:contains(GetEntityCoords(ped))
		or PropertyCapabilities.GetAccessRole(data, identifier) ~= PropertyCapabilities.AccessRole.RESIDENT
	then
		return nil
	end
	return identifier
end

local function allowsFixture(kind, model)
	local eligible = Config.RentalFurnitureModels and Config.RentalFurnitureModels[kind]
	return eligible and eligible[model] == true and catalog[("%s:"):format(model)] ~= nil
end

local function findRentalFixture(property, source, identifier, kind, serial, maxDistance)
	local position, model = TDHousing.FurnitureItemService.GetRentalFixture(source, property, identifier, serial)
	if not position or not allowsFixture(kind, model) then
		return nil
	end
	local point = position.position
	local distance = #(GetEntityCoords(GetPlayerPed(source)) - vector3(point.x, point.y, point.z))
	return distance <= maxDistance
end

function PropertyCapabilityService.ListRentalFixtures(source, propertyId, kind)
	local property = rentalProperty(propertyId)
	local field = type(kind) == "string" and fixtureFields[kind]
	if not property or not field or not rentalActor(property, source) then
		return nil
	end
	local storage = property.propertyData.storage_data
	if not storage.rental_assignable or not storage.rental_furniture then
		return nil
	end
	local result = { current = storage[field], furniture = {} }
	local otherField = kind == "storage" and fixtureFields.wardrobe or fixtureFields.storage
	for _, furniture in ipairs(property.propertyData.furnitures) do
		if
			furniture.furniture_serial
			and furniture.id ~= storage[otherField]
			and allowsFixture(kind, furniture.object)
		then
			result.furniture[#result.furniture + 1] = { id = furniture.id, label = furniture.label }
		end
	end
	return result
end

local function saveFixtureAssignments(property)
	local storage = property.propertyData.storage_data
	local ok, saved =
		pcall(PropertyRepository.UpdateRentalStorage, property.property_id, storage.rental_contract, storage)
	if not ok or saved ~= true then
		property.rentalAssignmentUnavailable = true
		return false
	end
	for playerSource in pairs(property.playersInside) do
		TriggerClientEvent("td_housing:client:updateCapabilities", tonumber(playerSource), property.property_id, {
			storage_data = storage,
		})
	end
	return true
end

function PropertyCapabilityService.AssignRentalFixture(source, propertyId, kind, serial)
	local property = rentalProperty(propertyId)
	local field = type(kind) == "string" and fixtureFields[kind]
	local identifier = property and rentalActor(property, source)
	if not field or not identifier or (serial ~= nil and type(serial) ~= "string") then
		return false
	end
	local lock <close> = TDHousing.FurnitureItemService.LockProperty(property)
	local update <close> = lock and beginRentalUpdate(property) or nil
	local storage = property.propertyData.storage_data
	if not update or not storage.rental_assignable or not storage.rental_furniture then
		return false
	end
	local otherField = kind == "storage" and fixtureFields.wardrobe or fixtureFields.storage
	if
		serial
		and (serial == storage[otherField] or not findRentalFixture(property, source, identifier, kind, serial, 12))
	then
		return false
	end
	if storage[field] == serial then
		return true
	end
	if kind == "storage" and TD.Inventory.InvalidateRestrictedStash(rentalStashId(storage.rental_contract)) ~= true then
		return false
	end
	if getIdentifier(source) ~= identifier then
		return false
	end
	storage[field] = serial
	return saveFixtureAssignments(property)
end

-- Furniture Items calls this while holding the same property lock as apartment interactions.
function PropertyCapabilityService.PrepareRentalFurnitureChange(property, serial, packing)
	local storage = property.propertyData.storage_data
	if not storage.rental_assignable then
		return true
	end
	local isStorage = storage.rental_storage_furniture == serial
	local isWardrobe = storage.rental_wardrobe_furniture == serial
	if not isStorage and not isWardrobe then
		return true
	end
	local update <close> = beginRentalUpdate(property)
	if not update or property.rentalAssignmentUnavailable then
		return false
	end
	if isStorage and TD.Inventory.InvalidateRestrictedStash(rentalStashId(storage.rental_contract)) ~= true then
		return false
	end
	if not packing then
		return true
	end
	if isStorage then
		storage.rental_storage_furniture = nil
	end
	if isWardrobe then
		storage.rental_wardrobe_furniture = nil
	end
	return saveFixtureAssignments(property)
end

function PropertyCapabilityService.CanOpenWardrobe(source, propertyId, furnitureId)
	local property = Property.Get(propertyId)
	if not property or not property.playersInside[tostring(source)] then
		return false
	end
	local storage = property.propertyData.storage_data
	if not storage.rental_managed then
		return PropertyCapabilities.CanUseWardrobe(property.propertyData, true)
	end
	local identifier = rentalActor(property, source)
	if not identifier then
		return false
	end
	if not storage.rental_assignable then
		local furniture = findFurniture(property, furnitureId)
		return furniture ~= nil and furniture.type == "clothing"
	end
	local lock <close> = TDHousing.FurnitureItemService.LockProperty(property)
	return lock ~= nil
		and storage.rental_wardrobe_furniture == furnitureId
		and findRentalFixture(property, source, identifier, "wardrobe", furnitureId, 3) == true
		and rentalActor(property, source) == identifier
end

function PropertyCapabilityService.OpenStorage(playerSource, propertyId, furnitureId)
	local property = Property.Get(propertyId)

	if not property then
		return nil, "PROPERTY_NOT_FOUND"
	end

	if not property.playersInside[tostring(playerSource)] then
		return nil, "PLAYER_NOT_INSIDE_PROPERTY"
	end

	local identifier = getIdentifier(playerSource)

	if not PropertyCapabilities.CanUseStorage(property.propertyData, identifier) then
		return nil, "STORAGE_ACCESS_DENIED"
	end

	local rentalStorage = property.propertyData.storage_data
	if rentalStorage.rental_assignable then
		local owner = rentalActor(property, playerSource)
		local lock <close> = owner and TDHousing.FurnitureItemService.LockProperty(property) or nil
		if
			not lock
			or rentalStorage.rental_storage_furniture ~= furnitureId
			or not findRentalFixture(property, playerSource, owner, "storage", furnitureId, 3)
			or rentalActor(property, playerSource) ~= owner
		then
			return nil, "STORAGE_ACCESS_DENIED"
		end
		local update <close> = beginRentalUpdate(property)
		if not update then
			return nil, "STORAGE_ACCESS_DENIED"
		end
		return openRentalStash(playerSource, rentalStorage.rental_contract, owner, rentalStorage, false)
	end

	local furniture = findFurniture(property, furnitureId)

	if not furniture or furniture.type ~= "storage" then
		return nil, "STORAGE_NOT_FOUND"
	end

	if rentalStorage and rentalStorage.rental_managed then
		local ped = GetPlayerPed(playerSource)
		if
			property.rentalUpdating
			or rentalStorage.rental_closing
			or not rentalZones[property]
			or ped == 0
			or GetPlayerRoutingBucket(playerSource) ~= 0
			or not rentalZones[property]:contains(GetEntityCoords(ped))
		then
			return nil, "STORAGE_ACCESS_DENIED"
		end

		return openRentalStash(playerSource, rentalStorage.rental_contract, identifier, rentalStorage, false)
	end

	local stashId = storageStashId(property, furniture.id)
	local storage = PropertyCapabilities.GetStorageConfig(property.propertyData)
	local label = property.propertyData.street
		or property.propertyData.apartment
		or ("Property #%s"):format(property.property_id)

	registerStorage(property, furniture)

	return TD.Inventory.Open(playerSource, "stash", stashId, {
		id = stashId,
		label = ("Property: %s"):format(label),
		slots = storage.slots,
		max_weight = storage.maxWeight,
	})
end

function PropertyCapabilityService.BuyFurniture(playerSource, propertyId, items, isGarden, request)
	local property = Property.Get(propertyId)

	if not property then
		return nil, "PROPERTY_NOT_FOUND"
	end

	if not property.playersInside[tostring(playerSource)] and isGarden ~= true then
		return nil, "PLAYER_NOT_INSIDE_PROPERTY"
	end

	if type(items) ~= "table" or #items == 0 or #items > 50 then
		return nil, "INVALID_FURNITURE_ITEMS"
	end

	local portable, fixtures = false, false
	for _, item in ipairs(items) do
		if type(item) ~= "table" then
			return nil, "INVALID_FURNITURE_ITEM"
		end
		if PropertyCapabilities.IsSystemFurnitureType(item.type) then
			fixtures = true
		else
			portable = true
		end
	end
	if portable then
		if fixtures then
			return nil, "FURNITURE_SPLIT_CART"
		end
		if TDHousing.FurnitureItemService then
			return TDHousing.FurnitureItemService.Buy(playerSource, property, items, request)
		end
		return nil, "FURNITURE_PROVIDER_UNAVAILABLE"
	end

	local identifier = getIdentifier(playerSource)
	local allowed, placementError = canPlaceCart(property, identifier, items)

	if not allowed then
		return nil, placementError
	end

	local additions = {}
	local totalPrice = 0
	local storageExists = hasStorageFurniture(property)

	for index = 1, #items do
		local rawItem = items[index]
		local catalogItem = getCatalogItem(rawItem.object, rawItem.type)
		local position = normalizeVector(rawItem.position)
		local rotation = normalizeVector(rawItem.rotation)

		if not catalogItem or not position or not rotation then
			return nil, "INVALID_FURNITURE_ITEM"
		end

		local furnitureId = ("%d%s"):format(math.random(100000, 999999), property.property_id)
		local addition = {
			id = furnitureId,
			label = catalogItem.label,
			object = catalogItem.object,
			position = position,
			rotation = rotation,
			type = catalogItem.type,
		}

		if catalogItem.type == "storage" then
			local baseId = ("property_%s"):format(property.property_id)
			addition.stash_id = storageExists and ("%s%s"):format(baseId, furnitureId) or baseId
			storageExists = true
		end

		totalPrice = totalPrice + catalogItem.price
		additions[#additions + 1] = addition
	end

	local moneyType

	if totalPrice > 0 then
		local cash = tonumber(TD.Player.GetMoney(playerSource, "cash")) or 0
		local bank = tonumber(TD.Player.GetMoney(playerSource, "bank")) or 0

		if cash >= totalPrice then
			moneyType = "cash"
		elseif bank >= totalPrice then
			moneyType = "bank"
		else
			return nil, "INSUFFICIENT_FUNDS"
		end

		if TD.Player.RemoveMoney(playerSource, moneyType, totalPrice, "TD-Housing furniture purchase") ~= true then
			return nil, "PAYMENT_FAILED"
		end
	end

	local originalCount = #property.propertyData.furnitures

	for index = 1, #additions do
		property.propertyData.furnitures[#property.propertyData.furnitures + 1] = additions[index]
	end

	if not persistFurniture(property) then
		for index = #property.propertyData.furnitures, originalCount + 1, -1 do
			table.remove(property.propertyData.furnitures, index)
		end

		if moneyType then
			TD.Player.AddMoney(playerSource, moneyType, totalPrice, "TD-Housing furniture rollback")
		end

		return nil, "FURNITURE_SAVE_FAILED"
	end

	for index = 1, #additions do
		if additions[index].type == "storage" then
			registerStorage(property, additions[index])
		end
	end

	return {
		totalPrice = totalPrice,
		count = #additions,
	}
end

function PropertyCapabilityService.UpdateFurniture(playerSource, propertyId, furnitureId, position, rotation)
	local property = Property.Get(propertyId)

	if not property then
		return nil, "PROPERTY_NOT_FOUND"
	end

	local identifier = getIdentifier(playerSource)
	local furniture = findFurniture(property, furnitureId)

	if not furniture then
		return nil, "FURNITURE_NOT_FOUND"
	end

	if furniture.furniture_serial and TDHousing.FurnitureItemService then
		return TDHousing.FurnitureItemService.Change(
			playerSource,
			property,
			furniture.furniture_serial,
			position,
			rotation
		)
	end

	if not PropertyCapabilities.CanModifyFurniture(property.propertyData, identifier, furniture) then
		return nil, "FURNITURE_UPDATE_FORBIDDEN"
	end

	position = normalizeVector(position)
	rotation = normalizeVector(rotation)

	if not position or not rotation then
		return nil, "INVALID_FURNITURE_POSITION"
	end

	furniture.position = position
	furniture.rotation = rotation

	if not persistFurniture(property) then
		return nil, "FURNITURE_SAVE_FAILED"
	end

	return true
end

function PropertyCapabilityService.RemoveFurniture(playerSource, propertyId, furnitureId)
	local property = Property.Get(propertyId)

	if not property then
		return nil, "PROPERTY_NOT_FOUND"
	end

	local identifier = getIdentifier(playerSource)
	local furniture, index = findFurniture(property, furnitureId)

	if not furniture then
		return nil, "FURNITURE_NOT_FOUND"
	end

	if furniture.furniture_serial and TDHousing.FurnitureItemService then
		return TDHousing.FurnitureItemService.Change(playerSource, property, furniture.furniture_serial)
	end
	if
		PropertyCapabilities.IsSystemFurnitureType(furniture.type)
		and property.propertyData.furniture_mode == "fixed"
	then
		return nil, "FURNITURE_REMOVE_FORBIDDEN"
	end

	if not PropertyCapabilities.CanModifyFurniture(property.propertyData, identifier, furniture) then
		return nil, "FURNITURE_REMOVE_FORBIDDEN"
	end

	if furniture.type == "storage" then
		if type(TD.Inventory.IsEmpty) ~= "function" then
			return nil, "STORAGE_STATE_UNAVAILABLE"
		end

		local stashId = storageStashId(property, furniture.id)

		if not stashId then
			return nil, "STORAGE_STATE_UNAVAILABLE"
		end

		local isEmpty = TD.Inventory.IsEmpty(stashId)

		if isEmpty == nil then
			return nil, "STORAGE_STATE_UNAVAILABLE"
		end

		if isEmpty ~= true then
			return nil, "STORAGE_NOT_EMPTY"
		end
	end

	table.remove(property.propertyData.furnitures, index)

	if not persistFurniture(property) then
		table.insert(property.propertyData.furnitures, index, furniture)
		return nil, "FURNITURE_SAVE_FAILED"
	end

	return true
end

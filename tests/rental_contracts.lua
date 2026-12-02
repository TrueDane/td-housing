local players = { [1] = "tenant", [2] = "guest", [3] = "new-tenant" }
local properties, doorStates, opens, clients = {}, {}, {}, {}
local doorWrites = true
local persistedDoorMatches = true
local stashInvalidated = true
local legacyEmpty = true
local saveOk = true
local occupants, positions = {}, {}
local canRelocate = true
local inside = { x = 1, y = 1, z = 1 }
local outside = { x = 20, y = 1, z = 1 }
setmetatable(inside, {
	__sub = function()
		return setmetatable({}, {
			__len = function()
				return 0
			end,
		})
	end,
})

local originalType = type
type = function(value)
	if value == inside or value == outside then
		return "vector3"
	end
	return originalType(value)
end

Config = {
	Shells = { mlo = { stash = {} } },
	Furnitures = { { items = { { object = "cabinet", label = "Cabinet", price = 100 } } } },
	RentalFurnitureModels = { storage = { cabinet = true }, wardrobe = { cabinet = true } },
}
TDHousing = {
	LegacyPropertyService = {},
	PropertyRepository = {
		UpdateCapabilities = function()
			return saveOk and 1 or nil
		end,
	},
}
lib = {
	callback = { register = function() end },
	zones = {
		poly = function()
			return {
				contains = function(_, position)
					return position == inside
				end,
			}
		end,
	},
}

RegisterNetEvent = function() end
TriggerClientEvent = function(name, source)
	if name == "td_housing:client:rentalAccessRevoked" then
		clients[source] = true
	end
end
GetPlayers = function()
	return occupants
end
GetPlayerPed = function(source)
	return source
end
GetPlayerRoutingBucket = function()
	return 0
end
GetEntityCoords = function(ped)
	return positions[ped] or inside
end
SetEntityCoords = function(ped)
	if canRelocate then
		positions[ped] = outside
	end
end
Wait = function() end
vector3 = function(x, y, z)
	return { x = x, y = y, z = z }
end

TD = {
	HasCapability = function()
		return false
	end,
	Player = {
		GetIdentifier = function(source)
			return players[source]
		end,
	},
	Door = {
		Get = function(name)
			return doorStates[name]
		end,
		SetRestrictedCharacters = function(name, characters)
			if not doorWrites then
				return false
			end
			doorStates[name] = {
				characters = characters,
				locked = true,
				restricted = persistedDoorMatches,
			}
			return true
		end,
	},
	Inventory = {
		IsRestrictedStashReady = function()
			return true
		end,
		IsEmpty = function(id)
			assert(id == "property_1")
			return legacyEmpty
		end,
		InvalidateRestrictedStash = function(id)
			assert(id == "rental_11" or id == "rental_12")
			return stashInvalidated
		end,
		OpenRestrictedStash = function(source, id, data)
			opens[#opens + 1] = { source = source, id = id, data = data }
			return true
		end,
		RegisterStash = function()
			return true
		end,
		Open = function(source, kind, id)
			assert(source == 3 and kind == "stash" and id == "property_2")
			return true
		end,
	},
}

dofile("shared/property_capabilities.lua")
dofile("server/sv_property.lua")
dofile("server/services/property_capability_service.lua")

Property.Get = function(id)
	return properties[id]
end

local function setup(id, owner)
	local data = TDHousing.PropertyCapabilities.Normalize({
		property_id = id,
		shell = "mlo",
		owner = owner,
		street = "Test property",
		door_data = { count = 2 },
		zone_data = { points = { inside, inside, inside }, thickness = 4 },
		furnitures = { { id = 1, type = "storage", stash_id = "property_" .. id } },
	})
	local property = setmetatable({ property_id = id, propertyData = data, playersInside = {} }, Property)
	properties[id] = property
	return property
end

local service = TDHousing.PropertyCapabilityService
local house = setup(1)
doorStates.ps_mloproperty1_1 = { characters = { "old" }, locked = false }
doorStates.ps_mloproperty1_2 = { characters = { "old" }, locked = false }
local settings = { slots = 10, max_weight = 20000 }

legacyEmpty = false
local configured, code = service.ConfigureRental(1, settings)
assert(not configured and code == "LEGACY_RENTAL_STORAGE_REQUIRES_RECONCILIATION")
legacyEmpty = true
assert(service.ConfigureRental(1, settings))
assert(house.rentalZone == nil, "server zone must stay out of client property snapshots")
assert(service.ConfirmRentalVacant(1, outside))
assert(not service.GrantAccess(1, "stranger", "guest"))
assert(service.SyncRental(1, "11", "tenant", { "guest" }, outside))
assert(house:CheckForAccess("tenant") and house:CheckForAccess("guest"))
assert(not house:CheckForAccess("old"))
assert(
	not TDHousing.PropertyCapabilities.CanModifyFurniture(
		house.propertyData,
		"tenant",
		house.propertyData.furnitures[1]
	)
)

house.playersInside["1"] = true
house.playersInside["2"] = true
assert(service.OpenStorage(1, 1, 1) == true)
assert(opens[1].id == "rental_11" and not opens[1].data.withdraw_only)
assert(not service.OpenStorage(2, 1, 1))

stashInvalidated = false
assert(not service.SyncRental(1, "11", nil, {}, outside))
assert(house.propertyData.storage_data.rental_closing)
assert(not service.OpenStorage(1, 1, 1))
assert(not service.ConfirmRentalVacant(1, outside))

stashInvalidated = true
doorWrites = false
assert(not service.SyncRental(1, "11", nil, {}, outside))
doorWrites = true
persistedDoorMatches = false
assert(not service.SyncRental(1, "11", nil, {}, outside))
persistedDoorMatches = true
occupants = { "1", "2" }
function house:PlayerLeave(source)
	self.playersInside[tostring(source)] = nil
end
canRelocate = false
local closed, evictionCode = service.SyncRental(1, "11", nil, {}, outside)
assert(not closed and evictionCode == "RENTAL_EVICTION_UNCONFIRMED")
assert(house.propertyData.storage_data.rental_closing)
canRelocate = true
saveOk = false
assert(not service.SyncRental(1, "11", nil, {}, outside))
saveOk = true
assert(service.SyncRental(1, "11", nil, {}, outside))
assert(positions[1] == outside and positions[2] == outside and clients[1] and clients[2])
assert(not house:CheckForAccess("tenant") and not house:CheckForAccess("guest"))
assert(#doorStates.ps_mloproperty1_1.characters == 0)
assert(#doorStates.ps_mloproperty1_2.characters == 0)

assert(service.SyncRental(1, "12", "new-tenant", {}, outside))
assert(not service.SyncRental(1, "11", nil, {}, outside))
house.playersInside["3"] = true
assert(service.OpenStorage(3, 1, 1))
assert(opens[2].id == "rental_12")
assert(not service.OpenRentalPickup(2, "11", "tenant", 10, 20000))
assert(service.OpenRentalPickup(1, "11", "tenant", 10, 20000))
assert(opens[3].id == "rental_11" and opens[3].data.withdraw_only)
local stashEmpty, hasFurniture = true, false
TD.Inventory.IsRestrictedStashEmpty = function(id)
	assert(id == "rental_11")
	return stashEmpty
end
TDHousing.FurnitureItemRepository = {
	HasArchivedItems = function(id, holder)
		assert(id == "11" and holder == "tenant")
		return hasFurniture
	end,
}
assert(service.GetRentalPickupState(2, "11", "tenant", 10, 20000) == nil)
assert(service.GetRentalPickupState(1, "11", "tenant", 10, 20000).available == false)
hasFurniture = true
assert(service.GetRentalPickupState(1, "11", "tenant", 10, 20000).available == true)
hasFurniture, stashEmpty = false, false
assert(service.GetRentalPickupState(1, "11", "tenant", 10, 20000).available == true)
stashEmpty = nil
assert(service.GetRentalPickupState(1, "11", "tenant", 10, 20000) == nil)

local ownerHouse = setup(2, "new-tenant")
ownerHouse.playersInside["3"] = true
assert(service.OpenStorage(3, 2, 1))
assert(not service.ConfigureRental(2, settings))
local apartment = setup(3)
local fields = apartment.propertyData
fields.furnitures = {
	{ id = "first", furniture_serial = "first", object = "cabinet", label = "First cabinet" },
	{ id = "second", furniture_serial = "second", object = "cabinet", label = "Second cabinet" },
}
fields.storage_data.rental_assignable = true
doorStates.ps_mloproperty3_1 = { characters = {}, locked = true }
doorStates.ps_mloproperty3_2 = { characters = {}, locked = true }
assert(service.ConfigureRental(3, settings))
occupants = {}
positions[1] = inside
positions[2] = inside
assert(service.SyncRental(3, "11", "tenant", { "guest" }, outside, true))
apartment.playersInside["1"] = true
apartment.playersInside["2"] = true

local persisted
TDHousing.PropertyRepository.UpdateRentalStorage = function(id, contract, data)
	assert(id == 3 and contract == "11")
	persisted = {
		storage = data.rental_storage_furniture,
		wardrobe = data.rental_wardrobe_furniture,
	}
	return true
end
TDHousing.FurnitureItemService = {
	LockProperty = function()
		return setmetatable({}, { __close = function() end })
	end,
	GetRentalFixture = function(source, property, owner, id)
		assert(source == 1 and property == apartment and owner == "tenant")
		if id == "first" or id == "second" then
			return { position = inside }, "cabinet"
		end
	end,
	CloseRental = function()
		return true
	end,
}

assert(not service.OpenStorage(1, 3, "first"))
assert(not service.AssignRentalFixture(2, 3, "storage", "first"))
assert(not service.AssignRentalFixture(1, 3, "storage", "stale"))
assert(service.AssignRentalFixture(1, 3, "storage", "first"))
assert(persisted.storage == "first" and #service.ListRentalFixtures(1, 3, "storage").furniture == 2)
assert(not service.AssignRentalFixture(1, 3, "wardrobe", "first"))
assert(service.AssignRentalFixture(1, 3, "wardrobe", "second"))
assert(persisted.wardrobe == "second" and service.CanOpenWardrobe(1, 3, "second"))
assert(not service.CanOpenWardrobe(2, 3, "second") and not service.OpenStorage(2, 3, "first"))
assert(service.OpenStorage(1, 3, "first") and opens[#opens].id == "rental_11")
assert(service.AssignRentalFixture(1, 3, "wardrobe", nil))
assert(service.AssignRentalFixture(1, 3, "storage", "second"))
assert(not service.OpenStorage(1, 3, "first"))
assert(service.OpenStorage(1, 3, "second") and opens[#opens].id == "rental_11")
assert(service.PrepareRentalFurnitureChange(apartment, "second", true))
assert(persisted.storage == nil and not service.OpenStorage(1, 3, "second"))
assert(service.AssignRentalFixture(1, 3, "storage", "first"))
assert(service.SyncRental(3, "11", nil, {}, outside))
assert(service.SyncRental(3, "12", "new-tenant", {}, outside, true))
assert(not apartment.propertyData.storage_data.rental_storage_furniture)
print("Housing door, rental fixture assignment, stale target, isolation, pickup and owner tests passed")

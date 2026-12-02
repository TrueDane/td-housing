local persisted
local registered = {}
local providerReady = false
local interrupted = true
local calls = 0
local published = 0
local invoking = "td_rentals"

vector3 = function(x, y, z)
	return { x = x, y = y, z = z }
end

-- Preserve the distinction FiveM exposes between vectors and tables.
local reception = vector3(0, -5, 0)
local luaType = type
type = function(value)
	return value == reception and "vector3" or luaType(value)
end

GetInvokingResource = function()
	return invoking
end
exports = function(name, handler)
	registered[name] = handler
end
json = {
	encode = function(value)
		return value
	end,
}

lib = {
	zones = {
		poly = function()
			return {
				contains = function(_, coords)
					return coords.y >= 0
				end,
			}
		end,
	},
}
TD = {
	HasCapability = function()
		return providerReady
	end,
	Inventory = {
		IsRestrictedStashReady = function()
			return true
		end,
	},
	Door = {
		EnsureRestricted = function(door)
			calls = calls + 1
			assert(door.name:match("^ps_mloproperty17_"))
			if door.name:match("_2$") and interrupted then
				return nil, "INTERRUPTED"
			end
			registered[door.name] = door
			return true
		end,
	},
}

TDHousing = {
	IsPropertyRegistryReady = function()
		return true
	end,
	LoadProvisionedRental = function(row)
		assert(row.rental_provisioning == 0)
		return "17"
	end,
	PropertyRepository = {
		GetRentalDraft = function()
			return persisted
		end,
		GetPropertyZones = function()
			return {}
		end,
		ReserveRentalDraft = function(_, _, draft)
			assert(not persisted)
			persisted = { property_id = 17, rental_provisioning = 1, rental_draft = draft }
			return persisted
		end,
		ClaimRentalDraft = function()
			assert(persisted.rental_provisioning == 1)
			persisted.rental_provisioning = 2
			return true
		end,
		PublishRentalDraft = function(_, _, draft)
			assert(persisted.rental_provisioning == 2 and draft.storage.slots == 12)
			assert(registered.ps_mloproperty17_1 and registered.ps_mloproperty17_2)
			persisted.rental_provisioning = 0
			published = published + 1
			return true
		end,
	},
}

local placement = {
	zone = { thickness = 3, points = { vector3(0, 0, 0), vector3(4, 0, 0), vector3(4, 4, 0) } },
	doors = {
		{ model = 123, coords = vector3(2, 0, 0), heading = 90 },
		{ model = 456, coords = vector3(4, 2, 0), heading = 180 },
	},
	storage = { position = vector3(1, 1, 0), rotation = vector3(0, 0, 0) },
	wardrobe = { position = vector3(2, 2, 0), rotation = vector3(0, 0, 0) },
	slots = 12,
	weight = 20000,
}

local function provision()
	return registered.ProvisionRental("perrera:01", "Room 01", placement, reception)
end

dofile("shared/property_zones.lua")
dofile("server/services/property_zone_service.lua")
dofile("server/services/rental_provisioning_service.lua")
invoking = "other"
assert(not provision())
invoking = "td_rentals"
assert(not registered.ValidateRentalPlacement(placement, reception))
local unavailable =
	registered.ExecuteRentalProvisioning("ProvisionRental", "perrera:01", "Room 01", placement, reception)
assert(not unavailable.ok and unavailable.code == "RESTRICTED_DOOR_PROVISIONING_UNAVAILABLE")
local result, err = provision()
assert(not result and err == "RESTRICTED_DOOR_PROVISIONING_UNAVAILABLE" and not persisted)
providerReady = true
local valid, normalized = registered.ValidateRentalPlacement(placement, reception)
assert(valid and normalized.slots == 12 and #normalized.doors == 2)
placement.doors[3] = placement.doors[1]
local accepted, reason = registered.ValidateRentalPlacement(placement, reception)
assert(not accepted and reason == "DUPLICATE_DOOR")
placement.doors[3] = nil
local points = placement.zone.points
placement.zone.points = { vector3(0, 0, 0), vector3(4, 4, 0), vector3(4, 0, 0), vector3(0, 3, 0) }
accepted, reason = registered.ValidateRentalPlacement(placement, reception)
assert(not accepted and reason == "INVALID_ZONE")
placement.zone.points = points
result, err = provision()
assert(not result and err == "INTERRUPTED" and persisted.rental_provisioning == 2 and published == 0)
dofile("server/services/rental_provisioning_service.lua")
interrupted = false
assert(provision() == "17" and calls == 4 and published == 1)
assert(provision() == "17" and calls == 4 and published == 1)
placement.fixedFixtures = false
placement.storage = nil
placement.wardrobe = nil
valid, normalized = registered.ValidateRentalPlacement(placement, reception)
assert(valid and normalized.fixedFixtures == false and normalized.slots == 12)
assert(normalized.storage == nil and normalized.wardrobe == nil)
print("Housing provisioning authorization, provider gate, partial failure, restart and replay passed")

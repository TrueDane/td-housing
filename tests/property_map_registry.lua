TDHousing = {
	PropertyRepository = {},
	PropertyCapabilityService = {},
	PropertyMutationService = {},
	OwnershipService = {},
}

Config = {
	Apartments = {
		Alta = { door = { x = 7, y = 8, z = 9 } },
	},
}

local doorCalls = 0
TD = {
	Door = {
		Get = function(name)
			doorCalls = doorCalls + 1
			assert(name == "ps_mloproperty11_1" or name == "ps_mloproperty13_1")
			if name == "ps_mloproperty13_1" then
				return nil, "DOOR_NOT_FOUND"
			end
			return {
				characters = { "PRIVATE" },
				raw = { doors = { { objCoords = { x = 1, y = 2, z = 3, private = true } } } },
			}
		end,
	},
}
json = {
	decode = function(value)
		if value == '{"count":2}' then
			return { count = 2 }
		elseif value == '{"x":12,"y":34,"z":56}' then
			return { x = 12, y = 34, z = 56 }
		end
		error("invalid JSON")
	end,
	encode = function(value)
		assert(value.private == nil and value.characters == nil)
		return ("%d,%d,%d"):format(value.x, value.y, value.z)
	end,
}

local querySeen
MySQL = {
	query = {
		await = function(sql)
			querySeen = sql

			return {
				{
					property_id = 10,
					street = "Elgin Ave",
					region = "Downtown",
					apartment = nil,
					door_data = '{"x":12,"y":34,"z":56}',
					zone_data = nil,
					is_owned = 1,
				},
				{ property_id = 11, door_data = '{"count":2}' },
				{ property_id = 12, apartment = "Alta", door_data = "{}" },
				{ property_id = 13, door_data = '{"count":2}' },
				{ property_id = 14, door_data = "invalid" },
			}
		end,
	},
}

local recordedExports = {}
exports = function(name, handler)
	recordedExports[name] = handler
end

Property = {
	Get = function()
		return nil
	end,
}

dofile("server/repositories/property_repository.lua")
dofile("server/modules/public_api.lua")

assert(type(recordedExports.GetPropertyMapEntries) == "function", "map export is missing")

local entries = recordedExports.GetPropertyMapEntries()
assert(#entries == 5, "the map export should return the repository result")
assert(entries[1].street == "Elgin Ave", "property address missing")
assert(entries[1].is_owned == 1, "owner-present flag missing")
assert(entries[1].owner_citizenid == nil, "owner identifier leaked in the map snapshot")
assert(entries[1].access_data == nil, "access data leaked in the map snapshot")

assert(entries[1].door_data == '{"x":12,"y":34,"z":56}', "the existing shell door format must survive")
assert(entries[2].door_data == "1,2,3", "the MLO location must come from the bridge")
assert(entries[3].door_data == "7,8,9", "the apartment location must come from configuration")
assert(entries[4].door_data == '{"count":2}', "a missing provider door must preserve the property")
assert(entries[5].door_data == "invalid", "invalid legacy metadata must preserve the property")
assert(doorCalls == 2, "door lookups should only run for MLO records")

assert(querySeen:find("FROM properties", 1, true), "map query must use the housing repository")
assert(not querySeen:find("SELECT *", 1, true), "map query must not read all housing columns")
assert(querySeen:find("AS is_owned", 1, true), "map query must project ownership as a boolean")

print("property_map_registry: ok")

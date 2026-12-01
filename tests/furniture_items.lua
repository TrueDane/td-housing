local rows, receipts, orders = {}, {}, {}
local inventories = { [1] = {}, [2] = {}, [3] = {} }
local identities = { "Tenant", "Guest", "NextTenant" }
local paid, serialCount = 0, 0
local full, lostTake = false, false
local function serial()
	serialCount = serialCount + 1
	return ("00000000-0000-0000-0000-%012d"):format(serialCount)
end
local vector
local vectorMethods = {
	__sub = function(a, b)
		return vector(a.x - b.x, a.y - b.y, a.z - b.z)
	end,
	__len = function(a)
		return math.sqrt(a.x ^ 2 + a.y ^ 2 + a.z ^ 2)
	end,
}
vector = function(x, y, z)
	return setmetatable({ x = x, y = y, z = z }, vectorMethods)
end
vector3 = vector
GetPlayerRoutingBucket = function()
	return 0
end
GetPlayerPed = function(source)
	return source
end
GetEntityCoords = function()
	return vector(1, 1, 1)
end
TriggerClientEvent = function() end
json = {
	encode = function(value)
		return value
	end,
	decode = function(value)
		return value
	end,
}
Config = { Shells = { mlo = {} } }

local property = {
	property_id = "10",
	playersInside = { ["1"] = true, ["2"] = true, ["3"] = true },
	propertyData = {
		shell = "mlo",
		furniture_mode = "fixed",
		storage_data = { rental_managed = true, rental_contract = "42", rental_furniture = true },
		access_data = { { identifier = "Tenant", role = "resident" }, { identifier = "Guest", role = "guest" } },
		furnitures = { { id = "fixed", type = "storage" } },
		zone_data = {
			points = { vector(0, 0, 1), vector(3, 0, 1), vector(3, 3, 1), vector(0, 3, 1) },
			minZ = 0,
			maxZ = 2,
		},
	},
}
Property = {
	Get = function(id)
		return tostring(id) == "10" and property or nil
	end,
}

TD = {
	HasCapability = function()
		return true
	end,
	Player = {
		GetIdentifier = function(source)
			return identities[source]
		end,
		DebitOnlineBankOnce = function(_, amount)
			assert(amount == 25)
			paid = paid + 1
			return true
		end,
	},
	Inventory = {
		GetItems = function(source)
			return inventories[source]
		end,
		ItemExchangeStatus = function(key, owner, cancel)
			assert(owner)
			if cancel and not receipts[key] then
				receipts[key] = "cancelled"
			end
			return receipts[key] or "missing"
		end,
		CommitItemExchange = function(source, owner, key, direction, item, metadata)
			assert(identities[source] == owner)
			if receipts[key] == "committed" then
				return true
			end
			local inv = inventories[source]
			if direction == "give" then
				if full then
					return false, "INVENTORY_FULL"
				end
				inv[#inv + 1] = { name = item, amount = 1, metadata = metadata }
			else
				local found
				for index, slot in ipairs(inv) do
					if slot.metadata.serial == metadata.serial and slot.metadata.token == metadata.token then
						table.remove(inv, index)
						found = true
						break
					end
				end
				assert(found)
			end
			receipts[key] = "committed"
			if lostTake and direction == "take" then
				return nil
			end
			return true
		end,
	},
}

local function filter(predicate)
	local result = {}
	for _, row in pairs(rows) do
		if predicate(row) then
			result[#result + 1] = row
		end
	end
	return result
end

TDHousing = {
	PropertyCapabilityService = {
		GetCatalogItem = function(model)
			if model == "chair" then
				return { object = "chair", label = "Chair", price = 25 }
			end
		end,
	},
	FurnitureItemRepository = {
		Order = function(owner, key)
			return orders[owner .. key]
		end,
		CreateOrder = function(owner, key, price, items)
			assert(not orders[owner .. key])
			local order = { id = serial(), state = "payment", buyer = owner, price = price }
			orders[owner .. key] = order
			for _, item in ipairs(items) do
				local id = serial()
				rows[id] = {
					serial = id,
					token = serial(),
					holder = owner,
					state = "delivery",
					model = item.object,
					label = item.label,
					order = order,
				}
			end
			return true
		end,
		SetOrder = function(id, state)
			for _, order in pairs(orders) do
				if order.id == id then
					order.state = state
				end
			end
			return true
		end,
		Get = function(id)
			local row = rows[id]
			if row then
				row.payment_state = row.order.state
			end
			return row
		end,
		Deliveries = function(owner)
			return filter(function(row)
				return row.holder == owner
					and row.order.state == "paid"
					and (row.state == "delivery" or (row.state == "returning" and not row.contract_id))
			end)
		end,
		Placements = function(id)
			return filter(function(row)
				return row.state == "placed" and row.property_id == id
			end)
		end,
		Contract = function(id)
			return filter(function(row)
				return row.contract_id == id
			end)
		end,
		BeginPlacement = function(row, owner, propertyId, contractId, placement)
			assert(row.state == "carried")
			row.holder, row.property_id, row.contract_id = owner, propertyId, contractId
			row.state, row.placement, row.operation_id = "placing", placement, serial()
			return true
		end,
		SetPlaced = function(row, placement)
			row.state, row.placement = "placed", placement
			return true
		end,
		Release = function(row, from)
			assert(row.state == from)
			row.state, row.property_id, row.contract_id, row.placement = "carried", nil, nil, nil
			return true
		end,
		BeginReturn = function(row, from)
			assert(row.state == from)
			row.state, row.token, row.placement = "returning", serial(), nil
			return true
		end,
		Archive = function(row)
			row.state, row.placement = "archived", nil
			return true
		end,
		Unpaid = function()
			return {}
		end,
		PendingPlacements = function(owner)
			return filter(function(row)
				return row.holder == owner and row.state == "placing"
			end)
		end,
		ActiveReturns = function(id, owner)
			return filter(function(row)
				return row.contract_id == id and row.holder == owner and row.state == "returning"
			end)
		end,
	},
}

dofile("shared/property_zones.lua")
dofile("shared/property_capabilities.lua")
dofile("server/services/furniture_item_service.lua")
local service = TDHousing.FurnitureItemService
assert(not service.Buy(2, property, { { object = "chair" } }, "guest"))
property.propertyData.storage_data.rental_furniture = false
assert(not service.Buy(1, property, { { object = "chair" } }, "motel"))
property.propertyData.storage_data.rental_furniture = true
assert(not service.Buy(1, property, { { object = "invented_model" } }, "invalid"))
full = true
assert(service.Buy(1, property, { { object = "chair" } }, "checkout").count == 0)
assert(paid == 1 and #inventories[1] == 0)
full = false
assert(service.Recover(1, "10") == 1)
assert(service.Buy(1, property, { { object = "chair" } }, "checkout").count == 0)
assert(paid == 1 and #inventories[1] == 1)
local first = service.Inspect(1, "10", 1)
assert(first.object == "chair" and not service.Inspect(2, "10", 1))
local position, rotation = vector(1, 1, 1), vector(0, 0, 0)
assert(not service.Place(1, "10", 1, first.serial, "forged", position, rotation))
assert(not service.Place(1, "10", 1, first.serial, first.token, vector(1, 1, 9), rotation))
assert(service.Place(1, "10", 1, first.serial, first.token, position, rotation))
assert(#inventories[1] == 0 and #property.propertyData.furnitures == 2)
assert(not service.Change(2, property, first.serial))
assert(not service.Change(1, property, "fixed"))
assert(service.Change(1, property, first.serial, vector(2, 1, 1), rotation))
assert(service.Change(1, property, first.serial))
local second = service.Inspect(1, "10", 1)
assert(second.serial == first.serial and second.token ~= first.token)
assert(not service.Place(1, "10", 1, first.serial, first.token, position, rotation))
lostTake = true
assert(not service.Place(1, "10", 1, second.serial, second.token, position, rotation))
assert(#inventories[1] == 0)
dofile("server/services/furniture_item_service.lua")
service = TDHousing.FurnitureItemService
lostTake = false
assert(service.CloseRental(property, "42"))
assert(#property.propertyData.furnitures == 1 and property.propertyData.furnitures[1].id == "fixed")
property.propertyData.storage_data.rental_contract = "43"
property.propertyData.access_data = { { identifier = "NextTenant", role = "resident" } }
assert(service.CollectRental(3, "42", "NextTenant") == 0)
full = true
assert(service.CollectRental(1, "42", "Tenant") == 0)
full = false
assert(service.CollectRental(1, "42", "Tenant") == 1)
assert(service.CollectRental(1, "42", "Tenant") == 0)

-- A legitimate inventory transfer changes who can place it, not the immutable serial.
inventories[3][1] = table.remove(inventories[1], 1)
local transferred = service.Inspect(3, "10", 1)
assert(transferred.serial == first.serial and not service.Inspect(1, "10", 1))
property.propertyData.owner = "NextTenant"
property.propertyData.storage_data = {}
property.propertyData.furniture_mode = "player"
assert(service.Place(3, "10", 1, transferred.serial, transferred.token, position, rotation))
assert(service.Change(3, property, transferred.serial))
print(
	"Furniture checkout, full inventory, placement security, rotation, pack, restart, archive, custody and trade passed"
)

TDHousing.FurnitureItemService = {}
local service = TDHousing.FurnitureItemService
local repository = TDHousing.FurnitureItemRepository
local PropertyCapabilities = TDHousing.PropertyCapabilities
local ITEM = "td_furniture"
local locks = {}
local release = {
	__close = function(lock)
		locks[lock.key] = nil
	end,
}

local function acquire(key)
	if locks[key] then
		return nil
	end
	locks[key] = true
	return setmetatable({ key = key }, release)
end

local function identifier(source)
	local owner = TD.Player.GetIdentifier(source)
	return type(owner) == "string" and #owner > 0 and #owner <= 100 and owner or nil
end

local function uuid(value)
	return type(value) == "string" and #value == 36 and value:match("^[0-9a-f%-]+$")
end

local function vec(data, limit)
	if type(data) ~= "table" then
		return nil
	end
	for _, key in ipairs({ "x", "y", "z" }) do
		if type(data[key]) ~= "number" or not (math.abs(data[key]) <= limit) then
			return nil
		end
	end
	return vector3(data.x, data.y, data.z)
end

local function zoneData(property)
	local zone = property.propertyData.zone_data
	return type(zone) == "string" and json.decode(zone) or zone
end

local function zoneContains(property, point)
	local zone = zoneData(property)
	if type(zone) ~= "table" or type(zone.points) ~= "table" or #zone.points < 3 then
		return false
	end
	if PropertyZones.HasBounds(zone) then
		return PropertyZones.Contains(zone, point)
	end
	-- Preserve the legacy horizontal outline and constrain the height using the saved span.
	local normalized, minZ, maxZ = PropertyZones.Normalize(zone)
	return normalized and point.z >= minZ and point.z < maxZ and PropertyZones.ContainsXY(zone.points, point)
end

local function hasAccess(source, owner, property, packing)
	if not property or not owner or property.rentalUpdating or not property.playersInside[tostring(source)] then
		return false
	end
	local data = property.propertyData
	local canUse = packing and PropertyCapabilities.CanManageFeatures(data, owner)
		or PropertyCapabilities.CanUsePersonalFurniture(data, owner)
	if not canUse then
		return false
	end
	local bucket = GetPlayerRoutingBucket(source)
	if GetPlayerPed(source) == 0 then
		return false
	end
	if data.shell == "mlo" and not data.apartment then
		return bucket == 0 and zoneContains(property, GetEntityCoords(GetPlayerPed(source)))
	end
	return bucket == tonumber(property.property_id)
end

local function coordinates(source, property, position, rotation)
	local offset, angles = vec(position, 12000), vec(rotation, 360)
	if not offset or not angles then
		return nil
	end

	local data = property.propertyData
	local world = offset
	local apartment = data.apartment and Config.Apartments[data.apartment]
	if data.shell == "mlo" and not apartment then
    if not PropertyZones.ContainsFurniture(zoneData(property), world) then
        return nil
    end
	elseif apartment and apartment.interior then
		local center = apartment.interior
		if #(world - vector3(center.x, center.y, center.z)) > 20 then
			return nil
		end
	else
		local origin = apartment and apartment.door or data.door_data
		local shell = Config.Shells[data.shell]
		if not origin or not shell or math.abs(offset.x) > 40 or math.abs(offset.y) > 40 or math.abs(offset.z) > 15 then
			return nil
		end
		world = vector3(origin.x + offset.x, origin.y + offset.y, origin.z - 25.0 + offset.z)
	end
	if #(GetEntityCoords(GetPlayerPed(source)) - world) > 12 then
		return nil
	end
	return {
		position = { x = offset.x, y = offset.y, z = offset.z },
		rotation = { x = angles.x, y = angles.y, z = angles.z },
	}
end

function service.LockProperty(property)
	return acquire("property:" .. property.property_id)
end

function service.GetRentalFixture(source, property, owner, serial)
	if not uuid(serial) then
		return nil
	end
	local row = repository.Get(serial)
	if
		not row
		or row.state ~= "placed"
		or row.holder ~= owner
		or tostring(row.property_id) ~= property.property_id
		or row.contract_id ~= property.propertyData.storage_data.rental_contract
	then
		return nil
	end
	local placement = json.decode(row.placement)
	return coordinates(source, property, placement.position, placement.rotation) and placement, row.model
end

local function metadata(row)
	return { serial = row.serial, token = row.token, label = row.label, model = row.model }
end

local function giveKey(row)
	return "furniture:give:" .. row.token
end

local function takeKey(row)
	return "furniture:take:" .. row.operation_id
end

local function state(row, key, cancel)
	return TD.Inventory.ItemExchangeStatus(key, row.holder, cancel == true)
end

local function give(source, row)
	if state(row, giveKey(row)) == "cancelled" then
		if not repository.RetryReturn(row) then
			return false
		end
		row = repository.Get(row.serial)
	end
	local ok = TD.Inventory.CommitItemExchange(source, row.holder, giveKey(row), "give", ITEM, metadata(row))
	if ok == true then
		repository.Release(row, row.state)
		return true
	end
	return false
end

local function charge(source, row)
	if row.state ~= "payment" then
		return row.state == "paid"
	end

	local paid = row.price == 0
		or TD.Player.DebitOnlineBankOnce(row.buyer, row.price, "furniture:bank:" .. row.id, source)
	if paid == nil then
		return false
	end
	repository.SetOrder(row.id, paid and "paid" or "declined")
	return paid == true
end

local function collectDeliveries(source, owner)
	local count = 0
	for _, row in ipairs(repository.Deliveries(owner)) do
		if not give(source, row) then
			break
		end
		count = count + 1
		if count == 50 then
			break
		end
	end
	return count
end

function service.Buy(source, property, items, request)
	local owner = identifier(source)
	if
		not hasAccess(source, owner, property)
		or type(request) ~= "string"
		or #request > 64
		or not request:match("^[%w_%-]+$")
	then
		return nil, "PROPERTY_MANAGE_FORBIDDEN"
	end
	if
		not TD.HasCapability("inventory", "commitItemExchange")
		or not TD.HasCapability("framework", "debitOnlineBankOnce")
	then
		return nil, "FURNITURE_PROVIDER_UNAVAILABLE"
	end
	-- Even an empty receipt lookup proves the provider migration is present.
	if not TD.Inventory.ItemExchangeStatus("furniture:ready", owner) then
		return nil, "FURNITURE_PROVIDER_UNAVAILABLE"
	end

	local lock <close> = acquire("buyer:" .. owner)
	if not lock then
		return nil, "FURNITURE_BUSY"
	end

	local order = repository.Order(owner, request)
	if not order then
		local catalog, price = {}, 0
		for _, item in ipairs(items) do
			local selected = type(item) == "table"
				and TDHousing.PropertyCapabilityService.GetCatalogItem(item.object, item.type)
			if not selected or PropertyCapabilities.IsSystemFurnitureType(selected.type) then
				return nil, "INVALID_FURNITURE_ITEM"
			end
			catalog[#catalog + 1] = selected
			price = price + selected.price
		end
		if not hasAccess(source, owner, property) or price > 2147483647 then
			return nil, "PROPERTY_MANAGE_FORBIDDEN"
		end
		if not repository.CreateOrder(owner, request, price, catalog) then
			return nil, "FURNITURE_ORDER_PENDING"
		end
		order = repository.Order(owner, request)
	end
	if not order or not charge(source, order) then
		return nil, "FURNITURE_PAYMENT_PENDING"
	end

	return { count = collectDeliveries(source, owner), totalPrice = order.price }
end

function service.Refresh(property, broadcast)
	local revision = (property.furnitureProjectionRevision or 0) + 1
	property.furnitureProjectionRevision = revision
	local rows = repository.Placements(property.property_id)
	if property.furnitureProjectionRevision ~= revision then
		return
	end
	local result = {}
	for _, object in ipairs(property.propertyData.furnitures) do
		if not object.furniture_serial then
			result[#result + 1] = object
		end
	end
	for _, row in ipairs(rows) do
		local placement = json.decode(row.placement)
		result[#result + 1] = {
			id = row.serial,
			furniture_serial = row.serial,
			object = row.model,
			type = row.furniture_type,
			label = row.label,
			position = placement.position,
			rotation = placement.rotation,
		}
	end
	property.propertyData.furnitures = result
	property.furnitureProjectionLoaded = true
	if broadcast then
		for playerSource in pairs(property.playersInside) do
			TriggerClientEvent(
				"ps-housing:client:updateFurniture",
				tonumber(playerSource),
				property.property_id,
				result
			)
		end
	end
end

local function settlePlacement(row, cancel)
	local status = state(row, takeKey(row), cancel)
	if status == "committed" then
		return repository.SetPlaced(row, json.decode(row.placement))
	end
	if status == "cancelled" then
		return repository.Release(row, "placing")
	end
	return false
end

local function held(source, slot)
	if type(slot) ~= "number" or not math.tointeger(slot) or slot < 1 then
		return nil
	end
	local items = TD.Inventory.GetItems(source)
	local item = items and items[slot]
	local info = item and item.metadata
	if
		not item
		or item.name ~= ITEM
		or item.amount ~= 1
		or type(info) ~= "table"
		or not uuid(info.serial)
		or not uuid(info.token)
	then
		return nil
	end
	local row = repository.Get(info.serial)
	if not row or row.token ~= info.token or row.payment_state ~= "paid" then
		return nil
	end
	if (row.state == "delivery" or row.state == "returning") and state(row, giveKey(row)) == "committed" then
		repository.Release(row, row.state)
		row = repository.Get(info.serial)
	end
	return row and row.state == "carried" and row or nil
end

function service.Inspect(source, propertyId, slot)
	local property, owner = Property.Get(propertyId), identifier(source)
	if not hasAccess(source, owner, property) then
		return nil
	end
	local row = held(source, slot)
	return row and { object = row.model, label = row.label, serial = row.serial, token = row.token } or nil
end

function service.Place(source, propertyId, slot, serial, token, position, rotation)
	local owner = identifier(source)
	local property = Property.Get(propertyId)
	if not hasAccess(source, owner, property) then
		return false, "PROPERTY_MANAGE_FORBIDDEN"
	end
	local lock <close> = acquire("property:" .. property.property_id)
	if not lock then
		return false, "FURNITURE_BUSY"
	end
	local placement = coordinates(source, property, position, rotation)
	local row = placement and held(source, slot)
	if not row or row.serial ~= serial or row.token ~= token or not hasAccess(source, owner, property) then
		return false, "INVALID_FURNITURE_ITEM"
	end
	local contractId = property.propertyData.storage_data.rental_contract
	if not repository.BeginPlacement(row, owner, propertyId, contractId, placement) then
		return false, "FURNITURE_BUSY"
	end
	row = repository.Get(row.serial)
	if not row then
		return false, "FURNITURE_OPERATION_PENDING"
	end
	if not hasAccess(source, owner, property) then
		settlePlacement(row, true)
		return false, "PROPERTY_MANAGE_FORBIDDEN"
	end
	local ok = TD.Inventory.CommitItemExchange(source, owner, takeKey(row), "take", ITEM, metadata(row))
	if ok == true then
		if not repository.SetPlaced(row, placement) then
			return false, "FURNITURE_OPERATION_PENDING"
		end
		service.Refresh(property, true)
		return true
	elseif ok == false then
		settlePlacement(row, true)
		service.Refresh(property, true)
	end
	return false, "FURNITURE_OPERATION_PENDING"
end

function service.Change(source, property, serial, position, rotation)
	local owner = identifier(source)
	if not hasAccess(source, owner, property, position == nil) or not uuid(serial) then
		return false, "PROPERTY_MANAGE_FORBIDDEN"
	end
	local lock <close> = acquire("property:" .. property.property_id)
	if not lock then
		return false, "FURNITURE_BUSY"
	end
	local row = repository.Get(serial)
	if
		not row
		or row.state ~= "placed"
		or tostring(row.property_id) ~= property.property_id
		or row.holder ~= owner
		or row.contract_id ~= property.propertyData.storage_data.rental_contract
		or not hasAccess(source, owner, property, position == nil)
	then
		return false, "PROPERTY_MANAGE_FORBIDDEN"
	end

	if position then
		local placement = coordinates(source, property, position, rotation)
		if not placement then
			return false, "INVALID_FURNITURE_POSITION"
		end
		if
			property.propertyData.storage_data.rental_assignable
			and not TDHousing.PropertyCapabilityService.PrepareRentalFurnitureChange(property, serial, false)
		then
			return false, "RENTAL_UPDATE_BUSY"
		end
		repository.SetPlaced(row, placement)
	else
		local previous = json.decode(row.placement)
		if not coordinates(source, property, previous.position, previous.rotation) then
			return false, "INVALID_FURNITURE_POSITION"
		end
		if
			property.propertyData.storage_data.rental_assignable
			and not TDHousing.PropertyCapabilityService.PrepareRentalFurnitureChange(property, serial, true)
		then
			return false, "RENTAL_UPDATE_BUSY"
		end
		if not repository.BeginReturn(row, "placed") then
			return false, "FURNITURE_BUSY"
		end
		row = repository.Get(serial)
		service.Refresh(property, true)
		if not give(source, row) then
			return false, "FURNITURE_RETURN_PENDING"
		end
	end
	service.Refresh(property, true)
	return true
end

function service.CloseRental(property, contractId)
	local lock <close> = acquire("property:" .. property.property_id)
	if not lock then
		return false
	end
	for _, row in ipairs(repository.Contract(contractId)) do
		if row.state == "placing" then
			if not settlePlacement(row, true) then
				return false
			end
			row = repository.Get(row.serial)
		elseif row.state == "returning" then
			local status = state(row, giveKey(row), true)
			if status == "committed" then
				if not repository.Release(row, "returning") then
					return false
				end
				row = repository.Get(row.serial)
			elseif status ~= "cancelled" then
				return false
			end
		end
		if not row or row.state == "placing" then
			return false
		end
		if row.state == "placed" or row.state == "returning" then
			if not repository.Archive(row) then
				return false
			end
		end
	end
	service.Refresh(property, true)
	return true
end

function service.CollectRental(source, contractId, owner)
	if identifier(source) ~= owner then
		return 0
	end
	local lock <close> = acquire("buyer:" .. owner)
	if not lock then
		return 0
	end
	local count = 0
	for _, row in ipairs(repository.Contract(contractId)) do
		if row.holder == owner and (row.state == "archived" or row.state == "returning") then
			if row.state == "archived" then
				if not repository.BeginReturn(row, "archived") then
					break
				end
				row = repository.Get(row.serial)
			end
			if not give(source, row) then
				break
			end
			count = count + 1
		end
	end
	return count
end

function service.Recover(source, propertyId)
	local owner = identifier(source)
	if not owner then
		return 0
	end
	local lock <close> = acquire("buyer:" .. owner)
	if not lock then
		return 0
	end
	for _, order in ipairs(repository.Unpaid(owner)) do
		charge(source, order)
	end
	for _, row in ipairs(repository.PendingPlacements(owner)) do
		local property = Property.Get(tostring(row.property_id))
		if property then
			local propertyLock <close> = acquire("property:" .. property.property_id)
			if propertyLock and not property.rentalUpdating and settlePlacement(row, true) then
				service.Refresh(property, true)
			end
		end
	end
	local count = collectDeliveries(source, owner)
	local property = propertyId and Property.Get(propertyId)
	if hasAccess(source, owner, property, true) and property.propertyData.storage_data.rental_contract then
		local propertyLock <close> = acquire("property:" .. property.property_id)
		if propertyLock and hasAccess(source, owner, property, true) then
			for _, row in ipairs(repository.ActiveReturns(property.propertyData.storage_data.rental_contract, owner)) do
				if not give(source, row) then
					break
				end
				count = count + 1
			end
		end
	end
	return count
end

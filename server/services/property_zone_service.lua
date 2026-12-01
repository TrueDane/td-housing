TDHousing.PropertyZoneService = {}

local service = TDHousing.PropertyZoneService
local repository = TDHousing.PropertyRepository
local busy = false
local release = {
	__close = function()
		busy = false
	end,
}

function service.BeginRegistration()
	if busy then
		return nil
	end
	busy = true
	return setmetatable({}, release)
end

local function decode(value)
	if type(value) ~= "string" then
		return value
	end
	local ok, result = pcall(json.decode, value)
	return ok and result or nil
end

function service.Available(zone)
	for _, entry in ipairs(repository.GetPropertyZones(0)) do
		local draft = decode(entry.rental_draft)
		local existing = draft and draft.zone or decode(entry.zone_data)
		if PropertyZones.Overlap(zone, existing) then
			return false
		end
	end
	return true
end

exports("NormalizePropertyZone", function(zone)
	local result = PropertyZones.Normalize(zone)
	if not result then
		return nil, "INVALID_ZONE_DATA"
	end
	for _, field in ipairs({ "street", "crossing", "zone", "zoneLabel" }) do
		if type(zone[field]) == "string" and #zone[field] <= 160 then
			result[field] = zone[field]
		end
	end
	return result
end)

exports("IsPropertyPointInside", function(zone, point, checkFloor)
	if
		type(zone) ~= "table"
		or type(zone.points) ~= "table"
		or type(point) ~= "table"
		or type(point.x) ~= "number"
		or type(point.y) ~= "number"
		or type(point.z) ~= "number"
	then
		return false
	end
	if checkFloor and PropertyZones.HasBounds(zone) and (point.z < zone.minZ or point.z >= zone.maxZ) then
		return false
	end
	return PropertyZones.ContainsXY(zone.points, point, 0.75)
end)

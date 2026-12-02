PropertyZones = {}

local EPSILON = 0.000001

local function finite(value)
	return type(value) == "number" and math.abs(value) <= 12000
end

local function turn(a, b, c)
	return (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)
end

local function onEdge(a, b, p)
	return math.abs(turn(a, b, p)) <= EPSILON
		and p.x >= math.min(a.x, b.x) - EPSILON
		and p.x <= math.max(a.x, b.x) + EPSILON
		and p.y >= math.min(a.y, b.y) - EPSILON
		and p.y <= math.max(a.y, b.y) + EPSILON
end

local function edgesMeet(a, b, c, d)
	return (turn(a, b, c) * turn(a, b, d) < 0 and turn(c, d, a) * turn(c, d, b) < 0)
		or onEdge(a, b, c)
		or onEdge(a, b, d)
		or onEdge(c, d, a)
		or onEdge(c, d, b)
end

local function simple(points)
	local count = #points
	for index, first in ipairs(points) do
		local second = points[index % count + 1]
		if math.abs(first.x - second.x) <= EPSILON and math.abs(first.y - second.y) <= EPSILON then
			return false
		end
		local third = points[(index + 1) % count + 1]
		if onEdge(first, second, third) or onEdge(second, third, first) then
			return false
		end
		for other = index + 2, count do
			if
				(index ~= 1 or other ~= count) and edgesMeet(first, second, points[other], points[other % count + 1])
			then
				return false
			end
		end
	end
	return true
end

function PropertyZones.HasBounds(zone)
	return type(zone) == "table" and (zone.minZ ~= nil or zone.maxZ ~= nil)
end

function PropertyZones.Normalize(zone)
	if type(zone) ~= "table" or type(zone.points) ~= "table" or #zone.points < 3 or #zone.points > 64 then
		return nil
	end

	local explicit = PropertyZones.HasBounds(zone)
	local minZ, maxZ = zone.minZ, zone.maxZ
	if explicit and (not finite(minZ) or not finite(maxZ) or maxZ - minZ < 0.1 - EPSILON or maxZ - minZ > 100) then
		return nil
	end

	local thickness = explicit and maxZ - minZ or zone.thickness or 5.0
	if not finite(thickness) or thickness < 0.1 - EPSILON or thickness > 200 then
		return nil
	end

	local points = {}
	local x, y, z, area = 0, 0, 0, 0
	local low, high = math.huge, -math.huge
	for index = 1, #zone.points do
		local point = zone.points[index]
		if type(point) ~= "table" or not finite(point.x) or not finite(point.y) or not finite(point.z) then
			return nil
		end
		local height = explicit and (minZ + maxZ) / 2 or point.z
		points[index] = { x = point.x, y = point.y, z = height }
		x, y, z = x + point.x, y + point.y, z + height
		low, high = math.min(low, height), math.max(high, height)
	end
	if not simple(points) then
		return nil
	end
	local origin = points[1]
	for index = 2, #points - 1 do
		area = area + turn(origin, points[index], points[index + 1])
	end
	if math.abs(area) < 2 or math.abs(area) > 2000000 then
		return nil
	end

	local result = {
		points = points,
		thickness = thickness,
		minZ = explicit and minZ or nil,
		maxZ = explicit and maxZ or nil,
		area = math.abs(area) / 2,
		center = { x = x / #points, y = y / #points, z = z / #points },
	}
	return result, explicit and minZ or low - thickness / 2, explicit and maxZ or high + thickness / 2
end

local function distanceToEdgeSquared(a, b, point)
	local dx, dy = b.x - a.x, b.y - a.y
	local ratio = math.max(0, math.min(1, ((point.x - a.x) * dx + (point.y - a.y) * dy) / (dx * dx + dy * dy)))
	return (point.x - a.x - ratio * dx) ^ 2 + (point.y - a.y - ratio * dy) ^ 2
end

function PropertyZones.ContainsXY(points, point, margin)
	local inside = false
	for index, a in ipairs(points) do
		local b = points[index % #points + 1]
		if onEdge(a, b, point) or (margin and distanceToEdgeSquared(a, b, point) <= margin * margin) then
			return true
		end
		if (a.y > point.y) ~= (b.y > point.y) and point.x < (b.x - a.x) * (point.y - a.y) / (b.y - a.y) + a.x then
			inside = not inside
		end
	end
	return inside
end

function PropertyZones.Contains(zone, point)
	return point.z >= zone.minZ and point.z < zone.maxZ and PropertyZones.ContainsXY(zone.points, point)
end

function PropertyZones.ContainsFurniture(zone, point)
    local tolerance = 0.05
    local normalized, minZ, maxZ = PropertyZones.Normalize(zone)

    if not normalized then
        return false
    end

    if point.z < minZ - tolerance or point.z > maxZ + tolerance then
        return false
    end

    return PropertyZones.ContainsXY(
        normalized.points,
        point,
        tolerance
    )
end

-- ox_lib supplies the spatial grid and events. Explicit zones override its GLM tolerance
-- so gameplay uses the same half-open vertical interval as the editor and validation.
function PropertyZones.ApplyRuntime(options, zone)
	if PropertyZones.HasBounds(zone) then
		options.thickness = zone.maxZ - zone.minZ
		options.points = {}
		local midZ = (zone.minZ + zone.maxZ) / 2
		for index, point in ipairs(zone.points) do
			options.points[index] = vector3(point.x, point.y, midZ)
		end
		options.contains = function(self, coords, updateDistance)
			if updateDistance then
				self.distance = #(self.coords - coords)
			end
			return PropertyZones.Contains(zone, coords)
		end
	end
	return options
end

local function triangles(points)
	local remaining, result = {}, {}
	local winding = 0
	for index = 2, #points - 1 do
		winding = winding + turn(points[1], points[index], points[index + 1])
	end
	for index, point in ipairs(points) do
		remaining[winding > 0 and index or (#points + 1 - index)] = point
	end

	while #remaining > 3 do
		local removed = false
		for index, b in ipairs(remaining) do
			local a, c = remaining[(index - 2) % #remaining + 1], remaining[index % #remaining + 1]
			local orientation = turn(a, b, c)
			if math.abs(orientation) <= EPSILON then
				table.remove(remaining, index)
				removed = true
				break
			end
			if orientation > EPSILON then
				local occupied = false
				for _, point in ipairs(remaining) do
					if
						point ~= a
						and point ~= b
						and point ~= c
						and turn(a, b, point) >= -EPSILON
						and turn(b, c, point) >= -EPSILON
						and turn(c, a, point) >= -EPSILON
					then
						occupied = true
						break
					end
				end
				if not occupied then
					result[#result + 1] = { a, b, c }
					table.remove(remaining, index)
					removed = true
					break
				end
			end
		end
		if not removed then
			return nil
		end
	end
	result[#result + 1] = remaining
	return result
end

function PropertyZones.PreviewTriangles(zone)
	return triangles(zone.points)
end

local function separated(a, b)
	for index, first in ipairs(a) do
		local second = a[index % 3 + 1]
		local length = math.sqrt((second.x - first.x) ^ 2 + (second.y - first.y) ^ 2)
		if length > EPSILON then
			local minA, maxA = 0, turn(first, second, a[(index + 1) % 3 + 1]) / length
			local one = turn(first, second, b[1]) / length
			local two = turn(first, second, b[2]) / length
			local three = turn(first, second, b[3]) / length
			if math.max(one, two, three) <= minA + EPSILON or math.min(one, two, three) >= maxA - EPSILON then
				return true
			end
		end
	end
	return false
end

function PropertyZones.Overlap(left, right)
	local a, minA, maxA = PropertyZones.Normalize(left)
	local b, minB, maxB = PropertyZones.Normalize(right)
	if not a or not b then
		return nil
	end
	if maxA <= minB + EPSILON or maxB <= minA + EPSILON then
		return false
	end
	local first, second = triangles(a.points), triangles(b.points)
	if not first or not second then
		return nil
	end
	for _, firstTriangle in ipairs(first) do
		for _, secondTriangle in ipairs(second) do
			if not separated(firstTriangle, secondTriangle) and not separated(secondTriangle, firstTriangle) then
				return true
			end
		end
	end
	return false
end

function PropertyZones.Offset(zone, x, y, z)
	local normalized, minZ, maxZ = PropertyZones.Normalize(zone)
	if not normalized or not finite(x) or not finite(y) or not finite(z) then
		return nil
	end
	normalized.minZ, normalized.maxZ = minZ + z, maxZ + z
	for _, point in ipairs(normalized.points) do
		point.x, point.y, point.z = point.x + x, point.y + y, point.z + z
	end
	return PropertyZones.Normalize(normalized)
end

dofile("shared/property_zones.lua")

vector3 = function(x, y, z)
	return { x = x, y = y, z = z }
end

local function outline(vertices, minZ, maxZ)
	local points = {}
	for _, xy in ipairs(vertices) do
		points[#points + 1] = { x = xy[1], y = xy[2], z = minZ }
	end
	return { points = points, minZ = minZ, maxZ = maxZ, thickness = maxZ - minZ }
end

local room = { { 0, 0 }, { 4, 0 }, { 4, 4 }, { 0, 4 } }
local first = outline(room, 10, 12.8)
local firstFloor = assert(PropertyZones.Normalize(first))
local floors = { firstFloor }
for floor = 1, 6 do
	local nextFloor = assert(PropertyZones.Offset(first, 0, 0, floor * 2.8))
	for _, other in ipairs(floors) do
		assert(PropertyZones.Overlap(other, nextFloor) == false)
	end
	floors[#floors + 1] = nextFloor
end
assert(#floors == 7)
local normalized = floors[1]
assert(normalized.center.z == 11.4 and math.abs(normalized.thickness - 2.8) < 0.000001)
assert(PropertyZones.Contains(normalized, { x = 1, y = 1, z = 10 }))
assert(not PropertyZones.Contains(normalized, { x = 1, y = 1, z = 12.8 }))

assert(PropertyZones.Overlap(first, PropertyZones.Offset(first, 4, 0, 0)) == false)
assert(PropertyZones.Overlap(first, PropertyZones.Offset(first, 3.9, 0, 0)) == true)
assert(PropertyZones.Overlap(first, PropertyZones.Offset(first, 0, 0, 2.7)) == true)
assert(PropertyZones.Overlap(first, first) == true)

local irregular = outline({ { 0, 0 }, { 6, 0 }, { 6, 1 }, { 1, 1 }, { 1, 6 }, { 0, 6 } }, 10, 12.8)
local interiorOfNotch = outline({ { 2, 2 }, { 4, 2 }, { 4, 4 }, { 2, 4 } }, 10, 12.8)
assert(PropertyZones.Overlap(irregular, interiorOfNotch) == false)
assert(PropertyZones.Overlap(irregular, PropertyZones.Offset(interiorOfNotch, -1.5, 0, 0)) == true)
assert(PropertyZones.Overlap(irregular, irregular) == true)
assert(#PropertyZones.PreviewTriangles(assert(PropertyZones.Normalize(irregular))) == 4)
assert(not PropertyZones.Normalize(outline({ { 0, 0 }, { 4, 4 }, { 4, 0 }, { 0, 3 } }, 10, 12.8)))
assert(not PropertyZones.Normalize(outline(room, 13, 12)))
local clipped = outline(room, 10, 12)
clipped.maxZ = nil
assert(not PropertyZones.Normalize(clipped))

local copy = assert(PropertyZones.Offset(first, 7, -2, 6))
assert(copy.points[1].x == 7 and copy.points[1].y == -2 and copy.minZ == 16 and copy.maxZ == 18.8)
assert(first.minZ == 10 and first.points[1].x == 0)

local legacy = { points = first.points, thickness = 5 }
local legacyOptions = { thickness = 8 }
assert(PropertyZones.ApplyRuntime(legacyOptions, legacy) == legacyOptions)
assert(legacyOptions.thickness == 8 and legacyOptions.contains == nil)
assert(PropertyZones.Normalize(legacy).minZ == nil and legacy.thickness == 5)
local runtime = PropertyZones.ApplyRuntime({}, normalized)
assert(runtime.thickness == normalized.thickness and runtime:contains({ x = 1, y = 1, z = 11 }))
assert(runtime.points[1].z == normalized.center.z)
assert(not runtime:contains({ x = 1, y = 1, z = 13 }))

-- Match the existing JSON fields after reloading the geometry module.
dofile("shared/property_zones.lua")
local recovered = assert(PropertyZones.Normalize(copy))
assert(recovered.minZ == copy.minZ and recovered.maxZ == copy.maxZ and recovered.points[1].z == copy.points[1].z)
print("Housing zone floors, adjacency, overlap, irregular polygons, copies, legacy behavior and reload passed")

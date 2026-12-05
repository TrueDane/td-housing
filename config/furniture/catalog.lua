local categories = {
    sofa = { future_item = "furniture_sofa" },
    armchair = { future_item = "furniture_armchair" },
    chair = { future_item = "furniture_chair" },
    table = { future_item = "furniture_table" },
    bed = { future_item = "furniture_bed" },
    cabinet = { future_item = "furniture_cabinet" },
    shelf = { future_item = "furniture_shelf" },
    dresser = { future_item = "furniture_dresser" },
    lighting = { future_item = "furniture_lighting" },
    electronics = { future_item = "furniture_electronics" },
    appliance = { future_item = "furniture_appliance" },
    kitchen = { future_item = "furniture_kitchen" },
    bathroom = { future_item = "furniture_bathroom" },
    plant = { future_item = "furniture_plant" },
    wall_decor = { future_item = "furniture_wall_decor" },
    decoration = { future_item = "furniture_decoration" },
    outdoor = { future_item = "furniture_outdoor" },
    misc = { future_item = "furniture_misc" },
    door = {},
    wall = {},
    system = {},
    pending_review = {},
}

-- This layout is the existing catalog order used by the shop and server lookups.
local legacyGroups = {
    { key = "prerequisites", title = "Prerequisites" },
    { key = "couches", title = "Couches" },
    { key = "chairs", title = "Chairs" },
    { key = "storage", title = "Storage" },
    { key = "electronics", title = "Electronics" },
    { key = "beds", title = "Beds" },
    { key = "lighthing", title = "Lighthing" },
    { key = "tables", title = "Tables" },
    { key = "bathroom", title = "Bathroom" },
    { key = "wall_decorations", title = "Wall Decorations" },
    { key = "kitchen", title = "Kitchen" },
    { key = "plants", title = "Plants" },
    { key = "detailing", title = "Detailing" },
    { key = "doors", title = "Doors" },
    { key = "walls", title = "Walls" },
    { key = "misc", title = "Misc" },
}

local typedCategories = {
    storage = "system",
    clothing = "system",
    door = "door",
}

local groups = {}
for _, group in ipairs(legacyGroups) do
    group.items = {}
    group.last = 0
    groups[group.key] = group
end

local registered = {}
local categoryByModel = {}
TDHousingFurnitureCatalog = {}

local function validateItem(item, categoryId, location)
    assert(type(item) == "table", location .. " must be a catalog entry")
    assert(type(item.object) == "string" and item.object:match("^[%w_]+$"), location .. " has an invalid model name")
    assert(type(item.label) == "string" and item.label:find("%S"), location .. " has an empty label")
    assert(math.type(item.price) == "integer" and item.price >= 0, location .. " has an invalid price")
    assert(item.max == nil or (math.type(item.max) == "integer" and item.max > 0), location .. " has an invalid limit")
    assert(
        item.type == nil or typedCategories[item.type] == categoryId,
        location .. " has an incompatible furniture type"
    )
end

function TDHousingFurnitureCatalog.Register(categoryId, sections)
    assert(categories[categoryId], ("Unknown furniture category %s"):format(tostring(categoryId)))
    assert(not registered[categoryId], ("Furniture category %s was declared twice"):format(categoryId))
    assert(type(sections) == "table" and next(sections), ("Furniture category %s is empty"):format(categoryId))

    for groupId, entries in pairs(sections) do
        local group = assert(groups[groupId], ("Unknown legacy furniture group %s"):format(tostring(groupId)))
        assert(type(entries) == "table" and next(entries), ("Furniture group %s is empty"):format(groupId))

        for position, item in pairs(entries) do
            local location = ("Furniture %s / %s[%s]"):format(categoryId, groupId, tostring(position))
            assert(math.type(position) == "integer" and position > 0, location .. " has an invalid legacy position")
            assert(not group.items[position], location .. " reuses a legacy position")
            validateItem(item, categoryId, location)

            local model = item.object:lower()
            local previous = categoryByModel[model]
            assert(
                previous == nil or previous == categoryId,
                location .. " conflicts with another category for " .. model
            )
            categoryByModel[model] = categoryId
            group.items[position] = item
            group.last = math.max(group.last, position)
        end
    end

    registered[categoryId] = true
end

function TDHousingFurnitureCatalog.Publish()
    for categoryId in pairs(categories) do
        assert(registered[categoryId], ("Missing furniture category %s"):format(categoryId))
    end

    local catalog = {}
    for _, group in ipairs(legacyGroups) do
        assert(group.last > 0, ("Missing legacy furniture group %s"):format(group.key))
        for position = 1, group.last do
            assert(group.items[position], ("Missing legacy furniture position %s[%s]"):format(group.key, position))
        end
        catalog[#catalog + 1] = { category = group.title, items = group.items }
    end

    Config.Furnitures = catalog
    Config.FurnitureCategories = categories
    Config.FurnitureCategoryByModel = categoryByModel
end

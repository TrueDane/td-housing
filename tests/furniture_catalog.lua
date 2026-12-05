local function noop() end

local function environment(fields)
    return setmetatable(fields, { __index = _G })
end

local function execute(file, env)
    return assert(loadfile(file, "t", env))()
end

local function executeSharedConfig(file, env)
    local handle <close> = assert(io.open(file))
    -- Standalone Lua cannot parse Cfx hash literals in unrelated Housing configuration.
    local source = handle:read("*a"):gsub("`([^`]+)`", function(model)
        return string.format("%q", model)
    end)
    return assert(load(source, "@" .. file, "t", env))()
end

local function configEnvironment()
    return environment({
        exports = noop,
        vector2 = table.pack,
        vector3 = table.pack,
        vector4 = table.pack,
    })
end

local function serialize(value)
    if type(value) ~= "table" then
        return type(value) == "string" and string.format("%q", value) or tostring(value)
    end
    local keys = {}
    for key in pairs(value) do
        keys[#keys + 1] = key
    end
    table.sort(keys)
    local fields = {}
    for _, key in ipairs(keys) do
        fields[#fields + 1] = serialize(key) .. "=" .. serialize(value[key])
    end
    return "{" .. table.concat(fields, ",") .. "}"
end

local function fingerprint(value)
    local encoded = serialize(value)
    local hash = 0xcbf29ce484222325
    for index = 1, #encoded do
        hash = (hash ~ encoded:byte(index)) * 0x100000001b3
    end
    return string.format("%016x", hash)
end

if arg[1] == "--baseline" then
    local env = configEnvironment()
    executeSharedConfig(assert(arg[2], "Provide the legacy shared/config.lua"), env)
    print(fingerprint(env.Config.Furnitures))
    return
end

local shared
local manifest = setmetatable({
    shared_scripts = function(scripts)
        shared = scripts
    end,
}, {
    __index = function()
        return function()
            return noop
        end
    end,
})
execute("fxmanifest.lua", manifest)

local definitions = {}
local files = assert(io.popen("ls config/furniture/categories/*.lua"))
for file in files:lines() do
    definitions[#definitions + 1] = file
end
assert(files:close())
assert(#definitions == 21)

local function loadCatalog(visitRegistry)
    local env = configEnvironment()
    local inCatalog = false
    for _, file in ipairs(shared) do
        if file == "shared/config.lua" then
            executeSharedConfig(file, env)
            inCatalog = true
        elseif file == "config/furniture/catalog.lua" then
            assert(inCatalog and env.Config)
            execute(file, env)
            if visitRegistry then
                visitRegistry(env.TDHousingFurnitureCatalog)
            end
        elseif file == "config/furniture/categories/*.lua" then
            assert(inCatalog and env.TDHousingFurnitureCatalog)
            -- Registration must not depend on the ordering of the manifest glob.
            for index = #definitions, 1, -1 do
                execute(definitions[index], env)
            end
        elseif file == "config/furniture/publish.lua" then
            execute(file, env)
        elseif file == "config/shared.lua" then
            assert(env.Config.Furnitures and not env.TDHousingFurnitureCatalog)
            return env.Config
        end
    end
    error("Manifest did not load furniture before custom Housing configuration")
end

local config = loadCatalog()
local occurrences = {}
local rows, unique, duplicates = 0, 0, 0
for _, group in ipairs(config.Furnitures) do
    for _, entry in ipairs(group.items) do
        rows = rows + 1
        local model = entry.object:lower()
        assert(config.FurnitureCategories[config.FurnitureCategoryByModel[model]])
        occurrences[model] = (occurrences[model] or 0) + 1
    end
end
for model, category in pairs(config.FurnitureCategoryByModel) do
    assert(occurrences[model] and config.FurnitureCategories[category])
    unique = unique + 1
    if occurrences[model] > 1 then
        duplicates = duplicates + 1
    end
end
assert(#config.Furnitures == 16 and rows == 886 and unique == 879 and duplicates == 7)
assert(fingerprint(config.Furnitures) == "eefdacf5adc6031b", "Existing catalog data or order changed")

local itemCategories = 0
for category, data in pairs(config.FurnitureCategories) do
    if category == "door" or category == "wall" or category == "system" then
        assert(data.future_item == nil)
    else
        assert(data.future_item == "furniture_" .. category)
        itemCategories = itemCategories + 1
    end
end
assert(itemCategories == 18)
assert(config.FurnitureCategoryByModel.v_res_tre_wardrobe == "system")
assert(config.FurnitureCategoryByModel.v_corp_cabshelves01 == "cabinet")
assert(config.FurnitureCategoryByModel.v_ilev_frnkwarddr1 == "door")
assert(config.FurnitureCategoryByModel.ps_wall_aqua == "wall")

local function rejected(action, message)
    local ok, reason = pcall(action)
    assert(not ok and reason:find(message, 1, true), tostring(reason))
end

local function registry()
    local env = environment({})
    execute("config/furniture/catalog.lua", env)
    return env.TDHousingFurnitureCatalog
end

local valid = { object = "furniture_model", label = "Seat", price = 100 }
local builder = registry()
rejected(function()
    builder.Register("missing", { chairs = { valid } })
end, "Unknown furniture category")
rejected(function()
    builder.Register("chair", { chairs = { { object = "broken name", label = "Seat", price = 100 } } })
end, "invalid model name")
rejected(function()
    builder.Register("chair", { chairs = { { object = "seat", label = "Seat", price = -1 } } })
end, "invalid price")
rejected(function()
    builder.Register("chair", { chairs = { { object = "seat", label = "Seat", price = 0, type = "storage" } } })
end, "incompatible furniture type")
builder.Register("chair", { chairs = { valid } })
rejected(function()
    builder.Register("armchair", { chairs = { valid } })
end, "reuses a legacy position")
rejected(function()
    builder.Register("armchair", { chairs = { [2] = valid } })
end, "conflicts with another category")
rejected(function()
    builder.Publish()
end, "Missing furniture category")
rejected(function()
    loadCatalog(function(catalog)
        local register = catalog.Register
        catalog.Register = function(category, sections)
            if category == "sofa" then
                sections.couches[1] = nil
            end
            return register(category, sections)
        end
    end)
end, "Missing legacy furniture position couches[1]")
print("Furniture catalog validates 886 unchanged entries, 879 models, 18 mappings and reserved categories")

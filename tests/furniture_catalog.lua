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
assert(#definitions == 22)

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
local pendingRows, pendingModels = 0, 0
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
    if category == "pending_review" then
        pendingRows = pendingRows + occurrences[model]
        pendingModels = pendingModels + 1
    end
    if occurrences[model] > 1 then
        duplicates = duplicates + 1
    end
end
assert(#config.Furnitures == 16 and rows == 886 and unique == 879 and duplicates == 7)
assert(pendingRows == 45 and pendingModels == 44)
assert(fingerprint(config.Furnitures) == "eefdacf5adc6031b", "Existing catalog data or order changed")

local itemCategories = 0
local reserved = { door = true, wall = true, system = true, pending_review = true }
for category, data in pairs(config.FurnitureCategories) do
    if reserved[category] then
        assert(data.future_item == nil)
    else
        assert(data.future_item == "furniture_" .. category)
        itemCategories = itemCategories + 1
    end
end
assert(itemCategories == 18)
assert(config.FurnitureCategoryByModel.v_res_tre_wardrobe == "system")
local functionalWardrobe = config.Furnitures[1].items[2]
local ordinaryWardrobe = config.Furnitures[4].items[21]
assert(functionalWardrobe.object == ordinaryWardrobe.object and ordinaryWardrobe.object == "v_res_tre_wardrobe")
assert(functionalWardrobe.type == "clothing" and ordinaryWardrobe.type == nil)
assert(functionalWardrobe.price == 0 and functionalWardrobe.max == 2 and ordinaryWardrobe.price == 2500)
assert(config.FurnitureCategoryByModel.v_corp_cabshelves01 == "cabinet")
assert(config.FurnitureCategoryByModel.v_ilev_fa_frontdoor == "door")
assert(config.FurnitureCategoryByModel.ps_wall_aqua == "wall")

local expectedCategories = {
    sofa = { "imp_prop_impexp_sofabed_01a", "prop_t_sofa_02" },
    chair = {
        "v_corp_facebeanbag",
        "v_res_fh_pouf",
        "apa_mp_h_yacht_stool_01",
        "v_res_mbottoman",
        "prop_bar_stool_01",
    },
    outdoor = {
        "prop_yacht_lounger",
        "prop_yacht_seat_01",
        "prop_yacht_seat_02",
        "prop_yacht_seat_03",
        "prop_yacht_table_01",
        "prop_yacht_table_02",
        "prop_yacht_table_03",
    },
    decoration = { "v_res_m_candle", "v_res_fa_candle03", "apa_mp_h_acc_candles_01" },
    kitchen = { "prop_sandwich_01", "prop_drink_redwine", "prop_cs_burger_01", "prop_juice_dispenser" },
    pending_review = {
        "ba_wardrobe",
        "ba_prop_battle_lights_ceiling_l_a",
        "ba_prop_battle_lights_ceiling_l_b",
        "ba_prop_battle_lights_ceiling_l_c",
        "ba_prop_battle_lights_ceiling_l_d",
        "ba_prop_battle_lights_ceiling_l_e",
        "ba_prop_battle_lights_ceiling_l_f",
        "ba_prop_battle_lights_wall_l_a",
        "ba_prop_battle_lights_wall_l_b",
        "ba_prop_battle_lights_wall_l_c",
        "apa_mp_stilts_bed_art",
        "apa_mp_stilts_a_study_pics",
        "v_res_m_palmplant1",
        "v_20_ornaeagle",
        "prop_tumbler_01",
        "apa_mp_h_stn_sofa_daybed_01",
        "apa_mp_h_str_avunits_04",
        "v_ilev_frnkwarddr1",
    },
}
for category, models in pairs(expectedCategories) do
    for _, model in ipairs(models) do
        assert(config.FurnitureCategoryByModel[model] == category, model .. " should be in " .. category)
    end
end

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

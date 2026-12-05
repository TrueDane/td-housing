fx_version("cerulean")
game("gta5")

author("TrueDane Development")
description("TrueDane 3.0 housing engine based on ps-housing")
version("0.2.0-rc.4")
repository("https://github.com/TrueDane/td-housing")
td_repository("TrueDane/td-housing")

ui_page("html/index.html")

dependencies({
	"td_bridge",
	"ox_lib",
	"oxmysql",
	"fivem-freecam",
})

shared_scripts({
	"@td_bridge/init.lua",
	"@ox_lib/init.lua",
	"shared/config.lua",
	"config/furniture/catalog.lua",
	"config/furniture/categories/*.lua",
	"config/furniture/publish.lua",
	"config/shared.lua",
	"locales/rental_furniture.lua",
	"shared/framework.lua",
	"shared/property_capabilities.lua",
	"shared/property_zones.lua",
})

client_scripts({
	"config/client.lua",
	"client/shell.lua",
	"client/apartment.lua",
	"client/cl_property.lua",
	"client/client.lua",
	"client/modeler.lua",
	"client/integrations/wardrobe.lua",
	"client/integrations/qbx_properties.lua",
	"client/modules/property_capabilities.lua",
	"client/modules/furniture_items.lua",
	"client/modules/rental_placement.lua",
	"client/modules/property_zone_editor.lua",
	"client/migrate.lua",
})

server_scripts({
	"@oxmysql/lib/MySQL.lua",
	"server/legacy_registration_guard.lua",
	"server/repositories/property_repository.lua",
	"server/repositories/furniture_item_repository.lua",
	"server/repositories/legacy_appearance_repository.lua",
	"server/repositories/legacy_apartment_repository.lua",
	"server/services/legacy_property_service.lua",
	"server/sv_property.lua",
	"server/legacy_registration_restore.lua",
	"server/services/ownership_service.lua",
	"server/services/property_capability_service.lua",
	"server/services/furniture_item_service.lua",
	"server/services/property_zone_service.lua",
	"server/services/rental_provisioning_service.lua",
	"server/services/property_mutation_service.lua",
	"server/services/legacy_guard_service.lua",
	"server/services/appearance_service.lua",
	"server/services/legacy_apartment_migration_service.lua",
	"server/modules/property_capabilities.lua",
	"server/modules/furniture_items.lua",
	"server/modules/public_api.lua",
	"server/modules/legacy_compatibility.lua",
	"server/server.lua",
	"server/migrate.lua",
})

files({
	"html/**",
	"stream/starter_shells_k4mb1.ytyp",
	"stream/**.ytyp",
})

-- Fix for "stuck in black loading screen"
data_file("DLC_ITYP_REQUEST")("x64c:/levels/gta5/interiors/int_props/int_corporate.rpf/int_corporate.ytyp")
data_file("DLC_ITYP_REQUEST")("x64c:/levels/gta5/interiors/int_props/int_industrial.rpf/int_industrial.ytyp")
data_file("DLC_ITYP_REQUEST")("x64c:/levels/gta5/interiors/int_props/int_lev_des.rpf/int_lev_des.ytyp")
data_file("DLC_ITYP_REQUEST")("x64c:/levels/gta5/interiors/int_props/int_residential.rpf/int_residential.ytyp")
data_file("DLC_ITYP_REQUEST")("x64c:/levels/gta5/interiors/int_props/int_retail.rpf/int_retail.ytyp")
data_file("DLC_ITYP_REQUEST")("x64c:/levels/gta5/interiors/int_props/int_services.rpf/int_services.ytyp")
data_file("DLC_ITYP_REQUEST")("starter_shells_k4mb1.ytyp")
data_file("DLC_ITYP_REQUEST")("stream/**.ytyp")

this_is_a_map("yes")

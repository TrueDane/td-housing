local function notify(message, kind)
	TD.Notify({ title = "TD-Housing", description = message, type = kind })
end

local function currentProperty()
	for id, property in pairs(PropertiesTable) do
		if property.inProperty then
			return tostring(id)
		end
	end
end

exports("UseFurnitureItem", function(_, slot)
	local propertyId = currentProperty()
	local slotId = type(slot) == "table" and slot.slot or slot
	if not propertyId or Modeler.IsMenuActive then
		return
	end
	local item = TD.Callback.Await("td_housing:server:inspectFurnitureItem", propertyId, slotId)
	if not item then
		return notify("Møblet kan ikke placeres her.", "error")
	end

	Modeler:OpenMenu(propertyId)
	if not Modeler.IsMenuActive then
		return
	end
	Modeler.inventoryPlacement = { propertyId = propertyId, slot = slotId, serial = item.serial, token = item.token }
	SendNUIMessage({
		action = "setFurnituresData",
		data = {
			{ category = "Inventory", items = { { object = item.object, label = item.label, price = 0, max = 1 } } },
		},
	})
	SendNUIMessage({ action = "setFurniturePlacementMode", data = true })
	notify("Vælg møblet, placér det, og bekræft placeringen i kurven.", "inform")
end)

RegisterCommand("furniturerecovery", function()
	local count = TD.Callback.Await("td_housing:server:recoverFurnitureItems", currentProperty())
	notify(
		("Møbler udleveret: %d. Afventende møbler bliver stående til senere afhentning."):format(count or 0),
		"inform"
	)
end, false)

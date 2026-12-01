local service = TDHousing.FurnitureItemService

TD.Callback.Register("td_housing:server:buyFurnitureItems", function(source, propertyId, items, garden, request)
	local result, reason = TDHousing.PropertyCapabilityService.BuyFurniture(source, propertyId, items, garden, request)
	return { ok = result ~= nil, count = result and result.count, reason = reason }
end)

TD.Callback.Register("td_housing:server:inspectFurnitureItem", service.Inspect)
TD.Callback.Register(
	"td_housing:server:placeFurnitureItem",
	function(source, propertyId, slot, serial, token, position, rotation)
		local ok, reason = service.Place(source, propertyId, slot, serial, token, position, rotation)
		return { ok = ok, reason = reason }
	end
)

TD.Callback.Register("td_housing:server:recoverFurnitureItems", service.Recover)

exports("CollectRentalFurniture", function(source, contractId, identifier)
	if GetInvokingResource() == "td_rentals" then
		return service.CollectRental(source, contractId, identifier)
	end
end)

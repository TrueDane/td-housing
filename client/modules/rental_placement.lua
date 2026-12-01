local capturing = false

exports("CaptureRentalPlacement", function(prompt)
	if GetInvokingResource() ~= "td_rentals" or capturing or type(prompt) ~= "string" then
		return nil
	end

	capturing = true
	while GetResourceState("td_rentals") == "started" do
		Wait(0)
		BeginTextCommandDisplayHelp("STRING")
		AddTextComponentSubstringPlayerName(prompt)
		EndTextCommandDisplayHelp(0, false, false, -1)

		if IsControlJustPressed(0, 177) then
			capturing = false
			return nil
		end

		if IsControlJustPressed(0, 38) then
			local ped = PlayerPedId()
			local position = GetEntityCoords(ped)
			capturing = false
			return {
				position = { x = position.x, y = position.y, z = position.z - 1.0 },
				rotation = { x = 0, y = 0, z = GetEntityHeading(ped) },
			}
		end
	end
	capturing = false
end)

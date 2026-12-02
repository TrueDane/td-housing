TDHousing = TDHousing or {}
TDHousing.PropertyRepository = TDHousing.PropertyRepository or {}

local PropertyRepository = TDHousing.PropertyRepository

local function encode(value)
	return json.encode(value or {})
end

function PropertyRepository.WhenReady(callback)
	return MySQL.ready(callback)
end

function PropertyRepository.GetAll()
	return MySQL.query.await("SELECT * FROM properties WHERE rental_provisioning = 0") or {}
end

-- A location-only snapshot for authorized server-side product integrations.
-- Never include owner citizen IDs, access lists or private housing metadata.
function PropertyRepository.GetMapEntries()
	return MySQL.query.await([[
        SELECT property_id, street, region, apartment, door_data, zone_data,
            CASE
                WHEN owner_citizenid IS NULL OR owner_citizenid = '' THEN 0
                ELSE 1
            END AS is_owned
        FROM properties
        WHERE rental_provisioning = 0 AND rental_unit_key IS NULL
        ORDER BY property_id ASC
    ]]) or {}
end

function PropertyRepository.Create(data)
	return MySQL.insert.await(
		[[
        INSERT INTO properties (
            owner_citizenid,
            street,
            region,
            description,
            has_access,
            extra_imgs,
            furnitures,
            for_sale,
            price,
            shell,
            apartment,
            door_data,
            garage_data,
            zone_data
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
    ]],
		{
			data.owner,
			data.street,
			data.region,
			data.description,
			encode(data.has_access),
			encode(data.extra_imgs),
			encode(data.furnitures),
			data.for_sale ~= nil and data.for_sale or 1,
			data.price or 0,
			data.shell or "",
			data.apartment,
			encode(data.door_data),
			encode(data.garage_data),
			encode(data.zone_data),
		}
	)
end

-- A stable unit key makes this reservation recoverable when an INSERT response is lost.
-- Drafts remain outside the live Housing registry until physical provisioning succeeds.
function PropertyRepository.ReserveRentalDraft(unitKey, label, draft)
	MySQL.update.await(
		[[
        INSERT INTO properties (rental_unit_key, rental_provisioning, rental_draft, street,
            shell, for_sale, price, has_access, access_data, furnitures)
        VALUES (?, 1, ?, ?, 'mlo', 0, 0, '[]', '[]', '[]')
        ON DUPLICATE KEY UPDATE property_id = property_id
    ]],
		{ unitKey, draft, label }
	)

	return MySQL.single.await(
		[[
        SELECT property_id, rental_provisioning, rental_draft
        FROM properties WHERE rental_unit_key = ?
    ]],
		{ unitKey }
	)
end

-- Claim before any provider write. A claimed draft can only be removed after
-- reconciliation of every external door, so it cannot use the draft cancellation.
function PropertyRepository.ClaimRentalDraft(unitKey, propertyId)
	return MySQL.update.await(
		[[
        UPDATE properties SET rental_provisioning = 2
        WHERE rental_unit_key = ? AND property_id = ? AND rental_provisioning = 1
    ]],
		{ unitKey, propertyId }
	) == 1
end

function PropertyRepository.CancelUnclaimedRentalDraft(unitKey, propertyId)
	return MySQL.update.await(
		[[
        DELETE FROM properties
        WHERE rental_unit_key = ? AND property_id = ? AND rental_provisioning = 1
    ]],
		{ unitKey, propertyId }
	) == 1
end

function PropertyRepository.GetRentalDraft(unitKey)
	return MySQL.single.await("SELECT * FROM properties WHERE rental_unit_key = ?", { unitKey })
end

function PropertyRepository.UpdateRentalStorage(propertyId, contractId, storage)
	return MySQL.update.await(
		[[
        UPDATE properties SET storage_data = ?
        WHERE property_id = ?
            AND JSON_UNQUOTE(JSON_EXTRACT(storage_data, '$.rental_contract')) = ?
            AND COALESCE(JSON_UNQUOTE(JSON_EXTRACT(storage_data, '$.rental_closing')), 'false') = 'false'
    ]],
		{ encode(storage), propertyId, contractId }
	) == 1
end

function PropertyRepository.GetPropertyZones(propertyId)
	return MySQL.query.await(
		[[
        SELECT zone_data, rental_draft, rental_provisioning
        FROM properties
        WHERE property_id <> ? AND (zone_data IS NOT NULL OR rental_draft IS NOT NULL)
    ]],
		{ propertyId }
	)
end

function PropertyRepository.PublishRentalDraft(unitKey, propertyId, draft)
	return MySQL.update.await(
		[[
        UPDATE properties SET rental_provisioning = 0, zone_data = ?, door_data = ?,
            furnitures = ?, furniture_mode = 'fixed', storage_data = ?, wardrobe_data = ?,
            extra_imgs = '[]', garage_data = '{}'
        WHERE rental_unit_key = ? AND property_id = ? AND rental_provisioning = 2
            AND owner_citizenid IS NULL AND for_sale = 0
    ]],
		{
			encode(draft.zone),
			encode({ count = #draft.doors }),
			encode(draft.furnitures),
			encode(draft.storage),
			encode({ enabled = true, maxPlacements = 1 }),
			unitKey,
			propertyId,
		}
	) == 1
end

function PropertyRepository.GetOwnedApartment(identifier)
	return MySQL.single.await(
		[[
        SELECT *
        FROM properties
        WHERE owner_citizenid = ?
          AND apartment IS NOT NULL
          AND apartment <> ''
        LIMIT 1
    ]],
		{
			identifier,
		}
	)
end

function PropertyRepository.GetCapabilities(propertyId)
	return MySQL.single.await(
		[[
        SELECT property_id, owner_citizenid, has_access, access_data,
            furniture_mode, storage_data, wardrobe_data
        FROM properties
        WHERE property_id = ?
    ]],
		{
			propertyId,
		}
	)
end

-- Only trusted server resources may consume the owner identifier registry.
-- The public Realtor endpoint performs its own users-view permission check.
function PropertyRepository.GetOwnerRegistryEntries()
	return MySQL.query.await([[
        SELECT property_id, owner_citizenid, street, region, apartment
        FROM properties
        WHERE owner_citizenid IS NOT NULL AND owner_citizenid <> ''
        ORDER BY owner_citizenid ASC, property_id ASC
    ]]) or {}
end

function PropertyRepository.GetOwnedByIdentifier(identifier)
	return MySQL.query.await(
		[[
        SELECT property_id, owner_citizenid, street, region, description, apartment
        FROM properties
        WHERE owner_citizenid = ?
        ORDER BY COALESCE(street, apartment, CAST(property_id AS CHAR)) ASC
    ]],
		{
			identifier,
		}
	) or {}
end

function PropertyRepository.UpdateCapabilities(propertyId, data)
	return MySQL.update.await(
		[[
        UPDATE properties
        SET access_data = ?,
            has_access = ?,
            furniture_mode = ?,
            storage_data = ?,
            wardrobe_data = ?,
            updated_at = CURRENT_TIMESTAMP
        WHERE property_id = ?
    ]],
		{
			encode(data.accessData),
			encode(data.legacyAccess),
			data.furnitureMode,
			encode(data.storage),
			encode(data.wardrobe),
			propertyId,
		}
	)
end

function PropertyRepository.UpdateAccess(propertyId, accessData, legacyAccess)
	return MySQL.update.await(
		[[
        UPDATE properties
        SET access_data = ?,
            has_access = ?,
            updated_at = CURRENT_TIMESTAMP
        WHERE property_id = ?
    ]],
		{
			encode(accessData),
			encode(legacyAccess),
			propertyId,
		}
	)
end

function PropertyRepository.UpdateLegacyAccess(propertyId, legacyAccess)
	return MySQL.update.await(
		[[
        UPDATE properties
        SET has_access = ?,
            updated_at = CURRENT_TIMESTAMP
        WHERE property_id = ?
    ]],
		{
			encode(legacyAccess),
			propertyId,
		}
	)
end

function PropertyRepository.UpdateFurniture(propertyId, furnitures)
	local legacy = {}
	for _, furniture in ipairs(furnitures) do
		if not furniture.furniture_serial then
			legacy[#legacy + 1] = furniture
		end
	end
	return MySQL.update.await(
		[[
        UPDATE properties
        SET furnitures = ?,
            updated_at = CURRENT_TIMESTAMP
        WHERE property_id = ?
    ]],
		{
			encode(legacy),
			propertyId,
		}
	)
end

function PropertyRepository.UpdateOwner(propertyId, identifier)
	return MySQL.update.await(
		[[
        UPDATE properties
        SET owner_citizenid = ?,
            updated_at = CURRENT_TIMESTAMP
        WHERE property_id = ?
    ]],
		{
			identifier,
			propertyId,
		}
	)
end

function PropertyRepository.UpdateDescription(propertyId, description)
	return MySQL.update.await(
		[[
        UPDATE properties
        SET description = ?,
            updated_at = CURRENT_TIMESTAMP
        WHERE property_id = ?
    ]],
		{
			description,
			propertyId,
		}
	)
end

function PropertyRepository.UpdatePrice(propertyId, price)
	return MySQL.update.await(
		[[
        UPDATE properties
        SET price = ?,
            updated_at = CURRENT_TIMESTAMP
        WHERE property_id = ?
    ]],
		{
			price,
			propertyId,
		}
	)
end

function PropertyRepository.UpdateForSale(propertyId, forSale)
	return MySQL.update.await(
		[[
        UPDATE properties
        SET for_sale = ?,
            updated_at = CURRENT_TIMESTAMP
        WHERE property_id = ?
    ]],
		{
			forSale and 1 or 0,
			propertyId,
		}
	)
end

function PropertyRepository.UpdateShell(propertyId, shell)
	return MySQL.update.await(
		[[
        UPDATE properties
        SET shell = ?,
            updated_at = CURRENT_TIMESTAMP
        WHERE property_id = ?
    ]],
		{
			shell,
			propertyId,
		}
	)
end

function PropertyRepository.UpdateGarage(propertyId, garage)
	return MySQL.update.await(
		[[
        UPDATE properties
        SET garage_data = ?,
            updated_at = CURRENT_TIMESTAMP
        WHERE property_id = ?
    ]],
		{
			encode(garage),
			propertyId,
		}
	)
end

function PropertyRepository.UpdateImages(propertyId, images)
	return MySQL.update.await(
		[[
        UPDATE properties
        SET extra_imgs = ?,
            updated_at = CURRENT_TIMESTAMP
        WHERE property_id = ?
    ]],
		{
			encode(images),
			propertyId,
		}
	)
end

function PropertyRepository.UpdateDoor(propertyId, door, street, region)
	return MySQL.update.await(
		[[
        UPDATE properties
        SET door_data = ?,
            street = ?,
            region = ?,
            updated_at = CURRENT_TIMESTAMP
        WHERE property_id = ?
    ]],
		{
			encode(door),
			street,
			region,
			propertyId,
		}
	)
end

function PropertyRepository.UpdateApartment(propertyId, apartment)
	return MySQL.update.await(
		[[
        UPDATE properties
        SET apartment = ?,
            updated_at = CURRENT_TIMESTAMP
        WHERE property_id = ?
    ]],
		{
			apartment,
			propertyId,
		}
	)
end

function PropertyRepository.Delete(propertyId)
	return MySQL.update.await("DELETE FROM properties WHERE property_id = ?", {
		propertyId,
	})
end

TDHousing.FurnitureItemRepository = {}
local repository = TDHousing.FurnitureItemRepository

function repository.Order(holder, request)
	return MySQL.single.await(
		"SELECT id, buyer, price, state FROM td_housing_furniture_orders WHERE buyer = ? AND request_key = ?",
		{ holder, request }
	)
end

function repository.CreateOrder(holder, request, price, items)
	local id = MySQL.scalar.await("SELECT UUID()")
	local queries = {
		{
			query = "INSERT INTO td_housing_furniture_orders (id, buyer, request_key, price) VALUES (?, ?, ?, ?)",
			values = { id, holder, request, price },
		},
	}
	for _, item in ipairs(items) do
		queries[#queries + 1] = {
			query = [[
                INSERT INTO td_housing_furniture_items (serial, token, order_id, model, label, furniture_type, holder)
                VALUES (UUID(), UUID(), ?, ?, ?, NULLIF(?, ''), ?)
            ]],
			values = { id, item.object, item.label, item.type or "", holder },
		}
	end
	return MySQL.transaction.await(queries)
end

function repository.SetOrder(id, state)
	return MySQL.update.await(
		"UPDATE td_housing_furniture_orders SET state = ? WHERE id = ? AND state = 'payment'",
		{ state, id }
	) == 1
end

function repository.Unpaid(holder)
	return MySQL.query.await(
		"SELECT id, buyer, price, state FROM td_housing_furniture_orders WHERE buyer = ? AND state = 'payment' ORDER BY id",
		{ holder }
	)
end

local function query(sql, values)
	return MySQL.query.await(sql, values)
end

function repository.Get(serial)
	return MySQL.single.await(
		[[
        SELECT i.*, o.state AS payment_state FROM td_housing_furniture_items i
        JOIN td_housing_furniture_orders o ON o.id = i.order_id WHERE i.serial = ?
    ]],
		{ serial }
	)
end

function repository.Deliveries(holder)
	return query(
		[[
        SELECT i.* FROM td_housing_furniture_items i
        JOIN td_housing_furniture_orders o ON o.id = i.order_id
        WHERE i.holder = ? AND o.state = 'paid'
            AND (i.state = 'delivery' OR (i.state = 'returning' AND i.contract_id IS NULL))
        ORDER BY i.serial
    ]],
		{ holder }
	)
end

function repository.Placements(propertyId)
	return query("SELECT * FROM td_housing_furniture_items WHERE property_id = ? AND state = 'placed'", { propertyId })
end

function repository.Contract(contractId)
	return query("SELECT * FROM td_housing_furniture_items WHERE contract_id = ?", { contractId })
end

function repository.HasArchivedItems(contractId, holder)
	return MySQL.scalar.await(
		[[SELECT EXISTS (
            SELECT 1 FROM td_housing_furniture_items WHERE contract_id = ?
                AND BINARY holder = BINARY ? AND state IN ('archived', 'returning')
        )]],
		{ contractId, holder }
	) == 1
end

function repository.PendingPlacements(holder)
	return query("SELECT * FROM td_housing_furniture_items WHERE holder = ? AND state = 'placing'", { holder })
end

function repository.ActiveReturns(contractId, holder)
	return query(
		[[SELECT * FROM td_housing_furniture_items
        WHERE contract_id = ? AND holder = ? AND state = 'returning']],
		{ contractId, holder }
	)
end

function repository.BeginPlacement(row, actor, propertyId, contractId, placement)
	return MySQL.update.await(
		[[
        UPDATE td_housing_furniture_items SET state = 'placing', holder = ?, property_id = ?,
            contract_id = NULLIF(?, ''), placement = ?, operation_id = UUID()
        WHERE serial = ? AND token = ? AND state = 'carried'
    ]],
		{ actor, propertyId, contractId or "", json.encode(placement), row.serial, row.token }
	) == 1
end

function repository.SetPlaced(row, placement)
	return MySQL.update.await(
		[[
        UPDATE td_housing_furniture_items SET placement = ?, state = 'placed'
        WHERE serial = ? AND token = ? AND state IN ('placing', 'placed')
    ]],
		{ json.encode(placement), row.serial, row.token }
	) == 1
end

function repository.Release(row, from)
	return MySQL.update.await(
		[[
        UPDATE td_housing_furniture_items SET state = 'carried', property_id = NULL,
            contract_id = NULL, placement = NULL, operation_id = NULL
        WHERE serial = ? AND token = ? AND state = ?
    ]],
		{ row.serial, row.token, from }
	) == 1
end

function repository.BeginReturn(row, from)
	return MySQL.update.await(
		[[
        UPDATE td_housing_furniture_items SET state = 'returning', token = UUID(), placement = NULL
        WHERE serial = ? AND token = ? AND state = ?
    ]],
		{ row.serial, row.token, from }
	) == 1
end

function repository.Archive(row)
	return MySQL.update.await(
		[[
        UPDATE td_housing_furniture_items SET state = 'archived', placement = NULL
        WHERE serial = ? AND token = ? AND state IN ('placed', 'returning', 'placing')
    ]],
		{ row.serial, row.token }
	) == 1
end

-- Failed operations rotate the operation token only for a not-yet-issued item.
function repository.RetryReturn(row)
	return MySQL.update.await(
		[[
        UPDATE td_housing_furniture_items SET token = UUID()
        WHERE serial = ? AND token = ? AND state IN ('returning', 'delivery')
    ]],
		{ row.serial, row.token }
	) == 1
end

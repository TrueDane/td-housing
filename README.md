# TD-Housing

TD-Housing is the TrueDane 3.0 housing engine.

It owns the physical and persistent housing layer used by products such as `td-realtor`:

- property registration and lookup;
- shells, MLOs and entry state;
- ownership;
- resident and guest access;
- garages;
- furniture;
- stash and wardrobe capabilities;
- property-specific feature settings.

Valuation, auctions, sales and Realtor leases belong in `td-realtor`. NPC rental contracts and billing belong in `td_rentals`.
External resources must integrate through the TD-Housing public API instead of reading or writing the Housing database directly.

## Architecture

The TrueDane 3.0 path follows these boundaries:

```text
External product
    -> TD-Housing public export
    -> service
    -> repository
    -> Housing database
    -> in-memory property state / client synchronization
```

Framework and provider access is isolated behind `td_bridge` or explicit integration adapters. New TrueDane code must use stable TrueDane boundaries instead of calling framework/provider resources directly.

The migrated runtime now routes player lifecycle, notifications, target/radial, inventory/stash state, MLO door lifecycle, garage integration, weather sync, spawn, wardrobe/appearance and first-character compatibility through `td_bridge`.

Legacy apartment persistence is isolated behind repository/service boundaries. Runtime property files do not access MySQL directly.

Legacy `ps-housing:*` events remain internally for compatibility with the inherited client runtime, but they are not the public integration contract for other TrueDane resources.

## Dependencies

Required runtime resources:

- `td_bridge` 0.7.0+;
- `ox_lib`;
- `oxmysql`;
- `fivem-freecam`;
- a doorlock provider selected in `td_bridge` (`ox_doorlock` or `qb_doorlock`).

Optional capabilities depend on configured bridge providers:

- garage: `qbx_garages` or `qb_garages`;
- weather sync: compatible QB/QBX weather provider;
- spawn: configured spawn provider;
- appearance/wardrobe: configured appearance provider;
- legacy apartment stash migration: supported inventory provider.

Provider-specific resources must start before TD-Housing when selected.

## Dedicated NPC rental properties

Rental properties require Bridge `0.10.0-rc.1`, the patched ox_doorlock provider and the restricted ox_inventory capability. Use a dedicated unowned MLO, an accurate MLO polygon, one fixed storage placement, a wardrobe placement and named Housing MLO doors. Keep dedicated units out of Realtor listings.

Only the `td_rentals` server resource may call `ConfigureRental`, `ConfirmRentalVacant`, `SyncRental`, `ValidateNewRentalStash` and `OpenRentalPickup`. Rental management is persisted in the existing Housing capability data. Each contract uses its own restricted inventory. Residents can access it while inside the MLO, and guests receive door access. Closing confirms session invalidation, durable door changes and removal from the MLO before Housing acknowledges success. Archived pickups use a separate, withdrawal-only opening for the matching character.

A nonempty or unreadable legacy property stash prevents adoption. Reconcile it using the rental upgrade guide before enabling the unit. Ordinary properties continue to use the standard ownership, access and property stash paths.

## Public server API

The TrueDane integration contract exposes:

Rentals can call `ExecuteRentalProvisioning(operation, ...)` for a single
result with `ok`, `value` and optional `data`, or with `ok = false` and a
failure `code`. The available operations are `ValidateRentalPlacement`,
`ProvisionRental`, `ConfigureRental` and `ConfirmRentalVacant`. The
standalone exports remain available to their authorized caller.

New assignable rental apartments may be provisioned without fixed fixtures
by the Rentals service. Their active resident assigns a placed personal
Furniture Item using the housing radial menu. `Config.RentalFurnitureModels`
limits eligible ordinary catalog models per function. Storage follows the
contract independent of the selected object. Packing or reassigning it
revokes the previous target and active restricted storage session. Fixed
fixtures in existing rentals are retained.

```lua
exports['td-housing']:RegisterProperty(propertyData, preventEnter, playerSource)
exports['td-housing']:GetProperty(propertyId)
exports['td-housing']:GetOwnedProperties(identifier)
exports['td-housing']:GetPropertyMapEntries()
exports['td-housing']:GetPropertyOwnerEntries()

exports['td-housing']:SetOwner(propertyId, identifier)
exports['td-housing']:UpdateShell(propertyId, shell)
exports['td-housing']:UpdateGarage(propertyId, garage)
exports['td-housing']:UpdateImages(propertyId, images)

exports['td-housing']:GetPropertyCapabilities(propertyId)
exports['td-housing']:ApplyPropertySettings(propertyId, settings)
exports['td-housing']:GrantAccess(propertyId, identifier, role)
exports['td-housing']:RevokeAccess(propertyId, identifier)
```

### Access roles

Supported public access roles are:

- `owner` — derived from property ownership;
- `resident` — intended for tenants and other trusted residents;
- `guest` — door access without resident feature-management permissions;
- `visitor` — derived for players without access.

TD-Realtor rentals use `resident` access without transferring ownership.

### Property settings

`ApplyPropertySettings` supports the generic capability configuration used by Realtor and future products:

```lua
{
    furnitureMode = 'player', -- player | fixed | disabled
    storage = {
        enabled = true,
        maxPlacements = 1,
    },
    wardrobe = {
        enabled = true,
        maxPlacements = 1,
    },
}
```

All protected state changes are validated server-side. Client state must not be treated as authoritative.

## Provider boundaries

TD-Housing does not call configured framework/provider resources directly from the migrated runtime.

Examples:

```lua
TD.Garage.RegisterHouse(source, garageId, garageData)
TD.Weather.SetSync(source, enabled)
TD.Spawn.Open(characterData)
TD.Appearance.OpenWardrobe()
TD.Appearance.CreateFirstCharacter(source)
TD.Inventory.ImportLegacyStash(...)
```

The `qbx_properties` compatibility hook is isolated in a named client integration instead of the Housing core.

## Database

Base schema:

```text
sql/td_housing.sql
```

Apply migrations in order:

```text
migrations/001_property_capabilities.sql
migrations/002_remove_framework_owner_fk.sql
```

TD-Housing owns the `properties` table. Other TrueDane resources must not join against or mutate that table directly; use the public API instead.

Database access in the migrated server runtime is centralized in repositories. Legacy-compatible mutation flows are routed through services instead of issuing SQL directly from `server.lua` or `sv_property.lua`.

Existing property data must be preserved during migration.

## Suggested start order

A typical development order is:

```cfg
ensure oxmysql
ensure ox_lib

# Framework/providers selected by td_bridge
ensure qbx_core
# ensure ox_inventory
# ensure ox_target

# Optional providers used by Housing
ensure ox_doorlock
ensure qbx_garages

ensure td_bridge
ensure fivem-freecam
ensure td-housing

# Products using Housing start afterwards
ensure td-business
ensure nrp_tablet
ensure td-realtor
```

Adjust provider names to the server configuration.

## CI

The repository CI verifies:

- StyLua formatting for migrated Lua;
- Lua 5.4 syntax;
- provider-boundary rules for the migrated runtime;
- server-side garage ownership validation;
- repository/service persistence boundaries;
- property capability tests;
- property capability service tests, including stable stash IDs and safe removal;
- property mutation service tests;
- NUI dependency installation;
- NUI typecheck;
- NUI production build.

A green CI does not replace an in-game smoke test.

## Dev-server smoke test

Before release, test at minimum:

1. clean server/resource startup;
2. existing properties load after restart;
3. shell property entry/exit;
4. MLO door access;
5. owner access;
6. `resident` access;
7. guest access restrictions;
8. stash placement/opening;
9. verify a non-empty stash cannot be removed;
10. verify stash contents remain attached to the same furniture after restart/reordering;
11. wardrobe placement/use;
12. furniture modes `player`, `fixed` and `disabled`;
13. owner garage registration/use with the selected garage provider;
14. verify a non-owner cannot register another property's garage;
15. weather sync across shell entry/exit;
16. spawn flow;
17. first-character/appearance flow;
18. `RegisterProperty`;
19. `SetOwner`;
20. `UpdateShell`;
21. `UpdateGarage`;
22. `UpdateImages`;
23. access grant/revoke persistence;
24. restart persistence after mutations;
25. TD-Realtor sale ownership transfer;
26. TD-Realtor rental start/end flow.

Record Resmon idle and active figures before release.

## Development rules

Before a release:

- migrated Lua must pass StyLua and Lua 5.4 syntax checks;
- NUI must pass typecheck and production build;
- new framework/provider access must use `td_bridge` or an approved isolated integration;
- protected mutations must be server-authoritative;
- database access for migrated domain logic belongs in repositories;
- domain rules belong in services;
- temporary debug/test commands and release-preparation workflows must not ship;
- README, CHANGELOG and migrations must match the release;
- relevant in-game smoke tests and Resmon measurements must be recorded.


### Rental property reservation schema

For upgrades, apply `migrations/003_rental_property_reservations.sql` before
starting Housing. Fresh installations get the same columns from
`sql/td_housing.sql`. The unique rental unit key gives an interrupted
reservation a stable property ID. Draft and claimed records are excluded from
Housing startup and the location registry. A draft can be cancelled before it
is claimed. Claimed records require reconciliation of external doors before
they can be removed.

To verify the migration in an isolated MariaDB instance with permission to
create a disposable schema:

```sh
python3 tests/sql/rental_property_reservations.py mariadb --socket=/path/to/test.sock
```

The reservation is the first persistence boundary of provisioning. A rental
orchestrator must claim it before issuing the first door write. The claim is
durable across resource restarts. A retry of the same unit key returns the
stored payload and state, allowing the service to compare intent before
resuming. Pending rows have no owner and are marked unavailable for sale.

### Runtime provisioning integration

`ProvisionRental` and `ValidateRentalPlacement` are server exports scoped to
`td_rentals`. The service validates geometry and occupancy risk, claims the
durable Housing reservation and publishes the furnished, rental-managed MLO
only after all door operations return success. Claimed reservations retain the
validated door specifications. A retry uses those specifications and the same
Housing ID. Provisioned rentals are omitted from the Realtor Housing registry.

The Bridge door provider must advertise `doorlock.ensureRestricted` and expose
`TD.Door.EnsureRestricted({ name, model, heading, coords })`. Each call must
atomically persist a locked, restricted door with an empty character list.
An identical existing restricted door should be returned as success. Conflicting
names, physical doors or access rules must be refused without mutation. The
provider must reconcile a persisted insert whose response was interrupted
before the door entered its in-memory registry. Ordinary door creation lacks
these guarantees.

Until the matching Bridge and Ox provider versions are installed, the
preflight returns `RESTRICTED_DOOR_PROVISIONING_UNAVAILABLE` before allocating a
Housing reservation. The Housing regression suite uses a provider double to
exercise interruption and replay.

## Shared 3D property editor

Open the editor with the client export `StartPropertyZoneEditor()`. It returns
a validated draft with `points`, `minZ`, `maxZ`, `thickness`, `area` and
`center`. Realtor and Rentals use this export. The old Realtor editor exports
remain compatibility wrappers.

- Use **C** to add and remove vertices and **K** to move an existing vertex.
- The first point sets the floor. A new zone starts 2.8 m high. Scroll to move
  the ceiling, hold **Shift** and scroll to move the floor, or press **H** to
  enter both elevations directly.
- Press **X** and enter an existing Housing property ID plus X, Y and Z offsets
  to copy its outline. The source property is untouched.
- Press **Enter** to accept the draft or **Backspace** to exit. The preview
  draws both outlines and their vertical edges while the editor is open.

Housing stores the floor and ceiling in the existing zone JSON. Polygon points
use the midpoint Z and thickness is the difference of the two bounds.
ox_lib supplies the spatial grid and enter/exit callbacks. Its native
contains operation uses a thickness-dependent GLM tolerance, so explicit
zones provide Housing's polygon and `minZ <= z < maxZ` containment test.
Housing rejects actual area overlap at overlapping elevations. A shared wall,
floor or ceiling is allowed. Existing records without the two bounds keep
their previous reader and geometry. No database migration or height backfill
is required. For comparisons with legacy zones only, Housing uses the legacy
points' elevation range and stored thickness as an envelope.

Use the server export `NormalizePropertyZone(zone)` to validate drafts.
Housing checks overlap again under its shared registration lock when creating
the property. Clear separation is also checked against reserved rental drafts.

Run `lua5.4 tests/property_zones.lua` for geometry regressions. On NexGenRP, copy
the first apartment six times with 2.8 m vertical increments, verify selection
and access on each floor, create an adjoining room in Rentals, and repeat
after restarting Housing, Realtor and Rentals.

## Furniture items

The definitions in `config/furniture/` assign stable model categories and
proposed future item names. The current shop still reads the original
`Config.Furnitures` layout. See the [phase 1 catalog review](docs/furniture-catalog-audit.md)
for the approved rules, model counts, duplicate entries and remaining visual
checks. Entries in `pending_review` still appear in the existing catalog and
have no future item mapping.

The Housing catalog and modeler are used for shopping, placement, moving and
packing. Ordinary furnishings are bought with bank funds and issued as
non-stackable `td_furniture` items. Use the item from the Ox inventory
inside a permitted property, select the furnishing in the modeler, add the
desired placement to the tray and confirm **Place furniture**. A packed
item can be given to another player or carried in a suitable inventory.

Personal furniture retains its serial across placement and packing. Only its
current owner can move or pack it. In rentals, placement is also bound to the
active lease and its tenant. Storage, wardrobes and other existing fixtures
remain managed by the property. Existing placed furnishings retain their
legacy records and behavior. Purchasing an ordinary item and installing a
fixed storage or wardrobe are separate checkouts.

Use `/furniturerecovery` to complete a saved purchase or collect a pending
return after freeing inventory capacity. A tenant can also retry a pending
pack from inside their current rental. After the lease ends, the former
tenant collects personal furnishings from the original reception through
Rentals' **Hent ejendele** menu.

Apply `migrations/004_furniture_items.sql` before restarting Housing. The
matching patched Qbox and Ox inventory providers are required. The migration
creates two item ledger tables. It leaves the existing furniture JSON intact.
The generated files in `html/` are built from the Housing UI in `ui/`.

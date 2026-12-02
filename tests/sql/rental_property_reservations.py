"""Verify the Housing reservation SQL with a disposable MariaDB database."""

from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import re
import subprocess
import sys
from uuid import uuid4

housing = Path(__file__).resolve().parents[2]
repository = (housing / "server/repositories/property_repository.lua").read_text()
schema = f"housing_reservations_{uuid4().hex}"
client = [*(sys.argv[1:] or ["mariadb"]), "--batch", "--skip-column-names"]


def run(sql, use_schema=True):
    result = subprocess.run(
        [*client, *([schema] if use_schema else [])],
        input=sql,
        capture_output=True,
        text=True,
        timeout=20,
        check=True,
    )
    return result.stdout.strip()


def statements(name):
    body = repository.split(f"function PropertyRepository.{name}(", 1)[1]
    return re.findall(r"\[\[(.*?)\]\]", body.split("\nend", 1)[0], re.S)


def bind(sql, *args):
    fields = sql.split("?")
    assert len(fields) == len(args) + 1
    return "".join(field + arg for field, arg in zip(fields, (*args, ""))).strip()


run(f"CREATE DATABASE {schema};", False)
try:
    install = (housing / "sql/td_housing.sql").read_text()
    migration = (housing / "migrations/003_rental_property_reservations.sql").read_text()
    # Existing table with an ordinary property and an owned apartment.
    legacy = "\n".join(
        line for line in install.splitlines()
        if not any(marker in line for marker in ("rental_", "uq_housing_rental_unit"))
    )
    run(legacy)
    run("INSERT INTO properties (street, shell, for_sale) VALUES ('Existing', 'mlo', 1);")
    run("INSERT INTO properties (street, shell, owner_citizenid, apartment) VALUES ('Home', 'mlo', 'tenant', 'a');")
    assert run("SELECT COUNT(*) FROM properties;") == "2"
    run(migration)

    insert, read = statements("ReserveRentalDraft")
    unit = "'perrera_beach_motel:01'"
    draft = """'{"doors":[]}'"""
    label = "'Room 01'"
    reserve = bind(insert, unit, draft, label)
    lookup = bind(read, unit)

    # Concurrent requests and a retry recover the same row without replacing its payload.
    with ThreadPoolExecutor(max_workers=2) as workers:
        results = list(workers.map(run, [f"{reserve};\n{lookup};"] * 2))
    assert results[0] == results[1]
    property_id, state, saved = results[0].split("\t")
    assert state == "1" and saved == '{"doors":[]}'
    conflicting = bind(insert, "'PERRERA_BEACH_MOTEL:01'", "'{}'", "'Other'")
    assert run(f"{conflicting};\n{lookup};") == results[0]
    assert run("SELECT COUNT(*) FROM properties WHERE rental_unit_key IS NOT NULL;") == "1"

    load = re.search(r'function PropertyRepository.GetAll\(\).*?await\("([^"]+)', repository, re.S)[1]
    assert len(run(f"{load};").splitlines()) == 2
    registry = run(statements("GetMapEntries")[0] + ";")
    assert "Existing" in registry and "Home" in registry and "Room 01" not in registry
    assert run(f"SELECT for_sale FROM properties WHERE property_id = {property_id};") == "0"

    claim = bind(statements("ClaimRentalDraft")[0], unit, property_id)
    cancel = bind(statements("CancelUnclaimedRentalDraft")[0], unit, property_id)
    with ThreadPoolExecutor(max_workers=2) as workers:
        won = list(workers.map(run, [f"{claim}; SELECT ROW_COUNT();", f"{cancel}; SELECT ROW_COUNT();"]))
    assert sorted(won) == ["0", "1"]
    if won[0] == "1":
        assert run(f"{cancel}; SELECT ROW_COUNT();") == "0"
        assert run(f"SELECT rental_provisioning FROM properties WHERE property_id = {property_id};") == "2"

    # Deterministically exercise both cleanup states in addition to the race.
    if won[1] == "1":
        assert run(lookup + ";") == ""
        run(reserve + ";")
        property_id, state, saved = run(lookup + ";").split("\t")
        assert state == "1" and saved == '{"doors":[]}'
        claim = bind(statements("ClaimRentalDraft")[0], unit, property_id)
        cancel = bind(statements("CancelUnclaimedRentalDraft")[0], unit, property_id)
        assert run(f"{claim}; SELECT ROW_COUNT();") == "1"
    assert run(f"{claim}; SELECT ROW_COUNT();") == "0"
    assert run(f"{cancel}; SELECT ROW_COUNT();") == "0"
    assert run(lookup + ";").split("\t")[1] == "2"

    publish = bind(
        statements("PublishRentalDraft")[0],
        """'{"points":[{"x":0,"y":0,"z":11.4}],"minZ":10,"maxZ":12.8,"thickness":2.8}'""",
        """'{"count":2}'""",
        """'[{"type":"storage"},{"type":"clothing"}]'""",
        """'{"rental_managed":true}'""",
        """'{"enabled":true}'""",
        unit, property_id,
    )
    assert run(f"{publish}; SELECT ROW_COUNT();") == "1"
    assert run(f"{publish}; SELECT ROW_COUNT();") == "0"
    assert len(run(f"{load};").splitlines()) == 3
    assert "Room 01" not in run(statements("GetMapEntries")[0] + ";")
    assert run(f"SELECT for_sale, furniture_mode, owner_citizenid FROM properties WHERE property_id = {property_id};") == "0\tfixed\tNULL"

    assert run(f"""SELECT JSON_EXTRACT(zone_data, '$.minZ'), JSON_EXTRACT(zone_data, '$.maxZ'),
        JSON_EXTRACT(zone_data, '$.points[0].z'), JSON_EXTRACT(zone_data, '$.thickness')
        FROM properties WHERE property_id = {property_id};""") == "10\t12.8\t11.4\t2.8"

    run(f"""UPDATE properties SET storage_data = '{{"rental_managed":true,"rental_contract":"12"}}'
        WHERE property_id = {property_id};""")
    assign = statements("UpdateRentalStorage")[0]
    saved_storage = """'{"rental_managed":true,"rental_contract":"12","rental_storage_furniture":"cabinet"}'"""
    stale = bind(assign, saved_storage, property_id, "'11'")
    assert run(f"{stale}; SELECT ROW_COUNT();") == "0"
    active = bind(assign, saved_storage, property_id, "'12'")
    assert run(f"{active}; SELECT ROW_COUNT();") == "1"
    assert run(f"""SELECT JSON_UNQUOTE(JSON_EXTRACT(storage_data, '$.rental_storage_furniture'))
        FROM properties WHERE property_id = {property_id};""") == "cabinet"
    run(f"""UPDATE properties SET storage_data = JSON_SET(storage_data, '$.rental_closing', TRUE)
        WHERE property_id = {property_id};""")
    assert run(f"{active}; SELECT ROW_COUNT();") == "0"

    run("DROP TABLE properties;")
    run(install)
    assert run(f"{reserve};\n{lookup};").split("\t")[1] == "1"
    print("Housing draft upgrade, clean installation, idempotency, privacy, claim/cancel race and publication passed")
finally:
    run(f"DROP DATABASE {schema};", False)

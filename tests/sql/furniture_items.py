"""Run furniture provider and ledger SQL against a disposable MariaDB schema."""

from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import re
import subprocess
import sys
from uuid import uuid4

housing = Path(__file__).resolve().parents[2]
bridge = housing.parent / "td_bridge"
ox = Path(sys.argv[1])
client = [*sys.argv[2:], "--batch", "--skip-column-names"]
schema = f"furniture_test_{uuid4().hex}"


def run(query, database=True):
    return subprocess.run(
        [*client, *([schema] if database else [])],
        input=query,
        text=True,
        capture_output=True,
        timeout=20,
        check=True,
    ).stdout.strip()


def bind(query, *args):
    fields = query.split("?")
    assert len(fields) == len(args) + 1
    return "".join(field + arg for field, arg in zip(fields, (*args, ""))).strip()


def statement(path, start):
    return re.search(r"\[\[\s*(" + start + r".*?)\]\]", path.read_text(), re.S)[1]


run(f"CREATE DATABASE {schema};", False)
try:
    run("""
    CREATE TABLE players (citizenid VARCHAR(100) PRIMARY KEY, inventory LONGTEXT, money JSON);
    INSERT INTO players VALUES ('Alice','[]','{"bank":125}');
    """)
    run((bridge / "migrations/001_qbx_bank_debits.sql").read_text())
    run((bridge / "integrations/ox_inventory/migrations/001_inventory_exchange.sql").read_text())
    migration = (housing / "migrations/004_furniture_items.sql").read_text()
    run(migration)
    run(migration)
    bank_source = bridge / "integrations/qbx_core/td_offline_bank.lua"
    online_debit = bank_source.read_text().split("function OfflineBank.DebitOnlineOnce(", 1)[1]
    debit = re.search(r"\[\[\s*(UPDATE players AS player.*?)\]\]", online_debit, re.S)[1]
    run("""
    INSERT INTO td_qbx_bank_debits (transaction_id, citizen_id, amount, expires_at)
    VALUES ('buy','Alice',25,2147483647);
    """)
    charge = bind(debit, "100", "'buy'", "'Alice'", "25")
    run(f"{charge}; {charge};")
    assert run("SELECT JSON_VALUE(money, '$.bank') FROM players;") == "100"
    assert run("SELECT applied FROM td_qbx_bank_debits;") == "1"

    source = ox / "modules/mysql/server.lua"
    exchange = statement(source, r"UPDATE players AS player")
    cancel = statement(source, r"UPDATE td_ox_inventory_exchanges SET state = 'cancelled'")
    token = """'[{"name":"td_furniture","count":1,"slot":1,"metadata":{"serial":"asset","token":"first"}}]'"""
    run("INSERT INTO td_ox_inventory_exchanges VALUES ('give','Alice','pending');")
    add = bind(exchange, token, "'give'", "'Alice'")
    with ThreadPoolExecutor(max_workers=2) as pool:
        result = list(pool.map(run, [f"{add}; SELECT ROW_COUNT();"] * 2))
    assert sorted(result) == ["0", "2"]
    assert run("SELECT JSON_LENGTH(inventory) FROM players;") == "1"
    assert run("SELECT state FROM td_ox_inventory_exchanges WHERE operation_id='give';") == "committed"

    run("INSERT INTO td_ox_inventory_exchanges VALUES ('place','Alice','pending');")
    take = bind(exchange, "'[]'", "'place'", "'Alice'")
    seal = bind(cancel, "'place'", "'Alice'")
    with ThreadPoolExecutor(max_workers=2) as pool:
        list(pool.map(run, [take + ";", seal + ";"]))
    status = run("SELECT state FROM td_ox_inventory_exchanges WHERE operation_id='place';")
    count = run("SELECT JSON_LENGTH(inventory) FROM players;")
    assert (status, count) in {("committed", "0"), ("cancelled", "1")}
    run(f"{take}; {seal};")
    assert run("SELECT JSON_LENGTH(inventory) FROM players;") == count

    run("""
    INSERT INTO td_housing_furniture_orders VALUES
      ('ord','Alice','request',25,'paid');
    INSERT INTO td_housing_furniture_items (serial,token,order_id,model,label,holder,state)
      VALUES ('asset','first','ord','chair','Chair','Alice','carried');
    """)
    repository = housing / "server/repositories/furniture_item_repository.lua"
    place = statement(repository, "UPDATE td_housing_furniture_items SET state = 'placing'")
    placement = """'{"position":{"x":1,"y":1,"z":1}}'"""
    first = bind(place, "'Alice'", "1", "'42'", placement, "'asset'", "'first'")
    second = bind(place, "'Guest'", "1", "'42'", placement, "'asset'", "'first'")
    with ThreadPoolExecutor(max_workers=2) as pool:
        result = list(pool.map(run, [f"{first}; SELECT ROW_COUNT();", f"{second}; SELECT ROW_COUNT();"]))
    assert sorted(result) == ["0", "1"]
    assert run("SELECT CONCAT(state, ':', contract_id) FROM td_housing_furniture_items;") == "placing:42"
    assert run("SELECT LENGTH(operation_id) FROM td_housing_furniture_items;") == "36"
    print("MariaDB purchase idempotency, inventory atomicity, cancellation and serial contention passed")
finally:
    run(f"DROP DATABASE {schema};", False)

"""Two REAL Postgres connections: vehicle km serialization + optimistic versions.

Install psycopg[binary]. Set DATABASE_URL to the local Supabase admin DB URL.
This creates/deletes disposable fixtures; remote hosts require explicit opt-in.
"""
import json
import os
from concurrent.futures import ThreadPoolExecutor
from threading import Barrier
from urllib.parse import urlparse
from uuid import uuid4

import psycopg

database_url = os.environ["DATABASE_URL"]
host = urlparse(database_url).hostname
if host not in {"localhost", "127.0.0.1", "::1"} and os.getenv("GARAJ_ALLOW_REMOTE_TEST_DB") != "1":
    raise SystemExit("Refusing a remote database; use a disposable local/test database.")
user_id, vehicle_id = str(uuid4()), str(uuid4())


def authenticate(connection):
    connection.execute("set local role authenticated")
    connection.execute("select set_config('request.jwt.claim.sub',%s,true)", (user_id,))
    connection.execute("select set_config('request.jwt.claims',%s,true)", (json.dumps({"sub": user_id, "role": "authenticated"}),))


def save(connection, rpc, payload, version=None):
    # Function names are constants in this script; only values are parameterized.
    return connection.execute(f"select public.{rpc}(%s::jsonb,%s::uuid,%s::integer)", (json.dumps(payload), str(uuid4()), version)).fetchone()[0]


try:
    with psycopg.connect(database_url) as admin:
        admin.execute("insert into auth.users(id,email,is_anonymous) values(%s,%s,false)", (user_id, f"garaj-{user_id}@example.invalid"))
    with psycopg.connect(database_url) as connection:
        authenticate(connection)
        save(connection, "save_vehicle", {"id": vehicle_id, "brand": "Test", "model": "Concurrency", "plate": "TEST"})

    def race(payloads, rpc, version=None):
        barrier = Barrier(2)

        def run(payload):
            try:
                with psycopg.connect(database_url) as connection:
                    authenticate(connection)
                    barrier.wait(timeout=15)
                    result = save(connection, rpc, payload, version)
                    connection.execute("select pg_sleep(0.25)")
                    return ("ok", result)
            except psycopg.Error as error:
                return (error.sqlstate, str(error))

        with ThreadPoolExecutor(max_workers=2) as executor:
            return list(executor.map(run, payloads))

    results = race([
        {"id": str(uuid4()), "vehicle_id": vehicle_id, "read_on": "2025-01-10", "km": 90000},
        {"id": str(uuid4()), "vehicle_id": vehicle_id, "read_on": "2025-01-11", "km": 80000},
    ], "save_odometer_reading")
    assert sorted(status for status, _ in results) == ["23514", "ok"], results
    results = race([
        {"id": vehicle_id, "color": "A"},
        {"id": vehicle_id, "color": "B"},
    ], "save_vehicle", 1)
    assert sorted(status for status, _ in results) == ["40001", "ok"], results
    print("PASS: conflicting odometer inserts serialize; stale version cannot overwrite.")
finally:
    with psycopg.connect(database_url) as admin:
        admin.execute("delete from auth.users where id=%s", (user_id,))

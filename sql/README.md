# The SQL scripts, in reading order

The database is built by eight files. They are meant to be read, not only run:
each one starts with a short explanation of what it does and why, and the
comments inside explain the less obvious parts.

| File | What it creates | What to look at |
|---|---|---|
| `00_database.sql` | The database and the five schemas | Why one schema per group of entities |
| `01_schema.sql` | The 19 entities and 3 technical tables | Primary keys, foreign keys, CHECK constraints, filtered indexes |
| `02_seed.sql` | The sample data | Relative dates, so the demo stays current |
| `03_views_procedures.sql` | 9 views, 8 procedures, 2 triggers | How "own" and "assigned" are filtered, role checks in procedures |
| `04_security.sql` | Logins, users, 6 roles, permissions, masking, RLS | GRANT/DENY, the RLS function, the signed audit procedure |
| `05_tde_audit_backup.sql` | TDE, certificate, audits, backups | Why the certificate must be saved separately |
| `06_tests.sql` | 36 PASS/FAIL checks | One section per role, then the platform checks |
| `07_demo_queries.sql` | Read-only queries | Load factor, bans, expired licences, audit trail |

## Run everything

```bash
./run_all.sh
```

The script sends `00` to `06` to the container in order and stops at the first
error. `07` is only for the demo and changes nothing.

To restore the packaged backup instead of rebuilding from the scripts, use
`./db/restore.sh` (see `db/README.md`). The result is the same database; the
backup is simply faster and includes the TDE certificate.

## Run one file by hand

```bash
docker exec -i airport-sql /opt/mssql-tools18/bin/sqlcmd \
  -S localhost -U sa -P 'Airport#2026!Demo' -C -b -I < sql/04_security.sql
```

`-b` stops at the first error, `-I` turns on quoted identifiers (needed by the
views and the filtered indexes), and `-f 65001` keeps the accented characters
when the file contains some.

## Expected result

After `06_tests.sql`: 36 lines starting with `PASS`, no `FAIL`. The output of
the last run is in `docs/test_results.txt`.

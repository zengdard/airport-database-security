# Technical guide — AirportDB

For a teammate who needs to understand, run, present or extend the implementation.
Everything here is in the repository; no prior SQL Server knowledge is assumed.

---

## 1. Stack and layout

| Item | Choice |
|---|---|
| DBMS | Microsoft SQL Server 2019, Developer edition (free for dev/test) |
| Runtime | Docker container `airport-sql`, port `14333` on the host |
| Client | `sqlcmd` inside the container (no SSMS) |
| Demo client | DBeaver Community (SQL Server driver) |

```
sql/00_database.sql          create AirportDB + 5 schemas
sql/01_schema.sql            22 tables, keys, CHECKs, indexes
sql/02_seed.sql              15 people, 12 flights, 15 tickets, 8 employees, bans
sql/03_views_procedures.sql  9 views + 8 stored procedures + 2 triggers
sql/04_security.sql          logins, roles, GRANT/DENY, RLS, masking, audit reader
sql/05_tde_audit_backup.sql  TDE, certificate, audit, full/diff/log backups
sql/06_tests.sql             36 PASS/FAIL checks
sql/07_demo_queries.sql      read-only queries for the defence
run_all.sh                   runs 00 → 06 in order
db/AirportDB_full.bak        full backup: schema, seed data, roles, RLS, masking, TDE
db/AirportTDECert.cer/.key   TDE certificate, required to restore the backup
db/restore.sh                restores the backup and recreates logins and audit
demo/                        DBeaver guide, queries, video
```

There are two ways to get the same database: run the scripts in order, or
restore the backup. Logins, the server audit and the signed audit reader are
server-level, so `run_all.sh` and `restore.sh` both recreate them.

Schemas: `Personal`, `Operational`, `Commercial`, `Security`, `Workforce`.

---

## 2. Restore it

```bash
cd airport-database
docker run -d --name airport-sql -p 14333:1433 \
  -e ACCEPT_EULA=Y -e MSSQL_SA_PASSWORD='Airport#2026!Demo' \
  -e MSSQL_PID=Developer mcr.microsoft.com/mssql/server:2019-latest

./db/restore.sh
```

`restore.sh` restores `AirportDB` from the TDE-encrypted backup, then recreates
the demo logins and the server-side audit objects. Running it again resets the
database to its seed state.

To rebuild from the scripts instead, use `./run_all.sh` on an empty instance:
it runs `sql/00` to `sql/06` in order and stops at the first error.

Open a session:

```bash
docker exec -it airport-sql /opt/mssql-tools18/bin/sqlcmd \
  -S localhost -U sa -P 'Airport#2026!Demo' -C
```

Or connect a client such as DBeaver to `localhost:14333`, database `AirportDB`,
with one of the demo logins (`db/README.md` lists them). All demo logins use
`Airport#2026!Demo` — local container only.

---

## 3. Data model

22 tables in five schemas. 19 are the conceptual model of the report; three are technical:
`Security.UserAccount`, `Security.AgentFlightAssignment`, `Security.AuditLog`.

| Schema | Tables |
|---|---|
| Personal | `Person`, `Passport` |
| Operational | `Airport`, `Route`, `Plane`, `Terminal`, `Gate`, `Flight`, `CrewMember` |
| Commercial | `Passenger`, `Ticket`, `Luggage` |
| Security | `BanList`, `AuditLog`, `UserAccount`, `AgentFlightAssignment` |
| Workforce | `Department`, `Employee`, `GroundEmployee`, `AirEmployee`, `License`, `EmployeeLicense` |

Key points:

- **Inheritance.** `Person` is the supertype; `Passenger` and `Employee` are overlapping
  subtypes (a person can be both). `GroundEmployee` and `AirEmployee` are disjoint subtypes
  of `Employee`.
- **Flight is the hub.** A flight uses one plane, one route and an optional gate; it is
  staffed by crew members and carries tickets.
- **Ticket resolves the many-to-many** between passengers and flights; `Luggage` hangs off
  the ticket.
- **BanList** is a period (from/to), not a flag, with a mandatory `AddedByEmployeeID`.
- Every primary key is a surrogate `INT IDENTITY`; foreign keys are never part of the key.

---

## 4. Application surface

### Views (9)

| View | Purpose |
|---|---|
| `Personal.vw_MyProfile` | The caller's own person row |
| `Commercial.vw_MyTickets` | The caller's tickets, with route and airport codes |
| `Operational.vw_MyFlights` | The caller's flights, gate and terminal |
| `Operational.vw_AgentPassengerList` | Passengers of the flights assigned to the agent |
| `Operational.vw_FlightManifest` | Full manifest with a ban flag |
| `Operational.vw_FlightLoad` | Seats sold and load factor per flight |
| `Security.vw_PassengerBanStatus` | Ban flag only, never the reason |
| `Workforce.vw_CrewDirectory` | Air crew with flight hours and assignments |
| `Workforce.vw_StaffProfiles` | Staff-only profiles for HR (no passenger rows) |

The views filter on `USER_NAME()`. They are owned by `dbo`, so a caller needs only
`SELECT` on the view — not on the underlying tables (ownership chaining).

### Procedures (8)

| Procedure | Caller | Does |
|---|---|---|
| `Personal.usp_UpdateMyContact` | passenger | Updates the caller's phone, e-mail, address |
| `Commercial.usp_CheckIn` | check-in agent | Checks the ban list, seat, luggage, assigned flight |
| `Commercial.usp_AddLuggage` | check-in agent | Adds a bag to a ticket on an assigned flight |
| `Security.usp_AddBanEntry` | security officer | Inserts a ban with the caller as author |
| `Operational.usp_AssignGate` | coordinator | Assigns a gate to a flight |
| `Operational.usp_AssignCrew` | coordinator | Adds a crew member to a flight |
| `Workforce.usp_RaiseSalary` | HR manager | Changes a salary |
| `Workforce.usp_UpdateStaffContact` | HR manager | Updates an employee's contact data |

Each procedure checks `IS_ROLEMEMBER(...)` and validates its input. `master.dbo.usp_ReadAuditTrail`
is a ninth procedure, in `master`, used by the DBA (see below).

---

## 5. Security model

### Logins and roles

Seven SQL logins, six application roles, one test account:

`role_passenger`, `role_checkin_agent`, `role_flight_coordinator`, `role_security_officer`,
`role_hr_manager`, `role_dba`, plus `demo_reader` (masking test).

Permissions are `GRANT`/`DENY` at table, column or procedure level. `DENY` always wins.

### Row-level security (RLS)

```sql
CREATE FUNCTION Security.fn_TicketFilter (@PassengerID INT, @FlightID INT)
RETURNS TABLE WITH SCHEMABINDING AS
RETURN
    SELECT 1 AS Allowed
    WHERE USER_NAME() = 'dbo'
       OR EXISTS (SELECT 1 FROM Security.UserAccount AS ua
                  WHERE ua.LoginName = USER_NAME() AND ua.PassengerID = @PassengerID)
       OR EXISTS (SELECT 1 FROM Security.AgentFlightAssignment AS a
                  WHERE a.LoginName = USER_NAME() AND a.FlightID = @FlightID);
```

`Security.TicketAccessPolicy` applies it as a **filter** predicate (rows hidden on SELECT)
and a **block** predicate on INSERT and UPDATE (out-of-scope writes affect 0 rows). It is
the reason the passenger sees 3 tickets and the agent 8, out of 15. The predicate also lets the
security officer and the coordinator read the manifest and the load factor through the views;
their direct access to `Commercial.Ticket` stays blocked (`DENY` for the coordinator, no grant
for the security officer).

### Dynamic data masking

| Column | Mask |
|---|---|
| `Personal.Passport.DocumentNumber` | `partial(2,"****",2)` → `P1****67` |
| `Personal.Person.Email` | `email()` → `aXXX@XXXX.com` |
| `Personal.Person.PhoneNumber` | `partial(3,"****",2)` → `+35****01` |

`GRANT UNMASK` is given to the security officer and to HR only. Masking is a display
control, not encryption.

### Encryption and audit

- **TDE**: AES-256 database encryption key protected by `AirportTDECert`; the certificate
  is backed up outside the database.
- **Audit**: server audit `AirportAudit` writes to
  `/var/opt/mssql/data/AirportAudit*.sqlaudit`; the specification `AirportDbAudit` records
  SELECT/UPDATE/DELETE on `Personal.Passport` and all actions on `Security.BanList`.
- **DBA audit reader**: `sys.fn_get_audit_file` needs `CONTROL SERVER`. Instead of granting
  it, `master.dbo.usp_ReadAuditTrail` is signed by a certificate whose login holds
  `CONTROL SERVER`; `demo_dba` only gets `EXECUTE` on the procedure.
- **Backups**: full, differential and log to `/var/opt/mssql/data/backups`, with `FORMAT`
  so a rebuild can overwrite an existing media set. The restore drill is documented in
  `05_tde_audit_backup.sql` (run on a test instance, not over the live database).

### Triggers and procedure hardening

- `Workforce.trg_GroundEmployee_NotAir` and `trg_AirEmployee_NotGround` enforce the disjoint
  constraint: one employee cannot be both ground and air staff.
- `usp_CheckIn` wraps the seat change and the luggage insert in a transaction with
  `XACT_ABORT ON`; a failed insert rolls the seat back.
- `usp_AddLuggage` refuses a ticket whose passenger is on the ban list.

### Separation of duties

The DBA has `db_ddladmin`, `db_backupoperator` and `VIEW DEFINITION`, plus `EXECUTE` on the
audit reader. `DENY SELECT` on `Person`, `Passport`, `Passenger`, `Ticket`, `Employee` and
`BanList` prevents reading business data.

---

## 6. Tests

`sql/06_tests.sql` runs 36 checks against the database, grouped by role:
passenger (own rows), agent (assigned flights, ban flag, check-in), coordinator
(aggregates only), security officer (unmasked, no delete), HR (workforce, no
passports), DBA (no business data, audit reader), masking, and platform state
(22 tables, TDE encrypted, audits enabled, backup on disk).

```bash
docker exec -i airport-sql /opt/mssql-tools18/bin/sqlcmd \
  -S localhost -U sa -P 'Airport#2026!Demo' -C -b -I -f 65001 < sql/06_tests.sql
```

The result of the last full run is in `docs/test_results.txt`: 36 lines `PASS`,
no `FAIL`. The checks can also be replayed one by one from a client by
connecting as each demo login — `db/README.md` gives a few of them.

---

## 7. Demo and interface

- DBeaver: two connections (`demo_passenger`, `demo_checkin`), queries in
  `demo/DEMO_QUERIES.md`. Setup in `demo/DEMO_DBEAVER.md`.
- `demo/AirportDB_demo.mp4` — screen recording of the demo.
- `./db/restore.sh` — restore the database from the backup.

---

## 8. Troubleshooting

| Symptom | Cause / fix |
|---|---|
| `Login timeout expired` | Container not running: `docker start airport-sql`, wait for readiness |
| `Login failed for user` | Wrong password, or the database was rebuilt: `./db/restore.sh` |
| `UPDATE failed because ... QUOTED_IDENTIFIER` | Ad-hoc session without `-I`; use `sqlcmd -I` or the stored procedures |
| `Cannot drop database ... in use` | `ALTER DATABASE AirportDB SET SINGLE_USER WITH ROLLBACK IMMEDIATE` first |
| `backup cannot be performed ... INIT` | Add `WITH FORMAT`; already fixed in `05` |
| `module ... is not trusted` | The signed procedure was recreated without `ADD SIGNATURE`; re-run `04` |
| TDE state not 3 | Encryption still in progress; check `sys.dm_database_encryption_keys` |

---

## 9. How to extend

**Add a table**: add it to `01_schema.sql` (schema, PK, FKs, CHECKs), add seed rows in
`02_seed.sql`, grant the minimum rights in `04_security.sql`, add a test in `06_tests.sql`.

**Add a view for a role**: create it in `03_views_procedures.sql`, filter on `USER_NAME()`,
`GRANT SELECT` on the view only, then test it with `EXECUTE AS USER`.

**Add a role**: create the login and user, create the role, `ALTER ROLE ... ADD MEMBER`,
grant the minimum, add a negative test (what the role must not do).

**Change a security rule**: update `04_security.sql`, re-run it (it is written to be
re-runnable), then run `06_tests.sql`. Never change a rule without a test that proves it.

---

## 10. Glossary

| Term | Meaning |
|---|---|
| RLS | Row-level security: the engine filters rows by predicate |
| DDM | Dynamic data masking: masked values for non-privileged users |
| TDE | Transparent data encryption: files and backups encrypted at rest |
| Ownership chaining | A procedure/view can access tables the caller cannot |
| Signed module | A procedure whose certificate grants a permission to that module only |
| Non-identifying relationship | The FK is not part of the PK |
| Surrogate key | Generated integer key, not a business value |

---

*Security of Databases project, University of Luxembourg, 2026–2027.*

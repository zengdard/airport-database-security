# Airport Management Database — Part 1

Complete deliverable for the *Security of Databases* project
(University of Luxembourg, Master in Cybersecurity, 2026–2027).

Three things live here:

1. a **15-minute English presentation** (PowerPoint + PDF + speaker notes);
2. a **working SQL Server 2019 database**, delivered as a restorable encrypted
   backup: the 19-entity schema, sample data, least-privilege roles, row-level
   security, dynamic data masking, TDE and auditing are inside the backup;
3. a **two-user demo video** and the DBeaver queries used to record it.

The database can be used in two ways: restore the backup with `./db/restore.sh`
to get a working copy in one command, or read and run the scripts in `sql/`
(00 to 07) to rebuild it step by step. The scripts are written to be read: each
file starts with a short explanation of what it does and why.

---

## 1. Presentation (15 min)

| File | Use |
|---|---|
| `slides/Airport_Database_Part1_EN.pptx` | Editable, 27 slides, 16:9, speaker notes embedded |
| `slides/Airport_Database_Part1_EN.pdf` | Flat version for review or a backup laptop |
| `slides/Speaker_Notes_EN.md` | Speaker notes with timing, readable on a phone |
| `slides/Testing_Recovery_Backup_examples.pptx` | Three example slides (testing, backup, recovery) to insert into the deck (PDF alongside) |

| Part | Time | Slides |
|---|---|---|
| Context & scope | 0:00 – 3:40 | 1–6 |
| The conceptual model | 3:40 – 8:35 | 7–12 |
| Who can do what | 8:35 – 11:40 | 13–17 |
| Technology & next steps | 11:40 – 15:00 | 18–27 |

The notes are attached to each slide in PowerPoint (*View → Notes Page* or presenter view).

---

## 2. The database

### Files

| File | Content |
|---|---|
| `sql/README.md` | Reading order, how to run one file, expected result |
| `sql/00_database.sql` | Creates `AirportDB`, the five schemas and the recovery options |
| `sql/01_schema.sql` | The 19 entities, keys, CHECK constraints and filtered unique indexes |
| `sql/02_seed.sql` | 15 people, 12 flights, 15 tickets, 8 employees, bans and accounts |
| `sql/03_views_procedures.sql` | Nine views, eight stored procedures, two integrity triggers |
| `sql/04_security.sql` | Logins, six roles, GRANT/DENY, masking, RLS and the signed audit reader |
| `sql/05_tde_audit_backup.sql` | TDE + certificate, server and database audits, full/diff/log backups |
| `sql/06_tests.sql` | 36 automated PASS/FAIL checks, role by role |
| `sql/07_demo_queries.sql` | Read-only queries for the defence |
| `run_all.sh` | Runs 00 to 06 in order inside the container |
| `db/AirportDB_full.bak` | Full compressed backup of `AirportDB` (TDE-encrypted) |
| `db/AirportTDECert.cer`, `.key` | TDE certificate and private key, needed to restore |
| `db/restore.sh` | Restores the backup, recreates the logins, the server audit and the signed audit reader |
| `db/README.md` | How to start the server, restore, connect and inspect the database |
| `demo/` | Two-user demo: video, `DEMO_DBEAVER.md`, `DEMO_QUERIES.md` |
| `docs/test_results.txt` | Output of the last full run: **36/36 PASS** |
| `docs/GDPR_COMPLIANCE.md` | GDPR analysis: roles, data inventory, legal bases, rights, Art. 32, retention, gaps |
| `docs/TECHNICAL_GUIDE.md` | Technical walkthrough: model, views/procedures, security, tests, troubleshooting |
| `docs/PRESENTATION_PLAN.md` | 15-minute plan: timeline, slide prompts, GDPR/NIS2 segment, demo, Q&A |
| `docs/BACKUP_RECOVERY.md` | Backup types, RPO/RTO, 3-2-1, encryption, recovery runbook and drill |

The backup contains the complete schema, the seed data, the six roles and their
`GRANT`/`DENY` rights, the RLS policy, the masking rules and the TDE-encrypted
data — the same objects the scripts create. Logins, the server audit and the
certificate for the signed audit procedure are server-level objects, so both
`run_all.sh` and `db/restore.sh` recreate them.

### Result of the last clean run

- 36 checks, 36 PASS, 0 FAIL.
- TDE state = **3 (Encrypted)**.
- Server audit `AirportAudit` and database specification `AirportDbAudit` enabled.
- Full, differential and log backups written, the full backup verified, and a
  point-in-time restore drill run on `AirportDB_Test` (then dropped).
- Audit trail proves it records both allowed reads and **denied** actions
  (`demo_hr` reading passports, `demo_security` deleting a ban).

### What each actor can actually do

| Login | Role | Person | Can | Cannot |
|---|---|---|---|---|
| `demo_passenger` | `role_passenger` | Anna Weber (P1) | See own profile, 3 own tickets, own flights; update own contact | See any other passenger, any price of others |
| `demo_checkin` | `role_checkin_agent` | Claire Muller (E1) | See the 8 tickets of flights 1–3, change seats there, check in, add luggage, see banned yes/no | See unassigned flights, ban reasons, passport data |
| `demo_coordinator` | `role_flight_coordinator` | Thomas Becker (E4) | Plan flights, assign gates and crew, read load factors | Read individual tickets or passenger identity (DENY) |
| `demo_security` | `role_security_officer` | Jan Kowalski (E2) | Read passports unmasked, read/create/update bans, read manifests and all flights | Delete a ban entry |
| `demo_hr` | `role_hr_manager` | Fatima Zahra (E3) | Full workforce CRUD, salaries, staff profiles via `StaffProfiles` and `UpdateStaffContact` | Read passports (DENY) |
| `demo_dba` | `role_dba` | — | DDL, backups, audit review (signed procedure), definitions | Read personal, commercial, salary or ban data (DENY) |
| `demo_reader` | — | — | Read passports **masked** (test account) | Unmask |

All demo logins use the password `Airport#2026!Demo` — local container only.

### How the row rules are enforced

| Rule from the report | Implementation |
|---|---|
| Passenger sees only their own tickets | `RLS` filter predicate on `Commercial.Ticket` + `MyTickets` |
| Agent sees only passengers of assigned flights | `RLS` filter + `Security.AgentFlightAssignment` + `AgentPassengerList` |
| Agent sees banned yes/no, never the reason | `PassengerBanStatus` exposes the flag, filtered by assigned flights; `DENY` on `BanList` |
| HR sees staff, never passengers | `Workforce.StaffProfiles`; `SELECT` on `Personal.Person` revoked |
| Coordinator sees only aggregate figures | `FlightLoad` (ownership chaining) + `DENY SELECT` on `Commercial.Ticket` |
| DBA cannot read business data | `DENY SELECT` on the sensitive tables; DDL, backup and a signed audit reader |
| Ban is attributable | `BanList.AddedByEmployeeID` is mandatory and filled by `AddBanEntry` |

### Restore and connect

```bash
cd airport-database

docker run -d --name airport-sql -p 14333:1433 \
  -e ACCEPT_EULA=Y -e MSSQL_SA_PASSWORD='Airport#2026!Demo' \
  -e MSSQL_PID=Developer mcr.microsoft.com/mssql/server:2019-latest

./db/restore.sh
```

To rebuild from the scripts instead of the backup, run `./run_all.sh`: same
result, but each file is executed in order and prints what it created.

Then open the database from any SQL client (DBeaver: `localhost:14333`,
database `AirportDB`, user `demo_checkin`, password `Airport#2026!Demo`,
`trustServerCertificate=true` and `encrypt=false` in the driver properties).
`db/README.md` gives the full connection steps, the list of accounts and the
queries to inspect RLS, masking, TDE and the audit trail.

A `sqlcmd` session as the DBA:

```bash
docker exec -it airport-sql /opt/mssql-tools18/bin/sqlcmd \
  -S localhost -U sa -P 'Airport#2026!Demo' -C
```

Useful inside `sqlcmd`:

```sql
USE AirportDB;
EXECUTE AS USER = 'demo_checkin';
SELECT * FROM Operational.AgentPassengerList;
REVERT;
```

Reset to the seed state:

```bash
./db/restore.sh      # or: drop AirportDB and run ./run_all.sh again
```

### Two-user demo (video)

`demo/AirportDB_demo.mp4` is the screen recording of the DBeaver demo (passenger, then
check-in agent). `demo/DEMO_DBEAVER.md` has the two connections and the steps;
`demo/DEMO_QUERIES.md` has the queries to paste, with the expected results.

To reset the database: `./db/restore.sh`.

### Read the audit trail

```sql
SELECT TOP 20 event_time, server_principal_name, action_id, succeeded,
       object_name, statement
FROM sys.fn_get_audit_file('/var/opt/mssql/data/AirportAudit*.sqlaudit', DEFAULT, DEFAULT)
ORDER BY event_time DESC;
```

`succeeded = 0` shows a blocked attempt — for example the HR manager trying to
read a passport, or the security officer trying to delete a ban.

### Audit access for the DBA

`sys.fn_get_audit_file` needs `CONTROL SERVER`, which a least-privilege DBA should not have.
The design therefore signs `master.dbo.ReadAuditTrail` with a certificate whose login
holds `CONTROL SERVER`; the signature lends the permission to that one module, and
`demo_dba` only receives `EXECUTE` on it. `db/restore.sh` recreates that certificate, the
signature and the login after a restore, because they live in `master` and are not part of
the database backup.

### Known limits

- **Always Encrypted** is described in the report and selected in the design, but it is
  not scripted here: it needs a client-side certificate store and the SSMS
  "Enable Always Encrypted" workflow. TDE, Dynamic Data Masking and RLS *are* implemented.
- `sa` / `sysadmin` bypasses RLS, DDM and `DENY`; the DBA test account is a normal
  user with `db_ddladmin` + `db_backupoperator`, which is the realistic case.
- Demo passwords are in clear text in `db/restore.sh` and the build scripts; rotate them
  anywhere else.
- Sample dates are relative to the day the seed is loaded, so the demo stays current.

---

## 3. Diagrams in the deck

| Slide | Diagram | Content |
|---|---|---|
| 10 | Entity-relationship diagram (Part 1 report) | The report's Figure 1: 19 entities, five groups, crow's foot, inheritance o / d |
| 11 | UML class diagram — access tables | Workforce, Security and the two access-control tables (`UserAccount`, `AgentFlightAssignment`) with the implemented column names |
| 14 | Permission matrix (Part 1 report) | Figure 2 reproduced with the same actors, groups, labels and colour code |
| 16 | UML use case view | One mini use-case diagram per actor: allowed use cases and the action explicitly denied |

## 4. Design facts used in the deck

- 19 entities in five groups: Personal (2), Operational (7), Commercial (3),
  Security (2), Workforce (6).
- 6 actors, least privilege, row-dependent rules for *own* and *assigned* data.
- DBMS: Microsoft SQL Server 2019 Developer edition.
- Sources: the Part 1 report and the course material.

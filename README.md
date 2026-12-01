# Airport Management Database — Part 1

Complete deliverable for the *Security of Databases* project
(University of Luxembourg, Master in Cybersecurity, 2026–2027).

Four things live here:

1. a **15-minute English presentation** (PowerPoint + PDF + speaker notes);
2. a **working SQL Server 2019 implementation** of the airport database, including
   the 19-entity schema, sample data, least-privilege roles, row-level security,
   dynamic data masking, TDE, auditing and backups, with an automated test script;
3. a **two-user demo video** with the SQL used to record it;
4. a **small web interface** to explore the database as each role.

---

## 1. Presentation (15 min)

| File | Use |
|---|---|
| `slides/Airport_Database_Part1_EN.pptx` | Editable, 25 slides, 16:9, speaker notes embedded |
| `slides/Airport_Database_Part1_EN.pdf` | Flat version for review or a backup laptop |
| `slides/Speaker_Notes_EN.md` | Speaker notes with timing, readable on a phone |

| Part | Time | Slides |
|---|---|---|
| Context & scope | 0:00 – 3:40 | 1–6 |
| The conceptual model | 3:40 – 8:35 | 7–12 |
| Who can do what | 8:35 – 11:40 | 13–17 |
| Technology & next steps | 11:40 – 15:00 | 18–25 |

The notes are attached to each slide in PowerPoint (*View → Notes Page* or presenter view).

---

## 2. Database implementation

### Files

| File | Content |
|---|---|
| `sql/00_database.sql` | Creates `AirportDB`, the five schemas, full recovery model |
| `sql/01_schema.sql` | The 19 entities, keys, CHECK constraints, filtered unique indexes |
| `sql/02_seed.sql` | 15 people, 12 flights, 15 tickets, 8 employees, bans, licences |
| `sql/03_views_procedures.sql` | Filtered views (`vw_MyTickets`, `vw_AgentPassengerList`, …) and 8 stored procedures |
| `sql/04_security.sql` | Logins, 6 roles, GRANT/DENY, column-level rights, RLS policy, masking |
| `sql/05_tde_audit_backup.sql` | TDE + certificate backup, server/database audit, full/diff/log backups |
| `sql/06_tests.sql` | 36 automated PASS/FAIL checks, role by role |
| `sql/07_demo_queries.sql` | Read-only queries for the defence (load factor, bans, expired licences, audit trail) |
| `run_all.sh` | Rebuilds everything in order inside the container |
| `demo/` | Two-user demo: video, SQL, `run_demo.sh`, `reset_demo.sh`, DBeaver guide (see `demo/README.md`) |
| `ui/` | Flask interface: passenger, agent, security officer, DBA (see `ui/README.md`) |
| `docs/test_results.txt` | Output of the last full run: **36/36 PASS** |
| `docs/WORK_DIVISION.md` | Work plan for the four members: packages, timeline, presentation parts |
| `docs/GDPR_COMPLIANCE.md` | GDPR analysis: roles, data inventory, legal bases, rights, Art. 32, retention, gaps |
| `docs/TECHNICAL_GUIDE.md` | Technical walkthrough: model, views/procedures, security, tests, troubleshooting |
| `docs/PRESENTATION_PLAN.md` | 15-minute plan: timeline, slide prompts, GDPR/NIS2 segment, demo, Q&A |

### Result of the last clean run

- 36 checks, 36 PASS, 0 FAIL.
- TDE state = **3 (Encrypted)**.
- Server audit `AirportAudit` and database specification `AirportDbAudit` enabled.
- Full, differential and log backups written and the full backup verified on disk.
- Audit trail proves it records both allowed reads and **denied** actions
  (`demo_hr` reading passports, `demo_security` deleting a ban).

### What each actor can actually do

| Login | Role | Person | Can | Cannot |
|---|---|---|---|---|
| `demo_passenger` | `role_passenger` | Anna Weber (P1) | See own profile, 3 own tickets, own flights; update own contact | See any other passenger, any price of others |
| `demo_checkin` | `role_checkin_agent` | Claire Muller (E1) | See the 8 tickets of flights 1–3, change seats there, check in, add luggage, see banned yes/no | See unassigned flights, ban reasons, passport data |
| `demo_coordinator` | `role_flight_coordinator` | Thomas Becker (E4) | Plan flights, assign gates and crew, read load factors | Read individual tickets or passenger identity (DENY) |
| `demo_security` | `role_security_officer` | Jan Kowalski (E2) | Read passports unmasked, read/create/update bans, read manifests and all flights | Delete a ban entry |
| `demo_hr` | `role_hr_manager` | Fatima Zahra (E3) | Full workforce CRUD, salaries, staff profiles via `vw_StaffProfiles` and `usp_UpdateStaffContact` | Read passports (DENY) |
| `demo_dba` | `role_dba` | — | DDL, backups, audit review (signed procedure), definitions | Read personal, commercial, salary or ban data (DENY) |
| `demo_reader` | — | — | Read passports **masked** (test account) | Unmask |

All demo logins use the password `Airport#2026!Demo` — local container only.

### How the row rules are enforced

| Rule from the report | Implementation |
|---|---|
| Passenger sees only their own tickets | `RLS` filter predicate on `Commercial.Ticket` + `vw_MyTickets` |
| Agent sees only passengers of assigned flights | `RLS` filter + `Security.AgentFlightAssignment` + `vw_AgentPassengerList` |
| Agent sees banned yes/no, never the reason | `vw_PassengerBanStatus` exposes the flag, filtered by assigned flights; `DENY` on `BanList` |
| HR sees staff, never passengers | `Workforce.vw_StaffProfiles`; `SELECT` on `Personal.Person` revoked |
| Coordinator sees only aggregate figures | `vw_FlightLoad` (ownership chaining) + `DENY SELECT` on `Commercial.Ticket` |
| DBA cannot read business data | `DENY SELECT` on the sensitive tables; DDL, backup and a signed audit reader |
| Ban is attributable | `BanList.AddedByEmployeeID` is mandatory and filled by `usp_AddBanEntry` |

### Run it

```bash
cd airport-database

docker run -d --name airport-sql -p 14333:1433 \
  -e ACCEPT_EULA=Y -e MSSQL_SA_PASSWORD='Airport#2026!Demo' \
  -e MSSQL_PID=Developer mcr.microsoft.com/mssql/server:2019-latest

./run_all.sh
```

Open a session:

```bash
docker exec -it airport-sql /opt/mssql-tools18/bin/sqlcmd \
  -S localhost -U sa -P 'Airport#2026!Demo' -C
```

Useful inside `sqlcmd`:

```sql
USE AirportDB;
EXECUTE AS USER = 'demo_checkin';
SELECT * FROM Operational.vw_AgentPassengerList;
REVERT;
```

Reset from scratch:

```sql
ALTER DATABASE AirportDB SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
DROP DATABASE AirportDB;
```

then run `./run_all.sh` again.

### Two-user demo (video)

`demo/AirportDB_demo.mp4` (1 min 26, 1080p) shows the passenger, the check-in agent and,
for comparison, the administrator view. The same steps can be replayed with the two real
logins:

```bash
./demo/reset_demo.sh      # clean seed
./demo/run_demo.sh        # passenger, then check-in agent, with pauses
```

`demo/README.md` lists the expected result of every step; `demo/DEMO_DBEAVER.md` gives the same demo in DBeaver (two connections, SQL editor, result grids).

### Web interface

`ui/app.py` is a small Flask front end. Each page runs its SQL with the matching login,
so the passenger sees 3 tickets, the agent 8, and the DBA is denied business data.

```bash
pip install -r ui/requirements.txt
python3 ui/app.py        # http://localhost:8080
```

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
`04_security.sql` therefore signs `master.dbo.usp_ReadAuditTrail` with a certificate whose
login holds `CONTROL SERVER`; the signature lends the permission to that one module, and
`demo_dba` only receives `EXECUTE` on it. The restore drill stays with the sysadmin and is
documented in `05_tde_audit_backup.sql`.

### Known limits

- **Always Encrypted** is described in the report and selected in the design, but it is
  not scripted here: it needs a client-side certificate store and the SSMS
  "Enable Always Encrypted" workflow. TDE, Dynamic Data Masking and RLS *are* implemented.
- `sa` / `sysadmin` bypasses RLS, DDM and `DENY`; the DBA test account is a normal
  user with `db_ddladmin` + `db_backupoperator`, which is the realistic case.
- Demo passwords are in clear text in `04_security.sql`; rotate them anywhere else.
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

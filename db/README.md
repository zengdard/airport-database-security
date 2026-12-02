# Run the database and connect to it

The submission contains both the database and the scripts that build it.
Restoring the backup is the fastest way to get a working instance: the schema,
the sample data, the roles, row-level security, masking, TDE and the audit are
already inside it. If you want to see how it was built, the files in `../sql/`
can be run in order instead (see the last section).

| File | Content |
|---|---|
| `AirportDB_full.bak` | Full compressed backup of AirportDB, taken after the tests passed |
| `AirportTDECert.cer` | TDE certificate (public key), needed to restore |
| `AirportTDECert.key` | TDE certificate private key, needed to restore |
| `restore.sh` | Restores the backup and recreates the logins and the audit |

TDE is enabled, so the backup is encrypted: without the certificate and its
password (`Airport#2026!CertBackup`) it cannot be opened.

---

## 1. Start SQL Server

You need Docker and a SQL client (DBeaver, Azure Data Studio, SSMS, or `sqlcmd`).

```bash
docker run -d --name airport-sql -p 14333:1433 \
  -e ACCEPT_EULA=Y -e MSSQL_SA_PASSWORD='Airport#2026!Demo' \
  -e MSSQL_PID=Developer mcr.microsoft.com/mssql/server:2019-latest
```

Wait about 20 seconds, then check that the server answers:

```bash
docker exec -i airport-sql /opt/mssql-tools18/bin/sqlcmd \
  -S localhost -U sa -P 'Airport#2026!Demo' -C -Q "SELECT @@VERSION"
```

## 2. Restore the database

From the folder that contains `db/`:

```bash
./db/restore.sh
```

The script copies the backup and the certificate into the container, recreates
the master key, the TDE certificate and the server audit, restores `AirportDB`,
then recreates the seven demo logins and re-attaches the database users to them.
It ends with a short check:

```
TDE state          : 3 (3 = encrypted)
Tables             : 22
Logins mapped      : 7
Audit spec.        : ON
```

Running it again simply restores the database back to its seed state.

> The logins and the server audit live at server level, not inside a database
> backup, which is why the script recreates them. Nothing else is needed.

## 3. Connect

### DBeaver

**Database → New Database Connection → SQL Server**

| Field | Value |
|---|---|
| Host | `localhost` |
| Port | `14333` |
| Database | `AirportDB` |
| Authentication | Database native |
| Username | see the table below, e.g. `demo_checkin` |
| Password | `Airport#2026!Demo` |

In **Driver properties**, set:

```
trustServerCertificate = true
encrypt = false
```

Click **Test Connection** (accept the driver download the first time), then
**Finish**. Open the connection, press **F3** for a SQL editor and run a query.

### sqlcmd

```bash
docker exec -it airport-sql /opt/mssql-tools18/bin/sqlcmd \
  -S localhost -U demo_checkin -P 'Airport#2026!Demo' -d AirportDB -C
```

### JDBC / ODBC URL

```
jdbc:sqlserver://localhost:14333;databaseName=AirportDB;encrypt=false;trustServerCertificate=true
```

### Accounts

All passwords are `Airport#2026!Demo`. These are local demo accounts only.

| Login | Role | Sees |
|---|---|---|
| `demo_passenger` | `role_passenger` | Anna Weber's own profile and 3 tickets |
| `demo_checkin` | `role_checkin_agent` | Passengers of flights 1–3 (8 tickets), no ban reasons |
| `demo_coordinator` | `role_flight_coordinator` | Flight planning and load figures, no individual tickets |
| `demo_security` | `role_security_officer` | Passports unmasked, bans read/write, no deletion |
| `demo_hr` | `role_hr_manager` | Staff and salaries, no passports |
| `demo_dba` | `role_dba` | DDL, backup, audit review, no business data |
| `demo_reader` | — | Passports, with the document number masked |
| `sa` | sysadmin | Everything; bypasses RLS, masking and DENY |

The point of the delivery is that these differences come from the database, not
from the client: the same `SELECT` returns different rows depending on who runs
it.

## 4. What to look at

Connect as `demo_passenger` and compare with `demo_checkin`:

```sql
SELECT * FROM Commercial.MyTickets;          -- 3 rows for the passenger
SELECT * FROM Operational.AgentPassengerList; -- 8 rows for the agent
SELECT COUNT(*) FROM Personal.Person;            -- denied for the passenger
```

As `sa`, check that the security features travelled with the backup:

```sql
USE AirportDB;

SELECT encryption_state FROM sys.dm_database_encryption_keys;   -- 3 = encrypted
SELECT name FROM sys.security_policies;                          -- RLS policy
SELECT name, role_desc FROM sys.database_principals
 WHERE type = 'R' AND name LIKE 'role_%';                        -- six roles
SELECT OBJECT_NAME(object_id) AS TableName, name AS MaskedColumn
  FROM sys.masked_columns;                                       -- masking
SELECT name, is_state_enabled FROM sys.database_audit_specifications;
```

The audit trail is readable through a signed procedure, so `demo_dba` does not
need `CONTROL SERVER`:

```sql
EXEC master.dbo.ReadAuditTrail 20;
```

`succeeded = 0` shows a blocked attempt. To produce one, connect as `demo_hr`
and run `SELECT * FROM Personal.Passport;`, then read the trail as `demo_dba`.

## 5. Build it from the scripts

The same database can be rebuilt from `../sql/`:

```bash
cd ..
./run_all.sh
```

The files are ordered: `00` database and schemas, `01` tables, `02` sample
data, `03` views and procedures, `04` roles and RLS, `05` encryption and
audits, `06` tests. Each one starts with a short explanation of what it does.
`restore.sh` remains the quicker option, and it is the only one that also
restores the TDE certificate and the server-level objects.

## 6. Backup and recovery

The full strategy is in `../docs/BACKUP_RECOVERY.md`: backup types, RPO 15 min
and RTO 30 min, the 3-2-1 rule, encryption and the four recovery steps. In
short, what this folder gives you is:

- `restore.sh` verifies the backup (`RESTORE VERIFYONLY`), restores it, then
  recreates the logins and the audit;
- `AirportDB_full.bak` is the base of the chain; the differential and log files
  are produced by `sql/05_tde_audit_backup.sql`, which also runs a point-in-time
  drill on a separate `AirportDB_Test` database.

## 7. Reset

```bash
./db/restore.sh
```

This drops the current `AirportDB` and restores the seed state. To remove
everything, `docker rm -f airport-sql`.

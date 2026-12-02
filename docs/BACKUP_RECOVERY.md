# Backup and recovery plan

This document describes the backup and recovery part of the AirportDB project.
It follows the vocabulary of the course (backup types, RPO/RTO, 3-2-1,
transaction log, recovery process) and says what is actually implemented in
`sql/05_tde_audit_backup.sql`, `db/restore.sh` and `db/`.

---

## 1. Definitions

- **Backup**: a copy of the database taken at a given point in time, stored
  separately from the database, to survive a failure, a corruption or an attack.
- **Recovery**: the process of restoring that copy and bringing the database
  back to a stable, consistent state.
- **Restore drill**: a recovery performed on a test copy to prove that the
  backup is usable. It is the part people forget, and the reason we run one on
  every build.

## 2. Why we need it

The airport database holds identity, travel, commercial and security data. The
events that require a recovery are the usual ones:

| Event | What it means here |
|---|---|
| Ransomware / cyber attack | Restore a copy taken before the encryption, from an isolated location |
| Disk or server failure | Rebuild the container, restore the latest chain |
| Accidental deletion or bad update | Go back to a point before the change (point-in-time) |
| Fire / lost machine | Use the off-site copy (3-2-1) |
| Migration or version upgrade | Keep a restore point before the migration |

## 3. RPO and RTO

| Metric | Target | How it is met |
|---|---|---|
| **RPO** (acceptable data loss) | **15 minutes** | A transaction log backup every 15 minutes; the log chain allows point-in-time recovery |
| **RTO** (acceptable downtime) | **30 minutes** | Restore the full + differential + logs on a prepared container, then run the validation; the restore itself takes a few seconds in the demo |

The numbers are a design choice, not a measurement of this laptop. The larger
the RPO/RTO, the less frequent and the cheaper the backups; 15/30 minutes is a
reasonable target for a small airport operator.

## 4. Backup types

The course lists four types. Here is how they map to SQL Server and to this
project.

| Type | What it contains | In this project |
|---|---|---|
| **Full** | Everything in the database | `AirportDB_full.bak`, weekly, base of the chain |
| **Incremental** | Changes since the last backup of any kind | Not used: SQL Server has no separate incremental backup; the differential + log chain covers the same need |
| **Differential** | Everything changed since the last full | `AirportDB_diff.bak`, daily |
| **Point-in-time** | A precise moment, using the transaction log | `AirportDB_log.trn`, every 15 minutes, restored with `STOPAT` |

### The chain we use

```
week:        F ................................ F
day:         F   D   D   D   D   D   D   D   D   F
15 minutes:  F L L L L L L L L L L L L L L L L L L F
```

- A **full** backup is the base: without it, the other files are useless.
- A **differential** is faster and smaller than a full, and restoring it needs
  only the full + the latest differential.
- A **log** backup records every change since the previous log backup. It is
  what makes point-in-time recovery possible, and it is the file that limits
  data loss to 15 minutes.

On a real installation the schedule would be a SQL Server Agent job (or a cron
job calling `sqlcmd`), and the files would be copied off the machine. In this
project, `sql/05_tde_audit_backup.sql` takes the three backups once, with
`COMPRESSION` and `CHECKSUM`.

### Storage: the 3-2-1 rule

- **3 copies**: the live database, the backups in `/var/opt/mssql/data/backups`,
  and the copies in `db/` (this repository).
- **2 types of media**: the container volume and the host filesystem / a
  separate disk.
- **1 off-site copy**: the repository or an external drive; in production, an
  object store in another region.

A copy that has never been restored is not a backup. That is why the build
includes a restore drill on `AirportDB_Test`.

## 5. Security of the backups

- **Encryption**: TDE encrypts the database files *and* every backup taken from
  it. The key that protects the data is protected by the certificate
  `AirportTDECert`; the certificate and its private key are exported to
  `db/AirportTDECert.cer` and `db/AirportTDECert.key`, protected by a password.
  Without them, even `sysadmin` cannot restore the backup. This is the
  "backup encryption" point of the course.
- **Access control**: taking a backup needs `db_backupoperator` (the DBA role);
  restoring needs `sysadmin` or `dbcreator`. Application roles such as
  `role_passenger` or `role_hr_manager` cannot back up or restore anything.
- **Audit**: the server audit records access to the sensitive tables. Access to
  the backup files themselves is controlled by file permissions on the host and
  by the fact that the files are encrypted.
- **Integrity**: every backup is taken with `CHECKSUM` and checked with
  `RESTORE VERIFYONLY` before being used. A truncated or modified file is
  rejected before the restore starts.

## 6. Recovery process

The course gives four steps; here is what each one means in this project.

### Step 1 — Identify the failure

Hardware, software or human error? This decides the target: the last 15 minutes
are enough for a disk failure, but a bad migration may need the state from
before the change. In this project the failure is the one described in
`db/README.md` (container lost, database corrupted, wrong update).

### Step 2 — Select the backup

| Situation | Files to use |
|---|---|
| Restore the seed / a known good state | `db/AirportDB_full.bak` |
| Restore the latest state | full + latest differential + all logs |
| Restore before a mistake (point-in-time) | full + differential + log, with `STOPAT` |

### Step 3 — Restore

The packaged backup is restored with one command:

```bash
./db/restore.sh
```

The script verifies the file, recreates the TDE certificate and the server
audit (they are server-level objects, not inside the backup), restores
`AirportDB`, then recreates the demo logins and their users.

Point-in-time restore, as done in the drill of `05_tde_audit_backup.sql`:

```sql
RESTORE DATABASE AirportDB_Test
    FROM DISK = '.../AirportDB_full.bak'
    WITH MOVE 'AirportDB'     TO '.../AirportDB_Test.mdf',
         MOVE 'AirportDB_log' TO '.../AirportDB_Test.ldf',
         NORECOVERY, REPLACE;
RESTORE DATABASE AirportDB_Test
    FROM DISK = '.../AirportDB_diff.bak' WITH NORECOVERY;
RESTORE LOG AirportDB_Test
    FROM DISK = '.../AirportDB_log.trn'
    WITH STOPAT = '2026-12-02T14:30:00', RECOVERY;
```

`NORECOVERY` keeps the database in a restoring state so the next file can be
applied; the final `RECOVERY` brings it online. `STOPAT` replays the log only up
to the chosen moment.

### Step 4 — Validate

- `RESTORE VERIFYONLY` before the restore (checksums).
- The script prints the result: TDE state 3, 22 tables, 7 logins, audit ON.
- For a full validation, run `sql/06_tests.sql` on the restored copy: the 36
  checks cover the data and the security rules, not just "the database opens".
- In the drill of `05_tde_audit_backup.sql`, a marker row is written after the
  restore point and must be absent from the restored copy; the copy must be
  online with its 22 tables.

## 7. Automation and monitoring

What is implemented:

- the three backups and the verification are in `05_tde_audit_backup.sql`;
- `restore.sh` performs verify → restore → validate in one command;
- the restore drill runs on every full build and fails the build if the chain
  cannot be restored;
- audit records on `Personal.Passport` and `Security.BanList` show access and
  denied attempts.

What would be added in production:

- a scheduled job for the backups (Agent/cron) and a scheduled weekly restore
  drill;
- an alert when a backup job fails, when no new file appears, or when
  `VERIFYONLY` fails;
- a monitoring dashboard for backup age and size (the "observability" part of
  the course);
- copies shipped off-site automatically, with retention and legal hold.

## 8. Limits and risks

- **Single container**: there is no replica or availability group. A host
  failure means recreating the container and restoring; that fits the 30-minute
  RTO but is not high availability.
- **No automatic off-site copy**: `db/` is a manual copy in the repository.
- **No backup of `master`**: the logins, the server audit and the certificate
  are recreated by `restore.sh` instead; a real installation would also back up
  `master` and `msdb`.
- **Demo passwords in clear text**: acceptable in a local container, not on a
  real server.
- **RPO/RTO are targets**, not measured guarantees; a production system would
  measure the restore time on every drill.

## 9. Where to look

| File | Content |
|---|---|
| `sql/05_tde_audit_backup.sql` | TDE, audit, full/differential/log backups, verification, point-in-time drill |
| `db/restore.sh` | Recovery: verify, restore, recreate logins and audit, validate |
| `db/AirportDB_full.bak` | The packaged full backup (seed state) |
| `db/AirportTDECert.cer/.key` | TDE certificate, required to open the backup |
| `docs/test_results.txt` | Result of the 36 validation checks |

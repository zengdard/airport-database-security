# Database backup

`AirportDB_full.bak` is a full compressed backup of AirportDB, taken on 1 December 2026
after the 36 tests passed. It restores the seed state.

TDE is enabled, so the TDE certificate is included:

| File | Content |
|---|---|
| `AirportDB_full.bak` | Full database backup |
| `AirportTDECert.cer` | TDE certificate (public key) |
| `AirportTDECert.key` | TDE certificate private key |

Certificate password: `Airport#2026!CertBackup`.

## Restore

```bash
./db/restore.sh
```

The script copies the three files into the container, creates the master key and the
certificate if they are missing, drops the current AirportDB and restores the backup.

To check the result:

```bash
docker exec -i airport-sql /opt/mssql-tools18/bin/sqlcmd \
  -S localhost -U sa -P 'Airport#2026!Demo' -C -b -I < sql/06_tests.sql
```

Expected: 36 PASS, 0 FAIL.

#!/usr/bin/env bash
# Restore AirportDB from the backup in this folder.
set -euo pipefail

CONTAINER="${CONTAINER:-airport-sql}"
PASSWORD="${SA_PASSWORD:-Airport#2026!Demo}"
SQLCMD="/opt/mssql-tools18/bin/sqlcmd"
HERE="$(cd "$(dirname "$0")" && pwd)"

if ! docker ps --format '{{.Names}}' | grep -qx "$CONTAINER"; then
    echo "Container $CONTAINER is not running."
    exit 1
fi

for f in AirportDB_full.bak AirportTDECert.cer AirportTDECert.key; do
    docker cp "$HERE/$f" "$CONTAINER:/var/opt/mssql/data/$f"
done
docker exec -u 0 "$CONTAINER" chown mssql:root \
    /var/opt/mssql/data/AirportDB_full.bak \
    /var/opt/mssql/data/AirportTDECert.cer \
    /var/opt/mssql/data/AirportTDECert.key

docker exec -i "$CONTAINER" "$SQLCMD" -S localhost -U sa -P "$PASSWORD" -C -b <<'SQL'
USE master;
GO
IF NOT EXISTS (SELECT 1 FROM sys.symmetric_keys WHERE name = '##MS_DatabaseMasterKey##')
    EXEC('CREATE MASTER KEY ENCRYPTION BY PASSWORD = ''Airport#2026!TDE''');
GO
IF NOT EXISTS (SELECT 1 FROM sys.certificates WHERE name = 'AirportTDECert')
    CREATE CERTIFICATE AirportTDECert
        FROM FILE = '/var/opt/mssql/data/AirportTDECert.cer'
        WITH PRIVATE KEY (
            FILE = '/var/opt/mssql/data/AirportTDECert.key',
            DECRYPTION BY PASSWORD = 'Airport#2026!CertBackup');
GO
IF DB_ID('AirportDB') IS NOT NULL
BEGIN
    ALTER DATABASE AirportDB SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
    DROP DATABASE AirportDB;
END
GO
RESTORE DATABASE AirportDB
    FROM DISK = '/var/opt/mssql/data/AirportDB_full.bak'
    WITH MOVE 'AirportDB' TO '/var/opt/mssql/data/AirportDB.mdf',
         MOVE 'AirportDB_log' TO '/var/opt/mssql/data/AirportDB_log.ldf',
         REPLACE, RECOVERY;
GO
SQL

echo "AirportDB restored from db/AirportDB_full.bak."

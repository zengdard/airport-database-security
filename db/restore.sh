#!/usr/bin/env bash
# restore.sh
#
# Puts a ready-to-use AirportDB on a fresh SQL Server container:
#   - restores the backup in this folder (it is encrypted, so we also restore
#     the TDE certificate first);
#   - recreates the seven demo logins and attaches the database users to them;
#   - recreates the server audit and the procedure the DBA uses to read it.
#
# Everything it creates at server level is not inside a database backup.
#
# The recovery follows the four steps of the course: identify the failure
# (outside this script), select the backup shipped in this folder, verify and
# restore it, then validate the result.
#
# Usage: ./db/restore.sh
#        CONTAINER=my-sql ./db/restore.sh
set -euo pipefail

CONTAINER="${CONTAINER:-airport-sql}"
PASSWORD="${SA_PASSWORD:-Airport#2026!Demo}"
SQLCMD="/opt/mssql-tools18/bin/sqlcmd"
HERE="$(cd "$(dirname "$0")" && pwd)"

if ! docker ps --format '{{.Names}}' | grep -qx "$CONTAINER"; then
    echo "Container $CONTAINER is not running."
    echo "Start it first, for example:"
    echo "  docker run -d --name $CONTAINER -p 14333:1433 \\"
    echo "    -e ACCEPT_EULA=Y -e MSSQL_SA_PASSWORD='$PASSWORD' \\"
    echo "    -e MSSQL_PID=Developer mcr.microsoft.com/mssql/server:2019-latest"
    exit 1
fi

# Copy the backup and the certificate into the container.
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

-- ------------------------------------------------------------------
-- 1. The certificate. It lives in master, so it is not in the backup.
--    Without it, SQL Server cannot open the encrypted backup.
-- ------------------------------------------------------------------
IF NOT EXISTS (SELECT 1 FROM sys.symmetric_keys WHERE name = '##MS_DatabaseMasterKey##')
    CREATE MASTER KEY ENCRYPTION BY PASSWORD = 'Airport#2026!TDE';
GO
IF NOT EXISTS (SELECT 1 FROM sys.certificates WHERE name = 'AirportTDECert')
    CREATE CERTIFICATE AirportTDECert
        FROM FILE = '/var/opt/mssql/data/AirportTDECert.cer'
        WITH PRIVATE KEY (
            FILE = '/var/opt/mssql/data/AirportTDECert.key',
            DECRYPTION BY PASSWORD = 'Airport#2026!CertBackup');
GO

-- ------------------------------------------------------------------
-- 2. Verify the backup before using it. CHECKSUM re-reads the file and
--    checks it against the checksums written when the backup was taken.
-- ------------------------------------------------------------------
RESTORE VERIFYONLY
    FROM DISK = '/var/opt/mssql/data/AirportDB_full.bak'
    WITH CHECKSUM;
GO

-- ------------------------------------------------------------------
-- 3. The server audit. The database specification is in the backup,
--    but it needs a server audit with this exact name.
-- ------------------------------------------------------------------
IF NOT EXISTS (SELECT 1 FROM sys.server_audits WHERE name = 'AirportAudit')
    CREATE SERVER AUDIT AirportAudit
        TO FILE (FILEPATH = '/var/opt/mssql/data/',
                 MAXSIZE = 100 MB,
                 MAX_ROLLOVER_FILES = 5,
                 RESERVE_DISK_SPACE = OFF)
        WITH (QUEUE_DELAY = 1000, ON_FAILURE = CONTINUE);
GO
ALTER SERVER AUDIT AirportAudit WITH (STATE = ON);
GO

-- ------------------------------------------------------------------
-- 4. Restore the database. DROP first so the script can be run again.
-- ------------------------------------------------------------------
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

-- ------------------------------------------------------------------
-- 5. Logins. They are server accounts, created once per container.
-- ------------------------------------------------------------------
IF NOT EXISTS (SELECT 1 FROM sys.server_principals WHERE name = 'demo_passenger')
    CREATE LOGIN demo_passenger WITH PASSWORD = 'Airport#2026!Demo', CHECK_POLICY = OFF;
IF NOT EXISTS (SELECT 1 FROM sys.server_principals WHERE name = 'demo_checkin')
    CREATE LOGIN demo_checkin WITH PASSWORD = 'Airport#2026!Demo', CHECK_POLICY = OFF;
IF NOT EXISTS (SELECT 1 FROM sys.server_principals WHERE name = 'demo_coordinator')
    CREATE LOGIN demo_coordinator WITH PASSWORD = 'Airport#2026!Demo', CHECK_POLICY = OFF;
IF NOT EXISTS (SELECT 1 FROM sys.server_principals WHERE name = 'demo_security')
    CREATE LOGIN demo_security WITH PASSWORD = 'Airport#2026!Demo', CHECK_POLICY = OFF;
IF NOT EXISTS (SELECT 1 FROM sys.server_principals WHERE name = 'demo_hr')
    CREATE LOGIN demo_hr WITH PASSWORD = 'Airport#2026!Demo', CHECK_POLICY = OFF;
IF NOT EXISTS (SELECT 1 FROM sys.server_principals WHERE name = 'demo_dba')
    CREATE LOGIN demo_dba WITH PASSWORD = 'Airport#2026!Demo', CHECK_POLICY = OFF;
IF NOT EXISTS (SELECT 1 FROM sys.server_principals WHERE name = 'demo_reader')
    CREATE LOGIN demo_reader WITH PASSWORD = 'Airport#2026!Demo', CHECK_POLICY = OFF;
GO

-- ------------------------------------------------------------------
-- 6. Database users. After a restore they keep the old login ID, so
--    we re-attach each one to the login with the same name.
-- ------------------------------------------------------------------
USE AirportDB;
GO
IF EXISTS (SELECT 1 FROM sys.database_principals WHERE name = 'demo_passenger' AND type = 'S')
    ALTER USER demo_passenger WITH LOGIN = demo_passenger;
IF EXISTS (SELECT 1 FROM sys.database_principals WHERE name = 'demo_checkin' AND type = 'S')
    ALTER USER demo_checkin WITH LOGIN = demo_checkin;
IF EXISTS (SELECT 1 FROM sys.database_principals WHERE name = 'demo_coordinator' AND type = 'S')
    ALTER USER demo_coordinator WITH LOGIN = demo_coordinator;
IF EXISTS (SELECT 1 FROM sys.database_principals WHERE name = 'demo_security' AND type = 'S')
    ALTER USER demo_security WITH LOGIN = demo_security;
IF EXISTS (SELECT 1 FROM sys.database_principals WHERE name = 'demo_hr' AND type = 'S')
    ALTER USER demo_hr WITH LOGIN = demo_hr;
IF EXISTS (SELECT 1 FROM sys.database_principals WHERE name = 'demo_dba' AND type = 'S')
    ALTER USER demo_dba WITH LOGIN = demo_dba;
IF EXISTS (SELECT 1 FROM sys.database_principals WHERE name = 'demo_reader' AND type = 'S')
    ALTER USER demo_reader WITH LOGIN = demo_reader;
GO

-- ------------------------------------------------------------------
-- 7. Audit reader. Reading the audit file needs CONTROL SERVER, which
--    the DBA should not have. One procedure is signed with a
--    certificate: the signature gives the permission to that procedure
--    only, and the DBA just gets EXECUTE on it.
-- ------------------------------------------------------------------
USE master;
GO
IF NOT EXISTS (SELECT 1 FROM sys.certificates WHERE name = 'AuditReaderCert')
    CREATE CERTIFICATE AuditReaderCert
        WITH SUBJECT = 'Reads the server audit trail for the DBA role';
GO
IF OBJECT_ID('dbo.ReadAuditTrail') IS NULL
    EXEC('CREATE PROCEDURE dbo.ReadAuditTrail @Top INT = 50 AS
    BEGIN
        SET NOCOUNT ON;
        IF @Top IS NULL OR @Top <= 0 SET @Top = 50;
        SELECT TOP (@Top) event_time,
               server_principal_name AS LoginName,
               action_id, succeeded,
               object_name AS ObjectName,
               LEFT(statement, 200) AS Statement
        FROM sys.fn_get_audit_file(''/var/opt/mssql/data/AirportAudit*.sqlaudit'', DEFAULT, DEFAULT)
        ORDER BY event_time DESC;
    END');
GO
IF EXISTS (SELECT 1 FROM sys.crypt_properties cp
           JOIN sys.certificates c ON c.thumbprint = cp.thumbprint
           WHERE cp.class = 1
             AND cp.major_id = OBJECT_ID('dbo.ReadAuditTrail')
             AND c.name = 'AuditReaderCert')
    EXEC('DROP SIGNATURE FROM dbo.ReadAuditTrail BY CERTIFICATE AuditReaderCert');
EXEC('ADD SIGNATURE TO dbo.ReadAuditTrail BY CERTIFICATE AuditReaderCert');
GO
IF NOT EXISTS (SELECT 1 FROM sys.server_principals WHERE name = 'AuditReaderLogin')
    CREATE LOGIN AuditReaderLogin FROM CERTIFICATE AuditReaderCert;
GO
GRANT CONTROL SERVER TO AuditReaderLogin;
GO
IF NOT EXISTS (SELECT 1 FROM sys.database_principals WHERE name = 'demo_dba')
    CREATE USER demo_dba FOR LOGIN demo_dba;
GO
GRANT EXECUTE ON dbo.ReadAuditTrail TO demo_dba;
GO

-- ------------------------------------------------------------------
-- 8. The audit specification travels with the backup, but it still
--    points to the audit ID of the machine where the backup was taken.
--    Recreate it on the local audit, otherwise nothing is recorded.
-- ------------------------------------------------------------------
USE AirportDB;
GO
IF EXISTS (SELECT 1 FROM sys.database_audit_specifications WHERE name = 'AirportDbAudit')
    ALTER DATABASE AUDIT SPECIFICATION AirportDbAudit WITH (STATE = OFF);
GO
IF EXISTS (SELECT 1 FROM sys.database_audit_specifications WHERE name = 'AirportDbAudit')
    DROP DATABASE AUDIT SPECIFICATION AirportDbAudit;
GO
CREATE DATABASE AUDIT SPECIFICATION AirportDbAudit
    FOR SERVER AUDIT AirportAudit
    ADD (SELECT, UPDATE, DELETE ON Personal.Passport BY public),
    ADD (SELECT, INSERT, UPDATE, DELETE ON Security.BanList BY public)
    WITH (STATE = ON);
GO
SQL

# Short check, printed at the end so the result is visible immediately.
docker exec -i "$CONTAINER" "$SQLCMD" -S localhost -U sa -P "$PASSWORD" -C -h -1 -W <<'SQL'
SET NOCOUNT ON;
USE AirportDB;
SELECT 'TDE state          : ' + CONVERT(varchar(4), encryption_state) +
       ' (3 = encrypted)'
    FROM sys.dm_database_encryption_keys WHERE database_id = DB_ID();
SELECT 'Tables             : ' + CONVERT(varchar(4), COUNT(*)) FROM sys.tables;
SELECT 'Logins mapped      : ' + CONVERT(varchar(4), COUNT(*))
    FROM sys.database_principals
    WHERE name LIKE 'demo[_]%' AND suser_sname(sid) IS NOT NULL;
SELECT 'Audit spec.        : ' +
       CASE is_state_enabled WHEN 1 THEN 'ON' ELSE 'OFF' END
    FROM sys.database_audit_specifications WHERE name = 'AirportDbAudit';
SQL

echo
echo "AirportDB restored from db/AirportDB_full.bak and validated."
echo "Connect with any demo login, password Airport#2026!Demo (details in db/README.md)."

#!/usr/bin/env bash
# Restore AirportDB from the backup in this folder and prepare the logins,
# so that a SQL client (DBeaver, Azure Data Studio, sqlcmd) can connect as the
# demo users without running any of the build scripts.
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
/* Certificates and the server audit live in master, so they are not part of
   the AirportDB backup and have to be recreated on a fresh instance. */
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

/* One login per demo role. */
DECLARE @name sysname, @stmt nvarchar(400);
DECLARE logins CURSOR LOCAL FAST_FORWARD FOR
    SELECT name FROM (VALUES ('demo_passenger'), ('demo_checkin'),
                             ('demo_coordinator'), ('demo_security'),
                             ('demo_hr'), ('demo_dba'), ('demo_reader')) AS v(name);
OPEN logins;
FETCH NEXT FROM logins INTO @name;
WHILE @@FETCH_STATUS = 0
BEGIN
    IF NOT EXISTS (SELECT 1 FROM sys.server_principals WHERE name = @name)
    BEGIN
        SET @stmt = N'CREATE LOGIN ' + QUOTENAME(@name) +
                    N' WITH PASSWORD = ''Airport#2026!Demo'', CHECK_POLICY = OFF;';
        EXEC sp_executesql @stmt;
    END
    FETCH NEXT FROM logins INTO @name;
END
CLOSE logins;
DEALLOCATE logins;
GO

/* Server logins and database users have different SIDs after a restore:
   re-attach each database user to its login. */
USE AirportDB;
GO
DECLARE @name sysname, @stmt nvarchar(400);
DECLARE users CURSOR LOCAL FAST_FORWARD FOR
    SELECT name FROM (VALUES ('demo_passenger'), ('demo_checkin'),
                             ('demo_coordinator'), ('demo_security'),
                             ('demo_hr'), ('demo_dba'), ('demo_reader')) AS v(name);
OPEN users;
FETCH NEXT FROM users INTO @name;
WHILE @@FETCH_STATUS = 0
BEGIN
    IF EXISTS (SELECT 1 FROM sys.database_principals WHERE name = @name AND type = 'S')
    BEGIN
        SET @stmt = N'ALTER USER ' + QUOTENAME(@name) + N' WITH LOGIN = ' + QUOTENAME(@name) + N';';
        EXEC sp_executesql @stmt;
    END
    FETCH NEXT FROM users INTO @name;
END
CLOSE users;
DEALLOCATE users;
GO

/* The audit reader is a signed procedure in master: recreate the certificate,
   the signature and the login that carries CONTROL SERVER. */
USE master;
GO
IF NOT EXISTS (SELECT 1 FROM sys.certificates WHERE name = 'AuditReaderCert')
    CREATE CERTIFICATE AuditReaderCert
        WITH SUBJECT = 'Reads the server audit trail for the DBA role';
GO
IF OBJECT_ID('dbo.usp_ReadAuditTrail') IS NULL
    EXEC('CREATE PROCEDURE dbo.usp_ReadAuditTrail @Top INT = 50 AS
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
             AND cp.major_id = OBJECT_ID('dbo.usp_ReadAuditTrail')
             AND c.name = 'AuditReaderCert')
    EXEC('DROP SIGNATURE FROM dbo.usp_ReadAuditTrail BY CERTIFICATE AuditReaderCert');
EXEC('ADD SIGNATURE TO dbo.usp_ReadAuditTrail BY CERTIFICATE AuditReaderCert');
GO
IF NOT EXISTS (SELECT 1 FROM sys.server_principals WHERE name = 'AuditReaderLogin')
    CREATE LOGIN AuditReaderLogin FROM CERTIFICATE AuditReaderCert;
GO
GRANT CONTROL SERVER TO AuditReaderLogin;
GO
IF NOT EXISTS (SELECT 1 FROM sys.database_principals WHERE name = 'demo_dba')
    CREATE USER demo_dba FOR LOGIN demo_dba;
GO
GRANT EXECUTE ON dbo.usp_ReadAuditTrail TO demo_dba;
GO

/* The specification travels with the backup, but it still points at the GUID
   of the audit on the machine the backup came from. Recreate it on the local
   server audit, otherwise nothing is written to the log. */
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
echo "AirportDB restored from db/AirportDB_full.bak."
echo "Connect with any demo login, password Airport#2026!Demo (details in db/README.md)."

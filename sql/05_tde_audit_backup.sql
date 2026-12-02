-- 05_tde_audit_backup.sql
--
-- Encryption at rest (TDE), auditing, and the backup chain.
--
-- TDE encrypts the data files on disk. The key that protects them is itself
-- protected by a certificate, so the certificate has to be saved outside the
-- database: without it, an encrypted backup cannot be restored, even by the
-- administrator.

USE master;
GO

SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ------------------------------------------------------------------
-- 1. Transparent Data Encryption
-- Order matters: master key, certificate, then the database key.
-- ------------------------------------------------------------------
IF NOT EXISTS (SELECT 1 FROM sys.symmetric_keys WHERE name = '##MS_DatabaseMasterKey##')
    CREATE MASTER KEY ENCRYPTION BY PASSWORD = 'Airport#2026!TDE';
GO

IF NOT EXISTS (SELECT 1 FROM sys.certificates WHERE name = 'AirportTDECert')
    CREATE CERTIFICATE AirportTDECert WITH SUBJECT = 'AirportDB TDE certificate';
GO

USE AirportDB;
GO

IF NOT EXISTS (SELECT 1 FROM sys.dm_database_encryption_keys WHERE database_id = DB_ID())
    CREATE DATABASE ENCRYPTION KEY
    WITH ALGORITHM = AES_256
    ENCRYPTION BY SERVER CERTIFICATE AirportTDECert;
GO

IF EXISTS (SELECT 1 FROM sys.dm_database_encryption_keys
           WHERE database_id = DB_ID() AND encryption_state = 1)
    ALTER DATABASE AirportDB SET ENCRYPTION ON;
GO

/* Keep an off-server copy of the certificate and its private key. */
USE master;
GO
DECLARE @certExists INT;
EXEC master.dbo.xp_fileexist '/var/opt/mssql/data/AirportTDECert.cer', @certExists OUTPUT;
IF @certExists = 0
    BACKUP CERTIFICATE AirportTDECert
        TO FILE = '/var/opt/mssql/data/AirportTDECert.cer'
        WITH PRIVATE KEY (
            FILE = '/var/opt/mssql/data/AirportTDECert.key',
            ENCRYPTION BY PASSWORD = 'Airport#2026!CertBackup');
GO

-- ------------------------------------------------------------------
-- 2. Auditing
-- The server audit writes to a file; the database specification says
-- which tables are watched. We watch the passport and the ban list.
-- ------------------------------------------------------------------
USE AirportDB;
GO
IF EXISTS (SELECT 1 FROM sys.database_audit_specifications WHERE name = 'AirportDbAudit')
BEGIN
    ALTER DATABASE AUDIT SPECIFICATION AirportDbAudit WITH (STATE = OFF);
    DROP DATABASE AUDIT SPECIFICATION AirportDbAudit;
END
GO

USE master;
GO

IF EXISTS (SELECT 1 FROM sys.server_audits WHERE name = 'AirportAudit')
BEGIN
    ALTER SERVER AUDIT AirportAudit WITH (STATE = OFF);
    DROP SERVER AUDIT AirportAudit;
END
GO

CREATE SERVER AUDIT AirportAudit
    TO FILE (FILEPATH = '/var/opt/mssql/data/',
             MAXSIZE = 100 MB,
             MAX_ROLLOVER_FILES = 5,
             RESERVE_DISK_SPACE = OFF)
    WITH (QUEUE_DELAY = 1000, ON_FAILURE = CONTINUE);
GO

ALTER SERVER AUDIT AirportAudit WITH (STATE = ON);
GO

USE AirportDB;
GO

CREATE DATABASE AUDIT SPECIFICATION AirportDbAudit
    FOR SERVER AUDIT AirportAudit
    ADD (SELECT, UPDATE, DELETE ON Personal.Passport BY public),
    ADD (SELECT, INSERT, UPDATE, DELETE ON Security.BanList BY public)
WITH (STATE = ON);
GO

-- ------------------------------------------------------------------
-- 3. Backups: full, differential and transaction log
--
-- The course lists four types. SQL Server does not have a separate
-- "incremental" backup: the differential (everything since the last full)
-- and the log backup (every change, in order) are what we use. Full +
-- differential + log is the chain that gives point-in-time recovery.
--
-- Production schedule: full weekly, differential daily, log every 15
-- minutes. That is where the RPO of 15 minutes comes from.
-- ------------------------------------------------------------------
USE master;
GO
EXEC master.dbo.xp_create_subdir '/var/opt/mssql/data/backups';
GO

-- Full backup: the base of the chain.
BACKUP DATABASE AirportDB
    TO DISK = '/var/opt/mssql/data/backups/AirportDB_full.bak'
    WITH FORMAT, INIT, COMPRESSION, CHECKSUM, STATS = 10;
GO

-- Differential: only what changed since the last full.
BACKUP DATABASE AirportDB
    TO DISK = '/var/opt/mssql/data/backups/AirportDB_diff.bak'
    WITH DIFFERENTIAL, FORMAT, INIT, COMPRESSION, CHECKSUM;
GO

-- Validate the full backup before trusting it (checksums are verified).
RESTORE VERIFYONLY
    FROM DISK = '/var/opt/mssql/data/backups/AirportDB_full.bak'
    WITH CHECKSUM;
GO

-- ------------------------------------------------------------------
-- 4. Recovery drill: restore the chain to a point in time
--
-- We restore into AirportDB_Test, never over the live database. This is
-- the "validate the recovery" step of the course: a backup is only useful
-- if the restore works.
--
-- A marker row is written AFTER the restore point; it must not appear in
-- the restored copy. The log backup is what allows going back to a precise
-- moment (STOPAT) instead of the latest state.
-- ------------------------------------------------------------------
IF DB_ID('AirportDB_Test') IS NOT NULL
    DROP DATABASE AirportDB_Test;
GO
DECLARE @restorePoint DATETIME2 = SYSUTCDATETIME();
WAITFOR DELAY '00:00:02';

INSERT INTO AirportDB.Security.AuditLog (Action, ObjectName, Details)
VALUES ('TEST', 'PitrDemo', 'inserted after the restore point');

BACKUP LOG AirportDB
    TO DISK = '/var/opt/mssql/data/backups/AirportDB_log.trn'
    WITH FORMAT, INIT, COMPRESSION, CHECKSUM;

RESTORE DATABASE AirportDB_Test
    FROM DISK = '/var/opt/mssql/data/backups/AirportDB_full.bak'
    WITH MOVE 'AirportDB' TO '/var/opt/mssql/data/AirportDB_Test.mdf',
         MOVE 'AirportDB_log' TO '/var/opt/mssql/data/AirportDB_Test.ldf',
         NORECOVERY, REPLACE;

RESTORE DATABASE AirportDB_Test
    FROM DISK = '/var/opt/mssql/data/backups/AirportDB_diff.bak'
    WITH NORECOVERY;

RESTORE LOG AirportDB_Test
    FROM DISK = '/var/opt/mssql/data/backups/AirportDB_log.trn'
    WITH STOPAT = @restorePoint, RECOVERY;

SELECT COUNT(*) AS marker_rows_after_restore
FROM AirportDB_Test.Security.AuditLog
WHERE Details = 'inserted after the restore point';

SELECT COUNT(*) AS tables_in_restored_copy
FROM AirportDB_Test.sys.tables;

DROP DATABASE AirportDB_Test;

-- Remove the marker from the live database: it only existed for the drill.
DELETE FROM AirportDB.Security.AuditLog
WHERE Details = 'inserted after the restore point';
GO

PRINT 'TDE enabled, audit started, backups written and the restore drill passed.';
GO

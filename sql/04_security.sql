-- 04_security.sql
--
-- Logins, database users, six roles, permissions, masking and row-level
-- security. This is the file that follows the permission matrix of the
-- report.
--
-- Two mechanisms are used here:
-- 1. GRANT and DENY say what a role may do on a table or a column.
-- 2. Some rules depend on the row itself ("my tickets", "the flights I am
-- assigned to"). For those we use RLS: a small function decides, row by
-- row, whether it is visible to the current login.
--
-- The script can be re-run on an existing database: each object is created
-- only if it does not exist yet.

USE master;
GO

SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ------------------------------------------------------------------
-- 1. Logins at server level
-- A login is the account you connect with. Each demo user gets one.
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

USE AirportDB;
GO

-- ------------------------------------------------------------------
-- 2. Database users and roles
-- The user is the same account inside AirportDB. The role groups the
-- permissions; the user is added to one role.
-- ------------------------------------------------------------------
IF NOT EXISTS (SELECT 1 FROM sys.database_principals WHERE name = 'demo_passenger')
    CREATE USER demo_passenger FOR LOGIN demo_passenger;
IF NOT EXISTS (SELECT 1 FROM sys.database_principals WHERE name = 'demo_checkin')
    CREATE USER demo_checkin FOR LOGIN demo_checkin;
IF NOT EXISTS (SELECT 1 FROM sys.database_principals WHERE name = 'demo_coordinator')
    CREATE USER demo_coordinator FOR LOGIN demo_coordinator;
IF NOT EXISTS (SELECT 1 FROM sys.database_principals WHERE name = 'demo_security')
    CREATE USER demo_security FOR LOGIN demo_security;
IF NOT EXISTS (SELECT 1 FROM sys.database_principals WHERE name = 'demo_hr')
    CREATE USER demo_hr FOR LOGIN demo_hr;
IF NOT EXISTS (SELECT 1 FROM sys.database_principals WHERE name = 'demo_dba')
    CREATE USER demo_dba FOR LOGIN demo_dba;
IF NOT EXISTS (SELECT 1 FROM sys.database_principals WHERE name = 'demo_reader')
    CREATE USER demo_reader FOR LOGIN demo_reader;
GO

IF NOT EXISTS (SELECT 1 FROM sys.database_principals WHERE name = 'role_passenger' AND type = 'R')
    EXEC('CREATE ROLE role_passenger AUTHORIZATION dbo;');
IF NOT EXISTS (SELECT 1 FROM sys.database_principals WHERE name = 'role_checkin_agent' AND type = 'R')
    EXEC('CREATE ROLE role_checkin_agent AUTHORIZATION dbo;');
IF NOT EXISTS (SELECT 1 FROM sys.database_principals WHERE name = 'role_flight_coordinator' AND type = 'R')
    EXEC('CREATE ROLE role_flight_coordinator AUTHORIZATION dbo;');
IF NOT EXISTS (SELECT 1 FROM sys.database_principals WHERE name = 'role_security_officer' AND type = 'R')
    EXEC('CREATE ROLE role_security_officer AUTHORIZATION dbo;');
IF NOT EXISTS (SELECT 1 FROM sys.database_principals WHERE name = 'role_hr_manager' AND type = 'R')
    EXEC('CREATE ROLE role_hr_manager AUTHORIZATION dbo;');
IF NOT EXISTS (SELECT 1 FROM sys.database_principals WHERE name = 'role_dba' AND type = 'R')
    EXEC('CREATE ROLE role_dba AUTHORIZATION dbo;');
GO

-- 3. Put each user in the right role
IF IS_ROLEMEMBER('role_passenger', 'demo_passenger') <> 1
    ALTER ROLE role_passenger ADD MEMBER demo_passenger;
IF IS_ROLEMEMBER('role_checkin_agent', 'demo_checkin') <> 1
    ALTER ROLE role_checkin_agent ADD MEMBER demo_checkin;
IF IS_ROLEMEMBER('role_flight_coordinator', 'demo_coordinator') <> 1
    ALTER ROLE role_flight_coordinator ADD MEMBER demo_coordinator;
IF IS_ROLEMEMBER('role_security_officer', 'demo_security') <> 1
    ALTER ROLE role_security_officer ADD MEMBER demo_security;
IF IS_ROLEMEMBER('role_hr_manager', 'demo_hr') <> 1
    ALTER ROLE role_hr_manager ADD MEMBER demo_hr;
IF IS_ROLEMEMBER('role_dba', 'demo_dba') <> 1
    ALTER ROLE role_dba ADD MEMBER demo_dba;
GO

-- 4. Permissions, role by role
-- A comment above each block says what the role is allowed to do.
-- ------------------------------------------------------------------
-- Passenger: own profile, own tickets, own flights.
GRANT EXECUTE ON Personal.usp_UpdateMyContact TO role_passenger;
GRANT SELECT ON Personal.vw_MyProfile TO role_passenger;
GRANT SELECT ON Commercial.vw_MyTickets TO role_passenger;
GRANT SELECT ON Operational.vw_MyFlights TO role_passenger;
GRANT SELECT ON Commercial.Ticket TO role_passenger; -- filtered by RLS
GO

-- Check-in agent: the flights assigned to them, and the ban yes/no.
GRANT EXECUTE ON Commercial.usp_CheckIn TO role_checkin_agent;
GRANT EXECUTE ON Commercial.usp_AddLuggage TO role_checkin_agent;
GRANT SELECT ON Operational.vw_AgentPassengerList TO role_checkin_agent;
GRANT SELECT ON Security.vw_PassengerBanStatus TO role_checkin_agent;
GRANT SELECT ON Commercial.Ticket TO role_checkin_agent; -- RLS: assigned flights
GRANT UPDATE (SeatNumber) ON Commercial.Ticket TO role_checkin_agent; -- RLS: assigned flights
GRANT SELECT ON Operational.Flight (FlightID, FlightNumber, DepartureTime, Status, DelayMinutes, GateID)
      TO role_checkin_agent;
GRANT SELECT ON Operational.Gate TO role_checkin_agent;
GRANT SELECT ON Operational.Terminal TO role_checkin_agent;
GO

-- Flight coordinator: plans flights and crew, but sees no passenger.
GRANT SELECT, INSERT, UPDATE ON Operational.Flight TO role_flight_coordinator;
GRANT SELECT, INSERT, UPDATE ON Operational.CrewMember TO role_flight_coordinator;
GRANT SELECT ON Operational.Plane TO role_flight_coordinator;
GRANT SELECT ON Operational.Route TO role_flight_coordinator;
GRANT SELECT ON Operational.Airport TO role_flight_coordinator;
GRANT SELECT ON Operational.Terminal TO role_flight_coordinator;
GRANT SELECT ON Operational.Gate TO role_flight_coordinator;
GRANT SELECT ON Operational.vw_FlightLoad TO role_flight_coordinator;
GRANT SELECT ON Workforce.vw_CrewDirectory TO role_flight_coordinator;
GRANT EXECUTE ON Operational.usp_AssignGate TO role_flight_coordinator;
GRANT EXECUTE ON Operational.usp_AssignCrew TO role_flight_coordinator;
-- aggregate only: no access to who is on board
DENY SELECT ON Commercial.Ticket TO role_flight_coordinator;
DENY SELECT ON Personal.Person TO role_flight_coordinator;
GO

-- Security officer: passports in clear text, bans, but no deletion.
GRANT SELECT ON Personal.Person TO role_security_officer;
GRANT SELECT ON Personal.Passport TO role_security_officer;
GRANT SELECT ON Operational.Flight TO role_security_officer;
GRANT UNMASK TO role_security_officer;
GRANT SELECT, INSERT, UPDATE ON Security.BanList TO role_security_officer;
GRANT SELECT ON Operational.vw_FlightManifest TO role_security_officer;
GRANT EXECUTE ON Security.usp_AddBanEntry TO role_security_officer;
DENY DELETE ON Security.BanList TO role_security_officer;
GO

-- HR manager: the workforce, not the passengers.
-- REVOKE removes the SELECT on Person that the Workforce schema grant
-- would otherwise give; the staff view is the way in.
GRANT SELECT, INSERT, UPDATE, DELETE ON SCHEMA::Workforce TO role_hr_manager;
REVOKE SELECT ON Personal.Person FROM role_hr_manager;
GRANT SELECT ON Workforce.vw_StaffProfiles TO role_hr_manager;
GRANT UNMASK TO role_hr_manager;
GRANT EXECUTE ON Workforce.usp_RaiseSalary TO role_hr_manager;
GRANT EXECUTE ON Workforce.usp_UpdateStaffContact TO role_hr_manager;
DENY SELECT ON Personal.Passport TO role_hr_manager;
GO

-- Test account for the masking demonstration: it sees the document
-- numbers, but the database replaces the middle characters.
GRANT SELECT ON Personal.Passport TO demo_reader;
GO

-- DBA: can maintain the database, but not read the business data.
-- The DENY lines are what make the separation real.
IF IS_ROLEMEMBER('db_ddladmin', 'demo_dba') <> 1
    ALTER ROLE db_ddladmin ADD MEMBER demo_dba;
IF IS_ROLEMEMBER('db_backupoperator', 'demo_dba') <> 1
    ALTER ROLE db_backupoperator ADD MEMBER demo_dba;
GRANT VIEW DEFINITION TO role_dba;
DENY SELECT ON Personal.Person TO role_dba;
DENY SELECT ON Personal.Passport TO role_dba;
DENY SELECT ON Commercial.Passenger TO role_dba;
DENY SELECT ON Commercial.Ticket TO role_dba;
DENY SELECT ON Workforce.Employee TO role_dba;
DENY SELECT ON Security.BanList TO role_dba;
GO

-- ------------------------------------------------------------------
-- 5. Audit trail for the DBA
-- Reading the audit file needs CONTROL SERVER, which a DBA should not
-- have. So we sign one procedure with a certificate: the certificate
-- login holds CONTROL SERVER, and the signature gives that permission
-- to this procedure only. The DBA just gets EXECUTE on it.
-- ------------------------------------------------------------------
/* sys.fn_get_audit_file requires CONTROL SERVER. The trail is exposed by a
   signed procedure in master: a certificate login carries CONTROL SERVER, the
   signature lends that permission to this one module only, and the DBA login
   receives EXECUTE on it. No other server permission is granted. */
USE master;
GO
IF NOT EXISTS (SELECT 1 FROM sys.symmetric_keys WHERE name = '##MS_DatabaseMasterKey##')
    CREATE MASTER KEY ENCRYPTION BY PASSWORD = 'Airport#2026!TDE';
GO
IF NOT EXISTS (SELECT 1 FROM sys.certificates WHERE name = 'AuditReaderCert')
    CREATE CERTIFICATE AuditReaderCert WITH SUBJECT = 'Reads the server audit trail for the DBA role';
GO
IF OBJECT_ID('dbo.usp_ReadAuditTrail') IS NOT NULL
    DROP PROCEDURE dbo.usp_ReadAuditTrail;
GO
CREATE PROCEDURE dbo.usp_ReadAuditTrail
    @Top INT = 50
AS
BEGIN
    SET NOCOUNT ON;
    IF @Top IS NULL OR @Top <= 0 SET @Top = 50;

    SELECT TOP (@Top)
           event_time,
           server_principal_name AS LoginName,
           action_id,
           succeeded,
           object_name AS ObjectName,
           LEFT(statement, 200) AS Statement
    FROM sys.fn_get_audit_file('/var/opt/mssql/data/AirportAudit*.sqlaudit', DEFAULT, DEFAULT)
    ORDER BY event_time DESC;
END
GO
ADD SIGNATURE TO dbo.usp_ReadAuditTrail BY CERTIFICATE AuditReaderCert;
IF NOT EXISTS (SELECT 1 FROM sys.server_principals WHERE name = 'AuditReaderLogin')
    CREATE LOGIN AuditReaderLogin FROM CERTIFICATE AuditReaderCert;
GRANT CONTROL SERVER TO AuditReaderLogin;
IF NOT EXISTS (SELECT 1 FROM sys.database_principals WHERE name = 'demo_dba')
    CREATE USER demo_dba FOR LOGIN demo_dba;
GRANT EXECUTE ON dbo.usp_ReadAuditTrail TO demo_dba;
GO

USE AirportDB;
GO

-- ------------------------------------------------------------------
-- 6. Masking
-- A masked column is stored normally; only the result of a SELECT is
-- changed, and only for users without UNMASK.
-- ------------------------------------------------------------------
IF NOT EXISTS (SELECT 1 FROM sys.masked_columns
               WHERE object_id = OBJECT_ID('Personal.Passport') AND name = 'DocumentNumber')
    EXEC(N'ALTER TABLE Personal.Passport ALTER COLUMN DocumentNumber ADD MASKED WITH (FUNCTION = ''partial(2,"****",2)'');');

IF NOT EXISTS (SELECT 1 FROM sys.masked_columns
               WHERE object_id = OBJECT_ID('Personal.Person') AND name = 'Email')
    EXEC(N'ALTER TABLE Personal.Person ALTER COLUMN Email ADD MASKED WITH (FUNCTION = ''email()'');');

IF NOT EXISTS (SELECT 1 FROM sys.masked_columns
               WHERE object_id = OBJECT_ID('Personal.Person') AND name = 'PhoneNumber')
    EXEC(N'ALTER TABLE Personal.Person ALTER COLUMN PhoneNumber ADD MASKED WITH (FUNCTION = ''partial(3,"****",2)'');');
GO

-- ------------------------------------------------------------------
-- 7. Row-level security
-- The function below is called by SQL Server for every row of Ticket.
-- It returns 1 when the current login may see the row. The policy then
-- filters SELECT and blocks INSERT/UPDATE on rows outside the scope.
-- ------------------------------------------------------------------
IF EXISTS (SELECT 1 FROM sys.security_policies WHERE name = 'TicketAccessPolicy')
    DROP SECURITY POLICY Security.TicketAccessPolicy;
IF OBJECT_ID('Security.fn_TicketFilter') IS NOT NULL
    DROP FUNCTION Security.fn_TicketFilter;
GO

CREATE FUNCTION Security.fn_TicketFilter (@PassengerID INT, @FlightID INT)
RETURNS TABLE
WITH SCHEMABINDING
AS
RETURN
    SELECT 1 AS Allowed
    WHERE USER_NAME() = 'dbo'
       OR IS_ROLEMEMBER('role_security_officer') = 1
       OR IS_ROLEMEMBER('role_flight_coordinator') = 1
       OR EXISTS (SELECT 1 FROM Security.UserAccount AS ua
                  WHERE ua.LoginName = USER_NAME()
                    AND ua.PassengerID = @PassengerID)
       OR EXISTS (SELECT 1 FROM Security.AgentFlightAssignment AS a
                  WHERE a.LoginName = USER_NAME()
                    AND a.FlightID = @FlightID);
GO

CREATE SECURITY POLICY Security.TicketAccessPolicy
    ADD FILTER PREDICATE Security.fn_TicketFilter(PassengerID, FlightID) ON Commercial.Ticket,
    ADD BLOCK PREDICATE Security.fn_TicketFilter(PassengerID, FlightID) ON Commercial.Ticket AFTER INSERT,
    ADD BLOCK PREDICATE Security.fn_TicketFilter(PassengerID, FlightID) ON Commercial.Ticket AFTER UPDATE
WITH (STATE = ON);
GO

PRINT 'Logins, roles, grants, masking and RLS configured.';
GO

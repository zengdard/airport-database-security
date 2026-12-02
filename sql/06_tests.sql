-- 06_tests.sql
--
-- 36 checks that prove the security rules, role by role.
--
-- How it works: each test switches to a demo user with EXECUTE AS USER, runs
-- one query, switches back with REVERT, and compares the result with the
-- value we expect. A correct result prints "PASS ...", a wrong one prints
-- "FAIL ...". The last section checks the platform itself (TDE, audits,
-- backup file).
--
-- Run it after 00 to 05. The expected result is 36 PASS and no FAIL.

USE AirportDB;
GO

SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
SET NOCOUNT ON;
GO

PRINT '=== 1. Passenger: own rows only =========================================';
DECLARE @expected INT, @actual INT, @text VARCHAR(200);

SET @expected = 3;
EXECUTE AS USER = 'demo_passenger';
SET @actual = (SELECT COUNT(*) FROM Commercial.Ticket);
REVERT;
IF @actual = @expected PRINT 'PASS  passenger sees 3 own tickets'
ELSE PRINT 'FAIL  passenger sees ' + CAST(@actual AS VARCHAR(10)) + ' tickets, expected 3';

EXECUTE AS USER = 'demo_passenger';
SET @actual = (SELECT COUNT(*) FROM Commercial.Ticket WHERE PassengerID = 2);
REVERT;
IF @actual = 0 PRINT 'PASS  RLS hides another passenger''s tickets'
ELSE PRINT 'FAIL  RLS leaked ' + CAST(@actual AS VARCHAR(10)) + ' foreign tickets';

EXECUTE AS USER = 'demo_passenger';
SET @actual = (SELECT COUNT(*) FROM Personal.vw_MyProfile);
REVERT;
IF @actual = 1 PRINT 'PASS  passenger sees exactly their own profile'
ELSE PRINT 'FAIL  passenger profile rows = ' + CAST(@actual AS VARCHAR(10));

PRINT '';
PRINT '=== 2. Check-in agent: assigned flights only ===========================';
SET @expected = 8;
EXECUTE AS USER = 'demo_checkin';
SET @actual = (SELECT COUNT(*) FROM Commercial.Ticket);
REVERT;
IF @actual = @expected PRINT 'PASS  agent sees the 8 tickets of flights 1-3'
ELSE PRINT 'FAIL  agent sees ' + CAST(@actual AS VARCHAR(10)) + ' tickets, expected 8';

EXECUTE AS USER = 'demo_checkin';
SET @actual = (SELECT COUNT(*) FROM Operational.vw_AgentPassengerList);
REVERT;
IF @actual = 8 PRINT 'PASS  agent passenger list returns 8 rows'
ELSE PRINT 'FAIL  agent passenger list rows = ' + CAST(@actual AS VARCHAR(10));

EXECUTE AS USER = 'demo_checkin';
SET @actual = (SELECT COUNT(*) FROM Commercial.Ticket WHERE FlightID = 7);
REVERT;
IF @actual = 0 PRINT 'PASS  RLS hides tickets of unassigned flight 7'
ELSE PRINT 'FAIL  agent sees ' + CAST(@actual AS VARCHAR(10)) + ' unassigned tickets';

EXECUTE AS USER = 'demo_checkin';
UPDATE Commercial.Ticket SET SeatNumber = '99Z' WHERE TicketID = 9; -- flight 7
SET @actual = @@ROWCOUNT;
REVERT;
IF @actual = 0 PRINT 'PASS  RLS block predicate prevents update outside scope'
ELSE PRINT 'FAIL  agent updated ' + CAST(@actual AS VARCHAR(10)) + ' out-of-scope rows';

EXECUTE AS USER = 'demo_checkin';
SET @actual = (SELECT IsBanned FROM Security.vw_PassengerBanStatus WHERE PassengerID = 6);
REVERT;
IF @actual = 1 PRINT 'PASS  agent sees the ban status of passenger 6'
ELSE PRINT 'FAIL  ban status for passenger 6 = ' + CAST(@actual AS VARCHAR(10));

EXECUTE AS USER = 'demo_checkin';
SET @actual = (SELECT IsBanned FROM Security.vw_PassengerBanStatus WHERE PassengerID = 4);
REVERT;
IF @actual = 0 PRINT 'PASS  expired ban is not reported as active'
ELSE PRINT 'FAIL  expired ban reported as active';

EXECUTE AS USER = 'demo_checkin';
SET @actual = (SELECT COUNT(*) FROM Security.vw_PassengerBanStatus);
REVERT;
IF @actual = 7 PRINT 'PASS  ban-status view returns only the 7 passengers of assigned flights'
ELSE PRINT 'FAIL  ban-status view returns ' + CAST(@actual AS VARCHAR(10)) + ' passengers';

EXECUTE AS USER = 'demo_checkin';
SET @actual = (SELECT COUNT(*) FROM Security.vw_PassengerBanStatus WHERE PassengerID = 7);
REVERT;
IF @actual = 0 PRINT 'PASS  ban-status view hides a passenger on an unassigned flight'
ELSE PRINT 'FAIL  ban-status view leaked a passenger on an unassigned flight';

EXECUTE AS USER = 'demo_checkin';
BEGIN TRY
    SELECT @actual = COUNT(*) FROM Security.BanList;
    PRINT 'FAIL  agent can read the ban list reasons';
END TRY
BEGIN CATCH
    PRINT 'PASS  agent cannot read ban reasons';
END CATCH
REVERT;

PRINT '';
PRINT '=== 3. Check-in procedure: ban list is enforced ========================';
BEGIN TRANSACTION;
EXECUTE AS USER = 'demo_checkin';
BEGIN TRY
    EXEC Commercial.usp_CheckIn @TicketID = 7; -- passenger 6 is banned
    PRINT 'FAIL  check-in of a banned passenger succeeded';
END TRY
BEGIN CATCH
    PRINT 'PASS  check-in of a banned passenger refused';
END CATCH
REVERT;
ROLLBACK TRANSACTION;

BEGIN TRANSACTION;
EXECUTE AS USER = 'demo_checkin';
BEGIN TRY
    EXEC Commercial.usp_CheckIn @TicketID = 1, @NewSeat = '12B', @LuggageWeightKg = 21.5;
    PRINT 'PASS  check-in of a valid passenger succeeds';
END TRY
BEGIN CATCH
    PRINT 'FAIL  valid check-in failed: ' + ERROR_MESSAGE();
END CATCH
REVERT;
ROLLBACK TRANSACTION;

BEGIN TRANSACTION;
EXECUTE AS USER = 'demo_checkin';
BEGIN TRY
    EXEC Commercial.usp_AddLuggage @TicketID = 7, @WeightKg = 10; -- banned passenger
    PRINT 'FAIL  luggage accepted for a banned passenger';
END TRY
BEGIN CATCH
    PRINT 'PASS  luggage refused for a banned passenger';
END CATCH
REVERT;
ROLLBACK TRANSACTION;

DECLARE @seatBefore VARCHAR(5) = (SELECT SeatNumber FROM Commercial.Ticket WHERE TicketID = 1);
EXECUTE AS USER = 'demo_checkin';
BEGIN TRY
    EXEC Commercial.usp_CheckIn @TicketID = 1, @NewSeat = '11Z', @LuggageWeightKg = 0;
    PRINT 'FAIL  invalid luggage accepted';
END TRY
BEGIN CATCH
    PRINT 'PASS  invalid luggage refused';
END CATCH
REVERT;
IF (SELECT SeatNumber FROM Commercial.Ticket WHERE TicketID = 1) = @seatBefore
    PRINT 'PASS  seat change rolled back with the failed luggage'
ELSE PRINT 'FAIL  seat change survived the failed luggage';

PRINT '';
PRINT '=== 4. Flight coordinator: aggregate only ==============================';
SET @expected = 12;
EXECUTE AS USER = 'demo_coordinator';
SET @actual = (SELECT COUNT(*) FROM Operational.vw_FlightLoad);
REVERT;
IF @actual = @expected PRINT 'PASS  coordinator reads 12 flight-load aggregates'
ELSE PRINT 'FAIL  flight-load rows = ' + CAST(@actual AS VARCHAR(10));

EXECUTE AS USER = 'demo_coordinator';
SET @actual = (SELECT SUM(TicketsSold) FROM Operational.vw_FlightLoad);
REVERT;
IF @actual = 15 PRINT 'PASS  load factor counts all 15 tickets'
ELSE PRINT 'FAIL  load factor counts ' + CAST(ISNULL(@actual, 0) AS VARCHAR(10)) + ' tickets';

EXECUTE AS USER = 'demo_coordinator';
BEGIN TRY
    SELECT @actual = COUNT(*) FROM Commercial.Ticket;
    PRINT 'FAIL  coordinator can read individual tickets';
END TRY
BEGIN CATCH
    PRINT 'PASS  coordinator denied on individual tickets';
END CATCH
REVERT;

PRINT '';
PRINT '=== 5. Security officer: full passport, no delete ======================';
EXECUTE AS USER = 'demo_security';
SET @text = (SELECT DocumentNumber FROM Personal.Passport WHERE PassportID = 1);
REVERT;
IF @text = 'P1234567' PRINT 'PASS  security officer reads the unmasked document number'
ELSE PRINT 'FAIL  unexpected value: ' + @text;

EXECUTE AS USER = 'demo_security';
SET @actual = (SELECT COUNT(*) FROM Operational.vw_FlightManifest);
REVERT;
IF @actual = 15 PRINT 'PASS  security officer reads the 15-row manifest'
ELSE PRINT 'FAIL  manifest rows = ' + CAST(@actual AS VARCHAR(10));

EXECUTE AS USER = 'demo_security';
BEGIN TRY
    DELETE FROM Security.BanList WHERE BanID = 1;
    PRINT 'FAIL  security officer deleted a ban entry';
END TRY
BEGIN CATCH
    PRINT 'PASS  security officer cannot delete a ban entry';
END CATCH
REVERT;

PRINT '';
PRINT '=== 6. HR manager: workforce, not passports ============================';
SET @expected = 8;
EXECUTE AS USER = 'demo_hr';
SET @actual = (SELECT COUNT(*) FROM Workforce.Employee);
REVERT;
IF @actual = @expected PRINT 'PASS  HR sees the 8 employees (including salaries)'
ELSE PRINT 'FAIL  HR sees ' + CAST(@actual AS VARCHAR(10)) + ' employees';

EXECUTE AS USER = 'demo_hr';
BEGIN TRY
    SELECT @actual = COUNT(*) FROM Personal.Passport;
    PRINT 'FAIL  HR can read passports';
END TRY
BEGIN CATCH
    PRINT 'PASS  HR denied on passports';
END CATCH
REVERT;

EXECUTE AS USER = 'demo_hr';
SET @actual = (SELECT COUNT(*) FROM Workforce.vw_StaffProfiles);
REVERT;
IF @actual = 8 PRINT 'PASS  HR reads the 8 staff profiles through the view'
ELSE PRINT 'FAIL  staff profiles = ' + CAST(@actual AS VARCHAR(10));

EXECUTE AS USER = 'demo_hr';
BEGIN TRY
    SELECT @actual = COUNT(*) FROM Personal.Person;
    PRINT 'FAIL  HR can read Person directly';
END TRY
BEGIN CATCH
    PRINT 'PASS  HR cannot read Person directly (view only)';
END CATCH
REVERT;

PRINT '';
PRINT '=== 7. DBA: structure without business data ============================';
EXECUTE AS USER = 'demo_dba';
BEGIN TRY
    SELECT @actual = COUNT(*) FROM Personal.Person;
    PRINT 'FAIL  DBA can read personal data';
END TRY
BEGIN CATCH
    PRINT 'PASS  DBA denied on personal data';
END CATCH
REVERT;

EXECUTE AS USER = 'demo_dba';
BEGIN TRY
    SELECT @actual = COUNT(*) FROM Commercial.Ticket;
    PRINT 'FAIL  DBA can read commercial data';
END TRY
BEGIN CATCH
    PRINT 'PASS  DBA denied on commercial data';
END CATCH
REVERT;

PRINT '';
PRINT '=== 8. Dynamic data masking ============================================';
EXECUTE AS USER = 'demo_reader';
SET @text = (SELECT DocumentNumber FROM Personal.Passport WHERE PassportID = 1);
REVERT;
IF @text LIKE '%****%' PRINT 'PASS  unmasked role sees a masked document number (' + @text + ')'
ELSE PRINT 'FAIL  masking did not apply: ' + @text;

EXECUTE AS USER = 'demo_security';
SET @text = (SELECT DocumentNumber FROM Personal.Passport WHERE PassportID = 1);
REVERT;
IF @text = 'P1234567' PRINT 'PASS  UNMASK restores the real value for the security officer'
ELSE PRINT 'FAIL  UNMASK did not work: ' + @text;

PRINT '';
PRINT '=== 9. Report Figure 2: the remaining rights ===========================';
BEGIN TRANSACTION;
EXECUTE AS USER = 'demo_hr';
BEGIN TRY
    EXEC Workforce.usp_UpdateStaffContact @EmployeeID = 1, @PhoneNumber = '+352 0000 0000';
    PRINT 'PASS  HR updates a staff contact through the procedure';
END TRY
BEGIN CATCH
    PRINT 'FAIL  HR staff contact update: ' + ERROR_MESSAGE();
END CATCH
REVERT;
ROLLBACK TRANSACTION;

EXECUTE AS USER = 'demo_hr';
BEGIN TRY
    UPDATE Personal.Person SET PhoneNumber = 'x' WHERE PersonID = 1;
    PRINT 'FAIL  HR can update Person directly';
END TRY
BEGIN CATCH
    PRINT 'PASS  HR cannot update Person directly (procedure only)';
END CATCH
REVERT;

EXECUTE AS USER = 'demo_security';
SET @actual = (SELECT COUNT(*) FROM Operational.Flight);
REVERT;
IF @actual = 12 PRINT 'PASS  security officer reads all 12 flights'
ELSE PRINT 'FAIL  security officer reads ' + CAST(@actual AS VARCHAR(10)) + ' flights';

CREATE TABLE #audit (event_time DATETIME2(7), LoginName SYSNAME, action_id VARCHAR(4),
                     succeeded BIT, ObjectName SYSNAME, Statement NVARCHAR(200));
-- The audit writes to its file with a small delay (QUEUE_DELAY = 1000 ms),
-- so we wait a moment before reading it, otherwise the table is still empty.
WAITFOR DELAY '00:00:02';
EXECUTE AS LOGIN = 'demo_dba';
BEGIN TRY
    INSERT INTO #audit EXEC master.dbo.usp_ReadAuditTrail @Top = 5;
    SET @actual = (SELECT COUNT(*) FROM #audit);
    IF @actual > 0 PRINT 'PASS  DBA reads the audit trail through the procedure'
    ELSE PRINT 'FAIL  DBA audit trail returned no rows';
END TRY
BEGIN CATCH
    PRINT 'FAIL  DBA audit trail: ' + ERROR_MESSAGE();
END CATCH
REVERT;
DROP TABLE #audit;

PRINT '';
PRINT '=== 10. Integrity triggers =============================================';
BEGIN TRANSACTION;
BEGIN TRY
    INSERT INTO Workforce.AirEmployee (EmployeeID, FlightHours) VALUES (1, 0);
    PRINT 'FAIL  employee 1 is both ground and air staff';
END TRY
BEGIN CATCH
    PRINT 'PASS  disjoint trigger rejects a ground employee as air staff';
END CATCH
ROLLBACK TRANSACTION;

PRINT '';
PRINT '=== 11. Platform state =================================================';
SELECT COUNT(*) AS TablesInFiveSchemas
FROM sys.tables
WHERE schema_id IN (SCHEMA_ID('Personal'), SCHEMA_ID('Operational'),
                    SCHEMA_ID('Commercial'), SCHEMA_ID('Security'),
                    SCHEMA_ID('Workforce'));

SELECT name, is_state_enabled AS AuditEnabled
FROM sys.server_audits WHERE name = 'AirportAudit';

SELECT name, is_state_enabled AS SpecificationEnabled
FROM sys.database_audit_specifications WHERE name = 'AirportDbAudit';

SELECT database_id, encryption_state,
       CASE encryption_state WHEN 3 THEN 'Encrypted' WHEN 2 THEN 'Encryption in progress'
                             ELSE 'Not encrypted' END AS TdeStatus
FROM sys.dm_database_encryption_keys
WHERE database_id = DB_ID();

EXEC master.dbo.xp_fileexist '/var/opt/mssql/data/backups/AirportDB_full.bak';

PRINT '';
PRINT '=== End of tests =======================================================';
GO

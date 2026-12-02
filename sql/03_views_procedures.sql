-- 03_views_procedures.sql
--
-- The part the application really uses: nine views, eight stored procedures
-- and two triggers.
--
-- The idea is simple. Instead of giving every role direct access to the
-- tables, we give them a view that already filters the rows, or a procedure
-- that checks who is calling. A view or procedure owned by dbo can read the
-- tables even when the caller cannot, so "see only your own tickets" works
-- without giving SELECT on the whole Ticket table.

USE AirportDB;
GO

SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ------------------------------------------------------------------
-- Views
-- ------------------------------------------------------------------

-- The passenger sees their own Person row, and an employee sees theirs.
-- USER_NAME() returns the login of the person running the query, so the same
-- view works for both kinds of account.
CREATE OR ALTER VIEW Personal.vw_MyProfile
AS
SELECT p.PersonID, p.FirstName, p.MiddleName, p.LastName, p.DateOfBirth,
       p.PlaceOfBirth, p.Sex, p.PhoneNumber, p.Email, p.ResidentialAddress
FROM Personal.Person AS p
WHERE EXISTS (SELECT 1
              FROM Security.UserAccount AS ua
              JOIN Commercial.Passenger AS pa ON pa.PassengerID = ua.PassengerID
              WHERE ua.LoginName = USER_NAME() AND pa.PersonID = p.PersonID)
   OR EXISTS (SELECT 1
              FROM Security.UserAccount AS ua
              JOIN Workforce.Employee AS e ON e.EmployeeID = ua.EmployeeID
              WHERE ua.LoginName = USER_NAME() AND e.PersonID = p.PersonID);
GO

-- The tickets of the connected passenger, with the flight and the route
-- already joined. A passenger has no direct right on these tables.
CREATE OR ALTER VIEW Commercial.vw_MyTickets
AS
SELECT t.TicketID, t.TicketNumber, f.FlightNumber, f.DepartureTime, f.Status,
       o.IATACode AS Origin, d.IATACode AS Destination,
       t.Class, t.SeatNumber, t.Price
FROM Commercial.Ticket AS t
JOIN Operational.Flight AS f ON f.FlightID = t.FlightID
JOIN Operational.Route AS r ON r.RouteID = f.RouteID
JOIN Operational.Airport AS o ON o.AirportID = r.OriginAirportID
JOIN Operational.Airport AS d ON d.AirportID = r.DestinationAirportID
WHERE t.PassengerID = (SELECT ua.PassengerID
                       FROM Security.UserAccount AS ua
                       WHERE ua.LoginName = USER_NAME());
GO

-- The flights the connected passenger has a ticket for.
-- DISTINCT avoids repeating a flight if the passenger has several tickets.
CREATE OR ALTER VIEW Operational.vw_MyFlights
AS
SELECT DISTINCT f.FlightID, f.FlightNumber, f.DepartureTime, f.Status,
       f.DelayMinutes, g.GateNumber, tm.Name AS Terminal
FROM Operational.Flight AS f
JOIN Commercial.Ticket AS t ON t.FlightID = f.FlightID
LEFT JOIN Operational.Gate AS g ON g.GateID = f.GateID
LEFT JOIN Operational.Terminal AS tm ON tm.TerminalID = g.TerminalID
WHERE t.PassengerID = (SELECT ua.PassengerID
                       FROM Security.UserAccount AS ua
                       WHERE ua.LoginName = USER_NAME());
GO

-- The passengers of the flights assigned to the connected agent.
-- Only rows whose flight appears in AgentFlightAssignment are returned.
CREATE OR ALTER VIEW Operational.vw_AgentPassengerList
AS
SELECT f.FlightNumber, f.DepartureTime, t.TicketID, t.SeatNumber, t.Class,
       pa.PassengerID, pe.FirstName, pe.LastName
FROM Security.AgentFlightAssignment AS a
JOIN Operational.Flight AS f ON f.FlightID = a.FlightID
JOIN Commercial.Ticket AS t ON t.FlightID = f.FlightID
JOIN Commercial.Passenger AS pa ON pa.PassengerID = t.PassengerID
JOIN Personal.Person AS pe ON pe.PersonID = pa.PersonID
WHERE a.LoginName = USER_NAME();
GO

-- The full manifest of a flight, with a yes/no ban flag. Note that the flag
-- is computed, but the reason is never exposed here.
CREATE OR ALTER VIEW Operational.vw_FlightManifest
AS
SELECT f.FlightNumber, f.DepartureTime, t.TicketID, t.SeatNumber,
       pe.FirstName, pe.LastName, pa.PassengerID,
       CASE WHEN EXISTS (SELECT 1 FROM Security.BanList AS b
                         WHERE b.PassengerID = pa.PassengerID
                           AND CAST(SYSUTCDATETIME() AS date) BETWEEN b.ActiveFrom AND b.ActiveTo)
            THEN 1 ELSE 0 END AS IsBanned
FROM Operational.Flight AS f
JOIN Commercial.Ticket AS t ON t.FlightID = f.FlightID
JOIN Commercial.Passenger AS pa ON pa.PassengerID = t.PassengerID
JOIN Personal.Person AS pe ON pe.PersonID = pa.PersonID;
GO

-- Number of tickets sold and load factor per flight. This is an aggregate:
-- the coordinator may read it, even though they may not read Ticket.
CREATE OR ALTER VIEW Operational.vw_FlightLoad
AS
SELECT f.FlightID, f.FlightNumber, f.DepartureTime, pl.SeatCount,
       COUNT(t.TicketID) AS TicketsSold,
       CAST(COUNT(t.TicketID) * 100.0 / pl.SeatCount AS DECIMAL(5,1)) AS LoadPercent
FROM Operational.Flight AS f
JOIN Operational.Plane AS pl ON pl.PlaneID = f.PlaneID
LEFT JOIN Commercial.Ticket AS t ON t.FlightID = f.FlightID
GROUP BY f.FlightID, f.FlightNumber, f.DepartureTime, pl.SeatCount;
GO

-- The check-in agent sees only the passengers of their own flights, and only
-- the yes/no answer. The reason stays in BanList, which they cannot read.
CREATE OR ALTER VIEW Security.vw_PassengerBanStatus
AS
SELECT pa.PassengerID, pe.FirstName, pe.LastName,
       CASE WHEN EXISTS (SELECT 1 FROM Security.BanList AS b
                         WHERE b.PassengerID = pa.PassengerID
                           AND CAST(SYSUTCDATETIME() AS date) BETWEEN b.ActiveFrom AND b.ActiveTo)
            THEN 1 ELSE 0 END AS IsBanned
FROM Commercial.Passenger AS pa
JOIN Personal.Person AS pe ON pe.PersonID = pa.PersonID
WHERE USER_NAME() = 'dbo'
   OR EXISTS (SELECT 1
              FROM Security.AgentFlightAssignment AS a
              JOIN Commercial.Ticket AS t ON t.FlightID = a.FlightID
              WHERE a.LoginName = USER_NAME()
                AND t.PassengerID = pa.PassengerID);
GO

-- The air crew, with the number of flights each of them is assigned to.
-- Only employees appear: this is not a passenger directory.
CREATE OR ALTER VIEW Workforce.vw_CrewDirectory
AS
SELECT e.EmployeeID, pe.FirstName, pe.LastName, e.Position,
       ae.FlightHours,
       (SELECT COUNT(*) FROM Operational.CrewMember AS cm
        WHERE cm.AirEmployeeID = e.EmployeeID) AS Assignments
FROM Workforce.Employee AS e
JOIN Personal.Person AS pe ON pe.PersonID = e.PersonID
JOIN Workforce.AirEmployee AS ae ON ae.EmployeeID = e.EmployeeID;
GO

/* Staff-only profiles for HR: it must not see passenger Person rows. */
-- Staff profiles for HR. HR needs the Person data of employees, but must not
-- see the Person rows of passengers; this view only joins through Employee.
CREATE OR ALTER VIEW Workforce.vw_StaffProfiles
AS
SELECT e.EmployeeID, p.PersonID, p.FirstName, p.MiddleName, p.LastName,
       p.DateOfBirth, p.PhoneNumber, p.Email, p.ResidentialAddress,
       e.Position, e.HireDate
FROM Workforce.Employee AS e
JOIN Personal.Person AS p ON p.PersonID = e.PersonID;
GO

-- ------------------------------------------------------------------
-- Stored procedures
-- Each procedure starts with a role check, then the business rule.
-- THROW stops the procedure and returns the message to the client.
-- ------------------------------------------------------------------

-- A passenger may update their own phone, e-mail and address.
-- The first check refuses the call if the caller is not a passenger; the
-- second finds the Person row through the UserAccount table.
CREATE OR ALTER PROCEDURE Personal.usp_UpdateMyContact
    @PhoneNumber VARCHAR(30) = NULL,
    @Email NVARCHAR(254) = NULL,
    @Address NVARCHAR(255) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    IF IS_ROLEMEMBER('role_passenger') <> 1
        THROW 51000, 'Only a passenger can update their own contact data.', 1;

    DECLARE @PassengerID INT =
        (SELECT PassengerID FROM Security.UserAccount WHERE LoginName = USER_NAME());

    IF @PassengerID IS NULL
        THROW 51001, 'No passenger account is linked to this login.', 1;

    UPDATE Personal.Person
    SET PhoneNumber = COALESCE(@PhoneNumber, PhoneNumber),
        Email = COALESCE(@Email, Email),
        ResidentialAddress = COALESCE(@Address, ResidentialAddress)
    WHERE PersonID = (SELECT PersonID FROM Commercial.Passenger
                      WHERE PassengerID = @PassengerID);
END
GO

-- Check-in for a ticket: optional new seat, optional luggage.
-- The ban check is the important one: a banned passenger is refused even if
-- the agent tries. Seat and luggage are written in one transaction, so we
-- never end up with a bag but no seat.
CREATE OR ALTER PROCEDURE Commercial.usp_CheckIn
    @TicketID INT,
    @NewSeat VARCHAR(5) = NULL,
    @LuggageWeightKg DECIMAL(5,2) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    IF IS_ROLEMEMBER('role_checkin_agent') <> 1
        THROW 51010, 'Only a check-in agent can check in a passenger.', 1;

    DECLARE @FlightID INT, @PassengerID INT;
    SELECT @FlightID = FlightID, @PassengerID = PassengerID
    FROM Commercial.Ticket WHERE TicketID = @TicketID;

    IF @FlightID IS NULL
        THROW 51011, 'Ticket not found.', 1;

    IF NOT EXISTS (SELECT 1 FROM Security.AgentFlightAssignment
                   WHERE LoginName = USER_NAME() AND FlightID = @FlightID)
        THROW 51012, 'This flight is not assigned to you.', 1;

    IF EXISTS (SELECT 1 FROM Security.BanList
               WHERE PassengerID = @PassengerID
                 AND CAST(SYSUTCDATETIME() AS date) BETWEEN ActiveFrom AND ActiveTo)
        THROW 51013, 'Passenger is on the ban list - check-in refused.', 1;

    /* Seat and luggage change together, or not at all. */
    IF @NewSeat IS NOT NULL OR @LuggageWeightKg IS NOT NULL
    BEGIN
        SET XACT_ABORT ON;
        BEGIN TRY
            BEGIN TRANSACTION;
            IF @NewSeat IS NOT NULL
                UPDATE Commercial.Ticket SET SeatNumber = @NewSeat WHERE TicketID = @TicketID;
            IF @LuggageWeightKg IS NOT NULL
                INSERT INTO Commercial.Luggage (TicketID, WeightKg)
                VALUES (@TicketID, @LuggageWeightKg);
            COMMIT TRANSACTION;
        END TRY
        BEGIN CATCH
            IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
            THROW;
        END CATCH
    END
END
GO

-- Adds a bag to a ticket, but only if the ticket is on one of the flights
-- assigned to the agent, and if the passenger is not banned.
CREATE OR ALTER PROCEDURE Commercial.usp_AddLuggage
    @TicketID INT,
    @WeightKg DECIMAL(5,2)
AS
BEGIN
    SET NOCOUNT ON;
    IF IS_ROLEMEMBER('role_checkin_agent') <> 1
        THROW 51020, 'Only a check-in agent can register luggage.', 1;

    IF NOT EXISTS (SELECT 1
                   FROM Commercial.Ticket AS t
                   JOIN Security.AgentFlightAssignment AS a ON a.FlightID = t.FlightID
                   WHERE t.TicketID = @TicketID AND a.LoginName = USER_NAME())
        THROW 51021, 'This ticket is not on one of your flights.', 1;

    IF EXISTS (SELECT 1
               FROM Commercial.Ticket AS t
               JOIN Security.BanList AS b ON b.PassengerID = t.PassengerID
               WHERE t.TicketID = @TicketID
                 AND CAST(SYSUTCDATETIME() AS date) BETWEEN b.ActiveFrom AND b.ActiveTo)
        THROW 51022, 'Passenger is on the ban list - luggage refused.', 1;

    INSERT INTO Commercial.Luggage (TicketID, WeightKg) VALUES (@TicketID, @WeightKg);
END
GO

-- Adds a ban. The employee who adds it is read from UserAccount, so the
-- caller cannot choose someone else's name.
CREATE OR ALTER PROCEDURE Security.usp_AddBanEntry
    @PassengerID INT,
    @ActiveFrom DATE,
    @ActiveTo DATE,
    @Reason NVARCHAR(500)
AS
BEGIN
    SET NOCOUNT ON;
    IF IS_ROLEMEMBER('role_security_officer') <> 1
        THROW 51030, 'Only a security officer can modify the ban list.', 1;
    IF @ActiveTo <= @ActiveFrom
        THROW 51031, 'The end date must be after the start date.', 1;

    DECLARE @EmployeeID INT =
        (SELECT EmployeeID FROM Security.UserAccount WHERE LoginName = USER_NAME());
    IF @EmployeeID IS NULL
        THROW 51032, 'No employee account is linked to this login.', 1;

    INSERT INTO Security.BanList (PassengerID, AddedByEmployeeID, ActiveFrom, ActiveTo, Reason)
    VALUES (@PassengerID, @EmployeeID, @ActiveFrom, @ActiveTo, @Reason);
END
GO

-- Gives a gate to a flight. Only a flight coordinator may call it.
CREATE OR ALTER PROCEDURE Operational.usp_AssignGate
    @FlightID INT,
    @GateID INT
AS
BEGIN
    SET NOCOUNT ON;
    IF IS_ROLEMEMBER('role_flight_coordinator') <> 1
        THROW 51040, 'Only a flight coordinator can assign a gate.', 1;

    UPDATE Operational.Flight SET GateID = @GateID WHERE FlightID = @FlightID;
    IF @@ROWCOUNT = 0
        THROW 51041, 'Flight not found.', 1;
END
GO

-- Assigns an air employee to a flight with a crew role.
-- The role is checked here as well as by the CHECK constraint.
CREATE OR ALTER PROCEDURE Operational.usp_AssignCrew
    @FlightID INT,
    @AirEmployeeID INT,
    @CrewRole VARCHAR(30)
AS
BEGIN
    SET NOCOUNT ON;
    IF IS_ROLEMEMBER('role_flight_coordinator') <> 1
        THROW 51050, 'Only a flight coordinator can assign crew.', 1;
    IF @CrewRole NOT IN ('CAPTAIN','FIRST_OFFICER','PURSER','CABIN_CREW')
        THROW 51051, 'Invalid crew role.', 1;

    INSERT INTO Operational.CrewMember (FlightID, AirEmployeeID, CrewRole)
    VALUES (@FlightID, @AirEmployeeID, @CrewRole);
END
GO

-- HR updates the contact data of an employee. The UPDATE goes through
-- Employee, so a passenger ID passed by mistake finds no row.
CREATE OR ALTER PROCEDURE Workforce.usp_UpdateStaffContact
    @EmployeeID INT,
    @PhoneNumber VARCHAR(30) = NULL,
    @Email NVARCHAR(254) = NULL,
    @Address NVARCHAR(255) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    IF IS_ROLEMEMBER('role_hr_manager') <> 1
        THROW 51070, 'Only an HR manager can update staff contact data.', 1;

    /* The procedure only reaches Person through Employee: a passenger has no
       EmployeeID, so HR cannot use it to touch a passenger record. */
    IF NOT EXISTS (SELECT 1 FROM Workforce.Employee WHERE EmployeeID = @EmployeeID)
        THROW 51071, 'Employee not found.', 1;

    UPDATE p
    SET p.PhoneNumber = COALESCE(@PhoneNumber, p.PhoneNumber),
        p.Email = COALESCE(@Email, p.Email),
        p.ResidentialAddress = COALESCE(@Address, p.ResidentialAddress)
    FROM Personal.Person AS p
    JOIN Workforce.Employee AS e ON e.PersonID = p.PersonID
    WHERE e.EmployeeID = @EmployeeID;
END
GO

-- Changes a salary. Only HR may call it, and the amount cannot be negative.
CREATE OR ALTER PROCEDURE Workforce.usp_RaiseSalary
    @EmployeeID INT,
    @NewSalary DECIMAL(12,2)
AS
BEGIN
    SET NOCOUNT ON;
    IF IS_ROLEMEMBER('role_hr_manager') <> 1
        THROW 51060, 'Only an HR manager can change a salary.', 1;
    IF @NewSalary < 0
        THROW 51061, 'Salary cannot be negative.', 1;

    UPDATE Workforce.Employee SET Salary = @NewSalary WHERE EmployeeID = @EmployeeID;
    IF @@ROWCOUNT = 0
        THROW 51062, 'Employee not found.', 1;
END
GO

PRINT 'Views and stored procedures created.';
GO

-- ------------------------------------------------------------------
-- Integrity triggers
-- Ground and air staff are disjoint. A CHECK constraint cannot look at
-- another table, so we use a trigger instead.
-- ------------------------------------------------------------------
CREATE OR ALTER TRIGGER Workforce.trg_GroundEmployee_NotAir
ON Workforce.GroundEmployee
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (SELECT 1
               FROM inserted AS i
               JOIN Workforce.AirEmployee AS a ON a.EmployeeID = i.EmployeeID)
        THROW 52010, 'An employee cannot be both ground and air staff.', 1;
END
GO

CREATE OR ALTER TRIGGER Workforce.trg_AirEmployee_NotGround
ON Workforce.AirEmployee
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (SELECT 1
               FROM inserted AS i
               JOIN Workforce.GroundEmployee AS g ON g.EmployeeID = i.EmployeeID)
        THROW 52011, 'An employee cannot be both air and ground staff.', 1;
END
GO


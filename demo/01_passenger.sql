/* ============================================================================
   DEMO - User 1: Anna Weber, passenger (login demo_passenger)
   Every query is filtered by the view or by the row-level security predicate.
   ============================================================================ */
SET NOCOUNT ON;

PRINT '--- 1. My profile (vw_MyProfile returns only my row) --------------------';
SELECT FirstName, LastName, DateOfBirth, PhoneNumber, Email, ResidentialAddress
FROM Personal.vw_MyProfile;

PRINT '';
PRINT '--- 2. My tickets (vw_MyTickets) ----------------------------------------';
SELECT TicketNumber, FlightNumber, DepartureTime, Status,
       Origin, Destination, Class, SeatNumber, Price
FROM Commercial.vw_MyTickets
ORDER BY DepartureTime;

PRINT '';
PRINT '--- 3. My flights with gate and terminal (vw_MyFlights) -----------------';
SELECT FlightNumber, DepartureTime, Status, DelayMinutes, GateNumber, Terminal
FROM Operational.vw_MyFlights
ORDER BY DepartureTime;

PRINT '';
PRINT '--- 4. RLS: I see 3 tickets, not the 15 in the table --------------------';
SELECT COUNT(*) AS MyVisibleTickets FROM Commercial.Ticket;

PRINT '';
PRINT '--- 5. RLS: another passenger''s tickets are invisible ------------------';
SELECT COUNT(*) AS TicketsOfPassenger2
FROM Commercial.Ticket
WHERE PassengerID = 2;

PRINT '';
PRINT '--- 6. I can update my own contact data (stored procedure) --------------';
EXEC Personal.usp_UpdateMyContact @PhoneNumber = '+352 621 999 000';
SELECT FirstName, LastName, PhoneNumber
FROM Personal.vw_MyProfile;
PRINT 'The update succeeded; the phone stays masked for a passenger (no UNMASK).';

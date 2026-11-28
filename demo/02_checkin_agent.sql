/* ============================================================================
   DEMO - User 2: Claire Muller, check-in agent (login demo_checkin)
   Assigned flights: 1, 2 and 3. Everything else is filtered by RLS.
   ============================================================================ */
SET NOCOUNT ON;

PRINT '--- 1. Passengers on my assigned flights (flights 1-3) ------------------';
SELECT FlightNumber, DepartureTime, TicketID, SeatNumber, Class, FirstName, LastName
FROM Operational.vw_AgentPassengerList
ORDER BY FlightNumber, SeatNumber;

PRINT '';
PRINT '--- 2. Is Omar Haddad banned? The flag only, never the reason -----------';
SELECT FirstName, LastName, IsBanned
FROM Security.vw_PassengerBanStatus
WHERE PassengerID = 6;

PRINT '';
PRINT '--- 3. Check-in of a banned passenger is refused ------------------------';
BEGIN TRY
    EXEC Commercial.usp_CheckIn @TicketID = 7;
END TRY
BEGIN CATCH
    PRINT 'REFUSED: ' + ERROR_MESSAGE();
END CATCH

PRINT '';
PRINT '--- 4. Check-in of Anna Weber (ticket 1 is on my flight 1) --------------';
EXEC Commercial.usp_CheckIn @TicketID = 1, @NewSeat = '12B', @LuggageWeightKg = 21.5;
SELECT TicketID, SeatNumber FROM Commercial.Ticket WHERE TicketID = 1;
PRINT 'The procedure also inserted the 21.5 kg bag; the agent has no direct read on Luggage.';

PRINT '';
PRINT '--- 5. The ban reason is not readable -----------------------------------';
BEGIN TRY
    SELECT BanID, Reason FROM Security.BanList;
END TRY
BEGIN CATCH
    PRINT 'DENIED: ' + ERROR_MESSAGE();
END CATCH

PRINT '';
PRINT '--- 6. RLS: I see 8 tickets (my flights), not the 15 in the table -------';
SELECT COUNT(*) AS MyVisibleTickets FROM Commercial.Ticket;

PRINT '';
PRINT '--- 7. Updating a ticket outside my flights affects 0 rows --------------';
UPDATE Commercial.Ticket SET SeatNumber = '99Z' WHERE TicketID = 9;
PRINT 'Rows updated: ' + CAST(@@ROWCOUNT AS VARCHAR(10));

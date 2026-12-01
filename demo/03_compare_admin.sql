/* ============================================================================
   DEMO - Administrator view, for comparison only (login sa)
   Shows what exists behind the row filters: 15 tickets, 2 ban entries.
   ============================================================================ */
SET NOCOUNT ON;

PRINT '--- What the administrator sees without row filtering -------------------';
SELECT COUNT(*) AS TotalTickets FROM Commercial.Ticket;
SELECT COUNT(*) AS TotalPassengers FROM Commercial.Passenger;
SELECT COUNT(*) AS BanEntries FROM Security.BanList;

PRINT '';
PRINT '--- The passenger saw 3 tickets, the agent 8, the table has 15 ----------';

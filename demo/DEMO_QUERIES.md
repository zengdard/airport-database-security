# Demo queries — copy/paste in DBeaver

Two connections (see `DEMO_DBEAVER.md`):

| Connection | Login | Password |
|---|---|---|
| `PASSENGER` | `demo_passenger` | `Airport#2026!Demo` |
| `AGENT` | `demo_checkin` | `Airport#2026!Demo` |

Reset before recording: `./demo/reset_demo.sh`.
In DBeaver: **Ctrl+Enter** runs the statement under the cursor; **Alt+X** runs the whole script.

---

## User 1 — PASSENGER (Anna Weber)

### 1. Her profile — 1 row

```sql
SELECT FirstName, LastName, DateOfBirth, PhoneNumber, Email, ResidentialAddress
FROM Personal.vw_MyProfile;
```

Phone and e-mail are masked (`+35****01`, `aXXX@XXXX.com`): she has no `UNMASK`.

### 2. Her tickets — 3 rows

```sql
SELECT TicketNumber, FlightNumber, DepartureTime, Status,
       Origin, Destination, Class, SeatNumber, Price
FROM Commercial.vw_MyTickets
ORDER BY DepartureTime;
```

Expected: LX101 seat 12A, LX102 seat 8F, LX110 seat 15A.

### 3. Her flights — 3 rows

```sql
SELECT FlightNumber, DepartureTime, Status, GateNumber, Terminal
FROM Operational.vw_MyFlights
ORDER BY DepartureTime;
```

### 4. RLS: 3 tickets, not 15

```sql
SELECT COUNT(*) AS MyVisibleTickets
FROM Commercial.Ticket;
```

Expected: **3**.

### 5. Another passenger — 0 rows

```sql
SELECT COUNT(*) AS OtherPassengerTickets
FROM Commercial.Ticket
WHERE PassengerID = 2;
```

Expected: **0**.

---

## User 2 — AGENT (Claire Muller, flights 1–3)

### 1. Passengers on her flights — 8 rows

```sql
SELECT FlightNumber, DepartureTime, TicketID, SeatNumber, Class, FirstName, LastName
FROM Operational.vw_AgentPassengerList
ORDER BY FlightNumber, TicketID;
```

### 2. Ban flag, no reason — 1 row

```sql
SELECT FirstName, LastName, IsBanned
FROM Security.vw_PassengerBanStatus
WHERE PassengerID = 6;
```

Expected: Omar Haddad, `IsBanned = 1`.

### 3. The ban-status view is scoped — 7 rows

```sql
SELECT COUNT(*) AS VisiblePassengers
FROM Security.vw_PassengerBanStatus;
```

Expected: **7** passengers of her flights (not all 8 in the table).

### 4. Check-in of a banned passenger — refused

```sql
BEGIN TRY
    EXEC Commercial.usp_CheckIn @TicketID = 7;   -- Omar, banned
END TRY
BEGIN CATCH
    SELECT ERROR_MESSAGE() AS Refused;
END CATCH
```

Expected: `Passenger is on the ban list - check-in refused.`

### 5. Valid check-in — seat 12B

```sql
EXEC Commercial.usp_CheckIn @TicketID = 1, @NewSeat = '12B', @LuggageWeightKg = 21.5;

SELECT TicketID, SeatNumber
FROM Commercial.Ticket
WHERE TicketID = 1;
```

Expected: ticket 1, seat **12B** (was 12A).

### 6. Ban reason — denied

```sql
BEGIN TRY
    SELECT BanID, Reason FROM Security.BanList;
END TRY
BEGIN CATCH
    SELECT ERROR_MESSAGE() AS Denied;
END CATCH
```

Expected: `The SELECT permission was denied on the object 'BanList', database 'AirportDB', schema 'Security'.`

### 7. RLS: 8 tickets, not 15

```sql
SELECT COUNT(*) AS MyVisibleTickets
FROM Commercial.Ticket;
```

Expected: **8**.

### 8. Out-of-scope update — 0 rows

```sql
UPDATE Commercial.Ticket SET SeatNumber = '99Z' WHERE TicketID = 9;   -- flight 7, not hers

SELECT @@ROWCOUNT AS RowsUpdated;
```

Expected: **0**.

---

## Optional — SECURITY OFFICER (Jan Kowalski)

Connection `demo_security`.

```sql
-- Unmasked passport numbers
SELECT PassportID, DocumentType, DocumentNumber, IssuingCountry, ExpiryDate
FROM Personal.Passport
ORDER BY PassportID;

-- Ban list, reasons included
SELECT BanID, PassengerID, AddedByEmployeeID, ActiveFrom, ActiveTo, Reason
FROM Security.BanList;

-- The manifest is no longer empty (RLS role-aware predicate)
SELECT COUNT(*) AS ManifestRows FROM Operational.vw_FlightManifest;

-- Delete is denied
BEGIN TRY
    DELETE FROM Security.BanList WHERE BanID = 1;
END TRY
BEGIN CATCH
    SELECT ERROR_MESSAGE() AS Denied;
END CATCH
```

---

## Optional — COORDINATOR (Thomas Becker)

Connection `demo_coordinator`.

```sql
-- Load factor: 15 tickets counted across 12 flights
SELECT FlightNumber, SeatCount, TicketsSold, LoadPercent
FROM Operational.vw_FlightLoad
ORDER BY DepartureTime;

-- Individual tickets are denied
BEGIN TRY
    SELECT COUNT(*) AS TicketRows FROM Commercial.Ticket;
END TRY
BEGIN CATCH
    SELECT ERROR_MESSAGE() AS Denied;
END CATCH
```

---

## Optional — DBA

Connection `demo_dba`.

```sql
-- Audit trail through the signed procedure
EXEC master.dbo.usp_ReadAuditTrail @Top = 10;

-- Business data is denied
BEGIN TRY
    SELECT COUNT(*) AS Persons FROM Personal.Person;
END TRY
BEGIN CATCH
    SELECT ERROR_MESSAGE() AS Denied;
END CATCH

-- Structure is visible
SELECT s.name AS SchemaName, COUNT(*) AS Tables
FROM sys.tables AS t
JOIN sys.schemas AS s ON s.schema_id = t.schema_id
GROUP BY s.name
ORDER BY s.name;
```

---

## Two-minute order

1. PASSENGER: profile, tickets, count 3, other passenger 0.
2. AGENT: passenger list, ban flag, banned check-in refused, valid check-in 12B,
   ban reason denied, count 8, update 0.
3. Optional: security officer passport + manifest; DBA audit + denial.

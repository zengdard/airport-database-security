# DBeaver demo — two users

DBeaver Community is installed (`io.dbeaver.DBeaverCommunity`, Flathub). It gives the
presentation a real SQL client: connections, SQL editor, result grids and database
errors, instead of a terminal.

Open it from the application menu, or:

```bash
flatpak run io.dbeaver.DBeaverCommunity
```

---

## 1. Create the two connections (once)

**Database → New Database Connection → SQL Server**

| Field | Value |
|---|---|
| Host | `localhost` |
| Port | `14333` |
| Database | `AirportDB` |
| Authentication | Database native |
| Username | `demo_passenger` (connection 1), `demo_checkin` (connection 2) |
| Password | `Airport#2026!Demo` |
| Save password | yes |

In **Driver properties**, set:

```
trustServerCertificate = true
encrypt = false
```

Click **Test Connection**. On the first attempt DBeaver downloads the SQL Server
driver (`mssql-jdbc`); accept it. Name the connections `PASSENGER` and `AGENT`.

> The container must be running: `docker start airport-sql`.

---

## 2. User 1 — passenger

1. Open the `PASSENGER` connection, then **SQL Editor** (F3).
2. Open `demo/01_passenger.sql` (drag it into the editor, or File → Open).
3. Execute the whole script: **Alt+X**.
4. Show the result tabs:
   - profile: **1 row**, Anna Weber;
   - tickets: **3 rows** (LX101, LX102, LX110);
   - flights: 3 rows with gate and terminal;
   - count: **3**;
   - other passenger: **0**.

Say: “The page and the editor send the same SELECT; the filter is in the database.”

---

## 3. User 2 — check-in agent

1. Open the `AGENT` connection, **SQL Editor**, open `demo/02_checkin_agent.sql`.
2. **Alt+X**.
3. Show:
   - passenger list: **8 rows**, flights LX101–LX103;
   - Omar Haddad: `IsBanned = 1`;
   - check-in ticket 7: error **“Passenger is on the ban list - check-in refused.”**;
   - check-in ticket 1: seat **12B**;
   - `SELECT ... FROM Security.BanList`: **permission denied**;
   - count: **8**;
   - update ticket 9: **0 rows**.

The two errors are the proof: the database refuses, not the client.

---

## 4. Optional — security officer and DBA

Create two more connections with `demo_security` and `demo_dba`:

```sql
-- security officer: unmasked passport and ban list
SELECT TOP 5 DocumentNumber FROM Personal.Passport;
SELECT TOP 5 BanID, Reason FROM Security.BanList;

-- DBA: audit trail, then denied business data
EXEC master.dbo.usp_ReadAuditTrail @Top = 10;
SELECT COUNT(*) FROM Personal.Person;   -- error 229
```

---

## 5. Recording the video (if you redo it)

1. `./demo/reset_demo.sh` — seed state (seat 12A, no extra bag).
2. Open DBeaver full screen, both connections visible in the panel.
3. Start the screen recorder: GNOME `Ctrl+Alt+Shift+R`, or OBS.
4. Follow sections 2 and 3, 20–30 seconds per result tab.
5. Stop, save as `demo/AirportDB_dbeaver.mp4`.

The existing `AirportDB_demo.mp4` (terminal screencast) stays valid as a backup.

## Troubleshooting

| Symptom | Fix |
|---|---|
| `Login timeout` | `docker start airport-sql`, wait 30 s |
| `The driver has not been downloaded` | Accept the driver download on Test Connection |
| TLS / certificate error | Set `trustServerCertificate=true` and `encrypt=false` |
| `Login failed` | Password `Airport#2026!Demo`; the database may have been rebuilt |
| Empty result grids | You are on the wrong connection (check the user in the toolbar) |

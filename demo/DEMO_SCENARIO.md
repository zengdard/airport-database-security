# Two-user demo (3 minutes)

The project asks for a **video showing interaction with the database as two different
users**. This demo uses two real logins — not `EXECUTE AS` — so the recording shows the
actual authentication and the rights that come with each account.

| User | Login | Person | Role |
|---|---|---|---|
| 1 | `demo_passenger` | Anna Weber (P1) | `role_passenger` |
| 2 | `demo_checkin` | Claire Muller (E1) | `role_checkin_agent` |

The seed data gives Anna **3 tickets** (flights LX101, LX102, LX110), and Claire is the
check-in agent for **flights 1–3 only** (8 tickets). The table contains **15 tickets** in
total, so the difference is visible.

## The video

`demo/AirportDB_demo.mp4` — 1 min 26, 1920×1080, silent — is generated from the **real
output** of the database by `demo/make_video.py`. Play it during the presentation and
narrate over it: each step carries a **PROOF** panel with the result that was actually
returned. The two users are identified by their login in the title bar.

Regenerate it after a change to the database or the demo:

```bash
./demo/reset_demo.sh
python3 demo/make_video.py
./demo/reset_demo.sh        # leave the database in the seed state
```

---

## Before recording

```bash
cd /home/jeremy/Projets/airport-database
docker start airport-sql          # if it is not already running

./demo/reset_demo.sh              # optional: back to the seed state (seat 12A, no bag)
PAUSE=0 ./demo/run_demo.sh        # dry run, checks that everything works
```

Then record with **`./demo/run_demo.sh`** (it pauses between the two users) and talk over it.
The script prints each block with its own header; nothing is typed live, so the recording
cannot fail on a typo.

Manual alternative, if you prefer to type in a live session:

```bash
docker exec -it airport-sql /opt/mssql-tools18/bin/sqlcmd \
  -S localhost -U demo_passenger -P 'Airport#2026!Demo' -C -d AirportDB
```

---

## Timeline

### 0:00 — Introduction (15 s)

> "This is the AirportDB database on SQL Server 2019. I will connect twice: first as a
> passenger, then as a check-in agent. Same database, same tables — different rows and
> different actions, because of views, GRANT/DENY and row-level security."

### 0:15 — User 1: Anna Weber, passenger (60 s)

What appears on screen:

1. **`Personal.vw_MyProfile`** — exactly one row, Anna. The view filters on the login.
2. **`Commercial.vw_MyTickets`** — her 3 tickets: LX101 seat 12A, LX102 seat 8F, LX110 seat 15A.
3. **`Operational.vw_MyFlights`** — gates A01, B01, A05 and terminals.
4. **`SELECT COUNT(*) FROM Commercial.Ticket`** — **3**, not 15. That is the RLS filter predicate.
5. **`WHERE PassengerID = 2`** — **0 rows**. Marc Dubois' tickets are invisible.
6. **`usp_UpdateMyContact`** — the update succeeds; the phone stays masked for a passenger
   (only the security officer has `UNMASK`).

> "She sees her own rows and nothing else. The filter is in the database, not in the application."

### 1:15 — User 2: Claire Muller, check-in agent (75 s)

1. **`Operational.vw_AgentPassengerList`** — **8 passengers**, only flights 1–3. Anna appears,
   but not the passengers of flight 7.
2. **Ban flag** for Omar Haddad — `IsBanned = 1`, no reason shown.
3. **`usp_CheckIn @TicketID = 7`** — refused:
   `Passenger is on the ban list - check-in refused.`
4. **`usp_CheckIn @TicketID = 1, @NewSeat = '12B', @LuggageWeightKg = 21.5`** — succeeds;
   the seat changes to 12B, the bag is inserted by the procedure.
5. **`SELECT ... FROM Security.BanList`** — `DENIED`: an agent never sees the reason.
6. **`SELECT COUNT(*) FROM Commercial.Ticket`** — **8**, not 15.
7. **`UPDATE ... WHERE TicketID = 9`** (flight 7, not assigned) — **0 rows**. The RLS block
   predicate silently prevents the update.

> "Same table as user 1, but a different slice: assigned flights only, ban flag without the
> reason, and writes outside her scope affect zero rows."

### 2:30 — Comparison, administrator (20 s)

The script then connects as `sa` and shows the real volume: **15 tickets, 8 passengers,
2 ban entries**.

> "The data is all there. The two users simply never see it: 3 rows for the passenger,
> 8 for the agent, 15 for the administrator."

### 2:50 — Close (10 s)

> "Least privilege and row-level security are enforced by the engine. The application does
> not filter anything; if it is bypassed, the database still returns only the allowed rows."

---

## Recording tips

- 1080p, terminal font at 14–16 pt, dark background; hide notifications.
- On GNOME, `Ctrl+Alt+Shift+R` records the screen directly (Wayland).
- On X11, ffmpeg works:
  `ffmpeg -f x11grab -framerate 25 -video_size 1920x1080 -i :0.0 -c:v libx264 -preset veryfast demo.mp4`
- Or OBS Studio (free) if you want to switch between the terminal and the slides.
- Do a `PAUSE=0 ./demo/run_demo.sh` dry run first; if it prints `Demo finished.`, record.

## If something fails

| Symptom | Fix |
|---|---|
| `Container airport-sql is not running` | `docker start airport-sql` |
| Login failed | `./demo/reset_demo.sh` rebuilds the logins with the documented password |
| Seat already 12B / bag already there | `./demo/reset_demo.sh` before recording |
| No output / empty tables | The database was rebuilt: `./demo/reset_demo.sh` |

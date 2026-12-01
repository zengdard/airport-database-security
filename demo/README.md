# Two-user demo

The project requires a video showing the database used by two different users.
This folder contains the recording and the SQL used to produce it.

| File | Content |
|---|---|
| `AirportDB_demo.mp4` | 1 min 26, 1920×1080: passenger, check-in agent, then the administrator view |
| `01_passenger.sql` | Queries of Anna Weber (`demo_passenger`) |
| `02_checkin_agent.sql` | Queries of Claire Muller (`demo_checkin`, flights 1–3) |
| `03_compare_admin.sql` | Counts as `sa`, for comparison |
| `run_demo.sh` | Runs the two logins with a pause between blocks |
| `reset_demo.sh` | Rebuilds the seed state before recording |
| `DEMO_DBEAVER.md` | Same demo in DBeaver: two connections, SQL editor, result grids |
| `DEMO_QUERIES.md` | Copy/paste queries per user, with the expected results |

## Run it

```bash
docker start airport-sql          # if needed
./demo/reset_demo.sh              # clean seed (seat 12A, 12 bags)
./demo/run_demo.sh                # the demo, with pauses
```

`PAUSE=0 ./demo/run_demo.sh` runs it without stopping; `CONTAINER=...` targets
another container.

## What it proves

| Step | Result |
|---|---|
| Passenger profile / tickets | 1 profile row, 3 tickets (LX101, LX102, LX110) |
| Passenger `COUNT(*)` on Ticket | **3**, while the table holds 15 |
| Passenger reading passenger 2 | **0 rows** |
| Agent passenger list | **8 rows**, flights 1–3 only |
| Agent on a banned passenger (ticket 7) | check-in **refused** |
| Agent on ticket 1 | check-in accepted, seat 12A → 12B |
| Agent reading `Security.BanList` | **permission denied** |
| Agent updating ticket 9 (flight 7) | **0 rows** |
| Administrator | 15 tickets, 8 passengers, 2 bans |

The two users connect with their own logins; no `EXECUTE AS` is used.

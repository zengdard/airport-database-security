# Web interface

A small Flask front end over AirportDB. Each page runs its SQL with the matching SQL
Server login, so the rows and actions are filtered by the database, not by the page.

| Page | Login | Shows |
|---|---|---|
| `/passenger` | `demo_passenger` | own profile, 3 tickets, flights |
| `/agent` | `demo_checkin` | passengers of flights 1–3, check-in form, denied ban reasons |
| `/security` | `demo_security` | unmasked passports, ban list, manifest |
| `/dba` | `demo_dba` | tables, audit trail, denied business data |

## Run

```bash
pip install -r ui/requirements.txt
python3 ui/app.py           # http://localhost:8080
```

The container `airport-sql` must be running (`docker start airport-sql`).
Set `CONTAINER`, `DEMO_PASSWORD` or `PORT` to override the defaults.

## Note

This is a demonstration front end, not part of the security boundary. It calls
`sqlcmd` inside the container with the selected login; anyone who can run the
container can also use `sqlcmd` directly. The access control lives in
`sql/04_security.sql` (roles, RLS, masking, DENY).

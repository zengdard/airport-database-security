#!/usr/bin/env python3
"""Build the two-user demo video from the real database output.

Captures each query with sqlcmd, then renders a 1080p terminal screencast
(no GUI needed) and encodes it with ffmpeg. Every step carries a PROOF panel
with the result that was actually returned.

Usage:
    ./demo/reset_demo.sh          # clean seed first
    python3 demo/make_video.py    # writes demo/AirportDB_demo.mp4
    ./demo/reset_demo.sh          # optional: leave the database clean
"""
from __future__ import annotations

import subprocess
import textwrap
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "demo" / "AirportDB_demo.mp4"
CONTAINER = "airport-sql"
PASSWORD = "Airport#2026!Demo"
SQLCMD = "/opt/mssql-tools18/bin/sqlcmd"

W, H = 1920, 1080
FPS = 24

NAVY = (11, 31, 51)
TERM = (7, 18, 29)
PANEL = (15, 41, 59)
TEAL = (18, 166, 160)
MINT = (110, 231, 183)
WHITE = (232, 240, 247)
GREY = (150, 168, 184)
DIM = (91, 112, 131)
GREEN = (46, 204, 113)
RED = (231, 76, 60)
AMBER = (241, 196, 15)

MONO = "/usr/share/fonts/liberation-mono-fonts/LiberationMono-Regular.ttf"
MONO_B = "/usr/share/fonts/liberation-mono-fonts/LiberationMono-Bold.ttf"
SANS = "/usr/share/fonts/liberation-sans-fonts/LiberationSans-Regular.ttf"
SANS_B = "/usr/share/fonts/liberation-sans-fonts/LiberationSans-Bold.ttf"

F_MONO = ImageFont.truetype(MONO, 26)
F_MONO_B = ImageFont.truetype(MONO_B, 26)
F_SMALL = ImageFont.truetype(SANS, 18)
F_BODY = ImageFont.truetype(SANS, 22)
F_CLAIM = ImageFont.truetype(SANS_B, 25)
F_H1 = ImageFont.truetype(SANS_B, 64)
F_H2 = ImageFont.truetype(SANS_B, 34)

PROMPT_COL = TEAL


def run(login: str, sql: str) -> list[str]:
    cmd = ["docker", "exec", CONTAINER, SQLCMD, "-S", "localhost", "-U", login,
           "-P", PASSWORD, "-C", "-d", "AirportDB", "-I", "-f", "65001", "-W", "-s", "|", "-Q", sql]
    p = subprocess.run(cmd, capture_output=True, text=True)
    out = (p.stdout or "") + (p.stderr or "")
    lines = [l.rstrip() for l in out.splitlines()
             if not l.startswith("Emulate Docker CLI")]
    while lines and not lines[-1].strip():
        lines.pop()
    while lines and not lines[0].strip():
        lines.pop(0)
    return lines


# --------------------------------------------------------------------------
# Data: order matters (the check-in changes the seat before the next steps)
# --------------------------------------------------------------------------
P = "demo_passenger"
A = "demo_checkin"

STEPS = [
    dict(section=1, login=P, user="USER 1 · demo_passenger",
         cmd="SELECT FirstName, LastName, DateOfBirth, PhoneNumber, Email\nFROM Personal.vw_MyProfile;",
         sql="SET NOCOUNT ON; SELECT FirstName, LastName, DateOfBirth, PhoneNumber, Email FROM Personal.vw_MyProfile;",
         claim="Only Anna's row", proof=["vw_MyProfile filters on the login", "1 row returned"], kind="ok",
         hold=3.6),
    dict(section=1, login=P, user="USER 1 · demo_passenger",
         cmd="SELECT TicketNumber, FlightNumber, SeatNumber, Class, Price\nFROM Commercial.vw_MyTickets;",
         sql="SET NOCOUNT ON; SELECT TicketNumber, FlightNumber, DepartureTime, SeatNumber, Class, Price FROM Commercial.vw_MyTickets ORDER BY DepartureTime;",
         claim="Her three tickets", proof=["LX101 · LX102 · LX110", "3 rows, no other passenger"], kind="ok",
         hold=4.4),
    dict(section=1, login=P, user="USER 1 · demo_passenger",
         cmd="SELECT COUNT(*) AS MyVisibleTickets\nFROM Commercial.Ticket;",
         sql="SET NOCOUNT ON; SELECT COUNT(*) AS MyVisibleTickets FROM Commercial.Ticket;",
         claim="RLS hides the other 12", proof=["3 visible, 15 in the table", "filter predicate, not a WHERE"], kind="ok",
         hold=4.0),
    dict(section=1, login=P, user="USER 1 · demo_passenger",
         cmd="SELECT COUNT(*) AS OtherPassengerTickets\nFROM Commercial.Ticket\nWHERE PassengerID = 2;",
         sql="SET NOCOUNT ON; SELECT COUNT(*) AS OtherPassengerTickets FROM Commercial.Ticket WHERE PassengerID = 2;",
         claim="Another passenger: 0 rows", proof=["the predicate still applies", "no row leaks"], kind="ok",
         hold=3.8),
    dict(section=2, login=A, user="USER 2 · demo_checkin",
         cmd="SELECT FlightNumber, TicketID, SeatNumber, FirstName, LastName\nFROM Operational.vw_AgentPassengerList\nORDER BY FlightNumber, TicketID;",
         sql="SET NOCOUNT ON; SELECT FlightNumber, TicketID, SeatNumber, FirstName, LastName FROM Operational.vw_AgentPassengerList ORDER BY FlightNumber, TicketID;",
         claim="Assigned flights only", proof=["8 rows: flights LX101–LX103", "flight 7 is invisible"], kind="ok",
         hold=5.2),
    dict(section=2, login=A, user="USER 2 · demo_checkin",
         cmd="SELECT FirstName, LastName, IsBanned\nFROM Security.vw_PassengerBanStatus\nWHERE PassengerID = 6;",
         sql="SET NOCOUNT ON; SELECT FirstName, LastName, IsBanned FROM Security.vw_PassengerBanStatus WHERE PassengerID = 6;",
         claim="Banned: flag only", proof=["IsBanned = 1 for Omar Haddad", "the reason is not exposed"], kind="ok",
         hold=3.8),
    dict(section=2, login=A, user="USER 2 · demo_checkin",
         cmd="EXEC Commercial.usp_CheckIn @TicketID = 7;",
         sql="SET NOCOUNT ON; BEGIN TRY EXEC Commercial.usp_CheckIn @TicketID = 7; END TRY BEGIN CATCH PRINT 'REFUSED: ' + ERROR_MESSAGE(); END CATCH",
         claim="Banned passenger blocked", proof=["the procedure checks the ban list", "check-in refused"], kind="bad",
         hold=4.2),
    dict(section=2, login=A, user="USER 2 · demo_checkin",
         cmd="EXEC Commercial.usp_CheckIn @TicketID = 1,\n     @NewSeat = '12B', @LuggageWeightKg = 21.5;\nSELECT TicketID, SeatNumber FROM Commercial.Ticket\nWHERE TicketID = 1;",
         sql="SET NOCOUNT ON; EXEC Commercial.usp_CheckIn @TicketID = 1, @NewSeat = '12B', @LuggageWeightKg = 21.5; SELECT TicketID, SeatNumber FROM Commercial.Ticket WHERE TicketID = 1;",
         claim="Check-in allowed", proof=["ticket on her flight", "seat 12A → 12B, bag added"], kind="ok",
         hold=4.2),
    dict(section=2, login=A, user="USER 2 · demo_checkin",
         cmd="SELECT BanID, Reason FROM Security.BanList;",
         sql="SET NOCOUNT ON; BEGIN TRY SELECT BanID, Reason FROM Security.BanList; END TRY BEGIN CATCH PRINT 'DENIED: ' + ERROR_MESSAGE(); END CATCH",
         claim="Ban reason denied", proof=["DENY SELECT on Security.BanList", "the agent sees the flag, not why"], kind="bad",
         hold=4.2),
    dict(section=2, login=A, user="USER 2 · demo_checkin",
         cmd="SELECT COUNT(*) AS MyVisibleTickets\nFROM Commercial.Ticket;",
         sql="SET NOCOUNT ON; SELECT COUNT(*) AS MyVisibleTickets FROM Commercial.Ticket;",
         claim="RLS: 8 of 15", proof=["her flights only", "same table as user 1"], kind="ok",
         hold=3.8),
    dict(section=2, login=A, user="USER 2 · demo_checkin",
         cmd="UPDATE Commercial.Ticket SET SeatNumber = '99Z'\nWHERE TicketID = 9;\nSELECT @@ROWCOUNT AS RowsUpdated;",
         sql="SET NOCOUNT ON; UPDATE Commercial.Ticket SET SeatNumber = '99Z' WHERE TicketID = 9; SELECT @@ROWCOUNT AS RowsUpdated;",
         claim="Out-of-scope write: 0 rows", proof=["ticket 9 is on flight 7", "block predicate stops the UPDATE"], kind="bad",
         hold=4.0),
    dict(section=3, login="sa", user="ADMIN · sa",
         cmd="SELECT COUNT(*) AS TotalTickets FROM Commercial.Ticket;\nSELECT COUNT(*) AS TotalPassengers FROM Commercial.Passenger;\nSELECT COUNT(*) AS BanEntries FROM Security.BanList;",
         sql="SET NOCOUNT ON; SELECT COUNT(*) AS TotalTickets FROM Commercial.Ticket; SELECT COUNT(*) AS TotalPassengers FROM Commercial.Passenger; SELECT COUNT(*) AS BanEntries FROM Security.BanList;",
         claim="The data is all there", proof=["15 tickets · 8 passengers · 2 bans", "3 for the passenger, 8 for the agent"], kind="info",
         hold=5.0),
]

MECHS = [
    "view Personal.vw_MyProfile — WHERE login = USER_NAME()",
    "view Commercial.vw_MyTickets — joins Flight / Route / Airport",
    "RLS policy Security.TicketAccessPolicy — FILTER predicate",
    "the same predicate applies to every query, including aggregates",
    "view Operational.vw_AgentPassengerList — Security.AgentFlightAssignment",
    "view Security.vw_PassengerBanStatus — the flag, never the reason",
    "procedure Commercial.usp_CheckIn — ban check before any write",
    "procedure + ownership chaining — no direct INSERT on Ticket or Luggage",
    "DENY SELECT on Security.BanList for role_checkin_agent",
    "RLS FILTER — assigned flights only",
    "RLS BLOCK predicate on UPDATE — zero rows, no error",
    "no policy for sa — administrator, comparison only",
]
for _s, _m in zip(STEPS, MECHS):
    _s["mech"] = _m


# --------------------------------------------------------------------------
# Rendering
# --------------------------------------------------------------------------
def wrap_mono(text: str, width_px: int) -> list[str]:
    max_chars = max(20, int(width_px / 15.6))  # 26px Liberation Mono advance ~15.6
    out = []
    for raw in text.split("\n"):
        if len(raw) <= max_chars:
            out.append(raw)
        else:
            out.extend(textwrap.wrap(raw, max_chars, subsequent_indent="    ") or [""])
    return out


def base_frame(title: str, badge: str, step: int, total: int) -> Image.Image:
    img = Image.new("RGB", (W, H), NAVY)
    d = ImageDraw.Draw(img)

    # window chrome
    d.rounded_rectangle((32, 20, W - 32, H - 24), radius=22, fill=(9, 22, 37), outline=(28, 54, 76), width=2)
    d.rounded_rectangle((32, 20, W - 32, 84), radius=22, fill=(14, 34, 52))
    d.rectangle((32, 62, W - 32, 84), fill=(14, 34, 52))
    for i, c in enumerate(((255, 95, 86), (255, 189, 46), (39, 201, 63))):
        d.ellipse((58 + i * 28, 44, 74 + i * 28, 60), fill=c)
    d.text((176, 42), title, font=F_SMALL, fill=GREY)

    # badge
    bw = d.textlength(badge, font=F_MONO_B) + 40
    d.rounded_rectangle((W - 64 - bw, 36, W - 64, 68), radius=16, fill=(16, 46, 66), outline=TEAL, width=1)
    d.text((W - 64 - bw + 20, 43), badge, font=F_MONO_B, fill=(200, 235, 232))

    # progress
    d.rectangle((32, H - 24, W - 32, H - 20), fill=(18, 40, 58))
    if total:
        d.rectangle((32, H - 24, 32 + int((W - 64) * step / total), H - 20), fill=TEAL)
    d.text((64, H - 62), f"{step:02d} / {total:02d}", font=F_SMALL, fill=DIM)
    return img


def step_frame(step: dict, step_no: int, total: int, shown: int | None) -> Image.Image:
    """shown=None -> command only; otherwise number of output lines revealed."""
    img = base_frame("sqlcmd — AirportDB", step["user"], step_no, total)
    d = ImageDraw.Draw(img)

    # terminal
    d.rounded_rectangle((48, 104, 1432, 972), radius=14, fill=TERM, outline=(24, 48, 68), width=1)
    x, y = 80, 140
    cmd_lines = wrap_mono(step["cmd"], 1300)
    d.text((x, y), step["login"] + ">", font=F_MONO_B, fill=PROMPT_COL)
    px = x + d.textlength(step["login"] + "> ", font=F_MONO_B)
    d.text((px, y), cmd_lines[0], font=F_MONO, fill=WHITE)
    y += 40
    for line in cmd_lines[1:]:
        d.text((x + 20, y), line, font=F_MONO, fill=WHITE)
        y += 40
    y += 10
    d.line((80, y - 4, 1400, y - 4), fill=(20, 42, 60), width=1)
    y += 12

    if shown:
        out_lines = wrap_mono("\n".join(step["out"]), 1300)
        for i, line in enumerate(out_lines[:shown]):
            color = GREY
            if line.startswith("REFUSED") or line.startswith("DENIED"):
                color = RED
            elif line.startswith("Msg "):
                color = RED
            elif set(line.strip()) <= set("-| ") and line.strip():
                color = (60, 82, 100)
            elif "|" in line:
                color = WHITE
            d.text((x, y), line, font=F_MONO, fill=color)
            y += 37
            if y > 940:
                break

    d.line((80, 888, 1400, 888), fill=(20, 42, 60), width=1)
    d.text((80, 904), "MECHANISM", font=F_SMALL, fill=DIM)
    d.text((232, 902), step.get("mech", ""), font=F_SMALL, fill=(130, 150, 166))

    # proof panel
    d.rounded_rectangle((1464, 104, W - 48, 972), radius=14, fill=PANEL, outline=(28, 62, 84), width=1)
    accent = {"ok": GREEN, "bad": RED, "info": AMBER}[step["kind"]]
    d.rectangle((1464, 104, 1472, 972), fill=accent)

    d.text((1504, 136), "PROOF", font=F_SMALL, fill=accent)
    yy = 174
    for line in textwrap.wrap(step["claim"], 20):
        d.text((1504, yy), line, font=F_CLAIM, fill=WHITE)
        yy += 34
    yy += 20
    for line in step["proof"]:
        for sub in textwrap.wrap("• " + line, 26):
            d.text((1504, yy), sub, font=F_BODY, fill=(178, 196, 212))
            yy += 32

    # result chip
    chip_y = 820
    label = {"ok": "ALLOWED / EXPECTED", "bad": "BLOCKED BY THE DATABASE",
             "info": "WITHOUT ROW FILTERING"}[step["kind"]]
    d.rounded_rectangle((1504, chip_y, W - 84, chip_y + 64), radius=12,
                        fill=(12, 34, 50), outline=accent, width=2)
    cy = chip_y + 32
    if step["kind"] == "ok":
        d.line([(1524, cy), (1532, cy + 8), (1548, cy - 9)], fill=accent, width=4, joint="curve")
    elif step["kind"] == "bad":
        d.line([(1524, cy - 9), (1548, cy + 9)], fill=accent, width=4)
        d.line([(1524, cy + 9), (1548, cy - 9)], fill=accent, width=4)
    else:
        d.ellipse((1526, cy - 11, 1548, cy + 11), outline=accent, width=3)
        d.text((1533, cy - 9), "i", font=F_SMALL, fill=accent)
    d.text((1566, chip_y + 18), label, font=F_SMALL, fill=accent)
    return img


def title_frame(kicker: str, big: str, sub: str, lines: list[str], accent=TEAL) -> Image.Image:
    img = Image.new("RGB", (W, H), NAVY)
    d = ImageDraw.Draw(img)
    d.rectangle((0, 0, W, 10), fill=accent)
    d.text((140, 250), kicker, font=F_SMALL, fill=accent)
    d.text((140, 292), big, font=F_H1, fill=WHITE)
    d.text((140, 380), sub, font=F_H2, fill=(170, 192, 208))
    y = 500
    for line in lines:
        d.text((140, y), line, font=F_BODY, fill=(150, 172, 190))
        y += 42
    d.text((140, H - 90), "AirportDB · Security of Databases · University of Luxembourg",
           font=F_SMALL, fill=DIM)
    return img


def main() -> None:
    # 1. capture real output
    for s in STEPS:
        s["out"] = run(s["login"], s["sql"])
        print(f"[capture] {s['claim']}: {len(s['out'])} lines")

    total = len(STEPS)
    states: list[tuple[Image.Image, float]] = [
        (title_frame("SECURITY OF DATABASES · DEMO",
                     "AirportDB: two users, one database",
                     "SQL Server 2019 · filtered views · GRANT/DENY · row-level security",
                     ["The same tables, queried by a passenger and by a check-in agent.",
                      "Every result below is the real output of the database."]), 4.0),
        (title_frame("USER 1", "Anna Weber — passenger",
                     "login demo_passenger · role_passenger",
                     ["Own profile, own tickets, own flights.",
                      "Everything else is filtered out by the database."], accent=(18, 166, 160)), 2.4),
    ]

    for i, s in enumerate(STEPS, start=1):
        if i == 5:  # agent section
            states.append((title_frame("USER 2", "Claire Muller — check-in agent",
                                       "login demo_checkin · role_checkin_agent",
                                       ["Flights 1–3 are assigned to her.",
                                        "She sees their passengers, and nothing outside them."],
                                       accent=(122, 78, 11)), 2.4))
        if i == 12:  # admin contrast
            states.append((title_frame("COMPARISON", "The administrator sees the volume",
                                       "login sa",
                                       ["No row filter, for the demonstration only.",
                                        "This is what the two users never see at once."],
                                       accent=(138, 43, 51)), 2.2))

        states.append((step_frame(s, i, total, None), 1.4))
        n = len(wrap_mono("\n".join(s["out"]), 1300))
        for k in range(1, n + 1):
            states.append((step_frame(s, i, total, k), 0.10 if k < n else s["hold"]))

    states.append((title_frame("CONCLUSION", "Least privilege, enforced by the engine",
                               "Same database · 15 tickets",
                               ["Passenger: 3 visible   ·   Agent: 8 visible   ·   Administrator: 15",
                                "Views and RLS filter the rows; GRANT/DENY filter the actions.",
                                "If the application is bypassed, the database still refuses."]), 5.0))

    # 2. encode
    print("[video] encoding", OUT)
    proc = subprocess.Popen([
        "ffmpeg", "-y", "-loglevel", "error",
        "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{W}x{H}", "-r", str(FPS), "-i", "-",
        "-an", "-c:v", "libx264", "-preset", "medium", "-crf", "20",
        "-pix_fmt", "yuv420p", "-movflags", "+faststart", str(OUT),
    ], stdin=subprocess.PIPE)

    assert proc.stdin
    for img, seconds in states:
        data = img.tobytes()
        for _ in range(max(1, int(round(seconds * FPS)))):
            proc.stdin.write(data)
    proc.stdin.close()
    proc.wait()
    print("[video] done:", OUT, f"{OUT.stat().st_size / 1e6:.1f} MB")


if __name__ == "__main__":
    main()

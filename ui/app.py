"""AirportDB demo interface.

A small Flask UI on top of the database. Every page runs its SQL with the
selected SQL Server login (demo_passenger, demo_checkin, ...), so the rows are
filtered by the views and the row-level security policy, not by this code.

Run:
    python3 ui/app.py          # http://localhost:8080

The app calls sqlcmd inside the container; it is a local demo, not a
production service.
"""
from __future__ import annotations

import os
import re
import subprocess

from flask import Flask, flash, redirect, render_template, request, url_for

app = Flask(__name__)
app.secret_key = os.environ.get("UI_SECRET", "airport-demo-local")

CONTAINER = os.environ.get("CONTAINER", "airport-sql")
SQLCMD = "/opt/mssql-tools18/bin/sqlcmd"
PASSWORD = os.environ.get("DEMO_PASSWORD", "Airport#2026!Demo")

ROLES = {
    "passenger": {
        "login": "demo_passenger",
        "name": "Anna Weber",
        "role": "Passenger",
        "tag": "role_passenger",
    },
    "agent": {
        "login": "demo_checkin",
        "name": "Claire Muller",
        "role": "Check-in agent",
        "tag": "role_checkin_agent",
    },
    "security": {
        "login": "demo_security",
        "name": "Jan Kowalski",
        "role": "Security officer",
        "tag": "role_security_officer",
    },
    "dba": {
        "login": "demo_dba",
        "name": "Database administrator",
        "role": "DBA",
        "tag": "role_dba",
    },
}


def run_query(login: str, sql: str):
    """Run one query as `login`; return (headers, rows, error)."""
    cmd = [
        "docker", "exec", CONTAINER, SQLCMD,
        "-S", "localhost", "-U", login, "-P", PASSWORD,
        "-C", "-d", "AirportDB", "-I", "-W", "-s", "|", "-Q", sql,
    ]
    try:
        proc = subprocess.run(cmd, capture_output=True, text=True, timeout=25)
    except FileNotFoundError:
        return None, None, "Docker is not available on this machine."
    except subprocess.TimeoutExpired:
        return None, None, "The database did not answer in time."

    out = (proc.stdout or "") + ("\n" + proc.stderr if proc.stderr else "")
    lines = [line.rstrip() for line in out.splitlines()
             if not line.startswith("Emulate Docker CLI")]

    error_lines = [line for line in lines if line.startswith("Msg ")]
    if error_lines:
        index = lines.index(error_lines[0])
        detail = lines[index + 1] if index + 1 < len(lines) else error_lines[0]
        return None, None, detail.strip()

    if not lines:
        return [], [], None

    headers = [h.strip() for h in lines[0].split("|")]
    rows = []
    for line in lines[2:]:
        if not line.strip():
            continue
        rows.append([cell.strip() for cell in line.split("|")])
    return headers, rows, None


def table(login: str, sql: str):
    """Return a dict ready for the template, error included."""
    headers, rows, error = run_query(login, sql)
    return {"headers": headers or [], "rows": rows or [], "error": error}


@app.route("/")
def index():
    return render_template("index.html", roles=ROLES, title="Roles")


@app.route("/passenger")
def passenger():
    login = ROLES["passenger"]["login"]
    data = {
        "profile": table(login, "SET NOCOUNT ON; SELECT FirstName, LastName, DateOfBirth, "
                                "PhoneNumber, Email, ResidentialAddress FROM Personal.vw_MyProfile;"),
        "tickets": table(login, "SET NOCOUNT ON; SELECT TicketNumber, FlightNumber, "
                                "CONVERT(varchar(16), DepartureTime, 120) AS Departure, Status, "
                                "Origin, Destination, Class, SeatNumber, Price "
                                "FROM Commercial.vw_MyTickets ORDER BY DepartureTime;"),
        "flights": table(login, "SET NOCOUNT ON; SELECT FlightNumber, "
                                "CONVERT(varchar(16), DepartureTime, 120) AS Departure, Status, "
                                "GateNumber, Terminal FROM Operational.vw_MyFlights ORDER BY DepartureTime;"),
        "count": table(login, "SET NOCOUNT ON; SELECT COUNT(*) AS VisibleTickets FROM Commercial.Ticket;"),
        "other": table(login, "SET NOCOUNT ON; SELECT COUNT(*) AS OtherPassengerTickets "
                              "FROM Commercial.Ticket WHERE PassengerID = 2;"),
    }
    return render_template("passenger.html", roles=ROLES, role=ROLES["passenger"], data=data,
                           title="Passenger")


@app.route("/agent", methods=["GET", "POST"])
def agent():
    login = ROLES["agent"]["login"]

    if request.method == "POST":
        try:
            ticket = int(request.form.get("ticket_id", ""))
        except ValueError:
            flash("Ticket ID must be a number.", "bad")
            return redirect(url_for("agent"))

        sql = f"SET NOCOUNT ON; EXEC Commercial.usp_CheckIn @TicketID = {ticket}"
        seat = request.form.get("seat", "").strip().upper()
        if seat:
            if not re.fullmatch(r"[0-9]{1,2}[A-F]", seat):
                flash("Seat must look like 12B.", "bad")
                return redirect(url_for("agent"))
            sql += f", @NewSeat = '{seat}'"
        luggage = request.form.get("luggage", "").strip()
        if luggage:
            try:
                weight = float(luggage)
            except ValueError:
                flash("Luggage weight must be a number.", "bad")
                return redirect(url_for("agent"))
            sql += f", @LuggageWeightKg = {weight}"

        _, _, error = run_query(login, sql)
        if error:
            flash("Check-in refused: " + error, "bad")
        else:
            flash(f"Ticket {ticket} checked in.", "ok")
        return redirect(url_for("agent"))

    data = {
        "passengers": table(login, "SET NOCOUNT ON; SELECT FlightNumber, "
                                   "CONVERT(varchar(16), DepartureTime, 120) AS Departure, TicketID, "
                                   "SeatNumber, Class, FirstName, LastName "
                                   "FROM Operational.vw_AgentPassengerList ORDER BY FlightNumber, TicketID;"),
        "ban": table(login, "SET NOCOUNT ON; SELECT FirstName, LastName, IsBanned "
                            "FROM Security.vw_PassengerBanStatus WHERE PassengerID = 6;"),
        "count": table(login, "SET NOCOUNT ON; SELECT COUNT(*) AS VisibleTickets FROM Commercial.Ticket;"),
        "denied": table(login, "SET NOCOUNT ON; SELECT BanID, Reason FROM Security.BanList;"),
    }
    return render_template("agent.html", roles=ROLES, role=ROLES["agent"], data=data,
                           title="Check-in agent")


@app.route("/security")
def security():
    login = ROLES["security"]["login"]
    data = {
        "passports": table(login, "SET NOCOUNT ON; SELECT TOP 8 PassportID, DocumentType, "
                                  "DocumentNumber, IssuingCountry, ExpiryDate "
                                  "FROM Personal.Passport ORDER BY PassportID;"),
        "bans": table(login, "SET NOCOUNT ON; SELECT TOP 8 BanID, PassengerID, AddedByEmployeeID, "
                             "ActiveFrom, ActiveTo, Reason FROM Security.BanList ORDER BY BanID;"),
        "manifest": table(login, "SET NOCOUNT ON; SELECT TOP 10 FlightNumber, "
                                 "CONVERT(varchar(16), DepartureTime, 120) AS Departure, TicketID, "
                                 "FirstName, LastName, IsBanned "
                                 "FROM Operational.vw_FlightManifest ORDER BY DepartureTime;"),
    }
    return render_template("security.html", roles=ROLES, role=ROLES["security"], data=data,
                           title="Security officer")


@app.route("/dba")
def dba():
    login = ROLES["dba"]["login"]
    data = {
        "audit": table(login, "SET NOCOUNT ON; EXEC master.dbo.usp_ReadAuditTrail @Top = 12;"),
        "denied": table(login, "SET NOCOUNT ON; SELECT COUNT(*) AS Persons FROM Personal.Person;"),
        "structure": table(login, "SET NOCOUNT ON; SELECT s.name AS SchemaName, COUNT(*) AS Tables "
                                  "FROM sys.tables t JOIN sys.schemas s ON s.schema_id = t.schema_id "
                                  "GROUP BY s.name ORDER BY s.name;"),
    }
    return render_template("dba.html", roles=ROLES, role=ROLES["dba"], data=data,
                           title="Database administrator")


if __name__ == "__main__":
    app.run(host="127.0.0.1", port=int(os.environ.get("PORT", "8080")), debug=False)

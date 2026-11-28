#!/usr/bin/env python3
"""Generate the UML diagrams used in the Part 1 deck.

Three figures, rendered at the exact size of the slide content area
(12.23 x 5.25 in, 300 dpi) so they can be dropped in without scaling:

  schema_core.png        UML class diagram - Personal / Operational / Commercial
  schema_security.png    UML class diagram - Workforce / Security / accounts
  use_cases.png          UML use case view - one mini diagram per actor

Notation: UML classes, associations with multiplicities and crow's-foot ends
(the notation already introduced on slide 9 of the deck).
"""
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.patches import Rectangle, Ellipse, Circle, FancyBboxPatch
from pathlib import Path

W, H = 12.23, 5.25
TOP = 1.62
DPI = 300

NAVY = "#0B1F33"
TEAL = "#0B7A76"
ACCENT = "#12A6A0"
GRAY = "#5B7083"
MUTED = "#8B9CAA"
LINE = "#7C8FA0"
GRID = "#DDE6EC"

SCHEMA_COLOR = {
    "PERSONAL": "#0B7A76",
    "OPERATIONAL": "#23556F",
    "COMMERCIAL": "#7A4E0B",
    "SECURITY": "#8A2B33",
    "WORKFORCE": "#4B3F72",
}

HDR = 0.26
ROW = 0.145
PAD = 0.09


def canvas(name):
    fig = plt.figure(figsize=(W, H), dpi=DPI)
    fig.patch.set_facecolor("white")
    ax = fig.add_axes([0, 0, 1, 1])
    ax.set_xlim(0, W)
    ax.set_ylim(TOP + H, TOP)
    ax.axis("off")
    return fig, ax


def box(ax, key, x, y, w, title, fields, schema, tag, boxes, h=None):
    n = len(fields)
    h = h if h is not None else HDR + n * ROW + PAD
    boxes[key] = (x, y, w, h)
    color = SCHEMA_COLOR[schema]
    ax.add_patch(Rectangle((x + 0.025, y + 0.035), w, h, facecolor=GRID,
                           edgecolor="none", alpha=0.55, zorder=1))
    ax.add_patch(Rectangle((x, y), w, h, facecolor="white", edgecolor="#B9C9D4",
                           linewidth=0.8, zorder=2))
    ax.add_patch(Rectangle((x, y), w, HDR, facecolor=color, edgecolor="none", zorder=3))
    ax.text(x + 0.09, y + HDR / 2, title, fontsize=8.8, fontweight="bold",
            color="white", va="center", zorder=5)
    ax.text(x + w - 0.07, y + HDR / 2, tag, fontsize=5.0, color="white",
            alpha=0.62, va="center", ha="right", zorder=5)
    for i, f in enumerate(fields):
        kind, name, ftype = (f + (None,))[:3] if len(f) < 3 else f
        yy = y + HDR + 0.05 + i * ROW + ROW / 2 - 0.005
        tx = x + 0.09
        if kind:
            c = "#B8860B" if kind == "PK" else "#1F6FB2"
            ax.text(tx, yy, kind, fontsize=4.9, color=c, fontweight="bold",
                    va="center", zorder=5)
            tx += 0.185 if len(kind) == 2 else 0.30
        txt = name + (f" : {ftype}" if ftype else "")
        masked = bool(ftype and "masked" in ftype)
        if masked:
            txt = txt.replace(" masked", "")
        ax.text(tx, yy, txt, fontsize=6.9, color=NAVY, va="center", zorder=5)
        if masked:
            ax.add_patch(FancyBboxPatch((x + w - 0.34, yy - 0.048), 0.27, 0.096,
                                        boxstyle="round,pad=0.004,rounding_size=0.02",
                                        facecolor=TEAL, edgecolor="none", zorder=5))
            ax.text(x + w - 0.205, yy, "MASK", fontsize=3.6, color="white",
                    ha="center", va="center", fontweight="bold", zorder=6)
    return h


def _center(rect):
    x, y, w, h = rect
    return x + w / 2, y + h / 2


def _border(rect, toward):
    cx, cy = _center(rect)
    x, y, w, h = rect
    dx, dy = toward[0] - cx, toward[1] - cy
    if dx == 0 and dy == 0:
        return cx, cy
    sx = (w / 2) / abs(dx) if dx else float("inf")
    sy = (h / 2) / abs(dy) if dy else float("inf")
    s = min(sx, sy)
    return cx + dx * s, cy + dy * s


def _end_marker(ax, point, direction, kind):
    """direction: unit vector pointing INTO the box."""
    import math
    dx, dy = direction
    px, py = -dy, dx
    ax.plot([point[0], point[0] + dx * 0.10], [point[1], point[1] + dy * 0.10],
            color=LINE, lw=0.8, zorder=1.6)
    if kind == "many":
        for s in (-1, 0, 1):
            ax.plot([point[0], point[0] + dx * 0.10 + px * 0.055 * s],
                    [point[1], point[1] + dy * 0.10 + py * 0.055 * s],
                    color=LINE, lw=0.8, zorder=1.6)
    elif kind == "one":
        cxp, cyp = point[0] + dx * 0.02, point[1] + dy * 0.02
        ax.plot([cxp - px * 0.075, cxp + px * 0.075],
                [cyp - py * 0.075, cyp + py * 0.075],
                color=LINE, lw=0.9, zorder=1.6)
    elif kind == "zero":
        cxp, cyp = point[0] + dx * 0.075, point[1] + dy * 0.075
        ax.add_patch(Circle((cxp, cyp), 0.045, facecolor="white",
                            edgecolor=LINE, lw=0.8, zorder=1.7))


def _unit(a, b):
    import math
    d = math.hypot(b[0] - a[0], b[1] - a[1]) or 1
    return ((b[0] - a[0]) / d, (b[1] - a[1]) / d)


def edge(ax, boxes, a, b, m_a="1", m_b="0..*", via=None, label=None,
         label_at=0.5, label_dy=-0.07, end_point=None):
    ra, rb = boxes[a], boxes[b]
    via = via or []
    first_target = via[0] if via else _center(rb)
    last_target = via[-1] if via else _center(ra)
    p0 = _border(ra, first_target)
    pn = end_point if end_point else _border(rb, last_target)
    pts = [p0] + list(via) + [pn]
    ax.plot([p[0] for p in pts], [p[1] for p in pts], color=LINE, lw=0.85,
            solid_capstyle="round", zorder=1.4)
    kind_a = "many" if ".." in m_a or "*" in m_a else "one"
    kind_b = "many" if ".." in m_b or "*" in m_b else "one"
    _end_marker(ax, p0, _unit(p0, pts[1]), kind_a)
    _end_marker(ax, pn, _unit(pn, pts[-2]), kind_b)
    if m_a:
        _mult(ax, p0, _unit(p0, pts[1]), m_a)
    if m_b:
        _mult(ax, pn, _unit(pn, pts[-2]), m_b)
    if label:
        i = max(1, int(round(label_at * (len(pts) - 1))))
        p, q = pts[i - 1], pts[i]
        mx, my = (p[0] + q[0]) / 2, (p[1] + q[1]) / 2
        ax.text(mx, my + label_dy, label, fontsize=6.2, color=GRAY,
                style="italic", ha="center", va="center", zorder=6)


def _mult(ax, point, direction, text):
    dx, dy = direction
    px, py = -dy, dx
    lx, ly = point[0] + dx * 0.12 + px * 0.10, point[1] + dy * 0.12 + py * 0.10
    ha = "left" if px > 0.25 else ("right" if px < -0.25 else "center")
    va = "bottom" if py > 0.25 else ("top" if py < -0.25 else "center")
    ax.text(lx, ly, text, fontsize=6.0, color=GRAY, ha=ha, va=va, zorder=6)


def legend(ax, x, y, w):
    h = 1.32
    ax.add_patch(FancyBboxPatch((x, y), w, h, boxstyle="round,pad=0.012,rounding_size=0.05",
                                facecolor="#F7FBFA", edgecolor=GRID, lw=0.8, zorder=2))
    ax.text(x + 0.13, y + 0.16, "UML NOTATION", fontsize=6.2, color=TEAL,
            fontweight="bold", va="center", zorder=3)
    rows = [("PK", "primary key", "#B8860B"),
            ("FK", "foreign key", "#1F6FB2"),
            ("DOT", "column masked (DDM)", TEAL),
            ("1 / 0..*", "multiplicity", GRAY)]
    for i, (sym, txt, col) in enumerate(rows):
        yy = y + 0.36 + i * 0.235
        if sym == "DOT":
            ax.add_patch(Circle((x + 0.20, yy), 0.038, facecolor=TEAL,
                                edgecolor="none", zorder=3))
        else:
            ax.text(x + 0.14, yy, sym, fontsize=5.4, color=col, fontweight="bold",
                    va="center", zorder=3)
        ax.text(x + 0.60, yy, txt, fontsize=5.9, color=NAVY, va="center", zorder=3)
    ax.text(x + 0.14, y + h - 0.13, "Crow's foot: | = one,   < = many", fontsize=5.4,
            color=MUTED, va="center", zorder=3)


# --------------------------------------------------------------------------
# Figure 1 - Personal, Operational, Commercial
# --------------------------------------------------------------------------
def schema_core(path):
    fig, ax = canvas("core")
    b = {}
    box(ax, "Person", 0.20, 1.72, 2.02, "Person", [
        ("PK", "PersonID", "INT"),
        (None, "FirstName", "NVARCHAR(50)"),
        (None, "LastName", "NVARCHAR(50)"),
        (None, "DateOfBirth", "DATE"),
        (None, "PhoneNumber", "VARCHAR(30)"),
        (None, "Email", "NVARCHAR(254)"),
    ], "PERSONAL", "PERSONAL", b)

    box(ax, "Passport", 0.20, 3.55, 2.02, "Passport", [
        ("PK", "PassportID", "INT"),
        ("FK", "PersonID", "INT"),
        (None, "DocumentNumber", "VARCHAR(40) masked"),
        (None, "IssuingCountry", "CHAR(2)"),
        (None, "ExpiryDate", "DATE"),
    ], "PERSONAL", "PERSONAL", b)

    box(ax, "Passenger", 2.65, 1.72, 2.02, "Passenger", [
        ("PK", "PassengerID", "INT"),
        ("FK", "PersonID", "INT UQ"),
        (None, "FrequentFlyerNumber", "VARCHAR(20)"),
        (None, "MilesBalance", "INT"),
    ], "COMMERCIAL", "COMMERCIAL", b)

    box(ax, "Ticket", 2.65, 3.30, 2.02, "Ticket", [
        ("PK", "TicketID", "INT"),
        (None, "TicketNumber", "VARCHAR(20) UQ"),
        ("FK", "PassengerID", "INT"),
        ("FK", "FlightID", "INT"),
        (None, "Price", "DECIMAL(10,2)"),
        (None, "Class", "VARCHAR(10)"),
        (None, "SeatNumber", "VARCHAR(5)"),
    ], "COMMERCIAL", "COMMERCIAL", b)

    box(ax, "Luggage", 2.65, 5.55, 2.02, "Luggage", [
        ("PK", "LuggageID", "INT"),
        ("FK", "TicketID", "INT"),
        (None, "WeightKg", "DECIMAL(5,2)"),
    ], "COMMERCIAL", "COMMERCIAL", b)

    box(ax, "Flight", 5.10, 3.05, 2.02, "Flight", [
        ("PK", "FlightID", "INT"),
        (None, "FlightNumber", "VARCHAR(10)"),
        (None, "DepartureTime", "DATETIME2"),
        (None, "Status", "VARCHAR(20)"),
        ("FK", "PlaneID", "INT"),
        ("FK", "RouteID", "INT"),
        ("FK", "GateID", "INT NULL"),
    ], "OPERATIONAL", "OPERATIONAL", b)

    box(ax, "CrewMember", 5.10, 5.55, 2.02, "CrewMember", [
        ("PK", "CrewMemberID", "INT"),
        ("FK", "FlightID", "INT"),
        ("FK", "AirEmployeeID", "INT"),
        (None, "CrewRole", "VARCHAR(30)"),
    ], "OPERATIONAL", "OPERATIONAL", b)

    box(ax, "Route", 7.55, 1.72, 2.02, "Route", [
        ("PK", "RouteID", "INT"),
        ("FK", "OriginAirportID", "INT"),
        ("FK", "DestinationAirportID", "INT"),
        (None, "ExpectedDurationMinutes", "SMALLINT"),
    ], "OPERATIONAL", "OPERATIONAL", b)

    box(ax, "Plane", 7.55, 3.55, 2.02, "Plane", [
        ("PK", "PlaneID", "INT"),
        (None, "Model", "NVARCHAR(50)"),
        (None, "SeatCount", "SMALLINT"),
    ], "OPERATIONAL", "OPERATIONAL", b)

    box(ax, "Gate", 7.55, 5.55, 2.02, "Gate", [
        ("PK", "GateID", "INT"),
        ("FK", "TerminalID", "INT"),
        (None, "GateNumber", "VARCHAR(10)"),
    ], "OPERATIONAL", "OPERATIONAL", b)

    box(ax, "Airport", 10.00, 1.72, 2.02, "Airport", [
        ("PK", "AirportID", "INT"),
        (None, "IATACode", "CHAR(3) UQ"),
        (None, "Name", "NVARCHAR(100)"),
        (None, "City", "NVARCHAR(60)"),
    ], "OPERATIONAL", "OPERATIONAL", b)

    box(ax, "Terminal", 10.00, 5.55, 2.02, "Terminal", [
        ("PK", "TerminalID", "INT"),
        ("FK", "AirportID", "INT"),
        (None, "Name", "NVARCHAR(50)"),
    ], "OPERATIONAL", "OPERATIONAL", b)

    edge(ax, b, "Person", "Passport", "1", "0..*", label="holds", label_dy=0.02)
    edge(ax, b, "Person", "Passenger", "1", "0..1", label="is a", label_dy=0.15)
    edge(ax, b, "Passenger", "Ticket", "1", "0..*", label="buys")
    edge(ax, b, "Ticket", "Luggage", "1", "0..*", label="includes")
    edge(ax, b, "Ticket", "Flight", "0..*", "1")
    edge(ax, b, "Flight", "CrewMember", "1", "0..*", label="staffed by")
    edge(ax, b, "Flight", "Plane", "0..*", "1")
    edge(ax, b, "Flight", "Route", "0..*", "1")
    edge(ax, b, "Flight", "Gate", "0..*", "0..1")
    edge(ax, b, "Route", "Airport", "0..*", "1")
    edge(ax, b, "Airport", "Terminal", "1", "1..*", label="contains", label_dy=0.02)
    edge(ax, b, "Terminal", "Gate", "1", "0..*")

    legend(ax, 0.20, 5.10, 2.02)
    fig.savefig(path, dpi=DPI, facecolor="white")
    plt.close(fig)


# --------------------------------------------------------------------------
# Figure 2 - Workforce, Security, technical access tables
# --------------------------------------------------------------------------
def schema_security(path):
    fig, ax = canvas("security")
    b = {}
    color = SCHEMA_COLOR

    box(ax, "Person", 0.20, 1.80, 1.55, "Person", [
        ("PK", "PersonID", "INT"),
    ], "PERSONAL", "FROM 1/2", b, h=0.62)

    box(ax, "Employee", 2.15, 1.72, 2.02, "Employee", [
        ("PK", "EmployeeID", "INT"),
        ("FK", "PersonID", "INT UQ"),
        (None, "HireDate", "DATE"),
        (None, "Position", "NVARCHAR(50)"),
        (None, "Salary", "DECIMAL(12,2)"),
        (None, "WorkSchedule", "NVARCHAR(100)"),
    ], "WORKFORCE", "WORKFORCE", b)

    box(ax, "GroundEmployee", 0.20, 3.30, 1.85, "GroundEmployee", [
        ("PK FK", "EmployeeID", "INT"),
        ("FK", "DepartmentID", "INT"),
    ], "WORKFORCE", "WORKFORCE", b)

    box(ax, "AirEmployee", 2.32, 3.30, 1.83, "AirEmployee", [
        ("PK FK", "EmployeeID", "INT"),
        (None, "FlightHours", "INT"),
    ], "WORKFORCE", "WORKFORCE", b)

    box(ax, "Department", 0.20, 5.10, 2.02, "Department", [
        ("PK", "DepartmentID", "INT"),
        ("FK", "TerminalID", "INT"),
        (None, "DepartmentType", "VARCHAR(40)"),
        (None, "Name", "NVARCHAR(80)"),
    ], "WORKFORCE", "WORKFORCE", b)

    box(ax, "EmployeeLicense", 2.35, 4.95, 2.02, "EmployeeLicense", [
        ("PK", "EmployeeLicenseID", "INT"),
        ("FK", "EmployeeID", "INT"),
        ("FK", "LicenseID", "INT"),
        (None, "IssueDate", "DATE"),
        (None, "ExpiryDate", "DATE"),
    ], "WORKFORCE", "WORKFORCE", b)

    box(ax, "License", 4.72, 5.10, 1.70, "License", [
        ("PK", "LicenseID", "INT"),
        (None, "Name", "NVARCHAR(80)"),
        (None, "Category", "VARCHAR(40)"),
    ], "WORKFORCE", "WORKFORCE", b)

    box(ax, "BanList", 6.80, 1.72, 2.40, "BanList", [
        ("PK", "BanID", "INT"),
        ("FK", "PassengerID", "INT"),
        ("FK", "AddedByEmployeeID", "INT"),
        (None, "ActiveFrom", "DATE"),
        (None, "ActiveTo", "DATE"),
        (None, "Reason", "NVARCHAR(500)"),
    ], "SECURITY", "SECURITY", b)

    box(ax, "AuditLog", 9.70, 1.72, 2.48, "AuditLog", [
        ("PK", "AuditLogID", "BIGINT"),
        (None, "OccurredAt", "DATETIME2"),
        (None, "LoginName", "SYSNAME"),
        (None, "Action", "VARCHAR(10)"),
        (None, "ObjectName", "NVARCHAR(128)"),
    ], "SECURITY", "SECURITY", b)

    box(ax, "UserAccount", 6.80, 4.15, 2.40, "UserAccount", [
        ("PK", "LoginName", "SYSNAME"),
        ("FK", "PassengerID", "INT NULL"),
        ("FK", "EmployeeID", "INT NULL"),
        (None, "ActorType", "VARCHAR(30)"),
    ], "SECURITY", "SECURITY", b)

    box(ax, "Passenger", 9.70, 4.15, 1.90, "Passenger", [
        ("PK", "PassengerID", "INT"),
    ], "COMMERCIAL", "FROM 1/2", b, h=0.62)

    box(ax, "AgentFlight", 6.80, 5.95, 2.40, "AgentFlightAssignment", [
        ("PK FK", "LoginName", "SYSNAME"),
        ("PK FK", "FlightID", "INT"),
    ], "SECURITY", "SECURITY", b)

    box(ax, "Flight", 9.70, 5.95, 1.90, "Flight", [
        ("PK", "FlightID", "INT"),
    ], "OPERATIONAL", "FROM 1/2", b, h=0.62)

    edge(ax, b, "Person", "Employee", "1", "0..1", label="is a", label_dy=0.20)
    edge(ax, b, "Employee", "GroundEmployee", "1", "0..1", label="", label_dy=-0.06)
    edge(ax, b, "Employee", "AirEmployee", "1", "0..1", label="", label_dy=-0.06)
    edge(ax, b, "Department", "GroundEmployee", "1", "0..*", label="", label_dy=0.06)
    edge(ax, b, "Employee", "EmployeeLicense", "1", "0..*",
         via=[(4.41, 2.55), (4.41, 4.80), (3.90, 4.80)], label="", label_dy=0.0,
         end_point=(3.90, 4.95))
    edge(ax, b, "EmployeeLicense", "License", "", "1", label="", label_dy=-0.10)
    edge(ax, b, "Employee", "BanList", "1", "0..*", label="adds", label_dy=-0.11)
    edge(ax, b, "BanList", "Passenger", "0..*", "1", label="concerns", label_dy=0.10)
    edge(ax, b, "UserAccount", "Passenger", "0..1", "0..1", label="", label_dy=0.10)
    edge(ax, b, "UserAccount", "Employee", "0..1", "0..1", label="", label_dy=0.0, end_point=(3.50, 2.94))
    edge(ax, b, "AgentFlight", "Flight", "0..*", "1", label="", label_dy=-0.10)

    ax.text(9.70, 3.02, "Written by the server audit,\nnever by an application user.",
            fontsize=5.7, color=MUTED, va="top", ha="left", zorder=6, linespacing=1.35)
    ax.text(6.80, 5.55, "Maps a login to the passenger or employee it represents\n(and, for agents, to the flights they may handle).",
            fontsize=5.9, color=MUTED, va="top", ha="left", zorder=6, linespacing=1.35)

    fig.savefig(path, dpi=DPI, facecolor="white")
    plt.close(fig)


# --------------------------------------------------------------------------
# Figure 3 - use case view, one mini diagram per actor
# --------------------------------------------------------------------------
ACTORS = [
    ("Passenger", "role_passenger", "COMMERCIAL", True, [
        "View my profile",
        "Update my contact details",
        "View my tickets and my flights",
        "See the gate of my next flight",
    ], "Read another passenger's ticket"),
    ("Check-in agent", "role_checkin_agent", "COMMERCIAL", False, [
        "List passengers on my flights",
        "Check in a passenger",
        "Assign a seat and add luggage",
        "Read ban status (yes / no only)",
    ], "Read a ban reason"),
    ("Flight coordinator", "role_flight_coordinator", "OPERATIONAL", False, [
        "Plan and update a flight",
        "Assign a gate",
        "Assign crew to a flight",
        "Read the load factor (aggregate)",
    ], "Read individual tickets"),
    ("Security officer", "role_security_officer", "SECURITY", False, [
        "Read passports (unmasked)",
        "Read the flight manifest",
        "Add a ban entry",
        "Update an existing ban",
    ], "Delete a ban entry"),
    ("HR manager", "role_hr_manager", "WORKFORCE", False, [
        "Manage employees (CRUD)",
        "Manage departments and licences",
        "Raise a salary",
        "Read and update staff contact",
    ], "Read passports"),
    ("DBA", "role_dba", "SECURITY", False, [
        "Create and alter schema objects",
        "Back up the database",
        "Read the audit trail",
        "View object definitions",
    ], "Read business data"),
]


def stick(ax, cx, cy, color):
    ax.add_patch(Circle((cx, cy - 0.20), 0.065, facecolor="white", edgecolor=color,
                        lw=1.1, zorder=5))
    ax.plot([cx, cx], [cy - 0.135, cy + 0.10], color=color, lw=1.1, zorder=5)
    ax.plot([cx - 0.13, cx + 0.13], [cy - 0.03, cy - 0.03], color=color, lw=1.1, zorder=5)
    ax.plot([cx, cx - 0.11], [cy + 0.10, cy + 0.28], color=color, lw=1.1, zorder=5)
    ax.plot([cx, cx + 0.11], [cy + 0.10, cy + 0.28], color=color, lw=1.1, zorder=5)


def use_cases(path):
    fig, ax = canvas("usecases")
    pw, ph = 3.75, 2.45
    xs = [0.20, 4.24, 8.28]
    ys = [1.66, 4.24]

    for idx, (name, role, schema, is_passenger, allowed, denied) in enumerate(ACTORS):
        x = xs[idx % 3]
        y = ys[idx // 3]
        col = SCHEMA_COLOR[schema]
        ax.add_patch(FancyBboxPatch((x, y), pw, ph,
                                    boxstyle="round,pad=0.015,rounding_size=0.07",
                                    facecolor="#FBFDFD", edgecolor=GRID, lw=0.9, zorder=2))
        ax.add_patch(Rectangle((x, y), 0.055, ph, facecolor=col, edgecolor="none", zorder=3))
        ax.text(x + 0.15, y + 0.16, name, fontsize=10.2, fontweight="bold",
                color=NAVY, va="center", zorder=5)
        ax.text(x + 0.15, y + 0.345, role, fontsize=6.4, color=GRAY,
                family="monospace", va="center", zorder=5)

        cy = y + 1.42
        stick(ax, x + 0.42, cy, col)
        actor_anchor = (x + 0.56, cy - 0.02)

        rows = [("ok", t) for t in allowed] + [("no", denied)]
        pitch = 0.375
        top = y + 0.57
        for i, (kind, text) in enumerate(rows):
            ecy = top + 0.18 + i * pitch
            ew, eh = 2.60, 0.355
            ex = x + 1.00
            if kind == "ok":
                ax.plot([actor_anchor[0], ex], [actor_anchor[1], ecy],
                        color=MUTED, lw=0.7, zorder=3.5)
                ax.add_patch(Ellipse((ex + ew / 2, ecy), ew, eh, facecolor="white",
                                     edgecolor=col, lw=0.9, zorder=4))
                ax.text(ex + ew / 2, ecy, text, fontsize=6.5, color=NAVY,
                        ha="center", va="center", zorder=5)
            else:
                ax.plot([actor_anchor[0], ex], [actor_anchor[1], ecy],
                        color="#C0392B", lw=0.7, ls=(0, (3, 2)), zorder=3.5)
                ax.add_patch(Ellipse((ex + ew / 2, ecy), ew, eh, facecolor="#FDF3F2",
                                     edgecolor="#C0392B", lw=0.9, ls=(0, (3, 2)),
                                     zorder=4))
                ax.text(ex + ew / 2, ecy, "\u2715  " + text, fontsize=6.5,
                        color="#A62B1F", ha="center", va="center", zorder=5)

    ax.plot([0.55, 1.05], [6.78, 6.78], color=MUTED, lw=0.9)
    ax.text(1.15, 6.78, "allowed use case, enforced by GRANT + view / RLS",
            fontsize=6.6, color=GRAY, va="center")
    ax.plot([5.05, 5.55], [6.78, 6.78], color="#C0392B", lw=0.9, ls=(0, (3, 2)))
    ax.text(5.65, 6.78, "blocked by DENY (tested in 06_tests.sql)",
            fontsize=6.6, color=GRAY, va="center")

    fig.savefig(path, dpi=DPI, facecolor="white")
    plt.close(fig)


if __name__ == "__main__":
    out = Path(__file__).resolve().parent
    schema_core(out / "schema_core.png")
    schema_security(out / "schema_security.png")
    use_cases(out / "use_cases.png")
    print("written to", out)

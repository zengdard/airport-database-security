#!/usr/bin/env python3
"""Insert the UML diagram slides into the Part 1 deck."""
import copy
import re
from pathlib import Path
from pptx import Presentation
from pptx.util import Inches

ROOT = Path(__file__).resolve().parents[2]
PPTX = ROOT / "slides" / "Airport_Database_Part1_EN.pptx"
DIAG = ROOT / "docs" / "diagrams"

HEADER_SHAPES = ("Rectangle 1", "Rectangle 2", "TextBox 3", "TextBox 4",
                 "Rectangle 5", "TextBox 6", "TextBox 7")

NOTES = {
    "core": """[SPEAKER 2 · 6:55]
This is the complete schema on one page — a reference slide you can zoom into, and the picture the rest of the design is built on.

Everything from the previous slides is here. Personal holds Person and Passport. Operational holds Airport, Terminal, Gate, Route, Plane, Flight and CrewMember. Commercial holds Passenger, Ticket and Luggage.

Read the keys first: gold PK, blue FK. Every primary key is a surrogate, and every relationship is non-identifying.

Then the multiplicities: one person holds zero or more passports; one passenger buys zero or more tickets; one ticket belongs to exactly one flight and carries zero or more bags; one flight uses exactly one plane and exactly one route, and has an optional gate.

Two columns are masked with dynamic data masking: the phone and e-mail of a person, and the passport number. The security officer is the only role with UNMASK.

We will not read every box — twenty seconds on this slide.""",
    "security": """[SPEAKER 2 · 7:15]
The second half of the model is the workforce and the security side.

Employee is the hub: one person has at most one employee record. GroundEmployee and AirEmployee are the two disjoint subtypes, and AirEmployee is what CrewMember points to, which is how a pilot ends up on a flight without duplicating the person.

Department belongs to a terminal, and every licence is attached to an employee through EmployeeLicense, so expiry dates are per person and per licence.

BanList is deliberately small but sensitive: the passenger, the period, the reason, and the employee who added it. AddedByEmployeeID is mandatory, so every ban is attributable.

AuditLog is written by the server audit, never by an application user.

The last two tables are technical, not conceptual. UserAccount maps a login to the passenger or the employee it represents, and AgentFlightAssignment maps a check-in agent to the flights they may handle. Those two tables are exactly what the row-level security predicate reads at query time.""",
    "usecases": """[SPEAKER 3 · 11:10]
This is the permission matrix translated into UML use cases — one panel per actor, so you can see the job of each role at a glance.

A solid ellipse is an action the role can perform, and it is enforced by a GRANT plus a filtered view or a row-level security predicate. The dashed red ellipse is the action we explicitly deny, and every one of them is covered by a test in 06_tests.sql.

The passenger reads only their own profile, tickets and flights. The check-in agent works only on assigned flights and sees a ban as yes or no, never the reason. The coordinator plans flights and reads load factors, but cannot read individual tickets. The security officer reads passports unmasked and maintains the ban list, but cannot delete an entry. HR manages the workforce and salaries, but is denied passports. The DBA manages structure and backups, but is denied business data.

That last column is the separation-of-duties point: the person who can restore the database still cannot read what is inside it.""",
}

TITLES = {
    "core": ("02 · DATABASE SCHEMA (1/2)", "The schema in one UML class diagram",
             DIAG / "schema_core.png"),
    "security": ("02 · DATABASE SCHEMA (2/2)", "Workforce, security and access tables",
                 DIAG / "schema_security.png"),
    "usecases": ("03 · USE CASES PER ACTOR", "What each actor can and cannot do",
                 DIAG / "use_cases.png"),
}


def copy_header(src, dst):
    for shape in src.shapes:
        if shape.name in HEADER_SHAPES:
            dst.shapes._spTree.append(copy.deepcopy(shape._element))


def set_text(shape, text):
    tf = shape.text_frame
    p = tf.paragraphs[0]
    p.runs[0].text = text
    for run in p.runs[1:]:
        run._r.getparent().remove(run._r)
    for extra in tf.paragraphs[1:]:
        extra._p.getparent().remove(extra._p)


def main():
    prs = Presentation(PPTX)
    if len(prs.slides) != 17:
        raise SystemExit(f"{PPTX.name} already has {len(prs.slides)} slides - "
                         "restore the 17-slide version from git before rebuilding.")
    src = prs.slides[7]              # a section-02 slide, for header/footer styling
    blank = prs.slide_layouts[6]
    made = {}

    for key in ("core", "security", "usecases"):
        slide = prs.slides.add_slide(blank)
        copy_header(src, slide)
        kicker, title, image = TITLES[key]
        set_text(slide.shapes[2], kicker)
        set_text(slide.shapes[3], title)
        set_text(slide.shapes[5], "Security of Databases · University of Luxembourg")
        set_text(slide.shapes[6], "00 / 20")
        slide.shapes.add_picture(str(image), Inches(0.55), Inches(1.62),
                                 width=Inches(12.23), height=Inches(5.25))
        slide.notes_slide.notes_text_frame.text = NOTES[key]
        made[key] = slide

    # move the three new slides into place
    lst = prs.slides._sldIdLst
    ids = list(lst)
    core, sec, uc = ids[-3], ids[-2], ids[-1]
    for el in (core, sec, uc):
        lst.remove(el)
    lst.insert(8, core)      # after "From a passenger to a ban"
    lst.insert(9, sec)
    lst.insert(14, uc)       # after "Rights depend on the row"

    # renumber footers and update the agenda descriptions
    total = len(prs.slides)
    for i, slide in enumerate(prs.slides, 1):
        for shape in slide.shapes:
            if shape.has_text_frame:
                t = shape.text_frame.text.strip()
                if re.fullmatch(r"\d{2} / \d{2}", t):
                    set_text(shape, f"{i:02d} / {total}")

    agenda = prs.slides[1]
    for shape in agenda.shapes:
        if shape.has_text_frame:
            if shape.text_frame.text.startswith("19 entities, inheritance"):
                set_text(shape, "19 entities, the full UML class diagram, and how "
                                "flights, tickets and luggage connect.")
            elif shape.text_frame.text.startswith("Six actors, the permission matrix"):
                set_text(shape, "Six actors, the permission matrix, and one UML "
                                "use-case view per actor.")

    prs.save(PPTX)
    print("saved", PPTX, "slides:", len(prs.slides))


if __name__ == "__main__":
    main()

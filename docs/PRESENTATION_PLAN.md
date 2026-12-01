# Presentation plan — 15 minutes

Defence plan for the AirportDB project. It assumes the 20-slide deck, the 1 min 26 demo
video, and the optional web interface. Adjust the names to the four presenters.

---

## 1. Timeline

| Time | Part | Content | Slides |
|---|---|---|---|
| 0:00 – 3:40 | 1 | Context, scope, GDPR / NIS2, compliance table, DBMS choice | 1–6 |
| 3:40 – 8:20 | 2 | 19 entities, inheritance, Flight hub, commercial chain, notation | 7–12 |
| 8:20 – 11:40 | 3 | Actors, matrix, row rules, use cases, interface, **demo video** | 13–17 |
| 11:40 – 14:30 | 4 | Controls, hardening, encryption, backups, next steps, risks, sources | 18–25 |
| 14:30 – 15:00 | all | Conclusion and questions | 25 |

The video (1:26) runs inside Part 3, after the matrix and the row rules. Start it at
about 9:20 and narrate one sentence per sequence while it plays; do not talk over the
whole video.

---

## 2. Guideline coverage

| Guideline point | Where it is covered |
|---|---|
| Chosen DBMS | Slides 18–21: relational choice, SQL Server 2019, feature mapping, alternatives |
| Database design and risks | Slides 6–14 (model, ER diagram, matrix) and slide 23 (remaining risks) |
| Access control | Slides 13–17: roles, matrix, row rules, use cases, interaction |
| Encryption | Slide 5 (compliance), slide 19 (TDE, masking), slide 20 (hardening) |
| Testing, backup and recovery | Slide 19 (full/diff/log), slide 20 (36 tests), slide 23 (restore risk); drill in `05_tde_audit_backup.sql` |
| Video with two users | `demo/AirportDB_demo.mp4`, or the live DBeaver demo |
| Real-world interaction, remaining risks | Slide 17 (interface path) and slide 23 (risks and mitigations) |

---

## 3. Slide-by-slide prompts

| Slide | Say in one sentence |
|---|---|
| 1 | Airport operator, 19 entities, security designed in from the start. |
| 2 | Four parts, four speakers, fifteen minutes. |
| 3 | Everyone knows an airport; it concentrates identity, travel, HR and security data. |
| 4 | In scope: people, flights, sales, bans, staff. Out: payments, ATC. GDPR and NIS2 apply. |
| 5 | The compliance table: what the law asks, the control that answers it, and the status. |
| 6 | Five groups, and each group becomes an access-control boundary. |
| 7 | Person is the supertype; overlapping passenger/employee, disjoint ground/air. |
| 8 | Flight is the hub: plane, route, gate, crew, tickets. |
| 9 | Ticket resolves passengers ↔ flights; luggage hangs off it; a ban is a period. |
| 10 | The report's ER diagram: 19 entities, crow's foot, PK/FK, o/d. |
| 11 | The technical tables: UserAccount and AgentFlightAssignment drive the row rules. |
| 12 | Crow's foot reads in both directions; attributes sit in the box. |
| 13 | Six roles, not six people; a person can hold two accounts. |
| 14 | The matrix: colour = level, footnote = own/assigned rows. |
| 15 | GRANT/DENY cannot express "own"; that is why RLS and views exist. |
| 16 | One panel per actor: allowed in solid, denied in dashed red. |
| 17 | How a user reaches the database: browser, login, rules, filtered result. |
| 18 | SQL Server 2019 Developer: free, all the controls in one engine. |
| 19 | Each requirement maps to a built-in feature. |
| 20 | The hardening table: weakness, control, proof — 36 tests. |
| 21 | PostgreSQL is close but lacks free TDE; MySQL lacks RLS; MongoDB is paid for audit. |
| 22 | Part 2: schema, roles, row rules, encryption, audit/backup, tests. |
| 23 | The remaining risks and their mitigation; none requires a schema change. |
| 24 | The references: legal texts, Microsoft docs, project material. |
| 25 | Security is a design goal, not a layer; thank you. |

---

## 4. GDPR / NIS2 segment (60–90 s, at slide 5)

Slide 4 sets the legal frame; slide 5 is the compliance table. Keep it to five sentences.

1. **Roles.** The airport operator is the controller; passengers and staff are the data
   subjects. There is no processor today because the database is self-hosted.
2. **Sensitive data.** Passports and contact data, salaries, the ban list (which may reveal
   offence-related data, Art. 10), and special assistance (health, Art. 9).
3. **What the database already does.** Least privilege (6 roles), row-level security,
   masking, TDE, audit, separation of duties, 36 automated tests — the technical side of
   Art. 32 and NIS2 Art. 21(2).
4. **What is still missing.** Password policy and MFA (NIS2 21(2)(j)), a tested restore,
   a breach procedure (GDPR Art. 33 / NIS2 Art. 23), a record of processing and a DPIA.
5. **Conclusion.** The engine is in place; the gaps are organisational, not in the schema.

If a dedicated slide is needed, add one backup slide after slide 20 with three columns:
*GDPR article — control — status*. Do not add it to the 15 minutes.

---

## 5. Demo

1. Before the talk: `docker start airport-sql`, then `./demo/reset_demo.sh`.
2. **Live in DBeaver** (recommended for the presentation): two connections,
   `PASSENGER` and `AGENT`, then open `demo/01_passenger.sql` and `demo/02_checkin_agent.sql`.
   The result grids and the two database errors are the proof. Full steps:
   `demo/DEMO_DBEAVER.md`. Count about 2 minutes.
3. If DBeaver or the driver fails, play `demo/AirportDB_demo.mp4` (1:26) full screen.
4. Last resort: the terminal (`./demo/run_demo.sh`) or the Flask UI
   (`python3 ui/app.py`, page 8080).

---

## 6. Questions to prepare

| Question | Answer |
|---|---|
| Why does the passenger see 3 tickets and the agent 8? | RLS filter predicate on `Commercial.Ticket`: the caller's `PassengerID` or an assigned `FlightID`. The table holds 15. |
| How does the agent see only assigned flights? | `Security.AgentFlightAssignment` is read by the predicate and by `vw_AgentPassengerList`. |
| Why can the DBA not read passenger data? | `DENY SELECT` on the business tables; the DBA has DDL, backup and a signed audit reader. |
| How does the DBA read the audit if it needs `CONTROL SERVER`? | `master.dbo.usp_ReadAuditTrail` is signed by a certificate; the DBA only gets `EXECUTE`. |
| TDE or Always Encrypted? | TDE encrypts files and backups at rest; Always Encrypted is client-side and is described but not scripted (needs the SSMS workflow). |
| What is your backup strategy? | Full weekly, differential daily, log every 15 min; restore drill documented, run by the sysadmin. |
| Why not PostgreSQL? | No free transparent encryption, audit needs pgAudit, pgcrypto decrypts inside the server. |
| What is a ban? | A period with a reason and the employee who added it; never a simple flag. |
| GDPR basis for the ban list? | Legal obligation or legitimate interests, with Art. 10 safeguards if it reveals offences. |
| What are the remaining risks? | Weak logins/MFA, a restore not yet tested, and no breach procedure; these are organisational. |
| What do the triggers do? | They enforce that ground and air staff are disjoint; the check-in procedure is also transactional. |

---

## 7. Checklist before the defence

- [ ] Deck and PDF open on the presentation laptop (16:9).
- [ ] DBeaver installed, both connections tested, SQL files open in tabs.
- [ ] Video copied locally, tested with the room's player and sound off (fallback).
- [ ] Database running and reset; `./demo/run_demo.sh` works.
- [ ] UI optional: `python3 ui/app.py`, page 8080 reachable.
- [ ] Terminal font large enough; `sqlcmd` login tested.
- [ ] Names on the title slide are correct.
- [ ] One person keeps time; hand-overs are scripted.
- [ ] Backup: PDF + video on a USB key.

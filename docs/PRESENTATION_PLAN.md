# Presentation plan — 15 minutes

Defence plan for the AirportDB project. It assumes the 20-slide deck, the 1 min 26 demo
video, and the optional web interface. Adjust the names to the four presenters.

---

## 1. Timeline

| Time | Part | Content | Slides |
|---|---|---|---|
| 0:00 – 3:20 | 1 | Context, scope, GDPR / NIS2, DBMS choice | 1–5 |
| 3:20 – 7:15 | 2 | 19 entities, inheritance, Flight hub, commercial chain, notation | 6–11 |
| 7:15 – 10:45 | 3 | Actors, permission matrix, row rules, use cases, **demo video** | 12–15 |
| 10:45 – 14:20 | 4 | Controls, encryption, audit, backups, next steps, risks | 16–20 |
| 14:20 – 15:00 | all | Conclusion and questions | 20 |

The video (1:26) runs inside Part 3, after the matrix and the row rules. Start it at
about 8:50 and narrate one sentence per sequence while it plays; do not talk over the
whole video.

---

## 2. Slide-by-slide prompts

| Slide | Say in one sentence |
|---|---|
| 1 | Airport operator, 19 entities, security designed in from the start. |
| 2 | Four parts, four speakers, fifteen minutes. |
| 3 | Everyone knows an airport; it concentrates identity, travel, HR and security data. |
| 4 | In scope: people, flights, sales, bans, staff. Out: payments, ATC. GDPR and NIS2 apply. |
| 5 | Five groups, and each group becomes an access-control boundary. |
| 6 | Person is the supertype; overlapping passenger/employee, disjoint ground/air. |
| 7 | Flight is the hub: plane, route, gate, crew, tickets. |
| 8 | Ticket resolves passengers ↔ flights; luggage hangs off it; a ban is a period. |
| 9 | The report's ER diagram: 19 entities, crow's foot, PK/FK, o/d. |
| 10 | The technical tables: UserAccount and AgentFlightAssignment drive the row rules. |
| 11 | Crow's foot reads in both directions; attributes sit in the box. |
| 12 | Six roles, not six people; a person can hold two accounts. |
| 13 | The matrix: colour = level, footnote = own/assigned rows. |
| 14 | GRANT/DENY cannot express "own"; that is why RLS and views exist. |
| 15 | One panel per actor: allowed in solid, denied in dashed red. |
| 16 | SQL Server 2019 Developer: free, all the controls in one engine. |
| 17 | Each requirement maps to a built-in feature. |
| 18 | PostgreSQL is close but lacks free TDE; MySQL lacks RLS; MongoDB is paid for audit. |
| 19 | Part 2: schema, roles, row rules, encryption, audit/backup, tests. |
| 20 | Security is a design goal, not a layer; thank you. |

---

## 3. GDPR / NIS2 segment (60–90 s, at slide 4)

Use the short compliance note; keep it to five sentences.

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

## 4. Demo

1. Before the talk: `docker start airport-sql`, then `./demo/reset_demo.sh`.
2. At 8:50, play `demo/AirportDB_demo.mp4` full screen. It shows the passenger, the agent
   and the administrator view; every step has a PROOF panel.
3. Optional, if the room asks for a live demo: `python3 ui/app.py`, open
   `http://localhost:8080`, and click Passenger → Agent. The database is already reset.
4. Keep a terminal ready with the `sqlcmd` command in case the browser fails.

---

## 5. Questions to prepare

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

## 6. Checklist before the defence

- [ ] Deck and PDF open on the presentation laptop (16:9).
- [ ] Video copied locally, tested with the room's player and sound off.
- [ ] Database running and reset; `./demo/run_demo.sh` works.
- [ ] UI optional: `python3 ui/app.py`, page 8080 reachable.
- [ ] Terminal font large enough; `sqlcmd` login tested.
- [ ] Names on the title slide are correct.
- [ ] One person keeps time; hand-overs are scripted.
- [ ] Backup: PDF + video on a USB key.

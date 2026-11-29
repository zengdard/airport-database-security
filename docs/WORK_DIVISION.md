# Work division — Airport database (4 members)

Plan for building the project from zero: one work package per member, one presentation
part per member, and a shared definition of done. Estimates are indicative (about 80 h
in total, 20 h per member).

| Member | Work package | Presentation part | Slides |
|---|---|---|---|
| M1 — Dmytro Buialo | Scenario, report, DBMS, integration, delivery | Part 1 — Context & scope | 1–5 |
| M2 — Vo Truc Ngan Dinh | Data model, schema, seed, views and procedures | Part 2 — Conceptual model | 6–11 |
| M3 — Chiamaka Nwaoyibo | Access control, row-level security, masking, tests, demo | Part 3 — Who can do what | 12–15 |
| M4 — *fourth member* | Encryption, audit, backup, video, archive | Part 4 — Technology & next steps | 16–20 |

> Swap the names if the allocation is different; the packages are what matters.

---

## 1. Work packages

### WP1 — Scenario, report, DBMS and delivery (M1, ~20 h)

| # | Task | Deliverable | Est. |
|---|---|---|---|
| 1.1 | Purpose, scope, in/out of scope | report §1–2 | 2 h |
| 1.2 | GDPR and NIS2 paragraph | report §2 | 1 h |
| 1.3 | Compare PostgreSQL, MySQL, MongoDB, SQL Server; justify the choice | report §5 | 3 h |
| 1.4 | Assemble the Part 1 report, proofread, export | report PDF | 5 h |
| 1.5 | `run_all.sh`, README, integration of the four work packages | repository | 4 h |
| 1.6 | Full clean run of the test suite, keep the output | `docs/test_results.txt` | 2 h |
| 1.7 | Slides 1–5, speaker notes, final PDF export | deck | 3 h |

### WP2 — Data model and database (M2, ~21 h)

| # | Task | Deliverable | Est. |
|---|---|---|---|
| 2.1 | 19 entities, attributes, keys | model notes | 3 h |
| 2.2 | Inheritance (overlapping / disjoint) and every relationship | model notes | 2 h |
| 2.3 | ER diagram: crow's foot, PK/FK, legend | Figure 1 | 4 h |
| 2.4 | Schemas, tables, keys, CHECK constraints, indexes | `sql/00`, `sql/01` | 6 h |
| 2.5 | Sample data: people, flights, tickets, staff, bans, licences | `sql/02` | 3 h |
| 2.6 | Filtered views and stored procedures | `sql/03` | 3 h |

### WP3 — Access control and tests (M3, ~22 h)

| # | Task | Deliverable | Est. |
|---|---|---|---|
| 3.1 | 6 actors, object groups, permission matrix | Figure 2 | 3 h |
| 3.2 | Threat model: who attacks what, and why it matters | report §3 | 2 h |
| 3.3 | Logins, roles, GRANT/DENY, column-level rights | `sql/04` | 5 h |
| 3.4 | Row-level security: filter and block predicates | `sql/04` | 3 h |
| 3.5 | Dynamic data masking | `sql/04` | 1 h |
| 3.6 | PASS/FAIL tests, role by role | `sql/06` | 5 h |
| 3.7 | Two-user demo: SQL scripts and expected results | `demo/` | 3 h |

### WP4 — Encryption, audit, backup and archive (M4, ~20 h)

| # | Task | Deliverable | Est. |
|---|---|---|---|
| 4.1 | Security feature mapping (TDE, audit, backup, masking) | report table | 2 h |
| 4.2 | Backup and recovery strategy | report §7 | 2 h |
| 4.3 | TDE, master key, certificate backup | `sql/05` | 2 h |
| 4.4 | Server and database audit | `sql/05` | 2 h |
| 4.5 | Full / differential / log backups | `sql/05` | 2 h |
| 4.6 | DBA access to the audit trail without `CONTROL SERVER` | `sql/04` | 3 h |
| 4.7 | Read-only queries for the defence | `sql/07` | 2 h |
| 4.8 | Record and check the two-user demo video | `demo/*.mp4` | 3 h |
| 4.9 | Slides 16–20 and the submission archive | deck + `.zip` | 2 h |

---

## 2. Timeline from zero (6 weeks)

| Week | M1 | M2 | M3 | M4 | Milestone |
|---|---|---|---|---|---|
| 1 | Scope, DBMS shortlist | Entities and relationships | Actors and matrix | Feature mapping | Model agreed |
| 2 | Report §1–5, assembly | ER diagram | Threat model | Backup strategy | **Part 1 submitted** |
| 3 | Integration | `00`–`03` | Roles, grants, RLS | TDE, audit, backups | Database runs |
| 4 | README, `run_all` | Views, procedures | Masking, tests | Signed audit reader | Security green |
| 5 | Test output | Fix schema issues | Demo scripts, live demo | Video, `07` queries | Demo recorded |
| 6 | Slides 1–5, PDF | Slides 6–11 | Slides 12–15 | Slides 16–20, archive | **Archive submitted** |

Weekly 30-minute sync (Monday), async updates in between.

---

## 3. Presentation

| Part | Slides | Owner | Time |
|---|---|---|---|
| Context & scope | 1–5 | M1 | 3 min 30 |
| The conceptual model | 6–11 | M2 | 4 min 00 |
| Who can do what | 12–15 | M3 | 4 min 00 |
| Technology & next steps | 16–20 | M4 | 3 min 30 |

The two-user demo is presented by M3 and recorded by M4; every member must be able to run it.

---

## 4. Working rules

- **One owner per file.** No two people edit the same SQL script at the same time.
- **Cross-review in pairs:** M1 reviews M3, M2 reviews M4 (and vice versa) before the rehearsal.
- **Definition of done:** the owner can explain every decision, run the related SQL, show the
  expected output, and answer three questions without notes.
- **Blocked for more than one day?** Say it in the group instead of working around it.
- **No silent scope changes:** a new idea goes to the next sync, not straight into the code.

---

## 5. Sign-off

| Member | Package | Reviewed by | Date |
|---|---|---|---|
| M1 | WP1 | M3 | |
| M2 | WP2 | M4 | |
| M3 | WP3 | M1 | |
| M4 | WP4 | M2 | |

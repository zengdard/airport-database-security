# Airport Database — Part 1
## Speaker notes · 15 minutes

| Part | Time | Slides |
|---|---|---|
| Context & scope | 0:00 – 3:40 | 1–6 |
| The conceptual model | 3:40 – 8:35 | 7–12 |
| Who can do what | 8:35 – 11:40 | 13–17 |
| Technology & next steps | 11:40 – 15:00 | 18–27 |


---

### Slide 01 — Designing a Secure Airport Database

[PART 1 · 0:00]
Good morning everyone. We are Dmytro, Ngan and Chiamaka, and this is Part 1 of our project for the Security of Databases course.

We designed the database of an international airport. In the next fifteen minutes we will explain why we chose this scenario, present the conceptual model, show who is allowed to do what, and justify our choice of database system.

Part 1 is the design. The concrete security mechanisms — row-level security, encryption, auditing — are Part 2, and we will show at the end how the design already prepares them. Each of us covers one section, and we take questions at the end.

---

### Slide 02 — Four parts, fifteen minutes

[PART 1 · 0:20]
The talk has four parts. I will set the context and the scope. The next part opens the model and walks through the entities and relationships. The third part explains the six actors and the permission matrix. The last part justifies our DBMS choice and closes with the plan for Part 2.

We keep three minutes and a half per speaker, which leaves a little room for questions at the end.

---

### Slide 03 — Why an airport?

[PART 1 · 1:00]
Why an airport? Two reasons.

First, we know the domain. All four of us have travelled, queued at check-in, lost a gate, waited for a delayed flight. That means we did not have to spend the project discovering what a flight or a boarding pass is; we could spend the time on database security.

Second, an airport concentrates exactly the data a security course cares about: identity documents, contact details, travel history, salaries, and a ban list. It is also a critical transport infrastructure, so the legal obligations are real, not theoretical.

The panel on the right summarises the size of the result: nineteen entities, six actors, five object groups, one DBMS.

---

### Slide 04 — What the database does — and what it does not

[PART 1 · 1:45]
The scope is the daily operation of one international airport. In scope: people and identity documents, flight operations, sales, the ban list and the workforce.

Out of scope: payment card data, live aircraft positions and air traffic control. Other systems already handle them, and pulling them in would add risk without adding value for this course.

Because the airport is in the European Union, two frameworks apply. GDPR governs personal data — passengers and staff. NIS2 covers air transport as an essential sector and adds cybersecurity duties on top of data protection. That is why we treat protection as a design goal from the first diagram. [1:45] This is a good point to hand over to the next part.

---

### Slide 05 — GDPR and NIS2: what the database already covers

[PART 1 · 3:00]
One slide on the legal frame, because the airport is both a data controller and an essential service.

On the left of the table, what the law asks. In the middle, the control that answers it in our database. On the right, the status.

Minimisation, confidentiality, privacy by default, encryption and testing are met: the views and the RLS predicate limit the rows, the roles and the DENY limit the actions, TDE encrypts files and backups, and 36 tests prove it.

Two items are only partly met: the backup chain exists but the restore is a documented drill, not a tested procedure, and the audit trail records events but we have no written 72-hour breach procedure.

The one real gap is multi-factor authentication, which NIS2 asks for. That is an organisational measure, not something the schema can enforce.

This is a student analysis, not legal advice.

---

### Slide 06 — 20 entities, 5 groups

[PART 2 · 3:40]
Thank you. Here is the model at a glance.

We have nineteen entities, grouped in five families. Personal holds the identity of any human being and their documents. Operational is the physical running of the airport: flights, planes, routes, airports, terminals, gates and crew assignments. Commercial covers passengers, tickets and luggage. Security holds the ban list and the audit log. Workforce holds employees, departments and licences.

The grouping is not cosmetic. The same five groups become the columns of the permission matrix later, so the model and the security design speak the same language.

The audit log is system-filled: users never write to it, so it is not in the entity-relationship diagram.

---

### Slide 07 — One person, several roles

[PART 2 · 4:55]
The first thing we had to solve is that a human being can be several things at once.

Person is the supertype. It stores the shared fields once: name, date of birth, place of birth, contact details. Passenger and Employee are subtypes that add only what is specific to the role.

The circle with an "o" means overlapping: the same person can be both. Our example is a pilot who travels as a passenger on holiday. Without inheritance we would store her twice and an address update could leave the two records inconsistent.

The second level is disjoint, marked "d": an employee is either ground staff or air crew, never both.

Passport is deliberately not in the hierarchy. One person can hold several documents, so it is a separate one-to-many entity. This also concentrates all identity data in one table, which is exactly what we want to protect.

---

### Slide 08 — Flight is the hub

[PART 2 · 5:55]
Flight is the centre of the operational model, and three paths lead into it.

A route connects exactly two airports: one origin, one destination. A flight follows exactly one route and is operated by exactly one plane. A gate serves many flights, but a flight has zero or one gate, because the gate is often assigned only shortly before departure. Terminals contain gates, and also host departments.

Crew is a many-to-many relationship between flights and air employees, resolved by Crew member, which also records the role on board: captain, first officer, purser or cabin crew.

The same pattern is used for tickets between passengers and flights. That keeps the schema normalised and gives every row a single, unambiguous owner.

---

### Slide 09 — From a passenger to a ban

[PART 2 · 6:50]
On the commercial side, a ticket resolves the many-to-many relationship between passengers and flights: one ticket belongs to exactly one passenger and exactly one flight. Luggage hangs off the ticket, so a bag can never exist without the journey it belongs to.

On the security side, the ban list is deliberately small but sensitive: the passenger, the period, the reason, and the employee who added the entry. That last link matters: it makes every ban attributable to a person, which is exactly what an auditor will ask for.

The audit log completes the picture. It is filled by the system and records access to data, not business events, so it is a technical table rather than a conceptual entity — which is why it is absent from the diagram.

[7:30] I now hand over to the next part.

---

### Slide 10 — The entity-relationship diagram

[PART 2 · 6:55]
This is Figure 1 of our Part 1 report: the complete entity-relationship diagram, and the reference picture for the rest of the talk.

Nineteen entities in five colour-coded groups. Personal in green, Operational in blue, Commercial in pink, Security in red and Workforce in orange. Every box lists its attributes, with PK and FK marked.

The notation is crow's foot: the symbol at each end tells you whether the relationship is exactly one, zero or one, or zero or many. The two circles add inheritance: o means overlapping, a person can be a passenger and an employee; d means disjoint, an employee is either ground or air staff.

Three things are worth pointing at. A route has two relationships to Airport, origin and destination. Ticket resolves the many-to-many between passengers and flights, and Crew member does the same for flights and air employees. And every relationship is non-identifying: the foreign key is never part of the primary key.

The diagram is conceptual, so it uses names such as ID_person. In the implementation those become PersonID, FlightID and so on; the next slide zooms in on the tables that the access-control rules rely on.

---

### Slide 11 — Workforce, security and access tables

[PART 2 · 7:15]
The second half of the model is the workforce and the security side.

Employee is the hub: one person has at most one employee record. GroundEmployee and AirEmployee are the two disjoint subtypes, and AirEmployee is what CrewMember points to, which is how a pilot ends up on a flight without duplicating the person.

Department belongs to a terminal, and every licence is attached to an employee through EmployeeLicense, so expiry dates are per person and per licence.

BanList is deliberately small but sensitive: the passenger, the period, the reason, and the employee who added it. AddedByEmployeeID is mandatory, so every ban is attributable.

AuditLog is written by the server audit, never by an application user.

The last two tables are technical, not conceptual. UserAccount maps a login to the passenger or the employee it represents, and AgentFlightAssignment maps a check-in agent to the flights they may handle. Those two tables are exactly what the row-level security predicate reads at query time.

---

### Slide 12 — Reading the diagram in both directions

[PART 2 · 7:35]
A word on notation, because it is a design decision too.

Our model has almost one hundred attributes. In Chen notation every attribute would be an oval, and the diagram would be unreadable. We therefore use crow's foot: the attributes sit inside the entity box, primary keys and foreign keys are marked, and the same picture shows entities, attributes and relationships.

Crow's foot has no inheritance symbol, so we borrowed the circles with o and d from extended entity-relationship notation and explained them in the legend.

Every relationship is read in both directions. For example: a terminal contains zero or many gates, and every gate belongs to exactly one terminal. A flight has zero or one gate, while a gate serves zero or many flights. Saying both directions is what forces us to decide whether each side is mandatory or optional — and that decision matters when we write constraints later.

---

### Slide 13 — Six roles, never six people

[PART 3 · 8:35]
Thanks. Part 3 is about people — or rather, about roles.

We identified six actors. A passenger sees their own data and tickets. A check-in agent works on the flights assigned to them. A flight coordinator plans flights and assigns planes, gates and crew. A security officer screens passengers and owns the ban list. An HR manager manages staff and licences. The database administrator keeps the system running, but must not read business data.

Two points are important. First, an actor is a role, not a person: everyone logs in with a personal account, never a shared one. Second, a person can be a passenger and an employee at the same time. In that case they hold two accounts, so the rights of the passenger role can never leak into the staff role.

---

### Slide 14 — The permission matrix

[PART 3 · 9:30]
This is the permission matrix exactly as it appears in the Part 1 report, Figure 2.

Rows are the six actors, columns the five object groups, with the entities of each group listed under its name.

The colour gives the level of access. Grey means no access at all. Green is read only. Blue is read and write. Purple is administration: managing the structure and running backups.

The passenger only touches their own rows in Personal and Commercial. The check-in agent reads the passengers of assigned flights, updates seats and creates luggage. The coordinator creates and updates flights, gates and crews, and on Commercial sees only ticket counts. The security officer reads profiles and manifests and is the only one who changes the ban list. HR owns Workforce, with full create, read, update and delete. And the DBA never reads business data: structure, backups and the audit log only.

One footnote matters. Own and assigned are row-level rules: only the logged-in person, and only the flights assigned to that agent. That is why the matrix alone is not enough and why we implement row-level security.

---

### Slide 15 — Rights depend on the row, not only the role

[PART 3 · 10:40]
The matrix is necessary, but it is not sufficient.

Look at the footnotes: most rights depend on the row, not just the table. "Own" means a passenger sees their own tickets. "Assigned" means an agent sees only the flights they handle. "Aggregate" means the coordinator sees a count, never an identity. "Need to know" means the agent sees that a passenger is banned, but not why. And separation means the administrator can back up the database without being able to read it.

Classic GRANT and DENY operate on tables and columns; they cannot say "only rows that belong to you". So Part 2 will implement these rules with row-level security, filtered views and encryption. The design already anticipates them, because we know exactly which rule applies where.

---

### Slide 16 — What each actor can and cannot do

[PART 3 · 11:10]
This is the permission matrix translated into UML use cases — one panel per actor, so you can see the job of each role at a glance.

A solid ellipse is an action the role can perform, and it is enforced by a GRANT plus a filtered view or a row-level security predicate. The dashed red ellipse is the action we explicitly deny, and every one of them is covered by a test in 06_tests.sql.

The passenger reads only their own profile, tickets and flights. The check-in agent works only on assigned flights and sees a ban as yes or no, never the reason. The coordinator plans flights and reads load factors, but cannot read individual tickets. The security officer reads passports unmasked and maintains the ban list, but cannot delete an entry. HR manages the workforce and salaries, but is denied passports. The DBA manages structure and backups, reads the audit trail, but is denied business data.

That last column is the separation-of-duties point: the person who can back up the database and inspect the audit trail still cannot read what is inside it.

---

### Slide 17 — How a real user reaches the database

[PART 3 · 11:20]
In the demo, DBeaver opens a connection with the login of the role, and the query is run from the SQL editor.

The important point is the third box: the query has no WHERE clause on the user. The views, the row-level security predicate and the GRANT/DENY rules decide what comes back.

The result is visible on the three cards: the passenger gets 3 tickets out of 15, the agent 8, the administrator sees the 15 but is denied on the business columns.

The client is only a client; the security boundary stays in the database.

---

### Slide 18 — Why relational, and why SQL Server 2019

[PART 4 · 11:40]
Thank you. The last part is the technology choice.

Our data is strongly structured: entities with clear attributes, explicit links, and integrity rules. When a passenger buys a ticket, the ticket, the flight and the seat must be saved completely or not at all — that is atomicity, one of the ACID properties. Both points make a relational database the natural fit.

We chose SQL Server 2019 for two practical reasons. First, most of us have worked with it, and it was already installed, so we spend our time on security rather than on learning a new system. Second, the free Developer edition has the same features as Standard and is licensed for development and testing — exactly our case. Everything we need is in the engine, which gives us a clean path to Part 2.

---

### Slide 19 — Why not PostgreSQL, MySQL or MongoDB?

[PART 4 · 13:20]
We did not pick SQL Server blindly; we compared it.

PostgreSQL is the closest alternative. It has roles and row-level security, but its community edition has no transparent encryption of data files; auditing needs the pgAudit extension; and pgcrypto decrypts inside the server, so the server and its administrators can see the keys and the plain data.

MySQL Community has no row-level security at all, and its audit plugin is paid. A rule like "only the passengers of assigned flights" would have to live in the application.

MongoDB stores documents, while our data is strongly structured and linked, and both encryption at rest and auditing are Enterprise features.

So SQL Server is the only candidate that covers all seven needs in the free edition.

---

### Slide 20 — Every security need maps to one feature

[PART 4 · 12:30]
Here is the mapping between our requirements and the engine.

Roles and schemas give different rights to different user types, with GRANT and DENY down to a single column. Row-Level Security limits a user to certain rows — for instance, an agent sees only the passengers of assigned flights. Dynamic Data Masking hides part of a value, such as all but the last digits of a document number.

Always Encrypted protects sensitive columns even from administrators, because the keys stay on the client. Transparent Data Encryption protects the files and backups at rest. SQL Server Audit records who did what, and the standard backup chain allows a point-in-time restore.

Seven needs, seven features, all in the free Developer edition. That is the core of our argument.

---

### Slide 21 — Encryption: what is protected, and where

[PART 4 · 12:00]
Which data needs encryption, and where it is.

The passport number is the first one: it is the key to identity theft. Contact data is GDPR personal data. The ban reason can reveal an offence. Salaries are confidential. And the backups contain all of it.

TDE is the base: AES-256 on the database files and on the backups. The key is protected by the certificate, and the certificate and its private key are in db/ with a password.

Masking is not encryption. It hides the value on screen for a role without UNMASK; the data is still in clear in the file.

Always Encrypted is the level above: it would keep the passport and the ban reason encrypted even from a DBA. It is described in the report but not scripted, because it needs a client key store and the SSMS workflow. That is the honest gap.

---

### Slide 22 — Hardening the implementation

[PART 4 · 12:40]
When we reviewed the implementation we found four ways the row rules could be bypassed, plus two integrity gaps.

The table is the answer: the weakness on the left, the control we added, and the test that proves it. The manifest and the load factor were returning zero because the RLS predicate did not know the security officer and the coordinator; the predicate now allows the two roles while their direct table access stays blocked. HR was reading every Person row; it now reads a staff-only view and Person is revoked. The ban-status view was listing every passenger; it is now filtered by the agent's flight assignments.

On the procedural side, check-in is transactional, luggage checks the ban list, and two triggers keep ground and air staff disjoint.

The suite went from 26 to 36 checks, all passing. Two of these were real leaks, which is why we keep the tests as part of the deliverable.

---

### Slide 23 — Testing, backup and recovery

[PART 4 · 13:10]
Testing, backup and recovery, in three blocks.

The tests first: 36 checks, role by role. They are not only functional checks: the schema rules (keys, CHECK, triggers), the procedures (check-in, luggage, bans) and the security rules (RLS, masking, DENY) are all covered, including the negative cases. The output is in docs/test_results.txt.

The backup chain follows the course: a full backup every week as the base, a differential every day, and a transaction log every 15 minutes. The log is what gives point-in-time recovery, so the RPO is 15 minutes. Backups are compressed and checksummed, the 3-2-1 rule applies, and the TDE certificate is stored separately: without it the backup cannot be opened.

The recovery has four steps: identify the failure, select the backup, restore and verify, then validate. We restore the full, the latest differential and the logs, either to the latest state or to a precise time with STOPAT. The restore drill runs on AirportDB_Test, and the final validation is the same 36 tests. That is the RTO of about 30 minutes. The limit is the single container: in production we would add an availability group or a replica.

---

### Slide 24 — Part 2 turns the design into an enforced system

[PART 4 · 14:05]
Part 2 is where the design becomes enforceable. Six steps: create the schema with all keys and constraints; create the six roles and grant the matrix; add row-level security for "own" and "assigned"; apply masking, Always Encrypted and TDE; configure server audit and a backup chain with a restore test; and finally attack our own database — try to read what each role must not see.

Our success criterion is simple: every actor can do their job, and cannot see a single row they do not need.

We have already built a working prototype of the schema and the role model, which gave us confidence that the design can be implemented as specified.

---

### Slide 25 — What remains, and how we would address it

[PART 4 · 14:05]
To close, the honest list: what remains after the implementation, and what we would do about it.

MFA is the first item because NIS2 asks for it and because our demo passwords are simple. The restore is second: the chain exists, but a backup is only useful if the restore has been tested. The breach procedure is a written checklist with the 72-hour deadline and the audit review.

Then three medium items: retention and anonymisation, the statement text stored in the audit trail, and availability, since the project runs in a single container.

None of these requires changing the schema. They are policies, drills and infrastructure steps — which is exactly why we present them as the next work, not as a flaw in the model.

---

### Slide 26 — Sources and documentation

[PART 4 · 14:20]
The references, for the record.

The legal texts are the authoritative EUR-Lex versions: the GDPR, the NIS2 directive, the CNPD guidance and the EDPB DPIA guidelines. The air passenger rights regulation is the one behind the special-assistance data.

On the technical side, each control maps to a Microsoft Learn page: row-level security, dynamic data masking, TDE, audit, backup and restore, Always Encrypted, and module signing for the audit reader.

The last column is our own material: the Part 1 report, the course notes and the repository.

---

### Slide 27 — Security is a design goal, not a layer added at the end.

[PART 4 · 14:50]
To conclude: security is a design goal, not a layer added at the end. The scenario gave us sensitive data, the model gave us clear boundaries, and the permission matrix made those boundaries explicit before we wrote a single line of code.

For transparency: we used AI assistants to rephrase and structure our text, check DBMS features and improve the diagram's presentation. The scenario, the model and the analysis are ours, and we reviewed every sentence.

We delivered nineteen entities, six actors, a least-privilege matrix and a DBMS whose free edition covers every control we need.

Thank you — we are happy to take your questions.

---

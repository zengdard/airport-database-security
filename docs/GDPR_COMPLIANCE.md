# GDPR compliance analysis — AirportDB

Working document for the team. It maps the database to the GDPR obligations that matter
for an airport operator in the EU. It is a student analysis, **not legal advice**; retention
periods and legal bases must be confirmed with the DPO and counsel.

Scope: the `AirportDB` schema (passengers, staff, flights, tickets, ban list, audit trail).
Out of scope: payment card data, CCTV, biometric gates, air-traffic control.

---

## 1. Roles and responsibilities

| Role | Who | Responsibility |
|---|---|---|
| Controller | The airport operator | Decides why and how the data is processed; accountable (Art. 5(2)) |
| Processor | Hosting or IT provider, if any | Acts on documented instructions, under a DPA (Art. 28) |
| DPO | To be appointed / designated | Advises, monitors compliance, contact point for the CNPD and data subjects |
| Joint controllers | Airline, ground handler, authorities | Only where they jointly decide purposes (Art. 26) |

The database itself is self-hosted in the project (SQL Server in a container), so there is
no processor today. If it moves to a cloud provider, a data processing agreement and a
transfer assessment become mandatory.

---

## 2. Personal data inventory

| Data category | Fields / tables | Data subjects | Sensitivity | Purpose |
|---|---|---|---|---|
| Identity | `Person`: first/last name, date and place of birth, sex | Passengers, staff | Personal | Identify the person |
| Identity documents | `Passport`: type, number, issuing country, nationality, dates | Passengers, staff | High (identity fraud) | Travel and security checks |
| Contact | `Person`: phone, e-mail, address | Passengers, staff | Personal | Operations, notifications |
| Commercial | `Passenger`: frequent-flyer number, miles, special assistance; `Ticket`: price, class, seat; `Luggage` | Passengers | Personal; **health** for assistance | Sell and operate travel |
| Travel history | `Ticket` + `Flight` + `Route` | Passengers | High (profiling) | Operate flights, manifests |
| Workforce | `Employee`: position, salary, schedule; `License`, `EmployeeLicense` | Staff | High (salary) | HR and rostering |
| Security | `BanList`: period, reason, author; `AuditLog` | Passengers, staff | **Very high** (Art. 10) | Prevent boarding of banned persons |
| Technical | `UserAccount`, `AgentFlightAssignment` | Staff | Personal | Map logins to a person and to flights |

**Special categories (Art. 9):** `Passenger.SpecialAssistance` can reveal a disability or a
health condition. **Criminal-offence data (Art. 10):** a ban reason such as “security alert
received from the national authority” may relate to offences; it may only be processed under
official authority or a specific legal basis.

---

## 3. Lawful basis (Art. 6)

| Processing | Basis | Comment |
|---|---|---|
| Selling and operating a ticket | Contract, Art. 6(1)(b) | Necessary to perform the transport contract |
| Identity and passport checks | Legal obligation, Art. 6(1)(c) | Aviation security and border rules |
| Passenger manifest and ban list | Legal obligation / legitimate interests, Art. 6(1)(c)/(f) | Security of transport; needs a documented balancing test if relying on (f) |
| Staff administration and payroll | Contract and legal obligation | Tax and social-security retention |
| Special assistance | Art. 9(2)(a) explicit consent, or a legal obligation under accessibility rules | Decide and document which one applies |
| Audit trail | Legal obligation / legitimate interests | Accountability and incident detection |

No marketing or profiling purpose is implemented, so no consent is collected for those.

---

## 4. Principles (Art. 5) and how the database applies them

| Principle | Implementation | Remaining gap |
|---|---|---|
| Lawfulness, fairness, transparency | Privacy notice to be added | No notice or layered information in the project |
| Purpose limitation | One schema per business group; no secondary use | Not documented in a record of processing |
| Data minimisation | Views expose only the columns a role needs; `DEMO` rights are narrow | `Person` stores place of birth, sex and full address; confirm necessity |
| Accuracy | `usp_UpdateMyContact`, HR update procedure | No data-quality or correction workflow for passengers |
| Storage limitation | None automated | No retention job or purge procedure |
| Integrity and confidentiality | RLS, DDM, TDE, roles, audit, backups | Key management and access reviews to formalise |
| Accountability | Audit trail, tests, this analysis | Record of processing (Art. 30) and DPIA to write |

---

## 5. Data subject rights (Art. 12–22)

| Right | Supported today | To build |
|---|---|---|
| Access (Art. 15) | `Personal.vw_MyProfile` returns the caller's own row | A full export across tickets, luggage and audit |
| Rectification (Art. 16) | `Personal.usp_UpdateMyContact`; `Workforce.usp_UpdateStaffContact` | A correction request workflow and traceability |
| Erasure (Art. 17) | Not implemented | Anonymisation procedure; legal retention blocks deletion of tickets and payroll |
| Restriction (Art. 18) | Not implemented | A restriction flag and a rule that excludes the row from normal processing |
| Portability (Art. 20) | Not implemented | A structured export (CSV/JSON) of the data the subject provided |
| Objection (Art. 21) | Not implemented | A process for legitimate-interest processing |
| Automated decisions (Art. 22) | None | Confirm that the ban list is a human decision, with review |

The row-level security predicate is a good technical base for “own data only”, but a
rights request must be handled by a person, with identity verification and a deadline
(one month, Art. 12(3)).

---

## 6. Security of processing (Art. 32)

| Measure | Where | What it protects |
|---|---|---|
| Least privilege | 6 roles, `GRANT`/`DENY`, column rights | Limits what each account can do |
| Row-level security | `Security.TicketAccessPolicy` (filter + block) | A passenger sees only their tickets; an agent only assigned flights |
| Dynamic data masking | Passport number, phone, e-mail | Hides values from non-privileged roles |
| Transparent data encryption | TDE, AES-256, certificate | Data and backup files at rest |
| Audit | Server audit + database specification | Who read or changed passports and bans |
| Separation of duties | DBA denied business data; signed audit reader | The administrator cannot read passenger data |
| Backups | Full, differential, log; restore drill | Availability and recovery |
| Tests | 26 PASS/FAIL checks | Proves the rules, role by role |

Organisational measures still needed: access reviews, onboarding/offboarding, incident
response, secure development, supplier management, staff training.

---

## 7. Record of processing (Art. 30) — minimum fields

For each processing activity: name and purpose; controller and DPO contact; categories of
data subjects and data; recipients; transfers outside the EU; retention; security measures.
The inventory in section 2 is the raw material; it must be turned into the register and kept
up to date.

---

## 8. DPIA screening (Art. 35)

A DPIA is likely required because the processing combines:

- large-scale processing of passengers (identity, travel history);
- a ban list that may contain offence-related data (Art. 10);
- health-related special assistance data (Art. 9);
- systematic monitoring through audit logs.

Suggested structure: description of the processing; necessity and proportionality; risks to
rights and freedoms (identification, discrimination, re-identification, unauthorised access);
mitigations (the measures in section 6); residual risk; DPO opinion; review date.

---

## 9. Retention (indicative)

| Data | Indicative retention | Reason |
|---|---|---|
| Tickets, invoices | 10 years | Accounting and tax |
| Passenger identity and travel data | Duration of the relationship + legal period | Contract and transport rules |
| Passport copies | Until the end of the trip, then delete | Minimisation |
| Ban list | Duration of the ban + appeal period, then review | Security, Art. 10 |
| Audit logs | 6–12 months, then archive if needed | Incident detection |
| Staff records | Employment + legal retention (e.g. 10 years for payroll) | Labour and tax law |
| Backups | 30–90 days rolling | Recovery |

Nothing in the current schema enforces these periods. A scheduled job should anonymise or
delete expired rows, and the audit trail must not become an uncontrolled copy of the data.

---

## 10. Breach notification (Art. 33–34)

- Detect: the audit trail records denied and allowed access to passports and bans.
- Assess: who is affected, what data, likelihood of harm; keep an internal register.
- Notify the CNPD within **72 hours** if the risk is not unlikely.
- Inform data subjects if the risk is high.
- Recover: restore from the full/differential/log chain and document the drill.

---

## 11. International transfers (Chapter V)

No transfer is implemented in the project. If hosting moves outside the EU/EEA, an adequacy
decision or standard contractual clauses plus a transfer impact assessment are required.

---

## 12. Gaps and recommendations

| Priority | Gap | Action |
|---|---|---|
| High | No privacy notice or record of processing | Write both, publish the notice at booking and on the intranet |
| High | Ban reasons may contain Art. 10 data | Restrict to authorised security staff, document the legal basis, review periodically |
| High | No retention or erasure procedure | Add a purge/anonymisation job and document the periods |
| High | Special assistance is health data | Confirm the Art. 9 basis, restrict access, consider a separate table |
| Medium | No DSR workflow | Define access/rectification/erasure procedures and a one-month deadline |
| Medium | Audit log may contain personal data in `statement` | Limit retention, restrict access, avoid logging values |
| Medium | Key management for TDE and certificates | Store the certificate and password in a vault, test a restore |
| Medium | No DPIA | Run the screening and write the DPIA |
| Low | Masking is not encryption | Keep DDM for display; use Always Encrypted for sensitive columns if needed |
| Low | Access reviews | Quarterly review of role membership and `DENY` rules |

---

## 13. What to say in the presentation

1. The airport is a controller; passengers and staff are data subjects.
2. The sensitive points are passports, the ban list (Art. 10), special assistance (Art. 9)
   and the audit trail.
3. The database already implements the technical side of Art. 32: least privilege, RLS,
   masking, TDE, audit, separation of duties.
4. The gaps are organisational: notice, register, retention, DPIA, rights workflow.
5. A DPIA is likely required, and a breach must be notified within 72 hours.

---

*Prepared for the Security of Databases project, University of Luxembourg, 2026–2027.
Confirm every legal point with the DPO and the CNPD guidance before using it in production.*

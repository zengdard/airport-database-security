-- 01_schema.sql
--
-- Creates the 19 tables of the conceptual model, plus the three small
-- technical tables used by the security part.
--
-- How to read this file: one block per entity, in the same order as the
-- report. Every table has a numeric ID as primary key and its foreign keys
-- at the end. The CHECK constraints are the rules from the report that a
-- single row can verify on its own (positive price, valid status, ...).
--
-- Only Luggage uses ON DELETE CASCADE: a bag has no meaning without its
-- ticket. Everywhere else, deleting a row that is still referenced is
-- refused, which protects the history (a ticket keeps its passenger).

USE AirportDB;
GO
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO


-- Person: every human in the system, passenger or employee.
-- The ID is generated here and used as a foreign key everywhere else.
CREATE TABLE Personal.Person
(
    PersonID INT IDENTITY(1,1) NOT NULL CONSTRAINT pk_person PRIMARY KEY,
    FirstName NVARCHAR(50) NOT NULL,
    MiddleName NVARCHAR(50) NULL,
    LastName NVARCHAR(50) NOT NULL,
    DateOfBirth DATE NOT NULL,
    PlaceOfBirth NVARCHAR(100) NULL,
    Sex CHAR(1) NOT NULL
        CONSTRAINT ck_person_sex CHECK (Sex IN ('F','M','X')),
    PhoneNumber VARCHAR(30) NULL,
    Email NVARCHAR(254) NULL,
    ResidentialAddress NVARCHAR(255) NULL,
    CreatedAt DATETIME2(0) NOT NULL CONSTRAINT df_person_createdat DEFAULT SYSUTCDATETIME()
);
GO

-- Passport: identity documents. A person can have more than one.
CREATE TABLE Personal.Passport
(
    PassportID INT IDENTITY(1,1) NOT NULL CONSTRAINT pk_passport PRIMARY KEY,
    PersonID INT NOT NULL,
    DocumentType VARCHAR(20) NOT NULL
        CONSTRAINT ck_passport_type CHECK (DocumentType IN ('PASSPORT','ID_CARD','RESIDENCE_PERMIT')),
    DocumentNumber VARCHAR(40) NOT NULL,
    IssuingCountry CHAR(2) NOT NULL,
    Nationality CHAR(2) NOT NULL,
    IssueDate DATE NOT NULL,
    ExpiryDate DATE NOT NULL,
    CONSTRAINT ck_passport_dates CHECK (ExpiryDate > IssueDate),
    CONSTRAINT fk_passport_person FOREIGN KEY (PersonID)
        REFERENCES Personal.Person (PersonID),
    CONSTRAINT uq_passport_document UNIQUE (DocumentType, DocumentNumber, IssuingCountry)
);
GO


-- Airport: the airports we fly from and to. The IATA code is unique.
CREATE TABLE Operational.Airport
(
    AirportID INT IDENTITY(1,1) NOT NULL CONSTRAINT pk_airport PRIMARY KEY,
    IATACode CHAR(3) NOT NULL CONSTRAINT uq_airport_code UNIQUE,
    Name NVARCHAR(100) NOT NULL,
    Country NVARCHAR(60) NOT NULL,
    City NVARCHAR(60) NOT NULL,
    TimeZone NVARCHAR(50) NOT NULL,
    ContactPhone VARCHAR(30) NULL,
    Address NVARCHAR(255) NULL
);
GO

-- Route: an origin and a destination, plus the planned duration.
-- We store the two airports as two different foreign keys.
CREATE TABLE Operational.Route
(
    RouteID INT IDENTITY(1,1) NOT NULL CONSTRAINT pk_route PRIMARY KEY,
    OriginAirportID INT NOT NULL,
    DestinationAirportID INT NOT NULL,
    ExpectedDurationMinutes SMALLINT NOT NULL
        CONSTRAINT ck_route_duration CHECK (ExpectedDurationMinutes > 0),
    CONSTRAINT ck_route_airports CHECK (OriginAirportID <> DestinationAirportID),
    CONSTRAINT fk_route_origin FOREIGN KEY (OriginAirportID)
        REFERENCES Operational.Airport (AirportID),
    CONSTRAINT fk_route_destination FOREIGN KEY (DestinationAirportID)
        REFERENCES Operational.Airport (AirportID)
);
GO

-- Plane: the aircraft. SeatCount is used later for the load factor.
CREATE TABLE Operational.Plane
(
    PlaneID INT IDENTITY(1,1) NOT NULL CONSTRAINT pk_plane PRIMARY KEY,
    Model NVARCHAR(50) NOT NULL,
    SeatCount SMALLINT NOT NULL CONSTRAINT ck_plane_seats CHECK (SeatCount > 0),
    InServiceSince DATE NOT NULL
);
GO

-- Terminal: a terminal of an airport.
CREATE TABLE Operational.Terminal
(
    TerminalID INT IDENTITY(1,1) NOT NULL CONSTRAINT pk_terminal PRIMARY KEY,
    AirportID INT NOT NULL,
    Name NVARCHAR(50) NOT NULL,
    CONSTRAINT fk_terminal_airport FOREIGN KEY (AirportID)
        REFERENCES Operational.Airport (AirportID),
    CONSTRAINT uq_terminal_name UNIQUE (AirportID, Name)
);
GO

-- Gate: a gate inside a terminal.
CREATE TABLE Operational.Gate
(
    GateID INT IDENTITY(1,1) NOT NULL CONSTRAINT pk_gate PRIMARY KEY,
    TerminalID INT NOT NULL,
    GateNumber VARCHAR(10) NOT NULL,
    CONSTRAINT fk_gate_terminal FOREIGN KEY (TerminalID)
        REFERENCES Operational.Terminal (TerminalID),
    CONSTRAINT uq_gate_number UNIQUE (TerminalID, GateNumber)
);
GO

-- Flight: the central table of the operational part. It connects the
-- plane, the route and the departure gate.
CREATE TABLE Operational.Flight
(
    FlightID INT IDENTITY(1,1) NOT NULL CONSTRAINT pk_flight PRIMARY KEY,
    FlightNumber VARCHAR(10) NOT NULL,
    DepartureTime DATETIME2(0) NOT NULL,
    Status VARCHAR(20) NOT NULL
        CONSTRAINT df_flight_status DEFAULT 'SCHEDULED'
        CONSTRAINT ck_flight_status CHECK (Status IN ('SCHEDULED','BOARDING','DEPARTED','DELAYED','CANCELLED')),
    DelayMinutes SMALLINT NOT NULL CONSTRAINT df_flight_delay DEFAULT 0
        CONSTRAINT ck_flight_delay CHECK (DelayMinutes >= 0),
    PlaneID INT NOT NULL,
    RouteID INT NOT NULL,
    GateID INT NULL,
    CONSTRAINT fk_flight_plane FOREIGN KEY (PlaneID)
        REFERENCES Operational.Plane (PlaneID),
    CONSTRAINT fk_flight_route FOREIGN KEY (RouteID)
        REFERENCES Operational.Route (RouteID),
    CONSTRAINT fk_flight_gate FOREIGN KEY (GateID)
        REFERENCES Operational.Gate (GateID),
    CONSTRAINT uq_flight_number UNIQUE (FlightNumber, DepartureTime)
);
GO


-- Department: a staff unit attached to a terminal.
CREATE TABLE Workforce.Department
(
    DepartmentID INT IDENTITY(1,1) NOT NULL CONSTRAINT pk_department PRIMARY KEY,
    TerminalID INT NOT NULL,
    DepartmentType VARCHAR(40) NOT NULL,
    Name NVARCHAR(80) NOT NULL,
    CONSTRAINT fk_department_terminal FOREIGN KEY (TerminalID)
        REFERENCES Operational.Terminal (TerminalID)
);
GO

-- Employee: a Person who works for the airport.
CREATE TABLE Workforce.Employee
(
    EmployeeID INT IDENTITY(1,1) NOT NULL CONSTRAINT pk_employee PRIMARY KEY,
    PersonID INT NOT NULL,
    HireDate DATE NOT NULL,
    Position NVARCHAR(50) NOT NULL,
    Salary DECIMAL(12,2) NOT NULL CONSTRAINT ck_employee_salary CHECK (Salary >= 0),
    WorkSchedule NVARCHAR(100) NULL,
    CONSTRAINT fk_employee_person FOREIGN KEY (PersonID)
        REFERENCES Personal.Person (PersonID),
    CONSTRAINT uq_employee_person UNIQUE (PersonID)
);
GO

-- GroundEmployee: subtype of Employee for people who work on the ground.
-- The primary key is also a foreign key: one employee, one subtype.
CREATE TABLE Workforce.GroundEmployee
(
    EmployeeID INT NOT NULL CONSTRAINT pk_groundemployee PRIMARY KEY,
    DepartmentID INT NOT NULL,
    CONSTRAINT fk_groundemployee_employee FOREIGN KEY (EmployeeID)
        REFERENCES Workforce.Employee (EmployeeID),
    CONSTRAINT fk_groundemployee_department FOREIGN KEY (DepartmentID)
        REFERENCES Workforce.Department (DepartmentID)
);
GO

-- AirEmployee: subtype of Employee for people who fly.
CREATE TABLE Workforce.AirEmployee
(
    EmployeeID INT NOT NULL CONSTRAINT pk_airemployee PRIMARY KEY,
    FlightHours INT NOT NULL CONSTRAINT df_airemployee_hours DEFAULT 0
        CONSTRAINT ck_airemployee_hours CHECK (FlightHours >= 0),
    CONSTRAINT fk_airemployee_employee FOREIGN KEY (EmployeeID)
        REFERENCES Workforce.Employee (EmployeeID)
);
GO

-- License: a type of licence, for example an aircraft type rating.
CREATE TABLE Workforce.License
(
    LicenseID INT IDENTITY(1,1) NOT NULL CONSTRAINT pk_license PRIMARY KEY,
    Name NVARCHAR(80) NOT NULL,
    Category VARCHAR(40) NOT NULL
);
GO

-- EmployeeLicense: which employee holds which licence, and until when.
CREATE TABLE Workforce.EmployeeLicense
(
    EmployeeLicenseID INT IDENTITY(1,1) NOT NULL CONSTRAINT pk_employeelicense PRIMARY KEY,
    EmployeeID INT NOT NULL,
    LicenseID INT NOT NULL,
    IssueDate DATE NOT NULL,
    ExpiryDate DATE NOT NULL,
    CONSTRAINT ck_employeelicense_dates CHECK (ExpiryDate > IssueDate),
    CONSTRAINT fk_employeelicense_employee FOREIGN KEY (EmployeeID)
        REFERENCES Workforce.Employee (EmployeeID),
    CONSTRAINT fk_employeelicense_license FOREIGN KEY (LicenseID)
        REFERENCES Workforce.License (LicenseID),
    CONSTRAINT uq_employeelicense UNIQUE (EmployeeID, LicenseID, IssueDate)
);
GO

-- CrewMember: an air employee on a flight, with a role in the crew.
CREATE TABLE Operational.CrewMember
(
    CrewMemberID INT IDENTITY(1,1) NOT NULL CONSTRAINT pk_crewmember PRIMARY KEY,
    FlightID INT NOT NULL,
    AirEmployeeID INT NOT NULL,
    CrewRole VARCHAR(30) NOT NULL
        CONSTRAINT ck_crew_role CHECK (CrewRole IN ('CAPTAIN','FIRST_OFFICER','PURSER','CABIN_CREW')),
    CONSTRAINT fk_crewmember_flight FOREIGN KEY (FlightID)
        REFERENCES Operational.Flight (FlightID),
    CONSTRAINT fk_crewmember_airemployee FOREIGN KEY (AirEmployeeID)
        REFERENCES Workforce.AirEmployee (EmployeeID),
    CONSTRAINT uq_crewmember UNIQUE (FlightID, AirEmployeeID)
);
GO


-- Passenger: a Person who buys tickets.
CREATE TABLE Commercial.Passenger
(
    PassengerID INT IDENTITY(1,1) NOT NULL CONSTRAINT pk_passenger PRIMARY KEY,
    PersonID INT NOT NULL,
    FrequentFlyerNumber VARCHAR(20) NULL,
    MilesBalance INT NOT NULL CONSTRAINT df_passenger_miles DEFAULT 0
        CONSTRAINT ck_passenger_miles CHECK (MilesBalance >= 0),
    SpecialAssistance NVARCHAR(200) NULL,
    CONSTRAINT fk_passenger_person FOREIGN KEY (PersonID)
        REFERENCES Personal.Person (PersonID),
    CONSTRAINT uq_passenger_person UNIQUE (PersonID)
);
GO

-- Ticket: one passenger on one flight. The seat stays NULL until
-- check-in, and a filtered unique index (below) stops two people from
-- being given the same seat on the same flight.
CREATE TABLE Commercial.Ticket
(
    TicketID INT IDENTITY(1,1) NOT NULL CONSTRAINT pk_ticket PRIMARY KEY,
    TicketNumber VARCHAR(20) NOT NULL CONSTRAINT uq_ticket_number UNIQUE,
    PassengerID INT NOT NULL,
    FlightID INT NOT NULL,
    Price DECIMAL(10,2) NOT NULL CONSTRAINT ck_ticket_price CHECK (Price >= 0),
    Class VARCHAR(10) NOT NULL
        CONSTRAINT ck_ticket_class CHECK (Class IN ('ECONOMY','PREMIUM','BUSINESS','FIRST')),
    SeatNumber VARCHAR(5) NULL,
    CONSTRAINT fk_ticket_passenger FOREIGN KEY (PassengerID)
        REFERENCES Commercial.Passenger (PassengerID),
    CONSTRAINT fk_ticket_flight FOREIGN KEY (FlightID)
        REFERENCES Operational.Flight (FlightID),
    /* seat uniqueness is enforced by a filtered index (NULL = not assigned yet) */
);
GO

-- Luggage: the bags attached to a ticket.
CREATE TABLE Commercial.Luggage
(
    LuggageID INT IDENTITY(1,1) NOT NULL CONSTRAINT pk_luggage PRIMARY KEY,
    TicketID INT NOT NULL,
    WeightKg DECIMAL(5,2) NOT NULL CONSTRAINT ck_luggage_weight CHECK (WeightKg > 0),
    CONSTRAINT fk_luggage_ticket FOREIGN KEY (TicketID)
        REFERENCES Commercial.Ticket (TicketID) ON DELETE CASCADE
);
GO


-- BanList: a passenger banned for a period, with the employee who
-- added the entry. That employee column is how a ban stays attributable.
CREATE TABLE Security.BanList
(
    BanID INT IDENTITY(1,1) NOT NULL CONSTRAINT pk_banlist PRIMARY KEY,
    PassengerID INT NOT NULL,
    AddedByEmployeeID INT NOT NULL,
    ActiveFrom DATE NOT NULL,
    ActiveTo DATE NOT NULL,
    Reason NVARCHAR(500) NOT NULL,
    CONSTRAINT ck_banlist_period CHECK (ActiveTo > ActiveFrom),
    CONSTRAINT fk_banlist_passenger FOREIGN KEY (PassengerID)
        REFERENCES Commercial.Passenger (PassengerID),
    CONSTRAINT fk_banlist_employee FOREIGN KEY (AddedByEmployeeID)
        REFERENCES Workforce.Employee (EmployeeID)
);
GO

/* ============================================================================
   Technical tables (not part of the 19-entity conceptual model).
   They carry the information needed by the application-level security rules.
   ============================================================================ */

-- UserAccount: links a SQL login to a passenger or an employee. It is
-- the table the views and the RLS function use to know who is connected.
CREATE TABLE Security.UserAccount
(
    LoginName SYSNAME NOT NULL CONSTRAINT pk_useraccount PRIMARY KEY,
    PassengerID INT NULL,
    EmployeeID INT NULL,
    ActorType VARCHAR(30) NOT NULL,
    CONSTRAINT fk_useraccount_passenger FOREIGN KEY (PassengerID)
        REFERENCES Commercial.Passenger (PassengerID),
    CONSTRAINT fk_useraccount_employee FOREIGN KEY (EmployeeID)
        REFERENCES Workforce.Employee (EmployeeID),
    CONSTRAINT ck_useraccount_oneperson CHECK
        ((PassengerID IS NOT NULL AND EmployeeID IS NULL)
      OR (PassengerID IS NULL AND EmployeeID IS NOT NULL)
      OR (PassengerID IS NULL AND EmployeeID IS NULL)) -- DBA account
);
GO

-- AgentFlightAssignment: the flights a check-in agent is allowed to
-- handle. This is the table behind the 'assigned flights' rule.
CREATE TABLE Security.AgentFlightAssignment
(
    LoginName SYSNAME NOT NULL,
    FlightID INT NOT NULL,
    CONSTRAINT pk_agentflightassignment PRIMARY KEY (LoginName, FlightID),
    CONSTRAINT fk_agentflightassignment_flight FOREIGN KEY (FlightID)
        REFERENCES Operational.Flight (FlightID)
);
GO

-- AuditLog: application-level log, used by the triggers. The server
-- audit in 05 records the access to the sensitive tables.
CREATE TABLE Security.AuditLog
(
    AuditLogID BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT pk_auditlog PRIMARY KEY,
    OccurredAt DATETIME2(3) NOT NULL CONSTRAINT df_auditlog_date DEFAULT SYSUTCDATETIME(),
    LoginName SYSNAME NOT NULL CONSTRAINT df_auditlog_login DEFAULT ORIGINAL_LOGIN(),
    Action VARCHAR(10) NOT NULL,
    ObjectName NVARCHAR(128) NOT NULL,
    Details NVARCHAR(400) NULL
);
GO


-- Indexes on the foreign keys and on the columns used by the views.
-- The two filtered unique indexes are the interesting ones: they enforce
-- a rule that should only apply to non-NULL values.
CREATE INDEX ix_passport_person ON Personal.Passport (PersonID);
CREATE INDEX ix_route_origin ON Operational.Route (OriginAirportID);
CREATE INDEX ix_route_destination ON Operational.Route (DestinationAirportID);
CREATE INDEX ix_terminal_airport ON Operational.Terminal (AirportID);
CREATE INDEX ix_flight_departure ON Operational.Flight (DepartureTime);
CREATE INDEX ix_flight_plane ON Operational.Flight (PlaneID);
CREATE INDEX ix_flight_route ON Operational.Flight (RouteID);
CREATE INDEX ix_flight_gate ON Operational.Flight (GateID);
CREATE INDEX ix_crewmember_flight ON Operational.CrewMember (FlightID);
CREATE INDEX ix_crewmember_airemployee ON Operational.CrewMember (AirEmployeeID);
CREATE INDEX ix_employee_person ON Workforce.Employee (PersonID);
CREATE INDEX ix_groundemployee_dept ON Workforce.GroundEmployee (DepartmentID);
CREATE INDEX ix_employeelicense_employee ON Workforce.EmployeeLicense (EmployeeID);
CREATE INDEX ix_employeelicense_license ON Workforce.EmployeeLicense (LicenseID);
CREATE UNIQUE INDEX uq_passenger_ff
    ON Commercial.Passenger (FrequentFlyerNumber)
    WHERE FrequentFlyerNumber IS NOT NULL;
CREATE UNIQUE INDEX uq_ticket_seat
    ON Commercial.Ticket (FlightID, SeatNumber)
    WHERE SeatNumber IS NOT NULL;
CREATE INDEX ix_ticket_passenger ON Commercial.Ticket (PassengerID);
CREATE INDEX ix_ticket_flight ON Commercial.Ticket (FlightID);
CREATE INDEX ix_luggage_ticket ON Commercial.Luggage (TicketID);
CREATE INDEX ix_banlist_passenger ON Security.BanList (PassengerID);
CREATE INDEX ix_auditlog_occurredat ON Security.AuditLog (OccurredAt);
GO

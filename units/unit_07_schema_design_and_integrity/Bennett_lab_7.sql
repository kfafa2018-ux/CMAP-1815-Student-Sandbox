/*
Kimberley Bennett
CMAP 1815
Lab 7
Schema Design, Normalization (1NF-3NF), DDL & Constraints

The Legacy Spreadsheet Schema
The unnormalized spreadsheet contains the following 10 columns:

trial_id, patient_name, patient_email, patient_dob, physician_name,
 physician_pager, hospital_wing, drug_code, drug_dosage, trial_status.

 Resource: https://neon.com/postgresql/tutorial/create-table
*/
/*DDL stands for Data Definition Language. It's the group of SQL commands that define or change the structure of the database, rather than the data inside it.

Main DDL commands

CREATE makes a new object, such as a table, view, or index: CREATE TABLE employees (...)
ALTER changes an existing object, for example adding a column: ALTER TABLE employees ADD COLUMN hire_date DATE
DROP deletes an object entirely: DROP TABLE employees
TRUNCATE removes all rows from a table but keeps the table itself*/


/*
Task 1: 3NF Relational Decomposition Plan
Decompose the flat spreadsheet into four normalized relational tables:

patients: Stores patient demographic information (patient_id, patient_name, patient_email, patient_dob).
physicians: Stores medical doctor records (physician_id, physician_name, physician_pager, hospital_wing).
clinical_trials: Stores overall study records (trial_id, patient_id, physician_id, start_date, trial_status).
trial_medications: Junction table tracking drugs administered in each trial (trial_med_id, trial_id, drug_code, drug_dosage).
*/

-- Table 1: patient demographics
CREATE TABLE IF NOT EXISTS patients (
    patient_id SERIAL PRIMARY KEY,
    patient_name VARCHAR(100) NOT NULL,
    patient_email VARCHAR(255) NOT NULL UNIQUE,
    patient_dob DATE NOT NULL
);

-- Table 2: physician records
CREATE TABLE IF NOT EXISTS physicians (
    physician_id SERIAL PRIMARY KEY,
    physician_name VARCHAR(100) NOT NULL,
    physician_pager VARCHAR(255) NOT NULL UNIQUE,
    hospital_wing VARCHAR(100) NOT NULL
);

-- Table 3: clinical trials (one row per study)
CREATE TABLE IF NOT EXISTS clinical_trials (
    trial_id SERIAL PRIMARY KEY,
    patient_id INT NOT NULL REFERENCES patients (patient_id),
    physician_id INT NOT NULL REFERENCES physicians (physician_id),
    start_date DATE NOT NULL,
    trial_status VARCHAR(100) NOT NULL
);

-- Table 4: trial_medications (junction table: one row per drug in a trial)
CREATE TABLE IF NOT EXISTS trial_medications (
    trial_med_id SERIAL PRIMARY KEY,
    --SERIAL creates an integer column, so any column that points to it has to be an integer too. 
    --REFERENCES makes it a real foreign key
    trial_id INT NOT NULL REFERENCES clinical_trials (trial_id),
    drug_code VARCHAR(50) NOT NULL,
    drug_dosage VARCHAR(100) NOT NULL
);

--confirming the tables exist
SELECT trial_medications
FROM information_schema.tables
WHERE table_schema = 'public'
ORDER BY trial_id;


/*Task 2: DDL Scripting & Primary/Foreign Key Declarations
Write the complete DDL script to create the 4 tables in PostgreSQL:

Use SERIAL PRIMARY KEY (or IDENTITY) on all entities.
In clinical_trials, configure foreign keys to patients and physicians with ON DELETE RESTRICT.
In trial_medications, configure foreign key to clinical_trials with ON DELETE CASCADE.*/

/* Task 2: DDL Scripting & Primary/Foreign Key Declarations */

-- Table 1: patients
CREATE TABLE IF NOT EXISTS patients (
    patient_id SERIAL PRIMARY KEY,
    patient_name VARCHAR(100) NOT NULL,
    patient_email VARCHAR(255) NOT NULL UNIQUE,
    patient_dob DATE NOT NULL
);

-- Table 2: physicians
CREATE TABLE IF NOT EXISTS physicians (
    physician_id SERIAL PRIMARY KEY,
    physician_name VARCHAR(100) NOT NULL,
    physician_pager VARCHAR(255) NOT NULL UNIQUE,
    hospital_wing VARCHAR(100) NOT NULL
);

-- Table 3: clinical_trials (blocks deleting a patient or physician who has trials)
CREATE TABLE IF NOT EXISTS clinical_trials (
    trial_id SERIAL PRIMARY KEY,
    patient_id INT NOT NULL REFERENCES patients (patient_id) ON DELETE RESTRICT,
    physician_id INT NOT NULL REFERENCES physicians (physician_id) ON DELETE RESTRICT,
    start_date DATE NOT NULL,
    trial_status VARCHAR(100) NOT NULL
);

-- Table 4: trial_medications (deleting a trial deletes its drug rows)
CREATE TABLE IF NOT EXISTS trial_medications (
    trial_med_id SERIAL PRIMARY KEY,
    trial_id INT NOT NULL REFERENCES clinical_trials (trial_id) ON DELETE CASCADE,
    drug_code VARCHAR(50) NOT NULL,
    drug_dosage VARCHAR(100) NOT NULL
);

/*Task 3: Enterprise Integrity & Domain Check Constraints
Add explicit constraints to enforce business rules:

patient_email must be UNIQUE and NOT NULL.
trial_status must be restricted via CHECK to one of: 'Enrolled', 'Active', 'Completed', 'Withdrawn'.
drug_dosage must be NOT NULL and checked to ensure it is not empty.*/

--wiping old versions 
DROP TABLE IF EXISTS trial_medications;
DROP TABLE IF EXISTS clinical_trials;
DROP TABLE IF EXISTS physicians;
DROP TABLE IF EXISTS patients;

-- Table 1: patients
CREATE TABLE patients (
    --autonumbering each new patient with unique id
    patient_id SERIAL PRIMARY KEY,
    --can't be empty
    patient_name VARCHAR(100) NOT NULL,
    patient_email VARCHAR(255) NOT NULL,
    patient_dob DATE NOT NULL,
    --named rules
    CONSTRAINT uq_patients_email UNIQUE (patient_email),
    CONSTRAINT chk_patient_dob_past CHECK (patient_dob <= CURRENT_DATE)
);

-- Table 2: physicians
CREATE TABLE physicians (
    physician_id SERIAL PRIMARY KEY,
    physician_name VARCHAR(100) NOT NULL,
    physician_pager VARCHAR(255) NOT NULL,
    hospital_wing VARCHAR(100) NOT NULL,
    CONSTRAINT uq_physicians_pager UNIQUE (physician_pager)
);

-- Table 3: clinical_trials
CREATE TABLE clinical_trials (
    trial_id SERIAL PRIMARY KEY,
    patient_id INT NOT NULL,
    physician_id INT NOT NULL,
    start_date DATE NOT NULL,
    trial_status VARCHAR(100) NOT NULL,
    CONSTRAINT fk_trials_patient
    --delete is blocked for active trials
        FOREIGN KEY (patient_id) REFERENCES patients (patient_id) ON DELETE RESTRICT,
    CONSTRAINT fk_trials_physician
        FOREIGN KEY (physician_id) REFERENCES physicians (physician_id) ON DELETE RESTRICT,
        --making a rule that trial_status can only have the following below values
    CONSTRAINT chk_trial_status
        CHECK (trial_status IN ('Enrolled', 'Active', 'Completed', 'Withdrawn'))
);

-- Table 4: trial_medications
CREATE TABLE trial_medications (
    trial_med_id SERIAL PRIMARY KEY,
    trial_id INT NOT NULL,
    drug_code VARCHAR(50) NOT NULL,
    drug_dosage VARCHAR(100) NOT NULL,
    --making a rule that if a trial is deleted, so is the medication rows
    CONSTRAINT fk_trial_meds_trial
        FOREIGN KEY (trial_id) REFERENCES clinical_trials (trial_id) ON DELETE CASCADE,
        --making a rule that the drug dosage cannot be empty
    CONSTRAINT chk_drug_dosage_not_empty
        CHECK (LENGTH(TRIM(drug_dosage)) > 0)
);


/*Task 4: Constraint Stress Testing & Rejection Proof
Demonstrate that your database catches invalid data at the storage layer:

Include an INSERT statement attempting to insert an invalid trial_status (e.g. 'Terminated'). Comment out the statement and provide a 1-sentence explanation of the expected error.
Include an INSERT statement attempting to insert a duplicate patient_email. Comment out and explain.*/

/* I had difficulties seeing the outputs of the tests when I uncommented them in the cloud. 
The active connection only allows me to select run on connection which runs the entire program instead of 
modules like you do in the videos using the ctrl+shift+enter  */

-- Setup: valid parent rows so the tests fail for the intended reason
INSERT INTO patients (patient_name, patient_email, patient_dob)
VALUES ('Jane Doe', 'jane.doe@example.com', '1990-01-01');

INSERT INTO physicians (physician_name, physician_pager, hospital_wing)
VALUES ('Dr. Smith', 'PG-1001', 'North Wing');

-- Test 1: Invalid trial_status (Should fail)
 --INSERT INTO clinical_trials (patient_id, physician_id, start_date, trial_status)
 --VALUES (1, 1, CURRENT_DATE, 'Terminated');
--Expected error: violates check constraint "chk_trial_status", because 'Terminated'
-- is not one of 'Enrolled', 'Active', 'Completed', or 'Withdrawn'.

-- Test 2: Duplicate patient_email (Should fail)
-- INSERT INTO patients (patient_name, patient_email, patient_dob)
-- VALUES ('John Roe', 'jane.doe@example.com', '1985-05-05');
-- Expected error: duplicate key value violates unique constraint "uq_patients_email",
-- because that email already belongs to Jane Doe.

/*Task 5: Security & Executive Reporting View
Create an analytical view named v_active_trial_roster that:

Joins clinical_trials, patients, physicians, and trial_medications.
Filters for trial_status = 'Active'.
Displays trial_id, patient_name, physician_name, hospital_wing, drug_code, drug_dosage.
Completely hides patient_email and patient_dob for HIPAA compliance.*/

/* A view is a saved SELECT query that can be querried like a table*/

CREATE OR REPLACE VIEW v_active_trial_roster AS
SELECT
    ct.trial_id,
    p.patient_name,
    ph.physician_name,
    ph.hospital_wing,
    tm.drug_code,
    tm.drug_dosage
FROM clinical_trials AS ct
INNER JOIN patients AS p
    ON ct.patient_id = p.patient_id
INNER JOIN physicians AS ph
    ON ct.physician_id = ph.physician_id
INNER JOIN trial_medications AS tm
    ON ct.trial_id = tm.trial_id
WHERE ct.trial_status = 'Active';

-- Test: view the roster
-- SELECT * FROM v_active_trial_roster;

-- Test: patient_email is hidden (Should fail)
-- SELECT patient_email FROM v_active_trial_roster;
-- Expected error: column "patient_email" does not exist, because the view never selects it.
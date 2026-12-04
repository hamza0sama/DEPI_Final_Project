-- Full build of the gold star schema. RUN ONCE (it is safe to re-run: see the guard below).
-- Order: Staging&Bronze -> facility/cost scripts -> silver -> bridge -> THIS FILE -> gold_incremental.sql
USE HealthCareAnalysis;
GO

/* ---- run-once guard ----
   1) gold completely built  -> skip everything below (SET NOEXEC ON)
   2) gold partly built (an earlier run failed halfway) -> drop the partial tables and rebuild
   3) nothing there yet -> build */
IF OBJECT_ID('gold.Fact_Discharges', 'U') IS NOT NULL
   AND EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_FD_Dx' AND object_id = OBJECT_ID('gold.Fact_Discharges'))
BEGIN
    PRINT 'gold is already built - nothing to do here. Run gold_incremental.sql once (creates the procedure), then use: EXEC gold.usp_load_gold;';
    SET NOEXEC ON;
END
ELSE IF OBJECT_ID('gold.Dim_Year', 'U') IS NOT NULL OR OBJECT_ID('gold.Fact_Discharges', 'U') IS NOT NULL
BEGIN
    PRINT 'Partial gold build found - dropping it and rebuilding.';
    DECLARE @sql NVARCHAR(MAX);
    SELECT @sql = STRING_AGG(CAST('ALTER TABLE gold.' + QUOTENAME(OBJECT_NAME(parent_object_id)) + ' DROP CONSTRAINT ' + QUOTENAME(name) + ';' AS NVARCHAR(MAX)), ' ')
    FROM sys.foreign_keys WHERE SCHEMA_ID('gold') = schema_id;
    IF @sql IS NOT NULL EXEC sp_executesql @sql;
    SET @sql = NULL;
    SELECT @sql = STRING_AGG(CAST('DROP TABLE gold.' + QUOTENAME(name) + ';' AS NVARCHAR(MAX)), ' ')
    FROM sys.tables WHERE schema_id = SCHEMA_ID('gold');
    IF @sql IS NOT NULL EXEC sp_executesql @sql;
END
GO
/* ============================================================
   GOLD LAYER - Star Schema
   ============================================================ */
IF SCHEMA_ID('gold') IS NULL EXEC('CREATE SCHEMA gold');
GO

/* ---- corrected cost-transparency view (fixes facility IDs 325 / 1153, drops DRG 956 and severity 0) ---- */
CREATE OR ALTER VIEW [bronze].[vw_cost_transparency_corrected] AS
SELECT
    [Year],
    CASE [Facility_Id]
        WHEN 325  THEN 15485   -- The University of Vermont Health Network - Alice Hyde Medical Center
        WHEN 1153 THEN 15620   -- Wyoming County Community Hospital
        ELSE [Facility_Id]
    END AS [Facility_Id],
    [Facility_Name],
    [APR_DRG_Code],
    [APR_Severity_of_Illness_Code],
    [APR_DRG_Description],
    [APR_Severity_of_Illness_Description],
    [APR_Medical_Surgical_Code],
    [APR_Medical_Surgical_Description],
    [Discharges],
    [Mean_Charge],
    [Median_Charge],
    [Mean_Cost],
    [Median_Cost]
FROM [HealthCareAnalysis].[bronze].[cost_transparency]
WHERE APR_DRG_Code <> 956 AND APR_Severity_of_Illness_Code > 0;
GO

/* ============================================================
   1) DIMENSIONS
   ============================================================ */

/* ---- Dim_Year ---- */
CREATE TABLE gold.Dim_Year (
    YearKey INT NOT NULL PRIMARY KEY,
    [Year]  INT NOT NULL
);
INSERT INTO gold.Dim_Year (YearKey, [Year])
SELECT DISTINCT DischargeYear, DischargeYear FROM silver.HospitalDischarges WHERE DischargeYear IS NOT NULL
UNION
SELECT DISTINCT [Year], [Year] FROM bronze.vw_cost_transparency_corrected WHERE [Year] IS NOT NULL;
GO

/* ---- Dim_Facility ---- */
CREATE TABLE gold.Dim_Facility (
    FacilityKey              INT IDENTITY(1,1) PRIMARY KEY,
    Facility_ID              NVARCHAR(50)  NOT NULL,
    Facility_Name            NVARCHAR(255),
    Facility_Type_Code       NVARCHAR(50),
    Facility_Type            NVARCHAR(255),
    Facility_Category        NVARCHAR(255),
    Facility_Open_Date       DATE,
    Is_Open_Date_Missing     BIT,
    Opened_After_Data_Period BIT,
    Facility_Address_1       NVARCHAR(255),
    Facility_Address_2       NVARCHAR(255),
    Facility_City            NVARCHAR(100),
    Facility_State           NVARCHAR(50),
    Facility_Zip_Code        NVARCHAR(20),
    Facility_Phone_Number    NVARCHAR(50),
    Facility_Fax_Number      NVARCHAR(50),
    Facility_Website         NVARCHAR(255),
    Facility_County_Code     NVARCHAR(50),
    Facility_County          NVARCHAR(100),
    Regional_Office_ID       NVARCHAR(50),
    Regional_Office          NVARCHAR(100),
    Main_Site_Name           NVARCHAR(255),
    Main_Site_Facility_ID    NVARCHAR(50),
    Operating_Certificate_Number NVARCHAR(50),
    Facility_Latitude        DECIMAL(10,6),
    Facility_Longitude       DECIMAL(10,6),
    Is_Location_Missing      BIT
);

SET IDENTITY_INSERT gold.Dim_Facility ON;
INSERT INTO gold.Dim_Facility (FacilityKey, Facility_ID, Facility_Name)
VALUES (-1, 'Unknown', 'Unknown');
SET IDENTITY_INSERT gold.Dim_Facility OFF;

;WITH src AS (
    SELECT *, ROW_NUMBER() OVER (PARTITION BY Facility_ID ORDER BY Facility_ID) AS rn
    FROM silver.facility_information_clean
)
INSERT INTO gold.Dim_Facility (
    Facility_ID, Facility_Name, Facility_Type_Code, Facility_Type, Facility_Category,
    Facility_Open_Date, Is_Open_Date_Missing, Opened_After_Data_Period,
    Facility_Address_1, Facility_Address_2, Facility_City, Facility_State, Facility_Zip_Code,
    Facility_Phone_Number, Facility_Fax_Number, Facility_Website,
    Facility_County_Code, Facility_County, Regional_Office_ID, Regional_Office,
    Main_Site_Name, Main_Site_Facility_ID, Operating_Certificate_Number,
    Facility_Latitude, Facility_Longitude, Is_Location_Missing)
SELECT
    CAST(Facility_ID AS NVARCHAR(50)), Facility_Name, Facility_Type_Code, Facility_Type, Facility_Category,
    TRY_CAST(Facility_Open_Date AS DATE), Is_Open_Date_Missing, Opened_After_Data_Period,
    Facility_Address_1, Facility_Address_2, Facility_City, Facility_State, Facility_Zip_Code,
    Facility_Phone_Number, Facility_Fax_Number, Facility_Website,
    Facility_County_Code, Facility_County, Regional_Office_ID, Regional_Office,
    Main_Site_Name, Main_Site_Facility_ID, Operating_Certificate_Number,
    TRY_CAST(Facility_Latitude AS DECIMAL(10,6)), TRY_CAST(Facility_Longitude AS DECIMAL(10,6)),
    Is_Location_Missing
FROM src WHERE rn = 1;

CREATE UNIQUE INDEX UX_DimFacility_ID ON gold.Dim_Facility(Facility_ID);
GO

/* ---- Dim_Operator ---- */
CREATE TABLE gold.Dim_Operator (
    OperatorKey      INT IDENTITY(1,1) PRIMARY KEY,
    Operator_Key_NK  NVARCHAR(50) NOT NULL,
    Operator_Name    NVARCHAR(255),
    Operator_Address_1 NVARCHAR(255),
    Operator_Address_2 NVARCHAR(255),
    Operator_City    NVARCHAR(100),
    Operator_State   NVARCHAR(50),
    Operator_Zip_Code NVARCHAR(20),
    Ownership_Type   NVARCHAR(100)
);
INSERT INTO gold.Dim_Operator (Operator_Key_NK, Operator_Name, Operator_Address_1, Operator_Address_2,
                               Operator_City, Operator_State, Operator_Zip_Code, Ownership_Type)
SELECT DISTINCT CAST(Operator_Key AS NVARCHAR(50)), Operator_Name, Operator_Address_1, Operator_Address_2,
       Operator_City, Operator_State, Operator_Zip_Code, Ownership_Type
FROM silver.dim_operator;

/* ---- Dim_Cooperator ---- */
CREATE TABLE gold.Dim_Cooperator (
    CooperatorKey      INT IDENTITY(1,1) PRIMARY KEY,
    Cooperator_Key_NK  NVARCHAR(50) NOT NULL,
    Cooperator_Name    NVARCHAR(255),
    Cooperator_Address NVARCHAR(255),
    Cooperator_Address_2 NVARCHAR(255),
    Cooperator_City    NVARCHAR(100),
    Cooperator_State   NVARCHAR(50),
    Cooperator_Zip_Code NVARCHAR(20)
);
INSERT INTO gold.Dim_Cooperator (Cooperator_Key_NK, Cooperator_Name, Cooperator_Address, Cooperator_Address_2,
                                 Cooperator_City, Cooperator_State, Cooperator_Zip_Code)
SELECT DISTINCT CAST(Cooperator_Key AS NVARCHAR(50)), Cooperator_Name, Cooperator_Address, Cooperator_Address_2,
       Cooperator_City, Cooperator_State, Cooperator_Zip_Code
FROM silver.dim_cooperator;
GO

/* ---- Bridges ---- */
CREATE TABLE gold.Bridge_Facility_Operator (
    FacilityKey INT NOT NULL REFERENCES gold.Dim_Facility(FacilityKey),
    OperatorKey INT NOT NULL REFERENCES gold.Dim_Operator(OperatorKey),
    PRIMARY KEY (FacilityKey, OperatorKey)
);
INSERT INTO gold.Bridge_Facility_Operator (FacilityKey, OperatorKey)
SELECT DISTINCT f.FacilityKey, o.OperatorKey
FROM silver.bridge_facility_operator b
JOIN gold.Dim_Facility f ON f.Facility_ID     = CAST(b.Facility_ID  AS NVARCHAR(50))
JOIN gold.Dim_Operator o ON o.Operator_Key_NK = CAST(b.Operator_Key AS NVARCHAR(50));

CREATE TABLE gold.Bridge_Facility_Cooperator (
    FacilityKey   INT NOT NULL REFERENCES gold.Dim_Facility(FacilityKey),
    CooperatorKey INT NOT NULL REFERENCES gold.Dim_Cooperator(CooperatorKey),
    PRIMARY KEY (FacilityKey, CooperatorKey)
);
INSERT INTO gold.Bridge_Facility_Cooperator (FacilityKey, CooperatorKey)
SELECT DISTINCT f.FacilityKey, c.CooperatorKey
FROM silver.bridge_facility_cooperator b
JOIN gold.Dim_Facility   f ON f.Facility_ID       = CAST(b.Facility_ID    AS NVARCHAR(50))
JOIN gold.Dim_Cooperator c ON c.Cooperator_Key_NK = CAST(b.Cooperator_Key AS NVARCHAR(50));
GO

/* ---- Dim_Patient ---- */
CREATE TABLE gold.Dim_Patient (
    PatientKey      INT IDENTITY(1,1) PRIMARY KEY,
    AgeGroup        NVARCHAR(50),
    Gender          NVARCHAR(50),
    Race            NVARCHAR(100),
    Ethnicity       NVARCHAR(100),
    ZipCode3Digits  NVARCHAR(10)
);
INSERT INTO gold.Dim_Patient (AgeGroup, Gender, Race, Ethnicity, ZipCode3Digits)
SELECT DISTINCT
    ISNULL(CAST(AgeGroup AS NVARCHAR(50)),'Unknown'),
    ISNULL(CAST(Gender AS NVARCHAR(50)),'Unknown'),
    ISNULL(CAST(Race AS NVARCHAR(100)),'Unknown'),
    ISNULL(CAST(Ethnicity AS NVARCHAR(100)),'Unknown'),
    ISNULL(CAST(ZipCode3Digits AS NVARCHAR(10)),'Unknown')
FROM silver.HospitalDischarges;

/* ---- Dim_Admission ---- */
CREATE TABLE gold.Dim_Admission (
    AdmissionKey                INT IDENTITY(1,1) PRIMARY KEY,
    TypeOfAdmission             NVARCHAR(100),
    PatientDisposition          NVARCHAR(255),
    EmergencyDepartmentIndicator NVARCHAR(20)
);
INSERT INTO gold.Dim_Admission (TypeOfAdmission, PatientDisposition, EmergencyDepartmentIndicator)
SELECT DISTINCT
    ISNULL(CAST(TypeOfAdmission AS NVARCHAR(100)),'Unknown'),
    ISNULL(CAST(PatientDisposition AS NVARCHAR(255)),'Unknown'),
    ISNULL(CAST(EmergencyDepartmentIndicator AS NVARCHAR(20)),'Unknown')
FROM silver.HospitalDischarges;

/* ---- Dim_Payment ---- */
CREATE TABLE gold.Dim_Payment (
    PaymentKey        INT IDENTITY(1,1) PRIMARY KEY,
    PaymentTypology1  NVARCHAR(255)
);
INSERT INTO gold.Dim_Payment (PaymentTypology1)
SELECT DISTINCT ISNULL(CAST(PaymentTypology1 AS NVARCHAR(255)),'Unknown') FROM silver.HospitalDischarges;

/* ---- Dim_Diagnosis ---- */
CREATE TABLE gold.Dim_Diagnosis (
    DiagnosisKey              INT IDENTITY(1,1) PRIMARY KEY,
    CcsrDiagnosisCode         NVARCHAR(50),
    CcsrDiagnosisDescription  NVARCHAR(500)
);
INSERT INTO gold.Dim_Diagnosis (CcsrDiagnosisCode, CcsrDiagnosisDescription)
SELECT DISTINCT
    ISNULL(CAST(CcsrDiagnosisCode AS NVARCHAR(50)),'Unknown'),
    ISNULL(CAST(CcsrDiagnosisDescription AS NVARCHAR(500)),'Unknown')
FROM silver.HospitalDischarges;

/* ---- Dim_Procedure ---- */
CREATE TABLE gold.Dim_Procedure (
    ProcedureKey               INT IDENTITY(1,1) PRIMARY KEY,
    CcsrProcedureCode          NVARCHAR(50),
    CcsrProcedureDescription   NVARCHAR(500)
);
INSERT INTO gold.Dim_Procedure (CcsrProcedureCode, CcsrProcedureDescription)
SELECT DISTINCT CAST(CcsrProcedureCode AS NVARCHAR(50)), CAST(CcsrProcedureDescription AS NVARCHAR(500))
FROM silver.DimCcsrProcedure
UNION
SELECT 'Unknown','Unknown';

/* ---- Dim_AprDrg ---- */
CREATE TABLE gold.Dim_AprDrg (
    AprDrgKey INT IDENTITY(1,1) PRIMARY KEY,
    AprDrgCode NVARCHAR(50), AprDrgDescription NVARCHAR(500));
INSERT INTO gold.Dim_AprDrg (AprDrgCode, AprDrgDescription)
SELECT DISTINCT CAST(AprDrgCode AS NVARCHAR(50)), CAST(AprDrgDescription AS NVARCHAR(500))
FROM silver.DimAprDrg
UNION
SELECT 'Unknown','Unknown';

/* ---- Dim_AprMdc ---- */
CREATE TABLE gold.Dim_AprMdc (
    AprMdcKey INT IDENTITY(1,1) PRIMARY KEY,
    AprMdcCode NVARCHAR(50), AprMdcDescription NVARCHAR(500));
INSERT INTO gold.Dim_AprMdc (AprMdcCode, AprMdcDescription)
SELECT DISTINCT CAST(AprMdcCode AS NVARCHAR(50)), CAST(AprMdcDescription AS NVARCHAR(500))
FROM silver.DimAprMdc
UNION
SELECT 'Unknown','Unknown';

/* ---- Dim_Severity ---- */
CREATE TABLE gold.Dim_Severity (
    SeverityKey INT IDENTITY(1,1) PRIMARY KEY,
    AprSeverityOfIllnessCode NVARCHAR(50),
    AprSeverityOfIllnessDescription NVARCHAR(255),
    AprRiskOfMortality NVARCHAR(100));
INSERT INTO gold.Dim_Severity (AprSeverityOfIllnessCode, AprSeverityOfIllnessDescription, AprRiskOfMortality)
SELECT DISTINCT
    ISNULL(CAST(d.AprSeverityOfIllnessCode AS NVARCHAR(50)),'Unknown'),
    ISNULL(CAST(s.AprSeverityOfIllnessDescription AS NVARCHAR(255)),'Unknown'),
    ISNULL(CAST(d.AprRiskOfMortality AS NVARCHAR(100)),'Unknown')
FROM silver.HospitalDischarges d
LEFT JOIN silver.DimAprSeverityOfIllness s
       ON CAST(s.AprSeverityOfIllnessCode AS NVARCHAR(50)) = CAST(d.AprSeverityOfIllnessCode AS NVARCHAR(50));

/* ---- Dim_MedicalSurgical ---- */
CREATE TABLE gold.Dim_MedicalSurgical (
    MedicalSurgicalKey INT IDENTITY(1,1) PRIMARY KEY,
    AprMedicalSurgicalDescription NVARCHAR(255));
INSERT INTO gold.Dim_MedicalSurgical (AprMedicalSurgicalDescription)
SELECT DISTINCT ISNULL(CAST(AprMedicalSurgicalDescription AS NVARCHAR(255)),'Unknown') FROM silver.HospitalDischarges
UNION
SELECT DISTINCT ISNULL(CAST(APR_Medical_Surgical_Description AS NVARCHAR(255)),'Unknown') FROM bronze.vw_cost_transparency_corrected;
GO

/* ============================================================
   2) FACTS
   ============================================================ */

/* ---- Fact_Discharges ---- */
CREATE TABLE gold.Fact_Discharges (
    DischargeKey        BIGINT IDENTITY(1,1) PRIMARY KEY,
    HospitalDischargesKey_NK NVARCHAR(100),
    YearKey             INT,
    FacilityKey         INT NOT NULL,
    PatientKey          INT,
    AdmissionKey        INT,
    PaymentKey          INT,
    DiagnosisKey        INT,
    ProcedureKey        INT,
    AprDrgKey           INT,
    AprMdcKey           INT,
    SeverityKey         INT,
    MedicalSurgicalKey  INT,
    LengthOfStay        INT,
    BirthWeight         INT,
    TotalCharges        DECIMAL(18,2),
    TotalCosts          DECIMAL(18,2),
    CostToChargeRatio   DECIMAL(18,6),
    CostChargeDifference DECIMAL(18,2),
    IsNeonate           BIT,
    HasSecondaryInsurance BIT,
    HasProcedure        BIT,
    LoadDate            DATETIME DEFAULT GETDATE()
);

INSERT INTO gold.Fact_Discharges (
    HospitalDischargesKey_NK, YearKey, FacilityKey, PatientKey, AdmissionKey, PaymentKey,
    DiagnosisKey, ProcedureKey, AprDrgKey, AprMdcKey, SeverityKey, MedicalSurgicalKey,
    LengthOfStay, BirthWeight, TotalCharges, TotalCosts, CostToChargeRatio, CostChargeDifference,
    IsNeonate, HasSecondaryInsurance, HasProcedure)
SELECT
    CAST(d.HospitalDischargesKey AS NVARCHAR(100)),
    d.DischargeYear,
    ISNULL(f.FacilityKey, -1),
    p.PatientKey, a.AdmissionKey, pay.PaymentKey,
    dg.DiagnosisKey, pr.ProcedureKey, drg.AprDrgKey, mdc.AprMdcKey, sv.SeverityKey, ms.MedicalSurgicalKey,
    TRY_CAST(d.LengthOfStay AS INT), TRY_CAST(d.BirthWeight AS INT),
    d.TotalCharges, d.TotalCosts, d.CostToChargeRatio, d.CostChargeDifference,
    d.IsNeonate, d.HasSecondaryInsurance, d.HasProcedure
FROM silver.HospitalDischarges d
LEFT JOIN gold.Dim_Facility f
       ON f.Facility_ID = CAST(d.PermanentFacilityId AS NVARCHAR(50))
LEFT JOIN gold.Dim_Patient p
       ON p.AgeGroup  = ISNULL(CAST(d.AgeGroup AS NVARCHAR(50)),'Unknown')
      AND p.Gender    = ISNULL(CAST(d.Gender AS NVARCHAR(50)),'Unknown')
      AND p.Race      = ISNULL(CAST(d.Race AS NVARCHAR(100)),'Unknown')
      AND p.Ethnicity = ISNULL(CAST(d.Ethnicity AS NVARCHAR(100)),'Unknown')
      AND p.ZipCode3Digits = ISNULL(CAST(d.ZipCode3Digits AS NVARCHAR(10)),'Unknown')
LEFT JOIN gold.Dim_Admission a
       ON a.TypeOfAdmission    = ISNULL(CAST(d.TypeOfAdmission AS NVARCHAR(100)),'Unknown')
      AND a.PatientDisposition = ISNULL(CAST(d.PatientDisposition AS NVARCHAR(255)),'Unknown')
      AND a.EmergencyDepartmentIndicator = ISNULL(CAST(d.EmergencyDepartmentIndicator AS NVARCHAR(20)),'Unknown')
LEFT JOIN gold.Dim_Payment pay
       ON pay.PaymentTypology1 = ISNULL(CAST(d.PaymentTypology1 AS NVARCHAR(255)),'Unknown')
LEFT JOIN gold.Dim_Diagnosis dg
       ON dg.CcsrDiagnosisCode = ISNULL(CAST(d.CcsrDiagnosisCode AS NVARCHAR(50)),'Unknown')
      AND dg.CcsrDiagnosisDescription = ISNULL(CAST(d.CcsrDiagnosisDescription AS NVARCHAR(500)),'Unknown')
LEFT JOIN gold.Dim_Procedure pr
       ON pr.CcsrProcedureCode = ISNULL(CAST(d.CcsrProcedureCode AS NVARCHAR(50)),'Unknown')
LEFT JOIN gold.Dim_AprDrg drg
       ON drg.AprDrgCode = ISNULL(CAST(d.AprDrgCode AS NVARCHAR(50)),'Unknown')
LEFT JOIN gold.Dim_AprMdc mdc
       ON mdc.AprMdcCode = ISNULL(CAST(d.AprMdcCode AS NVARCHAR(50)),'Unknown')
LEFT JOIN gold.Dim_Severity sv
       ON sv.AprSeverityOfIllnessCode = ISNULL(CAST(d.AprSeverityOfIllnessCode AS NVARCHAR(50)),'Unknown')
      AND sv.AprRiskOfMortality       = ISNULL(CAST(d.AprRiskOfMortality AS NVARCHAR(100)),'Unknown')
LEFT JOIN gold.Dim_MedicalSurgical ms
       ON ms.AprMedicalSurgicalDescription = ISNULL(CAST(d.AprMedicalSurgicalDescription AS NVARCHAR(255)),'Unknown');
GO

/* ---- Fact_CostTransparency ---- */
CREATE TABLE gold.Fact_CostTransparency (
    CostTransparencyKey BIGINT IDENTITY(1,1) PRIMARY KEY,
    YearKey             INT,
    FacilityKey         INT NOT NULL,
    AprDrgKey           INT,
    SeverityKey         INT,
    MedicalSurgicalKey  INT,
    Discharges          INT,
    Mean_Charge         DECIMAL(18,2),
    Median_Charge       DECIMAL(18,2),
    Mean_Cost           DECIMAL(18,2),
    Median_Cost         DECIMAL(18,2)
);

INSERT INTO gold.Fact_CostTransparency (
    YearKey, FacilityKey, AprDrgKey, SeverityKey, MedicalSurgicalKey,
    Discharges, Mean_Charge, Median_Charge, Mean_Cost, Median_Cost)
SELECT
    c.[Year],
    ISNULL(f.FacilityKey, -1),
    drg.AprDrgKey,
    (SELECT TOP 1 s.SeverityKey FROM gold.Dim_Severity s
      WHERE s.AprSeverityOfIllnessCode = ISNULL(CAST(c.APR_Severity_of_Illness_Code AS NVARCHAR(50)),'Unknown')
      ORDER BY s.SeverityKey),
    ms.MedicalSurgicalKey,
    TRY_CAST(REPLACE(CAST(c.Discharges AS NVARCHAR(50)), ',', '') AS INT),
    TRY_CAST(REPLACE(REPLACE(CAST(c.Mean_Charge   AS NVARCHAR(50)), '$', ''), ',', '') AS DECIMAL(18,2)),
    TRY_CAST(REPLACE(REPLACE(CAST(c.Median_Charge AS NVARCHAR(50)), '$', ''), ',', '') AS DECIMAL(18,2)),
    TRY_CAST(REPLACE(REPLACE(CAST(c.Mean_Cost     AS NVARCHAR(50)), '$', ''), ',', '') AS DECIMAL(18,2)),
    TRY_CAST(REPLACE(REPLACE(CAST(c.Median_Cost   AS NVARCHAR(50)), '$', ''), ',', '') AS DECIMAL(18,2))
FROM bronze.vw_cost_transparency_corrected c
LEFT JOIN gold.Dim_Facility f  ON f.Facility_ID = CAST(c.Facility_Id AS NVARCHAR(50))
LEFT JOIN gold.Dim_AprDrg drg  ON drg.AprDrgCode = ISNULL(CAST(c.APR_DRG_Code AS NVARCHAR(50)),'Unknown')
LEFT JOIN gold.Dim_MedicalSurgical ms
       ON ms.AprMedicalSurgicalDescription = ISNULL(CAST(c.APR_Medical_Surgical_Description AS NVARCHAR(255)),'Unknown');
GO

/* ============================================================
   3) Foreign Keys + Indexes
   ============================================================ */
ALTER TABLE gold.Fact_Discharges ADD
    CONSTRAINT FK_FD_Year   FOREIGN KEY (YearKey)            REFERENCES gold.Dim_Year(YearKey),
    CONSTRAINT FK_FD_Fac    FOREIGN KEY (FacilityKey)        REFERENCES gold.Dim_Facility(FacilityKey),
    CONSTRAINT FK_FD_Pat    FOREIGN KEY (PatientKey)         REFERENCES gold.Dim_Patient(PatientKey),
    CONSTRAINT FK_FD_Adm    FOREIGN KEY (AdmissionKey)       REFERENCES gold.Dim_Admission(AdmissionKey),
    CONSTRAINT FK_FD_Pay    FOREIGN KEY (PaymentKey)         REFERENCES gold.Dim_Payment(PaymentKey),
    CONSTRAINT FK_FD_Dx     FOREIGN KEY (DiagnosisKey)       REFERENCES gold.Dim_Diagnosis(DiagnosisKey),
    CONSTRAINT FK_FD_Px     FOREIGN KEY (ProcedureKey)       REFERENCES gold.Dim_Procedure(ProcedureKey),
    CONSTRAINT FK_FD_Drg    FOREIGN KEY (AprDrgKey)          REFERENCES gold.Dim_AprDrg(AprDrgKey),
    CONSTRAINT FK_FD_Mdc    FOREIGN KEY (AprMdcKey)          REFERENCES gold.Dim_AprMdc(AprMdcKey),
    CONSTRAINT FK_FD_Sev    FOREIGN KEY (SeverityKey)        REFERENCES gold.Dim_Severity(SeverityKey),
    CONSTRAINT FK_FD_MS     FOREIGN KEY (MedicalSurgicalKey) REFERENCES gold.Dim_MedicalSurgical(MedicalSurgicalKey);

ALTER TABLE gold.Fact_CostTransparency ADD
    CONSTRAINT FK_FC_Year FOREIGN KEY (YearKey)            REFERENCES gold.Dim_Year(YearKey),
    CONSTRAINT FK_FC_Fac  FOREIGN KEY (FacilityKey)        REFERENCES gold.Dim_Facility(FacilityKey),
    CONSTRAINT FK_FC_Drg  FOREIGN KEY (AprDrgKey)          REFERENCES gold.Dim_AprDrg(AprDrgKey),
    CONSTRAINT FK_FC_Sev  FOREIGN KEY (SeverityKey)        REFERENCES gold.Dim_Severity(SeverityKey),
    CONSTRAINT FK_FC_MS   FOREIGN KEY (MedicalSurgicalKey) REFERENCES gold.Dim_MedicalSurgical(MedicalSurgicalKey);

CREATE INDEX IX_FD_Facility ON gold.Fact_Discharges(FacilityKey);
CREATE INDEX IX_FD_Year     ON gold.Fact_Discharges(YearKey);
CREATE INDEX IX_FD_Dx       ON gold.Fact_Discharges(DiagnosisKey);   -- keep last: the guard uses it as the 'build finished' marker
GO

/* ============================================================
   4) Sanity checks
   ============================================================ */
SELECT 'silver' src, COUNT(*) cnt FROM silver.HospitalDischarges
UNION ALL SELECT 'gold', COUNT(*) FROM gold.Fact_Discharges;

SELECT COUNT(*) AS Unmatched_Facilities FROM gold.Fact_Discharges WHERE FacilityKey = -1;
SELECT COUNT(*) AS Null_FKs FROM gold.Fact_Discharges
WHERE PatientKey IS NULL OR AdmissionKey IS NULL OR PaymentKey IS NULL OR DiagnosisKey IS NULL;
GO
SET NOEXEC OFF;   -- [ADDED]
GO

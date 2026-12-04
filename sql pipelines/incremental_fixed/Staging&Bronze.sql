/* ===================== 1) Use DB ===================== */
USE [HealthCareAnalysis];
GO

/* ===================== 2) Schemas ===================== */
IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = 'staging')
    EXEC('CREATE SCHEMA staging');
GO
IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = 'bronze')
    EXEC('CREATE SCHEMA bronze');
GO
IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = 'silver')
    EXEC('CREATE SCHEMA silver');
GO
IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = 'gold')
    EXEC('CREATE SCHEMA gold');
GO

/* ===================== 3) Staging table ===================== */
IF OBJECT_ID('staging.RawData', 'U') IS NULL
BEGIN
    CREATE TABLE staging.RawData
    (
        HospitalServiceArea              NVARCHAR(255),
        HospitalCounty                   NVARCHAR(255),
        OperatingCertificateNumber       NVARCHAR(255),
        PermanentFacilityId              NVARCHAR(255),
        FacilityName                     NVARCHAR(255),
        AgeGroup                         NVARCHAR(255),
        ZipCode3Digits                   NVARCHAR(255),
        Gender                           NVARCHAR(255),
        Race                             NVARCHAR(255),
        Ethnicity                        NVARCHAR(255),
        LengthOfStay                     NVARCHAR(255),
        TypeOfAdmission                  NVARCHAR(255),
        PatientDisposition               NVARCHAR(255),
        DischargeYear                    NVARCHAR(255),
        CCSRDiagnosisCode                NVARCHAR(255),
        CCSRDiagnosisDescription         NVARCHAR(255),
        CCSRProcedureCode                NVARCHAR(255),
        CCSRProcedureDescription         NVARCHAR(255),
        APRDRGCode                       NVARCHAR(255),
        APRDRGDescription                NVARCHAR(255),
        APRMDCCode                       NVARCHAR(255),
        APRMDCDescription                NVARCHAR(255),
        APRSeverityOfIllnessCode         NVARCHAR(255),
        APRSeverityOfIllnessDescription  NVARCHAR(255),
        APRRiskOfMortality               NVARCHAR(255),
        APRMedicalSurgicalDescription    NVARCHAR(255),
        PaymentTypology1                 NVARCHAR(255),
        BirthWeight                      NVARCHAR(255),
        EmergencyDepartmentIndicator     NVARCHAR(255),
        TotalCharges                     NVARCHAR(255),
        TotalCosts                       NVARCHAR(255),
        IsNeonate                        NVARCHAR(255),
        HasSecondaryInsurance            NVARCHAR(255),
        CostToChargeRatio                NVARCHAR(255),
        CostChargeDifference             NVARCHAR(255),
        HasProcedure                     NVARCHAR(255),
        ProcedurePrefix                  NVARCHAR(255),
        ProcedureCodeGrouped             NVARCHAR(255)
    );
END
GO
IF OBJECT_ID('bronze.encounters', 'U') IS NULL
BEGIN
    CREATE TABLE bronze.encounters (
        bronze_id                        INT IDENTITY(1,1) PRIMARY KEY,
        HospitalServiceArea              NVARCHAR(255),
        HospitalCounty                   NVARCHAR(255),
        OperatingCertificateNumber       NVARCHAR(255),
        PermanentFacilityId              NVARCHAR(255),
        FacilityName                     NVARCHAR(255),
        AgeGroup                         NVARCHAR(255),
        ZipCode3Digits                   NVARCHAR(255),
        Gender                           NVARCHAR(255),
        Race                             NVARCHAR(255),
        Ethnicity                        NVARCHAR(255),
        LengthOfStay                     NVARCHAR(255),
        TypeOfAdmission                  NVARCHAR(255),
        PatientDisposition               NVARCHAR(255),
        DischargeYear                    NVARCHAR(255),
        CCSRDiagnosisCode                NVARCHAR(255),
        CCSRDiagnosisDescription         NVARCHAR(255),
        CCSRProcedureCode                NVARCHAR(255),
        CCSRProcedureDescription         NVARCHAR(255),
        APRDRGCode                       NVARCHAR(255),
        APRDRGDescription                NVARCHAR(255),
        APRMDCCode                       NVARCHAR(255),
        APRMDCDescription                NVARCHAR(255),
        APRSeverityOfIllnessCode         NVARCHAR(255),
        APRSeverityOfIllnessDescription  NVARCHAR(255),
        APRRiskOfMortality               NVARCHAR(255),
        APRMedicalSurgicalDescription    NVARCHAR(255),
        PaymentTypology1                 NVARCHAR(255),
        BirthWeight                      NVARCHAR(255),
        EmergencyDepartmentIndicator     NVARCHAR(255),
        TotalCharges                     NVARCHAR(255),
        TotalCosts                       NVARCHAR(255),
        IsNeonate                        NVARCHAR(255),
        HasSecondaryInsurance            NVARCHAR(255),
        CostToChargeRatio                NVARCHAR(255),
        CostChargeDifference             NVARCHAR(255),
        HasProcedure                     NVARCHAR(255),
        ProcedurePrefix                  NVARCHAR(255),
        ProcedureCodeGrouped             NVARCHAR(255),
        load_date                        DATETIME2 NOT NULL DEFAULT SYSDATETIME()
    );
END;
GO

-- [REMOVED] TRUNCATE TABLE bronze.encounters;   (it deleted the old data on every run)
-- [REMOVED] GO

-- [ADDED] remember which file every bronze row came from (old rows stay NULL)
IF COL_LENGTH('bronze.encounters', 'source_file') IS NULL
    ALTER TABLE bronze.encounters ADD source_file NVARCHAR(260) NULL;
GO

-- [ADDED] load log + silver watermark (created once)
IF SCHEMA_ID('etl') IS NULL EXEC('CREATE SCHEMA etl');                       -- [ADDED]
GO
IF OBJECT_ID('etl.load_batch', 'U') IS NULL                                  -- [ADDED]
    CREATE TABLE etl.load_batch (
        source_file NVARCHAR(260) NOT NULL PRIMARY KEY,
        loaded_at   DATETIME2     NOT NULL DEFAULT SYSDATETIME()
    );
GO
-- [ADDED] fingerprint of each loaded file, to catch the same data under a different file name
IF COL_LENGTH('etl.load_batch', 'row_count') IS NULL
    ALTER TABLE etl.load_batch ADD row_count INT NULL;
IF COL_LENGTH('etl.load_batch', 'content_hash') IS NULL
    ALTER TABLE etl.load_batch ADD content_hash INT NULL;
GO
IF OBJECT_ID('etl.watermark', 'U') IS NULL                                   -- [ADDED]
BEGIN
    CREATE TABLE etl.watermark (last_bronze_id INT NOT NULL);
    INSERT INTO etl.watermark VALUES (0);
    -- if silver is already loaded, what is in bronze now counts as done
    IF OBJECT_ID('silver.HospitalDischarges', 'U') IS NOT NULL
        IF EXISTS (SELECT 1 FROM silver.HospitalDischarges)
            UPDATE etl.watermark SET last_bronze_id = (SELECT ISNULL(MAX(bronze_id), 0) FROM bronze.encounters);
END
GO

SET XACT_ABORT ON;                                                           -- [ADDED]
DECLARE @source_file NVARCHAR(260) = N'CHANGE_ME';  -- [ADDED] write the new file name here

IF @source_file = N'CHANGE_ME' THROW 50001, 'Set @source_file first.', 1;    -- [ADDED]
IF NOT EXISTS (SELECT 1 FROM staging.RawData) THROW 50002, 'staging.RawData is empty.', 1;  -- [ADDED]

DECLARE @rows INT, @hash INT;                                                -- [ADDED]
SELECT @rows = COUNT(*), @hash = CHECKSUM_AGG(BINARY_CHECKSUM(*)) FROM staging.RawData;  -- [ADDED]
IF EXISTS (SELECT 1 FROM etl.load_batch WHERE row_count = @rows AND content_hash = @hash)
    THROW 50003, 'Identical data (same row count and content) was already loaded under another file name.', 1;  -- [ADDED]

BEGIN TRANSACTION;                                                           -- [ADDED]
INSERT INTO etl.load_batch (source_file, row_count, content_hash) VALUES (@source_file, @rows, @hash);  -- [ADDED] same name is rejected

INSERT INTO bronze.encounters
(
    HospitalServiceArea, HospitalCounty, OperatingCertificateNumber, PermanentFacilityId,
    FacilityName, AgeGroup, ZipCode3Digits, Gender, Race, Ethnicity, LengthOfStay,
    TypeOfAdmission, PatientDisposition, DischargeYear, CCSRDiagnosisCode,
    CCSRDiagnosisDescription, CCSRProcedureCode, CCSRProcedureDescription, APRDRGCode,
    APRDRGDescription, APRMDCCode, APRMDCDescription, APRSeverityOfIllnessCode,
    APRSeverityOfIllnessDescription, APRRiskOfMortality, APRMedicalSurgicalDescription,
    PaymentTypology1, BirthWeight, EmergencyDepartmentIndicator, TotalCharges, TotalCosts,
    IsNeonate, HasSecondaryInsurance, CostToChargeRatio, CostChargeDifference,
    HasProcedure, ProcedurePrefix, ProcedureCodeGrouped, source_file
)
SELECT
    HospitalServiceArea, HospitalCounty, OperatingCertificateNumber, PermanentFacilityId,
    FacilityName, AgeGroup, ZipCode3Digits, Gender, Race, Ethnicity, LengthOfStay,
    TypeOfAdmission, PatientDisposition, DischargeYear, CCSRDiagnosisCode,
    CCSRDiagnosisDescription, CCSRProcedureCode, CCSRProcedureDescription, APRDRGCode,
    APRDRGDescription, APRMDCCode, APRMDCDescription, APRSeverityOfIllnessCode,
    APRSeverityOfIllnessDescription, APRRiskOfMortality, APRMedicalSurgicalDescription,
    PaymentTypology1, BirthWeight, EmergencyDepartmentIndicator, TotalCharges, TotalCosts,
    IsNeonate, HasSecondaryInsurance, CostToChargeRatio, CostChargeDifference,
    HasProcedure, ProcedurePrefix, ProcedureCodeGrouped, @source_file
FROM staging.RawData;

TRUNCATE TABLE staging.RawData;                                              -- [ADDED] ready for the next file
COMMIT TRANSACTION;                                                          -- [ADDED]
GO

SELECT COUNT(*) AS bronze_rows FROM bronze.encounters;
GO
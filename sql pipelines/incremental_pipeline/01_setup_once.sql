USE [HealthCareAnalysis];
GO

/* ============================================================
   01_setup_once.sql
   Creates everything the pipeline needs. Safe to re-run (nothing is dropped,
   nothing is emptied). Run it ONCE on the existing database, right after the
   last silver refresh you did the old way.
   ============================================================ */

/* ---------- 1) schemas ---------- */
IF SCHEMA_ID('staging') IS NULL EXEC('CREATE SCHEMA staging');
IF SCHEMA_ID('bronze')  IS NULL EXEC('CREATE SCHEMA bronze');
IF SCHEMA_ID('silver')  IS NULL EXEC('CREATE SCHEMA silver');
IF SCHEMA_ID('gold')    IS NULL EXEC('CREATE SCHEMA gold');
IF SCHEMA_ID('etl')     IS NULL EXEC('CREATE SCHEMA etl');
GO

/* ---------- 2) staging + bronze tables ---------- */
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

-- remember which file every bronze row came from (old rows stay NULL)
IF COL_LENGTH('bronze.encounters', 'source_file') IS NULL
    ALTER TABLE bronze.encounters ADD source_file NVARCHAR(260) NULL;
GO

-- load log + silver watermark (created once)
IF SCHEMA_ID('etl') IS NULL EXEC('CREATE SCHEMA etl');
GO
IF OBJECT_ID('etl.load_batch', 'U') IS NULL
    CREATE TABLE etl.load_batch (
        source_file NVARCHAR(260) NOT NULL PRIMARY KEY,
        loaded_at   DATETIME2     NOT NULL DEFAULT SYSDATETIME()
    );
GO
-- fingerprint of each loaded file, to catch the same data under a different file name
IF COL_LENGTH('etl.load_batch', 'row_count') IS NULL
    ALTER TABLE etl.load_batch ADD row_count INT NULL;
IF COL_LENGTH('etl.load_batch', 'content_hash') IS NULL
    ALTER TABLE etl.load_batch ADD content_hash INT NULL;
GO
IF OBJECT_ID('etl.watermark', 'U') IS NULL
BEGIN
    CREATE TABLE etl.watermark (last_bronze_id INT NOT NULL);
    INSERT INTO etl.watermark VALUES (0);
    -- if silver is already loaded, what is in bronze now counts as done
    IF OBJECT_ID('silver.HospitalDischarges', 'U') IS NOT NULL
        IF EXISTS (SELECT 1 FROM silver.HospitalDischarges)
            UPDATE etl.watermark SET last_bronze_id = (SELECT ISNULL(MAX(bronze_id), 0) FROM bronze.encounters);
END
GO

/* ---------- run log: one row per step per pipeline run ---------- */
IF OBJECT_ID('etl.pipeline_log', 'U') IS NULL
    CREATE TABLE etl.pipeline_log (
        log_id        BIGINT IDENTITY(1,1) NOT NULL PRIMARY KEY,
        run_id        UNIQUEIDENTIFIER     NOT NULL,
        step          NVARCHAR(30)         NOT NULL,   -- facility / bronze / silver / gold / summary
        status        NVARCHAR(20)         NOT NULL,   -- ok / skipped / failed
        source_file   NVARCHAR(260)        NULL,
        rows_affected INT                  NULL,
        started_at    DATETIME2            NOT NULL,
        finished_at   DATETIME2            NOT NULL,
        message       NVARCHAR(2000)       NULL
    );
GO

/* ---------- silver tables (the load procedures only insert/merge into them) ---------- */
IF OBJECT_ID('silver.HospitalDischarges', 'U') IS NULL
BEGIN
    CREATE TABLE silver.HospitalDischarges (
        HospitalDischargesKey            INT IDENTITY(1,1) NOT NULL,
        HospitalServiceArea              VARCHAR(100)    NULL,
        HospitalCounty                   VARCHAR(50)     NULL,
        OperatingCertificateNumber       INT             NULL,
        PermanentFacilityId              INT             NULL,
        FacilityName                     VARCHAR(255)    NULL,
        AgeGroup                         VARCHAR(20)     NULL,
        ZipCode3Digits                   VARCHAR(15)     NULL,
        Gender                           VARCHAR(10)     NULL,
        Race                             VARCHAR(50)     NULL,
        Ethnicity                        VARCHAR(50)     NULL,
        LengthOfStay                     INT             NULL,
        TypeOfAdmission                  VARCHAR(30)     NULL,
        PatientDisposition               VARCHAR(100)    NULL,
        DischargeYear                    SMALLINT        NULL,
        CcsrDiagnosisCode                VARCHAR(100)    NULL,
        CcsrDiagnosisDescription         VARCHAR(255)    NULL,
        CcsrProcedureCode                VARCHAR(100)    NULL,
        AprDrgCode                       INT             NULL,
        AprMdcCode                       INT             NULL,
        AprSeverityOfIllnessCode         TINYINT         NULL,
        AprRiskOfMortality               VARCHAR(30)     NULL,
        AprMedicalSurgicalDescription    VARCHAR(30)     NULL,
        PaymentTypology1                 VARCHAR(100)    NULL,
        BirthWeight                      INT             NULL,
        EmergencyDepartmentIndicator     BIT             NULL,
        TotalCharges                     DECIMAL(18,2)   NULL,
        TotalCosts                       DECIMAL(18,2)   NULL,
        IsNeonate                        BIT             NULL,
        HasSecondaryInsurance            BIT             NULL,
        CostToChargeRatio                DECIMAL(18,6)   NULL,
        CostChargeDifference             DECIMAL(18,2)   NULL,
        HasProcedure                     BIT             NULL,
        ProcedurePrefix                  VARCHAR(50)     NULL,
        ProcedureCodeGrouped             VARCHAR(50)     NULL,
        LoadDate                         DATETIME2(0)    NULL,
        CONSTRAINT PK_HospitalDischarges PRIMARY KEY (HospitalDischargesKey)
    );
END

IF OBJECT_ID('silver.DimCcsrProcedure', 'U') IS NULL
BEGIN
    CREATE TABLE silver.DimCcsrProcedure (
        CcsrProcedureCode         VARCHAR(10)   NOT NULL,
        CcsrProcedureDescription  VARCHAR(255)  NULL,

        CONSTRAINT PK_DimCcsrProcedure PRIMARY KEY (CcsrProcedureCode)
    );
END

IF OBJECT_ID('silver.DimAprDrg', 'U') IS NULL
BEGIN
    CREATE TABLE silver.DimAprDrg (
        AprDrgCode         INT           NOT NULL,
        AprDrgDescription  VARCHAR(255)  NULL,

        CONSTRAINT PK_DimAprDrg PRIMARY KEY (AprDrgCode)
    );
END

IF OBJECT_ID('silver.DimAprMdc', 'U') IS NULL
BEGIN
    CREATE TABLE silver.DimAprMdc (
        AprMdcCode         INT           NOT NULL,
        AprMdcDescription  VARCHAR(255)  NULL,

        CONSTRAINT PK_DimAprMdc PRIMARY KEY (AprMdcCode)
    );
END

IF OBJECT_ID('silver.DimAprSeverityOfIllness', 'U') IS NULL
BEGIN
    CREATE TABLE silver.DimAprSeverityOfIllness (
        AprSeverityOfIllnessCode         TINYINT      NOT NULL,
        AprSeverityOfIllnessDescription  VARCHAR(30)  NULL,

        CONSTRAINT PK_DimAprSeverityOfIllness PRIMARY KEY (AprSeverityOfIllnessCode)
    );
END
GO

/* ---------- corrected views (historical facility IDs -> current IDs) ---------- */
CREATE OR ALTER VIEW [bronze].[vw_encounters_corrected] AS
SELECT
    -- TRY_CAST: a dirty / blank facility id becomes NULL (-> 'Unknown' facility in gold) instead of failing the whole load
    CASE TRY_CAST([PermanentFacilityId] AS INT)
        WHEN 851  THEN 10216   -- Cobleskill Regional Hospital
        WHEN 325  THEN 15485   -- Alice Hyde Medical Center
        WHEN 1153 THEN 15620   -- Wyoming County Community Hospital
        WHEN 114  THEN 98      -- Brooks-TLC Hospital System
        ELSE TRY_CAST([PermanentFacilityId] AS INT)
    END AS [PermanentFacilityId],
    [bronze_id]
    ,[HospitalServiceArea]
    ,[HospitalCounty]
    ,[OperatingCertificateNumber]
    ,[FacilityName]
    ,[AgeGroup]
    ,[ZipCode3Digits]
    ,[Gender]
    ,[Race]
    ,[Ethnicity]
    ,[LengthOfStay]
    ,[TypeOfAdmission]
    ,[PatientDisposition]
    ,[DischargeYear]
    ,[CCSRDiagnosisCode]
    ,[CCSRDiagnosisDescription]
    ,[CCSRProcedureCode]
    ,[CCSRProcedureDescription]
    ,[APRDRGCode]
    ,[APRDRGDescription]
    ,[APRMDCCode]
    ,[APRMDCDescription]
    ,[APRSeverityOfIllnessCode]
    ,[APRSeverityOfIllnessDescription]
    ,[APRRiskOfMortality]
    ,[APRMedicalSurgicalDescription]
    ,[PaymentTypology1]
    ,[BirthWeight]
    ,[EmergencyDepartmentIndicator]
    ,[TotalCharges]
    ,[TotalCosts]
    ,[IsNeonate]
    ,[HasSecondaryInsurance]
    ,[CostToChargeRatio]
    ,[CostChargeDifference]
    ,[HasProcedure]
    ,[ProcedurePrefix]
    ,[ProcedureCodeGrouped]
    ,[load_date]
FROM [HealthCareAnalysis].[bronze].[encounters];
GO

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

/* ---------- register the data that was loaded before the incremental setup ----------
   Without this row, re-staging the ORIGINAL file under a new name would not be caught
   by the duplicate-file check (error 50003) and would double every number downstream.  */
IF NOT EXISTS (SELECT 1 FROM etl.load_batch)
   AND EXISTS (SELECT 1 FROM bronze.encounters WHERE source_file IS NULL)
    INSERT INTO etl.load_batch (source_file, row_count, content_hash)
    SELECT N'(loaded before incremental setup)', COUNT(*), CHECKSUM_AGG(BINARY_CHECKSUM(
        HospitalServiceArea, HospitalCounty, OperatingCertificateNumber, PermanentFacilityId, FacilityName,
        AgeGroup, ZipCode3Digits, Gender, Race, Ethnicity,
        LengthOfStay, TypeOfAdmission, PatientDisposition, DischargeYear, CCSRDiagnosisCode,
        CCSRDiagnosisDescription, CCSRProcedureCode, CCSRProcedureDescription, APRDRGCode, APRDRGDescription,
        APRMDCCode, APRMDCDescription, APRSeverityOfIllnessCode, APRSeverityOfIllnessDescription, APRRiskOfMortality,
        APRMedicalSurgicalDescription, PaymentTypology1, BirthWeight, EmergencyDepartmentIndicator, TotalCharges,
        TotalCosts, IsNeonate, HasSecondaryInsurance, CostToChargeRatio, CostChargeDifference,
        HasProcedure, ProcedurePrefix, ProcedureCodeGrouped))
    FROM bronze.encounters
    WHERE source_file IS NULL;
GO

SELECT 'schemas / etl tables / views ready' AS setup_status,
       (SELECT COUNT(*) FROM bronze.encounters)  AS bronze_rows,
       (SELECT last_bronze_id FROM etl.watermark) AS silver_watermark,
       (SELECT COUNT(*) FROM etl.load_batch)     AS registered_batches;
GO

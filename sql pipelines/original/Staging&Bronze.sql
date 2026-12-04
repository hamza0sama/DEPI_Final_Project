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

TRUNCATE TABLE bronze.encounters;
GO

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
    HasProcedure, ProcedurePrefix, ProcedureCodeGrouped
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
    HasProcedure, ProcedurePrefix, ProcedureCodeGrouped
FROM staging.RawData;
GO

SELECT COUNT(*) AS bronze_rows FROM bronze.encounters;
GO
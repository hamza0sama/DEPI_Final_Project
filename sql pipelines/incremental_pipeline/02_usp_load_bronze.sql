USE [HealthCareAnalysis];
GO

/* ============================================================
   02_usp_load_bronze.sql   staging.RawData  ->  bronze.encounters
   Appends one file to bronze (never truncates bronze), records it in etl.load_batch,
   then empties staging. Normally called by etl.usp_run_pipeline.
   ============================================================ */
CREATE OR ALTER PROCEDURE etl.usp_load_bronze
    @source_file NVARCHAR(260),
    @rows_loaded INT = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF NULLIF(LTRIM(RTRIM(@source_file)), N'') IS NULL OR @source_file = N'CHANGE_ME'
        THROW 50001, 'Set @source_file to the real file name.', 1;
    IF NOT EXISTS (SELECT 1 FROM staging.RawData)
        THROW 50002, 'staging.RawData is empty - load the file into it first.', 1;
    IF EXISTS (SELECT 1 FROM etl.load_batch WHERE source_file = @source_file)
        THROW 50004, 'A file with this name was already loaded.', 1;

    -- fingerprint of the staged data (same expression is used for the legacy batch in 01_setup_once.sql)
    DECLARE @rows INT, @hash INT;
    SELECT @rows = COUNT(*),
           @hash = CHECKSUM_AGG(BINARY_CHECKSUM(
               HospitalServiceArea, HospitalCounty, OperatingCertificateNumber, PermanentFacilityId, FacilityName,
               AgeGroup, ZipCode3Digits, Gender, Race, Ethnicity,
               LengthOfStay, TypeOfAdmission, PatientDisposition, DischargeYear, CCSRDiagnosisCode,
               CCSRDiagnosisDescription, CCSRProcedureCode, CCSRProcedureDescription, APRDRGCode, APRDRGDescription,
               APRMDCCode, APRMDCDescription, APRSeverityOfIllnessCode, APRSeverityOfIllnessDescription, APRRiskOfMortality,
               APRMedicalSurgicalDescription, PaymentTypology1, BirthWeight, EmergencyDepartmentIndicator, TotalCharges,
               TotalCosts, IsNeonate, HasSecondaryInsurance, CostToChargeRatio, CostChargeDifference,
               HasProcedure, ProcedurePrefix, ProcedureCodeGrouped))
    FROM staging.RawData;

    IF EXISTS (SELECT 1 FROM etl.load_batch WHERE row_count = @rows AND content_hash = @hash)
        THROW 50003, 'Identical data (same row count and content) was already loaded under another file name.', 1;

    BEGIN TRY
        BEGIN TRANSACTION;

        INSERT INTO etl.load_batch (source_file, row_count, content_hash)
        VALUES (@source_file, @rows, @hash);

        INSERT INTO bronze.encounters
        (
            HospitalServiceArea, HospitalCounty, OperatingCertificateNumber, PermanentFacilityId,
            FacilityName, AgeGroup, ZipCode3Digits, Gender,
            Race, Ethnicity, LengthOfStay, TypeOfAdmission,
            PatientDisposition, DischargeYear, CCSRDiagnosisCode, CCSRDiagnosisDescription,
            CCSRProcedureCode, CCSRProcedureDescription, APRDRGCode, APRDRGDescription,
            APRMDCCode, APRMDCDescription, APRSeverityOfIllnessCode, APRSeverityOfIllnessDescription,
            APRRiskOfMortality, APRMedicalSurgicalDescription, PaymentTypology1, BirthWeight,
            EmergencyDepartmentIndicator, TotalCharges, TotalCosts, IsNeonate,
            HasSecondaryInsurance, CostToChargeRatio, CostChargeDifference, HasProcedure,
            ProcedurePrefix, ProcedureCodeGrouped,
            source_file
        )
        SELECT
            HospitalServiceArea, HospitalCounty, OperatingCertificateNumber, PermanentFacilityId,
            FacilityName, AgeGroup, ZipCode3Digits, Gender,
            Race, Ethnicity, LengthOfStay, TypeOfAdmission,
            PatientDisposition, DischargeYear, CCSRDiagnosisCode, CCSRDiagnosisDescription,
            CCSRProcedureCode, CCSRProcedureDescription, APRDRGCode, APRDRGDescription,
            APRMDCCode, APRMDCDescription, APRSeverityOfIllnessCode, APRSeverityOfIllnessDescription,
            APRRiskOfMortality, APRMedicalSurgicalDescription, PaymentTypology1, BirthWeight,
            EmergencyDepartmentIndicator, TotalCharges, TotalCosts, IsNeonate,
            HasSecondaryInsurance, CostToChargeRatio, CostChargeDifference, HasProcedure,
            ProcedurePrefix, ProcedureCodeGrouped,
            @source_file
        FROM staging.RawData;

        SET @rows_loaded = @@ROWCOUNT;
        IF @rows_loaded <> @rows
            THROW 50005, 'bronze row count does not match staging row count.', 1;

        TRUNCATE TABLE staging.RawData;     -- ready for the next file

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;

    PRINT CONCAT('bronze: ', @rows_loaded, ' rows loaded from ', @source_file);
END;
GO

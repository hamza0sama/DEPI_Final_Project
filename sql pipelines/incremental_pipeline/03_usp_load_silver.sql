USE [HealthCareAnalysis];
GO

/* ============================================================
   03_usp_load_silver.sql   bronze.encounters  ->  silver (facts + dimensions)
   Cleans and appends only the bronze rows newer than etl.watermark, upserts the
   silver dimension tables, then moves the watermark - all in ONE transaction.
   Nothing new in bronze = no-op, so it is always safe to re-run.
   ============================================================ */
CREATE OR ALTER PROCEDURE etl.usp_load_silver
    @rows_inserted INT = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @from_id INT = (SELECT last_bronze_id FROM etl.watermark);
    DECLARE @max_id  INT = (SELECT ISNULL(MAX(bronze_id), 0) FROM bronze.encounters);
    SET @rows_inserted = 0;

    -- safety: TRUNCATE on bronze restarts bronze_id at 1, which would hide every new row below the watermark
    IF @max_id < @from_id
        THROW 50011, 'bronze.encounters has lower ids than etl.watermark - bronze was truncated or rebuilt. Fix etl.watermark (and silver/gold) before loading.', 1;

    IF @max_id = @from_id
    BEGIN
        PRINT 'silver: nothing new in bronze.';
        RETURN;
    END;

    -- bronze rows this run is responsible for (the ids have gaps, so count them, do not subtract)
    DECLARE @expected INT = (SELECT COUNT(*) FROM bronze.encounters
                             WHERE bronze_id > @from_id AND bronze_id <= @max_id);

    BEGIN TRY
        BEGIN TRANSACTION;

        /* ---- silver.HospitalDischarges: new rows only ---- */
        ;WITH bronze_latest AS (
            SELECT *,
                ROW_NUMBER() OVER (PARTITION BY bronze_id ORDER BY bronze_id DESC) AS rn
            FROM [HealthCareAnalysis].[bronze].[vw_encounters_corrected]
            WHERE bronze_id >  @from_id      -- new rows only ...
              AND bronze_id <= @max_id
        ),
        cleaned AS (
            SELECT
                -- نصوص
                NULLIF(TRIM(HospitalServiceArea), '')  AS HospitalServiceArea,
                NULLIF(TRIM(HospitalCounty), '')       AS HospitalCounty,
                NULLIF(TRIM(FacilityName), '')         AS FacilityName,
                NULLIF(TRIM(AgeGroup), '')             AS AgeGroup,
                NULLIF(TRIM(Race), '')                 AS Race,
                NULLIF(TRIM(Ethnicity), '')            AS Ethnicity,
                NULLIF(TRIM(TypeOfAdmission), '')      AS TypeOfAdmission,
                NULLIF(TRIM(PatientDisposition), '')   AS PatientDisposition,
                NULLIF(TRIM(CCSRDiagnosisCode), '')    AS CcsrDiagnosisCode,
                NULLIF(TRIM(CCSRProcedureCode), '')    AS CcsrProcedureCode,
                NULLIF(TRIM(APRRiskOfMortality), '')   AS AprRiskOfMortality,
                NULLIF(TRIM(APRMedicalSurgicalDescription), '') AS AprMedicalSurgicalDescription,
                NULLIF(TRIM(PaymentTypology1), '')     AS PaymentTypology1,
                NULLIF(TRIM(ProcedurePrefix), '')      AS ProcedurePrefix,
                NULLIF(TRIM(ProcedureCodeGrouped), '') AS ProcedureCodeGrouped,

                CASE
                    WHEN TRIM(ZipCode3Digits) = 'OOS'     THEN 'Out of State'
                    WHEN TRIM(ZipCode3Digits) = 'Unknown' THEN 'Unknown'
                    ELSE NULLIF(TRIM(ZipCode3Digits), '')
                END AS ZipCode3Digits,

                CASE
                    WHEN TRIM(Gender) = 'M' THEN 'Male'
                    WHEN TRIM(Gender) = 'F' THEN 'Female'
                    WHEN TRIM(Gender) = 'U' THEN 'Unknown'
                    ELSE NULLIF(TRIM(Gender), '')
                END AS Gender,

                CASE
                    WHEN TRIM(CCSRDiagnosisDescription) = 'COVID-19'
                        THEN 'CORONAVIRUS DISEASE 2019 (COVID-19)'
                    ELSE NULLIF(TRIM(CCSRDiagnosisDescription), '')
                END AS CcsrDiagnosisDescription,

                -- أرقام
                TRY_CAST(NULLIF(TRIM(OperatingCertificateNumber), '') AS INT)  AS OperatingCertificateNumber,
                PermanentFacilityId                                            AS PermanentFacilityId,   
                TRY_CAST(NULLIF(REPLACE(REPLACE(TRIM(LengthOfStay), '+', ''), ' ', ''), '') AS INT) AS LengthOfStay,
                TRY_CAST(NULLIF(TRIM(DischargeYear), '') AS SMALLINT)          AS DischargeYear,
                TRY_CAST(NULLIF(TRIM(APRDRGCode), '') AS INT)                  AS AprDrgCode,
                TRY_CAST(NULLIF(TRIM(APRMDCCode), '') AS INT)                  AS AprMdcCode,
                TRY_CAST(NULLIF(TRIM(APRSeverityOfIllnessCode), '') AS TINYINT) AS AprSeverityOfIllnessCode,
                ISNULL(TRY_CAST(NULLIF(TRIM(BirthWeight), '') AS INT), 0)      AS BirthWeight,

                -- فلوس
                TRY_CAST(NULLIF(REPLACE(REPLACE(TRIM(TotalCharges), '$', ''), ',', ''), '') AS DECIMAL(18,2)) AS TotalCharges,
                TRY_CAST(NULLIF(REPLACE(REPLACE(TRIM(TotalCosts), '$', ''), ',', ''), '') AS DECIMAL(18,2))   AS TotalCosts,
                TRY_CAST(NULLIF(TRIM(CostToChargeRatio), '') AS DECIMAL(18,6))                                AS CostToChargeRatio,
                TRY_CAST(NULLIF(REPLACE(REPLACE(TRIM(CostChargeDifference), '$', ''), ',', ''), '') AS DECIMAL(18,2)) AS CostChargeDifference,

                -- BIT
                CASE WHEN UPPER(TRIM(EmergencyDepartmentIndicator)) IN ('1','Y','YES','TRUE','T') THEN 1
                     WHEN UPPER(TRIM(EmergencyDepartmentIndicator)) IN ('0','N','NO','FALSE','F') THEN 0 END AS EmergencyDepartmentIndicator,
                CASE WHEN UPPER(TRIM(IsNeonate)) IN ('1','Y','YES','TRUE','T') THEN 1
                     WHEN UPPER(TRIM(IsNeonate)) IN ('0','N','NO','FALSE','F') THEN 0 END AS IsNeonate,
                CASE WHEN UPPER(TRIM(HasSecondaryInsurance)) IN ('1','Y','YES','TRUE','T') THEN 1
                     WHEN UPPER(TRIM(HasSecondaryInsurance)) IN ('0','N','NO','FALSE','F') THEN 0 END AS HasSecondaryInsurance,
                CASE WHEN UPPER(TRIM(HasProcedure)) IN ('1','Y','YES','TRUE','T') THEN 1
                     WHEN UPPER(TRIM(HasProcedure)) IN ('0','N','NO','FALSE','F') THEN 0 END AS HasProcedure,

                load_date AS LoadDate  
            FROM bronze_latest
            WHERE rn = 1
        )
        INSERT INTO silver.HospitalDischarges (
            HospitalServiceArea, HospitalCounty, OperatingCertificateNumber, PermanentFacilityId,
            FacilityName, AgeGroup, ZipCode3Digits, Gender, Race, Ethnicity,
            LengthOfStay, TypeOfAdmission, PatientDisposition, DischargeYear,
            CcsrDiagnosisCode, CcsrDiagnosisDescription, CcsrProcedureCode,
            AprDrgCode, AprMdcCode, AprSeverityOfIllnessCode,
            AprRiskOfMortality, AprMedicalSurgicalDescription, PaymentTypology1,
            BirthWeight, EmergencyDepartmentIndicator, TotalCharges, TotalCosts,
            IsNeonate, HasSecondaryInsurance, CostToChargeRatio, CostChargeDifference,
            HasProcedure, ProcedurePrefix, ProcedureCodeGrouped, LoadDate
        )
        SELECT
            HospitalServiceArea, HospitalCounty, OperatingCertificateNumber, PermanentFacilityId,
            FacilityName, AgeGroup, ZipCode3Digits, Gender, Race, Ethnicity,
            LengthOfStay, TypeOfAdmission, PatientDisposition, DischargeYear,
            CcsrDiagnosisCode, CcsrDiagnosisDescription, CcsrProcedureCode,
            AprDrgCode, AprMdcCode, AprSeverityOfIllnessCode,
            AprRiskOfMortality, AprMedicalSurgicalDescription, PaymentTypology1,
            BirthWeight, EmergencyDepartmentIndicator, TotalCharges, TotalCosts,
            IsNeonate, HasSecondaryInsurance, CostToChargeRatio, CostChargeDifference,
            HasProcedure, ProcedurePrefix, ProcedureCodeGrouped, LoadDate
        FROM cleaned;

        SET @rows_inserted = @@ROWCOUNT;
        IF @rows_inserted <> @expected
            THROW 50040, 'silver row count does not match the bronze rows in range - rolled back.', 1;

        /* ---- silver dimensions (latest description wins) ---- */
        ;WITH bronze_latest AS (
            SELECT *,
                ROW_NUMBER() OVER (PARTITION BY CcsrProcedureCode ORDER BY bronze_id DESC) AS rn
          FROM [HealthCareAnalysis].[bronze].[vw_encounters_corrected]

        ),

        cleaned AS (
            SELECT
            TRIM(CcsrProcedureCode) as CcsrProcedureCode,
            TRIM(CcsrProcedureDescription) as CcsrProcedureDescription
            from bronze_latest 
             WHERE rn = 1)
             MERGE silver.DimCcsrProcedure AS t
        USING (SELECT CcsrProcedureCode, CcsrProcedureDescription FROM cleaned
               WHERE NULLIF(TRIM(CAST(CcsrProcedureCode AS NVARCHAR(255))), '') IS NOT NULL) AS s   -- skip empty codes
           ON t.CcsrProcedureCode = s.CcsrProcedureCode
        WHEN MATCHED AND ISNULL(t.CcsrProcedureDescription, '') <> ISNULL(s.CcsrProcedureDescription, '')
             THEN UPDATE SET t.CcsrProcedureDescription = s.CcsrProcedureDescription                -- description changed
        WHEN NOT MATCHED BY TARGET
             THEN INSERT (CcsrProcedureCode, CcsrProcedureDescription) VALUES (s.CcsrProcedureCode, s.CcsrProcedureDescription);

        ;WITH bronze_latest AS (
            SELECT *,
                ROW_NUMBER() OVER (PARTITION BY AprDrgCode   ORDER BY bronze_id DESC) AS rn
          FROM [HealthCareAnalysis].[bronze].[vw_encounters_corrected]

        ),

        cleaned AS (
        select
           AprDrgCode,
       
                TRIM(REPLACE(
                        REPLACE(
                            REPLACE(
                                REPLACE(
                                    REPLACE(AprDrgDescription, 'W/O', 'WITHOUT'),
                                ' W ', ' WITH '),
                            'EXC ', 'EXCEPT '),
                        '&', 'AND'),
                    '  ', ' ')
                ) AS AprDrgDescription
            FROM bronze_latest 
            WHERE rn = 1)
        MERGE silver.DimAprDrg AS t
        USING (SELECT AprDrgCode, AprDrgDescription FROM cleaned
               WHERE NULLIF(TRIM(CAST(AprDrgCode AS NVARCHAR(255))), '') IS NOT NULL) AS s
           ON t.AprDrgCode = s.AprDrgCode
        WHEN MATCHED AND ISNULL(t.AprDrgDescription, '') <> ISNULL(s.AprDrgDescription, '')
             THEN UPDATE SET t.AprDrgDescription = s.AprDrgDescription
        WHEN NOT MATCHED BY TARGET
             THEN INSERT (AprDrgCode, AprDrgDescription) VALUES (s.AprDrgCode, s.AprDrgDescription);

        ;WITH bronze_latest AS (
            SELECT *,
                ROW_NUMBER() OVER (PARTITION BY AprMdcCode   ORDER BY bronze_id DESC) AS rn
          FROM [HealthCareAnalysis].[bronze].[vw_encounters_corrected]

        ),
        cleaned as (  SELECT
                TRIM(AprMdcCode) as AprMdcCode ,
                TRIM(AprMdcDescription) as AprMdcDescription
                From bronze_latest
                where rn=1)

                MERGE silver.DimAprMdc AS t
        USING (SELECT AprMdcCode, AprMdcDescription FROM cleaned
               WHERE NULLIF(TRIM(CAST(AprMdcCode AS NVARCHAR(255))), '') IS NOT NULL) AS s
           ON t.AprMdcCode = s.AprMdcCode
        WHEN MATCHED AND ISNULL(t.AprMdcDescription, '') <> ISNULL(s.AprMdcDescription, '')
             THEN UPDATE SET t.AprMdcDescription = s.AprMdcDescription
        WHEN NOT MATCHED BY TARGET
             THEN INSERT (AprMdcCode, AprMdcDescription) VALUES (s.AprMdcCode, s.AprMdcDescription);

        ;WITH bronze_latest AS (
            SELECT *,
                ROW_NUMBER() OVER (PARTITION BY AprSeverityOfIllnessCode   ORDER BY bronze_id DESC) AS rn
          FROM [HealthCareAnalysis].[bronze].[vw_encounters_corrected]

        ),
        cleaned as (  SELECT
                TRIM( AprSeverityOfIllnessDescription) as  AprSeverityOfIllnessDescription ,
                TRIM(AprSeverityOfIllnessCode    ) as AprSeverityOfIllnessCode    
                From bronze_latest
                where rn=1)
                        MERGE silver.DimAprSeverityOfIllness AS t
        USING (SELECT AprSeverityOfIllnessCode, AprSeverityOfIllnessDescription FROM cleaned
               WHERE NULLIF(TRIM(CAST(AprSeverityOfIllnessCode AS NVARCHAR(255))), '') IS NOT NULL) AS s
           ON t.AprSeverityOfIllnessCode = s.AprSeverityOfIllnessCode
        WHEN MATCHED AND ISNULL(t.AprSeverityOfIllnessDescription, '') <> ISNULL(s.AprSeverityOfIllnessDescription, '')
             THEN UPDATE SET t.AprSeverityOfIllnessDescription = s.AprSeverityOfIllnessDescription
        WHEN NOT MATCHED BY TARGET
             THEN INSERT (AprSeverityOfIllnessCode, AprSeverityOfIllnessDescription) VALUES (s.AprSeverityOfIllnessCode, s.AprSeverityOfIllnessDescription);

        UPDATE etl.watermark SET last_bronze_id = @max_id;      -- remember what was loaded

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        SET @rows_inserted = 0;
        THROW;
    END CATCH;

    PRINT CONCAT('silver: ', @rows_inserted, ' rows added (bronze_id ', @from_id + 1, ' to ', @max_id, ')');
END;
GO

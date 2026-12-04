USE [HealthCareAnalysis];
GO

/* ============================================================
   06_usp_load_gold.sql   silver  ->  gold star schema (incremental)
   Never drops tables. New facts are appended, dimensions are added/updated, facts whose
   facility was unknown (-1) are re-pointed once the facility shows up, and the small
   cost-transparency fact is reloaded. Normally called by etl.usp_run_pipeline.
   Run 05_gold_build_once.sql before the first call.
   ============================================================ */
CREATE OR ALTER PROCEDURE gold.usp_load_gold
    @rows_added   INT = NULL OUTPUT,    -- new rows in gold.Fact_Discharges
    @keys_fixed   INT = NULL OUTPUT,    -- facts re-pointed from the unknown facility (-1) to a real one
    @null_fk_rows INT = NULL OUTPUT     -- new facts with a missing dimension key (should be 0)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    /* safety: the append logic assumes silver.HospitalDischarges is never rebuilt/re-seeded */
    DECLARE @last_key BIGINT =
        (SELECT ISNULL(MAX(CAST(HospitalDischargesKey_NK AS BIGINT)), 0) FROM gold.Fact_Discharges);
    IF (SELECT ISNULL(MAX(HospitalDischargesKey), 0) FROM silver.HospitalDischarges) < @last_key
        THROW 50010, 'silver.HospitalDischarges has lower keys than gold.Fact_Discharges - silver was rebuilt. Empty gold.Fact_Discharges first (or rebuild gold).', 1;

    -- silver rows this run must append (checked against what was inserted)
    DECLARE @expected INT = (SELECT COUNT(*) FROM silver.HospitalDischarges WHERE HospitalDischargesKey > @last_key);

    BEGIN TRY
    BEGIN TRANSACTION;

    /* ---- years ---- */
    INSERT INTO gold.Dim_Year (YearKey, [Year])
    SELECT y, y FROM (
        SELECT CAST(DischargeYear AS INT) AS y FROM silver.HospitalDischarges WHERE DischargeYear IS NOT NULL
        UNION
        SELECT CAST([Year] AS INT) FROM bronze.vw_cost_transparency_corrected WHERE [Year] IS NOT NULL
    ) n
    WHERE NOT EXISTS (SELECT 1 FROM gold.Dim_Year t WHERE t.YearKey = n.y);

    /* ---- facilities: update existing, add new (keys do not change) ---- */
    SELECT x.* INTO #fac
    FROM (SELECT *, ROW_NUMBER() OVER (PARTITION BY Facility_ID ORDER BY Facility_ID) AS rn
          FROM silver.facility_information_clean) x
    WHERE x.rn = 1;

    UPDATE t SET
        t.Facility_Name = s.Facility_Name,
        t.Facility_Type_Code = s.Facility_Type_Code,
        t.Facility_Type = s.Facility_Type,
        t.Facility_Category = s.Facility_Category,
        t.Facility_Open_Date = TRY_CAST(s.Facility_Open_Date AS DATE),
        t.Is_Open_Date_Missing = s.Is_Open_Date_Missing,
        t.Opened_After_Data_Period = s.Opened_After_Data_Period,
        t.Facility_Address_1 = s.Facility_Address_1,
        t.Facility_Address_2 = s.Facility_Address_2,
        t.Facility_City = s.Facility_City,
        t.Facility_State = s.Facility_State,
        t.Facility_Zip_Code = s.Facility_Zip_Code,
        t.Facility_Phone_Number = s.Facility_Phone_Number,
        t.Facility_Fax_Number = s.Facility_Fax_Number,
        t.Facility_Website = s.Facility_Website,
        t.Facility_County_Code = s.Facility_County_Code,
        t.Facility_County = s.Facility_County,
        t.Regional_Office_ID = s.Regional_Office_ID,
        t.Regional_Office = s.Regional_Office,
        t.Main_Site_Name = s.Main_Site_Name,
        t.Main_Site_Facility_ID = s.Main_Site_Facility_ID,
        t.Operating_Certificate_Number = s.Operating_Certificate_Number,
        t.Facility_Latitude = TRY_CAST(s.Facility_Latitude AS DECIMAL(10,6)),
        t.Facility_Longitude = TRY_CAST(s.Facility_Longitude AS DECIMAL(10,6)),
        t.Is_Location_Missing = s.Is_Location_Missing
    FROM gold.Dim_Facility t
    JOIN #fac s ON t.Facility_ID = CAST(s.Facility_ID AS NVARCHAR(50));

    INSERT INTO gold.Dim_Facility (Facility_ID, Facility_Name, Facility_Type_Code, Facility_Type, Facility_Category, Facility_Open_Date, Is_Open_Date_Missing, Opened_After_Data_Period, Facility_Address_1, Facility_Address_2, Facility_City, Facility_State, Facility_Zip_Code, Facility_Phone_Number, Facility_Fax_Number, Facility_Website, Facility_County_Code, Facility_County, Regional_Office_ID, Regional_Office, Main_Site_Name, Main_Site_Facility_ID, Operating_Certificate_Number, Facility_Latitude, Facility_Longitude, Is_Location_Missing)
    SELECT CAST(s.Facility_ID AS NVARCHAR(50)), s.Facility_Name, s.Facility_Type_Code, s.Facility_Type, s.Facility_Category, TRY_CAST(s.Facility_Open_Date AS DATE), s.Is_Open_Date_Missing, s.Opened_After_Data_Period, s.Facility_Address_1, s.Facility_Address_2, s.Facility_City, s.Facility_State, s.Facility_Zip_Code, s.Facility_Phone_Number, s.Facility_Fax_Number, s.Facility_Website, s.Facility_County_Code, s.Facility_County, s.Regional_Office_ID, s.Regional_Office, s.Main_Site_Name, s.Main_Site_Facility_ID, s.Operating_Certificate_Number, TRY_CAST(s.Facility_Latitude AS DECIMAL(10,6)), TRY_CAST(s.Facility_Longitude AS DECIMAL(10,6)), s.Is_Location_Missing
    FROM #fac s
    WHERE NOT EXISTS (SELECT 1 FROM gold.Dim_Facility t WHERE t.Facility_ID = CAST(s.Facility_ID AS NVARCHAR(50)));

    INSERT INTO gold.Dim_Operator (Operator_Key_NK, Operator_Name, Operator_Address_1, Operator_Address_2, Operator_City, Operator_State, Operator_Zip_Code, Ownership_Type)
    SELECT n.* FROM (
        SELECT CAST(Operator_Key AS NVARCHAR(50)), Operator_Name, Operator_Address_1, Operator_Address_2, Operator_City, Operator_State, Operator_Zip_Code, Ownership_Type FROM silver.dim_operator
    ) n (Operator_Key_NK, Operator_Name, Operator_Address_1, Operator_Address_2, Operator_City, Operator_State, Operator_Zip_Code, Ownership_Type)
    WHERE NOT EXISTS (SELECT 1 FROM gold.Dim_Operator t WHERE t.Operator_Key_NK = n.Operator_Key_NK);

    INSERT INTO gold.Dim_Cooperator (Cooperator_Key_NK, Cooperator_Name, Cooperator_Address, Cooperator_Address_2, Cooperator_City, Cooperator_State, Cooperator_Zip_Code)
    SELECT n.* FROM (
        SELECT CAST(Cooperator_Key AS NVARCHAR(50)), Cooperator_Name, Cooperator_Address, Cooperator_Address_2, Cooperator_City, Cooperator_State, Cooperator_Zip_Code FROM silver.dim_cooperator
    ) n (Cooperator_Key_NK, Cooperator_Name, Cooperator_Address, Cooperator_Address_2, Cooperator_City, Cooperator_State, Cooperator_Zip_Code)
    WHERE NOT EXISTS (SELECT 1 FROM gold.Dim_Cooperator t WHERE t.Cooperator_Key_NK = n.Cooperator_Key_NK);

    DELETE FROM gold.Bridge_Facility_Operator;
    INSERT INTO gold.Bridge_Facility_Operator (FacilityKey, OperatorKey)
SELECT DISTINCT f.FacilityKey, o.OperatorKey
FROM silver.bridge_facility_operator b
JOIN gold.Dim_Facility f ON f.Facility_ID     = CAST(b.Facility_ID  AS NVARCHAR(50))
JOIN gold.Dim_Operator o ON o.Operator_Key_NK = CAST(b.Operator_Key AS NVARCHAR(50));

    DELETE FROM gold.Bridge_Facility_Cooperator;
    INSERT INTO gold.Bridge_Facility_Cooperator (FacilityKey, CooperatorKey)
SELECT DISTINCT f.FacilityKey, c.CooperatorKey
FROM silver.bridge_facility_cooperator b
JOIN gold.Dim_Facility   f ON f.Facility_ID       = CAST(b.Facility_ID    AS NVARCHAR(50))
JOIN gold.Dim_Cooperator c ON c.Cooperator_Key_NK = CAST(b.Cooperator_Key AS NVARCHAR(50));

    INSERT INTO gold.Dim_Patient (AgeGroup, Gender, Race, Ethnicity, ZipCode3Digits)
    SELECT n.* FROM (
        SELECT DISTINCT ISNULL(CAST(AgeGroup AS NVARCHAR(50)),'Unknown'), ISNULL(CAST(Gender AS NVARCHAR(50)),'Unknown'), ISNULL(CAST(Race AS NVARCHAR(100)),'Unknown'), ISNULL(CAST(Ethnicity AS NVARCHAR(100)),'Unknown'), ISNULL(CAST(ZipCode3Digits AS NVARCHAR(10)),'Unknown')
        FROM silver.HospitalDischarges
    ) n (AgeGroup, Gender, Race, Ethnicity, ZipCode3Digits)
    WHERE NOT EXISTS (SELECT 1 FROM gold.Dim_Patient t WHERE t.AgeGroup = n.AgeGroup AND t.Gender = n.Gender AND t.Race = n.Race AND t.Ethnicity = n.Ethnicity AND t.ZipCode3Digits = n.ZipCode3Digits);

    INSERT INTO gold.Dim_Admission (TypeOfAdmission, PatientDisposition, EmergencyDepartmentIndicator)
    SELECT n.* FROM (
        SELECT DISTINCT ISNULL(CAST(TypeOfAdmission AS NVARCHAR(100)),'Unknown'), ISNULL(CAST(PatientDisposition AS NVARCHAR(255)),'Unknown'), ISNULL(CAST(EmergencyDepartmentIndicator AS NVARCHAR(20)),'Unknown')
        FROM silver.HospitalDischarges
    ) n (TypeOfAdmission, PatientDisposition, EmergencyDepartmentIndicator)
    WHERE NOT EXISTS (SELECT 1 FROM gold.Dim_Admission t WHERE t.TypeOfAdmission = n.TypeOfAdmission AND t.PatientDisposition = n.PatientDisposition AND t.EmergencyDepartmentIndicator = n.EmergencyDepartmentIndicator);

    INSERT INTO gold.Dim_Payment (PaymentTypology1)
    SELECT n.* FROM (
        SELECT DISTINCT ISNULL(CAST(PaymentTypology1 AS NVARCHAR(255)),'Unknown') FROM silver.HospitalDischarges
    ) n (PaymentTypology1)
    WHERE NOT EXISTS (SELECT 1 FROM gold.Dim_Payment t WHERE t.PaymentTypology1 = n.PaymentTypology1);

    INSERT INTO gold.Dim_Diagnosis (CcsrDiagnosisCode, CcsrDiagnosisDescription)
    SELECT n.* FROM (
        SELECT DISTINCT ISNULL(CAST(CcsrDiagnosisCode AS NVARCHAR(50)),'Unknown'), ISNULL(CAST(CcsrDiagnosisDescription AS NVARCHAR(500)),'Unknown')
        FROM silver.HospitalDischarges
    ) n (CcsrDiagnosisCode, CcsrDiagnosisDescription)
    WHERE NOT EXISTS (SELECT 1 FROM gold.Dim_Diagnosis t WHERE t.CcsrDiagnosisCode = n.CcsrDiagnosisCode AND t.CcsrDiagnosisDescription = n.CcsrDiagnosisDescription);

    INSERT INTO gold.Dim_Procedure (CcsrProcedureCode, CcsrProcedureDescription)
    SELECT n.* FROM (
        SELECT CAST(CcsrProcedureCode AS NVARCHAR(50)), CAST(CcsrProcedureDescription AS NVARCHAR(500)) FROM silver.DimCcsrProcedure
    ) n (CcsrProcedureCode, CcsrProcedureDescription)
    WHERE NOT EXISTS (SELECT 1 FROM gold.Dim_Procedure t WHERE t.CcsrProcedureCode = n.CcsrProcedureCode);

    INSERT INTO gold.Dim_AprDrg (AprDrgCode, AprDrgDescription)
    SELECT n.* FROM (
        SELECT CAST(AprDrgCode AS NVARCHAR(50)), CAST(AprDrgDescription AS NVARCHAR(500)) FROM silver.DimAprDrg
    ) n (AprDrgCode, AprDrgDescription)
    WHERE NOT EXISTS (SELECT 1 FROM gold.Dim_AprDrg t WHERE t.AprDrgCode = n.AprDrgCode);

    INSERT INTO gold.Dim_AprMdc (AprMdcCode, AprMdcDescription)
    SELECT n.* FROM (
        SELECT CAST(AprMdcCode AS NVARCHAR(50)), CAST(AprMdcDescription AS NVARCHAR(500)) FROM silver.DimAprMdc
    ) n (AprMdcCode, AprMdcDescription)
    WHERE NOT EXISTS (SELECT 1 FROM gold.Dim_AprMdc t WHERE t.AprMdcCode = n.AprMdcCode);

    INSERT INTO gold.Dim_Severity (AprSeverityOfIllnessCode, AprSeverityOfIllnessDescription, AprRiskOfMortality)
    SELECT n.* FROM (
        SELECT DISTINCT ISNULL(CAST(d.AprSeverityOfIllnessCode AS NVARCHAR(50)),'Unknown'), ISNULL(CAST(s.AprSeverityOfIllnessDescription AS NVARCHAR(255)),'Unknown'), ISNULL(CAST(d.AprRiskOfMortality AS NVARCHAR(100)),'Unknown')
        FROM silver.HospitalDischarges d
        LEFT JOIN silver.DimAprSeverityOfIllness s ON s.AprSeverityOfIllnessCode = d.AprSeverityOfIllnessCode
    ) n (AprSeverityOfIllnessCode, AprSeverityOfIllnessDescription, AprRiskOfMortality)
    WHERE NOT EXISTS (SELECT 1 FROM gold.Dim_Severity t WHERE t.AprSeverityOfIllnessCode = n.AprSeverityOfIllnessCode AND t.AprRiskOfMortality = n.AprRiskOfMortality);

    /* ---- descriptions that changed upstream ---- */
    UPDATE t SET t.CcsrProcedureDescription = CAST(s.CcsrProcedureDescription AS NVARCHAR(500))
    FROM gold.Dim_Procedure t JOIN silver.DimCcsrProcedure s ON t.CcsrProcedureCode = CAST(s.CcsrProcedureCode AS NVARCHAR(50))
    WHERE ISNULL(t.CcsrProcedureDescription, '') <> ISNULL(CAST(s.CcsrProcedureDescription AS NVARCHAR(500)), '');

    UPDATE t SET t.AprDrgDescription = CAST(s.AprDrgDescription AS NVARCHAR(500))
    FROM gold.Dim_AprDrg t JOIN silver.DimAprDrg s ON t.AprDrgCode = CAST(s.AprDrgCode AS NVARCHAR(50))
    WHERE ISNULL(t.AprDrgDescription, '') <> ISNULL(CAST(s.AprDrgDescription AS NVARCHAR(500)), '');

    UPDATE t SET t.AprMdcDescription = CAST(s.AprMdcDescription AS NVARCHAR(500))
    FROM gold.Dim_AprMdc t JOIN silver.DimAprMdc s ON t.AprMdcCode = CAST(s.AprMdcCode AS NVARCHAR(50))
    WHERE ISNULL(t.AprMdcDescription, '') <> ISNULL(CAST(s.AprMdcDescription AS NVARCHAR(500)), '');

    UPDATE t SET t.AprSeverityOfIllnessDescription = ISNULL(CAST(s.AprSeverityOfIllnessDescription AS NVARCHAR(255)), 'Unknown')
    FROM gold.Dim_Severity t JOIN silver.DimAprSeverityOfIllness s ON t.AprSeverityOfIllnessCode = CAST(s.AprSeverityOfIllnessCode AS NVARCHAR(50))
    WHERE ISNULL(t.AprSeverityOfIllnessDescription, '') <> ISNULL(CAST(s.AprSeverityOfIllnessDescription AS NVARCHAR(255)), 'Unknown');

    INSERT INTO gold.Dim_MedicalSurgical (AprMedicalSurgicalDescription)
    SELECT n.* FROM (
        SELECT ISNULL(CAST(AprMedicalSurgicalDescription AS NVARCHAR(255)),'Unknown') FROM silver.HospitalDischarges
        UNION
        SELECT ISNULL(CAST(APR_Medical_Surgical_Description AS NVARCHAR(255)),'Unknown') FROM bronze.vw_cost_transparency_corrected
    ) n (AprMedicalSurgicalDescription)
    WHERE NOT EXISTS (SELECT 1 FROM gold.Dim_MedicalSurgical t WHERE t.AprMedicalSurgicalDescription = n.AprMedicalSurgicalDescription);

    DECLARE @fact_before BIGINT = (SELECT ISNULL(MAX(DischargeKey), 0) FROM gold.Fact_Discharges);

    /* ---- new discharges only ---- */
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
       ON ms.AprMedicalSurgicalDescription = ISNULL(CAST(d.AprMedicalSurgicalDescription AS NVARCHAR(255)),'Unknown')
    WHERE d.HospitalDischargesKey > @last_key;

    DECLARE @rows INT = @@ROWCOUNT;
    IF @rows <> @expected
        THROW 50041, 'gold row count does not match the new silver rows (a dimension has duplicate keys?) - rolled back.', 1;

    /* ---- facts loaded earlier with an unknown facility (-1): fix them once the facility exists ---- */
    UPDATE fd SET fd.FacilityKey = f.FacilityKey
    FROM gold.Fact_Discharges fd
    JOIN silver.HospitalDischarges d ON d.HospitalDischargesKey = CAST(fd.HospitalDischargesKey_NK AS INT)
    JOIN gold.Dim_Facility f         ON f.Facility_ID = CAST(d.PermanentFacilityId AS NVARCHAR(50))
    WHERE fd.FacilityKey = -1;
    DECLARE @rekeyed INT = @@ROWCOUNT;

    /* ---- cost transparency: small aggregate table, reloaded ---- */
    DELETE FROM gold.Fact_CostTransparency;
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

    /* ---- new facts that ended up with a missing dimension key (should be 0) ---- */
    SELECT @null_fk_rows = COUNT(*)
    FROM gold.Fact_Discharges
    WHERE DischargeKey > @fact_before
      AND (YearKey IS NULL OR PatientKey IS NULL OR AdmissionKey IS NULL OR PaymentKey IS NULL
           OR DiagnosisKey IS NULL OR ProcedureKey IS NULL OR AprDrgKey IS NULL OR AprMdcKey IS NULL
           OR SeverityKey IS NULL OR MedicalSurgicalKey IS NULL);

    COMMIT TRANSACTION;

    SET @rows_added = @rows;
    SET @keys_fixed = @rekeyed;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;

    PRINT CONCAT('gold: ', @rows_added, ' discharges added, ', @keys_fixed, ' facility keys fixed, ',
                 @null_fk_rows, ' new facts with a missing dimension key');
END;
GO

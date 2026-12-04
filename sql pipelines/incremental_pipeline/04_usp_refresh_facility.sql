USE [HealthCareAnalysis];
GO

/* ============================================================
   04_usp_refresh_facility.sql
   Rebuilds the cleaned facility + operator/cooperator reference data (silver) from the raw
   facility tables. Same logic as facility_information.sql, facility_organization.sql and
   bridge_facility cooperator & operator.sql - now one procedure and ONE transaction, so a
   failure can never leave the *_clean tables dropped. Run it only when the facility source
   data changes:  EXEC etl.usp_run_pipeline @refresh_facility = 1;
   ============================================================ */
CREATE OR ALTER PROCEDURE etl.usp_refresh_facility
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        BEGIN TRANSACTION;

        /* ---- facility information ---- */
        DROP TABLE IF EXISTS silver.facility_information_clean;

        ;WITH trimmed AS (
            SELECT
                NULLIF(LTRIM(RTRIM(Facility_ID)), '')                  AS Facility_ID,
                NULLIF(LTRIM(RTRIM(Facility_Name)), '')                AS Facility_Name,
                NULLIF(LTRIM(RTRIM(Short_Description)), '')            AS Short_Description,
                NULLIF(LTRIM(RTRIM(Description)), '')                  AS Description,
                Facility_Open_Date,

                CASE WHEN c.a2 = 'Expressway'
                     THEN NULLIF(LTRIM(RTRIM(Facility_Address_1)), '') + ' Expressway'
                     ELSE NULLIF(LTRIM(RTRIM(Facility_Address_1)), '')
                END                                                    AS Facility_Address_1,

                CASE WHEN c.a2 = 'Expressway'
                     THEN NULL
                     ELSE NULLIF(LTRIM(RTRIM(
                              REPLACE(REPLACE(' ' + c.a2 + ' ', ' FLR ', ' Floor '), ' FL ', ' Floor '))), '')
                END                                                    AS Facility_Address_2,

                UPPER(NULLIF(LTRIM(RTRIM(Facility_City)), ''))         AS Facility_City,
                NULLIF(LTRIM(RTRIM(Facility_State)), '')               AS Facility_State,
                NULLIF(LTRIM(RTRIM(Facility_Zip_Code)), '')            AS Facility_Zip_Code,
                Facility_Phone_Number,
                NULLIF(LTRIM(RTRIM(Facility_Fax_Number)), '')          AS Facility_Fax_Number,

                NULLIF(LTRIM(RTRIM(
                    CASE
                        WHEN a.p1 = 0 THEN Facility_Website
                        WHEN b.p2 > a.p1
                             THEN COALESCE(NULLIF(SUBSTRING(Facility_Website, a.p1 + 1, b.p2 - a.p1 - 1), ''),
                                           NULLIF(LEFT(Facility_Website, a.p1 - 1), ''))
                        ELSE COALESCE(NULLIF(SUBSTRING(Facility_Website, a.p1 + 1, LEN(Facility_Website)), ''),
                                      NULLIF(LEFT(Facility_Website, a.p1 - 1), ''))
                    END)), '')                                         AS Facility_Website,

                NULLIF(LTRIM(RTRIM(Facility_County_Code)), '')         AS Facility_County_Code,
                UPPER(NULLIF(LTRIM(RTRIM(Facility_County)), ''))       AS Facility_County,
                NULLIF(LTRIM(RTRIM(Regional_Office_ID)), '')           AS Regional_Office_ID,
                NULLIF(LTRIM(RTRIM(Regional_Office)), '')              AS Regional_Office,
                NULLIF(NULLIF(LTRIM(RTRIM(Main_Site_Name)), ''), 'NULL')        AS Main_Site_Name,
                NULLIF(NULLIF(LTRIM(RTRIM(Main_Site_Facility_ID)), ''), 'NULL') AS Main_Site_Facility_ID,
                NULLIF(LTRIM(RTRIM(Operating_Certificate_Number)), '') AS Operating_Certificate_Number,
                Facility_Latitude,
                Facility_Longitude,
                NULLIF(LTRIM(RTRIM(Facility_Location)), '')            AS Facility_Location
            FROM silver.facility_information
            CROSS APPLY (SELECT CHARINDEX('#', Facility_Website) AS p1) a
            CROSS APPLY (SELECT CHARINDEX('#', Facility_Website, a.p1 + 1) AS p2) b
            CROSS APPLY (SELECT LTRIM(RTRIM(Facility_Address_2)) COLLATE Latin1_General_CS_AS AS a2) c
        ),
        cleaned AS (
            SELECT
                Facility_ID,
                Facility_Name,
                Short_Description AS Facility_Type_Code,
                Description       AS Facility_Type,

                CASE
                    WHEN Description LIKE '%Extension Clinic%' OR Description LIKE '%Off-Campus%' THEN 'Extension Clinic'
                    WHEN Description LIKE '%Hospital%'                                            THEN 'Hospital'
                    WHEN Description LIKE '%Diagnostic and Treatment%'                            THEN 'D&T Center'
                    WHEN Description LIKE '%Home Care%' OR Description LIKE '%Home Health%'       THEN 'Home Care'
                    ELSE 'Other'
                END AS Facility_Category,

                CASE WHEN Facility_Open_Date <= '1901-01-01'
                      OR Facility_Open_Date > SYSDATETIME()
                     THEN NULL ELSE Facility_Open_Date END AS Facility_Open_Date,
                CASE WHEN Facility_Open_Date = '1901-01-01' THEN 1 ELSE 0 END AS Is_Open_Date_Missing,
                CASE WHEN Facility_Open_Date > '2021-12-31' THEN 1 ELSE 0 END AS Opened_After_Data_Period,

                Facility_Address_1,
                Facility_Address_2,
                Facility_City,
                Facility_State,

                CASE WHEN LEN(Facility_Zip_Code) >= 5
                      AND LEFT(Facility_Zip_Code, 5) NOT LIKE '%[^0-9]%'
                     THEN LEFT(Facility_Zip_Code, 5) END AS Facility_Zip_Code,

                CASE WHEN Facility_Phone_Number BETWEEN 2000000000 AND 9999999999
                     THEN CAST(CAST(Facility_Phone_Number AS BIGINT) AS VARCHAR(10)) END AS Facility_Phone_Number,

                NULLIF(
                    REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(Facility_Fax_Number,'-',''),' ',''),'(',''),')',''),'.',''),
                    '') AS Facility_Fax_Number,

                Facility_Website,
                Facility_County_Code,
                Facility_County,
                Regional_Office_ID,
                Regional_Office,
                Main_Site_Name,
                Main_Site_Facility_ID,
                Operating_Certificate_Number,

                CASE WHEN Facility_Latitude  BETWEEN 40.4 AND 45.1
                      AND Facility_Longitude BETWEEN -79.9 AND -71.7
                     THEN Facility_Latitude  END AS Facility_Latitude,
                CASE WHEN Facility_Latitude  BETWEEN 40.4 AND 45.1
                      AND Facility_Longitude BETWEEN -79.9 AND -71.7
                     THEN Facility_Longitude END AS Facility_Longitude,

                Facility_Location,

                ROW_NUMBER() OVER (PARTITION BY Facility_ID ORDER BY Facility_Open_Date DESC) AS rn
            FROM trimmed
            WHERE Facility_ID IS NOT NULL
        )
        SELECT
            Facility_ID, Facility_Name, Facility_Type_Code, Facility_Type, Facility_Category,
            Facility_Open_Date, Is_Open_Date_Missing, Opened_After_Data_Period,
            Facility_Address_1, Facility_Address_2, Facility_City, Facility_State, Facility_Zip_Code,
            Facility_Phone_Number, Facility_Fax_Number, Facility_Website,
            Facility_County_Code, Facility_County, Regional_Office_ID, Regional_Office,
            Main_Site_Name, Main_Site_Facility_ID, Operating_Certificate_Number,
            Facility_Latitude, Facility_Longitude, Facility_Location,
            CASE WHEN Facility_Latitude IS NULL OR Facility_Longitude IS NULL
                 THEN 1 ELSE 0 END AS Is_Location_Missing
        INTO silver.facility_information_clean
        FROM cleaned
        WHERE rn = 1;

        /* ---- facility organization (operator / cooperator) ---- */
        DROP TABLE IF EXISTS silver.facility_organization_clean;

        ;WITH trimmed AS (
            SELECT
                NULLIF(LTRIM(RTRIM(Facility_ID)), '') AS Facility_ID,

                -- Operator (collapse double spaces, blank -> NULL)
                NULLIF(REPLACE(LTRIM(RTRIM(Operator_Name)),      '  ', ' '), '') AS Operator_Name,
                NULLIF(REPLACE(LTRIM(RTRIM(Operator_Address_1)), '  ', ' '), '') AS Operator_Address_1,
                NULLIF(REPLACE(LTRIM(RTRIM(Operator_Address_2)), '  ', ' '), '') AS Operator_Address_2,
                UPPER(NULLIF(LTRIM(RTRIM(Operator_City)), ''))                  AS Operator_City,
                NULLIF(LTRIM(RTRIM(Operator_State)), '')                        AS Operator_State,
                NULLIF(LTRIM(RTRIM(Operator_Zip_Code)), '')                     AS Operator_Zip_Code,

                -- Cooperator
                NULLIF(REPLACE(LTRIM(RTRIM(Cooperator_Name)),      '  ', ' '), '') AS Cooperator_Name,
                NULLIF(REPLACE(LTRIM(RTRIM(Cooperator_Address)),   '  ', ' '), '') AS Cooperator_Address,
                NULLIF(REPLACE(LTRIM(RTRIM(Cooperator_Address_2)), '  ', ' '), '') AS Cooperator_Address_2,
                UPPER(NULLIF(LTRIM(RTRIM(Cooperator_City)), ''))                  AS Cooperator_City,
                NULLIF(LTRIM(RTRIM(Cooperator_State)), '')                        AS Cooperator_State,
                NULLIF(LTRIM(RTRIM(Cooperator_Zip_Code)), '')                     AS Cooperator_Zip_Code,

                NULLIF(LTRIM(RTRIM(Ownership_Type)), '') AS Ownership_Type
            FROM silver.facility_organization
        ),
        cleaned AS (
            SELECT
                Facility_ID,
                Operator_Name,
                Operator_Address_1,
                Operator_Address_2,
                Operator_City,
                Operator_State,

                -- keep as VARCHAR so leading zeros survive (e.g. 05401)
                CASE WHEN LEN(Operator_Zip_Code) >= 5
                      AND LEFT(Operator_Zip_Code, 5) NOT LIKE '%[^0-9]%'
                     THEN LEFT(Operator_Zip_Code, 5) END AS Operator_Zip_Code,

                Cooperator_Name,

                -- "Care of ..." lines: move them to Address_2, street goes to Address_1
                CASE WHEN Cooperator_Address LIKE 'Care of%' AND Cooperator_Address_2 IS NOT NULL
                     THEN Cooperator_Address_2 ELSE Cooperator_Address END AS Cooperator_Address,
                CASE WHEN Cooperator_Address LIKE 'Care of%' AND Cooperator_Address_2 IS NOT NULL
                     THEN Cooperator_Address   ELSE Cooperator_Address_2 END AS Cooperator_Address_2,

                Cooperator_City,

                -- State is a default value when there is no cooperator, so NULL it
                CASE WHEN Cooperator_Name IS NULL THEN NULL ELSE Cooperator_State END AS Cooperator_State,

                CASE WHEN LEN(Cooperator_Zip_Code) >= 5
                      AND LEFT(Cooperator_Zip_Code, 5) NOT LIKE '%[^0-9]%'
                     THEN LEFT(Cooperator_Zip_Code, 5) END AS Cooperator_Zip_Code,

                Ownership_Type,
                CASE WHEN Cooperator_Name IS NULL THEN 0 ELSE 1 END AS Has_Cooperator,

                -- remove exact duplicates only; keep one row per (facility, cooperator)
                ROW_NUMBER() OVER (
                    PARTITION BY Facility_ID, Operator_Name, Cooperator_Name
                    ORDER BY (SELECT NULL)
                ) AS rn
            FROM trimmed
            WHERE Facility_ID IS NOT NULL
        )
        SELECT
            Facility_ID,
            Operator_Name, Operator_Address_1, Operator_Address_2, Operator_City, Operator_State, Operator_Zip_Code,
            Cooperator_Name, Cooperator_Address, Cooperator_Address_2, Cooperator_City, Cooperator_State, Cooperator_Zip_Code,
            Ownership_Type, Has_Cooperator
        INTO silver.facility_organization_clean
        FROM cleaned
        WHERE rn = 1;

        /* ---- operator / cooperator dimensions + bridges (old keys are kept, new ones are added) ---- */
        IF OBJECT_ID('silver.dim_operator', 'U') IS NULL
            CREATE TABLE silver.dim_operator (Operator_Key BIGINT NOT NULL, Operator_Name NVARCHAR(4000) NULL, Operator_Address_1 NVARCHAR(4000) NULL, Operator_Address_2 NVARCHAR(4000) NULL, Operator_City NVARCHAR(4000) NULL, Operator_State NVARCHAR(4000) NULL, Operator_Zip_Code NVARCHAR(4000) NULL, Ownership_Type NVARCHAR(4000) NULL);
        IF OBJECT_ID('silver.dim_cooperator', 'U') IS NULL
            CREATE TABLE silver.dim_cooperator (Cooperator_Key BIGINT NOT NULL, Cooperator_Name NVARCHAR(4000) NULL, Cooperator_Address NVARCHAR(4000) NULL, Cooperator_Address_2 NVARCHAR(4000) NULL, Cooperator_City NVARCHAR(4000) NULL, Cooperator_State NVARCHAR(4000) NULL, Cooperator_Zip_Code NVARCHAR(4000) NULL);
        IF OBJECT_ID('silver.bridge_facility_operator', 'U') IS NULL
            CREATE TABLE silver.bridge_facility_operator (Facility_ID NVARCHAR(4000), Operator_Key BIGINT);
        IF OBJECT_ID('silver.bridge_facility_cooperator', 'U') IS NULL
            CREATE TABLE silver.bridge_facility_cooperator (Facility_ID NVARCHAR(4000), Cooperator_Key BIGINT);


        INSERT INTO silver.dim_operator (Operator_Key, Operator_Name, Operator_Address_1, Operator_Address_2, Operator_City, Operator_State, Operator_Zip_Code, Ownership_Type)
        SELECT
            (SELECT ISNULL(MAX(Operator_Key), 0) FROM silver.dim_operator)
              + ROW_NUMBER() OVER (ORDER BY Operator_Name, Operator_Address_1, Operator_Zip_Code, Ownership_Type),
            Operator_Name, Operator_Address_1, Operator_Address_2, Operator_City, Operator_State, Operator_Zip_Code, Ownership_Type
        FROM (
            SELECT Operator_Name, Operator_Address_1, Operator_Address_2, Operator_City, Operator_State, Operator_Zip_Code, Ownership_Type
            FROM silver.facility_organization_clean
            WHERE Operator_Name IS NOT NULL
            EXCEPT
            SELECT Operator_Name, Operator_Address_1, Operator_Address_2, Operator_City, Operator_State, Operator_Zip_Code, Ownership_Type
            FROM silver.dim_operator
        ) d;

        DELETE FROM silver.bridge_facility_operator;
        INSERT INTO silver.bridge_facility_operator (Facility_ID, Operator_Key)
        SELECT DISTINCT o.Facility_ID, d.Operator_Key
        FROM silver.facility_organization_clean o
        JOIN silver.dim_operator d
          ON  d.Operator_Name = o.Operator_Name
          AND ISNULL(d.Operator_Address_1, '') = ISNULL(o.Operator_Address_1, '')
          AND ISNULL(d.Operator_Address_2, '') = ISNULL(o.Operator_Address_2, '')
          AND ISNULL(d.Operator_City, '')      = ISNULL(o.Operator_City, '')
          AND ISNULL(d.Operator_State, '')     = ISNULL(o.Operator_State, '')
          AND ISNULL(d.Operator_Zip_Code, '')  = ISNULL(o.Operator_Zip_Code, '')
          AND ISNULL(d.Ownership_Type, '')     = ISNULL(o.Ownership_Type, '');


        INSERT INTO silver.dim_cooperator (Cooperator_Key, Cooperator_Name, Cooperator_Address, Cooperator_Address_2, Cooperator_City, Cooperator_State, Cooperator_Zip_Code)
        SELECT
            (SELECT ISNULL(MAX(Cooperator_Key), 0) FROM silver.dim_cooperator)
              + ROW_NUMBER() OVER (ORDER BY Cooperator_Name, Cooperator_Address, Cooperator_Zip_Code),
            Cooperator_Name, Cooperator_Address, Cooperator_Address_2, Cooperator_City, Cooperator_State, Cooperator_Zip_Code
        FROM (
            SELECT Cooperator_Name, Cooperator_Address, Cooperator_Address_2, Cooperator_City, Cooperator_State, Cooperator_Zip_Code
            FROM silver.facility_organization_clean
            WHERE Cooperator_Name IS NOT NULL
            EXCEPT
            SELECT Cooperator_Name, Cooperator_Address, Cooperator_Address_2, Cooperator_City, Cooperator_State, Cooperator_Zip_Code
            FROM silver.dim_cooperator
        ) d;

        DELETE FROM silver.bridge_facility_cooperator;
        INSERT INTO silver.bridge_facility_cooperator (Facility_ID, Cooperator_Key)
        SELECT DISTINCT o.Facility_ID, d.Cooperator_Key
        FROM silver.facility_organization_clean o
        JOIN silver.dim_cooperator d
          ON  d.Cooperator_Name = o.Cooperator_Name
          AND ISNULL(d.Cooperator_Address, '')   = ISNULL(o.Cooperator_Address, '')
          AND ISNULL(d.Cooperator_Address_2, '') = ISNULL(o.Cooperator_Address_2, '')
          AND ISNULL(d.Cooperator_City, '')      = ISNULL(o.Cooperator_City, '')
          AND ISNULL(d.Cooperator_State, '')     = ISNULL(o.Cooperator_State, '')
          AND ISNULL(d.Cooperator_Zip_Code, '')  = ISNULL(o.Cooperator_Zip_Code, '');

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;

    PRINT CONCAT('facility refresh: ',
                 (SELECT COUNT(*) FROM silver.facility_information_clean),  ' facilities, ',
                 (SELECT COUNT(*) FROM silver.dim_operator),                ' operators, ',
                 (SELECT COUNT(*) FROM silver.dim_cooperator),              ' cooperators');
END;
GO

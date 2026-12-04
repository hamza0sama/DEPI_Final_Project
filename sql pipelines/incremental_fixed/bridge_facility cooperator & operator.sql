-- [MODIFIED] No more DROP: old keys are kept, only new operators/cooperators are added.
USE HealthCareAnalysis;
GO
SET XACT_ABORT ON;      -- [ADDED]
-- [ADDED] create the tables only if they do not exist
IF OBJECT_ID('silver.dim_operator', 'U') IS NULL
    CREATE TABLE silver.dim_operator (Operator_Key BIGINT NOT NULL, Operator_Name NVARCHAR(4000) NULL, Operator_Address_1 NVARCHAR(4000) NULL, Operator_Address_2 NVARCHAR(4000) NULL, Operator_City NVARCHAR(4000) NULL, Operator_State NVARCHAR(4000) NULL, Operator_Zip_Code NVARCHAR(4000) NULL, Ownership_Type NVARCHAR(4000) NULL);
IF OBJECT_ID('silver.dim_cooperator', 'U') IS NULL
    CREATE TABLE silver.dim_cooperator (Cooperator_Key BIGINT NOT NULL, Cooperator_Name NVARCHAR(4000) NULL, Cooperator_Address NVARCHAR(4000) NULL, Cooperator_Address_2 NVARCHAR(4000) NULL, Cooperator_City NVARCHAR(4000) NULL, Cooperator_State NVARCHAR(4000) NULL, Cooperator_Zip_Code NVARCHAR(4000) NULL);
IF OBJECT_ID('silver.bridge_facility_operator', 'U') IS NULL
    CREATE TABLE silver.bridge_facility_operator (Facility_ID NVARCHAR(4000), Operator_Key BIGINT);
IF OBJECT_ID('silver.bridge_facility_cooperator', 'U') IS NULL
    CREATE TABLE silver.bridge_facility_cooperator (Facility_ID NVARCHAR(4000), Cooperator_Key BIGINT);

BEGIN TRANSACTION;      -- [ADDED]

-- [MODIFIED] was SELECT ... INTO silver.dim_operator (renumbered every key)
INSERT INTO silver.dim_operator (Operator_Key, Operator_Name, Operator_Address_1, Operator_Address_2, Operator_City, Operator_State, Operator_Zip_Code, Ownership_Type)
SELECT
    (SELECT ISNULL(MAX(Operator_Key), 0) FROM silver.dim_operator)        -- [ADDED] continue from last key
      + ROW_NUMBER() OVER (ORDER BY Operator_Name, Operator_Address_1, Operator_Zip_Code, Ownership_Type),
    Operator_Name, Operator_Address_1, Operator_Address_2, Operator_City, Operator_State, Operator_Zip_Code, Ownership_Type
FROM (
    SELECT Operator_Name, Operator_Address_1, Operator_Address_2, Operator_City, Operator_State, Operator_Zip_Code, Ownership_Type
    FROM silver.facility_organization_clean
    WHERE Operator_Name IS NOT NULL
    EXCEPT                                                   -- [MODIFIED] was DISTINCT; now new ones only
    SELECT Operator_Name, Operator_Address_1, Operator_Address_2, Operator_City, Operator_State, Operator_Zip_Code, Ownership_Type
    FROM silver.dim_operator
) d;

DELETE FROM silver.bridge_facility_operator;                -- [MODIFIED] was DROP TABLE
INSERT INTO silver.bridge_facility_operator (Facility_ID, Operator_Key)   -- [MODIFIED] was SELECT INTO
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

-- [MODIFIED] was SELECT ... INTO silver.dim_cooperator (renumbered every key)
INSERT INTO silver.dim_cooperator (Cooperator_Key, Cooperator_Name, Cooperator_Address, Cooperator_Address_2, Cooperator_City, Cooperator_State, Cooperator_Zip_Code)
SELECT
    (SELECT ISNULL(MAX(Cooperator_Key), 0) FROM silver.dim_cooperator)        -- [ADDED] continue from last key
      + ROW_NUMBER() OVER (ORDER BY Cooperator_Name, Cooperator_Address, Cooperator_Zip_Code),
    Cooperator_Name, Cooperator_Address, Cooperator_Address_2, Cooperator_City, Cooperator_State, Cooperator_Zip_Code
FROM (
    SELECT Cooperator_Name, Cooperator_Address, Cooperator_Address_2, Cooperator_City, Cooperator_State, Cooperator_Zip_Code
    FROM silver.facility_organization_clean
    WHERE Cooperator_Name IS NOT NULL
    EXCEPT                                                   -- [MODIFIED] was DISTINCT; now new ones only
    SELECT Cooperator_Name, Cooperator_Address, Cooperator_Address_2, Cooperator_City, Cooperator_State, Cooperator_Zip_Code
    FROM silver.dim_cooperator
) d;

DELETE FROM silver.bridge_facility_cooperator;                -- [MODIFIED] was DROP TABLE
INSERT INTO silver.bridge_facility_cooperator (Facility_ID, Cooperator_Key)   -- [MODIFIED] was SELECT INTO
SELECT DISTINCT o.Facility_ID, d.Cooperator_Key
FROM silver.facility_organization_clean o
JOIN silver.dim_cooperator d
  ON  d.Cooperator_Name = o.Cooperator_Name
  AND ISNULL(d.Cooperator_Address, '')   = ISNULL(o.Cooperator_Address, '')
  AND ISNULL(d.Cooperator_Address_2, '') = ISNULL(o.Cooperator_Address_2, '')
  AND ISNULL(d.Cooperator_City, '')      = ISNULL(o.Cooperator_City, '')
  AND ISNULL(d.Cooperator_State, '')     = ISNULL(o.Cooperator_State, '')
  AND ISNULL(d.Cooperator_Zip_Code, '')  = ISNULL(o.Cooperator_Zip_Code, '');

COMMIT TRANSACTION;     -- [ADDED]
GO

-- Checks
SELECT
    (SELECT COUNT(*) FROM silver.dim_operator)                      AS operators,
    (SELECT COUNT(*) FROM silver.bridge_facility_operator)          AS facility_operator_links,
    (SELECT COUNT(DISTINCT Facility_ID) FROM silver.bridge_facility_operator) AS facilities_with_operator,
    (SELECT COUNT(*) FROM silver.dim_cooperator)                    AS cooperators,
    (SELECT COUNT(*) FROM silver.bridge_facility_cooperator)        AS facility_cooperator_links;
GO
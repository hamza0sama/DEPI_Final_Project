USE [HealthCareAnalysis];
GO

/* ============================================================
   07_usp_run_pipeline.sql        THE ONE COMMAND

       EXEC etl.usp_run_pipeline @source_file = N'new_file.csv';   -- new encounters file is in staging.RawData
       EXEC etl.usp_run_pipeline @refresh_facility = 1;            -- facility / operator source data changed
       EXEC etl.usp_run_pipeline;                                  -- nothing new: just catch silver + gold up

   Order:  (facility refresh)  ->  bronze  ->  silver  ->  gold
   - Re-runnable / resumable: every step only does the work that is still pending, so after a
     failure you fix the cause and run the SAME command again.
   - One run at a time (application lock).
   - Every step is logged in etl.pipeline_log; a summary row is returned at the end.
   ============================================================ */
CREATE OR ALTER PROCEDURE etl.usp_log_step
    @run_id      UNIQUEIDENTIFIER,
    @step        NVARCHAR(30),
    @status      NVARCHAR(20),
    @started     DATETIME2,
    @source_file NVARCHAR(260)  = NULL,
    @rows        INT            = NULL,
    @message     NVARCHAR(2000) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    INSERT INTO etl.pipeline_log (run_id, step, status, source_file, rows_affected, started_at, finished_at, message)
    VALUES (@run_id, @step, @status, @source_file, @rows, @started, SYSDATETIME(), @message);
END;
GO

CREATE OR ALTER PROCEDURE etl.usp_run_pipeline
    @source_file      NVARCHAR(260) = NULL,   -- name of the file that is sitting in staging.RawData
    @refresh_facility BIT           = 0       -- 1 = rebuild facility / operator / cooperator reference data first
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @run_id UNIQUEIDENTIFIER = NEWID();
    DECLARE @lock   INT;
    DECLARE @step   NVARCHAR(30) = N'start';
    DECLARE @t      DATETIME2    = SYSDATETIME();
    DECLARE @msg    NVARCHAR(2000);
    DECLARE @staged INT,
            @bronze_rows INT = 0, @silver_rows INT = 0, @gold_rows INT = 0,
            @keys_fixed  INT = 0, @null_fk INT = 0,     @unknown_fac INT = 0;

    SET @source_file = NULLIF(LTRIM(RTRIM(@source_file)), N'');

    IF OBJECT_ID('etl.watermark', 'U') IS NULL
       OR OBJECT_ID('etl.pipeline_log', 'U') IS NULL
       OR OBJECT_ID('silver.HospitalDischarges', 'U') IS NULL
        THROW 50020, 'Setup has not been run - run 01_setup_once.sql first.', 1;

    EXEC @lock = sp_getapplock @Resource = N'etl.usp_run_pipeline', @LockMode = N'Exclusive',
                               @LockOwner = N'Session', @LockTimeout = 0;
    IF @lock < 0
        THROW 50030, 'Another pipeline run is already in progress.', 1;

    BEGIN TRY
        /* ---------- 1) facility reference data (only when asked) ---------- */
        SET @step = N'facility'; SET @t = SYSDATETIME();
        IF @refresh_facility = 1
        BEGIN
            EXEC etl.usp_refresh_facility;
            EXEC etl.usp_log_step @run_id = @run_id, @step = @step, @status = N'ok', @started = @t,
                                  @source_file = @source_file;
        END
        ELSE
        BEGIN
            EXEC etl.usp_log_step @run_id = @run_id, @step = @step, @status = N'skipped', @started = @t,
                                  @source_file = @source_file, @message = N'not requested';
        END;

        /* ---------- 2) staging -> bronze ---------- */
        SET @step = N'bronze'; SET @t = SYSDATETIME();
        SET @staged = (SELECT COUNT(*) FROM staging.RawData);

        IF @source_file IS NOT NULL AND @staged > 0
        BEGIN
            EXEC etl.usp_load_bronze @source_file = @source_file, @rows_loaded = @bronze_rows OUTPUT;
            EXEC etl.usp_log_step @run_id = @run_id, @step = @step, @status = N'ok', @started = @t,
                                  @source_file = @source_file, @rows = @bronze_rows;
        END
        ELSE IF @source_file IS NULL AND @staged > 0
        BEGIN
            THROW 50006, 'staging.RawData has rows but no @source_file was given - pass the name of the file.', 1;
        END
        ELSE IF @source_file IS NOT NULL AND EXISTS (SELECT 1 FROM etl.load_batch WHERE source_file = @source_file)
        BEGIN
            -- staging is empty and this file is already in bronze: an earlier run stopped after bronze, so just resume
            PRINT CONCAT('bronze: ', @source_file, ' is already loaded - resuming from silver.');
            EXEC etl.usp_log_step @run_id = @run_id, @step = @step, @status = N'skipped', @started = @t,
                                  @source_file = @source_file, @message = N'already loaded - resumed from silver';
        END
        ELSE IF @source_file IS NOT NULL
        BEGIN
            THROW 50002, 'staging.RawData is empty - load the file into it first.', 1;
        END
        ELSE
        BEGIN
            EXEC etl.usp_log_step @run_id = @run_id, @step = @step, @status = N'skipped', @started = @t,
                                  @message = N'no new file';
        END;

        /* ---------- 3) bronze -> silver (only rows newer than the watermark) ---------- */
        SET @step = N'silver'; SET @t = SYSDATETIME();
        EXEC etl.usp_load_silver @rows_inserted = @silver_rows OUTPUT;
        EXEC etl.usp_log_step @run_id = @run_id, @step = @step, @status = N'ok', @started = @t,
                              @source_file = @source_file, @rows = @silver_rows;

        /* ---------- 4) silver -> gold (only silver rows newer than gold) ---------- */
        SET @step = N'gold'; SET @t = SYSDATETIME();
        IF OBJECT_ID('gold.Fact_Discharges', 'U') IS NULL OR OBJECT_ID('gold.usp_load_gold', 'P') IS NULL
        BEGIN
            THROW 50021, 'bronze and silver are loaded, but gold is not built yet - run 05_gold_build_once.sql and 06_usp_load_gold.sql, then run this procedure again to finish.', 1;
        END;
        EXEC gold.usp_load_gold @rows_added = @gold_rows OUTPUT, @keys_fixed = @keys_fixed OUTPUT,
                                @null_fk_rows = @null_fk OUTPUT;
        EXEC etl.usp_log_step @run_id = @run_id, @step = @step, @status = N'ok', @started = @t,
                              @source_file = @source_file, @rows = @gold_rows;

        /* ---------- 5) summary ---------- */
        SET @step = N'summary'; SET @t = SYSDATETIME();
        SET @unknown_fac = (SELECT COUNT(*) FROM gold.Fact_Discharges WHERE FacilityKey = -1);
        SET @msg = CONCAT(N'bronze ', @bronze_rows, N' / silver ', @silver_rows, N' / gold ', @gold_rows,
                          N' rows added; ', @unknown_fac, N' facts with unknown facility; ',
                          @null_fk, N' new facts missing a dimension key');
        EXEC etl.usp_log_step @run_id = @run_id, @step = @step, @status = N'ok', @started = @t,
                              @source_file = @source_file, @message = @msg;

        EXEC sp_releaseapplock @Resource = N'etl.usp_run_pipeline', @LockOwner = N'Session';

        IF @null_fk > 0
            PRINT 'WARNING: some new gold facts have a missing dimension key - check them before using the data.';

        SELECT @run_id      AS run_id,
               @source_file AS source_file,
               @bronze_rows AS bronze_rows_loaded,
               @silver_rows AS silver_rows_added,
               @gold_rows   AS gold_rows_added,
               @keys_fixed  AS facility_keys_fixed,
               @unknown_fac AS facts_with_unknown_facility_total,
               @null_fk     AS new_facts_missing_a_dimension_key;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        SET @msg = LEFT(CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()), 2000);
        EXEC etl.usp_log_step @run_id = @run_id, @step = @step, @status = N'failed', @started = @t,
                              @source_file = @source_file, @message = @msg;
        EXEC sp_releaseapplock @Resource = N'etl.usp_run_pipeline', @LockOwner = N'Session';
        THROW;
    END CATCH;
END;
GO

# Incremental medallion pipeline - run order

```
 new file
    |  (you load it)
    v
 staging.RawData --> bronze.encounters --> silver.HospitalDischarges + silver dims --> gold star schema
                     etl.usp_load_bronze   etl.usp_load_silver                         gold.usp_load_gold
        \_______________________ all driven by  etl.usp_run_pipeline  _______________________/

 facility / operator / cooperator source data --> etl.usp_refresh_facility --> (picked up by gold.usp_load_gold)
 bronze.cost_transparency ------------------------> gold.Fact_CostTransparency (reloaded on every gold run)
```

## One-time setup (existing database) - run in this order
| # | File | What it does |
|---|------|--------------|
| 1 | `01_setup_once.sql` | schemas, staging/bronze/silver tables, `etl.*` tables, corrected views, registers the data loaded before today |
| 2 | `02_usp_load_bronze.sql` | creates `etl.usp_load_bronze` |
| 3 | `03_usp_load_silver.sql` | creates `etl.usp_load_silver` |
| 4 | `04_usp_refresh_facility.sql` | creates `etl.usp_refresh_facility` |
| 5 | `05_gold_build_once.sql` | builds the gold star schema (skips itself if gold is already built) |
| 6 | `06_usp_load_gold.sql` | creates `gold.usp_load_gold` |
| 7 | `07_usp_run_pipeline.sql` | creates `etl.usp_run_pipeline` |

Run `01` right after your last silver refresh: it sets the silver watermark to "everything currently in bronze".

## Every new data file
1. Load the file into `staging.RawData` (Import Wizard / BULK INSERT) - this is the only manual step.
2. `EXEC etl.usp_run_pipeline @source_file = N'the_real_file_name.csv';`

## When the facility / operator source data changes
`EXEC etl.usp_run_pipeline @refresh_facility = 1;`   (no file needed)

## If a run fails
Read the message, fix the cause, run the SAME command again. Each step does only the work still pending:
- failed in bronze  -> nothing was changed (it is one transaction); re-stage the file and run again.
- failed in silver  -> bronze is already loaded; staging is empty. Run the same command: it detects the file is in bronze and resumes at silver.
- failed in gold    -> same, resumes at gold.
`SELECT * FROM etl.pipeline_log ORDER BY log_id DESC;` shows every step of every run.

## Error codes
| Code | Meaning |
|------|---------|
| 50001 | `@source_file` missing / still `CHANGE_ME` |
| 50002 | `staging.RawData` is empty |
| 50003 | identical data (row count + checksum) already loaded under another file name |
| 50004 | a file with this name was already loaded |
| 50005 / 50040 / 50041 | row count mismatch between two layers - the step was rolled back |
| 50006 | staging has rows but no `@source_file` was passed |
| 50010 | silver was rebuilt (keys lower than gold) - empty `gold.Fact_Discharges` first |
| 50011 | bronze was truncated (ids lower than the silver watermark) |
| 50020 | `01_setup_once.sql` not run |
| 50021 | bronze + silver finished but gold is not built - run 05 and 06, then run the command again |
| 50030 | another run is in progress |

## What to check after each run
The summary row returned by `etl.usp_run_pipeline`:
- `facts_with_unknown_facility_total` - facts whose facility is not in the dimension. If this grows after a new file, the file uses
  historical facility IDs that are not mapped yet: add them to the `CASE` in `bronze.vw_encounters_corrected` (01_setup_once.sql) and re-run.
- `new_facts_missing_a_dimension_key` - should always be 0.

## Old files -> new files
| Old | Now |
|-----|-----|
| `Staging&Bronze.sql` | `01_setup_once.sql` (DDL) + `02_usp_load_bronze.sql` (the load; no more editing `@source_file` in the script) |
| `Added & corrected ... facility information diminsion.sql`, `... cost transparency diminsion.sql` | view definitions moved into `01_setup_once.sql`; the exploration queries and your notes are kept in `reference/` (not part of the run) |
| `sliver layer for encounters.sql` | `01_setup_once.sql` (tables) + `03_usp_load_silver.sql` |
| `facility_information.sql`, `facility_organization.sql`, `bridge_facility cooperator & operator.sql` | `04_usp_refresh_facility.sql` |
| `gold.sql` | `05_gold_build_once.sql` (unchanged apart from the header comment) |
| `gold_incremental.sql` | `06_usp_load_gold.sql` |
| `README_run_order.md` | this file; `07_usp_run_pipeline.sql` is the new entry point |

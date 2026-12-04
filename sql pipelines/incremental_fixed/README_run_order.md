# Incremental load - run order

## One-time setup (existing database)
1. `Staging&Bronze.sql`  - creates the `etl` objects, adds `bronze.encounters.source_file`. With `@source_file = 'CHANGE_ME'` it stops after setup (intended).
2. `facility_information.sql`, then `facility_organization.sql`
3. `Added & corrected facility information diminsion.sql` (creates `bronze.vw_encounters_corrected`), then `Added & corrected cost transparency diminsion.sql`
4. `sliver layer for encounters.sql`
5. `bridge_facility cooperator & operator.sql`
6. `gold.sql`  (safe to re-run: skips if gold is complete, rebuilds if a previous run failed halfway)
7. `gold_incremental.sql`  (creates `gold.usp_load_gold`; run once)

## Every new data file
1. Load the file into `staging.RawData`.
2. `Staging&Bronze.sql` with `@source_file` set to the real file name.
3. `sliver layer for encounters.sql`
4. `EXEC gold.usp_load_gold;`
(Re-run steps 2-3 of the one-time list + the bridge script only when the facility source data changes.)

## Guards you may hit
- 50001  @source_file not set
- 50002  staging.RawData is empty
- 50003  identical data already loaded under another file name
- 50010  silver was rebuilt (keys lower than gold) - empty gold.Fact_Discharges first

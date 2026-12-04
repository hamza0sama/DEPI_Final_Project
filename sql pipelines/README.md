# SQL pipelines

The warehouse lives in the SQL Server database `HealthCareAnalysis` and is built
in layers: `staging` -> `bronze` -> `silver` -> `gold`, with an `etl` schema for
the control tables. This folder holds three generations of the scripts. **Use
`incremental_pipeline/`.** The other two are kept as project history.

| Folder | Author | Approach | Use it when |
|---|---|---|---|
| `original/` | Team | Full reload: bronze is truncated and the layers are rebuilt on every run. | Reading how the warehouse was first built. |
| `incremental_fixed/` | Hamza | Incremental: bronze is appended (not truncated), silver reads only rows newer than a watermark, and each file is fingerprinted to block duplicate loads. Scripts are run by hand, in order. | Understanding how the incremental logic was introduced. |
| `incremental_pipeline/` | Mohamed Rashed | Final: stored procedures and a single entry point, `etl.usp_run_pipeline`, with logging, row-count checks, an application lock, and resumable runs. | Always, for real loads. |

## Final pipeline in one picture

```text
new file -> staging.RawData -> bronze.encounters -> silver.HospitalDischarges + dims -> gold star schema
            (you load it)      etl.usp_load_bronze   etl.usp_load_silver                gold.usp_load_gold
                        \_____________ all driven by etl.usp_run_pipeline _____________/
```

```sql
EXEC etl.usp_run_pipeline @source_file = N'new_file.csv';   -- a new file is in staging.RawData
EXEC etl.usp_run_pipeline @refresh_facility = 1;            -- facility / operator source data changed
```

Full run order, error codes, and the post-run checks are in
[`incremental_pipeline/README_run_order.md`](./incremental_pipeline/README_run_order.md).

## What the layers do

| Layer | Content |
|---|---|
| staging | `staging.RawData`: one file at a time, 38 text columns, emptied after the bronze load. |
| bronze | `bronze.encounters`: raw history with `bronze_id`, `load_date`, `source_file`. `bronze.vw_encounters_corrected` maps four old facility IDs (851, 325, 1153, 114) to current ones. |
| silver | `silver.HospitalDischarges` (typed and cleaned) and small dimensions for procedures, APR-DRG, APR-MDC, and severity. Cleaned facility, operator, and cooperator tables come from `etl.usp_refresh_facility`. |
| gold | `Fact_Discharges`, `Fact_CostTransparency`, 13 dimensions, and 2 bridge tables. Unknown facilities use key -1 and are re-pointed when the facility appears. |
| etl | `load_batch` (files loaded), `watermark` (silver progress), `pipeline_log` (every step of every run). |

## Note on the Power BI connection

The Power BI semantic model imports the gold tables, but it does not yet import
`gold.Fact_CostTransparency` and it removes `BirthWeight` from `Fact_Discharges`.
Both exist in the warehouse. See the README in the repository root.

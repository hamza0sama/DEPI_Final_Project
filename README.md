# CareLens

CareLens is our end-to-end healthcare data analysis project. We started with
public healthcare data and finished with a SQL Server data warehouse, an
incremental loading pipeline, a Power BI project with ten dashboard pages, and a
bonus machine-learning model for length of stay.

The project is based mainly on de-identified New York State SPARCS hospital
inpatient-discharge data for **2018-2021** (about 8.8 million discharges). It
lets us look at discharge volume, facilities, patient groups, diagnoses,
procedures, admission types, severity, length of stay, charges, and costs.

The dashboards are meant to show where demand is concentrated and which groups
may need further operational attention. They are not intended to provide
clinical diagnoses or prove that one factor causes another.

**Team skills dynamix** | DEPI Group ALX5_DAT3_S3 | Data Analytics - Professional Data Analyst

## Project at a glance

![CareLens project infographic](./CareLens%20Infographic/CareLens_Infographic.png)

One-slide summary of the whole project (16:9). PowerPoint version: [CareLens_Infographic.pptx](./CareLens%20Infographic/CareLens_Infographic.pptx).

## Team and contributions

| Member | Contribution |
|---|---|
| **Hamza** (team leader) | Guided the plan from A to Z and gave feedback to the whole team. Created the first project layout in the Git repository. Worked on the bronze layer with Mohamed Rashed. Created the Power BI semantic model, 2 dashboards, and the base of the presentation (current schema and the questions answered). Built the incremental SQL version. Built the bonus length-of-stay model and cleaned the data in Python for it. Merged everyone's work into the final repository. |
| **Mohamed Rashed** | Researched and found the data. Worked on the bronze layer with Hamza. Helped decide how the data is normalized and gave feedback on the silver layer. Wrote the READMEs and the data documentation, including the data dictionary. Organized the final project layout. Created 2 dashboards. Created the initial presentation plan. Collected each member's documentation to build the story. Built the final incremental SQL pipeline (`sql pipelines/incremental_pipeline`). |
| **Seif Elden** | Created the staging layer (the layer before bronze). Created 2 dashboards. |
| **Mohamed Abd El Qader** | Created the silver layer, the hardest layer because of the cleaning and transformations. It needed some fixes in bronze from Hamza and Mohamed Rashed. Created 2 dashboards. |
| **Taqey** | Created the gold layer (the final layer after silver) and finalized the warehouse. Created 2 dashboards. |

Everyone chose the unified dashboard style together, documented their own work,
communicated through a WhatsApp group, attended meetings on Discord, helped each
other, and delivered what was required. The project server was not fast enough
to allow more innovation and experimentation, so this is not the full potential
of the team.

## How we built it

```text
 yearly CSV files
      |
      v
 staging.RawData --> bronze.encounters --> silver.HospitalDischarges + silver dimensions --> gold star schema --> Power BI
   (Seif)            (Hamza + Rashed)       (Mohamed Abd El Qader)                           (Taqey)             (everyone)
```

### 1. Collecting the data

We extracted the healthcare data from public healthcare websites and collected
the related diagnosis and procedure reference files. The main source is the
New York State SPARCS de-identified inpatient-discharge dataset: four yearly
files (2018-2021) with 8,879,937 raw rows and 33 columns, which became 8,813,747
rows and 38 columns after the Python cleaning and feature work.

The source documentation and reference files are kept in the
[`Documentation`](./Documentation) folder. Note that this folder holds the
SPARCS 2022 and 2023 documents and the CCSR reference versions from the first
project deliverable; the data loaded in the warehouse covers 2018-2021 (see
`Documentation/look at me first.png` for the CCSR versions by year).

Useful links:

- [Cleaned hospital dataset on Kaggle](https://www.kaggle.com/datasets/hamzaosamaaboshady/cleaned-hospital-data)
- [Project documentation and reference files](./Documentation)

### 2. Building the SQL Server warehouse

We loaded and transformed the data in SQL Server (database `HealthCareAnalysis`)
using four layers plus an `etl` schema for control tables:

- **Staging:** one raw file at a time, every column stored as text, emptied after the file reaches bronze.
- **Bronze:** the permanent raw history. New files are appended, never truncated. Adds `bronze_id`, `load_date` and `source_file`, and a corrected view that maps four historical facility IDs to current ones.
- **Silver:** typed and cleaned data (money, stay lengths, codes, flags, blanks) plus small reference dimensions.
- **Gold:** the star schema used for analysis: `Fact_Discharges`, `Fact_CostTransparency`, 13 dimensions, and 2 bridge tables (facility to operator and cooperator).
- **etl:** `load_batch`, `watermark` and `pipeline_log`, used by the incremental pipeline.

### 3. The SQL pipeline

The SQL went through three versions, all kept in [`sql pipelines`](./sql%20pipelines):

| Folder | What it is |
|---|---|
| `original/` | First version. Full reload: bronze is emptied and the layers are rebuilt. |
| `incremental_fixed/` | Hamza's incremental version: append instead of truncate, a silver watermark, and a file fingerprint that blocks duplicate loads. Scripts are still run by hand in order. |
| `incremental_pipeline/` | **Final version (Mohamed Rashed).** Stored procedures and one entry point, `etl.usp_run_pipeline`, with logging, row-count checks, an application lock, and safe re-runs. |

For a new data file, load it into `staging.RawData` and run:

```sql
EXEC etl.usp_run_pipeline @source_file = N'new_file.csv';
```

See [`sql pipelines/README.md`](./sql%20pipelines/README.md) and
[`incremental_pipeline/README_run_order.md`](./sql%20pipelines/incremental_pipeline/README_run_order.md)
for the run order, error codes, and what to check after each run.

### 4. Creating the Power BI semantic model

Once the warehouse was ready, we created the Power BI semantic model. The main
table is `gold Fact_Discharges`, supported by dimensions for year, facility,
patient, admission, payment, diagnosis, procedure, APR-DRG, APR-MDC, severity,
and medical/surgical classification. Bridge tables connect facilities with
operators and cooperators.

The model contains 66 measures in nine folders (discharges, charges, costs,
average length of stay, cost per discharge, emergency admissions, procedures,
neonatal cases, mortality, severity, year-over-year changes, and more). It
covers **2018-2021**.

**Known gap:** the warehouse already contains `gold.Fact_CostTransparency` and
the `BirthWeight` column, but the Power BI model does not import the
transparency table and removes `BirthWeight` in the `Fact_Discharges` query.
No dashboard page covers price benchmarks or birth weight, so the dashboards do
not answer those questions. Adding them is the first next step.

### 5. Caching the Power BI data

After preparing the report, we cached the Power BI data so normal report use
would not rely heavily on repeated queries to the SQL Server. This also makes it
possible to open the project with the prepared local cache.

Download the [cached Power BI data](https://drive.google.com/file/d/17H5wqwc400MtDpuaVxZaofOPiPtxf5iE/view?usp=sharing)
and extract it into:

```text
power BI/CareLens_Power_BI_Project (3)/Final Project.SemanticModel/.pbi/
```

### 6. The dashboards

The final Power BI project contains ten connected pages, all in the same
unified style (title bar with the decision question, a row of page buttons, KPI
cards, charts, and a filter panel on the right; teal for volume, navy for costs,
pale slate for charges, amber for length of stay). The Year and County filters
are synced across all ten pages, and each page adds one filter of its own:

1. Executive Overview
2. Cost and Charges
3. Length of Stay and Admission
4. Patient Demographics and Payment
5. Diagnosis and Procedure
6. Severity and Clinical Complexity
7. Facility and Geography
8. Ownership and Operators
9. Neonatal Care
10. Trends and Forecasting

Screenshots of all ten pages are in
[`screenshots for the actual power bi dashboards`](./screenshots%20for%20the%20actual%20power%20bi%20dashboards)
and on slides 11-20 of the storytelling deck.

Open the main project file in Power BI Desktop:

[Final Project.pbip](./power%20BI/CareLens_Power_BI_Project%20%283%29/Final%20Project.pbip)

## Python bonus analysis

The Python notebooks are a bonus addition to the main warehouse and Power BI
solution. They clean the data for this specific use case and investigate whether
length of stay can be predicted. They cover:

- data cleaning and validation;
- feature engineering;
- exploratory length-of-stay analysis;
- model training and evaluation using scikit-learn and LightGBM.

Run the notebooks in this order:

1. [Cleaning.ipynb](./Python/Cleaning.ipynb)
2. [Feature Engineering.ipynb](./Python/Feature%20Engineering.ipynb)
3. [Length of stay.ipynb](./Python/Length%20of%20stay.ipynb)

**Result (88,138 held-out rows):** LightGBM reaches a mean absolute error of
2.62 days, a median absolute error of 1.06 days, and R-squared of 0.41. A simple
baseline (median stay by age group) gets 3.57 days, 2.0 days, and R-squared of
about -0.06. The model uses discharge-time information (APR-DRG, severity), so it
is a planning and analysis aid, not an admission-time predictor.

The notebooks read the raw yearly SPARCS CSV files from a local `Data/` folder
and then `cleaned_hospital_data.csv`, which is also available on Kaggle (link
above). Neither is stored in this repository.

### Python requirements

- Python 3.12 or a compatible version
- Jupyter Notebook, JupyterLab, or the VS Code Jupyter extension
- `pandas`, `numpy`, `matplotlib`, `scikit-learn`, `lightgbm`
- `pyarrow` (the notebooks write Parquet files)

The notebooks may generate intermediate CSV and Parquet files locally. These
files are derived analysis artifacts and are not required to open the Power BI
project.

## Repository structure

```text
.
|-- Documentation/                  # SPARCS and CCSR reference files, data source lists
|-- CareLens Infographic/           # One-slide project infographic (PNG and PPTX)
|-- Plan & presentation/
|   |-- new/                        # Final storytelling decks and scripts (English and Arabic)
|   `-- old/                        # Earlier data story and dashboard build guide
|-- Python/                         # Cleaning, feature engineering, length-of-stay model
|-- power BI/
|   `-- CareLens_Power_BI_Project (3)/   # Main Power BI project (ten pages)
|-- screenshots for the actual power bi dashboards/   # One screenshot per dashboard page
|-- sql pipelines/
|   |-- original/                   # Version 1: full reload
|   |-- incremental_fixed/          # Version 2: incremental, run by hand
|   `-- incremental_pipeline/       # Version 3: final, one command
`-- README.md
```

## How to use the project

1. Install Power BI Desktop.
2. Download and extract the cached Power BI data into the path above.
3. Open `Final Project.pbip` in Power BI Desktop.
4. Explore the ten dashboard pages and their filters.
5. Optionally install Python and Jupyter to run the length-of-stay notebooks.

The warehouse and source data are already prepared on the project server; no
local SQL Server setup is required for reviewing the Power BI report. To rebuild
or extend the warehouse, follow the SQL run order linked above.

## Documentation

The final presentation material is in [`Plan & presentation/new`](./Plan%20%26%20presentation/new).
It is built on the ten dashboard pages: every dashboard number in it is read
from the Power BI report.

- Project infographic, one slide: [PNG](./CareLens%20Infographic/CareLens_Infographic.png) | [PPTX](./CareLens%20Infographic/CareLens_Infographic.pptx)
- Storytelling deck, 23 slides (English): [CareLens Storytelling Deck (English) (1).pptx](./Plan%20%26%20presentation/new/CareLens%20Storytelling%20Deck%20%28English%29%20%281%29.pptx)
- Storytelling script, 25 minutes, speaker by speaker (English): [docx](./Plan%20%26%20presentation/new/CareLens%20Storytelling%20Script%20%28English%29.docx) | [pdf](./Plan%20%26%20presentation/new/CareLens%20Storytelling%20Script%20%28English%29.pdf)
- Arabic deck: `CareLens عرض الحكاية (عربي) (1).pptx` (editable) and `CareLens عرض الحكاية (عربي).pptx` (image-only)
- Arabic script: `CareLens سكريبت الحكاية (عربي).docx` and `.pdf`
- Earlier material: [data story](./Plan%20%26%20presentation/old/CareLens_Data_Story_and_Presentation.md) and [dashboard build guide](./Plan%20%26%20presentation/old/CareLens_Power_BI_Dashboard_Build_Guide.md) in `Plan & presentation/old`
- [SQL pipelines](./sql%20pipelines/README.md)
- [Documentation and reference files](./Documentation)

## Data use

The project uses de-identified healthcare data for analytical and educational
purposes. Do not commit credentials, private extracts, or other sensitive
information. Confirm the applicable terms for the original datasets and
reference files before redistributing derived data.

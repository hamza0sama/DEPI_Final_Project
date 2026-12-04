# CareLens: Data Story and 25-Minute Storytelling Plan

## 1. The big picture

> **Companion files.** `CareLens_Storytelling.pptx` is the slide deck (24 slides, speaker notes included) and `CareLens_Storytelling_Script.md` is the word-by-word script with timings. This document is the plan behind both: the story logic, the evidence boundaries, and who says what.

CareLens should not be presented as ten unrelated dashboards. It should be presented as one operational story about **where hospital demand comes from, which patients and clinical groups create the greatest pressure, how that pressure affects capacity and cost, and where managers should focus resources**.

The recommended narrative is:

> **Healthcare demand is not evenly distributed.** It is concentrated in particular years, places, patient groups, admission pathways, diagnoses, procedures, and severity levels. Those concentrations create different operational burdens: some cases consume beds because they stay longer, some consume clinical capacity because they are more severe, and some create financial pressure because charges and costs diverge. CareLens connects these views so administrators can move from "what happened?" to "where should we investigate or allocate resources?".

The presentation should move through five questions:

1. **What is the overall system load?**  
   How many discharges occurred, how did volume change, and what happened to average LOS and financial totals?
2. **Where is the load concentrated?**  
   Which facilities, counties, regions, facility types, and ownership groups carry the most activity and cost?
3. **Who and what drives the load?**  
   Which age, demographic, payment, diagnosis, procedure, MDC, APR-DRG, and medical/surgical groups dominate?
4. **Which cases create the greatest pressure?**  
   How do severity, risk of mortality, emergency admission, LOS, neonatal status, and cost interact?
5. **What should decision-makers do next?**  
   Use the dashboards to identify capacity priorities, high-cost/high-LOS cohorts, geographic gaps, and data-quality or pricing questions for follow-up.

This framing keeps the team from claiming that the dashboards prove clinical causality. They show **associations and operational patterns** in de-identified inpatient discharge data.

## 2. Scope and evidence boundaries

The source material identifies the data as New York SPARCS de-identified inpatient discharges. The planning documents say 2022 and 2023, but the refreshed model holds four years, 2018-2021, so use the years and values from the refresh. The PBIP semantic model contains:

- One main fact table: `gold Fact_Discharges`.
- Dimensions for year, facility, patient, admission, payment, diagnosis, procedure, APR-DRG, APR-MDC, severity, and medical/surgical classification.
- Operator and cooperator dimensions connected to facilities through bridge tables.
- Financial fields: `TotalCharges`, `TotalCosts`, `CostToChargeRatio`, and `CostChargeDifference`.
- Operational fields: `LengthOfStay`, `HasProcedure`, `HasSecondaryInsurance`, `IsNeonate`, and admission/disposition fields.

The presentation should use exact values from the refreshed Power BI model. Do not invent headline numbers from the plan document; the project files hold the model and report definitions, not final numbers.

### Where the build stands

All ten pages are built, on a 1280x720 canvas with the same layout: a header with the decision question, a left filter rail (Year, Facility type, County plus one page-specific slicer), a KPI row, two rows of charts, and a footer. The model has 66 measures in nine folders. Pages 8 and 9 are the two partial ones.

### Current model gaps that must be disclosed

1. **Cost transparency is in the warehouse but not in the Power BI model.**  
   `gold.Fact_CostTransparency` exists in SQL Server, but the semantic model does not import it. Dashboard 8 can use operator, cooperator, facility, and discharge financial fields, but its mean-versus-median transparency questions require that table to be added to the model.
2. **Birth weight is in the warehouse but removed from the Power BI query.**  
   `gold.Fact_Discharges` carries `BirthWeight`, but the Power Query expression for `gold Fact_Discharges` removes it, so no `BirthWeight` column is exposed. Dashboard 9 can analyze `IsNeonate`, but birth-weight bands and birth-weight-versus-cost/LOS questions require restoring the column in the query and refreshing.
3. **Some discharges have no facility record.**  
   They fall into a blank regional-office group and are left out of facility rankings. A card on the facility page, `Unmapped Facility Discharges`, counts them. Say so whenever facility or regional numbers are shown, because those totals will not add up to the system total.
4. **The model uses imported data from SQL Server.**  
   Each contributor should refresh the model before validating numbers and should use the shared model rather than separate extracts.
5. **Operator counts double count.**  
   A facility with two operators appears under each, so operator rows do not sum to the total. Facility, operator and cooperator counts only include facilities that have discharges.

These are not presentation failures; they are important data-product findings. The team should say that CareLens first establishes a reliable operational baseline, then identifies the two model extensions needed for full scope. Both pieces already exist in the warehouse, so closing the gap is a Power BI task, not a data task.

## 3. How the ten dashboards form one story

| Story stage | Dashboard | Owner | Contribution to the story |
|---|---|---|---|
| Establish the baseline | 1. Executive Overview | Hamza | Defines system scale, volume, cost, LOS, emergency/procedure/neonatal shares, and the five highest-volume facilities. |
| Explain financial pressure | 2. Cost and Charges | Hamza | Shows where charges, costs, mark-ups, and cost-per-case differences are concentrated. |
| Explain flow and capacity | 3. Length of Stay and Admission | Seif Elden | Connects admission pathway, disposition, mortality share, LOS, and cost pressure. |
| Explain the population and payer context | 4. Patient Demographics and Payment | Seif Elden | Shows who uses the system, where patients come from, and how payment mix differs across groups. |
| Identify demand drivers | 5. Diagnosis and Procedure | Mohamed Rashed | Converts overall volume into the main conditions and procedures driving demand, cost, and LOS. |
| Identify clinical complexity | 6. Severity and Clinical Complexity | Mohamed Rashed | Explains why some cohorts consume more resources and distinguishes medical from surgical burden. |
| Locate the operational hotspots | 7. Facility and Geography | Mohamed Abd El Qader | Maps the burden and highlights counties, regions, facility types, and facility-level outliers. |
| Add ownership and benchmark context | 8. Ownership and Operators | Mohamed Abd El Qader | Compares ownership and operator context on volume, cost and stay. The price-variation view is not built because the table is missing, and the page says so. |
| Tell the vulnerable-population story | 9. Neonatal Care | Taqey | Shows neonatal volume, outcomes, cost, severity, and payer context; the birth-weight views are not built because the field is missing, and the page says so. |
| Close with change and action | 10. Trends and Forecasting | Taqey | Shows year-over-year movement, mix changes, facility/diagnosis growth, and scenario cards for the next period (flat, and latest growth repeated). |

### Linking the dashboards: the handover map

Each dashboard ends by handing the audience a question that the next dashboard answers. The table shows what is handed over at every link, who says it, and what carries across on screen. The spoken bridge lines are in the storytelling script, at the end of each speaker block.

| Link | Speaker | What the audience has just seen | Question handed to the next page | What carries across |
|---|---|---|---|---|
| Opening to 1 | Hamza | The decision problem and the five questions | How large is the inpatient system? | The five questions from section 1 act as the agenda for the whole talk. |
| 1 to 2 | Hamza | Scale: discharges, charges, costs, average LOS, year comparison | How much of that scale is money, and is a charge the same as a cost? | Same Year selection. The charges and costs totals on page 1 become the cards on page 2. |
| 2 to 3 | Hamza to Seif Elden | Charges versus costs, and where the gap and the cost per case are highest | Is the cost pressure about price, or about how long patients occupy beds? | Average cost per discharge on page 2 links to the LOS-versus-cost view on page 3. |
| 3 to 4 | Seif Elden | Admission pathways, LOS bands, dispositions and the long-stay groups | Who are the patients behind these flows, and who pays for their care? | Admission type on page 3 becomes age group and primary payer on page 4. |
| 4 to 5 | Seif Elden to Mohamed Rashed | Who uses the system, where they come from and how payer mix differs | Which conditions and procedures sit behind these volumes? | Age group appears on pages 4 and 5 but is not synced, so set it again on page 5 if it was filtered. |
| 5 to 6 | Mohamed Rashed | Top diagnoses and procedures by volume, total cost and cost per case | Why do some cohorts use more resources: what clinical complexity is behind it? | The total-cost decomposition tree on page 5 leads to cost and LOS by severity on page 6. |
| 6 to 7 | Mohamed Rashed to Mohamed Abd El Qader | The severity gradient, risk of mortality, top APR-DRGs and MDCs, medical versus surgical | Where is this burden located? | Severity mix on page 6 becomes "busy versus high-burden" sites on page 7. |
| 7 to 8 | Mohamed Abd El Qader | Hotspots by county, region and facility, plus the data-quality cards | Do ownership and operator context help explain the differences between sites? | Facility type and county filters stay on. The facility list on page 7 leads to operators and ownership on page 8. |
| 8 to 9 | Mohamed Abd El Qader to Taqey | Operator and ownership comparisons; the price benchmark is not built | Is there a small, high-intensity cohort that the all-discharge averages hide? | Same Year, Facility type and County filters. Facility concentration on page 7 leads to neonatal facility concentration on page 9. |
| 9 to 10 | Taqey | The neonatal cohort: volume, LOS, cost, severity and payer mix | How stable are these patterns over time, and what should we plan for? | Clear the Year slicer first, so the trend charts on page 10 show all four years. |
| 10 to synthesis | Taqey to Hamza or the team | Year-over-year change and the scenario cards | What do the ten pages tell us together, and what should we do? | Return to page 1 with the filters cleared, so the headline numbers can be restated. |

#### How the filter context carries from page to page

- The **Year**, **Facility type** and **County** slicers are synced across all ten pages. Set them once on page 1 and the next page opens with the same selection. **Regional office** is synced on pages 1, 7 and 10 only.
- The page-specific slicers (payment type, admission type, age group, medical/surgical, ownership type, severity) are not synced. Reset them when you move on if the next page looks unexpectedly filtered.
- The pages sit in story order in the report, 1 to 10, so the tabs can be clicked left to right. The report has no navigation buttons.
- Start the walkthrough with Year, Facility type and County cleared. Change them only on purpose, and say out loud when you do.

## 4. The 25-minute storytelling sequence

The talk follows the data, not the dashboard numbers. It starts with the question, walks the pipeline layer by layer (each layer told by the person who built it), then tours the ten dashboards, and closes with the bonus model and the honest limits. A small tracker at the bottom of each slide (Data, Staging, Bronze, Silver, Gold, BI) shows where the audience is in the pipeline.

| Time | Slides | Speaker | Chapter | Main message |
|---|---|---|---|---|
| 0:00-2:30 | 1-4 | Hamza | Opening | The question, the pipeline map, the team. Decision support, not diagnosis. |
| 2:30-5:00 | 5-6 | Mohamed Rashed | The data | NY SPARCS, 2018-2021, 8.9M raw rows to 8.8M cleaned. Documentation makes data trustworthy. |
| 5:00-6:30 | 7 | Seif Elden | Staging | Land the file exactly as it arrives, all text, one file at a time. |
| 6:30-8:00 | 8 | Hamza, then Mohamed Rashed | Bronze | Keep raw history. Four old facility IDs corrected in a view. |
| 8:00-10:30 | 9-10 | Mohamed Abd El Qader | Silver | The hardest layer: types, codes, blanks, flags, reference tables. |
| 10:30-12:30 | 11-12 | Taqey | Gold | Star schema; keys, indexes, no lost facts, sanity checks. |
| 12:30-14:30 | 13-14 | Hamza, then Mohamed Rashed | SQL pipeline | From full reload, to incremental (Hamza), to one command (Rashed). |
| 14:30-16:00 | 15-16 | Hamza, then Seif Elden | Power BI model and style | One model, 66 measures; one look for ten pages. |
| 16:00-21:50 | 17-21 | Hamza, Seif, Rashed, Abd El Qader, Taqey | Dashboard tour (live demo) | Ten pages, two per person, in the story order of section 3. |
| 21:50-23:00 | 22 | Hamza | Bonus model | LightGBM predicts length of stay: 2.62 vs 3.57 days mean error. |
| 23:00-25:00 | 23-24 | Hamza, then everyone | Limits and close | Honest limits, next steps, one sentence from each member. |

### Dashboard tour rules (16:00-21:50)

- About 70 seconds per speaker, two pages each, in dashboard order 1 to 10.
- Open every page by reading its decision question from the page header, then point at two visuals, then say one story fact.
- Each block ends with a handover line that names the next speaker. The question handed over at every link is in the handover map in section 3.
- Start with Year, Facility type and County cleared, and say out loud when a filter is changed. Clear the Year slicer before page 10.
- Keep screenshots of all ten pages as a backup if the live report is slow.

### Story facts used in the tour

These come from the cleaned Python dataset (8,813,747 rows). Confirm them against the Power BI cards before presenting; if a card differs, say the card's number.

| Page | Fact | Basis |
|---|---|---|
| 1 | 2020 volume fell about 12% versus 2019 (2,032,994 vs 2,321,721) | Rows per discharge year |
| 2 | Cost exceeds charge in about 1.4% of rows (127,140) | Costs greater than charges check |
| 3 | About 65% of discharges are emergency admissions | Share by type of admission |
| 5 | About 71% of discharges include a procedure | Has-procedure flag |
| 9 | Liveborn is the most common single diagnosis | Diagnosis counts |

## 5. Who tells which part

Every member tells the chapter they built and presents the two dashboards they created.

### Hamza (team leader): opening, bronze, pipeline v2, model, dashboards 1-2, bonus model, close

Guided the plan from A to Z, created the first repository layout, worked on bronze, created the semantic model and two dashboards, built the incremental SQL version and the bonus length-of-stay model, and merged the final repository. About 8 minutes of speaking time.

- Dashboards 1-2 ("Scale and money"): how large is the system, and how much is charged versus what it costs. Handover to Seif: *now we know the size and the money; who are the patients and how long do they stay?*
- Must say: charges are list prices, not revenue; ratio differences are not evidence of poor performance.

### Mohamed Rashed: data, documentation, bronze, final pipeline, dashboards 5-6

Found the data, worked on bronze with Hamza, planned the normalization and gave feedback on silver, wrote the READMEs and the data dictionary, organized the final layout, created two dashboards, wrote the initial presentation plan, collected everyone's documentation, and built the final incremental pipeline. About 5.5 minutes.

- Dashboards 5-6 ("Demand drivers and complexity"): which diagnoses and procedures drive demand, cost and stay; how severity and risk change cost and LOS. Distinguish high volume, high resource burden, and high average intensity.
- Handover to Mohamed Abd El Qader: *we know what creates the burden; where is it?*

### Seif Elden: staging, unified style, dashboards 3-4

Created the staging layer, helped choose the unified dashboard style, and created two dashboards. About 4 minutes.

- Dashboards 3-4 ("Flow and population"): admission pathways, stay bands, dispositions, then who the patients are and who pays. Present race, ethnicity and payment as descriptions, never as causes of cost.
- Handover to Rashed: *we know who the patients are; what are they treated for?*

### Mohamed Abd El Qader: silver, dashboards 7-8

Created the silver layer, the hardest layer because of the cleaning and transformations, which needed fixes in bronze from Hamza and Rashed. Created two dashboards. About 4 minutes.

- Dashboards 7-8 ("Where and under what operating context"): hotspots by county, region, facility type and facility; ownership and operators. Operator rows do not sum to the total. Say that the price benchmark is not shown.
- Handover to Taqey: *averages across everyone can hide a small, high-intensity group; let us isolate one.*

### Taqey: gold, dashboards 9-10

Created the gold layer, finalized the warehouse, and created two dashboards. About 3.5 minutes.

- Dashboards 9-10 ("Priority cohort and change"): neonatal care as a small, high-intensity group, then year-over-year change and scenario cards. Say that birth weight is not shown, and that the scenarios are not forecasts (four years, 2020 inside the pandemic dip).
- Handover to Hamza: *one more thing we built beyond the dashboards.*

### Whole team

Everyone took part in the WhatsApp group, attended the Discord meetings, helped each other, documented their own work, and delivered what was required. The project server was not fast enough to allow more innovation and experimentation, so this is not the full potential of the team. Say this once, in the limits slide.

## 6. Final synthesis: how to turn dashboard results into a conclusion

At the end, select findings using this template:

1. **Scale:** "The system recorded `[X]` discharges, with volume changing by `[Y]%` between the available years."
2. **Concentration:** "The top `[N]` facilities/counties represented `[Z]%` of discharges or `[Z]%` of cost."
3. **Capacity:** "The highest LOS or bed-day pressure was associated with `[cohort]`, not necessarily the highest-volume group."
4. **Clinical intensity:** "`[severity/DRG/MDC]` had the strongest average cost/LOS signal."
5. **Equity/context:** "The distribution by `[age/geography/payment/demographic]` suggests `[operational implication]`; it is descriptive and needs stakeholder validation."
6. **Action:** "The first practical follow-up is `[capacity / case-management / facility review / data-quality / price benchmark]` for `[specific cohort or site]`."

The conclusion should contain no more than three main recommendations:

- **Capacity:** plan staffing, beds, discharge coordination, or specialty capability around the largest long-stay/high-severity cohorts.
- **Performance review:** investigate facilities that are high-cost or high-LOS after controlling the comparison as much as the model allows.
- **Data/product improvement:** add `Fact_CostTransparency`, restore `BirthWeight`, and validate the model with domain owners before making financial or clinical decisions.

## 7. Presentation quality rules

- Use the same Year, Facility Type, Facility County, and Facility slicer behavior on every page where applicable.
- Open every page by reading its decision question aloud, and close it with the handover line from the storytelling script, so each dashboard visibly hands over to the next.
- Do not change the synced slicers between pages without saying so. Clear the Year slicer before the trend page.
- Every page should have one sentence at the top stating the decision question.
- Keep each page to a few purposeful visuals. The built pages run to about six to eight charts and tables beside the slicer rail, and several planned charts were folded into tooltips or dropped.
- Use the same colors throughout: volume teal, costs navy, charges slate, LOS amber, neonatal violet.
- Put units in titles: currency, days, percentage, or discharge count.
- Rank only groups with at least 100 discharges (the `Ranked ...` measures do this) before calling a facility or diagnosis an outlier. Scatter plots only use sites with 1,000+ discharges.
- Use tooltips to show count, average cost, average LOS, and share together.
- Never infer clinical quality, mortality causation, profitability, or patient-level behavior from these aggregate, de-identified data alone.


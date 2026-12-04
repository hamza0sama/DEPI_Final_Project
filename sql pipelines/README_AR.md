# الـ SQL pipelines

الـ warehouse موجود في قاعدة بيانات SQL Server اسمها `HealthCareAnalysis`، ومتبني
بطبقات: `staging` -> `bronze` -> `silver` -> `gold`، مع schema اسمه `etl` لجداول التحكم.
الفولدر ده فيه تلات أجيال من السكريبتات. **استخدم `incremental_pipeline/`.** الاتنين
التانيين محتفظين بيهم كتاريخ للمشروع.

| الفولدر | المؤلف | الأسلوب | تستخدمه إمتى |
|---|---|---|---|
| `original/` | الفريق | تحميل كامل: الـ bronze بيتفضى والطبقات بتتبني من الأول في كل تشغيل. | لو عايز تقرا إزاي الـ warehouse اتبنى أول مرة. |
| `incremental_fixed/` | حمزة | تدريجي: الـ bronze بيتضاف عليه (مش بيتفضى)، والـ silver بيقرا الصفوف الأحدث من الـ watermark بس، وكل ملف ليه بصمة تمنع التحميل المكرر. السكريبتات بتتشغل بإيد بالترتيب. | لو عايز تفهم إزاي منطق التدريجي اتعمل. |
| `incremental_pipeline/` | محمد راشد | النهائي: Stored procedures ونقطة دخول واحدة، `etl.usp_run_pipeline`، مع logging وفحص عدد الصفوف وlock للتطبيق وتشغيل ممكن يكمّل بعد الفشل. | دايمًا، في أي تحميل حقيقي. |

## الـ pipeline النهائي في صورة واحدة

```text
ملف جديد -> staging.RawData -> bronze.encounters -> silver.HospitalDischarges + dims -> gold star schema
            (إنت بتحمّله)      etl.usp_load_bronze   etl.usp_load_silver                gold.usp_load_gold
                        \_____________ كله بيتشغّل من etl.usp_run_pipeline _____________/
```

```sql
EXEC etl.usp_run_pipeline @source_file = N'new_file.csv';   -- ملف جديد في staging.RawData
EXEC etl.usp_run_pipeline @refresh_facility = 1;            -- بيانات المستشفيات / المشغّلين اتغيّرت
```

ترتيب التشغيل الكامل وأكواد الأخطاء والفحوصات بعد التشغيل موجودة في
[`incremental_pipeline/README_run_order.md`](./incremental_pipeline/README_run_order.md).

## كل طبقة بتعمل إيه

| الطبقة | المحتوى |
|---|---|
| staging | `staging.RawData`: ملف واحد في المرة، 38 عمود نص، وبيتفضى بعد تحميل bronze. |
| bronze | `bronze.encounters`: التاريخ الخام مع `bronze_id` و`load_date` و`source_file`. الـ `bronze.vw_encounters_corrected` بيحوّل 4 IDs قديمة (851 و325 و1153 و114) لـ IDs حالية. |
| silver | `silver.HospitalDischarges` (بأنواع حقيقية ومتنضّف) وdimensions صغيرة للإجراءات وAPR-DRG وAPR-MDC والشدة. جداول المستشفيات والمشغّلين والمتعاونين النضيفة بتيجي من `etl.usp_refresh_facility`. |
| gold | `Fact_Discharges` و`Fact_CostTransparency` و13 dimension وجدولين bridge. المستشفى المجهولة ليها مفتاح -1 وبتتنقل للمستشفى الحقيقية لما تظهر. |
| etl | `load_batch` (الملفات اللي اتحمّلت)، `watermark` (تقدّم silver)، `pipeline_log` (كل خطوة في كل تشغيل). |

## ملحوظة عن ربط Power BI

موديل Power BI بيستورد جداول gold، بس لسه مش بيستورد `gold.Fact_CostTransparency`،
وبيشيل `BirthWeight` من `Fact_Discharges`. الاتنين موجودين في الـ warehouse. شوف
الـ README في جذر الريبو.

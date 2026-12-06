# CareLens

CareLens مشروع تحليل بيانات صحية من الأول للآخر. بدأنا ببيانات صحية عامة
وخلّصنا بـ data warehouse على SQL Server، وpipeline تحميل تدريجي، ومشروع
Power BI فيه عشر صفحات لوحات، وموديل machine learning بونص لمدة الإقامة.

المشروع معتمد أساسًا على بيانات SPARCS لخروج المرضى الداخليين من مستشفيات ولاية
نيويورك (من غير هوية) للسنين **‎2018-2021‎** (حوالي 8.8 مليون حالة خروج). بيخلّينا
نبص على حجم الخروج، والمستشفيات، وفئات المرضى، والتشخيصات، والإجراءات، وأنواع
الدخول، والشدة، ومدة الإقامة، والرسوم، والتكاليف.

اللوحات هدفها توضّح الطلب متركز فين وأنهي مجموعات ممكن تحتاج انتباه تشغيلي
أكتر. مش مقصود بيها تشخيص إكلينيكي، ولا إثبات إن عامل بيسبب عامل تاني.

**فريق skills dynamix** | مجموعة DEPI ALX5_DAT3_S3 | Data Analytics - Professional Data Analyst

## المشروع في نظرة

![إنفوجرافيك مشروع CareLens](./CareLens%20Infographic/CareLens_Infographic.png)

ملخص المشروع كله في سلايد واحد (16:9). نسخة PowerPoint: [CareLens_Infographic.pptx](./CareLens%20Infographic/CareLens_Infographic.pptx).

## الفريق والمساهمات

| العضو | المساهمة |
|---|---|
| **حمزة** (قائد الفريق) | وجّه الخطة من الألف للياء وإدّى فيدباك لكل الفريق. عمل أول layout للمشروع على Git. اشتغل على طبقة الـ bronze مع محمد راشد. عمل الـ semantic model بتاع Power BI ولوحتين، وأساس العرض (الـ schema الحالي والأسئلة اللي بنجاوب عليها). عمل النسخة التدريجية من الـ SQL. عمل موديل بونص لمدة الإقامة ونضّف الداتا بالـ Python للحالة دي. دمج شغل الكل في الريبو النهائي. |
| **محمد راشد** | بحث ولقى البيانات. اشتغل على الـ bronze مع حمزة. ساعد في قرار تطبيع (normalization) البيانات وإدّى فيدباك على طبقة الـ silver. كتب الـ READMEs وتوثيق البيانات، بما فيه الـ data dictionary. نظّم شكل المشروع النهائي. عمل لوحتين. عمل خطة العرض الأولية. جمع توثيق كل عضو عشان يبني الحكاية. عمل الـ SQL pipeline التدريجي النهائي (`sql pipelines/incremental_pipeline`). |
| **سيف الدين** | عمل طبقة الـ staging (الطبقة اللي قبل bronze). عمل لوحتين. |
| **محمد عبد القادر** | عمل طبقة الـ silver، أصعب طبقة بسبب التنضيف والتحويلات. احتاجت تصليحات في الـ bronze من حمزة ومحمد راشد. عمل لوحتين. |
| **تقي** | عمل طبقة الـ gold (الطبقة الأخيرة بعد silver) وخلّص الـ warehouse. عمل لوحتين. |

الكل اختار ستايل اللوحات الموحد مع بعض، ووثّق شغله، وتواصلوا على جروب واتساب،
وحضروا اجتماعات على ديسكورد، وساعدوا بعض، وسلّموا المطلوب منهم. سيرفر المشروع
ماكانش سريع كفاية يسمح بابتكار وتجريب أكتر، فده مش كامل إمكانيات الفريق.

## اتبنى إزاي

```text
 ملفات CSV سنوية
      |
      v
 staging.RawData --> bronze.encounters --> silver.HospitalDischarges + silver dimensions --> gold star schema --> Power BI
   (سيف)              (حمزة + راشد)           (محمد عبد القادر)                                (تقي)              (الكل)
```

### 1. جمع البيانات

استخرجنا البيانات الصحية من مواقع صحية عامة وجمعنا الملفات المرجعية الخاصة
بالتشخيصات والإجراءات. المصدر الأساسي هو بيانات SPARCS لخروج المرضى الداخليين
في ولاية نيويورك (من غير هوية): أربع ملفات سنوية (‎2018-2021‎) فيها 8,879,937 صف
خام و33 عمود، بقوا 8,813,747 صف و38 عمود بعد التنضيف وشغل الـ features بالـ Python.

توثيق المصدر والملفات المرجعية موجودين في فولدر [`Documentation`](./Documentation).
ملحوظة: الفولدر ده فيه مستندات SPARCS لسنتي 2022 و2023 ونسخ مراجع CCSR من أول
تسليم للمشروع. البيانات المحمّلة في الـ warehouse بتغطي ‎2018-2021‎ (شوف
`Documentation/look at me first.png` لنسخ CCSR حسب السنة).

روابط مفيدة:

- [الداتا المنضّفة على Kaggle](https://www.kaggle.com/datasets/hamzaosamaaboshady/cleaned-hospital-data)
- [توثيق المشروع والملفات المرجعية](./Documentation)

### 2. بناء الـ warehouse على SQL Server

حمّلنا البيانات وحوّلناها في SQL Server (قاعدة البيانات `HealthCareAnalysis`)
بأربع طبقات، وschema اسمه `etl` لجداول التحكم:

- **Staging:** ملف خام واحد في المرة، كل الأعمدة نص، وبيتفضى بعد ما الملف يوصل bronze.
- **Bronze:** التاريخ الخام الدايم. الملفات الجديدة بتتضاف ومبتتمسحش. بيضيف `bronze_id` و`load_date` و`source_file`، وview مصحّح بيحوّل 4 IDs قديمة لمستشفيات لـ IDs حالية.
- **Silver:** بيانات متنضّفة ومتحوّلة لأنواع حقيقية (فلوس، مدد إقامة، أكواد، علامات، فراغات) مع dimensions مرجعية صغيرة.
- **Gold:** الـ star schema المستخدم في التحليل: `Fact_Discharges` و`Fact_CostTransparency` و13 dimension وجدولين bridge (المستشفى للمشغّل والمتعاون).
- **etl:** `load_batch` و`watermark` و`pipeline_log`، بيستخدمهم الـ pipeline التدريجي.

### 3. الـ SQL pipeline

الـ SQL عدّى بتلات نسخ، كلها في [`sql pipelines`](./sql%20pipelines):

| الفولدر | إيه هو |
|---|---|
| `original/` | النسخة الأولى. تحميل كامل: الـ bronze بيتفضى والطبقات بتتبني من الأول. |
| `incremental_fixed/` | النسخة التدريجية بتاعة حمزة: إضافة بدل المسح، وwatermark لـ silver، وبصمة لكل ملف بتمنع التحميل المكرر. السكريبتات لسه بتتشغل بإيد بالترتيب. |
| `incremental_pipeline/` | **النسخة النهائية (محمد راشد).** Stored procedures ونقطة دخول واحدة، `etl.usp_run_pipeline`، مع logging وفحص عدد الصفوف وlock للتطبيق وإعادة تشغيل آمنة. |

لملف بيانات جديد، حمّله في `staging.RawData` وشغّل:

```sql
EXEC etl.usp_run_pipeline @source_file = N'new_file.csv';
```

شوف [`sql pipelines/README_AR.md`](./sql%20pipelines/README_AR.md) و
[`incremental_pipeline/README_run_order.md`](./sql%20pipelines/incremental_pipeline/README_run_order.md)
لترتيب التشغيل وأكواد الأخطاء وإيه اللي تراجعه بعد كل تشغيل.

### 4. عمل الـ semantic model في Power BI

لما الـ warehouse جهز، عملنا الـ semantic model في Power BI. الجدول الرئيسي هو
`gold Fact_Discharges`، ومعاه dimensions للسنة والمستشفى والمريض والدخول والدفع
والتشخيص والإجراء وAPR-DRG وAPR-MDC والشدة وتصنيف باطنة/جراحة. جداول bridge
بتربط المستشفيات بالمشغّلين والمتعاونين.

الموديل فيه 66 measure في تسع فولدرات (حالات الخروج، الرسوم، التكاليف، متوسط مدة
الإقامة، تكلفة الحالة، الدخول الطارئ، الإجراءات، حديثي الولادة، الوفيات، الشدة،
التغيّر سنة بسنة، وغيره). وبيغطي **‎2018-2021‎**.

**فجوة معروفة:** الـ warehouse فيه فعلًا `gold.Fact_CostTransparency` وعمود
`BirthWeight`، بس موديل Power BI مش بيستورد جدول الشفافية، وبيشيل `BirthWeight`
في query بتاع `Fact_Discharges`. مفيش صفحة بتغطي مقارنة الأسعار أو وزن الولادة، فاللوحات مش بتجاوب على الأسئلة دي.
إضافتهم هي أول خطوة جاية.

### 5. تخزين (cache) بيانات Power BI

بعد ما جهّزنا التقرير، خزّنا بيانات Power BI بحيث الاستخدام العادي للتقرير مايعتمدش
بكثرة على استعلامات متكررة على SQL Server. وده كمان بيخلّي فتح المشروع بالـ cache
المحلي الجاهز ممكن.

نزّل [بيانات Power BI المتخزنة](https://drive.google.com/file/d/17H5wqwc400MtDpuaVxZaofOPiPtxf5iE/view?usp=sharing)
وفكّها في:

```text
power BI/CareLens_Power_BI_Project (3)/Final Project.SemanticModel/.pbi/
```

### 6. اللوحات

مشروع Power BI النهائي فيه عشر صفحات مترابطة، كلها بستايل موحد (شريط عنوان فيه
سؤال القرار، وصف أزرار للصفحات، وكروت KPI، ورسومات، وبانل فلاتر على الجنب؛ التيل
للحجم، والكحلي للتكاليف، والرمادي المزرق للرسوم، والعنبري لمدة الإقامة). فلاتر
السنة والـ County متزامنة بين الصفحات العشرة، وكل صفحة بتزود فلتر واحد خاص بيها:

1. Executive Overview (نظرة تنفيذية عامة)
2. Cost and Charges (التكلفة والرسوم)
3. Length of Stay and Admission (مدة الإقامة والدخول)
4. Patient Demographics and Payment (ديموغرافيا المرضى والدفع)
5. Diagnosis and Procedure (التشخيص والإجراء)
6. Severity and Clinical Complexity (الشدة والتعقيد الإكلينيكي)
7. Facility and Geography (المستشفيات والجغرافيا)
8. Ownership and Operators (الملكية والمشغّلين)
9. Neonatal Care (رعاية حديثي الولادة)
10. Trends and Forecasting (الاتجاهات والتوقعات)

سكرين شوت للصفحات العشرة في
[`screenshots for the actual power bi dashboards`](./screenshots%20for%20the%20actual%20power%20bi%20dashboards)
وفي سلايدات 11 لـ 20 من عرض الحكاية.

افتح ملف المشروع الرئيسي في Power BI Desktop:

[Final Project.pbip](./power%20BI/CareLens_Power_BI_Project%20%283%29/Final%20Project.pbip)

## تحليل Python البونص

نوتبوكات الـ Python إضافة بونص على الـ warehouse وحل Power BI الأساسي. بتنضّف
الداتا للحالة دي وبتبحث هل مدة الإقامة ممكن تتوقع. بتغطي:

- تنضيف البيانات والتحقق منها؛
- هندسة الـ features؛
- تحليل استكشافي لمدة الإقامة؛
- تدريب الموديل وتقييمه باستخدام scikit-learn وLightGBM.

شغّل النوتبوكات بالترتيب ده:

1. [Cleaning.ipynb](./Python/Cleaning.ipynb)
2. [Feature Engineering.ipynb](./Python/Feature%20Engineering.ipynb)
3. [Length of stay.ipynb](./Python/Length%20of%20stay.ipynb)

**النتيجة (على 88,138 صف اختبار):** LightGBM وصل لمتوسط خطأ مطلق 2.62 يوم، ووسيط خطأ
مطلق 1.06 يوم، وR-squared بـ 0.41. الـ baseline البسيط (وسيط الإقامة حسب الفئة
العمرية) جاب 3.57 يوم و2.0 يوم وR-squared حوالي -0.06. الموديل بيستخدم معلومات وقت
الخروج (APR-DRG والشدة)، فهو أداة تخطيط وتحليل، مش موديل تنبؤ وقت الدخول.

النوتبوكات بتقرا ملفات SPARCS السنوية الخام من فولدر `Data/` محلي، وبعدين
`cleaned_hospital_data.csv`، وهو كمان موجود على Kaggle (الرابط فوق). مفيش واحد
فيهم متخزن في الريبو ده.

### متطلبات Python

- Python 3.12 أو نسخة متوافقة
- Jupyter Notebook أو JupyterLab أو إضافة Jupyter في VS Code
- `pandas` و`numpy` و`matplotlib` و`scikit-learn` و`lightgbm`
- `pyarrow` (النوتبوكات بتكتب ملفات Parquet)

النوتبوكات ممكن تطلّع ملفات CSV وParquet وسيطة محليًا. دي مخرجات تحليل مشتقة ومش
مطلوبة لفتح مشروع Power BI.

## شكل الريبو

```text
.
|-- Documentation/                  # ملفات SPARCS وCCSR المرجعية وقوايم مصادر البيانات
|-- CareLens Infographic/           # إنفوجرافيك المشروع في سلايد واحد (PNG وPPTX)
|-- Plan & presentation/
|   |-- new/                        # عروض وسكريبتات الحكاية النهائية (إنجليزي وعربي)
|   `-- old/                        # الحكاية القديمة ودليل بناء اللوحات
|-- Python/                         # التنضيف، هندسة الـ features، موديل مدة الإقامة
|-- power BI/
|   `-- CareLens_Power_BI_Project (3)/   # مشروع Power BI الرئيسي (عشر صفحات)
|-- screenshots for the actual power bi dashboards/   # سكرين شوت لكل صفحة لوحة
|-- sql pipelines/
|   |-- original/                   # النسخة 1: تحميل كامل
|   |-- incremental_fixed/          # النسخة 2: تدريجية، بتتشغل بإيد
|   `-- incremental_pipeline/       # النسخة 3: النهائية، أمر واحد
`-- README.md
```

## إزاي تستخدم المشروع

1. نزّل Power BI Desktop.
2. نزّل بيانات Power BI المتخزنة وفكّها في المسار فوق.
3. افتح `Final Project.pbip` في Power BI Desktop.
4. استكشف الصفحات العشرة والفلاتر بتاعتها.
5. لو عايز، نزّل Python وJupyter وشغّل نوتبوكات مدة الإقامة.

الـ warehouse والبيانات المصدر جاهزين على سيرفر المشروع. مفيش لازمة لتجهيز SQL Server
محلي لمراجعة تقرير Power BI. لو عايز تعيد بناء الـ warehouse أو توسّعه، اتبع ترتيب
تشغيل الـ SQL المربوط فوق.

## التوثيق

مواد العرض النهائية في [`Plan & presentation/new`](./Plan%20%26%20presentation/new). وهي مبنية على
صفحات اللوحات العشرة: كل رقم لوحات فيها مقروء من تقرير Power BI.

- إنفوجرافيك المشروع، سلايد واحد: [PNG](./CareLens%20Infographic/CareLens_Infographic.png) | [PPTX](./CareLens%20Infographic/CareLens_Infographic.pptx)
- عرض الحكاية، 23 سلايد (عربي، قابل للتعديل): [CareLens عرض الحكاية (عربي) (1).pptx](./Plan%20%26%20presentation/new/CareLens%20%D8%B9%D8%B1%D8%B6%20%D8%A7%D9%84%D8%AD%D9%83%D8%A7%D9%8A%D8%A9%20%28%D8%B9%D8%B1%D8%A8%D9%8A%29%20%281%29.pptx)
- عرض الحكاية (عربي، صور فقط): `CareLens عرض الحكاية (عربي).pptx`
- سكريبت العرض (25 دقيقة، متحدث بمتحدث، عربي): [docx](./Plan%20%26%20presentation/new/CareLens%20%D8%B3%D9%83%D8%B1%D9%8A%D8%A8%D8%AA%20%D8%A7%D9%84%D8%AD%D9%83%D8%A7%D9%8A%D8%A9%20%28%D8%B9%D8%B1%D8%A8%D9%8A%29.docx) | [pdf](./Plan%20%26%20presentation/new/CareLens%20%D8%B3%D9%83%D8%B1%D9%8A%D8%A8%D8%AA%20%D8%A7%D9%84%D8%AD%D9%83%D8%A7%D9%8A%D8%A9%20%28%D8%B9%D8%B1%D8%A8%D9%8A%29.pdf)
- النسخة الإنجليزي: [العرض](./Plan%20%26%20presentation/new/CareLens%20Storytelling%20Deck%20%28English%29%20%281%29.pptx) و[السكريبت](./Plan%20%26%20presentation/new/CareLens%20Storytelling%20Script%20%28English%29.docx)
- مواد أقدم: [الحكاية](./Plan%20%26%20presentation/old/CareLens_Data_Story_and_Presentation_AR.md) و[دليل بناء اللوحات](./Plan%20%26%20presentation/old/CareLens_Power_BI_Dashboard_Build_Guide_AR.md) في `Plan & presentation/old`
- [الـ SQL pipelines](./sql%20pipelines/README_AR.md)
- [التوثيق والملفات المرجعية](./Documentation)

## استخدام البيانات

المشروع بيستخدم بيانات صحية من غير هوية لأغراض تحليلية وتعليمية. متحطّش بيانات
دخول أو استخراجات خاصة أو أي معلومات حساسة في الـ commit. اتأكد من الشروط المطبّقة على
البيانات الأصلية والملفات المرجعية قبل ما تعيد توزيع أي بيانات مشتقة منها.

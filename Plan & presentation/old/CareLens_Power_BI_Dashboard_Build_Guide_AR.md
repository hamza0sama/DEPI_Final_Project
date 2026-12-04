# دليل بناء لوحات CareLens على Power BI

الدليل ده بيغطي صفحات اللوحات العشرة في مشروع PBIP: كل صفحة بتخدم إيه، إيه اللي اتبنى فعلًا، وفين البناء بيختلف عن الخطة الأصلية. الصفحات العشرة كلها موجودة دلوقتي. صفحتي 8 و9 جزئيتين لأن فيه حاجتين ناقصين في البيانات المصدر (شوف 1.1). الـ semantic model المشترك هو المرجع الأساسي، ولسه المفروض كل مساهم يشتغل على نسخة أو branch ويدمج الصفحات والـ measures بحرص.

لو الدليل ده اختلف مع التقرير نفسه، التقرير هو الصح.

## 1. قبل ما تبني أي visual

### 1.1 اتأكد من نطاق الموديل

افتح مشروع PBIP وتأكد إن:

- `gold Fact_Discharges` هو جدول الحقائق المركزي.
- علاقات الـ dimensions شغّالة (active) من جدول الحقائق لكل من: Year وFacility وPatient وAdmission وPayment وDiagnosis وProcedure وAPR-DRG وAPR-MDC وSeverity وMedical/Surgical.
- علاقات Facility-to-Operator وFacility-to-Cooperator بتعدّي على جداول الـ bridge.
- الموديل بيعمل refresh بنجاح.

التقرير فيه عشر صفحات، كلها 1280x720. الـ warehouse فيه `gold.Fact_CostTransparency` و`BirthWeight`، لكن موديل Power BI لسه مش بيستورد جدول الشفافية، ولسه `BirthWeight` متشال من query بتاع الـ fact. متعملش visuals بتعتمد على الحقول دي لحد ما الموديل يتحدّث. صفحتي 8 و9 كل واحدة فيها ملحوظة قصيرة بتقول إيه الناقص.

البيانات بتغطي أربع سنين، ‎2018-2021.‎ نصوص التخطيط القديمة بتذكر ‎2022-2023‎؛ تجاهلها.

### 1.2 اعمل refresh وسجّل خط الأساس

1. افتح المشروع في Power BI Desktop.
2. اعمل refresh للموديل.
3. اتأكد إن الـ refresh بيخلص من غير أخطاء credentials أو علاقات أو privacy.
4. سجّل عدد صفوف `gold Fact_Discharges` والسنين المتاحة (‎2018-2021‎) وأي تحذيرات refresh.
5. احفظ نسخة شغل قبل ما المساهمين يضيفوا صفحات.

متشاركش ولا تعمل commit لـ credentials قاعدة البيانات. استخدم إعداد الاتصال الموجود في المشروع وعملية التعامل مع الأسرار المعتمدة عند الفريق.

### 1.3 إعدادات التقرير كله المقترحة

- الـ canvas: 16:9 بمقاس 1280x720. الـ canvas الأقدم 1920x1080 كان بيخلّي النص صغير أوي لما يتظبّط على الشاشة؛ النص دلوقتي ‎10-12‎ pt.
- الثيم: `MedicalTheme` فوق قاعدة Fluent. الـ auto-subtitles مقفولة، والخطوط مستقيمة (مش smoothed)، وpadding بتاع الـ slicers أنحف عشان الـ dropdowns متتقصّش.
- اللون ليه معنى ثابت: تيل للحجم، كحلي للتكاليف، رمادي للـ charges، عنبري للـ LOS، بنفسجي لحديثي الولادة.
- حافظ على ترتيب قراءة ثابت من الشمال لليمين.
- الفوتر هو الـ measure `Footer Text` (فترة البيانات وتاريخ التحميل و"de-identified inpatient discharge data" وتنبيه الـ charges).
- استخدم الـ synced slicers للـ dimensions اللي بتفلتر الصفحة صح بس.
- استخدم tooltips على مستوى التقرير/الصفحة للمقاييس الإضافية بدل ما تضيف visuals كتير.

## 2. اعمل الـ measures القابلة لإعادة الاستخدام الأول

الـ measures دي موجودة فعلًا في `gold Fact_Discharges`، ومرتبة في display folders (شوف القايمة بعد القسم ده). الكود اللي تحت محفوظ كمرجع لتعريفات الأساسيات. متعيدش إنشاءهم؛ لو غيّرت واحد، غيّره في الموديل عشان كل صفحة تلتقطه. متغيّرش سلوك العلاقات.

استخدم أسماء الجداول والأعمدة بالظبط زي ما هي في الموديل. أسماء الـ measures تحت متكررة عن قصد عبر الصفحات.

```DAX
Total Discharges =
COUNTROWS ( 'gold Fact_Discharges' )

Total Charges =
SUM ( 'gold Fact_Discharges'[TotalCharges] )

Total Costs =
SUM ( 'gold Fact_Discharges'[TotalCosts] )

Average LOS =
AVERAGE ( 'gold Fact_Discharges'[LengthOfStay] )

Average Cost per Discharge =
DIVIDE ( [Total Costs], [Total Discharges] )

Average Charge per Discharge =
DIVIDE ( [Total Charges], [Total Discharges] )

Cost-to-Charge Ratio =
DIVIDE ( [Total Costs], [Total Charges] )

Charge-Cost Difference =
[Total Charges] - [Total Costs]

Emergency Discharges =
CALCULATE (
    [Total Discharges],
    'gold Dim_Admission'[EmergencyDepartmentIndicator] = 1
)

Emergency Share =
DIVIDE ( [Emergency Discharges], [Total Discharges] )

Procedure Discharges =
CALCULATE (
    [Total Discharges],
    'gold Fact_Discharges'[HasProcedure] = TRUE ()
)

Procedure Share =
DIVIDE ( [Procedure Discharges], [Total Discharges] )

Neonatal Discharges =
CALCULATE (
    [Total Discharges],
    'gold Fact_Discharges'[IsNeonate] = TRUE ()
)

Neonatal Share =
DIVIDE ( [Neonatal Discharges], [Total Discharges] )

Secondary Insurance Discharges =
CALCULATE (
    [Total Discharges],
    'gold Fact_Discharges'[HasSecondaryInsurance] = TRUE ()
)

Secondary Insurance Share =
DIVIDE ( [Secondary Insurance Discharges], [Total Discharges] )

Expired Discharges =
CALCULATE (
    [Total Discharges],
    'gold Dim_Admission'[PatientDisposition] = "Expired"
)

Mortality Share =
DIVIDE ( [Expired Discharges], [Total Discharges] )

Discharges Previous Year =
VAR SelectedYear = MAX ( 'gold Dim_Year'[Year] )
RETURN
    CALCULATE (
        [Total Discharges],
        FILTER (
            ALL ( 'gold Dim_Year'[Year] ),
            'gold Dim_Year'[Year] = SelectedYear - 1
        )
    )

Discharges YoY % =
DIVIDE (
    [Total Discharges] - [Discharges Previous Year],
    [Discharges Previous Year]
)

Charges Previous Year =
VAR SelectedYear = MAX ( 'gold Dim_Year'[Year] )
RETURN
    CALCULATE (
        [Total Charges],
        FILTER (
            ALL ( 'gold Dim_Year'[Year] ),
            'gold Dim_Year'[Year] = SelectedYear - 1
        )
    )

Costs Previous Year =
VAR SelectedYear = MAX ( 'gold Dim_Year'[Year] )
RETURN
    CALCULATE (
        [Total Costs],
        FILTER (
            ALL ( 'gold Dim_Year'[Year] ),
            'gold Dim_Year'[Year] = SelectedYear - 1
        )
    )

Charges YoY % =
DIVIDE ( [Total Charges] - [Charges Previous Year], [Charges Previous Year] )

Costs YoY % =
DIVIDE ( [Total Costs] - [Costs Previous Year], [Costs Previous Year] )
```

### تنسيق الـ measures

- العدّادات: رقم صحيح مع فاصل آلاف.
- العملة: اختار عملة واحدة واستخدمها بثبات؛ حط رمز العملة في العناوين.
- النسب: نسبة مئوية بخانة عشرية واحدة.
- الـ LOS: خانة عشرية واحدة وبعدها "days" في عنوان الـ visual.
- YoY: نسبة مئوية بخانة عشرية واحدة.

### measures لكل حالة خروج

التلاتة دول في فولدر `1 Core`. استخدمهم بدل التجميع المدمج في الـ visual عشان كل صفحة تعرض نفس الرقم:

```DAX
Average Total Cost =
AVERAGE ( 'gold Fact_Discharges'[TotalCosts] )

Average Total Charge =
AVERAGE ( 'gold Fact_Discharges'[TotalCharges] )

Average Cost-to-Charge Ratio =
AVERAGE ( 'gold Fact_Discharges'[CostToChargeRatio] )
```

استخدم `SUM` للتكاليف/الرسوم الإجمالية و`AVERAGE` لمقاييس كل حالة خروج. متجمعش `CostToChargeRatio` عبر الصفوف أبدًا.

### measures اتضافت أثناء البناء

الموديل فيه دلوقتي 66 measure في تسع فولدرات. الـ measures الأساسية والنسب والـ year-over-year اللي فوق في فولدرات 1 لـ 3. الباقي اتضاف لما الصفحات احتاجته.

| الفولدر | فيه إيه |
|---|---|
| 1 Core | الإجماليات والمتوسطات وcost-to-charge وفرق charge-cost و`Facility Count` |
| 2 Shares | الطوارئ والإجراءات وحديثي الولادة والتأمين الثانوي والوفيات (expired) والشدة القصوى و`Top 5 Facilities Share` |
| 3 Time | السنة السابقة/الحالية والتغيّر وYoY % والتغيّر المطلق للخروج والرسوم والتكاليف والـ LOS |
| 4 Scenario | `Scenario Discharges - Flat` و`Scenario Discharges - Trend Continues` و`Scenario Costs - Trend Continues` |
| 5 Neonatal | متوسط LOS ومتوسط التكلفة وحالات الوفاة ونسبة الوفاة لحديثي الولادة |
| 6 Facility Quality | تاريخ الافتتاح ناقص، الموقع ناقص، افتتح بعد فترة البيانات، و`Unmapped Facility Discharges` |
| 7 Ownership | عدّ المشغّلين والمتعاونين، عدّ المستشفيات المرتبطة، خروج المشغّل، التكاليف، متوسط التكلفة والـ LOS |
| 8 Footer | `Data Period` و`Footer Text` |
| 9 Comparison and Ranking | متوسط LOS للطوارئ / غير الطوارئ، وmeasures الـ `Ranked ...` |

حاجتين لازم تعرفهم:

- الـ measures اللي اسمها `Ranked ...` (متوسط LOS، متوسط تكلفة الحالة، نسبة الشدة القصوى، التغيّر المطلق للخروج) بترجّع blank تحت 100 حالة خروج. الـ Top N visuals مبنية عليهم عشان الترتيب يشمل المجموعات الكبيرة كفاية للمقارنة بس. لو فلترت حد أدنى للحجم بعد الـ Top N ممكن يفضل كام bar بس.
- عدّ المستشفيات والمشغّلين والمتعاونين بيشمل المستشفيات اللي عندها حالات خروج بس. سجل المستشفيات أكبر بكتير من المجموعة دي، وعدّه كله كان بيخلي الكروت متختلفش عن الرسومات. و`Unmapped Facility Discharges` بيعدّ حالات الخروج اللي ملهاش سجل مستشفى.

## 3. نمط الصفحة المشترك

استخدم التخطيط ده في كل صفحة:

1. **الهيدر:** عنوان الصفحة وجملة واحدة بسؤال القرار.
2. **شريط الفلاتر على الجنب:** slicers متزامنة للسنة ونوع المنشأة والـ County، وslicer واحد خاص بالصفحة، وملحوظة قصيرة "إزاي تقرا".
3. **صف الـ KPI:** كروت بوحدات ودقة صريحة (مثلًا 8.81M و$555.1bn و$19,059)، مش قيم متقرّبة أوتوماتيك.
4. **صفين رسومات:** اتجاه أو ترتيب الأول، وبعدين مقارنات وجدول/matrix واحد لو بيفيد.
5. **الفوتر:** الـ measure الديناميكي `Footer Text`.

خلّي كل صفحة على حوالي ستة لتمانية visuals على الشبكة، مع الوحدات في العناوين.

لكل رسم ترتيب:

- رتّب تنازليًا حسب الـ measure المقصود.
- طبّق فلتر Top N بعد ما تختار الـ measure الصح بس.
- استخدم measures الـ `Ranked ...` لما مجموعات صغيرة جدًا ممكن تشوّه متوسط التكلفة أو الـ LOS أو نسبة.
- ترتيبات المستشفيات فيها فلتر not-blank، عشان المجموعة اللي ملهاش سجل مستشفى متظهرش "(Blank)".
- شغّل data labels لما تفضل مقروءة بس.

## 4. لوحة 1 - Executive Overview

**المسؤول:** حمزة  
**الغرض:** تأسيس الحجم والتغيّر والإجماليات المالية وأكبر المستشفيات.

**الحالة:** متبنية. كروت لحالات الخروج والرسوم والتكاليف ومتوسط التكلفة ومتوسط الـ LOS والنمو مقابل السنة السابقة ونسبة أعلى 5 مستشفيات ونسب الإجراءات والطوارئ وحديثي الولادة. رسومات: حالات الخروج بالسنة، الرسوم مقابل التكاليف بالسنة، تركيبة الحالات بالسنة، أعلى 5 مستشفيات، وجدول ملخص السنين. Slicers: السنة، المكتب الإقليمي، نوع المنشأة، County.

### خطوات البناء

1. غيّر اسم الصفحة لـ `01 Executive Overview`.
2. أضف كروت KPI لـ:
   - `[Total Discharges]`
   - `[Total Charges]`
   - `[Total Costs]`
   - `[Average Cost per Discharge]`
   - `[Average LOS]`
3. أضف clustered column أو line chart:
   - المحور X: `gold Dim_Year[Year]`
   - القيم: `[Total Discharges]` و`[Total Charges]` و`[Total Costs]`
   - استخدم رسومات منفصلة لو مقياس العملة بيخبّي حجم الخروج.
4. أضف كروت لـ `[Discharges YoY %]` و`[Emergency Share]` و`[Procedure Share]` و`[Neonatal Share]`.
5. أضف bar chart:
   - المحور Y: `gold Dim_Facility[Facility_Name]`
   - المحور X: `[Total Discharges]`
   - فلتر الـ visual: أعلى 5 حسب `[Total Discharges]`.
6. أضف slicers للسنة ونوع المنشأة وFacility County.
7. أضف tooltip فيه إجمالي التكلفة ومتوسط الـ LOS ونسبة cost-to-charge على رسم المستشفيات.

### أسئلة تتأكد من إجاباتها

- هل الحجم أعلى ولا أقل في السنة الأحدث؟
- هل التكاليف بتتحرك في نفس اتجاه حالات الخروج؟
- هل أعلى خمس مستشفيات نسبة كبيرة من الحجم؟
- هل نسب الطوارئ/الإجراءات/حديثي الولادة مختلفة بشكل ملموس بين السنين؟

## 5. لوحة 2 - Cost & Charges Analysis

**المسؤول:** حمزة  
**الغرض:** شرح الفرق بين الرسوم والتكاليف ومتوسط الكثافة المالية.

**الحالة:** متبنية. كروت للرسوم والتكاليف وفجوة charge-cost والنسبة. رسومات: الرسوم مقابل التكاليف بالسنة، أعلى 10 مستشفيات حسب الفجوة، متوسط التكلفة حسب نوع المنشأة، أعلى 10 تشخيصات حسب إجمالي التكلفة، matrix لنوع الدفع، وscatter للتكلفة مقابل الرسم محدود بالمواقع اللي فيها 1,000+ حالة خروج. رسم أعلى 10 تشخيصات حسب متوسط التكلفة موجود في صفحة 5. Slicer إضافي: نوع الدفع.

### خطوات البناء

1. غيّر اسم الصفحة لـ `02 Cost and Charges`.
2. أضف كروت KPI لـ `[Total Charges]` و`[Total Costs]` و`[Charge-Cost Difference]` و`[Cost-to-Charge Ratio]`.
3. أضف clustered column chart:
   - المحور: `gold Dim_Year[Year]`
   - القيم: `[Total Charges]` و`[Total Costs]`.
4. أضف ranked bar chart حسب `Facility_Name` بـ `[Charge-Cost Difference]`.
5. أضف column chart:
   - المحور: `Facility_Type` أو `Facility_Category`
   - القيمة: `[Average Cost per Discharge]`.
6. أضف scatter chart:
   - X: `[Average Total Cost]` أو متوسط `TotalCosts`
   - Y: `[Average Total Charge]` أو متوسط `TotalCharges`
   - الحجم: `[Total Discharges]`
   - التفاصيل: اسم المستشفى أو وصف التشخيص.
7. أضف matrix:
   - الصفوف: `Dim_Payment[PaymentTypology1]`
   - القيم: `[Total Discharges]` و`[Average Cost per Discharge]` و`[Cost-to-Charge Ratio]`.
8. أضف bar chart للتشخيصات بأعلى 10 حسب إجمالي التكلفة، وآخر منفصل بأعلى 10 حسب متوسط تكلفة الحالة.

### تحذير في التفسير

الرسوم مش بالضرورة إيراد اتحصّل، ونسبة cost-to-charge المنخفضة مش بالضرورة أحسن. استخدم "تباين مالي" و"إشارة مقارنة معيارية"، مش "ربح" أو "جودة".

## 6. لوحة 3 - Length of Stay & Admission

**المسؤول:** سيف الدين  
**الغرض:** شرح تدفق المرضى وضغط السعة.

**الحالة:** متبنية. رسومات: حالات الخروج حسب شريحة LOS، متوسط LOS حسب نوع الدخول، أعلى 8 حالات خروج (disposition)، أطول متوسط إقامة حسب المستشفى (مرتّب)، scatter للـ LOS مقابل التكلفة (1,000+ حالة خروج)، وmatrix لنسبة الوفاة حسب نوع الدخول والسنة. الـ LOS للطوارئ وغير الطوارئ كارتين جنب بعض بدل clustered chart. Slicer إضافي: نوع الدخول.

### خطوات البناء

1. غيّر اسم الصفحة لـ `03 Length of Stay and Admission`.
2. الموديل فيه فعلًا عمود محسوب `LOS Band` (وعمود `LOS Band Order` اللي بيرتّبه). التعريف محفوظ هنا كمرجع:

```DAX
LOS Band =
SWITCH (
    TRUE (),
    'gold Fact_Discharges'[LengthOfStay] <= 1, "1 day",
    'gold Fact_Discharges'[LengthOfStay] <= 3, "2-3 days",
    'gold Fact_Discharges'[LengthOfStay] <= 7, "4-7 days",
    'gold Fact_Discharges'[LengthOfStay] <= 14, "8-14 days",
    "15+ days"
)
```

استخدم `LOS Band Order` كعمود ترتيب عشان الشرايح تتقري بترتيب الإقامة مش أبجديًا.
3. أضف column chart لشرايح LOS بـ `[Total Discharges]`.
4. أضف bar chart لـ `TypeOfAdmission` بـ `[Average LOS]`.
5. أضف bar chart لـ `PatientDisposition` بـ `[Total Discharges]`.
6. أضف مقارنة clustered بين الطوارئ وغير الطوارئ:
   - المحور: `EmergencyDepartmentIndicator`
   - القيم: `[Average LOS]` و`[Average Cost per Discharge]`.
7. أضف ترتيب مستشفيات بـ `[Average LOS]` مع فلتر حد أدنى للحجم.
8. أضف matrix بالسنة ونوع الدخول بيعرض `[Mortality Share]`.
9. أضف scatter chart بالـ LOS على X ومتوسط التكلفة على Y وعدد حالات الخروج كحجم.

### تحذير في التفسير

الـ disposition "Expired" هو حالة خروج مسجّلة، مش تحليل سببية للوفيات. استخدم "نسبة الوفاة في بيانات الخروج".

## 7. لوحة 4 - Patient Demographics & Payment

**المسؤول:** سيف الدين  
**الغرض:** وصف سكان المرضى وأصلهم وتركيبة الدافعين.

**الحالة:** متبنية، مع حذف الـ matrix والـ treemap. رسومات: حالات الخروج حسب مجموعة السن، تركيبة النوع حسب السن (100%)، العِرق، الإثنية، الدافع الأساسي، تركيبة الدافعين حسب السن (100%)، وأعلى 10 مناطق ZIP-3 كـ bar chart بدل خريطة. تكلفة وLOS العِرق/الإثنية في tooltips بدل matrix. Slicer إضافي: مجموعة السن.

### خطوات البناء

1. غيّر اسم الصفحة لـ `04 Patient Demographics and Payment`.
2. أضف column chart لـ `Dim_Patient[AgeGroup]` بـ `[Total Discharges]`.
3. أضف 100% stacked column chart:
   - المحور X: AgeGroup
   - الـ Legend: Gender
   - القيم: `[Total Discharges]`.
4. أضف bar/donut charts منفصلة للعِرق والإثنية؛ استخدم bars لما فيه فئات كتير.
5. أضف treemap أو ranked bar chart لـ `PaymentTypology1`.
6. أضف 100% stacked bar:
   - المحور: AgeGroup
   - الـ Legend: PaymentTypology1
   - القيم: `[Total Discharges]`.
7. أضف كارت لـ `[Secondary Insurance Share]`.
8. أضف خريطة أو bar chart لـ `ZipCode3Digits`. لو بتستخدم خريطة، صنّف الحقل صح وضمّن فئة "Unknown" في ملحوظة جودة بيانات.
9. أضف matrix حسب العِرق/الإثنية بـ `[Total Discharges]` و`[Average Cost per Discharge]` و`[Average LOS]`.

### تحذير في التفسير

الفروق الديموغرافية وصفية. متقولش إن الهوية الديموغرافية بتسبب فروق في التكلفة أو الـ LOS.

## 8. لوحة 5 - Diagnosis & Procedure

**المسؤول:** محمد راشد  
**الغرض:** تحديد الأمراض والإجراءات اللي بتقود الطلب واستخدام الموارد.

**الحالة:** متبنية، ومختصرة. رسومات: أعلى 10 تشخيصات حسب حالات الخروج وحسب إجمالي التكلفة وحسب تكلفة الحالة (مرتّب)، أعلى 10 إجراءات حسب حالات الخروج، وdecomposition tree على إجمالي التكلفة. رسم الإجراء حسب التكلفة وmatrix التشخيص × الإجراء اتشالوا. Slicer إضافي: مجموعة السن.

### خطوات البناء

1. غيّر اسم الصفحة لـ `05 Diagnosis and Procedure`.
2. أضف bar chart لأعلى 10 تشخيصات بـ `[Total Discharges]`.
3. انسخه وغيّر القيمة لـ `[Total Costs]`.
4. أضف رسم تشخيصات تالت بمتوسط `TotalCosts` لكل حالة خروج؛ طبّق فلتر حد أدنى للحجم.
5. أضف رسوم أعلى 10 إجراءات حسب الحجم وإجمالي التكلفة.
6. أضف رسم تشخيصات بنسبة حالات الخروج اللي فيها إجراءات. استخدم `[Procedure Share]` مع التشخيص كمحور.
7. أضف matrix:
   - الصفوف: وصف التشخيص
   - الأعمدة: وصف الإجراء
   - القيم: `[Total Discharges]`.
8. أضف ترتيب تشخيصات بـ `[Average LOS]`.
9. أضف decomposition tree بـ:
   - Analyze: `[Total Costs]` أو `[Total Discharges]`
   - Explain by: Diagnosis وAgeGroup وGender وProcedure وFacility Type وYear.

### تحذير في التفسير

افصل بين التشخيصات عالية الحجم وعالية إجمالي التكلفة وعالية متوسط التكلفة. كل واحدة بتجاوب على سؤال تشغيلي مختلف.

## 9. لوحة 6 - Severity, APR-DRG & MDC

**المسؤول:** محمد راشد  
**الغرض:** شرح تدرّج التعقيد الإكلينيكي اللي ورا التكلفة والـ LOS.

**الحالة:** متبنية. رسومات: حالات الخروج حسب الشدة، حالات الخروج حسب الشدة وخطر الوفاة (رسم واحد بدل matrix)، التكلفة والـ LOS حسب الشدة (combo)، أعلى 10 APR-DRG حسب حالات الخروج وحسب إجمالي التكلفة، وMDCs حسب نسبة الشدة القصوى (مرتّب). باطنة/جراحة slicer، مش donut.

### خطوات البناء

1. غيّر اسم الصفحة لـ `06 Severity and Clinical Complexity`.
2. أضف column chart لـ `AprSeverityOfIllnessDescription` بـ `[Total Discharges]`.
3. أضف bar chart لـ `AprRiskOfMortality` بـ `[Total Discharges]`.
4. أضف matrix:
   - الصفوف: وصف الشدة
   - الأعمدة: خطر الوفاة
   - القيم: `[Total Discharges]` و`[Average LOS]` و`[Average Cost per Discharge]`.
5. أضف line/column chart حسب الشدة بمتوسط الـ LOS ومتوسط التكلفة. استخدم visuals منفصلة لو المقاييس بتتعارض.
6. أضف رسوم أعلى 10 APR-DRG حسب الحجم وإجمالي التكلفة.
7. أضف رسم MDC حسب الحجم وإجمالي التكلفة.
8. أضف 100% stacked bar أو donut لـ `AprMedicalSurgicalDescription`.
9. أضف bar chart لـ MDC حسب نسبة الشدة القصوى. استخدم فلتر حد أدنى للحجم.
10. أضف slicers للسنة ونوع المنشأة عشان تركيبة الشدة تتقارن عبر الزمن وحسب نوع المنشأة.

### تحذير في التفسير

حقول APR للشدة والخطر أبعاد تصنيف. استخدمها لوصف كثافة الموارد والتركيبة، مش لعمل توقعات إكلينيكية لمريض بعينه.

## 10. لوحة 7 - Facility & Geography

**المسؤول:** محمد عبد القادر  
**الغرض:** تحديد نقاط الطلب والتكلفة وجودة البيانات الساخنة.

**الحالة:** متبنية. رسومات: أعلى 10 counties حسب حالات الخروج وحسب التكلفة، حالات الخروج حسب المكتب الإقليمي، أعلى 10 مستشفيات حسب حالات الخروج وحسب الرسوم، وخريطة المستشفيات. كروت جودة بيانات: بدون تاريخ افتتاح، بدون موقع، افتتح بعد فترة البيانات، وبدون سجل مستشفى. matrix نوع المنشأة وفحص الموقع الرئيسي اتشالوا.

### خطوات البناء

1. غيّر اسم الصفحة لـ `07 Facility and Geography`.
2. أضف county bar chart بـ `[Total Discharges]` ورسم منفصل بـ `[Total Costs]`.
3. أضف matrix للمكتب الإقليمي بـ `[Total Discharges]` و`[Average Cost per Discharge]` و`[Average LOS]`.
4. أضف مقارنة نوع المنشأة بالحجم والـ LOS والتكلفة.
5. أضف خريطة:
   - Latitude: `Facility_Latitude`
   - Longitude: `Facility_Longitude`
   - الحجم: `[Total Discharges]`
   - Tooltips: `[Average Cost per Discharge]` و`[Average LOS]` واسم المستشفى.
6. أضف أعلى 10 مستشفيات بـ `[Total Charges]` وأعلى 10 منفصل بـ `[Total Discharges]`.
7. أضف مقارنة حسب `Main_Site_Name` أو حقول الموقع الرئيسي/التابع، وتأكد هل العلاقات بتعمل عدّ مكرر.
8. أضف كروت لـ:
   - مستشفيات فيها `Is_Open_Date_Missing = TRUE`
   - مستشفيات فيها `Is_Location_Missing = TRUE`
   - مستشفيات فيها `Opened_After_Data_Period = TRUE`.

### تحذير في التفسير

المستشفى ذات إجمالي التكلفة العالي ممكن تكون ببساطة عالية الحجم. اعرض دايمًا الحجم جنب إجمالي التكلفة ومتوسط التكلفة.

## 11. لوحة 8 - Ownership, Operators & Cost Transparency

**المسؤول:** محمد عبد القادر  
**الغرض:** إضافة سياق تنظيمي ومقارنة أسعار حالات قابلة للمقارنة.

**الحالة:** جزئية. النص المدعوم متبني (شوف تحت). نص الشفافية السعرية مش متبني، والصفحة فيها ملحوظة بتقول كده.

### نسخة الموديل الحالي

لحد ما `Fact_CostTransparency` يتضاف، ابني الجزء المدعوم:

1. غيّر اسم الصفحة لـ `08 Ownership and Operators`.
2. أضف bar chart لـ `Ownership_Type` بعدد المستشفيات.
3. أضف ترتيب مشغّلين بعدد المستشفيات.
4. أضف مقارنة مشغّلين بـ `[Total Discharges]` و`[Total Costs]` و`[Average Cost per Discharge]` و`[Average LOS]`.
5. أضف ترتيب متعاونين بعدد المستشفيات المرتبطة.
6. أضف matrix مستشفيات بالمشغّل والملكية وعدد المستشفيات وحالات الخروج والتكلفة والـ LOS.

### توسعة الموديل المطلوبة للخطة الكاملة

حمّل `Fact_CostTransparency` بالحد الأدنى بـ:

- مفتاح المستشفى.
- مفتاح APR-DRG.
- مفتاح الشدة.
- مفتاح السنة.
- Mean Charge وMedian Charge.
- Mean Cost وMedian Cost.

وبعدين اعمل:

```DAX
Charge Median-Mean Gap =
[Mean Charge] - [Median Charge]

Transparency Markup =
DIVIDE ( [Mean Charge] - [Mean Cost], [Mean Cost] )
```

ابني:

- متوسط مقابل وسيط الرسم حسب APR-DRG.
- متوسط مقابل وسيط التكلفة حسب APR-DRG.
- مقارنة الملكية.
- عدّ مستشفيات المشغّل والمتعاون.
- تباين سعر المستشفيات لنفس APR-DRG/الشدة.
- اتجاه السنين لأعلى خمس APR-DRG.
- المستشفيات الأعلى هامشًا، مع فلاتر حد أدنى لعدد الحالات/السجلات.

متعيدش إنشاء مقاييس الشفافية من `Fact_Discharges`؛ إجماليات الخروج مش معادلة لسجلات المتوسط/الوسيط المعيارية.

## 12. لوحة 9 - Neonatal & Birth Weight

**المسؤول:** تقي  
**الغرض:** عزل فئة عالية الأولوية ومقارنة كثافتها التشغيلية.

**الحالة:** جزئية. كروت لحالات خروج حديثي الولادة والنسبة ومتوسط الـ LOS ومتوسط التكلفة ونسبة الوفاة. رسومات: حجم ونسبة حديثي الولادة بالسنة، حديثي الولادة مقابل غيرهم في الـ LOS وفي التكلفة مقابل الرسم، أعلى المستشفيات، الشدة، والدافع الأساسي. الوفيات كارت مش رسم بالسنة. مفيش عرض لوزن الولادة، والصفحة فيها ملحوظة بتقول كده.

### نسخة الموديل الحالي

1. غيّر اسم الصفحة لـ `09 Neonatal Care`.
2. أضف كروت لـ `[Neonatal Discharges]` و`[Neonatal Share]`.
3. أضف رسم سنين لعدد ونسبة حديثي الولادة.
4. أضف مقارنة حديثي ولادة مقابل غيرهم لـ `[Average LOS]` و`[Average Cost per Discharge]` و`[Average Charge per Discharge]`.
5. أضف رسم مستشفيات لحجم حديثي الولادة، ورسم منفصل لمتوسط تكلفتهم.
6. أضف تشخيصات حديثي الولادة حسب الحجم.
7. أضف تركيبة الشدة/الخطر مفلترة بـ `IsNeonate = TRUE`.
8. أضف رسوم نوع الدفع وحالة خروج المريض مفلترة على حديثي الولادة.
9. أضف نسبة وفيات حديثي الولادة بالسنة.

### توسعة الموديل المطلوبة للخطة الكاملة

ارجّع `BirthWeight` في تعبير Power Query لـ `gold Fact_Discharges` واعمل refresh. وبعدين اعمل عمود محسوب أو عمود Power Query لشرايح وزن الولادة:

- أقل من 1,500 جرام.
- ‎1,500-2,499‎ جرام.
- 2,500 جرام وأكتر.
- غير معروف/ناقص، لو ينطبق.

أضف رسم توزيع وزن الولادة وscatter بـ BirthWeight على X ومتوسط LOS أو TotalCosts على Y وعدد حالات الخروج كحجم. أضف tooltip فيه الشدة والتشخيص.

### تحذير في التفسير

مقارنات حديثي الولادة مقارنات فئات. متسمّهاش تأثيرات سببية لوزن الولادة من غير تحقق إكلينيكي.

## 13. لوحة 10 - Trends, Growth & Forecasting

**المسؤول:** تقي  
**الغرض:** ختم التقرير بالتغيّر عبر الزمن وإشارات تخطيط حذرة.

**الحالة:** متبنية كسيناريوهات، مش توقع. كروت لحالات الخروج والرسوم والتكاليف مقابل السنة السابقة وتغيّر الـ LOS، وكروت سيناريو (حالات الخروج في السنة الجاية ثابتة، وحالات الخروج لو النمو اتكرر، والتكاليف لو النمو اتكرر). رسومات: حالات الخروج، الرسوم/التكاليف، متوسط الـ LOS ومتوسط تكلفة الحالة بالسنة، تركيبة الدافعين بالسنة، جدول أعلى 10 تشخيصات بالسنة، وجدول تغيّر المستشفيات (100+ حالة خروج). نسبة cost-to-charge بالسنة ماتضافتش.

### خطوات البناء

1. غيّر اسم الصفحة لـ `10 Trends and Forecasting`.
2. أضف كروت KPI لـ `[Discharges YoY %]` و`[Charges YoY %]` و`[Costs YoY %]` وتغيّر `[Average LOS]`.
3. أضف line chart بالسنة لإجمالي حالات الخروج والرسوم والتكاليف. استخدم رسومات منفصلة لو المقاييس بتتعارض.
4. أضف جدول مستشفيات بحالات خروج السنة الحالية والسابقة ونسبة YoY. رتّب حسب التغيّر المطلق وطبّق فلتر حد أدنى للحجم.
5. أضف مقارنة تشخيصات بالسنة كـ legend والتشخيص كمحور؛ خلّيها على أعلى 10 أو استخدم small multiples.
6. أضف رسومات سنين لمتوسط الـ LOS ومتوسط تكلفة الحالة ونسبة cost-to-charge.
7. أضف 100% stacked area أو column chart لتركيبة الدفع بالسنة.
8. للتوقع:
   - استخدم الـ Analytics pane على سلسلة زمنية بحقل تاريخ بدقة زمنية حقيقية لو متاح.
   - الموديل فيه أربع نقاط سنوية (‎2018-2021‎) والـ Year مش حقل تاريخ، فالصفحة بتستخدم كروت سيناريو بدل توقع الـ Analytics pane.
   - اعرض فترة التوقع وقول إنها مش التزام إكلينيكي أو مالي.

### تحذير في التفسير

أربع نقاط سنوية مش كفاية لإثبات موسمية أو اتجاه طويل، و2020 جوه نزول الجائحة، فالنمو لحد 2021 جزء منه تعافي. كروت السيناريو بتكرر آخر تغيّر سنة بسنة لسنة كمان. اعتبرها تنبيه للتخطيط، مش تنبؤ.

## 14. قايمة فحص الجودة قبل دمج الصفحات

### الموديل والـ refresh

- الـ refresh بينجح.
- مفيش علاقات مكررة غير متوقعة أو غموض many-to-many.
- فلاتر السنة بتأثر على كل الـ visuals المقصودة.
- فلاتر المستشفى بتأثر على كل الـ visuals المقصودة.
- الفئات Unknown/الناقصة ظاهرة أو موثّقة.

### صحة الـ measures

- العدّادات بتستخدم `COUNTROWS` أو مفتاح الخروج على المستوى المقصود.
- إجمالي التكاليف والرسوم بيستخدم `SUM`.
- متوسط التكلفة والـ LOS بيستخدم متوسطات أو نسب صريحة حسب المناسب.
- النسب مش بتتجمع.
- measures الـ YoY بترجّع blank بدل قيمة مضللة لما السنة السابقة غايبة.

### صحة الـ visuals

- كل رسم ليه عنوان ووحدة واضحين.
- فلاتر Top N بتستخدم الـ measure المقصود.
- المتوسطات العالية بعينات صغيرة جدًا معلّمة.
- الـ tooltips فيها الحجم جنب التكلفة/الـ LOS.
- الـ slicers متجرّبة في تركيبتين على الأقل.
- الـ cross-highlighting مبيعملش مقام غلط واضح.

### صحة الحكاية

- الصفحة بتجاوب على الأسئلة المخصصة من غير ما تدّعي سببية.
- الصفحة فيها انتقال واضح لصفحات المسؤول الجاي.
- الصفحة فيها انعكاس تشغيلي أو اتنين، مش قايمة ملاحظات مش مترابطة.
- النتايج مبنية على قيم متحدّثة، مش افتراضات من الخطة.

### فحوصات أول فتح

1. الـ refresh بينجح، وعدد صفوف `gold Fact_Discharges` متسجّل.
2. الخريطة في صفحة 7 بتعرض فقاقيع. لو لأ، اسحب Latitude وLongitude تاني.
3. `Unmapped Facility Discharges` مش صفر وبيطابق صف المكتب الإقليمي الفاضي.
4. الـ disposition "Expired" وكود الشدة 4 (Extreme) بيرجّعوا عدّات مش صفر.
5. كل صفحة متفحّصة في تركيبتين slicers، ونص الكروت مش مقصوص على شاشتك.

## 15. بروتوكول تسليم مقترح للمساهمين الخمسة

1. حمزة بيعمل الـ measures المشتركة والثيم وستايل الـ slicers وتخطيط صفحة الهبوط الأول.
2. كل مساهم بيبني صفحتين بنفس الموديل ونفس اصطلاح التسمية.
3. كل مساهم بيسجّل:
   - تلات نتايج رئيسية.
   - ملحوظة واحدة عن حد أو جودة بيانات.
   - الفلاتر بالظبط المستخدمة في كل نتيجة رئيسية.
   - جملة واحدة بتنتقل للمساهم الجاي.
4. الفريق بيعمل refresh مشترك ومرور واحد على جودة الـ visuals.
5. الفريق بيستبدل الـ placeholders في حكاية العرض بأرقام متحقق منها.
6. الفريق بيقرر هل يضيف `Fact_CostTransparency` ويرجّع `BirthWeight` قبل ما يقدّم الأسئلة المقابلة كأنها كاملة.

# Ground Baseline Audit — تدقيق أرضية الجزيرة الأم

> **الحالة:** تدقيق هندسي أولي موثق؛ ليس اعتمادًا بصريًا نهائيًا.  
> **التاريخ:** 2026-12-15 · **الفرع:** `feature/procedural-paradise-prototype`  
> **مرجع الحالة:** [`PROJECT.md`](../PROJECT.md) · **الخطة الفنية:** [`JANNATI_GROUND_ENGINE_DIRECTION.md`](JANNATI_GROUND_ENGINE_DIRECTION.md)

## 1. الملفات التي تمت مراجعتها

- `lib/screens/jannati_3d_screen.dart`
- `lib/three/main_island_ground.dart`
- `lib/three/main_island_style.dart`
- `lib/three/meadow_asset_strategy.dart`
- `lib/three/nature_layout.dart`
- `lib/three/ground_texture.dart`
- `test/main_island_ground_test.dart`
- `test/main_island_style_test.dart`
- `test/main_ground_detail_test.dart`
- `pubspec.yaml`

وتمت مراجعة ملفات المصدر ذات الصلة في مراجع Jannati-Reference الستة. المراجعة مصدرية أولية، وليست نقلًا للأنظمة أو اعتمادًا بصريًا.

## 2. خريطة مكونات الأرضية

| الجزء | المصدر الحالي | الوظيفة | الحالة |
|---|---|---|---|
| سطح المرج والممر | `_buildNatureIsland`، indices 8–10 من `kNatureMeshPaths` | تحميل GLB، تطبيق transforms، وإضافة meshes إلى مجموعة الأرض | قائم؛ يلزم قياس bounds والتغطية في runtime |
| حدود الجزيرة | `kNatureOutline` في `nature_layout.dart` | مضلع XZ مغلق مستخرج من أصول المرج/الجبال/الشاطئ | قائم؛ يلزم التحقق من مطابقته للمحيط الفعلي |
| ارتفاع السطح | `MainIslandGroundSurface.heightAt` | barycentric sampling لمثلثات العالم مع spatial hash | قائم؛ لا يعيد normal أو biome |
| تغطية الأرض | `auditCoverage` داخل `_captureMainIslandGroundSurface` | أخذ عينات كل 2.5 وحدة مع استبعاد البحيرات والجبال والنهر | القياس موجود؛ النتيجة الفعلية تتطلب runtime logs |
| البحيرات | `kNatureLakes` و`kNatureWaterY` | أقراص ثابتة لاستبعاد الغرس ومستوى ماء | لا يوجد surface sampler موحد للضفة والماء |
| الجبال | `kNatureMountains` | دوائر footprint لاستبعاد الغرس | تقريب دائري؛ لا يتبع حدود mesh الجبل بدقة |
| النهر | `kCelestialRiverRoute` و`kCelestialRiverPlantClearance` | مسار تحليلي مستقل لاستبعاد الغرس | يجب قياس تطابقه مع هندسة الماء والجدار |
| الهضبة | ثوابت `_kPlateau*` و`_buildPlateauModel` و`_buildPlateauPaving` | bluff ورصف مستقلان عن sampler المرج | ارتفاع ثابت داخل footprint؛ حواف الالتقاء تحتاج قياسًا |
| الغطاء النباتي | `_buildMeadowFlora` و`_buildMeadowUnderstory` | توزيع إجرائي مع استبعاد المناطق المحظورة | يُنشأ قبل اكتمال تحميل الأرض ثم يُعاد ضبطه بعد sampler |
| قشرة الجزيرة | `_buildIslandShell` و`MainIslandStyle.cliffProfile` | حلقات جرف مشتقة من المحيط | منفصلة هندسيًا عن المرج؛ لا يوجد إثبات بصري بعدم وجود فجوات |
| الخامات | `ground_texture.dart` وأطالس GLB | خامات المرج والطحلب والماء والحصى والصخر | مصادر متعددة؛ لا نعيد تصميمها قبل تثبيت الهندسة |

## 3. حقائق مثبتة

1. شاشة الإنتاج تفصل البيئة عن الأرض في `natureEnvironmentGroup` و`natureGroundGroup`.
2. meshes السطح القابل للمشي هي indices 8 و9 و10 فقط.
3. التحويلات تُطبق على نسخ العناصر، ثم تُحوّل رؤوس المثلثات إلى world space عبر `matrixWorld`.
4. sampler يستخدم `kNatureOutline` وspatial hash بخلايا 4 وحدات، ويستبعد الوجوه ذات `upDot < 0.12`.
5. `heightAt` يعيد أعلى سطح مثلثي عند التداخل، لكنه لا يعيد normal.
6. فحص التغطية موجود بخطوة 2.5 وحدة ويظهر ملخصه في diagnostic HUD.
7. حدود البحيرات والجبال والنهر ومناطق الزراعة لا تزال قواعد منفصلة عن sampler.
8. Ground Style Lab اختياري خلف `showGroundStyleLab`؛ التجربة أُغلقت تخطيطيًا، لكن اعتمادياتها البرمجية لم تُحذف بعد.

## 4. مشكلة موارد مثبتة والإصلاح الأول

**المشكلة:** كل instance أرضية في مسارات النحت كان يحصل على `geometry.clone()`، كما أن طبقة micro-relief تنشئ `BufferGeometry` مستقلة. عند تبديل مجموعة الأرض، كان `_disposeGroundStyleGroup` يتخلص من المواد فقط، ولا يتخلص من هذه الهندسات الخاصة؛ ما يسمح بتراكم موارد GPU/CPU مع تبديلات متكررة.

**حدود الملكية:**
- هندسة GLB الأصلية في cache مشتركة؛ لا يجوز التخلص منها عند حذف instance أو مجموعة.
- هندسة النسخ المنحوتة وهندسة micro-relief مملوكة لمجموعة الأرض التي أنشأتها.

**الإصلاح المنفذ:** أضيف سجل ملكية هندسية لكل مجموعة أرضية. تُسجل فيه الهندسات المنسوخة والمولدة، ويجري التخلص منها عند teardown للمجموعة، مع إبقاء هندسة GLB المشتركة خارج عملية التخلص.

## 5. مسائل مفتوحة لا نفترض سلامتها

| الأولوية | المسألة | طريقة الحسم |
|---|---|---|
| P0 | bounds وplacement للأصول المرجعية والأصلية | تسجيل min/max والـtransforms بعد التحميل والتحويل |
| P0 | تغطية sampler للسطح المتوقع | قراءة coverage/uncovered coordinates/min-max من runtime |
| P0 | مطابقة `kNatureOutline` للمحيط المرئي | فحص نقاط المحيط مقابل triangles بعد التحويل |
| P1 | تطابق دوائر البحيرات والجبال مع المجسمات | قياس footprints عند الحواف |
| P1 | اتصال المرج بالقشرة والشاطئ | صور ثابتة ومقاطع قياس عند المحيط |
| P1 | اتصال الهضبة والرصف بالمرج | قياس فروق الارتفاع عند الحواف |
| P1 | تطابق مسار النهر التحليلي مع الماء والجدار | مقارنة عينات المسار بالهندسة المرئية |
| P1 | كثافة الغطاء النباتي وكلفة الرسم | إحصاء meshes/draw calls وقياس الأداء |
| P2 | توحيد height وnormal وsurface classification | إضافة normal مشتق من المثلث نفسه وتوحيد المستهلكين |

## 6. الدروس القابلة للنقل من المراجع

- **GeminIsland:** `getIslandInlandMargin` و`getIslandGroundHeight` يربطان حد الداخل والساحل والارتفاع في نموذج تحليلي واحد.
- **Alpine Peak:** شبكة corner heights مع BFS لفرض فروق ارتفاع محدودة بين الخلايا، وفرش sculpt مخصصة للتشكيل.
- **Pocket World:** `getSurfacePointAndNormal` و`sculptAtDirection` يربطان نقطة السطح والـnormal والتشكيل بمصدر واحد.
- **Clockwork Sanctum:** `channelProfileY` يُستخدم في بناء القناة وفي `getHeightAt`؛ المرجع يصرح بتطابق هندسة القناة والعينة التحليلية.
- **Pelican Campus:** `InstancedMesh` وأقنعة الاستبعاد و`customExcludeFn`؛ ننقل المبدأ بميزانية أقل بكثير من 120k.
- **Courier Field:** إدارة cache والملكية والتخلص من الموارد؛ مبدأ الملكية الصريحة مطبق في إصلاح الأرضية الأول.

## 7. مرحلة قياس bounds — أداة القياس أضيفت

أُضيف إلى شاشة الإنتاج تشخيص runtime يحسب من المثلثات الفعلية بعد تطبيق `matrixWorld`:

- حدود السطح الفعلية في العالم: `min/max X, Y, Z`.
- حدود `kNatureOutline` المرجعية للمقارنة في XZ.
- عدد زيارات الرؤوس والمثلثات الداخلة في sampler.
- بقيت نسبة التغطية والعينات غير المغطاة والارتفاعات المأخوذة من sampler كما هي.

تظهر القيم في شارة التشخيص أعلى المعاينة تحت سطر `GROUND`. القياسات لا تغيّر هندسة الأرض أو الخامات أو مواضع العناصر؛ إنها قراءة فقط. لا تُسجّل أرقام bounds ثابتة في هذه الوثيقة قبل تشغيل النسخة المنشورة وقراءة القيم الفعلية.

**الحالة:** أداة القياس مضافة؛ جمع القياسات الفعلية ومقارنة حدود المرج بالمحيط ما زالا مفتوحين.

## 8. الخطوة التالية

جمع قيم `WORLD BOUNDS` و`OUTLINE BOUNDS` و`GROUND coverage` من النسخة المنشورة، ثم تحديد أول mismatch مثبت. لا تضاف زخارف جديدة ولا يعاد تصميم الخامات قبل إغلاق فجوات السطح والحواف.

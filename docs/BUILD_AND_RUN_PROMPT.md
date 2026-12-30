# بروميت شامل: ابنِ المشروع وشغّله بعد رفعه على GitHub

> هذا الملف **بروميت جاهز للنسخ**. انسخ كل ما تحت السطر الأفقي وأعطه لأي وكيل برمجي
> (أو لمطوّر) يملك جهاز Windows عليه Delphi، وسيعرف وحده ما يجب فعله.

---

## المهمة (Mission)

لديك مستودع HeidiSQL معدّل على GitHub. مهمتك: **أن تُجمِّع المشروع فعليًا، وتُشغّله، وتتحقق من الميزتين الجديدتين فيه (باني الاستعلامات المرئي، وباني الاستعلامات بالكُتل/Blockly)، وتُصلح أي خطأ ترجمة يظهر — دون المساس بطبقة الاتصال بقواعد البيانات.**

### المستودع والفرع

```
https://github.com/Abdo12-del/HeidiSQL.git
branch: arena/1169b841-heidisql      (base: master @ 50d4bd2)
```

```powershell
git clone https://github.com/Abdo12-del/HeidiSQL.git
cd HeidiSQL
git checkout arena/1169b841-heidisql
git log --oneline -3
```
آخر الالتزامات المتوقعة: `b828d2e`, `5be7948`, `11e7b88`.

### ما أُضيف في هذا الفرع (سياق تحتاجه)

| الملف | الدور |
|---|---|
| `source/visualquerybuilder.pas` / `.dfm` | باني استعلامات **أصلي VCL** (بلوكات مرسومة يدويًا، بلا متصفح) |
| `source/blocklyhost.pas` / `.dfm` | نافذة تُضيف صفحة Blockly داخل البرنامج عبر WebView2 |
| `source/blocklyedge.pas` | **الوحدة الوحيدة** التي تلمس `Vcl.Edge` / WebView2 |
| `res/web/blockly-query-builder/` | صفحة HTML/CSS/JS + Blockly 13.5.1 مُضمَّن (يعمل أوفلاين) |
| `source/main.pas` / `main.dfm` | عنصران في قائمة Tools: `Visual query builder` و `Block query builder` |
| `build.php` | ينسخ الصفحة إلى `out/blockly/` ويكتشف `WebView2Loader.dll` ويضبط `VQB_WEBVIEW2` |
| `out/heidisql.iss` | يشحن `blockly\*` و `WebView2Loader.dll` (إن وُجد) |

**لا يوجد أي كود مُترجَم مُختبر مسبقًا.** كل تعديلات Delphi في هذا الفرع تحقّقت ستاتيكيًا فقط (توازن الروتينات، تقاطع DFM↔الوحدة، ASCII). مهمتك إغلاق هذه الفجوة.

---

## 1) المتطلبات على الجهاز

| المتطلب | ملاحظة |
|---|---|
| Windows 10/11 (x64) | المشروع Windows-only |
| **Delphi 12 Athens** (Studio 23.0) أو أحدث | `build.php` يفترض `C:\Program Files (x86)\Embarcadero\Studio\23.0\` — عدّل الثابت `STUDIO_DIR` إن كان إصدارك مختلفًا |
| **madExcept** | مسار `MAD_DIR` في أعلى `build.php` يجب أن يكون صحيحًا |
| حزمتا المشروع `synedit` و `virtualtreeview` | يُبنيهما `build.php` تلقائيًا (`SynEdit_R.dpk`, `VirtualTreesR.dpk`) |
| **PHP 8 CLI** في `PATH` | لتشغيل `php build.php` |
| حزمة **EdgeView2 SDK** من GetIt (اختيارية) | `Tools ▸ GetIt Package Manager ▸ ابحث EdgeView2 ▸ Install` — تضع `WebView2Loader.dll` في `<Studio>\Redist\win64\`. بدونها سيُبنى وضع المتصفح فقط |
| Microsoft Edge WebView2 Runtime | مثبّت افتراضيًا على Windows 11 ومعظم 10؛ وإلا حمّل «Evergreen Bootstrapper» من مايكروسوفت |
| InnoSetup 6 (اختياري) | فقط إن أردت إنشاء المُثبِّت |

---

## 2) البناء (اتبع الترتيب)

> ⚠️ **تحذير قبل البدء:** `build.php` يُنفّذ `git clean -dfx` في بدايته، أي أنه **يحذف كل ملف غير متتبَّع** في المستودع. إن كان لديك أي تعديل غير مُودَع، اعمل commit له أولًا.

```powershell
# 1) تأكد أن الشجرة نظيفة قبل البناء
git status --porcelain          # يجب أن تكون النتيجة فارغة

# 2) ابنِ
php build.php 2>&1 | Tee-Object -FilePath build.log
```

### ما يجب أن تراه في `build.log`

```
Block query builder: embedded mode enabled (VQB_WEBVIEW2), loader C:\...\Redist\win64\WebView2Loader.dll
```
أو (إن لم تكن EdgeView2 SDK مثبتة، وهذا مقبول):
```
Block query builder: browser mode, WebView2Loader.dll not found in the Redist folder
```

ثم:
```
Copy block query builder page...
Copy WebView2Loader.dll...            (فقط في الوضع المدمج)
Compile main project...
Rename to out\heidisql64.exe...
```

### النواتج المتوقعة

```
out/heidisql64.exe         ← البرنامج
out/blockly/index.html     ← صفحة باني الكُتل
out/WebView2Loader.dll     ← فقط إذا كان الوضع المدمج مفعّلًا
```

### بديل: البناء من داخل الـ IDE

افتح `packages\Delphi12.3\heidisql.dproj` ← Target: `Windows 64-bit` ← Build. لتفعيل الوضع المدمج في الـ IDE: أضف `VQB_WEBVIEW2` إلى
`Project ▸ Options ▸ Building ▸ Delphi Compiler ▸ Conditional defines`، ثم انسخ `WebView2Loader.dll` بجانب الـ exe (Build events ▸ Post-build):
```
copy /Y "C:\Program Files (x86)\Embarcadero\Studio\23.0\Redist\win64\WebView2Loader.dll" "$(OUTPUTDIR)"
```

### إذا فشلت الترجمة

أصلح الأخطاء في **أصغر نطاق ممكن**، والتزم بهذه القواعد:

1. أخطاء في `source/blocklyedge.pas` = متوقعة ومحتملة. هذه الوحدة تستخدم ثوابت `Vcl.Edge` و `Winapi.EdgeUtils` (`IsEdgeSupported`, `WebView2RuntimeInstalled`) و `Args.ArgsInterface.TryGetWebMessageAsString`. المطلوب:
   - افتح `Vcl.Edge.pas` و `Winapi.EdgeUtils.pas` من تثبيت Delphi عندك (`<Studio>\source\rtl\win`)، واقرأ التوقيع الحقيقي.
   - عدّل **داخل `blocklyedge.pas` فقط**: اسم الحدث، أو نوع الوسائط، أو اسم الدالة.
   - لا تعدّل `main.pas` أو `dbconnection.pas` بسبب ذلك.
   - إن لم يكن `TEdgeBrowser` متاحًا إطلاقًا: احذف سطر `{$IFDEF VQB_WEBVIEW2}` من `blocklyhost.pas` واترك وضع المتصفح — **الميزة تبقى صالحة**، فقط لا تكون مدمجة.
2. أخطاء في `source/blocklyhost.pas` = متوقعة أقل، لكنها بسيطة (أسماء أنواع JSON، أو `TTimer`، أو دوال `apphelpers`). أصلحها موضعيًا.
3. إن ظهر `Class TfrmBlocklyQueryBuilder not found` وقت التشغيل: تحقق من وجود `blocklyhost in '..\..\source\blocklyhost.pas' {frmBlocklyQueryBuilder},` في `packages\Delphi12.3\heidisql.dpr` ومن سطر الـ DCCReference في `heidisql.dproj`.
4. **ممنوع**: أي تعديل على `source/dbconnection.pas`, `dbstructures.*`, أو منطق تنفيذ الاستعلامات. أي إصلاح يجب أن يكون إضافيًا (additive) وليس هدمًا.
5. التزم بـ ASCII فقط داخل `.pas` و `.dfm` (لا حروف عربية، لا شرطات مطوّلة).

---

## 3) التشغيل والتحقق (Definition of Done)

شغّل:
```powershell
.\out\heidisql64.exe
```

### الاختبار أ — باني الاستعلامات الأصلي (VCL)

1. أنشئ جلسة على أي قاعدة (MySQL/MariaDB مثالية، أو PostgreSQL/SQLite/MSSQL/Firebird).
2. `Tools ▸ Visual query builder` — تظهر نافذة فيها شريط فئات ملوّن على اليسار (Scratch-style) وقائمة جداول.
3. اختر جدولًا ← انقر مزدوجًا على عمود ← يجب أن يُضاف إلى بطاقة **SELECT** ويظهر SQL أسفل النافذة.
4. أضف شرطًا من فئة WHERE، وجرّب `ORDER BY` ثم أزرار `^` / `v` لإعادة الترتيب.
5. زر **Send to editor** ← يجب أن يُنشئ تبويب استعلام جديدًا يحتوي الـ SQL ويُغلق النافذة.

**معيار النجاح:** SQL صحيح ومقتبس حسب المحرك (`` ` `` لماي، `"` لبوستجري، `[]` لـ MSSQL)، و `LIMIT`/`TOP` في المكان الصحيح.

### الاختبار ب — باني الكُتل (Blockly)

1. `Tools ▸ Block query builder`.
2. **الوضع المدمج:** تظهر صفحة Blockly داخل النافذة، وشريط الحالة يقول `Schema sent: <اسم القاعدة>، <عدد> tables`، وقائمة الجداول في الصفحة تحتوي جداول قاعدتك الحقيقية (لا `film`/`actor` التجريبية).
3. **وضع المتصفح:** تُفتح الصفحة في المتصفح مع تنبيه داخل النافذة، وزر `Paste SQL from clipboard` يعمل.
4. اسحب بلوكات: جدول ← أعمدة ← شرط ← ترتيب. يجب أن يتغير SQL في اللوحة السفلية لحظيًا.
5. اضغط `Run query` (أو زر `Run` في شريط النافذة) ← يُدرج الاستعلام في تبويب جديد ويُنفّذه، وتظهر النتائج في الشبكة.
6. بدّل قاعدة البيانات من قائمة `Database` ← يجب أن تُعاد الصفحة لمخطط جديد، وأن **تُحفظ** بلوكاتك إن بقيت على نفس القاعدة (زر `Refresh`).

**معيار النجاح:** جسر البيانات يعمل في الاتجاهين، ولا يظهر استعلام يشير إلى جداول غير موجودة.

### الاختبار ج — الصفحة وحدها (بدون البرنامج)

```powershell
python -m http.server 8000 --directory res\web\blockly-query-builder
```
افتح `http://localhost:8000` ← يجب أن تُبنى الصفحة بمخطط sakila التجريبي، وزر `Copy SQL` يعمل.

---

## 4) جدول أعطال شائع

| العرض | السبب المرجّح | العلاج |
|---|---|---|
| البرنامج لا يفتح إطلاقًا، رسالة عن `WebView2Loader.dll` | الوضع المدمج مفعّل والـ DLL غير موجود بجانب الـ exe | انسخ الـ DLL إلى `out\`، أو ابنِ بدون `VQB_WEBVIEW2` |
| النافذة تُفتح ومنطقة المتصفح رمادية | WebView2 Runtime غير مثبّت | ثبّت «WebView2 Evergreen Bootstrapper»، أو استخدم `Open in browser` |
| `0x80004005` من WebView2 | Runtime ناقص أو `UserDataFolder` غير قابل للكتابة | احذف `%LOCALAPPDATA%\HeidiSQL\WebView2` وأعد المحاولة |
| الصفحة فارغة بيضاء | `out\blockly\` غير موجود | `php build.php` أو انسخ `res\web\blockly-query-builder` إلى `out\blockly` |
| الصفحة تظهر لكن بلا مخطط حقيقي | الجسر لا يعمل، أو لا توجد جلسة نشطة | افتح جلسة أولًا، ثم أعد فتح النافذة |
| `Cannot set the dropdown's value to an unavailable option` في وحدة تحكم المتصفح | تحذير Blockly بعد تغيير المخطط | يُعالَج في `app.js` عبر `keepOption`؛ إن تكرر، تحقق من أن الأسماء تأتي من نفس المخطط |
| الترجمة ترفض `Args.ArgsInterface` | اختلاف إصدار `Vcl.Edge` | عدّل داخل `blocklyedge.pas` فقط حسب توقيع `<Studio>\source\rtl\win\Winapi.EdgeUtils.pas` |

---

## 5) التقرير المطلوب في النهاية

أعد التقرير بهذا الشكل بالضبط:

```
1) البيئة:      إصدار Delphi / إصدار WebView2 SDK / PHP
2) البناء:      نجح أم لا + آخر 30 سطرًا من build.log
3) الوضع:       embedded  أو  browser   (السطر الذي طبعه build.php)
4) التعديلات:   قائمة الملفات التي عدّلتها وأسبابها (diff موجز)
5) الاختبار أ:  نجح/فشل + ملاحظات
6) الاختبار ب:  نجح/فشل + ملاحظات + نص SQL الناتج
7) الاختبار ج:  نجح/فشل
8) المخاطر:     ما لم تستطع التحقق منه
9) حالات مفتوحة: قائمة بما يحتاج قرارًا من صاحب المشروع
```

**لا تُغلق المهمة قبل** أن تذكر بصراحة أي بند لم تنجح في اختباره، وأي تعديل أجريته خارج `blocklyhost.pas` / `blocklyedge.pas` / `app.js`.

---

## 6) خريطة سريعة للكود (للمراجعة)

```
main.pas
  uses ... blocklyhost;                       ← سطر 26
  actBlocklyQueryBuilderExecute               ← سطر 2973
blocklyhost.pas
  FormCreate          اختيار الوضع (مدمج/متصفح) + TTimer لإعادة دفع المخطط
  BuildSchemaJSON     TDBObject → JSON (سقف 200 جدول)
  PushSchema          VQB.setDialect + VQB.receiveSchema عبر ExecuteScript
  EdgeMessage         ready / run / insert / sql
  SendSQLToEditor     Tab.Memo.Text := SQL ثم actExecuteQueryExecute
blocklyedge.pas
  TBlocklyEdgeHost    CreateBrowser / Navigate / ExecuteScript / OnMessage
app.js
  setSchema/receiveSchema, starterQuery, loadSchemaExample, keepOption
```

**نهاية البروميت.**

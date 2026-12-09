# التثبيت عبر TestFlight من الآيفون فقط

بدك حساب مطوّر Apple مدفوع. كل الخطوات من متصفح الآيفون (إذا صفحة ما اشتغلت،
اختر "طلب موقع سطح المكتب").

> **مهم:** لا تبعت المفتاح (`.p8`) لحدا ولا تحطه بأي محادثة. مكانه الوحيد أسرار GitHub.

## 1) سجّل المعرّفات
developer.apple.com/account ← Certificates, Identifiers & Profiles ← Identifiers ← زر +

1. **App Groups** — المعرّف: `group.com.malekalhamwe56.PlayStream.shared`
2. **App IDs** (نوع App) — Bundle ID صريح: `com.malekalhamwe56.PlayStream`
3. **App IDs** (نوع App) — Bundle ID صريح:
   `com.malekalhamwe56.PlayStream.playstreamwidgetextension`

بالمعرّفين 2 و3: فعّل **App Groups**، ثم **Configure/Edit** واختر المجموعة من الخطوة 1، واحفظ.

## 2) أنشئ التطبيق
appstoreconnect.apple.com ← Apps ← + ← New App

- Platform: iOS
- Name: أي اسم غير مستعمل (مثلاً `Malek Stream`)، بدون كلمة PlayStation.
- Bundle ID: `com.malekalhamwe56.PlayStream`
- SKU: أي نص، مثلاً `playstream1`

## 3) أنشئ مفتاح API
App Store Connect ← Users and Access ← Integrations ← App Store Connect API ← Team Keys ← +

- أول مرة ممكن يطلب منك **Request Access**.
- الدور: **Admin** (التوقيع السحابي ما بيشتغل بأقل منه).
- احفظ **Key ID** و **Issuer ID**، ونزّل ملف `.p8` (بيتنزّل مرة وحدة فقط).
- لفتحه على الآيفون: بتطبيق "الملفات" غيّر امتداده إلى `.txt` وانسخ **كل** النص.

وجيب **Team ID** من: developer.apple.com/account ← Membership details.

## 4) حط الأسرار بـ GitHub
github.com/malekalhamwe56-stack/playstream ← Settings ← Secrets and variables ← Actions ←
New repository secret. أربعة أسرار بهالأسماء بالضبط:

| الاسم | القيمة |
|---|---|
| `ASC_KEY_ID` | Key ID |
| `ASC_ISSUER_ID` | Issuer ID |
| `ASC_KEY_P8` | كل محتوى ملف `.p8` مع سطري BEGIN و END |
| `APPLE_TEAM_ID` | Team ID |

## 5) ابدأ الرفع
اطلب من Claude يبدأ الرفع، أو من GitHub أنشئ فرعاً اسمه `testflight` من الفرع
`pairing-and-streaming`.

## 6) ثبّت
1. ثبّت تطبيق **TestFlight** من App Store.
2. بعد ما يخلص الرفع والمعالجة: App Store Connect ← تطبيقك ← TestFlight.
3. إذا ظهر **Missing Compliance** جاوب على أسئلة التشفير بصدق (التطبيق بيستعمل تشفيراً
   عبر محرك البث).
4. Internal Testing ← + ← أنشئ مجموعة وأضف نفسك، ثم افتح الدعوة بـ TestFlight.

بعدين كمّل الربط من [PLAY-AR.md](PLAY-AR.md) من الخطوة 3.

## ملاحظات
- كل نسخة بتشتغل 90 يوم.
- هالنسخة **للاختبار الداخلي لك فقط**. لا تنشرها على App Store: محرك البث مرخّص AGPL،
  والاسم والعلامة تبع PlayStation مو إلنا.
- بعد ما تخلص، فيك تلغي مفتاح API من نفس الصفحة، وتعمل غيره وقت بدك نسخة جديدة.

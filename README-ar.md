# جملتي kr — iOS + Android
المعرّف في الاثنين: com.myompany.jumlatikr  (مطابق تمامًا لـ Bundle ID في App Store Connect)

## الخطوات (على Mac، مع Node و Xcode و Android Studio)
1. npm install
2. npx cap add ios
3. npx cap add android
4. npx cap sync

## iOS — أضف إلى ios/App/App/Info.plist
<key>NSCameraUsageDescription</key>
<string>نستخدم الكاميرا لقراءة الباركود و QR</string>
ثم: npx cap open ios  ← Signing: اختر Team الخاص بك ← Product > Archive ← Distribute.

## Android — أضف إلى android/app/src/main/AndroidManifest.xml (داخل <manifest>)
<uses-permission android:name="android.permission.CAMERA" />
<uses-permission android:name="android.permission.INTERNET" />
<uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION" />
<uses-permission android:name="android.permission.ACCESS_FINE_LOCATION" />
<uses-feature android:name="android.hardware.location.gps" android:required="false" />
ثم: npx cap open android ← Build > Generate Signed Bundle (AAB).
applicationId يُؤخذ تلقائيًا من appId = com.myompany.jumlatikr.

## ملاحظة
بعد تعديل www/ شغّل: npx cap sync


## سياسة المزامنة المطبقة في هذه النسخة
- أثناء فتح التطبيق: تحديث الكتالوج كل 3 دقائق وبيانات الحساب كل 10 دقائق، مع منع تداخل عمليات التحديث.
- عند الرجوع للتطبيق أو فتحه من جديد أو عودة الإنترنت: إعادة جلب بيانات الكتالوج والحساب والطلبات فوراً.
- عند فشل الاتصال: إعادة المحاولة بتدرج زمني مع عشوائية بسيطة، وتتوقف المحاولات أثناء عدم الاتصال أو عندما يكون التطبيق بالخلفية.
- الطلبات لديها أيضاً آلية متابعة وإعادة إرسال محلية موجودة في طبقة البيانات؛ لا يتم الاعتماد على مؤقتات تعمل في الخلفية على iOS.

## إشعارات Push عبر OneSignal (مُدمجة في هذه النسخة)
الربط: التطبيق يستدعي OneSignal.login(<معرّف مستخدم Supabase>) فيصبح external_id. السيرفر يرسل للمستخدمين بمعرّفاتهم مباشرة، لذلك لا يوجد جدول توكنات ولا RPC تسجيل ولا تعديل على store-api.

### خطوات التفعيل
1. OneSignal ← New App ← Native Mobile App. من Settings ← Platforms:
   - Apple iOS: ارفع مفتاح APNs (.p8) مع Key ID و Team ID.
   - Google Android: ارفع service account JSON من Firebase (Project settings ← Service accounts). مشروع Firebase القديم "jumlati" يصلح.
2. في www/index.html App ID مضبوط مسبقاً (داخل وسم jk-push)، غيّره فقط إذا أنشأت تطبيق OneSignal جديداً.
3. npm install ثم npx cap add ios / android ثم npx cap sync.
   - Xcode: Signing & Capabilities ← + Push Notifications ← + Background Modes ← Remote notifications.
   - يُنصح بإضافة OneSignal Notification Service Extension و App Group (حسب دليل OneSignal لـ iOS) للشارة وتأكيد التسليم.
   - Android: أضف <uses-permission android:name="android.permission.POST_NOTIFICATIONS" /> في AndroidManifest.xml.
4. Supabase:
   supabase secrets set ONESIGNAL_APP_ID="..." ONESIGNAL_REST_API_KEY="..." PUSH_WEBHOOK_SECRET="سر-طويل"
   supabase functions deploy send-push --no-verify-jwt
   ثم في SQL Editor: update public.push_config set secret = 'نفس-السر' where id = 1;
5. الـ triggers (supabase/sql/02_push_triggers.sql) ترسل عند: طلب جديد، تغيّر حالة الطلب، تغيّر رصيد المحفظة.
الـ payload عام ولا يحمل بيانات مالية أو شخصية؛ التطبيق يجلب التفاصيل بعد التحقق من الصلاحيات.


## فصل قراءة بيانات المتاجر (v277 secure reads)
- الكتالوج العام يقرأ من `store_public` فقط، وهي واجهة تعرض الأعمدة العامة للمتاجر النشطة وغير الموقوفة.
- بيانات المتجر الذي يديره المستخدم تقرأ من `my_stores`، وتعيد بيانات المالك كاملة للمالك، وتخفي `owner_id` و`client_request_id` عن الموظفين.
- تم تحديث `public-cache` لإرجاع الأعمدة العامة المطلوبة فقط واستبعاد المتاجر الموقوفة.
- تم تحديث `store-api` للسماح بقراءة `store_public` و`my_stores`.
- **مهم:** ملف `12_stores_read_cutover.sql` مرحلة أخيرة؛ لا تشغّله إلا بعد بناء ونشر هذا الإصدار وتحديث العملاء، لأنه يسحب القراءة المباشرة من جدول `stores` وقد يمنع الإصدارات القديمة من العمل.


## مزامنة الصفحات من السيرفر

أُضيفت طبقة `jk-page-entry-sync` لتحديث بيانات الصفحة النشطة عند الانتقال إليها، وعند تشغيل التطبيق، والعودة من الخلفية، وعودة الإنترنت. تعرض الواجهة بيانات الكاش أولاً ثم تجلب الأحدث من خلال `JKDB.refresh` وتمرر النتيجة إلى `jkApplyScope` دون إعادة تشغيل التطبيق. تحافظ على مسار العمل دون اتصال، وتمنع تكرار طلبات الصفحة نفسها خلال فترة قصيرة. لا يتطلب هذا التعديل تغيير قاعدة البيانات أو Edge Functions.

## مفاتيح الميزات (v566)
جدول `public.feature_flags` يتحكم في ظهور كل ميزة لكل دولة بدون تحديث التطبيق: `hidden` مخفية، `pilot` لمتاجر محددة، `open` للجميع. السيرفر يمنع الميزة المغلقة أيضاً. من SQL Editor:

    select private.set_feature('returns','LY','open');
    select private.set_feature('agency','LY','pilot', array[232,233]);
    select private.set_feature('returns','ALL','hidden');

أي ميزة جديدة تُضاف في ثلاثة أماكن: صف في الجدول، وtrigger في السيرفر، وسطر في `jk-ff-css` أو `jk-ff-ui`.

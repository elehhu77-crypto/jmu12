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
ثم: npx cap open android ← Build > Generate Signed Bundle (AAB).
applicationId يُؤخذ تلقائيًا من appId = com.myompany.jumlatikr.

## ملاحظة
بعد تعديل www/ شغّل: npx cap sync


## سياسة المزامنة المطبقة في هذه النسخة
- أثناء فتح التطبيق: تحديث الكتالوج كل دقيقة وبيانات الحساب كل 5 دقائق، مع منع تداخل عمليات التحديث.
- عند الرجوع للتطبيق أو فتحه من جديد أو عودة الإنترنت: إعادة جلب بيانات الكتالوج والحساب والطلبات فوراً.
- عند فشل الاتصال: إعادة المحاولة بتدرج زمني مع عشوائية بسيطة، وتتوقف المحاولات أثناء عدم الاتصال أو عندما يكون التطبيق بالخلفية.
- الطلبات لديها أيضاً آلية متابعة وإعادة إرسال محلية موجودة في طبقة البيانات؛ لا يتم الاعتماد على مؤقتات تعمل في الخلفية على iOS.

## إشعارات Push عبر OneSignal (مُدمجة في هذه النسخة)
الربط: التطبيق يستدعي OneSignal.login(<معرّف مستخدم Supabase>) فيصبح external_id. السيرفر يرسل للمستخدمين بمعرّفاتهم مباشرة، لذلك لا يوجد جدول توكنات ولا RPC تسجيل ولا تعديل على store-api.

### خطوات التفعيل
1. OneSignal ← New App ← Native Mobile App. من Settings ← Platforms:
   - Apple iOS: ارفع مفتاح APNs (.p8) مع Key ID و Team ID.
   - Google Android: ارفع service account JSON من Firebase (Project settings ← Service accounts). مشروع Firebase القديم "jumlati" يصلح.
2. في www/index.html ضع App ID بدل ONESIGNAL_APP_ID_HERE (داخل وسم jk-push).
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


## التحميل التلقائي عند التمرير
- تظهر أول 10 متاجر، ثم تُحمّل 10 متاجر إضافية تلقائياً عند الاقتراب من نهاية القائمة.
- يبقى زر «تحميل المزيد» كخيار احتياطي، ويعمل أيضاً مع الأجهزة التي لا تدعم IntersectionObserver.
- عند تغيير البحث أو المدينة أو التصنيف أو الفلاتر، تعود القائمة إلى أول 10 سجلات.

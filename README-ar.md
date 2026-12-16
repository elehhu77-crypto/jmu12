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

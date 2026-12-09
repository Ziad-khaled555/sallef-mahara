# سلّف مهارة — sallef mahara

علّم اللي بتعرفه، واتعلّم اللي نفسك فيه — بالوقت مش بالفلوس.

تطبيق واحد بنسختين من نفس الكود:

- **نسخة الويب** اللي بتشتغل على لينك (موبايل ولابتوب) وبتتستضاف على GitHub Pages.
- **نسخة أندرويد** (APK) بتتغلّف بـ [Capacitor](https://capacitorjs.com) من نفس مجلد `www` بالظبط.

مفيش سيرفر خاص بالتطبيق ومفيش SSR: كل حاجة client-side وبتتكلم مع Supabase مباشرة.

## بنية الريبو

```
www/                     ← النسخة الواحدة من التطبيق (هي اللي بتتنشر على الويب وبتتغلّف في الـAPK)
  index.html             ← التطبيق كله
  config.js              ← إعدادات Supabase والنسخة
  sw.js                  ← service worker (شبكة-أولاً، مش بيخزّن index.html)
  manifest.json          ← بيانات التطبيق (PWA)
  icon-192.png / icon-512.png
capacitor.config.ts      ← إعداد تغليف أندرويد
package.json             ← أدوات Capacitor
supabase/migrations/     ← كل تغييرات قاعدة البيانات
.github/workflows/
  pages.yml              ← نشر نسخة الويب على GitHub Pages
  android.yml            ← بناء APK على GitHub Actions
```

`www/` هو المصدر الوحيد. أي تعديل فيه بيوصل للويب (بعد النشر) وللـAPK (بعد البناء) من غير أي نسخ تانية.

## قاعدة البيانات (Supabase)

المشروع: `sallef-mahara` (`xsmtszexmzerghromxjr`).

طبّق الـmigration مرة واحدة من SQL Editor:

```
supabase/migrations/0001_release_v1.sql
```

بيعمل:

- `profiles.verify_status / verify_note / verify_at` — مسار طلب التوثيق.
- `sessions.meeting_url` — لينك Google Meet أو Zoom للجلسة.
- `analytics_events` + `analytics_overview()` — إحصائيات أول-طرف.
- `admin_delete_user(uuid)` — حذف حساب من نسخة المالك.
- تحديث `protect_profile()` — المستخدم ما يقدرش يعدّل شارة التوثيق أو الحظر بتاعه.

### تفعيل حساب المالك

نسخة المالك بتتفتح بـ9 دوسات على رقم الإصدار في **الإعدادات**، لكن الفتح نفسه بيتحقق من `is_admin()` على السيرفر. عشان حساب يبقى مالك، لازم يبقى في جدول `app_admins`:

```sql
insert into public.app_admins (user_id, note)
select id, 'owner' from auth.users where email = 'OWNER_EMAIL_HERE'
on conflict (user_id) do nothing;
```

من غير السطر ده، الـ9 دوسات مش بتفتح حاجة (وده المقصود: الإخفاء مش بديل عن التحقق على السيرفر).

## نشر نسخة الويب

1. Repo → **Settings → Pages → Build and deployment → Source: GitHub Actions**.
2. أي push على `main` فيه تغيير في `www/` بينشر تلقائيًا عبر `.github/workflows/pages.yml`.
3. اللينك: `https://<owner>.github.io/sallef-mahara/`

التحديثات بتوصل لكل الناس بمجرد refresh: مفيش نسخة مخزّنة من `index.html`، والـservice worker بيسجّل بـ`updateViaCache: 'none'` وبيعمل reload مرة واحدة لما نسخة جديدة تاخد التحكم.

## بناء APK

### على GitHub Actions (من غير أي أدوات محلية)

Repo → **Actions → Build Android APK → Run workflow**. الـworkflow:

- بيثبّت Node 20 + JDK 17 + Android SDK.
- بيعمل `npx cap add android` و`npx cap sync android` (بينسخ `www/` جوه المشروع).
- بيبني `assembleDebug` ويرفع الـAPK كـartifact اسمه `sallef-mahara-apk`.
- لو حبيت نسخة موقّعة: ضيف Secrets دي:
  `ANDROID_KEYSTORE_BASE64` (keystore متحوّل بـ`base64 -w0`)،
  `ANDROID_KEYSTORE_PASSWORD`، `ANDROID_KEY_ALIAS`، `ANDROID_KEY_PASSWORD`.
  ساعتها بيطلع `assembleRelease` موقّع كمان.

### على جهازك

```bash
npm install
npx cap add android      # مرة واحدة
npx cap sync android     # بعد أي تعديل في www/
cd android && ./gradlew assembleDebug
# الناتج: android/app/build/outputs/apk/debug/app-debug.apk
```

محتاج JDK 17 + Android SDK (Android Studio).

## حاجات لازم تتظبط وقت التغليف (مش بتأثر على نسخة الويب)

- **لينك الميت/الزوم**: `window.open` جوه WebView لازم يتفتح في المتصفح الخارجي. الحل: `@capacitor/browser` واستدعاء `Browser.open({url})` بدل `window.open`، أو `server.hostname` مع `allowNavigation` في `capacitor.config.ts`.
- **الإشعارات (Web Push)**: مش شغالة جوه WebView أندرويد. لو مطلوبة في التطبيق، محتاجة plugin native (`@capacitor/push-notifications`) + FCM.
- **الرفع من الكاميرا/المعرض**: `<input type="file">` شغال، بس محتاج صلاحيات الكاميرا في `AndroidManifest.xml`.

## نسخة المالك (9 دوسات)

- البلاغات: عرض، حل/تجاهل، حذف المحتوى، حظر الكاتب، حذف الحساب.
- طلبات التوثيق: موافقة (بتظهر الشارة) أو رفض.
- الحسابات: بحث بالاسم، حظر/فك حظر، توثيق مباشر، حذف حساب نهائي.
- الإحصائيات: فتحات التطبيق، أجهزة مختلفة، حسابات، نشِط آخر 7 أيام، اللي رجعوا، تسجيلات، رسم 14 يوم.

## الإحصائيات

جدول `analytics_events` بيتسجل فيه `open` / `signup` / `login` بس، بمعرّف جهاز عشوائي في `localStorage` (مفيش كوكيز ومفيش أي خدمة خارجية). القراءة للمالك فقط عن طريق `analytics_overview()`.

## الدفع

مش مربوط بأي بوابة دفع. مكانه محفوظ في التطبيق لحد ما تتحسم البوابات.

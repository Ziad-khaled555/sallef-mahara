// سلّف مهارة — إعدادات النسخة الحقيقية (Supabase)
window.CONFIG = {
  mode: 'supabase',
  supabaseUrl: 'https://xsmtszexmzerghromxjr.supabase.co',
  supabaseKey: 'sb_publishable_kj8DDe6tUMJlGEUmqp2wCg_XEEERIbJ',
  supportEmail: '',          // يتحدد من المالك بعدين
  starterHours: 0,
  emailCode: false,          // كود على الإيميل بدل الدخول المباشر — يحتاج مزود إيميل شغال الأول
  oauth: { google: true },   // مزود جوجل شغال في سوبابيز (Client ID و Secret متسجلين هناك). false = الزرار يختفي
  testMode: false,
  vapidPublicKey: 'BKgZljb4msRfGg59YisT0qn7fUt9SI0veUs2cx-9hnVAj5MYs7ap8VcxUoguV-dgNHlFo8tS7oyqvVprKRSfw-w',
  buildLabel: 'v1.0.4',
  ownerTapCount: 9,
  // بوابة الدفع: مكان واحد بس. لما البوابة تتوصل، enabled تبقى true و checkoutUrl يتبني.
  PAYMENT: {
    provider: 'easykash',
    enabled: false,          // الدفع مقفول لحد ما الحساب يتفتح
    badgePrice: 120,         // سعر الشارة
    buyerFee: 5,             // رسوم على المشتري (5 جنيه)
    sellerFeePct: 3.5,       // نسبة البوابة من البائع
    checkoutUrl: ''          // يتحدد لما البوابة تتوصل، مش هيحصل تخمين هنا
  }
};

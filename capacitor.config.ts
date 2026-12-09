import type { CapacitorConfig } from '@capacitor/cli';

/**
 * التطبيق نسخة واحدة client-side. نفس مجلد www اللي بيطلع عليه GitHub Pages
 * هو اللي بيتغلّف جوه الـAPK، فمفيش نسختين من الكود.
 */
const config: CapacitorConfig = {
  appId: 'com.sallef.mahara',
  appName: 'سلّف مهارة',
  webDir: 'www',
  android: {
    allowMixedContent: false
  },
  server: {
    androidScheme: 'https'
  }
};

export default config;

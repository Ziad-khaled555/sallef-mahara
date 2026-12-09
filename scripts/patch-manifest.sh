#!/usr/bin/env bash
# Adds the com.sallef.mahara://reset deep link filter to the generated Android manifest.
set -euo pipefail
M=android/app/src/main/AndroidManifest.xml
python3 - "$M" <<'PY'
import sys
m=sys.argv[1]; s=open(m).read()
if 'com.sallef.mahara' in s: print('already patched'); raise SystemExit
filt='''            <intent-filter>
                <action android:name="android.intent.action.VIEW" />
                <category android:name="android.intent.category.DEFAULT" />
                <category android:name="android.intent.category.BROWSABLE" />
                <data android:scheme="com.sallef.mahara" android:host="reset" />
            </intent-filter>
            <intent-filter>
                <action android:name="android.intent.action.VIEW" />
                <category android:name="android.intent.category.DEFAULT" />
                <category android:name="android.intent.category.BROWSABLE" />
                <data android:scheme="com.sallef.mahara" android:host="auth" />
            </intent-filter>
'''
s=s.replace('</activity>', filt+'        </activity>',1)
open(m,'w').write(s); print('patched')
PY

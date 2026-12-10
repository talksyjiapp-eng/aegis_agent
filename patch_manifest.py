import xml.etree.ElementTree as ET

p = "android/app/src/main/AndroidManifest.xml"
txt = open(p).read()

perms = '''    <uses-permission android:name="android.permission.INTERNET"/>
    <uses-permission android:name="android.permission.RECORD_AUDIO"/>
    <uses-permission android:name="com.termux.permission.RUN_COMMAND"/>
    <queries>
        <package android:name="com.termux" />
        <package android:name="com.instagram.android" />
        <package android:name="com.whatsapp" />
        <package android:name="com.google.android.youtube" />
    </queries>
'''

srv = '''        <service
            android:name=".AegisAccessibilityService"
            android:permission="android.permission.BIND_ACCESSIBILITY_SERVICE"
            android:exported="true">
            <intent-filter>
                <action android:name="android.accessibilityservice.AccessibilityService" />
            </intent-filter>
            <meta-data
                android:name="android.accessibilityservice"
                android:resource="@xml/aegis_accessibility_config" />
        </service>
'''

if "android.permission.RECORD_AUDIO" not in txt:
    txt = txt.replace("<application", perms + '<application android:usesCleartextTraffic="true"', 1)
if "AegisAccessibilityService" not in txt:
    txt = txt.replace("</application>", srv + "    </application>", 1)

open(p, "w").write(txt)
print("XML_MANIFEST_OK")

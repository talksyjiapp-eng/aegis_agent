import os

p = "android/app/src/main/AndroidManifest.xml"
txt = open(p).read()

perms = """    <uses-permission android:name="android.permission.INTERNET"/>
    <uses-permission android:name="android.permission.RECORD_AUDIO"/>
    <uses-permission android:name="android.permission.QUERY_ALL_PACKAGES"/>
    <uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>
    <uses-permission android:name="android.permission.READ_MEDIA_IMAGES"/>
    <uses-permission android:name="com.termux.permission.RUN_COMMAND"/>
"""

srv = """        <service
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
"""

if "android.permission.QUERY_ALL_PACKAGES" not in txt:
    txt = txt.replace("<application", perms + '<application android:usesCleartextTraffic="true"', 1)
if "AegisAccessibilityService" not in txt:
    txt = txt.replace("</application>", srv + "    </application>", 1)

open(p, "w").write(txt)

for gpath in ["android/app/build.gradle.kts", "android/app/build.gradle"]:
    if os.path.exists(gpath):
        gtxt = open(gpath).read()
        gtxt = gtxt.replace("minSdk = flutter.minSdkVersion", "minSdk = 24")
        gtxt = gtxt.replace("minSdkVersion flutter.minSdkVersion", "minSdkVersion 24")
        open(gpath, "w").write(gtxt)

print("MANIFEST_AND_GRADLE_100_CLEAN")


# Disable release lintVital checks that crash on third-party plugins (e.g. image_picker_android)
for gf in ["android/app/build.gradle.kts", "android/app/build.gradle"]:
    if os.path.exists(gf):
        gtxt = open(gf).read()
        if "checkReleaseBuilds" not in gtxt:
            if gf.endswith(".kts"):
                gtxt += "\nandroid {\n    lint {\n        checkReleaseBuilds = false\n        abortOnError = false\n    }\n}\n"
            else:
                gtxt += "\nandroid {\n    lintOptions {\n        checkReleaseBuilds false\n        abortOnError false\n    }\n}\n"
            open(gf, "w").write(gtxt)

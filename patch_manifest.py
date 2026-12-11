import os
import re

# A. Patch AndroidManifest.xml for Android 15 permissions, cleartext localhost, and package queries
manifest_path = "android/app/src/main/AndroidManifest.xml"
if os.path.exists(manifest_path):
    m = open(manifest_path, encoding="utf-8").read()
    perms = [
        '<uses-permission android:name="android.permission.INTERNET"/>',
        '<uses-permission android:name="android.permission.RECORD_AUDIO"/>',
        '<uses-permission android:name="android.permission.SYSTEM_ALERT_WINDOW"/>',
        '<uses-permission android:name="android.permission.FOREGROUND_SERVICE"/>',
        '<uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>',
        '<uses-permission android:name="com.termux.permission.RUN_COMMAND"/>',
        '<uses-permission android:name="android.permission.QUERY_ALL_PACKAGES"/>',
    ]
    for p in perms:
        if p not in m:
            m = m.replace("<application", f"    {p}\n    <application", 1)

    if 'usesCleartextTraffic' not in m:
        m = m.replace("<application", '<application android:usesCleartextTraffic="true"', 1)

    service_xml = """
        <service
            android:name=".AegisAccessibilityService"
            android:permission="android.permission.BIND_ACCESSIBILITY_SERVICE"
            android:exported="true">
            <intent-filter>
                <action android:name="android.accessibilityservice.AccessibilityService" />
            </intent-filter>
            <meta-data
                android:name="android.accessibilityservice"
                android:resource="@xml/accessibility_service_config" />
        </service>
    """
    if "AegisAccessibilityService" not in m:
        m = m.replace("</application>", f"{service_xml}\n    </application>")

    open(manifest_path, "w", encoding="utf-8").write(m)

# B. Disable lintVitalAnalyzeRelease across ALL subprojects (fixes :image_picker_android crash)
for root_gradle in ["android/build.gradle.kts", "android/build.gradle"]:
    if os.path.exists(root_gradle):
        rg = open(root_gradle, encoding="utf-8").read()
        if "lintVitalAnalyzeRelease" not in rg:
            if root_gradle.endswith(".kts"):
                rg += '\nsubprojects {\n    tasks.matching { it.name.contains("lintVital") }.configureEach {\n        enabled = false\n    }\n}\n'
            else:
                rg += '\nsubprojects {\n    tasks.matching { it.name.contains("lintVital") }.configureEach {\n        enabled = false\n    }\n}\n'
            open(root_gradle, "w", encoding="utf-8").write(rg)

# C. Ensure app/build.gradle also disables release lint abort
for app_gradle in ["android/app/build.gradle.kts", "android/app/build.gradle"]:
    if os.path.exists(app_gradle):
        ag = open(app_gradle, encoding="utf-8").read()
        if "checkReleaseBuilds" not in ag:
            if app_gradle.endswith(".kts"):
                ag += '\nandroid {\n    lint {\n        checkReleaseBuilds = false\n        abortOnError = false\n    }\n}\n'
            else:
                ag += '\nandroid {\n    lintOptions {\n        checkReleaseBuilds false\n        abortOnError false\n    }\n}\n'
            open(app_gradle, "w", encoding="utf-8").write(ag)

print("MANIFEST_AND_ALL_SUBPROJECT_LINT_PATCHED")

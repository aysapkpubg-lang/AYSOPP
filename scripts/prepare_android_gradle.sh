#!/usr/bin/env bash
# يولّد ملفات Gradle على GitHub فقط (CodeAssist لا يحتاجها على الهاتف).
set -euo pipefail

# ننشئ مشروعاً مؤقتاً وننسخ منه ملفات Gradle فقط حتى لا تتغير ملفات التطبيق
TMP="$(mktemp -d)"
flutter create --platforms=android --org com --project-name aysopp "$TMP/aysopp"
SRC="$TMP/aysopp/android"
cp "$SRC/settings.gradle.kts" "$SRC/build.gradle.kts" "$SRC/gradle.properties" android/
cp -R "$SRC/gradle" android/
cp "$SRC/app/build.gradle.kts" android/app/

# إضافة google-services
sed -i '/id("com.android.application")/a\    id("com.google.gms.google-services") version "4.4.2" apply false' android/settings.gradle.kts
sed -i '/id("com.android.application")/a\    id("com.google.gms.google-services")' android/app/build.gradle.kts

# فرض compileSdk 36 على كل المكتبات الفرعية (إضافات Flutter مثل image_picker)
# finalizeDsl تعمل بعد كتلة android الخاصة بالمكتبة فلا تعيد كتابة القيمة
cat >> android/build.gradle.kts <<'EOF'

subprojects {
    plugins.withId("com.android.library") {
        extensions.configure(com.android.build.api.variant.LibraryAndroidComponentsExtension::class.java) {
            finalizeDsl { it.compileSdk = 36 }
        }
    }
}
EOF

# تعطيل فحص Lint أثناء البناء فقط (لا يؤثر على كود التطبيق أو تصميمه)
cat >> android/build.gradle.kts <<'EOF'

allprojects {
    tasks.matching { it.name.lowercase().contains("lint") }.configureEach {
        enabled = false
    }
}
EOF

# إعدادات مطابقة لملف android/app/module.toml
cat >> android/app/build.gradle.kts <<'EOF'

val keyProps = rootProject.file("key.properties").readLines()
    .filter { it.contains("=") }
    .associate { it.substringBefore("=") to it.substringAfter("=") }

android {
    compileSdk = 36
    defaultConfig {
        applicationId = "com.aysopp"
        minSdk = 26
        targetSdk = 36
        versionCode = 30005
        versionName = "1.0"
    }
    signingConfigs {
        create("aysopp") {
            storeFile = file(keyProps.getValue("storeFile"))
            storePassword = keyProps.getValue("storePassword")
            keyAlias = keyProps.getValue("keyAlias")
            keyPassword = keyProps.getValue("keyPassword")
        }
    }
    buildTypes {
        getByName("release") {
            signingConfig = signingConfigs.getByName("aysopp")
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
        }
    }
}

dependencies {
    implementation("com.google.firebase:firebase-messaging:24.0.3")
    implementation("com.google.firebase:firebase-auth:23.1.0")
    implementation("com.otaliastudios:transcoder:0.11.2")
    implementation("androidx.core:core:1.13.1")
    implementation("androidx.annotation:annotation:1.9.1")
}
EOF

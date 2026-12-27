#!/usr/bin/env bash
set -euo pipefail

F=android/app/build.gradle.kts
[ -f "$F" ] || F=android/app/build.gradle
[ -f "$F" ] || { echo "no gradle file found"; exit 1; }

if grep -q "key-aysopp-signing" "$F"; then
  echo "already patched"
  exit 0
fi

cat >> "$F" <<'EOF'

// key-aysopp-signing
android {
    signingConfigs {
        create("aysopp") {
            storeFile = file(System.getenv("KEYSTORE_PATH"))
            storePassword = System.getenv("KEYSTORE_PASSWORD")
            keyAlias = System.getenv("KEY_ALIAS")
            keyPassword = System.getenv("KEY_PASSWORD")
        }
    }
    buildTypes {
        getByName("release") {
            signingConfig = signingConfigs.getByName("aysopp")
        }
    }
}
EOF

echo "signing patched in $F"

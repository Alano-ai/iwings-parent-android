#!/usr/bin/env bash
# Build a signed release APK without Gradle (aapt2 -> javac -> d8 -> zipalign -> apksigner).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT"

TOOLCHAIN_DIR="${TOOLCHAIN_DIR:-$ROOT/.toolchain}"
JDK_DIR="${JDK_DIR:-$TOOLCHAIN_DIR/jdk-17}"
SDK_DIR="${SDK_DIR:-${ANDROID_HOME:-$TOOLCHAIN_DIR/sdk}}"
BUILD_TOOLS_VERSION="34.0.0"
PLATFORM="android-34"

JAVA="$JDK_DIR/bin/java.exe"
JAVAC="$JDK_DIR/bin/javac.exe"
JAR="$JDK_DIR/bin/jar.exe"
KEYTOOL="$JDK_DIR/bin/keytool.exe"
ANDROID_JAR="$SDK_DIR/platforms/$PLATFORM/android.jar"
BUILD_TOOLS="$SDK_DIR/build-tools/$BUILD_TOOLS_VERSION"
AAPT2="$BUILD_TOOLS/aapt2.exe"
AAPT="$BUILD_TOOLS/aapt.exe"
ZIPALIGN="$BUILD_TOOLS/zipalign.exe"
D8_JAR="$BUILD_TOOLS/lib/d8.jar"
APKSIGNER_JAR="$BUILD_TOOLS/lib/apksigner.jar"

if [ ! -x "$JAVA" ] || [ ! -f "$ANDROID_JAR" ] || [ ! -f "$D8_JAR" ]; then
    echo "==> Toolchain incomplete, running one-time setup (about 600 MB)..."
    TOOLCHAIN_DIR="$TOOLCHAIN_DIR" JDK_DIR="$JDK_DIR" SDK_DIR="$SDK_DIR" \
        bash "$ROOT/scripts/setup-toolchain.sh"
fi

VERSION_NAME="1.0.0"
VERSION_CODE=1
APK_NAME="iwings-parent-${VERSION_NAME}.apk"

BUILD_DIR="$ROOT/build"
CLASSES_DIR="$BUILD_DIR/classes"
DEX_DIR="$BUILD_DIR/dex"
GEN_DIR="$BUILD_DIR/gen"
UNSIGNED_APK="$BUILD_DIR/unsigned.apk"
WITH_DEX_APK="$BUILD_DIR/with-dex.apk"
ALIGNED_APK="$BUILD_DIR/aligned.apk"
DIST_DIR="$ROOT/dist"

rm -rf "$CLASSES_DIR" "$DEX_DIR" "$GEN_DIR" "$UNSIGNED_APK" "$WITH_DEX_APK" \
    "$ALIGNED_APK" "$BUILD_DIR/resources.zip"
mkdir -p "$CLASSES_DIR" "$DEX_DIR" "$GEN_DIR" "$DIST_DIR"

echo "==> Compiling Java sources"
mapfile -d '' JAVA_FILES < <(find "$ROOT/app/src" -name '*.java' -print0)
if [ "${#JAVA_FILES[@]}" -eq 0 ]; then
    echo "ERROR: no Java sources found" >&2
    exit 1
fi
"$JAVAC" -encoding UTF-8 -source 1.8 -target 1.8 -Xlint:-options \
    -bootclasspath "$ANDROID_JAR" -classpath "$ANDROID_JAR" \
    -d "$CLASSES_DIR" "${JAVA_FILES[@]}"

echo "==> Compiling resources"
RES_ZIP="$BUILD_DIR/resources.zip"
"$AAPT2" compile --dir "$ROOT/app/res" -o "$RES_ZIP"

echo "==> Linking resources and manifest"
"$AAPT2" link -o "$UNSIGNED_APK" -I "$ANDROID_JAR" \
    --manifest "$ROOT/app/AndroidManifest.xml" "$RES_ZIP"

echo "==> Dexing with d8"
mapfile -d '' CLASS_FILES < <(find "$CLASSES_DIR" -name '*.class' -print0)
"$JAVA" -cp "$D8_JAR" com.android.tools.r8.D8 \
    --min-api 24 --lib "$ANDROID_JAR" --output "$DEX_DIR" "${CLASS_FILES[@]}"

cp "$UNSIGNED_APK" "$WITH_DEX_APK"
"$JAR" --update --no-manifest --file "$WITH_DEX_APK" -C "$DEX_DIR" classes.dex

echo "==> Aligning"
"$ZIPALIGN" -f -p 4 "$WITH_DEX_APK" "$ALIGNED_APK"

KEYSTORE_DIR="$ROOT/keystore"
KEYSTORE="$KEYSTORE_DIR/iwings-release.p12"
KEY_PROPS="$KEYSTORE_DIR/keystore.properties"
if [ ! -f "$KEYSTORE" ] && [ ! -f "$KEY_PROPS" ]; then
    echo "==> Generating release keystore (one-time)"
    mkdir -p "$KEYSTORE_DIR"
    PASS="$(openssl rand -hex 16)"
    cat > "$KEY_PROPS" <<EOF
# Keep this file and the .p12 keystore backed up and private.
# Losing them means future updates cannot be installed over this one.
storePassword=$PASS
keyPassword=$PASS
keyAlias=iwings
EOF
    "$KEYTOOL" -genkeypair -v -storetype PKCS12 \
        -keystore "$KEYSTORE" -alias iwings -keyalg RSA -keysize 2048 -validity 10000 \
        -storepass "$PASS" -keypass "$PASS" \
        -dname "CN=iWings Parent, OU=Personal, O=iwings-parent, L=Local, ST=Local, C=CN"
elif [ ! -f "$KEYSTORE" ] || [ ! -f "$KEY_PROPS" ]; then
    echo "ERROR: keystore or keystore.properties is missing." >&2
    echo "Restore both from your backup; do not delete the remaining file." >&2
    exit 1
fi

# shellcheck disable=SC1090
. "$KEY_PROPS"
for required in storePassword keyPassword keyAlias; do
    if [ -z "${!required:-}" ]; then
        echo "ERROR: $KEY_PROPS is missing $required" >&2
        exit 1
    fi
done

echo "==> Signing"
OUT_APK="$DIST_DIR/$APK_NAME"
"$JAVA" -jar "$APKSIGNER_JAR" sign \
    --ks "$KEYSTORE" --ks-type PKCS12 --ks-key-alias "$keyAlias" \
    --ks-pass "pass:$storePassword" --key-pass "pass:$keyPassword" \
    --out "$OUT_APK" "$ALIGNED_APK"

echo "==> Verifying signature"
"$JAVA" -jar "$APKSIGNER_JAR" verify --verbose --print-certs "$OUT_APK" \
    | tee "$BUILD_DIR/apksigner-verify.txt"

echo "==> Package metadata"
if [ -x "$AAPT" ]; then
    "$AAPT" dump badging "$OUT_APK" | tee "$BUILD_DIR/aapt-badging.txt" | head -n 10
else
    "$AAPT2" dump badging "$OUT_APK" | tee "$BUILD_DIR/aapt-badging.txt" | head -n 10
fi

CERT_SHA256="$(sed -n 's/^Signer #1 certificate SHA-256 digest: //p' "$BUILD_DIR/apksigner-verify.txt" | head -n 1)"
APK_SHA256="$(sha256sum "$OUT_APK" | awk '{print $1}')"
echo "$APK_SHA256  $OUT_APK" > "$BUILD_DIR/apk-sha256.txt"
echo "$CERT_SHA256" > "$BUILD_DIR/cert-sha256.txt"

echo
echo "==> Build complete"
echo "APK:              $OUT_APK"
echo "APK SHA-256:      $APK_SHA256"
echo "Cert SHA-256:     $CERT_SHA256"
echo "Keystore:         $KEYSTORE (keep private and backed up)"

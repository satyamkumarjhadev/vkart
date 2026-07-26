#!/bin/bash

# ===== Configuration =====
# Get the directory where the script is located
SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"
# Navigate to the project root (one level up from lib/)
cd "$SCRIPT_DIR/.." || exit

STORE_PASSWORD="CreatorsMind@2026"
KEY_PASSWORD="CreatorsMind@2026"
KEY_ALIAS="release"

COMMON_NAME="Aasim Ahmad"
ORG_UNIT="Development"
ORG_NAME="CreatorsMind"
CITY="Noida"
STATE="Uttar Pradesh"
COUNTRY="IN"

KEYSTORE_PATH="android/app/upload-keystore.jks"
KEY_PROPERTIES_PATH="android/key.properties"

# ===== Ensure Directories Exist =====
mkdir -p "android/app"

# ===== Generate JKS =====
keytool -genkeypair \
-v \
-keystore "$KEYSTORE_PATH" \
-storepass "$STORE_PASSWORD" \
-keypass "$KEY_PASSWORD" \
-alias "$KEY_ALIAS" \
-keyalg RSA \
-keysize 2048 \
-validity 10000 \
-dname "CN=$COMMON_NAME, OU=$ORG_UNIT, O=$ORG_NAME, L=$CITY, ST=$STATE, C=$COUNTRY"

# ===== Create key.properties =====
cat > "$KEY_PROPERTIES_PATH" <<EOF
storePassword=$STORE_PASSWORD
keyPassword=$KEY_PASSWORD
keyAlias=$KEY_ALIAS
storeFile=upload-keystore.jks
EOF

# ===== Generate SHA Fingerprints =====
echo "Extracting SHA fingerprints..."
SHA1=$(keytool -list -v -keystore "$KEYSTORE_PATH" -alias "$KEY_ALIAS" -storepass "$STORE_PASSWORD" -keypass "$KEY_PASSWORD" | grep SHA1 | cut -d " " -f 3)
SHA256=$(keytool -list -v -keystore "$KEYSTORE_PATH" -alias "$KEY_ALIAS" -storepass "$STORE_PASSWORD" -keypass "$KEY_PASSWORD" | grep SHA256 | cut -d " " -f 3)

# ===== Debug SHA Fingerprints =====
DEBUG_KEYSTORE_PATH="$HOME/.android/debug.keystore"
if [ -f "$DEBUG_KEYSTORE_PATH" ]; then
    DEBUG_SHA1=$(keytool -list -v -keystore "$DEBUG_KEYSTORE_PATH" -alias androiddebugkey -storepass android -keypass android | grep SHA1 | cut -d " " -f 3)
    DEBUG_SHA256=$(keytool -list -v -keystore "$DEBUG_KEYSTORE_PATH" -alias androiddebugkey -storepass android -keypass android | grep SHA256 | cut -d " " -f 3)
else
    DEBUG_SHA1="Not found"
    DEBUG_SHA256="Not found"
fi

echo ""
echo "=================================="
echo "✅ Keystore generated successfully!"
echo "📄 JKS: $KEYSTORE_PATH"
echo "📄 key.properties: $KEY_PROPERTIES_PATH"
echo "----------------------------------"
echo "🔑 RELEASE SHA1:   $SHA1"
echo "🔑 RELEASE SHA256: $SHA256"
echo "----------------------------------"
echo "🔑 DEBUG SHA1:     $DEBUG_SHA1"
echo "🔑 DEBUG SHA256:   $DEBUG_SHA256"
echo "=================================="
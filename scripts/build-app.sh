#!/bin/bash
# Compile Immerseal, crée Immerseal.app, signe localement et installe dans /Applications.
# Noms internes conservés pour ne rien casser : identifiant com.rempart.app, exécutable « Rempart »,
# données dans Application Support/Rempart et /Users/Shared/Rempart, service système com.rempart.hosts.
# Usage : scripts/build-app.sh [--no-install]
set -e
cd "$(dirname "$0")/.."
ROOT="$(pwd)"
APP="$ROOT/build/Immerseal.app"

# Les Command Line Tools 27 n'incluent pas le module SwiftUIMacros : avec le SDK macOS 27,
# « @State » ne compile pas sans Xcode. Le SDK 26 compile et donne le style Liquid Glass.
CLT=/Library/Developer/CommandLineTools
if [ -z "${SDKROOT:-}" ] && [ "$(xcode-select -p)" = "$CLT" ] && [ -d "$CLT/SDKs/MacOSX26.sdk" ]; then
  export SDKROOT="$CLT/SDKs/MacOSX26.sdk"
fi

# Le nouveau système de compilation inscrit la version minimale à la place de celle du SDK ;
# macOS donnerait alors l'ancienne apparence à l'app. On la précise à l'éditeur de liens.
LINK_FLAGS=()
if [ -n "${SDKROOT:-}" ]; then
  SDK_VERSION="$(plutil -extract Version raw "$SDKROOT/SDKSettings.plist")"
  LINK_FLAGS=(-Xlinker -platform_version -Xlinker macos -Xlinker 14.0 -Xlinker "$SDK_VERSION")
fi

# Page de contribution volontaire ouverte par l'app Mac (ex. https://ko-fi.com/ton-nom).
# Vide : l'app ne propose rien d'elle-même, et le bouton des réglages dit que la page n'est pas en ligne.
CONTRIBUTION_URL="${CONTRIBUTION_URL:-}"

echo "→ Compilation (release)…"
swift build -c release --arch arm64 "${LINK_FLAGS[@]}"
BIN="$(swift build -c release --arch arm64 --show-bin-path)/Rempart"

echo "→ Création du bundle…"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Rempart"
cp Resources/block.html "$APP/Contents/Resources/"
# Traductions : le français est la langue du code, l'anglais vient des fichiers .strings.
cp -R Resources/fr.lproj Resources/en.lproj "$APP/Contents/Resources/"
cp scripts/rempart-hosts-daemon.sh scripts/com.rempart.hosts.plist scripts/install-daemon.sh "$APP/Contents/Resources/"

echo "→ Icône…"
ICONSET="$ROOT/build/AppIcon.iconset"
rm -rf "$ICONSET"
# Un fichier avec du code de premier niveau doit s'appeler main.swift quand il y en a plusieurs.
mkdir -p "$ROOT/build/icon"
cp scripts/make-icon.swift "$ROOT/build/icon/main.swift"
swiftc -o "$ROOT/build/icon/make-icon" Sources/Rempart/Mascot/NimbusArt.swift "$ROOT/build/icon/main.swift"
"$ROOT/build/icon/make-icon" "$ICONSET"
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>Immerseal</string>
    <key>CFBundleDisplayName</key><string>Immerseal</string>
    <key>CFBundleIdentifier</key><string>com.rempart.app</string>
    <key>CFBundleExecutable</key><string>Rempart</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>2.0</string>
    <key>CFBundleVersion</key><string>2</string>
    <!-- Français par défaut, anglais au choix (réglages d'Immerseal ou du Mac) -->
    <key>CFBundleDevelopmentRegion</key><string>fr</string>
    <key>CFBundleLocalizations</key><array><string>fr</string><string>en</string></array>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSAppleEventsUsageDescription</key>
    <string>Immerseal lit et redirige les onglets de ton navigateur, et envoie / lit des messages pour les demandes de déblocage à tes proches.</string>
</dict>
</plist>
EOF

# Serveur (Firebase) : mêmes valeurs que l'app iPhone, lues dans son fichier privé (jamais commité).
FIREBASE_CONFIG="$ROOT/iOS/Config/Firebase.xcconfig"
if [ -f "$FIREBASE_CONFIG" ]; then
  KEY="$(sed -n 's/^FIREBASE_API_KEY *= *//p' "$FIREBASE_CONFIG" | tr -d '[:space:]')"
  PROJECT="$(sed -n 's/^FIREBASE_PROJECT_ID *= *//p' "$FIREBASE_CONFIG" | tr -d '[:space:]')"
  [ -n "$KEY" ] && plutil -insert FirebaseAPIKey -string "$KEY" "$APP/Contents/Info.plist"
  [ -n "$PROJECT" ] && plutil -insert FirebaseProjectID -string "$PROJECT" "$APP/Contents/Info.plist"
fi

if [ -n "$CONTRIBUTION_URL" ]; then
  plutil -insert ContributionURL -string "$CONTRIBUTION_URL" "$APP/Contents/Info.plist"
fi

echo "→ Signature locale…"
# Une identité stable garde les autorisations macOS (Accès complet au disque, Automatisation)
# entre les recompilations. Sinon : signature ad hoc (les autorisations sont à refaire à chaque build).
SIGN_ID="Rempart Local Signing"
security find-identity -p codesigning | grep -q "$SIGN_ID" || SIGN_ID="-"
codesign --force --options runtime --entitlements scripts/Rempart.entitlements -s "$SIGN_ID" "$APP"

if [ "$1" != "--no-install" ]; then
  echo "→ Installation dans /Applications…"
  pkill -x Rempart 2>/dev/null || true
  rm -rf /Applications/Rempart.app /Applications/Bokeh.app /Applications/Immerseal.app   # les anciens noms aussi : un seul exemplaire de l'app
  cp -R "$APP" /Applications/Immerseal.app
  touch /Applications/Immerseal.app   # le Finder et le Dock relisent alors l'icône
  echo "Installé : /Applications/Immerseal.app"
fi
echo "Terminé."

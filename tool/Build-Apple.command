#!/bin/bash
# Compatible with the Bash 3.2 supplied with macOS.
set -euo pipefail

fail() {
  printf '\n%s\n' "$1" >&2
  exit 1
}

if [[ $# -eq 0 && -t 0 ]]; then
  trap 'printf "\nZavři okno klávesou Enter. "; read -r _ || true' EXIT
fi

cd "$(dirname "$0")/.."
[[ -f pubspec.yaml && -f pubspec.lock ]] || fail 'Rozbal celý projekt včetně souboru pubspec.lock.'
[[ "$(uname -s)" == Darwin ]] || fail 'Tento skript spusť na Macu s Xcodem.'

choice=${1:-}
if [[ -z "$choice" ]]; then
  printf '%s\n' 'Rodinný atlas' '' '1  Vytvořit aplikaci pro Mac a zabalit ji do ZIPu' \
    '2  Připravit aplikaci pro iPad a otevřít Xcode' '0  Ukončit'
  printf '\nVyber číslo a potvrď klávesou Enter. '
  read -r choice || exit 0
fi
case "$choice" in
  1|macos) target=macos; sdk=macosx ;;
  2|ipad|ios) target=ios; sdk=iphoneos ;;
  0) exit 0 ;;
  *) fail 'Vyber 1 pro Mac nebo 2 pro iPad.' ;;
esac

export PATH="$PATH:/opt/homebrew/bin:/usr/local/bin:$HOME/develop/flutter/bin:$HOME/development/flutter/bin"
export COCOAPODS_DISABLE_STATS=true
command -v flutter >/dev/null || fail 'Přidej složku bin nainstalovaného Flutteru do proměnné PATH.'
xcodebuild -version || fail 'Otevři plný Xcode a v Settings → Locations vyber Command Line Tools.'
xcrun --sdk "$sdk" --show-sdk-path >/dev/null || fail 'V Xcodu doinstaluj podporu vybrané platformy.'
if [[ "$target" == ios || -f macos/Podfile ]]; then
  pod --version || fail 'Je potřeba funkční instalace CocoaPods.'
fi

flutter --suppress-analytics pub get --enforce-lockfile ||
  fail 'Nepodařilo se načíst závislosti. Zkontroluj připojení a verzi Flutteru.'

if [[ "$target" == macos ]]; then
  flutter --suppress-analytics build macos --release --no-pub ||
    fail 'Sestavení pro Mac selhalo. Podrobnosti jsou ve výpisu výše.'
  app="$PWD/build/macos/Build/Products/Release/Family Atlas.app"
  [[ -x "$app/Contents/MacOS/Family Atlas" ]] || fail 'Chybí spustitelná aplikace Family Atlas.app.'
  mkdir -p release
  output=$(mktemp -d "$PWD/release/Apple-XXXXXX")
  archive="$output/Family-Atlas-macOS.zip"
  ditto -c -k --sequesterRsrc --keepParent "$app" "$archive"
  unzip -tq "$archive" >/dev/null || fail 'Kontrola ZIPu selhala.'
  printf '\nHotovo. Rozbal ZIP a přetáhni Family Atlas.app do Aplikací.\n%s\n' "$archive"
  open -R "$archive" || printf 'ZIP najdeš na uvedené cestě.\n'
else
  flutter --suppress-analytics build ios --release --no-pub --no-codesign ||
    fail 'Sestavení pro iPad selhalo. Podrobnosti jsou ve výpisu výše.'
  [[ -f build/ios/iphoneos/Runner.app/Info.plist ]] || fail 'Chybí sestavená aplikace pro iPad.'
  printf '\nAplikace pro iPad je sestavená bez podpisu. V Xcodu vyber tým a připojený iPad.\n'
  open "$PWD/ios/Runner.xcworkspace" || fail 'V Xcodu otevři ios/Runner.xcworkspace ručně.'
fi

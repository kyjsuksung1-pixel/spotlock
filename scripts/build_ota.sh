#!/usr/bin/env bash
# SpotLock OTA 빌드 스크립트 (Mac에서 실행: GitHub Actions의 macOS 러너 또는 클라우드 Mac)
#
# 하는 일: xcodegen → archive → 개발용 .ipa 내보내기 → manifest.plist + 설치 페이지 생성
# 결과물: build/site/  (index.html, manifest.plist, SpotLock.ipa) → HTTPS 주소에 올리면 아이패드에서 설치
#
# 필요한 환경 변수
#   BUNDLE_PREFIX   예: com.minsu            (번들 ID 앞부분)
#   TEAM_ID         애플 개발자 Team ID (10자리)
#   OTA_BASE_URL    site 폴더가 올라갈 HTTPS 주소, 끝에 / 없이  예: https://minsu.github.io/spotlock
# 선택
#   BUILD_NUMBER    기본: 현재 시각
#   ASC_KEY_PATH / ASC_KEY_ID / ASC_ISSUER_ID   App Store Connect API 키 (CI에서 프로필 자동 생성용)
set -euo pipefail

: "${BUNDLE_PREFIX:?BUNDLE_PREFIX 를 설정하세요 (예: com.minsu)}"
: "${TEAM_ID:?TEAM_ID 를 설정하세요}"
: "${OTA_BASE_URL:?OTA_BASE_URL 을 설정하세요 (https://...)}"

case "$OTA_BASE_URL" in
  https://*) ;;
  *) echo "OTA_BASE_URL 은 https:// 로 시작해야 해요 (iOS는 HTTPS에서만 설치됨)"; exit 1 ;;
esac
OTA_BASE_URL="${OTA_BASE_URL%/}"

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

BUILD_NUMBER="${BUILD_NUMBER:-$(date +%Y%m%d%H%M)}"
OUT="$ROOT/build"
SITE="$OUT/site"
rm -rf "$OUT"
mkdir -p "$SITE"

AUTH_ARGS=()
if [ -n "${ASC_KEY_PATH:-}" ]; then
  : "${ASC_KEY_ID:?ASC_KEY_ID 가 필요해요}"
  : "${ASC_ISSUER_ID:?ASC_ISSUER_ID 가 필요해요}"
  AUTH_ARGS=(-authenticationKeyPath "$ASC_KEY_PATH" -authenticationKeyID "$ASC_KEY_ID" -authenticationKeyIssuerID "$ASC_ISSUER_ID")
fi

echo "▶ Xcode 프로젝트 생성"
xcodegen generate

echo "▶ Archive (빌드 $BUILD_NUMBER)"
xcodebuild archive \
  -project SpotLock.xcodeproj \
  -scheme SpotLock \
  -destination 'generic/platform=iOS' \
  -archivePath "$OUT/SpotLock.xcarchive" \
  -allowProvisioningUpdates \
  ${AUTH_ARGS[@]+"${AUTH_ARGS[@]}"} \
  BUNDLE_PREFIX="$BUNDLE_PREFIX" \
  DEVELOPMENT_TEAM="$TEAM_ID" \
  CURRENT_PROJECT_VERSION="$BUILD_NUMBER" \
  | tee "$OUT/archive.log" | grep -E "error:|warning: .*signing|ARCHIVE (SUCCEEDED|FAILED)" || true

if [ ! -d "$OUT/SpotLock.xcarchive" ]; then
  echo "✗ Archive 실패. build/archive.log 끝부분:"
  tail -40 "$OUT/archive.log"
  exit 1
fi

cat > "$OUT/ExportOptions.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>method</key><string>development</string>
  <key>teamID</key><string>$TEAM_ID</string>
  <key>signingStyle</key><string>automatic</string>
  <key>thinning</key><string>&lt;none&gt;</string>
</dict>
</plist>
PLIST

echo "▶ .ipa 내보내기 (개발용 서명)"
xcodebuild -exportArchive \
  -archivePath "$OUT/SpotLock.xcarchive" \
  -exportPath "$OUT/export" \
  -exportOptionsPlist "$OUT/ExportOptions.plist" \
  -allowProvisioningUpdates \
  ${AUTH_ARGS[@]+"${AUTH_ARGS[@]}"}

IPA="$(find "$OUT/export" -name '*.ipa' | head -1)"
if [ -z "$IPA" ]; then echo "✗ .ipa 를 찾지 못했어요"; exit 1; fi
cp "$IPA" "$SITE/SpotLock.ipa"

PLIST_INFO="$OUT/SpotLock.xcarchive/Info.plist"
BUNDLE_ID="$(/usr/libexec/PlistBuddy -c 'Print :ApplicationProperties:CFBundleIdentifier' "$PLIST_INFO")"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :ApplicationProperties:CFBundleShortVersionString' "$PLIST_INFO")"
BUILT_AT="$(TZ=Asia/Seoul date '+%Y-%m-%d %H:%M')"

cat > "$SITE/manifest.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>items</key>
  <array>
    <dict>
      <key>assets</key>
      <array>
        <dict>
          <key>kind</key><string>software-package</string>
          <key>url</key><string>$OTA_BASE_URL/SpotLock.ipa?b=$BUILD_NUMBER</string>
        </dict>
      </array>
      <key>metadata</key>
      <dict>
        <key>bundle-identifier</key><string>$BUNDLE_ID</string>
        <key>bundle-version</key><string>$VERSION</string>
        <key>kind</key><string>software</string>
        <key>title</key><string>SpotLock</string>
      </dict>
    </dict>
  </array>
</dict>
</plist>
PLIST

MANIFEST_URL="$OTA_BASE_URL/manifest.plist?b=$BUILD_NUMBER"
ENCODED="$(python3 -c 'import sys, urllib.parse; print(urllib.parse.quote(sys.argv[1], safe=""))' "$MANIFEST_URL")"
INSTALL_LINK="itms-services://?action=download-manifest&amp;url=$ENCODED"

cat > "$SITE/index.html" <<HTML
<!DOCTYPE html>
<html lang="ko">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="robots" content="noindex">
<title>SpotLock 설치</title>
<style>
  :root { color-scheme: dark; }
  body { margin: 0; font-family: -apple-system, "Apple SD Gothic Neo", sans-serif; background: #0B0E14; color: #E8EAF0; }
  main { max-width: 520px; margin: 0 auto; padding: 48px 24px; }
  h1 { font-size: 34px; margin: 0 0 4px; }
  .meta { color: #8A90A0; font-size: 14px; margin-bottom: 32px; }
  a.install { display: block; text-align: center; background: #F2B84B; color: #0B0E14; font-weight: 700;
              font-size: 19px; padding: 18px; border-radius: 14px; text-decoration: none; }
  ol { line-height: 1.7; padding-left: 20px; color: #C9CDD8; }
  .note { margin-top: 28px; font-size: 14px; color: #8A90A0; line-height: 1.6; }
  code { background: #1A1F2B; padding: 2px 6px; border-radius: 6px; }
</style>
</head>
<body>
<main>
  <h1>SpotLock</h1>
  <div class="meta">버전 $VERSION · 빌드 $BUILD_NUMBER · $BUILT_AT</div>
  <a class="install" href="$INSTALL_LINK">아이패드에 설치</a>
  <ol>
    <li>이 페이지는 <b>Safari</b>에서 열어 주세요.</li>
    <li>"설치"를 누르면 홈 화면에 앱이 생겨요.</li>
    <li>처음 실행할 때 막히면: <b>설정 → 개인정보 보호 및 보안 → 개발자 모드</b> 켜기 → 재시동.</li>
  </ol>
  <div class="note">
    "앱을 설치할 수 없음"이 뜨면 이 기기의 UDID가 애플 개발자 계정에 등록돼 있지 않은 거예요.
    등록한 뒤 빌드를 다시 돌리면 돼요.<br>
    번들 ID: <code>$BUNDLE_ID</code>
  </div>
</main>
</body>
</html>
HTML

touch "$SITE/.nojekyll"

echo ""
echo "✓ 완료: $SITE"
echo "  설치 페이지: $OTA_BASE_URL/"

# 윈도우에서 아이패드로 설치하기 (OTA)

Mac 없이 진행해요. **GitHub의 macOS 서버가 빌드**하고, **설치 페이지**를 만들어 줍니다.
아이패드 Safari에서 그 페이지를 열고 "설치"를 누르면 끝이에요.

```
코드 push → GitHub Actions(macOS)에서 빌드·서명 → GitHub Pages에 설치 페이지 → 아이패드 Safari에서 설치
```

처음 한 번만 설정(30~40분)하면, 그 뒤로는 **Run workflow 한 번 → 10~15분 뒤 같은 링크에서 재설치**예요.

---

## 준비물

- 유료 Apple Developer Program 계정 (연 99달러) — 무료 계정은 앱 잠금 기능 서명이 안 됨
- GitHub 계정
- [Git for Windows](https://git-scm.com/download/win) — 안에 들어 있는 **Git Bash**로 인증서를 만들어요

> ⚠️ 아래에서 만드는 `dev.key`, `dev.p12`, `.p8` 파일은 **절대 저장소에 올리지 마세요.** (`.gitignore`에 막아 뒀어요)

---

## 1. 아이패드 등록 (UDID)

개발용 앱은 **등록된 기기에만** 설치돼요.

1. 아이패드를 윈도우 PC에 USB로 연결 → **Apple 기기 앱**(또는 iTunes) 실행
2. 기기 화면에서 **일련번호를 클릭**하면 UDID로 바뀌어요 → 복사
3. [developer.apple.com/account](https://developer.apple.com/account) → Certificates, IDs & Profiles → **Devices → +** → 이름과 UDID 입력

## 2. Team ID 확인

developer.apple.com/account → **Membership details** → Team ID (영문+숫자 10자리)

## 3. 개발 인증서 만들기 (.p12)

Git Bash를 열고:

```bash
mkdir ~/spotlock-cert && cd ~/spotlock-cert
openssl genrsa -out dev.key 2048
openssl req -new -key dev.key -out dev.csr -subj "/emailAddress=내이메일@example.com/CN=내이름/C=KR"
```

1. developer.apple.com → Certificates → **+** → **Apple Development** 선택
2. `dev.csr` 업로드 → 생성된 `development.cer` 다운로드 → `~/spotlock-cert` 폴더에 넣기

다시 Git Bash에서 (`비밀번호` 부분은 원하는 값으로):

```bash
openssl x509 -inform DER -in development.cer -out dev.pem
openssl pkcs12 -export -inkey dev.key -in dev.pem -out dev.p12 -passout pass:비밀번호 \
  -certpbe PBE-SHA1-3DES -keypbe PBE-SHA1-3DES -macalg sha1
base64 -w0 dev.p12 > dev.p12.txt
```

`dev.p12.txt` 안의 긴 글자가 GitHub에 넣을 값이에요.
(마지막 옵션들은 Mac이 읽을 수 있는 형식으로 만들기 위한 거예요. 빼면 빌드 때 "MAC verification failed"가 나요.)

## 4. App Store Connect API 키

빌드 서버가 프로필(서명 허가서)을 자동으로 만들 때 써요.

1. [appstoreconnect.apple.com](https://appstoreconnect.apple.com) → **사용자 및 액세스 → 통합 → App Store Connect API**
2. 팀 키 생성 → 액세스 권한 **Admin** → **.p8 파일 다운로드** (한 번만 받을 수 있어요!)
3. 화면에 나온 **Key ID**, **Issuer ID** 메모

## 5. GitHub 저장소 만들기

1. GitHub에서 새 저장소 만들기 (예: `spotlock`)
   - **공개(Public) 추천**: GitHub Pages와 macOS 빌드 시간이 무료예요.
   - 코드는 공개되지만, 설치 파일은 등록된 아이패드에만 깔리고 비밀값(Secrets)은 공개되지 않아요.
   - 비공개로 하고 싶으면 아래 "비공개 저장소일 때" 참고.
2. 압축 푼 SpotLock 폴더 **안의 내용 전부**(`.github` 폴더 포함)를 업로드
   (저장소 화면 → Add file → Upload files 에 끌어다 놓기, 또는 GitHub Desktop)
3. 저장소 **Settings → Pages → Source: GitHub Actions**
4. 저장소 **Settings → Secrets and variables → Actions**

   **Secrets** 탭 (New repository secret):

   | 이름 | 값 |
   |---|---|
   | `TEAM_ID` | 2번의 Team ID |
   | `DEV_CERT_P12_BASE64` | `dev.p12.txt` 내용 전체 |
   | `DEV_CERT_PASSWORD` | 3번에서 정한 비밀번호 |
   | `ASC_KEY_ID` | 4번의 Key ID |
   | `ASC_ISSUER_ID` | 4번의 Issuer ID |
   | `ASC_KEY_P8` | .p8 파일을 메모장으로 열어서 `-----BEGIN`부터 `END-----`까지 전부 |

   **Variables** 탭 (New repository variable):

   | 이름 | 값 |
   |---|---|
   | `BUNDLE_PREFIX` | 나만의 값, 예: `com.minsu` (`com.example`은 안 돼요. 전 세계에서 겹치면 안 됨) |

## 6. 빌드하고 설치

1. 저장소 → **Actions → OTA build → Run workflow**
2. 10~15분 기다리기 (초록 체크가 뜨면 성공)
3. 아이패드 **Safari**로 `https://내아이디.github.io/spotlock/` 열기 → **아이패드에 설치**
4. 처음 실행이 막히면 **설정 → 개인정보 보호 및 보안 → 개발자 모드** 켜기 → 재시동

**업데이트:** 코드를 고쳐서 main에 올리면 자동으로 다시 빌드돼요. 같은 링크에서 다시 "설치"하면 덮어쓰기 되고, 설정·기록은 유지돼요.
앱의 "옵션" 아래에 **빌드 번호**가 보이니 새 버전이 깔렸는지 확인할 수 있어요.

---

## 비공개 저장소일 때

무료 GitHub 요금제에서는 비공개 저장소에 Pages를 못 써요. 대신:

1. 빌드가 끝난 실행 기록 화면 맨 아래 **Artifacts → SpotLock-ota-N** 다운로드 → 압축 풀기
2. 안에 있는 `SpotLock.ipa`를 [diawi.com](https://www.diawi.com)에 올리기
3. Diawi가 주는 링크를 아이패드 Safari에서 열어 설치

(비공개 저장소는 macOS 빌드 무료 시간이 짧아서 한 달에 몇십 번 정도만 빌드할 수 있어요.)

## 클라우드 Mac을 빌린 경우

Xcode에 애플 계정으로 로그인한 상태라면 API 키 없이 바로:

```bash
brew install xcodegen
BUNDLE_PREFIX=com.minsu TEAM_ID=ABCDE12345 OTA_BASE_URL=https://아무.https주소 ./scripts/build_ota.sh
```

→ `build/site/SpotLock.ipa`를 Diawi에 올리거나, `build/site` 폴더를 그 HTTPS 주소에 올리면 돼요.

---

## 막힐 때

| 증상 | 원인과 해결 |
|---|---|
| `Personal development teams do not support the Family Controls` | 유료 계정이 아니에요 |
| `MAC verification failed` / 인증서 import 실패 | 3번의 `-certpbe ...` 옵션 넣어서 .p12 다시 만들기 |
| `No profiles for '...' were found` / `No Account for Team` | API 키 권한이 Admin인지, `TEAM_ID`가 맞는지 확인 |
| App Group 관련 에러 | developer.apple.com → Identifiers → App Groups → **+** 로 `group.내BUNDLE_PREFIX.spotlock` 직접 만들고 다시 실행 |
| 아이패드에서 "앱을 설치할 수 없음" | UDID가 등록 안 됐거나, 등록 **전에** 빌드한 것 → 등록 후 다시 Run workflow |
| 설치는 되는데 바로 꺼짐 | 개발자 모드 켜기 |
| Pages 주소가 404 | Settings → Pages → Source가 **GitHub Actions**인지 확인, 1~2분 뒤 새로고침 |
| 빌드 실패 원인을 모르겠음 | 실행 기록의 Artifacts → `build-log-N` 다운로드해서 끝부분을 보내 주세요 |

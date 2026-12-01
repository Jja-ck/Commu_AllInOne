# 모아보기

Flutter 기반 Android 앱입니다. **탐색**에서 커뮤니티를 고른 뒤 게시판 이름을 검색하고 등록합니다. 현재 디시인사이드와 루리웹의 공개 검색 페이지를 사용합니다. 검색 버튼을 누를 때 선택한 사이트에 HTTPS 요청을 한 번 보내고 응답에서 게시판 이름과 주소만 읽습니다. 검색 페이지는 화면에 표시하지 않습니다. API 키나 별도 검색 서버 설정은 필요 없습니다.

검색은 사이트가 반환하는 첫 화면의 결과를 표시합니다. **내 게시판**에서 등록한 디시인사이드·루리웹 게시판을 누르면 실제 글 목록을 가져옵니다. 새로고침과 다음 페이지 불러오기를 지원합니다. 글을 선택하면 지원되는 이미지가 본문에 자동으로 표시됩니다. 본문 아래에서 공개 댓글과 답글을 읽고 **댓글 더 보기**로 다음 페이지를 불러올 수 있습니다. 이미지가 차단되거나 앱이 지원하지 않는 콘텐츠가 있다면 **원문 주소 복사**를 사용할 수 있습니다.

게시판 화면의 **최신** 목록에서는 고정 공지를 빼고, **공지** 탭에서 따로 표시합니다. 원본 게시판에서 지원하는 경우 디시는 **개념글**, 루리웹은 **베스트** 탭을 표시합니다.

게시판이 분류를 제공하면 글 목록 맨 오른쪽의 **분류**에서 원하는 항목을 고를 수 있습니다. 글 목록 상단의 돋보기를 누른 뒤 검색창 왼쪽에서 **제목**, **제목+내용**, **작성자**를 선택해 검색합니다. 분류를 보고 있을 때는 해당 분류 안에서 검색합니다.

디시인사이드 이용약관 제16조에는 사전 서면 동의 없는 크롤링을 금지하는 조항이 있습니다. 실제 접속과 검색 테스트는 서비스 운영 허가를 확인한 것이 아닙니다. [디시인사이드 이용약관](https://nstatic.dcinside.com/dc/w/policy/policy_index.html)

## 개발 환경

- Flutter 3.47.0, Android SDK 36, NDK 28.2.13676358
- JDK 17

Android 기기를 USB 디버깅으로 연결하거나 에뮬레이터를 시작한 뒤 저장소 루트에서 실행합니다.

```sh
flutter pub get --enforce-lockfile
flutter run
```

정적 분석, 테스트, 개발용 APK 빌드는 아래 명령으로 확인할 수 있습니다.

```sh
flutter analyze --no-pub
flutter test --no-pub
flutter build apk --debug --no-pub
```

GitHub Actions는 `main` 브랜치의 푸시와 PR에서 같은 검사를 실행합니다.
Flutter의 버전 확인에서 지연되는 환경에서는 `flutter --no-version-check`를 사용할 수 있습니다.

## 배포용 빌드

첫 배포 전에 [Android 앱 설정](android/app/build.gradle.kts)의 `applicationId`를 고유한 값으로 정합니다. 배포용 키는 저장소 밖에 보관하고 [서명 설정 예시](android/key.properties.example)를 복사해 `android/key.properties`에 키 경로와 비밀번호를 입력합니다. Windows 경로에는 예시처럼 슬래시를 사용할 수 있습니다.

```sh
flutter build appbundle --release
```

Play 배포용 AAB는 `build/app/outputs/bundle/release/app-release.aab`에 생성됩니다. 키를 만드는 방법은 [Flutter Android 배포 안내](https://docs.flutter.dev/deployment/android)를 참고하세요.

## 저장과 네트워크

저장한 게시판 이름과 주소는 앱 전용 저장소에 기록하며, Android 백업 및 기기 이전에서 제외합니다. 검색과 글 열람은 지원하는 커뮤니티에 HTTPS로 요청합니다.

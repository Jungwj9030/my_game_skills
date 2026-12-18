# 스팀 연결 켜기 (친구 초대·게임 참가)

게임 코드는 스팀 초대, 친구 목록의 "게임 참가", 스팀 릴레이(포트 열기 없음),
판 도중 참가, 재접속을 이미 갖추고 있다. 스팀 부분은 **GodotSteam 애드온**이
있어야 켜진다. 애드온이 없거나 스팀이 꺼져 있으면 지금처럼 IP로만 연결된다.

## 1. GodotSteam 애드온 넣기 (한 번만, 5분)

1. Godot 에디터에서 프로젝트를 연다.
2. 위쪽 **AssetLib**(4.7부터는 Asset Store) 탭에서 `GodotSteam` 검색.
3. **GodotSteam GDExtension 4.4+** (Godot 4.8에 맞는 최신판, 4.17 이상이어야
   `SteamMultiplayerPeer`가 들어 있다)를 받아 설치. `addons/godotsteam/` 폴더가 생긴다.
4. 에디터를 다시 시작한다.
5. 스팀을 켠 채로 게임을 실행하면 팀 화면 아래에
   "H 스팀 방 만들기 (친구 초대)"가 보인다. 안 보이면 그 줄 아래에 이유가 나온다.

애드온 배포처가 Codeberg로 옮겨 갔다: https://codeberg.org/godotsteam/godotsteam/releases
(에디터 안의 스토어가 안 되면 여기서 `gdextension` zip을 받아 `addons/` 아래에 풀면 된다.)

## 2. 친구와 시험하기 (앱 ID 480)

- 지금 앱 ID는 Valve 테스트용 **480 (Spacewar)** 이다. 친구도 스팀에서는
  "Spacewar 플레이 중"으로 보인다. 정상이다.
- 두 사람 모두 같은 게임 빌드를 받아 스팀을 켠 채 실행한다.
- 방장: 팀 화면에서 **H** → 로비에서 **F2**(또는 I) → 친구 선택해 초대.
- 친구: 스팀 채팅의 초대를 수락하거나, 친구 목록에서 방장 이름 옆
  **게임 참가**. 게임이 꺼져 있었으면 스팀이 켜 주고 바로 방으로 간다.
- 판 도중: 누구든 **F2**로 더 초대할 수 있다. 혼자 하던 판에서 F2를 누르면
  그 판 그대로 방이 열린다.
- 나갔다 다시 들어오면 봇이 지키던 자기 캐릭터로 돌아간다.

## 3. 정식 출시 전에 할 일 (사람 손이 필요)

1. **Steamworks 가입**: https://partner.steamgames.com 에서 가입하고 앱 등록비
   (Steam Direct, 게임당 100달러)를 낸다. 세금·은행 정보 입력이 필요하다.
2. 받은 **앱 ID**를 `project.godot`의 `[steam]` → `initialization/app_id=480`
   자리에 넣는다. 코드는 이 값 하나만 읽는다.
3. Steamworks 관리 화면에서 **Steam 네트워킹**과 로비 기능은 기본으로 켜져 있다.
   "친구 목록의 게임 참가"가 되게 하려면 게임이 스팀에서 실행돼야 한다
   (개발 중에는 Spacewar로 대신 시험).
4. 내보내기(export) 때 `addons/godotsteam`의 스팀 라이브러리가 같이 들어가는지
   확인한다 (GodotSteam GDExtension은 자동으로 넣는다).

## 참고

- 앱 ID 설정 위치: 에디터 → 프로젝트 설정 → Steam → Initialization.
  `initialize_on_startup`이 켜져 있어 오버레이(초대 창)가 제대로 뜬다.
  그래서 에디터를 켜 두는 동안에도 스팀에 "Spacewar 플레이 중"으로 보일 수 있다.
- 코드 위치: `src/net/steam_link.gd`(스팀), `src/net/net_session.gd`(연결·자리),
  설계: `design/gdd/online-coop.md`.

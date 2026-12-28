# 도트·스프라이트 도구 메모

정리: 2026-12-28. 출처 영상:
[AI 도트 캐릭터 만들기, 무료 도구 10개 (블루오울)](https://www.youtube.com/watch?v=E1SvCy-xDiY).
영상은 재생하지 못해 설명란만 읽었다. 아래 "확인"은 각 저장소의 README와 LICENSE를
읽었다는 뜻이고, 설치하거나 실행해 본 도구는 없다.

## 지금 게임에는 쓰지 않는다

「서울, 세 번의 밤」은 3D 로우폴리다 (`design/game-brief.md`, 2026-12-14 결정:
2D는 긴장감이 없어 전환). 아래 도구는 2D 그림을 만들므로 캐릭터·좀비에 쓰지 않는다.
따로 2D 게임을 만들 때 꺼내 본다.

## 남긴 도구 3개

### SpriteCast: 2D 게임을 만든다면 먼저 볼 것
- https://github.com/Sunghwan0112/spritecast (확인: 커밋 `61a1a79`)
- 3D 마네킹 위에 그려 8방향 걷기와 동작을 만든다. 기본 동작 86개, Godot 4 내보내기, 한국어 안내.
- 설치: `claude plugin marketplace add Sunghwan0112/spritecast` 다음
  `claude plugin install spritecast@spritecast`
- 비용: 도구는 무료, 그림은 내 OpenAI 키로 과금. README 기준 마네킹 8방향 걷기 약 $0.54~0.75.
  키가 없으면 `manualdraw.py`로 ChatGPT 앱에 직접 붙여 넣는다.
- 라이선스: MIT. 저장소가 커서(받으면 약 590MB) 이 저장소에 복사하지 않는다.

### nb3-pixel-character-craft: 작은 도트 캐릭터
- https://github.com/cayden970207/nb3-pixel-character-craft (확인: 커밋 `af3cc9f`)
- 32~128px 캐릭터, 8방향·4방향·횡스크롤, 네발 동물.
- 설치: `npx skills add cayden970207/nb3-pixel-craft`
- 비용: 그림은 Nano Banana 3로 그리며 한 장 약 $0.03. API 없이 쓰는 Mode B는 웹에서 그림을
  직접 받아 넣는 방식이다.
- 라이선스: 마네킹·샘플 CC0. 단, `docs/home/game/`의 그림과
  `skills/nb3-pixel-paperdoll-craft/samples/in_a_game.gif`는 재사용 금지.

### Pixelorama: 손으로 고치는 편집기
- https://github.com/Orama-Interactive/Pixelorama (영상 설명란 기준, 직접 확인 안 함)
- 무료(MIT) 도트 편집기. `winget install pixelorama`, 웹 버전도 있다.

## 뺀 것

codixel, pixel-asset-gen, texel-studio, Aseprite MCP, Picxel, pixel-cat, gorest.
위 3개로 충분하다고 보아 뺐고, 저장소를 열어 보지는 않았다. 설명란 기준으로 gorest는
동봉 그림 재사용 금지, Aseprite MCP는 유료 본체($19.99, 직접 빌드하면 개인 무료)가 필요하다.

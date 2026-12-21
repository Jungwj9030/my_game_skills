# 게임의 얼굴 (로고·아이콘·대표 이미지)

정식 제목: **남쪽으로** (영문 부제 SOUTHBOUND). 2026-12-17 결정.

| 파일 | 쓰임 |
|---|---|
| `assets/brand/logo.png` | 투명 로고. 타이틀 화면, 스토어 이미지 |
| `assets/brand/icon.png` | 창·실행 파일 아이콘 (`config/icon`) |
| `assets/brand/splash.png` | 켤 때 잠깐 뜨는 화면 (`boot_splash/image`) |
| `assets/brand/title_bg.jpg` | 타이틀 화면 배경 (게임 안에서 연출해 찍은 밤 장면) |

## 다시 만들기

```sh
# 로고·아이콘 (폰트: fonts/BlackHanSans-Regular.ttf, SIL OFL 1.1)
python3 tools/brand/make_logo.py assets/brand/logo.png 남쪽으로 SOUTHBOUND
python3 tools/brand/make_icon.py tools/brand/fonts/BlackHanSans-Regular.ttf assets/brand/icon.png

# 대표 이미지 장면 (Forward+, 클라우드는 lavapipe + xvfb)
mkdir -p /tmp/brand
export VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json
STAGE=tools/brand/keyart_wide.json xvfb-run -a -s "-screen 0 2560x1440x24" \
  godot --path . --resolution 2560x1440 -s res://tools/brand/stage_keyart.gd -- --night=3 --weather=clear --class=nurse
STAGE=tools/brand/keyart_tall.json xvfb-run -a -s "-screen 0 1500x1800x24" \
  godot --path . --resolution 1500x1800 -s res://tools/brand/stage_keyart.gd -- --night=3 --weather=clear --class=nurse

# 스팀 크기별 이미지 (헤더·메인·세로·작은 캡슐, 라이브러리 캡슐·히어로·로고)
python3 tools/brand/compose_store_art.py /tmp/brand/key_wide.png assets/brand/logo.png /tmp/brand/art /tmp/brand/key_tall.png
```

`stage_keyart.gd`는 게임을 띄운 뒤 생존자·좀비를 JSON대로 세우고, 카메라를 따로 잡고,
이름표·발밑 고리·가리는 나무/차를 숨긴 다음 한 장 찍는다. 수치(위치·시선·카메라)는 JSON에만 있다.

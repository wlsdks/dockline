# 출처와 라이선스

| 항목 | 출처 | 라이선스 |
|---|---|---|
| 게임 코드 | 이 저장소 | MIT |
| 모델과 텍스처를 만드는 Blender 스크립트 (`art/*.py`) | 직접 작성. Blender Python API를 쓰므로 Blender의 안내에 따라 GPL로 공개. 게임 실행에는 쓰이지 않음 | GPL-3.0-or-later ([전문](art/LICENSE)) |
| 캐릭터, 손, 무기, 설치물, 부두 소품 모델과 아이콘 (`assets/`) | 직접 작성한 모델링 코드로 생성 (`art/*.py`). 외부 메시, 텍스처, 애드온, Blender 샘플 에셋을 쓰지 않음 | MIT |
| 재질, 애니메이션 | 직접 작성 (`src/view/surface.gdshader`, `look.gd`, `soldier_model.gd`) | MIT |
| 로딩 화면 그림 (`assets/ui/`) | 이 게임의 맵과 병사를 게임 엔진으로 촬영 (`art/keyart.gd`). 글꼴이 찍히지 않도록 맵 글씨는 숨기고 촬영 | MIT |
| 텍스처, 효과 그림, 물, 하늘 | 난수와 수식으로 생성 (`art/textures.py`, `art/effects.py`, `src/world/*.gdshader`, `arena.gd`). 사진이나 스캔을 쓰지 않음 | MIT |
| 효과음 | 코드로 합성 (`src/view/sfx.gd`) | MIT |
| 맵 "7번 부두" | 자체 설계 (`src/world/arena.gd`) | MIT |
| 아이콘 | 자체 제작 (`icon.svg`) | MIT |
| 게임 엔진 | [Godot Engine](https://godotengine.org) | MIT (서드파티 구성 요소 포함) |
| 글꼴 | 엔진 기본 글꼴, 한글은 실행 중인 OS의 글꼴을 사용 (파일을 배포하지 않음) | 엔진 고지에 포함 |

Godot과 엔진 서드파티 구성 요소의 고지문 전문은 게임 메뉴의 **오픈소스 라이선스**에서 볼 수 있습니다.

모델 생성에 쓴 Blender는 GPL 프로그램이지만 게임에 포함되지 않습니다. `art/*.py`의 GPL-3.0-or-later 표기는 이 저장소의 이전 커밋에 있는 같은 파일에도 적용됩니다. 스크립트가 GPL이어도 그 결과물인 모델과 그림은 MIT입니다. Blender로 만든 결과물은 만든 사람의 재산이며 GPL이 적용되지 않습니다 ([공식 FAQ](https://www.blender.org/support/faq/)).

무기는 실제 제품을 본뜨지 않은 가상 디자인입니다. 병사는 얼굴을 완전히 가려 특정 인물과 무관하며, 실제 군대나 단체의 표식을 쓰지 않습니다.

코드와 에셋은 Claude(Anthropic)의 도움으로 만들었습니다.

## 에셋을 추가할 때

- CC0, 또는 직접 만든 것만 추가하고 이 표에 출처를 적습니다.
- 비상업(NC) 조건, 출처 불명, 다른 게임에서 추출한 파일은 넣지 않습니다.
- 실제 총기의 상표와 이름, 다른 게임의 이름, 맵, 캐릭터를 쓰지 않습니다.

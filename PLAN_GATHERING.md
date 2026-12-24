# 집회관리 시스템 기획서 (방배정 앞단 확장)

기존 방배정 앱(PLAN.md)은 **그대로 두고**, 그 앞에 "집회 설정 → 신청 접수 → 입금 확인" 단계를 붙인다.
입금이 확인된 신청자는 버튼 한 번으로 기존 참석자 목록에 들어가고, 거기서부터는 지금의 방배정 흐름과 똑같다.

```
[운영자] 집회 설정 ──공개 링크──▶ [신청자] 집회 페이지 → 신청서(본인+동반자) → 완료(금액·계좌 안내)
                                                                    │
[신청자] 신청 조회(휴대폰+PIN) ◀──────── 상태/입금 확인 ─────────────┤
                                                                    ▼
[운영자] 신청·입금 관리: 입금 확인 → 확정 ──[참석자로 가져오기]──▶ 기존 참석자 → 방배정 → 현황
```

---

## 0. 먼저 정해야 할 것 (기본값으로 진행, 다르면 알려주세요)

| # | 질문 | 기본값 (이대로 만듦) | 다른 선택지 |
|---|---|---|---|
| 1 | "그룹당 회비"의 뜻 | **신청 1건(가족)당 고정 금액을 더한다** (예: 가족당 1만원) | 가족 합계 상한(최대 N원) / 그룹 정액제(인원 무관) |
| 2 | 할인 두 개가 겹치면 | **둘 다 적용**(전체참석 할인 → 기간 할인 순서로 곱) | 큰 할인 하나만 |
| 3 | 기간 할인(얼리버드) 기준일 | **신청일** — 제출 순간 금액이 확정돼 안내가 쉽다 | 입금일 |
| 4 | 나이 구분 | **출생연도 입력 → 연 나이(올해−출생연도)** 로 구분. 학년과 정확히 맞는다 | 만 나이 / 구분 직접 선택 |
| 5 | 가족 방배정 | 자동배정에 **'가족' 묶음 기준**만 추가. 남녀 섞인 가족은 성별 분리를 끄고 돌리거나 수동 배정 | 가족이면 성별 분리 예외 처리(알고리즘 변경) |

---

## 1. 구조

### 1.1 왜 서버가 필요해졌나
처음 방배정 앱은 **운영자 PC 한 대 + 로컬 JSON 파일**이었다. 새 요구사항 중 두 가지가 이걸 넘는다.

- 신청자가 **자기 휴대폰에서** 신청서를 낸다.
- 신청자가 **나중에 다시 조회**한다.

→ 신청 데이터는 인터넷 어딘가에 있어야 한다. 직접 서버를 짜지 않고 **Supabase 무료 요금제**를 쓴다.

### 1.2 왜 Supabase 인가 (Firebase 대신)
관리자 앱은 **Windows 에서도 돌아야 한다.** Firebase 공식 문서는 Windows 를 "개발용으로만, 실서비스용 아님"으로 못박고 있다.
Supabase 클라이언트는 순수 Dart 라 macOS·Windows·웹에서 똑같이 돈다.

그 외 이 프로젝트에 맞는 점:
- 이미지 저장소가 무료 요금제에 포함
- DB 함수(RPC)로 **휴대폰+PIN 조회를 서버 쪽에서 안전하게** 검사할 수 있다 (틀린 횟수 제한 포함)
- 대시보드에서 신청 데이터를 **엑셀처럼 보고 CSV 로 내보내기** 가능

### 1.3 무료 한도 (Supabase 요금 페이지 기준, 2026-09)

| 항목 | 한도 | 이 프로젝트 예상 |
|---|---|---|
| DB | 500MB | 신청 1건 ≈ 2KB → 수십만 건 |
| 파일 저장 | 1GB | 집회당 이미지 2장 ≈ 0.3MB (§2.3에서 줄임) |
| 전송량 | 5GB + CDN 캐시 전송 5GB / 월 | 페이지 1회 열람 ≈ 0.3MB → 월 1만 회 열람도 여유 |
| 업로드 1개 | 50MB | 앱에서 줄여서 올리므로 해당 없음 |
| 이미지 자동 변환 | 없음 | 그래서 **앱이 올리기 전에 직접 줄인다** |
| 자동 백업 | 없음 | 대시보드 CSV 내보내기로 집회마다 수동 백업 |
| **일시정지** | **1주일간 DB 사용이 없으면 멈춤** | §1.5 로 방지. 멈춰도 데이터는 그대로, 1년 안에 [Resume] |

### 1.4 앱 구성

| | 누가 | 어디서 | 데이터 |
|---|---|---|---|
| **관리자 앱** (`lib/main.dart`) | 운영자 | **macOS / Windows / 운영자 웹** | 집회·신청·이미지·방배정 전부 Supabase |
| **신청 웹** (새 진입점 `lib/main_public.dart`) | 신청자 | 휴대폰 브라우저 (카톡 링크) | Supabase |

- 같은 Flutter 프로젝트에서 웹으로 빌드한다. **회비 계산 코드를 신청 웹과 관리자 앱이 같이 쓰기 위해서**다 (따로 짜면 금액이 어긋난다).
- 신청 웹은 **GitHub Pages**(무료, 월 100GB)에 올린다. 무료 계정은 공개 저장소만 Pages 를 쓸 수 있으므로 **저장소를 공개로 바꾼다.**
  배포 = `main` 에 push 하면 `.github/workflows/deploy-web.yml` 이 테스트를 돌린 뒤 신청 웹(`lib/main_public.dart`)과 운영자 웹(`lib/main.dart`, `admin/` 아래)을 같이 빌드해 올린다.
  링크: 신청 `https://yjchae.github.io/room-assignment/?g=<집회id>` / 운영자 `https://yjchae.github.io/room-assignment/admin/`
- 방배정(방·참석자·배정)도 서버에 둔다. 집회마다 `room_plans` 행 하나에 `Event` JSON 문서를 통째로 저장한다 → **여러 PC·태블릿이 같은 방배정을 연다.**
  동시에 고치면 버전으로 막는다(`save_room_plan` 이 `CONFLICT` → 덮어쓰지 않고 최신 문서를 다시 읽는다).
  대신 **인터넷이 없으면 방배정도 저장되지 않는다.** 저장이 실패하면 화면 위에 경고 줄이 뜨고 다음 변경 때 다시 올린다. 수련회 장소 인터넷이 불안하면 앱바 [백업]으로 JSON 을 내려받아 둔다.

> `ponytail:` 변경마다 문서 전체를 올린다. 참석자 수천 명(1MB 미만)까지는 문제없다. 느려지면 방·참석자를 행으로 쪼갠다.

### 1.5 일시정지 방지
1. **자동 깨우기**: `.github/workflows/keepalive.yml` — GitHub Actions 가 3일마다 `gatherings` 를 1행 조회한다.
   공개 저장소는 Actions 가 무료 무제한이다. 단, **60일간 커밋이 없으면 GitHub 가 예약 실행을 끈다** (끄기 전에 메일이 오고, Actions 탭에서 [Enable workflow] 한 번이면 다시 켜진다).
   → 집회 사이에 몇 달 쉬면 꺼질 수 있으니 아래 2번을 같이 한다.
2. **운영 체크리스트**: 신청 공지 올리기 전에 신청 링크를 한 번 열어본다. 안 열리면 Supabase 대시보드에서 [Resume project], GitHub Actions 탭에서 keepalive 가 꺼져 있으면 [Enable workflow].

### 1.6 키 관리
- 앱에 넣는 건 **공개용(anon/publishable) 키**뿐이다. 이 키는 원래 공개돼도 되는 키고, 실제 권한은 §6 의 보안 규칙(RLS)이 막는다.
- **service_role 키는 앱·저장소 어디에도 넣지 않는다** (모든 규칙을 무시하는 키).
- 저장소가 공개이므로 **커밋 금지**: service_role 키, DB 비밀번호, 실제 참석자 데이터([백업]으로 내려받은 JSON·CSV 를 저장소 폴더에 두지 말 것), 실명·실제 전화번호가 든 테스트 데이터.

---

## 2. 집회 설정 (운영자)

### 2.1 설정 항목

| 구분 | 항목 | 예 |
|---|---|---|
| 기본 | 집회 이름 | 신촌하나교회 가족수양회 |
| | 주제 (여러 개, 칩으로 입력) | 영혼육, 다음세대 |
| | 일정 | 2026-10-09(금) ~ 10-11(일) → 2박3일 (기존 Event 시작/종료일과 같은 값) |
| | 장소명 / 주소 | ○○수양관 / 경기도 가평군 … (신청 웹에서 [지도 보기] = 네이버지도 검색 링크) |
| | 안내 문구 (여러 줄) | 준비물, 문의처 등 |
| 이미지 | 포스터 (세로) | 신청 웹 상단에 크게 |
| | 배경 (가로) | 신청 웹 배경(어둡게+흐리게 깔고 글씨는 위에) + 관리자 집회 목록 카드 |
| 회비 | 연령 구분별 금액표 (§3) | |
| | 그룹(신청 1건)당 금액 | 10,000 |
| | 전체 참석 할인율 | 0% |
| | 기간 할인 (여러 구간) | 09-01~09-20 신청 시 10% |
| 입금 | 은행 / 계좌번호 / 예금주 | 국민 000-00-0000 / 신촌하나교회 |
| 신청 | 신청 받기 켜기/끄기, 마감일(선택) | |
| | 추가 입력 항목 | 기존 "사용자 정의 항목"(교회, 직분 …) 그대로 신청서에 나온다 |

- 저장하면 방배정 `Event` 의 이름/시작일/종료일/사용자 정의 항목도 같이 갱신 (`Store.applyGathering`) → **방배정 쪽 코드는 아무것도 몰라도 된다.**
- [신청 링크 복사] 버튼 (카톡 공지용).

### 2.2 집회 목록 (새 첫 화면)

처음 앱은 집회 1개였다. 지금은 운영자 로그인 후 **집회 목록**(배경 이미지 카드, 일정, 신청 n건 · 확정 m건) → 하나 고르면 지금의 탭 화면으로 들어간다.

탭: **집회 설정 · 신청·입금** · 방 관리 · 참석자 · 방배정 · 자동배정 · 현황 (앞의 2개가 새것, 뒤 5개는 기존 그대로)

- 방배정은 집회마다 서버 `room_plans` 에 문서 하나 (§1.4).
- 서버에 연결이 안 되면 목록이 뜨지 않는다 — 연결되면 [새로고침]. 방배정을 못 불러온 채로 열면 경고 줄이 뜨고
  그동안 고친 내용은 저장하지 않는다 (빈 화면으로 서버 내용을 덮어쓰지 않게).

### 2.3 이미지 — 올리기 전에 앱이 줄인다

운영자는 휴대폰 사진이든 디자이너 원본이든 **아무 크기나 고르면 된다.** 관리자 앱이 줄여서 올린다.
(Supabase 무료 요금제엔 이미지 자동 변환이 없고, 원본 5MB 를 그대로 올리면 페이지 열 때마다 5MB 씩 나간다.)

| | 최대 가로폭 | JPEG 품질 | 목표 크기 | 이유 |
|---|---|---|---|---|
| 포스터 | 900px | 80 | ≤ 250KB | 휴대폰 화면 폭(≈400pt) × 2배 해상도면 충분 |
| 배경 | 960px | 60 | ≤ 80KB | 어둡게+흐리게 깔리므로 저해상도로도 티가 안 난다 |

- 목표 크기를 넘으면 품질을 10씩 낮춰 다시 (최저 50).
- 올리기 전 미리보기 + **"4.2MB → 230KB"** 표시.
- 받는 형식: JPG / PNG / WebP (원본 20MB 이하). 아이폰 HEIC 는 못 읽으므로 "JPG 로 저장해서 올려주세요" 안내.
- 줄이는 작업은 `image` 패키지(순수 Dart → Windows 도 됨)로 **별도 isolate** 에서 — 큰 사진은 1~2초 걸려서 화면이 멈추지 않게.
- 저장: 공개 버킷 `gathering-images/<집회id>/poster-<시각>.jpg`, 캐시 1년.
  파일명에 시각을 넣어 **교체할 때마다 새 이름** → 브라우저·CDN 이 옛 이미지를 붙들고 있을 일이 없고, 다시 방문한 사람은 캐시에서 읽어 전송량이 안 든다. 교체하면 옛 파일은 지운다.

---

## 3. 회비 계산

### 3.1 연령 구분

출생연도로 연 나이(`집회 연도 − 출생연도`)를 구해 구분한다. 경계는 운영자가 바꿀 수 있다.

| 구분 | 연 나이 (기본) | 학년 |
|---|---|---|
| 영유아 | 0 ~ 3 | |
| 유치 | 4 ~ 6 | |
| 초등 | 7 ~ 12 | 초1 ~ 초6 |
| 중고등 | 13 ~ 18 | 중1 ~ 고3 |
| 성인 | 19 ~ | |

### 3.2 금액표 (구분 × 참석 형태)

| 구분 | 전체 참석 (정액) | 부분 참석 1박당 | 당일(무박) |
|---|---|---|---|
| 성인 | 150,000 | 70,000 | 30,000 |
| 중고등 | 120,000 | 60,000 | 25,000 |
| 초등 | 100,000 | 50,000 | 20,000 |
| 유치 | 60,000 | 30,000 | 10,000 |
| 영유아 | 0 | 0 | 0 |

### 3.3 계산 규칙

```
1인 금액
  전체 참석 = 전체정액[구분]  (비워두면 1박당 × 전체 박수)  × (1 − 전체참석 할인율)
  부분 참석 = 박수 > 0 ? 1박당[구분] × 박수 : 당일[구분]
              단, 전체 참석 금액을 넘지 않는다   (2박 부분참석이 전체참석보다 비싸지는 일 방지)

신청 합계 = Σ 1인 금액 × (1 − 기간할인율[신청일])  +  그룹당 금액
            원 미만 버림
지정 할인 = 신청 합계 × 지정%  +  지정 금액   (운영자가 신청 1건에 준다. 합계를 넘지 않는다)
```

예) 2박3일, 9/10 신청(얼리버드 10%), 그룹당 10,000원

| 이름 | 구분 | 일정 | 금액 |
|---|---|---|---|
| 아빠 | 성인 | 전체 | 150,000 |
| 엄마 | 성인 | 전체 | 150,000 |
| 첫째(2012년생) | 중고등 | 전체 | 120,000 |
| 둘째(2021년생) | 유치 | 토~일 1박 | 30,000 |
| 소계 | | | 450,000 |
| 기간 할인 10% | | | −45,000 |
| 그룹당 | | | +10,000 |
| **합계** | | | **415,000** |

신청서 하단에 이 표가 **입력하는 대로 바로 바뀌며** 보인다. 조회 화면·관리자 화면도 같은 표를 쓴다.

- 계산 함수는 `lib/gathering.dart` 의 `quote()` 하나. 위 예시를 그대로 `test/fee_test.dart` 로 박아둔다.
- 신청 웹이 계산한 금액은 **참고용으로만 저장**(`quoted`)한다. 관리자 앱은 항상 다시 계산해서 보여주고, 다르면 표시한다 (브라우저 값은 조작될 수 있고, 회비 설정이 나중에 바뀔 수도 있다).
- 신청일(`created_at`)은 DB 가 `now()` 로 찍는다 → 브라우저 시계를 바꿔서 얼리버드를 받을 수 없다.

---

## 4. 신청 (신청 웹)

### 4.1 집회 페이지
배경 이미지 위에 포스터, 집회 이름, 주제 칩, 일정, 장소([지도 보기]), 안내 문구, 회비표, 입금계좌([복사]).
하단 버튼: **[신청하기] [신청 조회]**. 신청 마감이면 [신청하기] 대신 "마감되었습니다".

### 4.2 신청서 (한 페이지, 휴대폰 세로 기준)

**신청자(대표)**: 이름, 성별, 출생연도, 휴대폰, 셀/존, 사용자 정의 항목, 입금자명(기본=신청자 이름), 메모, **조회용 PIN 4자리**

**동반 참석자** [+ 추가] 반복: 이름, 성별, 출생연도, 관계(배우자/자녀/부모/기타), 셀/존(기본 = 신청자와 같음)

**사람마다 참석 일정**: 신청자는 [전체 참석] 꺼짐(날짜를 직접 고름, 운영자 접수·하루짜리 집회는 켜짐) → 끄면 도착일 · 출발일 선택(집회 기간 안에서만)

**하단 고정 바**: `성인 2 · 중고등 1 · 유치 1  |  합계 415,000원  [내역 ▾]`

**개인정보 수집·이용 동의** 체크 (필수 — 수집 항목, 목적: 집회 운영/방배정, 보유기간: 집회 종료 후 3개월).

[신청하기] → 확인 창(인원·일정·금액) → 제출 → **완료 화면**: 금액, 입금계좌([복사]), "입금자명을 ○○○(으)로 해주세요", "휴대폰번호와 PIN으로 조회할 수 있습니다".

검증: 이름 필수, 출생연도·성별·셀·존은 운영자가 집회마다 안 받음/선택/필수로 정함(기본: 출생연도·성별 필수), 휴대폰 형식(010-…), PIN 숫자 4자리, 도착일 ≤ 출발일, 1~200명(단체 신청 — §29).
**휴대폰 1개 = 신청 1건.** 같은 번호로 이미 신청이 있으면 "이미 신청하셨습니다 — 조회에서 수정하세요" 안내 (가족은 한 신청서에 동반자로 넣는다).

### 4.3 신청 조회
휴대폰 + PIN → 내 신청:

- 상태 배지: **입금대기 / 입금확인(확정) / 취소**
- 참석자·일정·금액 내역, 확인된 입금액, 입금계좌
- **입금대기일 때만** [수정] [신청 취소] 가능. 확정 후에는 "변경은 담당자에게 문의" 안내.
- PIN 을 **30분 안에 5번 틀리면** 그 번호는 30분간 조회 잠금 (DB 함수 안에서 처리 — 4자리 PIN 을 전부 대입해 보는 걸 막는다).
- PIN 을 잊으면 → 운영자가 관리자 앱에서 새 PIN 을 정해준다.

---

## 5. 신청·입금 관리 (운영자, 관리자 앱)

### 5.1 목록
| 신청일 | 신청자 | 인원 | 일정 | 금액 | 입금자명 | 입금액 | 상태 |
|---|---|---|---|---|---|---|---|
| 09-10 | 홍길동 | 성인2·중고등1·유치1 | 전체3·부분1 | 415,000 | 홍길동 | — | 입금대기 |

- 필터: 상태(전체/입금대기/확정/취소), 검색(신청자·동반자 이름, 입금자명, 휴대폰)
- 상단 합계: 신청 n건 · m명 / 입금대기 합계 / 확정 합계
- 행 표시: **금액 불일치**(신청 때 금액 ≠ 지금 계산 금액), **차액**(입금액 ≠ 금액)

### 5.2 입금 확인
- 행 선택 → 오른쪽 상세(참석자, 금액 내역) → **[입금 확인]** 창: 입금액(기본 = 금액), 입금일(기본 = 오늘), 입금자명 → **확정**.
  입금액이 금액과 다르면 경고만 하고 확정은 된다 (현장에서 필요한 경우가 있음 — 초과배정을 막지 않는 기존 원칙과 같다).
- 여러 행 체크 → **[일괄 확정]** (입금액 = 금액).
- [취소] — 확정된 건 취소 시 메모(환불 등) 입력.
- 운영자는 확정 후에도 신청 내용을 고칠 수 있다. 금액이 늘면 차액이 표시된다.
- [PIN 재설정].

### 5.3 참석자로 가져오기 (방배정과 연결)
참석자 탭에 **[신청에서 가져오기]** 버튼 하나. 서버에서 **확정된 신청**을 읽어 방배정 참석자와 맞춘다 (`Store.syncRegistrations`):

| 신청 쪽 | 참석자 쪽 동작 |
|---|---|
| 새로 확정된 사람 | 추가 |
| 내용이 바뀐 사람 | 이름·성별·나이·전화·셀·존·사용자항목·일정만 덮어씀. **배정된 방(roomId)과 기타(note)는 유지** |
| 취소된 신청 | 제거. 방이 배정돼 있었으면 목록을 보여주고 확인 후 제거 |

결과: "추가 5 · 변경 2 · 제거 1" 스낵바. 몇 번 눌러도 같은 결과(사람마다 고정 id 로 맞춤).

변환: `Attendee.id = Person.id`, `age = 집회연도 − 출생연도`, `phone = 본인 번호 ?? 신청자 번호`, 전체 참석이면 체크인/아웃 = 집회 시작/종료일.
`Attendee` 에 `registrationId` 필드 1개 추가 → 자동배정 묶음 기준에 **'가족'** 한 줄 추가 (`GroupField.of` 에 case 하나).

붙여넣기 등록은 그대로 둔다 — 현장 등록자, 신청 없이 오는 강사/스태프용.

---

## 6. 데이터 (Supabase)

`supabase/schema.sql` 한 파일에 테이블 + 권한 + 함수를 전부 둔다. 회비표·참석자 목록은 **jsonb 한 칸**에 Dart 모델을 그대로 넣는다 (컬럼으로 쪼갤 이유가 없다 — 조건 검색은 신청 단위로만 한다).

```sql
create extension if not exists pgcrypto;

create table admins (user_id uuid primary key references auth.users on delete cascade);
create function is_admin() returns boolean language sql stable security definer as
  $$ select exists (select 1 from admins where user_id = auth.uid()) $$;

create table gatherings (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  themes text[] default '{}',
  place text, address text, notice text,
  start_date date not null, end_date date not null,
  poster_url text, background_url text,
  fee jsonb not null default '{}',        -- FeeRule
  bank jsonb,                              -- {bank, account, holder}
  form_fields text[] default '{}',         -- 사용자 정의 항목
  open boolean default false, deadline date,
  created_at timestamptz default now()
);

create table registrations (
  id uuid primary key default gen_random_uuid(),
  gathering_id uuid not null references gatherings on delete cascade,
  phone text not null,                     -- 숫자만
  pin_hash text not null,                  -- crypt(pin, gen_salt('bf'))
  people jsonb not null,                   -- [Person], [0] = 신청자
  depositor text, memo text,
  quoted int not null,                     -- 신청 때 보여준 금액(참고)
  status text not null default 'pending' check (status in ('pending','confirmed','cancelled')),
  paid int not null default 0, paid_at date, admin_memo text,
  created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
-- 부분 유니크 인덱스 (gathering_id, phone) where status <> 'cancelled'
--   → 진행 중인 신청은 1번호 1건, 취소한 사람은 다시 신청 가능

create table lookup_failures (phone text not null, at timestamptz not null default now());  -- PIN 오답 기록
```

권한 (RLS):

| 대상 | 누구나(신청자) | 운영자 (`is_admin()`) |
|---|---|---|
| `gatherings` | 읽기 | 읽기·쓰기 |
| `registrations`, `lookup_failures` | **직접 접근 불가** — 아래 함수로만 | 읽기·쓰기 |
| 스토리지 `gathering-images` | 읽기(공개 버킷) | 올리기·지우기 |
| `room_plans` (방배정) | 접근 불가 | 읽기·쓰기 — 저장은 `save_room_plan` (버전 검사) |

- 운영자 가입: 누구나 [가입 신청]할 수 있지만(대시보드에서 가입 켜 둠) `admins` 에 없으면 아무 데이터에도 못 닿는다.
  기존 운영자가 관리자 앱 [운영자 승인]에서 승인(`approve_admin`)하거나 거절(`reject_admin` = 계정 삭제)한다.
  첫 운영자만 대시보드에서 `admins` 에 직접 한 줄 넣는다.

신청 웹이 부르는 함수 (전부 `security definer`, 함수 안에서 검사):

| 함수 | 하는 일 |
|---|---|
| `submit_registration(gathering_id, phone, pin, people, depositor, memo, quoted)` | 신청 받는 중인지·마감일·인원 1~200명 확인 후 insert. 번호 중복이면 에러 |
| `lookup_registration(gathering_id, phone, pin)` | 최근 30분 오답 5회면 거부 → PIN 확인 → 신청 반환 (`pin_hash`·`admin_memo` 는 빼고). 틀리면 `lookup_failures` 에 기록하고 에러 대신 **null** (에러를 던지면 오답 기록까지 롤백돼 횟수 제한이 무력화된다) |
| `update_registration(gathering_id, phone, pin, people, depositor, memo, quoted)` | PIN 확인 + `pending` 일 때만 수정. 상태·입금액은 못 건드린다 |
| `cancel_registration(gathering_id, phone, pin)` | PIN 확인 + `pending` 일 때만 취소 |
| `reset_pin(registration_id, pin)` | 운영자 전용 |

- 실제 SQL 전체는 `supabase/schema.sql`. 권한 검증은 `supabase/test.sql` — 로컬 Postgres 에 Supabase 흉내(auth·storage·역할)를 깔고,
  로그인 안 한 상태로 신청 목록 읽기 / 확정으로 바꾸기 / 입금액 바꾸기 / 마감 후 신청 / PIN 6회째 등이 전부 거부되는지 본다.

Dart 모델 (`lib/gathering.dart`, 파일 하나):

```dart
enum AgeGroup { adult, youth, child, kinder, infant } // 성인 중고등 초등 유치 영유아

class FeeRule {
  Map<AgeGroup, int?> full;      // 전체 참석 정액 (null = 1박당 × 박수)
  Map<AgeGroup, int> perNight;   // 부분 참석 1박당
  Map<AgeGroup, int> dayOnly;    // 당일
  Map<AgeGroup, int> minAge;     // 구분 시작 연 나이 (성인 19, 중고등 13 …)
  int perRegistration;           // 그룹(신청 1건)당
  int fullDiscountPct;           // 전체 참석 할인 %
  List<({DateTime from, DateTime to, int pct})> periods; // 기간 할인
}

class Gathering { String id, name; List<String> themes; String? place, address, notice, posterUrl, backgroundUrl;
                  DateTime start, end; FeeRule fee; Bank? bank; List<String> formFields; bool open; DateTime? deadline; }

class Person { String id, name, gender, relation; int birthYear; DateTime? checkIn, checkOut; // null = 집회 시작/종료일
               String? phone, cell, zone; Map<String, String> extra; }

class Registration { String id, gatheringId, phone; List<Person> people; String? depositor, memo;
                     int quoted, paid; String status; DateTime createdAt; DateTime? paidAt; }

/// 신청 합계와 내역. 신청 웹·조회·관리자 화면 전부 이것 하나를 부른다. (구현됨: lib/gathering.dart)
/// 전체 참석 여부는 필드로 두지 않고 "일정 = 집회 기간 전체" 로 판정한다 (상태가 어긋날 일이 없게).
Quote quote(FeeRule fee, {required DateTime start, required DateTime end,
                          required List<Person> people, required DateTime appliedAt});
```

---

## 7. 파일 구조 (추가분)

```
lib/
  main.dart                     (수정) 운영자 로그인 → 집회 목록 → 탭 7개
  main_public.dart              (신규) 신청 웹 진입점: 집회 페이지 / 신청서 / 조회
  gathering.dart                (신규) Gathering·FeeRule·Person·Registration + quote()
  config.dart                   (신규) 서버 주소·공개용 키·신청 링크
  remote.dart                   (신규) Supabase 호출 모음 (목록·저장·RPC·이미지 줄이기+업로드)
  widgets/quote_table.dart      (신규) 금액 내역표·신청 상태 뱃지 (두 앱 공용)
  screens/gatherings.dart       (신규) 집회 목록
  screens/gathering_settings.dart (신규) 집회 설정
  screens/registrations.dart    (신규) 신청·입금 관리
  models.dart                   (수정) Attendee.registrationId
  store.dart                    (수정) 방배정을 서버 문서로 읽고 쓰기(버전 검사) + applyGathering() + syncRegistrations()
  auto_assign.dart              (수정) GroupField '가족'
supabase/schema.sql             (신규) 테이블 + RLS + 함수 + 스토리지 버킷 권한
.github/workflows/keepalive.yml (신규) 3일마다 DB 1행 조회
.github/workflows/deploy-web.yml (신규) main push → 테스트 → 신청 웹·운영자 웹 빌드 → GitHub Pages
test/fee_test.dart              (신규) 회비 계산 — §3.3 예시 + 경계(부분>전체 상한, 할인 겹침, 영유아 0원)
supabase/test.sql               (신규) 로컬 Postgres 에서 권한·함수 거부 시나리오 검증
test/gathering_test.dart        (신규) 모델 JSON · 이미지 줄이기 · 신청 → 참석자 가져오기 · '가족' 기준
test/gathering_widget_test.dart (신규) 신청 웹(휴대폰 폭)·관리자 화면 — 가짜 서버로
```

- 신청 웹에 들어가는 파일(`main_public.dart`, `gathering.dart`, `remote.dart`, `theme.dart`, `widgets/quote_table.dart`)은 `dart:io` 를 import 하지 않는다 (웹 빌드가 깨짐). `main_public.dart` 는 운영자 쪽(`store.dart`, `screens/`)을 가져오지 않는다.
- 새 의존성: `supabase_flutter`(서버·로그인·스토리지), `file_picker`(이미지 고르기), `image`(줄이기, 순수 Dart).
  macOS 는 entitlements 에 `com.apple.security.network.client` 와 사용자 선택 파일 읽기 권한 추가.
- 로컬 비밀번호 잠금(auth.dart)은 없앴다. 관리자 앱은 첫 화면부터 Supabase 운영자 로그인이고, 로그인은 기기에 남는다 (`main.dart` 의 `Gate`).

---

## 8. 구현 순서

1. **`gathering.dart` + `quote()` + `fee_test.dart`** — 돈 계산이 먼저 맞아야 나머지가 의미 있다
2. Supabase 프로젝트 생성 + `schema.sql` 적용, 운영자 계정 1개, 권한 거부 시나리오 확인, `keepalive.yml`
3. 집회 목록 + 집회 설정 화면 (이미지 줄이기+업로드, `image_test.dart`), Store 집회별 파일 + 기존 event.json 이전 (나중에 서버 문서로 바뀜 — §10)
4. 신청 웹: 집회 페이지 → 신청서 → 완료, 저장소 공개 전환 + GitHub Pages 자동 배포
5. 신청 조회 + 수정/취소
6. 신청·입금 관리 (확인·일괄 확정·취소·PIN 재설정)
7. 참석자로 가져오기 + 자동배정 '가족' 기준
8. 기존 테스트 전부 통과 + **Windows 에서 관리자 앱 한 바퀴** (로그인 → 이미지 업로드 → 입금 확인 → 가져오기 → 방배정)

---

## 9. 나중에 (지금 안 만드는 것)

- **은행 거래내역 붙여넣기 자동 대사** — 인터넷뱅킹 거래내역을 붙여넣으면 입금자명+금액으로 신청과 짝지어 일괄 확정. 기존 붙여넣기 파서 재사용. 신청이 수백 건 넘어가 수동 확인이 힘들어지면.
- 문자/알림톡 발송 (신청 완료·입금 확인) — 유료 서비스 연동 필요
- 온라인 결제(카드/간편결제) — PG 계약 필요
- 정원 제한·대기자 — 요청 오면 `gatherings.capacity` 한 칸
- 식사 인원 집계, 차량/셔틀 신청 — 사용자 정의 항목으로 먼저 받아보고 부족하면
- 신청 링크 QR 코드
- HEIC(아이폰 원본) 이미지 읽기 — 운영자가 불편해하면
- 자동 백업 — Pro 요금제($25/월) 또는 GitHub Actions 로 주 1회 `pg_dump`
- 집회 종료 후 개인정보 일괄 삭제 버튼 (지금은 집회 삭제 = 신청 전체 삭제로 대체)
- 운영자가 관리자 앱에서 신청자 명단(사람) 고치기 — 지금은 신청자가 입금 전 [조회 → 수정]으로 고치거나,
  운영자가 [입금대기로 되돌리기] 후 신청자에게 수정을 부탁한다. 요청 오면 신청서 입력칸을 관리자 앱에서 재사용.

---

## 10. 구현 현황 (2026-09-14)

1~8단계 구현 완료. 기획과 달라진 점 (위 본문은 달라진 대로 고쳐 두었다):

- **방배정도 서버로 옮겼다** (§1.4). 여러 PC·태블릿이 같은 방배정을 쓰도록. 로컬 `event.json`·`events/<id>.json` 은 더 이상 쓰지 않는다 —
  예전 PC 의 파일은 앱바 [백업 → JSON 파일로 되살리기]로 올릴 수 있다.
- **로컬 비밀번호 잠금(auth.dart)을 없앴다.** 관리자 앱은 첫 화면부터 운영자 로그인이다 (`main.dart` 의 `Gate`).
- **운영자 웹** (`/admin/`) 을 신청 웹과 같이 배포한다.
- **운영자 가입 신청 + 승인** (§6). 공개 가입을 끄는 대신 승인 전엔 아무 데이터에도 못 닿게 했다.
- 앱바 [백업]: 방배정 JSON 내려받기·되살리기, 참석자 CSV(엑셀) 내려받기.

- **당일(0박) 참석자는 [신청에서 가져오기]에서 빠진다.** 방이 필요 없고, 방배정 쪽 정원 계산은
  "하룻밤도 안 겹치는 사람 = 모든 밤 차지"로 세기 때문에 넣으면 정원이 틀어진다. 가져오기 결과에 "당일 N명 제외"로 표시.
- 운영자의 신청자 명단 수정은 §9 로 미뤘다.
- 신청 조회는 휴대폰+PIN (서버 함수에서 30분 5회 잠금) — §0 결정대로.
- 이미지 줄이기: EXIF 회전 반영, 투명 PNG 는 흰 바탕, 깨진 파일은 "읽지 못했습니다" 안내.

운영자가 할 일 (코드 밖):

1. 저장소 공개 전환 → Settings → Pages → Source: **GitHub Actions**
2. **Windows PC 에서 관리자 앱 한 바퀴** (로그인 → 이미지 업로드 → 입금 확인 → 가져오기 → 방배정) — macOS 에서는
   Windows 빌드를 할 수 없어 아직 못 해봤다.

---

## 11. 집회 구분 — 집회 / 홈스테이

집회를 만들 때 **구분**을 고른다.

| 구분 | 신청자 | 확정하면 | 방 | 참석자 |
|---|---|---|---|---|
| **집회** (지금까지) | 참석자 본인·가족 | 신청자가 **참석자**가 된다 | 운영자가 호수로 만든다 | 신청에서 온다 |
| **홈스테이** (추가) | 재워 줄 **가정** | 그 가정 이름으로 **방**이 생긴다 | 확정된 신청 1건 = 방 1개 | 운영자가 직접 등록(붙여넣기·직접 추가) |

```
[홈스테이]
운영자: 집회 만들기(구분=홈스테이) ──링크──▶ 가정: 신청(이름·연락처·수용 인원)
                                                  │
운영자: 신청·입금 관리에서 [확정] ──▶ 방 "김철수" 자동 생성 (정원 = 수용 인원)
운영자: 참석자 등록(붙여넣기) ──▶ 방배정 화면에서 가정에 배치
                                                  ▼
가정: [신청 조회] 에서 우리 집에 배정된 참석자 명단을 본다
```

### 11.0 결정 (기본값으로 진행, 다르면 알려주세요)

| # | 질문 | 기본값 (이대로 만듦) | 다른 선택지 |
|---|---|---|---|
| 1 | 홈스테이 신청자의 가족은 참석자가 되나 | **안 된다.** 신청자는 방 주인이다. `syncRegistrations` 를 아예 부르지 않는다 | 가족도 참석자로 넣고 정원에서 뺀다 |
| 2 | 수용 인원을 어디서 받나 | **사용자 정의 항목 `수용 인원`** — 이미 있는 기능을 그대로 쓴다. 홈스테이 집회를 만들면 `form_fields` 에 기본으로 들어간다 | 신청서에 전용 숫자 칸 신설(스키마·RPC 3개 변경) |
| 3 | 방 정원을 나중에 바꾸면 | **운영자 것이 이긴다.** 정원은 방을 **만들 때 한 번만** 신청에서 가져온다 | 신청을 고치면 정원도 따라간다 |
| 4 | 가정에 보여 줄 참석자 정보 | **이름 · 성별 · 나이 · 연락처 · 셀 · 존.** 운영자 메모(`note`)는 안 보여준다 | 연락처를 빼고 이름만 |
| 5 | 구분을 나중에 바꾸기 | **못 바꾼다.** 만들 때만 정한다 (이미 만든 방·배정과 어긋난다). 설정 화면엔 배지로 보여만 준다 | 설정에서 변경 허용 |
| 6 | 홈스테이 회비 | **회비 0 = 무료 집회** 로 둔다. 지금 코드가 회비·계좌를 숨기고 상태를 '대기/확정' 으로 부른다 | 홈스테이 전용 문구 |

### 11.1 데이터

**`gatherings.kind`** (신규 칸)

```sql
alter table public.gatherings add column if not exists kind text not null default 'gathering'
  check (kind in ('gathering', 'homestay'));
```

```dart
// gathering.dart
enum GatheringKind { gathering('집회'), homestay('홈스테이'); ... }
class Gathering { GatheringKind kind; bool get isHomestay => kind == GatheringKind.homestay; }
```
`toRow`/`fromRow` 에 넣는다 → `copy()` 와 [과거 집회에서 가져오기] 가 그대로 따라온다.

**`Room.registrationId`** (신규 칸, `models.dart`)

```dart
/// 홈스테이에서 이 방을 만든 신청 id. null = 운영자가 손으로 만든 방.
/// 신청 조회에 "우리 집에 배정된 사람" 을 돌려줄 때 이 값으로 찾는다.
String? registrationId;
```
방배정 문서(JSON) 안에만 있으므로 DB 변경 없음. 예전 문서는 null 로 읽힌다.

**수용 인원** — 새 칸을 만들지 않는다. 신청서의 사용자 정의 항목 `수용 인원` 값(`people[0].extra['수용 인원']`)을
정수로 읽고, 없거나 숫자가 아니면 기본 4.

### 11.2 확정 → 방 생성 (`Store`)

```dart
/// 홈스테이: 확정된 신청 1건 = 방 1개. 몇 번 불러도 결과가 같다 (신청 id 로 맞춘다).
({int added, int updated, int removed}) syncHomestayRooms(
  Gathering g, List<Registration> regs, {bool remove = true});

/// 지워질 방 중 사람이 배정된 방. 지우기 전에 운영자에게 보여준다.
List<Room> homestayWouldRemove(Gathering g, List<Registration> regs);
```

- 확정 신청에 방이 없으면 만든다 — `roomNo` = 신청자 이름, `capacity` = 수용 인원(기본 4),
  `note` = 전화번호, `gender` = null, `registrationId` = 신청 id.
- 이미 있으면 **이름만** 맞춘다 (신청자가 이름을 고치면 따라간다). 정원·기타·자리는 운영자 것.
- `remove: true` 일 때 확정이 아닌 신청의 방을 지우고, 배정돼 있던 사람은 미배정으로 돌린다
  (`deleteRoom` 과 같은 처리). `remove: false` = 확정 버튼이 자동으로 부를 때 — 말없이 배정이 풀리면 안 된다.
- 방 이름이 겹쳐도 그대로 둔다 (동명이인). 보드에서는 `note` 의 전화번호로 구분한다.

부르는 자리는 지금 `syncRegistrations` 를 부르는 **그 두 곳 그대로**, 구분으로 갈라진다.

| 자리 | 집회 | 홈스테이 |
|---|---|---|
| `registrations.dart` 입금 확인 / 일괄 확정 (`_syncConfirmed`) | `syncRegistrations(remove: false)` | `syncHomestayRooms(remove: false)` |
| `attendees.dart` [신청에서 가져오기] | 지금 그대로(경고 → 충돌 확인 → 가져오기) | `homestayWouldRemove` 경고 → `syncHomestayRooms()` |

### 11.3 신청자에게 배정 결과 보여주기

방배정은 `room_plans` 에 있고 RLS 로 운영자만 읽는다. 신청자는 지금도 RPC 로만 드나드니
**`lookup_registration` 이 같이 돌려준다.**

```sql
-- 이 신청으로 만든 방에 배정된 참석자. 운영자 메모(note)는 빼고 준다.
create or replace function public._assigned(p_gathering uuid, p_registration uuid) returns jsonb
language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object(
           'name', a->>'name', 'gender', a->>'gender', 'age', a->'age',
           'phone', a->>'phone', 'cell', a->>'cell', 'zone', a->>'zone')), '[]'::jsonb)
    from public.room_plans p,
         jsonb_array_elements(p.data->'rooms') r,
         jsonb_array_elements(p.data->'attendees') a
   where p.gathering_id = p_gathering
     and r->>'registrationId' = p_registration::text
     and a->>'roomId' = r->>'id'
$$;
```
`lookup_registration` 의 반환을 `(to_jsonb(r) - 'pin_hash' - 'admin_memo') || jsonb_build_object('assigned', public._assigned(...))` 로 바꾼다.
일반 집회는 `registrationId` 를 가진 방이 없어 항상 `[]` — 구분 검사를 따로 하지 않는다.
`_assigned` 는 `revoke execute ... from public, anon, authenticated` (security definer 안에서만 불린다).

```dart
// gathering.dart — 신청 조회 화면에만 쓰는 값이라 클래스 대신 record.
typedef AssignedGuest = ({String name, String gender, int age,
                          String? phone, String? cell, String? zone});
class Registration { List<AssignedGuest> assigned; }
```

**신청 웹** (`main_public.dart` `LookupPage._view`) — 확정된 홈스테이 신청에 섹션 하나:

```
우리 집에 배정된 참석자 (3명)
  홍길동   남 34   010-1234-5678
  김영희   여 29   010-2222-3333   믿음셀
  ...
```
비어 있으면 "아직 배정 전입니다. 배정되면 여기에 표시됩니다."

### 11.4 운영자 화면

- **새 집회 다이얼로그** (`gatherings.dart`): 맨 위에 구분 `SegmentedButton` 2개(집회/홈스테이).
  홈스테이를 고르면 `formFields` 에 `수용 인원` 을 기본으로 넣고, 안내 문구 한 줄을 바꾼다.
  과거 집회에서 가져올 때는 그 집회의 구분을 따른다.
- **집회 설정**: '기본 정보' 카드에 구분 배지(읽기 전용).
- **라벨** (홈스테이일 때만): 왼쪽 메뉴 `방 관리 → 가정 관리`, `방배정 → 가정 배정`,
  보드의 층 머리글 `기타 → 가정`, 방 타일 툴팁의 `"101호" → "김철수"`.
- 방배정·자동배정·현황은 **손대지 않는다**. 방이 가정일 뿐 하는 일이 같다.

### 11.5 안 만드는 것

- 홈스테이 전용 신청서 (주소·차량·알레르기 등) — 필요하면 사용자 정의 항목으로.
- 가정↔참석자 매칭 자동화(성별·연령 선호) — 기존 자동배정으로 충분한지 먼저 써 본다.
- 가정에게 알림(문자·카톡) — 링크를 직접 공지한다.

---

## 12. 일정표

집회 기간 동안 날짜마다 무엇을 하는지 운영자가 적고, 신청 웹에서 누구나 본다.

### 12.1 데이터

```sql
alter table public.gatherings add column if not exists schedule jsonb not null default '[]';
```
`gatherings` 는 이미 **누구나 읽기** 라 신청 웹이 RPC 없이 그대로 읽는다.

```dart
// gathering.dart — 시간은 '09:00' 같은 자유 문자열. 비워도 된다(종일 일정).
typedef ScheduleItem = ({DateTime date, String time, String title});
class Gathering { List<ScheduleItem> schedule; }
```
저장 모양: `[{"date":"2026-10-09","time":"19:30","title":"개회예배"}, ...]`.
정렬은 보여줄 때 (날짜 → 시간 → 입력순).

### 12.2 운영자 편집 (집회 설정에 카드 하나)

```
일정표
 10-09(금)   [19:30] [개회예배                    ]  🗑
             [21:00] [조별 모임                   ]  🗑
             + 줄 추가
 10-10(토)   [     ] [자유 시간 (하루 종일)        ]  🗑
             + 줄 추가
```
- 집회 기간(`g.days`) 날짜마다 한 묶음. 날짜를 바꾸면 묶음도 따라 바뀐다.
- 내용이 빈 줄은 [저장] 때 버린다.
- **기간 밖 날짜의 항목은 화면에 안 보이지만 지우지도 않는다.** 날짜를 잘못 바꿨다 되돌리면 그대로 살아 있다.
- 다른 설정과 같이 [저장] 을 눌러야 신청 웹에 반영된다.

### 12.3 신청 웹 (집회 페이지)

회비 위, 집회 정보 아래에 '일정' 섹션. 비어 있으면 섹션을 안 그린다.

```
일정
 10-09(금)   19:30  개회예배
             21:00  조별 모임
 10-10(토)          자유 시간
```

---

## 13. 구현 순서 (§11 · §12)

1. **모델·스키마** — `Gathering.kind`·`schedule`, `Room.registrationId`, `AssignedGuest`,
   `supabase/schema.sql` (칸 2개 + `_assigned` + `lookup_registration`), `supabase/test.sql` 검증 추가.
2. **일정표** — 집회 설정 편집 카드 + 신청 웹 표시. (§11 과 독립이라 여기서 한 번 끝난다)
3. **집회 구분** — 새 집회 다이얼로그, 설정 배지, 홈스테이 라벨.
4. **확정 → 방 생성** — `Store.syncHomestayRooms` / `homestayWouldRemove`, 확정·가져오기 두 자리 분기.
5. **배정 결과 조회** — `Registration.assigned` 읽기 + 신청 조회 화면 섹션.
6. `flutter analyze && flutter test`, `psql -f supabase/test.sql`.

**손대는 파일**

| 파일 | 무엇 |
|---|---|
| `supabase/schema.sql` | `kind`·`schedule` 칸, `_assigned`, `lookup_registration`, 권한 |
| `supabase/test.sql` | 홈스테이 배정 조회 검증 |
| `lib/gathering.dart` | `GatheringKind`, `schedule`, `ScheduleItem`, `AssignedGuest`, `Registration.assigned` |
| `lib/models.dart` | `Room.registrationId` (toJson/fromJson) |
| `lib/store.dart` | `syncHomestayRooms`, `homestayWouldRemove` |
| `lib/main.dart` | 홈스테이일 때 메뉴 라벨 |
| `lib/screens/gatherings.dart` | 새 집회 다이얼로그의 구분 |
| `lib/screens/gathering_settings.dart` | 구분 배지, 일정표 카드 |
| `lib/screens/registrations.dart` | 확정 때 구분 분기 |
| `lib/screens/attendees.dart` | [신청에서 가져오기] 구분 분기 |
| `lib/widgets/room_board.dart` | 층 머리글·툴팁 라벨 |
| `lib/main_public.dart` | 일정 섹션, 배정된 참석자 섹션 |
| `test/` | 일정표 왕복, 홈스테이 방 생성(멱등·삭제 경고), 배정 조회 파싱 |

### 13.1 구현 현황 (2026-09-19)

§11·§12 구현 완료. 기획과 달라진 점:

- **홈스테이의 [신청에서 가져오기] 는 [가정 관리] 화면에 뒀다.** 참석자 화면에서는 숨긴다 —
  홈스테이에서 신청은 참석자가 아니라 방이 되기 때문에 그 화면에 있으면 뜻이 어긋난다.
- **[가정 직접 추가]** 는 호수 범위 파서(`addRoomRange`)를 타지 않고 이름 그대로 방 하나를 만든다.
  "김철수" 는 숫자가 아니라 범위로 만들 수 없다.
- **신청 취소·삭제도 가정을 뺀다.** `Store.removeRegistration` 이 그 신청으로 만든 방까지
  같이 지우도록 고쳤다 (호출하는 두 화면이 그대로 이득을 본다). 반환값이
  `({int people, int rooms})` 로 바뀌었다.
- **신청 조회에 '참석 일정' 칸을 뒀다.** 회비가 없는 집회는 금액표가 안 나와서 신청한 날짜를
  볼 데가 아예 없었다. 전체 참석은 '전체 참석 + 기간 한 줄', 부분 참석은 고른 날짜를 칩으로 보여준다.
- **홈스테이 참석자 화면은 통계 대신 그래프다** (`_HomestayChart`). 맨 위가 날짜(묵는 밤), 왼쪽이
  아이 이름, 가운데 막대가 "며칠부터 며칠까지 누구 집". 일정이 끊긴 아이는 막대도 끊어 그린다.
  날짜·존·셀 통계는 홈스테이에서 감춘다 — 아이들은 신청이 아니라 명단으로 들어와서 뜻이 없다.
  같은 이유로 홈스테이에서는 신청자(가정)를 당일 참석자로 세지 않는다.
- **아이 한 명을 기간별로 여러 가정에 나눠 배정한다.** `Attendee.splitOf`(같은 사람 묶는 `personId`)와
  `Store.splitStay`·`assignRange` 로 일정을 잘라 조각을 만들고, 조각마다 방·일정을 따로 갖는다.
  정원·보드·자동배정은 손대지 않았다 — 조각도 제 일정을 가진 보통 참석자라 기존 계산이 그대로 맞는다.
- **가정 배정 창**: 그 가정이 신청서에서 고른 "신청한 날"(`Room.hostFrom`·`hostTo`,
  `homeWindowOf`)과 정원을 보여 주고, 며칠을 넣을지 고른다. [전체 기간 배정]은 아이 일정을 그대로
  넣고(나누지 않는다), [이 기간만 배정]은 고른 기간만 넣고 남는 기간을 미배정 조각으로 남긴다.
- **가정이 중간 날짜를 비워 두고 신청하면** 기간만으로는 그 빈 밤이 감춰진다. 그래서 빈틈이 있을
  때만 받을 수 있는 밤 목록을 `Room.hostNights` 에 같이 담는다 (`Attendee.stayNights` 와 같은 규칙).
  판정은 `Room.hostsOn(밤)` 하나로 하고, 자동배정은 `fits()` 에서 이걸 봐서 안 받는 밤에 묵는 아이를
  그 집에 넣지 않는다. 손으로 배정할 때는 막지 않고 **안 받는 날을 짚어 주며 한 번 더 묻는다** —
  운영자가 가정에 전화해서 되는 경우가 있다. 경고는 `_confirmOutside` 하나가 맡고, 가정 한 곳을
  고르는 길도 여러 곳을 골라 한 번에 채우는 길도 모두 이 함수를 지난다.
- **`hostNights` 는 신청서에서만 온다.** 이 칸이 생기기 전에 만들어 둔 가정은 비어 있어서, 비워 둔
  날이 "받는 기간" 안에 삼켜진 채로 남아 있다. `syncHomestayRooms` 가 부를 때마다 다시 맞추므로
  [가정 관리] → [신청에서 가져오기]를 한 번 누르면 채워진다. 신청 기간을 아예 못 가져온 가정은
  배정 창이 집회 전체 기간을 보여주지 않고 그 사실과 누를 버튼을 적는다(`_noWindow`).
- **참석자 수정 창에 '묵는 기간'을 넣었다.** 예전엔 방배정 화면의 [체크인/아웃]에만 있었다.
  일정을 고치면 `editedByAdmin` 이 붙어 다음 [신청에서 가져오기]가 되돌리지 않는다.
- `supabase/test.sql` 이 예전부터 `auth.users` 를 못 읽어 중간에 멈추던 것을 고쳤다
  (흉내 구간에 `grant select on auth.users`). 이제 끝까지 가서 `ALL OK` 가 나온다.


---

## 14. 집회별 운영자 (2026-09-19)

집회 하나만 맡는 운영자를 둔다. 큰 집회마다 담당자가 다른데, 지금까지는 전체 운영자 아니면 아무것도 못 했다.

| 구분 | 할 수 있는 것 |
|---|---|
| **전체 운영자** (`admins`) | 모든 집회 · 새 집회 만들기·삭제 · 가입 승인 |
| **집회별 운영자** (`gathering_admins`) | 맡은 집회의 설정·신청·입금·방배정·이미지만 |

- 판정은 `manages(집회id)` = `is_admin() or gathering_admins 에 있음` 하나로 한다. RLS 정책(`gatherings` update,
  `registrations`, `room_plans`, 이미지 버킷)과 운영자 RPC(`save_room_plan`·`admin_add_registration`·`reset_pin`)가
  모두 이 함수를 부른다. 서버에서 막으니 화면을 우회해도 소용없다.
- 이미지는 경로가 `<집회id>/...` 라 첫 칸으로 판정한다.
- 등록은 **집회 설정 → [이 집회의 운영자]** 에서 이메일로. 그 사람은 먼저 운영자 웹에서 [가입 신청]을 해야 한다
  (전체 운영자 승인은 없어도 된다 — 집회 운영자로 등록되면 그 집회는 바로 쓴다). 계정이 없으면 `NO_ACCOUNT`.
- 로그인 문턱은 `can_manage()` (전체 운영자이거나 어느 집회든 맡았으면 통과). 집회 목록은 `my_gatherings()` 로 걸러
  맡은 집회만 보여주고, [새 집회]·[집회 삭제]는 전체 운영자에게만 보인다.
- 같은 집회의 운영자끼리는 동등하다 — 서로를 등록·해제할 수 있다. 계정 승인·거절은 전체 운영자만.

---

## 15. 스탭 신청 · 담당구역 (2026-09-20)

집회를 돕는 **스탭**을 따로 받고, 스탭이 맡을 **담당구역**(해야 할 일)을 만들어 사람을 배정한다.

```
신청 웹: [ ] 스탭으로 신청합니다      ──확정──▶ 참석자(스탭 표시)
                                                      │
운영자: [스탭] → [담당구역] 에서 구역 생성(주방·차량·등록대…)  ──배정──▶ 구역마다 명단·할 일
```

### 15.0 결정

| # | 질문 | 이대로 만듦 | 다른 선택지 |
|---|---|---|---|
| 1 | 새 '스탭신청' 칸이 이미 만든 집회에도 보이나 | **안 보인다.** 기본 '안 받음'. 나중에 생긴 기본 항목은 운영자가 켤 때만 나온다 — 신청 받는 중인 집회의 신청서가 말없이 바뀌면 안 된다 | 사역자 칸처럼 기본 '선택'(코드 0줄) |
| 2 | 체크 칸의 '필수'는 무슨 뜻인가 | **반드시 체크해야 신청된다.** 스탭만 받는 집회용. 안 하면 "스탭 신청에 체크해야 합니다" | 필수 설정을 빼고 표시 여부만 |
| 3 | 한 사람이 담당구역 여러 곳을 맡나 | **맡는다.** 주방 + 차량 겸임이 실제로 있다. 구역이 배정된 사람 목록을 들고 있다(`Duty.personIds`) | 방배정처럼 한 곳만(`Attendee.dutyId`) |
| 4 | 배정 후보는 누구인가 | **참석자 전원**, 창 안에 [스탭만] 필터. 스탭 체크를 안 받는 집회에서도 쓴다 | 스탭 체크한 사람만 |
| 5 | 담당구역을 어디에 저장하나 | **방배정 문서(`room_plans`) 안.** `Event.duties` 라 DB 변경이 없고 백업·되살리기에 그냥 따라온다 | 테이블 신설 |
| 6 | 기간을 나눈 참석자(`splitOf`) | **사람 단위로 배정한다** (`personId` 기준). 조각마다 따로 맡을 일이 없다 | 조각별 배정 |

### 15.1 데이터

**`gatherings.shown_fields`** (신규 칸) — 기본이 '안 받음'인 기본 항목 중 운영자가 **켠** 것.
`hidden_fields` 의 반대다. 나중에 생긴 칸은 여기로 들어와 예전 집회를 건드리지 않는다.

```sql
alter table public.gatherings add column if not exists shown_fields text[] not null default '{}';
```

```dart
// gathering.dart
/// 기본이 '안 받음'인 기본 항목. 목록에 있어야 신청서에 나온다.
static const optInFields = {'staff'};
List<String> shownFields;
bool asks(String f) => optInFields.contains(f)
    ? shownFields.contains(f)
    : !hiddenFields.contains(f);
// requires() 는 그대로 — asks(f) && requiredFields.contains(f)
```

**`Person.staff`** (신규 칸) — 신청서의 "스탭으로 신청합니다" 체크. `people` jsonb 안이라 서버는 안 고친다
(`minister` 와 똑같다). **`Attendee.staff`** 도 같이 두고 `syncRegistrations` 가 옮긴다 —
담당구역 창의 [스탭만] 필터가 이걸 본다.

**`Duty`** (신규 모델, `models.dart`) — 방배정 문서 안에 산다.

```dart
class Duty {
  String id;
  String name;            // 담당구역 이름. 예: 주방, 차량, 등록대
  String? tasks;          // 해야 할 일 (여러 줄)
  int? capacity;          // 필요 인원. null = 정하지 않음
  List<String> personIds; // 배정된 사람 (Attendee.personId)
}
class Event { List<Duty> duties; }   // toJson/fromJson 에 추가, 없으면 빈 목록
```

없는 사람 id 는 화면에서 빼고 보여준다(참석자를 지웠다 되살리는 일이 있다). 참석자를 정말 지울 때는
`Store.deleteAttendee` 가 구역에서도 뺀다.

### 15.2 집회 설정 — 신청서 기본 항목에 한 줄

'출생연도 · 성별 · 셀 · 존' 아래 **스탭신청**을 같은 [안 받음 | 선택 | 필수] 세그먼트로 넣는다.
세그먼트가 `hidden_fields`·`shown_fields`·`required_fields` 중 어디를 고칠지는 `setFieldMode()` 하나가 정한다
(지금 화면에 인라인으로 박혀 있는 코드를 그대로 옮긴 것).

### 15.3 신청 웹

`g.asks('staff')` 면 사역자 체크 바로 위에 체크박스 한 줄. `g.requires('staff')` 면 체크 안 하고 제출하면 막는다.
신청 조회에도 이름 옆에 '스탭'을 적는다. 회비 계산은 건드리지 않는다 — 스탭 할인이 필요하면 지금 있는 지정 할인을 쓴다.

### 15.4 담당구역 화면 (운영자, 새 탭)

왼쪽 메뉴에 세 번째 묶음 **[스탭]** 을 만들고 그 아래 **담당구역** 하나를 둔다.

```
준비   집회 설정 · 신청·입금 · 방 관리 · 참석자
배정   방배정 · 자동배정 · 현황
스탭   담당구역                       ← 추가
```

- 상단 카드: 구역 수 · 배정 인원 · 아직 아무 구역도 없는 스탭 수 + [구역 추가]
- 본문: 구역 카드 목록. 카드 하나에 이름, `배정/필요` 인원, 할 일, 배정된 사람 칩.
  - 카드 제목을 누르면 수정 창(이름·필요 인원·할 일·삭제)
  - [인원] 을 누르면 참석자 고르기 창 — 이름 검색 + [스탭만] 칩 + 여러 명 체크. 이미 다른 구역을 맡은 사람은
    구역 이름을 옆에 적어 준다(겸임은 막지 않는다).
  - 사람 칩의 × 로 바로 뺀다.
- 방배정처럼 고친 뒤 `store.commit()` 한 번. 저장·충돌 처리는 이미 있는 것을 그대로 탄다.

### 15.5 안 만드는 것

- 자동 담당 배정(자동배정은 방만). 구역은 수가 적고 사람을 보고 정한다.
- 스탭 전용 회비·할인 규칙, 담당구역별 일정·시간표, 스탭에게 배정 결과를 보여주는 신청 조회 화면.
- 신청 목록의 [스탭만] 필터 — 지금은 사람 줄에 '스탭'만 적는다. 필요하면 사역자 필터 옆에 칩 하나.

---

## 16. 스탭 페이지 · 담당구역 할 일 (2026-09-20)

담당구역을 맡은 스탭이 **자기 구역의 할 일을 직접 적는다.** 신청 링크처럼 스탭 링크를 따로 주고,
들어온 사람에게는 **자기 담당구역만** 보인다.

```
운영자: 담당구역 만들고 사람 배정 (§15)
        집회 설정에서 [스탭 페이지 링크] 복사 → 스탭들에게 전달
                         │
스탭:   링크 → 휴대폰 + PIN(신청할 때 정한 것) → 내 담당구역 카드
        [+ 행 추가] 구분 · 내용 · 수량 · 체크  → [저장]
                         │
운영자: [스탭] → [담당구역 할일] 에서 모든 구역의 할 일을 한 화면에서 본다(고칠 수도 있다)
```

### 16.0 결정

| # | 질문 | 이대로 만듦 | 다른 선택지 |
|---|---|---|---|
| 1 | 스탭은 어떻게 로그인하나 | **신청할 때 쓴 휴대폰 + PIN.** 조회와 같은 관문(`_verify`)을 그대로 탄다 — 5번 틀리면 30분 잠김 | 스탭 전용 비밀번호·초대 코드 |
| 2 | 누가 들어갈 수 있나 | **담당구역이 배정된 사람.** 스탭 체크(`staff`)는 안 본다 — 구역이 없으면 보여 줄 게 없고, 스탭 칸을 안 받는 집회도 쓴다. 붙여넣기로 등록돼 신청이 없는 사람은 못 들어온다(휴대폰+PIN이 없다) | 스탭 체크까지 요구 |
| 3 | 링크는 어떻게 | **신청 웹과 같은 빌드에 `?g=<집회id>&staff=1`.** 배포 주소·CI 를 늘리지 않는다 | 진입점·배포 경로 신설 |
| 4 | 할 일은 어디에 저장하나 | **`Duty.items`** — 방배정 문서 안. 서버는 그 구역의 `items` 한 칸만 바꾼다(`save_duty_items`) | 테이블 신설 |
| 5 | 수량은 숫자인가 | **문자열.** "3", "2박스", "넉넉히" 가 다 들어간다. 합계를 내지 않는다 | 정수 + 단위 칸 |
| 6 | 스탭 둘이 같은 구역을 동시에 고치면 | **나중에 저장한 쪽이 이긴다.** 구역 하나의 `items` 만 덮어쓰므로 다른 구역·방배정은 안전하다. 구역 하나를 여럿이 동시에 쓰는 일은 드물다 | 버전 검사(`CONFLICT`) |
| 7 | 운영자도 고칠 수 있나 | **고칠 수 있다.** 스탭 페이지와 운영자 화면이 같은 표 위젯(`widgets/duty_tasks.dart`)을 쓴다 | 운영자는 보기만 |

### 16.1 데이터

**`DutyTask`** (신규 모델, `models.dart`) — 표 한 줄. `Duty.items` 에 담긴다.

```dart
class DutyTask {
  String id;
  String kind;     // 구분 (예: 준비물 / 예산 / 확인)
  String content;  // 내용
  String qty;      // 수량 — 문자열
  bool done;       // 체크
}
class Duty { ...; List<DutyTask> items; }
```

`Duty.tasks`(운영자가 적는 구역 설명)와 `Duty.items`(스탭이 채우는 표)는 다른 것이다.
`models.dart` 와 `widgets/duty_tasks.dart` 가 신청 웹 빌드에도 들어가므로 `dart:io` 를 쓰지 않는다.

### 16.2 서버 (`schema.sql`)

신청자는 `room_plans` 에 못 닿으므로 RPC 두 개를 새로 연다 (신청 RPC 와 같은 자리).

```sql
-- 내 담당구역과 할 일. 휴대폰+PIN 이 틀리면 null, 맡은 구역이 없으면 빈 배열.
lookup_duties(p_gathering uuid, p_phone text, p_pin text) returns jsonb
--   → {"name": "<신청자 이름>", "duties": [{id, name, tasks, capacity, items, members: ["이름", …]}]}

-- 그 구역의 할 일 표만 바꾼다. 내가 배정된 구역이 아니면 FORBIDDEN.
save_duty_items(p_gathering uuid, p_phone text, p_pin text, p_duty text, p_items jsonb) returns jsonb
```

- 판정: 신청의 `people[].id` 가 곧 참석자의 `personId` 라 **신청 한 건만 보면 된다**
  (`duties[].personIds` 와 겹치는지). 취소된 신청은 들어갈 수 없다.
- `items` 는 200줄·20,000자까지 (`INVALID_ITEMS`). 저장하면 문서 `version` 이 올라가서
  운영자 앱이 다음 저장 때 `CONFLICT` 로 알아채고 다시 읽는다.
- 같이 일하는 사람 이름(`members`)은 주고 연락처·메모는 주지 않는다.

### 16.3 스탭 페이지 (신청 웹, `main_public.dart`)

`?g=<집회id>&staff=1` 로 들어오면 집회 페이지 대신 스탭 페이지가 뜬다.
휴대폰 + PIN → 내 구역 카드마다 [구분 | 내용 | 수량 | ✓] 표와 [+ 행 추가] · [저장].
맡은 구역이 없으면 "배정된 담당구역이 없습니다. 담당자에게 문의하세요."

### 16.4 운영자 화면 — [스탭] → 담당구역 할일

- 위 카드: 구역 수 · 할 일 수 · 완료 수 + [스탭 페이지 링크 복사]
- 구역마다 섹션: 이름 · 배정 인원 · `완료/전체` + 같은 표 위젯(고칠 수 있다)
- 집회 설정의 신청 링크 아래에도 스탭 페이지 링크를 한 줄 적는다.

### 16.5 안 만드는 것

- 스탭별 알림·마감일·담당자 지정(표 한 줄을 누가 맡는지), 사진 첨부, 구역 간 이동.
- 할 일 변경 이력. 누가 언제 고쳤는지는 남기지 않는다.
- 스탭 페이지에서의 구역 만들기·인원 배정 — 그건 운영자 화면에서만 한다.

---

## 17. 은행 내역으로 자동 입금 확인 (2026-10-11)

운영자가 은행에서 내려받은 **입출금 내역 엑셀**을 [신청·입금] 화면에 올리면, 입금대기 신청과 맞춰 보고
**확실한 건만 골라 입금 확인**한다. 이렇게 확인한 건은 **자동**, 지금처럼 [입금 확인]·[일괄 확정]으로 한 건은
**수동**으로 구분해 보인다.

```
[신청·입금] 위 줄  [은행 내역 올리기]  ← xlsx / csv
        │  파일은 앱 안에서만 읽는다(서버에 안 올린다)
        ▼
  입금 거래만 추림 → 입금대기 신청과 대조
        ▼
  미리보기 창 ─ 확실 (체크된 채)   홍길동  415,000  10-03 14:22  홍길동
              ─ 확인 필요 (체크 안 됨) 김철수  200,000 ≠ 210,000  금액이 다름
              ─ 못 찾음 (거래 n건)      접어 둠
        ▼ [n건 입금 확인]
  status=confirmed · paid · paid_at · depositor · paid_ref  →  목록에 [입금확인 · 자동]
```

### 17.0 결정

| # | 질문 | 이대로 만듦 | 다른 선택지 |
|---|---|---|---|
| 1 | 올리자마자 확정하나 | **미리보기를 거친다.** 확실한 건은 미리 체크돼 있어 [적용] 한 번이면 끝. 자동배정과 같은 흐름 | 바로 확정 |
| 2 | 무엇이 '확실'인가 | **입금자명이 같고(공백·괄호·기호 빼고 비교) 금액이 `quote()` 합계와 같고, 그 거래와 그 신청이 서로 하나씩만 맞을 때.** 하나라도 어긋나면 '확인 필요' | 이름만 / 금액만 |
| 3 | 오래된 거래가 잘못 맞지 않나 | **신청일 이전 거래는 대조하지 않는다.** | 기간 직접 지정 |
| 4 | 같은 파일을 두 번 올리면 | **이미 쓴 거래는 건너뛴다.** 확정할 때 거래 요약(`paid_ref`)을 남기고, 다음 대조 때 이미 확인된 신청의 `paid_ref` 와 같은 거래는 뺀다 | 업로드 이력 테이블 |
| 5 | 자동·수동은 어떻게 구분하나 | **`paid_ref` 한 칸.** 있으면 자동(은행 내역), 없으면 수동. 이미 확인된 신청은 그대로 수동으로 보인다 | `paid_via` 칸 따로 |
| 6 | '확인 필요'를 운영자가 체크해서 확정하면 | **자동.** 은행 거래가 근거로 붙어 있기 때문이다. 수동은 "근거 거래 없이 사람이 확인한 것" | 세 가지(자동/대조/수동) |
| 7 | 은행 파일은 어디에 두나 | **어디에도 안 둔다.** 남의 거래·실명이 들어 있어서 메모리에서 읽고 버린다. 남는 건 맞춘 거래 한 줄 요약뿐 | Storage 에 원본 보관 |
| 8 | 파일 형식 | **농협 기준.** 농협 인터넷뱅킹이 주는 옛 `.xls`(BIFF8)를 직접 읽는다(`_readXls`). xlsx · csv(UTF-8) · 속이 HTML 표인 xls 도 받는다 | `excel` 패키지 추가 |
| 9 | 금액이 다르면 | **'확인 필요'로 차액("10,000원 더/덜 입금")을 보여 준다.** 확정하면 입금액 그대로 들어가고 목록 입금액 아래에 차액이 남는다 | 막기 |
| 10 | 덜 낸 사람이 나중에 부족분을 보내면 | **'추가 입금'으로 맞춘다.** 입금 확인된 신청 중 덜 낸 신청에, 같은 이름으로 부족분과 같은 금액이 들어오면. 확정하면 입금액에 더하고 `paid_ref` 에 줄을 바꿔 거래를 덧붙인다 | 수동 수정 |
| 11 | 가족이 나눠 보내거나 두 신청을 한 번에 보내면 | **자동으로 안 맞춘다.** '맞는 신청 없음'에 남고 지금처럼 수동으로 확인 | 합계 조합 탐색 |

### 17.1 데이터

```sql
-- 자동 입금 확인의 근거 거래. null = 수동 확인.
alter table public.registrations add column if not exists paid_ref text;
-- 예: "2026-10-03 14:22:05|415000|홍길동"  (거래일시|금액|입금자). 추가 입금은 줄을 바꿔 덧붙인다
```

- RPC 는 새로 안 만든다. 운영자는 지금처럼 `patchRegistration` 으로 칸을 고친다(RLS `manages()`).
- `Registration.paidRef` 하나 추가, `bool get autoPaid => paidRef != null`.
- [입금대기로 되돌리기]·[입금 확인]·[일괄 확정]은 `paid_ref: null` 도 같이 보낸다
  (수동으로 다시 확인하면 수동이 된다).

### 17.2 파일 읽기 (`lib/bank_import.dart`, 신규)

```dart
typedef BankTx = ({DateTime at, int amount, String name, String raw});
List<BankTx> parseBankFile(Uint8List bytes, String fileName);   // 입금(>0)만
List<BankMatch> matchDeposits(List<BankTx> txs, List<Registration> regs, Map<String, Quote> quotes);
```

- **xls 읽기**: OLE 복합 문서에서 `Workbook` 스트림을 꺼내 BIFF8 레코드(SST·LABELSST·NUMBER·RK·MULRK)를 읽는다. 서식·수식 계산은 안 본다.
- **xlsx 읽기**: `archive`·`xml` 은 이미 `image` 를 통해 들어와 있다 → `pubspec.yaml` 에 직접 의존성으로만
  올린다(새 다운로드 없음). `xl/sharedStrings.xml` + 첫 시트 → 행 목록. 웹 빌드에서도 돈다.
- **농협 칸**: `거래일시` · `입금금액(원)` · `거래기록사항`(보낸 사람). 출금·합계 줄은 건너뛴다.
- **머리줄 찾기**: 은행마다 위에 계좌정보 줄이 몇 줄 있다. 위에서 30줄 안에서 아래 이름이 다 있는 첫 줄을 머리줄로 본다.

  | 칸 | 이 이름 중 하나 (은행마다 다름) |
  |---|---|
  | 일시 | 거래일시 · 거래일자 · 거래일 |
  | 입금액 | 입금액 · 입금(원) · 맡기신금액 · 입금금액 |
  | 이름 | 입금자명 · 보낸분 · 적요 · 기재내용 · 내용 · 받는분/보낸분 |

  못 찾으면 "입금액·거래일시 칸을 찾지 못했습니다" — 은행이 늘면 표에 이름만 더한다.
- 이름 정규화: 공백·`()[]-_.` 제거. 끝에 붙은 숫자(`홍길동0915`)는 뗀 것도 같이 비교.
- 대조 결과 `BankMatch`: 신청 · 거래 · 등급(`sure` / `check` + 사유: 금액 다름 · 이름만 비슷 · 동명이인 · 같은 금액 여러 건).

### 17.3 화면 (`screens/registrations.dart`)

- 위 줄 [일괄 확정] 옆에 **[은행 내역 올리기]** (`FilePicker`, xlsx/csv/xls).
- **미리보기 창**: 세 묶음(확실 · 확인 필요 · 못 찾은 입금). 행마다 체크 · 신청자 · 계산 금액 · 거래 일시 · 입금액 · 입금자.
  '확인 필요'는 사유를 경고색으로. [n건 입금 확인] → 체크한 행마다
  `{status: confirmed, paid: 거래 금액, paid_at: 거래일, depositor: 거래 입금자, paid_ref}`.
  금액이 다른 행을 확정하면 지금처럼 목록에 차액이 뜬다.
- **미리보기 칸**: 신청자(사유) · 받을 금액 · 입금액 · 차액(일치/더/덜) · 입금 일시·입금자. 같은 입금을 쓰는 다른 줄은 막는다.
- **목록 입금액 칸**: 계산 금액과 다르면 아래에 `N원 더 입금`(경고색) / `N원 덜 입금`(빨강).
- **목록 상태 칸**: `입금확인` 옆에 작은 태그 **자동** / **수동**. 상단 통계 카드 `입금 확인` 아래 한 줄 `자동 n · 수동 m`.
- **상세**: 입금 섹션에 `확인 방법  자동 (은행 내역)` / `수동`, 자동이면 근거 거래 한 줄.
- 무료 집회는 버튼을 숨긴다.

### 17.4 확인 (테스트)

`test/bank_import_test.dart` 하나: 머리줄 위에 잡줄이 있는 표 → 입금만 추림 /
이름·금액 같음 → sure / 금액 다름 → check / 동명이인 같은 금액 → check / 신청일 전 거래 → 제외 /
이미 쓴 `paid_ref` → 제외. 실제 은행 파일은 실명이 있어서 커밋하지 않고, 테스트는 가짜 행으로 만든다.

### 17.5 안 만드는 것

- 은행 API·오픈뱅킹 연동(자동으로 주기적 조회) — 사업자·인증이 필요하다.
- 나눠 보낸 입금 합산, 한 입금으로 여러 신청 확정.
- 업로드 이력·원본 보관. 확인을 되돌리면 그 거래는 다음 업로드에서 다시 대조된다.
- 환불(출금) 대조.

## 18. 당일 무료 날 (2026-10-11)

여러 날 집회 중 **특정 날 하루만 당일로 오면 무료**로 한다. 예: 금~화 수양회에서 일요일은 주일예배라
일요일 하루만 오는 사람은 회비를 받지 않는다. **그 날을 끼고 1박이라도 묵으면 지금 계산 그대로**다.

```
금  토  일  월  화        (일 = 당일 무료 날)
        ●                 → 일 당일만         0원          ← 바뀌는 건 이것 하나
    ●───●                 → 토~일 1박          1박 금액     (지금과 같음)
        ●───●             → 일~월 1박          1박 금액     (지금과 같음)
        ●       ●         → 일 당일 + 화 당일   화 당일 금액만
●───●───●───●───●         → 전체               전체 금액     (지금과 같음)
```

### 18.0 결정

| # | 질문 | 이대로 만듦 | 다른 선택지 |
|---|---|---|---|
| 1 | 무엇이 무료인가 | **`dayVisits` 로 세는 날(앞뒤 날을 안 고른 날) 중 무료 날로 지정된 날만 당일 금액을 0으로.** 박 금액·전체 금액·상한(전체 금액 이하)은 손대지 않는다 | 그 날이 끼면 하루치를 빼 줌 |
| 2 | 어디에 저장하나 | **`FeeRule.freeDays`(회비 JSON `gatherings.fee` 안).** 회비 규칙이라 `quote()` 가 이미 받는 `fee` 로 끝나고, **서버·스키마 변경이 없다** | `gatherings.free_days` 칸 추가 |
| 3 | 어디서 고르나 | **집회 설정 → 회비 카드에 "당일 무료인 날" 날짜 칩 한 줄**(기간의 날짜마다 켜고 끔). 일정 없는 날(`offDays`)은 고를 수 없어 칩을 끈다 | 일정표 카드의 날짜 줄에 스위치 |
| 4 | 가족당 금액(`perRegistration`)은 | **신청의 모든 사람이 0원이면 붙이지 않는다.** 한 명이라도 돈을 내면 지금처럼 붙는다 | 늘 붙임 |
| 5 | 0원 신청의 입금 상태는 | **계좌 안내를 숨기고 금액을 "무료"로 보인다.** 상태는 지금처럼 '입금대기'로 들어오고, 목록에서 합계 0원 건은 무료 집회처럼 '대기/확정' 문구로 보인다. 확정은 [일괄 확정]으로 | 서버가 0원이면 자동 확정 (서버가 회비를 계산해야 해서 안 함) |
| 6 | 하루짜리 집회는 | **칩을 안 보인다.** 그 하루가 곧 '전체 참석'이라 뜻이 없다. 무료로 하려면 회비를 0으로 둔다 | — |
| 7 | 신청 받은 뒤 무료 날을 바꾸면 | **관리자 앱 금액은 새 규칙으로 다시 계산된다.** `quoted`(신청 때 본 금액)는 그대로라 차이가 보인다 — 회비를 고친 것과 같다 | 기존 신청 고정 |

### 18.1 데이터·계산 (`gathering.dart`)

```dart
// FeeRule
List<DateTime> freeDays;               // toJson 'freeDays': ['2026-10-11', …], 없으면 []
bool isFreeDay(DateTime d);

// 당일로만 오는 날들 (dayVisits 를 이걸로 바꾼다: dayVisits(days) = dayVisitDays(days).length)
List<DateTime> dayVisitDays(List<DateTime> days);

// quote() 부분 참석 식
nightly * nightsOf(days).length
  + day * dayVisitDays(days).where((d) => !fee.isFreeDay(d)).length
// perRegistration: lines 가 비었거나 모두 0원이면 0
```

- `isFree`(집회 전체 무료)는 그대로 — 무료 날이 있어도 다른 날은 돈을 받으니까.
- `QuoteLine.stay`: 무료 날 당일이면 `당일(무료)`.

### 18.2 화면

- **집회 설정 회비 카드**: `당일 무료인 날  [10-09(금)] [10-10(토)] [10-11(일)✓] …` 칩 한 줄 + 설명
  "이 날 하루만 당일로 오면 무료입니다. 이 날을 포함해 1박 이상 묵으면 회비표대로 받습니다."
- **신청 웹 회비표**(`_FeeTable`) 아래 안내 줄: `10-11(일) 당일 참석은 무료입니다 (1박 이상은 위 금액).`
- **신청 웹 날짜 고르기**: 무료 날 옆에 작은 `당일 무료` 표시.
- **신청 완료·조회**: 합계 0원이면 계좌 안내 대신 "회비 없음". `QuoteTable` 은 그대로(줄 금액 0원).
- **[신청·입금] 목록**: 합계 0원 건은 상태 문구 '대기/확정', 입금액 칸 `무료`. 은행 내역 대조(§17)는 0원 건을 건너뛴다.

### 18.3 확인 (테스트)

`test/fee_test.dart` 에 묶음 하나: 금~화, 일=무료 날, 당일 금액 1만·1박 3만으로
일 당일 → 0 / 토~일 → 3만 / 일~월 → 3만 / 일+화 당일 → 1만 / 전체 → 전체 금액 /
일 당일만인 가족 신청 → 가족당 금액 0 / 무료 날 없는 집회 → 지금과 같은 값 / JSON 왕복.

### 18.4 안 만드는 것

- 나이 구분별로 다른 무료 날, 무료 대신 할인 금액 — 필요해지면 `freeDays` 를 `{date, pct}` 로 넓힌다.
- 무료 날 인원 제한·별도 신청서.

---

## 19. 입금 전 신청자도 참석자로 (2026-10-16)

지금은 **입금확인(확정)된 신청만** 참석자가 된다(`Store._wanted` 가 `RegStatus.confirmed` 만 고른다).
그래서 입금이 늦는 동안은
- 누가 몇 명 오는지 참석자 화면에서 한 번에 볼 수 없고 [신청·입금]에서 대표자를 하나씩 눌러 봐야 하고,
- 방배정을 미리 해 둘 수 없다.

바꾸는 것: **취소만 아니면 신청한 사람 전부 참석자로 올리고, 입금 상태를 사람마다 표시한다.**
방배정·자동배정·정원 계산은 그대로 두고 **"이 사람은 아직 입금 전" 표시 하나를 덧붙인다.**

```
신청 들어옴 ──▶ 참석자 [입금대기] ──(입금 확인)──▶ 참석자 (표시 없음)
                    │  방배정 미리 가능
                    └─(신청 취소)──▶ 방 없음: 바로 빠짐
                                    방 있음: 그래도 바로 빠짐 (방 배정이 풀린다, 2026-10-16 사용자 결정)
```

### 19.0 결정

| # | 질문 | 이대로 만듦 | 다른 선택지 |
|---|---|---|---|
| 1 | 누구를 참석자로 올리나 | **취소가 아닌 신청 전부(입금대기 + 입금확인).** 1박 이상만 올리는 규칙은 그대로 | 집회 설정에 켜고 끄는 스위치 |
| 2 | 입금 상태는 어디에 두나 | **`Attendee.pay` 한 칸에 신청 상태를 복사해 둔다.** 방 보드·방배정 화면은 신청 목록을 안 불러오므로, 방배정 문서 안에 있어야 어디서나 그릴 수 있다. 서버·스키마 변경 없음 | 화면마다 신청 목록을 불러와 그때그때 맞춤 |
| 3 | 언제 맞추나 | **집회를 열 때 · [신청·입금]/[참석자] 탭이 신청을 읽을 때 · 신청 상태를 바꿀 때 자동으로 맞춘다**(`store.syncFromRegistrations`). 방 없는 취소자는 빼고, 방 있는 취소자는 표시만 — 빼는 건 경고를 보여 주는 [신청에서 가져오기]에서만. 참석자 탭을 열 때는 알림을 띄우지 않는다([붙여넣기 등록] 버튼을 가린다) | 버튼으로만 |
| 4 | 화면에 어떻게 구분하나 | **예외만 표시한다.** 입금대기 = 노란 `입금대기`, 입금확인 = 표시 없음(취소된 신청은 참석자에서 빠지므로 표시가 없다). 결국 대부분이 확정이 되므로 확정에 표시를 달면 화면이 시끄럽다. 무료 집회는 기존 `labelFor(free:)` 대로 `대기` | 확정에 초록 체크 |
| 5 | 정원에 세나 | **센다.** 자리를 맡아 둔 사람이라서. 대신 방 타일에 "대기 n" 을 덧붙여 확정 기준 인원도 알 수 있게 | 확정만 셈 |
| 6 | 자동배정은 | **기본은 전원 대상, 미리보기 창에 [입금확인만 배정] 체크 하나.** | 늘 확정만 |
| 7 | 신청을 취소하면 | **방이 배정돼 있어도 바로 뺀다** — 기간을 나눈 조각까지, 담당구역에서도. 홈스테이는 가정(방)을 지우고 손님은 미배정으로. 취소를 되돌리면 다시 들어온다. (처음엔 방 있는 사람은 `취소됨` 표시로 남기려 했으나 2026-10-16 사용자가 "취소는 참석자에서 빼라"로 정함.) 동반자 삭제·당일로 바뀜처럼 취소가 아닌데 빠지는 사람은 방이 있으면 [신청에서 가져오기]의 경고를 거친다 | 방 있으면 `취소됨` 으로 남김 |
| 8 | 홈스테이는 | **같은 규칙으로 가정(방)도 신청 즉시 만든다.** `Room.pay` 로 같은 표시 (2026-10-16 사용자 확정) | 홈스테이는 지금대로 |
| 9 | 기간을 나눈 사람(§ splitOf) | **상태는 `personId`(= 신청의 사람 id)로 맞춘다.** 나뉜 조각은 `registrationId` 를 떼므로 신청 id 로 맞추면 조각의 표시가 멈춘다 | — |

### 19.1 데이터 (`models.dart`, 방배정 JSON 안)

```dart
// Attendee
/// 신청 상태. null = 입금확인이거나 신청에서 안 온 사람(붙여넣기·직접 추가).
/// 옛 문서에는 이 칸이 없다 — 그때는 확정만 가져왔으므로 null(=확정)이 맞다. 옮길 것 없음.
String? pay;            // 'pending' (취소된 신청의 사람은 참석자에서 빠지므로 값이 없다)
bool get unpaid => pay == 'pending';
```

- `toJson` 은 null 이면 키를 안 쓴다 → 확정만 있는 집회는 문서가 지금과 똑같다.
- `models.dart` 는 웹 빌드에 같이 들어가는 파일이라 `gathering.dart` 의 `RegStatus` 를 끌어오지 않고 문자열로 둔다.

### 19.2 동기화 (`store.dart`)

| 함수 | 바뀌는 점 |
|---|---|
| `_wanted` | `status != cancelled` 인 신청의 사람(1박 이상). `attendeeOf` 가 `pay` 를 채운다 |
| `syncRegistrations` | `_sameSource` 비교에 `pay` 포함 → 상태만 바뀌어도 '수정'. **`editedByAdmin` 이어도 `pay` 는 늘 맞춘다**(운영자가 고친 건 이름·일정이지 입금 상태가 아니다) |
| (새) `_syncPay(regs)` | 사람 id(`personId`)로 `pay` 만 맞춘다(나눈 조각도). 취소된 신청의 사람은 `syncRegistrations` 가 방과 상관없이 지운다 |
| `everyone` | 당일만 오는 사람도 입금대기 포함 |
| `syncWouldRemove` | 그대로(방 있는 사람이 빠지면 경고). 문구의 "입금대기로 되돌려진"은 이제 안 빠지므로 지운다 |

자동 맞춤(결정 3)은 `refreshPay` + `syncRegistrations(remove: false)` 를 한 번 부르는 것. 몇 번 불러도 결과가 같아서
탭을 열 때마다 불러도 된다. 새로 들어온 사람이 있으면 스낵바 "새 신청 3명을 참석자에 올렸습니다".
`gatheringId == null`·`loadError` 면 `commit()` 이 저장하지 않으므로 따로 막을 것 없음.

### 19.3 화면

- **참석자**
  - 이름 옆에 `PayBadge`(`widgets/room_board.dart`)를 입금대기일 때만.
  - 검색줄 옆에 세그먼트 `[전체 | 입금확인 102 | 입금대기 18]` — 기존 'total/full/날짜' 보기와 같이 걸린다. 입금 전 신청자가 없으면 숨긴다.
  - [신청에서 가져오기] 툴팁: "입금이 확인된 신청자를" → "취소되지 않은 신청자를".
  - CSV 내려받기에 `입금` 칸 추가(입금확인/입금대기/직접 추가).
- **방배정 · 방 관리 · 현황 (`RoomBoard`)**
  - 방 타일 인원 줄 옆에 작게 `대기 2`(warnInk). 정원 판정(`statusOf`·`peakOccupancy`)은 손대지 않는다.
  - 방을 눌렀을 때의 사람 목록·미배정 목록에 같은 배지.
  - 방배정 왼쪽 필터에 `입금대기만 (n명)` 체크 (입금 전 신청자가 있을 때만).
- **현황**: `입금대기 18명 (배정 12)` 카드 — 입금 독촉할 사람이 바로 보이게. 미배정 목록에도 배지.
- **자동배정 미리보기**: [입금확인만 배정] 체크(기본 끔).
- 색은 `AppColors.warn/warnInk`(대기)만 쓴다(room-ui 스킬).

### 19.4 확인 (테스트)

`test/` 에 묶음 하나(`FakeRemote` 로):
입금대기 신청 → 참석자로 올라오고 `unpaid` / 입금 확인 → 같은 사람(id 그대로, `roomId` 유지) `pay == null` /
취소 → 방이 있어도 조각까지 빠지고 담당구역에서도 빠짐 / 취소를 되돌리면 다시 들어옴 /
`editedByAdmin` 인 사람도 `pay` 는 바뀜 / 나뉜 조각도 `personId` 로 상태가 따라옴 /
옛 문서(JSON 에 `pay` 없음) 읽으면 모두 확정 / 두 번 불러도 같은 결과 / 자동배정 [입금확인만] 이 입금대기를 건너뜀.

### 19.5 구현 순서

1. `Attendee.pay` + JSON + `_wanted`·`attendeeOf`·`refreshPay` + 테스트
2. 참석자 화면 배지·세그먼트·탭 열 때 자동 맞춤·CSV
3. `RoomBoard` 타일 `대기 n`·미배정 필터·현황 한 줄
4. 자동배정 체크
5. 홈스테이(결정 8) — `Room.pay`, `syncHomestayRooms` 같은 방식

### 19.6 안 만드는 것

- 입금 기한이 지난 입금대기를 자동 취소 — `ponytail:` 로 남기고, 필요하면 [신청·입금]에 "기한 지난 대기 n건 [일괄 취소]".
- 입금대기 사람에게 문자 독촉 — 현황의 명단을 CSV 로 내려 쓰는 것으로 대신한다.
- 부분 입금(덜 낸 사람)을 참석자 화면에 따로 표시 — §17 의 차액 표시가 [신청·입금]에 이미 있다.

---

## 20. 숙박비 별도 (2026-10-19)

지금은 **참석하는 날만** 고르고, 이어서 고른 날 사이를 숙박으로 본다(`nightsOf`). 그래서
"사흘 모두 오지만 집에서 다닌다"(출퇴근) 같은 사람을 신청서로 받을 수 없고, 회비도 참석과 숙박이 한 금액으로 섞인다.

바꾸는 것: 집회 설정에 **[숙박비 별도]** 스위치를 둔다. 켜면
- 신청서의 날짜 줄마다 **[참석] [숙박]** 체크 두 개가 나란히 붙고,
- 회비가 **참가비 + 숙박비**로 나뉘며 1박당 숙박비를 따로 정한다,
- 신청 화면 금액 표가 **참가비 합계 · 숙박비 합계 · 합계**를 보여 준다.

끄면(기본) 지금과 똑같다.

```
숙박 별도 켠 집회 (금~일, 2박3일) — 사람 카드 안
날짜          참석   숙박
10-09(금)      ☑      ☐
10-10(토)      ☑      ☑        ← 숙박 = 그 날 밤에 잔다 (토→일)
10-11(일)      ☑      –        ← 마지막 날은 밤이 없어 숙박 칸 없음
→ 참가비: 전체 참석 정액 / 숙박비: 1박 × 1
```

### 20.0 결정 (기본값으로 진행, 다르면 알려주세요)

| # | 질문 | 이대로 만듦 | 다른 선택지 |
|---|---|---|---|
| 0 | 기본값·대상 | **모든 집회(기존 집회 포함)에서 켤 수 있고, 기본은 꺼짐.** 끈 동안은 예전 방식 그대로다 (2026-10-19 사용자 결정 — 처음엔 새 집회만 켜게 했다가 기존 집회도 쓰게 바꿈, §22) | 새 집회만 |
| 1 | 스위치를 어디에 두나 | **`FeeRule.lodgingSeparate`(회비 JSON 안).** 회비 규칙이라 `quote()` 가 이미 받는 `fee` 로 끝나고 §18 무료 날처럼 **서버·스키마 변경이 없다** | `gatherings.lodging_separate` 칸 |
| 2 | 1박당 숙박비는 | **연령 구분별, 참가비와 같은 모양** — 회비표에 `숙박 1박` 열을 하나 더해 구분(성인·중고등·초등·유치·영유아)마다 금액을 넣는다(`FeeRule.lodging`, 시작 나이는 참가비와 같은 값을 쓴다). 한 금액만 쓰려면 모든 칸에 같은 값을 넣으면 된다 (2026-10-19 사용자 확정) | 집회 하나에 금액 하나 |
| 3 | 켜면 참가비는 어떻게 세나 | **회비표 열이 `전체 참석 · 하루 참가 · 숙박 1박` 으로 바뀐다.** 전체 참석 = 모든 날 참가(정액, 비우면 하루 × 일수). 부분 참가 = 하루 × 참가일수, 전체 참석 금액을 넘지 않는다. `하루 참가` 는 지금의 `dayOnly`(당일) 값을 그대로 쓰고 `1박당`(`perNight`) 열은 숨긴다(값은 지우지 않음 — 끄면 되살아난다) | 1박당·당일 열을 그대로 두고 숙박비만 더함 |
| 4 | 숙박비는 | **숙박 1박[구분] × 고른 밤 수.** 상한 없음, 전체참석 할인 안 받음 | 전체 숙박 정액 |
| 5 | 할인은 어디에 | **전체참석 할인 = 참가비에만. 사전등록 할인·지정 할인 = 합계(참가비+숙박비) 전체에** (지금 식 그대로 `subtotal` 에 건다) | 사전등록 할인도 참가비에만 |
| 6 | 무료 날(§18)은 | **참가일 중 무료 날은 하루 참가비를 세지 않는다**(전체 참석은 정액 그대로). 무료 날에만 오고 묵지 않으면 낼 돈이 없어 §18 처럼 계좌 안내를 숨긴다. 숙박을 고르면 숙박비는 따로 받는다 (구현하며 정함 — 숙박비가 따로라 '묵으면 보통 금액' 규칙이 필요 없다) | 참가일이 무료 날 하루뿐일 때만 0원 |
| 7 | 참가와 숙박이 안 맞으면 (숙박만 고르고 참가 0일 등) | **참가 하루 이상만 필수.** 밤과 날짜가 따로 놀아도 막지 않는다 — 늦게 와서 자고 다음 날 일찍 가는 사람도 있다. 숙박한 밤 다음 날을 안 고르면 안내 한 줄만 | 숙박한 밤의 앞뒤 날 참가 강제 |
| 8 | 방배정 참석자는 | **숙박을 1박 이상 고른 사람만**(지금 규칙 "1박 이상만" 그대로). 체크인~체크아웃·빠진 밤(`stayNights`)도 고른 밤으로 계산 | — |
| 9 | 신청을 받은 뒤 스위치를 바꾸면 | **바꿀 수 있다.** 켠 뒤 들어온 신청엔 숙박 체크가 있고, 켜기 전 신청(`stays` 없음)은 이어진 날로 밤을 센다. 끄면 숙박 체크는 무시하고 날짜로 센다. 스위치 설명에 "켜거나 끄면 이미 들어온 신청의 금액도 새 규칙으로 다시 계산됩니다"를 적어 둔다(되돌릴 수 있는 동작이라 확인창은 띄우지 않는다 — room-ui 스킬 §6). | 신청이 있으면 잠금 |

### 20.1 데이터·계산 (`gathering.dart`)

```dart
// FeeRule (toJson 'lodgingSeparate' 는 켰을 때만 true 로, 'lodging' 은 값이 있을 때만)
/// 숙박비 별도. 기본 false. 키가 없는 기존 집회도 false 로 읽는다.
bool lodgingSeparate = false;
Map<AgeGroup, int> lodging;            // 숙박 1박 [구분]

// Person (registrations.people jsonb 안 — 서버 변경 없음)
/// 숙박하는 밤(그 밤이 시작되는 날짜). null = 고르지 않음 → 이어서 고른 날로 센다(예전 방식).
List<DateTime>? stays;
/// 이 사람이 묵는 밤. 숙박 별도 집회이고 stays 가 있으면 stays, 아니면 nightsOf(daysIn).
List<DateTime> nightsIn(DateTime start, DateTime end, {required bool separate});

// QuoteLine
final int lodging;                     // 숙박비. amount 는 지금처럼 이 사람 합계(참가비+숙박비)
int get participation => amount - lodging;
// stay: '전체 · 숙박 2박' / '2일 · 숙박 1박' / '전체 · 숙박 안 함'

// Quote
int get participationTotal;            // 참가비 합계
int get lodgingTotal;                  // 숙박비 합계
```

- `quote()` 는 `fee.lodgingSeparate` 일 때만 새 식을 탄다. 끈 집회는 같은 입력에 같은 값 — 기존 테스트가 그대로 지켜 준다.
- `isFree` 에 `lodging` 값도 넣는다.
- `stays` 는 집회 기간 안 밤(시작일 ~ 종료일 전날)으로 잘라서 본다.
- `Store.attendeeOf`·`_wanted`·`everyone` 이 `nightsOf(days)` 대신 `p.nightsIn(...)` 을 부른다 — 바꾸는 곳은 이 한 군데.

### 20.2 화면

- **집회 설정 → 회비 카드**
  - 맨 위에 `숙박비 별도` 스위치 + 설명 "참가비와 숙박비를 따로 받습니다. 신청서에서 숙박할 밤을 따로 고릅니다."
  - 켜면 회비표 열이 `구분 · 시작 나이 · 전체 참석 · 하루 참가 · 숙박 1박` 으로 바뀐다(결정 3).
  - 하루짜리 집회(밤이 없음)·홈스테이(신청자가 재워 주는 가정이라 숙박비가 뜻이 없음)는 스위치를 숨긴다.
- **신청 웹 회비표(`_FeeTable`)**: 같은 열 구성. 아래 안내 "숙박비는 묵는 밤마다 따로 받습니다."
- **신청서 일정(`_schedule`)** — 사람마다 **날짜 한 줄에 체크 두 개** (2026-10-19 사용자 결정. 참가 줄·숙박 줄을 따로 두지 않는다)
  - 줄: `10-09(금)  [참석] [숙박]` + 그날 일정 한 줄(지금처럼 작게). 숙박 = 그 날 밤에 잔다(→ 다음 날).
  - 마지막 날은 밤이 없으므로 숙박 칸을 비운다(`–`).
  - 맨 위 머리 줄 `전체  [참석] [숙박]` — 누르면 그 열을 모두 켜고 끈다(지금의 전체 참석 스위치 대신).
  - 일정 없는 날(`offDays`)은 참석 칸만 끈다. 그 날 밤 숙박은 고를 수 있다(전날 와서 자는 사람).
  - 기본: 참석·숙박 모두 안 고름. 참석 하루 이상 고르지 않으면 "참석하는 날을 하루 이상 고르세요".
  - 숙박만 켜고 그 날 참석을 안 켜면 막지 않는다(결정 7).
  - 휴대폰 폭에서도 한 줄에 들어가게 날짜는 `mdw`, 체크 칸은 고정 폭 두 열.
  - 사람 줄 아래 금액: `성인 · 전체 · 숙박 1박 · 참가 150,000 + 숙박 30,000`.
- **금액 표(`widgets/quote_table.dart` `QuoteTable`)** — 신청 완료·조회·관리자 화면이 같이 쓴다
  - 사람 줄에 참가비·숙박비 두 칸, 소계 대신 `참가비 합계` / `숙박비 합계` 두 줄, 그 아래 할인·가족당·**합계** 는 지금 그대로.
  - 숙박 별도가 아닌 집회는 지금 표 그대로.
- **[신청·입금] 상세·참석자 화면의 일정 표시**: `stay` 문구만 바뀐다(데이터는 `quote()` 가 줌).

### 20.3 확인 (테스트)

`test/fee_test.dart` 에 묶음 하나: 금~일, 전체 15만·하루 6만·숙박 1박 3만(성인), 영유아 숙박 0원으로
전체 참가+숙박 2박 → 15만+6만 / 전체 참가+숙박 안 함 → 15만+0 / 토 하루+토밤 → 6만+3만 /
부분 참가가 전체 금액을 넘으면 전체 금액으로 / 전체참석 할인이 숙박비엔 안 붙음 / 사전등록 할인은 합계에 /
무료 날 하루 + 숙박 → 0+숙박비 / 스위치 끈 집회는 `stays` 가 있어도 지금 값 / `stays` 없는 옛 신청은 이어진 날로 / JSON 왕복.
`Store` 묶음: 전체 참가·숙박 안 함 → 참석자로 안 올라옴 / 띄엄띄엄 고른 밤 → `stayNights`.

### 20.4 안 만드는 것

- 숙소 종류별(호텔·수양관) 다른 숙박비 — 필요하면 숙박을 §21 의 셀렉트 항목으로 받고 `lodging` 을 `{종류: 구분별 금액}` 으로 넓힌다.
- 숙박 인원 제한(선착순 마감).

---

## 21. 신청서 추가 항목 형식 (2026-10-19)

지금 추가 항목(`Event.customFields` → `gatherings.form_fields`)은 **이름만** 있고 신청서에선 모두 글자 칸이다.
항목을 만들 때 **형식**을 고를 수 있게 한다.

| 형식 | 신청서에서 | 저장 값(`Person.extra[이름]`, 지금처럼 문자열) |
|---|---|---|
| 텍스트 | 글자 칸 (지금) | 입력한 글 |
| 숫자 | 숫자 키패드 칸, 숫자만 | `'3'` |
| 체크박스 | 체크 한 개 (항목 이름이 문구) | 체크하면 `'예'`, 안 하면 값 없음 |
| 셀렉트박스 | 드롭다운에서 하나 | 고른 보기 |
| 토글 버튼 | 켜고 끄는 버튼 하나 (항목 이름이 버튼 글자, 켜면 색이 찬다) | 켜면 `'예'`, 끄면 값 없음 |

셀렉트박스는 만든 뒤 **보기 목록**을 적는다(추가·삭제·순서 바꾸기).

### 21.0 결정 (기본값으로 진행, 다르면 알려주세요)

| # | 질문 | 이대로 만듦 | 다른 선택지 |
|---|---|---|---|
| 1 | "버튼" 형식의 뜻 | **토글 버튼** — 눌러서 켜고 끄는 버튼 하나. 값은 체크박스와 같고(`'예'`/없음) 모양만 다르다. 보기 목록 없음 (2026-10-19 사용자 확정) | 보기 중 하나를 버튼으로 고르기 |
| 2 | 형식을 어디에 저장하나 | **`Event.fieldSpecs`(방배정 문서) → 저장할 때 `gatherings.field_specs jsonb` 로 복사.** 항목 이름이 지금도 `Event.customFields` 에 살고 [저장] 때 `form_fields` 로 복사되므로 같은 길을 탄다. 참석자 탭에서 이름을 바꿔도 형식이 따라간다(`store.renameCustomField` 가 키를 옮김) | 집회 설정에만 저장 |
| 3 | 형식이 없는 기존 항목은 | **텍스트.** `field_specs` 에 키가 없으면 텍스트라 옛 집회·옛 문서가 그대로 열린다 | — |
| 4 | 값 저장 형식 | **지금처럼 문자열 하나**(`extra` 가 `Map<String, String>`). 자동배정 묶음·CSV·검색이 손댈 것 없이 그대로 돈다 | 숫자·불리언을 JSON 그대로 |
| 5 | 형식·보기를 바꾸면 | **이미 받은 값은 그대로 둔다.** 목록에서 지운 보기를 가진 신청은 그 글자로 보이고, 운영자가 고치면 새 목록에서 고른다 | 지운 보기 값을 비움 |
| 6 | 서버 검사 | **안 한다.** 지금도 `extra` 는 검사하지 않고(`_check_input` 은 크기만 봄) 관리자 화면에서 다시 보면 된다. 칸 하나만 추가(`alter table ... add column if not exists field_specs jsonb not null default '{}'`) | RPC 에서 보기 목록 검사 |
| 7 | 홈스테이 `수용 인원` | **숫자 형식으로 만든다.** 옛 집회는 텍스트 그대로(정원은 지금처럼 숫자만 뽑아 읽음) | — |
| 8 | 운영자 쪽 편집 | **참석자 편집 창도 같은 형식으로 그린다**(드롭다운·체크·숫자). 신청서와 운영자 화면이 같은 위젯 하나(`widgets/custom_field_input.dart`, 웹 빌드 공용)를 쓴다 | 운영자 쪽은 글자 칸 그대로 |

### 21.1 데이터

```dart
// gathering.dart (웹 공용)
enum FieldType { text('텍스트'), number('숫자'), check('체크박스'), select('셀렉트박스'), toggle('토글 버튼') }

class FieldSpec {
  FieldType type;                 // 기본 text
  List<String> options;           // select 만 씀
  bool get hasOptions => type == FieldType.select;
  bool get isOnOff => type == FieldType.check || type == FieldType.toggle;   // 값 '예' / 없음
  Map<String, dynamic> toJson();  // {'type': 'select', 'options': [...]} — text 이고 보기가 없으면 저장 안 함
  factory FieldSpec.fromJson(Object? j);
}

// Gathering
Map<String, FieldSpec> fieldSpecs;              // toRow 'field_specs'
FieldSpec specOf(String field) => fieldSpecs[field] ?? FieldSpec();

// models.dart Event (방배정 JSON 'fieldSpecs', 비어 있으면 키를 안 씀)
Map<String, FieldSpec> fieldSpecs;   // FieldType·FieldSpec 은 models.dart 에 두고 gathering.dart 가 가져다 쓴다(둘 다 웹 공용)
```

- `store.addCustomField(name, spec)` / `setFieldSpec(name, spec)` / `renameCustomField`(키 옮김) / `removeCustomField`(키 지움).
- `Store.applyGathering` 은 서버의 `field_specs` 를 `Event.fieldSpecs` 로 가져오고, 설정 [저장] 은 `formFields` 와 함께 `fieldSpecs` 도 복사한다.
- `schema.sql`: `gatherings` 에 `field_specs jsonb not null default '{}'` + `alter table ... add column if not exists`. `test.sql` 에 칸이 있는지 한 줄.

### 21.2 화면

- **항목 추가 창**(`addCustomFieldDialog`, 참석자 탭·집회 설정 공용): 이름 + 형식 세그먼트 `[텍스트 | 숫자 | 체크박스 | 셀렉트박스 | 토글 버튼]`.
  셀렉트박스를 고르면 바로 아래 보기 목록 편집(한 줄씩 입력 + [보기 추가], 줄마다 삭제·위아래) — 보기 하나 이상 있어야 [추가].
- **집회 설정 → 신청서 추가 항목**: 칩에 형식을 작게 붙인다 `교회 · 셀렉트박스(5)`. 칩을 누르면 같은 창이 편집 모드로 열린다(형식·보기 고치기).
- **신청 웹 사람 카드**: `for (final field in g.formFields)` 가 `CustomFieldInput(spec, value, onChanged)` 를 부른다.
  체크박스는 `CheckboxListTile`, 토글 버튼은 `FilterChip` 하나(항목 이름, 켜면 brand 색으로 차고 체크 표시), 셀렉트박스는 `DropdownButtonFormField`(맨 위 `선택 안 함`).
- **참석자 편집 창**: 같은 `CustomFieldInput`. 표·CSV 는 문자열 그대로.
- 색·모양은 room-ui 스킬 규칙(`AppColors`, 칩·세그먼트 기존 스타일).

### 21.3 확인 (테스트)

- `gathering_test.dart`: `FieldSpec` JSON 왕복 / 키 없으면 text / `field_specs` 없는 옛 행 / text·보기 없음은 저장 안 함.
- `auto_assign_test.dart`(Store): 형식 붙여 추가 → 이름 바꾸기 → 형식 따라감 / 삭제하면 형식도 지워짐 / 옛 문서(`fieldSpecs` 없음).
- 위젯 테스트: 신청서에 셀렉트박스·토글 버튼·체크·숫자가 그 모양으로 나오고 고른 값이 `extra` 에 들어감 /
  항목 추가 창에서 셀렉트박스를 고르면 보기 목록이 나오고 보기 없이는 [추가]가 꺼짐 / 지운 보기 값이 깨지지 않고 보임.
- `supabase/test.sql`: `field_specs` 칸.

### 21.4 안 만드는 것

- 추가 항목별 필수/선택 — 지금은 모두 선택. 필요하면 `FieldSpec.required` 한 칸으로 넓힌다(기본 항목의 `requiredFields` 와 같은 모양).
- 여러 개 고르기(체크박스 목록), 날짜 형식, 조건부 항목(A를 고르면 B가 나옴).
- 보기마다 추가 금액(옵션 회비) — 회비는 `quote()` 하나라는 원칙 때문에 따로 기획한다.

---

## 22. 이미 만든 집회는 그대로 (2026-10-19 사용자 요구)

**숙박비 별도(§20)는 기존 집회를 포함해 모든 집회에서 켤 수 있고, 기본은 꺼짐이다.** 끈 동안은
신청서 모양·금액·참석자·방배정이 한 글자도 바뀌지 않는다. 켰을 때 옛 신청 처리는 §22.2.
(처음엔 새 집회만 켜게 했다가 — `lodgingSeparate == null` 이면 스위치를 숨김 — 같은 날 사용자가 기존 집회에도 쓰게 바꿨다.)

### 22.0 꺼짐 = 예전 그대로

- `FeeRule.lodgingSeparate` 는 평범한 bool, 기본 false. 회비 JSON 에 키가 없는 기존 집회도 false 로 읽는다.
- JSON 에는 **켰을 때만** `"lodgingSeparate": true` 를 쓴다. 끄면 키가 빠져 예전 JSON 으로 돌아간다(숙박 1박 금액은 남는다).
- 서버 변경 없음(회비 JSON 안).

### 22.1 기존 집회 — 그대로

| 어디 | 지키는 규칙 |
|---|---|
| 회비 JSON (`gatherings.fee`) | `lodgingSeparate` 는 **켰을 때만**, `lodging` 은 **값이 있을 때만** 쓴다. 기존 집회를 열고 저장해도 JSON 이 지금과 같다 |
| 회비 계산 `quote()` | 꺼진 집회는 **지금 식을 그대로** 탄다(새 식은 `if (fee.lodgingSeparate)` 안에만). |
| 신청 (`registrations.people`) | `Person.stays` 는 고른 게 있을 때만 쓴다. 기존 신청은 손대지 않고, 꺼진 집회는 `stays` 가 있어도 보지 않는다 |
| 참석자 동기화 | `nightsIn(separate: false)` = 지금의 `nightsOf(daysIn)` 그대로. 기존 참석자의 일정·방이 다시 계산돼 바뀌지 않는다 |
| 서버 칸 `field_specs` | `add column if not exists ... default '{}'` — 기존 행은 `{}` = 모두 텍스트. RPC·RLS 는 그대로 |
| 집회 저장 (`toRow`) | `field_specs` 는 **비어 있지 않을 때만** 보낸다. 그래서 `schema.sql` 을 아직 안 돌린 DB 에서도 기존 집회 저장이 깨지지 않는다 |
| 방배정 문서 (`room_plans`) | `Event.fieldSpecs` 는 비어 있지 않을 때만 JSON 에 쓴다. 기존 문서·버전이 바뀌지 않는다 |
| 홈스테이 `수용 인원` 숫자 형식 | **새로 만드는 집회에만.** 기존 홈스테이 집회는 텍스트 그대로 |
| 화면 | 회비 카드에 스위치가 꺼진 채로 보인다. 꺼진 집회의 신청서·회비표·`QuoteTable`·참석자 편집 창은 지금 위젯 그대로(형식 없는 항목 = 지금의 글자 칸) |

### 22.2 켰다 껐다 할 때 — 오류 없이 (기존 집회 포함)

| 상황 | 이렇게 동작 |
|---|---|
| 신청이 들어온 뒤 켬 | 스위치 설명 "이미 들어온 신청의 금액도 새 규칙으로 다시 계산됩니다". 켜기 전 신청은 이어진 날 사이 밤을 숙박으로 본다 → 참석자·방이 안 바뀐다 |
| 켜기 전 신청을 신청자가 조회·수정 | 숙박 칸을 위 규칙으로 미리 채워 둔다 → 그대로 [수정]해도 밤이 같다 |
| 켰다가 끔 | `stays`·`lodging` 은 지우지 않고 무시. 다시 켜면 살아난다 |
| 숙박 1박 금액을 비우고 켬 | 숙박비 0원(오류 아님). ponytail: 따로 경고하지 않는다 — 필요하면 회비 카드에 "숙박 1박 금액이 비어 있습니다" 한 줄 |

### 22.3 배포

**배포 순서**: ① `schema.sql` 을 SQL Editor 에서 실행(칸 하나 추가, 기존 데이터 변경 없음) → ② `main` 에 push(웹 배포)
→ ③ 운영자 데스크톱 앱(macOS/Windows)도 새로 빌드해 배포.
ponytail: ③ 전의 옛 데스크톱 앱으로 **숙박비 별도를 켠 집회**를 저장하면 옛 앱이 모르는 `lodgingSeparate`·`field_specs` 가
빠진 채 저장될 수 있다(기존 집회는 해당 없음). 필요하면 옛 앱을 막는 최소 버전 검사를 붙인다.

**확인 (켜기 전 회귀 테스트)** — `test/gathering_test.dart` 에 "기존 집회 그대로" 묶음:
- 지금 형식의 집회 행(`lodgingSeparate`·`lodging`·`field_specs` 없음) → `fromRow` → `toRow` 가 **원래 행과 같다**(새 키가 안 생김).
- 같은 행으로 `quote()` 한 결과가 지금 테스트의 기대값과 같다(§3.3 예시 415,000원, §18 무료 날 묶음 그대로 통과).
- 기존 집회·새 집회 모두 `lodgingSeparate == false` 로 시작하고, 켜지 않고 저장하면 회비 JSON 에 키가 생기지 않는다.
- `stays` 가 들어 있는 신청이라도 꺼진 집회에선 금액·참석자 밤이 `stays` 없을 때와 같다.
- `fieldSpecs` 없는 옛 방배정 문서 → `fromJson` → `toJson` 이 원래 JSON 과 같다.
- 기존 테스트 전부(`flutter test`) 그대로 통과 — 기대값을 고친 테스트가 있으면 그건 기존 집회가 바뀐 것이므로 멈추고 다시 본다.

---

## 23. 구현 순서 (§20 · §21 · §22)

1. §21 데이터: `FieldSpec`·`Gathering.fieldSpecs`·`Event.fieldSpecs`·Store 함수·`schema.sql` + 테스트
2. §21 화면: 항목 추가/편집 창 → `CustomFieldInput` → 신청 웹·참석자 편집 창
3. §20 계산: `FeeRule.lodgingSeparate/lodging`·`Person.stays/nightsIn`·`quote()`·`QuoteLine.lodging` + `fee_test`
4. §20 동기화: `Store.attendeeOf` 등이 `nightsIn` 사용 + 테스트
5. §20 화면: 회비 카드 스위치·숙박 1박 열 → 신청 웹 회비표·날짜 줄 [참석][숙박] 체크 → `QuoteTable` 참가비/숙박비 합계
6. §22 회귀 테스트(1단계부터 같이 넣고 매 단계 통과 확인) · `flutter analyze && flutter test` · CLAUDE.md 에 두 기능 한 단락씩

### 23.1 구현 현황 (2026-10-19)

1~6 모두 구현. `flutter analyze` 문제 없음, `flutter test` 323개 통과, `supabase/test.sql` ALL OK,
옛 schema.sql 위에 새 schema.sql 을 덧씌우면 기존 행의 `field_specs` 가 `{}` 로 채워지는 것까지 확인.
기획과 달라진 점: 숙박비 별도를 기존 집회에서도 켤 수 있게 바꿈(§22), §20 결정 6(무료 날은 참가일마다 0원), 결정 9(확인창 대신 스위치 설명), 홈스테이는 스위치 숨김,
`Event.fieldSpecs` 를 JSON 모양 대신 `FieldSpec` 으로 들고 있음.

## 24. 운영자 4단계: 수퍼어드민 · 집회관리자 · 보조운영자 · 운영스탭 (2026-10-20 사용자 요구)

> 1 수퍼어드민 = 내가 직접 만든 사람. 모든 집회 접근, 설정·삭제.
> 2 집회관리자 = 운영자 가입 → 수퍼어드민 승인. 로그인 후 집회 1회 생성, 그 집회의 삭제·설정, 초대 링크 가입자 승인.
> 3 보조운영자 = 초대 링크 가입 → 집회관리자 승인. 처음엔 운영스탭이고 집회관리자가 권한을 준다. 집회 생성 없음, 그 집회의 설정·배정.
> 4 운영스탭 = 초대 링크 가입 → 승인 후 관리. 집회 설정 불가. 방배정·신청 확정 등 실제 운영.

| | 어디에 | 집회 만들기 | 신청·참석자·방·방배정·담당구역 | 집회 설정·이미지·초대 링크 | 집회 삭제 · 초대 가입 승인/거절 · 역할 부여 · 해제 · 이메일 등록 | 집회관리자 가입 승인 |
|---|---|---|---|---|---|---|
| 수퍼어드민 | `admins` | 여럿 | 모든 집회 | 모든 집회 | 모든 집회 | O |
| 집회관리자 | `members.status=owner` + `gatherings.created_by` | 한 번에 하나 | 만든 집회 | 만든 집회 | 만든 집회 | X |
| 보조운영자 | `gathering_admins` `approved` · `role=assistant` | X | 그 집회 | 그 집회 | X | X |
| 운영스탭 | `gathering_admins` `approved` · `role=staff` | X | 그 집회 | X | X | X |
| (승인 대기) | `gathering_admins` `approved=false` | X | X | X | X | X |

- **판정 함수 셋**(`schema.sql`): `owns(집회)` = 수퍼어드민·만든 사람, `configures(집회)` = owns + 승인된 보조운영자,
  `manages(집회)` = owns + 승인된 보조운영자·운영스탭. `gatherings` DELETE 정책과 `approve_/remove_/add_gathering_admin`·
  `set_gathering_admin_role` 은 `owns`, `gatherings` UPDATE 정책·이미지 저장소·`gathering_invite`·`gathering_admin_list` 는 `configures`,
  신청·방배정은 지금처럼 `manages`.
- **초대 링크 가입은 승인 대기**로 들어온다(`approved=false`, `role=staff`). 로그인하면 `enter_app()` 이 `waiting` 을 돌려주고
  앱은 "집회관리자가 승인하면 로그인할 수 있습니다" 로 막는다. 승인하면 운영스탭, 집회관리자가 [보조운영자 | 운영스탭] 세그먼트로 올린다.
  거절은 해제와 같은 `remove_gathering_admin` 이다(다음 로그인에 같은 코드로 되살아나지 않는다 — `enter_app` 은 첫 로그인 때만 넣는다).
  이메일로 직접 등록한 사람은 집회관리자가 넣은 것이라 승인까지 끝난 운영스탭으로 들어간다.
- **이미 등록된 운영자**(이 기능 전)는 `approved=true`, `role=assistant` 로 채운다 — 덧씌워도 지금처럼 설정까지 고친다.
  역할 첫 판(`manager`)으로 저장된 행도 `assistant` 로 바꾼다.
- **집회 1회 생성**은 지금처럼 "만든 집회가 없을 때 하나"(`can_create()`)다. 집회관리자가 자기 집회를 지우면 다시 하나를 만들 수 있다.
  평생 한 번으로 막아야 하면 `members` 에 만든 기록 칸을 두고 `can_create()` 가 그걸 보게 한다.
- **앱**: `remote.scope()` 가 `configures`(`my_configured()`)·`owned`(내가 `created_by` 인 집회)를 같이 돌려준다.
  집회를 열 때 `canConfigure` 를 정해 운영스탭은 [신청·입금]에서 시작하고 [집회 설정] 메뉴·앱바 날짜 버튼이 꺼진다(툴팁으로 이유).
  집회 설정의 운영자 카드는 승인 대기 줄([거절][승인])과 승인된 줄(역할 세그먼트·[해제])을 그리고, 주인(`owner`)이 아니면 둘 다 끈다.
  [집회 삭제] 카드는 주인에게만 보인다. 막는 건 서버이고 앱은 못 쓰는 버튼을 끄는 것뿐이다.
- 운영스탭이 참석자 화면에서 추가 항목을 만들면 방배정 문서(`Event.fieldSpecs`)에만 남는다. 신청서(`gatherings.field_specs`)에는
  설정을 고칠 수 있는 사람이 [집회 설정]을 저장할 때 들어간다 — 신청서는 집회 설정이기 때문이다.

## 25. 날짜 없이 신청 받기 (2026-10-25 사용자 요구)

> "날짜를 선택 안 하고 항목으로도 선택 가능하게. 단순하게 참가 미참가처럼 신청할 수 있게 … 방배정도 그룹 배정하듯이 날짜 없이도."

- **옵션**: 새 칸 `gatherings.dateless`(기본 false). 새 집회 창에서 구분이 '집회'일 때만 고르고, **만들 때만** 정한다(전환 없음, 홈스테이와 같이 쓰지 않음).
  `Gathering.toRow` 는 켰을 때만 키를 쓴다 — 기존 집회 행이 그대로고, schema.sql 을 아직 안 돌린 DB 에서도 기존 집회 저장이 안 깨진다.
  회비 JSON 이 아니라 칸에 둔 것은 옛 앱이 회비 JSON 을 다시 쓰며 키를 떨어뜨릴 수 있어서다(§22.3).
- **안쪽은 하루짜리 집회**다. 기간 대신 기준일 하나(start = end)를 받는다. 기준일은 나이(연 나이)·사전등록 할인·마감일 기본값의 기준이고 신청 웹에는 안 보인다.
- **신청 데이터는 새 칸이 없다.** 사람마다 [참가][미참가](기본 참가)를 `Person.days` 에 담는다 — 참가 = `null`(전체 참석), 미참가 = `[]`. RPC·RLS 변경 없음.
- **회비**(`quote(dateless: true)`, `Gathering.quoteFor` 가 넘긴다): 참가 = `fullPrice(구분, 0)`(= `full`, 비면 `dayOnly`), 미참가 = 0원.
  당일 무료 날·숙박비 별도는 보지 않는다(화면에서도 끈다). 전원 미참가면 그룹당 금액도 없고 `Quote.noShow` → `noPayment` → `freeFor` 가 참이라 입금·계좌 안내가 없다.
  `QuoteLine.stay` 는 '참가' / '미참가'. **`dateless` 가 false 면 계산이 한 글자도 안 바뀐다**(`test/fee_test.dart` 의 회귀 테스트).
- **참석자로 가져오기**(`Store._wanted`): 날짜 없는 집회는 **0박 참가자도** 가져오고 미참가만 뺀다(`syncRegistrations` 의 `dayOnly` = 미참가 수).
  체크인 = 체크아웃 = 기준일이고, 정원은 `stayMask` 의 "묵는 밤이 없으면 모든 밤 차지" 규칙으로 1명씩 센다. 기존 하루짜리 집회는 지금처럼 0박을 가져오지 않는다.
- **방 = 그룹**: 이름을 바꾸지 않고, 방 추가에 숫자가 아닌 이름('1조', '찬양팀')도 받는다(`addRoomRange(names: true)`, 같은 이름은 건너뜀).
  이름 방은 `floor == null` — 보드·자동배정은 홈스테이처럼 그대로 돈다.
- **화면**: 날짜를 보여 주는 곳(신청 웹 날짜 줄·일정, 참석자 날짜 세그먼트·체크인/체크아웃·기간 나누기, 방배정 날짜 글자, 엑셀 체크인·체크아웃 칸 `attendeeRows(dates: false)`)을 이 집회에서만 숨긴다.
  판정은 `current.value?.dateless == true` 하나이고 방배정 문서(`Event`)에는 넣지 않는다.
- **배포 순서**: schema.sql → main push(웹) → 데스크톱 재배포 → 그다음 날짜 없는 집회 만들기.
  옛 앱이 날짜 없는 집회를 열면 0박 참가자를 빼서 방 없는 참석자를 지운다. schema.sql 전에 만들면 그 집회 저장만 실패한다(기존 집회는 영향 없음).
- ponytail: 미참가는 새 신청 상태 없이 `days: []` 로만 둔다. 미참가 전용 집계·필터가 필요해지면 `Quote.noShow`·`QuoteLine.stay` 로 세면 된다.
  행사 여러 개 참가 여부는 사용자 정의 셀렉트 항목(§21)으로 받는다.

## 26. 방 사용 기간 — 집회 중간에 방 옮기기 (2026-10-26 사용자 요구)

> "생성된 방에도 일정을 추가하고 싶어. 집회 일정 중간에도 방이 이동될 수 있도록. 이미 방배정이 끝난 인원들은 현재 방 유지되고 남은 집회 기간을 다른 배정 가능한 숙소에 넣을 수 있게."

- **데이터는 새 칸이 없다.** 홈스테이 가정의 "받는 기간"인 `Room.hostFrom`·`hostTo`(나오는 날 아침까지)를 일반 방의 **사용 기간**으로 같이 쓴다.
  둘 다 null = 집회 전체(기존 방 전부). 방배정 문서 안에 살아서 서버 변경이 없고, 기간을 안 정한 방은 JSON 이 한 글자도 안 바뀐다.
  같은 칸이라 자동배정(`Room.hostsOn`)·배정 경고(`_confirmOutside`)·툴팁(`hostWindowLabel`)이 손대지 않고 이 기간을 지킨다.
- **어디서 정하나**: 방 수정·추가 창의 [사용 기간] [집회 전체 | 기간 지정] + 들어오는 날·비우는 날(집회 기간 안에서만).
  일반 집회이고 2박 이상일 때만 보인다 — 홈스테이는 신청서의 받는 기간이 기준이고, 날짜 없는 집회·1박 집회는 나눌 밤이 없다.
  집회 전체와 같은 기간을 고르면 기간을 안 정한 것으로 저장한다.
- **이미 배정된 사람**(`Store.setRoomPeriod`): 기간 안은 **이 방에 그대로** 두고, 기간 밖은 `splitStay` 로 미배정 조각을 떼어낸다.
  앞쪽이 기간 밖이면 뒤 조각이 방에 남고 원래 참석자(앞)가 미배정이 된다. 기간과 하룻밤도 안 겹치는 사람은 통째로 미배정.
  저장 전에 몇 명·누가 나뉘는지 보여 주고 [나누고 저장]으로 확인받는다(`outsidePeriod`). 나뉜 조각은 기존 기간 나누기와 같아서
  `personId` 로 한 사람으로 묶여 보이고, 신청 가져오기가 되돌리지 않는다(§19 의 조각 규칙 그대로).
- **남은 기간 배정**: 미배정 조각을 [방배정]에서 다른 방에 넣거나 [자동배정]을 돌린다. 자동배정은 사용 기간 밖인 방을 건너뛴다.
  사용 기간을 정한 방 하나에 사람을 넣으면 홈스테이처럼 "며칠을 이 방에서 묵나요?" 창이 떠서 [이 기간만 배정]·[전체 기간 배정]을 고른다.
  기간 밖 밤이 들어가면 "방을 쓰지 않는 날입니다" 경고가 뜬다(그래도 배정 가능).
- ponytail: 기간은 이어진 한 구간뿐이다(중간에 비는 밤은 못 정한다). 필요하면 홈스테이처럼 `Room.hostNights` 를 화면에서 고르게 한다.
  여러 방에 한 번에 기간을 주는 기능은 없다 — 새로 만들 때는 범위(301-310)로 같은 기간을 줄 수 있다.

## 27. 날짜별 금액 · 회비 안내 문구 · 연령 구분 추가 (2026-11-05 사용자 요구)

> "1. 해당 일자만 무료 하는 기능을 확대해서 해당 일자만 금액을 다르게 설정할 수 있게. 2. 나이별 회비표 밑의 설명(나이는 출생연도로 계산합니다)을 집회관리자 이상이 작성·수정. 3. 나이별로 계산하는 기준(구분)을 더 추가."

### 27.1 날짜별 당일 금액 (`FeeRule.dayPrices`)

- **데이터**: `Map<DateTime, Map<AgeGroup, int>> dayPrices` — 그 날의 *당일(하루 참가) 금액*을 구분별로 바꾼다. 회비 JSON 안
  `"dayPrices": {"2026-10-09": {"adult": 10000, "youth": 5000}}`, **값이 있을 때만 쓴다**(없는 집회는 JSON 이 한 글자도 안 바뀐다).
  서버 변경 없음.
- **계산**: 날짜 하나의 당일 금액은 `FeeRule.dayPriceOn(g, d)` 하나로 읽는다.
  `isFreeDay(d)` → 0원 · `dayPrices[d]?[g]` 가 있으면 그 값 · 없으면 `dayOnly[g]`.
  - 보통 집회: `quote()` 의 *혼자 고른 날*(`dayVisitDays`)마다 `dayPriceOn` 을 더한다. 1박당·전체 참석 정액은 안 바뀐다.
  - 숙박비 별도(§20): 참가비의 *하루 참가 × 참가일* 을 날짜마다 `dayPriceOn` 으로 더한다.
  - 부분 참석 상한(전체 참석 금액을 넘지 않음)은 그대로. 날짜 없는 집회는 보지 않는다(§25).
  - `freeDay`(가족당 금액 빼기) 판정은 지금처럼 **무료 날**만 본다. 금액 지정으로 0원을 넣은 날은 무료 날이 아니다.
- **화면(집회 설정)**: 지금의 [당일 무료인 날] 칩 자리를 **[날짜별 당일 금액]** 으로 바꾼다. 날짜마다 `[기본 | 무료 | 금액 지정]` 세그먼트,
  금액 지정이면 그 아래에 구분별 금액 칸(비우면 기본 당일 금액). 무료 = `freeDays`, 금액 지정 = `dayPrices`, 기본 = 둘 다에서 뺀다.
  일정 없는 날·날짜 없는 집회는 저장 때 비운다(무료 날과 같은 규칙).
- **신청 웹 회비표**: 표 아래 안내에 `10-09(금) 당일: 성인 10,000원 · 중고등 5,000원` 처럼 날짜마다 한 줄.

### 27.2 회비 안내 문구 (`Gathering.feeNote`, `gatherings.fee_note`)

- **데이터**: 새 칸 `gatherings.fee_note text`(null = 자동 문구). 회비 JSON 이 아니라 칸에 둔 이유는 §22.3 — 옛 앱이 회비 JSON 을
  다시 쓰며 키를 떨어뜨리면 주인이 아닌 사람이 문구를 지운 것처럼 보여 아래 트리거에 막힌다.
  `toRow` 는 **칸이 있는 DB 에서 읽었거나 값이 있을 때만** 보낸다(`field_specs` 와 같은 규칙, schema.sql 전 DB 에서도 저장이 안 깨지게).
- **권한(백엔드)**: 보조운영자도 설정은 고칠 수 있으므로(`configures`) RLS 만으로는 못 막는다.
  `before update` 트리거 `room._fee_note_owner` 가 `fee_note` 가 바뀌었는데 `room.owns(id)` 가 아니면 `FORBIDDEN` 을 던진다.
  `auth.uid()` 가 null(SQL Editor·service role)이면 통과. 만들기(insert)는 만드는 사람이 곧 주인이라 검사하지 않는다.
- **신청 웹**: 값이 있으면 회비표 아래의 *나이 설명 두 줄*(`나이는 YYYY년 − 출생연도로 계산합니다.` · `출생연도를 비워 두면 성인 금액…`)을
  이 문구로 바꾼다(줄바꿈 그대로). 할인·숙박비 별도·날짜별 금액 같은 자동 안내는 설정에서 계산되므로 그대로 둔다.
- **화면(집회 설정)**: 회비표 아래 [회비 안내 문구] 여러 줄 입력. 비우면 자동 문구, 힌트에 자동 문구를 보여 준다.
  **집회관리자(주인)·수퍼어드민만** 입력할 수 있고, 보조운영자에게는 읽기 전용 + "집회관리자만 고칠 수 있습니다".

### 27.3 연령 구분 추가 (`FeeRule.groups`)

- **데이터**: `AgeGroup` 을 enum 에서 클래스(`name` = id, `label`)로 바꾼다. 기본 다섯(`AgeGroup.adult` … `infant`)은 `static const` 로
  남겨 기존 코드·테스트·저장된 JSON 키가 그대로 통한다. `==`·`hashCode` 는 `name` 으로.
  `FeeRule.groups`(표 순서) 기본 = 다섯. 회비 JSON 의 `"groups": [{"id": "...", "label": "..."}]` 는 **기본과 다를 때만 쓴다**.
  새 구분의 id 는 `c` + 무작위 6자, 한 번 정하면 안 바뀐다(금액 맵의 키).
- **판정**: `groupOf(age)` = `groups` 중 시작 나이가 높은 것부터 처음 걸리는 것, 어디에도 안 걸리면 **시작 나이가 가장 낮은 구분**
  (기본 구분이면 지금처럼 영유아). 금액 맵·`minAge` 는 `groups` 에 있는 구분만 읽고 쓴다.
  **출생연도 모름(0)은 성인**(`FeeRule.unknownGroup`, 성인을 지웠으면 19세가 걸리는 구분) — QA 에서 나온 결정.
  가장 높은 구분으로 보내면 '장년 60세~' 를 더하는 순간 출생연도를 안 받는 집회 전원이 장년 금액이 된다.
- **화면(집회 설정)**: 회비표 행마다 구분 이름 입력 + [삭제], 표 아래 [+ 구분 추가](이름·시작 나이). 최소 1개.
  저장 검사: 이름 비움·이름 중복·시작 나이 중복은 오류.
  신청 웹 회비표·`Quote.summary` 는 `groups` 순서로 그린다(`AgeGroup.values` 를 직접 돌지 않는다).
- **배포 순서**: schema.sql(fee_note 칸·트리거) → main push(웹) → 데스크톱 재배포 → 그다음 새 기능 쓰기.
  옛 앱이 회비 JSON 을 다시 저장하면 `dayPrices`·`groups` 가 떨어진다(§22.3 과 같은 한계).
- ponytail: 날짜별 금액은 당일(하루 참가) 금액만 바꾼다. 1박당 금액까지 날짜별로 바꾸려면 `nightPrices` 를 같은 모양으로 더한다.
  구분은 나이로만 나눈다(성별·직분 기준은 없다) — 필요하면 `AgeGroup` 에 판정 함수를 붙인다.

### 27.4 팀 진행

- 팀장(기획·검토) → 백엔드(모델·계산 `gathering.dart`, `schema.sql`·`test.sql`, `remote.dart`) → 프론트(집회 설정·신청 웹 화면)
  → QA(회귀·신규 테스트, `flutter analyze && flutter test`, `psql test.sql`, 기획 대조).

## 28. 회비 안내 문구만 보이기 · 회비 무료 항목 (2026-11-10 사용자 요구)

> "커스텀 집회 정보(회비 안내 문구)를 넣으면 신청서 하단에 그것만 나오게. 신청정보에 '탈북민' 체크 항목을 추가했는데, 체크되면 금액 계산에서 빠지게(무료)."

### 28.1 회비 안내 문구가 있으면 그 문구만 (§27.2 바꿈)

- §27.2 는 문구가 *나이 설명 두 줄만* 바꾸고 자동 안내(부분 참석 상한·무료 날·할인·가족당 금액…)는 그대로 두었다.
  운영자가 문구로 직접 설명하려는데 고정 문장이 같이 나와 겹치므로, **문구가 있으면 회비표 아래는 그 문구만** 보인다.
- **(2026-11-10 추가 결정) 앱은 회비표 아래에 어떤 안내도 만들어 넣지 않는다.** [회비 안내 문구] 칸에 적은 글만
  적은 그대로(줄바꿈·빈 줄 포함, 글머리표 없이) 보이고, 비워 두면 아무것도 없다. 설정 칸의 자동 문구 힌트도 없앴다.
  계산(`quote()`)은 바뀌지 않는다 — 화면 문장만이다. 무료 날·사전등록 할인 같은 안내가 필요하면 운영자가 직접 적는다.

### 28.2 회비 무료 항목 (`FieldSpec.free`)

- **데이터**: 신청서 추가 항목의 형식에 `free` 하나를 더한다. `gatherings.field_specs` / `Event.fieldSpecs` 의
  `{"탈북민": {"type": "check", "free": true}}`. **체크박스·토글에서만** 뜻이 있고(`FieldSpec.free` 가 `isOnOff` 일 때만 참),
  켰을 때만 JSON 에 쓴다 — 이 기능 전 집회가 저장만으로 바뀌지 않는다. **서버 변경 없음**(jsonb 칸 그대로, RPC 는 금액을 다시 세지 않는다).
- **계산**: `quote(freeFields:)` — `Gathering.freeFields`(신청서에 묻는 항목 중 `free` 인 것)를 `quoteFor` 가 넘긴다.
  사람의 `extra[항목] == '예'` 이면 그 사람 줄은 **0원**(참가비·숙박비 모두, 무료 날·날짜별 금액·숙박비 별도·날짜 없는 집회 상관없이).
  일정·구분은 그대로 적어 둔다(참석자 화면·엑셀·방배정은 평소처럼). `QuoteLine.exemptBy` = 항목 이름, `stay` 끝에 `(탈북민 무료)`.
- **가족당 금액·입금**: 신청의 모든 사람이 무료 항목 체크 또는 무료 날 당일만이면 가족당 금액을 붙이지 않고
  `Quote.noPayment` 가 참 — 무료 날 당일 신청처럼 입금 없이 바로 확정된다. 한 명이라도 내면 가족당 금액은 그대로 붙는다.
- **화면**
  - 참석자 항목 추가·고치기 창(`_customFieldDialog`): 형식이 체크박스·토글이면 [체크하면 회비 무료] 스위치.
  - 집회 설정 신청서 항목 칩: `탈북민 · 체크박스 · 회비 무료`.
  - 신청 웹: 회비표 아래 안내에는 **아무것도 더하지 않는다**(사용자 결정 — 안내는 운영자 문구로만). 금액은 체크하는 즉시 다시 센다.
- ponytail: 무료(0원)만 있다. 반값처럼 비율 할인 항목이 필요하면 `free` 를 `pct`(0~100)로 넓혀 `exemptLine` 에서 비율로 곱한다.
  체크 여부는 신청자가 스스로 정한다 — 증빙 확인은 운영자가 신청 목록에서 한다.

### 28.3 무료 범위 칩 (`FieldSpec.freeScope`, 2026-11-10 추가 요구)

> "숙박비만 무료일지 참가비만 무료일지 둘 다 무료일지 집회 설정에 따라 칩으로 선택. 안내줄은 내가 넣은 안내 문구 이외에 어떤 것도 넣지 마."

- **데이터**: `FreeScope { all(참가비·숙박비), participation(참가비만), lodging(숙박비만) }`. 항목 형식에 살고
  `field_specs` 에 `"freeScope": "lodging"` — **무료이고 기본(all)이 아닐 때만** 쓴다. 서버 변경 없음.
- **계산**: `quote(freeScopes:)`(`quoteFor` 가 `Gathering.freeFields` 마다 넘김). 숙박비 별도 집회에서만 나눈다 —
  평소처럼 `_separateLine` 으로 센 다음 참가비만 무료 = 숙박비만 받음, 숙박비만 무료 = 참가비만 받음. 무료 날·날짜별 금액·상한은 그대로.
  숙박비 별도가 아니거나(1박당·전체 정액이 하나로 합쳐져 나눌 기준이 없다) 날짜 없는 집회면 고른 범위와 상관없이 전체 무료.
  `amountOn` 도 무료 쪽을 0으로 센다. 일정 글자 `(탈북민 숙박비 무료)`. 실제 0원인 사람만 가족당 금액·입금 판정에서 '안 내는 사람'.
- **화면(집회 설정 [회비] 카드)**: 날짜별 당일 금액 아래 [회비 무료 항목] — 항목마다 칩 셋. 숙박비 별도가 꺼져 있으면 칩을 끄고
  "숙박비 별도를 켜야 나눠 고를 수 있습니다. 지금은 회비 전체가 무료입니다." 무료 항목이 없으면 켜는 방법 안내.
  고른 범위는 방배정 문서 항목 형식에 바로 들어가고 [저장] 때 `field_specs` 로 간다.

### 28.4 팀 진행

- 팀장(기획·설계 검토) → UI 설계(스위치 위치·문구, room-ui 스킬) → 백엔드(`FieldSpec`·`quote()`, 서버 변경 없음 확인)
  → 프론트(설정 창·칩·신청 웹 회비표) → QA(`test/fee_free_field_test.dart`, `flutter analyze && flutter test`).

## 29. 신청 한 건 200명까지 (2026-12-23 사용자 요구)

> "대표자 한명한테 최대 20명까지만 인원추가가 가능한데 200명까지 가능하게. 단체로 오는 경우들이 있어."

- **제한**: 신청자 포함 200명. 앱 `maxPeople`(`lib/gathering.dart`), 서버 `_check_input`(인원 200, `people` 전체 20만 자) — 둘을 같이 고친다.
  **schema.sql 을 먼저 적용하고 앱을 배포한다** (거꾸로면 21명부터 `INVALID_PEOPLE`).
- **제출 검사**: 목록이 화면 밖 카드를 버려서 `Form.validate()` 는 보이는 칸만 본다. `_missing()` 이 모든 사람을 값으로 검사하고
  `(동반 참석자 57: 이름)` 처럼 누구의 어느 칸인지 알려 준다.
- **금액 내역 창**: 사람 수만큼 길어져 스크롤된다.

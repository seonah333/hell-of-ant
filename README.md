# HELL OF ANT · 개미지옥 행사 캘린더

누구나 행사를 제보하고, 운영진이 승인하면 게시되는 커뮤니티 행사 캘린더예요.

- 방문자: 로그인 없이 일정 보기, 행사 제보하기
- 운영진: 이메일 + 비밀번호 로그인 → 제보 승인·수정·반려, 일정 직접 등록·수정·삭제

## 파일 구성

| 파일 | 역할 |
|---|---|
| `index.html` | 화면 (디자인) |
| `app.js` | 동작 |
| `config.js` | Supabase 주소와 공개 키 (직접 채워야 해요) |
| `supabase/schema.sql` | 데이터베이스, 권한, 이미지 저장소 설정 |

---

## 오픈 순서 (약 30~40분)

### 1. 계정 만들기 (무료)

- GitHub: https://github.com
- Supabase: https://supabase.com (GitHub 계정으로 가입하면 편해요)
- Vercel: https://vercel.com (GitHub 계정으로 가입하면 편해요)

> 회사 계정 말고 개인 계정이나 커뮤니티 공용 계정으로 만드는 걸 추천해요.

### 2. Supabase 프로젝트 만들기

1. Supabase 대시보드 → **New project**
2. Name: `hell-of-ant` / Region: **Northeast Asia (Seoul)** / Database password는 안전한 곳에 저장해 두세요.
3. 프로젝트가 준비될 때까지 1~2분 기다려요.

### 3. 데이터베이스 설정

1. 왼쪽 메뉴 **SQL Editor** → **New query**
2. `supabase/schema.sql` 파일 내용을 전부 붙여넣고 **Run**
3. 아래쪽에 `Success. No rows returned` 가 보이면 완료예요.

### 4. 운영진 계정 만들기

1. **Authentication → Sign In / Providers**: Email 이 켜져 있는지 확인하고, **Allow new users to sign up** 은 **끄기**  
   (운영진이 아닌 사람이 계정을 만들지 못하게 해요)
2. **Authentication → Users → Add user → Create new user**
   - Email: 운영진 이메일
   - Password: 운영진이 쓸 비밀번호 (다른 사이트에서 쓰지 않는 비밀번호)
   - **Auto Confirm User** 체크 → Create user  
   (초대 메일 방식은 무료 플랜의 메일 발송 제한에 쉽게 걸려서 이 방법을 추천해요)
3. **SQL Editor** 에서 운영진마다 아래를 실행해요. 이름은 일정에 '등록: 이름'으로 표시돼요.

```sql
insert into public.admins (user_id, display_name)
select id, '서나' from auth.users where email = '운영진이메일@example.com';
```

4. 확인: `select * from public.admins;` 를 실행해서 이름이 보이면 완료예요.

#### 이미 만든 계정에 비밀번호를 정하거나 바꿀 때

초대 메일로 만든 계정처럼 비밀번호가 없는 계정, 또는 비밀번호를 잊은 운영진은 SQL Editor 에서 아래를 실행하세요.

```sql
update auth.users
set encrypted_password = extensions.crypt('새비밀번호', extensions.gen_salt('bf')),
    email_confirmed_at = coalesce(email_confirmed_at, now())
where email = '운영진이메일@example.com';
```

> 실행한 SQL 은 Supabase 에 기록이 남을 수 있어요. 비밀번호를 정한 뒤에는 그 쿼리 탭을 닫거나 지워 주세요.

### 5. config.js 채우기

**Project Settings → API** (또는 **API Keys**) 에서 두 값을 복사해 `config.js` 에 넣어요.

```js
supabaseUrl: "https://xxxxxxxx.supabase.co",   // Project URL
supabaseAnonKey: "eyJhbGciOi...",              // anon public 키
```

> ⚠️ `service_role` 키는 절대 넣지 마세요. 이 키가 노출되면 누구나 모든 데이터를 바꿀 수 있어요.

### 6. GitHub에 올리기

1. GitHub → **New repository** → 이름 `hell-of-ant` → **Public** 또는 **Private** → Create
2. **uploading an existing file** 링크 → 이 폴더의 파일을 폴더 구조 그대로 끌어다 놓기 → **Commit changes**

### 7. Vercel로 배포

1. Vercel → **Add New → Project** → `hell-of-ant` 저장소 **Import**
2. Framework Preset: **Other**, 나머지는 그대로 → **Deploy**
3. 완료되면 주소가 생겨요. 예: `https://hell-of-ant.vercel.app`

### 8. 로그인 주소 연결

Supabase **Authentication → URL Configuration**

- **Site URL**: 7단계에서 받은 주소
- **Redirect URLs**: 같은 주소를 추가

비밀번호 로그인에는 직접 쓰이지 않지만, 나중에 Supabase 가 보내는 메일(비밀번호 재설정 등)의 링크가 이 주소로 연결돼요.

### 9. 오픈 전 테스트

- [ ] 시크릿 창에서 사이트 열기 → 일정 목록이 보여요 (처음엔 비어 있어요)
- [ ] 시크릿 창에서 **+ ADD EVENT** → 제보하기 → 'THANK YOU' 화면
- [ ] 일반 창에서 페이지 맨 아래 **운영진 로그인** → 이메일·비밀번호 입력 → 상단에 **승인 대기 1**
- [ ] **승인** → 시크릿 창에서 새로고침하면 일정이 보여요
- [ ] 휴대폰으로 열어서 화면 확인

### 10. 인스타그램에 연결

@hoa__official 프로필 편집 → 링크에 사이트 주소 추가

---

## 운영 가이드

- **승인 대기 확인**: 운영진으로 로그인하면 상단에 '승인 대기 N' 버튼이 생겨요.
- **수정 후 승인**: 제목 오타나 장르를 고친 뒤 바로 게시할 수 있어요.
- **반려**: 제보와 플라이어 이미지가 함께 삭제돼요.
- **제보자 정보**: 인스타 아이디와 남긴 말은 운영진만 볼 수 있어요. 제보자가 동의한 경우에만 일정에 '제보 @아이디'로 표시돼요.
- **스팸 방지**: 같은 접속지에서 1시간에 5건까지만 제보할 수 있고, 승인 대기가 300건을 넘으면 제보를 잠시 받지 않아요.

## 무료 플랜 참고

- Supabase 무료 프로젝트는 오랫동안 사용이 없으면 일시 정지될 수 있어요. 정지되면 대시보드에서 **Restore** 를 누르면 돼요.
- 이미지 저장 공간은 무료 플랜 한도 안에서 충분해요. 플라이어는 업로드 전에 자동으로 1600px 이하로 줄여요.

## 도메인을 연결하고 싶을 때

Vercel 프로젝트 → **Settings → Domains** 에서 구매한 도메인을 추가하고, 8단계의 주소도 새 도메인으로 바꿔 주세요.

---

## 크리스마스 롤링페이퍼 — 고치기 전에 꼭 읽어 주세요

롤링페이퍼(`rp.html`·`rp.js`·`pixel.js`, 메인 `index.html` 팝업)는 두 사람이 같이 고치고 있어요. 서로 고친 것이 지워지지 않게 아래를 지켜 주세요. AI에게 고쳐 달라고 할 때는 이 절을 같이 보여 주세요.

### 고치는 순서
1. **항상 GitHub의 최신 파일에서 시작해요.** 예전에 받아 둔 파일로 고쳐서 통째로 올리면, 그사이 다른 사람이 고친 것이 사라져요.
2. 고친 파일만 올려요(안 고친 파일은 올리지 않기).
3. 무엇을 왜 바꿨는지 커밋 메시지에 적어 주세요. 다음 사람(과 AI)이 그걸 보고 이어서 고쳐요.

### 지우면 안 되는 것 (일부러 넣은 기능이에요)
| 기능 | 어디 | 왜 |
|---|---|---|
| 받은 쪽지 **이미지로 저장**(전체·한 장) | `rp.js` `saveImages`, 주인 보드의 `save-all`, 쪽지 창의 `save-one` | 1월 7일부터 롤링페이퍼가 닫혀서 주인도 다시 못 봐요. 그 전에 저장해 두라고 넣었어요 |
| "**1월 6일까지 볼 수 있어요**" 안내 | 만들기·보드 화면 문구 | 위와 같은 이유 |
| **1월 7일 0시부터 끝난 화면** | `END_AT`, `isEnded`, `viewEnded` | 서버도 이 시각부터 막아요. 화면만 열려 있으면 오류가 떠요 |
| **쪽지 5개 제한** 안내 | `NOTE_LIMIT = 5`, 오류 문구 `limit_\d` | DB가 한 사람·한 롤링페이퍼에 5개까지만 받아요. 숫자를 바꾸려면 DB 함수도 같이 바꿔야 해요 |
| 쓰기 화면 **"보이는 이름" 칸을 맨 위에** | 쓰기 1단계 첫 칸 | 쓴 이름이 쪽지 아래 From 에 바로 보이도록 |
| 메인 `app.js?v=24` | `index.html` 끝 | `app.js`를 고치면 숫자를 올려야 예전 파일을 가진 브라우저도 새 파일을 받아요. **숫자를 내리지 마세요** |
| 갈래요 명단은 `member_cards()` 함수로 | `app.js` `loadAttendance` | 회원 표를 직접 읽지 못하게 막아 두었어요(개인정보 보호). 회원 표를 직접 읽는 코드로 되돌리면 명단이 안 떠요 |

### DB(SQL) 규칙
- SQL 파일은 `supabase/changes/` 에 날짜 순서로 있어요. **이미 적용된 것이라 다시 실행하지 마세요.** 특히 `20261207_rolling_paper.sql` 을 다시 실행하면 쪽지 개수·마감·개인정보 설정이 처음으로 돌아가요.
- DB를 바꿨으면 그 SQL을 **새 파일로** `supabase/changes/날짜_내용.sql` 에 남겨 주세요(되돌리기 SQL도 같이). 파일 없이 DB만 바꾸면 다음 사람이 지금 DB가 어떤 상태인지 알 수 없어요.

### 일정
- 12월 25일 0시: 주인에게 쪽지 열림
- 12월 31일 23:59: 새로 만들기·쪽지 쓰기 마감
- 1월 6일 23:59: 마지막으로 볼 수 있는 날 (1월 7일 0시부터 전부 닫힘)

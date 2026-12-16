# 설정 (팀원용)

별자리노트 서버 + DB를 내 컴퓨터에서 켜는 방법과, 인터넷 서버에 올리는 방법이에요.

```
[브라우저 / 폰]  →  [앱 서버]  →  [DB (PostgreSQL)]
                    build/web 화면    회원 · 기록 · 사진
                    /api 처리
```
- 앱 서버와 DB는 **Docker** 안에서 돌아요 (`backend/compose.yaml`).
- 화면은 내 컴퓨터에서 **빌드**해서 `build/web`에 만들고, 서버가 그 폴더를 그대로 보여 줘요.

---

## 0. 받아야 할 것

| 무엇 | 어디서 | 저장소에 있나 |
|---|---|---|
| 코드 | GitHub 저장소 (`bnote_2.00` 브랜치) | ✅ 있어요 |
| **`.env` 파일** | **팀장에게 비공개로** | ❌ 없어요. 공개 저장소라 일부러 뺐어요 |

`.env`에는 DB 비밀번호와 관리자 비밀번호가 들어 있어요. **절대 GitHub에 올리거나 공개된 곳에 붙이지 마세요.**

## 1. 프로그램 설치 (처음 한 번)

| 프로그램 | 받는 곳 | 설치 확인 (PowerShell) |
|---|---|---|
| Git | https://git-scm.com | `git --version` |
| Docker Desktop | https://www.docker.com/products/docker-desktop | `docker compose version` |
| Flutter SDK 3.50 이상 (stable) | https://docs.flutter.dev/get-started/install | `flutter --version` |

- Docker Desktop은 설치 후 **실행해 둬야** 해요.
- 웹 빌드만 하면 Android Studio · Xcode는 없어도 돼요.
- OneDrive · iCloud처럼 동기화되는 폴더 안에 받지 마세요. 빌드가 느려지거나 깨져요.

## 2. 코드 받기

```powershell
git clone https://github.com/KimBeomsu01/byeoljari-note.git
cd byeoljari-note
git checkout bnote_2.00
```

## 3. `.env` 넣기

받은 `.env` 파일을 **`backend` 폴더 안에** 넣어요. 파일 이름이 정확히 `.env`인지 확인해요 (윈도우가 `.env.txt`로 바꾸는 경우가 있어요).
받은 파일이 없으면 `backend/.env.example`을 복사해 `backend/.env`로 만들고 값을 채워요.

| 값 | 뜻 |
|---|---|
| `POSTGRES_PASSWORD` | DB 비밀번호. DB를 처음 만들 때 정해져요 |
| `APP_ADMIN_PASSWORD` | 첫 관리자 계정(`admin`)의 처음 비밀번호. `admin`이 화면에서 스스로 바꾼 뒤로는 서버를 다시 켜도 바꾼 값이 유지돼요 |
| `APP_ADMIN_RESET` | `1`로 적고 서버를 다시 켜면 `admin` 비밀번호가 `APP_ADMIN_PASSWORD`로 되돌아가요 (잊어버렸을 때만. 되돌린 뒤 이 줄은 지워요) |
| `ANTHROPIC_API_KEY` | (선택) 정기약의 처방전 사진 읽기에 쓰는 Claude 열쇠. 비워 두면 직접 적는 방식만 돼요 |

## 4. 화면 빌드

**PowerShell에서** (또는 탐색기에서 `build_server_web.bat` 더블클릭):
```powershell
.\build_server_web.bat
```
맥이라면:
```bash
flutter pub get
flutter build web --release --dart-define=API_BASE_URL=/api/
```
- 끝나면 `build/web`이 생겨요. `web/m`(일반 웹)도 `build/web/m`으로 같이 복사돼요.
- ⚠️ **윈도우에서는 Git Bash로 빌드하지 마세요.** `/api/`가 `C:/Program Files/Git/api/`로 바뀌어서 "서버에 연결하지 못했어요"만 떠요.

## 5. 서버 + DB 켜기

```powershell
cd backend
docker compose up -d
docker compose ps        # app · postgres · passkey-verifier 가 Up 이면 돼요
```
처음 켜질 때 DB와 표, 관리자 계정(`admin`)이 자동으로 만들어져요.

## 6. 접속

| 화면 | 주소 |
|---|---|
| 휴대폰 (일반 웹) | http://localhost:8093/m |
| 휴대폰 (Flutter 웹) | http://localhost:8093/ |
| 관리자 페이지 | http://localhost:8093/pc |

- 처음에는 `admin`으로 `/pc`에 들어가 별님반과 별님을 만들어요.
- 선생님은 로그인 화면에서 회원가입 → 관리자가 `/pc` › 선생님 관리에서 승인.

### 같은 와이파이의 폰에서 보기
1. 서버 PC의 IP 찾기: PowerShell에서 `ipconfig` → "IPv4 주소"
2. 폰에서 `http://<서버 PC IP>:8093/m`
3. 안 열리면 서버 PC의 방화벽에서 8093을 열어요 (**관리자** PowerShell):
   ```powershell
   New-NetFirewallRule -DisplayName "byeoljari 8093" -Direction Inbound -Protocol TCP -LocalPort 8093 -Action Allow
   ```

## 7. 평소 개발할 때

| 상황 | 할 일 |
|---|---|
| Flutter 화면(`lib/`)을 바꿨어요 | `.\build_server_web.bat` → 브라우저 새로고침 |
| 일반 웹(`web/m/`)을 바꿨어요 | `.\build_server_web.bat` (또는 `web\m`을 `build\web\m`으로 복사) → 새로고침 |
| 서버 코드(`backend/*.dart`)를 바꿨어요 | `cd backend` → `docker compose up -d --build` |
| `.env`를 바꿨어요 | `cd backend` → `docker compose up -d` |
| 테스트 | `flutter test`, `flutter analyze` |

- 휴대폰 화면 기능은 Flutter와 `/m` **두 군데를 같이** 고쳐요 ([`README.md`](README.md)의 "고칠 때 꼭 확인").
- 서버를 다시 켜면 로그인이 풀려요. 다시 로그인하면 돼요.

## 8. 끄기 · 정리

```powershell
cd backend
docker compose down          # 끄기. 데이터는 남아요
docker compose up -d         # 다시 켜기
```
⚠️ **`docker compose down -v`** 는 DB 데이터까지 **전부 지워요.**

---

## 인터넷 서버에 올리기 (AWS 등)

리눅스 서버 한 대(메모리 2GB 정도)에 Docker로 올려요. 서버에서는 빌드하지 않고, 내 PC에서 만든 것을 보내요.
아래에서 `<서버 주소>`는 서버의 IP나 도메인, `<열쇠.pem>`은 서버에 들어가는 열쇠 파일이에요. **둘 다 저장소에 적거나 올리지 않아요.**

**서버 준비 (처음 한 번)**
1. 도메인을 사서 DNS의 A 레코드(`@`, `www`)를 서버 주소로 연결해요. 서버 주소가 바뀌지 않게 고정 IP(AWS는 탄력적 IP)를 써요.
2. 서버를 만들어요: Ubuntu, 방화벽(보안 그룹)에서 80(HTTP) · 443(HTTPS)은 모두에게, 22(SSH)는 내 IP에만 열어요.
3. Docker를 설치해요: `curl -fsSL https://get.docker.com | sudo sh` → `sudo usermod -aG docker ubuntu`
4. 서버에 `~/byeoljari` 폴더를 만들고 그 안에 `.env`를 둬요 (`POSTGRES_PASSWORD`, `APP_ADMIN_PASSWORD`, `SITE_DOMAIN=<도메인>`, `PASSKEY_ORIGIN=https://<도메인>`). 내 PC의 `.env`와 다른, 길고 어려운 비밀번호를 써요.

**올리기 (고칠 때마다)** — 내 PC의 PowerShell에서
```powershell
.\build_server_web.bat                                   # 화면 빌드
cd backend
docker compose build                                     # 서버 이미지 만들기
docker save byeoljari-new2-app byeoljari-new2-passkey-verifier -o ..\build\images.tar
cd ..
tar -czf build\web.tgz -C build web
scp -i <열쇠.pem> build\images.tar build\web.tgz backend\compose.yaml backend\compose.server.yaml ubuntu@<서버 주소>:byeoljari/
scp -i <열쇠.pem> -r backend\db-init ubuntu@<서버 주소>:byeoljari/
ssh -i <열쇠.pem> ubuntu@<서버 주소> "cd byeoljari && docker load -i images.tar && rm -rf web && tar -xzf web.tgz && docker compose -f compose.yaml -f compose.server.yaml up -d --force-recreate app"
```
- 서버에서는 `compose.server.yaml`이 HTTPS 문지기(Caddy)를 앞에 둬요. 인증서(Let's Encrypt)는 문지기가 스스로 받고 갱신해요. 화면은 같은 폴더의 `web`을 써요.
- 처음 올릴 때와 `compose.server.yaml` · `Caddyfile`을 고쳤을 때는 끝의 `app`을 빼고 `up -d --force-recreate`로 전부 다시 띄워요.
- 마지막의 `--force-recreate app`을 빼면 안 돼요. `web` 폴더를 새로 풀면 서버가 예전 폴더를 붙잡고 있어서 화면이 404가 돼요.
- 접속: `https://<도메인>/m` (휴대폰), `https://<도메인>/pc` (관리자 페이지). `http://`나 `www.`로 와도 여기로 넘어가요.
- 설치형 앱은 서버 주소를 넣어 다시 만들어요: `build_android.bat https://<도메인>`

**백업 (하루 한 번)** — 서버에서
```bash
# backend/server-backup.sh 를 서버의 ~/byeoljari 에 올린 뒤
chmod 700 ~/byeoljari/server-backup.sh
~/byeoljari/server-backup.sh        # 한 번 돌려 본다 → ~/byeoljari/backup/db-날짜.sql.gz
crontab -e                          # 아래 줄을 넣는다 (서버 시계가 UTC 면 18:30 = 한국 새벽 3:30)
# 30 18 * * * $HOME/byeoljari/server-backup.sh >> $HOME/byeoljari/backup/backup.log 2>&1
```
- 기록 · 계정 · 사진 · 접속 기록이 모두 들어가요. 30일 치를 두고 오래된 것은 지워요.
- 되돌리기: `gunzip -c backup/db-날짜.sql.gz | docker compose -f compose.yaml -f compose.server.yaml exec -T postgres psql -U postgres`
- 서버가 통째로 망가지면 이 폴더도 사라져요. 가끔 내 PC로도 내려받아 둬요: `scp -i <열쇠.pem> ubuntu@<서버 주소>:byeoljari/backup/db-날짜.sql.gz .`

**접속 기록** — 서버 DB의 `access_log` 표에만 남아요 (화면에는 없어요). 로그인 성공 · 실패, 로그아웃, 저장, 가입 신청, 승인 · 권한, 비밀번호 바꾸기를 시각 · 계정 · 접속 주소와 함께 400일 동안 둬요.
```bash
docker compose -f compose.yaml -f compose.server.yaml exec postgres psql -U postgres -d byeoljari_main \
  -c "select at, login, ip, action, detail from byeoljari_new2.access_log order by id desc limit 50"
```

**정기약 · 처방전 읽기** — 올리고 고치는 것은 간호 선생님과 관리자(사무 직종)만 하고, 다른 선생님은 내 담당 별님의 정기약을 보기만 해요 (서버에서도 막아요). 복약 가이드도 같은 사람만 고쳐요. 처방전 사진은 서버가 Claude(`claude-haiku-5-5`)에게 보내 환자 이름 · 생년월일 6자리 · 교부일 · 약품명 · 총 투약일수만 읽어 와요. 열쇠는 서버의 `.env`(`ANTHROPIC_API_KEY`)에만 두고, 앱이나 저장소에는 넣지 않아요. 한 장에 1원 안쪽이고, 한 사람이 한 시간에 40장까지만 올릴 수 있어요. 올린 사진은 서버 DB의 `photo` 표에, 약 · 처방전 · 예약은 `regmed` 표에 남아요 (백업에 같이 들어가요). 처방전을 올리거나 약을 완료 · 돌려보낸 것은 접속 기록에 `regmed.read` · `regmed.save` 로 남아요.

**실제 자료를 넣기 전에**
- 처방전에는 이름 · 주민등록번호 · 병명이 있어요. 실제 처방전을 올리면 사진이 나라 밖의 AI 서버로 나가요. 기관이 허용하는지 먼저 정해요.
- 서버를 국내(또는 기관이 정한 곳)에 둘지 정해요.
- 쉬운 비밀번호 계정이 없는지, 관리자 페이지 권한이 꼭 필요한 사람에게만 있는지 확인해요.
- 서버 밖에도 백업을 둬요 (위의 "백업"은 서버 안에만 남아요).

---

## 자주 나는 문제

| 증상 | 원인 · 해결 |
|---|---|
| "서버에 연결하지 못했어요" | Git Bash로 빌드했어요 → PowerShell로 다시 빌드. |
| `Configure backend/.env` 오류 | `.env`가 `backend` 폴더에 없거나 값이 비었어요. |
| `port is already allocated` | 다른 프로그램이 그 포트를 쓰고 있어요. 그 프로그램을 끄거나 `compose.yaml`의 포트 앞 숫자를 바꿔요 (바꾼 건 올리지 않기). |
| 화면이 하얗거나 404 | `build/web`이 없어요 → 화면 빌드부터. |
| "로그인이 끝났어요" | 서버를 다시 켰거나 12시간이 지났어요 → 다시 로그인. |
| 비밀번호가 맞는데 DB 오류 | `.env`의 `POSTGRES_PASSWORD`를 DB를 만든 뒤에 바꿨어요 → 원래 값으로 되돌려요. |
| 로그 보기 | `docker compose logs app` / `docker compose logs postgres` |

## 올리면 안 되는 것 (공개 저장소)

| 올라가요 ✅ | 올리지 않아요 ❌ |
|---|---|
| `lib/`, `web/`, `android/`, `ios/`, `test/` | `backend/.env` (비밀번호) |
| `backend/` 서버 코드, `compose*.yaml`, `db-init/`, `.env.example` | `backend/backup/` (DB 백업), `backend/compose.override.yaml` (내 PC 전용) |
| 빌드 스크립트, `README.md`, `SETUP.md` | `build/`, `*.pem` 열쇠, 서버 주소(IP), 실제 사람 이름 · 정보 |

`git add` 전에 `git status`로 한 번 확인해요.

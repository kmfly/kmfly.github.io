#!/bin/sh
# PlexKM 실시간 자막 서버를 NAS 에 설치합니다. 다시 실행하면 새로 바꿉니다. 받아 둔 것과 만든 자막은 그대로 둡니다.
#   curl -fsSL https://kmfly.github.io/subtitle/nas.sh | sudo PW=비밀번호 sh
# 비밀번호는 여기서 새로 정하는 것입니다 (영어나 숫자 4~32자). 이 NAS 의 컨테이너에만 적고 밖으로 보내지 않습니다.
# 하는 일은 plexkm-subtitle 이라는 컨테이너 하나를 만드는 것뿐입니다. 다른 컨테이너와 NAS 설정은 건드리지 않습니다.
# 모두 함수 안에 있습니다: 이 파일을 받다가 끊기면 아무것도 하지 않습니다.

NAME=plexkm-subtitle
VOLUME=plexkm-subtitle_data          # Container Manager 프로젝트로 설치했을 때와 같은 이름
IMAGE=python:3.12-slim
FROM=https://raw.githubusercontent.com/kmfly/kodiskin/master/subtitle/plexkm_subtitle.py
AGAIN="안내 페이지에서 명령을 다시 복사해 통째로 붙여 넣으세요."

say() { printf '%s\n' "$@"; }          # 글 하나가 한 줄
stop() { say "" "설치하지 못했습니다."; for line in "$@"; do say "$line"; done; exit 1; }

# 컨테이너 안에서 켤 때마다 하는 일. 안내 페이지의 설치 글(compose)에 있는 것과 같다
inside() {
cat <<'EOF_IN'
cd /work
case $(uname -m) in x86_64|aarch64) ;; *) echo "이 NAS는 64비트가 아니라서 쓸 수 없습니다."; sleep infinity;; esac
L=/work/lib_$(uname -m)
PINS="faster-whisper==1.2.1 av==18.1.1 ctranslate2==4.9.5 onnxruntime==1.32.0 numpy==2.5.5 tokenizers==0.23.3 huggingface_hub==2.8.0"
until [ -f $L/ready_1 ]; do
  echo "필요한 것을 받습니다. 처음 한 번만, 몇 분 걸립니다."
  rm -rf $L
  pip install -q --root-user-action=ignore --disable-pip-version-check --no-cache-dir --target $L $PINS && touch $L/ready_1 || { echo "받지 못했습니다. 1분 뒤 다시 합니다."; sleep 60; }
done
until python - <<'P' || [ -s plexkm_subtitle.py ]; do echo "1분 뒤 다시 합니다."; sleep 60; done
import ast, os, sys, urllib.request
try:
    new = urllib.request.urlopen(os.environ["PLEXKM_FROM"], timeout=30).read()
    ast.parse(new.decode("utf-8"))
    open("new.py", "wb").write(new)
    os.replace("new.py", "plexkm_subtitle.py")
except Exception as exc:
    print("도우미 파일을 새로 받지 못했습니다:", exc)
    sys.exit(1)
P
export PYTHONPATH=$L
exec python plexkm_subtitle.py --device cpu --data /work/data --name NAS
EOF_IN
}

# 전에 만든 컨테이너의 값 하나. 컨테이너가 없으면 빈 글자
look() { docker inspect -f "$1" "$NAME" 2>/dev/null </dev/null; }

# 시놀로지면 Container Manager(예전 이름 Docker)를 대신 설치하고 켠다. 이미 되면 아무것도 하지 않는다. 안 되면 아래에서 할 일을 알려 준다
ready_docker() {
  PATH=$PATH:/usr/syno/bin; export PATH
  command -v synopkg >/dev/null 2>&1 || return 0
  for pkg in ContainerManager Docker; do
    [ -d "${PKGS:-/var/packages}/$pkg" ] || continue
    docker info >/dev/null 2>&1 </dev/null && return 0
    say "Container Manager 를 켭니다."
    synopkg start "$pkg" >/dev/null 2>&1 </dev/null
    up && return 0
  done
  command -v docker >/dev/null 2>&1 && return 0
  say "Container Manager 를 설치합니다. 몇 분 걸립니다."
  for pkg in ContainerManager Docker; do
    synopkg install_from_server "$pkg" >/dev/null 2>&1 </dev/null
    [ -d "${PKGS:-/var/packages}/$pkg" ] || continue
    synopkg start "$pkg" >/dev/null 2>&1 </dev/null
    up && return 0
  done
  return 0
}

# Docker 가 답할 때까지 1분쯤 기다린다
up() {
  i=0
  while [ $i -lt 20 ]; do
    docker info >/dev/null 2>&1 </dev/null && return 0
    i=$((i + 1)); sleep "${STEP_S:-3}"
  done
  return 1
}

# 이 Docker 에서 스레드가 만들어지나
threads() { docker run --rm $SEC "$IMAGE" python -c 'import threading; t = threading.Thread(target=int); t.start(); t.join()' >/dev/null 2>&1 </dev/null; }

main() {
  LC_ALL=C; export LC_ALL
  PATH=$PATH:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:/var/packages/ContainerManager/target/usr/bin:/var/packages/Docker/target/usr/bin; export PATH
  say "PlexKM 실시간 자막 서버를 설치합니다."

  [ "$(id -u)" = 0 ] || stop "관리자 권한이 필요합니다. 명령에서 sudo 가 빠졌습니다." "$AGAIN"
  case "${PW:-}" in
    "") stop "명령에 비밀번호가 없습니다." "$AGAIN" ;;
    *[!A-Za-z0-9]*) stop "비밀번호에는 영어와 숫자만 쓸 수 있습니다." "$AGAIN" ;;
  esac
  { [ ${#PW} -ge 4 ] && [ ${#PW} -le 32 ]; } || stop "비밀번호는 영어나 숫자로 4자부터 32자까지입니다." "$AGAIN"
  case "$(uname -m)" in
    x86_64|aarch64) ;;
    *) stop "이 NAS는 64비트가 아니라서 쓸 수 없습니다. 윈도우 PC에 설치해 주세요." ;;
  esac
  ready_docker
  command -v docker >/dev/null 2>&1 || stop "Container Manager 가 없습니다." "NAS의 패키지 센터에서 Container Manager(예전 이름 Docker)를 설치한 뒤 같은 명령을 다시 붙여 넣으세요."
  docker info >/dev/null 2>&1 </dev/null || stop "Container Manager 가 꺼져 있습니다." "NAS의 패키지 센터에서 Container Manager 를 [실행]한 뒤 같은 명령을 다시 붙여 넣으세요."

  # 전에 쓰던 자리를 이어 쓴다: 받아 둔 1GB 와 만든 자막이 거기 있다
  had=$(look '{{.Id}}')
  from=$(look '{{range .Mounts}}{{if eq .Destination "/work"}}{{if eq .Type "volume"}}{{.Name}}{{else}}{{.Source}}{{end}}{{end}}{{end}}')
  was=$(look '{{range .Config.Env}}{{println .}}{{end}}' | sed -n 's/^PLEXKM_PASSWORD=//p')
  [ -n "$from" ] || from=$VOLUME

  if [ -z "$had" ] && ! docker volume inspect "$from" >/dev/null 2>&1 </dev/null; then
    root=$(docker info -f '{{.DockerRootDir}}' 2>/dev/null </dev/null)
    free=$(df -Pk "${root:-/}" 2>/dev/null | awk 'NR == 2 { print $4 }')
    case "$free" in
      ""|*[!0-9]*) ;;
      *) [ "$free" -ge 3000000 ] || stop "NAS에 빈자리가 모자랍니다. 3GB가 필요합니다." ;;
    esac
  fi

  # 새것을 다 준비한 다음에 전 것을 내린다. 여기까지 실패하면 전 것이 그대로 돈다
  if ! docker pull "$IMAGE" >/dev/null 2>&1 </dev/null && ! docker image inspect "$IMAGE" >/dev/null 2>&1 </dev/null; then
    stop "인터넷에서 받지 못했습니다. NAS가 인터넷에 연결되어 있는지 보고, 잠시 뒤 같은 명령을 다시 붙여 넣으세요."
  fi
  # 예전 Docker(20.10.9 까지)는 새 이미지가 스레드를 만드는 것을 막는다. 그때만 이 컨테이너 하나의 막는 규칙을 끈다
  SEC=""
  if ! threads; then
    SEC="--security-opt seccomp=unconfined"
    threads || stop "이 NAS의 Docker 가 너무 오래되어 실시간 자막 서버를 켤 수 없습니다." "패키지 센터에서 Docker 를 업데이트한 뒤 같은 명령을 다시 붙여 넣거나, 윈도우 PC에 설치해 주세요."
  fi
  docker rm -f "$NAME-new" >/dev/null 2>&1 </dev/null
  why=$(docker create --name "$NAME-new" --restart unless-stopped --network host --cpu-shares 128 --memory 3g $SEC \
    -e "PLEXKM_PASSWORD=$PW" -e "PLEXKM_FROM=$FROM" -e HF_HUB_DISABLE_TELEMETRY=1 -e PYTHONUNBUFFERED=1 -e PYTHONDONTWRITEBYTECODE=1 \
    -v "$from:/work" "$IMAGE" bash -c "$(inside)" 2>&1 >/dev/null </dev/null) || {
    docker rm -f "$NAME-new" >/dev/null 2>&1 </dev/null
    stop "Container Manager 가 받아 주지 않았습니다:" "$why"
  }
  if [ -n "$had" ]; then
    say "전에 설치한 것을 새것으로 바꿉니다. 만든 자막은 그대로 둡니다."
    docker rm -f "$NAME" >/dev/null 2>&1 </dev/null
  fi
  docker rename "$NAME-new" "$NAME" >/dev/null 2>&1 </dev/null || stop "컨테이너 이름을 바꾸지 못했습니다. 같은 명령을 다시 붙여 넣으세요."
  why=$(docker start "$NAME" 2>&1 >/dev/null </dev/null) || stop "컨테이너를 켜지 못했습니다:" "$why"

  trap 'say "" "설치는 NAS에서 계속됩니다. 몇 분 뒤 PlexKM에서 [실시간 자막 서버 찾기]를 누르세요."; exit 0' INT TERM HUP
  wait_ready
  say "" "준비됐습니다" "PlexKM에서 [실시간 자막 서버 찾기]를 누르세요." "PlexKM에서 넣을 비밀번호: $PW"
  if [ -n "$was" ] && [ "$was" != "$PW" ]; then say "비밀번호가 바뀌었습니다. 전에 연결한 기기에서도 다시 넣어 주세요."; fi
  say "공유기에서 포트를 열지 마세요. 집 안에서만 쓰는 기능입니다."
}

# 컨테이너가 적는 말을 보며 기다린다
wait_ready() {
  began=$(date +%s); told=""; shown=0; fails=0
  while :; do
    log=$(docker logs "$NAME" 2>&1 </dev/null)
    case "$log" in *"준비됐습니다"*) return 0 ;; esac
    case "$log" in *"64비트가 아니라서"*) docker stop "$NAME" >/dev/null 2>&1 </dev/null; stop "이 NAS는 64비트가 아니라서 쓸 수 없습니다. 윈도우 PC에 설치해 주세요." ;; esac
    case "$log" in *"포트 "*" 을 쓸 수 없습니다"*) docker stop "$NAME" >/dev/null 2>&1 </dev/null; stop "다른 프로그램이 8951 포트를 쓰고 있습니다. 전에 다른 이름으로 설치한 실시간 자막 서버가 있으면 끄고 다시 하세요." ;; esac
    again=$(look '{{.RestartCount}}')
    if [ "${again:-0}" -ge 3 ] 2>/dev/null; then
      docker stop "$NAME" >/dev/null 2>&1 </dev/null
      stop "실시간 자막 서버가 자꾸 꺼집니다. 마지막에 남긴 말:" "$(printf '%s\n' "$log" | tail -n 5)"
    fi
    case "$log" in
      *"인식 모델을 준비합니다"*) now=model ;;
      *"필요한 것을 받습니다"*) now=parts ;;
      *) now="" ;;
    esac
    if [ -n "$now" ] && [ "$now" != "$told" ]; then
      told=$now
      if [ "$now" = parts ]; then say "필요한 것을 받습니다. 처음 한 번만, 몇 분 걸립니다."; else say "자막 만드는 모델을 준비합니다. 처음에는 몇 분 걸립니다."; fi
    fi
    n=$(printf '%s\n' "$log" | grep -c "1분 뒤 다시 합니다")
    if [ "$n" -gt "$fails" ]; then fails=$n; say "인터넷에서 받지 못했습니다. 1분 뒤 저절로 다시 합니다."; fi
    gone=$(( ($(date +%s) - began) / 60 ))
    if [ "$gone" -gt "$shown" ]; then shown=$gone; say "준비하고 있습니다 (${gone}분째)"; fi
    if [ "$gone" -ge "${LIMIT_MIN:-40}" ]; then
      say "" "아직 받고 있습니다. 이 창을 닫아도 NAS에서 계속됩니다." "나중에 PlexKM에서 [실시간 자막 서버 찾기]를 누르세요."
      exit 0
    fi
    sleep "${STEP_S:-3}"
  done
}

main "$@"

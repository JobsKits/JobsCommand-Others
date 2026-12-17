#!/bin/zsh
# 脚本自述：
# - 脚本名称：【MacOS】StirlingPDF.command
# - 核心用途：执行“StirlingPDF”对应的自动化任务。
# - 影响范围：可能修改当前项目、用户环境或脚本指定的目标。
# - 运行提示：运行后会先打印内置自述；终端模式按回车确认后继续，按 Ctrl+C 可取消。

# >>> Jobs Homebrew regional downloads >>>
# 仅在已决定下载时查出口。响应只取地区码，不记录 IP。
jobs_brew_region() {
  local region="" trace=""
  trace="$(/usr/bin/curl -q -fsS --proto '=https' --connect-timeout 2 --max-time 3 --max-filesize 4096 \
    https://www.cloudflare.com/cdn-cgi/trace 2>/dev/null)" || trace=""
  region="$(printf '%s\n' "$trace" | LC_ALL=C /usr/bin/awk '/^loc=/{n++; if ($0 ~ /^loc=[A-Z][A-Z]$/) code=substr($0,5)} END{if (n==1) print code}')"
  case "$region" in XX|T1|'') printf '%s\n' unknown ;; *) printf '%s\n' "$region" ;; esac
}

# 保留用户环境和 brew.env 中的源、认证、代理与空值，不转发凭据。
jobs_brew_pinned() {
  local prefix="$1" cfg base="${XDG_CONFIG_HOME:-${HOMEBREW_XDG_CONFIG_HOME:-}}"
  local keys='HOMEBREW_(API_DOMAIN|BOTTLE_DOMAIN|ARTIFACT_DOMAIN(_NO_FALLBACK)?|BREW_GIT_REMOTE|CORE_GIT_REMOTE|NO_INSTALL_FROM_API|CURLRC|CURL_PATH|CURL_SPEED_(TIME|LIMIT)|DOCKER_REGISTRY_(BASIC_AUTH_)?TOKEN|GITHUB_PACKAGES_AUTH)'
  [ -z "${HOMEBREW_API_DOMAIN+x}\
${HOMEBREW_BOTTLE_DOMAIN+x}\
${HOMEBREW_ARTIFACT_DOMAIN+x}\
${HOMEBREW_ARTIFACT_DOMAIN_NO_FALLBACK+x}\
${HOMEBREW_CURLRC+x}\
${HOMEBREW_CURL_PATH+x}\
${HOMEBREW_DOCKER_REGISTRY_TOKEN+x}\
${HOMEBREW_DOCKER_REGISTRY_BASIC_AUTH_TOKEN+x}\
${HOMEBREW_GITHUB_PACKAGES_AUTH+x}\
${HOMEBREW_BREW_GIT_REMOTE+x}\
${HOMEBREW_CORE_GIT_REMOTE+x}\
${HOMEBREW_NO_INSTALL_FROM_API+x}\
${HOMEBREW_CURL_SPEED_TIME+x}\
${HOMEBREW_CURL_SPEED_LIMIT+x}" ] || return 0
  if [ -n "$base" ]; then base="$base/homebrew"; else base="$HOME/.homebrew"; fi
  for cfg in /etc/homebrew/brew.env "$prefix/etc/homebrew/brew.env" "$base/brew.env"; do
    [ -e "$cfg" ] || continue
    [ -r "$cfg" ] || return 0
    /usr/bin/grep -Eiq "^[[:space:]]*(export[[:space:]]+)?($keys|(http|https|all|no)_proxy)[[:space:]]*(=|$)" "$cfg" && return 0
  done
  return 1
}

# 只采信完整的首段与文件类型。探测样本不写入 Homebrew 缓存。
jobs_brew_sample() {
  local url="$1" family="$2" sample="$3" stats magic
  shift 3
  case "$url" in
    https://ghcr.io/v2/homebrew/core/*) set -- -H 'Authorization: Bearer QQ==' ;;
    *) set -- ;;
  esac
  stats="$(/usr/bin/curl -q -fsSL --proto '=https' --proto-redir '=https' "--$family" "$@" \
    --connect-timeout 2 --max-time 4 --range 0-65535 --max-filesize 65536 \
    -D "$sample.headers" -o "$sample" -w '%{http_code} %{size_download} %{speed_download}' "$url" 2>/dev/null)" || return 1
  case "$stats" in '206 65536 '*) ;; *) return 1 ;; esac
  LC_ALL=C /usr/bin/grep -Eiq '^content-range:[[:space:]]*bytes 0-65535/[0-9]+[[:space:]]*$' "$sample.headers" || return 1
  magic="$(/usr/bin/od -An -tx1 -N2 "$sample" | /usr/bin/tr -d '[:space:]')"
  case "$url/$magic" in *.json/7b*|*.json/5b*|*.tar.gz/1f8b|*/blobs/sha256:*/1f8b) ;; *) return 1 ;; esac
  stats="${stats##* }"
  printf '%s\n' "${stats%%.*}"
}

# 从当前 brew 解析的实际包名和摘要构造等价探测。未识别时仅验证 API。
jobs_brew_object() {
  local binary="$1" action="$2" item="" filename="" tag="" blob="" cached
  local cache="${HOMEBREW_CACHE:-$HOME/Library/Caches/Homebrew}"
  shift 2
  for cached in "$cache"/api/internal/packages.*.jws.json; do
    [ -f "$cached" ] || continue
    cached="${cached##*/}"
    case "$cached" in *[!a-zA-Z0-9._-]*) continue ;; esac
    mirror_path="api/internal/$cached"
    direct="https://formulae.brew.sh/$mirror_path"
    break
  done
  case "$action" in install|upgrade|reinstall|fetch) ;; *) return 0 ;; esac
  for item in "$@"; do
    case "$item" in --cask|--build-from-source|-s) return 0 ;; -*) item=""; continue ;; *) break ;; esac
  done
  if [ -z "$item" ] && [ "$action" = upgrade ]; then
    item="$("$binary" outdated --formula --quiet 2>/dev/null | /usr/bin/sed -n '1p')" || return 0
  fi
  item="${item#homebrew/core/}"
  case "$item" in ''|-*|*[!a-zA-Z0-9_.@-]*) return 0 ;; esac
  filename="$("$binary" --cache --formula "$item" 2>/dev/null)" || return 0
  filename="${filename##*/}"
  case "$filename" in *[!a-zA-Z0-9_.@-]*) return 0 ;; *--"$item"--*.bottle*.tar.gz) ;; *) return 0 ;; esac
  filename="${filename#*--}"
  tag="${filename%.bottle*}"
  tag="${tag##*.}"
  [ -x /usr/bin/jq ] || return 0
  blob="$("$binary" info --formula --json=v2 "$item" 2>/dev/null | /usr/bin/jq -er --arg tag "$tag" --arg name "$item" '
    .formulae[0] | select(.tap=="homebrew/core" and .name==$name) | .bottle.stable.files[$tag] |
    select(.sha256 | test("^[a-f0-9]{64}$")) | select(.url==("https://ghcr.io/v2/homebrew/core/"+($name | gsub("@";"/"))+"/blobs/sha256:"+ .sha256)) | .url' 2>/dev/null)" || return 0
  direct="$blob"
  mirror_path="${item//@/%40}-${filename#*--}"
}

# 同一组 IPv4/IPv6 并行试取。仅明确大陆出口时探测境内镜像，重试也遵守地区限制。
jobs_brew_routes() (
  [ -z "${ZSH_VERSION:-}" ] || setopt LOCAL_OPTIONS NO_NOMATCH
  local IFS=" " url=""
  local binary="$1" prefix region group groups root family work speed best=0 pid pids="" n=0
  local mirror_path=api/formula.jws.json direct=https://formulae.brew.sh/api/formula.jws.json
  local tuna=https://mirrors.tuna.tsinghua.edu.cn/homebrew-bottles ustc=https://mirrors.ustc.edu.cn/homebrew-bottles
  export HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_ANALYTICS=1 HOMEBREW_API_AUTO_UPDATE_SECS=86400
  prefix="$("$binary" --prefix 2>/dev/null)" || return 1
  case "$prefix" in /*) ;; *) return 1 ;; esac
  if jobs_brew_pinned "$prefix"; then printf '%s\n' pinned; return 0; fi
  for url in "$@"; do
    case "$url" in
      "$binary"|homebrew/core/*|homebrew/cask/*) ;;
      */*|--dry-run|--help) printf '%s\n' pinned; return 0 ;;
    esac
  done
  region="${JOBS_DOWNLOAD_REGION:-$(jobs_brew_region)}"
  groups=direct
  case "$region" in
    CN|cn)
      groups="mirror direct"
      [ -z "${JOBS_BREW_AVOID:-}" ] && [ "${JOBS_BREW_RETRY_ROUND:-1}" = 1 ] || groups=all ;;
  esac
  jobs_brew_object "$@" || return 1
  work="$(/usr/bin/mktemp -d "${TMPDIR:-/tmp}/jobs-brew-probe.XXXXXXXX")" || return 1
  trap '/bin/rm -f -- "$work"/probe*; /bin/rmdir "$work" 2>/dev/null || :' EXIT
  trap 'exit 130' INT
  trap 'exit 143' TERM
  printf 'Homebrew 出口 %s，探测 %s\n' "$region" "$mirror_path" >&2
  : > "$work/probe0.ok" || return 1
  for group in $(printf '%s\n' "$groups"); do
    pids=""
    for root in official "$tuna" "$ustc"; do
      case "$group/$root" in direct/https:*|mirror/official) continue ;; esac
      [ "$groups" = direct ] || [ "$root" != "${JOBS_BREW_AVOID:-}" ] || continue
      url="$root/$mirror_path"
      [ "$root" != official ] || url="$direct"
      for family in ipv4 ipv6; do
        n=$((n+1))
        (
          speed="$(jobs_brew_sample "$url" "$family" "$work/probe$n")" || exit 0
          case "$speed" in ''|*[!0-9]*|0) exit 0 ;; esac
          printf '%s %s %s\n' "$speed" "$root" "$family" > "$work/probe$n.ok"
        ) &
        pids="$pids $!"
      done
    done
    for pid in $(printf '%s\n' "$pids"); do wait "$pid" || :; done
    best="$(/usr/bin/awk '($1>m){m=$1} END{printf "%.0f",m+0}' "$work"/probe*.ok 2>/dev/null)" || best=0
    [ "$best" -lt 131072 ] || break
    [ "$group" != mirror ] || printf 'Homebrew 首选线路不可用或低于 128 KiB/s，检测备用源。\n' >&2
  done
  [ "$best" -gt 0 ] || return 1
  LC_ALL=C /usr/bin/sort -nr "$work"/probe*.ok
)
# 下载配置仅在这次调用有效。原执行器留在当前 Shell，保留停止标记和安装归属。
jobs_brew_via_route() {
  local jobs_routes="" jobs_family="" jobs_source="" jobs_bps="" jobs_rc="" jobs_result=0
  local jobs_round="${JOBS_BREW_RETRY_ROUND:-1}" jobs_limit=32768 jobs_seconds=25
  local -a jobs_invocation
  jobs_invocation=("$@")
  while [ "$#" -gt 0 ]; do
    case "${1##*/}" in brew) break ;; esac
    shift
  done
  case "${2:-}" in
    update|upgrade|install|fetch|reinstall)
      jobs_routes="$(jobs_brew_routes "$@")" || {
        jobs_result=$?
        case "$jobs_result" in 129|130|143) return "$jobs_result" ;; esac
        printf '%s\n' 'Homebrew 未取得有效样本，沿用原下载配置。' >&2
      }
      ;;
  esac
  if [ -z "$jobs_routes" ] || [ "$jobs_routes" = pinned ]; then
    "${jobs_invocation[@]}"
    return $?
  fi
  case "$jobs_round" in ''|*[!0-9]*) jobs_round=1 ;; esac
  if [ "$jobs_round" -ge 3 ] && [ "$((jobs_round%3))" -eq 0 ]; then
    printf '%s\n' 'Homebrew 本轮使用原下载路径和默认速度限制。' >&2
    "${jobs_invocation[@]}"
    return $?
  fi
  if [ "$jobs_round" -gt 1 ]; then
    jobs_limit=8192
    jobs_seconds=45
    case "$jobs_routes" in *$'\n'*) jobs_routes="${jobs_routes#*$'\n'}" ;; esac
  fi
  IFS=' ' read -r jobs_bps jobs_source jobs_family <<< "${jobs_routes%%$'\n'*}"
  case "$jobs_source" in
    https://mirrors.*)
      local -x HOMEBREW_API_DOMAIN="$jobs_source/api"
      case " $* " in *' --cask '*|*' update '*) ;; *) local -x HOMEBREW_BOTTLE_DOMAIN="$jobs_source" ;; esac
      ;;
  esac
  printf 'Homebrew %s → %s (%s, %s KiB/s)\n' "$2" "$jobs_source" "$jobs_family" "$((jobs_bps/1024))" >&2
  jobs_rc="$(/usr/bin/mktemp "${TMPDIR:-/tmp}/jobs-brew-curl.XXXXXXXX")" || return 1
  if ! printf '%s\n' "--$jobs_family" '--connect-timeout 10' "--speed-time $jobs_seconds" "--speed-limit $jobs_limit" > "$jobs_rc"; then
    /bin/rm -f -- "$jobs_rc"
    return 1
  fi
  local -x HOMEBREW_CURLRC="$jobs_rc"
  "${jobs_invocation[@]}" || jobs_result=$?
  /bin/rm -f -- "$jobs_rc"
  return "$jobs_result"
}
# 镜像安装器只在与独立官方内容逐字节一致后交给原安装路径。
jobs_brew_installer() (
  local download_status=0 dir official=https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh region
  dir="$(/usr/bin/mktemp -d "${TMPDIR:-/tmp}/jobs-installer.XXXXXXXX")" || return 1
  trap '/bin/rm -f -- "$dir/main" "$dir/mirror"; /bin/rmdir "$dir" 2>/dev/null || :' EXIT
  trap 'exit 130' INT
  trap 'exit 143' TERM
  region="${JOBS_DOWNLOAD_REGION:-$(jobs_brew_region)}"
  set -- -q -fsSL --proto '=https' --proto-redir '=https' --connect-timeout 5 --max-time 15 --speed-limit 8192 --speed-time 6
  [ "$region" != cn ] || region=CN
  if [ "$region" != CN ]; then
    /usr/bin/curl "$@" "$official" -o "$dir/main" || {
      download_status=$?
      case "$download_status" in 129|130|143) return "$download_status" ;; esac
      /bin/rm -f -- "$dir/main"
    }
    if [ "$download_status" -eq 0 ] && [ ! -s "$dir/main" ]; then
      printf '%s\n' 'Homebrew 官方安装器响应为空，内容校验失败，未执行安装。' >&2
      return 65
    fi
  fi
  if [ ! -s "$dir/main" ]; then
    if [ "$region" = CN ]; then
      /usr/bin/curl "$@" https://mirrors.ustc.edu.cn/misc/brew-install.sh -o "$dir/mirror" || {
        download_status=$?
        case "$download_status" in 129|130|143) return "$download_status" ;; esac
        /bin/rm -f -- "$dir/mirror"
      }
    fi
    /usr/bin/curl "$@" -H 'Accept: application/vnd.github.raw+json' 'https://api.github.com/repos/Homebrew/install/contents/install.sh?ref=HEAD' -o "$dir/main" || {
      download_status=$?
      case "$download_status" in 129|130|143) return "$download_status" ;; esac
      /usr/bin/curl "$@" "$official" -o "$dir/main" || return $?
    }
    if [ -s "$dir/mirror" ] && /usr/bin/cmp -s "$dir/main" "$dir/mirror"; then
      /bin/mv "$dir/mirror" "$dir/main" || return 1
      printf '%s\n' 'Homebrew 中科大安装器已通过官方内容核对。' >&2
    fi
  fi
  if [ "$(/usr/bin/head -1 "$dir/main")" != '#!/bin/bash' ] || ! /bin/bash -n "$dir/main"; then
    printf '%s\n' 'Homebrew 官方安装器内容校验失败，未执行安装。' >&2
    return 65
  fi
  /bin/cat "$dir/main"
)
# 官方元数据只用于锁定标签。镜像只取对应对象，暂存仓的 origin 保持不变。
jobs_brew_release_route() {
  local version="$1" round="$2" revision="" region="" mirror=""
  [ -x /usr/bin/jq ] || return 0
  jobs_brew_pinned "${HOMEBREW_PREFIX:-/usr/local}" && return 0
  region="${JOBS_DOWNLOAD_REGION:-$(jobs_brew_region)}"
  case "$region" in CN|cn) ;; *) return 0 ;; esac
  case "$((round%3))" in
    1) mirror=https://mirrors.tuna.tsinghua.edu.cn/git/homebrew/brew.git ;;
    2) mirror=https://mirrors.ustc.edu.cn/brew.git ;;
    *) return 0 ;;
  esac
  revision="$(/usr/bin/curl -q -fsS --max-time 5 --max-filesize 16384 "https://api.github.com/repos/Homebrew/brew/git/ref/tags/$version" 2>/dev/null |
    /usr/bin/jq -er --arg tag "$version" 'select(.ref=="refs/tags/"+$tag) | .object.sha | select(test("^[0-9a-f]{40}$"))' 2>/dev/null)" || return 0
  release_remote="$mirror"
  release_ref="$revision"
}
# <<< Jobs Homebrew regional downloads <<<

# >>> Jobs terminal style protection v1 >>>
# 临时保护当前终端配色，业务进程自行管理原有退出清理。
jobs_terminal_style_run() {
    # 无法可靠保存原色时，沿用脚本已有的纯文本约定。
    jobs_terminal_style_plain() {
        PLAIN_OUTPUT=1
        NO_COLOR=1
        FORCE_COLOR=0
        CLICOLOR=0
        ANSI_COLORS_DISABLED=1
        npm_config_color=false
        export PLAIN_OUTPUT NO_COLOR FORCE_COLOR CLICOLOR ANSI_COLORS_DISABLED npm_config_color
        if "$@"; then
            jobs_style_exit_status=0
        else
            jobs_style_exit_status=$?
        fi
        exit "$jobs_style_exit_status"
    }
    if [ ! -t 0 ] || [ ! -t 1 ] || [ -z "${TERM:-}" ] ||
       [ "${TERM:-}" = dumb ] || [ "${NO_COLOR+x}" = x ] ||
       [ "${PLAIN_OUTPUT:-0}" = 1 ] || [ "${IS_SOURCETREE_RUNTIME:-0}" = 1 ] ||
       env | LC_ALL=C grep -qiE '^(SOURCETREE|SOURCE_TREE)'; then
        if "$@"; then
            jobs_style_exit_status=0
        else
            jobs_style_exit_status=$?
        fi
        exit "$jobs_style_exit_status"
    fi
    if [ -n "${TMUX:-}${STY:-}" ]; then
        jobs_terminal_style_plain "$@"
    fi
    jobs_style_tty=$(tty 2>/dev/null) || jobs_terminal_style_plain "$@"
    if ! ps -o pgid= -o tpgid= -p "$$" 2>/dev/null |
         LC_ALL=C awk 'NF == 2 && $1 == $2 && $1 > 0 { foreground = 1 } END { exit !foreground }'; then
        jobs_terminal_style_plain "$@"
    fi
    case ${JOBS_TERMINAL_STYLE_OWNER:-} in
        ''|*[!0-9]*) ;;
        *)
            if [ "${JOBS_TERMINAL_STYLE_TTY:-}" = "$jobs_style_tty" ] &&
               kill -0 "$JOBS_TERMINAL_STYLE_OWNER" 2>/dev/null; then
                if "$@"; then
                    jobs_style_exit_status=0
                else
                    jobs_style_exit_status=$?
                fi
                exit "$jobs_style_exit_status"
            fi
            ;;
    esac
    jobs_style_stty=$(stty -g 2>/dev/null < /dev/tty) || jobs_terminal_style_plain "$@"
    jobs_style_saved=''
    jobs_style_saved_rows=''
    jobs_style_original_rows=''
    jobs_style_applied_rows=''
    jobs_style_changed=0
    jobs_style_applied_complete=0
    jobs_style_query_active=0
    jobs_style_recovery=''
    jobs_style_exit_status=0
    jobs_style_esc=$(printf '\033')
    jobs_style_bel=$(printf '\007')
    # 完整颜色帧有界重发；设置核验与退出恢复容忍帧外回车和明确方向键。
    jobs_terminal_style_query() {
        jobs_style_query_key=$1
        jobs_style_reply=''
        jobs_style_query_buffer=''
        jobs_style_query_target_reply=''
        jobs_style_query_target_normalized=''
        jobs_style_query_target_rgb=''
        jobs_style_query_st="${jobs_style_esc}\\"
        jobs_style_query_stale_count=0
        jobs_style_query_phase=${2:-strict}
        jobs_style_query_cr=$(printf '\r')
        jobs_style_query_lf=$(printf '\n.')
        jobs_style_query_lf=${jobs_style_query_lf%.}
        jobs_style_query_failure='未收到目标颜色的完整答复（最多 3 次查询，每次约 2 秒）'
        for jobs_style_query_round in 1 2 3; do
            printf '\033]%s;?\007' "$jobs_style_query_key" > /dev/tty || {
                jobs_style_query_failure='无法向原终端发送配色查询'
                return 1
            }
            for jobs_style_attempt in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do
                # 哨兵保留末尾换行，不能把只有回车的键盘输入误当成无答复。
                jobs_style_piece=$(dd bs=256 count=1 2>/dev/null < /dev/tty; printf '.')
                jobs_style_piece=${jobs_style_piece%.}
                jobs_style_query_buffer=$jobs_style_query_buffer$jobs_style_piece
                while [ -n "$jobs_style_query_buffer" ]; do
                    # 设置核验与退出恢复阶段允许帧外的明确控制键，普通文字仍然失败。
                    if [ "$jobs_style_query_phase" = cleanup ] || [ "$jobs_style_query_phase" = applied ]; then
                        jobs_style_query_control_sequence=''
                        jobs_style_query_control_partial=0
                        case $jobs_style_query_buffer in
                            "$jobs_style_query_cr"*) jobs_style_query_control_sequence=$jobs_style_query_cr ;;
                            "$jobs_style_query_lf"*) jobs_style_query_control_sequence=$jobs_style_query_lf ;;
                        esac
                        if [ -z "$jobs_style_query_control_sequence" ]; then
                            for jobs_style_query_direction in A B C D; do
                                for jobs_style_query_control_candidate in \
                                    "${jobs_style_esc}[${jobs_style_query_direction}" \
                                    "${jobs_style_esc}O${jobs_style_query_direction}" \
                                    "${jobs_style_esc}[1;2${jobs_style_query_direction}" \
                                    "${jobs_style_esc}[1;3${jobs_style_query_direction}" \
                                    "${jobs_style_esc}[1;4${jobs_style_query_direction}" \
                                    "${jobs_style_esc}[1;5${jobs_style_query_direction}" \
                                    "${jobs_style_esc}[1;6${jobs_style_query_direction}" \
                                    "${jobs_style_esc}[1;7${jobs_style_query_direction}" \
                                    "${jobs_style_esc}[1;8${jobs_style_query_direction}"; do
                                    case $jobs_style_query_buffer in
                                        "$jobs_style_query_control_candidate"*)
                                            jobs_style_query_control_sequence=$jobs_style_query_control_candidate
                                            break 2
                                            ;;
                                    esac
                                    case $jobs_style_query_control_candidate in
                                        "$jobs_style_query_buffer"*) jobs_style_query_control_partial=1 ;;
                                    esac
                                done
                            done
                        fi
                        if [ -n "$jobs_style_query_control_sequence" ]; then
                            jobs_style_phase_control_keys=$(( ${jobs_style_phase_control_keys:-0} + 1 ))
                            if [ "$jobs_style_phase_control_keys" -gt 64 ]; then
                                jobs_style_query_failure='本阶段已识别控制键超过 64 个，已停止自动恢复'
                                return 1
                            fi
                            jobs_style_query_buffer=${jobs_style_query_buffer#"$jobs_style_query_control_sequence"}
                            continue
                        fi
                        if [ "$jobs_style_query_control_partial" = 1 ]; then
                            break
                        fi
                    fi
                    case $jobs_style_query_buffer in
                        "$jobs_style_esc"|"$jobs_style_esc]") break ;;
                        "$jobs_style_esc]"*) ;;
                        *) jobs_style_query_failure='收到非配色查询输入，已停止读取'; return 1 ;;
                    esac
                    jobs_style_query_head=''
                    jobs_style_query_terminator=''
                    case $jobs_style_query_buffer in
                        *"$jobs_style_bel"*)
                            jobs_style_query_head=${jobs_style_query_buffer%%"$jobs_style_bel"*}
                            jobs_style_query_terminator=$jobs_style_bel
                            ;;
                    esac
                    case $jobs_style_query_buffer in
                        *"$jobs_style_query_st"*)
                            jobs_style_query_st_head=${jobs_style_query_buffer%%"$jobs_style_query_st"*}
                            if [ -z "$jobs_style_query_terminator" ] ||
                               [ "${#jobs_style_query_st_head}" -lt "${#jobs_style_query_head}" ]; then
                                jobs_style_query_head=$jobs_style_query_st_head
                                jobs_style_query_terminator=$jobs_style_query_st
                            fi
                            ;;
                    esac
                    [ -n "$jobs_style_query_terminator" ] || break
                    jobs_style_query_frame=$jobs_style_query_head$jobs_style_query_terminator
                    jobs_style_query_buffer=${jobs_style_query_buffer#"$jobs_style_query_frame"}
                    jobs_style_query_body=${jobs_style_query_head#"$jobs_style_esc]"}
                    case $jobs_style_query_body in
                        *';rgb:'*) ;;
                        *) jobs_style_query_failure='配色答复格式或 RGB 数据无效'; return 1 ;;
                    esac
                    jobs_style_query_frame_key=${jobs_style_query_body%%';rgb:'*}
                    case $jobs_style_query_frame_key in
                        10|11|12|'4;'[0-9]|'4;1'[0-5]) ;;
                        *) jobs_style_query_failure='收到不属于本次颜色协议的答复'; return 1 ;;
                    esac
                    jobs_style_query_frame_rgb=${jobs_style_query_body#"$jobs_style_query_frame_key;rgb:"}
                    jobs_style_query_frame_normalized=$(printf '%s\n' "$jobs_style_query_frame_rgb" | LC_ALL=C awk -F/ '
                        BEGIN { valid = 1 }
                        NR != 1 || NF != 3 { valid = 0; exit }
                        {
                            for (i = 1; i <= 3; i++) {
                                h = tolower($i)
                                if (length(h) < 1 || length(h) > 4 || h ~ /[^0-9a-f]/) {
                                    valid = 0
                                    exit
                                }
                                n = 0
                                for (j = 1; j <= length(h); j++) n = n * 16 + index("0123456789abcdef", substr(h, j, 1)) - 1
                                value[i] = int(n * 65535 / (16 ^ length(h) - 1) + 0.5)
                            }
                        }
                        END {
                            if (!valid || NR != 1) exit 1
                            printf "%d/%d/%d", value[1], value[2], value[3]
                        }
                    ')
                    if [ -z "$jobs_style_query_frame_normalized" ]; then
                        jobs_style_query_failure='配色答复格式或 RGB 数据无效'
                        return 1
                    fi
                    if [ "$jobs_style_query_frame_key" = "$jobs_style_query_key" ]; then
                        if [ -n "$jobs_style_query_target_reply" ] &&
                           [ "$jobs_style_query_target_normalized" != "$jobs_style_query_frame_normalized" ]; then
                            jobs_style_query_failure='同一颜色的重复答复不一致，已停止自动恢复'
                            return 1
                        fi
                        jobs_style_query_target_reply=$jobs_style_query_frame
                        jobs_style_query_target_normalized=$jobs_style_query_frame_normalized
                        jobs_style_query_target_rgb=$jobs_style_query_frame_rgb
                    else
                        jobs_style_query_stale_count=$((jobs_style_query_stale_count + 1))
                        if [ "$jobs_style_query_stale_count" -gt 128 ]; then
                            jobs_style_query_failure='收到过多旧颜色答复，已停止读取'
                            return 1
                        fi
                    fi
                done
                if [ -n "$jobs_style_query_target_reply" ] && [ -z "$jobs_style_query_buffer" ]; then
                    jobs_style_reply=$jobs_style_query_target_reply
                    jobs_style_normalized=$jobs_style_query_target_normalized
                    jobs_style_rgb=$jobs_style_query_target_rgb
                    return 0
                fi
            done
            # 残缺帧不能通过重发拼成另一个答复，更不能被当成键盘空输入。
            if [ -n "$jobs_style_query_buffer" ]; then
                jobs_style_query_failure='配色答复帧不完整，已停止自动恢复'
                return 1
            fi
        done
        return 1
    }
    # 查询可用不代表终端允许改色，按目标值核对实际生效结果。
    jobs_terminal_style_accepts_target() {
        jobs_style_requested_hex=''
        case $1 in
            10|12) jobs_style_requested_hex=ffffff ;;
            11) jobs_style_requested_hex=000000 ;;
            '4;'*)
                jobs_style_requested_index=0
                for jobs_style_requested_color in 000000 ff5f56 5fd787 ffd75f 5fafff d787ff 5fd7ff eeeeee 9e9e9e ff8787 87ffaf ffff87 87bfff ffafff afffff ffffff; do
                    if [ "4;$jobs_style_requested_index" = "$1" ]; then
                        jobs_style_requested_hex=$jobs_style_requested_color
                        break
                    fi
                    jobs_style_requested_index=$((jobs_style_requested_index + 1))
                done
                ;;
        esac
        [ -n "$jobs_style_requested_hex" ] || return 1
        printf '%s|%s\n' "$jobs_style_normalized" "$jobs_style_requested_hex" | LC_ALL=C awk -F'|' '
            function hexbyte(h) {
                return (index("0123456789abcdef", substr(h, 1, 1)) - 1) * 16 + index("0123456789abcdef", substr(h, 2, 1)) - 1
            }
            {
                if (split($1, actual, "/") != 3 || length($2) != 6) exit 1
                for (i = 1; i <= 3; i++) {
                    difference = actual[i] - hexbyte(substr($2, i * 2 - 1, 2)) * 257
                    if (difference < -255 || difference > 255) exit 1
                }
            }
        '
    }
    # 核验中断时重新读取当前值，只撤回仍等于本轮目标值的颜色。
    jobs_terminal_style_rollback() {
        jobs_style_rollback_issue='无法读取或设置原终端输入模式'
        jobs_style_rollback_safe=''
        jobs_style_rollback_conflicts=''
        jobs_style_phase_control_keys=0
        jobs_style_stty=$(stty -g 2>/dev/null < /dev/tty) || jobs_style_stty=''
        if [ -n "$jobs_style_stty" ] && stty -echo -icanon min 0 time 1 2>/dev/null < /dev/tty; then
            jobs_style_query_active=1
            jobs_style_rollback_ok=1
            while IFS='|' read -r jobs_style_key jobs_style_original_normalized jobs_style_original; do
                [ -n "$jobs_style_key" ] || continue
                if ! jobs_terminal_style_query "$jobs_style_key" cleanup; then
                    jobs_style_rollback_ok=0
                    jobs_style_rollback_issue="回退颜色项 $jobs_style_key：$jobs_style_query_failure"
                    break
                fi
                if [ "$jobs_style_normalized" = "$jobs_style_original_normalized" ]; then
                    continue
                elif jobs_terminal_style_accepts_target "$jobs_style_key"; then
                    jobs_style_rollback_safe=$jobs_style_rollback_safe$jobs_style_original
                else
                    jobs_style_rollback_conflicts="$jobs_style_rollback_conflicts $jobs_style_key"
                fi
            done <<JOBS_STYLE_ROLLBACK
$jobs_style_original_rows
JOBS_STYLE_ROLLBACK
            stty "$jobs_style_stty" 2>/dev/null < /dev/tty || { jobs_style_rollback_ok=0; jobs_style_rollback_issue='无法恢复原终端输入模式'; }
            jobs_style_query_active=0
            if [ "$jobs_style_rollback_ok" = 1 ] && printf '%s\033[0m' "$jobs_style_rollback_safe" > /dev/tty; then
                if [ -z "$jobs_style_rollback_conflicts" ]; then
                    rm -f "$jobs_style_recovery"
                    rmdir "${jobs_style_recovery%/*}" 2>/dev/null || :
                    return 0
                fi
                printf '检测到运行期间的配色变更，已保留这些项：%s\n' "$jobs_style_rollback_conflicts" >&2
                jobs_style_rollback_issue="核验中断后检测到其它配色变更：$jobs_style_rollback_conflicts"
            fi
        fi
        printf '终端配色未能安全自动恢复（%s）；确认覆盖当前配色后可运行：sh "%s"\n' "$jobs_style_rollback_issue" "$jobs_style_recovery" >&2
        return 1
    }
    # 检测到后续改色时只恢复仍由本次保护持有的项，保留独立恢复入口。
    jobs_terminal_style_cleanup() {
        jobs_style_result=$1
        trap '' HUP INT TERM
        if [ "$jobs_style_query_active" = 1 ]; then
            stty "$jobs_style_stty" 2>/dev/null < /dev/tty || :
            jobs_style_query_active=0
        fi
        if [ "$jobs_style_changed" = 1 ] && [ "$jobs_style_applied_complete" != 1 ]; then
            if jobs_terminal_style_rollback; then
                jobs_style_changed=0
            else
                [ "$jobs_style_result" -ne 0 ] || jobs_style_result=1
            fi
            if [ "${2:-}" = continue ]; then
                jobs_style_cleanup_status=$jobs_style_result
                return 0
            fi
            exit "$jobs_style_result"
        fi
        if [ "$jobs_style_changed" = 1 ]; then
            jobs_style_cleanup_ok=0
            jobs_style_cleanup_issue='无法读取或设置原终端输入模式，或临时配色未完成核验'
            jobs_style_conflicts=''
            jobs_style_restore_safe=''
            jobs_style_phase_control_keys=0
            if [ "$jobs_style_applied_complete" = 1 ]; then
                jobs_style_stty=$(stty -g 2>/dev/null < /dev/tty) || jobs_style_stty=''
                if [ -n "$jobs_style_stty" ] && stty -echo -icanon min 0 time 1 2>/dev/null < /dev/tty; then
                    jobs_style_query_active=1
                    jobs_style_cleanup_ok=1
                    while IFS='|' read -r jobs_style_key jobs_style_expected jobs_style_original; do
                        [ -n "$jobs_style_key" ] || continue
                        if ! jobs_terminal_style_query "$jobs_style_key" cleanup; then
                            jobs_style_cleanup_ok=0
                            jobs_style_cleanup_issue="颜色项 $jobs_style_key：$jobs_style_query_failure"
                            break
                        fi
                        if [ "$jobs_style_normalized" = "$jobs_style_expected" ]; then
                            jobs_style_restore_safe=$jobs_style_restore_safe$jobs_style_original
                        else
                            jobs_style_conflicts="$jobs_style_conflicts $jobs_style_key"
                        fi
                    done <<JOBS_STYLE_APPLIED
$jobs_style_applied_rows
JOBS_STYLE_APPLIED
                    stty "$jobs_style_stty" 2>/dev/null < /dev/tty || { jobs_style_cleanup_ok=0; jobs_style_cleanup_issue='无法恢复原终端输入模式'; }
                    jobs_style_query_active=0
                fi
            fi
            if [ "$jobs_style_cleanup_ok" = 1 ] && printf '%s\033[0m' "$jobs_style_restore_safe" > /dev/tty; then
                if [ -z "$jobs_style_conflicts" ]; then
                    rm -f "$jobs_style_recovery"
                    rmdir "${jobs_style_recovery%/*}" 2>/dev/null || :
                else
                    printf '检测到运行期间的配色变更，已保留这些项：%s\n' "$jobs_style_conflicts" >&2
                    printf '确认要覆盖后续改色时才使用恢复入口：sh "%s"\n' "$jobs_style_recovery" >&2
                    [ "$jobs_style_result" -ne 0 ] || jobs_style_result=1
                fi
            else
                printf '终端配色未能安全自动恢复（%s）；确认覆盖当前配色后可运行：sh "%s"\n' "$jobs_style_cleanup_issue" "$jobs_style_recovery" >&2
                [ "$jobs_style_result" -ne 0 ] || jobs_style_result=1
            fi
        fi
        if [ "${2:-}" = continue ]; then
            jobs_style_cleanup_status=$jobs_style_result
            return 0
        fi
        exit "$jobs_style_result"
    }
    trap 'jobs_terminal_style_cleanup "$jobs_style_exit_status"' 0
    trap 'jobs_style_exit_status=129; jobs_terminal_style_cleanup 129 continue; jobs_style_changed=0; exit 129' HUP
    trap 'jobs_style_exit_status=130; jobs_terminal_style_cleanup 130 continue; jobs_style_changed=0; exit 130' INT
    trap 'jobs_style_exit_status=143; jobs_terminal_style_cleanup 143 continue; jobs_style_changed=0; exit 143' TERM
    if ! stty -echo -icanon min 0 time 1 2>/dev/null < /dev/tty; then
        jobs_terminal_style_plain "$@"
    fi
    jobs_style_query_active=1
    jobs_style_probe_ok=1
    for jobs_style_key in 10 11 12 '4;0' '4;1' '4;2' '4;3' '4;4' '4;5' '4;6' '4;7' '4;8' '4;9' '4;10' '4;11' '4;12' '4;13' '4;14' '4;15'; do
        if ! jobs_terminal_style_query "$jobs_style_key"; then
            jobs_style_probe_ok=0
            break
        fi
        jobs_style_saved=$jobs_style_saved$jobs_style_reply
        jobs_style_original_rows="$jobs_style_original_rows$jobs_style_key|$jobs_style_normalized|$jobs_style_reply
"
        jobs_style_saved_rows="$jobs_style_saved_rows$jobs_style_key|$jobs_style_reply
"
    done
    stty "$jobs_style_stty" 2>/dev/null < /dev/tty || { jobs_style_exit_status=1; exit 1; }
    jobs_style_query_active=0
    if [ "$jobs_style_probe_ok" != 1 ]; then
        printf '%s\n' '终端不支持完整配色保存，或启动时收到其它输入；保留原配色并使用纯文本。' >&2
        jobs_terminal_style_plain "$@"
    fi
    jobs_style_recovery_dir=$(umask 077; mktemp -d "${TMPDIR:-/tmp}/jobs-terminal-style.XXXXXX") || jobs_terminal_style_plain "$@"
    jobs_style_recovery=$jobs_style_recovery_dir/restore.sh
    if ! (umask 077; {
        printf '#!/bin/sh\n'
        printf '[ -t 0 ] && [ "$(tty)" = '\''%s'\'' ] || { printf '\''请在原终端运行恢复入口。\\n'\'' >&2; exit 1; }\n' "$jobs_style_tty"
        printf 'printf '\''本操作会覆盖此终端当前配色。确认恢复脚本启动前的配色，请输入 YES：'\'' >&2\n'
        printf 'IFS= read -r jobs_restore_choice\n[ "$jobs_restore_choice" = YES ] || exit 1\n'
        printf 'printf '\''%%s\\033[0m'\'' '\''%s'\'' > /dev/tty\n' "$jobs_style_saved"
    } > "$jobs_style_recovery"); then
        printf '%s\n' '无法保存终端配色恢复入口；保留原配色并使用纯文本。' >&2
        jobs_terminal_style_plain "$@"
    fi
    printf '正在准备本次终端临时配色；强退后恢复入口：sh "%s"\n' "$jobs_style_recovery" >&2
    jobs_style_changed=1
    printf '\033]10;#ffffff\007\033]11;#000000\007\033]12;#ffffff\007' > /dev/tty
    jobs_style_index=0
    for jobs_style_color in 000000 ff5f56 5fd787 ffd75f 5fafff d787ff 5fd7ff eeeeee 9e9e9e ff8787 87ffaf ffff87 87bfff ffafff afffff ffffff; do
        printf '\033]4;%s;#%s\007' "$jobs_style_index" "$jobs_style_color" > /dev/tty
        jobs_style_index=$((jobs_style_index + 1))
    done
    printf '\033[0m' > /dev/tty
    jobs_style_stty=$(stty -g 2>/dev/null < /dev/tty) || { jobs_style_exit_status=1; exit 1; }
    stty -echo -icanon min 0 time 1 2>/dev/null < /dev/tty || { jobs_style_exit_status=1; exit 1; }
    jobs_style_query_active=1
    jobs_style_probe_ok=1
    jobs_style_targets_ok=1
    jobs_style_phase_control_keys=0
    while IFS='|' read -r jobs_style_key jobs_style_original; do
        [ -n "$jobs_style_key" ] || continue
        if ! jobs_terminal_style_query "$jobs_style_key" applied; then
            jobs_style_probe_ok=0
            break
        fi
        jobs_style_applied_rows="$jobs_style_applied_rows$jobs_style_key|$jobs_style_normalized|$jobs_style_original
"
        if ! jobs_terminal_style_accepts_target "$jobs_style_key"; then
            jobs_style_targets_ok=0
        fi
    done <<JOBS_STYLE_ORIGINAL
$jobs_style_saved_rows
JOBS_STYLE_ORIGINAL
    stty "$jobs_style_stty" 2>/dev/null < /dev/tty || { jobs_style_exit_status=1; exit 1; }
    jobs_style_query_active=0
    if [ "$jobs_style_probe_ok" != 1 ]; then
        printf '临时配色核验失败（颜色项 %s：%s），正在核对原色恢复。\n' "$jobs_style_key" "$jobs_style_query_failure" >&2
        jobs_terminal_style_cleanup 0 continue
        jobs_style_changed=0
        if [ "$jobs_style_cleanup_status" != 0 ]; then
            jobs_style_exit_status=1
            exit 1
        fi
        trap 'jobs_style_exit_status=129; jobs_terminal_style_cleanup 129 continue; jobs_style_changed=0; exit 129' HUP
        trap 'jobs_style_exit_status=130; jobs_terminal_style_cleanup 130 continue; jobs_style_changed=0; exit 130' INT
        trap 'jobs_style_exit_status=143; jobs_terminal_style_cleanup 143 continue; jobs_style_changed=0; exit 143' TERM
        printf '%s\n' '已恢复原配色并使用纯文本。' >&2
        jobs_terminal_style_plain "$@"
    fi
    if [ "$jobs_style_targets_ok" != 1 ]; then
        jobs_terminal_style_cleanup 0 continue
        jobs_style_changed=0
        if [ "$jobs_style_cleanup_status" != 0 ]; then
            jobs_style_exit_status=1
            exit 1
        fi
        trap 'jobs_style_exit_status=129; jobs_terminal_style_cleanup 129 continue; jobs_style_changed=0; exit 129' HUP
        trap 'jobs_style_exit_status=130; jobs_terminal_style_cleanup 130 continue; jobs_style_changed=0; exit 130' INT
        trap 'jobs_style_exit_status=143; jobs_terminal_style_cleanup 143 continue; jobs_style_changed=0; exit 143' TERM
        printf '%s\n' '终端未接受本次配色，已恢复原配色并使用纯文本。' >&2
        jobs_terminal_style_plain "$@"
    fi
    jobs_style_applied_complete=1
    printf '%s\n' '本次终端已临时使用黑底白字。' >&2
    JOBS_TERMINAL_STYLE_TTY=$jobs_style_tty
    JOBS_TERMINAL_STYLE_OWNER=$$
    export JOBS_TERMINAL_STYLE_TTY JOBS_TERMINAL_STYLE_OWNER
    if "$@"; then
        jobs_style_exit_status=0
    else
        jobs_style_exit_status=$?
    fi
    exit "$jobs_style_exit_status"
}
# 仅监督直接执行的入口；被 source 时不切换配色、不重新执行业务。
jobs_terminal_style_bootstrap() {
    jobs_style_bootstrap_script=$1
    shift
    if [ -n "${ZSH_VERSION:-}" ]; then
        case ${ZSH_EVAL_CONTEXT:-} in
            *:file|*:file:*) return 0 ;;
        esac
    elif [ -n "${BASH_VERSION:-}" ] && [ "${BASH_SOURCE:-$jobs_style_bootstrap_script}" != "$jobs_style_bootstrap_script" ]; then
        return 0
    fi
    if [ "${JOBS_TERMINAL_STYLE_REEXEC:-}" = "$jobs_style_bootstrap_script" ]; then
        unset JOBS_TERMINAL_STYLE_REEXEC
        return 0
    fi
    if [ ! -t 0 ] || [ ! -t 1 ] || [ -z "${TERM:-}" ] ||
       [ "${TERM:-}" = dumb ] || [ "${NO_COLOR+x}" = x ] ||
       [ "${PLAIN_OUTPUT:-0}" = 1 ] || [ "${IS_SOURCETREE_RUNTIME:-0}" = 1 ] ||
       [ -n "${TMUX:-}${STY:-}" ] ||
       env | LC_ALL=C grep -qiE '^(SOURCETREE|SOURCE_TREE)'; then
        return 0
    fi
    case ${JOBS_TERMINAL_STYLE_OWNER:-} in
        ''|*[!0-9]*) ;;
        *)
            if kill -0 "$JOBS_TERMINAL_STYLE_OWNER" 2>/dev/null &&
               [ "${JOBS_TERMINAL_STYLE_TTY:-}" = "$(tty 2>/dev/null)" ]; then
                return 0
            fi
            ;;
    esac
    JOBS_TERMINAL_STYLE_REEXEC=$jobs_style_bootstrap_script
    export JOBS_TERMINAL_STYLE_REEXEC
    jobs_terminal_style_run /bin/zsh "$jobs_style_bootstrap_script" "$@"
    jobs_style_bootstrap_result=$?
    exit "$jobs_style_bootstrap_result"
}
jobs_terminal_style_bootstrap "$0" "$@"
# <<< Jobs terminal style protection v1 <<<

# ============================================================
# Stirling-PDF macOS 本地开发部署脚本
# - 每次正常打开脚本后，先主动扫描并关闭旧的 Stirling-PDF 后台服务和端口占用
# - 前置自检 Xcode Command Line Tools / git / clang / make
# - 自检安装 Homebrew
# - 使用 brew 自检安装 node / jenv / openjdk@21 / uv / go-task
# - 读取本地记录文件，并验证本地仓库是否属于官方 Stirling-PDF
# - 记录无效或首次运行时，让用户输入/拖入本地目录
# - 目录选择阶段：直接回车继续询问；输入空格后回车才使用桌面目录
# - 手动拖入/输入目录时，只允许父目录已存在；末级 Stirling-PDF 目录缺失时自动创建
# - SSH remote 会被识别为官方仓库，并统一修正为 HTTPS remote
# - 首次 clone 前进入确认页；目录已校验后直接回车继续，不要求输入 YES
# - 已有仓库时先人工确认是否拉取远程更新；直接回车跳过，输入任意字符后执行 fetch/pull
# - Caddy 端口映射阶段固定按前端、后端顺序询问域名；直接回车继续询问，输入空格后回车跳过当前项，输入域名则配置
# - 执行 task install / task check
# - 后台静默启动 backend:dev + frontend:dev
# - 打开 http://localhost:5173
# ============================================================


# 兜底补齐 macOS 系统命令路径，避免 PATH 被污染后找不到基础命令
# 仅渲染自述：标题红色加粗，编号正文蓝色常规字重；非彩色终端输出纯文本。
# >>> Jobs Homebrew install choice >>>
# 输出安装诊断，避免混入返回的命令路径。
# JOBS_INPUT_CHOICE_STYLE_BEGIN
# 只展示提示选项；不读取答案、不改变默认值、返回码或业务环境。
# URL仅供显示；纯文本日志传color=0。
jobs_url_format() {
  LC_ALL=en_US.UTF-8 /usr/bin/awk -v color="${1:-0}" -v lines="${2:-1}" '
    # URL 范围只在展示文本上识别；不会改写真实请求或输出数据。
    function urlInit() {
      urlPattern = "[A-Za-z][A-Za-z0-9+.-]*://[^[:space:]<>\"" sprintf("%c", 39) esc "]+"
      urlPunctuationCount = split("，|。|；|：|！|？|、|（|）|【|】|《|》|「|」|『|』|“|”|‘|’", urlPunctuation, "\\|")
    }
    function urlCount(value, token, total, idx) {
      total = 0
      for (idx = 1; idx <= length(value); idx++) if (substr(value, idx, 1) == token) total++
      return total
    }
    function urlTrim(value, idx, at, last) {
      for (idx = 1; idx <= urlPunctuationCount; idx++) {
        at = index(value, urlPunctuation[idx])
        if (at) value = substr(value, 1, at - 1)
      }
      while (length(value)) {
        last = substr(value, length(value), 1)
        if (index(".,;:!?", last) > 0 || (last == ")" && urlCount(value, ")") > urlCount(value, "(")) ||
            (last == "]" && urlCount(value, "]") > urlCount(value, "[")) || (last == "}" && urlCount(value, "}") > urlCount(value, "{"))) {
          value = substr(value, 1, length(value) - 1)
        } else break
      }
      return value
    }
    function urlClean(value, preserve, output, token, start, size) {
      gsub(esc "\\][^" esc sprintf("%c", 7) "]*(" sprintf("%c", 7) "|" esc "\\\\)", "", value)
      output = ""
      while (match(value, esc "\\[[0-?]*[ -/]*[@-~]")) {
        start = RSTART; size = RLENGTH; token = substr(value, start, size)
        output = output substr(value, 1, start - 1)
        if (preserve && token ~ /m$/) output = output token
        value = substr(value, start + size)
      }
      return output value
    }
    # 题干分段前临时遮蔽地址，地址里的 Enter、/、?、= 不参与选项识别。
    function urlProtect(value, output, at, size, token, marker, number, original) {
      urlProtectedCount = 0; output = ""; original = value; number = 0
      while (match(value, urlPattern)) {
        at = RSTART; size = RLENGTH; token = urlTrim(substr(value, at, size))
        do { marker = sprintf("%c", 2) "U" ++number sprintf("%c", 3) } while (index(original, marker))
        urlProtected[++urlProtectedCount] = token; urlMarkers[urlProtectedCount] = marker
        output = output substr(value, 1, at - 1) marker
        value = substr(value, at + length(token))
      }
      return output value
    }
    function urlRestore(value, idx, token, at) {
      for (idx = urlProtectedCount; idx > 0; idx--) {
        token = urlMarkers[idx]
        while ((at = index(value, token))) value = substr(value, 1, at - 1) urlProtected[idx] substr(value, at + length(token))
      }
      return value
    }
    # 保存原 SGR 的有效序列；RGB 中的零值不能误认为整体复位。
    function urlTrack(tokens, token, code, idx, total, reset, fields) {
      while (match(tokens, esc "\\[[0-9;:]*m")) {
        token = substr(tokens, RSTART, RLENGTH)
        tokens = substr(tokens, RSTART + RLENGTH)
        code = substr(token, 3, length(token) - 3); reset = (code == "")
        total = split(code, fields, ";")
        for (idx = 1; idx <= total; idx++) {
          if (fields[idx] == "0") reset = 1
          if ((fields[idx] == "38" || fields[idx] == "48" || fields[idx] == "58") && idx < total) {
            if (fields[idx + 1] == "2") idx += 4
            else if (fields[idx + 1] == "5") idx += 2
          }
        }
        if (reset) urlActive = ""
        urlActive = urlActive token
      }
    }
    # 用可见字符位置映射原 SGR，URL 内已有样式也会重新覆为绿下划线。
    function urlRender(value, output, visible, rest, key, at, size, token, idx, offset, url, inURL) {
      value = urlClean(value, color)
      if (!color) return value
      for (key in urlStyles) delete urlStyles[key]
      for (key in urlStarts) delete urlStarts[key]
      for (key in urlEnds) delete urlEnds[key]
      visible = ""; rest = value
      while (match(rest, esc "\\[[0-9;:]*m")) {
        at = RSTART; size = RLENGTH; token = substr(rest, at, size)
        visible = visible substr(rest, 1, at - 1)
        urlStyles[length(visible) + 1] = urlStyles[length(visible) + 1] token
        rest = substr(rest, at + size)
      }
      visible = visible rest; rest = visible; offset = 0
      while (match(rest, urlPattern)) {
        at = RSTART; size = RLENGTH; url = urlTrim(substr(rest, at, size))
        urlStarts[offset + at] = 1; urlEnds[offset + at + length(url) - 1] = 1
        offset += at + length(url) - 1; rest = substr(visible, offset + 1)
      }
      for (key in exitStarts) delete exitStarts[key]
      for (key in exitEnds) delete exitEnds[key]
      rest = visible; offset = 0
      while (match(rest, /(退出码|退出状态码|[Ee]xit [Cc]ode|命令返回)[[:space:]:=：为]*-?[0-9]+/)) {
        at = RSTART; size = RLENGTH; token = substr(rest, at, size)
        match(token, /-?[0-9]+$/); token = substr(token, RSTART)
        offset += at + size - 1
        exitStarts[offset - length(token) + 1] = (token + 0 == 0 ? "[1;32m" : "[1;31m")
        exitEnds[offset] = 1; rest = substr(visible, offset + 1)
      }
      output = ""; inURL = 0
      for (idx = 1; idx <= length(visible) + 1; idx++) {
        if (idx in urlStyles) {
          token = urlStyles[idx]; output = output token; urlTrack(token)
          if (inURL) output = output esc "[32;4m"
        }
        if (idx > length(visible)) break
        if (idx in urlStarts) { output = output esc "[32;4m"; inURL = 1 }
        if (!inURL && idx in exitStarts) output = output esc exitStarts[idx]
        output = output substr(visible, idx, 1)
        if (!inURL && idx in exitEnds) output = output esc "[0m" urlActive
        if (idx in urlEnds) { output = output esc "[0m" urlActive; inURL = 0 }
      }
      return output
    }
    BEGIN { esc = sprintf("%c", 27); first = 1; urlInit() }
    {
      if (lines == 2) {
        if (!first) printf "%s\n", urlRender(pending)
        pending = $0; first = 0
      } else {
        if (!lines && !first) printf "\n"
        printf "%s", urlRender($0)
        if (lines) printf "\n"
        first = 0
      }
    }
    END {
      if (lines == 2 && !first) {
        sub(sprintf("%c", 1) "$", "", pending)
        printf "%s", urlRender(pending)
      }
    }
  '
}
# URL仅供显示；纯文本日志传color=0。
jobs_url_stream() {
  local url_color=0
  if [ -t 1 ] && jobs_prompt_color_ready; then url_color=1; fi
  jobs_url_format "$url_color" "${1:-1}"
}
# 检查当前终端与调用环境，决定是否允许提示样式。
jobs_prompt_color_ready() {
  env | LC_ALL=C /usr/bin/grep -iE '^(SOURCETREE|SOURCE_TREE)' >/dev/null && return 1
  [ -z "${NO_COLOR+x}" ] && [ -n "${TERM:-}" ] && [ "${TERM:-}" != dumb ] &&
    [ "${PLAIN_OUTPUT:-0}" != 1 ] && [ "${IS_SOURCETREE_RUNTIME:-0}" != 1 ]
}
# 使用原生 awk 按实际输出类型显示提示与普通文本。
jobs_prompt_format() {
  # 中文字符类按UTF-8字符处理，仅约束此awk进程，保留调用者locale。
  LC_ALL=en_US.UTF-8 /usr/bin/awk -v color="${1:-0}" -v lines="${2:-0}" -v question="${3:-0}" '
    # URL 范围只在展示文本上识别；不会改写真实请求或输出数据。
    function urlInit() {
      urlPattern = "[A-Za-z][A-Za-z0-9+.-]*://[^[:space:]<>\"" sprintf("%c", 39) esc "]+"
      urlPunctuationCount = split("，|。|；|：|！|？|、|（|）|【|】|《|》|「|」|『|』|“|”|‘|’", urlPunctuation, "\\|")
    }
    function urlCount(value, token, total, idx) {
      total = 0
      for (idx = 1; idx <= length(value); idx++) if (substr(value, idx, 1) == token) total++
      return total
    }
    function urlTrim(value, idx, at, last) {
      for (idx = 1; idx <= urlPunctuationCount; idx++) {
        at = index(value, urlPunctuation[idx])
        if (at) value = substr(value, 1, at - 1)
      }
      while (length(value)) {
        last = substr(value, length(value), 1)
        if (index(".,;:!?", last) > 0 || (last == ")" && urlCount(value, ")") > urlCount(value, "(")) ||
            (last == "]" && urlCount(value, "]") > urlCount(value, "[")) || (last == "}" && urlCount(value, "}") > urlCount(value, "{"))) {
          value = substr(value, 1, length(value) - 1)
        } else break
      }
      return value
    }
    function urlClean(value, preserve, output, token, start, size) {
      gsub(esc "\\][^" esc sprintf("%c", 7) "]*(" sprintf("%c", 7) "|" esc "\\\\)", "", value)
      output = ""
      while (match(value, esc "\\[[0-?]*[ -/]*[@-~]")) {
        start = RSTART; size = RLENGTH; token = substr(value, start, size)
        output = output substr(value, 1, start - 1)
        if (preserve && token ~ /m$/) output = output token
        value = substr(value, start + size)
      }
      return output value
    }
    # 保存原 SGR 的有效序列；RGB 中的零值不能误认为整体复位。
    function urlTrack(tokens, token, code, idx, total, reset, fields) {
      while (match(tokens, esc "\\[[0-9;:]*m")) {
        token = substr(tokens, RSTART, RLENGTH)
        tokens = substr(tokens, RSTART + RLENGTH)
        code = substr(token, 3, length(token) - 3); reset = (code == "")
        total = split(code, fields, ";")
        for (idx = 1; idx <= total; idx++) {
          if (fields[idx] == "0") reset = 1
          if ((fields[idx] == "38" || fields[idx] == "48" || fields[idx] == "58") && idx < total) {
            if (fields[idx + 1] == "2") idx += 4
            else if (fields[idx + 1] == "5") idx += 2
          }
        }
        if (reset) urlActive = ""
        urlActive = urlActive token
      }
    }
    # 用可见字符位置映射原 SGR，URL 内已有样式也会重新覆为绿下划线。
    function urlRender(value, output, visible, rest, key, at, size, token, idx, offset, url, inURL) {
      value = urlClean(value, color)
      if (!color) return value
      for (key in urlStyles) delete urlStyles[key]
      for (key in urlStarts) delete urlStarts[key]
      for (key in urlEnds) delete urlEnds[key]
      visible = ""; rest = value
      while (match(rest, esc "\\[[0-9;:]*m")) {
        at = RSTART; size = RLENGTH; token = substr(rest, at, size)
        visible = visible substr(rest, 1, at - 1)
        urlStyles[length(visible) + 1] = urlStyles[length(visible) + 1] token
        rest = substr(rest, at + size)
      }
      visible = visible rest; rest = visible; offset = 0
      while (match(rest, urlPattern)) {
        at = RSTART; size = RLENGTH; url = urlTrim(substr(rest, at, size))
        urlStarts[offset + at] = 1; urlEnds[offset + at + length(url) - 1] = 1
        offset += at + length(url) - 1; rest = substr(visible, offset + 1)
      }
      for (key in exitStarts) delete exitStarts[key]
      for (key in exitEnds) delete exitEnds[key]
      rest = visible; offset = 0
      while (match(rest, /(退出码|退出状态码|[Ee]xit [Cc]ode|命令返回)[[:space:]:=：为]*-?[0-9]+/)) {
        at = RSTART; size = RLENGTH; token = substr(rest, at, size)
        match(token, /-?[0-9]+$/); token = substr(token, RSTART)
        offset += at + size - 1
        exitStarts[offset - length(token) + 1] = (token + 0 == 0 ? "[1;32m" : "[1;31m")
        exitEnds[offset] = 1; rest = substr(visible, offset + 1)
      }
      output = ""; inURL = 0
      for (idx = 1; idx <= length(visible) + 1; idx++) {
        if (idx in urlStyles) {
          token = urlStyles[idx]; output = output token; urlTrack(token)
          if (inURL) output = output esc "[32;4m"
        }
        if (idx > length(visible)) break
        if (idx in urlStarts) { output = output esc "[32;4m"; inURL = 1 }
        if (!inURL && idx in exitStarts) output = output esc exitStarts[idx]
        output = output substr(visible, idx, 1)
        if (!inURL && idx in exitEnds) output = output esc "[0m" urlActive
        if (idx in urlEnds) { output = output esc "[0m" urlActive; inURL = 0 }
      }
      return output
    }
    # 明确等待输入的提示覆盖原样式，普通输出保留原样式和 URL 高亮。
    function render(value) {
      if (!question) return urlRender(value)
      value = urlClean(value, 0)
      return color && value != "" ? esc "[1;31m" value esc "[0m" : value
    }
    BEGIN { esc = sprintf("%c", 27); first = 1; urlInit() }
    {
      if (lines == 2) {
        if (!first) printf "%s\n", render(pending)
        pending = $0
        first = 0
        next
      }
      if (!lines && !first) printf "\n"
      printf "%s", render($0)
      if (lines) printf "\n"
      first = 0
    }
    END {
      if (lines == 2 && !first) {
        sub(sprintf("%c", 1) "$", "", pending)
        printf "%s", render(pending)
      }
    }
  '
}
# read 的命令替换会使 stdout 成为管道，按输入与提示所在 stderr 判断终端。
jobs_prompt_render() {
  local jobs_prompt_color=0
  if [ -t 0 ] && [ -t 2 ] && jobs_prompt_color_ready; then jobs_prompt_color=1; fi
  printf "%s" "$1" | jobs_prompt_format "$jobs_prompt_color" 0 1
}
# 仅放在显示链末端；tee 在此函数之前接收纯文本，不把 ANSI 写入日志。
jobs_prompt_stream() {
  local jobs_prompt_color=0
  if [ -t 1 ] && jobs_prompt_color_ready; then jobs_prompt_color=1; fi
  jobs_prompt_format "$jobs_prompt_color" 1
}
# 显示管道保留原末尾换行；只删除本轮追加的最后一个结束标记。
jobs_prompt_filter() {
  local jobs_prompt_color=0 jobs_prompt_question=0
  case "${1:-0}" in 1|2|--question) jobs_prompt_question=1 ;; esac
  if [ "${1:-0}" != 2 ] && [ -t 1 ] && jobs_prompt_color_ready; then jobs_prompt_color=1; fi
  { /bin/cat; printf '\001'; } | jobs_prompt_format "$jobs_prompt_color" 2 "$jobs_prompt_question"
}
# 仅包装原 printf/echo/print 展示，原参数、尾换行与显示命令退出码保持不变。
jobs_prompt_output() {
  local jobs_prompt_status=0 jobs_prompt_stderr=0 jobs_prompt_arg="" jobs_prompt_previous="" jobs_prompt_question=0
  if [ "${1:-}" = --question ]; then
    jobs_prompt_question=1
    if [ ! -t 0 ]; then jobs_prompt_question=2; fi
    shift
  fi
  if [ "${1:-}" = print ]; then
    for jobs_prompt_arg in "$@"; do
      case "$jobs_prompt_arg" in -?*u2*|-u2) jobs_prompt_stderr=1 ;; esac
      if [ "$jobs_prompt_previous" = -u ] && [ "$jobs_prompt_arg" = 2 ]; then jobs_prompt_stderr=1; fi
      jobs_prompt_previous="$jobs_prompt_arg"
      [ "$jobs_prompt_arg" != -- ] || break
    done
  fi
  if [ -n "${ZSH_VERSION:-}" ]; then
    if [ "$jobs_prompt_stderr" = 1 ]; then
      "$@" 2>&1 | jobs_prompt_filter "$jobs_prompt_question" >&2
      jobs_prompt_status=$(( ${pipestatus[1]} != 0 ? ${pipestatus[1]} : ${pipestatus[2]} ))
    else
      "$@" | jobs_prompt_filter "$jobs_prompt_question"
      jobs_prompt_status=$(( ${pipestatus[1]} != 0 ? ${pipestatus[1]} : ${pipestatus[2]} ))
    fi
  elif [ -n "${BASH_VERSION:-}" ]; then
    "$@" | jobs_prompt_filter "$jobs_prompt_question"
    jobs_prompt_status=$(( ${PIPESTATUS[0]} != 0 ? ${PIPESTATUS[0]} : ${PIPESTATUS[1]} ))
  else
    "$@" | jobs_prompt_filter "$jobs_prompt_question"
    jobs_prompt_status=$?
  fi
  return "$jobs_prompt_status"
}
# 仅替换日志 primitive 的 tee：磁盘同步追加纯文，终端保留非选项原色。
jobs_prompt_tee() {
  local jobs_prompt_log="$1" jobs_prompt_line="" jobs_prompt_newline=0
  while :; do
    jobs_prompt_line=""
    if IFS= read -r jobs_prompt_line; then jobs_prompt_newline=1; else jobs_prompt_newline=0; [ -n "$jobs_prompt_line" ] || break; fi
    if [ "$jobs_prompt_newline" = 1 ]; then
      { printf '%s\n' "$jobs_prompt_line"; printf '\001'; } | jobs_prompt_format 0 2 >> "$jobs_prompt_log" || return $?
      printf '%s\n' "$jobs_prompt_line" | jobs_prompt_filter || return $?
    else
      { printf '%s' "$jobs_prompt_line"; printf '\001'; } | jobs_prompt_format 0 2 >> "$jobs_prompt_log" || return $?
      printf '%s' "$jobs_prompt_line" | jobs_prompt_filter || return $?
    fi
  done
}
# JOBS_INPUT_CHOICE_STYLE_END

# 展示 Homebrew 获取进度，日志层保持纯文本。
jobs_brew_note() {
  jobs_prompt_output print -u2 -r -- "ℹ $*"
}
# 验证候选能够执行；共享安装只读不代表未安装。
jobs_brew_candidate_ok() {
  local candidate="$1" prefix
  [[ -n "$candidate" && -x "$candidate" ]] || return 1
  HOMEBREW_NO_AUTO_UPDATE=1 "$candidate" --version >/dev/null 2>&1 || return 1
  prefix="$("$candidate" --prefix 2>/dev/null)" || return 1
  [[ "$prefix" == /* && -d "$prefix" ]]
}
# 发现既有健康安装，不以目录可写性决定是否重新安装。
jobs_brew_find() {
  local candidate
  local -a candidates
  candidates=("${JOBS_HOMEBREW_BIN:-}" "$(command -v brew 2>/dev/null)" /opt/homebrew/bin/brew /usr/local/bin/brew
    "${JOBS_HOMEBREW_INSTALL_PREFIX:-$HOME/.local/homebrew}/bin/brew" "$HOME/.homebrew/bin/brew")
  for candidate in "${candidates[@]}"; do
    if jobs_brew_candidate_ok "$candidate"; then
      print -r -- "$candidate"
      return 0
    fi
  done
  return 1
}
# 计算官方系统目录；实际支持范围和授权交由官方安装器处理。
jobs_brew_system_prefix() {
  case "$(/usr/bin/uname -m)" in
    arm64) print -r -- /opt/homebrew ;;
    *) print -r -- /usr/local ;;
  esac
}
# 缺失时强提示选择安装路径；YES 只表示选择系统目录，不验证密码或权限。
jobs_brew_choose_installation() {
  local answer="" system_prefix="$(jobs_brew_system_prefix)"
  if [[ ! -t 0 || ! -t 2 || "${IS_SOURCETREE_RUNTIME:-0}" == 1 ]]; then
    jobs_brew_note "缺少 Homebrew，需要人工选择安装路径；请在可交互终端重新运行，未执行安装。"
    return 1
  fi
  print -u2 -r -- "⚠ Homebrew 尚未就绪，必须先选择安装路径："
  print -u2 -r -- "1、输入精确大写 YES：选择系统标准目录 $system_prefix（Apple Silicon：/opt/homebrew；Intel：/usr/local）。"
  print -u2 -r -- "   这表示你准备向系统目录安装；官方安装器可能随后要求管理员密码，并自行验证权限。"
  jobs_prompt_output print -u2 -r -- "2、其它输入或直接回车：选择用户目录 ${JOBS_HOMEBREW_INSTALL_PREFIX:-$HOME/.local/homebrew}，不使用 sudo；有管理员权限也可选此路径。"
  print -u2 -r -- "本步骤只选择路径，不收集或验证密码；选定路径失败就停止，不自动切换。按 Ctrl+C 取消整个任务。"
  jobs_prompt_output --question print -u2 -n -r -- "➤ 安装路径选择："
  if ! IFS= read -r answer; then
    jobs_brew_note "输入已取消或结束，停止安装。"
    return 1
  fi
  if [[ "$answer" == YES ]]; then
    typeset -g JOBS_HOMEBREW_INSTALL_MODE=system
  else
    typeset -g JOBS_HOMEBREW_INSTALL_MODE=user
  fi
}
# 将官方系统安装器下载到临时文件后执行，失败不自动改装到用户目录。
jobs_brew_install_system() {
  local installer system_prefix="$(jobs_brew_system_prefix)" installer_result=0
  command -v curl >/dev/null 2>&1 || { jobs_brew_note "缺少 curl，无法获取官方安装器。"; return 1; }
  installer="$(mktemp "${TMPDIR:-/tmp}/jobs-homebrew-install.XXXXXX")" || return 1
  if jobs_brew_installer > "$installer" || {
    installer_result=$?
    case "$installer_result" in 65|129|130|143) /bin/rm -f -- "$installer"; return "$installer_result" ;; esac
    installer_result=0
    jobs_brew_download_file "$installer" 'Homebrew 官方安装器' \
      https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh \
      'https://api.github.com/repos/Homebrew/install/contents/install.sh?ref=HEAD'
  }; then
    if [[ ! -s "$installer" || "$(head -n 1 "$installer")" != '#!/bin/bash' ]] || ! /bin/bash -n "$installer"; then
      rm -f -- "$installer"
      jobs_brew_note '官方安装器响应为空或内容校验失败（可能是 HTML / JSON 错误页）；未执行安装。'
      return 1
    fi
  else
    installer_result=$?
    rm -f -- "$installer"
    jobs_brew_note "系统目录安装器下载失败（curl 退出码 $installer_result）；尚未执行安装，不自动切换安装路径。"
    return "$installer_result"
  fi
  /bin/bash "$installer" || installer_result=$?
  rm -- "$installer"
  if (( installer_result != 0 )); then
    jobs_brew_note "系统目录安装失败（退出码 $installer_result）；停止，不自动切换安装路径。"
    return "$installer_result"
  fi
  typeset -g JOBS_HOMEBREW_BIN="$system_prefix/bin/brew"
  jobs_brew_candidate_ok "$JOBS_HOMEBREW_BIN" || { jobs_brew_note "官方安装器结束后未找到健康 Homebrew：$JOBS_HOMEBREW_BIN"; return 1; }
}
# 克隆官方稳定版本到用户目录；不覆盖非空目录，不调用 sudo。
jobs_brew_install_user() {
  local prefix="${JOBS_HOMEBREW_INSTALL_PREFIX:-$HOME/.local/homebrew}" stage release_tag git_bin release_result=0
  [[ "$prefix" == /* && "$prefix" != / && "$prefix" != *[[:space:]:]* ]] || {
    jobs_brew_note "Homebrew 用户前缀须为不含空白或冒号的绝对目录：$prefix"
    return 1
  }
  if [[ -L "$prefix" || ( -e "$prefix" && ! -d "$prefix" ) || ( -d "$prefix" && -n "$(ls -A "$prefix" 2>/dev/null)" ) ]]; then
    jobs_brew_note "用户安装目标非空或不是普通目录，不覆盖：$prefix"
    return 1
  fi
  local git_health=1 locate_result=0 git_candidate="" selected_developer="" clt_result=0 clt_diagnostic=""
  git_bin="$(command -v git 2>/dev/null)"
  # /usr/bin/git 可能只是CLT占位器；先查询真实工具，避免健康检查自行弹出安装窗口。
  if [[ "$git_bin" == /usr/bin/git || -z "$git_bin" ]]; then
    git_bin="$(/usr/bin/xcrun --find git 2>/dev/null)" || locate_result=$?
    case "$locate_result" in 129|130|131|137|143) return "$locate_result" ;; esac
  fi
  if [[ -n "$git_bin" && -x "$git_bin" ]]; then
    git_health=0;"$git_bin" --version >/dev/null 2>&1 || git_health=$?
    case "$git_health" in 129|130|131|137|143) return "$git_health" ;; esac
  fi
  if (( git_health != 0 )); then
    [[ -z "${DEVELOPER_DIR:-}" ]] || { jobs_brew_note '显式DEVELOPER_DIR没有健康Git，保留用户开发目录，未自动改全局选择。'; return 1; }
    locate_result=0
    selected_developer="$(/usr/bin/xcode-select -p 2>/dev/null)" || locate_result=$?
    case "$locate_result" in 129|130|131|137|143) return "$locate_result" ;; esac
    if [[ -n "$selected_developer" && -d "$selected_developer" ]]; then
      jobs_brew_note "既有开发目录未提供健康Git：$selected_developer；可能是许可、版本或本地文件阻塞，未反复安装或改全局xcode-select。"
      return 1
    fi
    if [[ "${DRY_RUN:-0}" == 1 || "${CHECK_ONLY:-0}" == 1 || ! -t 0 || ! -t 2 || "${IS_SOURCETREE_RUNTIME:-0}" == 1 ]] ||
       env | LC_ALL=C /usr/bin/grep -qiE '^(SOURCETREE|SOURCE_TREE)'; then
      jobs_brew_note '用户目录Homebrew需要健康Git；当前为只读或非交互入口，未打开CLT安装窗口或写安装目标。'
      return 1
    fi
    jobs_brew_note '当前已选用户目录Homebrew安装需要Apple Command Line Tools的Git；只打开一次原生安装窗口，许可由本人处理，当前流程持续复检，Ctrl+C停止。' || return $?
    clt_diagnostic="$(/usr/bin/xcode-select --install 2>&1)" || clt_result=$?
    jobs_brew_note "$clt_diagnostic" || return $?
    if (( clt_result != 0 )) && [[ "$clt_diagnostic" != *'already being installed'* && "$clt_diagnostic" != *'正在安装'* ]]; then return "$clt_result"; fi
    while true; do
      locate_result=0
      git_candidate="$(/usr/bin/xcrun --find git 2>/dev/null)" || locate_result=$?
      case "$locate_result" in 129|130|131|137|143) return "$locate_result" ;; esac
      if [[ -n "$git_candidate" && -x "$git_candidate" ]]; then
        git_health=0;"$git_candidate" --version >/dev/null 2>&1 || git_health=$?
        case "$git_health" in 129|130|131|137|143) return "$git_health" ;; esac
        if (( git_health == 0 )); then git_bin="$git_candidate";break;fi
      fi
      jobs_brew_note '等待Apple CLT提供健康Git；不会重复打开窗口，Ctrl+C停止。' || return $?
      /bin/sleep 3 || return $?
    done
  fi
  command -v curl >/dev/null 2>&1 || { jobs_brew_note "缺少 curl，无法获取官方稳定版本。"; return 1; }
  export HOMEBREW_NO_SUDO=1
  mkdir -p "${prefix:h}" || return 1
  stage="$(mktemp -d "${prefix:h}/.jobs-homebrew.XXXXXX")" || return 1
  if jobs_brew_download_file "$stage/release.json" 'Homebrew 官方稳定版本' \
      https://api.github.com/repos/Homebrew/brew/releases/latest; then
    release_result=0
  else
    release_result=$?
    rm -r -- "$stage"
    jobs_brew_note "获取官方稳定版本已停止（退出码 $release_result），未执行安装。"
    return "$release_result"
  fi
  release_tag="$(sed -n 's/.*"tag_name"[[:space:]]*:[[:space:]]*"\([0-9][0-9.]*\)".*/\1/p' "$stage/release.json" | head -n 1)"
  if [[ ! "$release_tag" =~ '^[0-9]+\.[0-9]+\.[0-9]+$' ]]; then
    rm -r -- "$stage"
    jobs_brew_note '官方版本响应无有效 tag，停止；不重试版本解析或执行安装。'
    return 1
  fi
  if jobs_brew_fetch_release "$git_bin" "$release_tag" "$stage"; then
    release_result=0
  else
    release_result=$?
    rm -r -- "$stage"
    jobs_brew_note "Homebrew 官方版本获取已停止（退出码 $release_result），未执行安装。"
    return "$release_result"
  fi
  if ! "$git_bin" -C "$stage/brew" checkout -b stable ||
     ! "$git_bin" -C "$stage/brew" config remote.origin.fetch '+refs/heads/*:refs/remotes/origin/*' ||
     ! mkdir -p "$stage/brew/Cellar" "$stage/brew/Caskroom" "$stage/brew/etc" "$stage/brew/var"; then
    rm -r -- "$stage"
    jobs_brew_note "Homebrew 用户目录初始化失败，停止安装。"
    return 1
  fi
  # 空目录也只在下载成功后移除，避免提前改动用户的目标目录。
  if [[ -d "$prefix" ]] && ! rmdir -- "$prefix"; then
    rm -r -- "$stage"
    return 1
  fi
  if ! mv "$stage/brew" "$prefix"; then
    rm -r -- "$stage"
    return 1
  fi
  rm -r -- "$stage"
  typeset -g JOBS_HOMEBREW_BIN="$prefix/bin/brew"
  jobs_brew_candidate_ok "$JOBS_HOMEBREW_BIN" || { jobs_brew_note "用户目录安装后复检失败：$prefix"; return 1; }
}
# 只更新本模块的 shellenv 配置块，并保留配置文件的符号链接和权限。
jobs_brew_save_shellenv() {
  local profile_file="$HOME/.zprofile" profile_stage shellenv_line current_shell="${SHELL:-/bin/zsh}"
  [[ "${current_shell##*/}" != bash ]] || profile_file="$HOME/.bash_profile"
  shellenv_line='eval "$('"${(q)JOBS_HOMEBREW_BIN}"' shellenv)"'
  profile_stage="$(mktemp "${TMPDIR:-/tmp}/jobs-homebrew-profile.XXXXXX")" || return 1
  if [[ -e "$profile_file" || -L "$profile_file" ]]; then
    awk '
      $0 == "# >>> Jobs Homebrew shellenv >>>" { inside = 1; block = $0 ORS; next }
      inside {
        block = block $0 ORS
        if ($0 == "# <<< Jobs Homebrew shellenv <<<") { inside = 0; block = "" }
        next
      }
      { print }
      END { if (inside) printf "%s", block }
    ' "$profile_file" > "$profile_stage" || { rm -- "$profile_stage"; return 1; }
  fi
  {
    print -r -- '# >>> Jobs Homebrew shellenv >>>'
    print -rl -- "$shellenv_line" '# <<< Jobs Homebrew shellenv <<<'
  } >> "$profile_stage"
  if ! cmp -s "$profile_stage" "$profile_file"; then
    cat "$profile_stage" > "$profile_file" || { rm -- "$profile_stage"; jobs_brew_note "无法写入用户配置：$profile_file"; return 1; }
  fi
  rm -- "$profile_stage"
}
# 激活当前进程并验证 Ruby 命令层；只有新安装才持久化 shellenv。
jobs_brew_activate() {
  local brew_env
  brew_env="$("$JOBS_HOMEBREW_BIN" shellenv)" || return 1
  eval "$brew_env" || return 1
  typeset -g JOBS_HOMEBREW_PREFIX="$("$JOBS_HOMEBREW_BIN" --prefix)"
  export PATH="$JOBS_HOMEBREW_PREFIX/bin:$JOBS_HOMEBREW_PREFIX/sbin:$PATH"
  rehash
  HOMEBREW_NO_AUTO_UPDATE=1 "$JOBS_HOMEBREW_BIN" config >/dev/null || { jobs_brew_note "Homebrew 命令层复检失败，停止后续业务。"; return 1; }
  if [[ "${1:-}" == installed ]]; then
    if [[ "${JOBS_HOMEBREW_INSTALL_MODE:-}" == user && -z "${HOMEBREW_CASK_OPTS:-}" ]]; then
      export HOMEBREW_CASK_OPTS="--appdir=$HOME/Applications"
    fi
    jobs_brew_save_shellenv || return 1
  fi
}
# 在原版安装位置复用或安装 Homebrew，安装失败必须终止外层业务。
jobs_brew_install_or_exit() {
  local installed=""
  if [[ "${DRY_RUN:-0}" == 1 ]]; then
    jobs_brew_note "演练：Homebrew 系统路径 $(jobs_brew_system_prefix)；用户路径 ${JOBS_HOMEBREW_INSTALL_PREFIX:-$HOME/.local/homebrew}；未询问或执行安装。"
    return 0
  fi
  if ! JOBS_HOMEBREW_BIN="$(jobs_brew_find)"; then
    jobs_brew_choose_installation || exit 1
    case "$JOBS_HOMEBREW_INSTALL_MODE" in
      system) jobs_brew_install_system || jobs_brew_stop_failed_install $? ;;
      user) jobs_brew_install_user || jobs_brew_stop_failed_install $? ;;
      *) jobs_brew_note "安装路径选择无效，停止。"; exit 1 ;;
    esac
    installed=installed
  fi
  jobs_brew_activate "$installed" || exit 1
}

# 持续获取必需官方文件，网络失败重试，确定错误及取消停止。
jobs_brew_download_file() {
  local destination="$1" description="$2" download_url attempt download_result=1 http_code
  local retry_round=0 retry_delay=1 round_has_retryable=0
  local -a request_headers download_urls
  local -A blocked_urls
  shift 2
  download_urls=("$@")
  (( ${#download_urls} > 0 )) || { jobs_brew_note '没有已声明的官方获取地址。'; return 2; }
  while true; do
    (( retry_round += 1 ))
    round_has_retryable=0
    for download_url in "${download_urls[@]}"; do
      [[ -z "${blocked_urls[$download_url]:-}" ]] || continue
      request_headers=()
      if [[ "$download_url" == https://api.github.com/repos/Homebrew/install/contents/install.sh\?ref=HEAD ]]; then
        request_headers=(-H 'Accept: application/vnd.github.raw+json')
      fi
      for attempt in 1 2 3; do
        jobs_brew_note "下载${description}（第 $retry_round 轮，第 $attempt 次）：$download_url"
        download_result=0
        http_code="$(curl -q -fsSL --proto '=https' --proto-redir '=https' \
          --connect-timeout 10 --max-time 30 --speed-time 8 --speed-limit 4096 "${request_headers[@]}" \
          --write-out '%{http_code}' "$download_url" -o "$destination" \
          2> >(tee -a "${LOG_FILE:-/dev/null}" >&2))" || download_result=$?
        if (( download_result == 0 )); then
          return 0
        fi
        rm -f -- "$destination" || return 1
        jobs_brew_note "${description}下载失败：curl 退出码 $download_result，HTTP ${http_code:-未知}。"
        case "$download_result" in
          129|130|143) return "$download_result" ;;
          5|6|7|18|28|35|52|55|56) ;;
          22)
            if [[ "$http_code" != 408 && "$http_code" != 429 && "$http_code" != 5[0-9][0-9] ]]; then
              blocked_urls[$download_url]=1
              break
            fi
            ;;
          *) blocked_urls[$download_url]=1; break ;;
        esac
        if (( attempt < 3 )); then
          jobs_brew_note '临时连接失败，1 秒后重试同一官方地址；Ctrl+C 可取消。'
          sleep 1 || return $?
        fi
      done
      if [[ -z "${blocked_urls[$download_url]:-}" ]]; then
        round_has_retryable=1
      fi
      jobs_brew_note '当前地址尚未取得可用响应；如有下一已声明官方地址，将按原顺序尝试，安装目录不变。'
    done
    if (( round_has_retryable == 0 )); then
      jobs_brew_note "获取${description}遇到确定错误，停止；未执行安装。日志：${LOG_FILE:-终端输出}。"
      return "$download_result"
    fi
    jobs_brew_note "官方来源暂时不可用，${retry_delay} 秒后继续下一轮；不设总次数或总时长上限，按 Ctrl+C 取消。"
    sleep "$retry_delay" || return $?
    if (( retry_delay < 30 )); then
      retry_delay=$(( retry_delay * 2 ))
      (( retry_delay <= 30 )) || retry_delay=30
    fi
  done
}

# 只停止当前获取器创建的子进程树，保留调用者陷阱。
jobs_brew_stop_acquisition_tree() {
  local root="$1" child=""
  for child in $(/usr/bin/pgrep -P "$root" 2>/dev/null); do
    jobs_brew_stop_acquisition_tree "$child"
  done
  /bin/kill -TERM "$root" 2>/dev/null || true
  /bin/kill -KILL "$root" 2>/dev/null || true
}

# 持续获取明确官方稳定 tag，精确版本校验后才发布。
jobs_brew_fetch_release() {
  setopt LOCAL_OPTIONS LOCAL_TRAPS NO_ERREXIT
  local git_bin="$1" release_tag="$2" stage="$3" target="${3}/brew"
  local attempt_log="${3}/git-fetch-attempt.log" history="${3}/git-fetch-history.log"
  local attempt=1 result=0 delay=1 task_pid="" interrupted=0 failure=""
  [[ "$release_tag" =~ '^[0-9]+\.[0-9]+\.[0-9]+$' && "$stage" == /* &&
     "${stage:t}" == .jobs-homebrew.* && -d "$stage" && ! -L "$stage" && ! -e "$target" && ! -L "$target" ]] || {
    jobs_brew_note 'Homebrew 获取版本或私有暂存路径无效，未执行 Git 获取。'
    return 2
  }
  "$git_bin" init --quiet "$target" || { result=$?; jobs_brew_note "Homebrew 暂存仓初始化失败（$result）：$target"; return "$result"; }
  "$git_bin" -C "$target" remote add origin https://github.com/Homebrew/brew.git || return $?
  trap 'interrupted=130; [[ -z "$task_pid" ]] || jobs_brew_stop_acquisition_tree "$task_pid"' INT
  trap 'interrupted=143; [[ -z "$task_pid" ]] || jobs_brew_stop_acquisition_tree "$task_pid"' TERM
  trap 'interrupted=129; [[ -z "$task_pid" ]] || jobs_brew_stop_acquisition_tree "$task_pid"' HUP
  while true; do
    local release_remote=origin release_ref="refs/tags/$release_tag"
    jobs_brew_release_route "$release_tag" "$attempt"
    jobs_brew_note "获取 Homebrew 官方版本 $release_tag（第 $attempt 次）：$release_remote → $target；失败自动重试，Ctrl+C 取消。"
    : > "$attempt_log" || return 1
    print -r -- "━━ Homebrew $release_tag：第 $attempt 次 ━━" >> "$history" || return 1
    (
      local -a acquisition_statuses
      LC_ALL=C GIT_TERMINAL_PROMPT=0 "$git_bin" -C "$target" -c color.ui=false \
        -c http.lowSpeedLimit=32768 -c http.lowSpeedTime=25 fetch --progress --depth 1 "$release_remote" "$release_ref" 2>&1 |
        jobs_prompt_tee "$history" | jobs_prompt_tee "${LOG_FILE:-/dev/null}" | jobs_prompt_tee "$attempt_log" >&2
      acquisition_statuses=("${pipestatus[@]}")
      (( acquisition_statuses[2] == 0 && acquisition_statuses[3] == 0 && acquisition_statuses[4] == 0 )) || exit 74
      exit "${acquisition_statuses[1]}"
    ) <&0 &
    task_pid=$!
    result=0
    wait "$task_pid" || result=$?
    task_pid=""
    (( interrupted == 0 )) || return "$interrupted"
    jobs_brew_note "Homebrew $release_tag 获取第 $attempt 次退出码：$result。"
    if (( result == 0 )); then
      "$git_bin" -C "$target" checkout --quiet --detach FETCH_HEAD || return $?
      return 0
    fi
    case "$result" in
      74) jobs_brew_note "Homebrew 获取日志写入失败，停止；请检查磁盘空间、路径和权限。"; return 74 ;;
      129|130|131|137|143|126|127) return "$result" ;;
    esac
    failure="$(/usr/bin/tail -c 65536 "$attempt_log")" || return 1
    if [[ "$release_remote" != origin ]] && print -r -- "$failure" | /usr/bin/grep -Eqi "not our ref|couldn.t find remote ref|repository .* not found|returned error: (403|404)"; then
      jobs_brew_note '镜像未同步该版本，改用下一条来源。'
      (( attempt += 1 ))
      continue
    fi
    if print -r -- "$failure" | /usr/bin/grep -Eqi \
      'Permission denied|Operation not permitted|No space left on device|Read-only file system|File exists|already exists and is not an empty directory|Bad CPU type|Exec format error|unknown option|unrecognized option|invalid argument|couldn.t find remote ref|Remote branch .* not found|repository .* not found|Authentication failed|could not read Username|terminal prompts disabled|HTTP[^[:cntrl:]]*(401|403|404)|returned error: (401|403|404)|SSL certificate problem|certificate verify failed|unable to get local issuer certificate'; then
      jobs_brew_note "Homebrew 官方版本获取遇到本地、认证、证书或版本确定错误（$result），已停止；请核对日志：${LOG_FILE:-$history}。"
      return "$result"
    fi
    jobs_brew_note "Homebrew 网络获取尚未完成，保留本轮已收对象，${delay} 秒后继续；不设总次数或总时长上限，Ctrl+C 取消。"
    sleep "$delay" &
    task_pid=$!
    wait "$task_pid" || { result=$?; (( interrupted == 0 )) || return "$interrupted"; return "$result"; }
    task_pid=""
    (( interrupted == 0 )) || return "$interrupted"
    (( attempt += 1 ))
    (( delay >= 30 )) || delay=$(( delay * 2 ))
    (( delay <= 30 )) || delay=30
  done
}

# 保留获取失败和取消的原始状态，阻止后续业务。
jobs_brew_stop_failed_install() {
  case "$1" in
    129|130|143) exit "$1" ;;
    *) exit 1 ;;
  esac
}
# <<< Jobs Homebrew install choice <<<
jobs_intro_style() {
  local intro_color=0
  if [ -t 1 ] && [ -n "${TERM:-}" ] && [ "${TERM:-}" != dumb ] &&
     [ -z "${NO_COLOR+x}" ] && [ "${PLAIN_OUTPUT:-0}" != 1 ] &&
     [ "${IS_SOURCETREE_RUNTIME:-0}" != 1 ]; then
    intro_color=1
  fi
  /usr/bin/awk -v color="$intro_color" -v role="${1:-body}" '
    BEGIN { esc = sprintf("%c", 27) }
    {
      gsub(esc "\\[[0-9;]*m", "")
      gsub(/\\(033|e|x1[bB])\[[0-9;]*m/, "")
      if (!color || $0 ~ /^[[:space:]]*$/) { print; next }
      numbered = ($0 ~ /^[[:space:]➤ℹ🔹✔⚠]*([0-9]+[、.)）]|[0-9]+️⃣|[-•])/)
      heading = ($0 ~ /^[[:space:]]*#{1,6}[[:space:]]/ || $0 ~ /[：:][[:space:]]*$/ || $0 ~ /^[[:space:]]*[=━─-]{3}/)
      title = (!numbered && (role == "title" || heading))
      if (role == "auto" && !seen && !numbered) title = 1
      if ($0 !~ /^[[:space:]]*[=━─-]+[[:space:]]*$/) seen = 1
      printf "%s%s%s\n", esc (title ? "[1;31m" : "[0;34m"), $0, esc "[0m"
    }
  ' | jobs_prompt_filter
}
export PATH="/usr/bin:/bin:/usr/sbin:/sbin:/opt/homebrew/bin:/usr/local/bin:${PATH:-}"

# ----------------------------
# 基础路径
# ----------------------------
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-${(%):-%x}}")" && pwd)"
SCRIPT_PATH="${SCRIPT_DIR}/$(basename -- "$0")"

SCRIPT_FILENAME="$(basename -- "$0")"
SCRIPT_BASENAME="${SCRIPT_FILENAME%.*}"
LOG_FILE="/tmp/${SCRIPT_BASENAME}.log"

STATE_DIR="$HOME/.stirling-pdf-dev"
RECORD_FILE="${STATE_DIR}/stirling-pdf.record"
SERVICE_LOG_DIR="$HOME/Library/Logs/Stirling-PDF-Dev"

BACKEND_PID_FILE="${STATE_DIR}/backend.pid"
FRONTEND_PID_FILE="${STATE_DIR}/frontend.pid"
BACKEND_LOG_FILE="${SERVICE_LOG_DIR}/backend.log"
FRONTEND_LOG_FILE="${SERVICE_LOG_DIR}/frontend.log"

REPO_OWNER="Stirling-Tools"
REPO_NAME="Stirling-PDF"
REPO_REMOTE_GITHUB_URL="https://github.com/${REPO_OWNER}/${REPO_NAME}"
REPO_HTTPS_CLONE_URL="${REPO_REMOTE_GITHUB_URL}.git"
REPO_SSH_CLONE_URL="git@github.com:${REPO_OWNER}/${REPO_NAME}.git"

FRONTEND_URL="http://localhost:5173"
BACKEND_URL="http://localhost:8080"

CADDY_FORMULA="caddy"
CADDYFILE="/tmp/${SCRIPT_BASENAME}.Caddyfile"
CADDY_STATE_FILE="${STATE_DIR}/stirling-pdf-caddy.state"

CADDY_MAP_LABELS=()
CADDY_MAP_DOMAINS=()
CADDY_MAP_UPSTREAMS=()
CADDY_MAP_LOCAL_URLS=()
CADDY_MAP_CHECK_PATHS=()
CADDY_SELECTED_DOMAIN=""
CADDY_SELECTED_TARGET_KEY=""

JAVA_FORMULA="openjdk@21"

PARENT_DIR=""
REPO_DIR=""
INPUT_VALUE=""
# ----------------------------
# 彩色打印函数
# ----------------------------
log()            { printf "%b\n" "$1" | jobs_prompt_tee "$LOG_FILE"; }
# 按当前输出级别记录终端信息，并同步写入脚本日志。
color_echo()     { log "\033[1;32m$1\033[0m"; }
# 按当前输出级别记录终端信息，并同步写入脚本日志。
info_echo()      { log "\033[1;34mℹ $1\033[0m"; }
# 按当前输出级别记录终端信息，并同步写入脚本日志。
success_echo()   { log "\033[1;32m✔ $1\033[0m"; }
# 按当前输出级别记录终端信息，并同步写入脚本日志。
warn_echo()      { log "\033[1;33m⚠ $1\033[0m"; }
# 按当前输出级别记录终端信息，并同步写入脚本日志。
warm_echo()      { log "\033[1;33m$1\033[0m"; }
# 按当前输出级别记录终端信息，并同步写入脚本日志。
note_echo()      { log "\033[1;35m➤ $1\033[0m"; }
# 按当前输出级别记录终端信息，并同步写入脚本日志。
error_echo()     { log "\033[1;31m✖ $1\033[0m"; }
# 按当前输出级别记录终端信息，并同步写入脚本日志。
err_echo()       { log "\033[1;31m$1\033[0m"; }
# 按当前输出级别记录终端信息，并同步写入脚本日志。
debug_echo()     { log "\033[1;35m🐞 $1\033[0m"; }
# 按当前输出级别记录终端信息，并同步写入脚本日志。
highlight_echo() { log "\033[1;36m🔹 $1\033[0m"; }
# 按当前输出级别记录终端信息，并同步写入脚本日志。
gray_echo()      { log "\033[0;90m$1\033[0m"; }
# 按当前输出级别记录终端信息，并同步写入脚本日志。
bold_echo()      { log "\033[1m$1\033[0m"; }
# 按当前输出级别记录终端信息，并同步写入脚本日志。
underline_echo() { log "\033[4m$1\033[0m"; }
# ----------------------------
# 通用工具函数
# ----------------------------
disable_debug_trace() {
  unsetopt XTRACE VERBOSE 2>/dev/null || true
  set +xv 2>/dev/null || true
}
# 封装 read_input 对应的独立处理逻辑。
read_input() {
  disable_debug_trace
  INPUT_VALUE=""
  IFS= read -r INPUT_VALUE
  disable_debug_trace
}
# 封装 pause_enter 对应的独立处理逻辑。
pause_enter() {
  local prompt="${1:-按 [Enter] 继续...}"
  jobs_prompt_output --question printf "%b" "\033[1;33m${prompt}\033[0m"
  read_input
}
# 执行已经拆分完成的独立业务步骤。
run_cmd() {
  info_echo "执行命令：$*"
  "$@" 2>&1 | jobs_prompt_tee "$LOG_FILE"

  local -a log_pipeline_statuses=("${pipestatus[@]}")

  local log_pipeline_code

  local exit_code=${log_pipeline_statuses[1]}

  if (( exit_code == 0 )); then

    for log_pipeline_code in "${log_pipeline_statuses[@]}"; do (( log_pipeline_code == 0 )) || { exit_code=$log_pipeline_code; break; }; done

  fi

  if [[ "$exit_code" -ne 0 ]]; then
    error_echo "命令失败：$*"
  fi

  return "$exit_code"
}
# 封装 trim_text 对应的独立处理逻辑。
trim_text() {
  local text="$1"

  text="${text//$'\r'/}"
  text="${text//$'\n'/}"

  while [[ -n "$text" && "$text" == [[:space:]]* ]]; do
    text="${text#?}"
  done

  while [[ -n "$text" && "$text" == *[[:space:]] ]]; do
    text="${text%?}"
  done

  printf "%s" "$text"
}
# 封装 input_is_space_skip 对应的独立处理逻辑。
input_is_space_skip() {
  local raw="$1"
  local trimmed=""

  trimmed="$(trim_text "$raw")"
  [[ -n "$raw" && -z "$trimmed" ]]
}
# 封装 unwrap_input_text 对应的独立处理逻辑。
unwrap_input_text() {
  local raw="$1"
  raw="$(trim_text "$raw")"

  case "$raw" in
    confirm=*|confirm_raw=*|confirm_value=*|raw_input=*|value=*)
      raw="${raw#*=}"
      raw="$(trim_text "$raw")"
      ;;
  esac

  raw="${(Q)raw}"
  raw="$(trim_text "$raw")"

  printf "%s" "$raw"
}
# 检查当前运行条件是否满足后续流程要求。
is_cancel_input() {
  local value="$1"

  case "$value" in
    q|Q|quit|QUIT|exit|EXIT|cancel|CANCEL)
      return 0
      ;;
    *)
      return 1
      ;;
  esac
}
# 封装 looks_like_path_input 对应的独立处理逻辑。
looks_like_path_input() {
  local value="$1"

  [[ "$value" == /* ]] && return 0
  [[ "$value" == "~"* ]] && return 0
  [[ "$value" == ./* ]] && return 0
  [[ "$value" == ../* ]] && return 0
  [[ "$value" == file://* ]] && return 0
  [[ "$value" == *"/"* ]] && return 0

  return 1
}
# 封装 normalize_local_path 对应的独立处理逻辑。
normalize_local_path() {
  local raw="$1"
  local target_path
  target_path="$(unwrap_input_text "$raw")"

  target_path="${target_path#file://}"
  target_path="${target_path/#\~/$HOME}"
  target_path="${target_path//%20/ }"
  target_path="$(trim_text "$target_path")"

  if [[ -n "$target_path" && "$target_path" != /* ]]; then
    target_path="$PWD/$target_path"
  fi

  printf "%s" "$target_path"
}
# 检查当前运行条件是否满足后续流程要求。
is_dir_empty() {
  local dir="$1"

  [[ -d "$dir" ]] || return 1

  if [[ -z "$(/bin/ls -A "$dir" 2>/dev/null)" ]]; then
    return 0
  fi

  return 1
}
# 封装 derive_repo_paths_from_user_path 对应的独立处理逻辑。
derive_repo_paths_from_user_path() {
  local chosen_path="$1"

  if [[ "${chosen_path:t}" == "$REPO_NAME" ]]; then
    PARENT_DIR="${chosen_path:h}"
    REPO_DIR="$chosen_path"
  else
    PARENT_DIR="$chosen_path"
    REPO_DIR="${chosen_path}/${REPO_NAME}"
  fi
}
# 解析并返回后续流程需要的目标信息。
get_cpu_arch() {
  local machine
  machine="$(uname -m)"

  if [[ "$machine" == "arm64" ]]; then
    echo "arm64"
    return 0
  fi

  if [[ "$(sysctl -in hw.optional.arm64 2>/dev/null || true)" == "1" ]]; then
    echo "arm64"
    return 0
  fi

  echo "x86_64"
}
# 解析并返回后续流程需要的目标信息。
get_profile_file() {
  local shell_path="${SHELL##*/}"

  case "$shell_path" in
    zsh)  echo "$HOME/.zprofile" ;;
    bash) echo "$HOME/.bash_profile" ;;
    *)    echo "$HOME/.profile" ;;
  esac
}
# 收集并校验用户输入，决定后续执行路径。
ask_upgrade() {
  local name="$1"

  info_echo "$name 已安装。是否升级？"
  jobs_prompt_output --question warm_echo "👉 直接按 [Enter]：跳过升级"
  jobs_prompt_output --question warm_echo "👉 输入任意字符后回车：执行升级"
  printf "> "

  read_input
  [[ -n "$INPUT_VALUE" ]]
}
# 封装 inject_shellenv_block 对应的独立处理逻辑。
inject_shellenv_block() {
  local id="$1"
  local profile_file="$2"
  local shellenv="$3"

  local header="# >>> ${id} 环境变量 >>>"
  local footer="# <<< ${id} 环境变量 <<<"

  if [[ -z "$id" || -z "$profile_file" || -z "$shellenv" ]]; then
    error_echo "缺少参数：inject_shellenv_block <id> <profile_file> <shellenv>"
    return 1
  fi

  mkdir -p "$(dirname "$profile_file")"
  touch "$profile_file"

  if grep -Fq "$header" "$profile_file" || grep -Fq "$shellenv" "$profile_file"; then
    info_echo "环境变量已存在：$id"
  else
    {
      echo ""
      echo "$header"
      echo "$shellenv"
      echo "$footer"
    } >> "$profile_file"

    success_echo "已写入环境变量：$profile_file -> $id"
  fi

  eval "$shellenv"
  success_echo "当前终端已生效：$id"
}
# 封装 require_clone_confirmation 对应的独立处理逻辑。
require_clone_confirmation() {
  local title="$1"
  local detail="$2"

  while true; do
    echo ""
    warn_echo "$title"
    warm_echo "$detail"
    warm_echo "目录已经校验通过。"
    jobs_prompt_output --question warm_echo "直接按 [Enter]：确认并开始 clone。"
    warm_echo "输入 r / reselect：重新选择代码目录。"
    warm_echo "也可以直接拖入/输入新的本地目录：脚本会重新校验。"
    warm_echo "输入 q / Q / quit / exit / cancel：取消并退出脚本。"
    printf "> "

    read_input

    local value
    value="$(unwrap_input_text "$INPUT_VALUE")"

    case "$value" in
      "" )
        jobs_prompt_output success_echo "已按回车确认，继续执行。"
        return 0
        ;;
      y|Y|yes|YES|Yes)
        success_echo "已确认，继续执行。"
        return 0
        ;;
      r|R|reselect|RESELECT)
        choose_download_dir "force"
        detail="目标目录：$REPO_DIR"
        continue
        ;;
      q|Q|quit|QUIT|exit|EXIT|cancel|CANCEL)
        warn_echo "已主动取消执行。"
        exit 0
        ;;
      * )
        if looks_like_path_input "$value"; then
          info_echo "检测到你在确认页输入了本地路径，开始重新校验：$value"
          if set_repo_target_from_user_path "$value"; then
            detail="目标目录：$REPO_DIR"
            jobs_prompt_output success_echo "新的目标目录已校验通过。直接按 [Enter] 即可开始 clone。"
          fi
          continue
        fi

        warn_echo "输入内容无法识别，脚本不会继续。"
        jobs_prompt_output warm_echo "直接按 [Enter] 确认，输入 r 重新选择目录，输入 q 取消。"
        continue
        ;;
    esac
  done
}
# 封装 require_yes_for_stash 对应的独立处理逻辑。
require_yes_for_stash() {
  while true; do
    warn_echo "检测到本地存在未提交改动。"
    warm_echo "为了安全更新，建议先自动 stash。"
    warm_echo "请输入 YES：自动 git stash 后继续。"
    jobs_prompt_output --question warm_echo "直接按 [Enter]：跳过本次远程更新，继续使用本地现有代码。"
    warm_echo "输入 q / quit / exit / cancel：取消并退出脚本。"
    printf "> "

    read_input

    local value
    value="$(unwrap_input_text "$INPUT_VALUE")"

    case "$value" in
      YES)
        return 0
        ;;
      "" )
        note_echo "已跳过自动 stash；本次远程更新取消，继续使用本地现有代码。"
        return 1
        ;;
      q|Q|quit|QUIT|exit|EXIT|cancel|CANCEL)
        warn_echo "已主动取消执行。"
        exit 0
        ;;
      * )
        warn_echo "输入内容不是 YES。"
        continue
        ;;
    esac
  done
}
# 收集并校验用户输入，决定后续执行路径。
ask_repo_remote_update() {
  echo ""
  info_echo "检测到已有 Stirling-PDF 本地仓库。是否拉取远程更新？"
  gray_echo "本地仓库：$REPO_DIR"
  jobs_prompt_output --question warm_echo "👉 直接按 [Enter]：跳过拉取更新，立即使用本地现有代码"
  jobs_prompt_output --question warm_echo "👉 输入任意字符后回车：立即拉取远程更新"
  printf "> "

  read_input

  if [[ -z "$INPUT_VALUE" ]]; then
    note_echo "已跳过远程更新，继续使用本地现有代码。"
    return 1
  fi

  success_echo "已选择拉取远程更新。"
  return 0
}
# 展示脚本用途和影响范围，并在执行前等待用户确认。
show_readme() {
  clear
  bold_echo "MacOS Stirling-PDF 本地部署 + Caddy 本地端口域名映射" | jobs_intro_style title
  color_echo "============================================================" | jobs_intro_style title
  note_echo "这个脚本会执行以下动作：" | jobs_intro_style title
  gray_echo "1. 打开脚本后，先主动扫描并关闭旧的 Stirling-PDF 后台进程和 5173/8080 端口占用。" | jobs_intro_style body
  gray_echo "2. 前置自检 Xcode Command Line Tools。" | jobs_intro_style body
  gray_echo "3. 自检 git / clang / make，git 使用 macOS 系统自带，不走 brew 安装。" | jobs_intro_style body
  gray_echo "4. 自检 Homebrew；未安装则按芯片架构安装。" | jobs_intro_style body
  gray_echo "5. 使用 Homebrew 自检安装 node、jenv、${JAVA_FORMULA}、uv、go-task。" | jobs_intro_style body
  gray_echo "6. 读取本地记录文件，并验证本地仓库是否属于官方 Stirling-PDF。" | jobs_intro_style body
  gray_echo "7. 记录无效或首次运行时，要求输入/拖入本地目录。" | jobs_intro_style body
  gray_echo "8. 目录选择阶段：直接回车继续询问；输入空格后回车才使用桌面目录。" | jobs_intro_style body | jobs_prompt_filter
  gray_echo "9. 手动拖入/输入目录时，只允许父目录已存在；末级 Stirling-PDF 目录缺失时自动创建。" | jobs_intro_style body
  gray_echo "10. SSH remote 会被识别为官方仓库，并统一修正为 HTTPS remote。" | jobs_intro_style body
  gray_echo "11. 首次 clone 前进入确认页；目录已校验后直接按 [Enter] 继续，不需要输入 YES。" | jobs_intro_style body | jobs_prompt_filter
  gray_echo "12. 已有仓库时先询问是否拉取远程更新：直接按 [Enter] 跳过；输入任意字符后回车才执行 fetch/pull。" | jobs_intro_style body | jobs_prompt_filter
  gray_echo "13. 进入 Stirling-PDF 后执行 task install 和 task check。" | jobs_intro_style body
  gray_echo "14. 后台静默启动 task backend:dev 和 task frontend:dev。" | jobs_intro_style body
  gray_echo "15. 打开前端地址：${FRONTEND_URL}，并打印后端地址：${BACKEND_URL}。" | jobs_intro_style body
  gray_echo "16. Stirling-PDF 启动完成后，按顺序询问前端、后端两个 Caddy 本地域名 HTTPS 映射。" | jobs_intro_style body
  gray_echo "17. 每个映射项都遵循同一规则：直接按 [Enter] 继续询问；输入一个空格后回车跳过当前项；输入域名后回车立即配置该项。" | jobs_intro_style body | jobs_prompt_filter
  echo "" | jobs_intro_style body
  warn_echo "注意：正常启动脚本会先归零旧后台服务，然后重新启动。" | jobs_intro_style body
  warn_echo "注意：确认自述文件后，会先关闭旧的 Caddy 后台映射，避免历史配置干扰。" | jobs_intro_style body
  warn_echo "手动停止方式仍然保留：重新运行本脚本并追加参数 --stop" | jobs_intro_style body
  gray_echo "例如：" | jobs_intro_style title
  gray_echo "  "${SCRIPT_PATH}" --stop" | jobs_intro_style body
  echo "" | jobs_intro_style body
  note_echo "参考来源：Stirling-PDF 官网 https://www.stirling.com/" | jobs_intro_style body
  note_echo "参考来源：Caddy 官网 https://caddyserver.com/" | jobs_intro_style body
  echo "" | jobs_intro_style body
  warn_echo "代码记录文件：$RECORD_FILE" | jobs_intro_style body
  warn_echo "脚本日志：$LOG_FILE" | jobs_intro_style body
  warm_echo "后端日志：$BACKEND_LOG_FILE" | jobs_intro_style body
  warm_echo "前端日志：$FRONTEND_LOG_FILE" | jobs_intro_style body
  color_echo "============================================================" | jobs_intro_style title
  pause_enter "确认理解后，按 [Enter] 开始..."
}
# ----------------------------
# 进程清理
# ----------------------------
is_pid_running() {
  local pid_file="$1"

  [[ -f "$pid_file" ]] || return 1

  local pid
  pid="$(cat "$pid_file" 2>/dev/null || true)"

  [[ -n "$pid" ]] || return 1
  kill -0 "$pid" >/dev/null 2>&1
}
# 封装 kill_process_tree 对应的独立处理逻辑。
kill_process_tree() {
  local pid="$1"

  [[ -n "$pid" ]] || return 0

  local children
  children="$(pgrep -P "$pid" 2>/dev/null || true)"

  local child
  for child in ${(f)children}; do
    kill_process_tree "$child"
  done

  kill "$pid" >/dev/null 2>&1 || true
}
# 封装 force_kill_process_tree 对应的独立处理逻辑。
force_kill_process_tree() {
  local pid="$1"

  [[ -n "$pid" ]] || return 0

  local children
  children="$(pgrep -P "$pid" 2>/dev/null || true)"

  local child
  for child in ${(f)children}; do
    force_kill_process_tree "$child"
  done

  kill -9 "$pid" >/dev/null 2>&1 || true
}
# 封装 kill_pid_if_running 对应的独立处理逻辑。
kill_pid_if_running() {
  local pid="$1"
  local reason="${2:-进程}"

  [[ -n "$pid" ]] || return 0

  if ! kill -0 "$pid" >/dev/null 2>&1; then
    return 0
  fi

  warn_echo "正在结束${reason}，PID：$pid"
  kill_process_tree "$pid"

  sleep 1

  if kill -0 "$pid" >/dev/null 2>&1; then
    warn_echo "${reason} 未正常退出，执行强制结束：$pid"
    force_kill_process_tree "$pid"
  fi
}
# 封装 stop_by_pid_file 对应的独立处理逻辑。
stop_by_pid_file() {
  local name="$1"
  local pid_file="$2"

  if [[ ! -f "$pid_file" ]]; then
    gray_echo "$name 没有 PID 文件"
    return 0
  fi

  local pid
  pid="$(cat "$pid_file" 2>/dev/null || true)"

  if [[ -z "$pid" ]]; then
    rm -f "$pid_file"
    gray_echo "$name PID 文件为空，已清理"
    return 0
  fi

  kill_pid_if_running "$pid" "$name"
  rm -f "$pid_file"
}
# 封装 kill_processes_by_port 对应的独立处理逻辑。
kill_processes_by_port() {
  local port="$1"
  local label="$2"

  local pids
  pids="$(lsof -ti tcp:"$port" 2>/dev/null || true)"

  if [[ -z "$pids" ]]; then
    gray_echo "$label 端口 $port 未发现占用"
    return 0
  fi

  warn_echo "检测到 $label 端口 $port 被占用，将主动释放。"

  local pid
  for pid in ${(f)pids}; do
    kill_pid_if_running "$pid" "$label 端口占用进程"
  done
}
# 封装 kill_matching_stirling_processes 对应的独立处理逻辑。
kill_matching_stirling_processes() {
  local pattern="$1"
  local label="$2"

  local pids
  pids="$(pgrep -f "$pattern" 2>/dev/null || true)"

  if [[ -z "$pids" ]]; then
    gray_echo "未发现匹配进程：$label"
    return 0
  fi

  local current_pid="$$"
  local pid

  for pid in ${(f)pids}; do
    [[ "$pid" == "$current_pid" ]] && continue
    kill_pid_if_running "$pid" "$label"
  done
}
# 封装 stop_all_stirling_pdf_processes 对应的独立处理逻辑。
stop_all_stirling_pdf_processes() {
  highlight_echo "主动清理旧的 Stirling-PDF 后台服务"

  stop_by_pid_file "frontend:dev" "$FRONTEND_PID_FILE"
  stop_by_pid_file "backend:dev" "$BACKEND_PID_FILE"

  kill_matching_stirling_processes "task frontend:dev" "Stirling-PDF frontend:dev"
  kill_matching_stirling_processes "task backend:dev" "Stirling-PDF backend:dev"

  kill_processes_by_port "5173" "Stirling-PDF 前端"
  kill_processes_by_port "8080" "Stirling-PDF 后端"

  rm -f "$FRONTEND_PID_FILE" "$BACKEND_PID_FILE"

  success_echo "旧后台服务清理完成"
}
# 封装 stop_services 对应的独立处理逻辑。
stop_services() {
  stop_all_stirling_pdf_processes
  stop_stirling_caddy_mapping
}
# 封装 status_services 对应的独立处理逻辑。
status_services() {
  highlight_echo "Stirling-PDF 后台服务状态"

  if is_pid_running "$BACKEND_PID_FILE"; then
    success_echo "backend:dev 正在运行，PID：$(cat "$BACKEND_PID_FILE")"
  else
    warn_echo "backend:dev 未运行"
  fi

  if is_pid_running "$FRONTEND_PID_FILE"; then
    success_echo "frontend:dev 正在运行，PID：$(cat "$FRONTEND_PID_FILE")"
  else
    warn_echo "frontend:dev 未运行"
  fi

  gray_echo "前端地址：$FRONTEND_URL"
  gray_echo "后端地址：$BACKEND_URL"

  if lsof -nP -iTCP:443 -sTCP:LISTEN 2>/dev/null | grep -q '^caddy'; then
    success_echo "Caddy 本地域名映射正在运行"
  else
    warn_echo "Caddy 本地域名映射未运行"
  fi

  if [[ -f "$CADDY_STATE_FILE" ]]; then
    gray_echo "Caddy 映射记录：$CADDY_STATE_FILE"
    grep '^MAP_DOMAIN=' "$CADDY_STATE_FILE" 2>/dev/null | sed 's/^/  /' | jobs_prompt_tee "$LOG_FILE" || true
  fi

  gray_echo "代码记录文件：$RECORD_FILE"
  gray_echo "后端日志：$BACKEND_LOG_FILE"
  gray_echo "前端日志：$FRONTEND_LOG_FILE"
  gray_echo "脚本日志：$LOG_FILE"
}
# ----------------------------
# 记录文件
# ----------------------------
write_record_file() {
  local local_dir="$1"

  mkdir -p "$STATE_DIR"

  STIRLING_PDF_LOCAL_DIR="$local_dir"
  STIRLING_PDF_REMOTE_GITHUB_URL="$REPO_REMOTE_GITHUB_URL"
  STIRLING_PDF_HTTPS_CLONE_URL="$REPO_HTTPS_CLONE_URL"
  STIRLING_PDF_SSH_CLONE_URL="$REPO_SSH_CLONE_URL"
  STIRLING_PDF_RECORD_UPDATED_AT="$(date '+%Y-%m-%d %H:%M:%S')"

  {
    echo "# Stirling-PDF 本地部署记录文件"
    echo "# 由脚本自动生成；如需重选目录，可以删除本文件后重跑脚本。"
    typeset -p STIRLING_PDF_LOCAL_DIR
    typeset -p STIRLING_PDF_REMOTE_GITHUB_URL
    typeset -p STIRLING_PDF_HTTPS_CLONE_URL
    typeset -p STIRLING_PDF_SSH_CLONE_URL
    typeset -p STIRLING_PDF_RECORD_UPDATED_AT
  } > "$RECORD_FILE"

  success_echo "已写入代码记录文件：$RECORD_FILE"
  gray_echo "本地代码地址：$STIRLING_PDF_LOCAL_DIR"
  gray_echo "远程 GitHub 地址：$STIRLING_PDF_REMOTE_GITHUB_URL"
  gray_echo "HTTPS 下载地址：$STIRLING_PDF_HTTPS_CLONE_URL"
  gray_echo "SSH 下载地址：$STIRLING_PDF_SSH_CLONE_URL"
}
# 封装 load_record_file 对应的独立处理逻辑。
load_record_file() {
  if [[ ! -f "$RECORD_FILE" ]]; then
    return 1
  fi

  source "$RECORD_FILE"
  return 0
}
# 检查当前运行条件是否满足后续流程要求。
validate_record_fields() {
  local ok="1"

  if [[ -z "${STIRLING_PDF_LOCAL_DIR:-}" ]]; then
    warn_echo "记录文件缺少：STIRLING_PDF_LOCAL_DIR"
    ok="0"
  fi

  [[ "$ok" == "1" ]]
}
# ----------------------------
# Git 仓库验证
# ----------------------------
canonical_github_repo_key() {
  local url="$1"

  url="$(trim_text "$url")"
  url="${url%#}"
  url="${url%.git}"
  url="${url%/}"

  case "$url" in
    git@github.com:*)
      url="${url#git@github.com:}"
      ;;
    ssh://git@github.com/*)
      url="${url#ssh://git@github.com/}"
      ;;
    https://github.com/*)
      url="${url#https://github.com/}"
      ;;
    http://github.com/*)
      url="${url#http://github.com/}"
      ;;
  esac

  url="${url%/}"
  printf "%s" "${url:l}"
}
# 检查当前运行条件是否满足后续流程要求。
is_expected_stirling_remote_url() {
  local remote_url="$1"
  local actual_key
  local expected_key

  actual_key="$(canonical_github_repo_key "$remote_url")"
  expected_key="${REPO_OWNER:l}/${REPO_NAME:l}"

  [[ "$actual_key" == "$expected_key" ]]
}
# 解析并返回后续流程需要的目标信息。
get_origin_remote_url() {
  local repo_dir="$1"
  git -C "$repo_dir" remote get-url origin 2>/dev/null || true
}
# 检查当前运行条件是否满足后续流程要求。
validate_stirling_repo_dir() {
  local repo_dir="$1"

  [[ -n "$repo_dir" ]] || return 1
  [[ -d "$repo_dir" ]] || return 1
  [[ -d "$repo_dir/.git" ]] || return 1

  local origin_url
  origin_url="$(get_origin_remote_url "$repo_dir")"

  [[ -n "$origin_url" ]] || return 1

  if is_expected_stirling_remote_url "$origin_url"; then
    return 0
  fi

  return 1
}
# 检查当前运行条件是否满足后续流程要求。
ensure_origin_https_remote() {
  local repo_dir="$1"
  local origin_url
  origin_url="$(get_origin_remote_url "$repo_dir")"

  if [[ "$origin_url" == "$REPO_HTTPS_CLONE_URL" ]]; then
    success_echo "origin 已是 HTTPS：$REPO_HTTPS_CLONE_URL"
    return 0
  fi

  if is_expected_stirling_remote_url "$origin_url"; then
    warn_echo "origin 当前不是标准 HTTPS，将自动修正。"
    gray_echo "原 origin：$origin_url"
    gray_echo "新 origin：$REPO_HTTPS_CLONE_URL"

    run_cmd git -C "$repo_dir" remote set-url origin "$REPO_HTTPS_CLONE_URL" || {
      error_echo "origin 修正失败：$repo_dir"
      return 1
    }

    success_echo "origin 已修正为 HTTPS：$REPO_HTTPS_CLONE_URL"
    return 0
  fi

  return 1
}
# 封装 print_repo_validation_failure 对应的独立处理逻辑。
print_repo_validation_failure() {
  local repo_dir="$1"

  if [[ -z "$repo_dir" ]]; then
    warn_echo "记录的代码目录为空。"
    return 0
  fi

  if [[ ! -e "$repo_dir" ]]; then
    warn_echo "记录的代码目录不存在：$repo_dir"
    return 0
  fi

  if [[ ! -d "$repo_dir" ]]; then
    warn_echo "记录路径不是目录：$repo_dir"
    return 0
  fi

  if [[ ! -d "$repo_dir/.git" ]]; then
    warn_echo "记录目录不是 Git 仓库：$repo_dir"
    return 0
  fi

  local origin_url
  origin_url="$(get_origin_remote_url "$repo_dir")"

  if [[ -z "$origin_url" ]]; then
    warn_echo "记录目录是 Git 仓库，但没有 origin remote：$repo_dir"
    return 0
  fi

  warn_echo "记录目录的 origin 不属于官方 Stirling-PDF 仓库：$origin_url"
  warm_echo "只接受与官方仓库相关的地址："
  gray_echo "  $REPO_HTTPS_CLONE_URL"
  gray_echo "  $REPO_SSH_CLONE_URL"
}
# ----------------------------
# Xcode Command Line Tools 自检
# ----------------------------
check_xcode_license() {
  highlight_echo "检查 Xcode / Command Line Tools 授权状态"

  if ! command -v xcodebuild >/dev/null 2>&1; then
    warn_echo "未检测到 xcodebuild，跳过 license 检查"
    return 0
  fi

  local tmp_file
  tmp_file="$(mktemp)"

  if xcodebuild -license check >"$tmp_file" 2>&1; then
    success_echo "Xcode / Command Line Tools license 已接受"
    rm -f "$tmp_file"
    return 0
  fi

  local output
  output="$(cat "$tmp_file" 2>/dev/null || true)"
  rm -f "$tmp_file"

  if echo "$output" | grep -qi "requires Xcode"; then
    warn_echo "当前只有 Command Line Tools，没有完整 Xcode，跳过 xcodebuild license 检查"
    return 0
  fi

  if echo "$output" | grep -qi "active developer directory"; then
    warn_echo "当前 Developer Directory 指向 Command Line Tools，跳过完整 Xcode license 检查"
    return 0
  fi

  warn_echo "检测到 Xcode / Command Line Tools license 可能尚未接受"
  warm_echo "脚本将执行：sudo xcodebuild -license accept"
  pause_enter "按 [Enter] 执行授权..."

  sudo xcodebuild -license accept || {
    error_echo "Xcode license 授权失败"
    err_echo "你可以手动执行：sudo xcodebuild -license accept"
    exit 1
  }

  success_echo "Xcode / Command Line Tools license 已接受"
}
# 检查当前运行条件是否满足后续流程要求。
ensure_xcode_command_line_tools() {
  highlight_echo "自检 Xcode Command Line Tools"

  local dev_dir=""
  dev_dir="$(xcode-select -p 2>/dev/null || true)"

  if [[ -n "$dev_dir" && -d "$dev_dir" ]]; then
    success_echo "已检测到 Developer Directory：$dev_dir"
  else
    warn_echo "未检测到 Xcode Command Line Tools"
    info_echo "正在唤起系统安装器：xcode-select --install"

    xcode-select --install >/dev/null 2>&1 || true

    warm_echo "如果系统弹出安装窗口，请完成安装。"
    pause_enter "安装完成后，按 [Enter] 继续自检..."

    dev_dir="$(xcode-select -p 2>/dev/null || true)"

    if [[ -z "$dev_dir" || ! -d "$dev_dir" ]]; then
      error_echo "Xcode Command Line Tools 仍不可用"
      err_echo "请手动执行：xcode-select --install"
      exit 1
    fi

    success_echo "Xcode Command Line Tools 安装完成：$dev_dir"
  fi

  info_echo "检查 xcrun / git / clang / make 是否可用"

  if ! command -v xcrun >/dev/null 2>&1; then
    error_echo "xcrun 不可用，请重新安装 Xcode Command Line Tools"
    exit 1
  fi

  local required_tools=("git" "clang" "make")
  local tool=""

  for tool in "${required_tools[@]}"; do
    if xcrun -find "$tool" >/dev/null 2>&1; then
      success_echo "$tool 可用：$(xcrun -find "$tool" 2>/dev/null)"
    else
      error_echo "$tool 不可用，Xcode Command Line Tools 可能安装不完整"
      exit 1
    fi
  done

  check_xcode_license

  success_echo "Xcode Command Line Tools 自检完成"
}
# 检查当前运行条件是否满足后续流程要求。
ensure_git() {
  highlight_echo "自检 git"

  if command -v git >/dev/null 2>&1 && git --version >/dev/null 2>&1; then
    success_echo "git 可用：$(command -v git)"
    git --version 2>&1 | jobs_prompt_tee "$LOG_FILE"
    return 0
  fi

  error_echo "git 不可用"
  err_echo "macOS 的 git 应该由 Xcode Command Line Tools 提供，不应该通过 brew 强行安装。"
  err_echo "请执行：xcode-select --install"
  exit 1
}
# ----------------------------
# Homebrew 自检安装
# ----------------------------
find_brew_bin() {
  jobs_brew_find
}
# 执行对应的环境配置或同步处理。
install_homebrew() {
  local jobs_existing_brew=""
  if jobs_existing_brew="$(jobs_brew_find)"; then
    JOBS_HOMEBREW_BIN="$jobs_existing_brew"
    jobs_brew_activate || exit 1
  fi
  local arch
  arch="$(get_cpu_arch)"

  local brew_bin
  brew_bin="$(find_brew_bin 2>/dev/null || true)"

  if [[ -z "$brew_bin" ]]; then
    warn_echo "未检测到 Homebrew，正在安装中...（芯片架构：$arch）"

    if [[ "$arch" == "arm64" ]]; then
      jobs_brew_install_or_exit || {
        error_echo "Homebrew 安装失败（arm64）"
        exit 1
      }
      brew_bin="${JOBS_HOMEBREW_BIN:-$(jobs_brew_find 2>/dev/null || true)}"
    else
      jobs_brew_install_or_exit || {
        error_echo "Homebrew 安装失败（x86_64）"
        exit 1
      }
      brew_bin="${JOBS_HOMEBREW_BIN:-$(jobs_brew_find 2>/dev/null || true)}"
    fi

    success_echo "Homebrew 安装成功"
  else
    success_echo "已检测到 Homebrew：$brew_bin"
  fi

  local profile_file
  profile_file="$(get_profile_file)"

  inject_shellenv_block \
    "homebrew_env" \
    "$profile_file" \
    "eval \"\$(${brew_bin} shellenv)\""

  if ask_upgrade "Homebrew"; then
    info_echo "开始更新 Homebrew..."
    jobs_brew_via_route run_cmd brew update  || exit 1
    jobs_brew_via_route run_cmd brew upgrade || exit 1
    run_cmd brew cleanup || exit 1

    brew doctor 2>&1 | jobs_prompt_tee "$LOG_FILE"
    if [[ "${pipestatus[1]}" -ne 0 ]]; then
      warn_echo "brew doctor 有警告，请按 Homebrew 提示自行处理；脚本继续。"
    fi

    brew -v 2>&1 | jobs_prompt_tee "$LOG_FILE"
    success_echo "Homebrew 更新完成"
  else
    note_echo "已跳过 Homebrew 更新"
  fi
}
# 检查当前运行条件是否满足后续流程要求。
is_formula_installed() {
  local formula="$1"
  local short_name="${formula:t}"

  brew list --formula "$formula" >/dev/null 2>&1 && return 0
  brew list --formula "$short_name" >/dev/null 2>&1 && return 0

  return 1
}
# 检查当前运行条件是否满足后续流程要求。
ensure_brew_formula() {
  local formula="$1"
  local display_name="${2:-$formula}"

  if is_formula_installed "$formula"; then
    success_echo "$display_name 已通过 Homebrew 安装"

    if ask_upgrade "$display_name"; then
      jobs_brew_via_route run_cmd brew upgrade "$formula" || {
        warn_echo "$display_name 升级失败或已经是最新版，脚本继续。"
      }
    else
      note_echo "已跳过 $display_name 升级"
    fi
  else
    warn_echo "未检测到 $display_name，正在安装最新版..."
    jobs_brew_via_route run_cmd brew install "$formula" || {
      error_echo "$display_name 安装失败"
      exit 1
    }
    success_echo "$display_name 安装完成"
  fi
}
# 执行对应的环境配置或同步处理。
setup_java_and_jenv_env() {
  local profile_file
  profile_file="$(get_profile_file)"

  local java_prefix
  java_prefix="$(brew --prefix "$JAVA_FORMULA" 2>/dev/null || true)"

  if [[ -z "$java_prefix" || ! -d "$java_prefix" ]]; then
    error_echo "无法找到 $JAVA_FORMULA 的 Homebrew 安装路径"
    exit 1
  fi

  local java_home="${java_prefix}/libexec/openjdk.jdk/Contents/Home"

  if [[ ! -d "$java_home" ]]; then
    error_echo "JAVA_HOME 不存在：$java_home"
    exit 1
  fi

  inject_shellenv_block \
    "java_openjdk_21_env" \
    "$profile_file" \
    "export JAVA_HOME=\"${java_home}\"
export PATH=\"\$JAVA_HOME/bin:\$PATH\""

  inject_shellenv_block \
    "jenv_env" \
    "$profile_file" \
    "export JENV_ROOT=\"\$HOME/.jenv\"
export PATH=\"\$JENV_ROOT/bin:\$PATH\"
if command -v jenv >/dev/null 2>&1; then
  eval \"\$(jenv init -)\"
fi"

  if command -v jenv >/dev/null 2>&1; then
    jenv add "$java_home" >/dev/null 2>&1 || true
    jenv enable-plugin export >/dev/null 2>&1 || true
    success_echo "jenv 已接入：$java_home"
  else
    warn_echo "jenv 命令暂不可用，但 JAVA_HOME/PATH 已设置"
  fi

  info_echo "当前 Java 版本："
  java -version 2>&1 | jobs_prompt_tee "$LOG_FILE"
}
# 执行对应的环境配置或同步处理。
install_dependencies() {
  highlight_echo "开始自检依赖"

  ensure_git

  ensure_brew_formula "node" "node"
  ensure_brew_formula "jenv" "jenv"
  ensure_brew_formula "$JAVA_FORMULA" "$JAVA_FORMULA"
  ensure_brew_formula "uv" "uv"
  ensure_brew_formula "go-task/tap/go-task" "go-task / task"

  setup_java_and_jenv_env

  success_echo "依赖自检完成"
}
# ----------------------------
# 代码目录选择与验证
# ----------------------------
try_use_recorded_repo_dir() {
  if ! load_record_file; then
    warn_echo "未发现代码记录文件：$RECORD_FILE"
    return 1
  fi

  highlight_echo "读取 Stirling-PDF 代码记录文件"
  gray_echo "记录文件：$RECORD_FILE"

  if ! validate_record_fields; then
    warn_echo "记录文件字段不完整，不能直接复用。"
    return 1
  fi

  gray_echo "记录的本地代码地址：$STIRLING_PDF_LOCAL_DIR"

  if validate_stirling_repo_dir "$STIRLING_PDF_LOCAL_DIR"; then
    REPO_DIR="$STIRLING_PDF_LOCAL_DIR"
    PARENT_DIR="${REPO_DIR:h}"

    success_echo "记录目录验证通过：这是官方 Stirling-PDF 仓库"
    ensure_origin_https_remote "$REPO_DIR" || exit 1
    write_record_file "$REPO_DIR"
    success_echo "将复用该目录，并可按需手动拉取远程更新：$REPO_DIR"
    return 0
  fi

  print_repo_validation_failure "$STIRLING_PDF_LOCAL_DIR"
  warn_echo "本地记录未通过验证，不能复用。"
  return 1
}
# 封装 set_repo_target_from_user_path 对应的独立处理逻辑。
set_repo_target_from_user_path() {
  local user_value="$1"
  local chosen_path
  chosen_path="$(normalize_local_path "$user_value")"

  if [[ -z "$chosen_path" ]]; then
    error_echo "目录解析失败：$user_value"
    return 1
  fi

  derive_repo_paths_from_user_path "$chosen_path"

  if [[ ! -d "$PARENT_DIR" ]]; then
    error_echo "父目录不存在：$PARENT_DIR"
    err_echo "请确认拖入/输入的路径是否正确。脚本只会自动创建最后一级目录：$REPO_NAME。"
    return 1
  fi

  if [[ ! -w "$PARENT_DIR" ]]; then
    error_echo "父目录不可写：$PARENT_DIR"
    return 1
  fi

  if [[ -e "$REPO_DIR" && ! -d "$REPO_DIR" ]]; then
    error_echo "目标路径已存在但不是目录：$REPO_DIR"
    return 1
  fi

  if [[ ! -e "$REPO_DIR" ]]; then
    mkdir "$REPO_DIR" || {
      error_echo "无法创建目标目录：$REPO_DIR"
      return 1
    }
    success_echo "已创建目标目录：$REPO_DIR"
  fi

  if validate_stirling_repo_dir "$REPO_DIR"; then
    ensure_origin_https_remote "$REPO_DIR" || return 1
    write_record_file "$REPO_DIR"
    success_echo "选择的目录验证通过：$REPO_DIR"
    return 0
  fi

  if [[ -d "$REPO_DIR/.git" ]]; then
    print_repo_validation_failure "$REPO_DIR"
    warn_echo "这是一个 Git 仓库，但不是官方 Stirling-PDF 仓库，不能使用。"
    return 1
  fi

  if [[ -d "$REPO_DIR" ]] && ! is_dir_empty "$REPO_DIR"; then
    jobs_prompt_output error_echo "目标目录已存在但不是 Git 仓库，且目录非空：$REPO_DIR"
    err_echo "请换一个目录，或删除/改名该目录后重试。"
    return 1
  fi

  jobs_prompt_output warn_echo "目标目录尚未 clone；下一步确认页直接按 [Enter] 即可开始 clone。"
  gray_echo "待 clone 目录：$REPO_DIR"
  return 0
}
# 收集并校验用户输入，决定后续执行路径。
choose_download_dir_manually() {
  local default_parent="$HOME/Desktop"

  while true; do
    echo ""
    highlight_echo "请选择 Stirling-PDF 代码目录"
    gray_echo "代码记录文件：$RECORD_FILE"
    warm_echo "请拖入/输入一个本地目录。"
    jobs_prompt_output warm_echo "这里必须先选择目录；直接按 [Enter] 不会继续，防止误操作。"
    jobs_prompt_output --question warm_echo "输入一个空格后按 [Enter]：使用桌面目录：$default_parent"
    warm_echo "输入 q / Q / quit / exit / cancel：取消并退出脚本。"
    printf "> "

    read_input

    local raw_input="$INPUT_VALUE"
    local raw_trimmed
    raw_trimmed="$(trim_text "$raw_input")"

    if [[ -z "$raw_input" ]]; then
      jobs_prompt_output warn_echo "检测到空回车，已拦截。请拖入/输入目录，或输入一个空格后回车使用桌面目录。"
      continue
    fi

    if [[ -z "$raw_trimmed" ]]; then
      info_echo "检测到空格输入，使用桌面目录：$default_parent"
      if set_repo_target_from_user_path "$default_parent"; then
        return 0
      fi
      continue
    fi

    local value
    value="$(unwrap_input_text "$raw_input")"

    if is_cancel_input "$value"; then
      warn_echo "已主动取消执行。"
      exit 0
    fi

    if ! looks_like_path_input "$value"; then
      warn_echo "输入内容不像本地路径：$value"
      jobs_prompt_output warm_echo "请拖入/输入本地目录。若要使用桌面目录，请输入一个空格后按 Enter。"
      continue
    fi

    local chosen_path
    chosen_path="$(normalize_local_path "$value")"
    info_echo "已输入本地路径：$chosen_path"

    if set_repo_target_from_user_path "$chosen_path"; then
      return 0
    fi
  done
}
# 收集并校验用户输入，决定后续执行路径。
choose_download_dir() {
  local mode="${1:-normal}"

  if [[ "$mode" != "force" ]]; then
    if try_use_recorded_repo_dir; then
      return 0
    fi
  fi

  choose_download_dir_manually
}
# ----------------------------
# Git clone / 更新到最新
# ----------------------------
get_remote_default_branch() {
  git -C "$REPO_DIR" remote set-head origin -a >/dev/null 2>&1 || true

  local branch
  branch="$(git -C "$REPO_DIR" symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null || true)"
  branch="${branch#origin/}"

  if [[ -z "$branch" ]]; then
    branch="main"
  fi

  echo "$branch"
}
# 检查当前运行条件是否满足后续流程要求。
ensure_clean_or_stash() {
  local status_output
  status_output="$(git -C "$REPO_DIR" status --porcelain 2>/dev/null || true)"

  if [[ -z "$status_output" ]]; then
    return 0
  fi

  require_yes_for_stash || return 1

  run_cmd git -C "$REPO_DIR" stash push -u -m "auto-stash before Stirling-PDF update $(date '+%Y-%m-%d %H:%M:%S')" || {
    warn_echo "自动 stash 失败；本次远程更新取消，继续使用本地现有代码。"
    return 1
  }

  success_echo "本地改动已 stash。需要恢复时可进入仓库执行：git stash list / git stash pop"
  return 0
}
# 检查当前运行条件是否满足后续流程要求。
ensure_branch_ready_for_update() {
  UPDATE_CURRENT_BRANCH=""

  local current_branch
  current_branch="$(git -C "$REPO_DIR" symbolic-ref --quiet --short HEAD 2>/dev/null || true)"

  local target_branch
  target_branch="$(get_remote_default_branch)"

  if [[ -z "$current_branch" ]]; then
    warn_echo "当前仓库处于 detached HEAD，尝试切回远端默认分支：$target_branch"
    run_cmd git -C "$REPO_DIR" checkout -B "$target_branch" "origin/$target_branch" || return 1
    current_branch="$target_branch"
  fi

  if [[ "$current_branch" != "$target_branch" ]]; then
    warn_echo "当前分支：$current_branch；远端默认分支：$target_branch"
    jobs_prompt_output --question warm_echo "👉 直接按 [Enter]：继续检查并更新当前分支"
    jobs_prompt_output --question warm_echo "👉 输入任意字符后回车：切换到远端默认分支 $target_branch"
    printf "> "

    read_input

    if [[ -n "$INPUT_VALUE" ]]; then
      run_cmd git -C "$REPO_DIR" checkout "$target_branch" || run_cmd git -C "$REPO_DIR" checkout -B "$target_branch" "origin/$target_branch" || return 1
      current_branch="$target_branch"
    fi
  fi

  local upstream_ref="origin/$current_branch"

  if ! git -C "$REPO_DIR" rev-parse --verify "$upstream_ref" >/dev/null 2>&1; then
    warn_echo "远端不存在当前分支：$upstream_ref"
    warn_echo "尝试切换到远端默认分支：$target_branch"
    run_cmd git -C "$REPO_DIR" checkout "$target_branch" || run_cmd git -C "$REPO_DIR" checkout -B "$target_branch" "origin/$target_branch" || return 1
    current_branch="$target_branch"
  fi

  UPDATE_CURRENT_BRANCH="$current_branch"
  return 0
}
# 执行对应的环境配置或同步处理。
update_existing_repo_to_latest() {
  if ! validate_stirling_repo_dir "$REPO_DIR"; then
    print_repo_validation_failure "$REPO_DIR"
    error_echo "当前目录未通过官方 Stirling-PDF 仓库验证，拒绝更新。"
    exit 1
  fi

  success_echo "已验证 Git 仓库：$REPO_DIR"
  success_echo "origin：$(get_origin_remote_url "$REPO_DIR")"
  ensure_origin_https_remote "$REPO_DIR" || exit 1
  write_record_file "$REPO_DIR"

  if ! ask_repo_remote_update; then
    return 0
  fi

  run_cmd git -C "$REPO_DIR" fetch --progress --prune origin || {
    warn_echo "git fetch 失败，已跳过本次远程更新；继续使用本地现有代码。"
    return 0
  }

  local current_branch
  if ! ensure_branch_ready_for_update; then
    warn_echo "分支检查/切换失败，已跳过本次远程更新；继续使用本地现有代码。"
    return 0
  fi
  current_branch="$UPDATE_CURRENT_BRANCH"
  local upstream_ref="origin/$current_branch"

  local local_hash
  local remote_hash
  local base_hash

  local_hash="$(git -C "$REPO_DIR" rev-parse HEAD 2>/dev/null || true)"
  remote_hash="$(git -C "$REPO_DIR" rev-parse "$upstream_ref" 2>/dev/null || true)"
  base_hash="$(git -C "$REPO_DIR" merge-base HEAD "$upstream_ref" 2>/dev/null || true)"

  if [[ -z "$local_hash" || -z "$remote_hash" || -z "$base_hash" ]]; then
    warn_echo "无法判断本地与远端提交关系，已跳过本次远程更新；继续使用本地现有代码。"
    return 0
  fi

  if [[ "$local_hash" == "$remote_hash" ]]; then
    success_echo "本地代码已经是最新：$current_branch"
    return 0
  fi

  if [[ "$local_hash" == "$base_hash" ]]; then
    info_echo "检测到远程有更新，开始拉取：$upstream_ref"
    if ! ensure_clean_or_stash; then
      return 0
    fi

    run_cmd git -C "$REPO_DIR" pull --progress --ff-only origin "$current_branch" || {
      warn_echo "git pull --ff-only 失败，已跳过本次远程更新；继续使用本地现有代码。"
      return 0
    }
    success_echo "代码已更新到远程最新"
    return 0
  fi

  if [[ "$remote_hash" == "$base_hash" ]]; then
    warn_echo "本地分支领先远端，远端没有需要拉取的新提交。"
    warn_echo "脚本不会自动 push，也不会重置你的本地提交。"
    return 0
  fi

  warn_echo "本地分支和远端分支已经分叉。"
  jobs_prompt_output --question warm_echo "直接按 [Enter]：跳过远程更新，继续使用本地现有代码。"
  jobs_prompt_output --question warm_echo "输入 YES 后回车：强制重置到 $upstream_ref。"
  printf "> "

  read_input
  local reset_confirm
  reset_confirm="$(unwrap_input_text "$INPUT_VALUE")"

  if [[ "$reset_confirm" == "YES" ]]; then
    if ! ensure_clean_or_stash; then
      return 0
    fi

    warn_echo "执行强制重置：git reset --hard $upstream_ref"
    run_cmd git -C "$REPO_DIR" reset --hard "$upstream_ref" || {
      warn_echo "git reset --hard 失败，已跳过本次远程更新；继续使用本地现有代码。"
      return 0
    }
    success_echo "代码已强制同步到远端最新"
  else
    note_echo "已跳过分叉处理，继续使用本地现有代码。"
  fi
}
# 封装 clone_or_update_repo 对应的独立处理逻辑。
clone_or_update_repo() {
  highlight_echo "准备 Stirling-PDF 源码"

  if validate_stirling_repo_dir "$REPO_DIR"; then
    update_existing_repo_to_latest
    success_echo "源码准备完成：$REPO_DIR"
    return 0
  fi

  if [[ -d "$REPO_DIR/.git" ]]; then
    print_repo_validation_failure "$REPO_DIR"
    error_echo "目标目录是 Git 仓库，但不是官方 Stirling-PDF 仓库，拒绝继续。"
    exit 1
  fi

  if [[ -e "$REPO_DIR" && ! -d "$REPO_DIR" ]]; then
    error_echo "目标路径已存在但不是目录：$REPO_DIR"
    exit 1
  fi

  if [[ -d "$REPO_DIR" ]] && ! is_dir_empty "$REPO_DIR"; then
    jobs_prompt_output error_echo "目标目录已存在但不是 Git 仓库，且目录非空：$REPO_DIR"
    exit 1
  fi

  require_clone_confirmation \
    "即将首次 clone Stirling-PDF 源码" \
    "目标目录：$REPO_DIR"

  info_echo "开始 clone：$REPO_HTTPS_CLONE_URL"
  run_cmd git clone --progress --depth=1 "$REPO_HTTPS_CLONE_URL" "$REPO_DIR" || {
    error_echo "git clone 失败"
    exit 1
  }

  if ! validate_stirling_repo_dir "$REPO_DIR"; then
    error_echo "clone 完成后仓库验证失败，请检查：$REPO_DIR"
    exit 1
  fi

  ensure_origin_https_remote "$REPO_DIR" || exit 1
  write_record_file "$REPO_DIR"

  success_echo "源码下载完成：$REPO_DIR"
  success_echo "源码准备完成：$REPO_DIR"
}
# ----------------------------
# Stirling-PDF 自检与启动
# ----------------------------
run_stirling_checks() {
  highlight_echo "开始 Stirling-PDF 自检"

  cd "$REPO_DIR" || {
    error_echo "无法进入目录：$REPO_DIR"
    exit 1
  }

  if ! command -v task >/dev/null 2>&1; then
    error_echo "未找到 task 命令，请确认 go-task 已安装"
    exit 1
  fi

  run_cmd task install || {
    error_echo "task install 失败"
    exit 1
  }

  run_cmd task check || {
    error_echo "task check 失败"
    exit 1
  }

  success_echo "Stirling-PDF 自检完成"
}
# 封装 start_background_task 对应的独立处理逻辑。
start_background_task() {
  local name="$1"
  local pid_file="$2"
  local log_file="$3"
  shift 3

  info_echo "后台静默启动 $name ..."
  gray_echo "$name 日志：$log_file"

  (
    cd "$REPO_DIR" || exit 1

    nohup "$@" >> "$log_file" 2>&1 &
    local pid=$!
    echo "$pid" > "$pid_file"
    disown "$pid" 2>/dev/null || true
  )

  sleep 1

  if is_pid_running "$pid_file"; then
    local new_pid
    new_pid="$(cat "$pid_file")"
    success_echo "$name 启动成功，PID：$new_pid"
  else
    error_echo "$name 启动失败，请查看日志：$log_file"
    exit 1
  fi
}
# 封装 start_dev_services 对应的独立处理逻辑。
start_dev_services() {
  highlight_echo "启动 Stirling-PDF 后端和前端"

  mkdir -p "$SERVICE_LOG_DIR"

  start_background_task \
    "backend:dev" \
    "$BACKEND_PID_FILE" \
    "$BACKEND_LOG_FILE" \
    task backend:dev

  start_background_task \
    "frontend:dev" \
    "$FRONTEND_PID_FILE" \
    "$FRONTEND_LOG_FILE" \
    task frontend:dev

  success_echo "后端和前端已在后台运行"
}
# 封装 wait_for_port 对应的独立处理逻辑。
wait_for_port() {
  local port="$1"
  local max_seconds="${2:-60}"
  local i=0

  info_echo "等待端口 $port 就绪..."

  while (( i < max_seconds )); do
    if nc -z 127.0.0.1 "$port" >/dev/null 2>&1; then
      success_echo "端口 $port 已就绪"
      return 0
    fi

    sleep 1
    (( i++ ))
  done

  warn_echo "等待端口 $port 超时，浏览器仍会尝试打开。"
  return 1
}
# 封装 open_frontend 对应的独立处理逻辑。
open_frontend() {
  wait_for_port 5173 60 || true

  info_echo "前端地址：$FRONTEND_URL"
  info_echo "后端地址：$BACKEND_URL"
  info_echo "正在打开浏览器：$FRONTEND_URL"

  open "$FRONTEND_URL" || {
    warn_echo "自动打开浏览器失败，请手动访问：$FRONTEND_URL"
  }
}
# ----------------------------
# Caddy 本地域名 HTTPS 映射
# ----------------------------
escape_sed_pattern() {
  printf "%s" "$1" | sed 's/[.[\*^$()+?{}|\\]/\\&/g'
}
# 封装 read_caddy_state_domains 对应的独立处理逻辑。
read_caddy_state_domains() {
  [[ -f "$CADDY_STATE_FILE" ]] || return 0
  grep '^MAP_DOMAIN=' "$CADDY_STATE_FILE" 2>/dev/null | sed 's/^MAP_DOMAIN=//' || true
}
# 编排完整业务流程，复杂步骤继续下沉到职责明确的函数。
remove_hosts_domain() {
  local domain="$1"
  domain="$(trim_text "$domain")"
  [[ -n "$domain" ]] || return 0

  local escaped_domain
  escaped_domain="$(escape_sed_pattern "$domain")"
  sudo sed -i '' "/[[:space:]]${escaped_domain}$/d" /etc/hosts 2>/dev/null || true
}
# 封装 stop_stirling_caddy_mapping 对应的独立处理逻辑。
stop_stirling_caddy_mapping() {
  highlight_echo "关闭旧的 Caddy 后台映射"

  local old_domains
  old_domains="$(read_caddy_state_domains)"

  if command -v caddy >/dev/null 2>&1; then
    sudo caddy stop >> "$LOG_FILE" 2>&1 || true
  else
    gray_echo "未检测到 Caddy 命令，跳过 Caddy stop。"
  fi

  sleep 1

  if pgrep -x caddy >/dev/null 2>&1; then
    warn_echo "仍检测到 Caddy 进程，正在强制结束旧后台映射。"
    sudo pkill -x caddy >> "$LOG_FILE" 2>&1 || true
    sleep 1
  fi

  local domain
  for domain in ${(f)old_domains}; do
    [[ -n "$domain" ]] || continue
    remove_hosts_domain "$domain"
    info_echo "已清理上次记录的 hosts：$domain"
  done

  rm -f "$CADDY_STATE_FILE" 2>/dev/null || true
  success_echo "旧 Caddy 后台映射清理完成"
}
# 检查当前运行条件是否满足后续流程要求。
ensure_caddy() {
  highlight_echo "自检 Caddy"
  ensure_brew_formula "$CADDY_FORMULA" "Caddy"

  if ! command -v caddy >/dev/null 2>&1; then
    error_echo "Caddy 安装后仍不可用，请检查 Homebrew 环境变量。"
    exit 1
  fi

  success_echo "Caddy 可用：$(command -v caddy)"
  caddy version 2>&1 | jobs_prompt_tee "$LOG_FILE"
}
# 编排完整业务流程，复杂步骤继续下沉到职责明确的函数。
normalize_caddy_domain() {
  local raw="$1"
  raw="$(trim_text "$raw")"
  raw="${raw#http://}"
  raw="${raw#https://}"
  raw="${raw%%/*}"
  raw="${raw%%:*}"
  raw="$(printf "%s" "$raw" | tr '[:upper:]' '[:lower:]')"

  [[ -n "$raw" ]] || return 1
  [[ "$raw" != "localhost" ]] || return 1
  echo "$raw" | grep -Eq '^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?(\.[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?)+$' || return 1

  printf "%s" "$raw"
}
# 编排完整业务流程，复杂步骤继续下沉到职责明确的函数。
prompt_caddy_domain() {
  local label="$1"
  local local_url="${2:-}"
  local raw=""
  local domain=""
  CADDY_SELECTED_DOMAIN=""

  while true; do
    highlight_echo "配置 ${label} Caddy 本地域名映射"
    [[ -n "$local_url" ]] && gray_echo "本地地址：$local_url"
    case "$label" in
      前端) gray_echo "示例：jobs.pdf.com / jobs.pdf.test" ;;
      后端) gray_echo "示例：api.jobs.pdf.com / api.jobs.pdf.test" ;;
      *)    gray_echo "示例：jobs.pdf.com / jobs.pdf.test" ;;
    esac
    jobs_prompt_output --question warm_echo "直接按 [Enter]：不跳过，继续等待输入${label}域名"
    jobs_prompt_output --question warm_echo "输入一个空格后回车：跳过${label}映射"
    jobs_prompt_output --question warm_echo "输入域名后回车：立即配置${label}映射"
    printf "> "

    read_input
    raw="$INPUT_VALUE"

    if [[ -z "$raw" ]]; then
      jobs_prompt_output warn_echo "检测到空回车，已拦截。若要跳过${label}映射，请输入一个空格后回车。"
      continue
    fi

    if input_is_space_skip "$raw"; then
      note_echo "已跳过${label}映射。"
      return 1
    fi

    raw="$(trim_text "$raw")"
    domain="$(normalize_caddy_domain "$raw" 2>/dev/null || true)"

    if [[ -z "$domain" ]]; then
      jobs_prompt_output warn_echo "域名格式不合法，请重新输入；若要跳过${label}映射，请输入一个空格后回车。"
      continue
    fi

    if [[ "$domain" == *.com ]]; then
      warn_echo ".com 是公网 TLD，本机开发更建议使用 .test。当前仍按你的输入继续。"
    fi

    CADDY_SELECTED_DOMAIN="$domain"
    return 0
  done
}
# 封装 caddy_target_upstream 对应的独立处理逻辑。
caddy_target_upstream() {
  local target_key="$1"
  case "$target_key" in
    frontend) printf "127.0.0.1:5173" ;;
    backend)  printf "127.0.0.1:8080" ;;
    *) return 1 ;;
  esac
}
# 封装 caddy_target_url 对应的独立处理逻辑。
caddy_target_url() {
  local target_key="$1"
  case "$target_key" in
    frontend) printf "%s" "$FRONTEND_URL" ;;
    backend)  printf "%s" "$BACKEND_URL" ;;
    *) return 1 ;;
  esac
}
# 封装 caddy_target_label 对应的独立处理逻辑。
caddy_target_label() {
  local target_key="$1"
  case "$target_key" in
    frontend) printf "前端" ;;
    backend)  printf "后端" ;;
    *) return 1 ;;
  esac
}
# 封装 caddy_target_check_path 对应的独立处理逻辑。
caddy_target_check_path() {
  local target_key="$1"
  case "$target_key" in
    frontend) printf "/" ;;
    backend)  printf "/api/v1/info/status" ;;
    *) printf "/" ;;
  esac
}
# 检查当前运行条件是否满足后续流程要求。
check_caddy_local_service_once() {
  local target_key="$1"
  local label local_url check_url http_code
  label="$(caddy_target_label "$target_key")"
  local_url="$(caddy_target_url "$target_key")"

  case "$target_key" in
    frontend) check_url="http://127.0.0.1:5173/" ;;
    backend)  check_url="http://127.0.0.1:8080/api/v1/info/status" ;;
    *)        check_url="$local_url" ;;
  esac

  http_code="$(curl --noproxy '*' -s -o /dev/null -w '%{http_code}' --max-time 8 "$check_url" 2>/dev/null || echo '000')"

  if [[ "$http_code" == 2* || "$http_code" == 3* || "$http_code" == 4* ]]; then
    success_echo "${label}本地服务可访问：$local_url（HTTP $http_code）"
    return 0
  fi

  warn_echo "${label}本地服务当前不可访问：$local_url（HTTP $http_code）"
  return 1
}
# 封装 add_caddy_mapping 对应的独立处理逻辑。
add_caddy_mapping() {
  local target_key="$1"
  local label upstream local_url check_path domain

  label="$(caddy_target_label "$target_key")"
  upstream="$(caddy_target_upstream "$target_key")"
  local_url="$(caddy_target_url "$target_key")"
  check_path="$(caddy_target_check_path "$target_key")"

  prompt_caddy_domain "$label" "$local_url" || return 1
  domain="$CADDY_SELECTED_DOMAIN"

  check_caddy_local_service_once "$target_key" || warn_echo "${label}本地服务当前不可访问，仍继续生成映射；如果服务未启动，浏览器会看到 502。"

  CADDY_MAP_LABELS+=("$label")
  CADDY_MAP_DOMAINS+=("$domain")
  CADDY_MAP_UPSTREAMS+=("$upstream")
  CADDY_MAP_LOCAL_URLS+=("$local_url")
  CADDY_MAP_CHECK_PATHS+=("$check_path")

  success_echo "已加入映射：${label} ${local_url} -> https://${domain}/"
  return 0
}
# 封装 collect_caddy_mappings 对应的独立处理逻辑。
collect_caddy_mappings() {
  local target_key=""

  CADDY_MAP_LABELS=()
  CADDY_MAP_DOMAINS=()
  CADDY_MAP_UPSTREAMS=()
  CADDY_MAP_LOCAL_URLS=()
  CADDY_MAP_CHECK_PATHS=()

  highlight_echo "Caddy 本地域名 HTTPS 映射配置"
  gray_echo "将按固定顺序询问两个页面：前端 ${FRONTEND_URL}，后端 ${BACKEND_URL}。"
  jobs_prompt_output gray_echo "每一项都可以单独跳过：输入一个空格后回车即可。"

  for target_key in frontend backend; do
    echo ""
    add_caddy_mapping "$target_key" || true
  done

  (( ${#CADDY_MAP_DOMAINS[@]} > 0 ))
}
# 封装 write_caddy_hosts 对应的独立处理逻辑。
write_caddy_hosts() {
  highlight_echo "写入 /etc/hosts"

  local domain
  for domain in "${CADDY_MAP_DOMAINS[@]}"; do
    remove_hosts_domain "$domain"
    echo "127.0.0.1 $domain" | sudo tee -a /etc/hosts >/dev/null || {
      error_echo "写入 /etc/hosts 失败：$domain"
      exit 1
    }
    success_echo "已写入：127.0.0.1 $domain"
    dscacheutil -q host -a name "$domain" 2>&1 | jobs_prompt_tee "$LOG_FILE" || true
  done

  dscacheutil -flushcache 2>/dev/null || true
  sudo killall -HUP mDNSResponder 2>/dev/null || true
}
# 执行对应的环境配置或同步处理。
sync_caddy_proxy_bypass() {
  highlight_echo "同步系统代理绕过列表"

  local services
  services="$(networksetup -listallnetworkservices 2>/dev/null | tail -n +2 || true)"
  if [[ -z "$services" ]]; then
    warn_echo "未读取到网络服务列表，跳过代理绕过同步。"
    return 0
  fi

  local svc
  while IFS= read -r svc; do
    svc="$(trim_text "$svc")"
    [[ -n "$svc" ]] || continue
    [[ "$svc" == \** ]] && continue

    local existing_raw
    existing_raw="$(networksetup -getproxybypassdomains "$svc" 2>/dev/null | grep -v "There aren't any" || true)"

    local -a items unique
    items=()
    unique=()

    local line
    while IFS= read -r line; do
      line="$(trim_text "$line")"
      [[ -n "$line" ]] && items+=("$line")
    done <<< "$existing_raw"

    items+=("localhost" "127.0.0.1" "127.0.0.0/8" "::1")

    local domain root_domain
    for domain in "${CADDY_MAP_DOMAINS[@]}"; do
      items+=("$domain")
      root_domain="$(printf "%s" "$domain" | awk -F. '{if (NF>=2) print $(NF-1)"."$NF; else print $0}')"
      [[ -n "$root_domain" ]] && items+=("*.${root_domain}")
    done

    local item exists old
    for item in "${items[@]}"; do
      item="$(trim_text "$item")"
      [[ -n "$item" ]] || continue
      exists="0"
      for old in "${unique[@]}"; do
        [[ "$old" == "$item" ]] && exists="1" && break
      done
      [[ "$exists" == "0" ]] && unique+=("$item")
    done

    if networksetup -setproxybypassdomains "$svc" "${unique[@]}" >> "$LOG_FILE" 2>&1; then
      success_echo "已更新代理绕过：$svc"
    else
      warn_echo "代理绕过更新失败，已跳过：$svc"
    fi
  done <<< "$services"
}
# 封装 generate_stirling_caddyfile 对应的独立处理逻辑。
generate_stirling_caddyfile() {
  highlight_echo "生成 Caddyfile"

  {
    cat <<'EOF_CADDY_HEAD' | jobs_prompt_filter
{
	# 封装 servers 对应的独立处理逻辑。
	servers {
		protocols h1 h2
	}
}
EOF_CADDY_HEAD
    echo ""

    local total idx domain upstream
    total=${#CADDY_MAP_DOMAINS[@]}
    for (( idx = 1; idx <= total; idx++ )); do
      domain="${CADDY_MAP_DOMAINS[$idx]}"
      upstream="${CADDY_MAP_UPSTREAMS[$idx]}"
      cat <<EOF_CADDY_SITE | jobs_prompt_filter
${domain} {
	tls internal

	# 封装 header 对应的独立处理逻辑。
	header {
		-Alt-Svc
	}

	reverse_proxy ${upstream} {
		header_up Host {upstream_hostport}
		header_up X-Forwarded-Proto https
	}
}

EOF_CADDY_SITE
    done
  } > "$CADDYFILE"

  caddy fmt --overwrite "$CADDYFILE" >> "$LOG_FILE" 2>&1 || true

  success_echo "Caddyfile 已生成：$CADDYFILE"
  gray_echo "----------------------------------------"
  cat "$CADDYFILE" | jobs_prompt_tee "$LOG_FILE"
  gray_echo "----------------------------------------"
}
# 封装 save_stirling_caddy_state 对应的独立处理逻辑。
save_stirling_caddy_state() {
  {
    local total idx
    total=${#CADDY_MAP_DOMAINS[@]}
    for (( idx = 1; idx <= total; idx++ )); do
      echo "MAP_DOMAIN=${CADDY_MAP_DOMAINS[$idx]}"
      echo "LOCAL_UPSTREAM=${CADDY_MAP_UPSTREAMS[$idx]}"
      echo "LABEL=${CADDY_MAP_LABELS[$idx]}"
      echo "---"
    done
    echo "CADDYFILE=$CADDYFILE"
  } > "$CADDY_STATE_FILE"
}
# 执行已经拆分完成的独立业务步骤。
run_caddy_command_with_timeout() {
  local seconds="$1"
  shift

  "$@" >> "$LOG_FILE" 2>&1 &
  local cmd_pid=$!
  local waited=0

  while kill -0 "$cmd_pid" 2>/dev/null; do
    if (( waited >= seconds )); then
      kill -TERM "$cmd_pid" 2>/dev/null || true
      sleep 1
      kill -KILL "$cmd_pid" 2>/dev/null || true
      wait "$cmd_pid" 2>/dev/null || true
      return 124
    fi

    sleep 1
    waited=$((waited + 1))
  done

  wait "$cmd_pid"
  return $?
}
# 封装 wait_for_caddy_443 对应的独立处理逻辑。
wait_for_caddy_443() {
  local waited=0
  while (( waited < 10 )); do
    if sudo lsof -nP -iTCP:443 -sTCP:LISTEN 2>/dev/null | grep -q '^caddy'; then
      return 0
    fi
    sleep 1
    waited=$((waited + 1))
  done
  return 1
}
# 封装 start_stirling_caddy_background 对应的独立处理逻辑。
start_stirling_caddy_background() {
  highlight_echo "启动 Caddy HTTPS 反向代理"
  info_echo "正在后台启动 Caddy，详细日志写入：$LOG_FILE"

  sudo -v || {
    error_echo "管理员权限已失效，无法启动 Caddy。"
    return 1
  }

  local start_rc=0
  run_caddy_command_with_timeout 20 sudo caddy start --config "$CADDYFILE" --adapter caddyfile
  start_rc=$?

  if [[ "$start_rc" == "124" ]]; then
    error_echo "Caddy 启动命令超时，已终止。最近日志如下："
    tail -n 80 "$LOG_FILE"
    return 1
  elif [[ "$start_rc" != "0" ]]; then
    error_echo "Caddy 启动失败。最近日志如下："
    tail -n 80 "$LOG_FILE"
    return 1
  fi

  if ! wait_for_caddy_443; then
    error_echo "Caddy 未成功监听 443。最近日志如下："
    tail -n 80 "$LOG_FILE"
    return 1
  fi

  run_caddy_command_with_timeout 15 sudo caddy trust || warn_echo "Caddy trust 未完成或无需重复执行；如浏览器证书异常再手动执行：sudo caddy trust"

  success_echo "Caddy 已在后台运行"
  sudo lsof -nP -iTCP:443 -sTCP:LISTEN 2>/dev/null | jobs_prompt_tee "$LOG_FILE" || true
  return 0
}
# 封装 post_check_stirling_caddy_mappings 对应的独立处理逻辑。
post_check_stirling_caddy_mappings() {
  highlight_echo "Caddy 映射自检"

  local total idx label domain check_path http_code url
  total=${#CADDY_MAP_DOMAINS[@]}

  for (( idx = 1; idx <= total; idx++ )); do
    label="${CADDY_MAP_LABELS[$idx]}"
    domain="${CADDY_MAP_DOMAINS[$idx]}"
    check_path="${CADDY_MAP_CHECK_PATHS[$idx]}"
    url="https://${domain}${check_path}"

    http_code="$(curl --noproxy '*' -k -s -o /dev/null -w '%{http_code}' --max-time 8 "$url" 2>/dev/null || echo '000')"

    if [[ "$http_code" == 2* || "$http_code" == 3* ]]; then
      success_echo "${label} HTTPS 映射可访问：$url（HTTP $http_code）"
    elif [[ "$http_code" == "403" ]]; then
      warn_echo "${label} HTTPS 返回 403。若目标是 Vite，请检查 allowedHosts 或 Caddy Host 转发。"
    elif [[ "$http_code" == "502" ]]; then
      warn_echo "${label} HTTPS 返回 502。通常是本地服务已退出或端口不可访问。"
    else
      warn_echo "${label} HTTPS 自检返回 HTTP $http_code，可用 curl -vk $url 继续排查。"
    fi
  done
}
# 封装 open_caddy_mapping_urls 对应的独立处理逻辑。
open_caddy_mapping_urls() {
  local domain
  for domain in "${CADDY_MAP_DOMAINS[@]}"; do
    open "https://${domain}/" >/dev/null 2>&1 || true
  done
}
# 封装 restart_frontend_for_caddy_allowed_hosts_if_needed 对应的独立处理逻辑。
restart_frontend_for_caddy_allowed_hosts_if_needed() {
  local -a domains
  domains=()

  local total idx
  total=${#CADDY_MAP_DOMAINS[@]}
  for (( idx = 1; idx <= total; idx++ )); do
    if [[ "${CADDY_MAP_LABELS[$idx]}" == "前端" ]]; then
      domains+=("${CADDY_MAP_DOMAINS[$idx]}")
    fi
  done

  (( ${#domains[@]} > 0 )) || return 0

  local allowed_hosts
  allowed_hosts="${(j:,:)domains}"

  highlight_echo "检测到前端域名映射，重启 frontend:dev 并注入 Vite allowed host"
  info_echo "__VITE_ADDITIONAL_SERVER_ALLOWED_HOSTS=${allowed_hosts}"

  stop_by_pid_file "frontend:dev" "$FRONTEND_PID_FILE"
  kill_matching_stirling_processes "task frontend:dev" "Stirling-PDF frontend:dev"
  kill_processes_by_port "5173" "Stirling-PDF 前端"

  start_background_task \
    "frontend:dev" \
    "$FRONTEND_PID_FILE" \
    "$FRONTEND_LOG_FILE" \
    env "__VITE_ADDITIONAL_SERVER_ALLOWED_HOSTS=${allowed_hosts}" task frontend:dev

  wait_for_port 5173 60 || true
  success_echo "frontend:dev 已按 Caddy 映射域名重新启动"
}
# 执行已经拆分完成的独立业务步骤。
run_caddy_mapping_flow() {
  echo ""

  if ! collect_caddy_mappings; then
    note_echo "前端和后端映射均已跳过，Caddy 本地域名映射流程结束。"
    return 0
  fi

  ensure_caddy
  restart_frontend_for_caddy_allowed_hosts_if_needed

  write_caddy_hosts
  sync_caddy_proxy_bypass
  generate_stirling_caddyfile
  save_stirling_caddy_state

  if start_stirling_caddy_background; then
    post_check_stirling_caddy_mappings
    open_caddy_mapping_urls
    echo ""
    highlight_echo "Caddy 本地域名映射完成"
    local total idx
    total=${#CADDY_MAP_DOMAINS[@]}
    for (( idx = 1; idx <= total; idx++ )); do
      success_echo "${CADDY_MAP_LABELS[$idx]}：https://${CADDY_MAP_DOMAINS[$idx]}/ -> ${CADDY_MAP_LOCAL_URLS[$idx]}"
    done
    note_echo "Caddy 已后台运行；现在可以安全关闭此终端窗口。"
    note_echo "如果要结束映射：再次运行本脚本，确认自述文件后会先关闭旧映射；或执行：\"${SCRIPT_PATH}\" --stop"
  else
    warn_echo "Caddy 映射未启动成功；Stirling-PDF 本地服务仍保持运行。"
  fi
}
# 封装 show_usage 对应的独立处理逻辑。
show_usage() {
  bold_echo "用法："
  gray_echo "  双击运行：先清理旧进程 / 验证记录 / clone 或更新 / 自检 / 启动"
  gray_echo "  ${SCRIPT_PATH} --stop      停止后台服务"
  gray_echo "  ${SCRIPT_PATH} --status    查看后台服务状态"
  gray_echo "  ${SCRIPT_PATH} --help      查看帮助"
}
# 打印脚本内置自述，并按运行入口决定是否等待用户确认。
show_script_intro_and_wait() {
  print -r -- '============================== 脚本内置自述 ==============================' | jobs_intro_style title
  print -r -- '脚本名称：【MacOS】StirlingPDF.command' | jobs_intro_style title
  print -r -- '核心用途：执行“StirlingPDF”对应的自动化任务。' | jobs_intro_style body
  print -r -- '影响范围：可能修改当前项目、用户环境或脚本指定的目标。' | jobs_intro_style body
  print -r -- '取消方式：确认前按 Ctrl+C 终止，不会继续执行后续业务。' | jobs_intro_style body
  print -r -- '============================================================================' | jobs_intro_style title
  if [[ ! -t 0 ]]; then
    print -u2 -r -- '当前没有可交互输入，请在终端中重新运行。'
    exit 1
  fi
  read -r "?$(jobs_prompt_render "👉 已了解脚本用途与影响，按回车继续；按 Ctrl+C 取消：")" _ || exit 1
}
# 执行入口下沉后的完整业务流程和控制逻辑。
run_main_business_flow() {
  # 根据当前条件选择对应的执行分支。
  case "${1:-}" in
    --stop)
      # 执行当前流程中的独立业务步骤：stop_services。
      stop_services
      # 执行当前流程中的独立业务步骤：return。
      return 0
      ;;
    --status)
      # 执行当前流程中的独立业务步骤：status_services。
      status_services
      # 执行当前流程中的独立业务步骤：return。
      return 0
      ;;
    --help|-h)
      # 执行当前流程中的独立业务步骤：show_usage。
      show_usage
      # 执行当前流程中的独立业务步骤：return。
      return 0
      ;;
  esac

  # 展示脚本说明并等待用户确认影响范围。
  show_readme

  # 0.1. 先关闭旧 Caddy 后台映射，避免历史本地域名配置干扰。
  stop_stirling_caddy_mapping

  # 0.2. 你要求的“新打开脚本就归零”：先主动扫描并关闭旧后台服务和端口占用。
  stop_all_stirling_pdf_processes

  # 1. 很多 macOS 开发工具都依赖 Xcode Command Line Tools，必须自检
  ensure_xcode_command_line_tools

  # 2. 安装 / 更新 Homebrew
  install_homebrew

  # 3. 自检 brew 依赖；git 不通过 brew 安装
  install_dependencies

  # 4. 读取记录文件并验证；无效或无记录时重新选择
  choose_download_dir

  # 5. clone 或按需手动更新 Stirling-PDF 代码
  clone_or_update_repo

  # 6. 执行 Stirling-PDF 自检
  run_stirling_checks

  # 7. 启动前再归零一次，确保 task install/check 期间没有残留进程重新占端口
  stop_all_stirling_pdf_processes

  # 8. 后台启动后端和前端
  start_dev_services

  # 9. 打开浏览器
  open_frontend

  # 输出当前步骤的提示或执行进度。
  echo ""
  # 输出当前流程的完成状态、摘要和日志位置。
  success_echo "Stirling-PDF 本地开发环境已启动"
  # 执行当前流程中的独立业务步骤：highlight_echo。
  highlight_echo "前端访问地址：$FRONTEND_URL"
  # 执行当前流程中的独立业务步骤：highlight_echo。
  highlight_echo "后端访问地址：$BACKEND_URL"
  # 执行当前流程中的独立业务步骤：gray_echo。
  gray_echo "代码目录：$REPO_DIR"
  # 执行当前流程中的独立业务步骤：gray_echo。
  gray_echo "代码记录文件：$RECORD_FILE"
  # 执行当前流程中的独立业务步骤：gray_echo。
  gray_echo "后端日志：$BACKEND_LOG_FILE"
  # 执行当前流程中的独立业务步骤：gray_echo。
  gray_echo "前端日志：$FRONTEND_LOG_FILE"
  # 执行当前流程中的独立业务步骤：gray_echo。
  gray_echo "脚本日志：$LOG_FILE"
  # 输出当前步骤的提示或执行进度。
  echo ""
  # 执行当前流程中的独立业务步骤：warm_echo。
  warm_echo "关闭方式："
  # 执行当前流程中的独立业务步骤：gray_echo。
  gray_echo "  \"${SCRIPT_PATH}\" --stop"

  # 10. Stirling-PDF 已经启动完成后，再询问是否配置 Caddy 本地域名 HTTPS 映射。
  run_caddy_mapping_flow
}
# 编排脚本的高层业务流程。
# 初始化脚本运行环境，并集中承载原有的顶层执行逻辑。
initialize_script_runtime() {
  emulate -R zsh
  setopt NO_NOMATCH
  setopt PIPE_FAIL
  unsetopt XTRACE VERBOSE 2>/dev/null || true
  set +xv 2>/dev/null || true
  mkdir -p "$STATE_DIR" "$SERVICE_LOG_DIR"
  : > "$LOG_FILE"
}
# 编排脚本的高层业务流程。
main() {
  show_script_intro_and_wait # 展示脚本内置自述，并按运行入口完成防误触确认。
  initialize_script_runtime # 初始化 Shell 选项、日志、依赖和入口运行状态。
  run_main_business_flow "$@" # 执行入口下沉后的完整业务流程。
}

main "$@"

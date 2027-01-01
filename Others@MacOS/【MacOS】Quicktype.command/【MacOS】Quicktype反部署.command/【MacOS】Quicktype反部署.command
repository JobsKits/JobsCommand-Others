#!/bin/zsh
# shell: zsh
# 脚本自述：
# - 【MacOS】Quicktype反部署.command
# - 仅移除本地收据匹配或 GitHub 中有专属标记的网页。保留仓库、Pages 配置和共享工具。
# - 默认按空回车继续，在 fzf 中选择。--local 直接执行本地操作，网上变更须手输 YES。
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

readonly SCRIPT_DIR=${0:A:h}
readonly SCRIPT_BASENAME=${0:t:r}
readonly INSTALL_DIR="$HOME/Library/Application Support/JobsQuicktype"
readonly INDEX="$INSTALL_DIR/index.html"
readonly STATE="$INSTALL_DIR/.jobs-quicktype.sha256"
readonly MARKER='<!doctype html><!-- JobsQuicktype:v1 -->'
readonly TASK='反部署'
readonly SOURCE="$SCRIPT_DIR/.官网/index.html"
typeset -g LOG_FILE='' WORK='' STAGED='' LOCK_FD='' CHOICE='' ANSWER=''
typeset -gi LOCAL_ONLY=0 NO_OPEN=0
# 只在连接到终端时渲染颜色。
display() {
  if [[ -t 1 && -n $TERM && $TERM != dumb && -z ${NO_COLOR+x} && $PLAIN_OUTPUT != 1 && $IS_SOURCETREE_RUNTIME != 1 ]]; then
    printf '\033[%sm%s\033[0m' "$1" "$2"
  else
    printf '%s' "$2"
  fi
}
# 日志不包含 API 正文、授权码或终端控制序列。
report() {
  display "$1" "$2"
  print
  if [[ -n $LOG_FILE ]]; then
    print -r -- "$2" >> "$LOG_FILE" || return 1
  fi
}
# 出错时统一经退出处理器清理私有临时文件。
stop() {
  report '1;31' "$1" >&2
  exit "${2:-1}"
}
# 无交互的 --local 是明确的本地授权，远程操作始终要求终端。
show_script_intro_and_wait() {
  local line
  report '1;32' "Quicktype $TASK · MacOS"
  report 32 '仅移除本地收据匹配或 GitHub 中有专属标记的网页。保留仓库、Pages 配置和共享工具。'
  report 32 '日志仅记录操作和结果，运行后显示临时日志路径。Esc 或 Ctrl+C 取消。'
  if (( ${argv[(I)--help]} || ${argv[(I)--check]} || ${argv[(I)--local]} )); then
    return 0
  fi
  [[ -t 0 && -t 1 ]] || stop '请在交互终端运行。可用 --check 离线检查，或 --local 仅操作本地。' 2
  while true; do
    display '1;31' '按空回车继续，Ctrl+C 取消。 '
    IFS= read -r line || exit 130
    [[ -z $line ]] && return 0
  done
}
# 核对首行归属、编码、长度和完整文档结束标记。
is_quicktype() {
  local file="$1" first size
  [[ -f $file && ! -L $file ]] || return 1
  size=$(/usr/bin/stat -f '%z' "$file") || return 1
  (( size > ${#MARKER} && size < 1048576 )) || return 1
  IFS= read -r first < "$file" || return 1
  [[ $first == "$MARKER" ]] && /usr/bin/iconv -f UTF-8 -t UTF-8 "$file" >/dev/null &&
    [[ $(/usr/bin/tail -c 12 "$file") == *'</html>' ]]
}
# 读取标准输入的摘要，文件名不会进入结果。
digest() {
  /usr/bin/shasum -a 256 < "$1" | /usr/bin/awk '{print $1}'
}
# 只检查需要的网页文件，反部署无需保留安装包。
check_source() {
  [[ $TASK == 部署 ]] || return 0
  [[ ! -L "${SOURCE:h}" ]] && is_quicktype "$SOURCE" || stop "网页缺失或异常，请复制完整部署目录。$SOURCE"
}
# 检查现有工具，不自动更新或修改用户环境。
tool_available() {
  (( ${+commands[$1]} )) && command "$1" --version >/dev/null 2>&1
}
# 只读模式不安装、授权、访问远程或创建日志。
inspect_setup() {
  local name
  for name in fzf gh; do
    if tool_available "$name"; then
      report 32 "$name 可用 · ${commands[$name]}"
    else
      report 33 "$name 不可用。仅交互菜单需要 fzf，仅 Pages 需要 gh。"
    fi
  done
  check_source
  [[ $TASK == 部署 ]] && report 32 "随包网页通过检查 · $SOURCE"
  report 32 "本地目标 · $INDEX"
}
# 按照参数合同分离只读检查和业务操作。
configure() {
  setopt NO_NOMATCH PIPE_FAIL
  umask 077
  export LC_ALL=en_US.UTF-8 GH_HOST=github.com GH_NO_UPDATE_NOTIFIER=1 GH_PAGER=cat
  unset GH_REPO GH_DEBUG GH_FORCE_TTY GH_PROMPT_DISABLED FZF_DEFAULT_COMMAND FZF_DEFAULT_OPTS FZF_DEFAULT_OPTS_FILE
  typeset -U path
  path+=(/opt/homebrew/bin /usr/local/bin)
  local arg
  for arg in "$@"; do
    case $arg in
      --help)
        print -r -- "用法：$SCRIPT_BASENAME.command [--local] [--no-open] | --check | --help"
        print -r -- '默认使用 fzf，按 ← 返回。--local 直接执行本地操作，不询问。'
        print -r -- '--check 仅检查环境。--no-open 跳过自动打开结果页面。'
        exit 0 ;;
      --check) inspect_setup; exit $? ;;
      --local) LOCAL_ONLY=1 ;;
      --no-open) NO_OPEN=1 ;;
      *) stop "不支持参数 $arg，请看 --help。" 2 ;;
    esac
  done
  check_source
  WORK=$(/usr/bin/mktemp -d "${TMPDIR:-/tmp}/JobsQuicktype.XXXXXXXX") || stop '无法创建临时目录。'
  trap 'exit 130' INT
  trap 'exit 129' HUP
  trap 'exit 143' TERM
  LOG_FILE=$(/usr/bin/mktemp "${TMPDIR:-/tmp}/$SCRIPT_BASENAME.log.XXXXXXXX") || stop '无法创建日志。'
  report 36 "日志 · $LOG_FILE" || stop '无法写入日志。'
  if [[ $TASK == 部署 ]]; then
    /bin/cp "$SOURCE" "$WORK/site" && is_quicktype "$WORK/site" || stop '读取随包网页失败。'
  fi
}
# 保留业务结果，不碰用户目录内其它文件。
TRAPEXIT() {
  local rc=$? color='1;31'
  [[ -n $WORK ]] || return "$rc"
  [[ -z $STAGED ]] || /bin/rm -f -- "$STAGED"
  if [[ -d $WORK && ! -L $WORK ]]; then
    /bin/rm -f -- "$WORK"/{site,json,body,online,request,headers,repositories}
    /bin/rmdir "$WORK" 2>/dev/null || :
  fi
  [[ -z $LOCK_FD ]] || zsystem flock -u "$LOCK_FD"
  (( rc == 0 )) && color=32
  (( rc == 130 )) && report 33 '已取消。'
  report "$color" "退出码 $rc"
}
# 限量消耗方向键连发和同一批排队的回车。
drain_back() {
  local i key
  for ((i=0; i<64; i++)); do
    IFS= read -r -s -k1 -t 0.06 key || break
  done
  return 10
}
# 仅收集仓库标识和明确的确认词，左键直接返回，Esc 取消。
ask() {
  local key sequence i
  ANSWER=''
  [[ -t 0 && -t 1 ]] || exit 130
  display '1;31' "$1（← 返回，Esc 取消） "
  while IFS= read -rs -k1 key; do
    case "$key" in
      $'\n'|$'\r') print; return 0 ;;
      $'\004'|$'\003') print; exit 130 ;;
      $'\177'|$'\b')
        if [[ -n $ANSWER ]]; then
          ANSWER="${ANSWER[1,-2]}"
          printf '\b \b'
        fi ;;
      $'\e')
        sequence=''
        for ((i=0; i<8; i++)); do
          IFS= read -rs -k1 -t 0.15 key || break
          sequence+="$key"
          [[ $key == [ABCD] ]] && break
        done
        print
        case "$sequence" in
          '[D'|'OD'|'[1;'[2-8]'D') drain_back; return 10 ;;
          *) exit 130 ;;
        esac ;;
      [[:print:]]) ANSWER+="$key"; print -rn -- "$key" ;;
      *) exit 130 ;;
    esac
  done
  exit 130
}
# 任何非精确大写的确认词都会取消，包括空白或 EOF。
confirm() {
  ask '仅输入全大写 YES 确认，区分大小写，其他输入取消。' || return 10
  [[ $ANSWER == YES ]] || exit 130
}
# 单选结果只接受本层候选；无匹配时也允许上退。
choose() {
  local title=$1 result rc=0 candidate
  shift
  local -a style
  if [[ -z ${NO_COLOR+x} && $TERM != dumb && -n $TERM && $PLAIN_OUTPUT != 1 ]]; then
    style=(--color=header:red:bold,prompt:red:bold)
  else
    style=(--no-color)
  fi
  result=$(printf '%s\n' "$@" | fzf --no-multi --layout=reverse --expect=left \
    --bind='up:up,down:down' --prompt="$title › " --header='↑/↓ 选择、回车确认，← 返回上一层，Esc / Ctrl+C 取消' "${style[@]}") || rc=$?
  if [[ ${result%%$'\n'*} == left ]]; then
    drain_back
    return 10
  fi
  case $rc in
    0) ;;
    1|130) exit 130 ;;
    *) stop "fzf 无法启动，退出码 $rc。" ;;
  esac
  CHOICE=${result#$'\n'}
  for candidate in "$@"; do
    [[ $candidate == "$CHOICE" && -n $CHOICE ]] && return 0
  done
  stop '没有有效的选择。'
}
# 仅缺工具时询问是否安装，已有配置及共享工具不在卸载范围。
require_tool() {
  local name=$1 brew_bin prefix
  tool_available "$name" && return 0
  brew_bin="${commands[brew]}"
  [[ -x $brew_bin ]] && prefix=$("$brew_bin" --prefix) && [[ -d "$prefix/bin" ]] ||
    stop "未检测到可用的 $name 和 Homebrew。请先准备 $name 或选用 --local。"
  report 33 "缺少 $name。允许 Homebrew 联网安装 $name 及必要依赖吗？工具将保留。"
  confirm || return 10
  HOMEBREW_NO_AUTO_UPDATE=1 jobs_brew_via_route "$brew_bin" install "$name" || stop "安装 $name 失败。"
  path=("$prefix/bin" $path)
  rehash
  tool_available "$name" || stop "$name 安装后仍不可用。"
}
# 浏览器未启动时显示页面地址，不撤销已核实的部署。
show_result() {
  report '4;32' "$1"
  if (( ! NO_OPEN )); then
    open "$1" || report 33 '未能打开默认浏览器，请手工打开上面的地址。'
  fi
}
# 专用锁由系统在进程退出时释放。先排除目录替换与非本项目路径。
lock_install() {
  local dir lock="$INSTALL_DIR/.jobs-quicktype.lock"
  [[ $HOME == /* && $HOME != / && -d $HOME ]] || stop '当前账户的用户目录无效。'
  for dir in "$HOME/Library" "$INSTALL_DIR:h" "$INSTALL_DIR"; do
    [[ ! -L $dir ]] || stop "本地目录是符号链接，已停止。$dir"
    if [[ ! -d $dir ]]; then
      if [[ $TASK == 反部署 && ! -e $dir ]]; then
        report 32 '当前账户尚未部署。'
        exit 0
      fi
      /bin/mkdir -m 700 "$dir" || stop "无法创建 $dir"
      [[ $dir == "$INSTALL_DIR" ]] && owned=1
    fi
    [[ -O $dir ]] || stop "非当前用户目录。$dir"
  done
  if [[ ! -e $STATE && ! -L $STATE ]]; then
    [[ ! -e $INDEX && ! -L $INDEX ]] || stop '网页缺少本工具的安装收据，已保留原文件。'
    if [[ $TASK == 反部署 ]]; then
      report 32 '当前账户尚未部署。'
      exit 0
    fi
  fi
  if [[ ! -e $lock && ! -L $lock ]]; then
    ( setopt NO_CLOBBER; print -r -- 'JobsQuicktype-v1' > "$lock" ) 2>/dev/null || stop '无法创建安装锁，请检查权限或稍后重试。'
  fi
  [[ -f $lock && -O $lock && ! -L $lock && $(/usr/bin/stat -f '%z' "$lock") == 17 && $(< "$lock") == JobsQuicktype-v1 ]] || stop '安装锁异常，请检查目标目录。'
  zmodload zsh/system && zsystem flock -t 0 -f LOCK_FD "$lock" || stop '另一个部署任务正在操作本地目录。'
}
# 安装中断时，旧摘要和新摘要都可核验。成功后仅保留当前摘要。
record_hash() {
  STAGED=$(/usr/bin/mktemp "$INSTALL_DIR/.receipt.XXXXXXXX") || stop '无法写入收据。'
  local receipt="JobsQuicktype-v1 $owned $1"
  [[ $2 == '-' ]] || receipt+=" $2"
  print -rn -- "$receipt" > "$STAGED" || stop '收据写入失败。请检查磁盘空间并重试。'
  if [[ -n $stamp ]]; then
    [[ ! -L $STATE && $(digest "$STATE") == "$stamp" ]] && /bin/mv -f "$STAGED" "$STATE" || stop '收据已变更，停止操作。'
  else
    /bin/ln "$STAGED" "$STATE" && /bin/rm "$STAGED" || stop '无法创建收据，请重试。'
  fi
  stamp=$(digest "$STATE") || stop '无法计算收据的摘要。'
  STAGED=''
}
# 只处理上次安装且未被用户修改的文件。
local_action() {
  local before='-' after='' owned=0 current='' previous='-' stamp='' file receipt
  lock_install
  for file in "$INDEX" "$STATE"; do
    [[ ! -L $file && ( ! -e $file || ( -f $file && -O $file ) ) ]] || stop "目标文件类型或归属异常。$file"
  done
  if [[ -e $STATE ]]; then
    stamp=$(digest "$STATE") || stop '本地收据读取失败。'
    receipt=$(< "$STATE")
    [[ $receipt =~ '^JobsQuicktype-v1 ([01]) ([a-f0-9]{64})( ([a-f0-9]{64}))?$' &&
       ${#receipt} == $(/usr/bin/stat -f '%z' "$STATE") ]] || stop '本地收据无效，已停止。'
    owned=$match[1]
    current=$match[2]
    previous=${match[4]:--}
  fi
  if [[ -e $INDEX ]]; then
    before=$(digest "$INDEX") || stop '无法核实已安装的网页。'
    [[ $before == "$current" || $before == "$previous" ]] && is_quicktype "$INDEX" ||
      stop '本地网页未登记或已被修改。已保留原文件。'
  fi
  if [[ $TASK == 反部署 ]]; then
    if [[ -f $INDEX ]]; then
      [[ $(digest "$INDEX") == "$before" ]] && /bin/rm "$INDEX" || stop '网页已变化或删除失败，保留收据。'
    fi
    [[ ! -L $STATE && $(digest "$STATE") == "$stamp" ]] && /bin/rm "$STATE" || stop '网页已移除，收据尚未移除。'
    /bin/rm "$INSTALL_DIR/.jobs-quicktype.lock" || stop '锁文件清理失败。'
    if (( owned )); then
      /bin/rmdir "$INSTALL_DIR" 2>/dev/null || report 33 '保留了目录内的其它文件。'
    fi
    report 32 "已确认本地网页不存在。$INDEX"
    return
  fi
  after=$(digest "$WORK/site") || stop '无法读取安装包。'
  if [[ $before != "$after" ]]; then
    record_hash "$after" "$before"
    STAGED=$(/usr/bin/mktemp "$INSTALL_DIR/.index.XXXXXXXX") || stop '无法准备本地文件。'
    /bin/cp "$WORK/site" "$STAGED" && [[ $(digest "$STAGED") == "$after" ]] || stop '安装文件损坏。'
    if [[ $before == '-' ]]; then
      /bin/ln "$STAGED" "$INDEX" && /bin/rm "$STAGED" || stop '无法创建网页，保留已有文件。'
    else
      [[ ! -L $INDEX && $(digest "$INDEX") == "$before" ]] && /bin/mv -f "$STAGED" "$INDEX" ||
        stop '目标已变化或更新失败。'
    fi
    STAGED=''
  fi
  [[ ! -L $INDEX && $(digest "$INDEX") == "$after" ]] || stop '本地校验未通过。'
  [[ $current == "$after" && $previous == '-' && $before == "$after" ]] || record_hash "$after" '-'
  report 32 '本地网页已就绪，可离线打开。'
  show_result "$INDEX"
}
# API 的 404 单独处理。认证、限流、网络和响应异常均不可视为未创建。
api_get() {
  local resource=$1 code rc=0
  shift
  gh api --method GET --include "$resource" "$@" > "$WORK/headers" 2>/dev/null || rc=$?
  code=$(/usr/bin/awk '/^HTTP\// {print $2;exit}' "$WORK/headers")
  [[ $code == 404 ]] && return 4
  [[ $code == 200 && $rc == 0 ]] || stop "GitHub 读取失败（HTTP ${code:-未知}）。请检查网络、权限和请求限额。$resource"
  /usr/bin/sed '1,/^[[:space:]]*$/d' "$WORK/headers" > "$WORK/json" || stop '无法保存 GitHub 响应。'
}
# 由系统 plutil 解析，只取本次所需字段。
field() {
  /usr/bin/plutil -extract "$1" raw -o - "$WORK/json" 2>/dev/null
}
# 只接受 GitHub 的仓库名，防止误输 URL、选项、父路径和保留路径。
valid_repo() {
  [[ $1 =~ '^[a-zA-Z0-9][a-zA-Z0-9-]{0,38}/[a-zA-Z0-9_.-]{1,100}$' &&
     ${1:t} != . && ${1:t} != .. && $1 != *.git ]]
}
# 只允许有写权限的公开非归档仓库。预防旧仓地址被重定向到另一仓库。
read_repo() {
  local canonical
  api_get "repos/$REPO" || stop '仓库不存在，或当前账号无权访问。'
  canonical=$(field full_name) || stop '无法核实仓库。'
  [[ ${canonical:l} == ${REPO:l} && $(field visibility) == public && $(field permissions.push) == true &&
     $(field archived) == false ]] || stop '仅支持当前账号可写的公开、非归档仓库。'
  REPO="$canonical"
  REPO_ID=$(field id) || stop '无法核对仓库标识。'
  DEFAULT_BRANCH=$(field default_branch) || stop '读取默认分支失败。'
  CAN_ENABLE=0
  if [[ $(field permissions.admin) == true || $(field permissions.maintain) == true ]]; then
    CAN_ENABLE=1
  fi
  HAS_PAGES=$(field has_pages) || stop '无法确定 Pages 状态。'
}
# 防止把同名标签、路径和选项拼成未经验证的引用。
validate_branch() {
  [[ $BRANCH =~ '^[A-Za-z0-9_][A-Za-z0-9_./-]*$' && $BRANCH != *'..'* && $BRANCH != *'//'* ]] ||
    stop '分支名超出安全字符范围。'
}
# 限制为 GitHub Pages 返回的 HTTPS 地址，仅用于无凭据校验和打开浏览器。
read_pages() {
  if ! api_get "repos/$REPO/pages"; then
    [[ $HAS_PAGES == false ]] || stop 'Pages 信息与仓库标识不一致，请核对授权。'
    return 4
  fi
  [[ $(field build_type) == legacy ]] || stop '当前站点由工作流发布，请将网页接入原构建流程。'
  BRANCH=$(field source.branch) || stop '未找到 Pages 分支。'
  validate_branch
  case "$(field source.path)" in
    /) PREFIX='' ;;
    /docs) PREFIX='docs/' ;;
    *) stop '仅支持从根目录和 /docs 发布。' ;;
  esac
  URL=$(field html_url) || stop '未找到 Pages 网址。'
  URL="${URL%/}/"
  [[ $URL =~ '^https://[A-Za-z0-9.-]+/[A-Za-z0-9_./%-]*$' ]] || stop 'Pages 地址不符合 HTTPS 要求。'
}
# 约束仓库操作到预览的分支和单文件，拒绝非常规对象。
read_remote_file() {
  REMOTE_SHA=''
  api_get "repos/$REPO/contents/$1" -f "ref=$BRANCH" || return 4
  [[ $(field type) == file && $(field path) == "$1" ]] && ! field target >/dev/null ||
    stop "目标不是常规文件。$1"
  REMOTE_SHA=$(field sha) || stop '未取得文件版本。'
  [[ $REMOTE_SHA =~ '^[a-f0-9]{40}$' ]] || stop 'GitHub 文件版本无效。'
  [[ $(field encoding) == base64 ]] || return 3
  field content | /usr/bin/base64 -D > "$WORK/body" || stop '无法解析仓库文件。'
  is_quicktype "$WORK/body" || return 3
  return 0
}
# 未启用 Pages 的仓库必须显式允许整分支公开；拒绝接管已有入口和域名。
plan_first_publish() {
  [[ $CAN_ENABLE == 1 ]] || stop '启用 Pages 需要维护或管理权限。'
  BRANCH=$DEFAULT_BRANCH
  validate_branch
  PREFIX=''
  URL="https://${REPO:h:l}.github.io/"
  [[ ${REPO:t:l} == "${REPO:h:l}.github.io" ]] || URL+="${REPO:t}/"

  local item
  for item in CNAME index.md index.markdown index.htm; do
    if api_get "repos/$REPO/contents/$item" -f "ref=$BRANCH"; then
      stop "仓库已有 $item，拒绝启用整站。"
    fi
  done
  ENABLE=1
}
# 已有独立站只更新专用首页，共用站点则仅写 quicktype 子目录。
plan_existing() {
  local rc=0
  ENABLE=0
  read_repo
  if ! read_pages; then
    if [[ $TASK == 反部署 ]]; then
      stop '未找到 Pages 配置，请先核对仓库。'
    fi
    plan_first_publish
  fi
  api_get "repos/$REPO/branches/${BRANCH//\//%2F}" && [[ $(field name) == "$BRANCH" ]] ||
    stop '未找到所选分支，请先初始化仓库。'
  TARGET="${PREFIX}index.html"
  read_remote_file "$TARGET" || rc=$?
  if (( ! ENABLE && rc != 0 )); then
    TARGET="${PREFIX}quicktype/index.html"
    URL+='quicktype/'
    [[ $1 == verify ]] || report 33 '仅操作 quicktype 子目录。原站后续整站发布可能清除此目录。'
    rc=0
    read_remote_file "$TARGET" || rc=$?
  fi
  (( rc != 3 )) || stop "目标已有其他网页，已保留。$TARGET"
  if [[ $TASK == 反部署 && -z $REMOTE_SHA ]]; then
    [[ $1 != verify ]] || stop '确认后目标已发生变化，请重新审阅。'
    report 32 '未找到需要移除的 Quicktype 网页。'
    exit 0
  fi
}
# 只携带单个 HTML，内容走私有请求文件，避免超出进程参数上限。
write_remote() {
  local method=PUT expected='' rc=0
  if [[ $TASK == 反部署 ]]; then
    method=DELETE
    [[ -n $REMOTE_SHA ]] || stop '缺少要移除网页的版本。'
  elif [[ -n $REMOTE_SHA ]] && /usr/bin/cmp -s "$WORK/body" "$WORK/site"; then
    report 32 '仓库中的网页与本地相同，跳过提交。'
    return
  fi
  {
    printf '{"branch":"%s","message":"JobsQuicktype %s %s"' "$BRANCH" "$method" "$TARGET"
    [[ -z $REMOTE_SHA ]] || printf ',"sha":"%s"' "$REMOTE_SHA"
    if [[ $method == PUT ]]; then
      printf ',"content":"'
      /usr/bin/base64 < "$WORK/site" | /usr/bin/tr -d '\r\n' || stop '网页编码失败。'
      printf '"'
    fi
    printf '}\n'
  } > "$WORK/request" || stop '请求生成失败。'
  gh api --method "$method" "repos/$REPO/contents/$TARGET" --input "$WORK/request" > "$WORK/json" ||
    stop 'GitHub 未确认文件变更。请检查权限或分支保护，核对远程状态后再重试。'
  [[ $method == DELETE ]] || expected=$(field content.sha) || stop '提交响应缺少版本，请核对仓库。'
  read_remote_file "$TARGET" || rc=$?
  if [[ $method == DELETE ]]; then
    (( rc == 4 )) || stop '未能确认网页已从分支移除。'
    report 32 '已从分支移除网页。保留仓库与 Pages 配置，可从 Git 历史恢复。线上缓存可能延迟更新。'
  else
    [[ $rc == 0 && $REMOTE_SHA == "$expected" ]] && /usr/bin/cmp -s "$WORK/body" "$WORK/site" ||
      stop '提交后回读不一致，请核实仓库中的版本。'
    report 32 "已核对分支文件 · $REMOTE_SHA"
  fi
}
# 只在明确确认启用后创建 Pages，绝不改动已有站点发布源。
enable_pages() {
  local prepared=$BRANCH
  gh api --method POST "repos/$REPO/pages" -f 'build_type=legacy' -f "source[branch]=$BRANCH" \
    -f 'source[path]=/' > /dev/null || stop '网页已上传，Pages 未确认启用。请用「已有仓库」重试。'
  read_pages && [[ $BRANCH == "$prepared" && -z $PREFIX ]] || stop '网页已上传，Pages 源待核实。'
}
# 使用无凭据的 HTTPS 请求校验线上实际内容，不以 HTTP 200 代替版本核验。
verify_online() {
  local attempt
  report 36 '等待 Pages 发布，最长约 3 分钟。'
  report '4;32' "$URL"
  for ((attempt=1; attempt<=18; attempt++)); do
    if curl -q -fsS --proto '=https' --connect-timeout 3 --max-time 5 --max-filesize 1048576 \
      --output "$WORK/online" "${URL}?v=$REMOTE_SHA" 2>/dev/null &&
      /usr/bin/cmp -s "$WORK/online" "$WORK/site"; then
      report 32 '线上内容与本次部署文件一致。'
      show_result "$URL"
      return
    fi
    (( attempt == 18 )) || sleep 5
  done
  stop '仓库文件已就绪，线上内容尚未核实。请稍后重试并查看 Pages 构建记录。'
}
# 新仓先做只读检查，确认前不创建仓库。
plan_new() {
  if api_get "repos/$REPO"; then
    stop '同名仓库已经存在，请选择已有仓库。'
  fi
  URL="https://${REPO:h:l}.github.io/${REPO:t}/"
  [[ ${REPO:t:l} != "${REPO:h:l}.github.io" ]] || stop '请避开个人主页仓库，选择独立项目名。'
  BRANCH='创建时的默认分支'
  TARGET=index.html
  REMOTE_SHA=''
  ENABLE=1
  report 33 '将新建公开仓库，初始化 README。稍后需再次确认才会发布网页。'
}
# 只有展示过精确目标的操作可以进入执行阶段。
review_plan() {
  report 36 "账号 $ACCOUNT  ·  $REPO  ·  $BRANCH  ·  $TARGET"
  [[ -z $REMOTE_SHA ]] || report 36 "已存在的网页版本 · $REMOTE_SHA"
  report '4;32' "$URL"
  if (( CREATE )); then
    report 33 '本次只确认建仓，即使中途取消也不会删除仓库。'
  elif [[ $TASK == 反部署 ]]; then
    report 33 '仅删除上面标记的网页。保留仓库和 Pages 配置，文件仍可从 Git 历史恢复。'
  else
    (( ! ENABLE )) || report 33 '首次启用 Pages 将公开默认分支根目录中的全部可发布内容。'
    report 33 '会公开发布随包网页及其内嵌代码。不会上传输入的 JSON。'
  fi
  confirm
}
# 创建新项目后重新检查默认分支，禁止同名冲突时转为更新。
execute_remote() {
  local account approved
  account=$(gh api user --jq '.login') || stop '无法复核当前账号。'
  [[ $account == "$ACCOUNT" ]] || stop '当前账号已经切换，已停止。'
  if (( CREATE )); then
    gh repo create "$REPO" --public --add-readme || stop '创建仓库未成功，请检查是否重名及账号权限。'
    report 32 "已创建 $REPO。若后续失败，请选择已有仓库重试。"
    plan_existing verify
    [[ $ENABLE == 1 && -z $REMOTE_SHA && $TARGET == index.html ]] || stop '新仓内容与预期不符，已停止。'
    CREATE=0
    report 33 '仓库已创建。请核对实际分支和网址后确认发布。取消将保留仓库。'
    review_plan || exit 130
  fi
  approved="$REPO_ID|$REPO|$BRANCH|$TARGET|$ENABLE|$URL|$REMOTE_SHA"
  plan_existing verify
  [[ "$REPO_ID|$REPO|$BRANCH|$TARGET|$ENABLE|$URL|$REMOTE_SHA" == "$approved" ]] ||
    stop '确认后仓库、发布源或网页版本发生变化，请重新审阅。'
  write_remote
  [[ $TASK == 部署 ]] || return 0
  if (( ENABLE )); then
    enable_pages
  fi
  verify_online
}
# 提供搜索、手工输入和新建选项，仓库列表中不暴露私库名称。
remote_action() {
  local ACCOUNT REPO REPO_ID DEFAULT_BRANCH HAS_PAGES BRANCH PREFIX TARGET URL REMOTE_SHA CAN_ENABLE CREATE ENABLE
  local new_label='新建公开仓库 JobsQuicktype（可改名）' manual_label='输入已有仓库 owner/repo' name entry
  local -a choices
  require_tool gh || return 10
  if ! gh auth status --hostname github.com >/dev/null 2>&1; then
    report 33 '当前 GitHub CLI 未授权，即将发起浏览器登录。凭据由 gh 管理。'
    confirm || return 10
    gh auth login --hostname github.com --web || stop 'GitHub 授权失败。'
  fi
  ACCOUNT=$(gh api user --jq '.login') && valid_repo "$ACCOUNT/test" || stop '无法读取当前登录账号。'
  [[ $TASK == 部署 ]] && choices+=("$new_label")
  if gh api --paginate 'user/repos?per_page=100&visibility=public&sort=updated' \
    --jq '.[] | select(.visibility=="public" and .permissions.push and (.archived|not)) | .full_name' > "$WORK/repositories"; then
    while IFS= read -r entry; do
      valid_repo "$entry" && choices+=("$entry")
    done < "$WORK/repositories"
  else
    report 33 '仓库列表读取失败，可以手工指定。'
  fi
  choices+=("$manual_label")
  while true; do
    choose "GitHub · $ACCOUNT" "${choices[@]}" || return 10
    entry=$CHOICE
    while true; do
      CREATE=0
      case $entry in
        "$new_label")
          ask '仓库名，直接回车使用 JobsQuicktype。' || break
          name="${ANSWER:-JobsQuicktype}"
          REPO="$ACCOUNT/$name"
          CREATE=1 ;;
        "$manual_label")
          ask '请输入 owner/repo。' || break
          REPO="$ANSWER" ;;
        *) REPO="$entry" ;;
      esac
      if ! valid_repo "$REPO"; then
        report 33 '仓库名称无效。'
        continue
      fi
      if (( CREATE )); then
        plan_new
      else
        plan_existing
      fi
      if review_plan; then
        execute_remote
        return $?
      fi
      [[ $entry == "$manual_label" || $entry == "$new_label" ]] || break
    done
  done
}
# 只在交互模式加载 fzf；用户可逐层返回修改选择。
dispatch() {
  if (( LOCAL_ONLY )); then
    local_action
    return $?
  fi
  while true; do
    if ! require_tool fzf || ! choose "Quicktype $TASK" '本地（离线）' 'GitHub Pages'; then
      show_script_intro_and_wait
      continue
    fi
    if [[ $CHOICE == '本地（离线）' ]]; then
      report 36 "本地$TASK · $INDEX"
      if [[ $TASK == 反部署 ]]; then
        confirm || continue
      else
        ask '空回车确认本地部署，其他输入取消。' || continue
        [[ -z $ANSWER ]] || exit 130
      fi
      local_action
      return $?
    fi
    remote_action && return 0
    [[ $? == 10 ]] || return 1
  done
}
# 进入选定模式前完成自述、环境检查与资源准备。
main() {
  show_script_intro_and_wait "$@" # 展示作用范围并确认运行。
  configure "$@"                  # 校验参数和资源，隔离本轮临时文件。
  dispatch                        # 选择本地或 GitHub Pages。
}
main "$@"


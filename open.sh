#!/bin/sh
# Runs only on the host that owns the file.
set -eu
mode=${1-}
token=${2-}
path=${3-}
line=${4-0}
col=${5-1}
case $token in ''|*[!a-f0-9]*) exit 2;; esac
[ "${#token}" -eq 32 ] || exit 2
case $path in /*) ;; *) exit 2;; esac
case $line:$col in *[!0-9:]*|:*|*:) exit 2;; esac

umask 077
base="/tmp/tern-nv-$(id -u)"
[ ! -L "$base" ] || exit 4
case $mode in
    start) mkdir -m 700 "$base" 2>/dev/null || :;;
    reuse)
        attempt=0
        while [ ! -d "$base" ] && [ "$attempt" -lt 20 ]; do
            attempt=$((attempt + 1))
            sleep 0.12
        done
        ;;
    *) exit 2;;
esac
[ -d "$base" ] && [ -O "$base" ] && [ ! -L "$base" ] || exit 4
chmod 700 "$base"
socket="$base/$token"
case $mode in
    start)
        [ ! -e "$socket" ] && [ ! -L "$socket" ] || exit 4
        nvim=${TERN_NVIM:-}
        if [ -z "$nvim" ]; then
            nvim=$(command -v nvim || :)
            if [ -z "$nvim" ]; then
                for candidate in /opt/homebrew/bin/nvim /usr/local/bin/nvim /usr/bin/nvim "$HOME/.local/bin/nvim" "$HOME/.local/share/bob/nvim-bin/nvim"; do
                    if [ -f "$candidate" ] && [ -x "$candidate" ]; then nvim=$candidate; break; fi
                done
            fi
        fi
        case $nvim in /*) ;; *) printf '%s\n' 'Neovim executable not found on this Host.' >&2; exit 3;; esac
        [ -f "$nvim" ] && [ -x "$nvim" ] || exit 3
        (set -C; printf '%s\n' "$nvim" > "$socket.bin") || exit 4
        cleanup='lua vim.api.nvim_create_autocmd("VimLeavePre",{once=true,callback=function() local s=vim.v.servername; if s:match("^/tmp/tern%-nv%-%d+/%x+$") then vim.fn.delete(s..".bin") end end})'
        if [ "$line" -gt 0 ]; then
            exec "$nvim" --listen "$socket" --cmd "$cleanup" "+call cursor($line,$col)" -- "$path"
        fi
        exec "$nvim" --listen "$socket" --cmd "$cleanup" -- "$path"
        ;;
    reuse)
        # Use the same executable as the editor, even if daemon and login PATHs differ.
        while [ ! -f "$socket.bin" ] && [ "$attempt" -lt 20 ]; do
            attempt=$((attempt + 1))
            sleep 0.12
        done
        [ -f "$socket.bin" ] && [ ! -L "$socket.bin" ] || exit 5
        IFS= read -r nvim < "$socket.bin"
        case $nvim in /*) ;; *) exit 5;; esac
        [ -f "$nvim" ] && [ -x "$nvim" ] || exit 5
        # Quote the path as a Vim single-quoted string; no filename becomes code.
        escaped=$(printf '%s' "$path" | sed "s/'/''/g")
        expr="luaeval('(function(a) local b=vim.fn.bufadd(a[1]); vim.bo[b].buflisted=true; vim.cmd(\"hide buffer \"..b); if a[2]>0 then vim.fn.cursor(a[2],a[3]) end; return \"TERN_NVIM_OPENED\" end)(_A)', ['$escaped',$line,$col])"
        while [ "$attempt" -lt 25 ]; do
            if [ -S "$socket" ]; then
                if result=$("$nvim" --server "$socket" --remote-expr "$expr" 2>&1); then
                    [ "$result" = TERN_NVIM_OPENED ] && { printf '%s\n' "$result"; exit 0; }
                    exit 5
                fi
                case $result in *E247*) ;; *) exit 5;; esac
            fi
            attempt=$((attempt + 1))
            sleep 0.12
        done
        exit 5
        ;;
    *) exit 2;;
esac

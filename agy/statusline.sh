#!/usr/bin/env bash
# ==============================================================================
# agy/statusline.sh — Antigravity CLI (agy) status line
# ==============================================================================
# Same two lines and colours as claude/statusline.sh, fed from agy's payload:
#
#   model | folder | branch | effort | <quota A> % T-<reset> | <quota B> %
#   <context bar><context> % | <used>/<window> | $<cost> | <session time>
#
# Quota slots: agy sends named quota buckets instead of Claude's 5-hour and
# 7-day limits. Buckets are ordered by time to reset; the soonest fills the
# first slot (with its countdown), the next fills the second.
# Session time: agy sends none, so the first time a conversation id is seen
# is recorded under ${XDG_RUNTIME_DIR:-/tmp}/agy-statusline/ and counted from.
# Needs jq.
# ==============================================================================
set -u
INPUT="$(cat)"

__sgr() { printf '\033[%sm' "$1"; }
__reset() { printf '\033[0m'; }
__emit() {
  local style="$1" text="$2"
  if [ -n "$style" ]; then __sgr "$style"; fi
  printf '%s' "$text"
  if [ -n "$style" ]; then __reset; fi
}
__norm_int() {
  local v="${1%%.*}"
  case "$v" in ''|*[!0-9]*) printf '0' ;; *) printf '%s' "$v" ;; esac
}
__fmt_token_compact() {
  local n whole rem dec
  n="$(__norm_int "$1")"
  if [ "$n" -lt 1000 ]; then printf '%s' "$n"; return; fi
  if [ "$n" -lt 1000000 ]; then
    whole=$((n / 1000)); rem=$((n - whole * 1000)); dec=$((rem / 100))
    if [ "$dec" -eq 0 ]; then printf '%dk' "$whole"; else printf '%d.%dk' "$whole" "$dec"; fi
    return
  fi
  whole=$((n / 1000000)); rem=$((n - whole * 1000000)); dec=$((rem / 100000))
  if [ "$dec" -eq 0 ]; then printf '%dM' "$whole"; else printf '%d.%dM' "$whole" "$dec"; fi
}
__bar() {
  local p n e out="" i
  p="$(__norm_int "$1")"
  if [ "$p" -gt 100 ]; then p=100; fi
  n=$(( (p * $2 + 50) / 100 )); e=$(($2 - n))
  for ((i=0; i<n; i++)); do out+="$3"; done
  for ((i=0; i<e; i++)); do out+="$4"; done
  printf '%s' "$out"
}
__countdown() {
  local diff
  diff="$(__norm_int "$1")"
  if [ "$diff" -le 0 ]; then printf ''; return; fi
  if [ "$diff" -lt 60 ]; then printf 'T-%ds' "$diff"; return; fi
  if [ "$diff" -lt 3600 ]; then printf 'T-%dm%02ds' $((diff/60)) $((diff%60)); return; fi
  printf 'T-%dh%02dm' $((diff/3600)) $(((diff%3600)/60))
}
__dur_human() {
  local total="$1" m s h mm
  if [ "$total" -lt 60 ]; then printf '%ds' "$total"; return; fi
  m=$((total/60)); s=$((total%60))
  if [ "$m" -lt 60 ]; then
    if [ "$s" -gt 0 ]; then printf '%dm %ds' "$m" "$s"; else printf '%dm' "$m"; fi
    return
  fi
  h=$((m/60)); mm=$((m%60))
  if [ "$mm" -gt 0 ]; then printf '%dh %dm' "$h" "$mm"; else printf '%dh' "$h"; fi
}
__now() { printf '%s' "${STATUSLINE_CLOCK_OVERRIDE:-$(date +%s)}"; }
__session_secs() {
  local id="$1" dir file start now
  if [ -z "$id" ]; then printf '0'; return; fi
  dir="${XDG_RUNTIME_DIR:-/tmp}/agy-statusline"
  file="$dir/${id//[^A-Za-z0-9_-]/_}"
  now="$(__now)"
  if [ ! -s "$file" ]; then mkdir -p "$dir" 2>/dev/null && printf '%s' "$now" > "$file" 2>/dev/null; fi
  start="$(cat "$file" 2>/dev/null)"
  start="$(__norm_int "$start")"
  if [ "$start" -eq 0 ] || [ "$start" -gt "$now" ]; then printf '0'; return; fi
  printf '%d' $((now - start))
}

# One jq pass; fields separated by \x1f so empty ones are kept.
IFS=$'\x1f' read -r MODEL DIR EFFORT Q1 Q1RESET Q2 CTX USED TOTAL COST CONV < <(
  printf '%s' "$INPUT" | jq -r '
    def used(q): if q == null then ""
                 elif q.remaining_fraction != null then ((1 - q.remaining_fraction) * 100 | round | tostring)
                 else "" end;
    ([(.quota // {}) | to_entries[] | .value | select(.disabled != true)]
       | sort_by(.reset_in_seconds // 1e15)) as $q
    | [ (.model.display_name // ""),
        (.workspace.current_dir // .cwd // ""),
        (.model.effort // ""),
        used($q[0]),
        (($q[0].reset_in_seconds // "") | tostring),
        used($q[1]),
        ((.context_window.used_percentage // "") | if . == "" then "" else (round | tostring) end),
        ((.context_window.total_input_tokens // 0) | tostring),
        ((.context_window.context_window_size // 0) | tostring),
        ((.cost.total_usd // 0) | tostring),
        (.conversation_id // .session_id // "")
      ] | join("\u001f")' 2>/dev/null
)

BRANCH=""
if [ -n "${DIR:-}" ] && command -v git >/dev/null 2>&1; then
  BRANCH="$(git -C "$DIR" rev-parse --abbrev-ref HEAD 2>/dev/null)"
fi

__emit '38;2;203;166;247' "${MODEL:-}"
__emit '38;2;88;91;112' ' | '
__emit '38;2;137;180;250' "${DIR##*/}"
__emit '38;2;88;91;112' ' | '
__emit '38;2;166;227;161' "$BRANCH"
__emit '38;2;88;91;112' ' | '
__emit '38;2;205;214;244' "${EFFORT:-}"
__emit '38;2;88;91;112' ' | '
__emit '38;2;245;194;231' "${Q1:-}"
__emit '38;2;245;194;231' ' % '
__emit '38;2;245;194;231' "$(__countdown "${Q1RESET:-}")"
__emit '' ' | '
__emit '' "${Q2:-}"
__emit '' ' %'
__reset
printf '\n'
__reset
__emit '38;2;116;199;236' "$(__bar "${CTX:-}" 10 '█' '░')"
__emit '38;2;116;199;236' "${CTX:-}"
__emit '38;2;116;199;236' ' %'
__emit '38;2;88;91;112' ' | '
__emit '38;2;205;214;244' "$(__fmt_token_compact "${USED:-0}")/$(__fmt_token_compact "${TOTAL:-0}")"
__emit '38;2;88;91;112' ' | '
__emit '38;2;250;179;135' "$(printf '$%.2f' "${COST:-0}")"
__emit '38;2;88;91;112' ' | '
__emit '38;2;127;132;156' "$(__dur_human "$(__session_secs "${CONV:-}")")"

exit 0

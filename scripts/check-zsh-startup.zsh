#!/usr/bin/env zsh
emulate -L zsh
setopt NO_UNSET PIPE_FAIL

repo=${DOTFILES_CHECK_REPO:-${${(%):-%N}:A:h:h}}
budget=${ZSH_STARTUP_BUDGET_MS:-350}
skip_bench=0
usage() {
  print 'Usage: check-zsh-startup.zsh [--repo DIR] [--budget-ms MS] [--skip-bench]'
  print 'Defaults: DOTFILES_CHECK_REPO or script root, ZSH_STARTUP_BUDGET_MS or 350.'
  print 'Runtime checks always use an isolated ZDOTDIR.'
}
while (( $# )); do
  case $1 in
    --repo|--budget-ms)
      (( $# >= 2 )) || { usage >&2; exit 2; }
      if [[ $1 == --repo ]]; then repo=$2; else budget=$2; fi
      shift 2 ;;
    --skip-bench) skip_bench=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) usage >&2; exit 2 ;;
  esac
done
[[ $budget == <-> || $budget == <->.<-> ]] || { print -u2 'Expected a nonnegative budget in ms'; exit 2; }
[[ -f $repo/zsh/zshrc ]] || { print -u2 "[FAIL] Missing $repo/zsh/zshrc"; exit 2; }
repo=${repo:A}
failed=0
pass() { print -r -- "[PASS] $*"; }
fail() { print -r -- "[FAIL] $*"; failed=1; }

startup=("$repo/zsh/zshrc" "$repo"/zsh/*.zsh(N^/))
for file in "${startup[@]}" "$repo"/zsh/completions/*(N^/); do
  [[ -f $file ]] || continue
  if zsh -n "$file"; then
    pass "syntax ${file#$repo/}"
  else
    fail "syntax ${file#$repo/}"
  fi
done

# Called with the current command and the enclosing lint_file's local state.
lint_command() {
  local line="${(j: :)@}" prefix='(^|[^[:alnum:]_])brew +--prefix( |[)"]|$)'
  local fork='\$\( *uname([^[:alnum:]_]|$)|(^|[^[:alnum:]_])(readlink|dirname)([^[:alnum:]_]|$)'
  local source_re='(^| )(source|\.) +([^ ]+)'
  if [[ $line =~ $prefix ]]; then
    if [[ $line == *'brew --prefix nvm'* ]]; then
      issues+=('brew --prefix nvm is always forbidden')
    elif (( ! in_function || file == darwin_file )) && (( ! (env_seen && arm_seen && intel_seen) )); then
      issues+=('brew --prefix before HOMEBREW_PREFIX, /opt/homebrew and /usr/local checks')
    fi
  fi
  if [[ " $line " == *' compinit '* ]]; then
    compinit_seen=1
    if [[ " $line " == *' compinit -C '* ]]; then
      cached=1
    elif [[ $1 == compinit ]] && (( ! conditional && ! in_function )); then
      issues+=('unconditional compinit')
    fi
  fi
  (( in_function )) && return
  [[ $line == *HOMEBREW_PREFIX* ]] && env_seen=1
  [[ $line == */opt/homebrew* ]] && arm_seen=1
  [[ $line == */usr/local* ]] && intel_seen=1
  if [[ $line =~ $source_re ]]; then
    case ${(Q)match[3]} in
      *nvm.sh) issues+=('eager nvm.sh sourcing') ;;
      *_bun) issues+=('eager _bun sourcing') ;;
    esac
  fi
  if [[ $file == */zshrc && $line =~ $fork ]]; then
    issues+=("startup fork: $line")
  fi
}

lint_file() {
  # Zsh's lexer drops comments and keeps quoted strings and expansions intact.
  # Only standalone brace tokens affect nesting. A plain command group
  # still executes at startup, unlike a function body.
  local file=$1 darwin_file=$repo/zsh/os-darwin.zsh content=$(<"$1")
  local -a tokens words issues
  local token separator=';' pending=0 depth=0 in_function=0
  local env_seen=0 arm_seen=0 intel_seen=0 compinit_seen=0 cached=0
  local conditional=0
  tokens=("${(@Z+C+)content}" ';')
  for token in "${tokens[@]}"; do
    case $token in
      ';'|'&&'|'||'|'|'|'&'|'{'|'}'|';;')
        (( $#words )) && lint_command "${words[@]}"
        words=()
        separator=$token
        if [[ $token == '{' ]]; then
          (( ++depth ))
          (( pending && ! in_function )) && in_function=$depth
          pending=0
        elif [[ $token == '}' ]]; then
          (( depth == in_function )) && in_function=0
          (( --depth ))
        fi ;;
      *)
        case $token in
          'function'|'()') pending=1 ;;
          if) (( ++conditional )) ;;
          fi) (( --conditional )) ;;
        esac
        words+=("$token") ;;
    esac
  done
  (( compinit_seen && ! cached )) && issues+=('missing compinit -C cache branch')
  if (( $#issues )); then
    local issue
    for issue in "${issues[@]}"; do fail "${file:t}: $issue"; done
  else
    pass "lint ${file:t}"
  fi
}
for file in "${startup[@]}"; do lint_file "$file"; done
(( skip_bench )) && exit $failed

zmodload zsh/datetime || exit 2
tmp=$(mktemp -d "${TMPDIR:-/tmp}/zsh-startup.XXXXXXXX") || exit 2
trap 'rm -rf -- "$tmp"' EXIT
export ZDOTDIR=$tmp
ln -s "$repo/zsh/zshrc" "$tmp/.zshrc" || exit 2
unset DOTFILES MONO_GAC_PREFIX
shell_bin=$commands[zsh]
if "$shell_bin" -l -i -c exit; then pass 'login warmup'; else fail 'login warmup'; fi

# Resolve aliases (including lts/* and partial versions) outside the probe so
# loading nvm for discovery cannot satisfy the lazy-loading assertions.
default_node=''
if [[ -s $HOME/.nvm/alias/default && -d $HOME/.nvm/versions/node ]]; then
  for loader in "$HOME/.nvm/nvm.sh" "${HOMEBREW_PREFIX:-/opt/homebrew}/opt/nvm/nvm.sh" /usr/local/opt/nvm/nvm.sh; do
    [[ -s $loader ]] || continue
    default_node=$(NVM_DIR="$HOME/.nvm" "$shell_bin" -f -c '
      source "$1" --no-use && nvm version default
    ' zsh "$loader")
    break
  done
fi

probe=$(cat <<'PROBE'
emulate -L zsh
errors=0
check() {
  local label=$1
  shift
  if "$@"; then
    print -r -- "[PASS] $label"
  else
    print -r -- "[FAIL] $label"
    errors=1
  fi
}
check "DOTFILES=${DOTFILES:-unset} (expected $1)" test "${DOTFILES:A}" = "$1"
if [[ $OSTYPE == darwin* ]] && [[ -d /opt/homebrew || -d /usr/local || -n ${commands[brew]} ]]; then
  check 'MONO_GAC_PREFIX set' test -n "$MONO_GAC_PREFIX"
fi
if [[ -f $HOME/.bun/_bun ]]; then
  check 'Bun completion registered' test "${+_comps[bun]}" = 1
fi
if [[ -n $2 && -x $HOME/.nvm/versions/node/$2/bin/node ]]; then
  node_path=$(whence -p node)
  if [[ $node_path == "$HOME/.nvm/versions/node/"* ]]; then
    print -r -- "[PASS] node resolves to $node_path"
  else
    print -r -- "[FAIL] expected NVM node, found ${node_path:-none}"
    errors=1
  fi
  check 'nvm is a function' test "$+functions[nvm]" = 1
  check 'nvm_ls not loaded at startup' test "$+functions[nvm_ls]" = 0
  if nvm --version >/dev/null; then
    print -r -- '[PASS] nvm --version succeeds'
  else
    print -r -- '[FAIL] nvm --version succeeds'
    errors=1
  fi
else
  print '[SKIP] no resolved NVM default'
fi
print -r -- "$errors" > "$3"
exit "$errors"
PROBE
)
if "$shell_bin" -l -i -c "$probe" zsh "$repo" "$default_node" "$tmp/result" &&
   [[ -s $tmp/result && $(<"$tmp/result") == 0 ]]; then
  pass 'login parity'
else
  fail 'login parity'
fi

if [[ $OSTYPE == darwin* ]]; then
  # A non-login shell avoids macOS path_helper reordering PATH. Record calls
  # even if the candidate ignores brew's exit status or redirects stderr.
  mkdir "$tmp/bin" || exit 2
  print -rl -- '#!/bin/sh' ': > "$ZDOTDIR/brew-called"' 'exit 99' > "$tmp/bin/brew" || exit 2
  chmod +x "$tmp/bin/brew" || exit 2
  if PATH="$tmp/bin:$PATH" "$shell_bin" -i -c '[[ ${DOTFILES:A} == "$1" ]]' zsh "$repo" &&
     [[ ! -e $tmp/brew-called ]]; then
    pass 'startup with poisoned brew'
  else
    fail 'startup invoked poisoned brew or failed with it on PATH'
  fi
fi

benchmark() {
  local mode=$1
  shift
  local -a runs sorted
  local -F 3 elapsed
  local -F 6 start
  local summary
  repeat 5; do
    start=$EPOCHREALTIME
    "$shell_bin" "$@" -i -c exit || fail "$mode startup exited with $?"
    (( elapsed = (EPOCHREALTIME - start) * 1000 ))
    runs+=("$elapsed")
  done
  sorted=("${(@on)runs}")
  summary="$mode (ms) min=$sorted[1] median=$sorted[3] max=$sorted[5] runs=[${(j:, :)runs}] budget=$budget"
  if (( sorted[3] <= budget )); then pass "$summary"; else fail "$summary (median exceeds budget)"; fi
}
benchmark login-interactive -l
benchmark interactive
exit $failed

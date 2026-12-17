# macOS-only shell setup (Homebrew paths, nvm, Mono, Herd).

_brew_prefix=""
if [[ -n "${HOMEBREW_PREFIX:-}" && -d "$HOMEBREW_PREFIX" ]]; then
  _brew_prefix="$HOMEBREW_PREFIX"
elif [[ -d /opt/homebrew ]]; then
  _brew_prefix=/opt/homebrew
elif [[ -d /usr/local ]]; then
  _brew_prefix=/usr/local
elif command -v brew &>/dev/null; then
  _brew_prefix="$(brew --prefix 2>/dev/null)" || _brew_prefix=""
fi

export NVM_DIR="${NVM_DIR:-$HOME/.nvm}"
source "${${(%):-%N}:A:h}/nvm.zsh"
_nvm_candidates=()
if [[ -n "$_brew_prefix" ]]; then
  export MONO_GAC_PREFIX="$_brew_prefix"
  _nvm_candidates=("$_brew_prefix/opt/nvm/nvm.sh" "$_brew_prefix/opt/nvm/etc/bash_completion.d/nvm")
fi
_dotfiles_nvm_setup "${_nvm_candidates[@]}" "$NVM_DIR/nvm.sh" "$NVM_DIR/bash_completion"
unset _brew_prefix _nvm_candidates

_herd_bin="$HOME/.config/herd-lite/bin"
if [[ -d "$_herd_bin" ]]; then
  path_prepend "$_herd_bin"
  export PHP_INI_SCAN_DIR="${_herd_bin}${PHP_INI_SCAN_DIR:+:$PHP_INI_SCAN_DIR}"
fi
unset _herd_bin
export PATH

# Linux (Arch) shell setup.

export NVM_DIR="${NVM_DIR:-$HOME/.nvm}"
source "${${(%):-%N}:A:h}/nvm.zsh"
_dotfiles_nvm_setup "$NVM_DIR/nvm.sh" "$NVM_DIR/bash_completion"

# Composer global bin (when install.sh ran composer global require)
if [[ -d "$HOME/.composer/vendor/bin" ]]; then
  path_prepend "$HOME/.composer/vendor/bin"
elif [[ -d "${XDG_CONFIG_HOME:-$HOME/.config}/composer/vendor/bin" ]]; then
  path_prepend "${XDG_CONFIG_HOME:-$HOME/.config}/composer/vendor/bin"
elif command -v composer &>/dev/null; then
  _composer_bin="$(composer global config bin-dir --absolute 2>/dev/null)" || _composer_bin=""
  [[ -n "$_composer_bin" && -d "$_composer_bin" ]] && path_prepend "$_composer_bin"
  unset _composer_bin
fi
export PATH

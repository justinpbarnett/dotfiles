# Resolve nvm's default without loading nvm.sh or launching a subprocess.
_dotfiles_nvm_resolve_default_bin() {
  local nvm_dir="$1" alias_file="$1/alias/default" target prefix
  local -a versions
  local -i hops=0

  while true; do
    [[ -f "$alias_file" && -r "$alias_file" ]] || return 1
    IFS= read -r target < "$alias_file" || [[ -n "$target" ]] || return 1
    target="${target//[[:space:]]/}"
    case "$target" in
      ''|system) return 1 ;;
      node|stable) break ;;
    esac
    alias_file="$nvm_dir/alias/$target"
    [[ -r "$alias_file" ]] || break
    (( ++hops <= 10 )) || return 1
  done

  if [[ "$target" == node || "$target" == stable ]]; then
    versions=("$nvm_dir"/versions/node/v*(/NnOn))
  else
    prefix="${target#v}"
    [[ -n "$prefix" ]] || return 1
    if [[ -d "$nvm_dir/versions/node/v$prefix/bin" ]]; then
      REPLY="$nvm_dir/versions/node/v$prefix/bin"
      return 0
    fi
    versions=("$nvm_dir"/versions/node/v$prefix.*(/NnOn))
  fi
  (( $#versions )) && [[ -d "$versions[1]/bin" ]] || return 1
  REPLY="$versions[1]/bin"
}

_dotfiles_nvm_setup() {
  local REPLY
  if _dotfiles_nvm_resolve_default_bin "$NVM_DIR"; then
    # macOS login shells can move an inherited nvm path behind system Node.
    path=("${(@)path:#"$REPLY"}")
    path_prepend "$REPLY"
    export NVM_BIN="$REPLY"
    [[ -d "${REPLY:h}/include/node" ]] && export NVM_INC="${REPLY:h}/include/node"
  fi

  # Each candidate script is followed by its matching completion file.
  while (( $# >= 2 )); do
    if [[ -r "$1" && -s "$1" ]]; then
      _DOTFILES_NVM_SH="$1"
      _DOTFILES_NVM_COMP="$2"
      nvm() {
        unfunction nvm 2>/dev/null
        local _sh="$_DOTFILES_NVM_SH" _comp="$_DOTFILES_NVM_COMP"
        unset _DOTFILES_NVM_SH _DOTFILES_NVM_COMP
        if [[ -n "${NVM_BIN:-}" ]]; then
          . "$_sh" --no-use
        else
          . "$_sh"
        fi
        [[ -n "$_comp" && -s "$_comp" ]] && . "$_comp"
        nvm "$@"
      }
      return 0
    fi
    shift 2
  done
}

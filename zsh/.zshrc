# ~/.zshrc — read by interactive zsh shells.
#
# Verified against: ArchWiki "zsh", zshoptions(1), zshbuiltins(1), zshmodules(1)
# Reviewed: 2026-12-15

# ── History ───────────────────────────────────────────────────────────
HISTFILE="$XDG_STATE_HOME/zsh/history"
HISTSIZE=10000
SAVEHIST=10000
[[ -d $HISTFILE:h ]] || mkdir -p -- "$HISTFILE:h"

setopt INC_APPEND_HISTORY        # write each command immediately
setopt SHARE_HISTORY             # all shells share one history
setopt HIST_IGNORE_DUPS          # do not store duplicates of the previous cmd
setopt HIST_IGNORE_SPACE         # ignore commands starting with a space
setopt HIST_REDUCE_BLANKS        # collapse runs of whitespace before saving
setopt EXTENDED_HISTORY          # save timestamp + duration

# ── Behaviour ─────────────────────────────────────────────────────────
setopt AUTO_CD                   # `dirname` alone cd's into it
setopt AUTO_PUSHD                # cd pushes to dir stack
setopt PUSHD_IGNORE_DUPS
setopt INTERACTIVE_COMMENTS      # allow # comments in interactive shells

# ── Completion ────────────────────────────────────────────────────────
autoload -U colors && colors
autoload -Uz compinit
zmodload zsh/complist
# Never share compiled code across Zsh versions.
_zcache="$XDG_CACHE_HOME/zsh/$ZSH_VERSION"
() {
    setopt local_options extended_glob
    [[ -d $_zcache ]] || mkdir -pm 700 -- "$_zcache" 2>/dev/null
    if [[ -z ${_zcache}(#qN/U^WI) || -z ${_zcache:h}(#qN/U^WI) || ! -w $_zcache ]] ||
       ! zmodload zsh/stat; then
        _zcache=''
    fi
}

# Compile beside a cached source or symlink, never inside a package directory.
_zcache_compile() {
    local file=$1 tmp=$1.$$.zwc
    local -A src zwc
    zstat -H src -- "$file" || return 1
    if [[ -s $file.zwc ]] && zstat -H zwc -- "$file.zwc" &&
       (( zwc[mtime] >= src[ctime] && zwc[mtime] >= src[mtime] )) &&
       zcompile -t "$file.zwc" &>/dev/null; then
        return 0
    fi
    zcompile -U "$tmp" "$file" && mv -f -- "$tmp" "$file.zwc"
}

() {
    setopt local_options extended_glob
    local dump="$_zcache/zcompdump"
    if [[ -z $_zcache ]]; then
        compinit -D
        return
    fi
    local header
    if [[ -s $dump && -n ${dump}(#qN.mh-24) ]] &&
       read -r header < "$dump" && [[ $header == '#files: '*'version: '$ZSH_VERSION ]]; then
        compinit -C -d "$dump"
    else
        # An unchanged dump is not rewritten after the daily security audit.
        compinit -d "$dump" && [[ -s $dump ]] && touch -- "$dump"
    fi
    [[ -s $dump ]] && _zcache_compile "$dump" 2>/dev/null
}

# Case-insensitive completion, group results by tag.
zstyle ':completion:*' matcher-list 'm:{a-zA-Z}={A-Za-z}' 'r:|[._-]=* r:|=*' 'l:|=* r:|=*'
zstyle ':completion:*' menu select
zstyle ':completion:*' list-colors "${(s.:.)LS_COLORS}"
zstyle ':completion:*' group-name ''

# ── Key bindings (sane defaults) ──────────────────────────────────────
bindkey -e                                   # emacs keymap
bindkey '^[[H'   beginning-of-line           # Home
bindkey '^[[F'   end-of-line                 # End
bindkey '^[[3~'  delete-char                 # Delete
bindkey '^[[1;5C' forward-word               # Ctrl+Right
bindkey '^[[1;5D' backward-word              # Ctrl+Left

# History prefix search, like Oh My Zsh: type `cd ` and press Up to
# cycle only through previous commands that begin with that prefix.
autoload -Uz up-line-or-beginning-search down-line-or-beginning-search
zle -N up-line-or-beginning-search
zle -N down-line-or-beginning-search
zmodload zsh/terminfo 2>/dev/null || true
bindkey "${terminfo[kcuu1]:-$'\e[A'}" up-line-or-beginning-search
bindkey "${terminfo[kcud1]:-$'\e[B'}" down-line-or-beginning-search
bindkey '^[[A' up-line-or-beginning-search
bindkey '^[[B' down-line-or-beginning-search
bindkey '^[OA' up-line-or-beginning-search
bindkey '^[OB' down-line-or-beginning-search
bindkey '^P' up-line-or-beginning-search
bindkey '^N' down-line-or-beginning-search

# ── Plugins (installed via pacman) ────────────────────────────────────
_plugins=/usr/share/zsh/plugins
_suggestions=$_plugins/zsh-autosuggestions/zsh-autosuggestions.zsh
_zcache_plugin() {
    [[ -d $2:h ]] || mkdir -p -- "$2:h" || return
    [[ $2 -ef $1 ]] || ln -sf -- "$1" "$2" || return
    _zcache_compile "$2"
}
() {
    [[ -n $_zcache ]] || return
    local src link
    if [[ -r $_suggestions ]]; then
        link=$_zcache/${_suggestions:t}
        _zcache_plugin "$_suggestions" "$link" && _suggestions=$link
    fi
    [[ -z $ZSH_HIGHLIGHT_HIGHLIGHTERS_DIR ]] || return
    local -a files=($_plugins/zsh-syntax-highlighting/highlighters/*/*-highlighter.zsh(N))
    (( $#files )) || return
    for src in $files; do
        link=$_zcache/highlighters/${src:h:t}/${src:t}
        _zcache_plugin "$src" "$link" || return
    done
    local -a dirs=($_zcache/highlighters/*(N/))
    (( $#dirs == $#files )) || return
    ZSH_HIGHLIGHT_HIGHLIGHTERS_DIR=$_zcache/highlighters
} 2>/dev/null
[[ -r $_plugins/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh ]] &&
    source "$_plugins/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh"
[[ -r $_suggestions ]] && source "$_suggestions"
unset _plugins _suggestions
unfunction _zcache_compile _zcache_plugin

# Subtle autosuggest color on near-black background.
ZSH_AUTOSUGGEST_HIGHLIGHT_STYLE="fg=#5a5a66"

# Disable path highlighting, which is too noisy on the prompt and in the
ZSH_HIGHLIGHT_STYLES[path]=none
ZSH_HIGHLIGHT_STYLES[path_prefix]=none

# ── LS_COLORS ────────────────────────────────────────────────────────
# Los defaults de dircolors usan fondos brillantes (ow=34;42, tw=30;42)
# que en fondo negro pierden el texto. Se reemplazan por solo foreground.
#   ow = other-writable (sin sticky)  → azul negrita
#   tw = sticky + world-writable      → cian negrita
#   st = sticky (no world-writable)   → azul subrayado
eval "$(dircolors -b 2>/dev/null)" || true
export LS_COLORS="${LS_COLORS}:ow=1;34:tw=1;36:st=4;34"

# ── Functions ─────────────────────────────────────────────────────────
vscode() {
    code . --profile "${1:?usage: vscode <profile>}"
}

# ── Aliases ───────────────────────────────────────────────────────────
alias ls='ls --color=auto --group-directories-first'
alias ll='ls -lah'
alias la='ls -A'
alias l='ls -CF'
alias grep='grep --color=auto'
alias diff='diff --color=auto'
alias ip='ip --color=auto'

# Pacman/paru shortcuts.
alias p='sudo pacman'
alias pi='sudo pacman -S --needed'
alias pr='sudo pacman -Rns'
alias pq='pacman -Q'
# Force PKGBUILD review on every AUR build/upgrade (hardening after the
# "Atomic Arch" AUR supply-chain attack). `y` inherits this via alias
# recursion. Bootstrap scripts keep --noconfirm for clean provisioning.
alias paru='paru --review'
alias y='paru'

# Quick reload.
alias zreload='exec zsh -l'
alias awake='swayfx-keep-awake'

# ── Prompt: starship ──────────────────────────────────────────────────
if (( $+commands[starship] )); then
    # Cache the generated shell code, not the prompt or session key.
    _starship_init() {
        local -A info
        [[ -n $_zcache ]] && zstat -H info -- "$commands[starship]" || return 1
        local init="$_zcache/starship-$info[device]-$info[inode]-$info[ctime].zsh"
        if [[ ! -s $init ]]; then
            starship init zsh >| "$init.$$" && [[ -s $init.$$ ]] &&
                mv -f -- "$init.$$" "$init" || return 1
        fi
        source "$init" && (( $+functions[prompt_starship_precmd] ))
    }
    _starship_init 2>/dev/null || eval "$(starship init zsh)"
    unfunction _starship_init
fi
unset _zcache

# Keep Starship's add_newline=false, but separate command output from
# the next prompt after the command has finished (except clear/reset).
autoload -Uz add-zsh-hook
_swayfx_last_cmd=""
_swayfx_capture_last_command() {
    local cmd="${1#"${1%%[![:space:]]*}"}"
    _swayfx_last_cmd="$cmd"
}
_swayfx_prompt_spacing_after_command() {
    if [[ -n "${_SWAYFX_PROMPT_SPACING_READY:-}" ]]; then
        case "$_swayfx_last_cmd" in
            (clear|clear\ *|reset|reset\ *|tput\ clear*|tput\ reset*)
                ;;
            (*)
                print
                ;;
        esac
    fi
    _SWAYFX_PROMPT_SPACING_READY=1
}
add-zsh-hook preexec _swayfx_capture_last_command
add-zsh-hook precmd _swayfx_prompt_spacing_after_command

# ── SSH Agent ─────────────────────────────────────────────────────────
# Persist the agent env so every shell inherits SSH_AUTH_SOCK; keys load
# on first use via AddKeysToAgent in ~/.ssh/config.
_ssh_env="$XDG_STATE_HOME/ssh-agent.env"
if [ ! -S "${SSH_AUTH_SOCK:-}" ] && [ -r "$_ssh_env" ]; then
    . "$_ssh_env" >/dev/null
fi
if [ ! -S "${SSH_AUTH_SOCK:-}" ]; then
    (umask 077; ssh-agent -s >| "$_ssh_env")
    . "$_ssh_env" >/dev/null
fi
unset _ssh_env

export PATH="$PATH:$HOME/Development/flutter/bin"

export CHROME_EXECUTABLE=/usr/bin/brave-origin

# SDK gestionado con las command-line tools de Google (no AUR) tras Atomic Arch.
export ANDROID_HOME=/opt/android/sdk
export ANDROID_SDK_ROOT=$ANDROID_HOME
export ANDROID_AVD_HOME=$HOME/.config/.android/avd
export PATH=$ANDROID_HOME/cmdline-tools/latest/bin:$ANDROID_HOME/platform-tools:$ANDROID_HOME/emulator:$PATH

# >>> opencode-dotfiles skills env >>>
# Wrappea `opencode` para que cargue el venv y NODE_PATH aislados solo
# en esa invocacion (no contamina el resto del shell).
opencode() {
    if [ -f "$HOME/.config/opencode/skills-env.sh" ]; then
        ( . "$HOME/.config/opencode/skills-env.sh"; command opencode "$@" )
    else
        command opencode "$@"
    fi
}
# <<< opencode-dotfiles skills env <<<

alias oc='command opencode'

alias oc-last='command opencode --continue'

# >>> gentle-dotfiles >>>
case ":$PATH:" in
  *":$HOME/.local/bin:"*) ;;
  *) export PATH="$HOME/.local/bin:$PATH" ;;
esac
# <<< gentle-dotfiles <<<

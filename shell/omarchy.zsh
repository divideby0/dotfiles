# Omarchy's shell look and feel, layered on top of Oh My Zsh.
#
# Ported from omarchy-zsh (shell/zoptions), omadots (shell/envs, inits) and
# Omarchy's own default/bash/aliases: github.com/omacom-io/omarchy-zsh,
# github.com/omacom-io/omadots, github.com/basecamp/omarchy.
# zshrc sources this after Oh My Zsh, so where the two overlap Omarchy wins.
# It is skipped on Omarchy itself, which already loads the originals.
#
# Left out on purpose:
#   - Omarchy's Up/Down history binding: Oh My Zsh's history-substring-search
#     plugin already binds those keys, and searches more of the line.
#   - EXTENDED_GLOB: it makes ^ a glob character, so `git show HEAD^` fails
#     with "no matches found".
#   - CHASE_LINKS: cd'ing through a symlink would show the resolved path.
#   - open() (xdg-open, Linux only), n (nvim), o/a (omarchy), and the
#     opencode, codex, agy, rails and tdl aliases.

# =============================================================================
# Options
# =============================================================================
setopt COMBINING_CHARS
setopt APPEND_HISTORY HIST_IGNORE_ALL_DUPS HIST_REDUCE_BLANKS HIST_VERIFY
setopt AUTO_CD INTERACTIVE_COMMENTS
unsetopt BEEP

# =============================================================================
# Completion: case-insensitive, highlighted menu, colored listings
# =============================================================================
setopt COMPLETE_IN_WORD ALWAYS_TO_END AUTO_LIST LIST_AMBIGUOUS AUTO_MENU
unsetopt MENU_COMPLETE BASH_AUTO_LIST

zmodload zsh/complist
zstyle ':completion:*' matcher-list 'm:{a-zA-Z}={A-Za-z}' 'r:|=* l:|=*'
zstyle ':completion:*' menu select

# macOS has no dircolors; coreutils from Homebrew provides gdircolors.
if [[ -z $LS_COLORS ]]; then
  if (( $+commands[dircolors] )); then
    eval "$(dircolors -b)"
  elif (( $+commands[gdircolors] )); then
    eval "$(gdircolors -b)"
  fi
fi
zstyle ':completion:*' list-colors "${(s.:.)LS_COLORS}"
zstyle -d ':completion:*' file-list
zstyle ':completion:*' list-prompt ''
zstyle ':completion:*' select-prompt ''
zstyle ':completion:*' match-hidden-files off

# Shift-Tab cycles the completion menu backwards
bindkey '^[[Z' reverse-menu-complete
bindkey -M menuselect '^[[Z' reverse-menu-complete

# =============================================================================
# Environment
# =============================================================================
export BAT_THEME=ansi
if (( $+commands[bat] )); then
  export MANROFFOPT="-c"
  export MANPAGER="sh -c 'col -bx | bat -l man -p'"
fi

# =============================================================================
# Tools: zoxide and fzf (Starship and mise are set up in zshrc)
# =============================================================================
(( $+commands[zoxide] )) && eval "$(zoxide init zsh)"

if (( $+commands[fzf] )); then
  # fzf's own key bindings (Ctrl+R history, Ctrl+T files, Alt+C cd) and
  # ** completion; Arch loads these from /usr/share/fzf instead.
  source <(fzf --zsh)

  # File/directory search (Ctrl+Alt+F)
  fzf-file-widget() {
    local fd_cmd=$(command -v fdfind || command -v fd || echo "fd")
    local current_token="${LBUFFER##* }"
    local expanded_token=""
    if [[ -n "$current_token" ]]; then
      expanded_token=$(eval echo "$current_token" 2>/dev/null || echo "$current_token")
    fi

    local selected
    if [[ "$expanded_token" == */ ]] && [[ -d "$expanded_token" ]]; then
      selected=$($fd_cmd --color=always --base-directory="$expanded_token" 2>/dev/null | \
        fzf --multi --ansi --prompt="Directory $expanded_token> " \
          --preview="[[ -d $expanded_token{} ]] && ls -lah $expanded_token{} || bat --color=always --style=numbers $expanded_token{} 2>/dev/null || cat $expanded_token{}")
      [[ -n "$selected" ]] && selected="${expanded_token}${selected}"
    else
      selected=$($fd_cmd --color=always 2>/dev/null | \
        fzf --multi --ansi --prompt="Directory> " --query="$expanded_token" \
          --preview="[[ -d {} ]] && ls -lah {} || bat --color=always --style=numbers {} 2>/dev/null || cat {}")
    fi

    if [[ -n "$selected" ]]; then
      selected=$(printf '%q' "$selected")
      LBUFFER="${LBUFFER%$current_token}${selected} "
    fi
    zle reset-prompt
  }
  zle -N fzf-file-widget
  bindkey '^[^F' fzf-file-widget

  # Git log search, inserts the selected commit hashes (Ctrl+Alt+L)
  fzf-git-log-widget() {
    if ! git rev-parse --git-dir >/dev/null 2>&1; then
      echo "Not in a git repository." >&2
      return 1
    fi

    local selected
    selected=$(git log --no-show-signature --color=always \
      --format='%C(bold blue)%h%C(reset) - %C(cyan)%ad%C(reset) %C(yellow)%d%C(reset) %C(normal)%s%C(reset)  %C(dim normal)[%an]%C(reset)' \
      --date=short | \
      fzf --ansi --multi --scheme=history --prompt="Git Log> " \
        --preview='git show --color=always --stat --patch {1}' \
        --preview-window=right:50%:wrap | \
      awk '{print $1}' | \
      xargs -I {} git rev-parse {} 2>/dev/null | \
      tr '\n' ' ')

    if [[ -n "$selected" ]]; then
      LBUFFER="${LBUFFER}${selected}"
    fi
    zle reset-prompt
  }
  zle -N fzf-git-log-widget
  bindkey '^[^L' fzf-git-log-widget

  # Shell variable search (Ctrl+Alt+V)
  fzf-variables-widget() {
    local current_token="${LBUFFER##* }"
    local cleaned_token="${current_token#\$}"

    local selected
    selected=$(typeset -p | awk '{print $1, $2}' | sort -u | awk '{print $2}' | \
      fzf --multi --prompt="Variables> " --preview-window=wrap \
        --preview='echo {} && typeset -p {} 2>/dev/null || echo "No details available"' \
        --query="$cleaned_token")

    if [[ -n "$selected" ]]; then
      if [[ "$current_token" == \$* ]]; then
        selected="\$${selected}"
      fi
      LBUFFER="${LBUFFER%$current_token}${selected} "
    fi
    zle reset-prompt
  }
  zle -N fzf-variables-widget
  bindkey '^[^V' fzf-variables-widget
fi

# =============================================================================
# Aliases (Omarchy default/bash/aliases)
# =============================================================================

# Fuzzy find with a bat preview; eff opens the pick in $EDITOR.
# Replaces common-aliases' ff (find . -type f -name).
alias ff="fzf --preview 'bat --style=numbers --color=always {}'"
eff() { local file; file=$(ff) && [[ -n $file ]] && ${=EDITOR} "$file" "$@"; }

# cd falls back to zoxide's frecency jump when the target is not a directory
if (( $+commands[zoxide] )); then
  alias cd="zd"
  zd() {
    if (( $# == 0 )); then
      builtin cd ~ || return
    elif [[ -d $1 ]]; then
      builtin cd "$1" || return
    else
      if ! z "$@"; then
        echo "Error: Directory not found"
        return 1
      fi

      printf "\U000F17A9 "
      pwd
    fi
  }
fi

# Directories
alias ..='cd ..'
alias ...='cd ../..'
alias ....='cd ../../..'

# Tools
alias cx='printf "\033[2J\033[3J\033[H" && claude --permission-mode auto'
alias d='docker'
alias t='tmux attach || tmux new -s Work'
alias h='herdr'
# mise up, honoring minimum_release_age in mise/config.toml
alias mup='mise up'

# Git. Note gcm replaces Oh My Zsh's gcm (git checkout main):
# use gcom for that, or unalias gcm in ~/.zshrc.local.
alias g='git'
alias gcm='git commit -m'
alias gcam='git commit -a -m'
alias gcad='git commit -a --amend'
alias gcom='git checkout $(git_main_branch)'

# =============================================================================
# Helpers from Omarchy's default/bash/fns (compression, ssh-port-forwarding,
# worktrees), adapted for macOS and Oh My Zsh
# =============================================================================

# tar.gz a directory or file; shadows macOS's legacy LZW /usr/bin/compress
# in interactive shells only (scripts still get the original)
compress() {
  local target="${1%/}"
  tar -czf "$target.tar.gz" -C "${target:h}" "${target:t}"
}
alias decompress='tar -xzf'

# Forward local ports to the same ports on a host: fip <host> <port>...
fip() {
  (( $# < 2 )) && { echo "Usage: fip <host> <port1> [port2] ..."; return 1; }
  local host="$1" port
  shift
  for port in "$@"; do
    ssh -f -N -L "${port}:localhost:${port}" "$host" \
      && echo "Forwarding localhost:$port -> $host:$port"
  done
}

# Stop forwards started by fip: dip <port>...
dip() {
  (( $# == 0 )) && { echo "Usage: dip <port1> [port2] ..."; return 1; }
  local port
  for port in "$@"; do
    pkill -f "ssh.*-L ${port}:localhost:${port}" \
      && echo "Stopped forwarding port $port" \
      || echo "No forwarding on port $port"
  done
}

# List active forwards (macOS pgrep: -l -f, not Linux's -a)
lip() { pgrep -lf "ssh.*-L [0-9]+:localhost:[0-9]+" || echo "No active forwards"; }

# Worktrees. Omarchy calls these ga/gd, which Oh My Zsh's git plugin uses
# for `git add` and `git diff`.
# wta <branch>: new branch in a sibling worktree ../<repo>--<branch>, cd there
wta() {
  [[ -z $1 ]] && { echo "Usage: wta <branch>"; return 1; }
  local branch="$1"
  local wt_path="../${PWD##*/}--${branch//\//-}"
  git worktree add -b "$branch" "$wt_path" || return 1
  (( $+commands[mise] )) && mise trust --quiet "$wt_path"
  cd "$wt_path"
}

# wtd: from inside a wta worktree, remove it and delete its branch
wtd() {
  local cwd="$PWD" worktree="${PWD##*/}" root branch
  root="${worktree%%--*}"
  # Refuse outside a <repo>--<branch> directory
  [[ $root == "$worktree" ]] && { echo "wtd: not in a wta worktree"; return 1; }
  read -q "?Remove worktree $worktree and its branch? [y/N] " || { echo; return 1; }
  echo
  branch=$(git branch --show-current 2>/dev/null)
  cd "../$root" || return 1
  git worktree remove --force "$cwd" || return 1
  [[ -n $branch ]] && git branch -D "$branch"
}

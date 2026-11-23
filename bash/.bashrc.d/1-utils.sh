# enable color support of ls and also add handy aliases
if [ -x /usr/bin/dircolors ]; then
  test -r ~/.dircolors && eval "$(dircolors -b ~/.dircolors)" || eval "$(dircolors -b)"
  # Override default black-background orphan/missing symlink colors (40;31;01)
  # with white text on theme red (41) so it stays consistent on light and dark themes
  LS_COLORS="${LS_COLORS}:or=41;38;2;255;255;255:mi=41;38;2;255;255;255:"
  # alias ls="ls --color=auto"
  #alias dir="dir --color=auto"
  #alias vdir="vdir --color=auto"

  alias grep="grep --color=auto"
  alias fgrep="fgrep --color=auto"
  alias egrep="egrep --color=auto"
fi

# Custom aliases
alias reboot="sudo reboot && exit"
alias shutdown="sudo shutdown now"
alias ncu="npx -y npm-check-updates"

# override `ls` to use `eza` if available
if [ $(command -v eza) ]; then
  export EZA_CONFIG_DIR="$HOME/.config/eza"

  alias ls="eza --group-directories-first --color=always"
  alias ll="eza --long --group-directories-first --color=always"
  alias la="eza --all --long --group-directories-first --color=always"
  alias l="eza -CF --group-directories-first --color=always"
else
  alias ls="ls --color=auto"
  alias ll="ls -l"
  alias la="ls -la"
  alias l="ls -CF"
fi

# use neovim if available
if [ $(command -v nvim) ]; then
  alias nv="nvim"
  alias vi_orig="$(command -v vi)"
  alias vim_orig="$(command -v vim)"
  alias vi="nvim"
  alias vim="nvim"
fi

# meld fallback
if [ ! "$(command -v meld)" ]; then
  alias meld="diff"
fi

# better default search for rg (search hidden files, exclude git)
if [ $(command -v rg) ]; then
  alias rg="rg --hidden --glob '!.git'"
fi

# use bat instead of cat
alias cat_orig="$(command -v cat)"
if [ $(command -v bat) ]; then
  export BAT_THEME="ansi"
  alias cat="bat"
fi

if [ $(command -v brew) ]; then
  alias brew_upgrade="brew upgrade && brew upgrade --cask"
fi

if [ $(command -v appman) ]; then
  alias am="appman"
fi

# docker-compose muscle memory
if [ $(command -v docker) ] && [ ! $(command -v docker-compose) ]; then
  alias docker-compose="docker compose"
fi

# Try to copy clipboard with wayland, fallback to x11
if [ $(command -v wl-copy) ]; then
  function clip() {
    cat_orig $1 | wl-copy
  }
elif [ $(command -v xclip) ]; then
  function clip() {
    cat_orig $1 | xclip -selection clipboard
  }
fi

# Installed via "npm install -g @16bitweather/weather-cli"
if [ ! $(command -v weather) ]; then
  alias weather="weather forecast"
else
  alias weather="curl https://wttr.in"
fi

if [ -d $HOME/Github/Kokoro-FastAPI ]; then
  alias kokoro="docker-compose -f $HOME/Github/Kokoro-FastAPI/docker/cpu/docker-compose.yml up"
fi

# Dotfile helper functions
dot() {
  pushd $DOTFILES >/dev/null
}

dotpull() {
  pushd $DOTFILES >/dev/null
  git checkout HEAD -- nvim/.config/nvim/lazy-lock.json 2>/dev/null
  git pull
  popd >/dev/null
}

bashrc() {
  vim $DOTFILES/bash/.bashrc.d/
}

# Install basic homebrew utils
if [ $(command -v brew) ]; then
  homebrew_install() {
    brew install fd rg eza nvim bat fzf starship direnv
  }
fi

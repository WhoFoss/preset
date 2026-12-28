# ~/.bashrc
# ==============================
# Execução apenas interativa
# ==============================
case $- in
    *i*) ;;
      *) return;;
esac

# ==============================
# Histórico
# ==============================
HISTCONTROL=ignoreboth
HISTSIZE=1000
HISTFILESIZE=2000

shopt -s histappend
shopt -s checkwinsize

# ==============================
# Ambiente
# ==============================
[ -x /usr/bin/lesspipe ] && eval "$(SHELL=/bin/bash lesspipe)"

if [ -z "${debian_chroot:-}" ] && [ -r /etc/debian_chroot ]; then
    debian_chroot=$(< /etc/debian_chroot)
fi

# ==============================
# Prompt (PS1) - Powerline WhoFoss
# ==============================
# Define cores, ícones e ativa o prompt
ps1_powerline() {
  NOME="whofoss"; GIT_SUJO=0; PROMPT_DIRTRIM=3
  ICONE=$'\uf306'; SEP=$'\ue0b1'; GIT_ICONE=$'\ue0a0'; PONTA=$'\ue0b0'; INICIO=$'\ue0b6'

  # Suporte a SSH: mostra usuário@servidor
  [[ -n $SSH_CONNECTION || -n $SSH_TTY ]] && NOME="${USER}@${HOSTNAME%%.*}"
  tput sgr0 >/dev/null 2>&1 || export TERM=xterm-256color

  # Protege os códigos do tput para o readline
  _c() { printf '\001%s\002' "$(tput "$@")"; }
  C_RST=$(_c sgr0);        C_FUNDO=$(_c setab 235)
  C_CINZA=$(_c setaf 240); C_BRANCO=$(_c setaf 255)
  C_MEDIO=$(_c setaf 245); C_VERMELHO=$(_c setaf 1)
  C_PONTA=$(_c setaf 235)

  # Obtém a branch atual do Git
  _ps1_git() {
    _PS1_RAMO=""
    local saida ramo marca=""
    saida=$(git status --porcelain=v2 --branch --untracked-files=no 2>/dev/null) || return
    ramo=$(sed -n 's/^# branch.head //p' <<<"$saida")
    [[ $ramo == "(detached)" ]] && ramo=$(git rev-parse --short HEAD 2>/dev/null)
    ramo=${ramo//[\$\`\\]/}
    if ((GIT_SUJO)) && grep -qv '^#' <<<"$saida"; then marca="*"; fi
    _PS1_RAMO="${ramo}${marca}"
  }

  # Monta o prompt a cada comando
  _ps1_montar() {
    local rc=$?
    local cor=$C_BRANCO sep=$C_CINZA nome=$C_BRANCO caminho=$C_BRANCO esq
    ((rc)) && cor=$C_VERMELHO sep=$C_VERMELHO nome=$C_VERMELHO caminho=$C_VERMELHO

    printf '\033]0;%s@%s:%s\007' "$USER" "${HOSTNAME%%.*}" "${PWD/#$HOME/\~}"

    esq="${C_PONTA}${INICIO}${C_FUNDO}${cor}${ICONE} ${sep}${SEP} ${nome}${NOME} ${sep}${SEP} ${caminho}\w "

    _ps1_git
    [[ -n $_PS1_RAMO ]] && esq+="${sep}${SEP} ${C_MEDIO}${GIT_ICONE} ${_PS1_RAMO} "
    esq+="${C_RST}${C_PONTA}${PONTA}${C_RST}"

    PS1="\n${esq} "
  }

  PROMPT_COMMAND=_ps1_montar
}

ps1_powerline

# ==============================
# Aliases (base)
# ==============================
if [ -x /usr/bin/dircolors ]; then
    eval "$(dircolors -b 2>/dev/null)"
    alias ls='ls --color=auto'
    alias grep='grep --color=auto'
fi

alias ll='ls -alF'
alias la='ls -A'
alias l='ls -CF'
alias h1='lsd -X'
alias h2='lsd -a'
alias h3='lsd --tree'

# ==============================
# Aliases (segurança)
# ==============================
alias rm='rm -i'
alias cp='cp -i'
alias mv='mv -i'

# ==============================
# Aliases (atalhos úteis)
# ==============================
alias df='df -h'
alias du='du -h'
alias h='history'
alias c='clear'
alias e='exit'

# ==============================
# Navegação rápida
# ==============================
alias ..='cd ..'
alias ...='cd ../..'
alias ....='cd ../../..'

############# Função personalizada para cd
cd() {
    if [ "$1" == ".." ]; then
        builtin cd .. && ls
    elif [ -n "$1" ]; then
        builtin cd "$1" && ls
    else
        builtin cd && ls
    fi
}

# ==============================
# Git (atalhos)
# ==============================
alias gita='git add .'
alias gitc='git commit -m'
alias gitp='git push'

# ==============================
# Utilidades extras
# ==============================

# Enviar saída para termbin
alias tb="nc termbin.com 9999 2>/dev/null || echo 'Falha ao conectar com termbin'"

# ==============================
# Funções úteis
# ==============================

extract() {
    if [ -f "$1" ]; then
        case "$1" in
            *.tar.gz) tar xzf "$1" ;;
            *.tar.bz2) tar xjf "$1" ;;
            *.zip) unzip "$1" ;;
            *.rar) unrar x "$1" ;;
            *.7z) 7z x "$1" ;;
            *) echo "Formato não suportado" ;;
        esac
    else
        echo "Arquivo inválido"
    fi
}

genpasswd() {
    local PWDLEN=${1:-32}
    tr -dc A-Za-z0-9_ </dev/urandom | head -c ${PWDLEN}
    echo
}

xtop() {
    local N=${1:-10}
    history | awk '{a[$2]++ } END{for(i in a){print a[i] " " i}}' | sort -rn | head -n $N
}

############# Create Directory and Enter It
mkcd() {
    mkdir -p "$1" && cd "$1";
}

############# Search Files by Name
search() {
    find . -type f -name "$1" 2>/dev/null;
}

############# List Largest Files/Directories in Current Directory
biggest() {
    du -sh * 2>/dev/null | sort -rh | head -${1:-10};
}

############# Create Backup with Timestamp
bak() {
    cp "$1"{,.bak.$(date +%Y%m%d%H%M%S)};
}

############# Check if Port is in Use
portcheck() {
    ss -tulanp 2>/dev/null | grep ":$1 " || echo "Port $1 is free";
}

# ==============================
# Alert
# ==============================
alias alert='notify-send --urgency=low -i "$([ $? = 0 ] && echo terminal || echo error)" "$(history | tail -n1 | sed -e '\''s/^\s*[0-9]\+\s*//;s/[;&|]\s*alert$//'\'')"'

# ==============================
# Arquivos externos
# ==============================
[ -f ~/.bash_aliases ] && . ~/.bash_aliases

if ! shopt -oq posix; then
    [ -f /usr/share/bash-completion/bash_completion ] && . /usr/share/bash-completion/bash_completion
    [ -f /etc/bash_completion ] && . /etc/bash_completion
fi

# preset

> Meu preset, localizado no meu HOME (Debian + GNOME / XFCE / Kitty).

## Instalação

```bash
curl -fsSL https://raw.githubusercontent.com/WhoFoss/preset/refs/heads/main/who.sh | bash
```

O `who.sh` instala os pacotes, a **JetBrainsMono Nerd Font** (necessária para os ícones da PS1), configura a fonte/cursor do GNOME Terminal e do XFCE Terminal, e baixa os dotfiles e configs abaixo para o `$HOME`.

## Estrutura

```text
preset/
├── who.sh                       # instalador (mantido na raiz)
├── dotfiles/                    # copiados para ~/
│   ├── .bashrc                  # PS1 powerline WhoFoss + aliases
│   ├── .nanorc
│   └── .Xresources
├── config/                      # copiados para ~/.config/
│   ├── fastfetch/
│   │   ├── config.jsonc
│   │   └── logo.txt
│   ├── gtk-3.0/
│   │   └── gtk.css
│   └── kitty/
│       ├── kitty.conf
│       ├── current-theme.conf
│       └── Adwaita dark.conf
└── templates/
    └── shell-base.sh            # template Shell-Base (padrão dos nossos scripts)
```

## Padrão de scripts

Todos os nossos scripts seguem o [Shell-Base](https://github.com/slackjeff/Shell-Base)
(cabeçalho, seções `VARIÁVEIS` / `FUNÇÕES` / `TESTES`, `printf`, `local`, `[[ ]]`).
O template original está em `templates/shell-base.sh`.

## PS1

A PS1 em `dotfiles/.bashrc` é um powerline em bash puro: ícone Debian ``, `WHOFOSS`, diretório, branch git e ponta `` na cor do fundo. Requer a JetBrainsMono Nerd Font (instalada pelo `who.sh`).

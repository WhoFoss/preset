# preset

> My preset, located in my HOME (Debian + GNOME / XFCE / Kitty).

## Install

```bash
curl -fsSL https://raw.githubusercontent.com/WhoFoss/preset/refs/heads/main/who.sh | sudo bash
```

`who.sh` installs packages and the **JetBrainsMono Nerd Font** (required for the
PS1 icons), configures GNOME Terminal and XFCE Terminal font/cursor, and
downloads the dotfiles and configs below into `$HOME`.

## Layout

```text
preset/
├── who.sh                       # installer (kept at root)
├── dotfiles/                    # copied to ~/
│   ├── .bashrc                  # WhoFoss powerline PS1 + aliases
│   ├── .nanorc
│   └── .Xresources
├── config/                      # copied to ~/.config/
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
    └── shell-base.sh            # Shell-Base template (our script standard)
```

## Script standard

All our scripts follow [Shell-Base](https://github.com/slackjeff/Shell-Base)
(header, `VARIABLES` / `FUNCTIONS` / `TESTS` sections, `printf`, `local`, `[[ ]]`).
The original template is stored at `templates/shell-base.sh`.

## PS1

The PS1 in `dotfiles/.bashrc` is a pure-bash powerline: Debian icon ``,
`WHOFOSS`, current directory, git branch and a tip `` in the bar's background
color. Requires the JetBrainsMono Nerd Font (installed by `who.sh`).

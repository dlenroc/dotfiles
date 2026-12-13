# dotfiles

Dotfiles and system config, applied by one POSIX script with a plan to review first.

```sh
curl -fsSL https://raw.githubusercontent.com/dlenroc/dotfiles/main/apply.sh | sh
```

`apply.sh` shows a plan and changes nothing before you answer `y`. Its rules are in [APPLY.md](APPLY.md).

## Every computer

```sh
git config --file ~/.config/git/config.local user.name "Your Name"
git config --file ~/.config/git/config.local user.email you@example.com
cat ~/.ssh/id_ed25519.pub
```

Add the key on [GitHub](https://github.com/settings/ssh/new).

## Linux

```sh
sudo tailscale up
```

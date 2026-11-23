# Personal Dotfiles

## Quick Bootstrap

```
curl -sL setup.amcolash.com | bash
```

## Slightly More Verbose

```
curl -s https://raw.githubusercontent.com/amcolash/dotfiles/refs/heads/main/bootstrap/bootstrap.sh | bash
```

## Other Setup Notes

On my framework 13 w/ ryzen 340 ai, resume from suspend/hibernate restarts wifi radio. There are some hiccups and the easiest fix is just to set wifi retries for `NetworkManager` as it wakes.
```nmcli connection modify "NetworkName" connection.auth-retries 3```

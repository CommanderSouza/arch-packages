# arch-packages

The pacman repository for my Arch Linux apps: Lucarne, Carnet, Navette, Tirelire, Coffret,
Courrier, Rossignol, Jeton and the rest of the family. The packages are in the
[`x86_64` release](https://github.com/CommanderSouza/arch-packages/releases/tag/x86_64), each
signed with my OpenPGP key, along with the signed repository database. Every app's own GitHub
releases carry the same package.

## Set up

Import and trust the signing key:

```sh
curl -sL https://github.com/CommanderSouza/arch-packages/raw/main/souzaricardo.asc -o /tmp/souzaricardo.asc
sudo pacman-key --add /tmp/souzaricardo.asc
sudo pacman-key --lsign-key F20297DD4D26F64FF96FF52C5E9BDA837BCE7753
```

Add the repository to `/etc/pacman.conf`:

```ini
[souzaricardo]
SigLevel = Required
Server = https://github.com/CommanderSouza/arch-packages/releases/download/x86_64
```

Then `sudo pacman -Syu`, and install an app by its package name, for example
`sudo pacman -S lucarne`.

## Publish

`fish publish.fish ~/Projects/<app>` publishes the newest package in the app's `dist/`: a release
of the app's own repository tagged `<package>-<version>-<release>`, and the same package in this
repository's `x86_64` release with a new database. The app must be pushed to GitHub first.

## License

The script is GPL-3.0-or-later; each package carries its app's own license.

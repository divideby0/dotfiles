# After bootstrap: manual checklist

The things `bootstrap.sh` can't do: sign-ins, license keys, permissions
and downloads from vendors. Keys themselves live in 1Password, never here.

Copy it before ticking, so the repo copy stays clean:
`cp docs/post-bootstrap.md ~/Desktop/setup-checklist.md`

## 1. First (other steps depend on these)

- [ ] 1Password: sign in to each account; turn on Settings → Developer →
      Integrate with 1Password CLI
- [ ] Apple: sign in to the App Store app; turn on FileVault
- [ ] Tailscale: sign in and approve its system extension
- [ ] Chrome: sign in to sync; set as default browser

## 2. This Mac's keys and data

- [ ] `gh auth login`, and an SSH key (or the 1Password SSH agent)
- [ ] `~/.gitconfig.local` with your name and email
- [ ] age key: commit and push `config/age/recipients.txt`
- [ ] Backups to B2 and Time Machine ([backup.md](backup.md)); check the
      first backup finishes
- [ ] `scripts/clone-repos.sh`
- [ ] `gcloud auth login`, `vercel login`

## 3. Download from the vendor's app

- [ ] Creative Cloud: sign in, then install Lightroom and anything else
      you use; point Lightroom at your photo library
- [ ] Microsoft Office: open any Office app and sign in
- [ ] Setapp: sign in, then reinstall your Setapp apps
- [ ] JetBrains (DataGrip): sign in with your JetBrains account
- [ ] Native Access, if you still use Komplete 10: download it from
      Native Instruments, sign in, install
- [ ] Pen: download from pencil.dev (no Homebrew cask)

## 4. License keys and activation

Search 1Password or your email for each. If one says it's in use on too
many Macs, deactivate it on the old one.

- [ ] CleanShot X
- [ ] Bartender
- [ ] iStat Menus
- [ ] Superwhisper
- [ ] BetterZip
- [ ] Transmit
- [ ] Charles
- [ ] Viscosity (then import VPN profiles)
- [ ] ExpressVPN
- [ ] Raycast Pro, if you have it

## 5. Sign-ins

- [ ] Claude (desktop and `claude`), ChatGPT, Grok, T3 Code
- [ ] Slack, Zoom, Discord, WhatsApp (pair from phone)
- [ ] Superhuman, Notion, Fellow, Miro
- [ ] Google Drive, Spotify, Keybase, Docker Desktop, ngrok, Descript
- [ ] Pritunl: import VPN profiles

## 6. macOS permissions

System Settings → Privacy & Security. Each app asks on first launch.

- [ ] Accessibility: Raycast, Vorssaint, Bartender, Superwhisper, Paste
- [ ] Screen Recording: CleanShot, Bartender, Zoom, OBS
- [ ] Microphone and camera: Superwhisper, Zoom, OBS, Elgato
- [ ] Full Disk Access: the backup launcher
      (`~/.local/libexec/dotfiles-backup`)
- [ ] System extensions: macFUSE, Elgato (macFUSE may also need a lower
      security policy set from Recovery)

## 7. App settings from the old Mac

- [ ] Raycast: export on the old Mac, import here; give it the ⌘Space
      hotkey if you want it
- [ ] Stream Deck: export and import profiles
- [ ] iStat Menus, Bartender, CleanShot: export and import settings
- [ ] Rex: Remote Control on, then `scripts/configure-rex.sh` if
      bootstrap skipped it

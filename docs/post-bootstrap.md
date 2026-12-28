# After bootstrap: manual checklist

The things `bootstrap.sh` can't do: sign-ins, license keys, permissions
and downloads from vendors. Keys themselves live in 1Password, never here.

Copy it before ticking, so the repo copy stays clean:
`mkdir -p .local && cp -n docs/post-bootstrap.md .local/setup-checklist.md`

## 1. First (other steps depend on these)

- [ ] 1Password: sign in to each account; turn on Settings → Developer →
      Integrate with 1Password CLI
- [ ] Apple: sign in to the App Store app; turn on FileVault
- [ ] Tailscale (section 2)
- [ ] Chrome: sign in to sync; set as default browser

## 2. Tailscale

- [ ] In the [admin console](https://login.tailscale.com/admin/machines),
      remove this Mac's old entry, if any, so it can reuse its name
- [ ] Open Tailscale, approve the system extension and VPN configuration,
      and sign in
- [ ] In its settings: launch at login, use Tailscale DNS, accept subnet
      routes, no exit node; install the CLI integration
- [ ] In the admin console: check the machine name, and disable key expiry
      if you want it to stay connected
- [ ] Add this Mac's SSH key to the machines you connect to, then check
      `tailscale ping <host>` and `ssh <host>`

## 3. Coding agents

- [ ] Claude Code: run `claude`, then `/login`; re-authorise its
      connectors with `/mcp`
- [ ] Codex: `codex login`
- [ ] Antigravity: run `agy` and sign in with Google
- [ ] pi: run `pi`, then `/login`

## 4. This Mac's keys and data

- [ ] 1Password CLI: turn on Settings → Developer → Integrate with 1Password
      CLI, then run `op vault list` from Terminal or Ghostty and click Allow.
      From Rex it needs Full Disk Access for Rex Server, or it finds no account
- [ ] `gh auth login`, and an SSH key (or the 1Password SSH agent)
- [ ] Check your name and email in `~/.gitconfig.local`
- [ ] age key: commit and push `config/age/recipients.txt`
- [ ] Backups to B2 and Time Machine ([backup.md](backup.md)); check the
      first backup finishes
- [ ] `scripts/clone-repos.sh`
- [ ] `gcloud auth login`, `vercel login`

## 5. Download from the vendor's app

- [ ] Creative Cloud: sign in, then install Lightroom and anything else
      you use; point Lightroom at your photo library
- [ ] Microsoft Office: open any Office app and sign in
- [ ] Setapp: sign in, then reinstall your Setapp apps
- [ ] JetBrains (DataGrip): sign in with your JetBrains account
- [ ] Native Access, if you still use Komplete 10: download it from
      Native Instruments, sign in, install
- [ ] Pen: download from pencil.dev (no Homebrew cask)
- [ ] ExpressVPN: download from expressvpn.com and approve its helper (the
      Homebrew cask fails to install)

## 6. License keys and activation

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

## 7. Sign-ins

- [ ] Claude and ChatGPT desktop apps, Grok, T3 Code
- [ ] Slack, Zoom, Discord, WhatsApp (pair from phone)
- [ ] Superhuman, Notion, Fellow, Miro
- [ ] Google Drive, Spotify, Keybase, Docker Desktop, ngrok, Descript
- [ ] Pritunl: import VPN profiles

## 8. macOS permissions

- [ ] Update Check: click Allow when it first asks to send notifications
      (`open -n ~/Applications/Update\ Check.app --args --check` to run it now)
      System Settings → Privacy & Security. Each app asks on first launch.

- [ ] Accessibility: Raycast, Vorssaint, Bartender, Superwhisper, Paste
- [ ] Screen Recording: CleanShot, Bartender, Zoom, OBS
- [ ] Microphone and camera: Superwhisper, Zoom, OBS, Elgato
- [ ] Full Disk Access: the backup launcher
      (`/Library/dotfiles-backup/dotfiles-backup`), and none for Rex or
      Ghostty once setup is done
- [ ] System extensions: macFUSE, Elgato (macFUSE may also need a lower
      security policy set from Recovery)

## 9. App settings from the old Mac

- [ ] Raycast: export on the old Mac, import here; give it the ⌘Space
      hotkey if you want it
- [ ] Stream Deck: export and import profiles
- [ ] iStat Menus, Bartender, CleanShot: export and import settings
- [ ] Rex: Remote Control on, then `scripts/configure-rex.sh` if
      bootstrap skipped it

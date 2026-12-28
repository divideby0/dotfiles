# Backups

Two independent copies of this Mac, so no single failure (Mac, NAS,
cloud account, ransomware on one of them) takes out both.

| Copy    | What                                    | Where                            | When                                        |
| ------- | --------------------------------------- | -------------------------------- | ------------------------------------------- |
| Local   | Time Machine, everything                | Synology (`divideby0-nas.local`) | Hourly, home network only                   |
| Offsite | restic, `$HOME` minus rebuildable stuff | Backblaze B2                     | Hourly; full at home, small files only away |

The NAS's own data (photos, documents) goes offsite separately, with Hyper
Backup on the Synology. Don't send the Time Machine share offsite: its
sparse bundle can't be restored file-by-file, and corruption copies along.

## How the offsite backup decides what to do

`scripts/backup.sh` runs hourly (launchd job `com.dotfiles.backup`) and
looks at the default gateway's MAC address. Tailscale doesn't change it,
so a hotel counts as away even with Tailscale up.

| Network                                                      | Mode   | Behavior                                     |
| ------------------------------------------------------------ | ------ | -------------------------------------------- |
| Gateway MAC in `BACKUP_HOME_GATEWAY_MACS`                    | `home` | Everything; then `forget --prune` once a day |
| iPhone hotspot (`172.20.10.1`) or `BACKUP_SKIP_GATEWAY_MACS` | skip   | Nothing                                      |
| Anything else                                                | `away` | Files under 100 MB, upload capped at 2 MB/s  |
| No network                                                   | skip   | Nothing                                      |

Big files skipped while away go up on the first run at home. restic
deduplicates, so nothing uploaded on the road is sent twice.

What's backed up: `$HOME`, minus `config/restic/excludes.txt`
(dependency dirs, caches, mise installs, iCloud/Google Drive, Downloads)
and any directory tagged with `CACHEDIR.TAG`. Instead of Downloads'
contents, each run stores a listing (size, date, path) in
`~/.local/state/backup-index/downloads.tsv`.

Retention: 48 hourly, 30 daily, 8 weekly, 12 monthly snapshots.

## One-time setup

### 1. Time Machine to the Synology

One shared folder holds every Mac's backup: Time Machine creates a
`<ComputerName>.sparsebundle` per Mac inside it.

On the NAS (DSM):

1. Control Panel → Shared Folder → Create `TimeMachine` on **Volume 4**
   (`/volume4/TimeMachine`). Turn the Recycle Bin off (Time Machine
   manages its own deletions). Quota about 4 TB, enough for every Mac
   that backs up there; Time Machine thins old backups when it fills.
2. Control Panel → File Services → SMB → Advanced → Others: enable
   Bonjour Time Machine broadcast via SMB → Set Time Machine Folders →
   tick `TimeMachine`.
3. Snapshot Replication → Snapshots: daily snapshots of `TimeMachine`,
   keep 30 days. Something that encrypts the backups from the Mac can't
   touch these.

On the Mac:

1. Name it first, since the sparse bundle takes the computer name:
   `sudo scutil --set ComputerName <name>` (and `LocalHostName`,
   `HostName`), e.g. `cedrics-m2-mbp`.
2. At home: System Settings → General → Time Machine → Add Backup Disk
   → `TimeMachine` on the NAS. Picking it from the list connects via
   `divideby0-nas.local`, not the Tailscale name; the `.local` name only
   resolves at home, which keeps Time Machine off hotel Wi-Fi.
3. Tick **Encrypt backup** and save the password in 1Password.

`asimov` (in the Brewfile, started by `install.sh`) keeps
`node_modules`, `.venv`, `target/` and similar out of Time Machine.

### 2. Backblaze B2

1. Enable B2 Cloud Storage (My Settings → Enabled Products) if the
   account only has Computer Backup.
2. Create a **private** bucket with Object Lock **off** (restic's prune
   has to delete), e.g. `<yourname>-restic`.
3. Bucket → Lifecycle Settings → **Keep only the last version**. The
   default keeps every deleted file as a hidden version you still pay for.
4. Pick a short, stable folder name for this Mac, e.g. `cedrics-m2-mbp`
   (not the hostname, which may be generic or change). Each Mac gets its
   own folder and key.
5. Application Keys → Add a New Application Key: name
   `restic-<folder>`, bucket `<yourname>-restic`, Read and Write,
   file name prefix `<folder>/`. The key can then only touch this Mac's
   backups. The secret is shown **once**: keep the tab open for step 3.
6. Set a spending cap under Caps & Alerts (e.g. $10/month) so a runaway
   backup can't run up a bill.

### 3. Keychain items

Generate the repository password and **save it in 1Password first**:
without it the backup can't be decrypted, by anyone.

```sh
openssl rand -base64 32   # → 1Password, then:

s=dotfiles-backup
security add-generic-password -U -s $s -a RESTIC_PASSWORD -w   # prompts
security add-generic-password -U -s $s -a AWS_ACCESS_KEY_ID -w     # prompts
security add-generic-password -U -s $s -a AWS_SECRET_ACCESS_KEY -w   # prompts
security add-generic-password -U -s $s -a RESTIC_REPOSITORY \
  -w "s3:<endpoint>/<bucket>/<folder>"
```

The first time launchd reads an item, macOS may ask whether
`security` may access it: choose **Always Allow**.

### 4. Initialize the repository

```sh
scripts/backup.sh restic init
```

### 5. Machine-local settings

This repo is public, so the home router's MAC (which can be geolocated)
lives outside it:

```sh
mkdir -p ~/.config/backup
cp config/restic/backup.env.example ~/.config/backup/backup.env
# edit BACKUP_HOME_GATEWAY_MACS; on the home network, find it with:
arp -n "$(route -n get default | awk '/gateway:/ {print $2}')"
```

Optional but recommended: create a free check at
[healthchecks.io](https://healthchecks.io) (period 1 day, grace 1 day)
and put its URL in `BACKUP_HEALTHCHECK_URL`. You get an email when
backups fail or stop. Expect one after a few days with the lid closed.

### 6. Install the job and grant Full Disk Access

```sh
scripts/install-backup.sh   # asks for sudo
```

restic needs Full Disk Access to read protected folders (Mail, Messages,
Safari, Desktop, Documents). Grant it to the backup launcher, not to bash:

System Settings → Privacy & Security → Full Disk Access → **+** →
⌘⇧G → `/Library/dotfiles-backup/dotfiles-backup`.

**Why it lives in `/Library`.** Whatever the launcher runs gets Full Disk
Access, so the launcher, backup script, restic config, `restic`,
`resticprofile` and the bucket address are all root-owned copies. The
launcher discards its caller's environment and is signed with the hardened
runtime, and `backup.env` is read as data. After changing the script,
restic config, restic's version or the bucket, run
`scripts/install-backup.sh` again (`install.sh` tells you when the copies
are out of date). A changed launcher needs the grant again.

This doesn't protect the backups already in B2: programs running as you
may be able to read the Keychain items.

### 7. Run the first backup

```sh
launchctl kickstart -p gui/$(id -u)/com.dotfiles.backup   # run now
tail -f ~/Library/Logs/dotfiles-backup.log
```

Do the first backup at home, plugged in: it uploads everything.

## Day to day

```sh
tail ~/Library/Logs/dotfiles-backup.log
scripts/backup.sh restic snapshots
scripts/backup.sh restic find '*.key'
scripts/backup.sh restic restore latest --target /tmp/restore \
  --include "$HOME/Documents/thing.txt"
scripts/backup.sh restic check        # verify repository integrity
scripts/backup.sh home                # run a full backup now
```

Every few months, restore a file from restic and browse Time Machine.
An untested backup is a hope, not a backup.

## Arq instead?

Arq is the polished alternative (app, APFS snapshots, built-in alerts),
but its configuration lives in its own database, not in files. This
setup trades that polish for configuration in the dotfiles.

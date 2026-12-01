# Backup exclusion audit — Odin's Vorta profiles

| | |
| --- | --- |
| Date | 2026-09-22 |
| Host | Odin |
| Scope | The three Vorta profiles that back up `/Storage`: *1. On Disk*, *2. Heimdall*, *3. Ragnarok* |
| Status | Every change under *Work done* at the end of this file has been applied; the findings above describe the state that prompted them |

Vorta's exclusions live in `~/.local/share/Vorta/settings.db`. Each profile carries a set of named
presets (shipped with Vorta, expanded into borg `fm:` patterns) plus raw patterns of its own. Since
2026-09-25 the flake owns them: see *Superseded* at the end of this file.

## Method

- `exclusionmodel` and `backupprofilemodel` read out of `settings.db` per profile.
- Preset slugs expanded from Vorta's own `assets/exclusion_presets/*.json`, so a preset that matches
  nothing on this host could be told apart from one that works.
- On-disk sizes measured with `du` under `/Storage`. These are live sizes, not deduplicated repo
  sizes; what a backup actually holds is smaller.

## 1. The three profiles had drifted

All three agreed on 15 entries. The rest did not:

| Exclusion | On Disk | Ragnarok | Heimdall | Cost where missing |
| --- | --- | --- | --- | --- |
| `cache-files` | missing | on | on | ~5.5G: Vorta's own borg cache 4.7G, thumbnails 539M, Firefox cache 243M |
| `temp-files` | missing | on | on | small, but `*.part`/`*.bak` churn re-chunks every run |
| `log-files` | missing | on | on | small |
| `recycle-bin-trash` | missing | on | on | whatever is in the trash at backup time |
| `vm-container-files` | missing | on | off | 11G of `/Storage/Files/ISOs`, via `fm:*.iso` |
| `java-development-artefacts` | missing | missing | on | nothing measurable; `.gradle` is already caught by `android-studio` |
| `media-files` | missing | missing | off | see below |
| Steam `steamapps/common` | on | missing | missing | 103G, on both remotes |

The on-disk profile was the least excluded of the three except for Steam, which only it excluded.

## 2. Two presets matched nothing on this host

- **`firefox-cache`** targets `*/.mozilla/firefox/...`. This flake persists Firefox at
  `.config/mozilla` (`/Storage/Apps/Core/Firefox`, 4.9G), so none of its patterns fired. The 243M
  under `.cache/mozilla` was caught by `cache-files` instead — which the on-disk profile lacked.
- **`vscode-cache`** targets `.config/Code`. VSCodium writes `.config/VSCodium`, so it fired on
  nothing either.

Both are kept enabled for the paths they do cover on other hosts, with raw patterns added for the
real ones.

## 3. Regenerable content no profile excluded

| Path | Size | Disposition |
| --- | --- | --- |
| `~/.lmstudio/models`, `extensions`, `disabled-mmproj` | 41G | Excluded. Now named declaratively in `nix/3-laptop/4-apps/programming/lm-studio.nix` and fetched from Hugging Face on demand. |
| `~/.stremio-server/stremio-cache` | 5.5G | Excluded; pure streaming cache. |
| `*/target` (Rust build output) | 4.3G | Excluded. `rust-artefacts` only covers `~/.cargo` and `~/.rustup`. |
| `~/.claude/tmp` | 2.5G | Excluded; session scratchpads. |
| VSCodium `Service Worker`, `Cache`, `CachedData`, `CachedExtensionVSIXs` | ~1.0G | Excluded. |
| Trilium `Cache`, `Code Cache`, `GPUCache`, `Partitions` | ~880M | Excluded. `trilium-data` (1.8G) is real data and is kept. |
| `*/dist`, `*/build` | 730M | Excluded. |
| `~/.claude/worktrees` | 7.4G | Excluded. Anything committed is in `.git` already; uncommitted worktree changes are not recoverable. |
| `/Storage/Apps/System/ShaderCache` | 43M | Kept; regenerable but trivial. |

Electron caches are excluded by shape rather than per app: `Code Cache`, `GPUCache`, `DawnCache`,
`CachedData` and `CacheStorage` wherever they appear, plus `htmlcache` and `cef/cache`. Anchoring
these under `.config/*` is not enough — Stremio keeps 1.3G under `.local/share`, Steam another 269M,
and the whole `/Storage/PhoneApps` tree has no `.config` in its paths at all.

## 4. What was deliberately not excluded

- **`media-files` stays off.** Its patterns are unanchored (`fm:*.mp3`, `fm:*.mkv`, …), so it would
  drop `/Storage/Files/Music` (14G), `Videos` (15G) and `Sounds` (30G) — 59G that exists nowhere
  else.
- **`vm-container-files` was turned off everywhere,** including on Ragnarok where it had been on.
  `/Storage/Apps/System/LibVirt` holds 72K, so there are no VM disks for it to catch; what it actually
  excluded was the 11G of ISOs, and any other `.iso` on the pool. Ragnarok had been silently
  skipping those.
- **`/Storage/Files/Projects/3ptech/Sysadmin Knowledgebase`** (59G) is not regenerable and is kept.
- **Firefox site storage is kept**, 4.6G on the desktop profile and 4.2G on the phone one, with one
  exception. Each origin under `storage/default` has both an `idb` directory, which is real offline
  state that exists nowhere else, and a `cache` directory, which is the Cache API and regenerates
  from the site. The `cache` halves came to 11.7G across the desktop and both phone profiles, led by
  WhatsApp Web, so `fm:*/default/*/cache` excludes those and leaves `idb` and `ls` alone. The
  profile's telemetry, crash and start-up-cache directories are excluded as well.

## 5. Existing archives

New exclusions only affect new archives. Content already in a repository has to be rewritten out of
it with `borg recreate --exclude ...` followed by `borg compact`; `recreate` reuses existing chunks
for the files it keeps, so it does not re-read the source, but `compact` is what reclaims the space.

The rewrites ran over 2026-09-22 to 2026-09-24. The on-disk repository had `steamapps/common`
removed first, which alone took it from 539G to 214G, and then the rest, reaching 153G. Heimdall
followed over the link. Ragnarok was offline at the time; a watcher started it as soon as the board
answered SSH.

Two things made this slower than one pass. Long rewrites over SSH kept dying with `Connection timed
out`, so `BORG_RSH` now sets `ServerAliveInterval=30` and the Ragnarok run retries rather than
waiting on a person. And an interrupted `recreate` leaves a `<archive>.recreate` temporary archive
behind that makes the next attempt fail immediately with `already exists`; each attempt now deletes
those first. Ragnarok is the long pole at 77 archives reaching back to February 2025 against the
20-odd the others hold.

## Work done

- `cache-files`, `temp-files`, `recycle-bin-trash` and `java-development-artefacts` enabled on all
  three profiles.
- `vm-container-files` turned off on all three, so ISOs are backed up again.
- `media-files` present and off on all three, so it is a recorded decision rather than an omission.
- The Steam `steamapps/common` exclusion extended from the on-disk profile to both remotes.
- Raw patterns added to all three for the LM Studio models, the Stremio cache, Rust `target`,
  `dist`, `build`, `~/.claude/tmp`, `~/.claude/worktrees`, the VSCodium and Trilium caches, the
  generic Electron caches, and the in-profile Firefox caches that `firefox-cache` misses.
- All three repositories rewritten with `borg recreate` and compacted, so the exclusions apply to
  the archives that already existed as well as to new ones.
- A second sweep on 2026-09-24 caught what the first pattern set missed: the per-origin Firefox
  `cache` directories (11.7G), `DawnWebGPUCache` and `DawnGraphiteCache`, `ScriptCache`, and Steam's
  `appcache`, `depotcache`, `shadercache` and `shaderhitcache`. The set now stands at 62 entries per
  profile. Those rows matched across all three, but the profiles did not (see *Superseded*).
- `nix/3-laptop/4-apps/programming/lm-studio.nix` grew a declarative list of the wanted model files
  and a `lm-studio-models` user service that fetches any that are missing from Hugging Face.

## Still to verify

The pattern set was tested against real paths in both directions before it was applied, and the
rewritten archives were checked to confirm the excluded content is gone and `trilium-data`, Music,
ISOs and `places.sqlite` are still there. What has *not* been watched yet is a scheduled backup
running to completion on each of the three profiles against the 62-entry set, because the rewrites
hold the repository locks while they run and every scheduled run against a locked repository fails.
Check Vorta's event log for a `returncode` of 0 on profiles 2, 4 and 5 once the rewrites finish.

The working material — the rewrite scripts, their logs, and Vorta's settings from before any of this
— is kept in `/Storage/Files/Backups/Laptop/vorta-purge-2026-09-24/`, which has its own README.

## Superseded — 2026-09-25

The finding above that the three profiles ended up identical was wrong. Vorta builds each backup's
exclusions from two places: the `exclusionmodel` rows (presets and custom patterns), and a separate
raw-text column, `backupprofilemodel.exclude_patterns`. This audit and `patterns.py` read only the
rows. The raw column still differed: *2. Heimdall* carried about 25 patterns there that the other
two lacked, including `fm:*/Cache`, `fm:*/Crashpad`, `fm:*/.stversions`, `pf:/Storage/.pnpm-store`
and more Steam paths. The rewrites of all three repositories used the rows alone.

The flake now holds one set for every backup in the fleet, in
[`backup-excludes.nix`](../nix/0-common/3-services/backup-excludes.nix): the union of both sources,
with duplicates and patterns covered by broader ones removed, 220 in all. Borgmatic on Heimdall and
Odin reads it directly. The `vorta-excludes` user unit in
[`vorta.nix`](../nix/3-laptop/4-apps/system/vorta.nix) writes it into every Vorta profile as custom
rows, turns the presets off, and sets the raw column to `pf:/Storage/System` alone. X-Monitor's borg
monitors use the same set for manual backups and for the Purge Excluded action.

Checked with borg's own matcher before the change went in:

- Against the old union over all of `/Storage`, the new set differs only in excluding the four
  `.thumbnails` folders under Pictures and Videos. Nothing previously excluded is backed up again.
- For *1. On Disk* and *3. Ragnarok*, adopting the union newly excludes about 2.7G, all of it
  regenerable or a second copy: `.pnpm-store`, Syncthing's `.stversions`, thumbnails and the Electron
  caches on Thor's synced apps.
- Over Heimdall's `/Storage/Services` it excludes about 700MB: ESPHome and PlatformIO build output
  and caches, Trilium's logs and other service logs, `__pycache__`, git reflogs and a few Jackett
  `.bak` files.
- Over Odin's `/Storage/System` it matches nothing.

`.stversions` and `.thumbnails` also moved out of borgmatic's `exclude_if_present`. That option drops
the whole directory containing the marker, so on `/Storage` it would have dropped every Syncthing
folder root. On the borgmatic sources it matched nothing at the time.

Archives written before this change still hold what the extra patterns now exclude. The Purge
Excluded button on each borg monitor in X-Monitor rewrites them.

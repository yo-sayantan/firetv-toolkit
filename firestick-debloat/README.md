# Fire TV Stick: debloat + clean "glass" home screen

Make an Amazon Fire TV Stick faster and calmer: turn off ads, watch-tracking and telemetry, speed
up animations, and put a minimal, Apple-TV-like launcher in front of Amazon's home screen.

Everything here is **reversible**. Packages are *disabled* with `pm disable-user --user 0`, never
uninstalled, and every change is logged before it happens so `./restore.sh` can put it back.

> **Status (2026-11-29):** connected to the stick at `10.190.194.89:5555`. It's a **Fire TV Stick 3rd gen
> (AFTSSS, "sheldonp"), Fire OS 7.7.1.7, Android 9**, with 260 packages. Baseline taken
> (`backups/baseline-20261129-153642`). Safe-tier dry run: **31 to disable, 6 not on this build.**
> **Applied:** safe tier + 13 settings (`backups/run-20261129-153824`), moderate tier
> (`backups/run-20261129-155028`), CleanYourTV list `lists/cleanyourtv-sheldonp.txt` (recovery record in
> `backups/cleanyourtv/`). Re-enabled by hand: `com.amazon.logan` (accessibility), `com.amazon.minitv.android.app`.
> **Installed:** AdGuard TV, Home on Fire 1.5.2 (WRITE_SECURE_SETTINGS granted), Projectivy 4.74 (overlay allowed,
> battery-exempt). Home on Fire redirects Home to Projectivy; Projectivy's own override stays OFF.

---

## 0. Access check (what happened from here)

| Check | Result |
|---|---|
| `adb` on this Mac | **Not installed.** Install: `brew install android-platform-tools` |
| Mac's network | Wi-Fi `en0` = `192.168.29.49`, subnet `192.168.29.0/24`, router `192.168.29.1` |
| ARP table | Only the router is cached. The stick hasn't talked to the Mac yet, so it isn't listed |
| Port-5555 probe | **Blocked by the Claude Code sandbox**: direct LAN TCP returns `Operation not permitted` |
| mDNS (`dns-sd`) | **Blocked by the sandbox**: no access to `mDNSResponder` (`-65563 Service Not Running`) |

So the stick couldn't be reached from the AI session. Run the steps below in your own terminal.

### Turn on ADB on the stick
1. **Settings → My Fire TV → About.** Click the device name (e.g. "Fire TV Stick 4K Max") **7 times**
   until it says you're a developer.
2. Back out to **My Fire TV → Developer Options → ADB Debugging: ON**.
   (Also turn on **Install unknown apps** for *Downloader* later, if you'll sideload.)
3. **My Fire TV → About → Network** shows the stick's IP (it will be `192.168.29.x`).
4. Write down the **Fire OS version** and **model** from **About**. They decide the launcher method (§5).

### Connect from the Mac
```bash
brew install android-platform-tools
```
```bash
adb connect 192.168.29.X:5555
```
Accept the **"Allow USB debugging?"** prompt on the TV (tick *Always allow*). Then check:
```bash
adb devices
```
It should list `192.168.29.X:5555  device`. If it shows `unauthorized`, accept the prompt on the TV.

Can't find the IP? Run this sweep in your own terminal (not inside an AI sandbox):
```bash
( for i in $(seq 2 254); do (nc -z -G 1 192.168.29.$i 5555 2>/dev/null && echo "ADB open: 192.168.29.$i") & done; wait )
```

---

## 1. Run it (review first)

```bash
cd ~/git/firestick-debloat
```
```bash
chmod +x *.sh
```
```bash
./baseline.sh
```
Read-only snapshot: `pm list packages -e`, disabled and all packages, every setting, model and
Fire OS version. Saved to `backups/baseline-<time>/`.
```bash
./debloat.sh --tier safe
```
**Dry run.** It shows what *would* change, against your stick's real package list. Nothing changes yet.
```bash
./debloat.sh --tier safe --apply
```
This one makes the changes. It takes another baseline first, then disables and logs each package.
```bash
adb reboot
```
Live with that for a day. Then, if you want, preview and apply the moderate tier
(comment out anything in `lists/moderate.txt` you use first):
```bash
./debloat.sh --tier moderate --no-settings
```
```bash
./debloat.sh --tier moderate --no-settings --apply
```

### Undo
```bash
./restore.sh
```
This undoes the last `--apply` run: packages *and* settings.
```bash
./restore.sh backups/run-20261129-150000
```
Undo a specific run.
```bash
./restore.sh --baseline backups/baseline-20261129-145000
```
Safety net: re-enable **every** package that was enabled in that baseline and is disabled now, no
matter what disabled it. Add `--dry-run` to any restore to preview it.

One package by hand:
```bash
adb shell pm enable com.amazon.sneakpeek
```

### Files
| File | What it is |
|---|---|
| `baseline.sh` | Read-only snapshot of packages, settings, model and Fire OS version |
| `debloat.sh` | Disables the chosen tiers and applies settings. Dry-run unless you pass `--apply` |
| `restore.sh` | Undoes a run, or re-enables everything relative to a baseline |
| `lib.sh` | Shared helpers (macOS bash 3.2 compatible) |
| `lists/safe.txt` · `moderate.txt` · `alexa.txt` · `ota.txt` | Package tiers, one per line, `#` comments |
| `lists/do-not-touch.txt` | Guard list. `debloat.sh` **refuses** anything matching it, even from `--list` |
| `lists/settings.txt` | Speed and privacy settings (`namespace key value`) |
| `backups/run-*/` | Per run: `baseline/`, `touched-packages.tsv`, `touched-settings.tsv`, `debloat.log`, the lists used |

More than one device connected? Prefix any command with `FIRETV=192.168.29.X:5555`.

---

## 2. Package tiers

Sources: the **dumbtv** lists (MIT; reused by *projectivy-installer*, Fire OS 7/8) and **niftiest**'s
script (tested on a 4K Max 2nd gen, Fire OS 8.1.7.4), cross-checked. Where they disagree, the
stricter answer wins. Packages your build doesn't have are skipped automatically.

### Tier 1: Safe to disable (`lists/safe.txt`, 37 packages)
Nothing you use. Both sources agree.

| Group | Packages |
|---|---|
| Ads, promos, shopping | `hybridadidservice`, `privacypassservice`, `shoptv.client`, `shoptv.firetv.client`, `sneakpeek` (autoplay previews), `media.recommendations`, `systemnotices`, `tv.website_launcher` |
| Watch tracking | `tv.acr` (screen fingerprinting), `hedwig` |
| Telemetry and logging | `tv.fw.metrics`, `wirelessmetrics.service`, `device.telemetry.emitter`, `perfc`, `perfcollection`, `dp.logger`, `logan`, `neo.minerva.logcat`, `ceviche`, `tigris`, `tv.developer.dataservice` |
| Tutorials and demos | `tmm.tutorial`, `storm.lightning.tutorial`, `tv.releasenotes`, `tv.democontent.provider` |
| Empty stubs | `dummy.alarmclock / calendar / contacts / gallery / music / settings / soundpicker` |
| AOSP leftovers | `com.android.traceur`, `protips`, `printspooler`, `bips`, `printservice.recommendation` |

(All `com.amazon.*` except the AOSP row.)

### Tier 2: Moderate (`lists/moderate.txt`, 18 packages). Read and prune first.
Each one removes a visible feature, but not one the system needs.

| Package | You lose |
|---|---|
| `device_remote_config_sync_service`, `ale`, `katoch`, `connectivitydiag`, `client.metrics.api` | Amazon A/B experiments and analytics (nothing visible) |
| `tv.easyupgrade`, `uxnotification` | Upgrade nags, UX pop-ups |
| `tv.notificationcenter` | The notifications panel |
| `tv.ftvambient`, `ftv.screensaver` | Ambient mode and Amazon photo screensaver (screen just sleeps) |
| `bueller.photos`, `bueller.music`, `imdb.tv.android.app`, `minitv.android.app`, `gamehub`, `cloud9`, `tahoe` | Amazon Photos, Music, Freevee, miniTV, Game hub, Silk browser, Amazon Kids |
| `com.android.nfc` | Nothing. The stick has no NFC |

### Opt-in tiers
- **`--tier alexa`** (`lists/alexa.txt`): Alexa extras: alerts, multi-room, smart-home map, skill
  connectors. *Sources disagree on whether the remote's voice button keeps working.* Only use it
  if you never talk to the remote.
- **`--tier ota`** (`lists/ota.txt`): only `com.amazon.tv.forcedotaupdater.v2` (the forced-update
  nag). The real OTA engine stays on. See §6 if you really want updates blocked.

### Tier 3: Do not touch (`lists/do-not-touch.txt`, enforced by the script)
| Why | Packages |
|---|---|
| Draws the screen / home / settings | `com.amazon.tv.launcher`, `com.amazon.firehomestarter`, `com.amazon.tv.settings*`, `com.android.systemui`, `com.android.settings` |
| Installs and permissions | `com.android.packageinstaller`, `com.android.permissioncontroller` |
| **OTA updates** | `com.amazon.device.software.ota*` (Amazon protects these anyway) |
| HDMI-CEC, input, keys | `tv.inputpreference.service`, `tv.routing`, `tv.devicecontrol*`, `tv.keypolicymanager` |
| **Remote and Bluetooth pairing** | `fireinputdevices`, `autopairservice`, `device.bluetoothpa`, `device.blepa`, `whisperjoin.*`, `whisperplay.service.install` |
| Factory-reset setup | `tv.oobe`, `tv.ooberesource` |
| App platform | WebView (`com.amazon.webview.chromium`), **Appstore** `venezia` + updater `firebat`, `device.messaging`, voice core `vizzini` |
| Live TV / tuner | `tv.livetv`, `franktvinput`, `tifobserver`, `com.mediatek.*` |
| Your new launcher | `com.spocky.projengmenu` (Projectivy), `io.github.toolicious.homeonfire` |

> niftiest's script disables `whisperjoin.middleware*` and offers to disable the Appstore. We don't:
> dumbtv found those break remote re-pairing and app updates.

**Amazon-protected packages.** `pm disable-user` answers *"Cannot disable a protected package"* for these:
`device.metrics`, `device.crashmanager`, `device.rdmapplication`, `diode`, `ftvads.deeplinking`,
`tv.csapp`, `device.software.ota*`. The script logs them as `FAILED` and carries on. No root needed,
and no harm done. Optional extra: stop them running in the background (undo with `allow`):
```bash
adb shell cmd appops set com.amazon.device.metrics RUN_ANY_IN_BACKGROUND ignore
```

---

## 3. Speed and privacy settings (`lists/settings.txt`, applied by `debloat.sh`)

| Setting | Value | Effect |
|---|---|---|
| `global window_animation_scale`, `transition_animation_scale`, `animator_duration_scale` | `0.5` | Menus feel about twice as snappy (set `0` for no animation) |
| `global com.amazon.tv.settings.featured_item_video_enabled` / `_volume` | `0` / `0.0` | Stops the autoplaying hero-banner video. Big win on low-RAM sticks |
| `secure amz_limit_ad_tracking`, `limit_ad_tracking`, `non_amz_limit_ad_tracking` | `1` | Limit ad tracking |
| `secure advertisingIdApp:interestBasedAds:value` | `0` | **Interest-based ads off** |
| `secure USAGE_METRICS_UPLOAD_ENABLED`, `usage_metrics_marketing_enabled` | `0` | **Device data monitoring off** |
| `secure settingsApp:appUsageData:value`, `deviceUsageData:value` | `0` | **App usage collection off** |
| `global heads_up_notifications_enabled` | `0` | No pop-up banners over video |

Also check these on the TV, since some builds keep their own toggle:
**Settings → Preferences → Privacy Settings** (Device Usage Data, Collect App Usage Data,
Interest-based Ads: all **OFF**), **Preferences → Featured Content** (both **OFF**), and
**Preferences → Data Monitoring: OFF**.

---

## 4. GitHub tool comparison (checked 2026-11-29)

### Debloat tools
| Project | Last activity | Fire OS 8? | Notes | Verdict |
|---|---|---|---|---|
| [UAD-ng](https://github.com/Universal-Debloater-Alliance/universal-android-debloater-next-generation) | v1.3.1, 2 Nov 2026; commits 28 Nov · 10.4k★ · GPL-3 | Works (generic ADB) | Nice macOS GUI with disable/uninstall. **Only 13 `com.amazon.*` entries** in its list, so weak for Fire TV | Good GUI to *browse* packages; not the source of the list |
| [CleanYourTV](https://github.com/Gathin23/cleanyourtv) | v3.6.0, 20 Nov 2026; commits 28 Nov · 61.8k★ · MIT | Yes, debloat only on Fire OS. Has an **exact list for this stick** (AFTSSS, Fire OS 7.7.1.7, India), reboot-tested | Strong safety guards (Home, Wi-Fi, core packages), records state for its own restore. Python venv + `adb`. Its Apple-TV-style launcher can't take Home on Fire OS | **Used for the extra 20 packages:** `lists/cleanyourtv-sheldonp.txt` |
| [dumbtv](https://github.com/humblemuzzu/dumbtv) | launcher-v1.12, 25 Nov 2026 · 2.3k★ | Yes (7/8) | Origin of the best Fire-specific lists: disable / protected / never-disable / alexa / settings / DNS hosts | **List source used here** |
| [projectivy-installer](https://github.com/Absolute-Projects-Public/projectivy-installer) | 14 Nov 2026 · MIT | Yes, verified 4K Max 2nd gen, 8.1.8.5 | Windows/Linux wizards, Projectivy + Home on Fire, optional DNS block of OTA. Has mock-adb tests | Best write-up of Fire OS 8 launcher behaviour |
| [Firestick-Cleaner-And-Launcher-Replacer](https://github.com/niftiest/Firestick-Cleaner-And-Launcher-Replacer) | 17 Nov 2026 · 91★ · no license | Yes, 8.1.7.4 | One-click Mac/Win/Linux. Bundles its own `adb` binary. Disables ~75 packages incl. `whisperjoin` (risky) | Fast, but more aggressive and ships binaries. Read before running |
| Shizuku-based on-device debloaters (e.g. Canta) | — | Works where Shizuku runs | Needs ADB once to start Shizuku, and again after each reboot on Fire TV | Not worth it here: you already have ADB from the Mac |

### Launchers (clean / minimal / "glass")
| Launcher | Status | Fire OS 8 | Look | Verdict |
|---|---|---|---|---|
| **[Projectivy](https://github.com/spocky/miproja1)** | 4.74, 22 Nov 2026 · 2.5k★ · free, closed source | Yes, via accessibility Home override | Big poster cards, blurred / translucent panels, custom wallpapers. Closest to tvOS | **Recommended** |
| [LtvLauncher](https://github.com/leanbitlab-org/LtvLauncher) (FLauncher fork) | v2026.11.28 · 496★ · GPL-3 | Needs Home on Fire to redirect Home | Very minimal rows, no ads, no tracking, OLED screensaver | **Open-source pick** |
| [FLauncher Glass](https://github.com/Chr3y/flauncher-glass) | Nov 2026 · 0★ | Needs Home on Fire | Explicit tvOS-glass look | Pretty but brand-new, one author. Wait |
| FLauncher (original) / [zompinc fork](https://github.com/zompinc/flauncher) | 0.18.0 Jul 2026 / Jul 2026 | Needs Home on Fire | Plain minimal | Superseded by LtvLauncher |
| Wolf Launcher | **No longer updated** (v0.1.9) | Its Launcher Manager trick is patched | — | Avoid |
| ATV Launcher | Closed source, ad-supported free tier | Needs a redirect | Busy | Skip |
| LauncherHijack / Launcher Manager | Abandoned / **patched on Fire OS 7.6+ and 8** | No | — | Avoid |
| **[Home on Fire](https://github.com/toolicious/home-on-fire)** (redirect helper) | v1.5.2, 22 Sep 2026 · GPL-3 | Yes, verified cold boot / reboot / wake on 8.1.8.5 | — | **Use if Projectivy's own override is flaky** |

### Extras
| App | Status | Why |
|---|---|---|
| [SmartTube](https://github.com/yuliskov/SmartTube) | 32.80s stable, 19 Nov 2026 · 36.8k★ · MIT | Ad-free, SponsorBlock, fast. Install from the GitHub release or `smarttubeapp.github.io`, *never* from APK mirror sites |
| Downloader (AFTVnews) | In the Amazon Appstore | Easiest way to sideload APKs on the TV itself |
| Button Mapper | Play / APK | Remap Prime/Netflix buttons. Also an accessibility service: **don't run it alongside Home on Fire** |

### Recommended combo
**Tier 1 debloat + settings → Projectivy (Home override) → SmartTube.** Add Home on Fire only if
Amazon's home screen keeps winning after a cold boot.

---

## 5. Launcher setup by Fire OS version

Find your version at **Settings → My Fire TV → About** (or `cat backups/baseline-*/device.txt`).

**Vega OS** (2025-26 *Fire TV Stick 4K Select* and *Fire TV Stick HD*) is Linux-based. It has no
APKs, no sideloading and no launcher swap. Only the settings/privacy toggles in the UI apply. Stop here.

### Fire OS 8 (4K / 4K Max 2nd gen, Lite / HD 2023+): redirect, don't replace
Amazon's launcher has priority 950. `cmd package set-home-activity` prints "Success" and does
**nothing**. The working method is an accessibility service that catches the Home button.

1. Install Projectivy (download the APK from the official GitHub release, not a mirror):
   ```bash
   curl -LO https://github.com/spocky/miproja1/releases/download/4.74/ProjectivyLauncher-4.74-c101-xda-release.apk
   ```
   (Latest as of 2026-11-29. Newer builds are on the [releases page](https://github.com/spocky/miproja1/releases).)
   ```bash
   adb install ProjectivyLauncher-*.apk
   ```
2. Open Projectivy once. Then **Settings → General → "Override current launcher": ON**.
3. On the 4K Max there's no UI toggle for the service any more, so turn it on via ADB.
   This **adds** it to any existing services instead of overwriting them:
   ```bash
   SVC=com.spocky.projengmenu/com.spocky.projengmenu.services.ProjectivyAccessibilityService; CUR=$(adb shell settings get secure enabled_accessibility_services | tr -d '\r'); if [ "$CUR" = null ] || [ -z "$CUR" ]; then NEW=$SVC; else NEW="$CUR:$SVC"; fi; adb shell settings put secure enabled_accessibility_services "$NEW"; adb shell settings put secure accessibility_enabled 1
   ```
4. Optional, helps it survive: overlay permission and battery exemption:
   ```bash
   adb shell appops set com.spocky.projengmenu SYSTEM_ALERT_WINDOW allow
   ```
   ```bash
   adb shell dumpsys deviceidle whitelist +com.spocky.projengmenu
   ```
5. **Test a cold boot** (unplug for 10 s). If Amazon's home screen comes back, switch to **Home on Fire**:
   ```bash
   curl -LO https://github.com/toolicious/home-on-fire/releases/latest/download/home-on-fire.apk
   ```
   ```bash
   adb install home-on-fire.apk
   ```
   ```bash
   adb shell pm grant io.github.toolicious.homeonfire android.permission.WRITE_SECURE_SETTINGS
   ```
   ```bash
   adb shell am start -n io.github.toolicious.homeonfire/.MainActivity
   ```
   In Home on Fire, turn on: *Accessibility service*, *Replace Home button* (pick Projectivy), *Launch on boot*.
   **Turn Projectivy's "Override current launcher" OFF**, or the two fight.

Known quirks: you'll see Amazon's home flash for a split second on Home. Fire TV **Settings** lives
inside Amazon's launcher, so open it from Projectivy's own Settings shortcut. With the accessibility
override on, Prime Video's playback controls may stop auto-hiding (Projectivy issue #380).

Revert to stock home:
```bash
adb shell settings put secure enabled_accessibility_services '""'
```

### Fire OS 7 (older 4K, Lite, 3rd gen, Cube 2nd gen)
Same as Fire OS 8, but step 3 can usually be done in the UI:
**Settings → Accessibility → Projectivy Launcher → ON**. Home on Fire also works here.

### Fire OS 6 / 5 (very old)
Projectivy's override or Home on Fire still work. Consider whether the hardware is worth it.

### The "glass" look in Projectivy
- **Settings → Appearance:** theme *Dark*, card style *Poster/landscape* with rounded corners,
  **background blur / panel transparency ON**, top bar *minimal* (clock only).
- **Wallpaper:** a soft dark gradient or blurred photo (tvOS-style). Projectivy can use a local
  image or a URL. Turn *dynamic wallpaper from focused app* on for the Apple TV "top shelf" feel.
- **Rows:** keep 1–2 rows (Favourites + Apps). Hide every Amazon content row and remove Amazon tiles
  you disabled.
- **Animations:** with `0.5x` system scales, leave Projectivy's own animations at default.
  They stay smooth without lag.

---

## 5b. Apps and ad blocking (this setup)

APKs are in `apks/`, downloaded from official sources on 2026-11-29:
| File | Source | Check |
|---|---|---|
| `ProjectivyLauncher-4.74.apk` | GitHub release `spocky/miproja1` 4.74 | SHA-256 `754b13d8…e509fc` = GitHub's published digest |
| `adguard_tv.apk` | `agrd.io/tvapk` → `download.adguardcdn.com` | SHA-256 `7454e64c…7df279b`; signer CN=Adguard, cert SHA-256 `BD:CC:3C:69…2D:B7` |

Send them with **LocalSend** and install on the TV. (The first time, allow LocalSend under
*Settings → My Fire TV → Developer Options → Install unknown apps*.) Or from the Mac: `adb install apks/<file>`.

**AdGuard:** open it, enter your license, allow the VPN prompt, turn protection on. Turn on *Ad blocking*,
*Tracking protection* and *Annoyance* filters. Then paste `adguard-user-rules.txt` into
*Settings → Filtering → User rules*. These rules block Amazon's ad and metrics servers but keep OTA
updates, Appstore downloads and launcher artwork working.

Ad blocking is layered: the debloat removes the ad *apps*, Projectivy hides Amazon's ad-filled home
screen, and AdGuard blocks ad and tracker *servers* for every app.

---

## 6. Blocking OTA updates (only if you really want it)
Updates can re-enable packages and break launcher workarounds, but they also carry security fixes.
Default: **leave OTA alone** and re-run `./debloat.sh --tier safe --apply` after an update
(it skips anything still disabled). To block updates anyway, use DNS on your router or Pi-hole, not
package disabling: block `softwareupdates.amazon.com`, `updates.amazon.com`,
`amzdigital-a.akamaihd.net`, `amzdigitaldownloads.edgesuite.net`, `d1s31zyz7dcc2d.cloudfront.net`
(list from dumbtv's `extra-hosts.txt`). Remove the block before you factory-reset.

---

## 7. Troubleshooting
- **Remote stops responding / black screen:** you can still reach ADB over Wi-Fi. Run `./restore.sh`,
  or `./restore.sh --baseline <dir>`. As a last resort: hold **Back + Right for 10 s** to factory reset.
- **`adb connect` says "No route to host" but `nc -z 192.168.29.225 5555` succeeds:** macOS Local
  Network privacy is blocking `adb`. Apple's own `nc` is exempt, Homebrew's `adb` isn't. Allow the app
  you're running it from under **System Settings → Privacy & Security → Local Network** (Claude,
  Terminal, iTerm…), restart that app, then `adb kill-server && adb connect <ip>:5555`. On a
  company-managed Mac the switch may be locked by MDM.
- **`unauthorized`** in `adb devices`: accept the prompt on the TV. Toggle ADB Debugging off and on if it never appears.
- **IP changed:** set a DHCP reservation for the stick on your router (192.168.29.1).
- **After a Fire OS update:** run `./baseline.sh` then `./debloat.sh --tier safe` (dry run) to see what came back.

---

## 8. Reusable prompt for a future AI session

```text
I have an Amazon Fire TV Stick (model: <MODEL>, Fire OS <VERSION>) on my Wi-Fi at <IP>:5555 and adb
on my Mac. My debloat kit is in ~/git/firestick-debloat (README.md, debloat.sh, restore.sh,
baseline.sh, lists/*.txt, backups/). Read the README and the latest backups/run-*/ first.

Goal: <e.g. "re-apply after a Fire OS update" | "add these packages: ..." | "set up launcher X">.

Rules: disable with `pm disable-user --user 0`, never uninstall. Never touch anything matching
lists/do-not-touch.txt. Take ./baseline.sh before changing anything, run debloat.sh as a dry run
and show me the list, and wait for my "yes" before --apply. Check any new package name against
current community lists (dumbtv, projectivy-installer, UAD-ng) and tell me what it does. Prefer
maintained GitHub projects and give the last release date. If your sandbox can't reach my LAN, say
which restriction blocked it and give me the exact command to run myself.
```

---

## Sources
- UAD-ng: https://github.com/Universal-Debloater-Alliance/universal-android-debloater-next-generation
- dumbtv: https://github.com/humblemuzzu/dumbtv
- projectivy-installer: https://github.com/Absolute-Projects-Public/projectivy-installer
- niftiest cleaner: https://github.com/niftiest/Firestick-Cleaner-And-Launcher-Replacer
- Projectivy: https://github.com/spocky/miproja1 (issue #380: https://github.com/spocky/miproja1/issues/380)
- Home on Fire: https://github.com/toolicious/home-on-fire
- LtvLauncher: https://github.com/leanbitlab-org/LtvLauncher · FLauncher Glass: https://github.com/Chr3y/flauncher-glass · zompinc FLauncher: https://github.com/zompinc/flauncher
- Android TV launcher list: https://gist.github.com/denilsonsa/80cbb3a14b3bf63de75e6bf81c89ee05
- SmartTube: https://github.com/yuliskov/SmartTube
- Wolf Launcher status: https://troypoint.com/wolf-launcher/
- XDA, Fire TV launcher swap: https://www.xda-developers.com/swapping-out-fire-tv-default-launcher-gave-aging-stick-4k-second-life/

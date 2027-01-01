# Abbas Buddy for iPhone (iOS) — Plan, Routes & Scaffold

> Status: **standalone YouTube extractor implemented (2027-01-01), iOS CI green, unsigned IPA artifact built. Not yet tested on a real iPhone.** Pure-Swift Innertube extractor (`Services/YouTubeExtractor.swift`): VISIONOS/ANDROID_VR plain-URL clients, no embedded Python, no JS challenge, no PO token; live-verified format list (avc1 ≤1080p + mp4a.40.2) and 206 range downloads from the build sandbox. Some videos may answer LOGIN_REQUIRED bot-checks from datacenter IPs; on-device test is the remaining proof. Companion mode remains optional and needs Kian's explicit yes — not assumed.
> There is no Xcode/Mac in this workspace, so nothing here is claimed to compile.
> Priority: second, after the TV-audio fix is confirmed on Kian's TV with a new
> v1.7.0 download. Do not start the engine work until that verdict is in.
>
> Product rule carried over from Windows/Android: Abbas Buddy is primarily for
> Kian himself, shared only if someone requests it — not a public downloading
> service. That rule actually fits iOS well, because (see §2) a public App
> Store release of a YouTube downloader is not realistically available.

---

## 1. TL;DR — recommended route

**Build one native SwiftUI app, distribute it privately, two engines inside:**

1. **Personal build (primary):** SwiftUI app signed with Kian's own Apple ID
   and installed on his iPhone via **AltStore/SideStore (free, 7-day refresh)**
   or, if he later pays for the Apple Developer Program, **TestFlight internal
   testing / 1-year ad-hoc signing**. On-device engine: embedded CPython
   (BeeWare Python-Apple-support) running yt-dlp for *extraction only*,
   native `URLSession` for transfer, AVFoundation for muxing, and a bundled
   FFmpeg-as-library (LGPL build) only where AVFoundation cannot normalize.
   This is a proven pattern — see Alembic, Keraunos and Ghostune in §8.
2. **Companion mode (fallback / big files):** the same app can hand a link to
   the existing Windows helper on the home Wi-Fi; the laptop downloads +
   TV-normalizes with the already-audited v1.7.0 pipeline, the iPhone pulls
   the finished MP4 and saves it via share sheet / Files / Photos. This is
   the most reliable path for long 1080p files and needs no on-device Python
   at all — it could even ship first as a proof of the UI.

**Not recommended as the main route:** App Store release (near-certain
rejection, §2.1), PWA-only (§2.4), Shortcuts-only (§2.6), or a public cloud
downloader backend (cost, abuse, ToS, and it contradicts "primarily for me").

The scaffold in `AbbasBuddy/` is the UI shell for route 1+2: paste link →
quality → queue → history → settings, with the downloader behind a protocol
(`Services/DownloaderService.swift`) so the engine can be swapped without
touching the screens.

---

## 2. Route comparison (honest)

| Route | Works for Kian? | Cost | Install friction | Download engine | TV-safe guarantee | Verdict |
|---|---|---|---|---|---|---|
| **2.1 App Store (public)** | ❌ almost certainly rejected | $99/yr + Mac | None for users *if* approved | On-device yt-dlp | Possible | **Don't plan on it** |
| **2.2 TestFlight internal** (paid dev account) | ✅ own + ≤100 team | $99/yr + Mac/CI | Install TestFlight, tap invite; build expires every 90 days → re-upload | On-device or companion | Possible | **Best paid route** |
| **2.3 Sideload: AltStore / SideStore / Xcode** (free Apple ID) | ✅ own iPhone | Free (+ computer for setup/refresh) | 7-day expiry, max 3 sideloaded apps (the store app counts as one); refresh over Wi-Fi; Developer Mode on | On-device or companion | Possible | **Best free route — start here** |
| **2.4 PWA on Safari** (Add to Home Screen) | ⚠️ partial | Free, no Mac | One tap, but no real install | Server must extract; browser only receives file | Only if server normalizes | Companion-lite only |
| **2.5 Companion-server** (laptop helper does the work) | ✅ | Free (existing helper) | iPhone + laptop same Wi-Fi; helper must be running | Existing Windows helper (audited) | ✅ strongest — reuses v1.7.0 proof/repair | **Ship as mode/fallback** |
| **2.6 Apple Shortcuts** | ⚠️ fragile | Free | Import shortcut; breaks when sites change | Calls a server/API or fragile web scraping | No | Stopgap, not a product |
| **2.7 EU alternative marketplace** (AltStore PAL etc.) | ❌ Kian is in Pakistan | Developer fees + notarization | — | — | — | Not applicable |

### 2.1 App Store review — why it's a dead end for this app

- **Guideline 5.2.3 (Audio/Video Downloading):** apps should not include "the
  ability to save, convert, or download media from third-party sources (e.g.
  Apple Music, YouTube, SoundCloud, Vimeo, etc.) without explicit
  authorization from those sources." YouTube is named explicitly; we have no
  such authorization, and YouTube's Terms likewise only permit downloading
  where YouTube itself offers it. A paste-link → pick-quality → save-MP4 app
  is the textbook example reviewers reject under 5.2.3. There is no compliant
  rewording of the same feature, and hiding it (server flag, secret gesture)
  risks a worse outcome: Guideline 2.3.1 (hidden functionality) and account
  termination. **We will not do that.**
- **Guideline 4.x (Design):** 4.2 minimum functionality / 4.3 spam are
  secondary risks for thin wrapper apps; not the main blocker, but a
  companion-only app that does nothing without a laptop could also trip 4.2.
- **Guideline 2.5.2:** apps may not download executable code. yt-dlp is
  Python source that changes constantly as sites change; auto-updating it
  in-app (as sideloaded apps do) is not allowed in an App Store build — every
  extractor fix would need a new reviewed release. Even if 5.2.3 somehow
  passed, the app would rot between reviews.
- Conclusion: plan as if App Store = **no**. If Kian ever wants a public iOS
  presence, it would have to be a *different* app (e.g. a library/player for
  files the user already owns), which is out of scope here.

### 2.2 TestFlight — the paid private route

- Requires the **Apple Developer Program: US$99/year**. Free Apple IDs cannot
  upload to App Store Connect / TestFlight.
- **Internal testers** (≤100, must be App Store Connect team members with a
  role): **no Beta App Review** — builds are installable minutes after
  processing. For "me + a few people I choose", internal testing is enough
  and avoids review entirely. This is the loophole-free, Apple-sanctioned
  private channel.
- **External testers** (≤10,000, public link possible): first build of each
  version goes through Beta App Review against the same guidelines — expect
  the same 5.2.3 problem. Don't use external/public-link distribution for
  the downloader build.
- Every TestFlight build **expires 90 days after upload** and stops launching;
  re-uploading a fresh build resets the clock. Annoying but predictable —
  calendar reminder every ~75 days.
- Paid account also removes sideload limits: 1-year signing certificates,
  no 3-app cap, ad-hoc distribution to registered devices (≤100 iPhones/yr).

### 2.3 Sideloading — the free private route (AltStore / SideStore / Xcode)

- Uses Apple's own developer signing: the app is re-signed with Kian's
  personal Apple ID. No jailbreak, warranty/security updates intact.
- **Free Apple ID limits:** signing expires after **7 days** (app stops
  opening until refreshed), max **3 active sideloaded apps** per device
  (AltStore/SideStore itself consumes one slot, leaving 2), 10 App IDs per
  rolling 7 days. iOS 16+ also requires turning on **Developer Mode**
  (Settings → Privacy & Security) once.
- **AltStore Classic:** AltServer runs on Windows/Mac on the same Wi-Fi and
  auto-refreshes in the background when both are awake on that network.
  Fits Kian: his Windows laptop is already the Abbas Buddy machine.
- **SideStore:** after one-time computer setup, refreshes on-device via a
  local VPN profile — better when away from the laptop, slightly more setup.
- **Xcode direct install:** needs a Mac + source; same 7-day/3-app limits on
  a free Personal Team.
- Pakistan note: alternative app marketplaces (AltStore PAL) exist only in
  the EU (and, per recent rollouts, Japan/Brazil) with region-locked Apple
  accounts — not usable from Pakistan. Classic sideloading works worldwide.
- Trust note (same standard as the Windows zip): only ever install an IPA
  **we built from this repo**, signed with Kian's own Apple ID. Never a
  random "free downloader IPA" from the internet, and never a shared
  enterprise certificate — those get revoked and are a malware vector.

### 2.4 PWA on Safari — useful shell, weak engine

What works: Add to Home Screen, full-screen launch, nice UI, and Safari can
download a file the server sends (`Content-Disposition`) into Files; a
finished MP4 can then be saved/shared from Files. Push notifications exist
for installed PWAs (iOS 16.4+).

What doesn't:

- **No on-device yt-dlp:** a browser tab cannot run Python/yt-dlp, and
  CORS + site protections mean extraction must happen on a server. So a PWA
  is really "companion/cloud mode with a web UI" — the laptop (or a paid
  server) still does the real work.
- **No background downloads:** Safari suspends background tabs/workers
  aggressively; long transfers/conversions must stay foreground, screen on.
  There is no `URLSession` background-transfer equivalent for PWAs.
- **ffmpeg.wasm limits:** ~25–30 MB WASM core, input+output held in an
  in-memory filesystem (budget ~3× file size), iOS Safari kills tabs around
  ~1–1.5 GB heap, multithreading needs COOP/COEP cross-origin isolation.
  Practical ceiling ≈ short/small clips (≲200 MB); a 1080p long video will
  crash the tab. Not a TV-normalize engine.
- **Save-to-Photos is indirect:** downloads land in Files; moving to Photos
  is a manual share-sheet step, and Safari gives the page no control over it.
- Verdict: fine as a zero-install companion remote ("send link to my laptop,
  get file back"), not as the standalone iPhone Abbas Buddy Kian asked for.

### 2.5 Companion-server model — reuse the audited Windows pipeline

Flow: iPhone app (or PWA) → `POST /jobs {url, quality, tvSafe:true}` to the
helper on the home LAN → helper runs the exact v1.7.0 selection + ffprobe
proof + in-place repair → iPhone polls/streams progress → downloads the
finished MP4 over Wi-Fi → share sheet to Files/Photos/AirDrop to TV apps.

- Pros: **strongest TV guarantee** (identical code path already audited),
  handles any size/quality the laptop can, no Python/FFmpeg on the phone,
  tiny app, works even in the PWA shell.
- Cons: laptop must be on, awake, same Wi-Fi, helper running; not usable
  away from home (unless Tailscale/VPN — possible later, adds complexity
  Kian has rejected before in pairing form; keep it optional and invisible
  or skip it).
- Security: LAN-only bind, per-install pairing token shown as a short code
  on the laptop (one-time, typed once — not a QR/pairing dance every use),
  token in iOS Keychain, reject non-LAN origins, no cloud relay.
- Note: this deliberately revisits "no laptop↔phone connection" from the
  Android decision. Difference: on iOS it's an *optional mode inside a
  standalone app*, not the only way the app works. If Kian says no, drop it —
  the on-device engine stands alone. **Needs his explicit yes.**

### 2.6 Shortcuts

A Shortcut can take a shared URL, call a companion/cloud endpoint, and save
the returned file. Zero build, works from the YouTube share sheet. But:
no queue/history/quality UI worth the name, breaks silently, still needs a
server to extract, and "wonderful UI/UX" is impossible. Keep only as a
possible share-sheet convenience that deep-links into the real app
(`abbasbuddy://download?url=…`), which the SwiftUI app should support anyway.

---

## 3. Recommended architecture (on-device engine)

```
┌──────────────────────────── iPhone app (SwiftUI) ───────────────────────────┐
│  UI: Home · Queue · History · Settings        (this scaffold)               │
│  DownloadManager (queue, progress, cancel, retry, persistence)              │
│        │  DownloaderService protocol                                        │
│        ├─ OnDeviceDownloader   (Phase 2)                                    │
│        │    ├─ Extractor: embedded CPython 3.13 (BeeWare                    │
│        │    │   Python-Apple-support) + bundled yt-dlp zipapp + certifi     │
│        │    │   → returns format list + direct media URL(s) ONLY            │
│        │    ├─ Transfer: URLSession (background session, resume data)       │
│        │    ├─ Mux/normalize: AVFoundation first; FFmpeg-as-library        │
│        │    │   (LGPL, no GPL components) only if AVFoundation can't       │
│        │    └─ Verify: AVAsset track inspection (codec check, §5)          │
│        └─ CompanionDownloader  (Phase 1.5, optional, needs Kian's yes)      │
│             └─ LAN HTTP to Windows helper → finished TV-safe MP4            │
│  Storage: app sandbox Documents/Downloads + History (SwiftData/JSON)        │
│  Export: ShareLink / UIDocumentPicker (Files) / Photos (PHPhotoLibrary)     │
└──────────────────────────────────────────────────────────────────────────────┘
```

Key engineering facts (from prior art, §8):

- **iOS apps cannot spawn subprocesses** (`fork`/`exec` unavailable in the
  sandbox). yt-dlp therefore cannot shell out to ffmpeg the way it does on
  Windows/Android. The proven split is **"Python extracts; Swift downloads"**
  (Keraunos): yt-dlp resolves formats/URLs in-process; native code transfers
  and muxes. Alembic goes further and shims `subprocess` so yt-dlp's ffmpeg
  calls run FFmpeg's `main()` on a thread with real pipes — powerful, but a
  lot of fragile machinery; only adopt if AVFoundation muxing proves
  insufficient for the formats we allow (see §5 — our TV-safe selector mostly
  avoids needing it).
- **Embedded Python:** BeeWare's Python-Apple-support ships CPython as an
  XCFramework; the stdlib's binary modules must be converted/signed as
  frameworks (iOS refuses unsigned `.so`), there's no system CA store (bundle
  `certifi`), and app size grows ~20–40 MB. yt-dlp ships as a bundled zipapp.
- **yt-dlp updates:** extractors break every few weeks. Sideloaded/TestFlight
  builds *can* self-update the yt-dlp zipapp (verify signature/hash before
  use, as Alembic does with yt-dlp's signing key) because 2.5.2 only binds
  App Store distribution. Design the updater from day one; without it the
  app silently dies. Also bundle a JS-challenge solver path (yt-dlp-ejs /
  JavaScriptCore) — modern YouTube extraction needs it; validate early in
  Phase 2 spike, this is the #1 technical risk.
- **Background transfer:** `URLSession` background configuration continues
  downloads when the app is backgrounded/suspended and relaunches the app on
  completion — a decisive advantage over the PWA. Extraction/normalize still
  need foreground or a background-task assertion; design queue states
  accordingly (`extracting → downloading → normalizing → verifying → done`).
- **Formats reality:** cap at **1080p** like the other platforms. Above
  1080p YouTube serves VP9/AV1 + Opus, which Photos/TVs reject and which
  would force full re-encode. Our selector (§5) only accepts H.264 + AAC,
  which YouTube provides up to 1080p (often 720p/1080p avc1 + mp4a.40.2).
  If no TV-safe pair exists at the chosen height, step down height before
  ever accepting a non-TV codec.
- **Licensing:** yt-dlp = Unlicense (public domain); Python = PSF;
  certifi = MPL; **FFmpeg must be an LGPL build** (no `--enable-gpl`, no
  libx264 — use VideoToolbox hardware H.264 encoding via AVFoundation/
  FFmpeg's `h264_videotoolbox` instead). Ship license notices in Settings →
  About. If any GPL component creeps in, the whole app becomes GPL — decide
  consciously, don't drift into it. (Prior-art apps above are GPL-3.0 for
  exactly this reason; we can stay permissive by avoiding GPL parts.)
- **No accounts, no cookies, no login:** public videos only — same rule as
  Windows/Android. Private/age-restricted/members-only = clear error message,
  never a credential prompt.

## 4. UI/UX screen plan (wonderful, non-technical, Abbas Buddy branded)

Branding: navy `#0B1F3A` / deep navy `#071426` surfaces, orange `#F97316`
primary actions with `#FB923C` highlights, cream `#FFF3E4`/`#FAF6F0` text
accents — matching the founder emblem. Frameless founder portrait inside the
app (Home header + About); framed icon only as the app icon, same rule as
website/Android. Dark-first design (video app, OLED-friendly), Dynamic Type,
VoiceOver labels, ≥44pt touch targets, haptics on paste/complete.

Four tabs (thumb-reachable, no hamburger):

1. **Home** — founder header "Abbas Buddy", one big paste field with
   *Paste* + *Clear* buttons and clipboard auto-detect banner ("Link copied —
   download it?"), quality chips (**Best TV-safe · 1080p · 720p · 480p ·
   Audio only**), TV-safe toggle ON by default with plain-language caption
   ("Plays with sound on TV/LCD"), one big orange **Download** button.
   After tapping: inline video card (thumbnail, title, duration, size
   estimate) → confirm → job moves to Queue. Errors in plain words with a
   *Try again* button, never raw yt-dlp output (log viewable in Settings).
2. **Queue** — active job card with thumbnail, progress ring + %, speed,
   ETA, stage label ("Getting video info / Downloading / Fixing TV sound /
   Checking file"), pause/cancel; waiting jobs below; finished jobs slide
   to History with a success haptic + local notification if backgrounded.
3. **History** — grid/list of finished downloads with thumbnail, title,
   quality + "TV-safe ✓" badge, size, date; tap → play in-app (AVPlayer);
   actions: **Save to Photos, Save to Files, Share, Delete**. Swipe to
   delete. Empty state with founder art + "Paste a link to start".
4. **Settings** — default quality, TV-safe default, save destination
   (App / Photos / Files), Wi-Fi-only toggle, companion laptop section
   (address + pairing code, connection test — only if §2.5 approved),
   storage used + clear cache, yt-dlp engine version + *Check for update*,
   About with founder portrait, version, licenses, "made for personal use".

Share-sheet entry: iOS Share Extension ("Download with Abbas Buddy" from
YouTube/Safari) + `abbasbuddy://` URL scheme — Phase 3 polish, but design
Home to accept an incoming URL from day one.

## 5. TV-safe MP4 guarantee — carried over, same proof standard

The v1.7.0 rule ports verbatim: **selection is a promise, verification is
the proof; a silent file is never marked complete.**

1. **Select strict:** `bestvideo[height<=H][fps<=30][vcodec^=avc1] +
   bestaudio[acodec=mp4a.40.2]`, falling back only within avc1/mp4a
   variants, then stepping height down. Never unrestricted `bestaudio`
   (that's how Opus got in), never VP9/AV1 in TV mode.
2. **Mux** video+audio into MP4 (AVFoundation passthrough export when both
   tracks are already H.264/AAC-LC; FFmpeg-library remux only if needed),
   `+faststart` equivalent (moov first) for TV/USB playback.
3. **Normalize if needed:** if audio isn't AAC-LC (mp4a.40.2) → transcode
   audio only to AAC-LC 192 kbps / 48 kHz / stereo, copy video untouched.
   If video isn't H.264 → hardware re-encode via VideoToolbox (slow, last
   resort; selector should make this rare). This mirrors the helper's
   in-place `.tvfix` repair.
4. **Verify before "done":** inspect final file's tracks (AVFoundation
   format descriptions, or ffprobe-equivalent via FFmpeg libs): video codec
   == H.264, audio codec == AAC-LC, both present, duration > 0. Fail →
   repair once → re-verify → still fail = job error with plain message,
   file kept out of History. No exceptions, no "probably fine".
5. **Badge it:** History shows "TV-safe ✓ H.264 + AAC" only for verified
   files, so Kian can see the guarantee instead of trusting it.

## 6. Phased build plan

- **Phase 0 — decisions & access (Kian, §7).** No code until TV verdict +
  Apple ID/Mac answers. *(This document + UI shell = Phase 0 output.)*
- **Phase 1 — UI shell on a real iPhone.** Create Xcode project from this
  scaffold (XcodeGen `project.yml` included), founder icon/portrait assets,
  mock downloader with fake progress, install via AltStore free signing.
  Exit test: Kian opens it, pastes a link, walks every screen, approves
  look/feel. UI approval before engine work — same as Android redesign lesson.
- **Phase 1.5 — companion mode (only if Kian approves §2.5).** Helper LAN
  endpoints + token; app downloads finished file; share to Files/Photos.
  Exit test: real video, laptop → iPhone → TV with sound. This alone makes
  the app genuinely useful even if Phase 2 slips.
- **Phase 2 — on-device engine spike, then build.** Spike (timeboxed):
  BeeWare Python + yt-dlp zipapp extracts formats for 5 public test videos
  incl. JS-challenge handling. If spike fails, stop and reassess — do not
  sink weeks. Then: URLSession background transfer, AVFoundation mux,
  §5 verify/repair, queue persistence, notifications.
  Exit test: 1080p + 720p downloads on iPhone alone, airplane-mode-after-
  download playback, file copied to TV plays **with sound**, silent-file
  test case is caught by verify step.
- **Phase 3 — polish & sharing.** Share Extension, Shortcuts intent,
  yt-dlp self-update with signature check, storage management, TestFlight
  internal if paid account chosen, website iPhone section with honest
  install steps (AltStore refresh explained in plain words + file size).
- **Ongoing:** yt-dlp breakage is a when, not if — engine update path +
  clear in-app error ("YouTube changed something — tap to update engine")
  are part of the product, not maintenance afterthoughts.

## 7. What Kian must provide / decide

1. **TV verdict first:** new v1.7.0 download tested on TV (sound?) — iPhone
   work stays second priority until then.
2. **An iPhone** (model + iOS version) for real-device testing, and whether
   it's his daily phone.
3. **Apple ID** he's willing to sign with (his main one is fine; a second
   free Apple ID just for sideloading is also an option). Never share its
   password in chat — signing happens on his computer/phone.
4. **Mac/Xcode access?** Building iOS apps requires macOS + Xcode. Options:
   (a) he has/can borrow a Mac, (b) cloud Mac / CI (GitHub Actions macOS
   runners can build unsigned IPA for AltStore; signing/TestFlight upload
   needs certificates in CI secrets — doable, more setup), (c) no Mac at
   all → companion/PWA route only. **This is the gating question.**
5. **$99/year Developer Program — yes/no/later?** Free sideload works to
   start (7-day refresh). Pay only if refresh friction annoys him or he
   wants TestFlight-internal sharing with family/friends. Recommendation:
   **start free, decide after Phase 1 is on his phone.**
6. **Companion mode yes/no** (§2.5) — optional laptop link inside the app.
7. Confirm **1080p cap + public-videos-only** rules carry to iPhone.

## 8. References (prior art & rules)

- App Store Guideline 5.2.3 — no saving/downloading media from YouTube etc.
  without explicit authorization; 2.5.2 — no downloaded executable code;
  2.3.1 — no hidden functionality.
- TestFlight: $99/yr program; internal ≤100 testers, no Beta App Review;
  external ≤10,000 with review; builds expire after 90 days.
- AltStore/SideStore: free Apple ID = 7-day signing, 3 active apps;
  AltServer on Windows/Mac refreshes over Wi-Fi; AltStore PAL is EU-only.
- Alembic (github.com/RatterAU/Alembic) — real yt-dlp + FFmpeg-as-library
  on-device, subprocess shim, signed yt-dlp self-update, sideload-only.
- Keraunos (github.com/LiLiKazine/Keraunos) — "Python extracts, Swift
  downloads", BeeWare CPython, AVFoundation mux, no ffmpeg.
- Ghostune (github.com/GhostuneApp/Ghostune-IOS) — yt-dlp on embedded
  Python, AltStore/SideStore distribution.
- ytdlp_flutter docs — iOS embedded CPython is experimental; no FFmpeg;
  2.5.2 blocks in-app yt-dlp updates for App Store builds.
- ffmpeg.wasm on iOS Safari: ~25–30 MB core, in-memory FS (~3× file size),
  tab killed ~1–1.5 GB heap, background suspension — not a normalize engine.
- This repo: `apps/helper/src/screenvault_helper/downloads.py` — v1.7.0
  strict avc1 + mp4a.40.2 selection, ffprobe proof, in-place AAC-LC repair.

## 9. Scaffold map (`AbbasBuddy/`)

| File | What it is |
|---|---|
| `AbbasBuddyApp.swift` | App entry, tab shell wiring |
| `Theme.swift` | Navy/orange/cream design tokens |
| `Models/DownloadJob.swift` | Job, quality, stage, history models |
| `Services/DownloaderService.swift` | Engine protocol + mock + TODO boundaries for on-device/companion engines |
| `Views/ContentView.swift` | TabView root |
| `Views/HomeView.swift` | Paste link, quality chips, TV-safe toggle |
| `Views/QueueView.swift` | Active/waiting jobs, progress |
| `Views/HistoryView.swift` | Finished downloads, TV-safe badge, actions |
| `Views/SettingsView.swift` | Defaults, companion, engine, about |
| `../project.yml` | XcodeGen spec to generate the Xcode project on a Mac |
| `../.gitignore` | Xcode/Python/FFmpeg build artifacts |

To try it (on a Mac): install XcodeGen, `cd apps/ios && xcodegen generate`,
open `AbbasBuddy.xcodeproj`, set your Personal Team, run on your iPhone.
Add `branding/abbas-buddy-icon.png` as AppIcon and
`branding/abbas-buddy-logo-frameless.png` as the in-app portrait asset.
**Not verified to compile — first Mac session fixes whatever Xcode flags.**

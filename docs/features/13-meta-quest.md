# Meta Quest 3 / 3S (Horizon OS) build

CB File Hub ships to the Meta Horizon Store as a **hybrid app**:

- The whole Flutter app runs as a normal **2D panel** on Horizon OS.
- Opening a 180°, 360° or 3D video starts a separate **immersive OpenXR activity**,
  the VR player.

Target devices are Quest 3 and Quest 3S (`com.oculus.supportedDevices = quest3|quest3s`).

## Why this shape

- Horizon OS is built on AOSP and **has no Google Mobile Services**. Any GMS call
  fails.
- Flutter only renders into an Android surface, so the panel app needs no engine
  changes.
- Flutter cannot render an OpenXR scene. The VR player is therefore native: a
  Kotlin activity plus a small C++ OpenXR loop. It draws nothing itself:
  1. ExoPlayer decodes straight into an Android `Surface`.
  2. The runtime creates that `Surface` with `XR_KHR_android_surface_swapchain`.
  3. The compositor maps it with an equirect layer (`XR_KHR_composition_layer_equirect2`)
     or with quad layers (flat 3D).
  - The player keeps up to two layer descriptors and refreshes them when
    the surface, video geometry or layout changes. Each frame still uses the
    runtime's predicted display time. The decoder writes to the surface
    without a second video copy or a GL rendering pass in the app.
- Switching is **exclusive**, following Meta's hybrid-app guide:
  1. The panel starts the VR activity with `FLAG_ACTIVITY_NEW_TASK`.
  2. The panel calls `finishAndRemoveTask()`.
  3. When the VR player exits, it opens Home with
     `extra_launch_in_home_pending_intent`, which relaunches the panel.
  - The Flutter engine is therefore recreated on return. Tab workspace restore
    (`remember_tab_workspace`, on by default) reopens the tabs the user had.

## How the Quest build is selected

One switch, `--dart-define=CB_QUEST=true`, turns on the Quest build in **both**
Dart and Gradle. Gradle decodes Flutter's `dart-defines` project property.

- **No product flavors are used.** Flavors would rename `app-release.apk` /
  `app-release.aab`, which the Play release workflows, `scripts/build.sh` and the
  size/page-size audits depend on.
- A normal `flutter build apk` / `appbundle` is byte-for-byte unaffected.

When `CB_QUEST=true`, Gradle:

- Adds the manifest overlay `android/app/src/quest/AndroidManifest.xml`:
  - removes the store-prohibited permissions;
  - sets `installLocation="auto"`;
  - adds `supportedDevices`;
  - sets the panel `<layout>` to 1024×640 dp;
  - adds the 2D category on the panel activity;
  - declares the immersive activity, with the VR category and the `:vr` process;
  - adds the headtracking feature.
- Adds `android/app/src/quest/kotlin` (the VR activity) to the sources.
- Sets `minSdk 32` / `targetSdk 34`. The store requires target 34 for any app
  that is not 2D-only.
- Adds `org.khronos.openxr:openxr_loader_for_android` and builds the
  `cb_vr_player` CMake target (`-DCB_QUEST=ON`).

| Command | Output |
| --- | --- |
| `just android-quest` | Store APK (arm64 only): `build/app/outputs/flutter-apk/CBFileHub-quest-<version>.apk`. The recipe runs the manifest check on the merged release manifest. |
| `just android-quest-debug [serial]` | Builds the debug APK, then `adb install -r` and launches it on the headset. Pass the adb serial when several devices are attached. |
| `node scripts/check_quest_manifest.mjs <merged AndroidManifest.xml or .apk>` | Fails on prohibited permissions and on missing store entries. Reading an `.apk` needs `apkanalyzer` from the SDK cmdline-tools. |
| `node --test scripts/check_quest_manifest.test.mjs` | Unit tests for the check |

Without `just`, the equivalent is `flutter build apk --release --target-platform android-arm64 --dart-define=CB_QUEST=true`.
Add the usual cloud `--dart-define`s too: Google Drive on Quest uses the desktop
client ID and secret.
Release builds need Gradle to run on JDK 21 or newer. Release `lintVital`
crashes on JDK 17 (`NoSuchMethodError: List.removeLast()` in
`url_launcher_android`).

### Files

| File | Role |
| --- | --- |
| `android/app/build.gradle.kts` | `isQuestBuild` switch: SDK levels, overlay, sources, OpenXR loader, CMake target |
| `android/app/src/quest/AndroidManifest.xml` | Store and Horizon OS manifest overlay |
| `android/app/src/quest/kotlin/.../vr/VrVideoActivity.kt` | Immersive activity: ExoPlayer, input, return to panel |
| `android/app/src/main/cpp/vr/vr_player.cpp` | OpenXR session, surface swapchain, equirect/quad layers, controller actions |
| `android/app/src/main/kotlin/.../QuestBridge.kt` | `cb_file_manager/quest` channel: `getInfo`, `launchVrVideo` |
| `lib/services/quest/quest_platform.dart` | `QuestPlatform`, `QuestVrLayout`, `QuestVrSource` |
| `lib/ui/components/video/quest_vr_launch_dialog.dart` | Launch sheet (layout picker and controls hint) |

## Runtime detection

`QuestBridge.kt` reports Horizon OS through the system features
`oculus.hardware.standalone_vr` and `horizonos.software.horizon_os`. These are
what Meta's `metavrx.os.HorizonOsDetector` checks.

On the Dart side, `QuestPlatform`:

- exposes `isQuestBuild`, the compile-time define;
- exposes `isHorizonOs`, detected at runtime;
- exposes `vrPlayerAvailable`, true when the immersive activity is in the APK.

Behaviour on Quest:

| Area | Quest behaviour |
| --- | --- |
| Google Drive backup | `GoogleMobileAuth` (Credential Manager, needs GMS) is skipped; Google uses the same loopback PKCE flow as Dropbox and OneDrive. |
| In-app updates | `AppDistribution.unsupported`: the Horizon Store updates the app. |
| Picture-in-picture | Hidden; Horizon OS has no phone-style PiP. |
| Layout | The 1024×640 dp panel has `shortestSide ≥ 600`, so the existing tablet (tabbed) layout is used. Pinch and trigger arrive as taps; long-press menus work as on touch. |

## PC files (PC Link)

Quest Link streams the PC's display to the headset. It gives apps on the
headset no file access. Instead, CB File Hub on the PC shares chosen folders,
the way VR video players pair with a PC client, and the headset browses them
from **Network › Computer (PC Link)**: over the USB cable, over Wi‑Fi, or both.

Over Wi‑Fi (no developer mode needed):

1. **Settings › PC Link › Also share over Wi‑Fi** starts a second server on all
   interfaces, port 38765 (any free port if that one is taken), and a UDP
   responder on 38766. Windows asks once to allow network access.
2. The headset broadcasts `CBPC-DISCOVER/1` to 255.255.255.255 and each /24
   broadcast address every 6 s. Each PC answers with its `/info` JSON plus
   its server `port`. Found PCs are listed with their address.
3. The PIN is asked once per PC and saved under its server id. It is shared
   between the USB and Wi‑Fi rows of the same PC.

Over USB:

1. On the PC, **Settings › PC Link** turns on sharing. It lists the shared
   folders and shows a 6-digit PIN.
   - The server (`PcLinkServer`) listens on **loopback only**, on an ephemeral
     port, so nothing is exposed to the LAN.
2. While sharing is on, `AdbReverseManager` polls `adb devices` every 3 s.
   - For every ready device it keeps `adb reverse tcp:38765 tcp:<port>` in
     place, re-adding it after a reconnect or an adb server restart.
   - adb is found through `ANDROID_HOME` / `ANDROID_SDK_ROOT`, then the SDK's
     default folder, then `PATH`.
3. On the headset, the **Computer (PC Link)** section probes `127.0.0.1:38765/cbpc/v1/info`
   every 3 s. When it answers, tapping the row asks for the PIN once, then
   saves it (`NetworkCredentials`, service type `PC`, username = the PC's
   server id). Tabs reopen after the VR player returns, as FTP tabs do.

Requirements and limits:

- USB needs **developer mode with USB debugging allowed** on the headset, and
  adb on the PC. Wi‑Fi needs neither.
- Read-only: the headset can browse, play, view and download (context menu ›
  Download), but cannot upload, rename or delete.
- Video, audio and images open straight from the HTTP URL with Range support,
  so seeking does not download the whole file.
- **Play in VR** works for PC files: the immersive player (Media3, `:vr`
  process) streams the PC's URL itself, so it does not depend on the panel's
  Flutter engine. `QuestVrSource` accepts only `/cbpc/v1/file/` URLs, not the
  in-app SMB proxy, which dies with the panel. Media3 obeys the network
  security policy, so the Quest build allows cleartext HTTP
  (`res/xml/network_security_config_quest.xml`); the phone build is unchanged.
- PC Link is plain HTTP. The PIN travels in the clear on the local network,
  like other LAN media servers.
- Ten wrong PINs in a row lock the server for 30 s, so another app on the
  headset cannot try every PIN through the shared loopback port.

| File | Role |
| --- | --- |
| `lib/services/pc_link/pc_link_protocol.dart` | Port, endpoints (`/cbpc/v1/info`, `/list`, `/file/...`), JSON models, path-segment checks |
| `lib/services/pc_link/pc_link_server.dart` | shelf server: PIN check and lockout, share-confined paths, Range/HEAD |
| `lib/services/pc_link/adb_reverse_manager.dart` | adb discovery, `devices -l` parsing, reverse upkeep |
| `lib/services/pc_link/pc_link_discovery.dart` | UDP discovery: PC responder, headset broadcast |
| `lib/services/pc_link/pc_link_host.dart`, `pc_link_settings.dart` | Desktop orchestration; settings in `pc_link.json` (app support folder). Started from `main.dart` in the main window only |
| `lib/services/network_browsing/pc_link_service.dart` | Headset client (`NetworkServiceBase`, service `PC`, tab paths `#network/PC/<host:port>/...`) |
| `lib/ui/screens/network_browsing/pc_link_tile.dart` | Network screen row and PIN dialog |
| `lib/ui/screens/settings/pc_link_settings_section.dart` | PC settings section |
| `test/services/pc_link/pc_link_test.dart` | Server/client round trip, traversal, lockout, adb and settings |

## VR player

The player opens from:

- the video player's app bar;
- the file context menu (**Play in VR**).

It is offered for local files, `content://` URIs and PC Link files. **SMB, FTP
and other network streams are not offered in v1.** They are served by the in-app HTTP
server, which stops when the panel (and its Flutter engine) is finished.

### Layouts

| Projection | Stereo | Use |
| --- | --- | --- |
| 360° | mono / side-by-side / top-bottom | 360 video |
| 180° | mono / side-by-side / top-bottom | VR180 (usually SBS) |
| Flat screen | mono / side-by-side / top-bottom | 3D movies (half or full SBS/OU), 2D cinema |

The layout is guessed from the file name before launch, and the user can change
it in the launch sheet. The guess reuses the in-panel VR mode's detector,
`VrVideoShader.detectHintFromFileName` in `lib/services/media/vr_video_shader.dart`.
`QuestVrLayout.fromProjectionMode` in `lib/services/quest/quest_platform.dart`
maps its presets to the headset player. Tags it recognises:

- 180°: `vr180`, `180x180`, `180`
- 360°: `vr360`, `360x180`, `360`
- side-by-side: `sbs`, `lr`, `3dh`, `hsbs`, `fsbs`
- over-under: `ou`, `tb`, `3dv`, `hou`, `htb`

180° video with no stereo tag is assumed to be side-by-side. In the panel's own
VR mode, the "single eye" presets show one eye of a 3D movie; in the headset the
same presets play in real 3D on a flat screen.

For flat 3D:

- a frame aspect ≥ 3:1 (SBS) or < 1:1 (TB) is treated as **full** resolution;
- anything else as **half** (squeezed).

### Controller map

| Input | Action |
| --- | --- |
| A / X | Play / pause |
| Thumbstick right / left | Seek +10 s / −10 s |
| Thumbstick click | Cycle stereo mode (mono → SBS → TB) |
| B / Y | Exit to the panel |
| Hand pinch (select) | Play / pause |
| Hand menu gesture | Exit to the panel |

Recentering uses the system gesture (hold the Meta button).

## PC VR mode (Quest Link / Air Link)

On Windows, CB File Hub can play a video in a headset connected to the PC. That
works through Meta Quest Link or Air Link, or any OpenXR runtime with OpenGL
support. It is the app itself in VR mode, not a separate program: the app
starts a second copy of itself as `cb_file_hub.exe --vr …`. The headset and
Meta Horizon Link therefore see CB File Hub. Layouts and the launch sheet
are shared with Quest. You browse files in the desktop
window, which you can see through Link's Desktop view.

**Use:**

- Right-click a local video › **Play in VR**, or open the video player's VR
  mode › **Open in headset**.
- A small "CB File Hub" window on the desktop shows the state. It waits up to
  3 minutes for the headset, then plays.
- From the keyboard: Space pauses, ←/→ seek, Esc stops.
- Both Windows playback paths have a native playback bar. Pull the trigger
  to bring it in front of you. Aim and pull to pause, skip 10 seconds, mute,
  change projection or cycle stereo. Drag along the timeline and release
  to seek once. Pull off the bar to hide it. It also hides after four seconds
  of playback without pointing or interacting.
- A/X toggles playback. The pointer hand's stick seeks ±10 seconds horizontally
  and changes player volume by 5% vertically. Hold to repeat. Stick and arrow-key
  seeks show a small centered offset and progress bar for 1.2 seconds. Repeated
  skips in the same direction add up until the indicator disappears. Click the stick
  to cycle mono, SBS and TB. The other stick still moves and resizes the screen.
  Hold the trigger on the lower handle and move the pointer to place the
  bar. Release to leave it there. **B** goes back one level, closing a
  menu, dialog or remote first, then stepping back through visible bar
  pages. From playback it returns to the file browser or, for a direct
  launch, the Windows player. **Y** stops the standalone
  player or goes back to the app in panel mode.
- **VR settings** on the bar or **Grip** on either controller opens the
  full Windows controls inside the headset, including when launching
  **Play in VR** directly. Point at the panel and use the stick to scroll.
  Select Flat and Side by side or Top / bottom for frame packing, eye swap
  and aspect ratio together. Screen size, distance, height, curvature and
  surroundings are in the same panel. Drag the handle under it to move it.
  The bar and the settings panel turn towards the eyes while their centres
  stay where you placed them. The ray uses the same pose as the visible quad.
- **CC** cycles text tracks, off and AI captions when available. A matching
  sidecar such as `clip.srt` beside `clip.mp4` is loaded automatically.
  **CC Follow** (default) keeps text in the same part of the headset view
  as you look around. Tap it to switch to **CC Fixed** and pin the text in
  the room. The full remote also has a **Subtitles follow your view** switch.
  In either mode, aim at the text, hold the trigger and move the controller,
  then release. The new position in the view or room persists across cues.
  Recenter to restore the initial position. Both eyes see intact text in
  SBS, top-bottom and spherical video. Bitmap subtitles and ASS styling
  are not rendered by this text layer.
- **AI** toggles the app's shared local subtitle preference. Both players
  feed media time, speed and the selected audio stream to the app's existing
  subtitle session through a loopback bridge. It returns changed cues only,
  including the original line in bilingual mode. The desktop session for the
  same source suspends while VR owns it. Squeeze **Grip**
  for subtitle settings, model management, regeneration and SRT export.
- The bar also cycles audio, speed (0.25–2×) and loop. **More** adjusts
  subtitle timing in 250 ms steps, text size and a sleep timer. **Filters**
  offers brightness, contrast, saturation and snapshots to Pictures.
  Opening the headset from the Windows player carries over position, volume,
  mute, speed, looping, selected audio ID and the three filter levels.
  Returning to that player restores the last reported media time.
- **Grip → Video player** returns to the original player.
  For a local file opened directly in VR this opens the full Windows player
  at the current time, including its playlist, clip
  editor and advanced settings. Use **Open in headset** to go immersive again.
- Playback pauses when the headset loses focus (taken off, or the Meta menu is
  open) and resumes when it comes back.

### The whole app in the headset (VR mode button)

The VR button (a VR headset icon) in the window's title bar (next to the status centre) shows
the app's own window on a 2.6 m screen (about 82° wide), 1.5 m ahead, in the
headset, on black surroundings by default (other surroundings in the
menu). Saved settings still at the
old default (2 m) get the new one. While VR mode is on, the button opens a
menu: **Choose surroundings** (only on the file browser screen), **VR
settings** (the surroundings as chips, the file browser screen's size,
distance, height and curve), **Recenter** and **Leave VR mode**. The remote
also changes the surroundings while a video plays. While the headset is still
being waited for, the button cancels VR mode.

**Floating menu in the headset** (`windows/vr_mode/xr_menu.cpp`). The VR
process draws a menu of its own, as a quad layer over every screen, so the
XR settings are at hand without aiming at the title bar:

- Closed, it is a small **VR menu** button floating under the file browser
  screen, below the move bar (about 7° wide, at the screen's distance). Pull
  the trigger on it to open the menu.
- The left controller's menu button (☰) opens and closes it, on the file
  browser screen and while a video plays (also 360°). **Holding ☰ for
  0.6 s recenters** instead. The title-bar menu's **Menu in the headset**
  opens it too (bridge line `menu 1`).
- It opens 0.8 m ahead of where the head faces, 22 cm below eye level, tilted
  to face the eyes, 0.62 m wide (about 42°). A recenter from it re-places it.
- Contents:
  - the ten surroundings as pictures (the picker's preview JPGs, read from
    `data/flutter_assets`); a pull switches at once and the VR process sends
    `env <n>` so the app saves it;
  - **Recenter**, **Curved** (on/off), **Size −/+** and **Distance −/+**
    (×1.1 steps that repeat while the trigger is held), all for the screen
    in front: the file browser screen, or the video screen while a video
    plays; changes go to the app as `screen` lines and are saved;
  - **VR settings** (opens the app's dialog on the file browser screen,
    bridge line `settings`), or **Back to files** while a video plays;
  - **Leave VR mode**.
- While the ray is on the menu or its button, the app gets no pointer,
  clicks, A/X, scroll or seek; the beam ends on the menu. A trigger pull
  away from the open menu, or B/Y, closes it, and that pull is not a click.
- Texts come from the app (`labels` line, sent with the settings on
  `state panel` and again when the language changes), English until then.
  Labels with Chinese characters use Microsoft YaHei UI: GDI+ does not fall
  back to another font. Long translations shrink to three quarters before an
  ellipsis cuts them.
- Drawn with GDI+ into a premultiplied BGRA image only when it changes
  (hover, press, state). The first draw scales the pictures (about 50 ms)
  and is done before the session's frames; later redraws take about 5 ms.
- Self-test, no headset needed: `cb_file_hub.exe --vr --probe-menu 1 [--environment N]
  [--menu-labels <file with a labels line>] --log <file>` writes
  `<file>.menu.bmp`, `<file>.menu-video.bmp` and `<file>.menu-button.bmp`.

**Choose surroundings** in that menu or in VR settings, or a click of either
controller's stick on the file browser screen, fills the app window with the ten
surroundings as large pictures (`LinkVrSurroundingsPicker`), big enough to
aim at in the headset. Pulling the trigger on one switches the surroundings at
once; the picker stays open until **Done** or another stick click, and closes
itself when a video starts or VR mode ends. The stick click reaches the app as
the bridge line `surroundings`.

A quick second trigger pull comes back from the headset as a double-click
on the same spot (`open`). So the app drops `open` while the VR menu is
showing (`LinkVrPanel.suppressOpen`), the picker ignores taps for 0.9 s after
it opens, and VR settings does not close on a tap outside it; otherwise a
double pull on their buttons would close them again or pick a tile.

- The controller is a mouse: aim at the screen and pull the trigger to click,
  or squeeze the grip to right-click (context menus). The trigger of the other
  hand makes that hand the pointer. The thumbstick scrolls up and down.
- A press does not move while the ray shakes: moves under 12 logical pixels
  from the press are held back, so a click does not turn into a drag or a
  selection rectangle. Longer moves drag as usual.
- Typing needs the PC keyboard; there is no keyboard in the headset yet.
- **A/X opens** what the pointer is on: the app double-clicks there (one
  click when "Single-click to open" is on, since a second click would land in
  the folder just opened). The second click comes 80 ms later: double-tap
  recognizers ignore one sooner than 40 ms.
- **Double-click with the trigger.** The app's double-click wants the second
  click within 300 ms and near the first; two trigger pulls are rarely that
  quick, and the ray shakes between them. So the VR process, on the file
  browser screen (not the remote):
  - a second pull within 240 ms of the first click's release, and within 3.5%
    of the window's width of it, is sent at the first click's spot;
  - a later one, up to 700 ms, is not sent: once it is released (within
    350 ms) the app gets `open` at the first click's spot, 340 ms after that
    click, so the first click and the opening clicks cannot pair up. Held
    longer, it is a press after all (the start of a drag);
  - the log shows `double pull after … ms: opening`.

  While the trigger is held, the app ignores ray moves of less than 24 logical
  pixels from the press (`LinkVrPointerTranslator.clickSlop`, about a degree on the
  default screen) and reports the release at the press, so a shaky pull is
  still a click, not a drag or a selection rectangle.
- **Resize handles**: L-shaped brackets sit just outside the corners of the
  file browser screen (in a transparent margin, 5% of its width, of the same
  layer). They brighten when the ray is on one; hold the trigger there and
  drag, and the screen grows or shrinks about its centre so the corner
  follows the ray. The app does not see the ray while a handle is held. This
  scales the picture only; the window's shape stays the desktop window's.
- **Move bar**: a pill centred in the margin under the file browser screen
  (22% of its width; its hit area reaches a little beyond the drawn pill).
  Hold the trigger on it, then pull the controller in to bring the screen
  nearer or push it out to send it away: the distance scales by
  `exp(−2.3 × pulled metres)`, so 30 cm of pull halves it at any distance.
  The screen's height follows where the ray points, keeping the offset from
  the moment it was grabbed. On release the place is sent to the app and
  saved (`move bar: …` in the log).
- **Recenter**: holding the left controller's menu button (☰), or
  **Recenter** in the floating menu, in VR settings and in the remote, puts the screens and the surroundings in front
  of where the head faces now. Only the turn about the vertical axis is
  taken, so the room stays level, and the head's position becomes the new
  origin. It works by re-creating the LOCAL space with that pose
  (`XrPlayer::ApplyRecenter`, at the start of the next frame, before
  anything is located in it). A system recenter (holding the Meta button)
  moves LOCAL itself; the app then drops its own offset
  (`XR_TYPE_EVENT_DATA_REFERENCE_SPACE_CHANGE_PENDING`) so the turn is not
  applied twice. The floor height is located again after either.
- The thumbstick of the other hand (the one that is not pointing) resizes the
  screen (left/right) and moves it nearer or farther (up/down). It works on
  the file browser screen and on the video screen; the sizes are saved. The
  log records each adjustment (`thumbstick moves …`, `handle: …`).
- Opening a video (double-click, or **Play in VR**) plays it in the same VR
  session instead of a desktop window. **Auto** reads filename tags such as
  VR180, 360, SBS, LR, TB, OU and their combined forms. For local files the
  bundled FFmpeg also checks container tags for stereo order and spherical
  projection, with a short timeout. Stream URLs use their display name.
  A VR series name combined with high-resolution 2:1 video suggests 180° SBS.
  When stereo is unspecified the renderer compares small samples across
  the opening half minute, allowing horizontal disparity between eyes and
  skipping dark intros. A wide mono frame alone is ambiguous.
  The projection and packing buttons display both icons and labels.
  Manual selections in the launcher, remote, playback bar or stick take
  precedence over detection on reopening the same file. The last 64 file
  choices are kept locally with hashed source identifiers. **Previous**
  offers the latest choice for a new file. Choose **Auto** in **Play in VR**
  to clear the override for the current file. Y returns to the app.
- Y on the app screen ends VR mode. B closes the foremost menu or page,
  then goes back through the active tab's folder history. It stops at the root.

**Screens, video modes and surroundings.**

- *Surroundings* (`windows/vr_mode/environment.cpp`, `scene_textures.cpp`),
  ten of them, in this order (the bridge and `--environment` use the number,
  saved settings the name). The default is pure black:

  | # | Name (enum) | Scene |
  | --- | --- | --- |
  | 0 | Black (`none`) | pure black, only the controller ray |
  | 1 | Cinema | a private theatre with one lounge chair, the viewer's own |
  | 2 | Starry night (`space`) | the Milky Way above a rocky desert |
  | 3 | Sunset lake (`sunset`) | a jetty on a lake, photo sky |
  | 4 | Loft (`studio`) | a room with a brick wall and a window |
  | 5 | Snowy lake (`aurora`) | northern lights over snow |
  | 6 | Night city (`city`) | a terrace, photo skyline |
  | 7 | Beach | a sheltered cove with soft sunlight and blue-green water |
  | 8 | Light | a bright, plain floor |
  | 9 | Passthrough | the real room, from the headset's cameras |

  - One fragment shader per eye draws the surroundings at the runtime's
    recommended eye size, capped by its swapchain limits (`xr_frame.cpp`).
    Video and app screens have separate layers. Starry night and Beach use
    16384 × 8192 photos, Night city uses a 16384 × 4096 sky above the 3D
    terrace and river, and the sunset lake and loft use 8192 × 2048 skies.
    Cinema uses 8192 × 4096 room textures and 8192 × 2048 lower-hemisphere
    textures for the seat and its depth. Each texture is capped at the GPU limit.
    The VR log reports panorama size and per-eye render size separately.
  - *Passthrough* (`passthrough.cpp`) is not drawn: the runtime shows its
    cameras through an `XR_FB_passthrough` layer behind everything, and the
    surroundings' own layer is transparent over it but for the controller ray.
    The cameras run only while it shows (not behind a 360° video). Over Link
    the runtime offers it only with passthrough over Link turned on in the
    Meta Horizon Link app (Settings > Developer; older versions: Beta).
    Without it the background is black, the VR process sends `passthrough 0`,
    and the pickers say why. The log has `passthrough: supported` / `on` /
    `off`. The standalone Quest player has no surroundings.
  - Scenes 2 to 8 use CC0 photos and materials from [Poly Haven](https://polyhaven.com).
    [Rogland Clear Night](https://polyhaven.com/a/rogland_clear_night) and
    [Secluded Beach](https://polyhaven.com/a/secluded_beach) are static 360°
    panoramas. The shader projects nearby ground onto the floor for stereo
    and small head movements. Distant objects have no individual depth.
    [Shanghai Bund](https://polyhaven.com/a/shanghai_bund) supplies the skyline
    and reflections. The shader sharpens the skyline separately from the water.
  - `just fetch-vr-textures` verifies the pinned files and converts the three
    16K HDRs (about 1.2 GB download in total) to JPEG with Windows PowerShell.
    Use `CB_VR_HDR_DIR` for an existing directory of original `*_16k.hdr` files.
    The converted textures are cached in `windows/vr_textures/` (ignored by Git)
    and installed into `data/vr_textures/`. A full 16K panorama needs about
    683 MiB of GPU memory with mipmaps. Only the selected scene is loaded.
  - *The cinema* is lit beforehand: Blender traces its light (soft shadows,
    bounces, reflections) as seen from the eyes, and the shader looks each ray
    up in those pictures (`windows/vr_mode/cinema/`, tracked in Git). There are
    two sets, lit by the room's lamps and by the screen; the second is added by
    how bright the screen is. The room and the chair are separate layers, and
    the chair has a depth picture, so both eyes and a leaning head see them in
    depth (a lean of up to 0.6 m; farther away hidden parts would show). To
    change the theatre, edit `scripts/vr_cinema/bake_cinema.py` and run
    `bake_cinema.sh` there (needs Blender 5 and an OptiX GPU).
  - In the cinema a screen is shown on the theatre's own screen, 6.5 m away, and
    scaled by the same factor (same share of the view); one too big for the
    frame (10.2 x 5.96 m), by its own aspect ratio, is shrunk to it (`Staged`,
    `layout.h`). The saved placement does not change. The floor is 1.2 m below
    the eyes there, where the chair puts it, not at the real floor.
  - A WIC worker decodes the selected scene in strips of up to 16 MiB.
    One strip can be ready for upload while the worker fills the next.
    Both eyes switch together after the final upload. The surroundings stay
    black during loading. A 360° video releases the hidden scene textures.
    Black and passthrough skip the background draw when no ray is visible.
  - New surroundings go at the end of the list, in `layout.h`,
    `LinkVrEnvironment`, `kScenes` in `scene_textures.cpp`, the shader, the
    labels and icons in `link_vr_controls.dart`, and the five localization
    files; then run `scripts/make_vr_surroundings_previews.ps1` to render the
    picker's preview pictures (`assets/images/vr_surroundings/<name>.jpg`;
    passthrough gets a drawing).
    360° video hides them; 180° video shows them behind its back half.
- *Screen size and place*: width 0.6–14 m, distance 0.6–12 m, height ±3 m
  (sliders up to ±1.5 m), flat or curved. A flat screen above or below eye
  level turns to face the eyes only when it is near (fully up to 1 m, less up
  to 2.5 m); farther ones hang upright, like a TV on a wall
  (`ScreenTiltShare`, `layout.h`). Until 2026-12-14 every flat screen turned
  fully: a big screen raised 1 m at 7 m leaned back 9° and looked skewed
  against the surroundings' walls. Curved screens use
  `XR_KHR_composition_layer_cylinder` when the runtime has it, else they stay
  flat. The app window's screen and the video screen are set separately.
- *Video modes*: shape flat / 180° / 360°; 3D off / side by side / top-bottom;
  swap eyes; for flat 3D the frame packing (auto / half / full); for flat
  video the aspect ratio (auto, 16:9, 4:3, 21:9, 2.35:1, 1:1).
- *Remote*: while a video plays in the headset, the app window shows a remote
  (`LinkVrRemoteScreen`): seek bar, play/pause, ±10 s, the video modes, the
  video screen's size and place, the surroundings and **Back to files**.
  Squeeze either grip to toggle this full remote in front of you. Pulling
  the trigger away from the remote also closes it.
- Settings are saved in the `link_vr_settings` preference (JSON) and sent to
  the VR process when it reports `state panel` or starts directly in
  `state video`. Both paths restore the saved video screen and surroundings.
- Self-test of the surroundings, no headset needed: `cb_file_hub.exe --vr
  --probe-scene <0-9> --log <file>` loads the scene's pictures
  (from the exe's `data/vr_textures`, so install first) and renders it ahead,
  behind, below, to the side and as behind the app's screen into
  `<file>.scene<N>[.back|.down|.side|.panel].bmp`, and logs the load time and
  the GPU time of one 1600×1128 eye. `--scene-shader <file.frag>` draws a fragment shader
  from a file instead of the built-in one, to work on scenes without
  rebuilding. Measured (RTX 5070 Ti, 2026-12-15): pictures loaded in
  up to 0.2 s, 0.1 to 0.3 ms per eye.

| Button | File browser screen | Video |
| --- | --- | --- |
| Trigger | click, drag a corner to resize or use the move bar | show the bar, select a control or drag the timeline or lower handle |
| Grip | right-click | toggle full remote |
| Pointer hand's stick | scroll | left/right seek 10 s, up/down volume, scroll over the remote |
| Other hand's stick | resize, nearer/farther | resize, nearer/farther |
| A / X | open what the pointer is on | play/pause |
| B | back one page or folder, stop at root | back one level, then return from video |
| Y | leave VR mode | return to app |
| Stick click | open/close the surroundings picker | next 3D layout |
| Menu (☰, left) | open/close the floating menu; hold 0.6 s: recenter | open/close the floating menu; hold 0.6 s: recenter |

- The desktop window must stay open and not minimized: the headset shows a
  live capture of it.
- Self-test, no headset needed: `cb_file_hub.exe --vr --window <HWND>
  --probe-video 2 --log <file>` captures the window for 2 s, logs the size
  and the capture path (GPU interop or CPU copy), and saves the picture as
  `<file>.capture.bmp`.

**Link PC-VR store.** `just windows-link` builds and checks the store package,
which the store starts with a bare `--vr` (next paragraph). See
[store/link-pcvr](../../store/link-pcvr/README.md).

**Started from Link's app list.** Meta Horizon Link remembers the command
line of an OpenXR app that ran once, lists it (as CB File Hub, under
unknown sources), and runs that command line again when it is picked there.
Those arguments are stale by then: an old video, or a window and bridge that
are gone. So `--vr` runs as given only when the app started it, which it marks
with the `CB_FILE_HUB_VR_FROM_APP` environment variable. Any other `--vr` start
plays nothing and opens the whole app in the headset instead:

- a running window of the same exe gets a `WM_COPYDATA` message
  (`kEnterVrMessage`, `windows/runner/torrent_launch.cpp`) and turns VR mode
  on, as if its VR button were clicked;
- with no such window, the app starts with `--enter-vr` and turns VR mode on
  once the button is built.

The match is on the exe path: Link's entry points at the exe that first ran
in VR, so a Debug app does not take a start meant for the Release exe.
Checked (2026-12-13): a Link-style start of the release exe with an old
`--vr --source` command line opened the app, which started VR mode with
`--window … --bridge …` instead of playing the video. With the release app
already open, the same start exited 0 within 120 ms and the open window
started VR mode.

The log (`%TEMP%\cb_file_hub_vr.log`) can be read while VR mode runs; the
previous run's log is kept as `cb_file_hub_vr.log.prev`. Not checked yet: Link
showing that session after the process it launched has handed off.

How it works:

- The app opens a loopback server socket on a random port and starts
  `cb_file_hub.exe --vr --window <HWND> --bridge <port> --token <random>`.
  The VR process connects and sends `hello <token>`; other connections are
  dropped. The protocol is described in `windows/vr_mode/bridge.h`.
- Direct playback adds `--source` and the playback arguments to that command.
  It opens the video immediately after connecting and ends the VR session on
  Stop. The remote can open in a separate player window without a tab bar.
  If window capture fails, the video-only fallback retains the native bar
  and subtitles but has no captured settings panel.
- `window_capture.cpp` captures the window with Windows.Graphics.Capture,
  without the yellow border. Frames reach OpenGL through `WGL_NV_DX_interop2`,
  or through a CPU copy when the driver lacks it. Windows sends a frame only
  when the window changes, so an idle window costs almost nothing.
- `xr_panel.cpp` draws the frame and the cursor into a quad layer and casts
  the controller's aim ray onto it.
- The VR process sends `pointer move/down/up/leave` and `scroll` lines in
  physical client pixels. `LinkVrPanel` (`lib/services/quest/link_vr_panel.dart`)
  turns them into Flutter mouse events for a device of its own and feeds them
  to `GestureBinding.handlePointerEvent`. Posting Win32 mouse messages to the
  Flutter view did not click, so it is not used.
- While VR mode is on, `VideoPlaybackLauncher.open` and `showForLink` send a
  `play` line to the same process instead of opening a window or a new
  process. Until the headset is found, they open as usual.

Checked (2026-12-13), without a headset (Link was running, no headset
connected):

- The capture self-test in the release exe captured the running app window:
  GPU interop, 2560x1392, correct picture, client area mapped to (0,0)-(2560,1392).
- With a stand-in bridge, the VR process connects, sends `hello` and
  `state waiting`, gives up with code 3 when no headset comes, and exits at
  once with code 0 when the app closes the socket.
- A widget test feeds translated lines through the gesture binding: a click
  taps a `GestureDetector` and `scroll` scrolls a `ListView`.

Checked (2026-12-13), without a headset: the release build compiles; the
scene probe renders all nine surroundings; widget tests lay out the remote at
800x600 and 1600x900 in every mode, and the line formats (`mode`, `screen`,
`env`, `video`) are unit-tested. Widget tests (2026-12-14) lay out the
surroundings picker at 800x600 and 1600x900, pick a tile, toggle it and close
it when a video starts.

Not verified yet (needs the headset):

- passthrough over Link in a real headset;
- the surroundings in the headset: scale, floor height, comfort, frame rate;
- resizing and moving with the other hand's stick, and curved screens;
- the video modes (swap eyes, half/full 3D, aspect ratio, 180° with the room
  behind it) and the remote panel under the video;
- the session, the screen and the cursor in the headset;
- pointer accuracy (`ToClient` against Flutter's view origin);
- scroll speed and direction with the thumbstick;
- capture while the window is behind other windows;
- the CPU-copy capture path (only GPU interop ran);
- the grip as right-click;
- the whole flow started from the title-bar button.

**When it is offered** (`LinkVrPlayer.available`):

- `openxr_loader.dll` is next to the app exe, which means the build includes
  VR mode;
- an OpenXR runtime is registered: the `HKLM\SOFTWARE\Khronos\OpenXR\1`
  `ActiveRuntime` value, or the `XR_RUNTIME_JSON` environment variable.

**Sources:** the context menu offers local files. The video player also passes
its streaming URL (SMB/FTP/WebDAV), since the desktop window and its HTTP
server keep running. Streaming URLs in VR mode are **untested**: the stream may
end with the player that opened it.

**Sound:** VR mode sends sound to the device the Link runtime reports. That is
the device Meta Horizon Link uses for VR audio, which may be the PC's speakers.
To hear sound in the headset, choose the Oculus Virtual Audio Device in Link's
audio settings, or make it the Windows default while in Link. On the test PC,
the runtime reported the Windows default (FxSound), so sound played on the PC.

**How it works:**

- `runner/main.cpp` calls `cbvr::TryRunVrMode` before any Flutter set-up.
  With `--vr`, the process never starts the Flutter UI.
- VR mode creates a desktop OpenGL (WGL) context and gives it to both libmpv
  (render API) and the OpenXR runtime (`XR_KHR_opengl_enable`). Decoding uses
  `nvdec,auto-copy` on NVIDIA and `auto-copy` elsewhere. The log reports
  the active decoder. Playback state comes from mpv property events.
- The mpv texture is sized for the actual per-eye swapchain limits, including
  stereo and VR180 padding. Only new frames or layout changes require copies.
  Window capture is skipped when the full remote is hidden. The playback bar
  uses a separate quad and is redrawn only when its displayed values change.
- For a local decoder check, add `--probe-video 5 --probe-max-image 4096`
  to a video command to emulate Link's 4096-pixel limit per axis. Omit
  `--probe-max-image` for full resolution. Neither measures Link latency.
  The menu probe also saves a `.video-bar.bmp` preview.
- Flat video uses a quad layer. 180° and 360° video use
  `XR_KHR_composition_layer_equirect`. The Link runtime (Oculus 1.210) has no
  `equirect2`, so 180° video is padded to a full 2:1 image whose sides are
  transparent, and the surroundings show through them.
- Sound goes to the device the Link runtime reports
  (`XR_OCULUS_audio_device_guid`), if libmpv lists it; otherwise to the
  Windows default.
- libmpv is the app's own `libmpv-2.dll`, loaded at run time.
- The OpenXR loader (Khronos, Apache-2.0) is downloaded at CMake configure
  time with a pinned SHA-256. It is delay-loaded by the exe, so a normal start
  never loads it, and installed next to the app. If the download fails, VR mode
  is left out and the app still builds.

**Exit codes** (shown as messages in the app):

| Code | Meaning |
| --- | --- |
| 0 | ended normally |
| 2 | no OpenXR runtime or loader, or the runtime lacks OpenGL |
| 3 | no headset within the wait time |
| 4 | libmpv missing, or the video failed to open |
| 5 | OpenGL or swapchain set-up failed |
| 6 | bad arguments |

**Log:** `%TEMP%\cb_file_hub_vr.log`, rewritten on each run.

**Runtimes without OpenGL (D3D11 path).** Meta XR Simulator, for one, has no
`XR_KHR_opengl_enable`. When the runtime lacks it but has `XR_KHR_D3D11_enable`,
VR mode creates a D3D11 device on the runtime's adapter. Everything is still
drawn with OpenGL:

- GL draws into a texture of our own, shared through `WGL_NV_DX_interop2`.
- On release, that texture is copied into the runtime's image (`CopyResource`).
  The runtime's images may be typeless, which interop does not share reliably.
- The layers carry `XR_COMPOSITION_LAYER_IMAGE_LAYOUT_VERTICAL_FLIP_BIT_FB`,
  since D3D images are top-down.
- Before the session, the process loads `System32\vulkan-1.dll`. The simulator
  composites with Vulkan and loads `vulkan-1.dll` by name, which would
  otherwise find the dev-build loader next to the app (from the
  WebGPU/LiteRT plugins). That loader crashes in the NVIDIA driver during
  `xrCreateSession`.

The log line `graphics: OpenGL` or `graphics: D3D11 + WGL_NV_DX_interop2`
says which path ran. A runtime that has OpenGL (Link) always takes the
OpenGL path. To force the D3D11 path for a test, set `CB_VR_GRAPHICS=d3d11`.

**Without a headset: Meta XR Simulator.** `just run-xrsim`:

1. Finds the simulator, under `Program Files` on C: or D:, or in `XRSIM_DIR`.
2. Starts it if it is not running.
3. Runs the app (`scripts/run_xrsim.sh`, `flutter run` with
   `--dart-entrypoint-args=--enter-vr`) with `XR_RUNTIME_JSON` pointing at
   it.

VR mode turns on at start, so the whole app shows in the simulator window. The
VR button then opens its menu, and **Play in VR** plays there.

In the simulator window (it needs keyboard focus), the default keys from
`%APPDATA%\MetaXR\MetaXrSimulator\keybindings.json`: **T** trigger (click),
**U** grip (right-click), **I** stick click (surroundings picker), **B** A/X,
**N** B/Y (right B goes back, left Y stops), **M** menu (hold to recenter), arrow keys turn the head
(taken from that file, not tried: keys posted to the window are ignored).
The simulator's own **Choose environment** changes its room, not the app's
surroundings. The desktop window works too: the headset shows a live capture
of it, so its VR button → **Choose surroundings** can be clicked with
the mouse.

**Starting the simulator can take over the system OpenXR runtime.** Its "XR
Simulator runtime enabled" switch (at the top of its window) sets the `HKLM`
`ActiveRuntime` to the simulator, and it was on after the first launch. Every
OpenXR app then goes to the simulator, including Link use with no
`XR_RUNTIME_JSON`. Switch it off, or set Meta Horizon Link back as the active
OpenXR runtime in Link's settings, before using Link. Simulator 207.1 needs Windows App
Runtime 1.5. If it does not start, run `WindowsAppRuntime\install.bat` in its
folder.

Verified (2026-12-14, Meta XR Simulator 207.1, RTX 5070 Ti):

- Video mode (flat and 360°) and the whole app in VR reach the focused state.
- The surroundings, flat video and the file browser screen are upright, with
  correct colours (sRGB swapchain `0x1d`).
- 360° video looked upright. It was checked with an ordinary clip, so a
  left-right mirror of the sphere was not checked.
- The Link runtime still selects OpenGL.

Link with the headset was **not** re-run after this change.

Floating menu, checked (2026-12-14) without a headset:

- `--probe-menu` pictures in English, Vietnamese and Chinese: every text
  fits; icons, pictures and the curved switch draw as intended.
- In Meta XR Simulator 207.1 (D3D11 path), with a stand-in bridge: the
  session reached FOCUSED, the closed button and the open menu were
  submitted for 35 s with no `xrEndFrame` error, and `labels`, `env`,
  `screen` and `menu 0|1` lines were applied. The simulator's view could not
  be captured (PrintWindow returned a stale frame), so how it looks there
  was not seen.
- Widget tests: the labels' order, `env` and `settings` lines from the
  headset, and one VR settings dialog however many tab bars hear it.

Not verified yet (needs the headset or the simulator's controls): aiming at
the menu, hover and press looks, size/distance repeat, the menu over a
360° video (no beam is drawn there: the beam is part of the surroundings),
and holding ☰ to recenter.

**Self-test, no headset needed:** `cb_file_hub.exe --vr --source <video>
--probe-video 3` decodes for 3 s and checks that the frame is not black.

**Files:**

| File | Role |
| --- | --- |
| `windows/vr_mode/` | VR mode: `vr_mode.cpp` (entry, window, loop), `xr_session.cpp` / `xr_frame.cpp` (OpenXR), `mpv_video.cpp` (libmpv), `gl_context.cpp` (WGL) |
| `windows/vr_mode/CMakeLists.txt` | loader download, static library linked into the app exe, install rules |
| `windows/runner/main.cpp` | `--vr` dispatch |
| `lib/services/quest/link_vr_player.dart` | detection, arguments, launch, exit codes |
| `lib/ui/components/video/quest_vr_launch_dialog.dart` | `showForLink` |
| `windows/vr_mode/window_capture.cpp`, `xr_panel.cpp`, `bridge.cpp` | VR mode button: window capture, the screen and pointer ray, the socket to the app |
| `lib/services/quest/link_vr_panel.dart` | VR mode button: starts the process, bridge, pointer events |
| `lib/ui/components/common/link_vr_mode_button.dart` | the title-bar button |
| `windows/vr_mode/environment.cpp`, `scene_textures.cpp`, `layout.h`, `xr_math.h` | surroundings shader and picture loading, screen and mode settings, screen poses and hit tests |
| `scripts/fetch_vr_textures.sh` | downloads the surroundings' materials and skies (Poly Haven, CC0) |
| `scripts/vr_cinema/` | renders the cinema's pictures in Blender |
| `windows/vr_mode/xr_menu.cpp` | the floating menu: GDI+ drawing, layout, labels (`XrPlayer::AddOverlay` in `xr_panel.cpp` shows it) |
| `lib/services/quest/link_vr_settings.dart` | surroundings, screens, video modes, status lines |
| `lib/ui/components/common/link_vr_controls.dart` | VR settings dialog and the remote |

**Verified (2026-12-13), Quest 3 over Link, RTX 5070 Ti:**

- `flutter build windows --release` builds. `openxr_loader.dll` and
  `licenses/openxr/LICENSE` sit next to the app, and `dumpbin /imports` lists
  the loader as a delay-load import.
- `cb_file_hub.exe --vr … --probe-video 3` from the release folder decodes
  1080p frames (not black).
- The Link runtime is detected from Dart.
- `cb_file_hub.exe --vr` from the release folder found the headset. The
  session went through READY to FOCUSED and showed a 1080p file on a quad,
  with no `xrEndFrame` errors in the log. This also exercised the delay-loaded
  OpenXR loader.

**Not yet verified:** what the picture looks like. Check these on the first
run:

- the picture is upright (otherwise set `kFlipVertical` in `xr_frame.cpp`);
- 180°/360° video is centred straight ahead and not mirrored;
- colours are not washed out (the sRGB swapchain).

## Phases and acceptance criteria

| Phase | Scope | Done when |
| --- | --- | --- |
| 0 | Spike: current APK sideloaded, failures listed | List exists (needs device) |
| 1 | Quest build switch, manifest overlay, GMS/update/PiP gating, `QuestPlatform` | `just android-quest` builds; manifest check passes; standard APK/AAB names unchanged |
| 2 | Panel UX: tablet layout on the default panel, launch sheet, localized strings | Browse, select, rename, copy/move and the context menu all work by controller and by hand (needs device) |
| 3 | VR player: OpenXR activity, equirect 180/360, flat SBS/TB, controller map, return to panel | Builds; plays local 180/360/3D files on Quest 3 (needs device) |
| 4 | Store: listing, VR screenshots, permission justifications, release channel. Kit: [store/horizon/README.md](../../store/horizon/README.md), `just android-quest-upload` | Build passes upload checks and review |
| Later | SMB/FTP in VR (stream inside the `:vr` process), HUD (time and seek bar), cooperative mode (panel over immersive) | — |

## Status (2026-12-12)

Phases 1–3 are implemented and **build**, but they have **not been run on a
Quest**.

What was checked, and how:

- The `CB_QUEST=true` debug APK and the release APK
  (`CBFileHub-quest-1.1.38.apk`, target 34) both build.
- The release APK contains `libcb_vr_player.so` (with its JNI exports) and
  `libopenxr_loader.so`.
- After R8, the release APK keeps `VrVideoActivity` with all `onXr*` callbacks
  and `native*` methods, thanks to the keep rule in `proguard-rules.pro`.
- The release APK's native libraries pass the 16 KB page-size check.
- The merged Quest release manifest passes `check_quest_manifest.mjs`.
- The standard release manifest is unchanged: target 36, phone permissions,
  PiP enabled.
- Dart tests pass: `test/services/quest/quest_platform_test.dart`, plus the
  app-update, video player and backup suites.

Still open:

- Everything in the checklist below, on a device.
- Phase 0.
- Phase 4 (Store listing and submission).

## Device verification checklist

These items cannot be verified without a Quest 3. Check each one on the first
device run.

- [ ] Panel opens at 1024×640 dp and uses the tabbed tablet layout.
- [ ] All-files access (`MANAGE_EXTERNAL_STORAGE`) settings screen opens and is granted.
- [ ] `media_kit` (libmpv) plays local video in the panel; Media3 plays in the VR player.
- [ ] SMB browse and in-panel streaming work.
- [ ] The local AI runtime (llama-server) starts within the memory budget.
- [ ] Google Drive sign-in through the loopback flow completes in the Horizon browser.
- [ ] VR player launches immersive (not as a black rectangle inside the panel).
- [ ] **Equirect orientation:** the video centre is straight ahead, not behind.
      If it is rotated, change `kEquirectYawOffset` in
      `android/app/src/main/cpp/vr/vr_player.cpp`. If it is mirrored or upside
      down, composition layers cannot flip it, and the surface would need a GL
      copy pass.
- [ ] **Surface swapchain validity:** `xrEndFrame` does not return
      `XR_ERROR_VALIDATION_FAILURE`. The surface swapchain is created with
      `faceCount = 0`, as the surface extension requires, while equirect2 asks
      for 1. If this is the cause, try `faceCount = 1` first.
- [ ] Stereo eyes are not swapped (SBS left half = left eye; TB top = left eye).
- [ ] B/Y exit returns to the panel and restores the tabs.
- [ ] Merged manifest passes the store upload check, and the Store accepts
      `metavr:uses-metavr-sdk`.

## Sources

- Meta, [Hybrid apps overview](https://developers.meta.com/horizon/documentation/spatial-sdk/hybrid-apps-overview)
- Meta, [Manifest specification for release](https://developers.meta.com/horizon/resources/publish-mobile-manifest/)
- Meta, [Prohibited permissions](https://developers.meta.com/vr/resources/permissions-prohibited/)
- Meta, [Port an existing Android app](https://developers.meta.com/vr/documentation/android-apps/port-an-existing-app)
- Khronos, [xrCreateSwapchainAndroidSurfaceKHR](https://registry.khronos.org/OpenXR/specs/1.1/man/html/xrCreateSwapchainAndroidSurfaceKHR.html),
  [XrCompositionLayerEquirect2KHR](https://registry.khronos.org/OpenXR/specs/1.1/man/html/XrCompositionLayerEquirect2KHR.html),
  [XrCompositionLayerEquirectKHR](https://registry.khronos.org/OpenXR/specs/1.1/man/html/XrCompositionLayerEquirectKHR.html),
  [XR_KHR_opengl_enable](https://registry.khronos.org/OpenXR/specs/1.1/man/html/XR_KHR_opengl_enable.html)
- Khronos, [OpenXR-SDK-Source releases](https://github.com/KhronosGroup/OpenXR-SDK-Source/releases) (Windows loader)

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
  - This avoids a GL renderer and copies, and gives the best video quality the
    compositor offers.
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
Meta Horizon Link therefore see CB File Hub. Layouts, the launch sheet and the
controller buttons are the same as on Quest. You browse files in the desktop
window, which you can see through Link's Desktop view.

**Use:**

- Right-click a local video › **Play in VR**, or open the video player's VR
  mode › **Open in headset**.
- A small "CB File Hub" window on the desktop shows the state. It waits up to
  3 minutes for the headset, then plays.
- From the keyboard: Space pauses, ←/→ seek, Esc stops.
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
  session instead of a desktop window. The layout comes from the file name, or
  from the launch sheet for **Play in VR**. B/Y goes back to the app screen.
- B/Y on the app screen ends VR mode.

**Screens, video modes and surroundings.**

- *Surroundings* (`windows/vr_mode/environment.cpp`, `scene_textures.cpp`),
  ten of them, in this order (the bridge and `--environment` use the number,
  saved settings the name). The default is pure black:

  | # | Name (enum) | Scene |
  | --- | --- | --- |
  | 0 | Black (`none`) | pure black, only the controller ray |
  | 1 | Cinema | a private theatre with one lounge chair, the viewer's own |
  | 2 | Starry night (`space`) | the Moon's ground, a ringed planet |
  | 3 | Sunset lake (`sunset`) | a jetty on a lake, photo sky |
  | 4 | Loft (`studio`) | a room with a brick wall and a window |
  | 5 | Snowy lake (`aurora`) | northern lights over snow |
  | 6 | Night city (`city`) | a terrace, photo skyline |
  | 7 | Beach | sand and sea, photo sky |
  | 8 | Light | a bright, plain floor |
  | 9 | Passthrough | the real room, from the headset's cameras |

  - One fragment shader per eye draws them into a projection layer behind every
    screen, at 0.6 of the runtime's recommended size (`kSceneScale`,
    `xr_frame.cpp`): they are a backdrop, and the screens are layers of their
    own that stay sharp.
  - *Passthrough* (`passthrough.cpp`) is not drawn: the runtime shows its
    cameras through an `XR_FB_passthrough` layer behind everything, and the
    surroundings' own layer is transparent over it but for the controller ray.
    The cameras run only while it shows (not behind a 360° video). Over Link
    the runtime offers it only with passthrough over Link turned on in the
    Meta Horizon Link app (Settings > Developer; older versions: Beta).
    Without it the background is black, the VR process sends `passthrough 0`,
    and the pickers say why. The log has `passthrough: supported` / `on` /
    `off`. The standalone Quest player has no surroundings.
  - 2 to 8 are planes and spheres in the shader with photographed materials and
    skies from [Poly Haven](https://polyhaven.com), CC0 (free in a paid app, no
    credit needed). `just fetch-vr-textures` downloads them (not in git) into
    `windows/vr_textures/`; the CMake install step copies them to
    `data/vr_textures/`.
  - *The cinema* is lit beforehand: Blender traces its light (soft shadows,
    bounces, reflections) as seen from the eyes, and the shader looks each ray
    up in those pictures (`windows/vr_mode/cinema/`, 3.6 MB, in git). There are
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
  - Only the chosen scene's pictures are in memory. A switch decodes them with
    WIC on a worker thread and uploads them over a few frames; the surroundings
    are black meanwhile.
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
  video screen's size and place, the surroundings and **Back to files**. Pull
  the trigger away from it to show or hide it under the video.
- Settings are saved in the `link_vr_settings` preference (JSON) and sent to
  the VR process each time it reports `state panel` (it reads no lines while
  it waits for the headset). **Play in VR** with VR mode off passes the saved
  surroundings as `--environment`; its screen keeps the default size.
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
| Trigger | click; makes that hand the pointer; on a corner handle: drag to resize; on the move bar: pull/push to move nearer/farther, point to raise/lower | on the remote: click; elsewhere: show/hide the remote |
| Grip | right-click | right-click on the remote |
| Pointer hand's stick | scroll | left/right seek 10 s |
| Other hand's stick | resize, nearer/farther | resize, nearer/farther |
| A / X | open what the pointer is on | play/pause |
| B / Y | leave VR mode | back to files |
| Stick click | open/close the surroundings picker | next 3D layout |
| Menu (☰, left) | open/close the floating menu; hold 0.6 s: recenter | open/close the floating menu; hold 0.6 s: recenter |

- The desktop window must stay open and not minimized: the headset shows a
  live capture of it.
- Self-test, no headset needed: `cb_file_hub.exe --vr --window <HWND>
  --probe-video 2 --log <file>` captures the window for 2 s, logs the size
  and the capture path (GPU interop or CPU copy), and saves the picture as
  `<file>.capture.bmp`.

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
  `hwdec=auto-copy`, and render calls never block.
- Each new frame is drawn into a texture, then blitted into one swapchain per
  eye.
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
**N** B/Y (leaves VR mode), **M** menu (floating menu; held: recenter), arrow keys turn the head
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

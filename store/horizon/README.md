# Meta Horizon Store submission kit (Quest 3 / 3S)

This kit covers what is needed to submit the Quest build described in
[docs/features/13-meta-quest.md](../../docs/features/13-meta-quest.md).

- The Windows build goes to the Link PC-VR store as a separate app: see
  [store/link-pcvr](../link-pcvr/README.md).
- Nothing here uploads by itself.
- The upload recipe needs the app's own credentials and an explicit run.

## 1. Build and self-check

```bash
just android-quest   # JDK 21+; produces build/app/outputs/flutter-apk/CBFileHub-quest-<version>.apk
```

- The recipe fails if the merged manifest breaks the Store's automatic checks:
  - prohibited permissions;
  - `installLocation`;
  - `supportedDevices`;
  - SDK levels;
  - headtracking;
  - `excludeFromRecents`;
  - panel `<layout>`.
- Run the device checklist in the feature doc before promoting past a test
  channel.

## 2. Upload

Uploads use Meta's Platform Command Line Utility, `ovr-platform-util`:

- Windows download: <https://developers.meta.com/vr/downloads/package/platform-utils-cli-pc/>
- Reference: <https://developers.meta.com/horizon/resources/publish-reference-platform-command-line-utility/>

Put the tool on `PATH` and set these variables in the shell. Never commit them.

| Variable | Where it comes from |
| --- | --- |
| `META_APP_ID` | Developer Dashboard → your app → Development → API |
| `META_APP_SECRET` | Same page. Alternatively set `META_TOKEN`, a user token from Account settings → "Get Oculus platform utility token". |
| `META_AGE_GROUP` | `TEENS_AND_ADULTS`, `MIXED_AGES` or `CHILDREN`. If unset, Meta stores the upload as a **draft**. Choosing a value is a policy decision for the publisher. |

```bash
just android-quest-upload            # channel alpha
just android-quest-upload beta       # any release channel; "store" = production
```

- Start with `alpha`.
- Promote with `ovr-platform-util set-release-channel-build` only after the
  device checklist passes.

## 3. Permission justifications

Every permission below is in the merged Quest manifest. None is on Meta's
prohibited list. `READ_PHONE_STATE` and `REQUEST_INSTALL_PACKAGES` are removed
in the Quest build.

| Permission | Why the app requests it |
| --- | --- |
| `MANAGE_EXTERNAL_STORAGE` | A file manager: browse, copy, move, rename and delete files in any folder the user picks, not only media collections. |
| `READ_MEDIA_VIDEO`, `READ_MEDIA_IMAGES`, `READ_MEDIA_AUDIO`, `READ_MEDIA_VISUAL_USER_SELECTED`, `ACCESS_MEDIA_LOCATION` | The gallery and video library, and photo location details shown in file properties. |
| `READ_EXTERNAL_STORAGE`, `WRITE_EXTERNAL_STORAGE` (max SDK 32) | Older-Android equivalent of the above. Not used on Horizon OS (min SDK 32). |
| `INTERNET`, `ACCESS_NETWORK_STATE`, `ACCESS_WIFI_STATE`, `CHANGE_NETWORK_STATE`, `CHANGE_WIFI_STATE` | Network shares (SMB, FTP, WebDAV), SSH, cloud backup, torrents, and an optional local AI server on the device. |
| `POST_NOTIFICATIONS`, `FOREGROUND_SERVICE`, `WAKE_LOCK` | Progress notifications for long copies, downloads and torrents that continue while the panel is in the background. |
| `RECEIVE_BOOT_COMPLETED` | Added by `androidx.work:work-runtime`, which WorkManager uses to reschedule pending background work after a restart. |
| `USE_BIOMETRIC`, `USE_FINGERPRINT` | Added by `androidx.biometric:biometric` (pulled in by secure storage). Tokens are kept in the system keystore. |
| `com.oculus.permission.HAND_TRACKING` | Hand-tracking controls (pinch to play or pause) in the immersive video player. |
| `org.khronos.openxr.permission.OPENXR`, `OPENXR_SYSTEM` | The OpenXR loader for the immersive 180°/360°/3D video player. |

The library sources were taken from the manifest-merger blame report. If the
features behind the two library-added rows are not used on Quest, remove them
in `android/app/src/quest/AndroidManifest.xml` with `tools:node="remove"`.

## 4. Listing copy (draft, needs publisher review)

**Name:** CB File Hub

**Short description (en):** File manager for Quest: browse local and network
files, and play 180°, 360° and 3D videos in VR.

**Short description (vi):** Trình quản lý tệp cho Quest: duyệt tệp trên kính và
trên mạng, xem video 180°, 360° và 3D trong VR.

**Description (en):**

> CB File Hub brings a full file manager to Meta Quest. Work in tabs, sort and
> tag files, browse photo and video libraries, and connect to SMB, FTP, WebDAV
> and SSH shares from a resizable panel.
>
> Open a 180°, 360° or 3D video stored on the headset and it plays in an
> immersive VR player: VR180 and 360° in mono, side-by-side or over-under, and
> 3D movies on a large virtual screen. The layout is detected from the file name
> and can be changed before playback. Controllers or hand pinch control play,
> pause and seeking; B or Y returns to your files.
>
> - Tabs, split view, tags, search and batch operations
> - Photo gallery, video library and in-panel video player
> - Network shares: SMB, FTP, WebDAV, SSH
> - Immersive 180°/360°/3D video player for files on the headset
> - Cloud backup of settings and tags (Google Drive, Dropbox, OneDrive)

Network videos (SMB/FTP/WebDAV) play in the panel player. The immersive player
opens files stored on the headset. Keep the listing accurate to that until
network streaming in VR ships.

## 5. Still needed from the publisher

- A Horizon Store app entry, with its App ID and secret.
- Age group and content rating answers.
- A privacy policy URL. The app's policy is in
  [docs/guides/03-privacy-policy.md](../../docs/guides/03-privacy-policy.md);
  it needs a public URL.
- Store artwork and in-headset screenshots, captured on a Quest 3. Take the
  sizes and formats from the Developer Dashboard asset fields: the public asset
  guideline pages moved, so this kit does not hard-code dimensions.

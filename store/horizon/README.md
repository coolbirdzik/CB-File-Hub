# Meta Horizon Store submission kit (Quest 3 / 3S)

This kit covers what is needed to submit the Quest build described in
[docs/features/13-meta-quest.md](../../docs/features/13-meta-quest.md).

- The Windows build goes to the Link PC-VR store as a separate app: see
  [store/link-pcvr](../link-pcvr/README.md).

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

CI builds the same thing: the **Build and upload Meta VR apps** workflow
(`.github/workflows/meta-vr.yml`) runs on version tags or by hand and keeps
the signed APK as the `meta-quest-apk` artifact. Its versionCode is 1000 plus the
run number, because Meta needs a higher one for every upload. The build uses
the Android signing secrets from the GitHub `Production` environment.

## 2. Upload

### GitHub Actions

In the [repo's Environments settings](https://github.com/coolbirdzik/CB-File-Hub/settings/environments),
open the existing `Production` environment. In Meta's Developer Dashboard, open
the **Meta Horizon Store** app and go to **Development → API**.

| Environment setting | Value |
| --- | --- |
| Variable `META_QUEST_APP_ID` | The Quest App ID from the API page. |
| Secret `META_QUEST_APP_SECRET` | The Quest App secret from the same API page. |
| Variable `META_QUEST_CHANNEL` | Optional. Defaults to `alpha`. The value `store` targets the Meta production channel. |
| Variable `META_QUEST_AGE_GROUP` | The self-certified age group from the publisher. If unset, CI uploads a draft. |

Run **Build and upload Meta VR apps** from Actions with `app: quest` or `both`
and **Upload the builds to the configured Meta channels** enabled. Confirm that
Meta lists the Build ID under **Distribution → Builds**. For automatic uploads
on `v*.*.*` tags, set the repository Actions variable `META_UPLOAD_ON_TAG` to
`true`. This repository variable enables tag uploads for both platforms. Both
upload jobs use `Production` and run after their own build and package checks.
Store submissions and review are managed in the Meta Dashboard.

### Local upload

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

## 4. Listing

[metadata.json](metadata.json) holds what goes into the dashboard's **App
Metadata** tab: English and Vietnamese copy, keywords, category and genres,
specs, links and notes for the reviewer. The specs and genres are proposals: check
them against the options the dashboard offers.

Artwork for both apps is in [store/meta-assets](../meta-assets/): covers, icon,
spatialized icon layers and logo, at the sizes in Meta's
[asset guidelines](https://developers.meta.com/vr/resources/asset-guidelines/).
Regenerate it with `python scripts/make_meta_store_images.py` (needs Pillow).

`node --test scripts/tests/meta_listings.test.mjs` checks the text limits (name 40,
short description 500, long description 1,500 characters) and the image sizes.

Only videos on the headset and from PC Link open in the immersive player. Videos
on SMB, FTP and WebDAV play in the panel. Keep the listing accurate to that until
network streaming in VR ships.

## 5. Still needed from the publisher

- The app secret (the App ID is in `metadata.json`).
- Age group and content rating answers.
- In-headset screenshots, 2560x1440, captured on a Quest 3: plain app views, without
  added text or logos.

# Meta Link PC-VR store submission kit (Windows)

This kit covers the Windows build with PC VR mode
([docs/features/13-meta-quest.md](../../docs/features/13-meta-quest.md),
"PC VR mode"). The standalone Quest build has its own kit in
[store/horizon](../horizon/README.md).

- The two are **separate apps** in the Developer Dashboard: each has its own
  App ID, listing and review.

## 1. Create the app

Developer Dashboard → Create app → platform **Link PC VR**.

- **Launch File:** `cb_file_hub.exe`
- **Launch Parameters:** `--vr`

A bare `--vr` opens the whole app in the headset, or turns VR mode on in the
window that is already open. Started without it, the app is a normal desktop
window. This is Meta's "select at startup" method. The upload recipe passes the
same values.

## 2. Build and self-check

```bash
just windows-link   # → cb_file_manager/build/windows/link-store/CBFileHub
```

The recipe:

- builds with `CB_LINK_STORE=true`, which turns off the GitHub self-updater
  (the store updates the app);
- copies the release without `.lib`, `.exp` and `.pdb` files, and without
  ANGLE's `zlib.dll` (a debug build that nothing imports);
- adds the Visual C++ runtime from the installed Visual Studio next to the exe;
- fails on missing files, debug builds, other platforms' libraries (SteamVR,
  Steam, Oculus SDK) or a package over 1 GB.

It uses the same build folder as the other Windows recipes. Rebuild before you
package a GitHub or Microsoft Store release.

CI builds the same thing: the **Build and upload Meta VR apps** workflow
(`.github/workflows/meta-vr.yml`) runs on version tags or by hand and keeps
the checked package as the `meta-link-pcvr` artifact. Unzip it into
`cb_file_manager/build/windows/link-store/CBFileHub` to upload it with the recipe
below.

## 3. Upload

### GitHub Actions

Open the existing `Production` environment in the
[repo's Environments settings](https://github.com/coolbirdzik/CB-File-Hub/settings/environments).
Open the **Link PC VR** app under **Development → API** in Meta's Developer Dashboard.

| Environment setting | Value |
| --- | --- |
| Variable `META_LINK_APP_ID` | The Link PC VR App ID from the API page. |
| Secret `META_LINK_APP_SECRET` | The Link PC VR App secret from the same page. |
| Variable `META_LINK_CHANNEL` | Optional. Defaults to `alpha`. The value `store` targets the Meta production channel. |

Run **Build and upload Meta VR apps** with `app: link-pcvr` or `both` and
**Upload the builds to the configured Meta channels** enabled. Confirm the
Build ID in **Distribution → Builds**. The same repository Actions variable
`META_UPLOAD_ON_TAG=true` enables both [Quest](../horizon/README.md#github-actions)
and Link uploads on version tags.

### Local upload

Needs `ovr-platform-util`, as for the Quest build. Set these in the shell and
never commit them:

| Variable | Value |
| --- | --- |
| `META_LINK_APP_ID` | App ID of the **Link PC VR** app, not the Quest app's `META_APP_ID` |
| `META_LINK_APP_SECRET` | Its secret. Alternatively set `META_TOKEN`. |

```bash
just windows-link-upload          # channel alpha
just windows-link-upload store    # production, after the checks below
```

## 4. Check before review

Meta's list: <https://developers.meta.com/vr/distribute/publish-rift-app-submission/>.
These need a headset on Link, with the build installed from the `alpha` channel:

- [ ] **Head tracking within 4 seconds of launch** (Performance.1, required).
      The Flutter app starts first and VR mode after it, so measure this one
      first.
- [ ] Reset View in the Link menu recenters the screen (Input.3, required).
- [ ] Exit from the Link menu ends the VR session (Input.4, required). Also see
      what happens to the desktop window, which stays open.
- [ ] Sound goes to the device chosen in Link's audio settings (Audio.1,
      required).
- [ ] No Windows Firewall dialog at launch (Functional.2, required). Test on a
      PC that never ran the app, with PC Link and torrents off.
- [ ] The app starts on a PC without Visual Studio or the VC++ redistributable.
- [ ] Without a headset, the app opens and is usable on the desktop.

Open questions for Meta's developer support:

- **`openxr_loader.dll`:** Security.2 forbids "copies of … OpenXR SDKs". The app
  ships only the Khronos loader, which it needs, but Meta's pages do not say
  whether the loader counts.
- **Torrents and downloads:** the content guidelines do not mention torrent
  clients. A reviewer may still ask.

An entitlement check (Security.1) is recommended, not required. The app does
not have one.

## 5. Listing

[metadata.json](metadata.json) holds the copy, keywords, category, specs, links and
reviewer notes. The specs and genres are proposals: check them against the options the
dashboard offers. The notes tell the reviewer about the torrent client.

Artwork for both apps is in [store/meta-assets](../meta-assets/): covers, icon,
spatialized icon layers and logo, at the sizes in Meta's
[asset guidelines](https://developers.meta.com/vr/resources/asset-guidelines/).
Regenerate it with `python scripts/make_meta_store_images.py` (needs Pillow).

`node --test scripts/tests/meta_listings.test.mjs` checks the text limits (name 40,
short description 500, long description 1,500 characters) and the image sizes.

## 6. Still needed from the publisher

- The Link PC VR app entry, with its App ID and secret.
- Content rating answers.
- Screenshots, 2560x1440. Do not show other platforms' headsets or logos
  (Asset.6).

# macOS code signing

The macOS DMG is signed with the maintainer's personal **Apple Development**
certificate (selected by Team ID, `MACOS_TEAM_ID`). It is not a Developer ID
and the app is not notarized, so users still allow the app once via System
Settings > Privacy & Security > Open Anyway (see `installer/macos/README.txt`).
Before this, it was signed with the self-signed `CB File Hub Signing`
certificate; that path is still used when `MACOS_TEAM_ID` is unset.

## Why the signature needs a Team ID

Two macOS mechanisms remember the app by its signature:

- **Privacy permissions** (Full Disk Access, Files & Folders, Photos...) are
  stored against the app's *designated requirement*. Ad-hoc signing pins it to
  the binary's hash (`cdhash H"..."`), so every update looked like a new app.
  A certificate keeps it stable. `scripts/build.sh` pins the release app's
  requirement to the team, `identifier "com.cb.cbFileManager" and anchor apple
  generic and certificate leaf[subject.OU] = <team>`, so the yearly renewal of
  the Apple Development certificate keeps the permissions too.
- **Keychain items** (SSH vault, cloud tokens, `flutter_secure_storage`) carry
  a partition list. An app with a Team ID is `teamid:<id>`; an app without one,
  including the self-signed certificate, is `cdhash:<hash>` of that build. The
  list keeps one cdhash, so with the self-signed certificate every rebuild,
  every update and every switch between the dev build and the installed app
  asked for the login password ("Always Allow" only lasted until the other
  binary was approved). `log show --predicate 'process == "securityd"'`
  shows it as `ACL partition mismatch`.

Dev builds and the release must use the same team, or they keep taking the
keychain item from each other. Changing the team resets every user's
permissions and asks for the keychain once more. Keep the exported `.p12` and
its password in a password manager.

Check an installed build with:

```bash
codesign -dvv "/Applications/CB File Hub.app" 2>&1 | grep TeamIdentifier
codesign -d -r- "/Applications/CB File Hub.app"
```

## Where it is used

- `scripts/build.sh` shares the identity lookup in
  `scripts/macos_signing_identity.sh` with CI. It signs
  with the Apple Development certificate of `MACOS_TEAM_ID` when it is in the
  keychain, otherwise ad-hoc with a warning. Without `MACOS_TEAM_ID` it looks
  for `MACOS_SIGN_IDENTITY` (default `CB File Hub Signing`).
  `MACOS_REQUIRE_SIGN_IDENTITY=1` turns a missing certificate into an error.
  Local DMG: `MACOS_TEAM_ID=<team> just macos-dmg` (or export it in the shell
  profile).
- `.github/workflows/release.yml` (`build-macos`) imports it into a temporary
  keychain, adds Apple's WWDR G3 intermediate, and requires it:
  - repository **variable** `MACOS_TEAM_ID`: the Team ID (not secret, it is
    in every signed binary)
  - secret `MACOS_CERT_BASE64`: `base64 -i cb-signing.p12`
  - secret `MACOS_CERT_PASSWORD`: the `.p12` export password

- Local `flutter run` / `flutter build macos` builds use it when
  `macos/Runner/Configs/Signing.local.xcconfig` (git-ignored, copy of the
  `.example` next to it) exists. Dev builds then share the release app's
  identity, so one Full Disk Access grant covers both. Without the file they
  are ad-hoc signed and lose permissions on every rebuild. The Runner target
  does not set `CODE_SIGN_STYLE` itself so that this file can switch it to
  Manual.

## Dev runs: `just macos-dev`, not `flutter run`

`flutter run -d macos` starts the app as a child of the terminal, so macOS
checks privacy permissions against that "responsible" process (VS Code,
Terminal), not CB File Hub; granting Full Disk Access to CB File Hub does not
reach the dev build. `just macos-dev` (`scripts/macos_dev.sh`) builds the debug
app, launches it with `open` so it is responsible for itself, and runs
`flutter attach` for hot reload. App logs go to
`cb_file_manager/build/macos/dev_app.log`.

The installed app and the dev build share one permission entry
(`com.cb.cbFileManager`). If one of them is still ad-hoc signed (a release from
before this certificate), each grant replaces the other's and they keep losing
access; install a certificate-signed release.

No hardened runtime: library validation would refuse the bundled frameworks,
which are signed by other parties.

## Subtitle helper layout

`Contents/Helpers/subtitles/` contains only the signed `cb-subtitle-worker`.
Its Whisper/FFmpeg licenses and third-party notices are installed under
`Contents/Resources/subtitles/`. Apple's [nested-code rules](https://developer.apple.com/library/archive/technotes/tn2206/)
reject unsigned data files placed in `Helpers`, even when the executable itself
is signed. The staging script also removes old license copies from `Helpers`
when rebuilding an existing app bundle.

`node --test scripts/tests/macos_subtitle_bundle.test.mjs` checks this staging
step without compiling FFmpeg or whisper.cpp. On macOS it uses a real Mach-O
helper, signs the enclosing test app ad-hoc and verifies it with
`codesign --verify --deep --strict`. The release job runs this check before the
full app build. Other hosts check layout with stubbed Apple command-line tools;
they cannot validate a macOS signature.

## Creating the certificate (one time only)

A free Apple ID is enough; its *Personal Team* has its own stable Team ID.

1. Xcode > Settings > Accounts > `+` > Apple ID, sign in with the personal
   Apple ID. If the Apple ID also belongs to a company team, pick the row named
   `<Name> (Personal Team)`.
2. Manage Certificates... > `+` > **Apple Development**.
3. Find the Team ID (the `OU`):

   ```bash
   security find-identity -v -p codesigning | grep "Apple Development"
   security find-certificate -c "Apple Development: <Name> (<ID>)" -p |
     openssl x509 -noout -subject
   ```

4. Keychain Access > login > *My Certificates*, expand the certificate to check
   it has its private key, right-click > Export > `.p12` with a password, then:

   ```bash
   gh variable set MACOS_TEAM_ID --body <TEAMID>
   base64 -i cb-signing.p12 | gh secret set MACOS_CERT_BASE64
   gh secret set MACOS_CERT_PASSWORD
   rm cb-signing.p12
   ```

5. Point local builds at it in `Signing.local.xcconfig` (see the `.example`).

The certificate expires after a year. Renew it in Xcode the same way and
update the two secrets; the Team ID and the pinned requirement stay the same.

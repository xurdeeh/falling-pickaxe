# Android release updater

GitHub direct-release distribution only. The game still plays offline. At the first safe main-menu entry in each process, the app performs one background lookup of the latest stable release. It never checks in an active/restored run; leaving the menu or backgrounding cancels in-flight network work. No timer, manual check, account or telemetry. A download happens only on an explicit tap. Returning from Android's per-source permission page requires another tap before opening the normal system installer. Both signature and data integrity must pass even if the user taps Install.

## Build the release template (Godot 4.8 Standard, non-Gradle)

Use the same stock Android **release** template that matches the exact engine revision, JDK 17, Android SDK Platform 36 and build-tools 36.1.0, Python 3. No downloads, private keys or credentials are read by this tool:

```text
python tools/android-updater/prepare_template.py --stock /path/to/stock/android_release.apk --out /path/to/new/pickaxe-android-release.apk --sdk /path/to/android-sdk --jdk /path/to/jdk17
```

In a staging copy of the Godot project, set the Android preset's **Custom Template → Release** (`custom_template/release`) to this generated file, then export Release as usual. Do not commit machine-local paths or generated templates. For a debug template, use the matching stock Android debug template as input and set `custom_template/debug`. Source for the Java bridge lives here, outside exported resources. The Python tool compiles it, creates one DEX with the SDK's D8, and adds that DEX to a temporary stock template. It also adds only three narrow package-visibility queries for the official APK installer and per-app install-source Settings activity. No broad package visibility is requested. It neither signs the template nor modifies any installed stock template. Keep the existing app ID and release signing certificate. A separate verified signing pipeline signs/aligns the finished APK exactly as before. Required manifest permissions in addition to the preexisting haptics permission: INTERNET and REQUEST_INSTALL_PACKAGES; no storage or package-list permission.

A build **without the custom template** cannot check for updates. Release QA must check that `game.update.GameUpdater` (DEX class) is present, the release APK has the three expected permissions, a non-debuggable manifest, and the same signer as the previous public release. The OS installer stays in control of installation. No privileged installer or all-files capability is used.

## Publish future updates

Use exact release tag `vX.Y.Z`, asset `Falling-Pickaxe-X.Y.Z-release.apk`, and higher Android versionCode than the installed release. Include one line in the release body, changing the example code to match the **actual APK**:

```html
<!-- falling-pickaxe-version-code:37 -->
```

This comment is hidden in rendered GitHub notes. The app requires it for new candidate releases (the previous 0.5.28 did not contain an updater). The metadata check compares both SemVer and Android code before offering a download. GitHub's `sha256:` asset digest is preferred; if absent, add an uploaded asset named `SHA256SUMS.txt` with exactly one standard SHA-256 entry for the exact APK filename. An invalid digest, missing future version marker, duplicate/incorrect assets, draft or prerelease fails closed. Never publish a debug APK as an updater asset. The game uses HTTPS only for this exact repository, validates the one permitted GitHub asset CDN redirect, checked size, digest, manifest package name/version/code/minSDK, compatible ABI and the actual installed vs archive signer set (Android 7+). The checksum fallback is not fetched until after consent. Automatic checks never download APK bytes.

## Tests

With JDK 17 or newer, compile the two pure source classes `UpdatePolicy.java` and `UpdateFlow.java` together with `test/game/update/*.java` to a temporary directory, then run `game.update.PolicyTest` and `game.update.FlowTest` using this directory as the classpath. Neither test uses Android, a network connection or a signing key. `tests/test_game_updater.gd` covers the offline/non-Android UI wrapper. For release QA, test actual Android hash/signature/package parsing, APK update compatibility and the OS-confirmed installation flow on a disposable emulator as well.

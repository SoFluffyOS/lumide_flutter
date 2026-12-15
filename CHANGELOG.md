## Unreleased

### ✨ Enhancements

- Show why an expression in a watch or the debug console failed: the compiler's own message, such as `Undefined name 'foo'.`, or what the expression threw.
- Add record fields, set elements and map entries with a simple key to the watches from the Variables pane. Record fields show as `$1` and `$2`, and map keys as Dart writes them, such as `['name']`.
- Expand an object, a list or a map in the watches and the debug console, as in the Variables pane.
- Show the first 10,000 characters of a long string while debugging, followed by its length, so a huge string doesn't slow down every stop.

### 🐛 Bug Fixes

- Show a variable's own fields when you expand it while debugging, never another stack frame's locals.
- Fail an expression in a watch, the debug console, a breakpoint condition or a logpoint that runs longer than 10 seconds, or whose app resumes, exits or restarts meanwhile, instead of waiting for it forever.

## 1.17.0 (2026-11-14)

### ✨ Enhancements

- Create Flutter projects from Lumide's **New Project** dialog: App, Empty App, Package, FFI Package, Plugin and Module, with platforms, organization and options in one form, and a package name of its own when the folder's differs, and from the Welcome screen without a workspace. **Flutter: New Project** opens it too (requires Lumide 0.25.0 and later; older versions keep asking step by step).
- Tell Lumide which device a run started on and where its VM service is, so the host can relate the run to what it shows, such as Dash Studio's app tab (requires Lumide 0.25.0 and later; older versions ignore it).
- Run several Flutter apps side by side, such as on two devices: each stops on its own, and hot reload, hot restart and reload on save apply to every running app. Debugging and attaching still run one app at a time.
- Hot reload or restart a run when Lumide asks, such as for an agent, and answer whether it worked, with the compile errors the Flutter tool logged meanwhile instead of a message (requires Lumide 0.25.0 and later).
- Keep showing Flutter's framework errors, such as overflows, in the **Flutter** output once DevTools or Lumide's agent tools turn on structured errors, which stop Flutter from printing them.
- On macOS and Linux, start debug runs on a Raccoon device in views mode, so **Add View** on a Lumide board opens one more view of the running app at once instead of building a second run. An app with a binding of its own, or one that runs in `runZonedGuarded`, keeps its own `main`, and the **Flutter** output says why. Turn it off with the **Raccoon Views** setting.

## 1.16.0 (2026-10-21)

### 🚀 New Features

- Support workspaces of several folders (**): each folder lists its own Flutter apps, and runs and debugs them from its own project and Flutter SDK, such as from the folder's `.fvmrc`.
- Run tests and see results in Lumide's Tests pane (*).
- Support logpoints (*).
- Run a single test or group from its code lens, and rerun all, failed, or any test from the Tests pane (**).
- Debug tests from a code lens, the Tests pane, or **Flutter: Debug Tests in File** (**).
- Run tests with coverage from the Command Palette or the file tree, and see covered and uncovered lines in the editor (**).

### ✨ Enhancements

- Start `flutter run` and the Flutter daemon through Lumide's SDK manager.
- Show each test run's output in its own output channel.
- Run different tests at the same time. Running tests that are still running asks to stop them first (**).
- Run `launch.json` configurations of an added folder in that folder (**).
- Run tests from the package and workspace folder that hold them, with the folder's Flutter SDK (**).
- Tell Lumide which request a test run answers, so the run fills the place in the Tests pane it was asked for (**).

### 🐛 Bug Fixes

- Don't offer Flutter SDK releases built for another CPU architecture when the release names an architecture Lumide doesn't recognize.

> (*) Note: These features require Lumide 0.23.0 and later.
>
> (**) Note: These features require Lumide 0.24.0 and later.

## 1.15.0 (2026-10-11)

### 🚀 New Features

- Run `pub get` when `pubspec.yaml` is saved (`flutter.pubGetOnPubspecSave`).
- Add Pub Upgrade, Pub Outdated, build_runner, and gen-l10n commands.
- Open `web-server` apps in the browser.
- Support breakpoint conditions (*).

### ✨ Enhancements

- Show fewer pop-up notifications.
- Hot reload once per save, even with "Save All".
- Find Flutter projects in workspace subfolders.

### 🐞 Bug Fixes

- Show hot reload and hot restart errors.
- Keep target, flavor, build mode, and tool args after `flutter clean`.
- Fix Flutter SDK resolution on ARM64.

> (*) Note: Editing breakpoint conditions requires Lumide 0.23.0 and later.

## 1.14.0 (2026-09-22)

### 🚀 New Features
- Support Flutter Widget Previewer in a dedicated pane.
- Support `Run | Debug | Profile` code lenses above `main` function (*).
- Add a `flutter.scanDevicesOnStartup` setting to control startup device scanning.

### ✨ Enhancements
- Show connected Flutter devices without waiting for Android emulator discovery.

> (*) Note: Code Lenses require  Lumide 0.22.0 and later.

## 1.13.0 (2026-09-22)

### 🚀 New Features

- List and launch stopped Android emulators.
- Support to open separated DevTools.
- Support to Toggle Performance Overlay/Widget Selection directly in Flutter menu or Command Palette.

## 1.12.1 (2026-09-11)

### 🐞 Bug Fixes

- Fix Flutter SDK detection for nested folder under monorepos.
- Fix number parsing in settings.json configuration.

## 1.12.0 (2026-09-07)

> This release requires a Lumide 0.21.0 and later. Do not update if you are using an older version.

### 🚀 New Features

- Contribute official Flutter release catalog to Lumide's SDK management. You can now install Flutter SDK directly from the SDK Manager UI.

### ⬆️ Upgrade lumide_api

- Bump `lumide_api` dependency to ^1.10.0` to support Lumide's built-in SDK management UI.

## 1.11.0 (2026-07-11)

> This release requires a Lumide 0.15.0 and later. Do not update if you are using an older version.

### 🚀 New Features

- Support `.sofluffy/lumide/launch.json` Flutter configurations.

### ⬆️ Upgrade lumide_api

- Bump `lumide_api` dependency to ^1.7.0` to support Lumide launch
  configurations.

## 1.10.0 (2026-06-27)

> This release requires Lumide 0.14.0 and later. Do not update if you are using older versions.

### 🚀 New Features
- Add Flutter DevTools pane in Add Pane menu.
- Add menu actions under Files pane:
  - New Dart file.
  - Create Flutter project here.
  - Set as Flutter target.
  - Flutter Pub Get.
  - Flutter Clean.

## 1.9.0 (2026-06-20)

> This release requires Lumide 0.12.0 and later. Do not update if you are using older versions.

### 🚀 New Features
- Support VS Code's launch.json configurations.

## 1.8.0+1 (2026-06-14)

> This release requires Lumide 0.12.0 and later. Do not update if you are using older versions.

### 🚀 New Features
- Add Flutter Attach support.
- Add support for custom flavor, custom launch args.
- Use File Picker for Custom Target option.
- Bump `lumide_api` version to `1.5.0`.

## 1.7.1 (2026-05-17)

### ✨Enhancements
- Improve target detection performance.

### 🐞 Bug Fixes
- Fix `flutter` executable not found on Windows.

## 1.7.0 (2026-05-16)

### ✨Enhancements
- Improve Flutter executablele detection logic.

### 🐞 Bug Fixes
- Fix plugin getting stuck in `Booting` state.
- Fix DevTools panel not clean up properly.

## 1.6.0 (2026-05-02)

### 🚀 New Features
- Add an option to Start iOS Simulator in Device Picker UI (many thanks to [@chungxon](https://github.com/chungxon) for your contribution).

## 1.5.0 (2026-04-22)

_This release requires Lumide version >= 0.2.0._

### 🚀 New Features

* **Debugging support**: Now you can debug your Flutter apps by pressing Debug icon in the toolbar or launch `Flutter: Debug` command.

### ⬆️ Upgrade lumide_api
* Bump `lumide_api` dependency to `1.2.0` to support debugging.

## 1.4.1+1 (2026-03-29)

### ⬆️ Upgrade lumide_api
* Bump `lumide_api` dependency to `1.1.0`.

### 🏷️ Metadata
* Add `lumide-plugin` topics metadata for better Marketplace discovery.

## 1.4.0 (2026-03-11)

### 🚀 New Features

*   **Keyboard Shortcuts**: Added `Cmd + \` for Hot Reload and `Cmd + Shift + \` for Hot Restart.
*   **Device Icons**: Fixed an issue where all devices showed a smartphone icon; now correctly displays icons for Web and Desktop targets.

## 1.3.0 (2026-03-03)

### 🚀 New Features

*   **Flutter Daemon Integration**: Utilize the Flutter Daemon to serve DevTools, removing manual webview fallbacks.
*   **Reactive Device List**: Listen to device connections and disconnections via the daemon instead of manually polling or refreshing.

### 🐞 Bug Fixes

*   Prevent log truncation of multiline or extensive outputs coming from `developer.log`.
*   Correct the Open DevTools menu icon.

## 1.2.0 (2026-02-28)

### 🚀 New Features

*   **Target Picker UI**:
    *   Dynamically scan `**/main.dart` entry points across monorepos and inject them directly into a top-bar Quick Pick interface.
    *   Target paths are processed seamlessly into `flutter run --machine -d <device> -t <relative-lib/main.dart>`.
    *   Automatically resolves the parent package directory and switches `workingDirectory` context to handle deeply nested plugins properly.
    *   Support manual override inputs to inject custom entry points.
*   **Monorepo Support**:
    *   Enforce Workspace rules to prevent unbounded SDK scoping errors on nested monorepo dependencies.
*   **Under The Hood**:
    *   Migrate `lumide_flutter` onto `lumide_api` `v0.9.0` supporting rich `tooltip` item payloads.

## 1.1.1 (2026-02-19)

### 🐞 Bug Fixes

*   Handle incorrect assets path mapping when running from a prebuilt executable.

### 🧹 Refactors

*   Remove redundant version field from the plugin manifest.

## 1.1.0 (2026-02-16)

### 🚀 New Features

*   Add `lumide_flutter` to executables.

## 1.0.0 (2026-02-15)

### 🚀 New Features

*   **Project Management**:
    *   Initialize projects with `pub get` (Parallel execution supported).
    *   Clean build artifacts with `flutter clean`.
    *   Run `flutter doctor` to check environment health.

*   **Running & Debugging**:
    *   **Hot Reload** on save or via toolbar.
    *   **Hot Restart** support.
    *   View real-time logs in the **Flutter** output channel.
    *   Separate **Build Output** channel.

*   **Device Management**:
    *   View currently selected device in the Status Bar.
    *   Switch devices via Quick Pick menu (`flutter.device`).

*   **DevTools Integration**:
    *   Open Dart DevTools in an embedded **Webview Panel**.
    *   Option to open DevTools in external browser.

*   **User Experience**:
    *   **Status Bar**: Quick access to Flutter Tools menu.
    *   **Toolbar**: Dynamic controls based on run state.
    *   **Notifications**: Batched error reporting for bulk operations.

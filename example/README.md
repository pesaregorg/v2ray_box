# V2Ray Box example

A client app for `v2ray_box`: servers and subscriptions, connecting with Xray or
sing-box, delay tests, groups, routing, per-app proxy, logs. It is also the code
to read when you want to know how a feature of the package is used.

| Connected | Servers | Settings | Tools |
|---|---|---|---|
| ![Connected](../doc/images/android-connect.png) | ![Servers](../doc/images/android-servers.png) | ![Settings](../doc/images/android-settings.png) | ![Tools](../doc/images/android-tools.png) |

## Run it

The app needs the cores. The setup tool of the package adds them:

```bash
cd example
flutter pub get
dart run v2ray_box:setup android   # or macos, windows, linux, ios
flutter run
```

Without the cores the app opens and tells you which one is missing. The
[guide](../doc/guide.md) has the details for each platform.

Where the app has run so far: on an Android emulator (both cores, VPN and proxy
mode), on an Android phone (both cores, VPN mode) and on a Mac (both cores,
proxy mode). On the iOS simulator it runs up to the point of connecting, which
needs a device; on Windows and Linux it has not been built yet.

## Where to find what

| Feature | Package calls | Code |
|---|---|---|
| Start, saved options | `initialize`, `setConfigOptions` | `settings/data/box_settings_repository.dart` |
| Connect: link, group, chain, JSON | `connectProfile`, `connectProfiles`, `connectWithJson` | `connection/data/box_connection_repository.dart` |
| Status, speed, alerts | `watchStatus`, `watchStats`, `watchAlerts` | `connection/presentation/connection_controller.dart` |
| sing-box groups | `getOutboundGroups`, `selectOutbound`, `urlTestGroup` | same, `GroupsController` |
| What is running after an app start, chosen ports | `getActiveConnection` | same, `ConnectionController` |
| Add from text | `ProxyProfile.parseAll` | `profiles/domain/import_content.dart` |
| Subscriptions | `fetchSubscription` | `profiles/presentation/profiles_controller.dart` |
| Delay tests with live results | `pingProfiles`, `watchPingResults` | `profiles/data/box_profiles_repository.dart` |
| Which core runs what | `unsupportedReason` | `profiles/presentation/profile_page.dart` |
| Per-app proxy | `getInstalledApps`, `setPerAppProxyList` | `settings/presentation/per_app_page.dart` |
| Routing rules, geo data | `RoutingOptions`, `geoAssets` | `settings/presentation/routing_page.dart` |
| Configuration as JSON | `buildConfig`, `checkConfigJson` | `profiles/presentation/config_page.dart` |
| Log | `getLogs`, `watchLogs` | `tools/presentation/logs_controller.dart` |

The paths are below `lib/features/`.

## Structure

```
lib/
  main.dart, app.dart        theme, main screens, alerts
  core/                      theme, navigation shell, shared widgets, texts
  features/
    connection/ profiles/ settings/ tools/
      domain/                what the app knows: entities, rules, contracts
      data/                  the contracts, on top of V2rayBox and preferences
      presentation/          Riverpod controllers, pages, widgets
      <feature>_providers.dart   connects a contract to its implementation
```

- Only `data/` uses `V2rayBox`. Everything else sees the contracts in `domain/`
  and the value types of the package (`ProxyProfile`, `ConfigOptions`, ...),
  which `core/v2ray_box_types.dart` re-exports without the facade.
- Rules without side effects are plain Dart in `domain/`: `ProfileLibrary` holds
  the list, the selection, chains and subscription updates.
- Controllers are Riverpod notifiers made by code generation. There are no
  use-case classes that only pass a call on.
- `test/architecture_test.dart` checks these borders.

After changing a file with `@riverpod`, run `dart run build_runner build`. The
generated files are committed, so running the app needs no such step.

A few things the package leaves to the app, and how this one does them:

- **The profile list.** It is one JSON text in the app's preferences. It holds
  the credentials of the servers unencrypted.
- **Options of `initialize`** (start on boot, tile, notification, iOS tunnel
  options) are not saved by the package, so the app passes them on every start.
- **Results of `connect`.** It returns when the start is accepted. A failure
  after that comes as an alert, which `app.dart` shows on any screen.
- **Platform differences.** Pages ask `CoreInfo.capabilities` what to show.

## Tests

```bash
flutter analyze
flutter test
```

The tests run the real app and the real package on a fake `V2rayBoxPlatform`
(`test/fake_platform.dart`), in light and dark, at phone and window size.

`lib/dev/` has test harnesses for the platform code. They are not part of the
example.

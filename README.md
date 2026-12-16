# Plugin List 

To view the list of currently available plugins, please visit the **Plugin List Page**.
- [Plugin List Page](doc/plugin-list.md)
# Plugin Example Build Guide (Flutter-webOS)

## Prerequisites

Before proceeding, ensure your **Flutter-webOS** environment is correctly set up.

If your Flutter-webOS environment is not yet configured,
refer to the guide : [Flutter-webOS SDK Repository](https://github.com/lg-flutter-webos/flutter-webos)


To verify your setup:

- Verify installation status:

```bash
  flutter-webos doctor
  flutter-webos precache -f
```


## Flutter-webOS Environment Already Set Up

Proceed with the build steps below.
refer to the guide: [Plugin Example Build Guide](doc/plugin-guide.md)

> Case 1: Build an Existing Flutter-webOS Plugin Example

> Case 2: Add and Use a Plugin via Dependency

> Case 3: Create a New Flutter-webOS Plugin

## Supported webOS NDK

The "Supported platforms" section of each plugin README lists the webOS
versions and webOS NDK versions that the plugin supports.
Some plugins also declare the supported webOS NDK range with `supportedNdk`
in their `pubspec.yaml`. If the webOS NDK in use is outside that range,
flutter-webos prints a warning when it resolves plugins (for example,
`flutter-webos pub get`, `build`, and `run`).
For details, see [Plugin NDK requirements](https://github.com/lg-flutter-webos/flutter-webos/blob/main/doc/getting-started.md#plugin-ndk-requirements).

## Using an earlier flutter-webos version

Plugins on `main` support the latest flutter-webos release.
If you use an earlier release, set `ref` to the archive tag that matches your
flutter-webos version (run `flutter-webos --version`), for all plugins:

```yaml
dependencies:
  firebase_core_webos:
    git:
      url: https://github.com/lg-flutter-webos/plugins.git
      path: packages/flutterfire/firebase_core
      ref: 3.38.10   # your flutter-webos version
```

The available versions are listed on the [tags page](https://github.com/lg-flutter-webos/plugins/tags).
The webOS NDK versions that each flutter-webos release supports are listed in the
[versions table](https://github.com/lg-flutter-webos/artifacts#versions).

## License
This project is licensed under the [LICENSE](LICENSES/) file.
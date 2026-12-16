# FlutterFire webOS Plugins

webOS implementations of [FlutterFire](https://firebase.flutter.dev/) plugins, built on the Firebase C++ SDK with [Pigeon](https://pub.dev/packages/pigeon) for type-safe Dart–C++ communication.

## Plugins

| Plugin | Upstream Package |
|--------|-----------------|
| [firebase_core](firebase_core/) | [firebase_core](https://pub.dev/packages/firebase_core) |
| [firebase_auth](firebase_auth/) | [firebase_auth](https://pub.dev/packages/firebase_auth) |
| [firebase_storage](firebase_storage/) | [firebase_storage](https://pub.dev/packages/firebase_storage) |
| [firebase_functions](firebase_functions/) | [cloud_functions](https://pub.dev/packages/cloud_functions) |
| [firebase_remote_config](firebase_remote_config/) | [firebase_remote_config](https://pub.dev/packages/firebase_remote_config) |
| [firebase_analytics](firebase_analytics/) | [firebase_analytics](https://pub.dev/packages/firebase_analytics) |
| [cloud_firestore](cloud_firestore/) | [cloud_firestore](https://pub.dev/packages/cloud_firestore) |

## Supported Platforms

All plugins are supported on webOS 26 media or above.
`firebase_core` 1.0.0, `firebase_remote_config` 1.0.0, `firebase_analytics` and `cloud_firestore` require webOS NDK 11.4.0 or above, and their operation on webOS 27 media with webOS NDK 12.0.0 is not guaranteed.
See each plugin's README for details.

If you use an earlier flutter-webos release (for example, flutter-webos 3.38.10 with webOS NDK 11.2.0), see [Using an earlier flutter-webos version](../../README.md#using-an-earlier-flutter-webos-version).

> **Beta**: These plugins rely on the [Firebase C++ SDK for desktop platforms](https://firebase.google.com/docs/cpp/setup?platform=android#libraries-desktop), which Google currently provides as a beta feature.

## Prerequisites

All Firebase plugins require `firebase_core` to be initialized first. See each plugin's README for usage details.

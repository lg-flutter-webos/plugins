# webos_navigation

Back button support for Flutter apps on webOS. Shows the system exit popup from the app's first screen.

## Supported platforms

This plugin is supported on webOS 26 media or above (requires webOS NDK 11.4.0 or above).

## Usage

**pubspec.yaml:**

```yaml
dependencies:
  webos_navigation:
    git:
      url: https://github.com/lg-flutter-webos/plugins.git
      path: packages/webos_navigation
      ref: main
```

**Import:**

```dart
import 'package:webos_navigation/webos_navigation.dart';
```

## Required configurations

To handle the Back button in your app, set `disableBackHistoryAPI` to `true` in your `appinfo.json`:

```json
{
  "disableBackHistoryAPI": true
}
```

| `disableBackHistoryAPI` | Who handles the Back button |
|---|---|
| `false` (default) | The system. It shows the exit popup on any screen of the app. |
| `true` | The app. The Back button arrives as the Escape key (`LogicalKeyboardKey.escape`). |

## Example

See the [example application](example/) for complete usage demonstrations:
- [Back button handling](example/lib/back_button_handler.dart)
- [Screens, dialog, PopScope and text field](example/lib/main.dart)

## API Reference

See the [API Reference](API_REFERENCE.md) for detailed documentation of all classes, methods, and parameters.

## Notes

- webOS TV expects the Back button to go back to the previous screen when there is one, and to show the system exit popup on the app's first screen. With `disableBackHistoryAPI` set to `true`, the app implements this: on the Escape key, call `Navigator.maybePop()`, and when it returns `false` (nothing to pop), call `WebOSNavigation().platformBack()`.
- `Navigator.maybePop()` closes an open dialog first and honors `PopScope`, so a screen can keep the user from leaving.
- The Escape key of a connected keyboard is handled the same way as the Back button.
- With `disableBackHistoryAPI` left at `false`, the app does not receive the Back button and does not need this plugin.

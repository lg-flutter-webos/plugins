# API Reference — webos_navigation

## Features

- Shows the system exit popup from the app, as the Back button does on an app's first screen
- Lets an app that handles the Back button itself (`disableBackHistoryAPI: true`) follow the webOS TV Back button behavior

## API Overview

### Classes

- **WebOSNavigation** — Back button support for Flutter apps on webOS.

---

## Classes

### WebOSNavigation

Back button support for Flutter apps on webOS.

With `"disableBackHistoryAPI": true` in `appinfo.json`, the Back button of the remote is delivered to the app as the Escape key, and the app handles it: it goes back to the previous screen if there is one, and calls `platformBack()` on its first screen.

#### Constructor

```dart
WebOSNavigation()
```

#### Methods

##### platformBack

```dart
Future<void> platformBack()
```

Asks the system to handle the Back button as it does on an app's first screen: the system shows a popup asking whether to exit the app.

**Returns:** `Future<void>` — Completes when the request has been sent to the system.

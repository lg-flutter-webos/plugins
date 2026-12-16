import 'src/navigation_method_channel.dart';
import 'src/navigation_platform_interface.dart';

/// Back button support for Flutter apps on webOS.
///
/// With `"disableBackHistoryAPI": true` in `appinfo.json`, the Back button of
/// the remote is delivered to the app as the Escape key, and the app handles
/// it: it goes back to the previous screen if there is one, and calls
/// [platformBack] on its first screen.
class WebOSNavigation {
  /// Asks the system to handle the Back button as it does on an app's first
  /// screen: the system shows a popup asking whether to exit the app.
  Future<void> platformBack() => NavigationPlatform.instance.platformBack();

  static void registerWith() {
    NavigationPlatform.instance = NavigationMethodChannel();
  }
}

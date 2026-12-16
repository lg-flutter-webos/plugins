import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:webos_navigation/webos_navigation.dart';

/// Handles the Back button of the remote for an app that sets
/// `"disableBackHistoryAPI": true` in `appinfo.json`.
///
/// The Back button arrives as the Escape key. The handler goes back to the
/// previous screen when there is one. On the first screen it calls
/// [WebOSNavigation.platformBack], and the system shows its exit popup.
class BackButtonHandler {
  BackButtonHandler(this.navigatorKey, {this.onHandled});

  /// The key of the app's [Navigator].
  final GlobalKey<NavigatorState> navigatorKey;

  /// Called after each Back press with what was done (for this example's UI).
  final void Function(String result)? onHandled;

  final WebOSNavigation _navigation = WebOSNavigation();

  void attach() => HardwareKeyboard.instance.addHandler(_onKey);

  void detach() => HardwareKeyboard.instance.removeHandler(_onKey);

  bool _onKey(KeyEvent event) {
    if (event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.escape) {
      return false;
    }
    _handleBack();
    return true;
  }

  Future<void> _handleBack() async {
    final NavigatorState? navigator = navigatorKey.currentState;
    if (navigator == null) return;
    // maybePop() closes dialogs and pops pages, and honors PopScope.
    // It returns false when nothing can be popped (the first screen).
    if (await navigator.maybePop()) {
      onHandled?.call('went back (or PopScope kept the screen)');
      return;
    }
    await _navigation.platformBack();
    onHandled?.call('platformBack: system exit popup');
  }
}

import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import 'navigation_method_channel.dart';

abstract class NavigationPlatform extends PlatformInterface {
  NavigationPlatform() : super(token: _token);

  static final Object _token = Object();

  static NavigationPlatform _instance = NavigationMethodChannel();

  static NavigationPlatform get instance => _instance;

  static set instance(NavigationPlatform instance) {
    PlatformInterface.verifyToken(instance, _token);
    _instance = instance;
  }

  Future<void> platformBack() {
    throw UnimplementedError('platformBack() has not been implemented.');
  }
}

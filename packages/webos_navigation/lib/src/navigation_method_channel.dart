import 'package:flutter/services.dart';

import 'navigation_platform_interface.dart';

class NavigationMethodChannel extends NavigationPlatform {
  static const MethodChannel channel = MethodChannel('webos/system');

  @override
  Future<void> platformBack() => channel.invokeMethod<void>('platformBack');
}

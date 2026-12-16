// Copyright 2023 The TensorFlow Authors. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import 'tflite_flutter_method_channel.dart';

abstract class TfliteFlutterPlatform extends PlatformInterface {
  TfliteFlutterPlatform() : super(token: _token);

  static final Object _token = Object();

  static TfliteFlutterPlatform _instance = MethodChannelTfliteFlutter();

  static TfliteFlutterPlatform get instance => _instance;

  static set instance(TfliteFlutterPlatform instance) {
    PlatformInterface.verifyToken(instance, _token);
    _instance = instance;
  }

  Future<String?> getPlatformVersion() {
    throw UnimplementedError('getPlatformVersion() has not been implemented.');
  }
}

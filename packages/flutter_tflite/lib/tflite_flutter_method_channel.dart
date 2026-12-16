// Copyright 2023 The TensorFlow Authors. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'tflite_flutter_platform_interface.dart';

class MethodChannelTfliteFlutter extends TfliteFlutterPlatform {
  @visibleForTesting
  final methodChannel = const MethodChannel('tflite_flutter');

  @override
  Future<String?> getPlatformVersion() async {
    return methodChannel.invokeMethod<String>('getPlatformVersion');
  }
}

// Copyright 2023 The TensorFlow Authors. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';
import 'dart:isolate';

import 'package:flutter_tflite_webos/tflite_flutter.dart';

class IsolateInterpreter {
  IsolateInterpreter._({required this.address, required this.debugName});

  static Future<IsolateInterpreter> create({
    required int address,
    String debugName = 'TfLiteInterpreterIsolate',
  }) async {
    final i = IsolateInterpreter._(address: address, debugName: debugName);
    await i._init();
    return i;
  }

  final int address;
  final String debugName;

  final ReceivePort _receivePort = ReceivePort();
  late final SendPort _sendPort;
  late final Isolate _isolate;

  final StreamController<IsolateInterpreterState> _stateChanges =
      StreamController.broadcast();
  late final StreamSubscription _stateSubscription;

  Stream<IsolateInterpreterState> get stateChanges => _stateChanges.stream;
  IsolateInterpreterState __state = IsolateInterpreterState.idle;
  IsolateInterpreterState get state => __state;

  set _state(IsolateInterpreterState v) {
    __state = v;
    if (!_stateChanges.isClosed) _stateChanges.add(v);
  }

  Future<void> _init() async {
    _isolate = await Isolate.spawn(
      _mainIsolate,
      _receivePort.sendPort,
      debugName: debugName,
    );
    final completer = Completer<SendPort>();
    _stateSubscription = _receivePort.listen((msg) {
      if (msg is SendPort) {
        _sendPort = msg;
        completer.complete(msg);
      }
      if (msg is IsolateInterpreterState) _state = msg;
    });
    await completer.future;
  }

  static Future<void> _mainIsolate(SendPort sendPort) async {
    final port = ReceivePort();
    sendPort.send(port.sendPort);
    await for (final _IsolateInterpreterData data in port) {
      final interp = Interpreter.fromAddress(data.address);
      sendPort.send(IsolateInterpreterState.loading);
      interp.runInference(data.inputs);
      sendPort.send(IsolateInterpreterState.idle);
    }
  }

  Future<void> run(Object input, Object output) =>
      runForMultipleInputs([input], {0: output});

  Future<void> runForMultipleInputs(
    List<Object> inputs,
    Map<int, Object> outputs,
  ) async {
    // If already running, silently skip — caller must await the previous run first.
    if (state == IsolateInterpreterState.loading) return;
    _state = IsolateInterpreterState.loading;
    _sendPort.send(_IsolateInterpreterData(address: address, inputs: inputs));
    await _wait();
    final interp = Interpreter.fromAddress(address);
    final out = interp.getOutputTensors();
    for (var i = 0; i < out.length; i++) out[i].copyTo(outputs[i]!);
  }

  Future<void> _wait() async {
    if (state == IsolateInterpreterState.loading) {
      await for (final s in stateChanges) {
        if (s == IsolateInterpreterState.idle) break;
      }
    }
  }

  Future<void> close() async {
    await _stateSubscription.cancel();
    await _stateChanges.close();
    _isolate.kill();
  }
}

enum IsolateInterpreterState { idle, loading }

class _IsolateInterpreterData {
  _IsolateInterpreterData({required this.address, required this.inputs});
  final int address;
  final List<Object> inputs;
}

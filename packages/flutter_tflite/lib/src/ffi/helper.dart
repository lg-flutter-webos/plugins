// Copyright 2023 The TensorFlow Authors. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

import 'dart:ffi';

Pointer<T> cast<T extends NativeType>(Pointer<NativeType> ptr) =>
    Pointer<T>.fromAddress(ptr.address);

bool isNotNull(Pointer<dynamic> ptr) => ptr.address != nullptr.address;

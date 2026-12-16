// Copyright 2023 The TensorFlow Authors. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

extension ListShape on List {
  List reshape<T>(List<int> shape) {
    var dims = shape.length;
    var numElements = 1;
    for (var i = 0; i < dims; i++) numElements *= shape[i];

    if (numElements != computeNumElements) {
      throw ArgumentError(
        'Total elements mismatch expected: $numElements elements for shape: $shape but found $computeNumElements',
      );
    }

    if (dims <= 5) {
      switch (dims) {
        case 2:
          return _reshape2<T>(shape);
        case 3:
          return _reshape3<T>(shape);
        case 4:
          return _reshape4<T>(shape);
        case 5:
          return _reshape5<T>(shape);
      }
    }

    var reshapedList = flatten<dynamic>();
    for (var i = dims - 1; i > 0; i--) {
      var temp = [];
      for (
        var start = 0;
        start + shape[i] <= reshapedList.length;
        start += shape[i]
      ) {
        temp.add(reshapedList.sublist(start, start + shape[i]));
      }
      reshapedList = temp;
    }
    return reshapedList;
  }

  List<List<T>> _reshape2<T>(List<int> shape) {
    var flat = flatten<T>();
    return List.generate(
      shape[0],
      (i) => List.generate(shape[1], (j) => flat[i * shape[1] + j]),
    );
  }

  List<List<List<T>>> _reshape3<T>(List<int> shape) {
    var flat = flatten<T>();
    return List.generate(
      shape[0],
      (i) => List.generate(
        shape[1],
        (j) => List.generate(
          shape[2],
          (k) => flat[i * shape[1] * shape[2] + j * shape[2] + k],
        ),
      ),
    );
  }

  List<List<List<List<T>>>> _reshape4<T>(List<int> shape) {
    var flat = flatten<T>();
    return List.generate(
      shape[0],
      (i) => List.generate(
        shape[1],
        (j) => List.generate(
          shape[2],
          (k) => List.generate(
            shape[3],
            (l) =>
                flat[i * shape[1] * shape[2] * shape[3] +
                    j * shape[2] * shape[3] +
                    k * shape[3] +
                    l],
          ),
        ),
      ),
    );
  }

  List<List<List<List<List<T>>>>> _reshape5<T>(List<int> shape) {
    var flat = flatten<T>();
    return List.generate(
      shape[0],
      (i) => List.generate(
        shape[1],
        (j) => List.generate(
          shape[2],
          (k) => List.generate(
            shape[3],
            (l) => List.generate(
              shape[4],
              (m) =>
                  flat[i * shape[1] * shape[2] * shape[3] * shape[4] +
                      j * shape[2] * shape[3] * shape[4] +
                      k * shape[3] * shape[4] +
                      l * shape[4] +
                      m],
            ),
          ),
        ),
      ),
    );
  }

  List<int> get shape {
    if (isEmpty) return [];
    var list = this as dynamic;
    var s = <int>[];
    while (list is List) {
      s.add(list.length);
      list = list.elementAt(0);
    }
    return s;
  }

  List<T> flatten<T>() {
    var flat = <T>[];
    forEach((e) {
      if (e is List)
        flat.addAll(e.flatten());
      else if (e is T)
        flat.add(e);
    });
    return flat;
  }

  int get computeNumElements {
    var n = 1;
    for (var i = 0; i < shape.length; i++) n *= shape[i];
    return n;
  }
}

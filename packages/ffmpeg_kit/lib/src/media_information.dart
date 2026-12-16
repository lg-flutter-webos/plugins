// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: Apache-2.0

/// Stream information extracted from a media file.
class StreamInformation {
  final Map<dynamic, dynamic> _props;
  const StreamInformation(this._props);

  int? get index => _props['index'] as int?;
  String? get type => _props['type'] as String?;
  String? get codec => _props['codec'] as String?;
  String? get bitrate => _props['bitrate'] as String?;
  int? get width => _props['width'] as int?;
  int? get height => _props['height'] as int?;
  String? get avgFrameRate => _props['avgFrameRate'] as String?;
  String? get realFrameRate => _props['realFrameRate'] as String?;
  String? get displayAspectRatio => _props['displayAspectRatio'] as String?;
  String? get sampleRate => _props['sampleRate'] as String?;
  int? get channels => _props['channels'] as int?;
  String? get sampleFmt => _props['sampleFmt'] as String?;
  String? get duration => _props['duration'] as String?;
  Map<dynamic, dynamic>? get tags => _props['tags'] as Map<dynamic, dynamic>?;

  String? getStringProperty(String key) => _props[key] as String?;
  dynamic getProperty(String key) => _props[key];
  Map<dynamic, dynamic> get allProperties => _props;
}

/// Chapter information extracted from a media file.
class Chapter {
  final Map<dynamic, dynamic> _props;
  const Chapter(this._props);

  int? get id => _props['id'] as int?;
  int? get start => (_props['start'] as num?)?.toInt();
  int? get end => (_props['end'] as num?)?.toInt();
  String? get startTime => _props['startTime'] as String?;
  String? get endTime => _props['endTime'] as String?;
  Map<dynamic, dynamic>? get tags => _props['tags'] as Map<dynamic, dynamic>?;

  Map<dynamic, dynamic> get allProperties => _props;
}

/// Complete media information for a file.
class MediaInformation {
  final Map<dynamic, dynamic> _props;
  const MediaInformation(this._props);

  String? get filename => _props['filename'] as String?;
  String? get format => _props['format'] as String?;
  String? get duration => _props['duration'] as String?;
  String? get bitrate => _props['bitrate'] as String?;
  String? get size => _props['size'] as String?;
  String? get startTime => _props['startTime'] as String?;
  Map<dynamic, dynamic>? get tags => _props['tags'] as Map<dynamic, dynamic>?;

  List<StreamInformation> get streams {
    final raw = _props['streams'] as List<dynamic>? ?? [];
    return raw
        .map((e) => StreamInformation(e as Map<dynamic, dynamic>))
        .toList();
  }

  List<Chapter> get chapters {
    final raw = _props['chapters'] as List<dynamic>? ?? [];
    return raw.map((e) => Chapter(e as Map<dynamic, dynamic>)).toList();
  }

  String? getStringProperty(String key) => _props[key] as String?;
  dynamic getProperty(String key) => _props[key];
  Map<dynamic, dynamic> get allProperties => _props;
}

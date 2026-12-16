// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: BSD-3-Clause

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:usb_storage_webos/usb_storage_webos.dart';

void main() {
  runApp(const UsbStorageApp());
}

// ─── Theme constants ──────────────────────────────────────────────────────────

const _kSeedColor = Color(0xFF2979FF);

// ─── App ──────────────────────────────────────────────────────────────────────

class UsbStorageApp extends StatelessWidget {
  const UsbStorageApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'USB Storage — webOS',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: _kSeedColor,
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
        cardTheme: const CardThemeData(
          margin: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
        ),
      ),
      home: const _RootPage(),
    );
  }
}

// ─── Root Page ────────────────────────────────────────────────────────────────

class _RootPage extends StatefulWidget {
  const _RootPage();

  @override
  State<_RootPage> createState() => _RootPageState();
}

class _RootPageState extends State<_RootPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  final UsbStorageWebos _plugin = UsbStorageWebos();

  List<UsbVolume> _volumes = [];
  bool _loading = false;
  String? _error;

  final List<_EventEntry> _events = [];
  int _eventBadge = 0; // unread count

  StreamSubscription<UsbStorageEvent>? _sub;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 4, vsync: this)
      ..addListener(() {
        // Clear badge when Events tab is opened
        if (_tabs.index == 2 && _eventBadge > 0) {
          setState(() => _eventBadge = 0);
        }
      });
    _sub = _plugin.onUsbEvent.listen(_onEvent, onError: _onError);
    _refresh();
  }

  @override
  void dispose() {
    _sub?.cancel();
    _tabs.dispose();
    super.dispose();
  }

  void _onEvent(UsbStorageEvent e) {
    setState(() {
      _events.insert(0, _EventEntry.fromEvent(e));
      if (_events.length > 100) _events.removeLast();
      if (_tabs.index != 2) _eventBadge++;
    });
    _refresh();
  }

  void _onError(Object e) {
    setState(() => _error = e.toString());
  }

  Future<void> _refresh() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final vols = await _plugin.getVolumes();
      if (mounted)
        setState(() {
          _volumes = vols;
          _loading = false;
        });
    } on PlatformException catch (e) {
      if (mounted)
        setState(() {
          _error = '${e.code}: ${e.message}';
          _loading = false;
        });
    } catch (e) {
      if (mounted)
        setState(() {
          _error = e.toString();
          _loading = false;
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: scheme.surface,
      appBar: AppBar(
        backgroundColor: scheme.surfaceContainerHigh,
        elevation: 0,
        title: Row(
          children: [
            Icon(Icons.usb, color: scheme.primary, size: 22),
            const SizedBox(width: 8),
            const Text(
              'USB Storage',
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 18),
            ),
            if (_volumes.isNotEmpty) ...[
              const SizedBox(width: 10),
              _Badge(
                label: '${_volumes.length}',
                color: scheme.primary,
              ),
            ],
          ],
        ),
        actions: [
          if (_loading)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: scheme.primary,
                ),
              ),
            )
          else
            IconButton(
              icon: const Icon(Icons.refresh_rounded),
              tooltip: 'Refresh',
              onPressed: _refresh,
            ),
        ],
        bottom: TabBar(
          controller: _tabs,
          indicatorColor: scheme.primary,
          labelColor: scheme.primary,
          unselectedLabelColor: scheme.onSurfaceVariant,
          tabs: [
            const Tab(icon: Icon(Icons.storage_rounded), text: 'Devices'),
            const Tab(icon: Icon(Icons.folder_open_rounded), text: 'Browse'),
            Tab(
              icon: _eventBadge > 0
                  ? Badge(
                      label: Text('$_eventBadge'),
                      child: const Icon(Icons.notifications_rounded))
                  : const Icon(Icons.notifications_outlined),
              text: 'Events',
            ),
            const Tab(icon: Icon(Icons.info_outline_rounded), text: 'Details'),
          ],
        ),
      ),
      body: Column(
        children: [
          if (_error != null) _ErrorBanner(message: _error!),
          Expanded(
            child: TabBarView(
              controller: _tabs,
              children: [
                _DevicesTab(
                    volumes: _volumes, loading: _loading, onRefresh: _refresh),
                _BrowseTab(volumes: _volumes),
                _EventsTab(events: _events),
                _DetailsTab(volumes: _volumes, plugin: _plugin),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Devices Tab ─────────────────────────────────────────────────────────────

class _DevicesTab extends StatelessWidget {
  const _DevicesTab({
    required this.volumes,
    required this.loading,
    required this.onRefresh,
  });

  final List<UsbVolume> volumes;
  final bool loading;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    if (loading && volumes.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (volumes.isEmpty) {
      return _EmptyState(
        icon: Icons.usb_off_rounded,
        title: 'No USB devices detected',
        subtitle: 'Insert a USB drive — the app detects it automatically',
        action: FilledButton.icon(
          onPressed: onRefresh,
          icon: const Icon(Icons.refresh_rounded),
          label: const Text('Refresh'),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(20),
      itemCount: volumes.length,
      separatorBuilder: (_, __) => const SizedBox(height: 14),
      itemBuilder: (context, i) => _VolumeCard(volume: volumes[i]),
    );
  }
}

class _VolumeCard extends StatelessWidget {
  const _VolumeCard({required this.volume});

  final UsbVolume volume;

  static String _fmt(int bytes) {
    if (bytes <= 0) return '0 B';
    const units = ['B', 'KB', 'MB', 'GB', 'TB'];
    int i = 0;
    double v = bytes.toDouble();
    while (v >= 1024 && i < units.length - 1) {
      v /= 1024;
      i++;
    }
    return '${v.toStringAsFixed(1)} ${units[i]}';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final usedBytes = volume.totalBytes - volume.freeBytes;
    final progress = volume.totalBytes > 0
        ? (usedBytes / volume.totalBytes).clamp(0.0, 1.0)
        : 0.0;
    final barColor = progress > 0.9
        ? scheme.error
        : progress > 0.75
            ? const Color(0xFFFF9800)
            : scheme.primary;

    // Derive a friendly name from device path: /dev/sda1 → "USB Drive sda1"
    final deviceName = _friendlyName(volume.device);

    return Card(
      color: scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Header ──
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.usb_rounded,
                      color: scheme.onPrimaryContainer, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(deviceName,
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(fontWeight: FontWeight.w700)),
                      Text(volume.device,
                          style: Theme.of(context)
                              .textTheme
                              .bodySmall
                              ?.copyWith(color: scheme.onSurfaceVariant)),
                    ],
                  ),
                ),
                _FsChip(label: volume.fileSystem),
              ],
            ),
            const SizedBox(height: 14),

            // ── Mount path ──
            _InfoRow(
                icon: Icons.folder_rounded,
                label: 'Mount',
                value: volume.mountPoint),
            const SizedBox(height: 4),

            // ── Capacity bar ──
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(_fmt(usedBytes),
                    style: Theme.of(context)
                        .textTheme
                        .labelSmall
                        ?.copyWith(color: scheme.onSurfaceVariant)),
                Text('of ${_fmt(volume.totalBytes)}',
                    style: Theme.of(context)
                        .textTheme
                        .labelSmall
                        ?.copyWith(color: scheme.onSurfaceVariant)),
              ],
            ),
            const SizedBox(height: 4),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 10,
                backgroundColor: scheme.surfaceContainerHighest,
                color: barColor,
              ),
            ),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('${(progress * 100).toStringAsFixed(0)}% used',
                    style: Theme.of(context).textTheme.labelSmall),
                Text('Free: ${_fmt(volume.availableBytes)}',
                    style: Theme.of(context)
                        .textTheme
                        .labelSmall
                        ?.copyWith(color: scheme.primary)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  static String _friendlyName(String device) {
    // /dev/sda1 → "USB Drive (sda1)"
    final part = device.split('/').last;
    return 'USB Drive ($part)';
  }
}

// ─── Browse Tab ──────────────────────────────────────────────────────────────

class _BrowseTab extends StatefulWidget {
  const _BrowseTab({required this.volumes});

  final List<UsbVolume> volumes;

  @override
  State<_BrowseTab> createState() => _BrowseTabState();
}

class _BrowseTabState extends State<_BrowseTab> {
  UsbVolume? _selectedVolume;
  // Navigation stack: list of directories the user has drilled into
  final List<Directory> _dirStack = [];
  List<FileSystemEntity> _entries = [];
  bool _loadingDir = false;
  String? _dirError;

  @override
  void didUpdateWidget(_BrowseTab old) {
    super.didUpdateWidget(old);
    // If the selected volume disappears (USB removed), reset
    if (_selectedVolume != null &&
        !widget.volumes.any((v) => v.device == _selectedVolume!.device)) {
      setState(() {
        _selectedVolume = null;
        _dirStack.clear();
        _entries = [];
      });
    }
  }

  Future<void> _openVolume(UsbVolume vol) async {
    setState(() {
      _selectedVolume = vol;
      _dirStack.clear();
      _dirStack.add(Directory(vol.mountPoint));
    });
    await _loadDir(_dirStack.last);
  }

  Future<void> _openDir(Directory dir) async {
    setState(() => _dirStack.add(dir));
    await _loadDir(dir);
  }

  Future<void> _popDir() async {
    if (_dirStack.length <= 1) return;
    setState(() => _dirStack.removeLast());
    await _loadDir(_dirStack.last);
  }

  Future<void> _loadDir(Directory dir) async {
    setState(() {
      _loadingDir = true;
      _dirError = null;
    });
    try {
      final list = await dir.list().toList()
        ..sort((a, b) {
          // Directories first, then files, alphabetically
          final aIsDir = a is Directory;
          final bIsDir = b is Directory;
          if (aIsDir != bIsDir) return aIsDir ? -1 : 1;
          return a.path
              .split('/')
              .last
              .toLowerCase()
              .compareTo(b.path.split('/').last.toLowerCase());
        });
      if (mounted)
        setState(() {
          _entries = list;
          _loadingDir = false;
        });
    } catch (e) {
      if (mounted)
        setState(() {
          _dirError = e.toString();
          _loadingDir = false;
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    if (widget.volumes.isEmpty) {
      return const _EmptyState(
        icon: Icons.folder_off_rounded,
        title: 'No USB volumes mounted',
        subtitle: 'Insert a USB drive to browse its contents',
      );
    }

    // Volume selector (shown when no volume is open)
    if (_selectedVolume == null) {
      return Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Select a volume to browse',
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 16),
            ...widget.volumes.map((v) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: ListTile(
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                    tileColor: scheme.surfaceContainerLow,
                    leading: Icon(Icons.usb_rounded, color: scheme.primary),
                    title: Text(v.device,
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text(
                        '${v.mountPoint}  •  ${v.fileSystem.toUpperCase()}'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => _openVolume(v),
                  ),
                )),
          ],
        ),
      );
    }

    return Column(
      children: [
        // ── Breadcrumb toolbar ──
        Container(
          color: scheme.surfaceContainerHigh,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: [
              if (_dirStack.length > 1)
                IconButton(
                  icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
                  tooltip: 'Back',
                  onPressed: _popDir,
                ),
              IconButton(
                icon: const Icon(Icons.eject_rounded, size: 18),
                tooltip: 'Change volume',
                onPressed: () => setState(() {
                  _selectedVolume = null;
                  _dirStack.clear();
                  _entries = [];
                }),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  _currentPath(),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                        fontFamily: 'monospace',
                      ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              IconButton(
                icon: const Icon(Icons.refresh_rounded, size: 18),
                tooltip: 'Reload',
                onPressed: () => _loadDir(_dirStack.last),
              ),
            ],
          ),
        ),

        // ── Directory listing ──
        if (_loadingDir)
          const Expanded(child: Center(child: CircularProgressIndicator()))
        else if (_dirError != null)
          Expanded(child: _ErrorState(message: _dirError!))
        else if (_entries.isEmpty)
          const Expanded(
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.folder_open_rounded, size: 48),
                  SizedBox(height: 12),
                  Text('Empty directory'),
                ],
              ),
            ),
          )
        else
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              itemCount: _entries.length,
              separatorBuilder: (_, __) => const Divider(height: 1, indent: 56),
              itemBuilder: (context, i) {
                final entity = _entries[i];
                final dir = entity is Directory ? entity : null;
                final isDir = dir != null;
                final name = entity.path.split('/').last;
                final isHidden = name.startsWith('.');

                return ListTile(
                  dense: true,
                  leading: Icon(
                    isDir ? Icons.folder_rounded : _fileIcon(name),
                    color: isDir
                        ? const Color(0xFFFFC107)
                        : scheme.onSurfaceVariant,
                    size: 28,
                  ),
                  title: Text(
                    name,
                    style: TextStyle(
                      color: isHidden ? scheme.outline : null,
                      fontSize: 14,
                    ),
                  ),
                  subtitle: !isDir
                      ? FutureBuilder<FileStat>(
                          future: entity.stat(),
                          builder: (ctx, snap) {
                            if (!snap.hasData) return const SizedBox.shrink();
                            return Text(
                              _fmtSize(snap.data!.size),
                              style: Theme.of(ctx).textTheme.bodySmall,
                            );
                          })
                      : null,
                  trailing: isDir
                      ? const Icon(Icons.chevron_right_rounded, size: 18)
                      : null,
                  onTap: dir != null ? () => _openDir(dir) : null,
                );
              },
            ),
          ),

        // ── Status bar ──
        Container(
          color: scheme.surfaceContainerHigh,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Row(
            children: [
              Icon(Icons.list_rounded, size: 14, color: scheme.outline),
              const SizedBox(width: 6),
              Text(
                '${_entries.length} item${_entries.length == 1 ? '' : 's'}',
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: scheme.outline),
              ),
              const Spacer(),
              Icon(Icons.storage_rounded, size: 14, color: scheme.outline),
              const SizedBox(width: 6),
              Text(
                _selectedVolume!.device,
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: scheme.outline),
              ),
            ],
          ),
        ),
      ],
    );
  }

  String _currentPath() {
    if (_dirStack.isEmpty) return '/';
    return _dirStack.last.path;
  }

  static IconData _fileIcon(String name) {
    final ext = name.contains('.') ? name.split('.').last.toLowerCase() : '';
    switch (ext) {
      case 'mp4':
      case 'mkv':
      case 'avi':
      case 'mov':
      case 'ts':
        return Icons.movie_rounded;
      case 'mp3':
      case 'aac':
      case 'flac':
      case 'wav':
      case 'ogg':
        return Icons.music_note_rounded;
      case 'jpg':
      case 'jpeg':
      case 'png':
      case 'gif':
      case 'bmp':
      case 'webp':
        return Icons.image_rounded;
      case 'pdf':
        return Icons.picture_as_pdf_rounded;
      case 'zip':
      case 'rar':
      case 'tar':
      case 'gz':
      case '7z':
        return Icons.archive_rounded;
      case 'txt':
      case 'md':
      case 'log':
        return Icons.description_rounded;
      default:
        return Icons.insert_drive_file_rounded;
    }
  }

  static String _fmtSize(int bytes) {
    if (bytes <= 0) return '0 B';
    const units = ['B', 'KB', 'MB', 'GB'];
    int i = 0;
    double v = bytes.toDouble();
    while (v >= 1024 && i < units.length - 1) {
      v /= 1024;
      i++;
    }
    return '${v.toStringAsFixed(i == 0 ? 0 : 1)} ${units[i]}';
  }
}

// ─── Events Tab ──────────────────────────────────────────────────────────────

class _EventEntry {
  final UsbEventType type;
  final String device;
  final String mountPoint;
  final String fileSystem;
  final DateTime timestamp;

  const _EventEntry({
    required this.type,
    required this.device,
    required this.mountPoint,
    required this.fileSystem,
    required this.timestamp,
  });

  factory _EventEntry.fromEvent(UsbStorageEvent e) => _EventEntry(
        type: e.type,
        device: e.device,
        mountPoint: e.mountPoint,
        fileSystem: e.fileSystem,
        timestamp: DateTime.now(),
      );
}

class _EventsTab extends StatelessWidget {
  const _EventsTab({required this.events});

  final List<_EventEntry> events;

  @override
  Widget build(BuildContext context) {
    if (events.isEmpty) {
      return const _EmptyState(
        icon: Icons.notifications_none_rounded,
        title: 'No events yet',
        subtitle: 'Insert or remove a USB drive to see events here',
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(14),
      itemCount: events.length,
      itemBuilder: (context, i) => _EventTile(entry: events[i]),
    );
  }
}

class _EventTile extends StatelessWidget {
  const _EventTile({required this.entry});

  final _EventEntry entry;

  @override
  Widget build(BuildContext context) {
    final isInsert = entry.type == UsbEventType.inserted;
    final scheme = Theme.of(context).colorScheme;

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      color: isInsert
          ? scheme.primaryContainer.withValues(alpha: 0.35)
          : scheme.errorContainer.withValues(alpha: 0.35),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Icon ──
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color:
                    isInsert ? scheme.primaryContainer : scheme.errorContainer,
                shape: BoxShape.circle,
              ),
              child: Icon(
                isInsert ? Icons.usb_rounded : Icons.usb_off_rounded,
                color: isInsert ? scheme.primary : scheme.error,
                size: 20,
              ),
            ),
            const SizedBox(width: 14),

            // ── Body ──
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        isInsert ? 'USB Inserted' : 'USB Removed',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: isInsert ? scheme.primary : scheme.error,
                          fontSize: 14,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        _fmtTime(entry.timestamp),
                        style: Theme.of(context)
                            .textTheme
                            .labelSmall
                            ?.copyWith(color: scheme.outline),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  _KVRow(k: 'Device', v: entry.device),
                  if (isInsert) ...[
                    _KVRow(k: 'Mount', v: entry.mountPoint),
                    _KVRow(k: 'FS', v: entry.fileSystem.toUpperCase()),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _fmtTime(DateTime dt) =>
      '${dt.hour.toString().padLeft(2, '0')}:'
      '${dt.minute.toString().padLeft(2, '0')}:'
      '${dt.second.toString().padLeft(2, '0')}';
}

class _KVRow extends StatelessWidget {
  const _KVRow({required this.k, required this.v});

  final String k;
  final String v;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Row(
        children: [
          SizedBox(
            width: 52,
            child: Text('$k:',
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: scheme.outline)),
          ),
          Expanded(
            child: Text(v,
                style: Theme.of(context).textTheme.bodySmall,
                overflow: TextOverflow.ellipsis),
          ),
        ],
      ),
    );
  }
}

// ─── Details Tab ─────────────────────────────────────────────────────────────

class _DetailsTab extends StatefulWidget {
  const _DetailsTab({required this.volumes, required this.plugin});

  final List<UsbVolume> volumes;
  final UsbStorageWebos plugin;

  @override
  State<_DetailsTab> createState() => _DetailsTabState();
}

class _DetailsTabState extends State<_DetailsTab> {
  String? _selectedDevice;
  UsbVolume? _detail;
  bool _loading = false;
  String? _error;

  Future<void> _fetch(String device) async {
    setState(() {
      _loading = true;
      _error = null;
      _selectedDevice = device;
    });
    try {
      final v = await widget.plugin.getVolume(device);
      if (mounted)
        setState(() {
          _detail = v;
          _loading = false;
        });
    } on PlatformException catch (e) {
      if (mounted)
        setState(() {
          _error = '${e.code}: ${e.message}';
          _loading = false;
        });
    } catch (e) {
      if (mounted)
        setState(() {
          _error = e.toString();
          _loading = false;
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Device selector ──
          Text('Call getVolume(device)',
              style: Theme.of(context)
                  .textTheme
                  .titleSmall
                  ?.copyWith(color: scheme.outline)),
          const SizedBox(height: 10),
          if (widget.volumes.isEmpty)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Row(
                children: [
                  Icon(Icons.usb_off_rounded, size: 18),
                  SizedBox(width: 10),
                  Text('No USB volumes mounted'),
                ],
              ),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: widget.volumes.map((v) {
                final selected = _selectedDevice == v.device;
                return ChoiceChip(
                  avatar: Icon(Icons.usb_rounded,
                      size: 16,
                      color: selected
                          ? scheme.onPrimary
                          : scheme.onSurfaceVariant),
                  label: Text(v.device),
                  selected: selected,
                  selectedColor: scheme.primary,
                  labelStyle:
                      TextStyle(color: selected ? scheme.onPrimary : null),
                  onSelected: (_) => _fetch(v.device),
                );
              }).toList(),
            ),

          const Divider(height: 32),

          // ── Response ──
          if (_error != null)
            _ErrorBanner(message: _error!)
          else if (_loading)
            const Center(child: CircularProgressIndicator())
          else if (_detail == null)
            Text(
              'Tap a device chip above to call getVolume()',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: scheme.outline,
                  ),
            )
          else
            Expanded(child: _DetailCard(volume: _detail!)),
        ],
      ),
    );
  }
}

class _DetailCard extends StatelessWidget {
  const _DetailCard({required this.volume});

  final UsbVolume volume;

  static String _fmt(int bytes) {
    if (bytes <= 0) return '0 B';
    const units = ['B', 'KB', 'MB', 'GB', 'TB'];
    int i = 0;
    double v = bytes.toDouble();
    while (v >= 1024 && i < units.length - 1) {
      v /= 1024;
      i++;
    }
    return '${v.toStringAsFixed(2)} ${units[i]}  ($bytes bytes)';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final rows = <(String, String)>[
      ('device', volume.device),
      ('mountPoint', volume.mountPoint),
      ('fileSystem', volume.fileSystem),
      ('totalBytes', _fmt(volume.totalBytes)),
      ('freeBytes', _fmt(volume.freeBytes)),
      ('availableBytes', _fmt(volume.availableBytes)),
    ];

    return Card(
      color: scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.receipt_long_rounded,
                    size: 16, color: scheme.primary),
                const SizedBox(width: 8),
                Text('getVolume("${volume.device}") →',
                    style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 12,
                        color: scheme.primary)),
              ],
            ),
            const Divider(height: 20),
            ...rows.map((r) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 130,
                        child: Text(r.$1,
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.copyWith(
                                    color: scheme.outline,
                                    fontFamily: 'monospace')),
                      ),
                      Expanded(
                        child: Text(r.$2,
                            style: Theme.of(context).textTheme.bodyMedium),
                      ),
                    ],
                  ),
                )),
          ],
        ),
      ),
    );
  }
}

// ─── Shared small widgets ─────────────────────────────────────────────────────

class _FsChip extends StatelessWidget {
  const _FsChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label.toUpperCase(),
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          color: scheme.onSecondaryContainer,
          letterSpacing: 0.8,
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow(
      {required this.icon, required this.label, required this.value});

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 14, color: scheme.outline),
        const SizedBox(width: 6),
        Text('$label: ',
            style: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(color: scheme.outline)),
        Expanded(
          child: Text(value,
              style: Theme.of(context).textTheme.bodySmall,
              overflow: TextOverflow.ellipsis),
        ),
      ],
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Text(label,
          style: TextStyle(
              fontSize: 11, fontWeight: FontWeight.w700, color: color)),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.action,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 72, color: scheme.outline),
            const SizedBox(height: 20),
            Text(title,
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w600),
                textAlign: TextAlign.center),
            const SizedBox(height: 8),
            Text(subtitle,
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: scheme.outline),
                textAlign: TextAlign.center),
            if (action != null) ...[const SizedBox(height: 24), action!],
          ],
        ),
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.warning_amber_rounded, size: 52, color: scheme.error),
            const SizedBox(height: 16),
            Text(message,
                textAlign: TextAlign.center,
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: scheme.error)),
          ],
        ),
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      color: scheme.errorContainer,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          Icon(Icons.error_outline_rounded,
              color: scheme.onErrorContainer, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Text(message,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: scheme.onErrorContainer,
                    )),
          ),
        ],
      ),
    );
  }
}

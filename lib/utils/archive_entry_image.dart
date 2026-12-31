import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import 'package:frame_flow/services/archive_service.dart';
import 'package:frame_flow/utils/archive_path.dart';

/// 压缩包内图片的 [ImageProvider]。
///
/// 缓存键包含压缩包路径、条目名以及压缩包文件的修改时间与大小，
/// 压缩包被同名替换后会重新读取，不会命中旧的解码缓存。
class ArchiveEntryImage extends ImageProvider<ArchiveEntryImage> {
  final String archivePath;
  final String entryName;
  final String stamp;

  ArchiveEntryImage._(this.archivePath, this.entryName, this.stamp);

  factory ArchiveEntryImage.fromVirtualPath(String virtualPath) {
    final parts = ArchivePath.parse(virtualPath);
    if (parts == null) {
      return ArchiveEntryImage._(virtualPath, '', _stampOf(virtualPath));
    }
    return ArchiveEntryImage._(
      parts.archivePath,
      parts.entryName,
      _stampOf(parts.archivePath),
    );
  }

  factory ArchiveEntryImage(String archivePath, String entryName) =>
      ArchiveEntryImage._(archivePath, entryName, _stampOf(archivePath));

  static String _stampOf(String archivePath) {
    try {
      final stat = File(archivePath).statSync();
      return '${stat.modified.microsecondsSinceEpoch}:${stat.size}';
    } catch (_) {
      return '';
    }
  }

  @override
  Future<ArchiveEntryImage> obtainKey(ImageConfiguration configuration) {
    return SynchronousFuture<ArchiveEntryImage>(this);
  }

  @override
  ImageStreamCompleter loadImage(
    ArchiveEntryImage key,
    ImageDecoderCallback decode,
  ) {
    return MultiFrameImageStreamCompleter(
      codec: _loadAsync(key, decode),
      scale: 1.0,
      debugLabel: 'archive:${key.archivePath}#${key.entryName}',
    );
  }

  Future<ui.Codec> _loadAsync(
    ArchiveEntryImage key,
    ImageDecoderCallback decode,
  ) async {
    final bytes = await ArchiveService.readEntryBytes(
      key.archivePath,
      key.entryName,
    );
    if (bytes == null || bytes.isEmpty) {
      throw StateError('Unable to read archive entry: ${key.entryName}');
    }
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    return decode(buffer);
  }

  @override
  bool operator ==(Object other) =>
      other is ArchiveEntryImage &&
      other.archivePath == archivePath &&
      other.entryName == entryName &&
      other.stamp == stamp;

  @override
  int get hashCode => Object.hash(archivePath, entryName, stamp);

  @override
  String toString() => 'ArchiveEntryImage($archivePath, $entryName)';
}

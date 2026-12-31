import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:frame_flow/models/image_item.dart';
import 'package:frame_flow/providers/settings_provider.dart';
import 'package:frame_flow/services/archive_service.dart';
import 'package:frame_flow/services/image_formats.dart';
import 'package:frame_flow/services/media_store_service.dart';
import 'package:frame_flow/utils/archive_path.dart';
import 'package:frame_flow/utils/filename_compare.dart';
import 'package:frame_flow/utils/image_header_parser.dart';

/// 文件夹统计结果（供文件夹管理页展示）
class FolderStats {
  final int imageCount;
  final int subfolderCount;

  const FolderStats({required this.imageCount, required this.subfolderCount});
}

/// 图片扫描与元数据读取服务
class ImageScanService {
  /// 扫描文件夹中的图片（Android 走 MediaStore，桌面走文件系统）
  ///
  /// 扫描结果会剔除 [SettingsProvider.excludedPaths] 中记录的图片。
  ///
  /// [recursiveOverride] 覆盖设置中的「播放时包含子文件夹」：传入 `false`
  /// 强制只扫描当前目录，`null` 表示跟随设置。
  ///
  /// [expandArchives] 为 true（默认）且递归扫描时，会把压缩包内的图片
  /// 作为虚拟路径条目一起返回；[includeExcluded] 为 true 时不过滤排除记录。
  static Future<List<ImageItem>> scanFolder(
    String folderPath,
    SettingsProvider settings, {
    bool? recursiveOverride,
    bool expandArchives = true,
    bool includeExcluded = false,
  }) async {
    final excluded = _excludedSet(settings);
    final lowerCase = Platform.isWindows;
    final recursive = recursiveOverride ?? settings.recursiveScan;

    if (Platform.isAndroid) {
      return _androidScanFolder(
        folderPath,
        excluded: excluded,
        recursive: recursive,
        expandArchives: expandArchives,
        includeExcluded: includeExcluded,
      );
    }

    return compute(
      _scanFolderSync,
      _ScanFolderRequest(
        folderPath: folderPath,
        recursive: recursive,
        expandArchives: expandArchives,
        excludedPaths: excluded,
        lowerCasePaths: lowerCase,
        includeExcluded: includeExcluded,
      ),
    );
  }

  /// 结构展示视图：返回直接子文件夹卡片、压缩包卡片与当前目录的直接图片。
  ///
  /// 子文件夹与压缩包卡片带第一张图片作为封面及图片数量。
  static Future<List<ImageItem>> scanFolderEntries(
    String folderPath,
    SettingsProvider settings, {
    bool includeExcluded = false,
  }) async {
    final excluded = _excludedSet(settings);
    final lowerCase = Platform.isWindows;
    if (Platform.isAndroid) {
      return _androidScanFolderEntries(
        folderPath,
        excluded: excluded,
        includeExcluded: includeExcluded,
      );
    }
    return compute(
      _scanFolderEntriesSync,
      _ScanEntriesRequest(
        folderPath: folderPath,
        excludedPaths: excluded,
        lowerCasePaths: lowerCase,
        includeExcluded: includeExcluded,
      ),
    );
  }

  /// 扫描压缩包内的图片，返回虚拟路径条目
  static Future<List<ImageItem>> scanArchiveFolder(
    String archivePath,
    SettingsProvider settings, {
    bool includeExcluded = false,
  }) async {
    if (ArchiveService.missingToolFor(archivePath) != null) return const [];
    final excluded = _excludedSet(settings);
    final lowerCase = Platform.isWindows;
    final entries = await ArchiveService.listImages(archivePath);
    final items = <ImageItem>[];
    for (final entry in entries) {
      final virtualPath = ArchivePath.build(archivePath, entry.name);
      if (!includeExcluded &&
          _isExcludedPath(virtualPath, excluded, lowerCase)) {
        continue;
      }
      items.add(
        ImageItem(
          name: _baseName(entry.name),
          path: virtualPath,
          size: entry.size,
          modifiedAt: entry.modifiedAt,
        ),
      );
    }
    return items;
  }

  /// 统计文件夹内容（始终包含子文件夹，并过滤已排除图片）
  static Future<FolderStats> scanFolderStats(
    String folderPath,
    SettingsProvider settings,
  ) async {
    final excluded = _excludedSet(settings);
    if (Platform.isAndroid) {
      return _androidScanFolderStats(folderPath, excluded: excluded);
    }
    return compute(
      _scanFolderStatsSync,
      _ScanStatsRequest(
        folderPath: folderPath,
        excludedPaths: excluded,
        lowerCasePaths: Platform.isWindows,
      ),
    );
  }

  /// 批量读取宽高比（宽/高），无法解析的项为 null。
  ///
  /// 支持普通文件路径与压缩包虚拟路径（`zip://...`）。
  static Future<List<double?>> readAspectRatios(List<String> paths) async {
    if (paths.isEmpty) return const [];
    final results = List<double?>.filled(paths.length, null);
    final normalIndexes = <int>[];
    final normalPaths = <String>[];
    final archiveIndexes = <int>[];
    final archivePaths = <String>[];
    for (var i = 0; i < paths.length; i++) {
      if (ArchivePath.isArchiveEntryPath(paths[i])) {
        archiveIndexes.add(i);
        archivePaths.add(paths[i]);
      } else {
        normalIndexes.add(i);
        normalPaths.add(paths[i]);
      }
    }

    if (normalPaths.isNotEmpty) {
      final ratios = await _readNormalAspectRatios(normalPaths);
      for (var i = 0; i < normalIndexes.length; i++) {
        results[normalIndexes[i]] = ratios[i];
      }
    }
    if (archivePaths.isNotEmpty) {
      final ratios = await ArchiveService.readAspectRatios(archivePaths);
      for (var i = 0; i < archiveIndexes.length; i++) {
        results[archiveIndexes[i]] = ratios[i];
      }
    }
    return results;
  }

  static Future<List<double?>> _readNormalAspectRatios(
    List<String> paths,
  ) async {
    const chunkSize = 150;
    if (paths.length <= chunkSize) {
      return compute(_parseAspectRatiosFromPaths, paths);
    }
    final chunks = <List<String>>[];
    for (var i = 0; i < paths.length; i += chunkSize) {
      final end = i + chunkSize < paths.length ? i + chunkSize : paths.length;
      chunks.add(paths.sublist(i, end));
    }
    final results = await Future.wait(
      chunks.map((chunk) => compute(_parseAspectRatiosFromPaths, chunk)),
    );
    return [for (final chunk in results) ...chunk];
  }

  /// 解析宽高比时最多读取的文件头字节数。
  static const int _headerReadLimit = 256 * 1024;

  /// 头部解析失败时的回退上限。
  static const int _wholeFileFallbackLimit = 8 * 1024 * 1024;

  /// 后台 isolate 入口：逐张只读文件头并解析宽高比。
  static List<double?> _parseAspectRatiosFromPaths(List<String> paths) {
    final results = List<double?>.filled(paths.length, null);
    for (var i = 0; i < paths.length; i++) {
      results[i] = _readAspectRatioSync(paths[i]);
    }
    return results;
  }

  /// 同步读取文件头并解析宽高比（仅可在后台 isolate 中调用）。
  static double? _readAspectRatioSync(String path) {
    try {
      final file = File(path);
      final fileLength = file.lengthSync();
      if (fileLength <= 0) return null;

      final readLength = fileLength < _headerReadLimit
          ? fileLength
          : _headerReadLimit;

      var ratio = _tryParseRatio(file, readLength);

      if (ratio == null && fileLength > readLength) {
        if (fileLength <= _wholeFileFallbackLimit) {
          ratio = _tryParseRatio(file, fileLength);
        }
      }
      return ratio;
    } catch (_) {
      return null;
    }
  }

  /// 读取 [length] 字节并尝试解析宽高比，失败返回 null。
  static double? _tryParseRatio(File file, int length) {
    RandomAccessFile? handle;
    try {
      handle = file.openSync();
      final bytes = handle.readSync(length);
      return parseAspectRatioFromBytes(bytes);
    } catch (_) {
    } finally {
      try {
        handle?.closeSync();
      } catch (_) {}
    }
    return null;
  }

  // ── Android 实现 ──

  static Future<List<ImageItem>> _androidScanFolder(
    String folderPath, {
    required Set<String> excluded,
    required bool recursive,
    required bool expandArchives,
    required bool includeExcluded,
  }) async {
    final lowerCase = Platform.isWindows;
    final result = <String, ImageItem>{};
    Future<void> addFromFolder(String path) async {
      final images = await MediaStoreService.getFolderImages(path);
      for (final item in images) {
        if (!isSupportedImagePath(item.path)) continue;
        if (!includeExcluded &&
            _isExcludedPath(item.path, excluded, lowerCase)) {
          continue;
        }
        result[item.path] = item;
      }
    }

    await addFromFolder(folderPath);
    if (recursive) {
      final albums = await MediaStoreService.getImageAlbums();
      final prefix = _ensureTrailingSlash(folderPath);
      final subPaths = <String>{};
      for (final album in albums) {
        final albumPath = _trimTrailingSlash(album.path);
        if (albumPath == _trimTrailingSlash(folderPath)) continue;
        if (albumPath.startsWith(prefix)) subPaths.add(albumPath);
      }
      for (final path in subPaths) {
        await addFromFolder(path);
      }
      if (expandArchives) {
        await _androidAddArchiveEntries(
          folderPath,
          recursive: true,
          excluded: excluded,
          includeExcluded: includeExcluded,
          onImage: (item) => result[item.path] = item,
        );
      }
    }
    final items = result.values.toList()
      ..sort((a, b) => compareFileNames(a.name, b.name));
    return items;
  }

  static Future<List<ImageItem>> _androidScanFolderEntries(
    String folderPath, {
    required Set<String> excluded,
    required bool includeExcluded,
  }) async {
    final lowerCase = Platform.isWindows;
    final entries = <ImageItem>[];
    bool visible(String path) =>
        includeExcluded || !_isExcludedPath(path, excluded, lowerCase);

    // 直接图片
    final direct = await MediaStoreService.getFolderImages(folderPath);
    final directImages = <ImageItem>[];
    for (final item in direct) {
      if (!isSupportedImagePath(item.path)) continue;
      if (!visible(item.path)) continue;
      directImages.add(item);
    }
    directImages.sort((a, b) => compareFileNames(a.name, b.name));
    entries.addAll(directImages);

    // 子文件夹：利用 MediaStore 相册路径按第一层子目录分组
    final normalizedFolder = _trimTrailingSlash(folderPath);
    final prefix = _ensureTrailingSlash(normalizedFolder);
    final albums = await MediaStoreService.getImageAlbums();
    final groups = <String, List<AlbumInfo>>{};
    for (final album in albums) {
      final albumPath = _trimTrailingSlash(album.path);
      if (albumPath == normalizedFolder) continue;
      if (!albumPath.startsWith(prefix)) continue;
      final remainder = albumPath.substring(prefix.length);
      if (remainder.isEmpty) continue;
      final segment = remainder.split('/').first;
      if (segment.isEmpty) continue;
      groups.putIfAbsent(segment, () => []).add(album);
    }
    final folderEntries = <ImageItem>[];
    for (final group in groups.entries) {
      final groupPath = '$prefix${group.key}';
      String? coverPath;
      int count = 0;
      for (final album in group.value) {
        final images = await MediaStoreService.getFolderImages(album.path);
        final visibleImages = [
          for (final item in images)
            if (isSupportedImagePath(item.path) && visible(item.path)) item,
        ]..sort((a, b) => compareFileNames(a.name, b.name));
        count += visibleImages.length;
        if (coverPath == null && visibleImages.isNotEmpty) {
          coverPath = visibleImages.first.path;
        }
      }
      if (count == 0 || coverPath == null) continue;
      folderEntries.add(
        ImageItem(
          name: group.key,
          path: groupPath,
          kind: ImageItemKind.folder,
          coverPath: coverPath,
          imageCount: count,
        ),
      );
    }
    folderEntries.sort((a, b) => compareFileNames(a.name, b.name));
    entries.addAll(folderEntries);

    // 压缩包（Android 目录可能受 Scoped Storage 限制，失败时忽略）
    final archiveEntries = <ImageItem>[];
    await _androidAddArchiveEntries(
      folderPath,
      recursive: false,
      excluded: excluded,
      includeExcluded: includeExcluded,
      onImage: (_) {},
      onArchive: archiveEntries.add,
    );
    archiveEntries.sort((a, b) => compareFileNames(a.name, b.name));
    entries.addAll(archiveEntries);
    return entries;
  }

  static Future<void> _androidAddArchiveEntries(
    String folderPath, {
    required bool recursive,
    required Set<String> excluded,
    required bool includeExcluded,
    required void Function(ImageItem) onImage,
    void Function(ImageItem)? onArchive,
  }) async {
    final lowerCase = Platform.isWindows;
    final archiveFiles = <String>[];
    try {
      final dir = Directory(folderPath);
      if (!await dir.exists()) return;
      if (recursive) {
        await for (final entity in dir.list(
          recursive: true,
          followLinks: false,
        )) {
          if (entity is File && isSupportedArchivePath(entity.path)) {
            archiveFiles.add(entity.path);
          }
        }
      } else {
        await for (final entity in dir.list(followLinks: false)) {
          if (entity is File && isSupportedArchivePath(entity.path)) {
            archiveFiles.add(entity.path);
          }
        }
      }
    } catch (_) {
      return;
    }

    for (final archivePath in archiveFiles) {
      final entries = await ArchiveService.listImages(archivePath);
      final visible = <ArchiveEntryInfo>[];
      for (final entry in entries) {
        final virtualPath = ArchivePath.build(archivePath, entry.name);
        if (!includeExcluded &&
            _isExcludedPath(virtualPath, excluded, lowerCase)) {
          continue;
        }
        visible.add(entry);
      }
      if (visible.isEmpty) continue;
      if (recursive) {
        for (final entry in visible) {
          final virtualPath = ArchivePath.build(archivePath, entry.name);
          onImage(
            ImageItem(
              name: _baseName(entry.name),
              path: virtualPath,
              size: entry.size,
              modifiedAt: entry.modifiedAt,
            ),
          );
        }
      } else if (onArchive != null) {
        FileStat? stat;
        try {
          stat = await File(archivePath).stat();
        } catch (_) {}
        onArchive(
          ImageItem(
            name: _baseName(archivePath),
            path: archivePath,
            kind: ImageItemKind.archive,
            coverPath: ArchivePath.build(archivePath, visible.first.name),
            imageCount: visible.length,
            size: stat?.type == FileSystemEntityType.file ? stat!.size : null,
            modifiedAt: stat?.type == FileSystemEntityType.file
                ? stat!.modified
                : null,
          ),
        );
      }
    }
  }

  static Future<FolderStats> _androidScanFolderStats(
    String folderPath, {
    required Set<String> excluded,
  }) async {
    final lowerCase = Platform.isWindows;
    final normalizedFolder = _trimTrailingSlash(folderPath);
    final prefix = _ensureTrailingSlash(normalizedFolder);
    final seenImages = <String>{};
    final direct = await MediaStoreService.getFolderImages(folderPath);
    for (final item in direct) {
      if (!isSupportedImagePath(item.path)) continue;
      if (_isExcludedPath(item.path, excluded, lowerCase)) continue;
      seenImages.add(item.path);
    }
    final albums = await MediaStoreService.getImageAlbums();
    final subDirs = <String>{};
    for (final album in albums) {
      final albumPath = _trimTrailingSlash(album.path);
      if (albumPath == normalizedFolder) continue;
      if (!albumPath.startsWith(prefix)) continue;
      final remainder = albumPath.substring(prefix.length);
      if (remainder.isEmpty) continue;
      final segments = remainder.split('/');
      var accumulated = prefix;
      for (final segment in segments) {
        accumulated = '$accumulated$segment';
        subDirs.add(accumulated);
        accumulated = '$accumulated/';
      }
      final images = await MediaStoreService.getFolderImages(album.path);
      for (final item in images) {
        if (!isSupportedImagePath(item.path)) continue;
        if (_isExcludedPath(item.path, excluded, lowerCase)) continue;
        seenImages.add(item.path);
      }
    }
    // 压缩包内图片数量（目录可读时）
    await _androidAddArchiveEntries(
      folderPath,
      recursive: true,
      excluded: excluded,
      includeExcluded: false,
      onImage: (item) => seenImages.add(item.path),
    );
    return FolderStats(
      imageCount: seenImages.length,
      subfolderCount: subDirs.length,
    );
  }

  // ── 通用辅助 ──

  static Set<String> _excludedSet(SettingsProvider settings) {
    return {
      for (final path in settings.excludedPaths)
        Platform.isWindows ? path.toLowerCase() : path,
    };
  }

  static bool _isExcludedPath(
    String path,
    Set<String> excluded,
    bool lowerCase,
  ) {
    if (excluded.isEmpty) return false;
    return excluded.contains(lowerCase ? path.toLowerCase() : path);
  }

  static String _baseName(String path) {
    final cleaned = path.replaceAll('\\', '/');
    final index = cleaned.lastIndexOf('/');
    return index >= 0 ? cleaned.substring(index + 1) : cleaned;
  }

  static String _trimTrailingSlash(String path) {
    var result = path;
    while (result.length > 1 && result.endsWith('/')) {
      result = result.substring(0, result.length - 1);
    }
    return result;
  }

  static String _ensureTrailingSlash(String path) {
    final trimmed = _trimTrailingSlash(path);
    return trimmed.endsWith('/') ? trimmed : '$trimmed/';
  }
}

// ── 桌面端后台 isolate 入口 ──

class _ScanFolderRequest {
  final String folderPath;
  final bool recursive;
  final bool expandArchives;
  final Set<String> excludedPaths;
  final bool lowerCasePaths;
  final bool includeExcluded;

  const _ScanFolderRequest({
    required this.folderPath,
    required this.recursive,
    required this.expandArchives,
    required this.excludedPaths,
    required this.lowerCasePaths,
    required this.includeExcluded,
  });
}

class _ScanEntriesRequest {
  final String folderPath;
  final Set<String> excludedPaths;
  final bool lowerCasePaths;
  final bool includeExcluded;

  const _ScanEntriesRequest({
    required this.folderPath,
    required this.excludedPaths,
    required this.lowerCasePaths,
    required this.includeExcluded,
  });
}

class _ScanStatsRequest {
  final String folderPath;
  final Set<String> excludedPaths;
  final bool lowerCasePaths;

  const _ScanStatsRequest({
    required this.folderPath,
    required this.excludedPaths,
    required this.lowerCasePaths,
  });
}

bool _isExcluded(String path, Set<String> excluded, bool lowerCase) {
  if (excluded.isEmpty) return false;
  return excluded.contains(lowerCase ? path.toLowerCase() : path);
}

String _baseNameOf(String path) {
  final cleaned = path.replaceAll('\\', '/');
  final index = cleaned.lastIndexOf('/');
  return index >= 0 ? cleaned.substring(index + 1) : cleaned;
}

/// 后台 isolate：扫描文件夹图片（可递归并展开压缩包）
List<ImageItem> _scanFolderSync(_ScanFolderRequest request) {
  final items = <ImageItem>[];
  final seen = <String>{};
  final root = Directory(request.folderPath);
  if (!root.existsSync()) return items;

  void addItem(ImageItem item) {
    if (seen.add(item.path)) items.add(item);
  }

  void addArchiveImages(String archivePath, {DateTime? modifiedAt, int? size}) {
    if (!request.includeExcluded &&
        _isExcluded(
          archivePath,
          request.excludedPaths,
          request.lowerCasePaths,
        )) {
      return;
    }
    final missingTool = ArchiveService.missingToolFor(archivePath);
    if (missingTool != null) {
      addItem(
        ImageItem(
          name: _baseNameOf(archivePath),
          path: archivePath,
          kind: ImageItemKind.archive,
          archiveToolRequirement: missingTool,
          modifiedAt: modifiedAt,
          size: size,
        ),
      );
      return;
    }
    final entries = ArchiveService.listEntriesSync(archivePath);
    for (final entry in entries) {
      final virtualPath = ArchivePath.build(archivePath, entry.name);
      if (!request.includeExcluded &&
          _isExcluded(
            virtualPath,
            request.excludedPaths,
            request.lowerCasePaths,
          )) {
        continue;
      }
      addItem(
        ImageItem(
          name: _baseNameOf(entry.name),
          path: virtualPath,
          size: entry.size,
          modifiedAt: entry.modifiedAt,
        ),
      );
    }
  }

  void visitDirectory(String dirPath, bool recursive) {
    List<FileSystemEntity> entities;
    try {
      entities = Directory(
        dirPath,
      ).listSync(recursive: false, followLinks: false);
    } catch (_) {
      return;
    }
    entities.sort(
      (a, b) => compareFileNames(_baseNameOf(a.path), _baseNameOf(b.path)),
    );
    for (final entity in entities) {
      if (entity is File) {
        final path = entity.path;
        if (isSupportedImagePath(path)) {
          if (!request.includeExcluded &&
              _isExcluded(
                path,
                request.excludedPaths,
                request.lowerCasePaths,
              )) {
            continue;
          }
          DateTime? modifiedAt;
          int? size;
          try {
            final stat = entity.statSync();
            modifiedAt = stat.modified;
            size = stat.size;
          } catch (_) {}
          addItem(
            ImageItem(
              name: _baseNameOf(path),
              path: path,
              modifiedAt: modifiedAt,
              size: size,
            ),
          );
        } else if (request.recursive &&
            request.expandArchives &&
            isSupportedArchivePath(path)) {
          DateTime? modifiedAt;
          int? size;
          try {
            final stat = entity.statSync();
            modifiedAt = stat.modified;
            size = stat.size;
          } catch (_) {}
          addArchiveImages(path, modifiedAt: modifiedAt, size: size);
        }
      } else if (entity is Directory && recursive) {
        visitDirectory(entity.path, true);
      }
    }
  }

  visitDirectory(request.folderPath, request.recursive);
  return items;
}

class _SubfolderSummary {
  int imageCount = 0;
  String? coverPath;
}

_SubfolderSummary _summarizeSubfolder(
  String dirPath, {
  required Set<String> excludedPaths,
  required bool lowerCasePaths,
  required bool includeExcluded,
  Set<String>? visited,
}) {
  final summary = _SubfolderSummary();
  final visitedDirs = visited ?? <String>{};
  final comparableDir = lowerCasePaths ? dirPath.toLowerCase() : dirPath;
  if (!visitedDirs.add(comparableDir)) return summary;

  List<FileSystemEntity> entities;
  try {
    entities = Directory(
      dirPath,
    ).listSync(recursive: false, followLinks: false);
  } catch (_) {
    return summary;
  }
  entities.sort(
    (a, b) => compareFileNames(_baseNameOf(a.path), _baseNameOf(b.path)),
  );
  for (final entity in entities) {
    if (entity is File) {
      final path = entity.path;
      if (isSupportedImagePath(path)) {
        if (!includeExcluded &&
            _isExcluded(path, excludedPaths, lowerCasePaths)) {
          continue;
        }
        summary.imageCount++;
        summary.coverPath ??= path;
      } else if (isSupportedArchivePath(path)) {
        final entries = ArchiveService.listEntriesSync(path);
        for (final entry in entries) {
          final virtualPath = ArchivePath.build(path, entry.name);
          if (!includeExcluded &&
              _isExcluded(virtualPath, excludedPaths, lowerCasePaths)) {
            continue;
          }
          summary.imageCount++;
          summary.coverPath ??= virtualPath;
        }
      }
    } else if (entity is Directory) {
      final child = _summarizeSubfolder(
        entity.path,
        excludedPaths: excludedPaths,
        lowerCasePaths: lowerCasePaths,
        includeExcluded: includeExcluded,
        visited: visitedDirs,
      );
      summary.imageCount += child.imageCount;
      summary.coverPath ??= child.coverPath;
    }
  }
  return summary;
}

/// 后台 isolate：扫描结构化展示条目（子文件夹 / 压缩包 / 直接图片）
List<ImageItem> _scanFolderEntriesSync(_ScanEntriesRequest request) {
  final result = <ImageItem>[];
  final root = Directory(request.folderPath);
  if (!root.existsSync()) return result;

  List<FileSystemEntity> entities;
  try {
    entities = root.listSync(recursive: false, followLinks: false);
  } catch (_) {
    return result;
  }
  entities.sort(
    (a, b) => compareFileNames(_baseNameOf(a.path), _baseNameOf(b.path)),
  );

  final folders = <ImageItem>[];
  final archives = <ImageItem>[];
  final images = <ImageItem>[];

  for (final entity in entities) {
    final path = entity.path;
    if (entity is Directory) {
      final summary = _summarizeSubfolder(
        path,
        excludedPaths: request.excludedPaths,
        lowerCasePaths: request.lowerCasePaths,
        includeExcluded: request.includeExcluded,
      );
      if (summary.imageCount == 0 || summary.coverPath == null) continue;
      DateTime? modifiedAt;
      try {
        modifiedAt = entity.statSync().modified;
      } catch (_) {}
      folders.add(
        ImageItem(
          name: _baseNameOf(path),
          path: path,
          kind: ImageItemKind.folder,
          coverPath: summary.coverPath,
          imageCount: summary.imageCount,
          modifiedAt: modifiedAt,
        ),
      );
    } else if (entity is File) {
      if (isSupportedImagePath(path)) {
        if (!request.includeExcluded &&
            _isExcluded(path, request.excludedPaths, request.lowerCasePaths)) {
          continue;
        }
        DateTime? modifiedAt;
        int? size;
        try {
          final stat = entity.statSync();
          modifiedAt = stat.modified;
          size = stat.size;
        } catch (_) {}
        images.add(
          ImageItem(
            name: _baseNameOf(path),
            path: path,
            modifiedAt: modifiedAt,
            size: size,
          ),
        );
      } else if (isSupportedArchivePath(path)) {
        if (!request.includeExcluded &&
            _isExcluded(path, request.excludedPaths, request.lowerCasePaths)) {
          continue;
        }
        DateTime? modifiedAt;
        int? size;
        try {
          final stat = entity.statSync();
          modifiedAt = stat.modified;
          size = stat.size;
        } catch (_) {}
        final missingTool = ArchiveService.missingToolFor(path);
        if (missingTool != null) {
          archives.add(
            ImageItem(
              name: _baseNameOf(path),
              path: path,
              kind: ImageItemKind.archive,
              archiveToolRequirement: missingTool,
              modifiedAt: modifiedAt,
              size: size,
            ),
          );
          continue;
        }
        final entries = ArchiveService.listEntriesSync(path);
        final visible = [
          for (final entry in entries)
            if (request.includeExcluded ||
                !_isExcluded(
                  ArchivePath.build(path, entry.name),
                  request.excludedPaths,
                  request.lowerCasePaths,
                ))
              entry,
        ];
        if (visible.isEmpty) continue;
        archives.add(
          ImageItem(
            name: _baseNameOf(path),
            path: path,
            kind: ImageItemKind.archive,
            coverPath: ArchivePath.build(path, visible.first.name),
            imageCount: visible.length,
            modifiedAt: modifiedAt,
            size: size,
          ),
        );
      }
    }
  }

  result.addAll(folders);
  result.addAll(archives);
  result.addAll(images);
  return result;
}

/// 后台 isolate：统计文件夹内容（始终包含子文件夹与压缩包）
FolderStats _scanFolderStatsSync(_ScanStatsRequest request) {
  var imageCount = 0;
  var subfolderCount = 0;
  final visited = <String>{};

  void walk(String dirPath) {
    final comparable = request.lowerCasePaths ? dirPath.toLowerCase() : dirPath;
    if (!visited.add(comparable)) return;
    List<FileSystemEntity> entities;
    try {
      entities = Directory(
        dirPath,
      ).listSync(recursive: false, followLinks: false);
    } catch (_) {
      return;
    }
    for (final entity in entities) {
      if (entity is Directory) {
        subfolderCount++;
        walk(entity.path);
      } else if (entity is File) {
        final path = entity.path;
        if (isSupportedImagePath(path)) {
          if (_isExcluded(
            path,
            request.excludedPaths,
            request.lowerCasePaths,
          )) {
            continue;
          }
          imageCount++;
        } else if (isSupportedArchivePath(path)) {
          if (_isExcluded(
            path,
            request.excludedPaths,
            request.lowerCasePaths,
          )) {
            continue;
          }
          if (ArchiveService.missingToolFor(path) != null) continue;
          final entries = ArchiveService.listEntriesSync(path);
          for (final entry in entries) {
            final virtualPath = ArchivePath.build(path, entry.name);
            if (_isExcluded(
              virtualPath,
              request.excludedPaths,
              request.lowerCasePaths,
            )) {
              continue;
            }
            imageCount++;
          }
        }
      }
    }
  }

  walk(request.folderPath);
  return FolderStats(imageCount: imageCount, subfolderCount: subfolderCount);
}

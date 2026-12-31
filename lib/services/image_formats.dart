import 'dart:io';

import 'package:frame_flow/utils/archive_path.dart';

/// 支持的图片格式（全项目唯一来源，扫描、内网共享与右键菜单都引用这里）。
///
/// 与播放能力无关：这几种格式在桌面端与 Android 端都能正常解码显示。
const Set<String> supportedImageExtensions = {
  'jpg',
  'jpeg',
  'png',
  'webp',
  'bmp',
  'gif',
};

/// 作为「文件夹」管理的压缩包格式（RAR / 7z 仅 Windows 端支持）
const Set<String> supportedArchiveExtensions = {
  'zip',
  'cbz',
  'rar',
  'cbr',
  '7z',
  'cb7',
};

const Set<String> _zipArchiveExtensions = {'zip', 'cbz'};
const Set<String> _rarArchiveExtensions = {'rar', 'cbr'};
const Set<String> _sevenZipArchiveExtensions = {'7z', 'cb7'};
const Set<String> _externalArchiveExtensions = {'rar', 'cbr', '7z', 'cb7'};

bool _hasExtension(String path, Set<String> extensions) {
  final dotIndex = path.lastIndexOf('.');
  if (dotIndex == -1) return false;
  final ext = path.toLowerCase().substring(dotIndex + 1);
  return extensions.contains(ext);
}

/// 按扩展名判断路径是否为受支持的图片。
///
/// 压缩包内图片的虚拟路径会先从虚拟路径中取出包内条目名再判断。
bool isSupportedImagePath(String path) {
  if (ArchivePath.isArchiveEntryPath(path)) {
    final parts = ArchivePath.parse(path);
    if (parts == null) return false;
    return _hasExtension(parts.entryName, supportedImageExtensions);
  }
  return _hasExtension(path, supportedImageExtensions);
}

/// 是否为 ZIP 系压缩包（zip / cbz）
bool isZipArchivePath(String path) =>
    _hasExtension(path, _zipArchiveExtensions);

/// 是否为 RAR 系压缩包（rar / cbr）
bool isRarArchivePath(String path) =>
    _hasExtension(path, _rarArchiveExtensions);

/// 是否为 7z 系压缩包（7z / cb7）
bool is7zArchivePath(String path) =>
    _hasExtension(path, _sevenZipArchiveExtensions);

/// 按扩展名判断是否为受支持的压缩包。
///
/// ZIP 系全平台支持；RAR / 7z 仅 Windows 端通过系统安装的 7-Zip / WinRAR 支持。
bool isSupportedArchivePath(String path) {
  if (isZipArchivePath(path)) return true;
  if (!Platform.isWindows) return false;
  return _hasExtension(path, _externalArchiveExtensions);
}

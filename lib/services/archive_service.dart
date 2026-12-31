import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive_io.dart';
import 'package:flutter/foundation.dart' show compute;

import 'package:frame_flow/services/image_formats.dart';
import 'package:frame_flow/utils/archive_path.dart';
import 'package:frame_flow/utils/image_header_parser.dart';

/// 压缩包内的一个图片条目
class ArchiveEntryInfo {
  final String name;
  final int size;
  final DateTime? modifiedAt;

  const ArchiveEntryInfo({
    required this.name,
    required this.size,
    this.modifiedAt,
  });
}

class _ListRequest {
  final String archivePath;
  const _ListRequest(this.archivePath);
}

class _ReadRequest {
  final String archivePath;
  final String entryName;
  const _ReadRequest(this.archivePath, this.entryName);
}

class _RatioRequest {
  final List<String> virtualPaths;
  const _RatioRequest(this.virtualPaths);
}

/// 压缩包读取服务。
///
/// ZIP / CBZ 由 Dart `archive` 包直接读取，跨平台可用；
/// Windows 端的 RAR / CBR / 7z / CB7 通过调用系统已安装的 7-Zip 或 WinRAR
/// 命令行解压，未安装对应工具时仍可列出压缩包但无法读取内部图片。
///
/// 只解析压缩包目录并按需解压单个条目，不把整个压缩包读进内存，
/// 也不把图片解压到磁盘。耗时操作放在后台 isolate 中执行。
class ArchiveService {
  ArchiveService._();

  /// 单个条目允许解压的最大字节数，防止异常/恶意压缩包占用过多内存
  static const int maxEntryBytes = 200 * 1024 * 1024;

  static bool isArchivePath(String path) => isSupportedArchivePath(path);

  /// 读取该压缩包缺少的系统解压工具标识，可用时返回 null。
  ///
  /// 返回值：`winrar` / `7zip` / `winrarOr7zip`，由界面转换成提示文案。
  static String? missingToolFor(String archivePath) {
    if (!Platform.isWindows) return null;
    if (isZipArchivePath(archivePath)) return null;
    if (is7zArchivePath(archivePath)) {
      return _findSevenZipSync() == null ? '7zip' : null;
    }
    if (isRarArchivePath(archivePath)) {
      if (_findSevenZipSync() != null) return null;
      return _findUnRarSync() == null ? 'winrarOr7zip' : null;
    }
    return null;
  }

  /// 列出压缩包内所有受支持的图片条目（按路径自然顺序排序，失败返回空表）
  static Future<List<ArchiveEntryInfo>> listImages(String archivePath) async {
    final entries = await compute(_listImagesSync, _ListRequest(archivePath));
    return entries;
  }

  static Future<Uint8List?> readEntryBytes(
    String archivePath,
    String entryName,
  ) => compute(_readEntrySync, _ReadRequest(archivePath, entryName));

  /// 批量读取压缩包条目的宽高比，顺序与 [virtualPaths] 一致
  static Future<List<double?>> readAspectRatios(
    List<String> virtualPaths,
  ) async {
    if (virtualPaths.isEmpty) return const [];
    final results = await compute(
      _parseArchiveAspectRatiosSync,
      _RatioRequest(virtualPaths),
    );
    return results;
  }

  /// 从虚拟路径读取条目字节（同步版本，仅在后台 isolate 中使用）
  static Uint8List? readEntryBytesSync(String archivePath, String entryName) =>
      _readEntrySync(_ReadRequest(archivePath, entryName));

  /// 列出压缩包内图片条目（同步版本，仅在后台 isolate / 已处于后台时使用）
  static List<ArchiveEntryInfo> listEntriesSync(String archivePath) =>
      _listImagesSync(_ListRequest(archivePath));
}

bool _isJunkEntry(String name) {
  final normalized = name.replaceAll('\\', '/');
  if (normalized.startsWith('__MACOSX/')) return true;
  final base = normalized.split('/').last;
  if (base.startsWith('._') || base == '.DS_Store') return true;
  return false;
}

bool _isUsableImageEntry(String name) {
  final normalized = name.replaceAll('\\', '/');
  if (_isJunkEntry(normalized)) return false;
  return isSupportedImagePath(normalized);
}

// ── 系统解压工具定位（Windows） ──

String? _cachedSevenZip;
bool _sevenZipChecked = false;
String? _cachedUnRar;
bool _unRarChecked = false;

String? _envValue(String key) {
  final lower = key.toLowerCase();
  for (final entry in Platform.environment.entries) {
    if (entry.key.toLowerCase() == lower) return entry.value;
  }
  return null;
}

List<String> _windowsProgramBases() {
  final bases = <String>[];
  for (final key in ['ProgramW6432', 'ProgramFiles', 'ProgramFiles(x86)']) {
    final value = _envValue(key);
    if (value != null && value.isNotEmpty) bases.add(value);
  }
  final localAppData = _envValue('LOCALAPPDATA');
  if (localAppData != null && localAppData.isNotEmpty) {
    bases.add('$localAppData\\Programs');
  }
  bases.add(r'C:\Program Files');
  bases.add(r'C:\Program Files (x86)');
  return bases;
}

String? _findFirstExisting(Iterable<String> candidates) {
  for (final candidate in candidates) {
    try {
      if (File(candidate).existsSync()) return candidate;
    } catch (_) {}
  }
  return null;
}

String? _whereExe(String name) {
  try {
    final result = Process.runSync(
      'where.exe',
      [name],
      stdoutEncoding: utf8,
      stderrEncoding: utf8,
    );
    if (result.exitCode != 0) return null;
    final output = result.stdout;
    if (output is! String) return null;
    for (final line in output.split(RegExp(r'\r?\n'))) {
      final path = line.trim();
      if (path.isEmpty) continue;
      try {
        if (File(path).existsSync()) return path;
      } catch (_) {}
    }
  } catch (_) {}
  return null;
}

String? _regQueryValue(String key, String valueName) {
  try {
    final result = Process.runSync(
      'reg.exe',
      ['query', key, '/v', valueName],
      stdoutEncoding: utf8,
      stderrEncoding: utf8,
    );
    if (result.exitCode != 0) return null;
    final output = result.stdout;
    if (output is! String) return null;
    for (final line in output.split(RegExp(r'\r?\n'))) {
      final trimmed = line.trim();
      if (trimmed.toLowerCase().startsWith(valueName.toLowerCase())) {
        final parts = trimmed.split(RegExp(r'\s{2,}'));
        if (parts.length >= 3) return parts.last.trim();
      }
    }
  } catch (_) {}
  return null;
}

String? _findSevenZipSync() {
  if (_sevenZipChecked) return _cachedSevenZip;
  _sevenZipChecked = true;
  final candidates = <String>[];
  for (final base in _windowsProgramBases()) {
    candidates.add('$base\\7-Zip\\7z.exe');
  }
  var found = _findFirstExisting(candidates);
  found ??= _whereExe('7z.exe') ?? _whereExe('7za.exe');
  if (found == null) {
    for (final key in [r'HKLM\SOFTWARE\7-Zip', r'HKCU\Software\7-Zip']) {
      final dir = _regQueryValue(key, 'Path');
      if (dir == null || dir.isEmpty) continue;
      final trimmed = dir.replaceAll(RegExp(r'[\\/]+$'), '');
      final candidate = '$trimmed\\7z.exe';
      try {
        if (File(candidate).existsSync()) {
          found = candidate;
          break;
        }
      } catch (_) {}
    }
  }
  _cachedSevenZip = found;
  return found;
}

String? _findUnRarSync() {
  if (_unRarChecked) return _cachedUnRar;
  _unRarChecked = true;
  final candidates = <String>[];
  for (final base in _windowsProgramBases()) {
    candidates.add('$base\\WinRAR\\UnRAR.exe');
  }
  var found = _findFirstExisting(candidates);
  found ??= _whereExe('UnRAR.exe');
  if (found == null) {
    for (final entry in [
      (r'HKLM\SOFTWARE\WinRAR', 'exe64'),
      (r'HKLM\SOFTWARE\WinRAR', 'exe32'),
      (r'HKCU\Software\WinRAR', 'exe64'),
      (r'HKCU\Software\WinRAR', 'exe32'),
    ]) {
      final exe = _regQueryValue(entry.$1, entry.$2);
      if (exe == null || exe.isEmpty) continue;
      try {
        final dir = File(exe).parent.path;
        final candidate = '$dir\\UnRAR.exe';
        if (File(candidate).existsSync()) {
          found = candidate;
          break;
        }
      } catch (_) {}
    }
  }
  _cachedUnRar = found;
  return found;
}

// ── 统一入口（在后台 isolate 中执行） ──

List<ArchiveEntryInfo> _listImagesSync(_ListRequest request) {
  if (isZipArchivePath(request.archivePath)) {
    return _listZipImagesSync(request.archivePath);
  }
  if (!Platform.isWindows) return const [];
  return _listExternalImagesSync(request.archivePath);
}

Uint8List? _readEntrySync(_ReadRequest request) {
  if (isZipArchivePath(request.archivePath)) {
    return _readZipEntrySync(request.archivePath, request.entryName);
  }
  if (!Platform.isWindows) return null;
  return _readExternalEntrySync(request.archivePath, request.entryName);
}

/// 列出压缩包内图片条目（同步版本，兼容 ZIP 与外部工具格式）
List<ArchiveEntryInfo> _listExternalImagesSync(String archivePath) {
  final sevenZip = _findSevenZipSync();
  if (sevenZip != null) {
    final entries = _listWith7Zip(sevenZip, archivePath);
    if (entries.isNotEmpty) return entries;
    // 7-Zip 可能不支持某些老 RAR？退而尝试 WinRAR
    if (isRarArchivePath(archivePath)) {
      final unRar = _findUnRarSync();
      if (unRar != null) return _listWithUnRar(unRar, archivePath);
    }
    return const [];
  }
  if (isRarArchivePath(archivePath)) {
    final unRar = _findUnRarSync();
    if (unRar != null) return _listWithUnRar(unRar, archivePath);
  }
  return const [];
}

List<ArchiveEntryInfo> _listWith7Zip(String executable, String archivePath) {
  ProcessResult result;
  try {
    result = Process.runSync(
      executable,
      ['l', '-slt', '-sccUTF-8', '-p-', archivePath],
      stdoutEncoding: utf8,
      stderrEncoding: utf8,
    );
    final output = result.stdout;
    final hasListing = output is String && output.contains('Path = ');
    if (result.exitCode != 0 && !hasListing) {
      // 旧版 7-Zip 可能不支持 -sccUTF-8 等开关，去掉后重试
      result = Process.runSync(
        executable,
        ['l', '-slt', '-p-', archivePath],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );
    }
  } catch (_) {
    return const [];
  }
  final output = result.stdout;
  if (output is! String || output.isEmpty) return const [];

  final entries = <ArchiveEntryInfo>[];
  String? currentPath;
  int size = 0;
  DateTime? modifiedAt;
  bool isDirectory = false;
  bool isInfoBlock = false;

  void flush() {
    final path = currentPath;
    if (path != null &&
        !isDirectory &&
        !isInfoBlock &&
        size <= ArchiveService.maxEntryBytes &&
        _isUsableImageEntry(path)) {
      entries.add(
        ArchiveEntryInfo(name: path, size: size, modifiedAt: modifiedAt),
      );
    }
    currentPath = null;
    size = 0;
    modifiedAt = null;
    isDirectory = false;
    isInfoBlock = false;
  }

  for (final line in output.split(RegExp(r'\r?\n'))) {
    if (line.startsWith('Path = ')) {
      flush();
      currentPath = line.substring(7).trim();
      continue;
    }
    if (currentPath == null) continue;
    if (line.startsWith('Type = ')) {
      // 压缩包自身的信息块（Path 为压缩包路径、Type 为格式名）
      isInfoBlock = true;
    } else if (line.startsWith('Size = ')) {
      size = int.tryParse(line.substring(7).trim()) ?? 0;
    } else if (line.startsWith('Modified = ')) {
      final raw = line.substring(11).trim();
      modifiedAt = DateTime.tryParse(raw.replaceFirst(' ', 'T'));
    } else if (line.startsWith('Folder = ')) {
      isDirectory = line.substring(9).trim() == '+';
    } else if (line.startsWith('Attributes = ')) {
      if (line.substring(13).trim().startsWith('D')) isDirectory = true;
    }
  }
  flush();

  entries.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  return entries;
}

String _decodeUtf16Le(List<int> bytes) {
  var start = 0;
  if (bytes.length >= 2 && bytes[0] == 0xFF && bytes[1] == 0xFE) {
    start = 2;
  }
  final units = <int>[];
  for (var i = start; i + 1 < bytes.length; i += 2) {
    units.add(bytes[i] | (bytes[i + 1] << 8));
  }
  return String.fromCharCodes(units);
}

List<ArchiveEntryInfo> _listWithUnRar(String executable, String archivePath) {
  try {
    // 注意：-inul 会屏蔽条目列表输出，这里不能使用。
    // -scu 让 UnRAR 以 UTF-16LE 输出文件名，避免中文名乱码。
    var result = Process.runSync(
      executable,
      ['lb', '-p-', '-scu', archivePath],
      stdoutEncoding: null,
      stderrEncoding: null,
    );
    String output;
    if (result.exitCode == 0 && result.stdout is List<int>) {
      output = _decodeUtf16Le(result.stdout as List<int>);
    } else {
      // 旧版 UnRAR 不支持 -scu 时退回默认输出
      result = Process.runSync(
        executable,
        ['lb', '-p-', archivePath],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );
      if (result.exitCode != 0) return const [];
      final fallback = result.stdout;
      if (fallback is! String) return const [];
      output = fallback;
    }
    if (output.isEmpty) return const [];
    final entries = <ArchiveEntryInfo>[];
    for (final rawLine in output.split(RegExp(r'\r?\n'))) {
      final name = rawLine.replaceAll('\r', '');
      if (name.trim().isEmpty) continue;
      if (name.endsWith('/') || name.endsWith('\\')) continue;
      if (!_isUsableImageEntry(name)) continue;
      entries.add(ArchiveEntryInfo(name: name, size: 0));
    }
    entries.sort(
      (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
    );
    return entries;
  } catch (_) {
    return const [];
  }
}

Uint8List? _readExternalEntrySync(String archivePath, String entryName) {
  final sevenZip = _findSevenZipSync();
  if (sevenZip != null) {
    final bytes = _readWith7Zip(sevenZip, archivePath, entryName);
    if (bytes != null) return bytes;
    if (isRarArchivePath(archivePath)) {
      final unRar = _findUnRarSync();
      if (unRar != null) return _readWithUnRar(unRar, archivePath, entryName);
    }
    return null;
  }
  if (isRarArchivePath(archivePath)) {
    final unRar = _findUnRarSync();
    if (unRar != null) return _readWithUnRar(unRar, archivePath, entryName);
  }
  return null;
}

Uint8List? _readWith7Zip(
  String executable,
  String archivePath,
  String entryName,
) {
  try {
    final result = Process.runSync(
      executable,
      ['e', '-so', '-p-', archivePath, entryName],
      stdoutEncoding: null,
      stderrEncoding: null,
    );
    if (result.exitCode > 1) return null;
    final output = result.stdout;
    if (output is! List<int> || output.isEmpty) return null;
    if (output.length > ArchiveService.maxEntryBytes) return null;
    return Uint8List.fromList(output);
  } catch (_) {
    return null;
  }
}

Uint8List? _readWithUnRar(
  String executable,
  String archivePath,
  String entryName,
) {
  try {
    final result = Process.runSync(
      executable,
      ['p', '-inul', '-p-', archivePath, entryName],
      stdoutEncoding: null,
      stderrEncoding: null,
    );
    if (result.exitCode != 0) return null;
    final output = result.stdout;
    if (output is! List<int> || output.isEmpty) return null;
    if (output.length > ArchiveService.maxEntryBytes) return null;
    return Uint8List.fromList(output);
  } catch (_) {
    return null;
  }
}

// ── ZIP 读取（内置 archive 包） ──

List<ArchiveEntryInfo> _listZipImagesSync(String archivePath) {
  InputFileStream? input;
  Archive? archive;
  try {
    input = InputFileStream(archivePath);
    archive = ZipDecoder().decodeStream(input);
    final entries = <ArchiveEntryInfo>[];
    for (final file in archive.files) {
      if (!file.isFile) continue;
      final name = file.name.replaceAll('\\', '/');
      if (_isJunkEntry(name)) continue;
      if (!isSupportedImagePath(name)) continue;
      if (file.size > ArchiveService.maxEntryBytes) continue;
      DateTime? modifiedAt;
      try {
        modifiedAt = file.lastModDateTime.toLocal();
      } catch (_) {
        modifiedAt = null;
      }
      entries.add(
        ArchiveEntryInfo(
          name: file.name,
          size: file.size,
          modifiedAt: modifiedAt,
        ),
      );
    }
    entries.sort(
      (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
    );
    return entries;
  } catch (_) {
    return const [];
  } finally {
    try {
      input?.closeSync();
    } catch (_) {}
    archive?.clear();
  }
}

Uint8List? _readZipEntrySync(String archivePath, String entryName) {
  InputFileStream? input;
  Archive? archive;
  try {
    input = InputFileStream(archivePath);
    archive = ZipDecoder().decodeStream(input);
    ArchiveFile? target;
    for (final file in archive.files) {
      if (!file.isFile) continue;
      if (file.name == entryName ||
          file.name.replaceAll('\\', '/') == entryName) {
        target = file;
        break;
      }
    }
    if (target == null) return null;
    if (target.size > ArchiveService.maxEntryBytes) return null;
    return target.readBytes();
  } catch (_) {
    return null;
  } finally {
    try {
      archive?.clear();
    } catch (_) {}
    try {
      input?.closeSync();
    } catch (_) {}
  }
}

List<double?> _parseArchiveAspectRatiosSync(_RatioRequest request) {
  final results = List<double?>.filled(request.virtualPaths.length, null);
  final parsed = <int, ArchivePathParts>{};
  for (var i = 0; i < request.virtualPaths.length; i++) {
    final parts = ArchivePath.parse(request.virtualPaths[i]);
    if (parts != null) parsed[i] = parts;
  }
  if (parsed.isEmpty) return results;

  // 同一压缩包只打开一次（ZIP 可复用文件句柄；外部工具逐个调用）
  final byArchive = <String, List<int>>{};
  for (final entry in parsed.entries) {
    byArchive.putIfAbsent(entry.value.archivePath, () => []).add(entry.key);
  }
  for (final group in byArchive.entries) {
    final archivePath = group.key;
    if (!isZipArchivePath(archivePath)) {
      for (final index in group.value) {
        final bytes = _readEntrySync(
          _ReadRequest(archivePath, parsed[index]!.entryName),
        );
        if (bytes == null || bytes.isEmpty) continue;
        results[index] = parseAspectRatioFromBytes(bytes);
      }
      continue;
    }

    InputFileStream? input;
    Archive? archive;
    try {
      input = InputFileStream(archivePath);
      archive = ZipDecoder().decodeStream(input);
      for (final index in group.value) {
        final entryName = parsed[index]!.entryName;
        ArchiveFile? target;
        for (final file in archive.files) {
          if (!file.isFile) continue;
          if (file.name == entryName ||
              file.name.replaceAll('\\', '/') == entryName) {
            target = file;
            break;
          }
        }
        if (target == null || target.size > ArchiveService.maxEntryBytes) {
          continue;
        }
        try {
          final bytes = target.readBytes();
          if (bytes == null || bytes.isEmpty) continue;
          results[index] = parseAspectRatioFromBytes(bytes);
        } catch (_) {
          // 单个条目损坏不影响其它条目
        }
      }
    } catch (_) {
      // 压缩包损坏时该组保持 null
    } finally {
      try {
        archive?.clear();
      } catch (_) {}
      try {
        input?.closeSync();
      } catch (_) {}
    }
  }
  return results;
}

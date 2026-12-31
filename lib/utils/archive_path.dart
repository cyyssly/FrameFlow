/// 压缩包内图片的虚拟路径编解码。
///
/// 形式：`zip://<encode(压缩包绝对路径)>|<encode(包内条目名)>`
///
/// 虚拟路径继续存放在 [ImageItem.path] 与设置里的 excludedPaths 中，
/// 这样去重、排除、排序键等既有逻辑无需感知压缩包细节。
class ArchivePath {
  ArchivePath._();

  static const String prefix = 'zip://';
  static const String _separator = '|';

  static String build(String archivePath, String entryName) =>
      '$prefix${Uri.encodeComponent(archivePath)}$_separator'
      '${Uri.encodeComponent(entryName)}';

  static bool isArchiveEntryPath(String path) => path.startsWith(prefix);

  static ArchivePathParts? parse(String path) {
    if (!path.startsWith(prefix)) return null;
    final rest = path.substring(prefix.length);
    final separator = rest.indexOf(_separator);
    if (separator <= 0 || separator >= rest.length - 1) return null;
    try {
      return ArchivePathParts(
        Uri.decodeComponent(rest.substring(0, separator)),
        Uri.decodeComponent(rest.substring(separator + 1)),
      );
    } catch (_) {
      return null;
    }
  }

  /// 从虚拟路径中取出条目文件名用于展示；不是虚拟路径时退回路径末段
  static String displayName(String path) {
    final parts = parse(path);
    if (parts == null) return path.split(RegExp(r'[/\\]')).last;
    final normalized = parts.entryName.replaceAll('\\', '/');
    final slash = normalized.lastIndexOf('/');
    return slash >= 0 ? normalized.substring(slash + 1) : normalized;
  }
}

class ArchivePathParts {
  final String archivePath;
  final String entryName;

  const ArchivePathParts(this.archivePath, this.entryName);
}

import 'package:frame_flow/utils/archive_path.dart';

/// 图片来源：本地文件或局域网内的远端主机
enum ImageSource { local, remote }

/// 条目类型：普通图片、子文件夹卡片或压缩包卡片
///
/// 枚举顺序仅用于标识；排序时的分类先后见 [ImageItem.categoryOrder]。
enum ImageItemKind { image, folder, archive }

class ImageItem {
  final String name;

  /// 本地图片的绝对路径；远端图片为空字符串；
  /// 压缩包内图片为 `zip://...` 虚拟路径。
  final String path;

  /// 图片宽高比（宽/高），用于瀑布流布局。未知时为 null。
  final double? aspectRatio;

  /// 图片来源，默认本地文件
  final ImageSource source;

  /// 远端原图地址（仅 remote 使用）
  final String? remoteUrl;

  /// 远端缩略图地址（仅 remote 使用）
  final String? thumbUrl;

  /// 远端主机 id（仅 remote 使用）
  final String? deviceId;

  /// 远端图片在该主机内的唯一标识（仅 remote 使用）
  final String? remoteId;

  /// 文件修改时间。远端图片由其提供，本地图片通常为 null（回退到 File.stat）。
  final DateTime? modifiedAt;

  /// 文件大小（字节）。远端图片由其提供。
  final int? size;

  /// 条目类型：普通图片 / 子文件夹 / 压缩包
  final ImageItemKind kind;

  /// 子文件夹、压缩包卡片使用的封面图片路径（第一张图片）
  final String? coverPath;

  /// 子文件夹、压缩包内的图片数量
  final int? imageCount;

  /// 压缩包缺少可用的系统解压工具时的需求标识：
  /// `winrar` / `7zip` / `winrarOr7zip`，为空表示可用
  final String? archiveToolRequirement;

  ImageItem({
    required this.name,
    required this.path,
    this.aspectRatio,
    this.source = ImageSource.local,
    this.remoteUrl,
    this.thumbUrl,
    this.deviceId,
    this.remoteId,
    this.modifiedAt,
    this.size,
    this.kind = ImageItemKind.image,
    this.coverPath,
    this.imageCount,
    this.archiveToolRequirement,
  });

  bool get isRemote => source == ImageSource.remote;

  bool get isFolder => kind == ImageItemKind.folder;

  bool get isArchive => kind == ImageItemKind.archive;

  bool get isPlainImage => kind == ImageItemKind.image;

  /// 是否为压缩包内图片（path 为 zip:// 虚拟路径）
  bool get isArchiveEntry => ArchivePath.isArchiveEntryPath(path);

  /// 实际用于渲染缩略图的路径：文件夹/压缩包卡片使用封面
  String get displayImagePath => coverPath ?? path;

  /// 分类排序权重：子文件夹在前、压缩包在中间、图片在最后
  int get categoryOrder => switch (kind) {
    ImageItemKind.folder => 0,
    ImageItemKind.archive => 1,
    ImageItemKind.image => 2,
  };

  /// 在列表中去重 / 比较时使用的唯一键。
  ///
  /// 远端图片的 [path] 为空，不能直接用它做去重。
  String get key =>
      isRemote ? 'remote://${deviceId ?? ''}/${remoteId ?? ''}' : path;

  ImageItem copyWith({
    String? name,
    String? path,
    double? aspectRatio,
    bool replaceAspectRatio = false,
    ImageSource? source,
    String? remoteUrl,
    String? thumbUrl,
    String? deviceId,
    String? remoteId,
    DateTime? modifiedAt,
    bool replaceModifiedAt = false,
    int? size,
    ImageItemKind? kind,
    String? coverPath,
    int? imageCount,
    String? archiveToolRequirement,
  }) {
    return ImageItem(
      name: name ?? this.name,
      path: path ?? this.path,
      aspectRatio: replaceAspectRatio
          ? aspectRatio
          : (aspectRatio ?? this.aspectRatio),
      source: source ?? this.source,
      remoteUrl: remoteUrl ?? this.remoteUrl,
      thumbUrl: thumbUrl ?? this.thumbUrl,
      deviceId: deviceId ?? this.deviceId,
      remoteId: remoteId ?? this.remoteId,
      modifiedAt: replaceModifiedAt
          ? modifiedAt
          : (modifiedAt ?? this.modifiedAt),
      size: size ?? this.size,
      kind: kind ?? this.kind,
      coverPath: coverPath ?? this.coverPath,
      imageCount: imageCount ?? this.imageCount,
      archiveToolRequirement:
          archiveToolRequirement ?? this.archiveToolRequirement,
    );
  }
}

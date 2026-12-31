import 'dart:io';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:frame_flow/models/image_item.dart';
import 'package:frame_flow/providers/settings_provider.dart';
import 'package:frame_flow/utils/filename_compare.dart';

class SlideProvider extends ChangeNotifier {
  List<ImageItem> _images = [];
  List<int> _randomOrder = [];
  int _currentIndex = 0;
  bool _isPlaying = false;

  /// 是否按传入列表的既有顺序播放（从瀑布流进入时为其当前排序）
  bool _followListOrder = false;
  int _interval = 3000;
  List<String> _folderPaths = [];

  List<ImageItem> get images => _images;
  int get currentIndex => _currentIndex;
  bool get isPlaying => _isPlaying;
  bool get followListOrder => _followListOrder;
  int get interval => _interval;
  String get folderPath => _folderPaths.isNotEmpty ? _folderPaths.first : '';
  List<String> get folderPaths => _folderPaths;

  /// 启动扫描是否进行中。
  ///
  /// 开启「自动播放」时应用会立即进入播放页，此时播放列表还是空的，
  /// 播放页据此在中央显示扫描提示，而不是「没有图片」。
  bool get isScanning => _isScanning;
  String get scanStatusText => _scanStatusText;

  bool _isScanning = false;
  String _scanStatusText = '';

  void setScanning(bool scanning, {String statusText = ''}) {
    if (_isScanning == scanning && _scanStatusText == statusText) return;
    _isScanning = scanning;
    _scanStatusText = statusText;
    notifyListeners();
  }

  void setImages(
    List<ImageItem> images, {
    PlayOrder? playOrder,
    bool followListOrder = false,
  }) {
    _images = images;
    _followListOrder = followListOrder;
    _randomOrder = List.generate(images.length, (i) => i)..shuffle();
    _currentIndex = (playOrder == PlayOrder.random && _randomOrder.isNotEmpty)
        ? _randomOrder[0]
        : 0;
    notifyListeners();
  }

  void addImages(List<ImageItem> images) {
    for (final image in images) {
      if (!_images.any((img) => img.key == image.key)) {
        _images.add(image);
      }
    }
    _randomOrder = List.generate(_images.length, (i) => i)..shuffle();
    notifyListeners();
  }

  void setFolderPath(String path) {
    _folderPaths = [path];
    notifyListeners();
  }

  void setFolderPaths(List<String> paths) {
    _folderPaths = paths;
    notifyListeners();
  }

  void addFolderPath(String path) {
    if (!_folderPaths.contains(path)) {
      _folderPaths.add(path);
      notifyListeners();
    }
  }

  void removeFolderPath(String path) {
    _folderPaths.remove(path);
    notifyListeners();
  }

  void clearFolderPaths() {
    _folderPaths.clear();
    notifyListeners();
  }

  void nextImage({bool random = false}) {
    if (_images.isEmpty) return;
    if (random) {
      _currentIndex = (_currentIndex + 1) % _images.length;
    } else {
      _currentIndex = (_currentIndex + 1) % _images.length;
    }
    notifyListeners();
  }

  void nextRandomImage() {
    if (_images.isEmpty || _randomOrder.isEmpty) return;

    // 找到当前索引在随机序列中的位置
    final currentPos = _randomOrder.indexOf(_currentIndex);

    // 获取下一个随机索引（循环）
    final nextPos = (currentPos + 1) % _randomOrder.length;
    _currentIndex = _randomOrder[nextPos];

    notifyListeners();
  }

  bool isRandomPlaybackComplete() {
    if (_images.isEmpty || _randomOrder.isEmpty) return false;

    // 找到当前索引在随机序列中的位置
    final currentPos = _randomOrder.indexOf(_currentIndex);

    // 如果当前位置是随机序列的最后一个，说明播放完毕
    return currentPos == _randomOrder.length - 1;
  }

  void prevImage({PlayOrder? playOrder}) {
    if (_images.isEmpty) return;

    if (playOrder == PlayOrder.random && _randomOrder.isNotEmpty) {
      // 随机模式：回溯预打乱的随机序列
      final currentPos = _randomOrder.indexOf(_currentIndex);
      if (currentPos > 0) {
        _currentIndex = _randomOrder[currentPos - 1];
      } else {
        // 当前是随机序列的第一个，回到最后一个
        _currentIndex = _randomOrder[_randomOrder.length - 1];
      }
    } else {
      // 顺序模式：正常递减
      _currentIndex = (_currentIndex - 1 + _images.length) % _images.length;
    }
    notifyListeners();
  }

  void goToStartPosition(PlayOrder playOrder) {
    if (_images.isEmpty) return;
    if (playOrder == PlayOrder.random && _randomOrder.isNotEmpty) {
      _currentIndex = _randomOrder[0];
    } else {
      _currentIndex = 0;
    }
    notifyListeners();
  }

  void goToImage(int index) {
    if (index >= 0 && index < _images.length) {
      _currentIndex = index;
      notifyListeners();
    }
  }

  void removeImage(int index) {
    if (index < 0 || index >= _images.length) return;

    // 移除图片
    _images.removeAt(index);

    // 更新随机序列
    _randomOrder.remove(index);
    // 调整随机序列中大于被删除索引的值
    for (int i = 0; i < _randomOrder.length; i++) {
      if (_randomOrder[i] > index) {
        _randomOrder[i]--;
      }
    }

    // 如果被删除的是最后一张图片，当前索引回退到最后一张
    if (_currentIndex >= _images.length) {
      _currentIndex = _images.isNotEmpty ? _images.length - 1 : 0;
    }
    // 如果被删除的是当前图片之前的图片，当前索引减1
    else if (_currentIndex > index) {
      _currentIndex--;
    }

    notifyListeners();
  }

  void togglePlay() {
    _isPlaying = !_isPlaying;
    notifyListeners();
  }

  void startPlay() {
    if (!_isPlaying) {
      _isPlaying = true;
      notifyListeners();
    }
  }

  void stopPlay() {
    if (_isPlaying) {
      _isPlaying = false;
      notifyListeners();
    }
  }

  void setInterval(int milliseconds) {
    _interval = milliseconds;
    notifyListeners();
  }

  void clearImages() {
    _images = [];
    _currentIndex = 0;
    _isPlaying = false;
    _folderPaths.clear();
    _randomOrder = [];
    notifyListeners();
  }

  void shuffleImages() {
    _randomOrder = List.generate(_images.length, (i) => i)..shuffle();
    notifyListeners();
  }

  /// 增量添加新图片（边扫描边播放时使用）
  /// 按排序顺序插入到正确位置，保证列表始终有序，不重置当前索引
  void addNewImages(List<ImageItem> newImages, PlayOrder order) {
    int addedCount = 0;
    for (final image in newImages) {
      if (_images.any((existing) => existing.key == image.key)) continue;

      int insertIndex;
      switch (order) {
        case PlayOrder.sequential:
          insertIndex = _findInsertIndexByName(image.name);
          break;
        case PlayOrder.reverseSequential:
          insertIndex = _findInsertIndexByNameDescending(image.name);
          break;
        case PlayOrder.newestFirst:
          insertIndex = _findInsertIndexByTime(image, newestFirst: true);
          break;
        case PlayOrder.oldestFirst:
          insertIndex = _findInsertIndexByTime(image, newestFirst: false);
          break;
        case PlayOrder.sizeLargest:
          insertIndex = _findInsertIndexBySize(image, largestFirst: true);
          break;
        case PlayOrder.sizeSmallest:
          insertIndex = _findInsertIndexBySize(image, largestFirst: false);
          break;
        case PlayOrder.random:
          insertIndex = _images.length;
          break;
        case PlayOrder.newPreferred:
          insertIndex = _images.length;
          break;
      }

      _images.insert(insertIndex, image);

      // 插入位置在当前索引之前或当前位置 → 当前索引后移
      if (insertIndex <= _currentIndex) {
        _currentIndex++;
      }

      // 更新随机序列
      _randomOrder.add(_randomOrder.length); // 先加一个占位
      // 调整已有索引：插入点之后的索引 +1
      for (int i = 0; i < _randomOrder.length - 1; i++) {
        if (_randomOrder[i] >= insertIndex) {
          _randomOrder[i]++;
        }
      }
      // 新索引随机插入到随机序列中
      final randomPos =
          DateTime.now().microsecondsSinceEpoch % (_randomOrder.length);
      if (randomPos == _randomOrder.length - 1) {
        // 正好选中末尾的占位符，直接替换
        _randomOrder[randomPos] = insertIndex;
      } else {
        // 交换 randomPos 与末尾的值，将新索引插入到 randomPos 位置
        _randomOrder[_randomOrder.length - 1] = _randomOrder[randomPos];
        _randomOrder[randomPos] = insertIndex;
      }

      addedCount++;
    }

    if (addedCount > 0) {
      notifyListeners();
    }
  }

  /// 二分查找按文件名的插入位置（列表已按文件名升序排列）
  int _findInsertIndexByName(String name) {
    int low = 0, high = _images.length;
    while (low < high) {
      final mid = (low + high) ~/ 2;
      if (compareFileNames(_images[mid].name, name) < 0) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }
    return low;
  }

  /// 二分查找按文件名的插入位置（列表已按文件名**降序**排列）
  int _findInsertIndexByNameDescending(String name) {
    int low = 0, high = _images.length;
    while (low < high) {
      final mid = (low + high) ~/ 2;
      if (compareFileNames(_images[mid].name, name) > 0) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }
    return low;
  }

  /// 二分查找按修改时间的插入位置
  /// [newestFirst] = true: 从新到旧（降序），false: 从旧到新（升序）
  int _findInsertIndexByTime(ImageItem image, {required bool newestFirst}) {
    int low = 0, high = _images.length;
    while (low < high) {
      final mid = (low + high) ~/ 2;
      if (_compareByModifiedTime(
            _images[mid],
            image,
            newestFirst: newestFirst,
          ) <=
          0) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }
    return low;
  }

  /// 二分查找按文件大小的插入位置
  /// [largestFirst] = true: 由大到小（降序），false: 由小到大（升序）
  int _findInsertIndexBySize(ImageItem image, {required bool largestFirst}) {
    int low = 0, high = _images.length;
    while (low < high) {
      final mid = (low + high) ~/ 2;
      if (_compareBySize(_images[mid], image, largestFirst: largestFirst) <=
          0) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }
    return low;
  }

  /// 读取图片大小：远端图片直接使用其提供的值，本地图片回退到文件系统。
  static int _sizeOf(ImageItem item) {
    final known = item.size;
    if (known != null) return known;
    if (item.path.isEmpty || item.isArchiveEntry || item.isFolder) return 0;
    try {
      return File(item.path).lengthSync();
    } catch (_) {
      return 0;
    }
  }

  /// 按文件大小比较
  static int _compareBySize(
    ImageItem a,
    ImageItem b, {
    required bool largestFirst,
  }) {
    final aSize = _sizeOf(a);
    final bSize = _sizeOf(b);
    return largestFirst ? bSize.compareTo(aSize) : aSize.compareTo(bSize);
  }

  /// 读取图片修改时间：远端图片直接使用其提供的值，本地图片回退到文件系统。
  static DateTime? _modifiedTime(ImageItem item) {
    if (item.modifiedAt != null) return item.modifiedAt;
    if (item.path.isEmpty || item.isArchiveEntry) return null;
    try {
      return File(item.path).lastModifiedSync();
    } catch (_) {
      return null;
    }
  }

  /// 按修改时间比较，无法获取时间的项一律排在末尾。
  static int _compareByModifiedTime(
    ImageItem a,
    ImageItem b, {
    required bool newestFirst,
  }) {
    final aTime = _modifiedTime(a);
    final bTime = _modifiedTime(b);
    if (aTime == null && bTime == null) return 0;
    if (aTime == null) return 1;
    if (bTime == null) return -1;
    return newestFirst ? bTime.compareTo(aTime) : aTime.compareTo(bTime);
  }

  /// 新图优先排序：先按修改时间从新到旧，再做加权随机重排，
  /// 越新的图片偏移范围越小，因此更大概率保留在靠前位置。
  ///
  /// 瀑布流页面与播放顺序共用该逻辑，保证两边看到的新图优先顺序一致。
  static void applyNewPreferredOrder(List<ImageItem> items) {
    if (items.length < 2) return;
    items.sort((a, b) => _compareByModifiedTime(a, b, newestFirst: true));
    final rng = Random();
    for (int i = 0; i < items.length; i++) {
      final progress = i / items.length; // 0~1
      // 偏移范围：前部30% → 后部90%，逐步增大
      final rangeRatio = 0.3 + progress * 0.6;
      final maxOffset = (items.length * rangeRatio).ceil().clamp(
        1,
        items.length - i,
      );
      final j = i + rng.nextInt(maxOffset);
      if (j < items.length) {
        final temp = items[i];
        items[i] = items[j];
        items[j] = temp;
      }
    }
  }

  /// 根据播放顺序模式对图片列表进行排序
  void sortByPlayOrder(PlayOrder order) {
    switch (order) {
      case PlayOrder.sequential:
        // 按文件名排序（默认）——中文拼音 + 自然排序
        sortByFileName(_images, (image) => image.name);
        break;
      case PlayOrder.reverseSequential:
        // 按文件名逆序
        sortByFileName(_images, (image) => image.name, descending: true);
        break;
      case PlayOrder.newestFirst:
        // 按文件修改时间从新到旧
        _images.sort((a, b) => _compareByModifiedTime(a, b, newestFirst: true));
        break;
      case PlayOrder.oldestFirst:
        // 按文件修改时间从旧到新
        _images.sort(
          (a, b) => _compareByModifiedTime(a, b, newestFirst: false),
        );
        break;
      case PlayOrder.sizeLargest:
        // 按文件大小从大到小
        _images.sort((a, b) => _compareBySize(a, b, largestFirst: true));
        break;
      case PlayOrder.sizeSmallest:
        // 按文件大小从小到大
        _images.sort((a, b) => _compareBySize(a, b, largestFirst: false));
        break;
      case PlayOrder.random:
        // 随机模式不排序图片本身，使用 `_randomOrder` 序列
        break;
      case PlayOrder.newPreferred:
        applyNewPreferredOrder(_images);
        break;
    }
    _currentIndex = 0;
    _randomOrder = List.generate(_images.length, (i) => i)..shuffle();
    notifyListeners();
  }
}

import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:frame_flow/models/image_item.dart';
import 'package:frame_flow/providers/settings_provider.dart';
import 'package:frame_flow/providers/slide_provider.dart';
import 'package:frame_flow/services/fullscreen_service.dart';
import 'package:frame_flow/services/image_scan_service.dart';
import 'package:frame_flow/services/media_store_service.dart';
import 'package:frame_flow/screens/player_screen.dart';
import 'package:frame_flow/widgets/masonry_image_grid.dart';
import 'package:frame_flow/widgets/browse_layout_icon.dart';
import 'package:frame_flow/widgets/sort_alphabet_icon.dart';
import 'package:frame_flow/utils/filename_compare.dart';
import 'package:frame_flow/utils/archive_path.dart';
import 'package:frame_flow/l10n/app_localizations.dart';

/// 瀑布流排序方式（菜单项）
enum _SortAction {
  nameAsc,
  nameDesc,
  timeNewest,
  timeOldest,
  sizeLargest,
  sizeSmallest,
  random,
  newPreferred,
}

/// 文件夹图片瀑布流浏览页
///
/// 卡片悬停时只显示一个右下角按钮，其行为由「删除行为」设置决定：
/// 排除播放或实际删除。
class FolderImagesScreen extends StatefulWidget {
  final String folderPath;

  /// 同名文件夹的其余路径。
  ///
  /// 移动端会把所有同名的本地文件夹归并为一个条目管理，浏览时需要把
  /// 这些路径的图片合并在一起展示；桌面端恒为空。
  final List<String> extraFolderPaths;

  /// 非空时表示正在浏览该压缩包内的图片
  final String? archivePath;

  const FolderImagesScreen({
    super.key,
    required this.folderPath,
    this.extraFolderPaths = const [],
    this.archivePath,
  });

  /// 本次浏览覆盖的全部文件夹路径（首个为主路径，用于排序/布局记忆）
  List<String> get allFolderPaths => [folderPath, ...extraFolderPaths];

  @override
  State<FolderImagesScreen> createState() => _FolderImagesScreenState();
}

class _FolderImagesScreenState extends State<FolderImagesScreen> {
  /// 全部图片（扫描结果）
  List<ImageItem> _allItems = [];

  /// 当前已显示在瀑布流中的图片
  List<ImageItem> _items = [];
  bool _isLoading = true;
  int? _selectedIndex;

  /// 每批加载的图片数量
  static const _pageSize = 30;

  /// 已加载到内存的图片数量（宽高比与预解码都已就绪）
  int _loadedCount = 0;

  /// 是否正在预加载（防止重复触发）
  bool _isPreloading = false;

  /// 当前排序方式（默认顺序）
  _SortAction _sortAction = _SortAction.nameAsc;

  /// 当前浏览格式；未单独设置过的文件夹跟随设置页默认值
  BrowseLayout _browseLayout = BrowseLayout.masonry;

  /// 批次代次：每次重新排序都自增，使跨越排序、尚在途中的旧批次作废，
  /// 避免把「旧顺序下的这一批已就绪」错误地记到新顺序的批次边界上。
  int _batchGeneration = 0;

  /// 上次加载时使用的展示方式，设置变化后需要重新扫描
  FileDisplayMode? _lastDisplayMode;

  @override
  void initState() {
    super.initState();
    _restoreSortMode();
    _restoreBrowseLayout();
    _loadImages();
    HardwareKeyboard.instance.addHandler(_hardwareKeyHandler);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final mode = Provider.of<SettingsProvider>(context).fileDisplayMode;
    if (_lastDisplayMode != null && _lastDisplayMode != mode) {
      _lastDisplayMode = mode;
      unawaited(_loadImages());
    } else {
      _lastDisplayMode = mode;
    }
  }

  /// 恢复该文件夹上次使用的排序方式；用户未选择过时跟随设置页的播放顺序
  void _restoreSortMode() {
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    final saved = settings.localSortFor(widget.folderPath);
    if (saved != null) {
      for (final action in _SortAction.values) {
        if (action.name == saved) {
          _sortAction = action;
          return;
        }
      }
    }
    _sortAction = _actionForPlayOrder(settings.playOrder);
  }

  /// 恢复该文件夹上次使用的浏览格式；未单独设置时跟随设置页默认值
  void _restoreBrowseLayout() {
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    _browseLayout =
        SettingsProvider.parseBrowseLayout(
          settings.localBrowseLayoutFor(widget.folderPath),
        ) ??
        settings.browseLayout;
  }

  /// 切换浏览格式，并记住到当前文件夹
  void _applyBrowseLayout(BrowseLayout layout) {
    if (layout == _browseLayout) return;
    setState(() {
      _browseLayout = layout;
      _selectedIndex = null;
    });
    Provider.of<SettingsProvider>(
      context,
      listen: false,
    ).setLocalBrowseLayout(widget.folderPath, layout);
  }

  /// 设置页播放顺序 → 瀑布流排序方式的映射
  static _SortAction _actionForPlayOrder(PlayOrder order) {
    switch (order) {
      case PlayOrder.sequential:
        return _SortAction.nameAsc;
      case PlayOrder.reverseSequential:
        return _SortAction.nameDesc;
      case PlayOrder.newestFirst:
        return _SortAction.timeNewest;
      case PlayOrder.oldestFirst:
        return _SortAction.timeOldest;
      case PlayOrder.sizeLargest:
        return _SortAction.sizeLargest;
      case PlayOrder.sizeSmallest:
        return _SortAction.sizeSmallest;
      case PlayOrder.random:
        return _SortAction.random;
      case PlayOrder.newPreferred:
        return _SortAction.newPreferred;
    }
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_hardwareKeyHandler);
    super.dispose();
  }

  /// 键盘快捷键：F11 切换全屏，ESC 返回文件夹列表
  ///
  /// [HardwareKeyboard] 会无条件调用所有已注册的 handler，而播放页也注册了
  /// F11/ESC，因此这里必须确认本页位于最上层，否则同一次按键会被两页各处理一次
  /// （先进全屏再退全屏，等于没反应；ESC 则会连着返回两层）。
  /// 全屏切换只由 F11 负责，ESC 只负责返回上一页，退全屏交给 PopScope 处理。
  bool _hardwareKeyHandler(KeyEvent event) {
    if (event is! KeyDownEvent) return false;
    if (ModalRoute.of(context)?.isCurrent != true) return false;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      // 加载（扫描）期间或暂无可播放图片时，重复按 Enter 直接忽略
      if (_isLoading || _items.isEmpty) return true;
      unawaited(_startPlaybackFrom(0));
      return true;
    }
    if (key == LogicalKeyboardKey.f11) {
      _toggleFullscreen();
      return true;
    }
    if (key == LogicalKeyboardKey.escape) {
      Navigator.of(context).maybePop();
      return true;
    }
    return false;
  }

  void _toggleFullscreen() {
    if (FullscreenService.instance.isFullscreen) {
      FullscreenService.instance.exit();
    } else {
      FullscreenService.instance.enter();
    }
  }

  Future<void> _loadImages() async {
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    final loadGeneration = ++_batchGeneration;
    List<ImageItem> loaded;
    if (widget.archivePath != null) {
      loaded = await ImageScanService.scanArchiveFolder(
        widget.archivePath!,
        settings,
      );
    } else if (settings.fileDisplayMode == FileDisplayMode.folderStructure) {
      // 结构展示：子文件夹 / 压缩包卡片与当前目录图片
      final unique = <String, ImageItem>{};
      for (final path in widget.allFolderPaths) {
        final entries = await ImageScanService.scanFolderEntries(
          path,
          settings,
        );
        for (final item in entries) {
          unique.putIfAbsent(item.key, () => item);
        }
      }
      loaded = unique.values.toList();
    } else {
      // 平铺展示：始终递归包含所有子文件夹（及压缩包内）的图片
      final unique = <String, ImageItem>{};
      for (final path in widget.allFolderPaths) {
        final scanned = await ImageScanService.scanFolder(
          path,
          settings,
          recursiveOverride: true,
          expandArchives: true,
        );
        for (final item in scanned) {
          unique.putIfAbsent(item.key, () => item);
        }
      }
      loaded = unique.values.toList();
    }
    if (!mounted || loadGeneration != _batchGeneration) return;
    setState(() {
      _allItems = loaded;
      _selectedIndex = null;
      // 首屏按当前排序方式排列（默认：文件名顺序）
      _applySortToAllItems();
      _items = _allItems.take(_pageSize).toList();
      // 图片不足一页时不要记成 30，否则 _loadMore 会取到空区间
      _loadedCount = _allItems.length.clamp(0, _pageSize);
      _isLoading = false;
    });
    await _bootstrapBatches();
  }

  /// 首批加载：先读出宽高比（决定卡片高度），再真正预解码像素，
  /// 最后预加载下一批，保证首屏与滚动时都无需等待。
  Future<void> _bootstrapBatches() async {
    await _loadAspectRatios(_items);
    // 预解码当前批，首屏没有滚动通知，必须主动解码
    unawaited(_precacheBatch(_items));
    // 预加载下一批，保证滚动时无需等待
    unawaited(_preloadNextBatch());
  }

  /// 预加载下一批：
  /// 1. 先读出该批的宽高比（决定卡片高度）
  /// 2. 真正解码像素（填充 ImageCache），这是消除滚动卡顿的关键
  /// 3. 两者都就绪后才把该批标记为"可显示"，避免卡片先按正方形渲染再重排跳变
  Future<void> _preloadNextBatch() async {
    if (_isPreloading) return;
    if (_loadedCount >= _allItems.length) return;
    _isPreloading = true;
    final generation = _batchGeneration;
    try {
      final start = _loadedCount;
      final end = (start + _pageSize).clamp(0, _allItems.length);
      final batch = _allItems.sublist(start, end);
      await _loadAspectRatios(batch);
      await _precacheBatch(batch);
      // 期间发生过重新排序：本批属于旧顺序，直接作废
      if (generation != _batchGeneration) return;
      // 宽高比与像素都已就绪，才允许 _loadMore 把这一批显示出来。
      // 预加载期间可能排除了图片，end 是旧列表长度下的下标，需要按当前
      // 列表重新收敛，避免超过 _allItems.length 后让分页无法结束。
      _loadedCount = end.clamp(_items.length, _allItems.length);
    } finally {
      _isPreloading = false;
    }
  }

  /// 滚动接近底部时：立即显示已预加载的图片，并预加载下一批
  void _loadMore() {
    if (_items.length >= _allItems.length) return;
    // 显示已预加载的图片（宽高比与像素都已就绪，无跳变、无卡顿）
    final newItems = _allItems.sublist(_items.length, _loadedCount);
    if (newItems.isNotEmpty) {
      setState(() {
        _items.addAll(newItems);
      });
    }
    // 预加载下一批
    unawaited(_preloadNextBatch());
  }

  /// 读取一批图片的宽高比，完成后一次性更新（避免频繁 setState）
  ///
  /// Android 端 MediaStore 已直接给出宽高比，只有未索引到尺寸的图片
  /// 才需要走文件解析，因此这里先过滤再解析。
  Future<void> _loadAspectRatios(List<ImageItem> batch) async {
    final pendingIndexes = <int>[];
    final pendingPaths = <String>[];
    for (var i = 0; i < batch.length; i++) {
      if (batch[i].aspectRatio == null &&
          batch[i].archiveToolRequirement == null) {
        pendingIndexes.add(i);
        pendingPaths.add(batch[i].displayImagePath);
      }
    }
    if (pendingPaths.isEmpty) return;

    final ratios = await ImageScanService.readAspectRatios(pendingPaths);
    if (!mounted) return;
    setState(() {
      // 建立 路径→索引 映射，避免逐项 indexWhere 导致 O(n²)
      final allIndexByPath = <String, int>{};
      for (var i = 0; i < _allItems.length; i++) {
        allIndexByPath[_allItems[i].path] = i;
      }
      final itemIndexByPath = <String, int>{};
      for (var i = 0; i < _items.length; i++) {
        itemIndexByPath[_items[i].path] = i;
      }

      for (var k = 0; k < pendingPaths.length; k++) {
        final ratio = ratios[k];
        if (ratio == null) continue;
        final i = pendingIndexes[k];
        final item = batch[i];
        final updated = item.copyWith(aspectRatio: ratio);
        // 更新全部列表
        final allIndex = allIndexByPath[item.path];
        if (allIndex != null) _allItems[allIndex] = updated;
        // 更新显示列表
        final index = itemIndexByPath[item.path];
        if (index != null) _items[index] = updated;
        // 同步 batch 内的对象，保证调用方能拿到带宽高比的新对象
        batch[i] = updated;
      }
    });
  }

  /// 预解码指定图片的像素，填充 [ImageCache]
  Future<void> _precacheBatch(List<ImageItem> batch) async {
    if (!mounted || batch.isEmpty) return;
    await MasonryImageGrid.precacheItems(batch, context);
  }

  // ── 排序 ──
  /// 按当前排序方式排列 [_allItems]
  ///
  /// 全部采用「先取键、再按键排序」：比较回调内只查表，不做文件 I/O，
  /// 也不重复转换文件名，几万张图排序也能瞬时完成。
  void _applySortToAllItems() {
    // 始终按分类排序：子文件夹在前、压缩包在中间、图片在最后；
    // 分类内部再按当前排序方式排列。
    final folders = <ImageItem>[];
    final archives = <ImageItem>[];
    final images = <ImageItem>[];
    for (final item in _allItems) {
      switch (item.kind) {
        case ImageItemKind.folder:
          folders.add(item);
        case ImageItemKind.archive:
          archives.add(item);
        case ImageItemKind.image:
          images.add(item);
      }
    }
    _sortPlainItems(folders);
    _sortPlainItems(archives);
    _sortPlainItems(images);
    _allItems = [...folders, ...archives, ...images];
  }

  /// 按当前排序方式排列同类条目
  void _sortPlainItems(List<ImageItem> items) {
    switch (_sortAction) {
      case _SortAction.nameAsc:
        sortByFileName(items, (item) => item.name);
      case _SortAction.nameDesc:
        sortByFileName(items, (item) => item.name, descending: true);
      case _SortAction.timeNewest:
        final times = [for (final item in items) _modifiedTimeOf(item)];
        _sortIndexed(items, (a, b) => times[b].compareTo(times[a]));
      case _SortAction.timeOldest:
        final times = [for (final item in items) _modifiedTimeOf(item)];
        _sortIndexed(items, (a, b) => times[a].compareTo(times[b]));
      case _SortAction.sizeLargest:
        final sizes = [for (final item in items) _sizeOf(item)];
        _sortIndexed(items, (a, b) => sizes[b].compareTo(sizes[a]));
      case _SortAction.sizeSmallest:
        final sizes = [for (final item in items) _sizeOf(item)];
        _sortIndexed(items, (a, b) => sizes[a].compareTo(sizes[b]));
      case _SortAction.random:
        items.shuffle();
      case _SortAction.newPreferred:
        SlideProvider.applyNewPreferredOrder(items);
    }
  }

  /// 按索引比较结果重排 [items]，比较回调内不再访问列表元素
  void _sortIndexed(List<ImageItem> items, int Function(int a, int b) compare) {
    final order = List<int>.generate(items.length, (i) => i)..sort(compare);
    final sorted = [for (final index in order) items[index]];
    items.setAll(0, sorted);
  }

  /// 读取文件大小；远端图片自带大小，本地图片回退到 File.lengthSync
  int _sizeOf(ImageItem item) {
    final known = item.size;
    if (known != null) return known;
    if (item.isArchiveEntry || item.isFolder) return 0;
    try {
      return File(item.path).lengthSync();
    } catch (_) {
      return 0;
    }
  }

  /// 读取文件修改时间：优先使用扫描时已读取的元数据，缺失时才读盘；
  /// 读取失败时按最早处理，保证排序结果稳定
  DateTime _modifiedTimeOf(ImageItem item) {
    final known = item.modifiedAt;
    if (known != null) return known;
    if (item.isArchiveEntry) return DateTime.fromMillisecondsSinceEpoch(0);
    try {
      return File(item.path).lastModifiedSync();
    } catch (_) {
      return DateTime.fromMillisecondsSinceEpoch(0);
    }
  }

  /// 重新排序并重建首屏批次（顺序变化后，后续批次需按新顺序重新加载）
  void _resort() {
    setState(() {
      _batchGeneration++;
      _selectedIndex = null;
      _applySortToAllItems();
      _items = _allItems.take(_pageSize).toList();
      _loadedCount = _allItems.length.clamp(0, _pageSize);
    });
    unawaited(_bootstrapBatches());
  }

  /// 应用菜单中选中的排序方式，并记住该文件夹的选择
  void _applySort(_SortAction action) {
    _sortAction = action;
    Provider.of<SettingsProvider>(
      context,
      listen: false,
    ).setLocalSort(widget.folderPath, action.name);
    _resort();
  }

  bool _isSortActive(_SortAction action) => _sortAction == action;

  PopupMenuItem<_SortAction> _sortMenuItem({
    required _SortAction action,
    required String label,
    required Widget Function(Color color) iconBuilder,
  }) {
    final selected = _isSortActive(action);
    final color = selected ? const Color(0xFFe94560) : Colors.white70;
    return PopupMenuItem<_SortAction>(
      value: action,
      child: Row(
        children: [
          SizedBox(
            width: 24,
            height: 24,
            child: Center(child: iconBuilder(color)),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(label)),
          if (selected) Icon(Icons.check, color: color, size: 18),
        ],
      ),
    );
  }

  /// 排序按钮的图标：直接显示当前选中的排序方式
  Widget _sortIcon(Color color) {
    return switch (_sortAction) {
      _SortAction.nameAsc => SortAlphabetIcon(ascending: true, color: color),
      _SortAction.nameDesc => SortAlphabetIcon(ascending: false, color: color),
      _SortAction.timeNewest => Icon(Icons.update, color: color),
      _SortAction.timeOldest => Icon(Icons.history, color: color),
      _SortAction.sizeLargest => Icon(Icons.south, color: color),
      _SortAction.sizeSmallest => Icon(Icons.north, color: color),
      _SortAction.random => Icon(Icons.shuffle, color: color),
      _SortAction.newPreferred => Icon(Icons.fiber_new, color: color),
    };
  }

  /// 排序入口：用一个按钮弹出 8 种排序方式，避免占用过多标题栏空间
  Widget _buildSortMenu(AppLocalizations loc) {
    return PopupMenuButton<_SortAction>(
      tooltip: loc.sortBy,
      icon: _sortIcon(Colors.white70),
      onSelected: _applySort,
      itemBuilder: (context) => [
        _sortMenuItem(
          action: _SortAction.nameAsc,
          label: loc.sortSequential,
          iconBuilder: (color) =>
              SortAlphabetIcon(ascending: true, color: color),
        ),
        _sortMenuItem(
          action: _SortAction.nameDesc,
          label: loc.sortReverse,
          iconBuilder: (color) =>
              SortAlphabetIcon(ascending: false, color: color),
        ),
        _sortMenuItem(
          action: _SortAction.timeNewest,
          label: loc.sortNewest,
          iconBuilder: (color) => Icon(Icons.update, color: color),
        ),
        _sortMenuItem(
          action: _SortAction.timeOldest,
          label: loc.sortOldest,
          iconBuilder: (color) => Icon(Icons.history, color: color),
        ),
        _sortMenuItem(
          action: _SortAction.sizeLargest,
          label: loc.sortLargest,
          iconBuilder: (color) => Icon(Icons.south, color: color),
        ),
        _sortMenuItem(
          action: _SortAction.sizeSmallest,
          label: loc.sortSmallest,
          iconBuilder: (color) => Icon(Icons.north, color: color),
        ),
        _sortMenuItem(
          action: _SortAction.random,
          label: loc.sortRandom,
          iconBuilder: (color) => Icon(Icons.shuffle, color: color),
        ),
        _sortMenuItem(
          action: _SortAction.newPreferred,
          label: loc.newPreferred,
          iconBuilder: (color) => Icon(Icons.fiber_new, color: color),
        ),
      ],
    );
  }

  // ── 单图操作 ──
  /// 从浏览列表移除图片，并同步预加载计数。
  ///
  /// _items 始终是 _allItems 的前缀；若移除的是已预加载范围内的图片，
  /// _loadedCount 也必须减少，否则末尾会出现 sublist 越界或加载提示不消失。
  void _removeFromLists(String path) {
    final index = _allItems.indexWhere((item) => item.path == path);
    if (index < 0) return;
    _allItems.removeAt(index);
    _items.removeWhere((item) => item.path == path);
    if (index < _loadedCount) _loadedCount--;
    _loadedCount = _loadedCount.clamp(_items.length, _allItems.length);
  }

  void _excludeImage(String path) {
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    settings.addExcludedPath(path);
    setState(() => _removeFromLists(path));
    _showSnack(AppLocalizations.of(context).excluded);
  }

  /// 卡片右下角按钮的统一行为：按「删除行为」设置执行排除播放或实际删除
  void _applyDeleteAction(ImageItem item) {
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    final loc = AppLocalizations.of(context);
    if (item.isFolder) {
      if (settings.deleteAction == DeleteAction.exclude) {
        unawaited(_excludeFolder(item));
      } else {
        unawaited(_confirmAndDeleteFolder(item));
      }
      return;
    }
    if (item.isArchive) {
      if (settings.deleteAction == DeleteAction.exclude) {
        unawaited(_excludeArchive(item));
      } else {
        unawaited(_confirmAndDeleteArchive(item));
      }
      return;
    }
    if (item.isArchiveEntry && settings.deleteAction == DeleteAction.delete) {
      _showSnack(loc.archiveEntryDeleteUnsupported);
      return;
    }
    if (settings.deleteAction == DeleteAction.exclude) {
      _excludeImage(item.path);
    } else {
      unawaited(_deleteImage(item));
    }
  }

  Future<void> _deleteImage(ImageItem item) async {
    final ok = await MediaStoreService.deleteToTrash([item.path]);
    if (!mounted) return;
    if (!ok) {
      _showSnack(AppLocalizations.of(context).deleteFailed);
      return;
    }
    setState(() => _removeFromLists(item.path));
    _showSnack(AppLocalizations.of(context).deletedToTrash);
  }

  /// 整体排除子文件夹内所有图片（含嵌套子文件夹与压缩包内图片）
  Future<void> _excludeFolder(ImageItem item) async {
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    final images = await ImageScanService.scanFolder(
      item.path,
      settings,
      recursiveOverride: true,
      expandArchives: true,
      includeExcluded: true,
    );
    settings.addExcludedPaths(images.map((entry) => entry.path));
    if (!mounted) return;
    setState(() {
      _selectedIndex = null;
      _removeFromLists(item.path);
    });
    _showSnack(AppLocalizations.of(context).subfolderExcluded);
  }

  /// 整体排除压缩包内所有图片
  Future<void> _excludeArchive(ImageItem item) async {
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    if (item.archiveToolRequirement != null) {
      // 无法读取内容的压缩包直接排除压缩包本身
      settings.addExcludedPath(item.path);
    } else {
      final images = await ImageScanService.scanArchiveFolder(
        item.path,
        settings,
        includeExcluded: true,
      );
      settings.addExcludedPaths(images.map((entry) => entry.path));
    }
    if (!mounted) return;
    setState(() {
      _selectedIndex = null;
      _removeFromLists(item.path);
    });
    _showSnack(AppLocalizations.of(context).archiveExcluded);
  }

  Future<bool> _confirmDelete({
    required String title,
    required String message,
  }) async {
    final loc = AppLocalizations.of(context);
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(loc.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: TextButton.styleFrom(foregroundColor: Colors.redAccent),
            child: Text(loc.deleteImage),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  Future<void> _confirmAndDeleteFolder(ImageItem item) async {
    final loc = AppLocalizations.of(context);
    final confirmed = await _confirmDelete(
      title: loc.confirmDeleteFolderTitle,
      message: loc.confirmDeleteFolderMessage(item.name),
    );
    if (!confirmed || !mounted) return;
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    var ok = await MediaStoreService.deleteToTrash([item.path]);
    if (!ok) {
      // 部分平台不支持直接删除目录，退回逐个删除其中的图片与压缩包
      final items = await ImageScanService.scanFolder(
        item.path,
        settings,
        recursiveOverride: true,
        expandArchives: true,
        includeExcluded: true,
      );
      final paths = <String>{};
      for (final child in items) {
        final parts = ArchivePath.parse(child.path);
        paths.add(parts?.archivePath ?? child.path);
      }
      if (paths.isNotEmpty) {
        ok = await MediaStoreService.deleteToTrash(paths.toList());
      }
    }
    if (!mounted) return;
    if (!ok) {
      _showSnack(loc.deleteFailed);
      return;
    }
    setState(() {
      _selectedIndex = null;
      _removeFromLists(item.path);
    });
    _showSnack(loc.subfolderDeleted);
  }

  Future<void> _confirmAndDeleteArchive(ImageItem item) async {
    final loc = AppLocalizations.of(context);
    final confirmed = await _confirmDelete(
      title: loc.confirmDeleteArchiveTitle,
      message: loc.confirmDeleteArchiveMessage(item.name),
    );
    if (!confirmed || !mounted) return;
    final ok = await MediaStoreService.deleteToTrash([item.path]);
    if (!mounted) return;
    if (!ok) {
      _showSnack(loc.deleteFailed);
      return;
    }
    setState(() {
      _selectedIndex = null;
      _removeFromLists(item.path);
    });
    _showSnack(loc.archiveDeleted);
  }

  /// 进入子文件夹或压缩包内的图片展示
  Future<void> _openEntry(ImageItem item) async {
    if (!item.isFolder && !item.isArchive) return;
    if (item.archiveToolRequirement != null) {
      _showSnack(
        AppLocalizations.of(
          context,
        ).archiveToolRequirementText(item.archiveToolRequirement),
      );
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => FolderImagesScreen(
          folderPath: item.path,
          archivePath: item.isArchive ? item.path : null,
        ),
      ),
    );
    if (mounted) {
      await _loadImages();
    }
  }

  /// 卡片短按：文件夹/压缩包卡片进入下一层；图片按既有短按行为处理
  void _handleCardTap(int index) {
    if (index < 0 || index >= _items.length) return;
    final item = _items[index];
    final isMobile = Platform.isAndroid || Platform.isIOS;
    if (!item.isPlainImage) {
      if (!isMobile) {
        unawaited(_openEntry(item));
        return;
      }
      final settings = Provider.of<SettingsProvider>(context, listen: false);
      if (settings.mobileTapAction == MobileTapAction.play ||
          _selectedIndex == index) {
        unawaited(_openEntry(item));
      } else {
        setState(() => _selectedIndex = index);
      }
      return;
    }
    if (!isMobile) {
      unawaited(_startPlaybackFrom(index));
      return;
    }
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    if (settings.mobileTapAction == MobileTapAction.play ||
        _selectedIndex == index) {
      unawaited(_startPlaybackFrom(index));
    } else {
      setState(() => _selectedIndex = index);
    }
  }

  /// 长按：文件夹/压缩包卡片进入下一层；图片沿用原有长按行为
  void _handleCardLongPress(int index) {
    if (index < 0 || index >= _items.length) return;
    final item = _items[index];
    final isMobile = Platform.isAndroid || Platform.isIOS;
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    if (!item.isPlainImage) {
      if (isMobile && settings.mobileTapAction == MobileTapAction.play) {
        // 与图片一致：长按用于选中并显示操作按钮
        setState(() => _selectedIndex = index);
      } else {
        unawaited(_openEntry(item));
      }
      return;
    }
    if (isMobile && settings.mobileTapAction == MobileTapAction.play) {
      setState(() => _selectedIndex = index);
      return;
    }
    unawaited(_startPlaybackFrom(index));
  }

  /// 当前展示页的播放列表：
  /// - 压缩包页面：包内所有图片
  /// - 结构展示：跟随「播放时包含子文件夹」设置（关闭时只播放当前目录图片）
  /// - 平铺展示：当前展示的所有图片（本身已递归包含子文件夹）
  Future<List<ImageItem>> _playbackImages() async {
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    if (widget.archivePath != null) {
      return _allItems.where((item) => item.isPlainImage).toList();
    }
    if (settings.fileDisplayMode == FileDisplayMode.folderStructure) {
      final unique = <String, ImageItem>{};
      for (final path in widget.allFolderPaths) {
        final scanned = await ImageScanService.scanFolder(path, settings);
        for (final item in scanned) {
          unique.putIfAbsent(item.key, () => item);
        }
      }
      final images = unique.values.toList();
      _sortPlainItems(images);
      return images;
    }
    return _allItems.where((item) => item.isPlainImage).toList();
  }

  /// 从瀑布流指定卡片进入幻灯播放
  Future<void> _startPlaybackFrom(int index) async {
    if (index < 0 || index >= _items.length) return;
    final item = _items[index];
    if (!item.isPlainImage) {
      await _openEntry(item);
      return;
    }
    final playback = await _playbackImages();
    if (!mounted || playback.isEmpty) return;
    final slideProvider = Provider.of<SlideProvider>(context, listen: false);
    slideProvider.setImages(playback, followListOrder: true);
    // 排序后重新定位被点中的图片；理论上必然能找到，兜底回到第一张
    final startIndex = slideProvider.images.indexWhere(
      (image) => image.path == item.path,
    );
    slideProvider.goToImage(startIndex >= 0 ? startIndex : 0);
    slideProvider.startPlay();
    setState(() => _selectedIndex = null);
    openPlayerScreen(context);
  }

  /// 顶栏播放按钮：从第一张可播放图片开始
  Future<void> _startPlayback() async {
    final playback = await _playbackImages();
    if (!mounted || playback.isEmpty) return;
    final slideProvider = Provider.of<SlideProvider>(context, listen: false);
    slideProvider.setImages(playback, followListOrder: true);
    slideProvider.goToImage(0);
    slideProvider.startPlay();
    setState(() => _selectedIndex = null);
    openPlayerScreen(context);
  }

  void _showSnack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), duration: const Duration(seconds: 2)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    // 卡片右下角按钮的图标/颜色/提示随「删除行为」设置变化，需要随设置重建
    final settings = Provider.of<SettingsProvider>(context, listen: true);
    final deleteExcludes = settings.deleteAction == DeleteAction.exclude;
    // 返回上一页时先退出全屏，避免带着无边框全屏窗口回到上一页
    return PopScope(
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) FullscreenService.instance.exit();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            widget.archivePath != null
                ? _getLastPathSegment(widget.archivePath!)
                : (Platform.isAndroid
                      ? _getLastPathSegment(widget.folderPath)
                      : widget.folderPath),
            overflow: TextOverflow.ellipsis,
          ),
          centerTitle: true,
          backgroundColor: const Color(0xFF16213e),
          actions: [
            if (_items.isNotEmpty) ...[
              IconButton(
                tooltip: loc.startPlay,
                icon: const Icon(Icons.play_arrow),
                onPressed: () => unawaited(_startPlayback()),
              ),
              BrowseLayoutMenuButton(
                value: _browseLayout,
                onSelected: _applyBrowseLayout,
              ),
              _buildSortMenu(loc),
            ],
          ],
        ),
        body: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : _items.isEmpty
            ? Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.image, size: 64, color: Colors.grey),
                    const SizedBox(height: 16),
                    Text(
                      loc.noImagesInFolder,
                      style: const TextStyle(color: Colors.grey, fontSize: 16),
                    ),
                  ],
                ),
              )
            : MasonryImageGrid(
                items: _items,
                fileListInfo: settings.fileListInfo,
                layout: _browseLayout,
                selectedIndex: _selectedIndex,
                hasMore: _items.length < _allItems.length,
                onLoadMore: _loadMore,
                onTap: _handleCardTap,
                onLongPress: _handleCardLongPress,
                onDelete: (index) {
                  _applyDeleteAction(_items[index]);
                  if (mounted) setState(() => _selectedIndex = null);
                },
                singleActionOverlay: true,
                singleActionIcon: deleteExcludes
                    ? Icons.block
                    : Icons.delete_outline,
                singleActionColor: deleteExcludes
                    ? Colors.orange
                    : Colors.redAccent,
                singleActionTooltip: deleteExcludes
                    ? loc.excludeFromPlay
                    : loc.deleteImage,
              ),
      ),
    );
  }

  /// 提取路径的最后一级目录名（兼容 / 和 \ 分隔符）
  String _getLastPathSegment(String path) {
    var clean = path;
    while (clean.endsWith('/') || clean.endsWith('\\')) {
      clean = clean.substring(0, clean.length - 1);
    }
    final lastIndex = clean.lastIndexOf(RegExp(r'[/\\]'));
    return lastIndex >= 0 ? clean.substring(lastIndex + 1) : clean;
  }
}

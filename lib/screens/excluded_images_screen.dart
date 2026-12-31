import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:frame_flow/models/image_item.dart';
import 'package:frame_flow/providers/settings_provider.dart';
import 'package:frame_flow/services/copy_service.dart';
import 'package:frame_flow/services/directory_picker_service.dart';
import 'package:frame_flow/services/fullscreen_service.dart';
import 'package:frame_flow/services/image_formats.dart';
import 'package:frame_flow/services/image_scan_service.dart';
import 'package:frame_flow/services/media_store_service.dart';
import 'package:frame_flow/widgets/masonry_image_grid.dart';
import 'package:frame_flow/utils/archive_path.dart';
import 'package:frame_flow/l10n/app_localizations.dart';

class ExcludedImagesScreen extends StatefulWidget {
  const ExcludedImagesScreen({super.key, this.folderName, this.paths});

  /// 分组名称（手机端为目录名，桌面端为完整路径），为空时显示通用标题
  final String? folderName;

  /// 只显示这些已排除文件；为空时显示全部已排除文件
  final List<String>? paths;

  @override
  State<ExcludedImagesScreen> createState() => _ExcludedImagesScreenState();
}

class _ExcludedImagesScreenState extends State<ExcludedImagesScreen> {
  List<ImageItem> _excludedItems = [];
  bool _isLoading = true;
  int? _selectedIndex;

  /// 每批处理的图片数量，避免一次性读取过多元数据/解码过多图片
  static const _batchSize = 30;

  @override
  void initState() {
    super.initState();
    _loadExcludedImages();
    HardwareKeyboard.instance.addHandler(_hardwareKeyHandler);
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

  void _loadExcludedImages() {
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    // 从某个已排除分组进入时只显示该分组的文件
    final source = widget.paths ?? settings.excludedPaths;
    final items = <ImageItem>[];
    final seen = <String>{};
    for (final path in source) {
      if (!seen.add(path)) continue;
      if (ArchivePath.isArchiveEntryPath(path)) {
        items.add(
          ImageItem(
            name: ArchivePath.displayName(path),
            path: path,
            size: null,
          ),
        );
        continue;
      }
      // 无法读取内容的压缩包会以压缩包自身路径作为排除标记，不属于图片
      if (isSupportedArchivePath(path)) continue;
      final file = File(path);
      if (file.existsSync()) {
        items.add(
          ImageItem(name: path.split(Platform.pathSeparator).last, path: path),
        );
      }
    }
    setState(() {
      _excludedItems = items;
      _isLoading = false;
    });
    // 分批读取宽高比并预解码像素，滚动时无需等待
    unawaited(_loadMetadataAndPrecache(items));
  }

  /// 分批读取宽高比并预解码像素。
  /// 逐张调用会为每张图创建一个 isolate，这里改为按批读取；
  /// 同时真正把像素解码进 ImageCache，
  /// 否则滚动到新卡片时仍需现场解码，表现为卡顿。
  Future<void> _loadMetadataAndPrecache(List<ImageItem> items) async {
    // 建立 路径→索引 映射，避免每批都做一次 indexWhere 全表扫描
    final indexByPath = <String, int>{};
    for (var i = 0; i < _excludedItems.length; i++) {
      indexByPath[_excludedItems[i].path] = i;
    }

    for (var start = 0; start < items.length; start += _batchSize) {
      if (!mounted) return;
      final end = (start + _batchSize).clamp(0, items.length);
      final batch = items.sublist(start, end);

      // 已带宽高比的项无需再解析
      final pendingIndexes = <int>[];
      final pendingPaths = <String>[];
      for (var i = 0; i < batch.length; i++) {
        if (batch[i].aspectRatio == null) {
          pendingIndexes.add(i);
          pendingPaths.add(batch[i].path);
        }
      }

      if (pendingPaths.isNotEmpty) {
        final ratios = await ImageScanService.readAspectRatios(pendingPaths);
        if (!mounted) return;
        setState(() {
          for (var k = 0; k < pendingPaths.length; k++) {
            final ratio = ratios[k];
            if (ratio == null) continue;
            final i = pendingIndexes[k];
            final item = batch[i];
            final index = indexByPath[item.path];
            if (index == null) continue;
            final updated = item.copyWith(
              name: item.name,
              path: item.path,
              aspectRatio: ratio,
            );
            _excludedItems[index] = updated;
            batch[i] = updated;
          }
        });
      }
      // 宽高比已就绪，再预解码像素
      await _precacheBatch(batch);
    }
  }

  /// 预解码一批图片的像素，填充 [ImageCache]
  Future<void> _precacheBatch(List<ImageItem> batch) async {
    if (!mounted) return;
    await MasonryImageGrid.precacheAll(
      batch.map((e) => e.path).toList(),
      context,
    );
  }

  // ── 单图操作 ──
  void _restoreImage(String path) {
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    settings.removeExcludedPath(path);
    setState(() => _excludedItems.removeWhere((item) => item.path == path));
    _showSnack(AppLocalizations.of(context).imageRestored);
  }

  Future<void> _deleteImage(ImageItem item) async {
    if (item.isArchiveEntry) {
      _showSnack(AppLocalizations.of(context).archiveEntryDeleteUnsupported);
      return;
    }
    final ok = await MediaStoreService.deleteToTrash([item.path]);
    if (!mounted) return;
    if (!ok) {
      _showSnack(AppLocalizations.of(context).deleteFailed);
      return;
    }
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    settings.removeExcludedPath(item.path);
    setState(() => _excludedItems.removeWhere((i) => i.path == item.path));
    _showSnack(AppLocalizations.of(context).deletedToTrash);
  }

  Future<void> _moveImage(ImageItem item) async {
    if (item.isArchiveEntry) {
      _showSnack(AppLocalizations.of(context).archiveEntryMoveUnsupported);
      return;
    }
    // Android 用 SAF 选择可写目录（tree uri），其他平台用 FilePicker 选择路径
    final result = await _pickDestination();
    if (result == null) return;
    if (!mounted) return;
    final loc = AppLocalizations.of(context);
    final name = item.name;
    final existing = await MediaStoreService.existingNames(result, {name});
    if (!mounted) return;
    final plan = await CopyService.resolveConflicts(
      context,
      title: loc.moveTo,
      names: [name],
      existing: existing,
      batch: false,
    );
    if (!mounted || plan.cancelled || plan.skip.contains(name)) return;
    final ok = await MediaStoreService.moveFiles(result, [
      item.path,
    ], overwriteNames: plan.replace);
    if (!mounted) return;
    if (!ok) {
      _showSnack(loc.moveFailed);
      return;
    }
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    settings.removeExcludedPath(item.path);
    setState(() => _excludedItems.removeWhere((i) => i.path == item.path));
  }

  Future<void> _copyImage(ImageItem item) async {
    // Android 用 SAF 选择可写目录（tree uri），其他平台用 FilePicker 选择路径
    final result = await _pickDestination();
    if (result == null) return;
    if (!mounted) return;
    final loc = AppLocalizations.of(context);
    final name = item.name;
    final existing = await MediaStoreService.existingNames(result, {name});
    if (!mounted) return;
    final plan = await CopyService.resolveConflicts(
      context,
      title: loc.copyTo,
      names: [name],
      existing: existing,
      batch: false,
    );
    if (!mounted || plan.cancelled || plan.skip.contains(name)) return;
    final ok = item.isArchiveEntry
        ? await CopyService.copyArchiveEntry(
            item,
            result,
            displayName: name,
            overwrite: plan.replace.contains(name),
          )
        : await MediaStoreService.copyFiles(
            result,
            [item.path],
            overwriteNames: plan.replace,
          );
    if (!mounted) return;
    if (ok) {
      _showSnack(loc.copySuccess);
    } else {
      _showSnack(loc.copyFailed);
    }
  }

  /// 选择移动/复制目标目录。
  /// Android 用原生 SAF 返回 content:// tree uri；其他平台用 FilePicker 返回路径。
  /// @return 目标标识（tree uri 或路径），取消返回 null
  Future<String?> _pickDestination() async {
    if (Platform.isAndroid) {
      return MediaStoreService.pickDestinationDir();
    }
    return DirectoryPickerService.pickDirectory();
  }

  // ── 批量操作 ──
  Future<void> _restoreAll() async {
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    // 只恢复当前页面展示的文件（分组页进入时可能只是全部已排除文件的一部分）
    settings.removeExcludedPaths(_excludedItems.map((e) => e.path).toList());
    setState(() => _excludedItems.clear());
    _showSnack(AppLocalizations.of(context).allImagesRestored);
  }

  Future<void> _deleteAll() async {
    final paths = _excludedItems.map((e) => e.path).toList();
    final realPaths = [
      for (final path in paths)
        if (!ArchivePath.isArchiveEntryPath(path)) path,
    ];
    final ok = realPaths.isEmpty
        ? true
        : await MediaStoreService.deleteToTrash(realPaths);
    if (!mounted) return;
    if (!ok) {
      _showSnack(AppLocalizations.of(context).deleteFailed);
      return;
    }
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    settings.removeExcludedPaths(paths);
    setState(() => _excludedItems.clear());
    _showSnack(AppLocalizations.of(context).deletedAllToTrash);
  }

  Future<void> _moveAll() async {
    final loc = AppLocalizations.of(context);
    final items = List<ImageItem>.from(_excludedItems);
    // 压缩包内图片没有独立文件路径，不能参与批量移动；全部都是时直接提示。
    final movable = [
      for (final item in items)
        if (!item.isArchiveEntry) item,
    ];
    if (movable.isEmpty) {
      _showSnack(loc.archiveEntryMoveUnsupported);
      return;
    }
    final result = await _pickDestination();
    if (result == null) return;
    if (!mounted) return;
    final names = [for (final item in movable) item.name];
    final existing = await MediaStoreService.existingNames(
      result,
      names.toSet(),
    );
    if (!mounted) return;
    final plan = await CopyService.resolveConflicts(
      context,
      title: loc.moveTo,
      names: names,
      existing: existing,
      batch: true,
    );
    if (!mounted || plan.cancelled) return;
    final moving = [
      for (var i = 0; i < movable.length; i++)
        if (!plan.skip.contains(names[i])) movable[i],
    ];
    if (moving.isEmpty) return;
    final ok = await MediaStoreService.moveFiles(result, [
      for (final item in moving) item.path,
    ], overwriteNames: plan.replace);
    if (!mounted) return;
    if (!ok) {
      _showSnack(loc.moveFailed);
      return;
    }
    final movedPaths = [for (final item in moving) item.path];
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    settings.removeExcludedPaths(movedPaths);
    setState(
      () =>
          _excludedItems.removeWhere((item) => movedPaths.contains(item.path)),
    );
    _showSnack(loc.movedAllTo);
  }

  Future<void> _copyAll() async {
    final result = await _pickDestination();
    if (result == null) return;
    if (!mounted) return;
    final items = List<ImageItem>.from(_excludedItems);
    final loc = AppLocalizations.of(context);
    final names = [for (final item in items) item.name];
    final existing = await MediaStoreService.existingNames(
      result,
      names.toSet(),
    );
    if (!mounted) return;
    final plan = await CopyService.resolveConflicts(
      context,
      title: loc.copyTo,
      names: names,
      existing: existing,
      batch: true,
    );
    if (!mounted || plan.cancelled) return;
    final copying = [
      for (var i = 0; i < items.length; i++)
        if (!plan.skip.contains(names[i])) items[i],
    ];
    if (copying.isEmpty) return;
    final realItems = [
      for (final item in copying)
        if (!item.isArchiveEntry) item,
    ];
    final archiveItems = [
      for (final item in copying)
        if (item.isArchiveEntry) item,
    ];
    var ok = true;
    if (realItems.isNotEmpty) {
      ok = await MediaStoreService.copyFiles(result, [
        for (final item in realItems) item.path,
      ], overwriteNames: plan.replace);
    }
    for (final item in archiveItems) {
      final copied = await CopyService.copyArchiveEntry(
        item,
        result,
        displayName: item.name,
        overwrite: plan.replace.contains(item.name),
      );
      if (!copied) ok = false;
    }
    if (!mounted) return;
    if (ok) {
      _showSnack(loc.copiedAllTo);
    } else {
      _showSnack(loc.copyFailed);
    }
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
    // 返回上一页时先退出全屏，避免带着无边框全屏窗口回到上一页
    return PopScope(
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) FullscreenService.instance.exit();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.folderName ?? loc.excludedFolder),
          centerTitle: true,
          backgroundColor: const Color(0xFF16213e),
          actions: [
            if (_excludedItems.isNotEmpty) ...[
              IconButton(
                icon: const Icon(Icons.undo, color: Colors.greenAccent),
                tooltip: loc.restoreAll,
                onPressed: _restoreAll,
              ),
              IconButton(
                icon: const Icon(Icons.delete_outline, color: Colors.red),
                tooltip: loc.deleteAll,
                onPressed: _deleteAll,
              ),
              IconButton(
                icon: const Icon(
                  Icons.drive_file_move_outline,
                  color: Colors.lightBlue,
                ),
                tooltip: loc.moveAllTo,
                onPressed: _moveAll,
              ),
              IconButton(
                icon: const Icon(Icons.content_copy, color: Colors.white),
                tooltip: loc.copyAllTo,
                onPressed: _copyAll,
              ),
            ],
          ],
        ),
        body: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : _excludedItems.isEmpty
            ? Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.inbox, size: 64, color: Colors.grey),
                    const SizedBox(height: 16),
                    Text(
                      loc.noExcludedImages,
                      style: const TextStyle(color: Colors.grey, fontSize: 16),
                    ),
                  ],
                ),
              )
            : MasonryImageGrid(
                items: _excludedItems,
                selectedIndex: _selectedIndex,
                onTap: (index) {
                  setState(() {
                    _selectedIndex = _selectedIndex == index ? null : index;
                  });
                },
                onPrimaryAction: (index) {
                  _restoreImage(_excludedItems[index].path);
                  if (mounted) setState(() => _selectedIndex = null);
                },
                onDelete: (index) {
                  _deleteImage(_excludedItems[index]);
                  if (mounted) setState(() => _selectedIndex = null);
                },
                onMove: (index) {
                  _moveImage(_excludedItems[index]);
                  if (mounted) setState(() => _selectedIndex = null);
                },
                onCopy: (index) {
                  _copyImage(_excludedItems[index]);
                },
                primaryIcon: Icons.undo,
                primaryColor: Colors.greenAccent,
                primaryTooltip: loc.restore,
              ),
      ),
    );
  }
}

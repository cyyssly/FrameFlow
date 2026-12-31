import 'dart:io';
import 'package:flutter/material.dart';

/// 语言选项索引
enum AppLanguage {
  system(0, '跟随系统', Locale('en', 'US')),
  zhCN(1, '简体中文', Locale('zh', 'CN')),
  en(2, 'English', Locale('en', 'US')),
  zhTW(3, '繁體中文', Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'));

  final int value;
  final String label;
  final Locale locale;
  const AppLanguage(this.value, this.label, this.locale);
}

/// 轻量级国际化支持（简体中文 / English / 繁體中文）
class AppLocalizations {
  final Locale locale;

  AppLocalizations(this.locale);

  /// 语言代码
  String get languageCode => locale.languageCode;
  String get scriptCode => locale.scriptCode ?? '';

  /// 是否为简体中文
  bool get isZhCN => languageCode == 'zh' && scriptCode != 'Hant';

  /// 是否为繁体中文
  bool get isZhTW => languageCode == 'zh' && scriptCode == 'Hant';

  /// 是否为英文
  bool get isEn => languageCode == 'en';

  /// 根据固定语言索引创建实例
  static AppLocalizations fromIndex(int langIndex) {
    switch (langIndex) {
      case 1:
        return AppLocalizations(const Locale('zh', 'CN'));
      case 2:
        return AppLocalizations(const Locale('en', 'US'));
      case 3:
        return AppLocalizations(
          const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'),
        );
      default:
        return AppLocalizations(_systemLocale());
    }
  }

  /// 根据系统语言创建实例
  static AppLocalizations of(BuildContext context) {
    return AppLocalizations(Localizations.localeOf(context));
  }

  static Locale _systemLocale() {
    final loc = Platform.localeName;
    if (loc.startsWith('zh')) {
      if (loc.contains('TW') || loc.contains('HK') || loc.contains('MO')) {
        return const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant');
      }
      return const Locale('zh', 'CN');
    }
    return const Locale('en', 'US');
  }

  // ──────────── 翻译 ────────────

  String get appName => _t('FrameFlow', 'FrameFlow', 'FrameFlow');
  String get appTitle => 'FrameFlow';
  String get homeTitle => 'FrameFlow';

  // 首页
  String get startPlay => _t('开始播放', 'Start', '開始播放');
  String get selectAlbum => _t('选择相册', 'Albums', '選擇相冊');
  String get selectFolder => _t('选择图片', 'Select Photos', '選擇圖片');
  String get settings => _t('设置', 'Settings', '設置');
  String get scanning => _t('正在扫描图片...', 'Scanning...', '正在掃描圖片...');

  // 相册选择页
  String get selectAlbumTitle => _t('选择相册', 'Albums', '選擇相冊');
  String get selectFolderTitle => _t('选择图片', 'Select Photos', '選擇圖片');
  String get addAlbum => _t('添加相册', 'Add Album', '添加相冊');
  String get addFolder => _t('添加文件夹', 'Add Folder', '添加文件夾');
  String get excludeAll => _t('全部排除', 'Exclude All', '全部排除');
  String get playFolder => _t('播放此文件夹', 'Play This Folder', '播放此資料夾');
  String get pleaseAddAlbum => _t('请添加相册', 'Add Albums', '請添加相冊');
  String get pleaseAddFolder => _t('请添加文件夹', 'Add Folders', '請添加文件夾');
  String get confirm => _t('确定', 'OK', '確定');
  String get cancel => _t('取消', 'Cancel', '取消');

  // 多媒体库
  String get mediaLibraries => _t('媒体库', 'Libraries', '媒體庫');
  String get activeLibraryHint =>
      _t('点击切换或管理媒体库', 'Tap to switch or manage libraries', '點擊切換或管理媒體庫');
  String get newLibrary => _t('新建库', 'New Library', '新建庫');
  String get renameLibrary => _t('重命名', 'Rename', '重新命名');
  String get deleteLibrary => _t('删除库', 'Delete Library', '刪除庫');
  String get libraryNameHint =>
      _t('例如：风景、家庭、壁纸', 'e.g. Scenery, Family, Wallpapers', '例如：風景、家庭、壁紙');
  String libraryItemCount(int local, int shared) => _t(
    '$local 个文件夹 · $shared 个共享',
    '$local folders · $shared shared',
    '$local 個資料夾 · $shared 個共享',
  );
  String get confirmDeleteLibrary => _t(
    '删除库不会删除文件，确定删除？',
    'Deleting a library keeps your files. Delete it?',
    '刪除庫不會刪除檔案，確定刪除？',
  );
  String get noLibrariesHint => _t(
    '还没有媒体库，点击下方按钮新建一个',
    'No libraries yet. Create one below.',
    '還沒有媒體庫，點擊下方按鈕新建一個',
  );
  String get hideLibrary => _t('隐藏', 'Hide', '隱藏');
  String get unhideLibrary => _t('取消隐藏', 'Unhide', '取消隱藏');
  String get showHiddenLibraries =>
      _t('显示隐藏媒体库', 'Show Hidden Libraries', '顯示隱藏媒體庫');
  String get showHiddenLibrariesDesc => _t(
    '开启后，已隐藏的媒体库会以半透明样式出现在库列表中',
    'When on, hidden libraries appear in the list with reduced opacity',
    '開啟後，已隱藏的媒體庫會以半透明樣式出現在庫列表中',
  );
  String get hiddenLibrariesCollapsed => _t(
    '隐藏的媒体库已折叠，可在设置中开启「显示隐藏媒体库」',
    'Hidden libraries are collapsed. Enable "Show Hidden Libraries" in Settings.',
    '隱藏的媒體庫已折疊，可在設定中開啟「顯示隱藏媒體庫」',
  );

  // 播放页
  String get noImages => _t('没有图片', 'No Images', '沒有圖片');
  String get imageLoadFailed => _t('图片加载失败', 'Load Failed', '圖片加載失敗');
  String get unknownDate => _t('未知日期', 'Unknown Date', '未知日期');

  // 设置页
  String get settingsTitle => _t('设置', 'Settings', '設置');
  String get languageLabel => _t('语言', 'Language', '語言');
  String get systemLang => _t('跟随系统', 'System', '跟隨系統');
  String get playOrderMode => _t('播放顺序', 'Play Order', '播放順序');
  String get playSettings => _t('播放设置', 'Playback', '播放設置');
  String get sequential => _t('顺序播放', 'Sequential', '順序播放');
  String get playReverse => _t('逆序播放', 'Reverse', '逆序播放');
  String get randomPlay => _t('随机播放', 'Random', '隨機播放');
  String get newestFirst => _t('由新到旧', 'Newest First', '由新到舊');
  String get oldestFirst => _t('由旧到新', 'Oldest First', '由舊到新');
  String get largestFirst => _t('由大到小', 'Largest First', '由大到小');
  String get smallestFirst => _t('由小到大', 'Smallest First', '由小到大');
  String get newPreferred => _t('新图优先', 'New Preferred', '新圖優先');
  String get loopPlay => _t('循环播放', 'Loop', '循環播放');
  String get loopPlayDesc =>
      _t('关闭：播完停止；开启：首尾循环', 'Off: stop at end; On: loop', '關閉：播完停止；開啟：首尾循環');
  String get autoPlay => _t('自动播放', 'Auto Play', '自動播放');
  String get autoPlayDesc =>
      _t('进入应用后立即开始播放幻灯片', 'Start slideshow on launch', '進入應用後立即開始播放幻燈片');
  String get minute => _t('分钟', 'min', '分鐘');
  String get toggleFullscreen => _t('全屏切换', 'Toggle Fullscreen', '全屏切換');
  String get interval => _t('换片时间', 'Interval', '換片時間');
  String get imageDisplay => _t('图片显示', 'Display', '圖片顯示');
  String get fitMode => _t('填充模式', 'Fit Mode', '填充模式');
  String get contain => _t('适应窗口', 'Contain', '適應窗口');
  String get cover => _t('填满窗口', 'Cover', '填滿窗口');
  String get original => _t('原图大小', 'Original', '原圖大小');
  String get backgroundColorLabel => _t('背景底色', 'Background', '背景底色');
  String get black => _t('黑色', 'Black', '黑色');
  String get darkGray => _t('深灰', 'Dark Gray', '深灰');
  String get white => _t('白色', 'White', '白色');
  String get orientationLabel => _t('屏幕方向', 'Orientation', '屏幕方向');
  String get landscape => _t('横屏', 'Landscape', '橫屏');
  String get portrait => _t('竖屏', 'Portrait', '豎屏');
  String get followSystem => _t('跟随系统', 'System', '跟隨係統');
  String get followImage => _t('跟随图片', 'Follow Image', '跟隨圖片');
  String get transitionAnimation => _t('切换动画', 'Transition', '切換動畫');
  String get none => _t('无动画', 'None', '無動畫');
  String get fade => _t('淡入淡出', 'Fade', '淡入淡出');
  String get slideLeft => _t('左右滑动', 'Slide Left', '左右滑動');
  String get slideUp => _t('上下滑动', 'Slide Up', '上下滑動');
  String get animDuration => _t('动画时长', 'Duration', '動畫時長');
  String get windowFullscreen => _t('工具栏', 'Toolbar', '工具欄');
  String get startFullscreen => _t('播放时自动全屏', 'Auto Fullscreen', '播放時自動全屏');
  String get hideToolbarLabel => _t('自动隐藏工具栏', 'Hide Toolbar', '自動隱藏工具欄');
  String get hideToolbarDesc => _t(
    '一段时间无操作自动隐藏上下工具栏',
    'Auto-hide controls after idle',
    '一段時間無操作自動隱藏上下工具欄',
  );
  String get hideDelay => _t('隐藏延迟', 'Hide Delay', '隱藏延遲');
  String get keepOnPause => _t('暂停时保持工具栏', 'Keep on Pause', '暫停時保持工具欄');
  String get keepOnPauseDesc => _t(
    '暂停播放时不自动隐藏播放工具栏',
    'Keep controls visible when paused',
    '暫停播放時不自動隱藏播放工具欄',
  );
  String get closeToTray =>
      _t('关闭时最小化到托盘', 'Minimize to Tray on Close', '關閉時最小化到托盤');
  String get closeToTrayDesc => _t(
    '关闭窗口时收起到系统托盘继续运行，以便其他内网终端浏览本机图片',
    'Keep running in the system tray when the window is closed so other LAN devices can keep browsing your photos',
    '關閉窗口時收起到系統托盤繼續運行，以便其他內網終端瀏覽本機圖片',
  );
  String get trayShowWindow => _t('显示主界面', 'Show Window', '顯示主界面');
  String get trayExit => _t('退出 FrameFlow', 'Exit FrameFlow', '退出 FrameFlow');
  String get closeWindow => _t('关闭窗口', 'Close Window', '關閉視窗');

  // 内网共享：远程操作权限
  String get allowRemoteExclude =>
      _t('允许远程排除播放', 'Allow Remote Exclude', '允許遠端排除播放');
  String get allowRemoteExcludeDesc => _t(
    '仅排除播放，不会实际删除，可一键恢复',
    'Exclude from playback only; files are never deleted and can be restored',
    '僅排除播放，不會實際刪除，可一鍵恢復',
  );
  String get allowRemoteCopy => _t('允许下载', 'Allow Downloads', '允許下載');
  String get allowRemoteCopyDesc => _t(
    '允许内网其他终端下载本机图片',
    'Allow other devices on the LAN to download images from this device',
    '允許內網其他終端下載本機圖片',
  );
  String get remoteExcludeFailed => _t(
    '远程排除失败，请确认共享终端已开启该功能',
    'Remote exclude failed; make sure it is enabled on the sharing device',
    '遠端排除失敗，請確認共享終端已開啟該功能',
  );
  String get filesAndDirs => _t('文件管理', 'File Management', '文件管理');
  String get fileDisplayMode => _t('文件展示方式', 'Display Mode', '檔案展示方式');
  String get fileDisplayModeStructure =>
      _t('按子文件夹结构展示', 'Subfolder Structure', '按子文件夾結構展示');
  String get fileDisplayModeFlat => _t('全部平铺展示', 'Flat View', '全部平鋪展示');
  String get fileDisplayModeDesc => _t(
    '按子文件夹结构展示：子文件夹与压缩包以卡片形式显示；全部平铺展示：所有子文件夹中的图片平铺在一起',
    'Subfolder Structure shows subfolders and archives as cards; Flat View shows all images from subfolders together',
    '按子文件夾結構展示：子文件夾與壓縮包以卡片形式顯示；全部平鋪展示：所有子文件夾中的圖片平鋪在一起',
  );
  String get recursiveScan =>
      _t('播放时包含子文件夹', 'Include Subfolders When Playing', '播放時包含子文件夾');
  String get recursiveScanDesc => _t(
    '仅影响播放：开启后播放文件夹时包含子文件夹中的图片；浏览与添加文件夹始终包含子文件夹',
    'Playback only: include images in subfolders when playing a folder; browsing and adding folders always include subfolders',
    '僅影響播放：開啟後播放文件夾時包含子文件夾中的圖片；瀏覽與添加文件夾始終包含子文件夾',
  );
  String get confirmDeleteFolderTitle =>
      _t('确认删除文件夹', 'Delete Folder', '確認刪除文件夾');
  String confirmDeleteFolderMessage(String name) => _t(
    '确定要删除子文件夹「$name」及其中的所有图片吗？',
    'Delete subfolder "$name" and all images inside?',
    '確定要刪除子文件夾「$name」及其中的所有圖片嗎？',
  );
  String get confirmDeleteArchiveTitle =>
      _t('确认删除压缩包', 'Delete Archive', '確認刪除壓縮包');
  String confirmDeleteArchiveMessage(String name) =>
      _t('确定要删除压缩包「$name」吗？', 'Delete archive "$name"?', '確定要刪除壓縮包「$name」嗎？');
  String get subfolderExcluded => _t('文件夹已排除播放', 'Folder excluded', '文件夾已排除播放');
  String get subfolderDeleted => _t('文件夹已删除', 'Folder deleted', '文件夾已刪除');
  String get archiveExcluded => _t('压缩包已排除播放', 'Archive excluded', '壓縮包已排除播放');
  String get archiveDeleted => _t('压缩包已删除', 'Archive deleted', '壓縮包已刪除');
  String get archiveEntryDeleteUnsupported => _t(
    '压缩包内图片不支持单独删除',
    'Images inside archives cannot be deleted individually',
    '壓縮包內圖片不支持單獨刪除',
  );
  String get archiveEntryMoveUnsupported => _t(
    '压缩包内图片不支持单独移动',
    'Images inside archives cannot be moved individually',
    '壓縮包內圖片不支持單獨移動',
  );
  String get archiveNeedsWinRar => _t(
    '必须在本机安装 WinRAR 才能解压该文件',
    'WinRAR must be installed to open this file',
    '必須在本機安裝 WinRAR 才能解壓該檔案',
  );
  String get archiveNeeds7Zip => _t(
    '必须在本机安装 7-Zip 才能解压该文件',
    '7-Zip must be installed to open this file',
    '必須在本機安裝 7-Zip 才能解壓該檔案',
  );
  String get archiveNeedsWinRarOr7Zip => _t(
    '必须在本机安装 WinRAR 或 7-Zip 才能解压该文件',
    'WinRAR or 7-Zip must be installed to open this file',
    '必須在本機安裝 WinRAR 或 7-Zip 才能解壓該檔案',
  );
  String archiveToolRequirementText(String? requirement) {
    switch (requirement) {
      case '7zip':
        return archiveNeeds7Zip;
      case 'winrar':
        return archiveNeedsWinRar;
      default:
        return archiveNeedsWinRarOr7Zip;
    }
  }

  String get browseLayout => _t('浏览格式', 'Browse Layout', '瀏覽格式');
  String get browseLayoutMasonry => _t('瀑布流', 'Masonry', '瀑布流');
  String get browseLayoutSquare => _t('正方形', 'Square', '正方形');
  String get browseLayoutLandscape4x3 =>
      _t('横屏 4:3', 'Landscape 4:3', '橫屏 4:3');
  String get browseLayoutLandscape16x9 =>
      _t('横屏 16:9', 'Landscape 16:9', '橫屏 16:9');
  String get browseLayoutPortrait3x4 => _t('竖屏 3:4', 'Portrait 3:4', '豎屏 3:4');
  String get browseLayoutPortrait9x16 =>
      _t('竖屏 9:16', 'Portrait 9:16', '豎屏 9:16');
  String get fileListInfo => _t('文件列表信息', 'File List Info', '文件列表信息');
  String get fileListInfoDesc => _t(
    '选中项显示在卡片下方',
    'Show the selected field under each grid card',
    '選中項顯示在卡片下方',
  );
  String get fileListInfoNone => _t('不显示', 'None', '不顯示');
  String get fileListInfoName => _t('文件名', 'Name', '文件名');
  String get fileListInfoNameDateSize =>
      _t('文件名+日期+大小', 'Name + Date + Size', '文件名+日期+大小');
  String get showImageInfo => _t('图片信息显示', 'Show Info', '圖片信息顯示');
  String get showImageInfoDesc => _t(
    '文件名/文件大小/分辨率/当前页码',
    'Name / Size / Resolution / Page',
    '文件名/文件大小/分辨率/當前頁碼',
  );
  String get controlsLabel => _t('快捷键与控制', 'Controls', '快捷鍵與控制');
  String get wheelSwitch => _t('滚轮行为', 'Scroll Wheel', '滾輪行為');
  String get wheelSwitchImage => _t('切换图片', 'Switch Image', '切換圖片');
  String get wheelZoom => _t('缩放图片', 'Zoom', '縮放圖片');
  String get ctrlWheelZoomHint =>
      _t('Ctrl+滚轮：缩放图片', 'Ctrl + Wheel: Zoom', 'Ctrl+滾輪：縮放圖片');
  String get ctrlWheelSwitchHint =>
      _t('Ctrl+滚轮：切换图片', 'Ctrl + Wheel: Switch Image', 'Ctrl+滾輪：切換圖片');
  String get mobileTapBehavior => _t('短按行为', 'Tap Action', '短按行為');
  String get mobileTapPlay => _t('播放', 'Play', '播放');
  String get mobileTapSelect => _t('选中', 'Select', '選中');
  String get mobileTapPlayDesc => _t('长按选中', 'Long press to select', '長按選中');
  String get mobileTapSelectDesc =>
      _t('长按或再次短按播放', 'Long press or tap again to play', '長按或再次短按播放');

  // Windows 桌面端：右键菜单与默认打开方式
  /// 注册到系统注册表的右键菜单项文字（写入注册表后需重装才会更新）
  String get contextMenuOpenWith =>
      _t('用 FrameFlow 打开', 'Open with FrameFlow', '用 FrameFlow 開啟');

  /// ProgID 的文件类型显示名（出现在「打开方式」等系统界面）
  String get imageFileTypeName =>
      _t('FrameFlow 图片文件', 'FrameFlow Image', 'FrameFlow 圖片檔案');

  /// 「默认应用」列表中展示的应用说明
  String get imageBrowserDescription =>
      _t('FrameFlow 图片浏览器', 'FrameFlow image viewer', 'FrameFlow 圖片瀏覽器');
  String get addToContextMenu =>
      _t('添加到右键菜单', 'Add to Context Menu', '添加到右鍵菜單');
  String get addToContextMenuDesc => _t(
    '在支持图片格式的右键菜单中增加一项：用 FrameFlow 打开',
    'Add "Open with FrameFlow" to the context menu of supported image formats',
    '在支援圖片格式的右鍵菜單中增加一項：用 FrameFlow 打開',
  );
  String get contextMenuFailed =>
      _t('操作失败，请检查系统权限', 'Failed. Check system permissions', '操作失敗，請檢查系統權限');
  String get setDefaultApp => _t('设为默认打开程序', 'Set as Default App', '設為預設開啟程式');
  String get setDefaultAppDesc => _t(
    '请在系统默认应用 > 照片查看器 > 选中 FrameFlow',
    'Choose FrameFlow in Default Apps > Photo Viewer',
    '請在系統預設應用程式 > 照片檢視器 > 選中 FrameFlow',
  );
  String get defaultAppOpen => _t('去设置', 'Open Settings', '前往設定');
  String get defaultAppSettingsOpened => _t(
    '已打开系统「默认应用」页面，请在其中选择 FrameFlow',
    'Default Apps opened. Please choose FrameFlow there.',
    '已開啟系統「預設應用程式」頁面，請在其中選擇 FrameFlow',
  );
  String get deleteBehavior => _t('删除行为', 'Delete', '刪除行為');
  String get ctrlDelDeleteHint =>
      _t('Ctrl+Del：实际删除', 'Ctrl + Del: Delete File', 'Ctrl+Del：實際刪除');
  String get ctrlDelExcludeHint =>
      _t('Ctrl+Del：排除播放', 'Ctrl + Del: Exclude', 'Ctrl+Del：排除播放');
  String get excludeFromPlay => _t('排除播放', 'Exclude', '排除播放');
  String get removeFromManage => _t('取消管理', 'Remove from Management', '取消管理');
  String get deleteFile => _t('实际删除', 'Delete File', '實際刪除');
  String get second => _t('秒', 's', '秒');
  String get deleteFromDisk => _t('从磁盘删除', 'Delete from Disk', '從磁盤刪除');
  String get playbackComplete => _t('播放完毕', 'Playback Complete', '播放完畢');
  String get allImagesPlayed =>
      _t('所有图片已播放完毕', 'All images have been shown', '所有圖片已播放完畢');
  String get confirmExclude => _t('确认排除', 'Confirm Exclude', '確認排除');
  String get confirmDelete => _t('确认删除', 'Confirm Delete', '確認刪除');
  String confirmDeleteMsg(String action) =>
      _t('确定要$action这张图片吗？', 'Delete this image?', '確定要$action這張圖片嗎？');
  String get deleteFailed =>
      _t('文件删除失败，可能被其他程序占用', 'Delete failed: file in use', '文件刪除失敗，可能被其他程序佔用');
  String get excluded => _t('图片已排除播放', 'Image excluded', '圖片已排除播放');
  String get deleted => _t('图片已删除', 'Image deleted', '圖片已刪除');
  String get shortcutTitle => _t('内置快捷键', 'Shortcuts', '內置快捷鍵');

  /// 快捷键条目：按键 + 操作说明（按语言选用对应的分隔符）。
  String shortcutItem(String key, String desc) =>
      _t('$key：$desc', '$key: $desc', '$key：$desc');
  String get spaceKey => _t('空格', 'Space', '空格');
  String get playPause => _t('播放/暂停', 'Play / Pause', '播放/暫停');
  String get previous => _t('上一张', 'Previous', '上一張');
  String get next => _t('下一张', 'Next', '下一張');
  String get exitFullscreen => _t('退出全屏', 'Exit Fullscreen', '退出全屏');
  String get exitPlayback => _t('退出播放', 'Exit Playback', '退出播放');
  String get enterFullscreen => _t('全屏', 'Fullscreen', '全屏');
  String get rotate => _t('旋转', 'Rotate', '旋轉');
  String get rotateRight => _t('向右旋转', 'Rotate Right', '向右旋轉');
  String get rotateLeft => _t('向左旋转', 'Rotate Left', '向左旋轉');
  String get zoomIn => _t('放大', 'Zoom In', '放大');
  String get zoomOut => _t('缩小', 'Zoom Out', '縮小');
  String get fitScreen => _t('适应屏幕', 'Fit Screen', '適應屏幕');
  String get customIntervalLabel =>
      _t('自定义换片时间：', 'Custom interval:', '自訂換片時間：');
  String get errorRange => _t(
    '须为大于1且小于65535的整数',
    'Enter a number between 2 and 65534',
    '須為大於1且小於65535的整數',
  );
  String get msgSelectFolderFirst =>
      _t('请先设置要播放幻灯的图片目录', 'Select folders first', '請先設置要播放幻燈的圖片目錄');
  String get msgReselectFolder =>
      _t('选定的目录下没有图片，请重新选择', 'No images, please reselect', '選定目錄下沒有圖片，請重新選擇');
  String get msgScanError =>
      _t('扫描图片失败，请重试', 'Scan failed, please retry', '掃描圖片失敗，請重試');
  String get msgAutoScanError => _t('自动扫描失败', 'Auto-scan failed', '自動掃描失敗');
  String get back => _t('返回', 'Back', '返回');

  // 其余页面补充
  String get selectDirWithImages =>
      _t('请选择一个包含图片的目录', 'Select a folder with images', '請選擇一個包含圖片的目錄');
  String get unknown => _t('未知', 'Unknown', '未知');
  String get deleteFileLabel => _t('删除文件', 'Delete File', '刪除文件');
  String get needPermissionToRead =>
      _t('需要存储权限才能读取图片', 'Storage permission required', '需要存儲權限才能讀取圖片');
  String imagesTotal(int c) => _t('共 $c 张图片', '$c images', '共 $c 張圖片');
  String imagesCount(int c) => _t('$c 张图片', '$c images', '$c 張圖片');
  String includesImages(int c) =>
      _t('包含 $c 张图片', 'Includes $c images', '包含 $c 張圖片');
  String filesCount(int c) => _t('包含$c个文件', '$c files', '包含$c個文件');
  String folderContentCount(int subfolders, int files) {
    // 没有子文件夹时省略“0 个子文件夹”，只报告文件数量
    if (subfolders <= 0) return filesCount(files);
    return _t(
      '包含$subfolders个子文件夹，共$files个文件',
      '$subfolders subfolders, $files files',
      '包含$subfolders個子文件夾，共$files個文件',
    );
  }

  // 消息
  String msgScanComplete(int c) =>
      _t('扫描完成，共 $c 张图片', 'Done: $c images', '掃描完成，共 $c 張圖片');
  String get msgNoImages => _t('选定的目录下没有图片', 'No images found', '選定目錄下沒有圖片');
  String get msgAddFolderFirst => _t('请先添加文件夹', 'Add folders first', '請先添加文件夾');
  String get msgNeedPermission =>
      _t('需要存储读取权限', 'Permission required', '需要存儲讀取權限');
  String get msgNoAlbumsFound =>
      _t('未找到包含图片的相册', 'No albums found', '未找到包含圖片的相冊');
  String msgScanFailed(Object e) => _t('扫描失败: $e', 'Failed: $e', '掃描失敗: $e');

  // 排除图片浏览
  String get excludedFolder => _t('已排除的图片', 'Excluded Images', '已排除的圖片');
  String get noExcludedImages =>
      _t('没有已排除的图片', 'No excluded images', '沒有已排除的圖片');
  String get imageRestored => _t('图片已恢复', 'Image restored', '圖片已恢復');
  String get allImagesRestored =>
      _t('所有图片已恢复', 'All images restored', '所有圖片已恢復');
  String get restoreAll => _t('恢复全部', 'Restore All', '恢復全部');
  String get restoreFiles => _t('恢复文件', 'Restore Files', '恢復檔案');
  String get deleteFiles => _t('删除文件', 'Delete Files', '刪除檔案');
  String get excludeFolderVirtual => _t('已排除的文件', 'Excluded Files', '已排除的文件');
  String get excludedFilesSection => _t('已排除文件', 'Excluded Files', '已排除文件');
  String get deleteImage => _t('删除', 'Delete', '刪除');
  String get moveTo => _t('移动到', 'Move To', '移動到');
  String get copyTo => _t('复制到', 'Copy To', '複製到');
  String get restore => _t('恢复', 'Restore', '恢復');
  String get deleteAll => _t('删除全部', 'Delete All', '刪除全部');
  String get moveAllTo => _t('全部移动到', 'Move All To', '全部移動到');
  String get copyAllTo => _t('全部复制到', 'Copy All To', '全部複製到');
  String get deletedAll => _t('全部已删除', 'All deleted', '全部已刪除');
  String get movedAllTo => _t('已全部移动', 'All moved', '已全部移動');
  String get copiedAllTo => _t('已全部复制', 'All copied', '已全部複製');
  String get moveFailed => _t('移动失败', 'Move failed', '移動失敗');
  String get copyFailed => _t('复制失败', 'Copy failed', '複製失敗');
  String get copySuccess => _t('复制成功', 'Copied', '複製成功');
  String get lastCopyDestination => _t('上次使用的目录', 'Last Folder', '上次使用的目錄');
  String get changeDestination => _t('更换目录', 'Change Folder', '更換目錄');
  String get startCopy => _t('开始复制', 'Start Copy', '開始複製');
  String get copyCancelled => _t('已取消复制', 'Copy cancelled', '已取消複製');
  String get replaceFile => _t('替换', 'Replace', '取代');
  String get skipFile => _t('跳过', 'Skip', '略過');
  String get replaceAll => _t('全部替换', 'Replace All', '全部取代');
  String get skipAll => _t('全部跳过', 'Skip All', '全部略過');
  String get replaceThis => _t('替换本张', 'Replace This', '取代本張');
  String get skipThis => _t('跳过本张', 'Skip This', '略過本張');
  String conflictSingle(String name) => _t(
    '目标位置已存在同名文件「$name」，是否替换？',
    '"$name" already exists at the destination. Replace it?',
    '目標位置已存在同名檔案「$name」，是否取代？',
  );
  String conflictBatch(int conflicts, int total) => _t(
    '本次共 $total 张图片，其中 $conflicts 张在目标位置存在同名文件。',
    '$conflicts of $total images already exist at the destination.',
    '本次共 $total 張圖片，其中 $conflicts 張在目標位置存在同名檔案。',
  );
  String copyingFiles(int done, int total) =>
      _t('正在复制 $done/$total', 'Copying $done/$total', '正在複製 $done/$total');
  String get deletedToTrash => _t('已移入回收站', 'Moved to trash', '已移入回收站');
  String get deletedAllToTrash =>
      _t('全部已移入回收站', 'All moved to trash', '全部已移入回收站');

  // 文件夹图片浏览
  String get noImagesInFolder =>
      _t('此文件夹中没有图片', 'No images in this folder', '此文件夾中沒有圖片');
  String get sortBy => _t('排序', 'Sort', '排序');
  String get sortSequential => _t('顺序', 'Ascending', '順序');
  String get sortReverse => _t('逆序', 'Descending', '逆序');
  String get sortNewest => _t('最新', 'Newest', '最新');
  String get sortOldest => _t('最旧', 'Oldest', '最舊');
  String get sortSmallest => _t('最小', 'Smallest', '最小');
  String get sortLargest => _t('最大', 'Largest', '最大');
  String get sortRandom => _t('随机', 'Random', '隨機');

  // 帮助页
  String get help => _t('帮助', 'Help', '幫助');
  String get helpDocSection => _t('说明文档', 'Documentation', '說明文檔');
  String get helpAboutSection => _t('关于', 'About', '關於');
  String get helpSponsorSection => _t('赞助', 'Sponsor', '贊助');
  String get helpGroupPlay => _t('播放控制', 'Playback', '播放控制');
  String get helpGroupDisplay => _t('图片显示', 'Image Display', '圖片顯示');
  String get helpGroupTransition => _t('切换动画', 'Transitions', '切換動畫');
  String get helpGroupFullscreen =>
      _t('全屏与工具栏', 'Fullscreen & Toolbar', '全屏與工具欄');
  String get helpGroupFolders => _t('多目录与图片管理', 'Folders & Images', '多目錄與圖片管理');
  String get helpPlayOrder => _t(
    '多种播放顺序：顺序、逆序、由新到旧、由旧到新、由大到小、由小到大、随机、新图优先',
    'Play orders: ascending, descending, newest first, oldest first, largest first, smallest first, random, new-first',
    '多種播放順序：順序、逆序、由新到舊、由舊到新、由大到小、由小到大、隨機、新圖優先',
  );
  String get helpLoopAuto => _t(
    '循环播放与自动播放可分别开关',
    'Loop and auto-play can be toggled separately',
    '循環播放與自動播放可分別開關',
  );
  String get helpInterval => _t(
    '换片时间可调：预设 1 秒～10 分钟，也可自定义（2～65534 秒）',
    'Interval: presets from 1s to 10min, or a custom value (2–65534s)',
    '換片時間可調：預設 1 秒～10 分鐘，也可自訂（2～65534 秒）',
  );
  String get helpPauseZoom => _t(
    '可随时暂停/继续；放大查看时自动暂停，点击播放即切到下一张',
    'Pause or resume anytime; auto-pauses while zoomed, next slide on play',
    '可隨時暫停/繼續；放大檢視時自動暫停，點擊播放即切到下一張',
  );
  String get helpFitMode => _t(
    '填充模式：适应窗口、填满窗口、原图大小',
    'Fit modes: fit window, fill window, original size',
    '填充模式：適應窗口、填滿窗口、原圖大小',
  );
  String get helpBackground =>
      _t('背景色：黑色、深灰、白色', 'Background: black, dark gray, white', '背景色：黑色、深灰、白色');
  String get helpOrientation => _t(
    '屏幕方向：横屏、竖屏、跟随系统、跟随图片',
    'Orientation: landscape, portrait, follow system, follow image',
    '螢幕方向：橫屏、豎屏、跟隨系統、跟隨圖片',
  );
  String get helpZoomPan => _t(
    '缩放与平移：滚轮、触控板捏合或手势缩放（1～5 倍），放大后可左键拖动，右键呼出放大/缩小/适应屏幕/旋转菜单',
    'Zoom & pan: wheel, trackpad pinch or gestures (1x–5x); left-drag to pan, right-click for the zoom/reset/rotate menu',
    '縮放與平移：滾輪、觸控板捏合或手勢縮放（1～5 倍），放大後可左鍵拖動，右鍵呼出放大/縮小/適應屏幕/旋轉選單',
  );
  String get helpWheel => _t(
    '鼠标滚轮可设为切换图片或缩放图片，按住 Ctrl（或 Shift）滚动执行相反操作',
    'The wheel can switch or zoom; hold Ctrl (or Shift) to do the opposite',
    '滑鼠滾輪可設為切換圖片或縮放圖片，按住 Ctrl（或 Shift）滾動執行相反操作',
  );
  String get helpTransition => _t(
    '淡入淡出、左右滑动、上下滑动、无动画',
    'Fade, slide horizontally, slide vertically, none',
    '淡入淡出、左右滑動、上下滑動、無動畫',
  );
  String get helpAnimDuration => _t(
    '动画时长 0.1～1.0 秒可调',
    'Animation duration adjustable from 0.1s to 1.0s',
    '動畫時長 0.1～1.0 秒可調',
  );
  String get helpFullscreen => _t(
    'Windows 支持真·全屏，可设置进入播放时自动全屏',
    'True fullscreen on Windows; can enter fullscreen automatically',
    'Windows 支援真·全屏，可設定進入播放時自動全屏',
  );
  String get helpToolbar => _t(
    '工具栏可自动隐藏（延迟可调），也可设置为暂停时保持显示',
    'The toolbar auto-hides with an adjustable delay, or stays while paused',
    '工具欄可自動隱藏（延遲可調），也可設定為暫停時保持顯示',
  );
  String get helpFolders => _t(
    '可添加多个文件夹，可选择是否包含子文件夹，自动去重并统计数量',
    'Add multiple folders, optionally include subfolders, with de-duplication and counts',
    '可添加多個文件夾，可選擇是否包含子文件夾，自動去重並統計數量',
  );
  String get helpFormats => _t(
    '支持 JPG、JPEG、PNG、WebP、BMP、GIF 等常见格式',
    'Supports JPG, JPEG, PNG, WebP, BMP, GIF and more',
    '支援 JPG、JPEG、PNG、WebP、BMP、GIF 等常見格式',
  );
  String get helpExclude => _t(
    '排除播放：把不想看的图片移出播放列表（不删除文件），已排除的图片可恢复或实际删除，也可以移动或者复制到其他位置；排除结果会保留，重新进入文件夹或重新播放时不再出现',
    'Exclude: remove images from the playlist without deleting files; excluded images can be restored or deleted, and can also be moved or copied elsewhere; exclusions persist when you revisit the folder or restart playback',
    '排除播放：把不想看的圖片移出播放列表（不刪除檔案），已排除的圖片可恢復或實際刪除，也可以移動或者複製到其他位置；排除結果會保留，重新進入文件夾或重新播放時不再出現',
  );
  String get helpBrowse => _t(
    '瀑布流浏览：点击任意图片或点击右上角播放按钮，即可按当前文件夹排序播放幻灯',
    'Grid browsing: tap any image or the play button in the top-right to start slides in the folder\'s current sort order',
    '瀑布流瀏覽：點擊任意圖片或點擊右上角播放按鈕，即可按當前文件夾排序播放幻燈',
  );
  String get helpSort => _t(
    '瀑布流右上角提供顺序、逆序、最新、最旧、最大、最小、随机、新图优先 8 种排序，本地与共享文件夹一致；未手动选择时默认跟随设置页的播放顺序',
    'The grid sort menu offers ascending, descending, newest, oldest, largest, smallest, random and new-first, for both local and shared folders; until you pick one, it follows the play order from settings',
    '瀑布流右上角提供順序、逆序、最新、最舊、最大、最小、隨機、新圖優先 8 種排序，本地與共享文件夾一致；未手動選擇時默認跟隨設定頁的播放順序',
  );
  String get helpWaterfallPlay => _t(
    '从瀑布流进入播放时按当前排序顺序播放；从其他入口进入则按设置页的播放顺序',
    'Playback started from the grid follows its current sort; other entries use the play order from settings',
    '從瀑布流進入播放時按當前排序順序播放；從其他入口進入則按設定頁的播放順序',
  );
  String get helpGroupShare => _t('内网共享', 'LAN Sharing', '內網共享');
  String get helpShareOverview => _t(
    '同一网络下的设备可互相读取共享文件夹，直接播放或复制，无需先拷贝照片',
    'Devices on the same network can read shared folders and play or copy images directly, no copying required',
    '同一網絡下的裝置可互相讀取共享文件夾，直接播放或複製，無需先拷貝照片',
  );
  String get helpShareHost => _t(
    '共享方：在内网共享页开启开关并选择要共享的文件夹；停留在该页可保持服务在线',
    'Host: enable sharing and pick folders on the LAN Sharing page; stay on that page to keep the service online',
    '共享方：在內網共享頁開啟開關並選擇要共享的文件夾；停留在該頁可保持服務在線',
  );
  String get helpShareClient => _t(
    '接收方：在选择图片页添加共享源，选择对方文件夹后即可与本机文件夹混合播放',
    'Client: add a share source on the Select Photos page, then play local and shared folders together',
    '接收方：在選擇圖片頁新增共享來源，選擇對方文件夾後即可與本機文件夾混合播放',
  );
  String get helpCopyImages => _t(
    '共享图片支持复制：桌面端悬停、移动端选中后可复制单张，标题栏的复制按钮可一次复制整个文件夹',
    'Shared images can be copied: hover on desktop or select on mobile to copy one image, or use the toolbar button to copy the whole folder',
    '共享圖片支援複製：桌面端懸停、移動端選中後可複製單張，標題欄的複製按鈕可一次複製整個文件夾',
  );
  String get helpInfoDisplay => _t(
    '可显示文件名、大小、分辨率与页码，并支持自动隐藏',
    'Shows file name, size, resolution and page number, with auto-hide',
    '可顯示檔案名稱、大小、解析度與頁碼，並支援自動隱藏',
  );
  String get helpVersionLabel => _t('版本', 'Version', '版本');
  String get helpGitHub =>
      _t('GitHub 项目主页', 'GitHub Repository', 'GitHub 專案主頁');
  String get helpSisterAppTitle =>
      _t('姐妹应用：SteamFlow', 'Sister App: SteamFlow', '姊妹應用：SteamFlow');
  String get helpSisterAppDesc => _t(
    'SteamFlow 是同一作者开发的跨平台视频幻灯片应用。图片用 FrameFlow，视频用 SteamFlow。',
    'SteamFlow is a cross-platform video slideshow app by the same author. Photos with FrameFlow, videos with SteamFlow.',
    'SteamFlow 是同一作者開發的跨平台視頻幻燈片應用。圖片用 FrameFlow，視頻用 SteamFlow。',
  );
  String get helpSponsorDesc => _t(
    '本应用完全免费、无广告，如果它帮到了你，欢迎赞助支持。',
    'This app is completely free and ad-free. If it helps you, a donation is welcome.',
    '本應用完全免費、無廣告，如果它幫到了你，歡迎贊助支持。',
  );
  String get helpSponsorButton => _t('打开赞助页面', 'Open Sponsor Page', '打開贊助頁面');

  // 局域网共享
  String get lanSharePageTitle => _t('内网共享', 'LAN Sharing', '內網共享');
  String get lanShareKeepAwakeHint => _t(
    '停留在该页面时手机会保持常亮，以便其他终端读取播放本机共享的文件',
    'The screen stays awake while this page is open so other devices can read your shared files',
    '停留在該頁面時手機會保持常亮，以便其他終端讀取播放本機共享的文件',
  );
  String get lanShareFolderSwitchHint => _t(
    '关闭开关后该文件夹不会共享给其他设备',
    'Turn off to stop sharing this folder',
    '關閉開關後該文件夾不會共享給其他設備',
  );
  String get localFoldersSection => _t('本地文件夹', 'Local Folders', '本地文件夾');
  String get sharedFoldersSection => _t('共享文件夹', 'Shared Folders', '共享文件夾');
  String get addShareSource => _t('添加共享源', 'Add Shared Source', '添加共享源');
  String get lanSelectSharedFoldersHint =>
      _t('选择要添加的共享文件夹', 'Select shared folders to add', '選擇要添加的共享文件夾');
  String get playLocalFolders =>
      _t('播放全部本地文件夹', 'Play all local folders', '播放全部本地文件夾');
  String get playSharedFolders =>
      _t('播放全部共享文件夹', 'Play all shared folders', '播放全部共享文件夾');
  String get excludeLocalFolders =>
      _t('排除全部本地文件夹', 'Exclude all local folders', '排除全部本地文件夾');
  String get excludeSharedFolders =>
      _t('排除全部共享文件夹', 'Exclude all shared folders', '排除全部共享文件夾');
  String get lanReconnectFolder => _t('重新连接', 'Reconnect', '重新連接');
  String get lanReconnectAll => _t('重新连接全部', 'Reconnect all', '重新連接全部');
  String readingSharedFolder(String name) => _t(
    '正在读取「$name」共享文件夹……',
    'Reading shared folder "$name"...',
    '正在讀取「$name」共享文件夾……',
  );

  /// 本机地址行：标题与首个地址同行，多个地址以换行分隔
  String lanLocalAddressWith(String addresses) =>
      _t('本机地址：$addresses', 'Local address: $addresses', '本機地址：$addresses');
  String get lanShareBatteryHint => _t(
    '如果觉得屏幕常亮太耗电，您可以返回主界面，或者手动关闭屏幕。但这些操作均可能导致断连，具体情况与手机品牌和省电策略相关，您可在自己的手机上测试。',
    'If keep-awake drains too much battery, you can return to the home screen or turn off the screen manually. Either action may cause a disconnect; the behavior depends on your phone brand and power-saving policy, so test it on your own device.',
    '如果覺得屏幕常亮太耗電，您可以返回主界面，或者手動關閉屏幕。但這些操作均可能導致斷連，具體情況與手機品牌和省電策略相關，您可在自己的手機上測試。',
  );
  String get lanShareTitle => _t('共享本机图片', 'Share This Device', '共享本機圖片');
  String get lanShareDesc => _t(
    '允许同一内网中的设备浏览并播放已选文件夹中的图片',
    'Let devices on the same LAN browse and play images in selected folders',
    '允許同一內網中的設備瀏覽並播放已選文件夾中的圖片',
  );
  String get lanShareNeedsFolders =>
      _t('请先选择文件夹后再开启共享', 'Select folders before sharing', '請先選擇文件夾後再開啟共享');
  String get lanNoDevices => _t('未发现内网设备', 'No devices found', '未發現內網設備');
  String get lanNoFolders =>
      _t('对方没有共享任何文件夹', 'The device shares no folders', '對方沒有共享任何文件夾');
  String get lanManualAdd => _t('手动添加设备', 'Add Device Manually', '手動添加設備');
  String get lanManualHint =>
      _t('输入 IP 或 IP:端口', 'Enter IP or IP:port', '輸入 IP 或 IP:端口');
  String get lanInvalidAddress => _t(
    '地址格式不正确或设备无法访问',
    'Invalid address or device unreachable',
    '地址格式不正確或設備無法訪問',
  );
  String get lanSelfDevice =>
      _t('这是本机设备', 'This is the current device', '這是本機設備');
  String lanSharedFoldersCount(int count) =>
      _t('共享 $count 个文件夹', '$count shared folders', '共享 $count 個文件夾');
  String get lanLocalAddress => _t('本机地址', 'Local Address', '本機地址');
  String get lanLoadFailed => _t(
    '加载失败，请检查设备是否在线',
    'Load failed. Check the device is online',
    '加載失敗，請檢查設備是否在線',
  );
  String get lanPlayRemote => _t('播放此文件夹', 'Play Folder', '播放此文件夾');
  String get lanServerStartFailed => _t(
    '共享服务启动失败，请检查端口占用',
    'Failed to start sharing. Check port usage',
    '共享服務啟動失敗，請檢查端口佔用',
  );
  String get lanRefresh => _t('刷新', 'Refresh', '刷新');
  String get lanAdd => _t('添加', 'Add', '添加');
  String get lanRetry => _t('重试', 'Retry', '重試');
  String get lanRemove => _t('移除', 'Remove', '移除');

  // 内部翻译方法
  String _t(String zhCN, String en, String zhTW) {
    if (isZhCN) return zhCN;
    if (isZhTW) return zhTW;
    return en;
  }
}

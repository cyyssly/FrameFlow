import 'dart:typed_data';
import 'package:image/image.dart' as img;

/// 从图片字节头部解析宽高比（宽 / 高），解析失败返回 null。
///
/// 供普通文件扫描与压缩包条目共用。传入的字节至少应覆盖文件头，
/// 通常 256KB 足够；PNG 直接读取 IHDR，其它格式交给 image 包的解码器。
double? parseAspectRatioFromBytes(Uint8List bytes) {
  final pngRatio = _readPngRatio(bytes);
  if (pngRatio != null) return pngRatio;
  try {
    final decoder = img.findDecoderForData(bytes);
    final info = decoder?.startDecode(bytes);
    if (info != null && info.height > 0) {
      return info.width / info.height;
    }
  } catch (_) {
    // 头部不完整或格式不受支持
  }
  return null;
}

/// 直接从 PNG 的 IHDR 块读取宽高比。
///
/// IHDR 固定为 PNG 的第一个块，宽高位于文件偏移 16~23 字节（大端），
/// 因此只需读取文件开头即可，无需读完整张图片。
double? _readPngRatio(Uint8List bytes) {
  if (bytes.length < 24) return null;
  const signature = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];
  for (var i = 0; i < signature.length; i++) {
    if (bytes[i] != signature[i]) return null;
  }
  if (bytes[12] != 0x49 ||
      bytes[13] != 0x48 ||
      bytes[14] != 0x44 ||
      bytes[15] != 0x52) {
    return null;
  }
  final width =
      (bytes[16] << 24) | (bytes[17] << 16) | (bytes[18] << 8) | bytes[19];
  final height =
      (bytes[20] << 24) | (bytes[21] << 16) | (bytes[22] << 8) | bytes[23];
  if (width <= 0 || height <= 0) return null;
  return width / height;
}

import 'dart:typed_data';

/// What a JPEG's EXIF block says, read without any package.
///
/// Only what the photo privacy checks need: the tags of IFD0 and of the Exif
/// and GPS sub-IFDs, and the orientation.
class JpegExif {
  const JpegExif._(this.hasExifSegment, this.tags, this.orientation);

  /// Whether an APP1 `Exif` segment exists at all.
  final bool hasExifSegment;

  /// Every tag id found in IFD0, the Exif IFD and the GPS IFD.
  final Set<int> tags;

  /// The orientation tag (1..8), null if absent.
  final int? orientation;

  /// IFD0 Make.
  bool get hasMake => tags.contains(0x010F);

  /// IFD0 Model.
  bool get hasModel => tags.contains(0x0110);

  /// IFD0 DateTime, or Exif DateTimeOriginal / DateTimeDigitized.
  bool get hasDateTime =>
      tags.contains(0x0132) || tags.contains(0x9003) || tags.contains(0x9004);

  /// The pointer to the GPS IFD.
  bool get hasGps => tags.contains(0x8825);

  /// Reads [bytes]; throws [FormatException] when they are not a JPEG.
  factory JpegExif.parse(List<int> bytes) {
    final b = Uint8List.fromList(bytes);
    if (b.length < 4 || b[0] != 0xFF || b[1] != 0xD8) {
      throw const FormatException('not a JPEG');
    }
    var i = 2;
    while (i + 4 <= b.length && b[i] == 0xFF) {
      final marker = b[i + 1];
      if (marker == 0xDA || marker == 0xD9) break; // image data
      final len = (b[i + 2] << 8) | b[i + 3];
      final start = i + 4;
      if (marker == 0xE1 &&
          len >= 8 &&
          String.fromCharCodes(b.sublist(start, start + 4)) == 'Exif') {
        return _tiff(b, start + 6, i + 2 + len);
      }
      i += 2 + len;
    }
    return const JpegExif._(false, {}, null);
  }

  static JpegExif _tiff(Uint8List b, int base, int end) {
    final little = b[base] == 0x49;
    final data = ByteData.sublistView(b);
    int u16(int o) =>
        data.getUint16(base + o, little ? Endian.little : Endian.big);
    int u32(int o) =>
        data.getUint32(base + o, little ? Endian.little : Endian.big);

    final tags = <int>{};
    int? orientation;
    void ifd(int offset, {bool top = false}) {
      if (base + offset + 2 > end) return;
      final n = u16(offset);
      for (var k = 0; k < n; k++) {
        final e = offset + 2 + k * 12;
        if (base + e + 12 > end) return;
        final tag = u16(e);
        tags.add(tag);
        if (top && tag == 0x0112) orientation = u16(e + 8);
        if (tag == 0x8769 || tag == 0x8825) ifd(u32(e + 8));
      }
    }

    ifd(u32(4), top: true);
    return JpegExif._(true, tags, orientation);
  }
}

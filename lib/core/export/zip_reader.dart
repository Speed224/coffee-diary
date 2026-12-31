part of 'zip.dart';

/// One file entry of a [ZipReader]. The name is data, never a path.
class ZipEntry {
  /// Creates an entry (the reader does this).
  const ZipEntry({
    required this.name,
    required this.size,
    required this.compressedSize,
    required this.method,
    required this.crc32,
    required this.localOffset,
  });

  /// The entry name as stored (any string, including `../x`).
  final String name;

  /// Uncompressed size in bytes.
  final int size;

  /// Stored size in bytes.
  final int compressedSize;

  /// Compression method: 0 stored or 8 deflate.
  final int method;

  /// Declared CRC-32 of the content.
  final int crc32;

  /// Offset of the local header.
  final int localOffset;
}

/// Reads a ZIP through its central directory, safely (ADR-0018).
class ZipReader {
  ZipReader._(this._file, this.entries, this._directoryOffset);

  final RandomAccessFile _file;
  final int _directoryOffset;

  /// The file entries in central-directory order (directories skipped).
  final List<ZipEntry> entries;

  /// Opens [file] and reads its entry list.
  ///
  /// Throws [ZipFormatException] for anything unsupported or inconsistent
  /// and [ZipLimitException] for more than [maxEntries] entries.
  static Future<ZipReader> open(File file, {int maxEntries = 20000}) async {
    final raf = await file.open();
    var opened = false;
    try {
      final reader = await _parse(raf, maxEntries);
      opened = true;
      return reader;
    } finally {
      if (!opened) await raf.close();
    }
  }

  static Future<ZipReader> _parse(RandomAccessFile raf, int maxEntries) async {
    final length = await raf.length();
    if (length < _endRecordSize) {
      throw const ZipFormatException('too short');
    }
    final tailSize = math.min(length, _max16 + _endRecordSize);
    final tailStart = length - tailSize;
    await raf.setPosition(tailStart);
    final tail = await _readExactly(raf, tailSize);
    final tailData = ByteData.sublistView(tail);
    var at = -1;
    for (var i = tailSize - _endRecordSize; i >= 0; i--) {
      if (tailData.getUint32(i, Endian.little) != _endSignature) continue;
      final comment = tailData.getUint16(i + 20, Endian.little);
      if (i + _endRecordSize + comment == tailSize) {
        at = i;
        break;
      }
    }
    if (at < 0) throw const ZipFormatException('no end record');
    if (at >= 20 &&
        tailData.getUint32(at - 20, Endian.little) == _zip64LocatorSignature) {
      throw const ZipFormatException('ZIP64 is not supported');
    }
    final disk = tailData.getUint16(at + 4, Endian.little);
    final cdDisk = tailData.getUint16(at + 6, Endian.little);
    final onDisk = tailData.getUint16(at + 8, Endian.little);
    final count = tailData.getUint16(at + 10, Endian.little);
    final cdSize = tailData.getUint32(at + 12, Endian.little);
    final cdOffset = tailData.getUint32(at + 16, Endian.little);
    if (disk != 0 || cdDisk != 0 || onDisk != count) {
      throw const ZipFormatException('multi-disk archives are not supported');
    }
    if (count == _max16 || cdSize == _max32 || cdOffset == _max32) {
      throw const ZipFormatException('ZIP64 is not supported');
    }
    if (count > maxEntries) throw const ZipLimitException('too many entries');
    final endPosition = tailStart + at;
    if (cdSize > _maxCentralDirectoryBytes || cdOffset + cdSize > endPosition) {
      throw const ZipFormatException('central directory out of range');
    }
    await raf.setPosition(cdOffset);
    final directory = ByteData.sublistView(await _readExactly(raf, cdSize));
    final entries = <ZipEntry>[];
    final nameLengths = <int>[];
    final names = <String>{};
    var pos = 0;
    for (var n = 0; n < count; n++) {
      if (pos + 46 > cdSize ||
          directory.getUint32(pos, Endian.little) != _centralSignature) {
        throw const ZipFormatException('bad central directory');
      }
      final flags = directory.getUint16(pos + 8, Endian.little);
      final method = directory.getUint16(pos + 10, Endian.little);
      final crc = directory.getUint32(pos + 16, Endian.little);
      final compressed = directory.getUint32(pos + 20, Endian.little);
      final size = directory.getUint32(pos + 24, Endian.little);
      final nameLength = directory.getUint16(pos + 28, Endian.little);
      final extraLength = directory.getUint16(pos + 30, Endian.little);
      final commentLength = directory.getUint16(pos + 32, Endian.little);
      final startDisk = directory.getUint16(pos + 34, Endian.little);
      final offset = directory.getUint32(pos + 42, Endian.little);
      final next = pos + 46 + nameLength + extraLength + commentLength;
      if (next > cdSize) {
        throw const ZipFormatException('bad central directory');
      }
      if (flags & _encryptedFlags != 0) {
        throw const ZipFormatException('encrypted entries are not supported');
      }
      if (startDisk != 0) {
        throw const ZipFormatException('multi-disk archives are not supported');
      }
      if (compressed == _max32 || size == _max32 || offset == _max32) {
        throw const ZipFormatException('ZIP64 is not supported');
      }
      final nameBytes = Uint8List.sublistView(
        directory,
        pos + 46,
        pos + 46 + nameLength,
      );
      final String name;
      try {
        name = flags & _utf8Flag != 0
            ? utf8.decode(nameBytes)
            : latin1.decode(nameBytes);
      } on FormatException {
        throw const ZipFormatException('bad entry name');
      }
      pos = next;
      if (name.endsWith('/')) continue; // a directory: no content, ignored
      if (method != _methodStored && method != _methodDeflate) {
        throw const ZipFormatException('unsupported compression method');
      }
      if (method == _methodStored && compressed != size) {
        throw const ZipFormatException('stored entry with different sizes');
      }
      if (!names.add(name)) throw const ZipFormatException('duplicate name');
      nameLengths.add(nameLength);
      entries.add(
        ZipEntry(
          name: name,
          size: size,
          compressedSize: compressed,
          method: method,
          crc32: crc,
          localOffset: offset,
        ),
      );
    }
    _checkRanges(entries, nameLengths, cdOffset);
    return ZipReader._(raf, List.unmodifiable(entries), cdOffset);
  }

  /// A lower bound of each entry's bytes (header + stored data) must lie
  /// before the central directory and not overlap another entry's.
  /// [nameLengths] are the raw name lengths from the directory (the decoded
  /// name may not re-encode to the same bytes).
  static void _checkRanges(
    List<ZipEntry> entries,
    List<int> nameLengths,
    int directoryOffset,
  ) {
    final ranges = [
      for (var i = 0; i < entries.length; i++)
        (
          start: entries[i].localOffset,
          end:
              entries[i].localOffset +
              30 +
              nameLengths[i] +
              entries[i].compressedSize,
        ),
    ]..sort((a, b) => a.start.compareTo(b.start));
    var previousEnd = 0;
    for (final r in ranges) {
      if (r.start < previousEnd || r.end > directoryOffset) {
        throw const ZipFormatException('entry offsets overlap or are invalid');
      }
      previousEnd = r.end;
    }
  }

  static Future<Uint8List> _readExactly(RandomAccessFile raf, int count) async {
    final bytes = await raf.read(count);
    if (bytes.length != count) throw const ZipFormatException('truncated');
    return bytes;
  }

  /// The content of [e], CRC-checked; throws [ZipLimitException] as soon as
  /// more than [maxBytes] would be produced.
  Future<Uint8List> read(ZipEntry e, {required int maxBytes}) async {
    final out = BytesBuilder(copy: false);
    await _pump(e, maxBytes, out.add);
    return out.takeBytes();
  }

  /// Writes the content of [e] to [to] while inflating (CRC-checked, limited
  /// like [read]); deletes [to] when it fails.
  Future<void> extract(ZipEntry e, File to, {required int maxBytes}) async {
    final target = await to.open(mode: FileMode.write);
    var done = false;
    try {
      await _pump(e, maxBytes, target.writeFromSync);
      done = true;
    } finally {
      await target.close();
      if (!done && to.existsSync()) await to.delete();
    }
  }

  Future<void> _pump(
    ZipEntry e,
    int maxBytes,
    void Function(List<int> chunk) onChunk,
  ) async {
    if (e.size > maxBytes) {
      throw const ZipLimitException('entry larger than the limit');
    }
    await _file.setPosition(e.localOffset);
    final header = ByteData.sublistView(await _readExactly(_file, 30));
    if (header.getUint32(0, Endian.little) != _localSignature) {
      throw const ZipFormatException('bad local header');
    }
    final dataStart =
        e.localOffset +
        30 +
        header.getUint16(26, Endian.little) +
        header.getUint16(28, Endian.little);
    if (dataStart + e.compressedSize > _directoryOffset) {
      throw const ZipFormatException('entry data out of range');
    }
    final crc = Crc32();
    var produced = 0;
    void emit(List<int> chunk) {
      produced += chunk.length;
      if (produced > maxBytes) {
        throw const ZipLimitException('entry larger than the limit');
      }
      if (produced > e.size) {
        throw const ZipFormatException('entry larger than declared');
      }
      crc.add(chunk);
      onChunk(chunk);
    }

    final decoder = e.method == _methodDeflate
        ? ZLibDecoder(raw: true).startChunkedConversion(_CallbackSink(emit))
        : null;
    await _file.setPosition(dataStart);
    var left = e.compressedSize;
    while (left > 0) {
      final chunk = await _file.read(math.min(left, _chunkSize));
      if (chunk.isEmpty) throw const ZipFormatException('truncated');
      left -= chunk.length;
      try {
        if (decoder != null) {
          decoder.add(chunk);
        } else {
          emit(chunk);
        }
      } on FormatException {
        throw const ZipFormatException('bad deflate data');
      } on ArgumentError {
        throw const ZipFormatException('bad deflate data');
      }
    }
    try {
      decoder?.close();
    } on FormatException {
      throw const ZipFormatException('bad deflate data');
    }
    if (produced != e.size) throw const ZipFormatException('size mismatch');
    if (crc.value != e.crc32) throw const ZipFormatException('CRC mismatch');
  }

  /// Closes the file.
  Future<void> close() => _file.close();
}

class _CallbackSink extends ByteConversionSinkBase {
  _CallbackSink(this._onChunk);

  final void Function(List<int>) _onChunk;

  @override
  void add(List<int> chunk) => _onChunk(chunk);

  @override
  void close() {}
}

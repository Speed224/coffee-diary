import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

/// Thrown when a file is not a ZIP this code supports (ADR-0018): damaged,
/// ZIP64, encrypted, multi-disk or using a method other than stored/deflate.
class ZipFormatException implements Exception {
  /// Creates the exception with a short [message] (for logs, not users).
  const ZipFormatException(this.message);

  /// What is wrong.
  final String message;

  @override
  String toString() => 'ZipFormatException: $message';
}

/// Thrown when an archive or an entry exceeds a size or count limit.
class ZipLimitException implements Exception {
  /// Creates the exception with a short [message].
  const ZipLimitException(this.message);

  /// Which limit was exceeded.
  final String message;

  @override
  String toString() => 'ZipLimitException: $message';
}

const int _localSignature = 0x04034b50;
const int _centralSignature = 0x02014b50;
const int _endSignature = 0x06054b50;
const int _zip64LocatorSignature = 0x07064b50;
const int _utf8Flag = 0x0800;
const int _encryptedFlags = 0x0001 | 0x0040 | 0x2000;
const int _methodStored = 0;
const int _methodDeflate = 8;
const int _max32 = 0xFFFFFFFF;
const int _max16 = 0xFFFF;
const int _chunkSize = 64 * 1024;
const int _endRecordSize = 22;
const int _maxCentralDirectoryBytes = 64 << 20;

/// CRC-32 (IEEE) as used by ZIP; feed chunks to [add] and read [value].
class Crc32 {
  static final Uint32List _table = () {
    final table = Uint32List(256);
    for (var n = 0; n < 256; n++) {
      var c = n;
      for (var k = 0; k < 8; k++) {
        c = (c & 1) != 0 ? 0xEDB88320 ^ (c >> 1) : c >> 1;
      }
      table[n] = c;
    }
    return table;
  }();

  int _crc = 0xFFFFFFFF;

  /// Adds [data] to the checksum.
  void add(List<int> data) {
    var c = _crc;
    for (var i = 0; i < data.length; i++) {
      c = _table[(c ^ data[i]) & 0xFF] ^ (c >> 8);
    }
    _crc = c;
  }

  /// The checksum of everything added so far.
  int get value => (_crc ^ 0xFFFFFFFF) & 0xFFFFFFFF;

  /// The checksum of [data] alone.
  static int of(List<int> data) => (Crc32()..add(data)).value;
}

/// A sink that writes every chunk to a file and counts the bytes.
class _FileSink extends ByteConversionSinkBase {
  _FileSink(this._file);

  final RandomAccessFile _file;

  /// Bytes written so far.
  int written = 0;

  @override
  void add(List<int> chunk) {
    _file.writeFromSync(chunk);
    written += chunk.length;
  }

  @override
  void close() {}
}

/// Writes a ZIP file entry by entry, streaming to [File]; no ZIP64.
///
/// Methods 0 (stored) and 8 (deflate) only; names are UTF-8.
class ZipWriter {
  ZipWriter._(this._file, this._now);

  final RandomAccessFile _file;
  final DateTime Function() _now;
  final List<_CentralRecord> _records = [];
  bool _closed = false;

  /// Creates (or truncates) [out]; [now] stamps the entries' DOS time.
  static Future<ZipWriter> create(File out, {DateTime Function()? now}) async =>
      ZipWriter._(await out.open(mode: FileMode.write), now ?? DateTime.now);

  /// Adds the contents of [source] as entry [name], streamed from disk.
  Future<void> addFile(String name, File source, {bool deflate = true}) =>
      _add(name, source.openRead(), deflate);

  /// Adds [bytes] as entry [name].
  Future<void> addBytes(String name, List<int> bytes, {bool deflate = true}) =>
      _add(name, Stream.value(bytes), deflate);

  Future<void> _add(String name, Stream<List<int>> data, bool deflate) async {
    if (_closed) throw StateError('closed');
    if (_records.length >= _max16) {
      throw const ZipLimitException('too many entries');
    }
    final nameBytes = utf8.encode(name);
    if (nameBytes.isEmpty || nameBytes.length > _max16) {
      throw ArgumentError.value(name, 'name', 'invalid entry name');
    }
    final offset = await _file.position();
    if (offset > _max32) throw const ZipLimitException('archive too large');
    final method = deflate ? _methodDeflate : _methodStored;
    final stamp = _dosDateTime(_now());
    final header = _localHeader(nameBytes, method, stamp, 0, 0, 0);
    await _file.writeFrom(header);
    final dataStart = offset + header.length;
    final crc = Crc32();
    var size = 0;
    final sink = _FileSink(_file);
    final encoder = deflate
        ? ZLibEncoder(raw: true, level: 6).startChunkedConversion(sink)
        : null;
    await for (final chunk in data) {
      crc.add(chunk);
      size += chunk.length;
      if (size > _max32) throw const ZipLimitException('entry too large');
      if (encoder != null) {
        encoder.add(chunk);
      } else {
        sink.add(chunk);
      }
    }
    encoder?.close();
    final compressed = sink.written;
    if (compressed > _max32 || dataStart + compressed > _max32) {
      throw const ZipLimitException('archive too large');
    }
    final end = await _file.position();
    await _file.setPosition(offset);
    await _file.writeFrom(
      _localHeader(nameBytes, method, stamp, crc.value, compressed, size),
    );
    await _file.setPosition(end);
    _records.add(
      _CentralRecord(
        nameBytes,
        method,
        stamp,
        crc.value,
        compressed,
        size,
        offset,
      ),
    );
  }

  /// Writes the central directory and the end record, then closes the file.
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    try {
      final start = await _file.position();
      final out = BytesBuilder(copy: false);
      for (final r in _records) {
        out.add(r.centralHeader());
      }
      final directory = out.takeBytes();
      final end = ByteData(_endRecordSize)
        ..setUint32(0, _endSignature, Endian.little)
        ..setUint16(8, _records.length, Endian.little)
        ..setUint16(10, _records.length, Endian.little)
        ..setUint32(12, directory.length, Endian.little)
        ..setUint32(16, start, Endian.little);
      await _file.writeFrom(directory);
      await _file.writeFrom(end.buffer.asUint8List());
      await _file.flush();
    } finally {
      await _file.close();
    }
  }

  static Uint8List _localHeader(
    List<int> name,
    int method,
    ({int date, int time}) stamp,
    int crc,
    int compressed,
    int size,
  ) {
    final bytes = Uint8List(30 + name.length);
    ByteData.sublistView(bytes)
      ..setUint32(0, _localSignature, Endian.little)
      ..setUint16(4, 20, Endian.little)
      ..setUint16(6, _utf8Flag, Endian.little)
      ..setUint16(8, method, Endian.little)
      ..setUint16(10, stamp.time, Endian.little)
      ..setUint16(12, stamp.date, Endian.little)
      ..setUint32(14, crc, Endian.little)
      ..setUint32(18, compressed, Endian.little)
      ..setUint32(22, size, Endian.little)
      ..setUint16(26, name.length, Endian.little);
    bytes.setRange(30, bytes.length, name);
    return bytes;
  }

  static ({int date, int time}) _dosDateTime(DateTime t) {
    final year = (t.year.clamp(1980, 2107)) - 1980;
    return (
      date: (year << 9) | (t.month << 5) | t.day,
      time: (t.hour << 11) | (t.minute << 5) | (t.second ~/ 2),
    );
  }
}

class _CentralRecord {
  const _CentralRecord(
    this.name,
    this.method,
    this.stamp,
    this.crc,
    this.compressed,
    this.size,
    this.offset,
  );

  final List<int> name;
  final int method;
  final ({int date, int time}) stamp;
  final int crc;
  final int compressed;
  final int size;
  final int offset;

  Uint8List centralHeader() {
    final bytes = Uint8List(46 + name.length);
    ByteData.sublistView(bytes)
      ..setUint32(0, _centralSignature, Endian.little)
      ..setUint16(4, 20, Endian.little)
      ..setUint16(6, 20, Endian.little)
      ..setUint16(8, _utf8Flag, Endian.little)
      ..setUint16(10, method, Endian.little)
      ..setUint16(12, stamp.time, Endian.little)
      ..setUint16(14, stamp.date, Endian.little)
      ..setUint32(16, crc, Endian.little)
      ..setUint32(20, compressed, Endian.little)
      ..setUint32(24, size, Endian.little)
      ..setUint16(28, name.length, Endian.little)
      ..setUint32(42, offset, Endian.little);
    bytes.setRange(46, bytes.length, name);
    return bytes;
  }
}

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

part of 'zip.dart';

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

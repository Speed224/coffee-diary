import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

part 'zip_reader.dart';
part 'zip_writer.dart';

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

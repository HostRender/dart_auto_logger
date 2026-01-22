import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'logger.dart';

/// Logging IO overrides that preserves any existing IOOverrides.
///
/// If there's an existing IOOverrides.current set before this is initialized,
/// it will be preserved and chained so both work together.
class LoggingIOOverrides extends IOOverrides {
  /// The existing override that was set before us (if any)
  final IOOverrides? _previousOverrides;

  /// Create logging overrides, optionally chaining to existing overrides
  LoggingIOOverrides([this._previousOverrides]);

  @override
  File createFile(String path) {
    final previous = _previousOverrides;
    final file = previous != null ? previous.createFile(path) : super.createFile(path);
    return _LoggingFile(file);
  }

  @override
  Directory createDirectory(String path) {
    final previous = _previousOverrides;
    final dir = previous != null ? previous.createDirectory(path) : super.createDirectory(path);
    return _LoggingDirectory(dir);
  }

  @override
  Link createLink(String path) {
    logger.log(level: LogLevel.debug, component: LogComponent.file, eventType: 'LINK_CREATE',
        message: 'Create link: $path', metadata: {'path': path});
    final previous = _previousOverrides;
    return previous != null ? previous.createLink(path) : super.createLink(path);
  }

  @override
  Future<FileStat> stat(String path) async {
    final previous = _previousOverrides;
    final stat = previous != null ? await previous.stat(path) : await super.stat(path);
    logger.log(level: LogLevel.debug, component: LogComponent.file, eventType: 'FILE_STAT',
        message: 'Stat: $path (${stat.type})', metadata: {'path': path, 'type': stat.type.toString(), 'size': stat.size});
    return stat;
  }

  @override
  FileStat statSync(String path) {
    final previous = _previousOverrides;
    final stat = previous != null ? previous.statSync(path) : super.statSync(path);
    logger.log(level: LogLevel.debug, component: LogComponent.file, eventType: 'FILE_STAT_SYNC',
        message: 'StatSync: $path (${stat.type})', metadata: {'path': path, 'type': stat.type.toString(), 'size': stat.size});
    return stat;
  }

  @override
  Future<FileSystemEntityType> fseGetType(String path, bool followLinks) async {
    final previous = _previousOverrides;
    final type = previous != null ? await previous.fseGetType(path, followLinks) : await super.fseGetType(path, followLinks);
    logger.log(level: LogLevel.debug, component: LogComponent.file, eventType: 'FSE_TYPE',
        message: 'Type check: $path ($type)', metadata: {'path': path, 'type': type.toString()});
    return type;
  }
}

/// Wrapper for File that logs read/write operations
class _LoggingFile implements File {
  final File _inner;
  _LoggingFile(this._inner);

  @override
  String get path => _inner.path;

  @override
  Future<bool> exists() async {
    final exists = await _inner.exists();
    logger.log(level: LogLevel.debug, component: LogComponent.file, eventType: 'FILE_EXISTS',
        message: 'Exists check: $path ($exists)', metadata: {'path': path, 'exists': exists});
    return exists;
  }

  @override
  bool existsSync() {
    final exists = _inner.existsSync();
    logger.log(level: LogLevel.debug, component: LogComponent.file, eventType: 'FILE_EXISTS_SYNC',
        message: 'ExistsSync: $path ($exists)', metadata: {'path': path, 'exists': exists});
    return exists;
  }

  @override
  Future<File> create({bool recursive = false, bool exclusive = false}) async {
    logger.log(level: LogLevel.debug, component: LogComponent.file, eventType: 'FILE_CREATE',
        message: 'Creating file: $path', metadata: {'path': path, 'recursive': recursive});
    final result = await _inner.create(recursive: recursive, exclusive: exclusive);
    return _LoggingFile(result);
  }

  @override
  void createSync({bool recursive = false, bool exclusive = false}) {
    logger.log(level: LogLevel.debug, component: LogComponent.file, eventType: 'FILE_CREATE_SYNC',
        message: 'Creating file sync: $path', metadata: {'path': path, 'recursive': recursive});
    _inner.createSync(recursive: recursive, exclusive: exclusive);
  }

  @override
  Future<String> readAsString({Encoding encoding = utf8}) async {
    final start = DateTime.now();
    final content = await _inner.readAsString(encoding: encoding);
    final ms = DateTime.now().difference(start).inMilliseconds;
    logger.log(level: LogLevel.debug, component: LogComponent.file, eventType: 'FILE_READ',
        message: 'Read: $path (${content.length} chars, ${ms}ms)', metadata: {'path': path, 'chars': content.length, 'ms': ms});
    return content;
  }

  @override
  String readAsStringSync({Encoding encoding = utf8}) {
    final content = _inner.readAsStringSync(encoding: encoding);
    logger.log(level: LogLevel.debug, component: LogComponent.file, eventType: 'FILE_READ_SYNC',
        message: 'ReadSync: $path (${content.length} chars)', metadata: {'path': path, 'chars': content.length});
    return content;
  }

  @override
  Future<Uint8List> readAsBytes() async {
    final start = DateTime.now();
    final bytes = await _inner.readAsBytes();
    final ms = DateTime.now().difference(start).inMilliseconds;
    logger.log(level: LogLevel.debug, component: LogComponent.file, eventType: 'FILE_READ_BYTES',
        message: 'ReadBytes: $path (${bytes.length} bytes, ${ms}ms)', metadata: {'path': path, 'bytes': bytes.length, 'ms': ms});
    return bytes;
  }

  @override
  Uint8List readAsBytesSync() {
    final bytes = _inner.readAsBytesSync();
    logger.log(level: LogLevel.debug, component: LogComponent.file, eventType: 'FILE_READ_BYTES_SYNC',
        message: 'ReadBytesSync: $path (${bytes.length} bytes)', metadata: {'path': path, 'bytes': bytes.length});
    return bytes;
  }

  @override
  Future<List<String>> readAsLines({Encoding encoding = utf8}) async {
    final lines = await _inner.readAsLines(encoding: encoding);
    logger.log(level: LogLevel.debug, component: LogComponent.file, eventType: 'FILE_READ_LINES',
        message: 'ReadLines: $path (${lines.length} lines)', metadata: {'path': path, 'lines': lines.length});
    return lines;
  }

  @override
  List<String> readAsLinesSync({Encoding encoding = utf8}) {
    final lines = _inner.readAsLinesSync(encoding: encoding);
    logger.log(level: LogLevel.debug, component: LogComponent.file, eventType: 'FILE_READ_LINES_SYNC',
        message: 'ReadLinesSync: $path (${lines.length} lines)', metadata: {'path': path, 'lines': lines.length});
    return lines;
  }

  @override
  Future<File> writeAsString(String contents, {FileMode mode = FileMode.write, Encoding encoding = utf8, bool flush = false}) async {
    final start = DateTime.now();
    final result = await _inner.writeAsString(contents, mode: mode, encoding: encoding, flush: flush);
    final ms = DateTime.now().difference(start).inMilliseconds;
    logger.log(level: LogLevel.debug, component: LogComponent.file, eventType: 'FILE_WRITE',
        message: 'Write: $path (${contents.length} chars, ${ms}ms)', metadata: {'path': path, 'chars': contents.length, 'ms': ms, 'mode': mode.toString()});
    return _LoggingFile(result);
  }

  @override
  void writeAsStringSync(String contents, {FileMode mode = FileMode.write, Encoding encoding = utf8, bool flush = false}) {
    _inner.writeAsStringSync(contents, mode: mode, encoding: encoding, flush: flush);
    logger.log(level: LogLevel.debug, component: LogComponent.file, eventType: 'FILE_WRITE_SYNC',
        message: 'WriteSync: $path (${contents.length} chars)', metadata: {'path': path, 'chars': contents.length, 'mode': mode.toString()});
  }

  @override
  Future<File> writeAsBytes(List<int> bytes, {FileMode mode = FileMode.write, bool flush = false}) async {
    final start = DateTime.now();
    final result = await _inner.writeAsBytes(bytes, mode: mode, flush: flush);
    final ms = DateTime.now().difference(start).inMilliseconds;
    logger.log(level: LogLevel.debug, component: LogComponent.file, eventType: 'FILE_WRITE_BYTES',
        message: 'WriteBytes: $path (${bytes.length} bytes, ${ms}ms)', metadata: {'path': path, 'bytes': bytes.length, 'ms': ms});
    return _LoggingFile(result);
  }

  @override
  void writeAsBytesSync(List<int> bytes, {FileMode mode = FileMode.write, bool flush = false}) {
    _inner.writeAsBytesSync(bytes, mode: mode, flush: flush);
    logger.log(level: LogLevel.debug, component: LogComponent.file, eventType: 'FILE_WRITE_BYTES_SYNC',
        message: 'WriteBytesSync: $path (${bytes.length} bytes)', metadata: {'path': path, 'bytes': bytes.length});
  }

  @override
  Future<FileSystemEntity> delete({bool recursive = false}) async {
    logger.log(level: LogLevel.debug, component: LogComponent.file, eventType: 'FILE_DELETE',
        message: 'Delete: $path', metadata: {'path': path, 'recursive': recursive});
    return _inner.delete(recursive: recursive);
  }

  @override
  void deleteSync({bool recursive = false}) {
    logger.log(level: LogLevel.debug, component: LogComponent.file, eventType: 'FILE_DELETE_SYNC',
        message: 'DeleteSync: $path', metadata: {'path': path, 'recursive': recursive});
    _inner.deleteSync(recursive: recursive);
  }

  @override
  Future<File> copy(String newPath) async {
    logger.log(level: LogLevel.debug, component: LogComponent.file, eventType: 'FILE_COPY',
        message: 'Copy: $path → $newPath', metadata: {'from': path, 'to': newPath});
    final result = await _inner.copy(newPath);
    return _LoggingFile(result);
  }

  @override
  File copySync(String newPath) {
    logger.log(level: LogLevel.debug, component: LogComponent.file, eventType: 'FILE_COPY_SYNC',
        message: 'CopySync: $path → $newPath', metadata: {'from': path, 'to': newPath});
    return _LoggingFile(_inner.copySync(newPath));
  }

  @override
  Future<File> rename(String newPath) async {
    logger.log(level: LogLevel.debug, component: LogComponent.file, eventType: 'FILE_RENAME',
        message: 'Rename: $path → $newPath', metadata: {'from': path, 'to': newPath});
    final result = await _inner.rename(newPath);
    return _LoggingFile(result);
  }

  @override
  File renameSync(String newPath) {
    logger.log(level: LogLevel.debug, component: LogComponent.file, eventType: 'FILE_RENAME_SYNC',
        message: 'RenameSync: $path → $newPath', metadata: {'from': path, 'to': newPath});
    return _LoggingFile(_inner.renameSync(newPath));
  }

  @override
  Future<int> length() async {
    final len = await _inner.length();
    logger.log(level: LogLevel.debug, component: LogComponent.file, eventType: 'FILE_LENGTH',
        message: 'Length: $path ($len bytes)', metadata: {'path': path, 'bytes': len});
    return len;
  }

  @override
  int lengthSync() {
    final len = _inner.lengthSync();
    logger.log(level: LogLevel.debug, component: LogComponent.file, eventType: 'FILE_LENGTH_SYNC',
        message: 'LengthSync: $path ($len bytes)', metadata: {'path': path, 'bytes': len});
    return len;
  }

  // Delegate remaining methods without logging (low-value for debugging)
  @override Uri get uri => _inner.uri;
  @override Directory get parent => _inner.parent;
  @override File get absolute => _LoggingFile(_inner.absolute);
  @override Future<DateTime> lastAccessed() => _inner.lastAccessed();
  @override DateTime lastAccessedSync() => _inner.lastAccessedSync();
  @override Future setLastAccessed(DateTime time) => _inner.setLastAccessed(time);
  @override void setLastAccessedSync(DateTime time) => _inner.setLastAccessedSync(time);
  @override Future<DateTime> lastModified() => _inner.lastModified();
  @override DateTime lastModifiedSync() => _inner.lastModifiedSync();
  @override Future setLastModified(DateTime time) => _inner.setLastModified(time);
  @override void setLastModifiedSync(DateTime time) => _inner.setLastModifiedSync(time);
  @override Future<RandomAccessFile> open({FileMode mode = FileMode.read}) => _inner.open(mode: mode);
  @override RandomAccessFile openSync({FileMode mode = FileMode.read}) => _inner.openSync(mode: mode);
  @override Stream<List<int>> openRead([int? start, int? end]) => _inner.openRead(start, end);
  @override IOSink openWrite({FileMode mode = FileMode.write, Encoding encoding = utf8}) => _inner.openWrite(mode: mode, encoding: encoding);
  @override Future<FileStat> stat() => _inner.stat();
  @override FileStat statSync() => _inner.statSync();
  @override bool get isAbsolute => _inner.isAbsolute;
  @override Future<String> resolveSymbolicLinks() => _inner.resolveSymbolicLinks();
  @override String resolveSymbolicLinksSync() => _inner.resolveSymbolicLinksSync();
  @override Stream<FileSystemEvent> watch({int events = FileSystemEvent.all, bool recursive = false}) => _inner.watch(events: events, recursive: recursive);
}

/// Wrapper for Directory that logs operations
class _LoggingDirectory implements Directory {
  final Directory _inner;
  _LoggingDirectory(this._inner);

  @override
  String get path => _inner.path;

  @override
  Future<bool> exists() async {
    final exists = await _inner.exists();
    logger.log(level: LogLevel.debug, component: LogComponent.file, eventType: 'DIR_EXISTS',
        message: 'Dir exists: $path ($exists)', metadata: {'path': path, 'exists': exists});
    return exists;
  }

  @override
  bool existsSync() {
    final exists = _inner.existsSync();
    logger.log(level: LogLevel.debug, component: LogComponent.file, eventType: 'DIR_EXISTS_SYNC',
        message: 'Dir existsSync: $path ($exists)', metadata: {'path': path, 'exists': exists});
    return exists;
  }

  @override
  Future<Directory> create({bool recursive = false}) async {
    logger.log(level: LogLevel.debug, component: LogComponent.file, eventType: 'DIR_CREATE',
        message: 'Create dir: $path', metadata: {'path': path, 'recursive': recursive});
    final result = await _inner.create(recursive: recursive);
    return _LoggingDirectory(result);
  }

  @override
  void createSync({bool recursive = false}) {
    logger.log(level: LogLevel.debug, component: LogComponent.file, eventType: 'DIR_CREATE_SYNC',
        message: 'Create dir sync: $path', metadata: {'path': path, 'recursive': recursive});
    _inner.createSync(recursive: recursive);
  }

  @override
  Future<FileSystemEntity> delete({bool recursive = false}) async {
    logger.log(level: LogLevel.debug, component: LogComponent.file, eventType: 'DIR_DELETE',
        message: 'Delete dir: $path', metadata: {'path': path, 'recursive': recursive});
    return _inner.delete(recursive: recursive);
  }

  @override
  void deleteSync({bool recursive = false}) {
    logger.log(level: LogLevel.debug, component: LogComponent.file, eventType: 'DIR_DELETE_SYNC',
        message: 'Delete dir sync: $path', metadata: {'path': path, 'recursive': recursive});
    _inner.deleteSync(recursive: recursive);
  }

  @override
  Stream<FileSystemEntity> list({bool recursive = false, bool followLinks = true}) {
    logger.log(level: LogLevel.debug, component: LogComponent.file, eventType: 'DIR_LIST',
        message: 'List dir: $path', metadata: {'path': path, 'recursive': recursive});
    return _inner.list(recursive: recursive, followLinks: followLinks);
  }

  @override
  List<FileSystemEntity> listSync({bool recursive = false, bool followLinks = true}) {
    final items = _inner.listSync(recursive: recursive, followLinks: followLinks);
    logger.log(level: LogLevel.debug, component: LogComponent.file, eventType: 'DIR_LIST_SYNC',
        message: 'List dir sync: $path (${items.length} items)', metadata: {'path': path, 'count': items.length, 'recursive': recursive});
    return items;
  }

  @override
  Future<Directory> rename(String newPath) async {
    logger.log(level: LogLevel.debug, component: LogComponent.file, eventType: 'DIR_RENAME',
        message: 'Rename dir: $path → $newPath', metadata: {'from': path, 'to': newPath});
    final result = await _inner.rename(newPath);
    return _LoggingDirectory(result);
  }

  @override
  Directory renameSync(String newPath) {
    logger.log(level: LogLevel.debug, component: LogComponent.file, eventType: 'DIR_RENAME_SYNC',
        message: 'Rename dir sync: $path → $newPath', metadata: {'from': path, 'to': newPath});
    return _LoggingDirectory(_inner.renameSync(newPath));
  }

  // Delegate remaining methods
  @override Uri get uri => _inner.uri;
  @override Directory get parent => _inner.parent;
  @override Directory get absolute => _LoggingDirectory(_inner.absolute);
  @override Future<Directory> createTemp([String? prefix]) => _inner.createTemp(prefix).then((d) => _LoggingDirectory(d));
  @override Directory createTempSync([String? prefix]) => _LoggingDirectory(_inner.createTempSync(prefix));
  @override Future<FileStat> stat() => _inner.stat();
  @override FileStat statSync() => _inner.statSync();
  @override bool get isAbsolute => _inner.isAbsolute;
  @override Future<String> resolveSymbolicLinks() => _inner.resolveSymbolicLinks();
  @override String resolveSymbolicLinksSync() => _inner.resolveSymbolicLinksSync();
  @override Stream<FileSystemEvent> watch({int events = FileSystemEvent.all, bool recursive = false}) => _inner.watch(events: events, recursive: recursive);
}

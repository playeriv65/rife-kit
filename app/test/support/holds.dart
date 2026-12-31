import 'dart:io';

/// Holds the lock of the file, `shared` or `exclusive`, until standard input ends, as another RIFE Kit does.
void main(List<String> arguments) {
  final mode = arguments[1] == 'shared' ? FileLock.shared : FileLock.exclusive;
  final file = File(arguments[0])..parent.createSync(recursive: true);
  final open = file.openSync(mode: FileMode.append)..lockSync(mode);
  stdout.writeln('held');
  while (stdin.readByteSync() >= 0) {}
  open.closeSync();
}

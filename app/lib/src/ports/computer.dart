/// What work in the background has to know of this computer.
abstract interface class Computer {
  /// Whether it runs on mains power and other programs leave its processor alone now.
  Future<bool> get free;
}

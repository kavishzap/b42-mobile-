/// A USB or Bluetooth scanner types a barcode and ends with Enter.
/// Characters closer together than [gapMs] are the scanner. Slower keys are left
/// for the search box.
class BarcodeWedge {
  static const int gapMs = 50;

  String _buffer = '';
  int? _lastMs;
  bool _fast = false;

  WedgeResult onKey({
    required int nowMs,
    required bool fieldFocused,
    required bool enter,
    String? character,
  }) {
    if (enter) {
      final code = _buffer.trim();
      final fast = _fast && code.isNotEmpty;
      _reset();
      if (fast) return WedgeResult(swallow: true, barcode: code);
      return const WedgeResult();
    }

    final char = character;
    if (char == null || char.length != 1 || char == '\n' || char == '\r' || char == '\t') {
      return const WedgeResult();
    }

    final gap = _lastMs == null ? gapMs : nowMs - _lastMs!;
    _lastMs = nowMs;
    if (_buffer.isNotEmpty && gap < gapMs) {
      final remove = fieldFocused ? (_fast ? 1 : _buffer.length + 1) : 0;
      _buffer += char;
      _fast = true;
      return WedgeResult(swallow: true, removeCount: remove);
    }

    _buffer = char;
    _fast = false;
    return WedgeResult(swallow: !fieldFocused);
  }

  void _reset() {
    _buffer = '';
    _lastMs = null;
    _fast = false;
  }
}

class WedgeResult {
  const WedgeResult({this.swallow = false, this.barcode, this.removeCount = 0});

  final bool swallow;
  final String? barcode;
  final int removeCount;
}

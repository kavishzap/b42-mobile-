import 'package:flutter_test/flutter_test.dart';
import 'package:lokal360_pos/domain/barcode_wedge.dart';

void main() {
  test('slow typing is left for the search box', () {
    final wedge = BarcodeWedge();
    final first = wedge.onKey(nowMs: 0, fieldFocused: true, enter: false, character: 'a');
    final second = wedge.onKey(nowMs: 80, fieldFocused: true, enter: false, character: 'b');
    final enter = wedge.onKey(nowMs: 200, fieldFocused: true, enter: true);
    expect(first.swallow, isFalse);
    expect(second.swallow, isFalse);
    expect(enter.barcode, isNull);
    expect(enter.swallow, isFalse);
  });

  test('a fast burst ending in Enter is a barcode', () {
    final wedge = BarcodeWedge();
    final first = wedge.onKey(nowMs: 0, fieldFocused: true, enter: false, character: '1');
    final second = wedge.onKey(nowMs: 20, fieldFocused: true, enter: false, character: '2');
    final third = wedge.onKey(nowMs: 40, fieldFocused: true, enter: false, character: '3');
    final enter = wedge.onKey(nowMs: 55, fieldFocused: true, enter: true);
    expect(first.swallow, isFalse);
    expect(second.swallow, isTrue);
    expect(second.removeCount, 2);
    expect(third.removeCount, 1);
    expect(enter.barcode, '123');
    expect(enter.swallow, isTrue);
  });

  test('a scan is accepted when no text field is focused', () {
    final wedge = BarcodeWedge();
    final first = wedge.onKey(nowMs: 0, fieldFocused: false, enter: false, character: '8');
    final second = wedge.onKey(nowMs: 10, fieldFocused: false, enter: false, character: '9');
    final enter = wedge.onKey(nowMs: 20, fieldFocused: false, enter: true);
    expect(first.swallow, isTrue);
    expect(first.removeCount, 0);
    expect(second.removeCount, 0);
    expect(enter.barcode, '89');
  });

  test('a gap of 50 ms is a person, not a scanner', () {
    final wedge = BarcodeWedge();
    wedge.onKey(nowMs: 0, fieldFocused: true, enter: false, character: '1');
    final next = wedge.onKey(nowMs: 50, fieldFocused: true, enter: false, character: '2');
    expect(next.swallow, isFalse);
  });
}

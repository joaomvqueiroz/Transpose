import 'package:flutter_test/flutter_test.dart';
import 'package:transpose_mobile/glass_bar.dart';

void main() {
  test('the page under takes the bar back when the top one leaves', () {
    var resumed = 0;
    void browse(String _) {}
    void player(String _) {}
    GlassBar.attach(browse, onResume: () => resumed++);
    GlassBar.attach(player);
    expect(GlassBar.isAttached(player), isTrue);
    expect(GlassBar.isAttached(browse), isFalse);
    GlassBar.detach(player);
    expect(GlassBar.isAttached(browse), isTrue);
    expect(resumed, 1);
    GlassBar.detach(browse);
    expect(GlassBar.hasHost, isFalse);
  });

  test('a page leaving from under another does not take the bar', () {
    var resumed = 0;
    void browse(String _) {}
    void player(String _) {}
    GlassBar.attach(browse);
    GlassBar.attach(player, onResume: () => resumed++);
    GlassBar.detach(browse);
    expect(GlassBar.isAttached(player), isTrue);
    expect(resumed, 0);
    GlassBar.detach(player);
    expect(GlassBar.hasHost, isFalse);
  });
}

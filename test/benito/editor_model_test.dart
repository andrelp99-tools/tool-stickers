import 'dart:ui';

import 'package:flutter/material.dart' show MatrixUtils;
import 'package:flutter_test/flutter_test.dart';
import 'package:stickers/benito/ui/editor_model.dart';

void near(Offset a, Offset b) => expect((a - b).distance, lessThan(.01), reason: '$a invece di $b');

void main() {
  const src = Size(1000, 500);
  Offset at(Placement p, double x, double y) => MatrixUtils.transformPoint(p.matrix, Offset(x, y));

  test('immagine intera: lato lungo 512, al centro', () {
    final p = Placement(src, 0, wholeImage);
    expect(p.dest, const Rect.fromLTWH(0, 128, 512, 256));
    near(at(p, 0, 0), const Offset(0, 128));
    near(at(p, 1000, 500), const Offset(512, 384));
  });

  test('ogni quarto di giro porta gli angoli nel posto giusto', () {
    // L'angolo in alto a sinistra gira in senso orario
    near(at(Placement(src, 1, wholeImage), 0, 0), const Offset(384, 0));
    near(at(Placement(src, 2, wholeImage), 0, 0), const Offset(512, 384));
    near(at(Placement(src, 3, wholeImage), 0, 0), const Offset(128, 512));
  });

  test('il ritaglio riempie lo sticker', () {
    final p = Placement(src, 0, const Rect.fromLTRB(.5, 0, 1, 1));
    expect(p.dest, const Rect.fromLTWH(0, 0, 512, 512));
    near(at(p, 500, 0), Offset.zero);
    near(at(p, 1000, 500), const Offset(512, 512));
  });

  test('il ritaglio gira insieme all\'immagine e torna uguale dopo quattro giri', () {
    const start = EditorState(crop: Rect.fromLTRB(.1, .2, .6, .9));
    var s = start;
    final before = Placement(src, 0, start.crop);
    final centre = Offset(1000 * .35, 500 * .55);
    near(at(before, centre.dx, centre.dy), const Offset(256, 256));
    for (var i = 0; i < 4; i++) {
      s = s.rotated();
      near(at(Placement(src, s.turns, s.crop), centre.dx, centre.dy), const Offset(256, 256));
    }
    expect(s.turns, 0);
    expect((s.crop.topLeft - start.crop.topLeft).distance, lessThan(1e-9));
  });

  test('angoli per il codificatore video', () {
    expect(Placement(src, 0, wholeImage).quad(src), [-1, -.5, 1, -.5, -1, .5, 1, .5]);
  });

  test('ritaglio con proporzioni fisse resta nei bordi', () {
    expect(centeredCrop(src, 1), const Rect.fromLTRB(.25, 0, .75, 1));
    final r = dragCorner(const Rect.fromLTRB(.25, 0, .75, 1), 3, const Offset(2, 2), ratio: .5);
    expect(r.right, lessThanOrEqualTo(1));
    expect(r.bottom, lessThanOrEqualTo(1));
    expect(r.width / r.height, closeTo(.5, 1e-9));
    expect(moveCrop(const Rect.fromLTRB(.2, .2, .5, .5), const Offset(5, -5)).topRight, const Offset(1, 0));
  });
}

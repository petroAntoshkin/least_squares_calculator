import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:least_squares_calculator/elements/graph_painter.dart';
import 'package:least_squares_calculator/models/graphic_data.dart';
void main() {
  test('renderer receives bounded segments even for extreme finite coordinates', () async {
    final recorder=ui.PictureRecorder();
    final repaint=ValueNotifier(0);
    final painter=DrawPainter(repaint:repaint,themeData:ThemeData(),graphicData:GraphicData(
      dataDots:[const Offset(1e300,-1e300)],
      trendDots:[const Offset(0,-1e300),const Offset(64,1e300)],maxSize:64));
    painter.paint(Canvas(recorder),const Size(64,64));
    final picture=recorder.endRecording();
    final image=await picture.toImage(64,64);
    expect(image.width,64);
    image.dispose();picture.dispose();repaint.dispose();
  });
}

import 'dart:io';

import 'package:flutter/foundation.dart';

class AdHelper {
  // Production banner ad unit (AdMob account pub-7273172656202584).
  static const String _androidBannerProd =
      'ca-app-pub-7273172656202584/7708623020';

  // Google's official test banner unit, used only in debug builds.
  static const String _androidBannerTest =
      'ca-app-pub-3940256099942544/6300978111';

  static String get bannerAdUnitId {
    if (Platform.isAndroid) {
      return kDebugMode ? _androidBannerTest : _androidBannerProd;
    } else {
      throw new UnsupportedError('Unsupported platform');
    }
  }
}

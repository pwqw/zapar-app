import 'package:app/utils/default_art_uri_io.dart'
    if (dart.library.js_interop) 'package:app/utils/default_art_uri_web.dart'
    as impl;
import 'package:flutter/cupertino.dart';

class AppImages {
  AppImages._();

  static const defaultImageAssetName = 'assets/images/default-image.webp';
  static Uri? _defaultArtUri;

  static const defaultImage = const Image(
    image: AssetImage(defaultImageAssetName),
  );

  // audio_service doesn't directly support `asset://` URIs, so the native
  // implementation copies the asset to a file and uses a `file://` URI.
  // See: https://github.com/ryanheise/audio_service/issues/523
  static Future<Uri?> getDefaultArtUri() async {
    if (_defaultArtUri == null) {
      _defaultArtUri = await impl.materializeDefaultArtUri(
        defaultImageAssetName,
      );
    }

    return _defaultArtUri;
  }
}

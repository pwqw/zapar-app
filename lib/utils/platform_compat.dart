import 'package:flutter/foundation.dart';

/// Platform checks for shared code. Web is never reported as a native
/// platform, because `defaultTargetPlatform` reflects the browser's user agent.
bool get isWebPlatform => kIsWeb;

bool get isIOSPlatform =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

bool get isAndroidPlatform =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

bool get isMacOSPlatform =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.macOS;

bool get isLinuxPlatform =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.linux;

bool get isWindowsPlatform =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

bool get isDesktopPlatform =>
    isMacOSPlatform || isLinuxPlatform || isWindowsPlatform;

bool get isMobilePlatform => isIOSPlatform || isAndroidPlatform;

bool get supportsAudioService => !kIsWeb;

bool get supportsDownloads => !kIsWeb;

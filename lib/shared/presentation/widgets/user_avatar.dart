import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:randomchat/core/theme.dart';

const List<Color> _lightAvatarPalette = [
  Color(0xFFDCE1F0),
  Color(0xFFD9E9E7),
  Color(0xFFEDE0D5),
  Color(0xFFEADCE2),
  Color(0xFFE6E2D2),
  Color(0xFFDDE7DA),
  Color(0xFFDCE4EA),
  Color(0xFFE8E1D8),
  Color(0xFFD9E7E4),
  Color(0xFFE9DDD3),
];

const List<Color> _darkAvatarPalette = [
  Color(0xFF34433A),
  Color(0xFF354047),
  Color(0xFF4A3F37),
  Color(0xFF49383D),
  Color(0xFF514633),
  Color(0xFF38463C),
  Color(0xFF3A4145),
  Color(0xFF48423A),
  Color(0xFF344340),
  Color(0xFF514238),
];

/// Reusable avatar widget adhering to UI-AVATAR specification:
/// 1. Graceful degradation: Image -> 2-Letter Initials -> Generic Silhouette
/// 2. Deterministic color hashing: Name -> Hash -> Color Index
/// 3. Standard token sizing & initials scaling
/// 4. Integrated presence ring
class UserAvatar extends StatelessWidget {
  final String? photoUrl;
  final String? displayName;
  final double radius;
  final bool showOnlineDot;
  final VoidCallback? onTap;
  final bool pressToViewLarger;
  final Object? heroTag;

  const UserAvatar({
    super.key,
    this.photoUrl,
    this.displayName,
    this.radius = 24,
    this.showOnlineDot = false,
    this.onTap,
    this.pressToViewLarger = true,
    this.heroTag,
  });

  /// Algorithmic deterministic color derived from user's name
  Color _getDeterministicColor(BuildContext context) {
    if (displayName == null || displayName!.trim().isEmpty) {
      return AppPalette.of(context).surfaceVariant;
    }
    int hash = 0;
    for (int i = 0; i < displayName!.length; i++) {
      hash = displayName!.codeUnitAt(i) + ((hash << 5) - hash);
    }
    final List<Color> avatarPalette =
        Theme.of(context).brightness == Brightness.dark
        ? _darkAvatarPalette
        : _lightAvatarPalette;
    final int index = hash.abs() % avatarPalette.length;
    return avatarPalette[index];
  }

  /// Derives initials based on avatar size:
  /// Standard (>= 24px radius): 2 letters (First + Last)
  /// Micro (< 20px radius): 1 letter
  String _initials() {
    if (displayName == null || displayName!.trim().isEmpty) return '';
    final parts = displayName!.trim().split(RegExp(r'\s+'));
    if (radius < 20) {
      return parts[0][0].toUpperCase();
    }
    if (parts.length >= 2 && parts[1].isNotEmpty) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return parts[0].length >= 2
        ? parts[0].substring(0, 2).toUpperCase()
        : parts[0].toUpperCase();
  }

  void _viewLarger(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => FullScreenPhotoViewer(
          photoUrl: photoUrl,
          displayName: displayName,
          heroTag: heroTag,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ImageProvider? imageProvider = _getImageProvider(photoUrl);
    final String initialsText = _initials();
    final Color bgColor = imageProvider != null
        ? AppPalette.of(context).surfaceVariant
        : _getDeterministicColor(context);
    final Color initialsColor = Theme.of(context).brightness == Brightness.dark
        ? Colors.white
        : const Color(0xFF41434B);

    final Widget fallbackChild = initialsText.isNotEmpty
        ? Text(
            initialsText,
            style: TextStyle(
              color: initialsColor,
              fontWeight: FontWeight.w700,
              fontSize: (radius * 0.75).clamp(10.0, 28.0),
              letterSpacing: 0.5,
            ),
          )
        : Icon(
            Icons.person_rounded,
            size: radius * 1.1,
            color: initialsColor.withValues(alpha: 0.75),
          );

    final Widget avatarWidget = CircleAvatar(
      radius: radius,
      backgroundColor: bgColor,
      backgroundImage: imageProvider,
      child: imageProvider == null ? fallbackChild : null,
    );

    final Widget interactiveAvatar = GestureDetector(
      onTap: onTap ?? (pressToViewLarger ? () => _viewLarger(context) : null),
      child: heroTag != null
          ? Hero(tag: heroTag!, child: avatarWidget)
          : avatarWidget,
    );

    if (!showOnlineDot) return interactiveAvatar;

    final double dotSize = radius < 35
        ? 12.0
        : (radius * 0.3).clamp(12.0, 24.0).toDouble();
    final double dotBorder = radius < 35 ? 2.0 : 2.5;

    return Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        interactiveAvatar,
        Positioned(
          right: 0,
          bottom: 0,
          child: Container(
            width: dotSize,
            height: dotSize,
            decoration: BoxDecoration(
              color: AppPalette.of(context).onlineDot,
              shape: BoxShape.circle,
              border: Border.all(color: AppPalette.of(context).background, width: dotBorder),
            ),
          ),
        ),
      ],
    );
  }

  ImageProvider? _getImageProvider(String? url) {
    if (url == null || url.isEmpty) return null;
    if (url.startsWith('data:image') && url.contains('base64,')) {
      try {
        final base64Str = url.split('base64,').last;
        return MemoryImage(base64Decode(base64Str));
      } catch (_) {}
    }
    if (url.startsWith('http://') || url.startsWith('https://')) {
      return CachedNetworkImageProvider(url);
    }
    if (!kIsWeb) {
      try {
        final file = File(url);
        if (file.existsSync()) {
          return FileImage(file);
        }
      } catch (_) {}
    }
    return null;
  }
}

/// A secure full-screen viewer for user profile pictures that prevents screenshots and recording.
class FullScreenPhotoViewer extends StatefulWidget {
  final String? photoUrl;
  final String? displayName;
  final Object? heroTag;

  const FullScreenPhotoViewer({
    super.key,
    required this.photoUrl,
    required this.displayName,
    this.heroTag,
  });

  @override
  State<FullScreenPhotoViewer> createState() => _FullScreenPhotoViewerState();
}

class _FullScreenPhotoViewerState extends State<FullScreenPhotoViewer> {
  @override
  void initState() {
    super.initState();
    _secureScreen();
  }

  @override
  void dispose() {
    _unsecureScreen();
    super.dispose();
  }

  static const _channel = MethodChannel('com.example.randomchat/security');

  Future<void> _secureScreen() async {
    if (!kIsWeb && Platform.isAndroid) {
      try {
        await _channel.invokeMethod('secureScreen', {'secure': true});
      } catch (_) {}
    }
  }

  Future<void> _unsecureScreen() async {
    if (!kIsWeb && Platform.isAndroid) {
      try {
        await _channel.invokeMethod('secureScreen', {'secure': true});
      } catch (_) {}
    }
  }

  ImageProvider? _getImageProvider(String? url) {
    if (url == null || url.isEmpty) return null;
    if (url.startsWith('data:image') && url.contains('base64,')) {
      try {
        final base64Str = url.split('base64,').last;
        return MemoryImage(base64Decode(base64Str));
      } catch (_) {}
    }
    if (url.startsWith('http://') || url.startsWith('https://')) {
      return CachedNetworkImageProvider(url);
    }
    if (!kIsWeb) {
      try {
        final file = File(url);
        if (file.existsSync()) {
          return FileImage(file);
        }
      } catch (_) {}
    }
    return null;
  }

  String _initials() {
    if (widget.displayName == null || widget.displayName!.trim().isEmpty) {
      return '?';
    }
    final parts = widget.displayName!.trim().split(' ');
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return parts[0][0].toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final ImageProvider? provider = _getImageProvider(widget.photoUrl);

    final Widget photoWidget = provider != null
        ? Image(image: provider, fit: BoxFit.contain)
        : Center(
            child: CircleAvatar(
              radius: 120,
              backgroundColor: AppPalette.of(context).surfaceVariant,
              child: Text(
                _initials(),
                style: TextStyle(
                  color: AppPalette.of(context).primary,
                  fontWeight: FontWeight.w600,
                  fontSize: 80,
                ),
              ),
            ),
          );

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: Text(
          widget.displayName ?? 'Profile Photo',
          style: const TextStyle(color: Colors.white, fontSize: 18),
        ),
      ),
      body: Center(
        child: widget.heroTag != null
            ? Hero(tag: widget.heroTag!, child: photoWidget)
            : photoWidget,
      ),
    );
  }
}

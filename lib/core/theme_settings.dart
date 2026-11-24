import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'theme.dart';

class ChatThemeSettings {
  final ChatThemePreset preset;
  final bool isDarkMode;
  final int? accentColorValue;
  final String? wallpaperPath;
  final double wallpaperDarkness;
  final double textScale;

  const ChatThemeSettings({
    this.preset = ChatThemePreset.whatsAppDark,
    this.isDarkMode = false,
    this.accentColorValue,
    this.wallpaperPath,
    this.wallpaperDarkness = 0.32,
    this.textScale = 1,
  });

  Color? get accentColor =>
      accentColorValue == null ? null : Color(accentColorValue!);

  ChatThemeSettings copyWith({
    ChatThemePreset? preset,
    bool? isDarkMode,
    int? accentColorValue,
    String? wallpaperPath,
    double? wallpaperDarkness,
    double? textScale,
    bool clearAccentColor = false,
    bool clearWallpaper = false,
  }) {
    return ChatThemeSettings(
      preset: preset ?? this.preset,
      isDarkMode: isDarkMode ?? this.isDarkMode,
      accentColorValue:
          clearAccentColor ? null : accentColorValue ?? this.accentColorValue,
      wallpaperPath:
          clearWallpaper ? null : wallpaperPath ?? this.wallpaperPath,
      wallpaperDarkness: wallpaperDarkness ?? this.wallpaperDarkness,
      textScale: textScale ?? this.textScale,
    );
  }

  Map<String, Object?> toJson() => {
        'preset': preset.name,
        'isDarkMode': isDarkMode,
        'accentColorValue': accentColorValue,
        'wallpaperPath': wallpaperPath,
        'wallpaperDarkness': wallpaperDarkness,
        'textScale': textScale,
      };

  factory ChatThemeSettings.fromJson(Map<String, dynamic> json) {
    final ChatThemePreset preset = ChatThemePreset.values.firstWhere(
      (value) => value.name == json['preset'],
      orElse: () => ChatThemePreset.whatsAppDark,
    );
    final double wallpaperDarkness =
        (json['wallpaperDarkness'] as num?)?.toDouble() ?? 0.32;
    final double textScale = (json['textScale'] as num?)?.toDouble() ?? 1;

    return ChatThemeSettings(
      preset: preset,
      isDarkMode: (json['isDarkMode'] as bool?) ?? false,
      accentColorValue: (json['accentColorValue'] as num?)?.toInt(),
      wallpaperPath: json['wallpaperPath'] as String?,
      wallpaperDarkness: wallpaperDarkness.clamp(0, 0.75).toDouble(),
      textScale: textScale.clamp(0.9, 1.2).toDouble(),
    );
  }
}

class ThemeSettingsStore {
  static const String _settingsKey = 'randomchat.themeSettings.v1';

  Future<ChatThemeSettings> load() async {
    final SharedPreferences preferences = await SharedPreferences.getInstance();
    final String? saved = preferences.getString(_settingsKey);
    if (saved == null) return const ChatThemeSettings();

    final Object? decoded = jsonDecode(saved);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Saved theme settings are not an object.');
    }
    return ChatThemeSettings.fromJson(decoded);
  }

  Future<void> save(ChatThemeSettings settings) async {
    final SharedPreferences preferences = await SharedPreferences.getInstance();
    final bool saved = await preferences.setString(
      _settingsKey,
      jsonEncode(settings.toJson()),
    );
    if (!saved) {
      throw StateError('The device did not save the theme settings.');
    }
  }

  Future<String> copyWallpaper(String sourcePath) async {
    if (kIsWeb) {
      throw UnsupportedError('Local chat wallpapers are available on mobile.');
    }

    final File source = File(sourcePath);
    if (!await source.exists()) {
      throw FileSystemException('The selected image is no longer available.');
    }

    final Directory directory = await _wallpaperDirectory();
    await directory.create(recursive: true);
    final String extension = sourcePath.split('.').last.toLowerCase();
    final String safeExtension =
        const {'jpg', 'jpeg', 'png', 'webp'}.contains(extension)
            ? extension
            : 'jpg';
    final File destination = File(
      '${directory.path}${Platform.pathSeparator}wallpaper-${DateTime.now().microsecondsSinceEpoch}.$safeExtension',
    );
    await source.copy(destination.path);
    return destination.path;
  }

  Future<void> deleteWallpaper(String path) async {
    if (kIsWeb) return;
    final Directory directory = await _wallpaperDirectory();
    final File image = File(path);
    if (image.parent.absolute.path.toLowerCase() !=
        directory.absolute.path.toLowerCase()) {
      throw ArgumentError.value(path, 'path', 'Not an app-owned wallpaper.');
    }
    if (await image.exists()) await image.delete();
  }

  Future<Directory> _wallpaperDirectory() async {
    final Directory supportDirectory = await getApplicationSupportDirectory();
    return Directory(
      '${supportDirectory.path}${Platform.pathSeparator}chat_wallpapers',
    );
  }
}

class ThemeSettingsNotifier extends StateNotifier<ChatThemeSettings> {
  final ThemeSettingsStore _store;
  Future<void> _saveQueue = Future<void>.value();
  bool _changedBeforeLoad = false;

  ThemeSettingsNotifier({ThemeSettingsStore? store})
      : _store = store ?? ThemeSettingsStore(),
        super(const ChatThemeSettings()) {
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final ChatThemeSettings saved = await _store.load();
      if (mounted && !_changedBeforeLoad) state = saved;
    } on Object catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          context: ErrorDescription('while loading local theme settings'),
        ),
      );
    }
  }

  Future<void> setPreset(ChatThemePreset preset) =>
      _save(state.copyWith(preset: preset));

  Future<void> setDarkMode(bool isDarkMode) =>
      _save(state.copyWith(isDarkMode: isDarkMode));

  Future<void> setAccentColor(Color? color) => _save(
        state.copyWith(
          accentColorValue: color?.toARGB32(),
          clearAccentColor: color == null,
        ),
      );

  Future<void> setTextScale(double scale) =>
      _save(state.copyWith(textScale: scale));

  void previewTextScale(double scale) {
    state = state.copyWith(textScale: scale);
  }

  void previewWallpaperDarkness(double darkness) {
    state = state.copyWith(wallpaperDarkness: darkness);
  }

  Future<void> saveCurrent() => _save(state);

  Future<void> setWallpaper(String sourcePath) async {
    final String newPath = await _store.copyWallpaper(sourcePath);
    final String? oldPath = state.wallpaperPath;
    try {
      await _save(state.copyWith(wallpaperPath: newPath));
    } on Object {
      await _store.deleteWallpaper(newPath);
      rethrow;
    }
    if (oldPath != null && oldPath != newPath) {
      try {
        await _store.deleteWallpaper(oldPath);
      } on Object catch (error, stackTrace) {
        FlutterError.reportError(
          FlutterErrorDetails(
            exception: error,
            stack: stackTrace,
            context: ErrorDescription('while removing an old chat wallpaper'),
          ),
        );
      }
    }
  }

  Future<void> clearWallpaper() async {
    final String? oldPath = state.wallpaperPath;
    await _save(state.copyWith(clearWallpaper: true));
    if (oldPath != null) await _store.deleteWallpaper(oldPath);
  }

  Future<void> _save(ChatThemeSettings next) {
    _changedBeforeLoad = true;
    state = next;
    final Future<void> save = _saveQueue.then((_) => _store.save(next));
    _saveQueue = save.then<void>(
      (_) {},
      onError: (Object _, StackTrace __) {},
    );
    return save;
  }
}

final StateNotifierProvider<ThemeSettingsNotifier, ChatThemeSettings>
    themeSettingsProvider =
    StateNotifierProvider<ThemeSettingsNotifier, ChatThemeSettings>(
  (ref) => ThemeSettingsNotifier(),
);

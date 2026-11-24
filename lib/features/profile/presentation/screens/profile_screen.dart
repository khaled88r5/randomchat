import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:randomchat/core/providers.dart';
import 'package:randomchat/data/repositories/auth_repo.dart';
import 'package:randomchat/data/repositories/user_repo.dart';
import 'package:randomchat/core/services/haptic_service.dart';
import 'package:randomchat/core/theme.dart';
import 'package:randomchat/core/theme_settings.dart';
import 'package:randomchat/core/services/request_error_service.dart';
import 'package:randomchat/shared/presentation/widgets/user_avatar.dart';
import 'package:randomchat/features/profile/presentation/widgets/lucky_wheel_dialog.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  bool _editingName = false;
  bool _uploadingPhoto = false;
  bool _savingName = false;
  final TextEditingController _nameCtrl = TextEditingController();

  bool _editingStatus = false;
  bool _savingStatus = false;
  final TextEditingController _statusCtrl = TextEditingController();

  static const List<String> _allTags = [
    '#Gaming',
    '#Anime',
    '#Music',
    '#Tech',
    '#Travel',
    '#Fitness',
    '#Movies',
    '#Food',
    '#Art',
    '#Crypto',
  ];

  static const List<Color> _accentChoices = [
    Color(0xFF7C86B2),
    Color(0xFF91A8C6),
    Color(0xFF789B9B),
    Color(0xFFA68EBB),
    Color(0xFFB99A7A),
    Color(0xFF9E8190),
  ];

  @override
  void dispose() {
    _nameCtrl.dispose();
    _statusCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickAndUploadPhoto(String uid) async {
    final ImagePicker picker = ImagePicker();
    final XFile? picked = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 512,
      maxHeight: 512,
      imageQuality: 80,
    );
    if (picked == null) return;

    setState(() => _uploadingPhoto = true);
    try {
      final bytes = await picked.readAsBytes();
      final String base64Image =
          'data:image/jpeg;base64,${base64.encode(bytes)}';

      await ref
          .read(userRepoProvider)
          .updateProfilePhoto(uid: uid, photoUrl: base64Image);
    } on Object catch (error, stackTrace) {
      _showRequestError(error, stackTrace);
    } finally {
      if (mounted) setState(() => _uploadingPhoto = false);
    }
  }

  Future<void> _saveName(String uid) async {
    final String name = _nameCtrl.text.trim();
    if (name.isEmpty || name.length < 3) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Name must be at least 3 characters')),
      );
      return;
    }
    setState(() => _savingName = true);
    try {
      await ref.read(userRepoProvider).updateDisplayName(uid: uid, name: name);
      setState(() => _editingName = false);
    } on Object catch (error, stackTrace) {
      _showRequestError(error, stackTrace);
    } finally {
      if (mounted) setState(() => _savingName = false);
    }
  }

  Future<void> _saveStatus(String uid) async {
    final String status = _statusCtrl.text.trim();
    if (status.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Status cannot be empty')));
      return;
    }
    setState(() => _savingStatus = true);
    try {
      await ref.read(userRepoProvider).updateStatus(uid: uid, status: status);
      setState(() => _editingStatus = false);
    } on Object catch (error, stackTrace) {
      _showRequestError(error, stackTrace);
    } finally {
      if (mounted) setState(() => _savingStatus = false);
    }
  }

  Future<void> _updateTheme(Future<void> Function() update) async {
    try {
      await update();
    } on Object catch (error, stackTrace) {
      _showRequestError(error, stackTrace);
    }
  }

  Future<void> _pickChatWallpaper() async {
    if (kIsWeb) {
      RequestErrorService.show(
        context,
        UnsupportedError('Local chat wallpapers are available on mobile.'),
      );
      return;
    }
    try {
      final XFile? image = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 85,
      );
      if (image == null) return;
      await ref.read(themeSettingsProvider.notifier).setWallpaper(image.path);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Wallpaper saved on this device only.')),
      );
    } on Object catch (error, stackTrace) {
      _showRequestError(error, stackTrace);
    }
  }

  void _showRequestError(Object error, StackTrace stackTrace) {
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: error,
        stack: stackTrace,
        context: ErrorDescription('while processing a profile request'),
      ),
    );
    if (mounted) RequestErrorService.show(context, error);
  }

  Future<void> _removeChatWallpaper() async {
    await _updateTheme(ref.read(themeSettingsProvider.notifier).clearWallpaper);
  }

  Future<void> _saveAppearanceSettings() async {
    await _updateTheme(ref.read(themeSettingsProvider.notifier).saveCurrent);
  }

  void _toggleTag(String uid, List<String> currentTags, String tag) async {
    final List<String> updated = List.from(currentTags);
    if (updated.contains(tag)) {
      updated.remove(tag);
    } else {
      if (updated.length >= 5) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('You can select up to 5 interest tags')),
        );
        return;
      }
      updated.add(tag);
    }
    try {
      await ref.read(userRepoProvider).updateInterests(uid, updated);
    } on Object catch (error, stackTrace) {
      _showRequestError(error, stackTrace);
    }
  }

  void _showAddTagDialog(String uid) {
    final TextEditingController tagCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (dialogCtx) {
        return AlertDialog(
          title: const Text('Add Custom Interest Tag'),
          content: TextField(
            controller: tagCtrl,
            autofocus: true,
            decoration: const InputDecoration(
              hintText: 'e.g. Anime, Coding, Movies',
              prefixText: '#',
            ),
            onSubmitted: (val) async {
              final String text = val.trim();
              if (text.isNotEmpty) {
                Navigator.pop(dialogCtx);
                await ref.read(userRepoProvider).addCustomTag(uid, text);
              }
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () async {
                final String text = tagCtrl.text.trim();
                if (text.isNotEmpty) {
                  Navigator.pop(dialogCtx);
                  await ref.read(userRepoProvider).addCustomTag(uid, text);
                }
              },
              child: const Text('Save Tag'),
            ),
          ],
        );
      },
    );
  }

  void _confirmDeleteTag(String uid, String tag) {
    showDialog(
      context: context,
      builder: (dialogCtx) {
        return AlertDialog(
          title: Text('Delete $tag?'),
          content: Text('Remove $tag from your saved tags list?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppPalette.of(context).error,
              ),
              onPressed: () async {
                Navigator.pop(dialogCtx);
                await ref.read(userRepoProvider).deleteCustomTag(uid, tag);
              },
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final uid = ref.read(authRepoProvider).currentUser?.uid;
    final userDocAsync = ref.watch(currentUserDocProvider);
    final themeSettings = ref.watch(themeSettingsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('My Profile')),
      body: userDocAsync.when(
        data: (snapshot) {
          final data = snapshot.data();
          final String displayName =
              (data?['displayName'] as String?) ?? 'Anonymous';
          final String? photoUrl = data?['photoUrl'] as String?;
          final String email = (data?['email'] as String?) ?? '';
          final String status = (data?['status'] as String?) ?? 'new account';
          final String? shareCode = data?['shareCode'] as String?;
          final bool showInDiscover =
              (data?['showInDiscover'] as bool?) ?? true;
          final List<String> myInterests = List<String>.from(
            data?['interests'] ?? [],
          );
          final int streakDays = (data?['streakDays'] as num?)?.toInt() ?? 0;

          if (!_editingName && _nameCtrl.text.isEmpty) {
            _nameCtrl.text = displayName;
          }
          if (!_editingStatus && _statusCtrl.text.isEmpty) {
            _statusCtrl.text = status;
          }

          return SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: <Widget>[
                // ── Avatar ──
                Stack(
                  children: <Widget>[
                    UserAvatar(
                      photoUrl: photoUrl,
                      displayName: displayName,
                      radius: 56,
                      pressToViewLarger: true,
                      heroTag: 'profile_avatar',
                    ),
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: CircleAvatar(
                        radius: 18,
                        backgroundColor: AppPalette.of(context).primary,
                        child: IconButton(
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 36,
                            minHeight: 36,
                          ),
                          icon: _uploadingPhoto
                              ? SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: AppPalette.of(context).onPrimary,
                                  ),
                                )
                              : Icon(
                                  Icons.camera_alt_rounded,
                                  size: 18,
                                  color: AppPalette.of(context).onPrimary,
                                ),
                          onPressed: uid != null
                              ? () => _pickAndUploadPhoto(uid)
                              : null,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),

                // ── Streak & Lucky Wheel Card ──
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    color: AppPalette.of(context).surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: AppPalette.of(
                        context,
                      ).primary.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.local_fire_department_rounded,
                        color: AppPalette.of(context).primary,
                        size: 24,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '$streakDays-day streak',
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              'Daily chat bonus',
                              style: TextStyle(
                                fontSize: 11,
                                color: AppPalette.of(context).subtitle,
                              ),
                            ),
                          ],
                        ),
                      ),
                      ElevatedButton.icon(
                        onPressed: () => LuckyWheelDialog.show(context),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppPalette.of(context).primary,
                          foregroundColor: AppPalette.of(context).onPrimary,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                        ),
                        icon: const Icon(Icons.casino_rounded, size: 16),
                        label: const Text('Spin'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // ── Display name ──
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 16,
                  ),
                  decoration: BoxDecoration(
                    color: AppPalette.of(context).surface,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    children: <Widget>[
                      Icon(
                        Icons.person_outline_rounded,
                        color: AppPalette.of(context).subtitle,
                        size: 22,
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              'Display Name',
                              style: Theme.of(
                                context,
                              ).textTheme.bodySmall!.copyWith(fontSize: 11),
                            ),
                            const SizedBox(height: 4),
                            _editingName
                                ? TextField(
                                    controller: _nameCtrl,
                                    autofocus: true,
                                    decoration: const InputDecoration(
                                      border: InputBorder.none,
                                      enabledBorder: InputBorder.none,
                                      focusedBorder: InputBorder.none,
                                      contentPadding: EdgeInsets.zero,
                                      isDense: true,
                                      filled: false,
                                    ),
                                    style: Theme.of(
                                      context,
                                    ).textTheme.bodyLarge,
                                    onSubmitted: (_) => _saveName(uid!),
                                  )
                                : Text(
                                    displayName,
                                    style: Theme.of(
                                      context,
                                    ).textTheme.bodyLarge,
                                  ),
                          ],
                        ),
                      ),
                      if (_editingName)
                        _savingName
                            ? SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: AppPalette.of(context).primary,
                                ),
                              )
                            : Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  IconButton(
                                    onPressed: () =>
                                        setState(() => _editingName = false),
                                    icon: Icon(
                                      Icons.close,
                                      size: 20,
                                      color: AppPalette.of(context).error,
                                    ),
                                  ),
                                  IconButton(
                                    onPressed: () => _saveName(uid!),
                                    icon: Icon(
                                      Icons.check,
                                      size: 20,
                                      color: AppPalette.of(context).primary,
                                    ),
                                  ),
                                ],
                              )
                      else
                        IconButton(
                          onPressed: () => setState(() => _editingName = true),
                          icon: Icon(
                            Icons.edit_rounded,
                            size: 20,
                            color: AppPalette.of(context).primary,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // ── Interest Match Tags ──
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppPalette.of(context).surface,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.local_offer_outlined,
                            color: AppPalette.of(context).primary,
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Interest Tags (Select up to 5)',
                              style: Theme.of(context).textTheme.titleSmall!
                                  .copyWith(fontWeight: FontWeight.bold),
                            ),
                          ),
                          IconButton(
                            constraints: const BoxConstraints(
                              minWidth: 36,
                              minHeight: 36,
                            ),
                            icon: Icon(
                              Icons.add_circle_outline_rounded,
                              color: AppPalette.of(context).primary,
                              size: 22,
                            ),
                            tooltip: 'Write & Save Custom Tag',
                            onPressed: uid != null
                                ? () => _showAddTagDialog(uid)
                                : null,
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Prioritizes matching you with people who share your interests. Long-press any tag to delete it.',
                        style: TextStyle(
                          fontSize: 11,
                          color: AppPalette.of(context).subtitle,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Builder(
                        builder: (context) {
                          final List<String> customTags = List<String>.from(
                            data?['customTags'] ?? [],
                          );
                          final Set<String> combinedTags = {
                            ..._allTags,
                            ...customTags,
                          };

                          return Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              ...combinedTags.map((tag) {
                                final bool isSelected = myInterests.contains(
                                  tag,
                                );
                                return GestureDetector(
                                  onLongPress: uid != null
                                      ? () => _confirmDeleteTag(uid, tag)
                                      : null,
                                  child: FilterChip(
                                    selected: isSelected,
                                    label: Text(tag),
                                    selectedColor: AppPalette.of(
                                      context,
                                    ).primary,
                                    backgroundColor: AppPalette.of(
                                      context,
                                    ).surfaceVariant,
                                    labelStyle: TextStyle(
                                      fontSize: 12,
                                      color: isSelected
                                          ? AppPalette.of(context).onPrimary
                                          : AppPalette.of(context).onSurface,
                                      fontWeight: isSelected
                                          ? FontWeight.bold
                                          : FontWeight.normal,
                                    ),
                                    onSelected: (_) {
                                      if (uid != null) {
                                        _toggleTag(uid, myInterests, tag);
                                      }
                                    },
                                  ),
                                );
                              }),
                              ActionChip(
                                avatar: Icon(
                                  Icons.add_rounded,
                                  size: 16,
                                  color: AppPalette.of(context).primary,
                                ),
                                label: const Text('Add Tag'),
                                backgroundColor: AppPalette.of(
                                  context,
                                ).surfaceVariant,
                                side: BorderSide(
                                  color: AppPalette.of(
                                    context,
                                  ).primary.withValues(alpha: 0.4),
                                ),
                                onPressed: uid != null
                                    ? () => _showAddTagDialog(uid)
                                    : null,
                              ),
                            ],
                          );
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // ── Appearance settings ──
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surface,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.palette_outlined,
                            color: Theme.of(context).colorScheme.primary,
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          Text(
                            'Appearance',
                            style: Theme.of(context).textTheme.titleSmall!
                                .copyWith(fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Themes apply across the app and chat.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Dark mode'),
                        subtitle: const Text('Use a darker palette'),
                        value: themeSettings.isDarkMode,
                        onChanged: (value) => unawaited(
                          _updateTheme(
                            () => ref
                                .read(themeSettingsProvider.notifier)
                                .setDarkMode(value),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: ChatThemePreset.values.map((preset) {
                          final ChatThemeColors colors =
                              ChatThemeColors.presets[preset]!;
                          final Color previewAccent = themeSettings.isDarkMode
                              ? colors.primary
                              : colors.lightPrimary;
                          return ChoiceChip(
                            selected: themeSettings.preset == preset,
                            avatar: CircleAvatar(
                              radius: 6,
                              backgroundColor: previewAccent,
                            ),
                            label: Text(colors.name),
                            selectedColor: previewAccent.withValues(
                              alpha: 0.24,
                            ),
                            backgroundColor: Theme.of(
                              context,
                            ).colorScheme.surfaceContainerHighest,
                            labelStyle: TextStyle(
                              color: Theme.of(context).colorScheme.onSurface,
                            ),
                            onSelected: (selected) {
                              if (selected) {
                                unawaited(
                                  _updateTheme(
                                    () => ref
                                        .read(themeSettingsProvider.notifier)
                                        .setPreset(preset),
                                  ),
                                );
                              }
                            },
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Text(
                            'Accent color',
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          const Spacer(),
                          TextButton(
                            onPressed: themeSettings.accentColor == null
                                ? null
                                : () => unawaited(
                                    _updateTheme(
                                      () => ref
                                          .read(themeSettingsProvider.notifier)
                                          .setAccentColor(null),
                                    ),
                                  ),
                            child: const Text('Theme default'),
                          ),
                        ],
                      ),
                      Wrap(
                        spacing: 12,
                        children: _accentChoices.map((color) {
                          final bool selected =
                              themeSettings.accentColorValue ==
                              color.toARGB32();
                          return Semantics(
                            button: true,
                            selected: selected,
                            label: 'Choose accent color',
                            child: InkWell(
                              customBorder: const CircleBorder(),
                              onTap: () => unawaited(
                                _updateTheme(
                                  () => ref
                                      .read(themeSettingsProvider.notifier)
                                      .setAccentColor(color),
                                ),
                              ),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 150),
                                width: 36,
                                height: 36,
                                decoration: BoxDecoration(
                                  color: color,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: selected
                                        ? Theme.of(
                                            context,
                                          ).colorScheme.onSurface
                                        : Colors.transparent,
                                    width: 2,
                                  ),
                                ),
                                child: selected
                                    ? Icon(
                                        Icons.check,
                                        size: 18,
                                        color: AppPalette.of(context).onPrimary,
                                      )
                                    : null,
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Text size',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      Slider(
                        min: 0.9,
                        max: 1.2,
                        divisions: 6,
                        value: themeSettings.textScale,
                        label: '${(themeSettings.textScale * 100).round()}%',
                        onChanged: ref
                            .read(themeSettingsProvider.notifier)
                            .previewTextScale,
                        onChangeEnd: (_) =>
                            unawaited(_saveAppearanceSettings()),
                      ),
                      if (!kIsWeb) ...[
                        const Divider(height: 24),
                        Text(
                          'Chat wallpaper',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Stored only on this device. It is never uploaded.',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        if (themeSettings.wallpaperPath != null) ...[
                          const SizedBox(height: 10),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: Image.file(
                              File(themeSettings.wallpaperPath!),
                              width: double.infinity,
                              height: 112,
                              fit: BoxFit.cover,
                              errorBuilder: (context, error, stackTrace) =>
                                  const SizedBox(
                                    height: 72,
                                    child: Center(
                                      child: Text(
                                        'Saved wallpaper is unavailable',
                                      ),
                                    ),
                                  ),
                            ),
                          ),
                          Row(
                            children: [
                              const Text('Dim image'),
                              Expanded(
                                child: Slider(
                                  min: 0,
                                  max: 0.75,
                                  divisions: 15,
                                  value: themeSettings.wallpaperDarkness,
                                  onChanged: ref
                                      .read(themeSettingsProvider.notifier)
                                      .previewWallpaperDarkness,
                                  onChangeEnd: (_) =>
                                      unawaited(_saveAppearanceSettings()),
                                ),
                              ),
                            ],
                          ),
                        ],
                        Wrap(
                          spacing: 8,
                          children: [
                            OutlinedButton.icon(
                              onPressed: _pickChatWallpaper,
                              icon: const Icon(Icons.image_outlined, size: 18),
                              label: Text(
                                themeSettings.wallpaperPath == null
                                    ? 'Choose photo'
                                    : 'Change photo',
                              ),
                            ),
                            if (themeSettings.wallpaperPath != null)
                              TextButton(
                                onPressed: _removeChatWallpaper,
                                child: const Text('Remove'),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // ── Haptic Engine Switch ──
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: AppPalette.of(context).surface,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.vibration_rounded,
                        color: AppPalette.of(context).subtitle,
                        size: 22,
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Text(
                          'Haptic Vibrations',
                          style: TextStyle(
                            fontSize: 15,
                            color: AppPalette.of(context).onSurface,
                          ),
                        ),
                      ),
                      Consumer(
                        builder: (context, ref, _) {
                          final enabled = ref.watch(hapticsEnabledProvider);
                          return Switch(
                            value: enabled,
                            activeThumbColor: AppPalette.of(context).primary,
                            onChanged: (val) {
                              ref.read(hapticsEnabledProvider.notifier).state =
                                  val;
                            },
                          );
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // ── Unique Shareable ID Card ──
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 16,
                  ),
                  decoration: BoxDecoration(
                    color: AppPalette.of(context).surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: AppPalette.of(
                        context,
                      ).primary.withValues(alpha: 0.3),
                      width: 1.5,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.qr_code_rounded,
                            color: AppPalette.of(context).primary,
                            size: 22,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'My Unique Chat ID',
                                  style: Theme.of(context).textTheme.titleSmall!
                                      .copyWith(
                                        fontWeight: FontWeight.bold,
                                        color: AppPalette.of(context).primary,
                                      ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Share this code so others can start chatting with you directly',
                                  style: Theme.of(context).textTheme.bodySmall!
                                      .copyWith(
                                        fontSize: 11,
                                        color: AppPalette.of(context).subtitle,
                                      ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: AppPalette.of(context).surfaceVariant,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: SelectableText(
                                shareCode ?? 'Generating...',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 1.2,
                                  color: AppPalette.of(context).onSurface,
                                  fontSize: 15,
                                ),
                              ),
                            ),
                            IconButton(
                              constraints: const BoxConstraints(
                                minWidth: 44,
                                minHeight: 44,
                              ),
                              icon: Icon(
                                Icons.copy_rounded,
                                color: AppPalette.of(context).primary,
                                size: 20,
                              ),
                              tooltip: 'Copy ID',
                              onPressed: () {
                                if (shareCode != null) {
                                  Clipboard.setData(
                                    ClipboardData(text: shareCode),
                                  );
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('Chat ID copied!'),
                                    ),
                                  );
                                }
                              },
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // ── Status ──
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 16,
                  ),
                  decoration: BoxDecoration(
                    color: AppPalette.of(context).surface,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    children: <Widget>[
                      Icon(
                        Icons.info_outline_rounded,
                        color: AppPalette.of(context).subtitle,
                        size: 22,
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              'Status / About Me',
                              style: Theme.of(
                                context,
                              ).textTheme.bodySmall!.copyWith(fontSize: 11),
                            ),
                            const SizedBox(height: 4),
                            _editingStatus
                                ? TextField(
                                    controller: _statusCtrl,
                                    autofocus: true,
                                    decoration: const InputDecoration(
                                      border: InputBorder.none,
                                      enabledBorder: InputBorder.none,
                                      focusedBorder: InputBorder.none,
                                      contentPadding: EdgeInsets.zero,
                                      isDense: true,
                                      filled: false,
                                    ),
                                    style: Theme.of(
                                      context,
                                    ).textTheme.bodyLarge,
                                    onSubmitted: (_) => _saveStatus(uid!),
                                  )
                                : Text(
                                    status,
                                    style: Theme.of(
                                      context,
                                    ).textTheme.bodyLarge,
                                  ),
                          ],
                        ),
                      ),
                      if (_editingStatus)
                        _savingStatus
                            ? SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: AppPalette.of(context).primary,
                                ),
                              )
                            : Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  IconButton(
                                    onPressed: () =>
                                        setState(() => _editingStatus = false),
                                    icon: Icon(
                                      Icons.close,
                                      size: 20,
                                      color: AppPalette.of(context).error,
                                    ),
                                  ),
                                  IconButton(
                                    onPressed: () => _saveStatus(uid!),
                                    icon: Icon(
                                      Icons.check,
                                      size: 20,
                                      color: AppPalette.of(context).primary,
                                    ),
                                  ),
                                ],
                              )
                      else
                        IconButton(
                          onPressed: () =>
                              setState(() => _editingStatus = true),
                          icon: Icon(
                            Icons.edit_rounded,
                            size: 20,
                            color: AppPalette.of(context).primary,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // ── Email ──
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 16,
                  ),
                  decoration: BoxDecoration(
                    color: AppPalette.of(context).surface,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    children: <Widget>[
                      Icon(
                        Icons.email_outlined,
                        color: AppPalette.of(context).subtitle,
                        size: 22,
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              'Email',
                              style: Theme.of(
                                context,
                              ).textTheme.bodySmall!.copyWith(fontSize: 11),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              email,
                              style: Theme.of(context).textTheme.bodyLarge,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // ── Show in Discover Toggle ──
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: AppPalette.of(context).surface,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    children: <Widget>[
                      Icon(
                        Icons.explore_outlined,
                        color: AppPalette.of(context).subtitle,
                        size: 22,
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              'Show in Discover',
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Allow strangers to find you in random matching',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      Switch(
                        value: showInDiscover,
                        onChanged: uid != null
                            ? (val) {
                                ref
                                    .read(userRepoProvider)
                                    .toggleShowInDiscover(uid: uid, show: val);
                              }
                            : null,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 28),

                // ── Logout ──
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      final bool? confirm = await showDialog<bool>(
                        context: context,
                        builder: (context) => AlertDialog(
                          title: const Text('Sign Out'),
                          content: const Text(
                            'Are you sure you want to sign out?',
                          ),
                          actions: <Widget>[
                            TextButton(
                              onPressed: () => Navigator.pop(context, false),
                              child: const Text('Cancel'),
                            ),
                            ElevatedButton(
                              onPressed: () => Navigator.pop(context, true),
                              child: const Text('Sign Out'),
                            ),
                          ],
                        ),
                      );

                      if (confirm == true) {
                        await ref.read(authRepoProvider).signOut();
                      }
                    },
                    icon: Icon(
                      Icons.logout_rounded,
                      color: AppPalette.of(context).error,
                    ),
                    label: Text(
                      'Sign Out',
                      style: TextStyle(color: AppPalette.of(context).error),
                    ),
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(color: AppPalette.of(context).error),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Text(
            'Error loading profile: $e',
            style: TextStyle(color: AppPalette.of(context).error),
          ),
        ),
      ),
    );
  }
}

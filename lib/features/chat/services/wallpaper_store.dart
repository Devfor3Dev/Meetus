import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Un fond d'écran de discussion : une image à télécharger, ou aucun (noir uni).
class ChatWallpaper {
  const ChatWallpaper.none()
      : id = 'none',
        title = 'Aucun',
        url = null,
        thumbUrl = null,
        localPath = null;

  const ChatWallpaper.image({
    required this.id,
    required this.title,
    required this.url,
    this.thumbUrl,
    this.localPath,
  });

  final String id;
  final String title;
  final String? url;

  /// Petite version pour la grille, avant le téléchargement.
  final String? thumbUrl;
  final String? localPath;

  bool get isImage => url != null;
  bool get downloaded => localPath != null;

  ChatWallpaper withLocalPath(String path) =>
      ChatWallpaper.image(id: id, title: title, url: url, thumbUrl: thumbUrl, localPath: path);
}

class WallpaperState {
  const WallpaperState({
    this.selectedId = 'none',
    this.dim = 0.35,
    this.catalog = const [],
    this.downloading = const {},
    this.error,
  });

  final String selectedId;

  /// Voile noir posé sur le fond pour que le texte reste lisible (0 à 0,8).
  final double dim;
  final List<ChatWallpaper> catalog;
  final Set<String> downloading;
  final String? error;

  WallpaperState copyWith({
    String? selectedId,
    double? dim,
    List<ChatWallpaper>? catalog,
    Set<String>? downloading,
    String? error,
    bool clearError = false,
  }) =>
      WallpaperState(
        selectedId: selectedId ?? this.selectedId,
        dim: dim ?? this.dim,
        catalog: catalog ?? this.catalog,
        downloading: downloading ?? this.downloading,
        error: clearError ? null : (error ?? this.error),
      );

  List<ChatWallpaper> get all => [const ChatWallpaper.none(), ...catalog];

  ChatWallpaper get selected =>
      all.firstWhere((w) => w.id == selectedId, orElse: () => const ChatWallpaper.none());
}

/// Les fonds se téléchargent depuis un catalogue, puis restent sur le téléphone.
///
/// Par défaut : les photos de Lorem Picsum (images Unsplash, usage libre), en 1080 × 1920.
/// Pour votre propre sélection : `--dart-define=WALLPAPER_CATALOG_URL=https://.../wallpapers.json`
/// avec la forme `[{"id":"...","title":"...","url":"https://.../image.jpg","thumb":"https://.../mini.jpg"}]`.
class WallpaperController extends StateNotifier<WallpaperState> {
  WallpaperController({Dio? dio}) : _dio = dio ?? Dio(), super(const WallpaperState()) {
    _load();
  }

  static const String _catalogUrl = String.fromEnvironment('WALLPAPER_CATALOG_URL');
  static const String _picsumList = 'https://picsum.photos/v2/list?page=3&limit=30';

  final Dio _dio;

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    state = state.copyWith(
      selectedId: prefs.getString('chat_wallpaper') ?? 'none',
      dim: prefs.getDouble('chat_wallpaper_dim') ?? 0.35,
    );
    await refreshCatalog();
  }

  Future<void> refreshCatalog() async {
    try {
      final dir = await _directory();
      final items = <ChatWallpaper>[];
      if (_catalogUrl.isNotEmpty) {
        final response = await _dio.get<String>(_catalogUrl);
        for (final raw in jsonDecode(response.data ?? '[]') as List) {
          final map = raw as Map;
          final id = map['id'] as String;
          final file = File('${dir.path}/$id.jpg');
          items.add(ChatWallpaper.image(
            id: id,
            title: (map['title'] as String?) ?? id,
            url: map['url'] as String,
            thumbUrl: map['thumb'] as String?,
            localPath: file.existsSync() ? file.path : null,
          ));
        }
      } else {
        final response = await _dio.get<List<dynamic>>(_picsumList);
        for (final raw in response.data ?? const []) {
          final map = raw as Map;
          final number = map['id'] as String;
          final id = 'picsum_$number';
          final file = File('${dir.path}/$id.jpg');
          items.add(ChatWallpaper.image(
            id: id,
            title: (map['author'] as String?) ?? 'Photo $number',
            url: 'https://picsum.photos/id/$number/1080/1920',
            thumbUrl: 'https://picsum.photos/id/$number/200/360',
            localPath: file.existsSync() ? file.path : null,
          ));
        }
      }
      state = state.copyWith(catalog: items, clearError: true);
    } catch (_) {
      state = state.copyWith(error: 'Impossible de charger les fonds d’écran. Vérifiez votre connexion.');
    }
  }

  Future<Directory> _directory() async {
    final base = await getApplicationDocumentsDirectory();
    final dir = Directory('${base.path}/wallpapers');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return dir;
  }

  Future<void> download(ChatWallpaper wallpaper) async {
    if (!wallpaper.isImage || state.downloading.contains(wallpaper.id)) return;
    state = state.copyWith(downloading: {...state.downloading, wallpaper.id}, clearError: true);
    try {
      final dir = await _directory();
      final path = '${dir.path}/${wallpaper.id}.jpg';
      await _dio.download(wallpaper.url!, path);
      state = state.copyWith(
        catalog: [for (final w in state.catalog) w.id == wallpaper.id ? w.withLocalPath(path) : w],
      );
      await select(wallpaper.id);
    } catch (_) {
      state = state.copyWith(error: 'Le téléchargement a échoué. Vérifiez votre connexion.');
    } finally {
      state = state.copyWith(downloading: {...state.downloading}..remove(wallpaper.id));
    }
  }

  Future<void> select(String id) async {
    state = state.copyWith(selectedId: id);
    (await SharedPreferences.getInstance()).setString('chat_wallpaper', id);
  }

  Future<void> setDim(double value) async {
    state = state.copyWith(dim: value);
    (await SharedPreferences.getInstance()).setDouble('chat_wallpaper_dim', value);
  }
}

final wallpaperProvider =
    StateNotifierProvider<WallpaperController, WallpaperState>((ref) => WallpaperController());

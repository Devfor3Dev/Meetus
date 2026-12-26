import 'package:dio/dio.dart';

class RemoteMedia {
  const RemoteMedia({required this.id, required this.previewUrl, required this.url, required this.ratio});

  final String id;
  final String previewUrl;
  final String url;

  /// largeur / hauteur
  final double ratio;
}

/// GIF et stickers venus de GIPHY. Les applications de messagerie ne stockent pas ces banques : elles
/// les demandent à un service (GIPHY, Klipy…) au moment où on ouvre le panneau.
///
/// La clé se passe au lancement : `--dart-define=GIPHY_API_KEY=...`. GIPHY demande d'afficher « Powered by GIPHY ».
class GifProvider {
  GifProvider({Dio? dio, String? apiKey}) : _dio = dio ?? Dio(), _key = apiKey ?? _envKey;

  static const String _envKey = String.fromEnvironment('GIPHY_API_KEY');

  final Dio _dio;
  final String _key;

  bool get ready => _key.isNotEmpty;

  Future<List<RemoteMedia>> fetch({required bool stickers, String query = ''}) async {
    if (!ready) return const [];
    final kind = stickers ? 'stickers' : 'gifs';
    final path = query.trim().isEmpty ? '$kind/trending' : '$kind/search';
    final response = await _dio.get<Map<String, dynamic>>(
      'https://api.giphy.com/v1/$path',
      queryParameters: {
        'api_key': _key,
        'limit': 36,
        'rating': 'pg-13',
        'lang': 'fr',
        if (query.trim().isNotEmpty) 'q': query.trim(),
      },
    );
    final data = (response.data?['data'] as List?) ?? const [];
    final out = <RemoteMedia>[];
    for (final raw in data) {
      final images = (raw as Map)['images'] as Map?;
      final preview = images?['fixed_width_small'] as Map? ?? images?['fixed_width'] as Map?;
      final full = images?['fixed_height'] as Map? ?? images?['original'] as Map?;
      final previewUrl = preview?['url'] as String?;
      final url = full?['url'] as String?;
      if (previewUrl == null || url == null) continue;
      final w = double.tryParse('${full?['width']}') ?? 1;
      final h = double.tryParse('${full?['height']}') ?? 1;
      out.add(RemoteMedia(id: raw['id'] as String, previewUrl: previewUrl, url: url, ratio: h == 0 ? 1 : w / h));
    }
    return out;
  }
}

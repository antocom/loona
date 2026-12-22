import 'dart:convert';
import 'package:http/http.dart' as http;

const loonaVersion = '0.6.1';

bool isNewerLoonaVersion(String candidate, String current) {
  List<int>? parts(String value) {
    final pieces = value.split('.');
    if (pieces.length != 3) return null;
    final numbers = pieces.map(int.tryParse).toList();
    if (numbers.any((n) => n == null || n < 0)) return null;
    return numbers.cast<int>();
  }

  final a = parts(candidate), b = parts(current);
  if (a == null || b == null) return false;
  for (int i = 0; i < 3; i++) {
    if (a[i] != b[i]) return a[i] > b[i];
  }
  return false;
}

class LoonaRelease {
  final String tag, notes;
  const LoonaRelease(this.tag, this.notes);
  String get version => tag.startsWith('v') ? tag.substring(1) : tag;
  Uri get page => Uri.https('github.com', '/antocom/loona/releases/tag/$tag');
}

class ReleaseUpdates {
  DateTime? lastCheck;
  LoonaRelease? cached;
  Future<LoonaRelease?> check({bool manual = false}) async {
    if (!manual &&
        lastCheck != null &&
        DateTime.now().difference(lastCheck!) < const Duration(hours: 6)) {
      return cached;
    }
    final response = await http
        .get(
          Uri.https('api.github.com', '/repos/antocom/loona/releases/latest'),
          headers: {'Accept': 'application/vnd.github+json'},
        )
        .timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) throw Exception('Verifica non riuscita');
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final release = LoonaRelease(
      data['tag_name'] as String,
      data['body'] as String? ?? '',
    );
    lastCheck = DateTime.now();
    cached = isNewerLoonaVersion(release.version, loonaVersion) ? release : null;
    return cached;
  }
}

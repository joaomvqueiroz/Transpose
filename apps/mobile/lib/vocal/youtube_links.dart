/// YouTube addresses for the vocal panel: the app stores only a video id and
/// whole seconds; every link is made here, in one tested place.
library;

final RegExp _videoId = RegExp(r'^[A-Za-z0-9_-]{11}$');

/// True for a well-formed YouTube video id (11 characters).
bool isYoutubeId(String id) => _videoId.hasMatch(id);

/// `https://www.youtube.com/watch?v=ID&t=SECs`
String youtubeWatchUrl(String id, [int startSec = 0]) =>
    'https://www.youtube.com/watch?v=$id${startSec > 0 ? '&t=${startSec}s' : ''}';

/// `https://youtu.be/ID?t=SEC`
String youtubeShortUrl(String id, [int startSec = 0]) =>
    'https://youtu.be/$id${startSec > 0 ? '?t=$startSec' : ''}';

/// The embedded player: `start` and `end` only take whole seconds.
String youtubeEmbedUrl(String id, {int startSec = 0, int? endSec}) {
  final query = <String>[
    if (startSec > 0) 'start=$startSec',
    if (endSec != null && endSec > startSec) 'end=$endSec',
  ];
  return 'https://www.youtube.com/embed/$id${query.isEmpty ? '' : '?${query.join('&')}'}';
}

/// The watch page the app's own player opens (the phone site), at the second.
Uri youtubeInAppWatchUri(String id, [int startSec = 0]) => Uri.https(
  'm.youtube.com',
  '/watch',
  <String, String>{'v': id, if (startSec > 0) 't': '${startSec}s'},
);

/// "76", "76s", "1m16s", "1h2m3s", "01:16" → seconds; null if unreadable.
int? parseYoutubeTime(String? value) {
  if (value == null) return null;
  final text = value.trim().toLowerCase();
  if (text.isEmpty) return null;
  final plain = RegExp(r'^(\d+)s?$').firstMatch(text);
  if (plain != null) return int.parse(plain[1]!);
  final units = RegExp(r'^(?:(\d+)h)?(?:(\d+)m)?(?:(\d+)s)?$').firstMatch(text);
  if (units != null && (units[1] ?? units[2] ?? units[3]) != null) {
    return int.parse(units[1] ?? '0') * 3600 +
        int.parse(units[2] ?? '0') * 60 +
        int.parse(units[3] ?? '0');
  }
  final clock = RegExp(r'^(?:(\d+):)?(\d{1,2}):(\d{2})$').firstMatch(text);
  if (clock != null) {
    return int.parse(clock[1] ?? '0') * 3600 +
        int.parse(clock[2]!) * 60 +
        int.parse(clock[3]!);
  }
  return null;
}

/// Any YouTube link pasted by a person → (video id, start second or null).
/// Accepts watch?v=, youtu.be/, shorts/, embed/, live/, m. and music. hosts,
/// with t= or start=; other parameters (list, si, pp…) are ignored.
({String id, int? startSec})? parseYoutubeUrl(String url) {
  var text = url.trim();
  if (text.isEmpty) return null;
  if (!text.contains('://')) text = 'https://$text';
  final Uri uri;
  try {
    uri = Uri.parse(text);
  } on FormatException {
    return null;
  }
  final host = uri.host.toLowerCase();
  String? id;
  if (host == 'youtu.be' || host == 'www.youtu.be') {
    id = uri.pathSegments.isEmpty ? null : uri.pathSegments.first;
  } else if (host == 'youtube.com' ||
      host.endsWith('.youtube.com') ||
      host == 'youtube-nocookie.com' ||
      host.endsWith('.youtube-nocookie.com')) {
    final segments = uri.pathSegments;
    if (segments.isNotEmpty && segments.first == 'watch') {
      id = uri.queryParameters['v'];
    } else if (segments.length >= 2 &&
        const {'shorts', 'embed', 'live', 'v'}.contains(segments.first)) {
      id = segments[1];
    }
  }
  if (id == null || !isYoutubeId(id)) return null;
  // t= may also come after a '#' (old links: #t=1m16s).
  final fragment = Uri.splitQueryString(
    uri.fragment.contains('=') ? uri.fragment : '',
  );
  final start = parseYoutubeTime(
    uri.queryParameters['t'] ?? uri.queryParameters['start'] ?? fragment['t'],
  );
  return (id: id, startSec: start);
}

/// 76 → "1:16"; 3723 → "1:02:03".
String formatVideoTime(int seconds) {
  final s = seconds < 0 ? 0 : seconds;
  final h = s ~/ 3600, m = (s % 3600) ~/ 60, r = s % 60;
  String two(int n) => n.toString().padLeft(2, '0');
  return h > 0 ? '$h:${two(m)}:${two(r)}' : '$m:${two(r)}';
}

/// 76 → "1 minuto e 16 segundos" (for screen readers).
String spokenVideoTime(int seconds) {
  final m = seconds ~/ 60, s = seconds % 60;
  final parts = <String>[
    if (m > 0) '$m ${m == 1 ? 'minuto' : 'minutos'}',
    if (s > 0 || m == 0) '$s ${s == 1 ? 'segundo' : 'segundos'}',
  ];
  return parts.join(' e ');
}

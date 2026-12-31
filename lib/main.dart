import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:gal/gal.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart' as yt;
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: Color(0xFF0D1117),
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );
  AwesomeNotifications().initialize(null, [
    NotificationChannel(
      channelKey: 'dowly_downloads',
      channelName: 'DOWLY Downloads',
      channelDescription: 'Download progress and completion',
      defaultColor: const Color(0xFF238636),
      ledColor: const Color(0xFF2F81F7),
      importance: NotificationImportance.High,
      channelShowBadge: true,
      playSound: true,
      enableVibration: true,
    ),
  ]);
  runApp(const DowlyApp());
}

// ================= تنظیمات =================
class Settings extends ChangeNotifier {
  String storage = ''; // '' انتخاب نشده | app | phone  (اجباری، اولین گزینه)
  bool autoGallery = true;
  bool autoClipboard = false;
  int connections = 4; // سرعت دانلود: اتصال هم‌زمان برای هر فایل
  int concurrent = 2; // دانلود هم‌زمان
  bool autoResume = true; // ادامه خودکار + اتصال مجدد
  int retries = 5; // تلاش مجدد خودکار
  bool wifiOnly = false;
  int speedLimitKB = 0; // 0 نامحدود
  bool categorize = true; // دسته‌بندی خودکار
  bool autoName = true; // نام‌گذاری خودکار
  bool notify = true; // اعلان دانلود
  bool vibrate = true;
  String theme = 'blue';
  String lang = 'fa';
  String githubToken = ''; // برای ریپو/ریلیز خصوصی یا پیش‌نویس
  String profileName = 'DOWLY';
  int avatar = 0;
  bool loaded = false;

  bool get isFa => lang == 'fa';
  String t(String fa, String en) => isFa ? fa : en;

  Color get accent => switch (theme) {
    'purple' => const Color(0xFF8957E5),
    'emerald' => const Color(0xFF238636),
    'red' => const Color(0xFFF85149),
    'gold' => const Color(0xFFD29922),
    'pink' => const Color(0xFFDB61A2),
    _ => const Color(0xFF238636),
  };
  Color get accent2 => switch (theme) {
    'purple' => const Color(0xFFBC8CFF),
    'emerald' => const Color(0xFF3FB950),
    'red' => const Color(0xFFDB6D28),
    'gold' => const Color(0xFFE3B341),
    'pink' => const Color(0xFFBC8CFF),
    _ => const Color(0xFF2F81F7),
  };

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    storage = p.getString('s_storage') ?? '';
    autoGallery = p.getBool('s_gallery') ?? true;
    autoClipboard = p.getBool('s_clip') ?? false;
    connections = p.getInt('s_conn') ?? 4;
    concurrent = p.getInt('s_conc') ?? 2;
    autoResume = p.getBool('s_resume') ?? true;
    retries = p.getInt('s_retry') ?? 5;
    wifiOnly = p.getBool('s_wifi') ?? false;
    speedLimitKB = p.getInt('s_limit') ?? 0;
    categorize = p.getBool('s_cat') ?? true;
    autoName = p.getBool('s_name') ?? true;
    notify = p.getBool('s_notify') ?? true;
    vibrate = p.getBool('s_vibrate') ?? true;
    theme = p.getString('s_theme') ?? 'blue';
    lang = p.getString('s_lang') ?? 'fa';
    githubToken = p.getString('s_ghtoken') ?? '';
    profileName = p.getString('s_pname') ?? 'DOWLY';
    avatar = p.getInt('s_avatar') ?? 0;
    loaded = true;
    notifyListeners();
  }

  Future<void> save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('s_storage', storage);
    await p.setBool('s_gallery', autoGallery);
    await p.setBool('s_clip', autoClipboard);
    await p.setInt('s_conn', connections);
    await p.setInt('s_conc', concurrent);
    await p.setBool('s_resume', autoResume);
    await p.setInt('s_retry', retries);
    await p.setBool('s_wifi', wifiOnly);
    await p.setInt('s_limit', speedLimitKB);
    await p.setBool('s_cat', categorize);
    await p.setBool('s_name', autoName);
    await p.setBool('s_notify', notify);
    await p.setBool('s_vibrate', vibrate);
    await p.setString('s_theme', theme);
    await p.setString('s_lang', lang);
    await p.setString('s_ghtoken', githubToken);
    await p.setString('s_pname', profileName);
    await p.setInt('s_avatar', avatar);
    notifyListeners();
  }
}

// ================= تشخیص پلتفرم و نوع =================
class PlatformInfo {
  const PlatformInfo(this.key, this.label, this.icon, this.color, this.isPage);
  final String key;
  final String label;
  final IconData icon;
  final Color color;
  final bool isPage; // صفحه است و باید مدیا از داخلش استخراج شود
}

PlatformInfo detectPlatform(String raw) {
  final u = raw.trim().toLowerCase();
  final host =
      Uri.tryParse(u.startsWith('http') ? u : 'https://$u')?.host ?? '';
  bool has(String s) => host.contains(s);
  if (has('instagram')) {
    return const PlatformInfo(
      'instagram',
      'Instagram',
      Icons.camera_alt_rounded,
      Color(0xFFE1306C),
      true,
    );
  }
  if (has('youtube') || has('youtu.be')) {
    return const PlatformInfo(
      'youtube',
      'YouTube',
      Icons.play_circle_fill_rounded,
      Color(0xFFFF0000),
      true,
    );
  }
  if (has('tiktok')) {
    return const PlatformInfo(
      'tiktok',
      'TikTok',
      Icons.music_video_rounded,
      Color(0xFF00F2EA),
      true,
    );
  }
  if (has('t.me') || has('telegram')) {
    return const PlatformInfo(
      'telegram',
      'Telegram',
      Icons.send_rounded,
      Color(0xFF229ED9),
      true,
    );
  }
  if (has('twitter') || host == 'x.com' || host.endsWith('.x.com')) {
    return const PlatformInfo(
      'x',
      'X',
      Icons.alternate_email_rounded,
      Color(0xFFFFFFFF),
      true,
    );
  }
  if (has('facebook') || has('fb.watch')) {
    return const PlatformInfo(
      'facebook',
      'Facebook',
      Icons.facebook_rounded,
      Color(0xFF1877F2),
      true,
    );
  }
  if (has('pinterest') || has('pin.it')) {
    return const PlatformInfo(
      'pinterest',
      'Pinterest',
      Icons.push_pin_rounded,
      Color(0xFFE60023),
      true,
    );
  }
  if (has('github')) {
    final isFile = u.contains('/releases/download/') || extOf(u).isNotEmpty;
    return PlatformInfo(
      'github',
      'GitHub',
      Icons.code_rounded,
      const Color(0xFFFFFFFF),
      !isFile,
    );
  }
  if (has('spotify')) {
    return const PlatformInfo(
      'spotify',
      'Spotify',
      Icons.library_music_rounded,
      Color(0xFF1DB954),
      true,
    );
  }
  if (has('soundcloud')) {
    return const PlatformInfo(
      'soundcloud',
      'SoundCloud',
      Icons.cloud_rounded,
      Color(0xFFFF5500),
      true,
    );
  }
  if (has('reddit') || has('redd.it')) {
    return const PlatformInfo(
      'reddit',
      'Reddit',
      Icons.forum_rounded,
      Color(0xFFFF4500),
      true,
    );
  }
  if (has('vimeo')) {
    return const PlatformInfo(
      'vimeo',
      'Vimeo',
      Icons.videocam_rounded,
      Color(0xFF1AB7EA),
      true,
    );
  }
  if (has('dailymotion') || has('dai.ly')) {
    return const PlatformInfo(
      'dailymotion',
      'Dailymotion',
      Icons.play_arrow_rounded,
      Color(0xFF0A0A0A),
      true,
    );
  }
  if (has('twitch')) {
    return const PlatformInfo(
      'twitch',
      'Twitch',
      Icons.live_tv_rounded,
      Color(0xFF9146FF),
      true,
    );
  }
  if (has('aparat')) {
    return const PlatformInfo(
      'aparat',
      'آپارات',
      Icons.ondemand_video_rounded,
      Color(0xFFED145B),
      true,
    );
  }
  final ext = extOf(u);
  if (ext.isNotEmpty) {
    return const PlatformInfo(
      'direct',
      'لینک مستقیم',
      Icons.link_rounded,
      Color(0xFF2F81F7),
      false,
    );
  }
  return const PlatformInfo(
    'web',
    'وب',
    Icons.language_rounded,
    Color(0xFF8AB4FF),
    true,
  );
}

String extOf(String s) {
  final clean = s.split('?').first.split('#').first.toLowerCase();
  final m = RegExp(r'\.([a-z0-9]{2,5})$').firstMatch(clean);
  return m?.group(1) ?? '';
}

String kindOf(String nameOrUrl, {String contentType = ''}) {
  final e = extOf(nameOrUrl);
  if (contentType.startsWith('video') ||
      ['mp4', 'mkv', 'mov', 'webm', 'avi', 'm4v', '3gp'].contains(e)) {
    return 'video';
  }
  if (contentType.startsWith('image') ||
      ['jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp', 'heic'].contains(e)) {
    return 'image';
  }
  if (contentType.startsWith('audio') ||
      ['mp3', 'm4a', 'wav', 'ogg', 'flac', 'aac', 'opus'].contains(e)) {
    return 'audio';
  }
  if (e == 'apk') return 'app';
  if (['zip', 'rar', '7z', 'tar', 'gz', 'xz'].contains(e)) return 'archive';
  if (['pdf', 'doc', 'docx', 'xls', 'xlsx', 'ppt', 'pptx', 'txt'].contains(e)) {
    return 'doc';
  }
  return 'file';
}

IconData iconForKind(String kind) => switch (kind) {
  'video' => Icons.movie_rounded,
  'image' => Icons.image_rounded,
  'audio' => Icons.music_note_rounded,
  'app' => Icons.android_rounded,
  'archive' => Icons.folder_zip_rounded,
  'doc' => Icons.description_rounded,
  _ => Icons.insert_drive_file_rounded,
};

String categoryFolder(String kind) => switch (kind) {
  'video' => 'Videos',
  'image' => 'Images',
  'audio' => 'Music',
  'app' => 'Apps',
  'archive' => 'Archives',
  'doc' => 'Documents',
  _ => 'Files',
};

// ================= مدل دانلود =================
enum DStatus { waiting, resolving, downloading, paused, done, error, canceled }

class DTask {
  DTask({
    required this.id,
    required this.url,
    required this.name,
    this.platform = 'web',
    this.kind = 'file',
    this.total = -1,
    this.received = 0,
    this.status = DStatus.waiting,
    this.path = '',
    this.thumb = '',
    this.error = '',
    this.attempts = 0,
  });
  final String id;
  String url; // لینک نهایی مدیا/فایل
  String sourceUrl = ''; // لینک اصلی کاربر
  String name;
  String platform;
  String kind;
  int total;
  int received;
  DStatus status;
  String path;
  String thumb;
  String error;
  int attempts;
  double speed = 0;
  int lastNotifyPct = -1;
  // سگمنت‌ها: [شروع, پایان, دریافت‌شده]
  List<List<int>> segments = [];

  double? get progress => total > 0 ? (received / total).clamp(0.0, 1.0) : null;
  bool get isComplete =>
      status == DStatus.done && path.isNotEmpty && !path.endsWith('.part');

  Map<String, dynamic> toJson() => {
    'id': id,
    'url': url,
    'src': sourceUrl,
    'name': name,
    'platform': platform,
    'kind': kind,
    'total': total,
    'received': received,
    'status': status.name,
    'path': path,
    'thumb': thumb,
    'segments': segments,
  };

  factory DTask.fromJson(Map<String, dynamic> j) {
    final t = DTask(
      id: j['id'] as String,
      url: j['url'] as String,
      name: j['name'] as String,
      platform: (j['platform'] as String?) ?? 'web',
      kind: (j['kind'] as String?) ?? 'file',
      total: (j['total'] as num?)?.toInt() ?? -1,
      received: (j['received'] as num?)?.toInt() ?? 0,
      status: DStatus.values.firstWhere(
        (s) => s.name == j['status'],
        orElse: () => DStatus.paused,
      ),
      path: (j['path'] as String?) ?? '',
      thumb: (j['thumb'] as String?) ?? '',
    );
    t.sourceUrl = (j['src'] as String?) ?? t.url;
    final seg = j['segments'];
    if (seg is List) {
      t.segments = seg
          .whereType<List>()
          .map((e) => e.map((x) => (x as num).toInt()).toList())
          .toList();
    }
    return t;
  }
}

// ================= موتور دانلود =================
class DownloadManager extends ChangeNotifier {
  DownloadManager(this.settings);
  final Settings settings;
  final List<DTask> tasks = [];
  final Map<String, List<StreamSubscription<List<int>>>> _subs = {};
  final Map<String, List<HttpClient>> _clients = {};
  final Map<String, Completer<void>> _done = {};
  Timer? _ticker;
  final Map<String, int> _lastBytes = {};
  StreamSubscription<List<ConnectivityResult>>? _connSub;
  void Function(String title, String body)? onBanner;

  int get activeCount => tasks
      .where(
        (t) => t.status == DStatus.downloading || t.status == DStatus.resolving,
      )
      .length;

  Future<void> init() async {
    await load();
    // اتصال مجدد: وقتی اینترنت برگشت، دانلودهای قطع‌شده خودکار ادامه پیدا می‌کنند
    _connSub = Connectivity().onConnectivityChanged.listen((results) {
      final online = results.any((r) => r != ConnectivityResult.none);
      if (!online) return;
      if (settings.autoResume) {
        for (final t in tasks) {
          if (t.status == DStatus.error) {
            t.attempts = 0;
            t.status = DStatus.waiting;
          }
        }
      }
      _pump();
      notifyListeners();
    });
  }

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList('tasks2') ?? [];
    tasks.clear();
    for (final s in raw) {
      try {
        final t = DTask.fromJson(jsonDecode(s) as Map<String, dynamic>);
        if (t.status == DStatus.downloading ||
            t.status == DStatus.resolving ||
            t.status == DStatus.waiting) {
          t.status = DStatus.paused;
        }
        if (t.status == DStatus.done) {
          // فایل ناقص هرگز «تمام‌شده» حساب نمی‌شود
          final f = File(t.path);
          if (t.path.isEmpty ||
              !await f.exists() ||
              (t.total > 0 && await f.length() < t.total)) {
            t.status = DStatus.paused;
          }
        }
        tasks.add(t);
      } catch (_) {}
    }
    notifyListeners();
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      'tasks2',
      tasks.map((t) => jsonEncode(t.toJson())).toList(),
    );
  }

  static String normalizeUrl(String input) {
    var u = input.trim();
    // استخراج لینک از متن اشتراک‌گذاری‌شده
    final m = RegExp(r'https?://[^\s]+').firstMatch(u);
    if (m != null) u = m.group(0)!;
    if (!u.startsWith('http://') && !u.startsWith('https://')) u = 'https://$u';
    final uri = Uri.tryParse(u);
    if (uri != null && uri.host == 'github.com') {
      final seg = uri.pathSegments;
      if (seg.length >= 5 && seg[2] == 'blob') {
        return 'https://raw.githubusercontent.com/${seg[0]}/${seg[1]}/${seg.sublist(3).join('/')}';
      }
    }
    return u;
  }

  Future<Directory> baseDir() async {
    if (settings.storage == 'phone') {
      // حافظه گوشی: Download/DOWLY
      for (final root in ['/storage/emulated/0/Download', '/sdcard/Download']) {
        try {
          final d = Directory('$root/DOWLY');
          await d.create(recursive: true);
          final probe = File('${d.path}/.dowly_probe');
          await probe.writeAsString('ok');
          await probe.delete();
          return d;
        } catch (_) {}
      }
      // اگر اندروید اجازه نداد، به پوشه برنامه برمی‌گردیم تا دانلود نخوابد
    }
    Directory base;
    try {
      base =
          (await getExternalStorageDirectory()) ??
          await getApplicationDocumentsDirectory();
    } catch (_) {
      base = await getApplicationDocumentsDirectory();
    }
    final d = Directory('${base.path}/DOWLY');
    if (!await d.exists()) await d.create(recursive: true);
    return d;
  }

  static bool isGitHubUrl(String rawUrl) {
    final url = normalizeUrl(rawUrl);
    final host = Uri.tryParse(url)?.host.toLowerCase() ?? '';
    return host == 'github.com' ||
        host == 'www.github.com' ||
        host.endsWith('.githubusercontent.com') ||
        host == 'api.github.com' ||
        host == 'codeload.github.com';
  }

  Future<bool> add(String rawUrl) async {
    if (!isGitHubUrl(rawUrl)) return false;
    final url = normalizeUrl(rawUrl);
    final info = detectPlatform(url);
    final t = DTask(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      url: url,
      name: _nameFromUrl(url, info),
      platform: info.key,
      kind: kindOf(url),
    );
    t.sourceUrl = url;
    tasks.insert(0, t);
    notifyListeners();
    await _save();
    _pump();
    return true;
  }

  Future<void> clearHistory() async {
    tasks.removeWhere(
      (t) =>
          t.status == DStatus.done ||
          t.status == DStatus.error ||
          t.status == DStatus.canceled,
    );
    notifyListeners();
    await _save();
  }

  /// دانلود آهنگ: صدای ویدیو (یوتیوب) یا جست‌وجوی آهنگ از روی اسم فایل/پست
  Future<void> addSong(DTask from) async {
    return; // GitHub-only: song download disabled
    // ignore: dead_code
    final query = songGuess(from);
    final t = DTask(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      url: from.sourceUrl,
      name: '${query.isEmpty ? 'song' : query}.m4a',
      platform: 'youtube',
      kind: 'audio',
    );
    t.sourceUrl = 'song:$query|${from.sourceUrl}';
    tasks.insert(0, t);
    notifyListeners();
    await _save();
    _pump();
  }

  Future<String?> _resolveSongAudio(String query, String sourceUrl) async {
    final explode = yt.YoutubeExplode();
    try {
      final parsedId = yt.VideoId.parseVideoId(sourceUrl);
      yt.VideoId? id = parsedId == null ? null : yt.VideoId(parsedId);
      if (id == null && query.isNotEmpty) {
        final results = await explode.search
            .search(query)
            .timeout(const Duration(seconds: 30));
        if (results.isNotEmpty) id = results.first.id;
      }
      if (id == null) return null;
      final manifest = await explode.videos.streams
          .getManifest(
            id,
            ytClients: [
              yt.YoutubeApiClient.androidVr,
              yt.YoutubeApiClient.safari,
              yt.YoutubeApiClient.androidSdkless,
              yt.YoutubeApiClient.tv,
            ],
          )
          .timeout(const Duration(seconds: 45));
      if (manifest.audioOnly.isNotEmpty) {
        final best = manifest.audioOnly.reduce(
          (a, b) => a.bitrate.bitsPerSecond >= b.bitrate.bitsPerSecond ? a : b,
        );
        return best.url.toString();
      }
      if (manifest.muxed.isNotEmpty) return manifest.muxed.first.url.toString();
    } catch (_) {
    } finally {
      explode.close();
    }
    return null;
  }

  String _nameFromUrl(String url, PlatformInfo info) {
    final uri = Uri.tryParse(url);
    if (uri != null && uri.pathSegments.isNotEmpty) {
      final last = Uri.decodeComponent(uri.pathSegments.last);
      if (last.contains('.') && last.length > 3) return last;
    }
    return '${info.key}_${DateTime.now().millisecondsSinceEpoch}';
  }

  void _pump() {
    var slots = settings.concurrent - activeCount;
    for (final t in tasks.reversed) {
      if (slots <= 0) break;
      if (t.status == DStatus.waiting) {
        slots--;
        start(t);
      }
    }
  }

  void _startTicker() {
    _ticker ??= Timer.periodic(const Duration(milliseconds: 500), (_) {
      var any = false;
      for (final t in tasks) {
        if (t.status == DStatus.downloading) {
          any = true;
          final last = _lastBytes[t.id] ?? t.received;
          t.speed = (t.received - last) * 2;
          _lastBytes[t.id] = t.received;
          _maybeNotifyProgress(t);
        } else {
          t.speed = 0;
        }
      }
      if (any) notifyListeners();
    });
  }

  Future<bool> _wifiOk() async {
    if (!settings.wifiOnly) return true;
    final r = await Connectivity().checkConnectivity();
    return r.contains(ConnectivityResult.wifi) ||
        r.contains(ConnectivityResult.ethernet);
  }

  HttpClient _client() => HttpClient()
    ..connectionTimeout = const Duration(seconds: 25)
    ..userAgent =
        'Mozilla/5.0 (Linux; Android 14; SM-S918B) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0 Mobile Safari/537.36';

  Future<void> start(DTask t) async {
    if (t.status == DStatus.downloading || t.status == DStatus.resolving)
      return;
    if (!await _wifiOk()) {
      t.status = DStatus.waiting;
      t.error = settings.t('منتظر وای‌فای…', 'Waiting for Wi-Fi…');
      notifyListeners();
      return;
    }
    t.error = '';
    _lastBytes[t.id] = t.received;
    _startTicker();
    try {
      // ۱) اگر صفحه پلتفرم است، مدیای واقعی را پیدا کن
      if (t.sourceUrl.startsWith('song:')) {
        t.status = DStatus.resolving;
        notifyListeners();
        final parts = t.sourceUrl.substring(5).split('|');
        final found = await _resolveSongAudio(
          parts.first,
          parts.length > 1 ? parts[1] : '',
        );
        if (found == null)
          throw const _Fail('آهنگ پیدا نشد؛ اسم دقیق‌تر لازم است');
        t.url = found;
        t.kind = 'audio';
        await _save();
      }
      final info = detectPlatform(t.sourceUrl);
      if (info.key == 'github' && t.url == t.sourceUrl) {
        t.status = DStatus.resolving;
        notifyListeners();
        final gh = await _resolveGithub(t);
        if (gh != null) {
          t.url = gh;
          t.kind = kindOf(t.url);
          if (!t.name.contains('.') && extOf(t.url).isNotEmpty) {
            t.name = '${t.name}.${extOf(t.url)}';
          }
          await _save();
        }
      } else if (info.isPage &&
          t.received == 0 &&
          !t.sourceUrl.startsWith('song:')) {
        t.status = DStatus.resolving;
        notifyListeners();
        final found = await _resolvePage(t);
        if (found == null) {
          throw const _Fail(
            'مدیای قابل دانلودی در این لینک پیدا نشد؛ شاید خصوصی است یا نیاز به ورود دارد',
          );
        }
        t.url = found.$1;
        if (found.$2.isNotEmpty) t.thumb = found.$2;
        t.kind = found.$3.isNotEmpty ? found.$3 : kindOf(t.url);
        if (t.kind == 'file') t.kind = 'video';
        if (found.$4.isNotEmpty && !t.name.contains('.')) {
          t.name = found.$4;
        }
        if (!t.name.contains('.')) {
          t.name = '${t.name}.${_extForKind(t.kind)}';
        }
        await _save();
      }
      t.status = DStatus.downloading;
      notifyListeners();
      await _download(t);
    } catch (e) {
      _cleanup(t.id);
      if (t.status == DStatus.paused || t.status == DStatus.canceled) return;
      final canRetry = settings.autoResume && t.attempts < settings.retries;
      if (canRetry) {
        t.attempts++;
        t.status = DStatus.waiting;
        t.error = settings.t(
          'اتصال قطع شد؛ تلاش مجدد ${t.attempts} از ${settings.retries}…',
          'Connection lost; retry ${t.attempts}/${settings.retries}…',
        );
        notifyListeners();
        await _save();
        final wait = Duration(seconds: math.min(30, 3 * t.attempts));
        Timer(wait, () {
          if (t.status == DStatus.waiting) _pump();
        });
      } else {
        t.status = DStatus.error;
        t.error = e is _Fail ? e.message : _friendly(e);
        notifyListeners();
        await _save();
        _notify(t, done: false);
      }
    } finally {
      _pump();
    }
  }

  String _extForKind(String kind) => switch (kind) {
    'video' => 'mp4',
    'image' => 'jpg',
    'audio' => 'mp3',
    _ => 'bin',
  };

  bool _isGithubHost(String host) =>
      host == 'github.com' ||
      host == 'api.github.com' ||
      host == 'raw.githubusercontent.com' ||
      host == 'codeload.github.com';

  /// GET با ریدایرکت دستی: توکن گیت‌هاب فقط به خود گیت‌هاب می‌رود،
  /// نه به سرور مقصد ریدایرکت (مثل S3)؛ وگرنه دانلود ۴۰۳/۴۰۴ می‌شود.
  Future<HttpClientResponse> _get(
    HttpClient client,
    String url, {
    String? range,
    String? accept,
    bool html = false,
    Map<String, String> headers = const {},
  }) async {
    var current = Uri.parse(url);
    for (var hop = 0; hop <= 10; hop++) {
      final req = await client.getUrl(current);
      req.followRedirects = false;
      req.headers.set(
        HttpHeaders.acceptHeader,
        accept ??
            (html ? 'text/html,application/xhtml+xml,application/json' : '*/*'),
      );
      if (html) req.headers.set('Accept-Language', 'fa,en;q=0.9');
      // CDNهای پلتفرم‌ها بدون Referer/UA درست ۴۰۳ می‌دهند
      final ref = _refererFor(current.host);
      if (ref != null) req.headers.set(HttpHeaders.refererHeader, ref);
      headers.forEach((k, v) => req.headers.set(k, v));
      if (range != null) req.headers.set(HttpHeaders.rangeHeader, range);
      if (_isGithubHost(current.host)) {
        req.headers.set('X-GitHub-Api-Version', '2022-11-28');
        if (current.host == 'api.github.com' &&
            current.path.contains('/releases/assets/')) {
          req.headers.set(HttpHeaders.acceptHeader, 'application/octet-stream');
        }
        final token = settings.githubToken.trim();
        if (token.isNotEmpty) {
          req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
        }
      }
      final resp = await req.close();
      final loc = resp.headers.value(HttpHeaders.locationHeader);
      if ([301, 302, 303, 307, 308].contains(resp.statusCode) &&
          loc != null &&
          loc.isNotEmpty) {
        await resp.drain<void>();
        current = current.resolve(loc);
        continue;
      }
      return resp;
    }
    throw const _Fail('ریدایرکت‌های لینک خیلی زیاد شد');
  }

  String? _refererFor(String host) {
    if (host.contains('cdninstagram') || host.contains('instagram')) {
      return 'https://www.instagram.com/';
    }
    if (host.contains('googlevideo') || host.contains('youtube')) {
      return 'https://www.youtube.com/';
    }
    if (host.contains('tiktok')) return 'https://www.tiktok.com/';
    if (host.contains('fbcdn') || host.contains('facebook')) {
      return 'https://www.facebook.com/';
    }
    if (host.contains('twimg') || host == 'x.com') return 'https://x.com/';
    if (host.contains('pinimg') || host.contains('pinterest')) {
      return 'https://www.pinterest.com/';
    }
    if (host.contains('redd')) return 'https://www.reddit.com/';
    if (host.contains('aparat')) return 'https://www.aparat.com/';
    return null;
  }

  _Fail _httpFail(DTask t, int code) {
    final host = Uri.tryParse(t.url)?.host ?? '';
    final gh = _isGithubHost(host) || t.platform == 'github';
    if (code == 404 && gh) {
      return const _Fail(
        'فایل در گیت‌هاب پیدا نشد (404). اگر ریلیز پیش‌نویس (draft / untagged) است یا ریپو خصوصی است، لینکش عمومی نیست: اول ریلیز را منتشر (Publish) کن، یا توکن گیت‌هاب را در تنظیمات DOWLY وارد کن.',
      );
    }
    if ((code == 401 || code == 403) && gh) {
      return const _Fail(
        'گیت‌هاب اجازه دانلود نداد. برای ریپو/ریلیز خصوصی یا پیش‌نویس، توکن گیت‌هاب را در تنظیمات وارد کن یا ریلیز را عمومی منتشر کن.',
      );
    }
    if (code == 404) return const _Fail('فایل پیدا نشد (404)؛ لینک را چک کن');
    if (code == 401 || code == 403) {
      return const _Fail('سرور اجازه دانلود نداد (نیاز به ورود/دسترسی دارد)');
    }
    return _Fail('سرور خطا داد: $code');
  }

  bool _isDraftTag(String tag) =>
      tag.startsWith('untagged-') || tag == 'untagged';

  /// لینک‌های گیت‌هاب: صفحه ریلیز، latest، ریپو، فایل مستقیم.
  /// ریلیز پیش‌نویس (untagged) عمومی نیست و بدون توکن ۴۰۴ می‌دهد.
  Future<String?> _resolveGithub(DTask t) async {
    final uri = Uri.tryParse(t.sourceUrl);
    if (uri == null) return null;
    final seg = uri.pathSegments;
    if (uri.host != 'github.com' || seg.length < 2) return null;
    final owner = seg[0];
    final repo = seg[1];
    if (seg.length >= 6 && seg[2] == 'releases' && seg[3] == 'download') {
      final tag = seg[4];
      if (_isDraftTag(tag) && settings.githubToken.trim().isEmpty) {
        throw const _Fail(
          'این لینک ریلیز پیش‌نویس (draft / untagged) است و عمومی نیست، برای همین 404 می‌دهد. ریلیز را در گیت‌هاب Publish کن تا لینک عمومی شود، یا توکن گیت‌هاب را در تنظیمات DOWLY وارد کن.',
        );
      }
      t.name = Uri.decodeComponent(seg.last);
      if (_isDraftTag(tag)) {
        final asset = await _githubAssetByName(owner, repo, t.name);
        if (asset != null) return asset;
        throw _httpFail(t, 404);
      }
      return t.sourceUrl;
    }
    if (seg.length >= 3 && seg[2] == 'releases') {
      String api;
      if (seg.length >= 5 && seg[3] == 'tag') {
        final tag = seg.sublist(4).join('/');
        if (_isDraftTag(tag) && settings.githubToken.trim().isEmpty) {
          throw const _Fail(
            'این ریلیز پیش‌نویس (draft / untagged) است و هنوز عمومی نشده، برای همین 404 می‌دهد. در گیت‌هاب Publish اش کن یا توکن گیت‌هاب را در تنظیمات DOWLY وارد کن.',
          );
        }
        api =
            'https://api.github.com/repos/$owner/$repo/releases/tags/${Uri.encodeComponent(tag)}';
      } else {
        api = 'https://api.github.com/repos/$owner/$repo/releases/latest';
      }
      final rel = await _githubJson(api);
      if (rel == null) throw _httpFail(t, 404);
      final assets = (rel['assets'] as List?) ?? [];
      if (assets.isEmpty) {
        throw const _Fail('این ریلیز فایل قابل دانلودی ندارد');
      }
      Map<String, dynamic> pick = assets.first as Map<String, dynamic>;
      for (final a in assets.whereType<Map<String, dynamic>>()) {
        final n = (a['name'] as String? ?? '').toLowerCase();
        if (n.contains('arm64') && n.endsWith('.apk')) {
          pick = a;
          break;
        }
        if (n.endsWith('.apk')) pick = a;
      }
      t.name = (pick['name'] as String?) ?? t.name;
      if (settings.githubToken.trim().isNotEmpty && pick['url'] is String) {
        return pick['url'] as String;
      }
      return pick['browser_download_url'] as String?;
    }
    if (seg.length == 2) {
      final info = await _githubJson(
        'https://api.github.com/repos/$owner/$repo',
      );
      if (info == null) throw _httpFail(t, 404);
      t.name = '$repo.zip';
      t.kind = 'archive';
      return info['zipball_url'] as String?;
    }
    return null;
  }

  Future<String?> _githubAssetByName(
    String owner,
    String repo,
    String name,
  ) async {
    final list = await _githubJsonList(
      'https://api.github.com/repos/$owner/$repo/releases?per_page=30',
    );
    if (list == null) return null;
    for (final rel in list.whereType<Map<String, dynamic>>()) {
      for (final a
          in ((rel['assets'] as List?) ?? [])
              .whereType<Map<String, dynamic>>()) {
        if (a['name'] == name && a['url'] is String) {
          return a['url'] as String;
        }
      }
    }
    return null;
  }

  Future<Map<String, dynamic>?> _githubJson(String url) async {
    final client = _client();
    try {
      final resp = await _get(
        client,
        url,
        accept: 'application/vnd.github+json',
      );
      if (resp.statusCode >= 400) {
        await resp.drain<void>();
        return null;
      }
      final body = await resp.transform(utf8.decoder).join();
      final decoded = jsonDecode(body);
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  Future<List<dynamic>?> _githubJsonList(String url) async {
    final client = _client();
    try {
      final resp = await _get(
        client,
        url,
        accept: 'application/vnd.github+json',
      );
      if (resp.statusCode >= 400) {
        await resp.drain<void>();
        return null;
      }
      final body = await resp.transform(utf8.decoder).join();
      final decoded = jsonDecode(body);
      return decoded is List ? decoded : null;
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  // ================= استخراج مدیا از پلتفرم‌ها =================
  // خروجی: (لینک مستقیم مدیا، بندانگشتی، نوع، عنوان)
  static const _uaDesktop =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36';
  static const _uaMobile =
      'Mozilla/5.0 (Linux; Android 14; SM-S918B) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0 Mobile Safari/537.36';
  static const _uaCrawler =
      'facebookexternalhit/1.1 (+http://www.facebook.com/externalhit_uatext.php)';
  static const _uaGooglebot =
      'Mozilla/5.0 (compatible; Googlebot/2.1; +http://www.google.com/bot.html)';

  String _unescape(String s) {
    var out = s
        .replaceAll(r'\/', '/')
        .replaceAll('&amp;', '&')
        .replaceAll('&quot;', '"')
        .replaceAll(r'\u0026', '&')
        .replaceAll(r'\u003d', '=')
        .replaceAll(r'\u002F', '/')
        .replaceAll(r'\u002f', '/');
    // \uXXXX های باقی‌مانده
    out = out.replaceAllMapped(RegExp(r'\\u([0-9a-fA-F]{4})'), (m) {
      final code = int.tryParse(m.group(1)!, radix: 16);
      return code == null ? m.group(0)! : String.fromCharCode(code);
    });
    return out;
  }

  /// متن یک URL با هدر دلخواه؛ null اگر خطا/۴xx
  Future<String?> _fetchText(
    String url, {
    Map<String, String> headers = const {},
    String? method,
    String? body,
    int maxBytes = 6 * 1024 * 1024,
  }) async {
    final client = _client();
    try {
      HttpClientResponse resp;
      if (method == 'POST') {
        final req = await client.postUrl(Uri.parse(url));
        headers.forEach((k, v) => req.headers.set(k, v));
        if (body != null) req.write(body);
        resp = await req.close();
      } else {
        resp = await _get(client, url, html: true, headers: headers);
      }
      if (resp.statusCode >= 400) {
        await resp.drain<void>();
        return null;
      }
      final bytes = <int>[];
      await for (final chunk in resp) {
        bytes.addAll(chunk);
        if (bytes.length > maxBytes) break;
      }
      return _unescape(utf8.decode(bytes, allowMalformed: true));
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  Future<Map<String, dynamic>?> _fetchJson(
    String url, {
    Map<String, String> headers = const {},
    String? method,
    String? body,
  }) async {
    final text = await _fetchText(
      url,
      headers: {'Accept': 'application/json', ...headers},
      method: method,
      body: body,
    );
    if (text == null) return null;
    try {
      final d = jsonDecode(text);
      return d is Map<String, dynamic> ? d : null;
    } catch (_) {
      return null;
    }
  }

  String? _metaOf(String html, String prop) {
    for (final p in [
      RegExp(
        '<meta[^>]+(?:property|name)=["\']$prop["\'][^>]+content=["\']([^"\']+)["\']',
        caseSensitive: false,
      ),
      RegExp(
        '<meta[^>]+content=["\']([^"\']+)["\'][^>]+(?:property|name)=["\']$prop["\']',
        caseSensitive: false,
      ),
    ]) {
      final m = p.firstMatch(html);
      if (m != null) return m.group(1);
    }
    return null;
  }

  /// بهترین لینک مدیا داخل HTML/JSON خام: og، JSON-LD، video_url، mp4/m3u8…
  (String, String, String, String)? _scanMedia(String html) {
    final thumb =
        _metaOf(html, 'og:image') ?? _metaOf(html, 'twitter:image') ?? '';
    var title = _metaOf(html, 'og:title') ?? '';
    final candidates = <(String, String)>[]; // (url, kind)
    void add(String? u, String kind) {
      if (u != null &&
          u.startsWith('http') &&
          !candidates.any((c) => c.$1 == u)) {
        candidates.add((u, kind));
      }
    }

    add(_metaOf(html, 'og:video:secure_url'), 'video');
    add(_metaOf(html, 'og:video:url'), 'video');
    add(_metaOf(html, 'og:video'), 'video');
    add(_metaOf(html, 'twitter:player:stream'), 'video');
    // کلیدهای JSON رایج پلتفرم‌ها
    for (final key in [
      'video_url',
      'videoUrl',
      'playable_url_quality_hd',
      'playable_url',
      'browser_native_hd_url',
      'browser_native_sd_url',
      'hd_src',
      'sd_src',
      'contentUrl',
      'download_url',
      'play_addr',
      'playUrl',
      'stream_url',
      'fallback_url',
      'hls_url',
      'file_link',
      'src',
    ]) {
      for (final m in RegExp(
        '"$key"\\s*:\\s*"(https?://[^"]+)"',
      ).allMatches(html).take(3)) {
        final u = m.group(1)!;
        if (u.contains('.mp4') ||
            u.contains('.m3u8') ||
            u.contains('video') ||
            u.contains('cdn') ||
            key != 'src') {
          add(u, u.contains('.m3u8') ? 'video' : 'video');
        }
      }
    }
    // <video src> و <source src>
    for (final m in RegExp(
      r"""<(?:video|source)[^>]+src=["']([^"']+)["']""",
      caseSensitive: false,
    ).allMatches(html).take(5)) {
      add(m.group(1), 'video');
    }
    // mp4 / webm / m3u8 خام داخل صفحه؛ بلندتر = معمولاً کیفیت/امضای کامل‌تر
    final mp4s =
        RegExp(r'https?://[^\s"<>\\]+\.(?:mp4|webm|mov)(?:\?[^\s"<>\\]*)?')
            .allMatches(html)
            .map((m) => m.group(0)!)
            .where((u) => !u.contains('preview') && !u.contains('sprite'))
            .toList()
          ..sort((a, b) => b.length.compareTo(a.length));
    for (final u in mp4s.take(5)) {
      add(u, 'video');
    }
    final m3u8 = RegExp(r'https?://[^\s"<>\\]+\.m3u8(?:\?[^\s"<>\\]*)?')
        .firstMatch(html);
    if (m3u8 != null) add(m3u8.group(0), 'video');
    final mp3 = RegExp(r'https?://[^\s"<>\\]+\.(?:mp3|m4a)(?:\?[^\s"<>\\]*)?')
        .firstMatch(html);
    if (mp3 != null) add(mp3.group(0), 'audio');
    if (candidates.isNotEmpty) {
      final c = candidates.first;
      return (c.$1, thumb, c.$2, title);
    }
    if (thumb.startsWith('http')) return (thumb, thumb, 'image', title);
    return null;
  }

  Future<(String, String, String, String)?> _resolvePage(DTask t) async {
    final key = detectPlatform(t.sourceUrl).key;
    // اول روش اختصاصی هر پلتفرم، بعد اسکن عمومی با چند UA
    try {
      (String, String, String, String)? specific;
      if (key == 'youtube') {
        specific = await _resolveYoutube(t.sourceUrl);
      } else if (key == 'instagram') {
        specific = await _resolveInstagram(t.sourceUrl);
      } else if (key == 'tiktok') {
        specific = await _resolveTiktok(t.sourceUrl);
      } else if (key == 'x') {
        specific = await _resolveX(t.sourceUrl);
      } else if (key == 'reddit') {
        specific = await _resolveReddit(t.sourceUrl);
      } else if (key == 'aparat') {
        specific = await _resolveAparat(t.sourceUrl);
      } else if (key == 'telegram') {
        specific = await _resolveTelegram(t.sourceUrl);
      } else if (key == 'facebook') {
        specific = await _resolveFacebook(t.sourceUrl);
      } else if (key == 'pinterest') {
        specific = await _resolvePinterest(t.sourceUrl);
      }
      if (specific != null) return specific;
    } catch (_) {}
    return _resolveGeneric(t.sourceUrl);
  }

  Future<(String, String, String, String)?> _resolveGeneric(String url) async {
    for (final ua in [_uaDesktop, _uaCrawler, _uaGooglebot, _uaMobile]) {
      final html = await _fetchText(url, headers: {'User-Agent': ua});
      if (html == null) continue;
      // اگر خود پاسخ فایل مدیاست، اسکن چیزی پیدا نمی‌کند؛ لینک مستقیم است
      final found = _scanMedia(html);
      if (found != null && found.$3 == 'video') return found;
      if (found != null && ua == _uaMobile) return found;
    }
    return null;
  }

  // ---------- YouTube ----------
  Future<(String, String, String, String)?> _resolveYoutube(String url) async {
    final id = yt.VideoId.parseVideoId(url);
    if (id == null) return null;
    final explode = yt.YoutubeExplode();
    try {
      final video = await explode.videos
          .get(id)
          .timeout(const Duration(seconds: 30));
      final manifest = await explode.videos.streams
          .getManifest(
            id,
            ytClients: [
              yt.YoutubeApiClient.androidVr,
              yt.YoutubeApiClient.safari,
              yt.YoutubeApiClient.androidSdkless,
              yt.YoutubeApiClient.tv,
            ],
          )
          .timeout(const Duration(seconds: 45));
      final thumb = video.thumbnails.highResUrl;
      if (manifest.muxed.isNotEmpty) {
        final best = manifest.muxed.reduce(
          (a, b) => a.bitrate.bitsPerSecond >= b.bitrate.bitsPerSecond ? a : b,
        );
        return (best.url.toString(), thumb, 'video', video.title);
      }
      if (manifest.hls.isNotEmpty) {
        return (manifest.hls.first.url.toString(), thumb, 'video', video.title);
      }
      if (manifest.videoOnly.isNotEmpty) {
        final best = manifest.videoOnly.reduce(
          (a, b) => a.bitrate.bitsPerSecond >= b.bitrate.bitsPerSecond ? a : b,
        );
        return (best.url.toString(), thumb, 'video', video.title);
      }
    } catch (_) {
      // ادامه با روش‌های جایگزین
    } finally {
      explode.close();
    }
    // جایگزین: Innertube با کلاینت‌های مختلف
    for (final client in [
      (
        'ANDROID',
        '19.09.37',
        'com.google.android.youtube/19.09.37 (Linux; U; Android 11) gzip',
      ),
      (
        'IOS',
        '19.09.3',
        'com.google.ios.youtube/19.09.3 (iPhone14,3; U; CPU iOS 15_6 like Mac OS X)',
      ),
      ('TVHTML5_SIMPLY_EMBEDDED_PLAYER', '2.0', _uaDesktop),
      ('WEB_EMBEDDED_PLAYER', '1.20240101.00.00', _uaDesktop),
    ]) {
      final data = await _fetchJson(
        'https://www.youtube.com/youtubei/v1/player?prettyPrint=false',
        method: 'POST',
        headers: {'Content-Type': 'application/json', 'User-Agent': client.$3},
        body: jsonEncode({
          'context': {
            'client': {
              'clientName': client.$1,
              'clientVersion': client.$2,
              'hl': 'en',
              'gl': 'US',
            },
          },
          'videoId': id,
          'playbackContext': {
            'contentPlaybackContext': {'html5Preference': 'HTML5_PREF_WANTS'},
          },
        }),
      );
      final sd = data?['streamingData'] as Map<String, dynamic>?;
      final formats = (sd?['formats'] as List?) ?? [];
      Map<String, dynamic>? best;
      for (final f in formats.whereType<Map<String, dynamic>>()) {
        if (f['url'] is String &&
            (best == null ||
                ((f['bitrate'] as num?) ?? 0) >
                    ((best['bitrate'] as num?) ?? 0))) {
          best = f;
        }
      }
      final title =
          ((data?['videoDetails'] as Map<String, dynamic>?)?['title']
              as String?) ??
          '';
      if (best != null) {
        return (
          best['url'] as String,
          'https://i.ytimg.com/vi/$id/hqdefault.jpg',
          'video',
          title,
        );
      }
      final hls = sd?['hlsManifestUrl'] as String?;
      if (hls != null) {
        return (
          hls,
          'https://i.ytimg.com/vi/$id/hqdefault.jpg',
          'video',
          title,
        );
      }
    }
    return null;
  }

  // ---------- Instagram ----------
  String? _igShortcode(String url) =>
      RegExp(r'instagram\.com/(?:p|reel|reels|tv)/([A-Za-z0-9_-]+)')
          .firstMatch(url)
          ?.group(1);

  String _igMediaId(String shortcode) {
    const alphabet =
        'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_';
    var n = BigInt.zero;
    for (final ch in shortcode.split('')) {
      final i = alphabet.indexOf(ch);
      if (i < 0) break;
      n = n * BigInt.from(64) + BigInt.from(i);
    }
    return n.toString();
  }

  (String, String, String, String)? _igFromJson(
    dynamic node,
    String thumb,
    String title,
  ) {
    if (node is Map) {
      final vv = node['video_versions'];
      if (vv is List && vv.isNotEmpty) {
        final first = vv.first;
        if (first is Map && first['url'] is String) {
          final cands =
              (node['image_versions2'] as Map?)?['candidates'] as List?;
          final img = (cands != null && cands.isNotEmpty) ? cands.first : null;
          return (
            first['url'] as String,
            (img is Map ? img['url'] as String? : null) ?? thumb,
            'video',
            title,
          );
        }
      }
      if (node['video_url'] is String) {
        return (
          node['video_url'] as String,
          (node['display_url'] as String?) ?? thumb,
          'video',
          title,
        );
      }
      for (final v in node.values) {
        final r = _igFromJson(v, thumb, title);
        if (r != null) return r;
      }
    } else if (node is List) {
      for (final v in node) {
        final r = _igFromJson(v, thumb, title);
        if (r != null) return r;
      }
    }
    return null;
  }

  Future<(String, String, String, String)?> _resolveInstagram(
    String url,
  ) async {
    final code = _igShortcode(url);
    const appHeaders = {
      'x-ig-app-id': '936619743392459',
      'X-Requested-With': 'XMLHttpRequest',
      'Referer': 'https://www.instagram.com/',
    };
    if (code != null) {
      // ۱) API رسمی مدیا با media_id ساخته‌شده از shortcode
      final mediaId = _igMediaId(code);
      for (final host in ['i.instagram.com', 'www.instagram.com']) {
        final data = await _fetchJson(
          'https://$host/api/v1/media/$mediaId/info/',
          headers: {
            ...appHeaders,
            'User-Agent': 'Instagram 275.0.0.27.98 Android (33/13; 420dpi; 1080x2400; samsung; SM-S918B; dm3q; qcom; en_US; 458229258)',
          },
        );
        final found = data == null ? null : _igFromJson(data, '', '');
        if (found != null) return found;
      }
      // ۲) GraphQL وب
      for (final docId in [
        '8845758582119845',
        '10015901848480474',
        '7950326061742207',
      ]) {
        final data = await _fetchJson(
          'https://www.instagram.com/api/graphql',
          method: 'POST',
          headers: {
            ...appHeaders,
            'Content-Type': 'application/x-www-form-urlencoded',
            'User-Agent': _uaDesktop,
          },
          body:
              'doc_id=$docId&variables=${Uri.encodeComponent(jsonEncode({'shortcode': code}))}',
        );
        final found = data == null ? null : _igFromJson(data, '', '');
        if (found != null) return found;
      }
      // ۳) ?__a=1
      final a1 = await _fetchJson(
        'https://www.instagram.com/p/$code/?__a=1&__d=dis',
        headers: {...appHeaders, 'User-Agent': _uaDesktop},
      );
      final f1 = a1 == null ? null : _igFromJson(a1, '', '');
      if (f1 != null) return f1;
      // ۴) صفحه embed (بدون ورود هم مدیا می‌دهد)
      for (final suffix in ['embed/captioned/', 'embed/']) {
        final html = await _fetchText(
          'https://www.instagram.com/p/$code/$suffix',
          headers: {
            'User-Agent': _uaDesktop,
            'Referer': 'https://www.instagram.com/',
          },
        );
        if (html != null) {
          final found = _scanMedia(html);
          if (found != null && found.$3 == 'video') return found;
        }
      }
      // ۵) آینه‌های embed عمومی (مثل fxtwitter برای اینستاگرام)
      for (final mirror in [
        'https://d.ddinstagram.com/p/$code/',
        'https://www.kkinstagram.com/reel/$code/',
        'https://www.kkinstagram.com/p/$code/',
        'https://g.ddinstagram.com/p/$code/',
      ]) {
        final html = await _fetchText(
          mirror,
          headers: {'User-Agent': _uaCrawler},
        );
        if (html != null) {
          final found = _scanMedia(html);
          if (found != null && found.$3 == 'video') return found;
        }
      }
    }
    // ۶) صفحه اصلی با UA خزنده (og:video)
    for (final ua in [_uaCrawler, _uaGooglebot, _uaDesktop]) {
      final html = await _fetchText(url, headers: {'User-Agent': ua});
      if (html != null) {
        final found = _scanMedia(html);
        if (found != null && found.$3 == 'video') return found;
      }
    }
    return null;
  }

  // ---------- TikTok ----------
  Future<(String, String, String, String)?> _resolveTiktok(String url) async {
    final data = await _fetchJson(
      'https://www.tikwm.com/api/?url=${Uri.encodeComponent(url)}&hd=1',
      headers: {'User-Agent': _uaDesktop},
    );
    final d = data?['data'] as Map<String, dynamic>?;
    if (d != null) {
      final play = (d['hdplay'] as String?) ?? (d['play'] as String?);
      if (play != null && play.startsWith('http')) {
        return (
          play,
          (d['cover'] as String?) ?? '',
          'video',
          (d['title'] as String?) ?? '',
        );
      }
      final images = d['images'] as List?;
      if (images != null && images.isNotEmpty && images.first is String) {
        return (
          images.first as String,
          images.first as String,
          'image',
          (d['title'] as String?) ?? '',
        );
      }
    }
    return _resolveGeneric(url);
  }

  // ---------- X / Twitter ----------
  Future<(String, String, String, String)?> _resolveX(String url) async {
    final id = RegExp(r'status/(\d+)').firstMatch(url)?.group(1);
    if (id != null) {
      for (final api in [
        'https://api.fxtwitter.com/status/$id',
        'https://api.vxtwitter.com/Twitter/status/$id',
      ]) {
        final data = await _fetchJson(api, headers: {'User-Agent': _uaDesktop});
        final found = data == null ? null : _scanMedia(jsonEncode(data));
        if (found != null && found.$3 == 'video') return found;
        // ساختار fxtwitter: tweet.media.videos[].url
        final tweet = data?['tweet'] as Map<String, dynamic>?;
        final media = tweet?['media'] as Map<String, dynamic>?;
        final videos = media?['videos'] as List?;
        if (videos != null && videos.isNotEmpty) {
          final v = videos.first as Map<String, dynamic>?;
          if (v?['url'] is String) {
            return (
              v!['url'] as String,
              (v['thumbnail_url'] as String?) ?? '',
              'video',
              (tweet?['text'] as String?) ?? '',
            );
          }
        }
        final photos = media?['photos'] as List?;
        if (photos != null && photos.isNotEmpty) {
          final ph = photos.first as Map<String, dynamic>?;
          if (ph?['url'] is String) {
            return (ph!['url'] as String, ph['url'] as String, 'image', '');
          }
        }
      }
      // آینه embed
      for (final mirror in [
        'https://fxtwitter.com/i/status/$id',
        'https://vxtwitter.com/i/status/$id',
        'https://fixupx.com/i/status/$id',
      ]) {
        final html = await _fetchText(
          mirror,
          headers: {'User-Agent': _uaCrawler},
        );
        if (html != null) {
          final found = _scanMedia(html);
          if (found != null && found.$3 == 'video') return found;
        }
      }
    }
    return _resolveGeneric(url);
  }

  // ---------- Reddit ----------
  Future<(String, String, String, String)?> _resolveReddit(String url) async {
    final clean = url.split('?').first.replaceAll(RegExp(r'/$'), '');
    final text = await _fetchText(
      '$clean.json?raw_json=1',
      headers: {'User-Agent': 'DOWLY/1.0 (Android downloader)'},
    );
    if (text != null) {
      final found = _scanMedia(text);
      if (found != null) return found;
      final img = RegExp(r'"url_overridden_by_dest"\s*:\s*"(https?://[^"]+)"')
          .firstMatch(text)
          ?.group(1);
      if (img != null) return (img, img, kindOf(img), '');
    }
    return _resolveGeneric(url);
  }

  // ---------- آپارات ----------
  Future<(String, String, String, String)?> _resolveAparat(String url) async {
    final hash =
        RegExp(r'aparat\.com/v/([A-Za-z0-9]+)').firstMatch(url)?.group(1) ??
        RegExp(r'aparat\.com/video/video/embed/videohash/([A-Za-z0-9]+)')
            .firstMatch(url)
            ?.group(1);
    if (hash != null) {
      final data = await _fetchJson(
        'https://www.aparat.com/etc/api/video/videohash/$hash',
        headers: {'User-Agent': _uaDesktop},
      );
      final video = data?['video'] as Map<String, dynamic>?;
      final links = video?['file_link_all'] as List?;
      if (links != null && links.isNotEmpty) {
        // آخرین = بالاترین کیفیت
        final best = links.last as Map<String, dynamic>?;
        final link = best?['urls'] as List?;
        if (link != null && link.isNotEmpty && link.first is String) {
          return (
            link.first as String,
            (video?['big_poster'] as String?) ?? '',
            'video',
            (video?['title'] as String?) ?? '',
          );
        }
      }
      if (video?['file_link'] is String) {
        return (
          video!['file_link'] as String,
          '',
          'video',
          (video['title'] as String?) ?? '',
        );
      }
    }
    return _resolveGeneric(url);
  }

  // ---------- Telegram ----------
  Future<(String, String, String, String)?> _resolveTelegram(String url) async {
    final embed = url.contains('?') ? '$url&embed=1' : '$url?embed=1';
    for (final u in [embed, url]) {
      final html = await _fetchText(u, headers: {'User-Agent': _uaDesktop});
      if (html == null) continue;
      final vid = RegExp(r'tgme_widget_message_video[^>]+src="([^"]+)"')
          .firstMatch(html)
          ?.group(1);
      if (vid != null)
        return (vid, _metaOf(html, 'og:image') ?? '', 'video', '');
      final found = _scanMedia(html);
      if (found != null && found.$3 == 'video') return found;
      final photo = RegExp(r"background-image:url\('([^']+)'\)")
          .firstMatch(html)
          ?.group(1);
      if (photo != null && photo.contains('cdn')) {
        return (photo, photo, 'image', '');
      }
    }
    return null;
  }

  // ---------- Facebook ----------
  Future<(String, String, String, String)?> _resolveFacebook(String url) async {
    for (final ua in [_uaCrawler, _uaGooglebot, _uaDesktop, _uaMobile]) {
      final html = await _fetchText(url, headers: {'User-Agent': ua});
      if (html != null) {
        final found = _scanMedia(html);
        if (found != null && found.$3 == 'video') return found;
      }
    }
    final mbasic = url
        .replaceFirst('www.facebook.com', 'mbasic.facebook.com')
        .replaceFirst('m.facebook.com', 'mbasic.facebook.com');
    final html = await _fetchText(mbasic, headers: {'User-Agent': _uaMobile});
    if (html != null) return _scanMedia(html);
    return null;
  }

  // ---------- Pinterest ----------
  Future<(String, String, String, String)?> _resolvePinterest(
    String url,
  ) async {
    final html = await _fetchText(url, headers: {'User-Agent': _uaDesktop});
    if (html == null) return _resolveGeneric(url);
    final found = _scanMedia(html);
    if (found != null && found.$3 == 'video') return found;
    var img = _metaOf(html, 'og:image') ?? '';
    if (img.contains('pinimg.com')) {
      img = img.replaceAll(RegExp(r'/\d+x/'), '/originals/');
      return (img, img, 'image', _metaOf(html, 'og:title') ?? '');
    }
    return found;
  }

  // ---------- HLS (m3u8) ----------
  Future<void> _downloadHls(DTask t, File part) async {
    var playlistUrl = t.url;
    var text = await _fetchText(
      playlistUrl,
      headers: {'User-Agent': _uaMobile},
    );
    if (text == null) throw const _Fail('پلی‌لیست ویدیو خوانده نشد');
    // اگر master است، بهترین کیفیت را انتخاب کن
    if (text.contains('#EXT-X-STREAM-INF')) {
      String? bestUrl;
      var bestBw = -1;
      final lines = text.split('\n');
      for (var i = 0; i < lines.length - 1; i++) {
        if (!lines[i].startsWith('#EXT-X-STREAM-INF')) continue;
        final bw =
            int.tryParse(
              RegExp(r'BANDWIDTH=(\d+)').firstMatch(lines[i])?.group(1) ?? '',
            ) ??
            0;
        final next = lines[i + 1].trim();
        if (next.isNotEmpty && !next.startsWith('#') && bw >= bestBw) {
          bestBw = bw;
          bestUrl = Uri.parse(playlistUrl).resolve(next).toString();
        }
      }
      if (bestUrl != null) {
        playlistUrl = bestUrl;
        text = await _fetchText(
          playlistUrl,
          headers: {'User-Agent': _uaMobile},
        );
        if (text == null) throw const _Fail('پلی‌لیست ویدیو خوانده نشد');
      }
    }
    final segments = <String>[];
    String? initUrl;
    for (final line in text.split('\n')) {
      final l = line.trim();
      if (l.startsWith('#EXT-X-MAP:')) {
        final uri = RegExp(r'URI="([^"]+)"').firstMatch(l)?.group(1);
        if (uri != null)
          initUrl = Uri.parse(playlistUrl).resolve(uri).toString();
      } else if (l.isNotEmpty && !l.startsWith('#')) {
        segments.add(Uri.parse(playlistUrl).resolve(l).toString());
      }
    }
    if (segments.isEmpty) throw const _Fail('قطعه‌ای برای دانلود پیدا نشد');
    t.total = -1;
    t.received = 0;
    final sink = part.openWrite();
    final client = _client();
    _clients[t.id] = [client];
    try {
      final urls = [if (initUrl != null) initUrl, ...segments];
      for (final segUrl in urls) {
        if (t.status != DStatus.downloading) throw const _Paused();
        final resp = await _get(client, segUrl);
        if (resp.statusCode >= 400) {
          await resp.drain<void>();
          throw _httpFail(t, resp.statusCode);
        }
        await for (final chunk in resp) {
          sink.add(chunk);
          t.received += chunk.length;
        }
      }
    } finally {
      await sink.flush();
      await sink.close();
      client.close(force: true);
    }
    if (t.status != DStatus.downloading) throw const _Paused();
  }

  Future<void> _download(DTask t) async {
    final base = await baseDir();
    final dir = settings.categorize
        ? Directory('${base.path}/${categoryFolder(t.kind)}')
        : base;
    if (!await dir.exists()) await dir.create(recursive: true);

    if (t.url.toLowerCase().contains('.m3u8')) {
      t.path =
          '${dir.path}/${_safeName(t.name.contains('.') ? t.name : '${t.name}.ts')}';
      t.name = t.path.split('/').last;
      final part = File('${t.path}.part');
      await _downloadHls(t, part);
      await _finish(t, part);
      return;
    }
    // پروب: حجم، پشتیبانی Range، نام و نوع واقعی
    final probe = _client();
    _clients[t.id] = [probe];
    int total = -1;
    var rangeOk = false;
    try {
      final resp = await _get(probe, t.url, range: 'bytes=0-0');
      final cr = resp.headers.value('content-range');
      if (resp.statusCode == 206 && cr != null && cr.contains('/')) {
        rangeOk = true;
        total = int.tryParse(cr.split('/').last.trim()) ?? -1;
      } else if (resp.statusCode == 200) {
        total = resp.contentLength;
      } else if (resp.statusCode >= 400) {
        await resp.drain<void>();
        throw _httpFail(t, resp.statusCode);
      }
      final cdName = _nameFromDisposition(
        resp.headers.value('content-disposition'),
      );
      final ct = resp.headers.contentType?.mimeType ?? '';
      if (ct.isNotEmpty && !ct.contains('html')) {
        final k = kindOf(t.url, contentType: ct);
        if (k != 'file') t.kind = k;
      }
      if (cdName != null && t.received == 0) {
        t.name = cdName;
      } else if (settings.autoName && !t.name.contains('.')) {
        t.name = '${t.name}.${_extForKind(t.kind)}';
      }
      await resp.drain<void>();
    } finally {
      probe.close(force: true);
    }
    if (total > 0) t.total = total;
    t.path = '${dir.path}/${_safeName(t.name)}';
    t.name = t.path.split('/').last;
    final part = File('${t.path}.part');

    final conns = settings.connections;
    if (rangeOk && total > 2 * 1024 * 1024 && conns > 1) {
      await _downloadSegmented(t, part, total, conns);
    } else {
      await _downloadSingle(t, part);
    }
    await _finish(t, part);
  }

  String _safeName(String n) {
    var name = Uri.decodeComponent(n)
        .replaceAll(RegExp(r'[\\/:*?"<>|]'), '_')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    // پسوند واقعی فایل را نگه دار تا گالری/پخش‌کننده درست بازش کند
    final dot = name.lastIndexOf('.');
    var base = dot > 0 ? name.substring(0, dot) : name;
    var ext = dot > 0 ? name.substring(dot + 1).toLowerCase() : '';
    if (!RegExp(r'^[a-z0-9]{2,5}$').hasMatch(ext)) ext = '';
    // اسم‌های خیلی بلند (هش/لینک) کوتاه شوند
    base = base.replaceAll(RegExp(r'[_\-]{2,}'), '_').trim();
    if (base.length > 40) base = base.substring(0, 40).trim();
    if (base.isEmpty) base = 'dowly_file';
    return ext.isEmpty ? base : '$base.$ext';
  }

  Future<void> _downloadSingle(DTask t, File part) async {
    var existing = 0;
    if (await part.exists()) existing = await part.length();
    // اگر سگمنتی بوده و حالا تکی است، از صفر شروع کن تا فایل خراب نشود
    if (t.segments.isNotEmpty) {
      existing = 0;
      t.segments = [];
      if (await part.exists()) await part.delete();
    }
    t.received = existing;
    final client = _client();
    _clients[t.id] = [client];
    final resp = await _get(
      client,
      t.url,
      range: existing > 0 ? 'bytes=$existing-' : null,
    );
    if (resp.statusCode == 416 && existing > 0) return; // کامل است
    if (resp.statusCode != 200 && resp.statusCode != 206) {
      await resp.drain<void>();
      throw _httpFail(t, resp.statusCode);
    }
    final append = resp.statusCode == 206 && existing > 0;
    if (!append) {
      existing = 0;
      t.received = 0;
    }
    if (resp.contentLength > 0) t.total = existing + resp.contentLength;
    final sink = part.openWrite(
      mode: append ? FileMode.append : FileMode.write,
    );
    final done = Completer<void>();
    _done[t.id] = done;
    final sw = Stopwatch()..start();
    var windowBytes = 0;
    _subs[t.id] = [
      resp.listen(
        (chunk) {
          sink.add(chunk);
          t.received += chunk.length;
          windowBytes += chunk.length;
          _throttle(t, windowBytes, sw, () {
            windowBytes = 0;
            sw.reset();
          });
        },
        onError: (Object e) {
          if (!done.isCompleted) done.completeError(e);
        },
        onDone: () {
          if (!done.isCompleted) done.complete();
        },
        cancelOnError: true,
      ),
    ];
    try {
      await done.future;
    } finally {
      await sink.flush();
      await sink.close();
    }
    if (t.status != DStatus.downloading) throw const _Paused();
  }

  void _throttle(
    DTask t,
    int windowBytes,
    Stopwatch sw,
    void Function() reset,
  ) {
    final limit = settings.speedLimitKB * 1024;
    if (limit <= 0) return;
    final elapsed = sw.elapsedMilliseconds;
    if (elapsed >= 1000) {
      reset();
      return;
    }
    if (windowBytes >= limit) {
      final subs = _subs[t.id] ?? [];
      for (final s in subs) {
        s.pause(Future<void>.delayed(Duration(milliseconds: 1000 - elapsed)));
      }
      reset();
    }
  }

  Future<void> _downloadSegmented(
    DTask t,
    File part,
    int total,
    int conns,
  ) async {
    // ساخت/بازیابی سگمنت‌ها
    final valid =
        t.segments.isNotEmpty &&
        t.segments.fold<int>(0, (a, s) => a + (s[1] - s[0] + 1)) == total &&
        await part.exists();
    if (!valid) {
      t.segments = [];
      final segSize = (total / conns).ceil();
      for (var i = 0; i < conns; i++) {
        final start = i * segSize;
        if (start >= total) break;
        final end = math.min(total - 1, start + segSize - 1);
        t.segments.add([start, end, 0]);
      }
      final raf = await part.open(mode: FileMode.write);
      await raf.truncate(total); // پیش‌تخصیص
      await raf.close();
    }
    t.received = t.segments.fold(0, (a, s) => a + s[2]);
    final done = Completer<void>();
    _done[t.id] = done;
    _subs[t.id] = [];
    _clients[t.id] = [];
    var remaining = t.segments.where((s) => s[2] < s[1] - s[0] + 1).length;
    if (remaining == 0) return;
    Object? firstError;
    for (final seg in t.segments) {
      if (seg[2] >= seg[1] - seg[0] + 1) continue;
      _segmentWorker(t, part, seg)
          .then((_) {
            remaining--;
            if (remaining == 0 && !done.isCompleted) {
              if (firstError != null) {
                done.completeError(firstError!);
              } else {
                done.complete();
              }
            }
          })
          .catchError((Object e) {
            firstError ??= e;
            remaining--;
            if (remaining == 0 && !done.isCompleted) {
              done.completeError(firstError!);
            }
          });
    }
    await done.future;
    if (t.status != DStatus.downloading) throw const _Paused();
    t.received = t.segments.fold(0, (a, s) => a + s[2]);
  }

  Future<void> _segmentWorker(DTask t, File part, List<int> seg) async {
    final from = seg[0] + seg[2];
    final to = seg[1];
    if (from > to) return;
    final client = _client();
    (_clients[t.id] ??= []).add(client);
    final resp = await _get(client, t.url, range: 'bytes=$from-$to');
    if (resp.statusCode != 206) {
      await resp.drain<void>();
      throw _httpFail(t, resp.statusCode);
    }
    final raf = await part.open(mode: FileMode.append);
    await raf.setPosition(from);
    final done = Completer<void>();
    final sw = Stopwatch()..start();
    var windowBytes = 0;
    final sub = resp.listen(
      (chunk) {
        // نوشتن هم‌زمان روی آفست خودش؛ ترتیب چانک‌های هر سگمنت حفظ می‌شود
        raf.writeFromSync(chunk);
        seg[2] += chunk.length;
        t.received += chunk.length;
        windowBytes += chunk.length;
        _throttle(t, windowBytes, sw, () {
          windowBytes = 0;
          sw.reset();
        });
      },
      onError: (Object e) {
        if (!done.isCompleted) done.completeError(e);
      },
      onDone: () {
        if (!done.isCompleted) done.complete();
      },
      cancelOnError: true,
    );
    (_subs[t.id] ??= []).add(sub);
    try {
      await done.future;
    } finally {
      await raf.flush();
      await raf.close();
      client.close(force: true);
    }
    if (seg[2] < seg[1] - seg[0] + 1 && t.status == DStatus.downloading) {
      throw const _Fail('اتصال وسط دانلود قطع شد');
    }
  }

  Future<void> _finish(DTask t, File part) async {
    // فایل ناقص هرگز نصب/باز نمی‌شود: فقط وقتی حجم کامل است نهایی می‌شود
    final len = await part.exists() ? await part.length() : 0;
    if (t.total > 0 && len < t.total) {
      throw const _Fail('دانلود ناقص ماند؛ ادامه‌اش می‌دهم');
    }
    var target = File(t.path);
    if (await target.exists()) {
      final dot = t.path.lastIndexOf('.');
      final stamp = DateTime.now().millisecondsSinceEpoch;
      target = File(
        dot > 0
            ? '${t.path.substring(0, dot)}_$stamp${t.path.substring(dot)}'
            : '${t.path}_$stamp',
      );
      t.path = target.path;
      t.name = target.uri.pathSegments.last;
    }
    if (await part.exists()) await part.rename(target.path);
    t.received = await target.length();
    if (t.total < 0) t.total = t.received;
    t.status = DStatus.done;
    t.speed = 0;
    t.attempts = 0;
    t.segments = [];
    _cleanup(t.id);
    notifyListeners();
    await _save();
    // ذخیره خودکار در گالری
    if (settings.autoGallery && (t.kind == 'video' || t.kind == 'image')) {
      try {
        if (!await Gal.hasAccess(toAlbum: true)) {
          await Gal.requestAccess(toAlbum: true);
        }
        if (t.kind == 'video') {
          await Gal.putVideo(t.path, album: 'DOWLY');
        } else {
          await Gal.putImage(t.path, album: 'DOWLY');
        }
      } catch (_) {}
    }
    if (settings.vibrate) HapticFeedback.mediumImpact();
    _notify(t, done: true);
    onBanner?.call(
      settings.t('دانلود تمام شد ✅', 'Download complete ✅'),
      t.name,
    );
  }

  void _maybeNotifyProgress(DTask t) {
    if (!settings.notify) return;
    final p = t.progress;
    if (p == null) return;
    final pct = (p * 100).floor();
    if (pct >= t.lastNotifyPct + 25 && pct < 100) {
      t.lastNotifyPct = pct;
      _showNotification(
        t.id.hashCode.abs() % 100000,
        'DOWLY • $pct٪',
        t.name,
        progress: pct,
      );
    }
  }

  void _notify(DTask t, {required bool done}) {
    if (!settings.notify) return;
    _showNotification(
      t.id.hashCode.abs() % 100000,
      done
          ? settings.t('✅ دانلود تمام شد', '✅ Download complete')
          : settings.t('❌ دانلود ناموفق بود', '❌ Download failed'),
      t.name,
      progress: done ? 100 : null,
    );
  }

  Future<void> _showNotification(
    int id,
    String title,
    String body, {
    int? progress,
  }) async {
    try {
      final allowed = await AwesomeNotifications().isNotificationAllowed();
      if (!allowed) {
        await AwesomeNotifications().requestPermissionToSendNotifications();
      }
      await AwesomeNotifications().createNotification(
        content: NotificationContent(
          id: id,
          channelKey: 'dowly_downloads',
          title: title,
          body: body,
          notificationLayout: progress != null
              ? NotificationLayout.ProgressBar
              : NotificationLayout.Default,
          progress: progress?.toDouble(),
          locked: progress != null && progress < 100,
        ),
      );
    } catch (_) {}
  }

  void _cleanup(String id) {
    _done.remove(id);
    _subs.remove(id);
    for (final c in _clients.remove(id) ?? <HttpClient>[]) {
      c.close(force: true);
    }
  }

  /// توقف قشنگ: مکث واقعی، فایل نیمه‌کاره می‌ماند تا ادامه پیدا کند
  Future<void> pause(DTask t) async {
    t.status = DStatus.paused;
    t.speed = 0;
    for (final s in _subs.remove(t.id) ?? <StreamSubscription<List<int>>>[]) {
      await s.cancel();
    }
    for (final c in _clients.remove(t.id) ?? <HttpClient>[]) {
      c.close(force: true);
    }
    final d = _done.remove(t.id);
    if (d != null && !d.isCompleted) d.completeError(const _Paused());
    if (settings.vibrate) HapticFeedback.selectionClick();
    notifyListeners();
    await _save();
    _pump();
  }

  Future<void> resume(DTask t) async {
    t.attempts = 0;
    t.status = DStatus.waiting;
    t.error = '';
    notifyListeners();
    await _save();
    _pump();
  }

  Future<void> pauseAll() async {
    for (final t
        in tasks
            .where(
              (t) =>
                  t.status == DStatus.downloading ||
                  t.status == DStatus.waiting,
            )
            .toList()) {
      await pause(t);
    }
  }

  Future<void> cancel(DTask t) async {
    await pause(t);
    t.status = DStatus.canceled;
    notifyListeners();
    await _save();
  }

  Future<void> remove(DTask t, {bool deleteFile = false}) async {
    await pause(t);
    if (deleteFile) {
      try {
        final part = File('${t.path}.part');
        if (await part.exists()) await part.delete();
        final f = File(t.path);
        if (await f.exists()) await f.delete();
      } catch (_) {}
    }
    tasks.remove(t);
    notifyListeners();
    await _save();
  }

  static String? _nameFromDisposition(String? cd) {
    if (cd == null) return null;
    final star = RegExp(r"filename\*=UTF-8''([^;]+)").firstMatch(cd);
    if (star != null) {
      return Uri.decodeComponent(star.group(1)!).replaceAll('/', '_');
    }
    final plain = RegExp(r'filename="?([^";]+)"?').firstMatch(cd);
    if (plain != null) return plain.group(1)!.replaceAll('/', '_');
    return null;
  }

  static String _friendly(Object e) {
    if (e is SocketException) return 'اتصال اینترنت برقرار نشد';
    if (e is HandshakeException) return 'خطای امنیتی اتصال (SSL)';
    if (e is TimeoutException) return 'اتصال خیلی طول کشید';
    return 'دانلود ناموفق بود، دوباره تلاش کن';
  }
}

class _Fail implements Exception {
  const _Fail(this.message);
  final String message;
}

class _Paused implements Exception {
  const _Paused();
}

String fmtBytes(num b) {
  if (b < 1024) return '${b.toInt()} B';
  if (b < 1024 * 1024) return '${(b / 1024).toStringAsFixed(1)} KB';
  if (b < 1024 * 1024 * 1024)
    return '${(b / (1024 * 1024)).toStringAsFixed(1)} MB';
  return '${(b / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
}

String fmtEta(DTask t, Settings s) {
  if (t.total <= 0 || t.speed <= 0) return '';
  final sec = ((t.total - t.received) / t.speed).ceil();
  if (sec < 60) return s.t('$sec ثانیه مانده', '${sec}s left');
  if (sec < 3600)
    return s.t(
      '${(sec / 60).ceil()} دقیقه مانده',
      '${(sec / 60).ceil()}m left',
    );
  return s.t(
    '${(sec / 3600).toStringAsFixed(1)} ساعت مانده',
    '${(sec / 3600).toStringAsFixed(1)}h left',
  );
}

// ================= رابط کاربری =================
const _bg = Color(0xFF0D1117);
const _navy = Color(0xFF161B22);
const _glass = Color(0xFF161B22);

class DowlyApp extends StatefulWidget {
  const DowlyApp({super.key});
  @override
  State<DowlyApp> createState() => _DowlyAppState();
}

class _DowlyAppState extends State<DowlyApp> {
  final settings = Settings();
  late final manager = DownloadManager(settings);

  @override
  void initState() {
    super.initState();
    settings.load().then((_) => manager.init());
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: settings,
      builder: (context, _) => MaterialApp(
        title: 'DOWLY',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          brightness: Brightness.dark,
          scaffoldBackgroundColor: _bg,
          dividerColor: const Color(0xFF30363D),
          cardColor: const Color(0xFF161B22),
          colorScheme: ColorScheme.dark(
            primary: settings.accent,
            secondary: settings.accent2,
            surface: _navy,
            onSurface: const Color(0xFFF0F6FC),
            outline: const Color(0xFF30363D),
          ),
          appBarTheme: const AppBarTheme(
            backgroundColor: Color(0xFF0D1117),
            foregroundColor: Color(0xFFF0F6FC),
            elevation: 0,
          ),
          useMaterial3: true,
        ),
        home: Directionality(
          textDirection: settings.isFa ? TextDirection.rtl : TextDirection.ltr,
          child: HomePage(settings: settings, manager: manager),
        ),
      ),
    );
  }
}

/// پس‌زمینه گیت‌هابی: شبکه نقطه‌های سبز مثل گراف مشارکت گیت‌هاب
class WavesPainter extends CustomPainter {
  WavesPainter(this.accent, this.accent2, [this.phase = 0]);
  final Color accent;
  final Color accent2;
  final double phase;

  @override
  void paint(Canvas canvas, Size size) {
    // هاله ملایم بالای صفحه (سبز گیت‌هاب)
    final glow = Paint()
      ..shader = RadialGradient(
        center: const Alignment(0, -1.1),
        radius: 1.1,
        colors: [
          accent.withValues(alpha: 0.16),
          accent.withValues(alpha: 0),
        ],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, size.height), glow);
    // نقطه‌های مشارکت: شبکه‌ای از مربع‌های گرد با شدت‌های سبز متفاوت
    const cell = 18.0;
    const gap = 5.0;
    final cols = (size.width / (cell + gap)).ceil();
    final rows = (size.height / (cell + gap)).ceil();
    final greens = <Color>[
      const Color(0xFF161B22),
      const Color(0xFF0E4429),
      const Color(0xFF006D32),
      const Color(0xFF26A641),
      const Color(0xFF39D353),
    ];
    for (var y = 0; y < rows; y++) {
      for (var x = 0; x < cols; x++) {
        final v = ((x * 37 + y * 91 + ((x ^ y) * 13)) % 17);
        // فقط لبه‌های بالا و پایین پررنگ‌ترن تا وسط صفحه خلوت بمونه
        final edge = y < 4 || y > rows - 5;
        final level = edge ? (v % 5) : (v % 7 == 0 ? 1 : 0);
        if (level == 0) continue;
        final pulse = 0.75 + 0.25 * math.sin(phase + (x + y) * 0.35);
        final rect = RRect.fromRectAndRadius(
          Rect.fromLTWH(
            x * (cell + gap) + gap / 2,
            y * (cell + gap) + gap / 2,
            cell,
            cell,
          ),
          const Radius.circular(4),
        );
        canvas.drawRRect(
          rect,
          Paint()..color = greens[level].withValues(alpha: 0.20 * pulse),
        );
      }
    }
  }

  @override
  bool shouldRepaint(WavesPainter old) =>
      old.accent != accent || old.accent2 != accent2 || old.phase != phase;
}

class WaveBackground extends StatefulWidget {
  const WaveBackground({
    super.key,
    required this.settings,
    required this.child,
  });
  final Settings settings;
  final Widget child;
  @override
  State<WaveBackground> createState() => _WaveBackgroundState();
}

class _WaveBackgroundState extends State<WaveBackground>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 9),
  )..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = widget.settings;
    return Stack(
      children: [
        Positioned.fill(
          child: DecoratedBox(
            decoration: const BoxDecoration(
              gradient: RadialGradient(
                center: Alignment(0, -0.4),
                radius: 1.4,
                colors: [Color(0xFF161B22), _bg],
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: AnimatedBuilder(
            animation: _c,
            builder: (_, __) => CustomPaint(
              painter: WavesPainter(
                settings.accent,
                settings.accent2,
                _c.value * math.pi * 2,
              ),
            ),
          ),
        ),
        widget.child,
      ],
    );
  }
}

BoxDecoration glassDeco(Settings s, {double radius = 12, bool glow = false}) {
  // GitHub-style card: flat #161b22 surface, 1px #30363d border, soft shadow.
  return BoxDecoration(
    color: const Color(0xFF161B22),
    borderRadius: BorderRadius.circular(radius > 24 ? 16 : radius),
    border: Border.all(
      color: glow
          ? s.accent.withValues(alpha: 0.65)
          : const Color(0xFF30363D),
      width: 1,
    ),
    boxShadow: [
      BoxShadow(
        color: Colors.black.withValues(alpha: 0.40),
        blurRadius: 12,
        offset: const Offset(0, 4),
      ),
      if (glow)
        BoxShadow(
          color: s.accent.withValues(alpha: 0.22),
          blurRadius: 20,
          spreadRadius: 0,
        ),
    ],
  );
}

class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.settings, required this.manager});
  final Settings settings;
  final DownloadManager manager;
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final _controller = TextEditingController();
  int _tab = 0; // 0 خانه 1 دانلودها 2 پروفایل
  bool _askedStorage = false;

  Settings get s => widget.settings;
  DownloadManager get m => widget.manager;

  @override
  void initState() {
    super.initState();
    m.onBanner = (title, body) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: _navy,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: s.accent.withValues(alpha: 0.6)),
          ),
          content: Row(
            children: [
              Icon(Icons.download_done_rounded, color: s.accent2),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '$title\n$body',
                  style: const TextStyle(color: Colors.white),
                ),
              ),
            ],
          ),
          duration: const Duration(seconds: 4),
        ),
      );
    };
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _maybeAskStorage();
      await _paste(silent: true);
    });
  }

  Future<void> _maybeAskStorage() async {
    if (_askedStorage) return;
    // صبر کن تنظیمات لود شود
    for (var i = 0; i < 40 && !s.loaded; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    if (!mounted || s.storage.isNotEmpty) return;
    _askedStorage = true;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (c) => Directionality(
        textDirection: s.isFa ? TextDirection.rtl : TextDirection.ltr,
        child: AlertDialog(
          backgroundColor: _navy,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(26),
            side: BorderSide(color: s.accent.withValues(alpha: 0.6)),
          ),
          title: Text(
            s.t('فایل‌ها کجا ذخیره شوند؟', 'Where should files be saved?'),
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w800,
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                s.t(
                  'این انتخاب اجباری است و بعداً از تنظیمات قابل تغییر است.',
                  'This choice is required; you can change it later in Settings.',
                ),
                style: const TextStyle(color: Colors.white60),
              ),
              const SizedBox(height: 16),
              _storageCard(
                icon: Icons.folder_special_rounded,
                title: s.t('پوشه خود برنامه', 'App folder'),
                sub: s.t(
                  'داخل DOWLY می‌ماند، مرتب و امن',
                  'Stays inside DOWLY, tidy and safe',
                ),
                onTap: () async {
                  s.storage = 'app';
                  await s.save();
                  if (c.mounted) Navigator.pop(c);
                },
              ),
              const SizedBox(height: 12),
              _storageCard(
                icon: Icons.phone_android_rounded,
                title: s.t('حافظه گوشی', 'Phone storage'),
                sub: 'Download/DOWLY',
                onTap: () async {
                  s.storage = 'phone';
                  await s.save();
                  if (c.mounted) Navigator.pop(c);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _storageCard({
    required IconData icon,
    required String title,
    required String sub,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: glassDeco(s, radius: 20, glow: true),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [s.accent2, s.accent]),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(icon, color: Colors.white, size: 26),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(sub, style: const TextStyle(color: Colors.white60)),
                ],
              ),
            ),
            Icon(Icons.arrow_forward_ios_rounded, color: s.accent2, size: 18),
          ],
        ),
      ),
    );
  }

  Future<void> _paste({bool silent = false}) async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim() ?? '';
    final link = RegExp(r'https?://[^\s]+').firstMatch(text)?.group(0) ?? '';
    if (link.isNotEmpty && _controller.text.isEmpty) {
      setState(() => _controller.text = link);
      if (s.autoClipboard && s.storage.isNotEmpty) {
        _add(auto: true);
      } else if (!silent) {
        _toast(s.t('لینک چسبانده شد', 'Link pasted'));
      }
    } else if (!silent) {
      _toast(s.t('لینکی در حافظه نیست', 'No link in clipboard'));
    }
  }

  void _toast(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: _navy,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        content: Text(msg, style: const TextStyle(color: Colors.white)),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _add({bool auto = false}) async {
    final url = _controller.text.trim();
    if (url.isEmpty) {
      _toast(s.t('اول لینک را وارد کن', 'Enter a link first'));
      return;
    }
    if (s.storage.isEmpty) {
      await _maybeAskStorage();
      if (s.storage.isEmpty) return;
    }
    if (s.notify) {
      AwesomeNotifications().isNotificationAllowed().then((ok) {
        if (!ok) AwesomeNotifications().requestPermissionToSendNotifications();
      });
    }
    final ok = await m.add(url);
    if (!ok) {
      _toast(s.t('فقط لینک گیت‌هاب قبول می‌شه؛ اینستاگرام و بقیه پلتفرم‌ها پشتیبانی نمی‌شن', 'Only GitHub links are accepted'));
      return;
    }
    _controller.clear();
    FocusScope.of(context).unfocus();
    setState(() => _tab = 1);
    if (!auto) {
      final info = detectPlatform(url);
      _toast('${info.label} • ${s.t('دانلود شروع شد', 'Download started')}');
    }
  }

  void _openSettings() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Directionality(
          textDirection: s.isFa ? TextDirection.rtl : TextDirection.ltr,
          child: SettingsPage(settings: s, manager: m),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: WaveBackground(
        settings: s,
        child: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: AnimatedBuilder(
                  animation: Listenable.merge([m, s]),
                  builder: (context, _) {
                    return switch (_tab) {
                      1 => _downloadsTab(),
                      2 => _profileTab(),
                      _ => _homeTab(),
                    };
                  },
                ),
              ),
              _bottomNav(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _gearButton() {
    return InkWell(
      onTap: _openSettings,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.all(13),
        decoration: glassDeco(s, radius: 18, glow: true),
        child: Icon(Icons.settings_rounded, color: s.accent2, size: 27),
      ),
    );
  }

  Widget _helpButton() {
    return InkWell(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => Directionality(
            textDirection: s.isFa ? TextDirection.rtl : TextDirection.ltr,
            child: HelpPage(settings: s),
          ),
        ),
      ),
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.all(13),
        decoration: glassDeco(s, radius: 18, glow: true),
        child: Icon(Icons.help_outline_rounded, color: s.accent2, size: 27),
      ),
    );
  }

  Widget _homeTab() {
    final text = _controller.text.trim();
    final info = text.isEmpty ? null : detectPlatform(text);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(22, 14, 22, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [_gearButton(), const Spacer(), _helpButton()]),
          const SizedBox(height: 26),
          // فیلد لینک مثل عکس
          Container(
            decoration: glassDeco(s, radius: 999, glow: true),
            child: TextField(
              controller: _controller,
              keyboardType: TextInputType.url,
              style: const TextStyle(color: Colors.white, fontSize: 16),
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _add(),
              decoration: InputDecoration(
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 20,
                ),
                hintText: s.t(
                  'لینک دانلود را وارد کنید...',
                  'Enter download link...',
                ),
                hintStyle: const TextStyle(color: Color(0xFF8B949E)),
                prefixIcon: Icon(
                  Icons.link_rounded,
                  color: s.accent2,
                  size: 26,
                ),
                suffixIcon: text.isEmpty
                    ? IconButton(
                        icon: Icon(
                          Icons.content_paste_rounded,
                          color: s.accent2,
                        ),
                        onPressed: () => _paste(),
                      )
                    : Padding(
                        padding: const EdgeInsets.all(8),
                        child: InkWell(
                          onTap: () => setState(() => _controller.clear()),
                          customBorder: const CircleBorder(),
                          child: Container(
                            padding: const EdgeInsets.all(7),
                            decoration: const BoxDecoration(
                              color: Color(0xFF21262D),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.close_rounded,
                              color: Colors.white,
                              size: 19,
                            ),
                          ),
                        ),
                      ),
              ),
            ),
          ),
          if (info != null) ...[
            const SizedBox(height: 12),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: info.color.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: info.color.withValues(alpha: 0.65)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(info.icon, color: info.color, size: 19),
                    const SizedBox(width: 8),
                    Text(
                      info.isPage
                          ? '${info.label} • ${s.t('ویدیو/عکس از داخل لینک گرفته می‌شود', 'media will be extracted')}'
                          : '${info.label} • ${s.t('فایل مستقیم', 'direct file')}',
                      style: TextStyle(
                        color: info.color,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 20),
          // دکمه دانلود گرادیانی مثل عکس
          Container(
            height: 68,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [s.accent2, s.accent, const Color(0xFF1F6FEB)],
              ),
              borderRadius: BorderRadius.circular(999),
              boxShadow: [
                BoxShadow(
                  color: s.accent.withValues(alpha: 0.65),
                  blurRadius: 28,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: _add,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.download_rounded,
                      color: Colors.white,
                      size: 30,
                    ),
                    const SizedBox(width: 12),
                    Text(
                      s.t('دانلود', 'Download'),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 23,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 44),
          if (m.tasks.isEmpty) ...[
            _EmptyArt(settings: s),
            const SizedBox(height: 26),
            Text(
              s.t('هنوز فایلی دانلود نکرده‌اید', 'No files downloaded yet'),
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Color(0xFFC9D1D9),
                fontSize: 21,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              s.t(
                'لینک خود را وارد کنید تا شروع به دانلود کنید',
                'Enter your link to start downloading',
              ),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Color(0xFF8B949E), fontSize: 15),
            ),
          ] else ...[
            Row(
              children: [
                Text(
                  s.t('دانلودهای اخیر', 'Recent downloads'),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const Spacer(),
                TextButton(
                  onPressed: () => setState(() => _tab = 1),
                  child: Text(
                    s.t('همه', 'All'),
                    style: TextStyle(color: s.accent2),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            for (final t in m.tasks.take(3)) ...[
              TaskCard(task: t, manager: m, settings: s),
              const SizedBox(height: 12),
            ],
          ],
        ],
      ),
    );
  }

  Widget _downloadsTab() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 14, 22, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _gearButton(),
              const SizedBox(width: 14),
              Text(
                s.t('دانلودها', 'Downloads'),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 25,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const Spacer(),
              _helpButton(),
              const SizedBox(width: 10),
              if (m.activeCount > 0)
                _glassBtn(
                  Icons.pause_circle_filled_rounded,
                  s.t('توقف همه', 'Pause all'),
                  () => m.pauseAll(),
                ),
            ],
          ),
          const SizedBox(height: 20),
          Expanded(
            child: m.tasks.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _EmptyArt(settings: s),
                        const SizedBox(height: 22),
                        Text(
                          s.t(
                            'هنوز فایلی دانلود نکرده‌اید',
                            'No files downloaded yet',
                          ),
                          style: const TextStyle(
                            color: Color(0xFFC9D1D9),
                            fontSize: 19,
                          ),
                        ),
                      ],
                    ),
                  )
                : ListView.separated(
                    itemCount: m.tasks.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (context, i) =>
                        TaskCard(task: m.tasks[i], manager: m, settings: s),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _glassBtn(IconData icon, String label, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: glassDeco(s, radius: 999),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: s.accent2, size: 20),
            const SizedBox(width: 7),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _profileTab() {
    final done = m.tasks.where((t) => t.status == DStatus.done).length;
    final totalBytes = m.tasks.fold<int>(
      0,
      (a, t) => a + (t.status == DStatus.done ? t.received : 0),
    );
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(22, 14, 22, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [_gearButton(), const Spacer(), _helpButton()]),
          const SizedBox(height: 30),
          Center(
            child: Container(
              width: 104,
              height: 104,
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [s.accent2, s.accent]),
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: s.accent.withValues(alpha: 0.6),
                    blurRadius: 32,
                  ),
                ],
              ),
              child: Icon(
                avatarIcons[s.avatar % avatarIcons.length],
                color: Colors.white,
                size: 52,
              ),
            ),
          ),
          const SizedBox(height: 18),
          Text(
            s.profileName,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 30,
              fontWeight: FontWeight.w900,
              letterSpacing: 2,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            s.t('هر لینکی بده، دانلود کن', 'Paste the link. Own the file.'),
            textAlign: TextAlign.center,
            style: const TextStyle(color: Color(0xFF8B949E)),
          ),
          const SizedBox(height: 28),
          Row(
            children: [
              Expanded(child: _stat('$done', s.t('دانلود موفق', 'Completed'))),
              const SizedBox(width: 12),
              Expanded(
                child: _stat(
                  fmtBytes(totalBytes),
                  s.t('حجم دانلود', 'Downloaded'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _stat(
                  '${m.tasks.length}',
                  s.t('همه فایل‌ها', 'All files'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          _storageCard(
            icon: Icons.settings_rounded,
            title: s.t('تنظیمات', 'Settings'),
            sub: s.t(
              'سرعت، گالری، اعلان، تم و…',
              'Speed, gallery, alerts, theme…',
            ),
            onTap: _openSettings,
          ),
          const SizedBox(height: 12),
          _storageCard(
            icon: Icons.face_rounded,
            title: s.t('ویرایش پروفایل', 'Edit profile'),
            sub: s.t(
              'اسم و آواتار خودت را انتخاب کن',
              'Choose your name and avatar',
            ),
            onTap: _editProfile,
          ),
          const SizedBox(height: 12),
          _storageCard(
            icon: Icons.cleaning_services_rounded,
            title: s.t('پاک کردن تاریخچه', 'Clear history'),
            sub: s.t(
              'فقط لیست دانلودها پاک می‌شود، فایل‌ها می‌مانند',
              'List only; files stay',
            ),
            onTap: () async {
              await m.clearHistory();
              if (mounted) _toast(s.t('تاریخچه پاک شد', 'History cleared'));
            },
          ),
          const SizedBox(height: 12),
          _storageCard(
            icon: Icons.system_update_rounded,
            title: s.t('بررسی آپدیت', 'Check for updates'),
            sub: 'github.com/parham-01/dowly',
            onTap: () => launchUrl(
              Uri.parse('https://github.com/parham-01/dowly/releases'),
              mode: LaunchMode.externalApplication,
            ),
          ),
          const SizedBox(height: 12),
          _storageCard(
            icon: Icons.campaign_rounded,
            title: s.t('کانال تلگرام', 'Telegram channel'),
            sub: '@parham_ste01',
            onTap: () => launchUrl(
              Uri.parse('https://t.me/parham_ste01'),
              mode: LaunchMode.externalApplication,
            ),
          ),
          const SizedBox(height: 12),
          _storageCard(
            icon: Icons.share_rounded,
            title: s.t('اشتراک‌گذاری DOWLY', 'Share DOWLY'),
            sub: s.t('لینک دانلود کپی می‌شود', 'Copies the download link'),
            onTap: () async {
              await Clipboard.setData(
                const ClipboardData(
                  text: 'https://github.com/parham-01/dowly/releases',
                ),
              );
              if (mounted) _toast(s.t('لینک کپی شد', 'Link copied'));
            },
          ),
          const SizedBox(height: 22),
          Text(
            'DOWLY v1.0.0 • parham-01',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white.withValues(alpha: 0.35)),
          ),
        ],
      ),
    );
  }

  Future<void> _editProfile() async {
    final ctrl = TextEditingController(text: s.profileName);
    var picked = s.avatar;
    await showDialog<void>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setSt) => Directionality(
          textDirection: s.isFa ? TextDirection.rtl : TextDirection.ltr,
          child: AlertDialog(
            backgroundColor: _navy,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(26),
              side: BorderSide(color: s.accent.withValues(alpha: 0.6)),
            ),
            title: Text(
              s.t('پروفایل تو', 'Your profile'),
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
              ),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: ctrl,
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    hintText: s.t('اسمت', 'Your name'),
                    hintStyle: const TextStyle(color: Colors.white38),
                  ),
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (var i = 0; i < avatarIcons.length; i++)
                      InkWell(
                        onTap: () => setSt(() => picked = i),
                        customBorder: const CircleBorder(),
                        child: Container(
                          width: 52,
                          height: 52,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: avatarColors[i % avatarColors.length],
                            ),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: picked == i
                                  ? Colors.white
                                  : Colors.transparent,
                              width: 2.5,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: avatarColors[i % avatarColors.length]
                                    .last
                                    .withValues(alpha: 0.6),
                                blurRadius: 12,
                              ),
                            ],
                          ),
                          child: Icon(
                            avatarIcons[i],
                            color: Colors.white,
                            size: 26,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c),
                child: Text(s.t('لغو', 'Cancel')),
              ),
              TextButton(
                onPressed: () async {
                  s.profileName = ctrl.text.trim().isEmpty
                      ? 'DOWLY'
                      : ctrl.text.trim();
                  s.avatar = picked;
                  await s.save();
                  if (c.mounted) Navigator.pop(c);
                  if (mounted) setState(() {});
                },
                child: Text(
                  s.t('ذخیره', 'Save'),
                  style: TextStyle(
                    color: s.accent2,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _stat(String value, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 6),
      decoration: glassDeco(s, radius: 20),
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              color: s.accent2,
              fontSize: 19,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white60, fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _bottomNav() {
    final items = [
      (Icons.home_rounded, s.t('خانه', 'Home')),
      (Icons.download_rounded, s.t('دانلودها', 'Downloads')),
      (Icons.person_outline_rounded, s.t('پروفایل', 'Profile')),
    ];
    // ترتیب مثل عکس در فارسی: پروفایل چپ، دانلودها وسط، خانه راست
    final order = s.isFa ? [2, 1, 0] : [0, 1, 2];
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: glassDeco(s, radius: 34, glow: true),
        child: Row(
          children: [
            for (final i in order)
              Expanded(
                child: InkWell(
                  onTap: () => setState(() => _tab = i),
                  borderRadius: BorderRadius.circular(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        items[i].$1,
                        size: 27,
                        color: _tab == i ? s.accent2 : const Color(0xFF8B949E),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        items[i].$2,
                        style: TextStyle(
                          color: _tab == i
                              ? Colors.white
                              : const Color(0xFF8B949E),
                          fontWeight: _tab == i
                              ? FontWeight.w800
                              : FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 6),
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 280),
                        height: 4,
                        width: _tab == i ? 56 : 0,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [s.accent2, s.accent],
                          ),
                          borderRadius: BorderRadius.circular(999),
                          boxShadow: [
                            BoxShadow(
                              color: s.accent.withValues(alpha: 0.8),
                              blurRadius: 10,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// پوشه آبی با مدار و ستاره، مثل عکس
class _EmptyArt extends StatefulWidget {
  const _EmptyArt({required this.settings});
  final Settings settings;
  @override
  State<_EmptyArt> createState() => _EmptyArtState();
}

class _EmptyArtState extends State<_EmptyArt>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 3),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.settings;
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final dy = math.sin(_c.value * math.pi) * -8;
        return SizedBox(
          height: 190,
          child: Stack(
            alignment: Alignment.center,
            children: [
              // مدار
              Transform.rotate(
                angle: -0.16,
                child: Container(
                  width: 290,
                  height: 92,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: s.accent.withValues(alpha: 0.75),
                      width: 2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: s.accent.withValues(alpha: 0.35),
                        blurRadius: 18,
                      ),
                    ],
                  ),
                ),
              ),
              Transform.translate(
                offset: Offset(0, dy),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Icon(
                      Icons.folder_rounded,
                      size: 150,
                      color: s.accent.withValues(alpha: 0.92),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: 26),
                      child: Icon(
                        Icons.arrow_downward_rounded,
                        size: 46,
                        color: Colors.white.withValues(alpha: 0.92),
                      ),
                    ),
                  ],
                ),
              ),
              Positioned(
                left: 52,
                top: 42 + dy * 0.5,
                child: Icon(
                  Icons.auto_awesome_rounded,
                  color: s.accent2,
                  size: 22,
                ),
              ),
              Positioned(
                right: 58,
                top: 30 - dy * 0.5,
                child: Icon(
                  Icons.auto_awesome_rounded,
                  color: s.accent2,
                  size: 18,
                ),
              ),
              Positioned(
                right: 76,
                bottom: 34 + dy * 0.4,
                child: Icon(
                  Icons.auto_awesome_rounded,
                  color: s.accent2,
                  size: 20,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ================= کارت دانلود =================
class TaskCard extends StatelessWidget {
  const TaskCard({
    super.key,
    required this.task,
    required this.manager,
    required this.settings,
  });
  final DTask task;
  final DownloadManager manager;
  final Settings settings;

  @override
  Widget build(BuildContext context) {
    final t = task;
    final s = settings;
    final info = detectPlatform(t.sourceUrl);
    final pct = t.progress;
    final pctText = t.status == DStatus.done
        ? '۱۰۰٪'
        : pct == null
        ? '…'
        : '${(pct * 100).toStringAsFixed(0)}٪';
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: glassDeco(
        s,
        radius: 24,
        glow: t.status == DStatus.downloading,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // حلقه درصد خفن / پیش‌نمایش
              SizedBox(
                width: 64,
                height: 64,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox(
                      width: 64,
                      height: 64,
                      child: CircularProgressIndicator(
                        value: t.status == DStatus.done
                            ? 1
                            : (t.status == DStatus.downloading ||
                                  t.status == DStatus.resolving)
                            ? pct
                            : (pct ?? 0),
                        strokeWidth: 5,
                        backgroundColor: Colors.white10,
                        valueColor: AlwaysStoppedAnimation(
                          t.status == DStatus.error
                              ? Colors.redAccent
                              : t.status == DStatus.done
                              ? const Color(0xFF3FB950)
                              : s.accent2,
                        ),
                      ),
                    ),
                    if (t.thumb.isNotEmpty && t.status == DStatus.done)
                      ClipOval(
                        child: Image.network(
                          t.thumb,
                          width: 50,
                          height: 50,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) =>
                              Icon(iconForKind(t.kind), color: s.accent2),
                        ),
                      )
                    else
                      t.status == DStatus.done
                          ? const _DoneCheck()
                          : Text(
                              pct == null
                                  ? ''
                                  : '${(pct * 100).toStringAsFixed(0)}٪',
                              style: TextStyle(
                                color: t.status == DStatus.done
                                    ? const Color(0xFF3FB950)
                                    : Colors.white,
                                fontWeight: FontWeight.w900,
                                fontSize: 14,
                              ),
                            ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        _chip(info.icon, info.label, info.color),
                        _chip(
                          iconForKind(t.kind),
                          _kindLabel(s, t.kind),
                          s.accent2,
                        ),
                        _chip(
                          Icons.circle,
                          _statusLabel(s, t),
                          _statusColor(t),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          // نوار پیشرفت گرادیانی درخشان
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: Stack(
              children: [
                Container(height: 12, color: Colors.white10),
                FractionallySizedBox(
                  widthFactor: t.status == DStatus.done ? 1 : (pct ?? 0),
                  child: Container(
                    height: 12,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [s.accent2, s.accent, const Color(0xFF1F6FEB)],
                      ),
                      borderRadius: BorderRadius.circular(999),
                      boxShadow: [
                        BoxShadow(
                          color: s.accent.withValues(alpha: 0.8),
                          blurRadius: 12,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 9),
          Row(
            children: [
              Expanded(
                child: Text(
                  _subtitle(s, t),
                  style: const TextStyle(
                    color: Color(0xFF8B949E),
                    fontSize: 12.5,
                  ),
                ),
              ),
              Text(
                pctText,
                style: TextStyle(
                  color: s.accent2,
                  fontWeight: FontWeight.w900,
                  fontSize: 15,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(children: _actions(context, t)),
          if (t.status == DStatus.done &&
              t.isComplete &&
              (t.kind == 'video' || t.kind == 'audio')) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _miniBtn(
                    Icons.play_circle_fill_rounded,
                    s.t('پخش', 'Play'),
                    () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => Directionality(
                            textDirection: s.isFa
                                ? TextDirection.rtl
                                : TextDirection.ltr,
                            child: PlayerPage(settings: s, task: t),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _miniBtn(
                    Icons.music_note_rounded,
                    s.t('تشخیص آهنگ', 'Find song'),
                    () => showSongSheet(context, s, manager, t),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _miniBtn(
                    Icons.library_music_rounded,
                    s.t('دانلود آهنگ', 'Song MP3'),
                    () async {
                      await manager.addSong(t);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            backgroundColor: _navy,
                            behavior: SnackBarBehavior.floating,
                            content: Text(
                              s.t(
                                'دانلود آهنگ شروع شد',
                                'Song download started',
                              ),
                              style: const TextStyle(color: Colors.white),
                            ),
                          ),
                        );
                      }
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _miniBtn(
                    Icons.subtitles_rounded,
                    s.t('زیرنویس', 'Subtitles'),
                    () => downloadSubtitles(context, s, manager, t),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _miniBtn(IconData icon, String label, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        decoration: glassDeco(settings, radius: 999),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: settings.accent2, size: 17),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _chip(IconData icon, String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  String _kindLabel(Settings s, String kind) => switch (kind) {
    'video' => s.t('ویدیو', 'Video'),
    'image' => s.t('عکس', 'Image'),
    'audio' => s.t('صدا', 'Audio'),
    'app' => s.t('برنامه', 'App'),
    'archive' => s.t('فشرده', 'Archive'),
    'doc' => s.t('سند', 'Document'),
    _ => s.t('فایل', 'File'),
  };

  String _statusLabel(Settings s, DTask t) => switch (t.status) {
    DStatus.downloading => s.t('در حال دانلود', 'Downloading'),
    DStatus.resolving => s.t('پیدا کردن مدیا…', 'Finding media…'),
    DStatus.paused => s.t('متوقف', 'Paused'),
    DStatus.done => s.t('تمام شد', 'Done'),
    DStatus.error => s.t('خطا', 'Error'),
    DStatus.canceled => s.t('لغو شد', 'Canceled'),
    DStatus.waiting => s.t('در صف', 'Queued'),
  };

  Color _statusColor(DTask t) => switch (t.status) {
    DStatus.downloading || DStatus.resolving => settings.accent2,
    DStatus.paused => Colors.amber,
    DStatus.done => const Color(0xFF3FB950),
    DStatus.error => Colors.redAccent,
    _ => Colors.white54,
  };

  String _subtitle(Settings s, DTask t) {
    switch (t.status) {
      case DStatus.downloading:
        final size = t.total > 0
            ? '${fmtBytes(t.received)} / ${fmtBytes(t.total)}'
            : fmtBytes(t.received);
        final eta = fmtEta(t, s);
        return '$size • ${fmtBytes(t.speed)}/s${eta.isEmpty ? '' : ' • $eta'}';
      case DStatus.resolving:
        return s.t(
          'در حال گرفتن ویدیو/عکس از لینک…',
          'Extracting media from the link…',
        );
      case DStatus.paused:
        return '${s.t('متوقف', 'Paused')} • ${fmtBytes(t.received)}${t.total > 0 ? ' / ${fmtBytes(t.total)}' : ''}';
      case DStatus.done:
        return '${s.t('تمام شد', 'Done')} • ${fmtBytes(t.received)}';
      case DStatus.error:
        return t.error.isEmpty ? s.t('خطا', 'Error') : t.error;
      case DStatus.canceled:
        return '${s.t('لغو شد', 'Canceled')} • ${fmtBytes(t.received)}';
      case DStatus.waiting:
        return t.error.isNotEmpty ? t.error : s.t('در صف دانلود…', 'Queued…');
    }
  }

  List<Widget> _actions(BuildContext context, DTask t) {
    final s = settings;
    final btns = <Widget>[];
    // دکمه توقف/ادامه بزرگ و قشنگ
    if (t.status == DStatus.downloading || t.status == DStatus.resolving) {
      btns.add(
        Expanded(
          child: _bigBtn(
            icon: Icons.pause_rounded,
            label: s.t('توقف', 'Pause'),
            colors: const [Color(0xFFD29922), Color(0xFFDB6D28)],
            onTap: () => manager.pause(t),
          ),
        ),
      );
      btns.add(const SizedBox(width: 10));
      btns.add(
        _iconBtn(
          Icons.close_rounded,
          Colors.redAccent,
          () => manager.cancel(t),
        ),
      );
    } else if (t.status == DStatus.paused ||
        t.status == DStatus.error ||
        t.status == DStatus.canceled ||
        t.status == DStatus.waiting) {
      btns.add(
        Expanded(
          child: _bigBtn(
            icon: Icons.play_arrow_rounded,
            label: t.received > 0
                ? s.t('ادامه دانلود', 'Resume')
                : s.t('شروع دانلود', 'Start'),
            colors: [s.accent2, s.accent],
            onTap: () => manager.resume(t),
          ),
        ),
      );
      btns.add(const SizedBox(width: 10));
    } else if (t.status == DStatus.done) {
      // فقط فایل کامل باز/نصب می‌شود
      btns.add(
        Expanded(
          child: _bigBtn(
            icon: t.kind == 'app'
                ? Icons.install_mobile_rounded
                : Icons.open_in_new_rounded,
            label: t.kind == 'app'
                ? s.t('نصب برنامه', 'Install app')
                : s.t('باز کردن فایل', 'Open file'),
            colors: const [Color(0xFF3FB950), Color(0xFF238636)],
            onTap: () async {
              Future<void> tryOpen() async {
                var path = t.path;
                var f = File(path);
                // اگر فایل کامل است ولی هنوز .part مانده، اول نهایی‌اش کن
                if (path.endsWith('.part') && await f.exists()) {
                  final len = await f.length();
                  if (t.total <= 0 || len >= t.total) {
                    final target = path.substring(0, path.length - 5);
                    try {
                      f = await f.rename(target);
                      path = target;
                      t.path = target;
                    } catch (_) {}
                  }
                }
                if (path.isEmpty || !await File(path).exists()) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        backgroundColor: _navy,
                        behavior: SnackBarBehavior.floating,
                        content: Text(
                          s.t(
                            'فایل پیدا نشد؛ شاید حذف یا جابه‌جا شده باشد',
                            'File not found; it may have been moved or deleted',
                          ),
                          style: const TextStyle(color: Colors.white),
                        ),
                      ),
                    );
                  }
                  return;
                }
                final r = await OpenFilex.open(
                  path,
                  type: t.kind == 'app'
                      ? 'application/vnd.android.package-archive'
                      : null,
                );
                if (r.type != ResultType.done && context.mounted) {
                  // نصب APK: اگر اندروید اجازه نصب از DOWLY را نداده،
                  // دکمه‌های نصب‌کننده نمی‌آیند؛ راهنما + تلاش دوباره نشان بده
                  final isApk = t.kind == 'app';
                  await showDialog<void>(
                    context: context,
                    builder: (c) => Directionality(
                      textDirection:
                          s.isFa ? TextDirection.rtl : TextDirection.ltr,
                      child: AlertDialog(
                        backgroundColor: _navy,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(24),
                        ),
                        title: Text(
                          isApk
                              ? s.t('نصب باز نشد', 'Installer did not open')
                              : s.t('باز نشد', 'Could not open'),
                          style: const TextStyle(color: Colors.white),
                        ),
                        content: Text(
                          isApk
                              ? s.t(
                                  'اگر دکمه‌های نصب نمی‌آیند، در تنظیمات اندروید برای DOWLY گزینه «نصب برنامه‌های ناشناس» را روشن کن، بعد دوباره بزن.',
                                  'If the install buttons do not appear, allow "Install unknown apps" for DOWLY in Android settings, then try again.',
                                )
                              : r.message,
                          style: const TextStyle(color: Colors.white70),
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(c),
                            child: Text(s.t('بستن', 'Close')),
                          ),
                          FilledButton(
                            onPressed: () {
                              Navigator.pop(c);
                              tryOpen();
                            },
                            child: Text(s.t('تلاش دوباره', 'Try again')),
                          ),
                        ],
                      ),
                    ),
                  );
                }
              }

              await tryOpen();
            },
          ),
        ),
      );
      btns.add(const SizedBox(width: 10));
      if (t.kind == 'video' || t.kind == 'image') {
        btns.add(
          _iconBtn(Icons.photo_library_rounded, s.accent2, () async {
            try {
              if (t.kind == 'video') {
                await Gal.putVideo(t.path, album: 'DOWLY');
              } else {
                await Gal.putImage(t.path, album: 'DOWLY');
              }
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    backgroundColor: _navy,
                    behavior: SnackBarBehavior.floating,
                    content: Text(
                      s.t('در گالری ذخیره شد ✅', 'Saved to gallery ✅'),
                      style: const TextStyle(color: Colors.white),
                    ),
                  ),
                );
              }
            } catch (_) {}
          }),
        );
        btns.add(const SizedBox(width: 10));
      }
    }
    btns.add(
      _iconBtn(Icons.delete_outline_rounded, Colors.redAccent, () async {
        final yes = await showDialog<bool>(
          context: context,
          builder: (c) => Directionality(
            textDirection: s.isFa ? TextDirection.rtl : TextDirection.ltr,
            child: AlertDialog(
              backgroundColor: _navy,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
              ),
              title: Text(
                s.t('حذف شود؟', 'Delete?'),
                style: const TextStyle(color: Colors.white),
              ),
              content: Text(
                s.t(
                  'فایل دانلودشده هم پاک شود؟',
                  'Delete the downloaded file too?',
                ),
                style: const TextStyle(color: Colors.white70),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(c, false),
                  child: Text(s.t('فقط از لیست', 'List only')),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(c, true),
                  child: Text(
                    s.t('فایل هم پاک شود', 'Delete file too'),
                    style: const TextStyle(color: Colors.redAccent),
                  ),
                ),
              ],
            ),
          ),
        );
        if (yes != null) manager.remove(t, deleteFile: yes);
      }),
    );
    return btns;
  }

  Widget _bigBtn({
    required IconData icon,
    required String label,
    required List<Color> colors,
    required VoidCallback onTap,
  }) {
    return Container(
      height: 50,
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: colors),
        borderRadius: BorderRadius.circular(999),
        boxShadow: [
          BoxShadow(
            color: colors.last.withValues(alpha: 0.55),
            blurRadius: 16,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: onTap,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: Colors.white, size: 24),
              const SizedBox(width: 8),
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 15.5,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _iconBtn(IconData icon, Color color, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        width: 50,
        height: 50,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          shape: BoxShape.circle,
          border: Border.all(color: color.withValues(alpha: 0.55)),
        ),
        child: Icon(icon, color: color, size: 23),
      ),
    );
  }
}

// ================= تنظیمات شیک =================
class SettingsPage extends StatelessWidget {
  const SettingsPage({
    super.key,
    required this.settings,
    required this.manager,
  });
  final Settings settings;
  final DownloadManager manager;

  @override
  Widget build(BuildContext context) {
    final s = settings;
    return AnimatedBuilder(
      animation: s,
      builder: (context, _) => Scaffold(
        body: WaveBackground(
          settings: s,
          child: SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(22, 14, 22, 6),
                  child: Row(
                    children: [
                      InkWell(
                        onTap: () => Navigator.pop(context),
                        borderRadius: BorderRadius.circular(18),
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: glassDeco(s, radius: 18, glow: true),
                          child: Icon(
                            s.isFa
                                ? Icons.arrow_forward_rounded
                                : Icons.arrow_back_rounded,
                            color: s.accent2,
                            size: 25,
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Text(
                        s.t('تنظیمات', 'Settings'),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 26,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(22, 14, 22, 30),
                    children: [
                      // ۱) محل ذخیره — اولین و اجباری
                      _section(
                        s,
                        Icons.folder_rounded,
                        s.t('محل ذخیره فایل‌ها *', 'Save location *'),
                      ),
                      Row(
                        children: [
                          Expanded(
                            child: _choiceCard(
                              s,
                              selected: s.storage == 'app',
                              icon: Icons.folder_special_rounded,
                              title: s.t('پوشه خود برنامه', 'App folder'),
                              sub: 'DOWLY',
                              onTap: () {
                                s.storage = 'app';
                                s.save();
                              },
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _choiceCard(
                              s,
                              selected: s.storage == 'phone',
                              icon: Icons.phone_android_rounded,
                              title: s.t('حافظه گوشی', 'Phone storage'),
                              sub: 'Download/DOWLY',
                              onTap: () {
                                s.storage = 'phone';
                                s.save();
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 22),
                      _section(
                        s,
                        Icons.tune_rounded,
                        s.t('دانلود', 'Downloads'),
                      ),
                      _switch(
                        s,
                        Icons.photo_library_rounded,
                        s.t('ذخیره خودکار در گالری', 'Auto-save to gallery'),
                        s.t(
                          'ویدیو و عکس مستقیم در گالری (آلبوم DOWLY)',
                          'Videos & photos go to gallery album DOWLY',
                        ),
                        s.autoGallery,
                        (v) {
                          s.autoGallery = v;
                          s.save();
                        },
                      ),
                      _switch(
                        s,
                        Icons.content_paste_rounded,
                        s.t(
                          'دانلود خودکار لینک کپی‌شده',
                          'Auto-download copied link',
                        ),
                        s.t(
                          'لینک کپی کنی، خودش شروع می‌کند',
                          'Starts by itself when you copy a link',
                        ),
                        s.autoClipboard,
                        (v) {
                          s.autoClipboard = v;
                          s.save();
                        },
                      ),
                      _switch(
                        s,
                        Icons.autorenew_rounded,
                        s.t(
                          'ادامه خودکار و اتصال مجدد',
                          'Auto-resume & reconnect',
                        ),
                        s.t(
                          'نت قطع و وصل شود، دانلود خودش ادامه پیدا می‌کند',
                          'Resumes automatically when internet returns',
                        ),
                        s.autoResume,
                        (v) {
                          s.autoResume = v;
                          s.save();
                        },
                      ),
                      _switch(
                        s,
                        Icons.wifi_rounded,
                        s.t('فقط با وای‌فای', 'Wi-Fi only'),
                        s.t(
                          'با اینترنت سیم‌کارت دانلود نمی‌کند',
                          'No downloads on mobile data',
                        ),
                        s.wifiOnly,
                        (v) {
                          s.wifiOnly = v;
                          s.save();
                        },
                      ),
                      _switch(
                        s,
                        Icons.folder_copy_rounded,
                        s.t(
                          'دسته‌بندی خودکار فایل‌ها',
                          'Auto-categorize files',
                        ),
                        s.t(
                          'ویدیو، عکس، موزیک و… هرکدام پوشه خودشان',
                          'Videos, images, music… each in its folder',
                        ),
                        s.categorize,
                        (v) {
                          s.categorize = v;
                          s.save();
                        },
                      ),
                      _switch(
                        s,
                        Icons.drive_file_rename_outline_rounded,
                        s.t('نام‌گذاری خودکار', 'Auto naming'),
                        s.t(
                          'اسم تمیز و درست برای فایل‌ها',
                          'Clean, proper file names',
                        ),
                        s.autoName,
                        (v) {
                          s.autoName = v;
                          s.save();
                        },
                      ),
                      const SizedBox(height: 22),
                      _section(s, Icons.speed_rounded, s.t('سرعت', 'Speed')),
                      _options(
                        s,
                        Icons.bolt_rounded,
                        s.t('سرعت دانلود هر فایل', 'Speed per file'),
                        s.t(
                          'اتصال هم‌زمان بیشتر = دانلود سریع‌تر',
                          'More connections = faster',
                        ),
                        [
                          (1, s.t('معمولی', 'Normal')),
                          (4, s.t('سریع', 'Fast')),
                          (8, s.t('توربو 🚀', 'Turbo 🚀')),
                        ],
                        s.connections,
                        (v) {
                          s.connections = v;
                          s.save();
                        },
                      ),
                      _options(
                        s,
                        Icons.layers_rounded,
                        s.t('تعداد دانلود هم‌زمان', 'Simultaneous downloads'),
                        '',
                        [(1, '۱'), (2, '۲'), (3, '۳'), (5, '۵')],
                        s.concurrent,
                        (v) {
                          s.concurrent = v;
                          s.save();
                        },
                      ),
                      _options(
                        s,
                        Icons.network_check_rounded,
                        s.t('محدودیت سرعت', 'Speed limit'),
                        s.t(
                          'برای وقتی نمی‌خوای نتت کامل اشغال شود',
                          'Keep some bandwidth free',
                        ),
                        [
                          (0, s.t('نامحدود', 'Unlimited')),
                          (512, '512 KB/s'),
                          (1024, '1 MB/s'),
                          (5120, '5 MB/s'),
                        ],
                        s.speedLimitKB,
                        (v) {
                          s.speedLimitKB = v;
                          s.save();
                        },
                      ),
                      _options(
                        s,
                        Icons.replay_rounded,
                        s.t('تلاش مجدد خودکار', 'Auto retries'),
                        s.t(
                          'اگر دانلود قطع شد، چند بار خودش تلاش کند',
                          'Retries after a dropped connection',
                        ),
                        [
                          (0, s.t('خاموش', 'Off')),
                          (3, '۳'),
                          (5, '۵'),
                          (10, '۱۰'),
                        ],
                        s.retries,
                        (v) {
                          s.retries = v;
                          s.save();
                        },
                      ),
                      const SizedBox(height: 22),
                      _section(
                        s,
                        Icons.notifications_rounded,
                        s.t('اعلان', 'Notifications'),
                      ),
                      _switch(
                        s,
                        Icons.notifications_active_rounded,
                        s.t('اعلان دانلود', 'Download notifications'),
                        s.t(
                          'پیشرفت و پایان دانلود در اعلان گوشی',
                          'Progress & completion alerts',
                        ),
                        s.notify,
                        (v) {
                          s.notify = v;
                          s.save();
                          if (v) {
                            AwesomeNotifications()
                                .requestPermissionToSendNotifications();
                          }
                        },
                      ),
                      _switch(
                        s,
                        Icons.vibration_rounded,
                        s.t('لرزش', 'Vibration'),
                        s.t(
                          'وقتی دانلود تمام شد گوشی بلرزد',
                          'Vibrate when a download finishes',
                        ),
                        s.vibrate,
                        (v) {
                          s.vibrate = v;
                          s.save();
                        },
                      ),
                      const SizedBox(height: 22),
                      _section(
                        s,
                        Icons.palette_rounded,
                        s.t('ظاهر و زبان', 'Appearance & language'),
                      ),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: glassDeco(s, radius: 22),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              s.t('تم رنگی', 'Color theme'),
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                                fontSize: 16,
                              ),
                            ),
                            const SizedBox(height: 14),
                            Wrap(
                              spacing: 12,
                              children: [
                                for (final (key, color) in [
                                  ('blue', const Color(0xFF238636)),
                                  ('purple', const Color(0xFF8957E5)),
                                  ('emerald', const Color(0xFF238636)),
                                  ('red', const Color(0xFFF85149)),
                                  ('gold', const Color(0xFFD29922)),
                                  ('pink', const Color(0xFFDB61A2)),
                                ])
                                  InkWell(
                                    onTap: () {
                                      s.theme = key;
                                      s.save();
                                    },
                                    customBorder: const CircleBorder(),
                                    child: Container(
                                      width: 46,
                                      height: 46,
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          colors: [
                                            color.withValues(alpha: 0.65),
                                            color,
                                          ],
                                        ),
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: s.theme == key
                                              ? Colors.white
                                              : Colors.transparent,
                                          width: 3,
                                        ),
                                        boxShadow: [
                                          BoxShadow(
                                            color: color.withValues(alpha: 0.6),
                                            blurRadius: 14,
                                          ),
                                        ],
                                      ),
                                      child: s.theme == key
                                          ? const Icon(
                                              Icons.check_rounded,
                                              color: Colors.white,
                                            )
                                          : null,
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      _options(
                        s,
                        Icons.language_rounded,
                        s.t('زبان', 'Language'),
                        '',
                        [(0, 'فارسی'), (1, 'English')],
                        s.isFa ? 0 : 1,
                        (v) {
                          s.lang = v == 0 ? 'fa' : 'en';
                          s.save();
                        },
                      ),
                      const SizedBox(height: 22),
                      _section(s, Icons.code_rounded, 'GitHub'),
                      _GithubTokenField(settings: s),
                      const SizedBox(height: 26),
                      Text(
                        'DOWLY v1.0.0',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.35),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _section(Settings s, IconData icon, String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Icon(icon, color: s.accent2, size: 21),
          const SizedBox(width: 9),
          Text(
            title,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    );
  }

  Widget _choiceCard(
    Settings s, {
    required bool selected,
    required IconData icon,
    required String title,
    required String sub,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(22),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: selected
              ? LinearGradient(
                  colors: [
                    s.accent.withValues(alpha: 0.85),
                    s.accent2.withValues(alpha: 0.55),
                  ],
                )
              : null,
          color: selected ? null : _glass.withValues(alpha: 0.72),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: selected
                ? Colors.white.withValues(alpha: 0.85)
                : s.accent.withValues(alpha: 0.4),
            width: selected ? 2 : 1.2,
          ),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: s.accent.withValues(alpha: 0.55),
                    blurRadius: 20,
                  ),
                ]
              : null,
        ),
        child: Column(
          children: [
            Icon(icon, color: Colors.white, size: 34),
            const SizedBox(height: 10),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
                fontSize: 15.5,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              sub,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70, fontSize: 12),
            ),
            const SizedBox(height: 8),
            Icon(
              selected
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked_rounded,
              color: Colors.white,
              size: 22,
            ),
          ],
        ),
      ),
    );
  }

  Widget _switch(
    Settings s,
    IconData icon,
    String title,
    String sub,
    bool value,
    ValueChanged<bool> onChanged,
  ) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: glassDeco(s, radius: 22),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: s.accent.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: s.accent2, size: 23),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 15.5,
                  ),
                ),
                if (sub.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    sub,
                    style: const TextStyle(
                      color: Colors.white54,
                      fontSize: 12.5,
                    ),
                  ),
                ],
              ],
            ),
          ),
          Switch(
            value: value,
            onChanged: onChanged,
            activeThumbColor: Colors.white,
            activeTrackColor: s.accent,
            inactiveThumbColor: Colors.white54,
            inactiveTrackColor: Colors.white12,
          ),
        ],
      ),
    );
  }

  Widget _options(
    Settings s,
    IconData icon,
    String title,
    String sub,
    List<(int, String)> options,
    int value,
    ValueChanged<int> onChanged,
  ) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: glassDeco(s, radius: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: s.accent.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, color: s.accent2, size: 23),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 15.5,
                      ),
                    ),
                    if (sub.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        sub,
                        style: const TextStyle(
                          color: Colors.white54,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 9,
            runSpacing: 9,
            children: [
              for (final (v, label) in options)
                InkWell(
                  onTap: () => onChanged(v),
                  borderRadius: BorderRadius.circular(999),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      gradient: value == v
                          ? LinearGradient(colors: [s.accent2, s.accent])
                          : null,
                      color: value == v
                          ? null
                          : Colors.white.withValues(alpha: 0.06),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: value == v
                            ? Colors.transparent
                            : s.accent.withValues(alpha: 0.4),
                      ),
                      boxShadow: value == v
                          ? [
                              BoxShadow(
                                color: s.accent.withValues(alpha: 0.5),
                                blurRadius: 14,
                              ),
                            ]
                          : null,
                    ),
                    child: Text(
                      label,
                      style: TextStyle(
                        color: value == v ? Colors.white : Colors.white70,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// فیلد توکن گیت‌هاب برای ریپو/ریلیز خصوصی یا پیش‌نویس (draft)
class _GithubTokenField extends StatefulWidget {
  const _GithubTokenField({required this.settings});
  final Settings settings;
  @override
  State<_GithubTokenField> createState() => _GithubTokenFieldState();
}

class _GithubTokenFieldState extends State<_GithubTokenField> {
  late final TextEditingController _c = TextEditingController(
    text: widget.settings.githubToken,
  );
  bool _show = false;

  @override
  Widget build(BuildContext context) {
    final s = widget.settings;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: glassDeco(s, radius: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            s.t('توکن گیت‌هاب (اختیاری)', 'GitHub token (optional)'),
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w800,
              fontSize: 15.5,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            s.t(
              'فقط برای دانلود از ریپو خصوصی یا ریلیز پیش‌نویس (draft / untagged) لازم است؛ لینک‌های عمومی بدون توکن کار می‌کنند.',
              'Only needed for private repos or draft (untagged) releases; public links work without it.',
            ),
            style: const TextStyle(color: Colors.white54, fontSize: 12.5),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _c,
            obscureText: !_show,
            textDirection: TextDirection.ltr,
            style: const TextStyle(color: Colors.white, fontSize: 13),
            decoration: InputDecoration(
              hintText: 'ghp_…',
              hintStyle: const TextStyle(color: Colors.white30),
              filled: true,
              fillColor: Colors.black26,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
              suffixIcon: IconButton(
                icon: Icon(
                  _show
                      ? Icons.visibility_off_rounded
                      : Icons.visibility_rounded,
                  color: s.accent2,
                ),
                onPressed: () => setState(() => _show = !_show),
              ),
            ),
            onChanged: (v) {
              s.githubToken = v.trim();
              s.save();
            },
          ),
        ],
      ),
    );
  }
}

// ================= پروفایل / راهنما / پخش / آهنگ / زیرنویس =================
const avatarIcons = <IconData>[
  Icons.rocket_launch_rounded,
  Icons.bolt_rounded,
  Icons.headphones_rounded,
  Icons.movie_rounded,
  Icons.sports_esports_rounded,
  Icons.auto_awesome_rounded,
  Icons.nightlight_round,
  Icons.local_fire_department_rounded,
];
const avatarColors = <List<Color>>[
  [Color(0xFF2F81F7), Color(0xFF1F6FEB)],
  [Color(0xFFE3B341), Color(0xFFDB6D28)],
  [Color(0xFFBC8CFF), Color(0xFF8957E5)],
  [Color(0xFF3FB950), Color(0xFF238636)],
  [Color(0xFFFF7A9E), Color(0xFFF85149)],
  [Color(0xFFBC8CFF), Color(0xFF651FFF)],
  [Color(0xFF82B1FF), Color(0xFF2962FF)],
  [Color(0xFFFFAB40), Color(0xFFFF3D00)],
];

/// تیک تمام‌شدن: حلقه نورانی + دیسک گرادیانی + تیک متحرک + برق
class _DoneCheck extends StatefulWidget {
  const _DoneCheck();
  @override
  State<_DoneCheck> createState() => _DoneCheckState();
}

class _DoneCheckState extends State<_DoneCheck>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..forward();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (_, __) {
        final v = Curves.easeOutBack.transform(_c.value.clamp(0.0, 1.0));
        return Transform.scale(
          scale: 0.55 + 0.45 * v,
          child: Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const SweepGradient(
                colors: [
                  Color(0xFF56D364),
                  Color(0xFF79C0FF),
                  Color(0xFF238636),
                  Color(0xFF56D364),
                ],
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF3FB950).withValues(alpha: 0.85),
                  blurRadius: 20,
                  spreadRadius: 2,
                ),
                BoxShadow(
                  color: const Color(0xFF79C0FF).withValues(alpha: 0.35),
                  blurRadius: 28,
                  spreadRadius: 4,
                ),
              ],
            ),
            padding: const EdgeInsets.all(3),
            child: Container(
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  center: Alignment(-0.4, -0.5),
                  radius: 1.1,
                  colors: [Color(0xFFB9FFD9), Color(0xFF3FB950), Color(0xFF00A152)],
                  stops: [0, 0.55, 1],
                ),
              ),
              child: CustomPaint(painter: _CheckPainter(_c.value)),
            ),
          ),
        );
      },
    );
  }
}

class _CheckPainter extends CustomPainter {
  _CheckPainter(this.v);
  final double v;
  @override
  void paint(Canvas canvas, Size size) {
    // برق‌های دور تیک
    final spark = Paint()..color = Colors.white.withValues(alpha: 0.9 * v);
    for (final o in const [
      Offset(0.16, 0.20),
      Offset(0.86, 0.26),
      Offset(0.78, 0.84),
    ]) {
      canvas.drawCircle(
        Offset(size.width * o.dx, size.height * o.dy),
        1.8 * v,
        spark,
      );
    }
    final path = Path()
      ..moveTo(size.width * 0.27, size.height * 0.54)
      ..lineTo(size.width * 0.44, size.height * 0.71)
      ..lineTo(size.width * 0.75, size.height * 0.33);
    final metric = path.computeMetrics().first;
    final shown = metric.extractPath(0, metric.length * v.clamp(0.0, 1.0));
    // سایه نرم زیر تیک
    canvas.drawPath(
      shown.shift(const Offset(0, 1.6)),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.25)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawPath(
      shown,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_CheckPainter old) => old.v != v;
}

class HelpPage extends StatelessWidget {
  const HelpPage({super.key, required this.settings});
  final Settings settings;
  @override
  Widget build(BuildContext context) {
    final s = settings;
    final items = <(IconData, String, String)>[
      (
        Icons.link_rounded,
        s.t('هر لینکی بده', 'Paste any link'),
        s.t(
          'اینستاگرام، یوتیوب، تیک‌تاک، تلگرام، ایکس، گیت‌هاب یا لینک مستقیم؛ DOWLY خودش پلتفرم و نوع فایل را تشخیص می‌دهد و ویدیو یا عکس واقعی را از داخل پست می‌گیرد.',
          'Instagram, YouTube, TikTok, Telegram, X, GitHub or a direct link. DOWLY detects the platform and extracts the real media.',
        ),
      ),
      (
        Icons.bolt_rounded,
        s.t('دانلود سریع و قابل ادامه', 'Fast, resumable'),
        s.t(
          'دانلود چندبخشی، توقف و ادامه، اتصال مجدد خودکار وقتی اینترنت قطع و وصل می‌شود و فایل ناقص هیچ‌وقت نهایی نمی‌شود.',
          'Multi-connection downloads with pause, resume and auto-reconnect. Incomplete files are never finalized.',
        ),
      ),
      (
        Icons.play_circle_fill_rounded,
        s.t('پخش داخل برنامه', 'In-app playback'),
        s.t(
          'فیلم و آهنگ دانلودشده را همان داخل DOWLY ببین و گوش کن؛ دکمه پخش روی هر فایل تمام‌شده است.',
          'Watch and listen inside DOWLY with the Play button on finished files.',
        ),
      ),
      (
        Icons.music_note_rounded,
        s.t('تشخیص و دانلود آهنگ', 'Find and download songs'),
        s.t(
          'روی ویدیوها دکمه تشخیص آهنگ، آهنگ پست را پیدا می‌کند و با دانلود آهنگ، صدای آن جدا دانلود می‌شود.',
          'Find song identifies the track in a post; Song MP3 downloads its audio.',
        ),
      ),
      (
        Icons.subtitles_rounded,
        s.t('زیرنویس', 'Subtitles'),
        s.t(
          'برای ویدیوهای یوتیوب و لینک‌های دارای زیرنویس، فایل زیرنویس جدا دانلود می‌شود.',
          'Download subtitle files for YouTube and supported links.',
        ),
      ),
      (
        Icons.photo_library_rounded,
        s.t('ذخیره در گالری', 'Save to gallery'),
        s.t(
          'با ذخیره خودکار در گالری، عکس و ویدیو مستقیم در آلبوم DOWLY گوشی می‌نشیند.',
          'Auto-save puts photos and videos into the DOWLY gallery album.',
        ),
      ),
      (
        Icons.install_mobile_rounded,
        s.t('نصب برنامه‌ها', 'Install apps'),
        s.t(
          'فایل APK دانلودشده با دکمه نصب برنامه مستقیم نصب می‌شود؛ اگر اندروید اجازه خواست، یک بار اجازه نصب از DOWLY را بده.',
          'Downloaded APKs install with the Install button; allow installs from DOWLY once if Android asks.',
        ),
      ),
      (
        Icons.tune_rounded,
        s.t('تنظیمات کامل', 'Full settings'),
        s.t(
          'محل ذخیره، سرعت، تعداد دانلود هم‌زمان، فقط وای‌فای، محدودیت سرعت، تم رنگی و زبان از تنظیمات قابل تغییر است.',
          'Storage, speed, concurrency, Wi-Fi only, speed limit, theme and language live in Settings.',
        ),
      ),
    ];
    return Scaffold(
      body: WaveBackground(
        settings: s,
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(22, 14, 22, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    InkWell(
                      onTap: () => Navigator.pop(context),
                      borderRadius: BorderRadius.circular(18),
                      child: Container(
                        padding: const EdgeInsets.all(13),
                        decoration: glassDeco(s, radius: 18, glow: true),
                        child: Icon(
                          Icons.arrow_back_rounded,
                          color: s.accent2,
                          size: 27,
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Text(
                      s.t('راهنمای DOWLY', 'DOWLY Guide'),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 25,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                Container(
                  padding: const EdgeInsets.all(22),
                  decoration: glassDeco(s, radius: 28, glow: true),
                  child: Column(
                    children: [
                      Container(
                        width: 76,
                        height: 76,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [s.accent2, s.accent],
                          ),
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: s.accent.withValues(alpha: 0.65),
                              blurRadius: 28,
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.download_rounded,
                          color: Colors.white,
                          size: 40,
                        ),
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        'DOWLY',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 28,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 2,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        s.t(
                          'دانلودر سریع همه پلتفرم‌ها؛ لینک را بده، فایل را بگیر.',
                          'The fast downloader for every platform.',
                        ),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Color(0xFF8B949E),
                          height: 1.7,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                for (final it in items) ...[
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: glassDeco(s, radius: 24),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [s.accent2, s.accent],
                            ),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Icon(it.$1, color: Colors.white, size: 24),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                it.$2,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 16.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 5),
                              Text(
                                it.$3,
                                style: const TextStyle(
                                  color: Color(0xFF8B949E),
                                  height: 1.7,
                                  fontSize: 13.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// پخش فیلم و آهنگ داخل خود برنامه
class PlayerPage extends StatefulWidget {
  const PlayerPage({super.key, required this.settings, required this.task});
  final Settings settings;
  final DTask task;
  @override
  State<PlayerPage> createState() => _PlayerPageState();
}

class _PlayerPageState extends State<PlayerPage> {
  late final VideoPlayerController _vc;
  bool _ready = false;
  @override
  void initState() {
    super.initState();
    _vc = VideoPlayerController.file(File(widget.task.path));
    _vc
        .initialize()
        .then((_) {
          if (!mounted) return;
          setState(() => _ready = true);
          _vc.play();
        })
        .catchError((_) {});
    _vc.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _vc.dispose();
    super.dispose();
  }

  String _fmt(Duration d) =>
      '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final s = widget.settings;
    final t = widget.task;
    final v = _vc.value;
    return Scaffold(
      body: WaveBackground(
        settings: s,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    InkWell(
                      onTap: () => Navigator.pop(context),
                      borderRadius: BorderRadius.circular(18),
                      child: Container(
                        padding: const EdgeInsets.all(13),
                        decoration: glassDeco(s, radius: 18, glow: true),
                        child: Icon(
                          Icons.arrow_back_rounded,
                          color: s.accent2,
                          size: 27,
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        t.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                Expanded(
                  child: Container(
                    decoration: glassDeco(s, radius: 28, glow: true),
                    clipBehavior: Clip.antiAlias,
                    child: !_ready
                        ? Center(
                            child: CircularProgressIndicator(color: s.accent2),
                          )
                        : t.kind == 'audio'
                        ? Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 130,
                                  height: 130,
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: [s.accent2, s.accent],
                                    ),
                                    shape: BoxShape.circle,
                                    boxShadow: [
                                      BoxShadow(
                                        color: s.accent.withValues(alpha: 0.65),
                                        blurRadius: 36,
                                      ),
                                    ],
                                  ),
                                  child: const Icon(
                                    Icons.music_note_rounded,
                                    color: Colors.white,
                                    size: 64,
                                  ),
                                ),
                                const SizedBox(height: 18),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 24,
                                  ),
                                  child: Text(
                                    t.name,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          )
                        : Center(
                            child: AspectRatio(
                              aspectRatio: v.aspectRatio == 0
                                  ? 16 / 9
                                  : v.aspectRatio,
                              child: VideoPlayer(_vc),
                            ),
                          ),
                  ),
                ),
                const SizedBox(height: 18),
                if (_ready) ...[
                  SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      activeTrackColor: s.accent2,
                      inactiveTrackColor: Colors.white12,
                      thumbColor: Colors.white,
                      overlayColor: s.accent.withValues(alpha: 0.25),
                    ),
                    child: Slider(
                      value: v.duration.inMilliseconds == 0
                          ? 0
                          : (v.position.inMilliseconds /
                                    v.duration.inMilliseconds)
                                .clamp(0.0, 1.0),
                      onChanged: (x) => _vc.seekTo(
                        Duration(
                          milliseconds: (x * v.duration.inMilliseconds).round(),
                        ),
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      Text(
                        _fmt(v.position),
                        style: const TextStyle(color: Colors.white70),
                      ),
                      const Spacer(),
                      Text(
                        _fmt(v.duration),
                        style: const TextStyle(color: Colors.white70),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton(
                        iconSize: 34,
                        color: Colors.white,
                        icon: const Icon(Icons.replay_10_rounded),
                        onPressed: () => _vc.seekTo(
                          v.position - const Duration(seconds: 10),
                        ),
                      ),
                      const SizedBox(width: 14),
                      InkWell(
                        onTap: () => v.isPlaying ? _vc.pause() : _vc.play(),
                        customBorder: const CircleBorder(),
                        child: Container(
                          width: 74,
                          height: 74,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [s.accent2, s.accent],
                            ),
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: s.accent.withValues(alpha: 0.7),
                                blurRadius: 26,
                              ),
                            ],
                          ),
                          child: Icon(
                            v.isPlaying
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                            color: Colors.white,
                            size: 40,
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      IconButton(
                        iconSize: 34,
                        color: Colors.white,
                        icon: const Icon(Icons.forward_10_rounded),
                        onPressed: () => _vc.seekTo(
                          v.position + const Duration(seconds: 10),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// حدس اسم آهنگ از اسم فایل/عنوان پست
String songGuess(DTask t) {
  var name = t.name
      .replaceAll(
        RegExp(r'\.(mp4|mkv|webm|mp3|m4a|mov|jpg|png)$', caseSensitive: false),
        '',
      )
      .replaceAll(
        RegExp(
          r'^(instagram|youtube|tiktok|telegram|x|facebook|aparat)_?\d*$',
          caseSensitive: false,
        ),
        '',
      )
      .replaceAll('_', ' ')
      .trim();
  name = name.replaceAll(RegExp(r'\s+'), ' ');
  return name;
}

Future<void> showSongSheet(
  BuildContext context,
  Settings s,
  DownloadManager manager,
  DTask t,
) async {
  final guess = songGuess(t);
  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: _navy,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (c) => Directionality(
      textDirection: s.isFa ? TextDirection.rtl : TextDirection.ltr,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 18, 22, 30),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: [s.accent2, s.accent]),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Icon(
                    Icons.music_note_rounded,
                    color: Colors.white,
                    size: 26,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    s.t('تشخیص آهنگ', 'Find song'),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              guess.isEmpty
                  ? s.t(
                      'از اسم این فایل اسم آهنگ درنمی‌آید؛ با شازم صدای ویدیو را اسکن کن یا آهنگ را از روی لینک پست دانلود کن.',
                      'No title in the file name. Scan the audio with Shazam, or download the song from the post link.',
                    )
                  : '${s.t('آهنگ احتمالی این پست', 'Likely song')}: $guess',
              style: const TextStyle(color: Color(0xFF8B949E), height: 1.7),
            ),
            const SizedBox(height: 18),
            _sheetBtn(
              s,
              Icons.library_music_rounded,
              s.t('دانلود همین آهنگ', 'Download this song'),
              () async {
                Navigator.pop(c);
                await manager.addSong(t);
              },
            ),
            const SizedBox(height: 10),
            _sheetBtn(
              s,
              Icons.graphic_eq_rounded,
              s.t('اسکن صدا با شازم', 'Scan audio with Shazam'),
              () {
                launchUrl(
                  Uri.parse('https://www.shazam.com'),
                  mode: LaunchMode.externalApplication,
                );
              },
            ),
            const SizedBox(height: 10),
            _sheetBtn(
              s,
              Icons.search_rounded,
              s.t('جست‌وجو در یوتیوب و اسپاتیفای', 'Search YouTube / Spotify'),
              () {
                final q = Uri.encodeQueryComponent(
                  guess.isEmpty ? t.name : guess,
                );
                launchUrl(
                  Uri.parse('https://www.youtube.com/results?search_query=$q'),
                  mode: LaunchMode.externalApplication,
                );
              },
            ),
          ],
        ),
      ),
    ),
  );
}

Widget _sheetBtn(Settings s, IconData icon, String label, VoidCallback onTap) {
  return InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(999),
    child: Container(
      padding: const EdgeInsets.symmetric(vertical: 15),
      decoration: glassDeco(s, radius: 999, glow: true),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: s.accent2, size: 21),
          const SizedBox(width: 9),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    ),
  );
}

/// دانلود زیرنویس: یوتیوب از کپشن‌ها، بقیه از فایل هم‌نام کنار لینک
Future<void> downloadSubtitles(
  BuildContext context,
  Settings s,
  DownloadManager manager,
  DTask t,
) async {
  void toast(String msg) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: _navy,
        behavior: SnackBarBehavior.floating,
        content: Text(msg, style: const TextStyle(color: Colors.white)),
      ),
    );
  }

  final id = yt.VideoId.parseVideoId(t.sourceUrl);
  if (id != null) {
    toast(s.t('در حال گرفتن زیرنویس…', 'Fetching subtitles…'));
    final explode = yt.YoutubeExplode();
    try {
      final manifest = await explode.videos.closedCaptions
          .getManifest(id)
          .timeout(const Duration(seconds: 30));
      if (manifest.tracks.isEmpty) {
        toast(s.t('این ویدیو زیرنویس ندارد', 'This video has no subtitles'));
        return;
      }
      final track = manifest.tracks.firstWhere(
        (x) => x.language.code.startsWith('fa'),
        orElse: () => manifest.tracks.firstWhere(
          (x) => x.language.code.startsWith('en'),
          orElse: () => manifest.tracks.first,
        ),
      );
      final caption = await explode.videos.closedCaptions.get(track);
      final buf = StringBuffer();
      var i = 1;
      for (final cap in caption.captions) {
        String ts(Duration d) =>
            '${d.inHours.toString().padLeft(2, '0')}:${(d.inMinutes % 60).toString().padLeft(2, '0')}:${(d.inSeconds % 60).toString().padLeft(2, '0')},${(d.inMilliseconds % 1000).toString().padLeft(3, '0')}';
        buf.writeln(i++);
        buf.writeln('${ts(cap.offset)} --> ${ts(cap.offset + cap.duration)}');
        buf.writeln(cap.text);
        buf.writeln();
      }
      final dir = await manager.baseDir();
      final base = t.name.replaceAll(RegExp(r'\.[^.]+$'), '');
      final file = File('${dir.path}/$base.${track.language.code}.srt');
      await file.writeAsString(buf.toString());
      toast(
        '${s.t('زیرنویس دانلود شد', 'Subtitles downloaded')}: ${file.path.split('/').last}',
      );
    } catch (_) {
      toast(s.t('زیرنویس گرفته نشد', 'Could not fetch subtitles'));
    } finally {
      explode.close();
    }
    return;
  }
  // لینک مستقیم: فایل زیرنویس هم‌نام کنار ویدیو
  final url = t.url;
  if (RegExp(
    r'\.(mp4|mkv|webm|mov)(\?|$)',
    caseSensitive: false,
  ).hasMatch(url)) {
    final sub = url.replaceAll(
      RegExp(r'\.(mp4|mkv|webm|mov)', caseSensitive: false),
      '.srt',
    );
    await manager.add(sub);
    toast(
      s.t(
        'دانلود زیرنویس شروع شد؛ اگر فایل نباشد خطا می‌دهد',
        'Subtitle download started',
      ),
    );
    return;
  }
  toast(
    s.t(
      'برای این لینک زیرنویس آماده نیست؛ زیرنویس یوتیوب و لینک مستقیم پشتیبانی می‌شود',
      'Subtitles are supported for YouTube and direct links',
    ),
  );
}

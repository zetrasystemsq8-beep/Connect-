// lib/features/businesses/businesses_core.dart
// CONNECT Batch 8: shared foundation (theme adapter, models, repository, widgets).

import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'businesses_polish.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

// ───────────────────────── THEME ADAPTER ─────────────────────────
// If CONNECT already exposes theme tokens, change ONLY the values in this class.
class BizTheme {
  static const Color primary = Color(0xFF008751);
  static const Color primaryDark = Color(0xFF00623B);
  static const Color background = Color(0xFFF7F9F8);
  static const Color surface = Color(0xFFE8F5EE);
  static const Color card = Colors.white;
  static const Color ink = Color(0xFF14231C);
  static const Color muted = Color(0xFF5E6F66);
  static const Color line = Color(0xFFD9E5DE);
  static const Color warning = Color(0xFFB26A00);
  static const Color danger = Color(0xFFB3261E);
  static const Color gold = Color(0xFFB8860B);

  static const double radius = 16;
  static const double pad = 16;

  static const LinearGradient hero = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [primaryDark, primary],
  );
  static const List<BoxShadow> shadow = [
    BoxShadow(color: Color(0x12000000), blurRadius: 16, offset: Offset(0, 6)),
  ];

  static const TextStyle h1 = TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: ink, height: 1.2);
  static const TextStyle h2 = TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700, color: ink, height: 1.25);
  static const TextStyle body = TextStyle(fontSize: 14, color: ink, height: 1.4);
  static const TextStyle small = TextStyle(fontSize: 12.5, color: muted, height: 1.35);
  static const TextStyle label = TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: ink);

  static InputDecoration input(String label, {String? hint, IconData? icon, String? helper}) {
    OutlineInputBorder b(Color c, [double w = 1]) =>
        OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: c, width: w));
    return InputDecoration(
      labelText: label,
      hintText: hint,
      helperText: helper,
      helperMaxLines: 3,
      prefixIcon: icon == null ? null : Icon(icon, size: 20, color: muted),
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: b(line),
      enabledBorder: b(line),
      disabledBorder: b(line),
      focusedBorder: b(primary, 1.6),
      errorBorder: b(danger),
      focusedErrorBorder: b(danger, 1.6),
    );
  }
}

PreferredSizeWidget bizAppBar(String title, {List<Widget>? actions, PreferredSizeWidget? bottom}) => AppBar(
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18, color: BizTheme.ink)),
      backgroundColor: BizTheme.background,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0.5,
      foregroundColor: BizTheme.ink,
      actions: actions,
      bottom: bottom,
    );

ButtonStyle bizFilled({Color? color}) => FilledButton.styleFrom(
      backgroundColor: color ?? BizTheme.primary,
      foregroundColor: Colors.white,
      minimumSize: const Size(0, 48),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
    );

ButtonStyle bizOutlined({Color? color, double height = 46}) => OutlinedButton.styleFrom(
      foregroundColor: color ?? BizTheme.primaryDark,
      minimumSize: Size(0, height),
      side: BorderSide(color: color ?? BizTheme.primary),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
    );

// ───────────────────────── HELPERS ─────────────────────────

class BizException implements Exception {
  BizException(this.message);
  final String message;
  @override
  String toString() => message;
}

String friendlyError(Object e) {
  if (e is BizException) return e.message;
  if (e is PostgrestException) {
    final m = e.message.trim();
    if (m.isNotEmpty) return m;
  }
  if (e is StorageException) {
    final m = e.message.trim();
    if (m.isNotEmpty) return m;
  }
  if (e is FunctionException) {
    final d = e.details;
    if (d is Map && d['error'] != null) return d['error'].toString();
    return 'The server could not complete that request.';
  }
  final s = e.toString();
  if (s.contains('SocketException') || s.contains('ClientException') || s.contains('Failed host lookup')) {
    return 'No internet connection. Check your network and try again.';
  }
  return 'Something went wrong. Please try again.';
}

// JSON helpers (public so every Batch 8 file shares them)
String jStr(dynamic v, [String d = '']) => v == null ? d : v.toString();
bool jBool(dynamic v) => v == true;
num? jNum(dynamic v) => v == null ? null : (v is num ? v : num.tryParse(v.toString()));
int jInt(dynamic v, [int d = 0]) => jNum(v)?.toInt() ?? d;
DateTime? jDate(dynamic v) => v == null ? null : DateTime.tryParse(v.toString())?.toLocal();
List<dynamic> jList(dynamic v) => v is List ? v : const [];
Map<String, dynamic> jMap(dynamic v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};

String formatNaira(num v) {
  final neg = v < 0;
  final abs = v.abs();
  final whole = abs == abs.roundToDouble();
  final s = whole ? abs.round().toString() : abs.toStringAsFixed(2);
  final parts = s.split('.');
  final ip = parts[0];
  final buf = StringBuffer();
  for (var i = 0; i < ip.length; i++) {
    if (i > 0 && (ip.length - i) % 3 == 0) buf.write(',');
    buf.write(ip[i]);
  }
  final dec = parts.length > 1 ? '.${parts[1]}' : '';
  return '${neg ? '-' : ''}₦$buf$dec';
}

String formatCount(num v) {
  final s = v.round().toString();
  final buf = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) buf.write(',');
    buf.write(s[i]);
  }
  return buf.toString();
}

String formatDate(DateTime? d) {
  if (d == null) return '';
  const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return '${d.day} ${m[d.month - 1]} ${d.year}';
}

String statusLabel(String s) {
  switch (s) {
    case 'submitted':
      return 'In review';
    case 'none':
      return 'Not verified';
    case '':
      return '';
  }
  final t = s.replaceAll('_', ' ');
  return t[0].toUpperCase() + t.substring(1);
}

Color statusColor(String s) {
  switch (s) {
    case 'approved':
    case 'active':
    case 'confirmed':
    case 'resolved':
      return BizTheme.primary;
    case 'pending':
    case 'submitted':
    case 'paused':
    case 'recorded':
      return BizTheme.warning;
    case 'rejected':
    case 'suspended':
    case 'revoked':
    case 'voided':
      return BizTheme.danger;
    default:
      return BizTheme.muted;
  }
}

void bizSnack(BuildContext context, String message, {bool error = false}) {
  final m = ScaffoldMessenger.of(context);
  m.hideCurrentSnackBar();
  m.showSnackBar(SnackBar(
    content: Text(message),
    backgroundColor: error ? BizTheme.danger : BizTheme.primaryDark,
    behavior: SnackBarBehavior.floating,
    duration: Duration(seconds: error ? 4 : 2),
  ));
}

/// Runs [action], shows [ok] on success or a friendly error on failure. Returns true on success.
Future<bool> bizRun(BuildContext context, Future<void> Function() action, {String? ok}) async {
  try {
    await action();
    if (ok != null && context.mounted) bizSnack(context, ok);
    return true;
  } catch (e) {
    if (context.mounted) bizSnack(context, friendlyError(e), error: true);
    return false;
  }
}

Future<T?> bizPush<T>(BuildContext context, Widget page) =>
    Navigator.of(context).push<T>(bizFadeRoute<T>(page));

Future<bool> _launch(Uri uri) async {
  try {
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}

Future<bool> bizCall(String phone) => _launch(Uri(scheme: 'tel', path: phone.replaceAll(' ', '')));

Future<bool> bizWhatsApp(String phone, {String? text}) {
  var d = phone.replaceAll(RegExp(r'[^0-9]'), '');
  if (d.startsWith('0') && d.length == 11) d = '234${d.substring(1)}';
  return _launch(Uri.https('wa.me', '/$d', text == null ? null : {'text': text}));
}

Future<bool> bizEmail(String email, {String? subject}) =>
    _launch(Uri(scheme: 'mailto', path: email, queryParameters: subject == null ? null : {'subject': subject}));

Future<bool> bizOpenUrl(String url) {
  final u = Uri.tryParse(url.trim());
  if (u == null || u.scheme != 'https') return Future.value(false);
  return _launch(u);
}

/// Compressed image picker (maxWidth 1080, quality 70) for public business/ad/item photos.
Future<XFile?> pickBizImage({ImageSource source = ImageSource.gallery}) =>
    ImagePicker().pickImage(source: source, maxWidth: 1080, imageQuality: 70);

class BizFile {
  const BizFile({required this.name, required this.bytes, required this.ext});
  final String name;
  final Uint8List bytes;
  final String ext;
}

/// Picks verification evidence: camera, gallery (compressed) or a PDF/file.
Future<BizFile?> pickEvidence(BuildContext context) async {
  final choice = await showModalBottomSheet<String>(
    context: context,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (c) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const SizedBox(height: 8),
        ListTile(
          leading: const Icon(Icons.photo_camera_outlined, color: BizTheme.primary),
          title: const Text('Take a photo'),
          onTap: () => Navigator.pop(c, 'camera'),
        ),
        ListTile(
          leading: const Icon(Icons.photo_library_outlined, color: BizTheme.primary),
          title: const Text('Choose from gallery'),
          onTap: () => Navigator.pop(c, 'gallery'),
        ),
        ListTile(
          leading: const Icon(Icons.picture_as_pdf_outlined, color: BizTheme.primary),
          title: const Text('Choose a PDF or file'),
          onTap: () => Navigator.pop(c, 'file'),
        ),
        const SizedBox(height: 8),
      ]),
    ),
  );
  if (choice == null) return null;
  if (choice == 'file') {
    final r = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png', 'webp'],
      withData: true,
    );
    if (r == null || r.files.isEmpty) return null;
    final f = r.files.first;
    final bytes = f.bytes;
    if (bytes == null) throw BizException('Could not read that file.');
    var ext = (f.extension ?? '').toLowerCase();
    if (ext == 'jpeg') ext = 'jpg';
    return BizFile(name: f.name, bytes: bytes, ext: ext);
  }
  final x = await ImagePicker().pickImage(
    source: choice == 'camera' ? ImageSource.camera : ImageSource.gallery,
    maxWidth: 1600,
    imageQuality: 80,
  );
  if (x == null) return null;
  final n = x.name.toLowerCase();
  final ext = n.endsWith('.png') ? 'png' : (n.endsWith('.webp') ? 'webp' : 'jpg');
  return BizFile(name: x.name, bytes: await x.readAsBytes(), ext: ext);
}

IconData bizCategoryIcon(String name) {
  final n = name.toLowerCase();
  if (n.contains('food') || n.contains('drink')) return Icons.restaurant_rounded;
  if (n.contains('fashion') || n.contains('cloth')) return Icons.checkroom_rounded;
  if (n.contains('beauty') || n.contains('care')) return Icons.spa_rounded;
  if (n.contains('tech') || n.contains('gadget')) return Icons.devices_rounded;
  if (n.contains('print') || n.contains('station')) return Icons.print_rounded;
  if (n.contains('tutor') || n.contains('educ')) return Icons.school_rounded;
  if (n.contains('accommod') || n.contains('hostel') || n.contains('apartment')) return Icons.apartment_rounded;
  if (n.contains('service')) return Icons.handyman_rounded;
  return Icons.category_rounded;
}

// ───────────────────────── SKELETON LOADING ─────────────────────────

/// Light shimmer used for skeleton screens (one controller, no dependencies).
class BizShimmer extends StatefulWidget {
  const BizShimmer({super.key, required this.child});
  final Widget child;
  @override
  State<BizShimmer> createState() => _BizShimmerState();
}

class _BizShimmerState extends State<BizShimmer> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1300))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        child: widget.child,
        builder: (context, child) => ShaderMask(
          blendMode: BlendMode.srcATop,
          shaderCallback: (rect) => LinearGradient(
            begin: Alignment(-1.6 + 3.2 * _c.value, 0),
            end: Alignment(-0.6 + 3.2 * _c.value, 0),
            colors: const [Color(0xFFE2EEE7), Color(0xFFF5FAF7), Color(0xFFE2EEE7)],
            stops: const [0.0, 0.5, 1.0],
          ).createShader(rect),
          child: child,
        ),
      );
}

class BizBone extends StatelessWidget {
  const BizBone({super.key, this.width, required this.height, this.radius = 10});
  final double? width;
  final double height;
  final double radius;
  @override
  Widget build(BuildContext context) => Container(
        width: width ?? double.infinity,
        height: height,
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(radius)),
      );
}

/// Skeleton for list screens. card=true mimics directory cards; card=false mimics admin rows.
class BizListSkeleton extends StatelessWidget {
  const BizListSkeleton({super.key, this.count = 3, this.card = true});
  final int count;
  final bool card;

  @override
  Widget build(BuildContext context) => BizShimmer(
        child: ListView.separated(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          itemCount: count,
          separatorBuilder: (_, __) => const SizedBox(height: 16),
          itemBuilder: (_, __) => card
              ? const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  AspectRatio(aspectRatio: 16 / 10, child: BizBone(height: double.infinity, radius: 18)),
                  SizedBox(height: 12),
                  BizBone(width: 200, height: 18),
                  SizedBox(height: 8),
                  BizBone(width: 130, height: 13),
                ])
              : const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  BizBone(width: 180, height: 18),
                  SizedBox(height: 10),
                  BizBone(height: 13),
                  SizedBox(height: 6),
                  BizBone(width: 240, height: 13),
                  SizedBox(height: 14),
                  Row(children: [
                    BizBone(width: 92, height: 40, radius: 12),
                    SizedBox(width: 8),
                    BizBone(width: 92, height: 40, radius: 12),
                  ]),
                ]),
        ),
      );
}

// ───────────────────────── MODELS ─────────────────────────

class BizCategory {
  const BizCategory({required this.id, required this.name});
  final String id;
  final String name;
  factory BizCategory.fromJson(Map<String, dynamic> j) => BizCategory(id: jStr(j['id']), name: jStr(j['name']));
}

class BizSummary {
  const BizSummary({
    required this.id,
    required this.name,
    required this.category,
    required this.location,
    required this.status,
    required this.verified,
    required this.featured,
    this.categoryId,
    this.cover,
    this.reviewNote,
    this.suspendedReason,
    this.verification = 'none',
    this.featuredUntil,
  });
  final String id, name, category, location, status, verification;
  final String? categoryId, cover, reviewNote, suspendedReason;
  final bool verified, featured;
  final DateTime? featuredUntil;

  factory BizSummary.fromJson(Map<String, dynamic> j) => BizSummary(
        id: jStr(j['id']),
        name: jStr(j['name']),
        category: jStr(j['category']),
        location: jStr(j['location']),
        status: jStr(j['status'], 'draft'),
        verified: jBool(j['verified']),
        featured: jBool(j['featured']),
        categoryId: j['category_id']?.toString(),
        cover: j['cover']?.toString(),
        reviewNote: j['review_note']?.toString(),
        suspendedReason: j['suspended_reason']?.toString(),
        verification: jStr(j['verification'], 'none'),
        featuredUntil: jDate(j['featured_until']),
      );
}

class BizItem {
  const BizItem({
    required this.id,
    required this.kind,
    required this.name,
    required this.description,
    required this.availability,
    this.price,
    this.imagePath,
  });
  final String id, kind, name, description, availability;
  final num? price;
  final String? imagePath;
  bool get isAvailable => availability == 'available';
  String get availabilityLabel =>
      availability == 'available' ? 'Available' : (availability == 'out_of_stock' ? 'Out of stock' : 'Unavailable');

  factory BizItem.fromJson(Map<String, dynamic> j) => BizItem(
        id: jStr(j['id']),
        kind: jStr(j['kind'], 'product'),
        name: jStr(j['name']),
        description: jStr(j['description']),
        availability: jStr(j['availability'], 'available'),
        price: jNum(j['price_ngn']),
        imagePath: j['image_path']?.toString(),
      );
}

class BizDetail {
  const BizDetail({
    required this.summary,
    required this.description,
    required this.ownerName,
    required this.phone,
    required this.social,
    required this.photos,
    required this.isOwner,
    required this.items,
    this.email,
  });
  final BizSummary summary;
  final String description, ownerName, phone;
  final String? email;
  final Map<String, String> social;
  final List<String> photos;
  final bool isOwner;
  final List<BizItem> items;

  factory BizDetail.fromJson(Map<String, dynamic> j) => BizDetail(
        summary: BizSummary.fromJson(j),
        description: jStr(j['description']),
        ownerName: jStr(j['owner_name']),
        phone: jStr(j['phone']),
        email: j['email']?.toString(),
        social: jMap(j['social']).map((k, v) => MapEntry(k, jStr(v))),
        photos: jList(j['photos']).map((e) => e.toString()).toList(),
        isOwner: jBool(j['is_owner']),
        items: jList(j['items']).map((e) => BizItem.fromJson(jMap(e))).toList(),
      );
}

class BizPrice {
  const BizPrice({required this.key, required this.label, required this.isActive, this.amount, this.durationDays});
  final String key, label;
  final bool isActive;
  final num? amount;
  final int? durationDays;
  factory BizPrice.fromJson(Map<String, dynamic> j) => BizPrice(
        key: jStr(j['key']),
        label: jStr(j['label']),
        isActive: jBool(j['is_active']),
        amount: jNum(j['amount_ngn']),
        durationDays: jNum(j['duration_days'])?.toInt(),
      );
}

// ───────────────────────── REPOSITORY ─────────────────────────

class _Signed {
  _Signed(this.url, this.expires);
  final String url;
  final DateTime expires;
}

class BizRepo {
  BizRepo(this.db);
  final SupabaseClient db;

  static const publicBucket = 'connect-biz-public';
  static const privateBucket = 'connect-biz-private';

  // Directory / profile
  Future<List<BizCategory>> categories() async {
    final r = await db.rpc('connect_biz_categories_list');
    return jList(r).map((e) => BizCategory.fromJson(jMap(e))).toList();
  }

  Future<List<BizSummary>> directory({String? search, String? categoryId, int limit = 20, int offset = 0}) async {
    final q = search?.trim();
    final r = await db.rpc('connect_biz_directory', params: {
      'p_search': (q == null || q.isEmpty) ? null : q,
      'p_category': categoryId,
      'p_limit': limit,
      'p_offset': offset,
    });
    return jList(r).map((e) => BizSummary.fromJson(jMap(e))).toList();
  }

  Future<List<BizSummary>> featuredStrip({int limit = 8}) async {
    final r = await db.rpc('connect_biz_featured_strip', params: {'p_limit': limit});
    return jList(r).map((e) => BizSummary.fromJson(jMap(e))).toList();
  }

  Future<BizDetail> get(String id) async {
    final r = await db.rpc('connect_biz_get', params: {'p_id': id});
    return BizDetail.fromJson(jMap(r));
  }

  Future<List<BizPrice>> prices() async {
    final r = await db.rpc('connect_biz_prices_get');
    return jList(r).map((e) => BizPrice.fromJson(jMap(e))).toList();
  }

  Future<void> report({required String type, required String target, required String reason, String? details}) async {
    await db.rpc('connect_biz_report', params: {
      'p_type': type,
      'p_target': target,
      'p_reason': reason,
      'p_details': details,
    });
  }

  // Owner: businesses
  Future<List<BizSummary>> myList() async {
    final r = await db.rpc('connect_biz_my_list');
    return jList(r).map((e) => BizSummary.fromJson(jMap(e))).toList();
  }

  /// Creates (id == null) or updates a business and returns its id.
  Future<String> save({
    String? id,
    required String name,
    required String ownerName,
    required String? categoryId,
    required String description,
    required String location,
    required String phone,
    String? email,
    Map<String, String> social = const {},
    List<String> photos = const [],
  }) async {
    final r = await db.rpc('connect_biz_save', params: {
      'p_id': id,
      'p_name': name,
      'p_owner_name': ownerName,
      'p_category': categoryId,
      'p_description': description,
      'p_location': location,
      'p_phone': phone,
      'p_email': email,
      'p_social': social,
      'p_photos': photos,
    });
    return r.toString();
  }

  Future<void> submit(String id) async {
    await db.rpc('connect_biz_submit', params: {'p_id': id});
  }

  // Owner: products & services
  Future<List<BizItem>> myItems(String businessId) async {
    final r = await db.rpc('connect_biz_my_items', params: {'p_business': businessId});
    return jList(r).map((e) => BizItem.fromJson(jMap(e))).toList();
  }

  Future<String> itemSave({
    String? id,
    required String businessId,
    required String kind,
    required String name,
    required String description,
    num? price,
    String? imagePath,
    String availability = 'available',
  }) async {
    final r = await db.rpc('connect_biz_item_save', params: {
      'p_id': id,
      'p_business': businessId,
      'p_kind': kind,
      'p_name': name,
      'p_description': description,
      'p_price': price,
      'p_image': imagePath,
      'p_availability': availability,
    });
    return r.toString();
  }

  Future<void> itemArchive(String id) async {
    await db.rpc('connect_biz_item_archive', params: {'p_id': id});
  }

  // Owner: verification
  Future<Map<String, dynamic>> verificationMy(String businessId) async {
    final r = await db.rpc('connect_biz_verification_my', params: {'p_business': businessId});
    return jMap(r);
  }

  Future<void> verificationSubmit(String businessId, List<Map<String, String>> files) async {
    await db.rpc('connect_biz_verification_submit', params: {'p_business': businessId, 'p_files': files});
  }

  // Storage
  String _mime(String ext) {
    switch (ext) {
      case 'png':
        return 'image/png';
      case 'webp':
        return 'image/webp';
      case 'pdf':
        return 'application/pdf';
      default:
        return 'image/jpeg';
    }
  }

  Future<String> _upload(String bucket, String businessId, Uint8List bytes, String ext, int maxBytes, String tooLarge) async {
    final uid = db.auth.currentUser?.id;
    if (uid == null) throw BizException('Please sign in again.');
    if (bytes.isEmpty) throw BizException('That file is empty.');
    if (bytes.length > maxBytes) throw BizException(tooLarge);
    if (!const ['jpg', 'png', 'webp', 'pdf'].contains(ext)) {
      throw BizException('Unsupported file type. Use JPG, PNG, WebP or PDF.');
    }
    final path = '$uid/$businessId/${DateTime.now().microsecondsSinceEpoch}.$ext';
    await db.storage.from(bucket).uploadBinary(path, bytes, fileOptions: FileOptions(contentType: _mime(ext)));
    return path;
  }

  /// Uploads a compressed image to connect-biz-public at {uid}/{businessId}/{file}. Returns the storage path.
  Future<String> uploadPublicImage({required String businessId, required XFile file}) async {
    final bytes = await file.readAsBytes();
    final n = file.name.toLowerCase();
    final ext = n.endsWith('.png') ? 'png' : (n.endsWith('.webp') ? 'webp' : 'jpg');
    return _upload(publicBucket, businessId, bytes, ext, 1048576, 'Photo is too large (max 1 MB). Pick a smaller photo.');
  }

  /// Uploads verification evidence to the PRIVATE bucket. Returns the storage path.
  Future<String> uploadEvidence({required String businessId, required BizFile file}) =>
      _upload(privateBucket, businessId, file.bytes, file.ext, 5242880, 'File is too large (max 5 MB).');

  Future<void> deletePublicImage(String path) async {
    try {
      await db.storage.from(publicBucket).remove([path]);
    } catch (_) {
      // The database no longer references it; a failed cleanup is not user-facing.
    }
  }

  // Signed URLs (the public bucket is not world-readable; students are authenticated)
  final Map<String, _Signed> _cache = {};
  final Map<String, Future<String?>> _inflight = {};

  Future<String?> signedUrl(String path, {String bucket = publicBucket}) {
    final key = '$bucket/$path';
    final hit = _cache[key];
    if (hit != null && hit.expires.isAfter(DateTime.now().add(const Duration(minutes: 2)))) {
      return Future.value(hit.url);
    }
    return _inflight[key] ??= _fetchSigned(bucket, path, key);
  }

  Future<String?> _fetchSigned(String bucket, String path, String key) async {
    try {
      final url = await db.storage.from(bucket).createSignedUrl(path, 3600);
      _cache[key] = _Signed(url, DateTime.now().add(const Duration(minutes: 60)));
      return url;
    } catch (_) {
      return null;
    } finally {
      _inflight.remove(key);
    }
  }
}

final bizRepoProvider = Provider<BizRepo>((ref) => BizRepo(Supabase.instance.client));

// ───────────────────────── SHARED WIDGETS ─────────────────────────

/// Loads a future, shows loading / error (with retry) states, and rebuilds on reload.
class BizAsync<T> extends StatefulWidget {
  const BizAsync({super.key, required this.load, required this.builder, this.skeleton});
  final Future<T> Function() load;
  final Widget? skeleton;
  final Widget Function(BuildContext context, T data, Future<void> Function() reload) builder;
  @override
  State<BizAsync<T>> createState() => _BizAsyncState<T>();
}

class _BizAsyncState<T> extends State<BizAsync<T>> {
  late Future<T> _f;

  @override
  void initState() {
    super.initState();
    _f = widget.load();
  }

  Future<void> _reload() async {
    final f = widget.load();
    setState(() => _f = f);
    try {
      await f;
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<T>(
      future: _f,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) return widget.skeleton ?? const BizLoading();
        if (snap.hasError) return BizErrorState(message: friendlyError(snap.error!), onRetry: _reload);
        return widget.builder(context, snap.data as T, _reload);
      },
    );
  }
}

class BizLoading extends StatelessWidget {
  const BizLoading({super.key});
  @override
  Widget build(BuildContext context) => const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: SizedBox(
            width: 30,
            height: 30,
            child: CircularProgressIndicator(strokeWidth: 3, color: BizTheme.primary),
          ),
        ),
      );
}

class BizEmptyState extends StatelessWidget {
  const BizEmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });
  final IconData icon;
  final String title, message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 76,
              height: 76,
              decoration: const BoxDecoration(color: BizTheme.surface, shape: BoxShape.circle),
              child: Icon(icon, size: 36, color: BizTheme.primary),
            ),
            const SizedBox(height: 16),
            Text(title, style: BizTheme.h2, textAlign: TextAlign.center),
            const SizedBox(height: 6),
            Text(message, style: BizTheme.small, textAlign: TextAlign.center),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 18),
              FilledButton(style: bizFilled(), onPressed: onAction, child: Text(actionLabel!)),
            ],
          ]),
        ),
      );
}

class BizErrorState extends StatelessWidget {
  const BizErrorState({super.key, required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.cloud_off_rounded, size: 44, color: BizTheme.muted),
            const SizedBox(height: 12),
            Text(message, style: BizTheme.body, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              style: bizOutlined(),
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Try again'),
            ),
          ]),
        ),
      );
}

class BizBadge extends StatelessWidget {
  const BizBadge({super.key, required this.label, required this.color, this.icon, this.solid = false});
  final String label;
  final Color color;
  final IconData? icon;
  final bool solid;
  @override
  Widget build(BuildContext context) {
    final fg = solid ? Colors.white : color;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: solid ? color : color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) ...[Icon(icon, size: 13, color: fg), const SizedBox(width: 4)],
        Text(label, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: fg)),
      ]),
    );
  }
}

class BizStatusChip extends StatelessWidget {
  const BizStatusChip(this.status, {super.key});
  final String status;
  @override
  Widget build(BuildContext context) => BizBadge(label: statusLabel(status), color: statusColor(status));
}

class VerifiedMark extends StatelessWidget {
  const VerifiedMark({super.key, this.size = 18});
  final double size;
  @override
  Widget build(BuildContext context) =>
      Tooltip(message: 'Verified business', child: Icon(Icons.verified_rounded, size: size, color: BizTheme.primary));
}

class BizSectionTitle extends StatelessWidget {
  const BizSectionTitle(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 18, 2, 10),
        child: Row(children: [
          Expanded(child: Text(text, style: BizTheme.h2)),
          if (trailing != null) trailing!,
        ]),
      );
}

/// White bordered container used for all grouped content.
class BizPanel extends StatelessWidget {
  const BizPanel({super.key, required this.child, this.padding = const EdgeInsets.all(14), this.color});
  final Widget child;
  final EdgeInsets padding;
  final Color? color;
  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: padding,
        decoration: BoxDecoration(
          color: color ?? BizTheme.card,
          borderRadius: BorderRadius.circular(BizTheme.radius),
          border: Border.all(color: BizTheme.line),
        ),
        child: child,
      );
}

/// Banner for notices (info / warning / success / error).
class BizNotice extends StatelessWidget {
  const BizNotice({super.key, required this.message, this.icon = Icons.info_outline_rounded, this.color = BizTheme.primaryDark});
  final String message;
  final IconData icon;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: color.withOpacity(0.09), borderRadius: BorderRadius.circular(12)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, size: 19, color: color),
          const SizedBox(width: 10),
          Expanded(child: Text(message, style: TextStyle(fontSize: 13, height: 1.4, color: color))),
        ]),
      );
}

class BizImage extends ConsumerStatefulWidget {
  const BizImage({
    super.key,
    required this.path,
    this.fit = BoxFit.cover,
    this.icon = Icons.storefront_outlined,
    this.cacheWidth = 720,
    this.borderRadius,
  });
  final String? path;
  final BoxFit fit;
  final IconData icon;
  final int cacheWidth;
  final BorderRadius? borderRadius;
  @override
  ConsumerState<BizImage> createState() => _BizImageState();
}

class _BizImageState extends ConsumerState<BizImage> {
  Future<String?>? _url;

  void _resolve() {
    final p = widget.path;
    _url = (p == null || p.isEmpty) ? null : ref.read(bizRepoProvider).signedUrl(p);
  }

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  @override
  void didUpdateWidget(covariant BizImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path) setState(_resolve);
  }

  Widget _placeholder() => Container(
        color: BizTheme.surface,
        alignment: Alignment.center,
        child: Icon(widget.icon, size: 34, color: BizTheme.primary.withOpacity(0.55)),
      );

  @override
  Widget build(BuildContext context) {
    Widget child;
    if (_url == null) {
      child = _placeholder();
    } else {
      child = FutureBuilder<String?>(
        future: _url,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return Container(color: BizTheme.surface);
          final u = snap.data;
          if (u == null) return _placeholder();
          return Image.network(
            u,
            fit: widget.fit,
            width: double.infinity,
            height: double.infinity,
            cacheWidth: widget.cacheWidth,
            gaplessPlayback: true,
            errorBuilder: (_, __, ___) => _placeholder(),
            loadingBuilder: (c, w, p) => p == null ? w : Container(color: BizTheme.surface),
          );
        },
      );
    }
    if (widget.borderRadius != null) child = ClipRRect(borderRadius: widget.borderRadius!, child: child);
    return child;
  }
}

/// Directory card: cover image with gradient, category chip, verified/featured marks, name and location.
class BizCard extends StatelessWidget {
  const BizCard({super.key, required this.biz, required this.onTap, this.showStatus = false});
  final BizSummary biz;
  final VoidCallback onTap;
  final bool showStatus;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), boxShadow: BizTheme.shadow),
      child: Material(
        color: BizTheme.card,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: BizTheme.line),
        ),
        child: InkWell(
          onTap: onTap,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Stack(children: [
              AspectRatio(aspectRatio: 16 / 10, child: BizImage(path: biz.cover)),
              const Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Colors.transparent, Color(0x73000000)],
                        stops: [0.55, 1.0],
                      ),
                    ),
                  ),
                ),
              ),
              if (biz.featured)
                const Positioned(
                  left: 10,
                  top: 10,
                  child: BizBadge(label: 'Featured', color: BizTheme.gold, icon: Icons.star_rounded, solid: true),
                ),
              if (biz.category.isNotEmpty)
                Positioned(
                  left: 10,
                  bottom: 10,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(color: Colors.black.withOpacity(0.42), borderRadius: BorderRadius.circular(20)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(bizCategoryIcon(biz.category), size: 14, color: Colors.white),
                      const SizedBox(width: 5),
                      Text(
                        biz.category,
                        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Colors.white),
                      ),
                    ]),
                  ),
                ),
              if (biz.verified)
                Positioned(
                  right: 10,
                  bottom: 10,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(7, 5, 10, 5),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
                    child: const Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.verified_rounded, size: 16, color: BizTheme.primary),
                      SizedBox(width: 4),
                      Text(
                        'Verified',
                        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: BizTheme.primaryDark),
                      ),
                    ]),
                  ),
                ),
            ]),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(
                  biz.name,
                  style: const TextStyle(fontSize: 17.5, fontWeight: FontWeight.w800, color: BizTheme.ink, height: 1.2),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (biz.location.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  Row(children: [
                    const Icon(Icons.place_rounded, size: 15, color: BizTheme.primary),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(biz.location, style: BizTheme.small, maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                  ]),
                ],
                if (showStatus) ...[
                  const SizedBox(height: 12),
                  Wrap(spacing: 6, runSpacing: 6, children: [
                    BizStatusChip(biz.status),
                    if (biz.status == 'approved' && biz.verification != 'none' && !biz.verified)
                      BizBadge(label: 'Verification: ${statusLabel(biz.verification)}', color: statusColor(biz.verification)),
                  ]),
                ],
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

// ───────────────────────── DIALOGS ─────────────────────────

Future<bool> bizConfirm(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Confirm',
  bool danger = false,
}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
        FilledButton(
          style: bizFilled(color: danger ? BizTheme.danger : null),
          onPressed: () => Navigator.pop(c, true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return r ?? false;
}

/// Asks for a text (reason / note). Returns null when cancelled, otherwise the trimmed text.
Future<String?> bizAskText(
  BuildContext context, {
  required String title,
  String? message,
  String hint = 'Reason',
  int minLen = 0,
  int maxLen = 300,
  String confirmLabel = 'Submit',
  bool danger = false,
}) {
  final ctrl = TextEditingController();
  String? err;
  return showDialog<String>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, setS) => AlertDialog(
        title: Text(title),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (message != null)
            Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(message, style: BizTheme.small)),
          TextField(
            controller: ctrl,
            minLines: 1,
            maxLines: 4,
            maxLength: maxLen,
            decoration: BizTheme.input(hint).copyWith(errorText: err),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
          FilledButton(
            style: bizFilled(color: danger ? BizTheme.danger : null),
            onPressed: () {
              final t = ctrl.text.trim();
              if (t.length < minLen) {
                setS(() => err = 'Please enter at least $minLen characters');
                return;
              }
              Navigator.pop(c, t);
            },
            child: Text(confirmLabel),
          ),
        ],
      ),
    ),
  );
}

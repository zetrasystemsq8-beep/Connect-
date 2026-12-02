import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/providers/supabase_providers.dart';
import '../../core/utils/format.dart';
import '../auth/data/auth_repository.dart';

const marketBucket = 'connect-market';

const marketCategories = {
  'items': 'Items',
  'services': 'Services',
  'accommodation': 'Accommodation',
  'student_business': 'Student business',
};

class Listing {
  const Listing({
    required this.id,
    required this.sellerId,
    required this.sellerName,
    required this.category,
    required this.title,
    required this.imagePaths,
    required this.status,
    required this.createdAt,
    this.description,
    this.price,
    this.condition,
    this.location,
  });

  final String id;
  final String sellerId;
  final String sellerName;
  final String category;
  final String title;
  final List<String> imagePaths;
  final String status;
  final DateTime createdAt;
  final String? description;
  final double? price;
  final String? condition;
  final String? location;

  String get categoryLabel => marketCategories[category] ?? category;
  String get priceLabel => price == null ? 'Price on request' : formatNaira(price!);

  factory Listing.fromMap(Map<String, dynamic> m) => Listing(
        id: m['id'] as String,
        sellerId: m['seller_id'] as String,
        sellerName: (m['seller_name'] as String?) ?? 'Student',
        category: m['category'] as String,
        title: m['title'] as String,
        description: m['description'] as String?,
        price: (m['price'] as num?)?.toDouble(),
        condition: m['condition'] as String?,
        location: m['location'] as String?,
        imagePaths: ((m['image_paths'] as List?) ?? const [])
            .map((e) => e as String)
            .toList(),
        status: m['status'] as String,
        createdAt: DateTime.parse(m['created_at'] as String).toLocal(),
      );
}

class SellerProfile {
  const SellerProfile({
    required this.name,
    required this.activeListings,
    this.department,
    this.level,
  });

  final String name;
  final int activeListings;
  final String? department;
  final int? level;

  factory SellerProfile.fromMap(Map<String, dynamic> m) => SellerProfile(
        name: m['full_name'] as String,
        department: m['department'] as String?,
        level: (m['level'] as num?)?.toInt(),
        activeListings: (m['active_listings'] as num).toInt(),
      );
}

class MarketQuery {
  const MarketQuery({this.category, this.search = '', this.mine = false, this.seller});

  final String? category;
  final String search;
  final bool mine;
  final String? seller;

  @override
  bool operator ==(Object other) =>
      other is MarketQuery &&
      other.category == category &&
      other.search == search &&
      other.mine == mine &&
      other.seller == seller;

  @override
  int get hashCode => Object.hash(category, search, mine, seller);
}

List<Map<String, dynamic>> _rows(dynamic res) =>
    (res as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();

class MarketRepository {
  MarketRepository(this._c);

  final SupabaseClient _c;

  String get _uid => _c.auth.currentUser!.id;

  String imageUrl(String path) => _c.storage.from(marketBucket).getPublicUrl(path);

  Future<List<Listing>> list(MarketQuery q, {int limit = 60}) async {
    final res = await _c.rpc('connect_market_list', params: {
      'p_category': q.category,
      'p_search': q.search.trim().isEmpty ? null : q.search.trim(),
      'p_mine': q.mine,
      'p_seller': q.seller,
      'p_limit': limit,
    });
    return _rows(res).map(Listing.fromMap).toList();
  }

  Future<Listing?> get(String id) async {
    final res = await _c.rpc('connect_market_get', params: {'p_id': id});
    final rows = _rows(res);
    return rows.isEmpty ? null : Listing.fromMap(rows.first);
  }

  Future<SellerProfile> seller(String userId) async {
    final res = await _c.rpc('connect_seller_profile', params: {'p_user': userId});
    return SellerProfile.fromMap(_rows(res).first);
  }

  Future<List<String>> uploadImages(List<XFile> files) async {
    final out = <String>[];
    for (var i = 0; i < files.length; i++) {
      final f = files[i];
      final ext = f.path.toLowerCase().endsWith('.png') ? 'png' : 'jpg';
      final path = '$_uid/${DateTime.now().millisecondsSinceEpoch}_$i.$ext';
      final bytes = await File(f.path).readAsBytes();
      await _c.storage.from(marketBucket).uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(
              contentType: ext == 'png' ? 'image/png' : 'image/jpeg',
            ),
          );
      out.add(path);
    }
    return out;
  }

  Future<String> save({
    String? id,
    required String category,
    required String title,
    required List<String> images,
    String? description,
    double? price,
    String? condition,
    String? location,
  }) async {
    final res = await _c.rpc('connect_market_save', params: {
      'p_id': id,
      'p_category': category,
      'p_title': title.trim(),
      'p_description': (description == null || description.trim().isEmpty) ? null : description.trim(),
      'p_price': price,
      'p_condition': condition,
      'p_location': (location == null || location.trim().isEmpty) ? null : location.trim(),
      'p_images': images,
    });
    return res as String;
  }

  Future<void> setStatus(String id, String status) async {
    await _c.rpc('connect_market_set_status', params: {'p_id': id, 'p_status': status});
  }
}

final marketRepositoryProvider = Provider<MarketRepository>(
  (ref) => MarketRepository(ref.watch(supabaseClientProvider)),
);

final marketListProvider =
    FutureProvider.autoDispose.family<List<Listing>, MarketQuery>(
  (ref, q) {
    if (ref.watch(currentUserIdProvider) == null) return <Listing>[];
    return ref.watch(marketRepositoryProvider).list(q);
  },
);

final listingProvider = FutureProvider.autoDispose.family<Listing?, String>(
  (ref, id) => ref.watch(marketRepositoryProvider).get(id),
);

final sellerProvider = FutureProvider.autoDispose.family<SellerProfile, String>(
  (ref, id) => ref.watch(marketRepositoryProvider).seller(id),
);

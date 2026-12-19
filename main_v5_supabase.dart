import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:qr_code_scanner_plus/qr_code_scanner_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const HiroPosApp());
}

// ============================================================
// Models
// ============================================================

class PosArticle {
  final int id;
  final String barcode;
  final String name;
  final String family;
  final double buyPrice;
  final double sellPrice;
  final double wholesalePrice;
  final int qty;
  final int minStock;
  final String expiryDate;
  final bool isPendingSync;

  PosArticle({
    required this.id,
    required this.barcode,
    required this.name,
    required this.family,
    required this.buyPrice,
    required this.sellPrice,
    required this.wholesalePrice,
    required this.qty,
    required this.minStock,
    required this.expiryDate,
    this.isPendingSync = false,
  });

  factory PosArticle.fromLocalJson(Map<String, dynamic> j) => PosArticle(
        id: (j['id'] as num?)?.toInt() ?? 0,
        barcode: (j['barcode'] ?? '').toString(),
        name: (j['name'] ?? '').toString(),
        family: (j['family'] ?? '').toString(),
        buyPrice: (j['buyPrice'] as num?)?.toDouble() ?? 0.0,
        sellPrice: (j['sellPrice'] as num?)?.toDouble() ?? 0.0,
        wholesalePrice: (j['wholesalePrice'] as num?)?.toDouble() ?? 0.0,
        qty: (j['qty'] as num?)?.toInt() ?? 0,
        minStock: (j['minStock'] as num?)?.toInt() ?? 5,
        expiryDate: (j['expiryDate'] ?? '').toString(),
      );

  factory PosArticle.fromSupabaseJson(
    Map<String, dynamic> j, {
    bool isPending = false,
  }) =>
      PosArticle(
        id: 0,
        barcode: (j['barcode'] ?? '').toString(),
        name: (j['name'] ?? '').toString(),
        family: (j['family'] ?? '').toString(),
        buyPrice: (j['buy_price'] as num?)?.toDouble() ?? 0.0,
        sellPrice: (j['sell_price'] as num?)?.toDouble() ?? 0.0,
        wholesalePrice: (j['wholesale_price'] as num?)?.toDouble() ?? 0.0,
        qty: (j['qty'] as num?)?.toInt() ?? 0,
        minStock: (j['min_stock'] as num?)?.toInt() ?? 5,
        expiryDate: (j['expiry_date'] ?? '').toString(),
        isPendingSync: isPending,
      );

  bool get isLowStock => qty <= minStock;
}

class PosClient {
  final String key;
  final String name;
  final String phone;
  final String address;
  final double debt;

  PosClient({
    required this.key,
    required this.name,
    required this.phone,
    required this.address,
    required this.debt,
  });

  factory PosClient.fromLocalJson(Map<String, dynamic> j) => PosClient(
        key: (j['id'] ?? '').toString(),
        name: (j['name'] ?? '').toString(),
        phone: (j['phone'] ?? '').toString(),
        address: (j['address'] ?? '').toString(),
        debt: (j['debt'] as num?)?.toDouble() ?? 0.0,
      );

  factory PosClient.fromSupabaseJson(Map<String, dynamic> j) => PosClient(
        key: (j['client_key'] ?? '').toString(),
        name: (j['name'] ?? '').toString(),
        phone: (j['phone'] ?? '').toString(),
        address: (j['address'] ?? '').toString(),
        debt: (j['debt'] as num?)?.toDouble() ?? 0.0,
      );
}

class DashboardStats {
  final String shopName;
  final String date;
  final String syncedAt;
  final double caToday;
  final double profitToday;
  final double expensesToday;
  final int salesCountToday;
  final double stockValue;
  final double clientDebt;
  final double supplierDebt;
  final int lowStockCount;
  final int expiringCount;

  DashboardStats({
    this.shopName = '',
    required this.date,
    this.syncedAt = '',
    required this.caToday,
    required this.profitToday,
    required this.expensesToday,
    required this.salesCountToday,
    required this.stockValue,
    required this.clientDebt,
    required this.supplierDebt,
    required this.lowStockCount,
    required this.expiringCount,
  });

  factory DashboardStats.fromLocalJson(Map<String, dynamic> j) => DashboardStats(
        date: (j['date'] ?? '').toString(),
        caToday: (j['caToday'] as num?)?.toDouble() ?? 0.0,
        profitToday: (j['profitToday'] as num?)?.toDouble() ?? 0.0,
        expensesToday: (j['expensesToday'] as num?)?.toDouble() ?? 0.0,
        salesCountToday: (j['salesCountToday'] as num?)?.toInt() ?? 0,
        stockValue: (j['stockValue'] as num?)?.toDouble() ?? 0.0,
        clientDebt: (j['clientDebt'] as num?)?.toDouble() ?? 0.0,
        supplierDebt: (j['supplierDebt'] as num?)?.toDouble() ?? 0.0,
        lowStockCount: (j['lowStockCount'] as num?)?.toInt() ?? 0,
        expiringCount: (j['expiringCount'] as num?)?.toInt() ?? 0,
      );

  factory DashboardStats.fromSupabaseJson(Map<String, dynamic> j) =>
      DashboardStats(
        shopName: (j['shop_name'] ?? '').toString(),
        date: (j['report_date'] ?? '').toString(),
        syncedAt: (j['synced_at'] ?? '').toString(),
        caToday: (j['ca_today'] as num?)?.toDouble() ?? 0.0,
        profitToday: (j['profit_today'] as num?)?.toDouble() ?? 0.0,
        expensesToday: (j['expenses_today'] as num?)?.toDouble() ?? 0.0,
        salesCountToday: (j['sales_count_today'] as num?)?.toInt() ?? 0,
        stockValue: (j['stock_value'] as num?)?.toDouble() ?? 0.0,
        clientDebt: (j['client_debt'] as num?)?.toDouble() ?? 0.0,
        supplierDebt: (j['supplier_debt'] as num?)?.toDouble() ?? 0.0,
        lowStockCount: (j['low_stock_count'] as num?)?.toInt() ?? 0,
        expiringCount: (j['expiring_count'] as num?)?.toInt() ?? 0,
      );
}

// ============================================================
// Configuration
// ============================================================

class AppConfig {
  final String mode; // 'cloud' or 'local'
  final bool isArabic;
  final bool autoSend;

  // Local Wi-Fi PC API
  final String localUrl;
  final String localApiKey;

  // Supabase Cloud
  final String sbUrl;
  final String sbKey;
  final String sbEmail;
  final String sbPassword;

  const AppConfig({
    this.mode = 'cloud',
    this.isArabic = false,
    this.autoSend = true,
    this.localUrl = 'http://192.168.1.25:5000',
    this.localApiKey = '',
    this.sbUrl = '',
    this.sbKey = '',
    this.sbEmail = '',
    this.sbPassword = '',
  });

  bool get isCloud => mode != 'local';

  String get normalizedLocalUrl {
    String u = localUrl.trim();
    if (u.isEmpty) return '';
    if (!u.startsWith('http://') && !u.startsWith('https://')) {
      u = 'http://$u';
    }
    while (u.endsWith('/')) {
      u = u.substring(0, u.length - 1);
    }
    final uri = Uri.tryParse(u);
    if (uri != null && !uri.hasPort) {
      u = '$u:5000';
    }
    return u;
  }

  String get normalizedSbUrl {
    String u = sbUrl.trim();
    if (u.isEmpty) return '';
    if (!u.startsWith('https://') && !u.startsWith('http://')) {
      u = 'https://$u';
    }
    while (u.endsWith('/')) {
      u = u.substring(0, u.length - 1);
    }
    return u;
  }

  bool get isCloudConfigured =>
      normalizedSbUrl.isNotEmpty &&
      sbKey.trim().isNotEmpty &&
      sbEmail.trim().isNotEmpty &&
      sbPassword.isNotEmpty;

  Map<String, String> get localHeaders => {
        'Content-Type': 'application/json; charset=utf-8',
        'X-Api-Key': localApiKey.trim(),
      };

  AppConfig copyWith({
    String? mode,
    bool? isArabic,
    bool? autoSend,
    String? localUrl,
    String? localApiKey,
    String? sbUrl,
    String? sbKey,
    String? sbEmail,
    String? sbPassword,
  }) =>
      AppConfig(
        mode: mode ?? this.mode,
        isArabic: isArabic ?? this.isArabic,
        autoSend: autoSend ?? this.autoSend,
        localUrl: localUrl ?? this.localUrl,
        localApiKey: localApiKey ?? this.localApiKey,
        sbUrl: sbUrl ?? this.sbUrl,
        sbKey: sbKey ?? this.sbKey,
        sbEmail: sbEmail ?? this.sbEmail,
        sbPassword: sbPassword ?? this.sbPassword,
      );
}

class ApiResult<T> {
  final bool ok;
  final T? data;
  final String error;
  final int statusCode;

  const ApiResult({
    required this.ok,
    this.data,
    this.error = '',
    this.statusCode = 0,
  });
}

// ============================================================
// Date Helper (for expiry alert filtering on Cloud mode)
// ============================================================

String _thirtyDaysFromNowIso() {
  final d = DateTime.now().add(const Duration(days: 30));
  final y = d.year.toString().padLeft(4, '0');
  final m = d.month.toString().padLeft(2, '0');
  final day = d.day.toString().padLeft(2, '0');
  return '$y-$m-$day';
}

String _normalizeExpiryInput(String raw) {
  final s = raw.trim();
  if (s.isEmpty) return '';
  final my1 = RegExp(r'^(\d{1,2})[/-](\d{4})$').firstMatch(s);
  if (my1 != null) {
    final m = int.parse(my1.group(1)!);
    final y = my1.group(2)!;
    if (m >= 1 && m <= 12) return '$y-${m.toString().padLeft(2, '0')}';
  }
  final dmy = RegExp(r'^(\d{1,2})[/-](\d{1,2})[/-](\d{4})$').firstMatch(s);
  if (dmy != null) {
    final d = int.parse(dmy.group(1)!);
    final m = int.parse(dmy.group(2)!);
    final y = dmy.group(3)!;
    if (m >= 1 && m <= 12 && d >= 1 && d <= 31) {
      return '$y-${m.toString().padLeft(2, '0')}-${d.toString().padLeft(2, '0')}';
    }
  }
  final ymd = RegExp(r'^(\d{4})[/-](\d{1,2})[/-](\d{1,2})$').firstMatch(s);
  if (ymd != null) {
    final y = ymd.group(1)!;
    final m = int.parse(ymd.group(2)!);
    final d = int.parse(ymd.group(3)!);
    if (m >= 1 && m <= 12 && d >= 1 && d <= 31) {
      return '$y-${m.toString().padLeft(2, '0')}-${d.toString().padLeft(2, '0')}';
    }
  }
  final ym = RegExp(r'^(\d{4})[/-](\d{1,2})$').firstMatch(s);
  if (ym != null) {
    final y = ym.group(1)!;
    final m = int.parse(ym.group(2)!);
    if (m >= 1 && m <= 12) return '$y-${m.toString().padLeft(2, '0')}';
  }
  return s;
}

String _formatSyncedAt(String iso) {
  if (iso.isEmpty) return '-';
  final dt = DateTime.tryParse(iso);
  if (dt == null) return iso;
  final l = dt.toLocal();
  final d = l.day.toString().padLeft(2, '0');
  final mo = l.month.toString().padLeft(2, '0');
  final h = l.hour.toString().padLeft(2, '0');
  final mi = l.minute.toString().padLeft(2, '0');
  return '$d/$mo/${l.year} $h:$mi';
}

// ============================================================
// Supabase Cloud Client (pure HTTP REST + Supabase Auth JWT)
// ============================================================

class SupabaseCloudClient {
  static String _accessToken = '';
  static String _refreshToken = '';
  static String _userId = '';
  static DateTime _expiresAt = DateTime.fromMillisecondsSinceEpoch(0);
  static String _signature = '';

  static void clearSession() {
    _accessToken = '';
    _refreshToken = '';
    _userId = '';
    _expiresAt = DateTime.fromMillisecondsSinceEpoch(0);
    _signature = '';
  }

  static String _decode(http.Response res) => utf8.decode(res.bodyBytes);

  static String _parseError(String body, int code) {
    try {
      final j = jsonDecode(body);
      if (j is Map<String, dynamic>) {
        final msg = j['error_description'] ?? j['msg'] ?? j['message'] ?? j['error'];
        if (msg != null && msg.toString().isNotEmpty) {
          return 'HTTP $code: $msg';
        }
      }
    } catch (_) {}
    return 'HTTP $code';
  }

  static String _friendlyNetErr(Object e, bool ar) {
    if (e is TimeoutException) {
      return ar
          ? 'انتهت مهلة الاتصال بـ Supabase. تحقق من الإنترنت.'
          : 'Delai depasse. Verifiez votre connexion Internet (4G/Wi-Fi).';
    }
    if (e is SocketException) {
      return ar
          ? 'لا يوجد اتصال بالإنترنت أو رابط Supabase غير صحيح.'
          : 'Pas de connexion Internet ou URL Supabase incorrecte.';
    }
    return e.toString();
  }

  static Future<ApiResult<bool>> _ensureAuth(AppConfig cfg) async {
    final url = cfg.normalizedSbUrl;
    final key = cfg.sbKey.trim();
    final email = cfg.sbEmail.trim();
    final pass = cfg.sbPassword;

    if (url.isEmpty || key.isEmpty) {
      return ApiResult(
        ok: false,
        error: cfg.isArabic
            ? 'أدخل رابط Supabase ومفتاح Publishable في الإعدادات.'
            : 'Saisissez l\'URL Supabase et la cle Publishable dans Config.',
      );
    }
    if (email.isEmpty || pass.isEmpty) {
      return ApiResult(
        ok: false,
        error: cfg.isArabic
            ? 'أدخل البريد الإلكتروني وكلمة المرور لحساب المتجر.'
            : 'Saisissez l\'e-mail et le mot de passe du compte Supabase.',
      );
    }

    final sig = '$url|$key|$email|$pass';
    if (sig != _signature) {
      clearSession();
      _signature = sig;
    }

    if (_accessToken.isNotEmpty &&
        _userId.isNotEmpty &&
        DateTime.now().isBefore(_expiresAt.subtract(const Duration(minutes: 2)))) {
      return const ApiResult(ok: true, data: true);
    }

    if (_refreshToken.isNotEmpty) {
      final refOk = await _tokenRequest(
        '$url/auth/v1/token?grant_type=refresh_token',
        key,
        {'refresh_token': _refreshToken},
        cfg.isArabic,
      );
      if (refOk.ok) return refOk;
    }

    return _tokenRequest(
      '$url/auth/v1/token?grant_type=password',
      key,
      {'email': email, 'password': pass},
      cfg.isArabic,
    );
  }

  static Future<ApiResult<bool>> _tokenRequest(
    String endpoint,
    String apiKey,
    Map<String, dynamic> payload,
    bool ar,
  ) async {
    try {
      final res = await http
          .post(
            Uri.parse(endpoint),
            headers: {
              'apikey': apiKey,
              'Content-Type': 'application/json',
            },
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 12));

      final txt = _decode(res);
      if (res.statusCode != 200) {
        return ApiResult(
          ok: false,
          statusCode: res.statusCode,
          error: _parseError(txt, res.statusCode),
        );
      }

      final j = jsonDecode(txt) as Map<String, dynamic>;
      _accessToken = (j['access_token'] ?? '').toString();
      _refreshToken = (j['refresh_token'] ?? '').toString();
      final expSec = (j['expires_in'] as num?)?.toInt() ?? 3600;
      _expiresAt = DateTime.now().add(Duration(seconds: expSec));
      final user = j['user'] as Map<String, dynamic>?;
      _userId = (user?['id'] ?? '').toString();

      if (_accessToken.isEmpty || _userId.isEmpty) {
        return const ApiResult(ok: false, error: 'Auth Supabase incomplete.');
      }
      return const ApiResult(ok: true, data: true);
    } catch (e) {
      return ApiResult(ok: false, error: _friendlyNetErr(e, ar));
    }
  }

  static Map<String, String> _restHeaders(AppConfig cfg, {String? prefer}) {
    final map = <String, String>{
      'apikey': cfg.sbKey.trim(),
      'Authorization': 'Bearer $_accessToken',
      'Content-Type': 'application/json; charset=utf-8',
    };
    if (prefer != null && prefer.isNotEmpty) {
      map['Prefer'] = prefer;
    }
    return map;
  }

  static Future<ApiResult<http.Response>> _authedSend(
    AppConfig cfg,
    Future<http.Response> Function() sender,
  ) async {
    final auth = await _ensureAuth(cfg);
    if (!auth.ok) {
      return ApiResult(ok: false, statusCode: auth.statusCode, error: auth.error);
    }
    try {
      var res = await sender().timeout(const Duration(seconds: 12));
      if (res.statusCode == 401) {
        clearSession();
        final auth2 = await _ensureAuth(cfg);
        if (!auth2.ok) {
          return ApiResult(ok: false, statusCode: auth2.statusCode, error: auth2.error);
        }
        res = await sender().timeout(const Duration(seconds: 12));
      }
      return ApiResult(ok: true, data: res, statusCode: res.statusCode);
    } catch (e) {
      return ApiResult(ok: false, error: _friendlyNetErr(e, cfg.isArabic));
    }
  }

  static Future<ApiResult>> testConnection(AppConfig cfg) async {
    clearSession();
    final res = await _authedSend(
      cfg,
      () => http.get(
        Uri.parse('${cfg.normalizedSbUrl}/rest/v1/hiropos_articles?select=barcode'),
        headers: _restHeaders(cfg),
      ),
    );
    if (!res.ok || res.data == null) {
      return ApiResult(ok: false, error: res.error, statusCode: res.statusCode);
    }
    final r = res.data!;
    final txt = _decode(r);
    if (r.statusCode != 200) {
      return ApiResult(ok: false, error: _parseError(txt, r.statusCode), statusCode: r.statusCode);
    }
    final list = jsonDecode(txt) as List<dynamic>;

    String shopName = '';
    final dRes = await getDashboard(cfg);
    if (dRes.ok && dRes.data != null) shopName = dRes.data!.shopName;

    return ApiResult(
      ok: true,
      data: {
        'articlesCount': list.length,
        'shop': shopName,
        'email': cfg.sbEmail.trim(),
      },
    );
  }

  static Future<Set<String>> _getPendingBarcodes(AppConfig cfg) async {
    final set = <String>{};
    final res = await _authedSend(
      cfg,
      () => http.get(
        Uri.parse('${cfg.normalizedSbUrl}/rest/v1/hiropos_pending_changes?select=barcode&status=eq.pending'),
        headers: _restHeaders(cfg),
      ),
    );
    if (res.ok && res.data != null && res.data!.statusCode == 200) {
      final list = jsonDecode(_decode(res.data!)) as List<dynamic>;
      for (final e in list) {
        final b = (e is Map<String, dynamic>) ? (e['barcode'] ?? '').toString() : '';
        if (b.isNotEmpty) set.add(b);
      }
    }
    return set;
  }

  static Future<ApiResult<List<PosArticle>>> getArticles(
    AppConfig cfg,
    String query,
    String filter,
  ) async {
    final pendingSet = await _getPendingBarcodes(cfg);

    final res = await _authedSend(
      cfg,
      () => http.get(
        Uri.parse('${cfg.normalizedSbUrl}/rest/v1/hiropos_articles?select=*&order=updated_at.desc&limit=500'),
        headers: _restHeaders(cfg),
      ),
    );
    if (!res.ok || res.data == null) {
      return ApiResult(ok: false, error: res.error, statusCode: res.statusCode);
    }
    final r = res.data!;
    final txt = _decode(r);
    if (r.statusCode != 200) {
      return ApiResult(ok: false, error: _parseError(txt, r.statusCode), statusCode: r.statusCode);
    }

    final rawList = jsonDecode(txt) as List<dynamic>;
    final q = query.trim().toLowerCase();
    final expLimit = _thirtyDaysFromNowIso();

    final items = rawList
        .map((e) {
          final m = e as Map<String, dynamic>;
          final bc = (m['barcode'] ?? '').toString();
          return PosArticle.fromSupabaseJson(m, isPending: pendingSet.contains(bc));
        })
        .where((a) {
          if (q.isNotEmpty) {
            final match = a.name.toLowerCase().contains(q) ||
                a.barcode.toLowerCase().contains(q) ||
                a.family.toLowerCase().contains(q);
            if (!match) return false;
          }
          if (filter == 'low') return a.isLowStock;
          if (filter == 'exp') {
            return a.expiryDate.isNotEmpty && a.expiryDate.compareTo(expLimit) <= 0;
          }
          if (filter == 'pending') return a.isPendingSync;
          return true;
        })
        .toList();

    return ApiResult(ok: true, data: items);
  }

  static Future<ApiResult<PosArticle?>> findByBarcode(
    AppConfig cfg,
    String barcode,
  ) async {
    final pendingSet = await _getPendingBarcodes(cfg);
    final enc = Uri.encodeQueryComponent(barcode.trim());
    final res = await _authedSend(
      cfg,
      () => http.get(
        Uri.parse('${cfg.normalizedSbUrl}/rest/v1/hiropos_articles?select=*&barcode=eq.$enc&limit=1'),
        headers: _restHeaders(cfg),
      ),
    );
    if (!res.ok || res.data == null) {
      return ApiResult(ok: false, error: res.error, statusCode: res.statusCode);
    }
    final r = res.data!;
    final txt = _decode(r);
    if (r.statusCode != 200) {
      return ApiResult(ok: false, error: _parseError(txt, r.statusCode), statusCode: r.statusCode);
    }
    final list = jsonDecode(txt) as List<dynamic>;
    if (list.isEmpty) {
      return const ApiResult(ok: true, data: null);
    }
    final m = list.first as Map<String, dynamic>;
    final bc = (m['barcode'] ?? '').toString();
    return ApiResult(
      ok: true,
      data: PosArticle.fromSupabaseJson(m, isPending: pendingSet.contains(bc)),
    );
  }

  static Future<ApiResult<bool>> saveProduct({
    required AppConfig cfg,
    required String barcode,
    required String name,
    required String family,
    required double? buyPrice,
    required double existingBuyPriceForPreview,
    required double sellPrice,
    required double wholesalePrice,
    required int qty,
    required int minStock,
    required String expiryDate,
  }) async {
    final cleanBc = barcode.trim();
    final cleanExp = _normalizeExpiryInput(expiryDate);
    final nowIso = DateTime.now().toUtc().toIso8601String();

    final auth = await _ensureAuth(cfg);
    if (!auth.ok) return auth;

    final pendingPayload = <String, dynamic>{
      'owner_id': _userId,
      'action': 'upsert',
      'barcode': cleanBc,
      'name': name.trim(),
      'family': family.trim().isEmpty ? 'عام' : family.trim(),
      'buy_price': buyPrice,
      'sell_price': sellPrice,
      'wholesale_price': wholesalePrice,
      'qty': qty,
      'min_stock': minStock,
      'expiry_date': cleanExp,
      'status': 'pending',
      'error_msg': '',
    };

    final pRes = await _authedSend(
      cfg,
      () => http.post(
        Uri.parse('${cfg.normalizedSbUrl}/rest/v1/hiropos_pending_changes'),
        headers: _restHeaders(cfg, prefer: 'return=minimal'),
        body: jsonEncode(pendingPayload),
      ),
    );
    if (!pRes.ok || pRes.data == null) {
      return ApiResult(ok: false, error: pRes.error);
    }
    if (pRes.data!.statusCode < 200 || pRes.data!.statusCode >= 300) {
      return ApiResult(
        ok: false,
        error: _parseError(_decode(pRes.data!), pRes.data!.statusCode),
      );
    }

    final artPayload = [
      {
        'owner_id': _userId,
        'barcode': cleanBc,
        'name': name.trim(),
        'family': family.trim().isEmpty ? 'عام' : family.trim(),
        'buy_price': buyPrice ?? existingBuyPriceForPreview,
        'sell_price': sellPrice,
        'wholesale_price': wholesalePrice,
        'qty': qty,
        'min_stock': minStock,
        'expiry_date': cleanExp,
        'updated_at': nowIso,
      }
    ];

    final aRes = await _authedSend(
      cfg,
      () => http.post(
        Uri.parse('${cfg.normalizedSbUrl}/rest/v1/hiropos_articles?on_conflict=owner_id,barcode'),
        headers: _restHeaders(cfg, prefer: 'resolution=merge-duplicates,return=minimal'),
        body: jsonEncode(artPayload),
      ),
    );
    if (!aRes.ok || aRes.data == null) {
      return ApiResult(ok: false, error: aRes.error);
    }
    if (aRes.data!.statusCode < 200 || aRes.data!.statusCode >= 300) {
      return ApiResult(
        ok: false,
        error: _parseError(_decode(aRes.data!), aRes.data!.statusCode),
      );
    }

    return const ApiResult(ok: true, data: true);
  }

  static Future<ApiResult<bool>> deleteProduct(AppConfig cfg, String barcode) async {
    final cleanBc = barcode.trim();
    final auth = await _ensureAuth(cfg);
    if (!auth.ok) return auth;

    final pendingPayload = {
      'owner_id': _userId,
      'action': 'delete',
      'barcode': cleanBc,
      'status': 'pending',
      'error_msg': '',
    };

    final pRes = await _authedSend(
      cfg,
      () => http.post(
        Uri.parse('${cfg.normalizedSbUrl}/rest/v1/hiropos_pending_changes'),
        headers: _restHeaders(cfg, prefer: 'return=minimal'),
        body: jsonEncode(pendingPayload),
      ),
    );
    if (!pRes.ok || pRes.data == null) {
      return ApiResult(ok: false, error: pRes.error);
    }
    if (pRes.data!.statusCode < 200 || pRes.data!.statusCode >= 300) {
      return ApiResult(
        ok: false,
        error: _parseError(_decode(pRes.data!), pRes.data!.statusCode),
      );
    }

    final enc = Uri.encodeQueryComponent(cleanBc);
    final dRes = await _authedSend(
      cfg,
      () => http.delete(
        Uri.parse('${cfg.normalizedSbUrl}/rest/v1/hiropos_articles?barcode=eq.$enc'),
        headers: _restHeaders(cfg),
      ),
    );
    if (!dRes.ok || dRes.data == null) {
      return ApiResult(ok: false, error: dRes.error);
    }
    return const ApiResult(ok: true, data: true);
  }

  static Future<ApiResult<List<PosClient>>> getClients(
    AppConfig cfg,
    String query,
  ) async {
    final res = await _authedSend(
      cfg,
      () => http.get(
        Uri.parse('${cfg.normalizedSbUrl}/rest/v1/hiropos_clients?select=*&order=debt.desc&limit=300'),
        headers: _restHeaders(cfg),
      ),
    );
    if (!res.ok || res.data == null) {
      return ApiResult(ok: false, error: res.error, statusCode: res.statusCode);
    }
    final r = res.data!;
    final txt = _decode(r);
    if (r.statusCode != 200) {
      return ApiResult(ok: false, error: _parseError(txt, r.statusCode), statusCode: r.statusCode);
    }
    final q = query.trim().toLowerCase();
    final list = (jsonDecode(txt) as List<dynamic>)
        .map((e) => PosClient.fromSupabaseJson(e as Map<String, dynamic>))
        .where((c) => q.isEmpty || c.name.toLowerCase().contains(q) || c.phone.contains(q))
        .toList();
    return ApiResult(ok: true, data: list);
  }

  static Future<ApiResult<DashboardStats?>> getDashboard(AppConfig cfg) async {
    final res = await _authedSend(
      cfg,
      () => http.get(
        Uri.parse('${cfg.normalizedSbUrl}/rest/v1/hiropos_dashboard?select=*&limit=1'),
        headers: _restHeaders(cfg),
      ),
    );
    if (!res.ok || res.data == null) {
      return ApiResult(ok: false, error: res.error, statusCode: res.statusCode);
    }
    final r = res.data!;
    final txt = _decode(r);
    if (r.statusCode != 200) {
      return ApiResult(ok: false, error: _parseError(txt, r.statusCode), statusCode: r.statusCode);
    }
    final list = jsonDecode(txt) as List<dynamic>;
    if (list.isEmpty) return const ApiResult(ok: true, data: null);
    return ApiResult(
      ok: true,
      data: DashboardStats.fromSupabaseJson(list.first as Map<String, dynamic>),
    );
  }
}

// ============================================================
// Local Wi-Fi PC API Client (v4 compatibility)
// ============================================================

class LocalPosClient {
  static String _decode(http.Response res) => utf8.decode(res.bodyBytes);

  static String _friendlyErr(Object e, bool ar) {
    if (e is TimeoutException) {
      return ar
          ? 'انتهت مهلة الاتصال. تأكد من IP والواي فاي وجدار الحماية.'
          : 'Delai depasse. Verifiez l\'IP, le Wi-Fi et le pare-feu Windows (port 5000).';
    }
    if (e is SocketException) {
      return ar
          ? 'تعذر الوصول إلى الكمبيوتر. تأكد أن البرنامج مفتوح وعلى نفس الشبكة.'
          : 'PC inaccessible. Verifiez que HiroPOS DZ est ouvert sur le meme Wi-Fi.';
    }
    return e.toString();
  }

  static Future<ApiResult>> testConnection(AppConfig cfg) async {
    final base = cfg.normalizedLocalUrl;
    if (base.isEmpty) {
      return ApiResult(ok: false, error: cfg.isArabic ? 'أدخل IP الكمبيوتر.' : 'Saisissez l\'IP du PC.');
    }
    try {
      final ping = await http.get(Uri.parse('$base/api/ping')).timeout(const Duration(seconds: 5));
      if (ping.statusCode != 200) {
        return ApiResult(ok: false, error: 'Ping HTTP ${ping.statusCode}');
      }
      final st = await http
          .get(Uri.parse('$base/api/status'), headers: cfg.localHeaders)
          .timeout(const Duration(seconds: 5));
      final body = jsonDecode(_decode(st)) as Map<String, dynamic>;
      if (st.statusCode == 401) {
        return ApiResult(
          ok: false,
          error: cfg.isArabic ? 'رمز API غير صحيح!' : 'Cle API (X-Api-Key) incorrecte !',
        );
      }
      if (st.statusCode == 200 && body['ok'] == true) {
        return ApiResult(ok: true, data: body);
      }
      return ApiResult(ok: false, error: (body['error'] ?? 'HTTP ${st.statusCode}').toString());
    } catch (e) {
      return ApiResult(ok: false, error: _friendlyErr(e, cfg.isArabic));
    }
  }

  static Future<ApiResult<PosArticle?>> findByBarcode(AppConfig cfg, String barcode) async {
    try {
      final uri = Uri.parse('${cfg.normalizedLocalUrl}/api/article')
          .replace(queryParameters: {'barcode': barcode.trim()});
      final res = await http.get(uri, headers: cfg.localHeaders).timeout(const Duration(seconds: 6));
      if (res.statusCode == 404) return const ApiResult(ok: true, data: null);
      final body = jsonDecode(_decode(res)) as Map<String, dynamic>;
      if (res.statusCode == 200 && body['article'] != null) {
        return ApiResult(ok: true, data: PosArticle.fromLocalJson(body['article'] as Map<String, dynamic>));
      }
      return ApiResult(ok: false, error: (body['error'] ?? 'HTTP ${res.statusCode}').toString());
    } catch (e) {
      return ApiResult(ok: false, error: _friendlyErr(e, cfg.isArabic));
    }
  }

  static Future<ApiResult>> sendScanToCart(
    AppConfig cfg,
    String barcode,
    int qty,
  ) async {
    try {
      final res = await http
          .post(
            Uri.parse('${cfg.normalizedLocalUrl}/api/scan'),
            headers: cfg.localHeaders,
            body: jsonEncode({'barcode': barcode.trim(), 'qty': qty}),
          )
          .timeout(const Duration(seconds: 6));
      final body = jsonDecode(_decode(res)) as Map<String, dynamic>;
      if (res.statusCode == 200 && body['ok'] == true) {
        return ApiResult(ok: true, data: body);
      }
      return ApiResult(ok: false, error: (body['error'] ?? 'HTTP ${res.statusCode}').toString());
    } catch (e) {
      return ApiResult(ok: false, error: _friendlyErr(e, cfg.isArabic));
    }
  }

  static Future<ApiResult<List<PosArticle>>> getArticles(
    AppConfig cfg,
    String query,
    String filter,
  ) async {
    try {
      final uri = Uri.parse('${cfg.normalizedLocalUrl}/api/articles').replace(
        queryParameters: {'q': query, 'filter': filter, 'limit': '200'},
      );
      final res = await http.get(uri, headers: cfg.localHeaders).timeout(const Duration(seconds: 7));
      final body = jsonDecode(_decode(res)) as Map<String, dynamic>;
      if (res.statusCode == 200 && body['ok'] == true) {
        final items = (body['items'] as List<dynamic>? ?? [])
            .map((e) => PosArticle.fromLocalJson(e as Map<String, dynamic>))
            .toList();
        return ApiResult(ok: true, data: items);
      }
      return ApiResult(ok: false, error: (body['error'] ?? 'HTTP ${res.statusCode}').toString());
    } catch (e) {
      return ApiResult(ok: false, error: _friendlyErr(e, cfg.isArabic));
    }
  }

  static Future<ApiResult<List<PosClient>>> getClients(AppConfig cfg, String query) async {
    try {
      final uri = Uri.parse('${cfg.normalizedLocalUrl}/api/clients')
          .replace(queryParameters: {'q': query});
      final res = await http.get(uri, headers: cfg.localHeaders).timeout(const Duration(seconds: 7));
      final body = jsonDecode(_decode(res)) as Map<String, dynamic>;
      if (res.statusCode == 200 && body['ok'] == true) {
        final items = (body['items'] as List<dynamic>? ?? [])
            .map((e) => PosClient.fromLocalJson(e as Map<String, dynamic>))
            .toList();
        return ApiResult(ok: true, data: items);
      }
      return ApiResult(ok: false, error: (body['error'] ?? 'HTTP ${res.statusCode}').toString());
    } catch (e) {
      return ApiResult(ok: false, error: _friendlyErr(e, cfg.isArabic));
    }
  }

  static Future<ApiResult<DashboardStats?>> getDashboard(AppConfig cfg) async {
    try {
      final res = await http
          .get(Uri.parse('${cfg.normalizedLocalUrl}/api/dashboard'), headers: cfg.localHeaders)
          .timeout(const Duration(seconds: 7));
      final body = jsonDecode(_decode(res)) as Map<String, dynamic>;
      if (res.statusCode == 200 && body['ok'] == true) {
        return ApiResult(ok: true, data: DashboardStats.fromLocalJson(body));
      }
      return ApiResult(ok: false, error: (body['error'] ?? 'HTTP ${res.statusCode}').toString());
    } catch (e) {
      return ApiResult(ok: false, error: _friendlyErr(e, cfg.isArabic));
    }
  }
}

// ============================================================
// Root App & Home Shell
// ============================================================

class HiroPosApp extends StatefulWidget {
  const HiroPosApp({super.key});

  @override
  State<HiroPosApp> createState() => _HiroPosAppState();
}

class _HiroPosAppState extends State<HiroPosApp> {
  AppConfig _config = const AppConfig();
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _loadPrefs();
  }

  Future<void> _loadPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _config = AppConfig(
        mode: prefs.getString('app_mode') ?? 'cloud',
        isArabic: prefs.getBool('is_arabic') ?? false,
        autoSend: prefs.getBool('auto_send') ?? true,
        localUrl: prefs.getString('server_url') ?? 'http://192.168.1.25:5000',
        localApiKey: prefs.getString('api_key') ?? '',
        sbUrl: prefs.getString('sb_url') ?? '',
        sbKey: prefs.getString('sb_key') ?? '',
        sbEmail: prefs.getString('sb_email') ?? '',
        sbPassword: prefs.getString('sb_password') ?? '',
      );
      _loaded = true;
    });
  }

  Future<void> _saveConfig(AppConfig c) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('app_mode', c.mode);
    await prefs.setBool('is_arabic', c.isArabic);
    await prefs.setBool('auto_send', c.autoSend);
    await prefs.setString('server_url', c.normalizedLocalUrl.isEmpty ? c.localUrl : c.normalizedLocalUrl);
    await prefs.setString('api_key', c.localApiKey.trim());
    await prefs.setString('sb_url', c.normalizedSbUrl);
    await prefs.setString('sb_key', c.sbKey.trim());
    await prefs.setString('sb_email', c.sbEmail.trim());
    await prefs.setString('sb_password', c.sbPassword);
    setState(() => _config = c);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'HiroPOS DZ',
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0F766E)),
      ),
      home: _loaded
          ? Directionality(
              textDirection: _config.isArabic ? TextDirection.rtl : TextDirection.ltr,
              child: HomeShell(config: _config, onSaveConfig: _saveConfig),
            )
          : const Scaffold(body: Center(child: CircularProgressIndicator())),
    );
  }
}

class HomeShell extends StatefulWidget {
  final AppConfig config;
  final Future<void> Function(AppConfig) onSaveConfig;

  const HomeShell({
    super.key,
    required this.config,
    required this.onSaveConfig,
  });

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tabIndex = 1;
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _initialized = true;
      final configured = widget.config.isCloud
          ? widget.config.isCloudConfigured
          : widget.config.localApiKey.trim().isNotEmpty;
      _tabIndex = configured ? 1 : 3;
    }
  }

  @override
  Widget build(BuildContext context) {
    final ar = widget.config.isArabic;
    final cloud = widget.config.isCloud;

    Widget body;
    switch (_tabIndex) {
      case 0:
        body = ScannerTab(
          config: widget.config,
          onToggleAutoSend: (val) => widget.onSaveConfig(widget.config.copyWith(autoSend: val)),
        );
        break;
      case 1:
        body = StockTab(config: widget.config);
        break;
      case 2:
        body = ClientsDashboardTab(config: widget.config);
        break;
      default:
        body = SettingsTab(config: widget.config, onSaveConfig: widget.onSaveConfig);
    }

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF0F172A),
        foregroundColor: Colors.white,
        title: Row(
          children: [
            const Text('HiroPOS DZ', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: cloud ? const Color(0xFF0284C7) : const Color(0xFF16A34A),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                cloud ? (ar ? 'سحابي' : 'Cloud') : 'Wi-Fi',
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        actions: [
          TextButton.icon(
            onPressed: () => widget.onSaveConfig(widget.config.copyWith(isArabic: !ar)),
            icon: const Icon(Icons.language, color: Colors.white, size: 18),
            label: Text(
              ar ? 'FR' : 'عربي',
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
      body: body,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tabIndex,
        onDestinationSelected: (idx) => setState(() => _tabIndex = idx),
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.qr_code_scanner),
            label: ar ? 'الماسح' : 'Scanner',
          ),
          NavigationDestination(
            icon: const Icon(Icons.inventory_2_outlined),
            label: ar ? 'المنتجات' : 'Produits',
          ),
          NavigationDestination(
            icon: const Icon(Icons.bar_chart_rounded),
            label: ar ? 'الحصيلة/الديون' : 'Bilan/Clients',
          ),
          NavigationDestination(
            icon: const Icon(Icons.settings_outlined),
            label: ar ? 'الإعدادات' : 'Config',
          ),
        ],
      ),
    );
  }
}

// ============================================================
// Dedicated Simple Barcode Scanner Modal (used inside Add Product form)
// ============================================================

class QuickBarcodeScanPage extends StatefulWidget {
  final bool isArabic;

  const QuickBarcodeScanPage({super.key, required this.isArabic});

  @override
  State<QuickBarcodeScanPage> createState() => _QuickBarcodeScanPageState();
}

class _QuickBarcodeScanPageState extends State<QuickBarcodeScanPage> {
  final GlobalKey _key = GlobalKey(debugLabel: 'QUICK_SCAN');
  QRViewController? _ctrl;
  StreamSubscription<Barcode>? _sub;
  bool _popped = false;

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ar = widget.isArabic;
    return Scaffold(
      appBar: AppBar(
        title: Text(ar ? 'امسح الباركود' : 'Scanner un code-barres'),
        backgroundColor: const Color(0xFF0F172A),
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.flash_on),
            onPressed: () => _ctrl?.toggleFlash(),
          ),
        ],
      ),
      body: QRView(
        key: _key,
        onQRViewCreated: (c) {
          _ctrl = c;
          _sub?.cancel();
          _sub = c.scannedDataStream.listen((data) {
            final code = (data.code ?? '').trim();
            if (code.isNotEmpty && !_popped && mounted) {
              _popped = true;
              Navigator.of(context).pop(code);
            }
          });
        },
        overlay: QrScannerOverlayShape(
          borderColor: const Color(0xFF38BDF8),
          borderRadius: 12,
          borderLength: 28,
          borderWidth: 6,
          cutOutWidth: 260,
          cutOutHeight: 140,
        ),
      ),
    );
  }
}

// ============================================================
// Add / Edit Product Page (Supabase Cloud)
// ============================================================

class ProductEditorPage extends StatefulWidget {
  final AppConfig config;
  final PosArticle? existing;
  final String? initialBarcode;

  const ProductEditorPage({
    super.key,
    required this.config,
    this.existing,
    this.initialBarcode,
  });

  @override
  State<ProductEditorPage> createState() => _ProductEditorPageState();
}

class _ProductEditorPageState extends State<ProductEditorPage> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _bcCtrl;
  late TextEditingController _nameCtrl;
  late TextEditingController _familyCtrl;
  late TextEditingController _buyCtrl;
  late TextEditingController _sellCtrl;
  late TextEditingController _whoCtrl;
  late TextEditingController _qtyCtrl;
  late TextEditingController _minCtrl;
  late TextEditingController _expCtrl;
  bool _saving = false;
  String _error = '';

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _bcCtrl = TextEditingController(text: e?.barcode ?? widget.initialBarcode ?? '');
    _nameCtrl = TextEditingController(text: e?.name ?? '');
    _familyCtrl = TextEditingController(text: e?.family ?? 'عام');
    _buyCtrl = TextEditingController(
      text: e != null && e.buyPrice > 0 ? e.buyPrice.toStringAsFixed(2) : '',
    );
    _sellCtrl = TextEditingController(
      text: e != null ? e.sellPrice.toStringAsFixed(2) : '',
    );
    _whoCtrl = TextEditingController(
      text: e != null && e.wholesalePrice > 0 ? e.wholesalePrice.toStringAsFixed(2) : '',
    );
    _qtyCtrl = TextEditingController(text: e != null ? e.qty.toString() : '1');
    _minCtrl = TextEditingController(text: e != null ? e.minStock.toString() : '5');
    _expCtrl = TextEditingController(text: e?.expiryDate ?? '');
  }

  @override
  void dispose() {
    _bcCtrl.dispose();
    _nameCtrl.dispose();
    _familyCtrl.dispose();
    _buyCtrl.dispose();
    _sellCtrl.dispose();
    _whoCtrl.dispose();
    _qtyCtrl.dispose();
    _minCtrl.dispose();
    _expCtrl.dispose();
    super.dispose();
  }

  double? _parseOptDouble(String raw) {
    final s = raw.trim().replaceAll(',', '.');
    if (s.isEmpty) return null;
    return double.tryParse(s);
  }

  Future<void> _save() async {
    final ar = widget.config.isArabic;
    if (!_formKey.currentState!.validate()) return;

    final sell = _parseOptDouble(_sellCtrl.text);
    final qty = int.tryParse(_qtyCtrl.text.trim());
    if (sell == null || sell < 0) {
      setState(() => _error = ar ? 'سعر البيع غير صالح.' : 'Prix de vente invalide.');
      return;
    }
    if (qty == null || qty < 0) {
      setState(() => _error = ar ? 'الكمية غير صالحة.' : 'Quantite invalide.');
      return;
    }

    final buy = _parseOptDouble(_buyCtrl.text);
    final who = _parseOptDouble(_whoCtrl.text) ?? 0.0;
    final minStock = int.tryParse(_minCtrl.text.trim()) ?? 5;

    setState(() {
      _saving = true;
      _error = '';
    });

    final res = await SupabaseCloudClient.saveProduct(
      cfg: widget.config,
      barcode: _bcCtrl.text.trim(),
      name: _nameCtrl.text.trim(),
      family: _familyCtrl.text.trim(),
      buyPrice: buy,
      existingBuyPriceForPreview: widget.existing?.buyPrice ?? 0.0,
      sellPrice: sell,
      wholesalePrice: who,
      qty: qty,
      minStock: minStock,
      expiryDate: _expCtrl.text.trim(),
    );

    if (!mounted) return;
    setState(() => _saving = false);

    if (res.ok) {
      Navigator.of(context).pop(true);
    } else {
      setState(() => _error = res.error);
    }
  }

  Future<void> _confirmDelete() async {
    final ar = widget.config.isArabic;
    final e = widget.existing;
    if (e == null) return;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ar ? 'تأكيد الحذف' : 'Confirmer la suppression'),
        content: Text(
          ar
              ? 'هل تريد حذف "${e.name}"؟ سيُحذف من الكمبيوتر أيضاً عند المزامنة.'
              : 'Supprimer "${e.name}" ? Il sera aussi supprime sur le PC lors de la synchro.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(ar ? 'إلغاء' : 'Annuler'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(ar ? 'حذف' : 'Supprimer'),
          ),
        ],
      ),
    );

    if (ok != true || !mounted) return;
    setState(() => _saving = true);
    final res = await SupabaseCloudClient.deleteProduct(widget.config, e.barcode);
    if (!mounted) return;
    setState(() => _saving = false);
    if (res.ok) {
      Navigator.of(context).pop(true);
    } else {
      setState(() => _error = res.error);
    }
  }

  Future<void> _scanBarcodeIntoField() async {
    final code = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => QuickBarcodeScanPage(isArabic: widget.config.isArabic),
      ),
    );
    if (code != null && code.isNotEmpty) {
      setState(() => _bcCtrl.text = code);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ar = widget.config.isArabic;
    return Directionality(
      textDirection: ar ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: const Color(0xFF0F172A),
          foregroundColor: Colors.white,
          title: Text(
            _isEdit
                ? (ar ? 'تعديل المنتج' : 'Modifier le produit')
                : (ar ? 'إضافة منتج جديد' : 'Nouveau produit'),
          ),
          actions: [
            if (_isEdit)
              IconButton(
                icon: const Icon(Icons.delete_outline, color: Color(0xFFFCA5A5)),
                onPressed: _saving ? null : _confirmDelete,
              ),
          ],
        ),
        body: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(14),
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _bcCtrl,
                      readOnly: _isEdit,
                      textDirection: TextDirection.ltr,
                      decoration: InputDecoration(
                        labelText: ar ? 'الباركود *' : 'Code-barres *',
                        border: const OutlineInputBorder(),
                        filled: _isEdit,
                        fillColor: _isEdit ? const Color(0xFFF1F5F9) : null,
                      ),
                      validator: (v) =>
                          (v == null || v.trim().isEmpty) ? (ar ? 'مطلوب' : 'Obligatoire') : null,
                    ),
                  ),
                  if (!_isEdit) ...[
                    const SizedBox(width: 8),
                    IconButton.filled(
                      onPressed: _scanBarcodeIntoField,
                      icon: const Icon(Icons.qr_code_scanner),
                      tooltip: ar ? 'مسح' : 'Scanner',
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _nameCtrl,
                decoration: InputDecoration(
                  labelText: ar ? 'اسم المنتج (عربي / فرنسي) *' : 'Nom du produit *',
                  border: const OutlineInputBorder(),
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? (ar ? 'مطلوب' : 'Obligatoire') : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _familyCtrl,
                decoration: InputDecoration(
                  labelText: ar ? 'العائلة / الصنف' : 'Famille / Categorie',
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _buyCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: ar ? 'سعر الشراء (اختياري)' : 'Prix achat (opt.)',
                        border: const OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _sellCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: ar ? 'سعر البيع (دج) *' : 'Prix detail (DA) *',
                        border: const OutlineInputBorder(),
                      ),
                      validator: (v) =>
                          (v == null || v.trim().isEmpty) ? (ar ? 'مطلوب' : 'Obligatoire') : null,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _whoCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: ar ? 'سعر الجملة (اختياري)' : 'Prix gros (opt.)',
                        border: const OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _qtyCtrl,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: ar ? 'الكمية في المخزون *' : 'Quantite stock *',
                        border: const OutlineInputBorder(),
                      ),
                      validator: (v) =>
                          (v == null || v.trim().isEmpty) ? (ar ? 'مطلوب' : 'Obligatoire') : null,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _minCtrl,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: ar ? 'تنبيه النقص' : 'Alerte min',
                        border: const OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _expCtrl,
                      textDirection: TextDirection.ltr,
                      decoration: InputDecoration(
                        labelText: ar ? 'الصلاحية (EXP)' : 'Expiration (EXP)',
                        hintText: '2027-02-15 / 02/2027',
                        border: const OutlineInputBorder(),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (_error.isNotEmpty)
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEE2E2),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    _error,
                    style: const TextStyle(color: Color(0xFFB91C1C), fontWeight: FontWeight.bold),
                  ),
                ),
              Container(
                padding: const EdgeInsets.all(10),
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(
                  color: const Color(0xFFDBEAFE),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  ar
                      ? 'يُحفظ التعديل فوراً في السحابة، ويُطبَّق تلقائياً على قاعدة بيانات الكمبيوتر بمجرد فتح HiroPOS DZ مع الإنترنت.'
                      : 'La modification est enregistree tout de suite dans le cloud, puis appliquee automatiquement sur le PC des que HiroPOS DZ est connecte.',
                  style: const TextStyle(fontSize: 12.5, color: Color(0xFF1E3A8A)),
                ),
              ),
              ElevatedButton.icon(
                onPressed: _saving ? null : _save,
                icon: _saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.cloud_upload),
                label: Text(
                  _isEdit
                      ? (ar ? 'حفظ التعديلات' : 'Enregistrer les modifications')
                      : (ar ? 'إضافة المنتج الآن' : 'Ajouter ce produit'),
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0F766E),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================
// Tab 1: Scanner (Cloud: Lookup / Edit / Add  |  Local: Live POS Cart)
// ============================================================

class ScannerTab extends StatefulWidget {
  final AppConfig config;
  final Future<void> Function(bool) onToggleAutoSend;

  const ScannerTab({
    super.key,
    required this.config,
    required this.onToggleAutoSend,
  });

  @override
  State<ScannerTab> createState() => _ScannerTabState();
}

class _ScannerTabState extends State<ScannerTab> {
  final GlobalKey _qrKey = GlobalKey(debugLabel: 'QR');
  final TextEditingController _manualCtrl = TextEditingController();
  QRViewController? _controller;
  StreamSubscription<Barcode>? _scanSub;

  bool _cameraPaused = false;
  bool _flashOn = false;
  bool _busy = false;
  int _qty = 1;
  String _lastCode = '';
  DateTime _lastScanAt = DateTime.fromMillisecondsSinceEpoch(0);
  PosArticle? _lastArticle;
  String _notFoundBarcode = '';
  String _statusMsg = '';
  bool _statusError = false;

  @override
  void reassemble() {
    super.reassemble();
    if (Platform.isAndroid) _controller?.pauseCamera();
  }

  @override
  void dispose() {
    _scanSub?.cancel();
    _manualCtrl.dispose();
    super.dispose();
  }

  void _onQRViewCreated(QRViewController controller) {
    _controller = controller;
    _scanSub?.cancel();
    _scanSub = controller.scannedDataStream.listen((scanData) {
      final code = (scanData.code ?? '').trim();
      if (code.isEmpty) return;
      final now = DateTime.now();
      if (code == _lastCode && now.difference(_lastScanAt).inMilliseconds < 2200) {
        return;
      }
      if (_busy) return;
      _lastCode = code;
      _lastScanAt = now;
      _processBarcode(code);
    });
  }

  Future<void> _processBarcode(String barcode) async {
    final ar = widget.config.isArabic;
    setState(() {
      _busy = true;
      _statusError = false;
      _notFoundBarcode = '';
      _statusMsg = ar ? 'جاري البحث: $barcode ...' : 'Recherche : $barcode ...';
    });

    if (widget.config.isCloud) {
      final res = await SupabaseCloudClient.findByBarcode(widget.config, barcode);
      if (!mounted) return;
      if (!res.ok) {
        setState(() {
          _busy = false;
          _lastArticle = null;
          _statusError = true;
          _statusMsg = res.error;
        });
      } else if (res.data == null) {
        setState(() {
          _busy = false;
          _lastArticle = null;
          _notFoundBarcode = barcode;
          _statusError = true;
          _statusMsg = ar
              ? 'المنتج غير موجود ($barcode) — يمكنك إضافته الآن.'
              : 'Produit introuvable ($barcode) — vous pouvez l\'ajouter.';
        });
      } else {
        setState(() {
          _busy = false;
          _lastArticle = res.data;
          _statusError = false;
          _statusMsg = ar ? 'تم العثور على المنتج.' : 'Produit trouve.';
        });
      }
      return;
    }

    if (widget.config.localApiKey.trim().isEmpty) {
      setState(() {
        _busy = false;
        _statusError = true;
        _statusMsg = ar
            ? 'أدخل رمز API أولاً في الإعدادات.'
            : 'Configurez l\'IP et la cle API dans Config.';
      });
      return;
    }

    if (widget.config.autoSend) {
      final res = await LocalPosClient.sendScanToCart(widget.config, barcode, _qty);
      if (!mounted) return;
      if (res.ok && res.data != null) {
        final artJson = res.data!['article'] as Map<String, dynamic>?;
        final addedQty = (res.data!['addedQty'] as num?)?.toInt() ?? _qty;
        setState(() {
          _busy = false;
          _lastArticle = artJson != null ? PosArticle.fromLocalJson(artJson) : null;
          _statusError = false;
          _statusMsg = ar
              ? 'تم الإرسال إلى الكاشير (×$addedQty): ${_lastArticle?.name ?? barcode}'
              : 'Envoye a la caisse (×$addedQty) : ${_lastArticle?.name ?? barcode}';
        });
      } else {
        setState(() {
          _busy = false;
          _statusError = true;
          _statusMsg = res.error;
        });
      }
    } else {
      final res = await LocalPosClient.findByBarcode(widget.config, barcode);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _lastArticle = res.data;
        _statusError = !res.ok || res.data == null;
        _statusMsg = !res.ok
            ? res.error
            : (res.data == null
                ? (ar ? 'غير موجود.' : 'Article introuvable.')
                : (ar ? 'تم العثور على المنتج.' : 'Article trouve.'));
      });
    }
  }

  Future<void> _openEditor({PosArticle? article, String? barcode}) async {
    await _controller?.pauseCamera();
    if (!mounted) return;
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => ProductEditorPage(
          config: widget.config,
          existing: article,
          initialBarcode: barcode,
        ),
      ),
    );
    if (mounted && !_cameraPaused) {
      await _controller?.resumeCamera();
    }
    if (saved == true && mounted) {
      final bc = article?.barcode ?? barcode ?? '';
      if (bc.isNotEmpty) _processBarcode(bc);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ar = widget.config.isArabic;
    final cur = ar ? 'دج' : 'DA';
    final cloud = widget.config.isCloud;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: SizedBox(
              height: 220,
              child: Stack(
                children: [
                  QRView(
                    key: _qrKey,
                    onQRViewCreated: _onQRViewCreated,
                    overlay: QrScannerOverlayShape(
                      borderColor: const Color(0xFF38BDF8),
                      borderRadius: 12,
                      borderLength: 28,
                      borderWidth: 6,
                      cutOutWidth: 260,
                      cutOutHeight: 135,
                    ),
                  ),
                  Positioned(
                    bottom: 8,
                    right: 8,
                    child: Row(
                      children: [
                        FloatingActionButton.small(
                          heroTag: 'flash',
                          backgroundColor: Colors.black54,
                          foregroundColor: Colors.white,
                          onPressed: () async {
                            await _controller?.toggleFlash();
                            final st = await _controller?.getFlashStatus();
                            if (mounted) setState(() => _flashOn = st ?? false);
                          },
                          child: Icon(_flashOn ? Icons.flash_on : Icons.flash_off),
                        ),
                        const SizedBox(width: 8),
                        FloatingActionButton.small(
                          heroTag: 'pause',
                          backgroundColor: Colors.black54,
                          foregroundColor: Colors.white,
                          onPressed: () async {
                            if (_cameraPaused) {
                              await _controller?.resumeCamera();
                            } else {
                              await _controller?.pauseCamera();
                            }
                            if (mounted) setState(() => _cameraPaused = !_cameraPaused);
                          },
                          child: Icon(_cameraPaused ? Icons.play_arrow : Icons.pause),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _manualCtrl,
                  decoration: InputDecoration(
                    hintText: ar ? 'أدخل الباركود يدوياً...' : 'Code-barres manuel...',
                    isDense: true,
                    border: const OutlineInputBorder(),
                    prefixIcon: const Icon(Icons.keyboard),
                  ),
                  onSubmitted: (v) {
                    if (v.trim().isNotEmpty) {
                      _processBarcode(v.trim());
                      _manualCtrl.clear();
                    }
                  },
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton(
                onPressed: _busy
                    ? null
                    : () {
                        final v = _manualCtrl.text.trim();
                        if (v.isNotEmpty) {
                          _processBarcode(v);
                          _manualCtrl.clear();
                        }
                      },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0F766E),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                ),
                child: const Icon(Icons.search),
              ),
            ],
          ),
          if (!cloud) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Text(ar ? 'الكمية:' : 'Qte :', style: const TextStyle(fontWeight: FontWeight.bold)),
                IconButton(
                  onPressed: _qty > 1 ? () => setState(() => _qty--) : null,
                  icon: const Icon(Icons.remove_circle_outline),
                ),
                Text('$_qty', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                IconButton(
                  onPressed: () => setState(() => _qty++),
                  icon: const Icon(Icons.add_circle_outline),
                ),
                const Spacer(),
                Text(ar ? 'إرسال تلقائي' : 'Envoi auto', style: const TextStyle(fontSize: 12.5)),
                Switch(value: widget.config.autoSend, onChanged: widget.onToggleAutoSend),
              ],
            ),
          ] else
            const SizedBox(height: 10),
          if (_statusMsg.isNotEmpty)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: _statusError ? const Color(0xFFFEE2E2) : const Color(0xFFDCFCE7),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                _statusMsg,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: _statusError ? const Color(0xFFB91C1C) : const Color(0xFF166534),
                ),
              ),
            ),
          if (cloud && _notFoundBarcode.isNotEmpty)
            ElevatedButton.icon(
              onPressed: () => _openEditor(barcode: _notFoundBarcode),
              icon: const Icon(Icons.add_circle_outline),
              label: Text(
                ar
                    ? 'إضافة هذا المنتج ($_notFoundBarcode)'
                    : 'Ajouter ce produit ($_notFoundBarcode)',
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF16A34A),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 13),
              ),
            ),
          if (_lastArticle != null)
            Card(
              elevation: 2,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _lastArticle!.name,
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 4),
                    Text('${ar ? "الباركود" : "Code"} : ${_lastArticle!.barcode}'),
                    const Divider(),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        Chip(
                          label: Text(
                            '${ar ? "بيع" : "Detail"} : ${_lastArticle!.sellPrice.toStringAsFixed(2)} $cur',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                        if (_lastArticle!.wholesalePrice > 0)
                          Chip(label: Text('${ar ? "جملة" : "Gros"} : ${_lastArticle!.wholesalePrice.toStringAsFixed(2)} $cur')),
                        Chip(
                          backgroundColor: _lastArticle!.isLowStock
                              ? const Color(0xFFFEE2E2)
                              : const Color(0xFFDBEAFE),
                          label: Text('${ar ? "المخزون" : "Stock"} : ${_lastArticle!.qty}'),
                        ),
                        if (_lastArticle!.expiryDate.isNotEmpty)
                          Chip(
                            backgroundColor: const Color(0xFFFEF3C7),
                            label: Text('EXP : ${_lastArticle!.expiryDate}'),
                          ),
                        if (_lastArticle!.isPendingSync)
                          Chip(
                            backgroundColor: const Color(0xFFFDE68A),
                            label: Text(ar ? 'بانتظار الكمبيوتر' : 'En attente PC'),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    if (cloud)
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: () => _openEditor(article: _lastArticle),
                          icon: const Icon(Icons.edit),
                          label: Text(ar ? 'تعديل هذا المنتج' : 'Modifier ce produit'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF0284C7),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                        ),
                      )
                    else if (!widget.config.autoSend)
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: _busy
                              ? null
                              : () async {
                                  final res = await LocalPosClient.sendScanToCart(
                                      widget.config, _lastArticle!.barcode, _qty);
                                  if (!mounted) return;
                                  setState(() {
                                    _statusError = !res.ok;
                                    _statusMsg = res.ok
                                        ? (ar ? 'تم الإرسال إلى الكاشير (×$_qty)' : 'Envoye a la caisse (×$_qty)')
                                        : res.error;
                                  });
                                },
                          icon: const Icon(Icons.add_shopping_cart),
                          label: Text(ar ? 'إرسال إلى الكاشير (×$_qty)' : 'Envoyer en caisse (×$_qty)'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF16A34A),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ============================================================
// Tab 2: Stock & Products (Consult + Add + Edit in Cloud mode)
// ============================================================

class StockTab extends StatefulWidget {
  final AppConfig config;

  const StockTab({super.key, required this.config});

  @override
  State<StockTab> createState() => _StockTabState();
}

class _StockTabState extends State<StockTab> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _filter = 'all';
  bool _loading = false;
  String _error = '';
  List<PosArticle> _items = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant StockTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.config.mode != widget.config.mode ||
        oldWidget.config.sbUrl != widget.config.sbUrl ||
        oldWidget.config.localUrl != widget.config.localUrl) {
      _load();
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = '';
    });

    final res = widget.config.isCloud
        ? await SupabaseCloudClient.getArticles(widget.config, _searchCtrl.text.trim(), _filter)
        : await LocalPosClient.getArticles(widget.config, _searchCtrl.text.trim(), _filter);

    if (!mounted) return;
    setState(() {
      _loading = false;
      if (res.ok && res.data != null) {
        _items = res.data!;
      } else {
        _error = res.error;
      }
    });
  }

  Future<void> _openEditor({PosArticle? existing}) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => ProductEditorPage(config: widget.config, existing: existing),
      ),
    );
    if (saved == true) _load();
  }

  @override
  Widget build(BuildContext context) {
    final ar = widget.config.isArabic;
    final cur = ar ? 'دج' : 'DA';
    final cloud = widget.config.isCloud;
    final pendingCount = _items.where((x) => x.isPendingSync).length;

    return Scaffold(
      floatingActionButton: cloud
          ? FloatingActionButton.extended(
              onPressed: () => _openEditor(),
              backgroundColor: const Color(0xFF0F766E),
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add),
              label: Text(ar ? 'منتج جديد' : 'Ajouter'),
            )
          : null,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _searchCtrl,
                    decoration: InputDecoration(
                      hintText: ar ? 'بحث بالاسم أو الباركود...' : 'Rechercher nom ou code-barres...',
                      isDense: true,
                      prefixIcon: const Icon(Icons.search),
                      border: const OutlineInputBorder(),
                    ),
                    onSubmitted: (_) => _load(),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(onPressed: _load, icon: const Icon(Icons.refresh)),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  ChoiceChip(
                    label: Text(ar ? 'الكل' : 'Tous'),
                    selected: _filter == 'all',
                    onSelected: (_) {
                      _filter = 'all';
                      _load();
                    },
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: Text(ar ? 'مخزون منخفض' : 'Stock faible'),
                    selected: _filter == 'low',
                    onSelected: (_) {
                      _filter = 'low';
                      _load();
                    },
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: Text(ar ? 'صلاحية 30 يوم' : 'EXP 30j'),
                    selected: _filter == 'exp',
                    onSelected: (_) {
                      _filter = 'exp';
                      _load();
                    },
                  ),
                  if (cloud) ...[
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: Text(ar ? 'بانتظار PC' : 'En attente PC'),
                      selected: _filter == 'pending',
                      onSelected: (_) {
                        _filter = 'pending';
                        _load();
                      },
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (cloud && pendingCount > 0)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(12, 6, 12, 2),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF3C7),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                ar
                    ? '⏳ يوجد $pendingCount تعديل/منتج بانتظار مزامنة الكمبيوتر.'
                    : '⏳ $pendingCount modification(s) en attente de synchro PC.',
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: Color(0xFF92400E)),
              ),
            ),
          if (_loading) const LinearProgressIndicator(),
          if (_error.isNotEmpty)
            Padding(
              padding: const EdgeInsets.all(14),
              child: Text(_error, style: const TextStyle(color: Color(0xFFB91C1C), fontWeight: FontWeight.bold)),
            ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _load,
              child: _items.isEmpty && !_loading && _error.isEmpty
                  ? ListView(
                      children: [
                        const SizedBox(height: 80),
                        Center(child: Text(ar ? 'لا توجد منتجات.' : 'Aucun produit trouve.')),
                      ],
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.only(bottom: 84),
                      itemCount: _items.length,
                      itemBuilder: (ctx, idx) {
                        final a = _items[idx];
                        return Card(
                          margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                          child: ListTile(
                            onTap: cloud ? () => _openEditor(existing: a) : null,
                            title: Row(
                              children: [
                                Expanded(
                                  child: Text(a.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                                ),
                                if (a.isPendingSync)
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFFDE68A),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      ar ? 'بانتظار PC' : 'En attente',
                                      style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF92400E)),
                                    ),
                                  ),
                              ],
                            ),
                            subtitle: Text(
                              '${a.barcode}\n'
                              '${a.sellPrice.toStringAsFixed(2)} $cur'
                              '${a.wholesalePrice > 0 ? " | ${ar ? "جملة" : "Gros"}: ${a.wholesalePrice.toStringAsFixed(2)}" : ""}'
                              '${a.expiryDate.isNotEmpty ? " | EXP: ${a.expiryDate}" : ""}',
                            ),
                            isThreeLine: true,
                            leading: CircleAvatar(
                              backgroundColor: a.isLowStock
                                  ? const Color(0xFFFEE2E2)
                                  : const Color(0xFFDBEAFE),
                              child: Text(
                                '${a.qty}',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: a.isLowStock
                                      ? const Color(0xFFB91C1C)
                                      : const Color(0xFF1D4ED8),
                                ),
                              ),
                            ),
                            trailing: cloud
                                ? IconButton(
                                    icon: const Icon(Icons.edit, color: Color(0xFF0284C7)),
                                    onPressed: () => _openEditor(existing: a),
                                  )
                                : IconButton(
                                    icon: const Icon(Icons.add_shopping_cart, color: Color(0xFF0F766E)),
                                    onPressed: a.qty > 0
                                        ? () async {
                                            final r = await LocalPosClient.sendScanToCart(
                                                widget.config, a.barcode, 1);
                                            if (!mounted) return;
                                            ScaffoldMessenger.of(context).showSnackBar(
                                              SnackBar(
                                                backgroundColor: r.ok ? const Color(0xFF166534) : const Color(0xFFB91C1C),
                                                content: Text(r.ok
                                                    ? (ar ? 'تمت الإضافة: ${a.name}' : 'Ajoute en caisse : ${a.name}')
                                                    : r.error),
                                              ),
                                            );
                                          }
                                        : null,
                                  ),
                          ),
                        );
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// Tab 3: Dashboard KPIs + Client Debts
// ============================================================

class ClientsDashboardTab extends StatefulWidget {
  final AppConfig config;

  const ClientsDashboardTab({super.key, required this.config});

  @override
  State<ClientsDashboardTab> createState() => _ClientsDashboardTabState();
}

class _ClientsDashboardTabState extends State<ClientsDashboardTab> {
  final TextEditingController _searchCtrl = TextEditingController();
  DashboardStats? _stats;
  List<PosClient> _clients = [];
  bool _loading = false;
  String _error = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = '';
    });

    final dRes = widget.config.isCloud
        ? await SupabaseCloudClient.getDashboard(widget.config)
        : await LocalPosClient.getDashboard(widget.config);
    final cRes = widget.config.isCloud
        ? await SupabaseCloudClient.getClients(widget.config, _searchCtrl.text.trim())
        : await LocalPosClient.getClients(widget.config, _searchCtrl.text.trim());

    if (!mounted) return;
    setState(() {
      _loading = false;
      if (dRes.ok) _stats = dRes.data;
      if (cRes.ok && cRes.data != null) _clients = cRes.data!;
      if (!dRes.ok) {
        _error = dRes.error;
      } else if (!cRes.ok) {
        _error = cRes.error;
      }
    });
  }

  Widget _kpi(String title, String value, Color accent) => Expanded(
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontSize: 11.5, color: Colors.black54)),
                const SizedBox(height: 4),
                Text(value, style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: accent)),
              ],
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final ar = widget.config.isArabic;
    final cur = ar ? 'دج' : 'DA';

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          if (_loading) const LinearProgressIndicator(),
          if (_error.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(_error, style: const TextStyle(color: Color(0xFFB91C1C), fontWeight: FontWeight.bold)),
            ),
          if (_stats != null) ...[
            if (_stats!.syncedAt.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  '${ar ? "آخر مزامنة للكمبيوتر:" : "Derniere synchro PC :"} ${_formatSyncedAt(_stats!.syncedAt)}',
                  style: const TextStyle(fontSize: 12, color: Colors.black54),
                ),
              ),
            Row(
              children: [
                _kpi(ar ? 'مبيعات اليوم' : 'CA Aujourd\'hui', '${_stats!.caToday.toStringAsFixed(0)} $cur', const Color(0xFF1D4ED8)),
                _kpi(ar ? 'صافي الربح' : 'Benefice Net', '${_stats!.profitToday.toStringAsFixed(0)} $cur', const Color(0xFF16A34A)),
              ],
            ),
            Row(
              children: [
                _kpi(ar ? 'ديون الزبائن' : 'Credits Clients', '${_stats!.clientDebt.toStringAsFixed(0)} $cur', const Color(0xFFDC2626)),
                _kpi(ar ? 'نقص / صلاحية' : 'Alertes Stock/EXP', '${_stats!.lowStockCount} / ${_stats!.expiringCount}', const Color(0xFFD97706)),
              ],
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchCtrl,
                  decoration: InputDecoration(
                    hintText: ar ? 'بحث عن زبون...' : 'Rechercher client...',
                    isDense: true,
                    prefixIcon: const Icon(Icons.person_search),
                    border: const OutlineInputBorder(),
                  ),
                  onSubmitted: (_) => _load(),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(onPressed: _load, icon: const Icon(Icons.refresh)),
            ],
          ),
          const SizedBox(height: 8),
          for (final c in _clients)
            Card(
              child: ListTile(
                leading: const CircleAvatar(child: Icon(Icons.person)),
                title: Text(c.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text('${c.phone}  ${c.address}'.trim()),
                trailing: Text(
                  '${c.debt.toStringAsFixed(2)} $cur',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: c.debt > 0 ? const Color(0xFFDC2626) : const Color(0xFF166534),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ============================================================
// Tab 4: Settings (Switch between Cloud Supabase and Local Wi-Fi)
// ============================================================

class SettingsTab extends StatefulWidget {
  final AppConfig config;
  final Future<void> Function(AppConfig) onSaveConfig;

  const SettingsTab({
    super.key,
    required this.config,
    required this.onSaveConfig,
  });

  @override
  State<SettingsTab> createState() => _SettingsTabState();
}

class _SettingsTabState extends State<SettingsTab> {
  late String _mode;
  late TextEditingController _sbUrlCtrl;
  late TextEditingController _sbKeyCtrl;
  late TextEditingController _sbEmailCtrl;
  late TextEditingController _sbPassCtrl;
  late TextEditingController _localUrlCtrl;
  late TextEditingController _localKeyCtrl;

  bool _testing = false;
  bool _diagOk = false;
  String _diagMsg = '';

  @override
  void initState() {
    super.initState();
    _mode = widget.config.mode;
    _sbUrlCtrl = TextEditingController(text: widget.config.sbUrl);
    _sbKeyCtrl = TextEditingController(text: widget.config.sbKey);
    _sbEmailCtrl = TextEditingController(text: widget.config.sbEmail);
    _sbPassCtrl = TextEditingController(text: widget.config.sbPassword);
    _localUrlCtrl = TextEditingController(text: widget.config.localUrl);
    _localKeyCtrl = TextEditingController(text: widget.config.localApiKey);
  }

  @override
  void dispose() {
    _sbUrlCtrl.dispose();
    _sbKeyCtrl.dispose();
    _sbEmailCtrl.dispose();
    _sbPassCtrl.dispose();
    _localUrlCtrl.dispose();
    _localKeyCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveAndTest() async {
    final ar = widget.config.isArabic;
    final nextCfg = widget.config.copyWith(
      mode: _mode,
      sbUrl: _sbUrlCtrl.text.trim(),
      sbKey: _sbKeyCtrl.text.trim(),
      sbEmail: _sbEmailCtrl.text.trim(),
      sbPassword: _sbPassCtrl.text,
      localUrl: _localUrlCtrl.text.trim(),
      localApiKey: _localKeyCtrl.text.trim(),
    );

    await widget.onSaveConfig(nextCfg);
    _sbUrlCtrl.text = nextCfg.normalizedSbUrl;
    _localUrlCtrl.text = nextCfg.normalizedLocalUrl.isEmpty ? nextCfg.localUrl : nextCfg.normalizedLocalUrl;

    setState(() {
      _testing = true;
      _diagMsg = '';
    });

    final res = _mode == 'cloud'
        ? await SupabaseCloudClient.testConnection(nextCfg)
        : await LocalPosClient.testConnection(nextCfg);

    if (!mounted) return;
    setState(() {
      _testing = false;
      _diagOk = res.ok;
      if (res.ok && res.data != null) {
        final shop = (res.data!['shop'] ?? '').toString();
        final count = res.data!['articlesCount'] ?? 0;
        _diagMsg = ar
            ? 'متصل بنجاح ✅\n${shop.isNotEmpty ? "المحل: $shop\n" : ""}عدد المنتجات: $count'
            : 'Connecte avec succes ✅\n${shop.isNotEmpty ? "Magasin : $shop\n" : ""}Produits : $count';
      } else {
        _diagMsg = res.error;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final ar = widget.config.isArabic;
    final isCloud = _mode == 'cloud';

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  ar ? 'اختر طريقة الاتصال:' : 'Mode de connexion :',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: ChoiceChip(
                        label: Center(child: Text(ar ? '☁️ عن بعد (Supabase)' : '☁️ Distance (Supabase)')),
                        selected: isCloud,
                        onSelected: (_) => setState(() {
                          _mode = 'cloud';
                          _diagMsg = '';
                        }),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ChoiceChip(
                        label: Center(child: Text(ar ? '📶 واي فاي (PC)' : '📶 Wi-Fi local (PC)')),
                        selected: !isCloud,
                        onSelected: (_) => setState(() {
                          _mode = 'local';
                          _diagMsg = '';
                        }),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (isCloud) ...[
                  Text(
                    ar ? 'بيانات حساب Supabase للمتجر' : 'Compte Supabase du magasin',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _sbUrlCtrl,
                    textDirection: TextDirection.ltr,
                    decoration: InputDecoration(
                      labelText: ar ? 'رابط المشروع (Project URL)' : 'URL Supabase (Project URL)',
                      hintText: 'https://xxxxx.supabase.co',
                      border: const OutlineInputBorder(),
                      prefixIcon: const Icon(Icons.cloud_outlined),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _sbKeyCtrl,
                    textDirection: TextDirection.ltr,
                    decoration: InputDecoration(
                      labelText: ar ? 'مفتاح Publishable (أو Anon)' : 'Cle Publishable (ou Anon)',
                      hintText: 'sb_publishable_... / eyJ...',
                      border: const OutlineInputBorder(),
                      prefixIcon: const Icon(Icons.vpn_key_outlined),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _sbEmailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    textDirection: TextDirection.ltr,
                    decoration: InputDecoration(
                      labelText: ar ? 'البريد الإلكتروني (Auth)' : 'E-mail du magasin',
                      border: const OutlineInputBorder(),
                      prefixIcon: const Icon(Icons.email_outlined),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _sbPassCtrl,
                    obscureText: true,
                    textDirection: TextDirection.ltr,
                    decoration: InputDecoration(
                      labelText: ar ? 'كلمة المرور' : 'Mot de passe',
                      border: const OutlineInputBorder(),
                      prefixIcon: const Icon(Icons.lock_outline),
                    ),
                  ),
                ] else ...[
                  Text(
                    ar ? 'إعدادات الواي فاي المحلي' : 'Connexion Wi-Fi locale (PC)',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _localUrlCtrl,
                    textDirection: TextDirection.ltr,
                    decoration: InputDecoration(
                      labelText: ar ? 'عنوان الكمبيوتر (IP:5000)' : 'URL / IP du PC',
                      hintText: 'http://192.168.1.25:5000',
                      border: const OutlineInputBorder(),
                      prefixIcon: const Icon(Icons.computer),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _localKeyCtrl,
                    textDirection: TextDirection.ltr,
                    textCapitalization: TextCapitalization.characters,
                    decoration: InputDecoration(
                      labelText: ar ? 'رمز API المحلي' : 'Cle API (X-Api-Key)',
                      hintText: 'HP-XXXXXXXX',
                      border: const OutlineInputBorder(),
                      prefixIcon: const Icon(Icons.vpn_key),
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                ElevatedButton.icon(
                  onPressed: _testing ? null : _saveAndTest,
                  icon: _testing
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.check_circle_outline),
                  label: Text(ar ? 'حفظ واختبار الاتصال' : 'Enregistrer et Tester'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0F766E),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                  ),
                ),
                if (_diagMsg.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: _diagOk ? const Color(0xFFDCFCE7) : const Color(0xFFFEE2E2),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      _diagMsg,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: _diagOk ? const Color(0xFF166534) : const Color(0xFFB91C1C),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

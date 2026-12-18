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
  final double sellPrice;
  final double wholesalePrice;
  final int qty;
  final int minStock;
  final String expiryDate;

  PosArticle({
    required this.id,
    required this.barcode,
    required this.name,
    required this.family,
    required this.sellPrice,
    required this.wholesalePrice,
    required this.qty,
    required this.minStock,
    required this.expiryDate,
  });

  factory PosArticle.fromJson(Map<String, dynamic> j) => PosArticle(
        id: (j['id'] as num?)?.toInt() ?? 0,
        barcode: (j['barcode'] ?? '').toString(),
        name: (j['name'] ?? '').toString(),
        family: (j['family'] ?? '').toString(),
        sellPrice: (j['sellPrice'] as num?)?.toDouble() ?? 0.0,
        wholesalePrice: (j['wholesalePrice'] as num?)?.toDouble() ?? 0.0,
        qty: (j['qty'] as num?)?.toInt() ?? 0,
        minStock: (j['minStock'] as num?)?.toInt() ?? 5,
        expiryDate: (j['expiryDate'] ?? '').toString(),
      );

  bool get isLowStock => qty <= minStock;
}

class PosClient {
  final int id;
  final String name;
  final String phone;
  final String address;
  final double debt;

  PosClient({
    required this.id,
    required this.name,
    required this.phone,
    required this.address,
    required this.debt,
  });

  factory PosClient.fromJson(Map<String, dynamic> j) => PosClient(
        id: (j['id'] as num?)?.toInt() ?? 0,
        name: (j['name'] ?? '').toString(),
        phone: (j['phone'] ?? '').toString(),
        address: (j['address'] ?? '').toString(),
        debt: (j['debt'] as num?)?.toDouble() ?? 0.0,
      );
}

class DashboardStats {
  final String date;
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
    required this.date,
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

  factory DashboardStats.fromJson(Map<String, dynamic> j) => DashboardStats(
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
}

// ============================================================
// API Service (Connects directly to HiroPOS DZ C# LocalApiServer)
// ============================================================

class PosApiConfig {
  final String baseUrl;
  final String apiKey;
  final bool isArabic;
  final bool autoSend;

  const PosApiConfig({
    this.baseUrl = 'http://192.168.1.25:5000',
    this.apiKey = '',
    this.isArabic = false,
    this.autoSend = true,
  });

  String get normalizedUrl {
    String u = baseUrl.trim();
    if (u.isEmpty) return '';
    if (!u.startsWith('http://') && !u.startsWith('https://')) {
      u = 'http://$u';
    }
    while (u.endsWith('/')) {
      u = u.substring(0, u.length - 1);
    }
    // Append default port 5000 if missing
    final uri = Uri.tryParse(u);
    if (uri != null && !uri.hasPort) {
      u = '$u:5000';
    }
    return u;
  }

  Map<String, String> get headers => {
        'Content-Type': 'application/json; charset=utf-8',
        'X-Api-Key': apiKey.trim(),
      };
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

class PosApiClient {
  static String _decodeBody(http.Response res) => utf8.decode(res.bodyBytes);

  static String _friendlyError(Object e, bool ar) {
    final msg = e.toString();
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
    return msg;
  }

  static Future<ApiResult<Map<String, dynamic>>> testConnection(
      PosApiConfig cfg) async {
    final base = cfg.normalizedUrl;
    if (base.isEmpty) {
      return ApiResult(
        ok: false,
        error: cfg.isArabic ? 'أدخل عنوان IP الخاص بالكمبيوتر.' : 'Saisissez l\'URL/IP du PC.',
      );
    }

    try {
      final pingRes = await http
          .get(Uri.parse('$base/api/ping'))
          .timeout(const Duration(seconds: 5));
      if (pingRes.statusCode != 200) {
        return ApiResult(
          ok: false,
          statusCode: pingRes.statusCode,
          error: 'Ping HTTP ${pingRes.statusCode}',
        );
      }

      final stRes = await http
          .get(Uri.parse('$base/api/status'), headers: cfg.headers)
          .timeout(const Duration(seconds: 5));
      final body = jsonDecode(_decodeBody(stRes)) as Map<String, dynamic>;

      if (stRes.statusCode == 401) {
        return ApiResult(
          ok: false,
          statusCode: 401,
          error: cfg.isArabic
              ? 'الوصول إلى الكمبيوتر نجح، لكن رمز API غير صحيح!'
              : 'PC detecte, mais la cle API (X-Api-Key) est incorrecte !',
        );
      }
      if (stRes.statusCode == 200 && body['ok'] == true) {
        return ApiResult(ok: true, data: body, statusCode: 200);
      }
      return ApiResult(
        ok: false,
        statusCode: stRes.statusCode,
        error: (body['error'] ?? 'HTTP ${stRes.statusCode}').toString(),
      );
    } catch (e) {
      return ApiResult(ok: false, error: _friendlyError(e, cfg.isArabic));
    }
  }

  static Future<ApiResult<PosArticle>> findByBarcode(
      PosApiConfig cfg, String barcode) async {
    try {
      final uri = Uri.parse('${cfg.normalizedUrl}/api/article')
          .replace(queryParameters: {'barcode': barcode.trim()});
      final res =
          await http.get(uri, headers: cfg.headers).timeout(const Duration(seconds: 6));
      final body = jsonDecode(_decodeBody(res)) as Map<String, dynamic>;
      if (res.statusCode == 200 && body['ok'] == true && body['article'] != null) {
        return ApiResult(
          ok: true,
          data: PosArticle.fromJson(body['article'] as Map<String, dynamic>),
          statusCode: 200,
        );
      }
      return ApiResult(
        ok: false,
        statusCode: res.statusCode,
        error: (body['error'] ?? 'HTTP ${res.statusCode}').toString(),
      );
    } catch (e) {
      return ApiResult(ok: false, error: _friendlyError(e, cfg.isArabic));
    }
  }

  static Future<ApiResult<Map<String, dynamic>>> sendScanToCart(
      PosApiConfig cfg, String barcode, int qty) async {
    try {
      final res = await http
          .post(
            Uri.parse('${cfg.normalizedUrl}/api/scan'),
            headers: cfg.headers,
            body: jsonEncode({'barcode': barcode.trim(), 'qty': qty}),
          )
          .timeout(const Duration(seconds: 6));
      final body = jsonDecode(_decodeBody(res)) as Map<String, dynamic>;
      if (res.statusCode == 200 && body['ok'] == true) {
        return ApiResult(ok: true, data: body, statusCode: 200);
      }
      return ApiResult(
        ok: false,
        statusCode: res.statusCode,
        error: (body['error'] ?? 'HTTP ${res.statusCode}').toString(),
      );
    } catch (e) {
      return ApiResult(ok: false, error: _friendlyError(e, cfg.isArabic));
    }
  }

  static Future<ApiResult<List<PosArticle>>> getArticles(
      PosApiConfig cfg, String query, String filter) async {
    try {
      final uri = Uri.parse('${cfg.normalizedUrl}/api/articles').replace(
        queryParameters: {'q': query, 'filter': filter, 'limit': '200'},
      );
      final res =
          await http.get(uri, headers: cfg.headers).timeout(const Duration(seconds: 7));
      final body = jsonDecode(_decodeBody(res)) as Map<String, dynamic>;
      if (res.statusCode == 200 && body['ok'] == true) {
        final rawList = (body['items'] as List<dynamic>? ?? []);
        final items = rawList
            .map((e) => PosArticle.fromJson(e as Map<String, dynamic>))
            .toList();
        return ApiResult(ok: true, data: items, statusCode: 200);
      }
      return ApiResult(
        ok: false,
        statusCode: res.statusCode,
        error: (body['error'] ?? 'HTTP ${res.statusCode}').toString(),
      );
    } catch (e) {
      return ApiResult(ok: false, error: _friendlyError(e, cfg.isArabic));
    }
  }

  static Future<ApiResult<List<PosClient>>> getClients(
      PosApiConfig cfg, String query) async {
    try {
      final uri = Uri.parse('${cfg.normalizedUrl}/api/clients')
          .replace(queryParameters: {'q': query});
      final res =
          await http.get(uri, headers: cfg.headers).timeout(const Duration(seconds: 7));
      final body = jsonDecode(_decodeBody(res)) as Map<String, dynamic>;
      if (res.statusCode == 200 && body['ok'] == true) {
        final rawList = (body['items'] as List<dynamic>? ?? []);
        final items = rawList
            .map((e) => PosClient.fromJson(e as Map<String, dynamic>))
            .toList();
        return ApiResult(ok: true, data: items, statusCode: 200);
      }
      return ApiResult(
        ok: false,
        statusCode: res.statusCode,
        error: (body['error'] ?? 'HTTP ${res.statusCode}').toString(),
      );
    } catch (e) {
      return ApiResult(ok: false, error: _friendlyError(e, cfg.isArabic));
    }
  }

  static Future<ApiResult<DashboardStats>> getDashboard(PosApiConfig cfg) async {
    try {
      final res = await http
          .get(Uri.parse('${cfg.normalizedUrl}/api/dashboard'), headers: cfg.headers)
          .timeout(const Duration(seconds: 7));
      final body = jsonDecode(_decodeBody(res)) as Map<String, dynamic>;
      if (res.statusCode == 200 && body['ok'] == true) {
        return ApiResult(
          ok: true,
          data: DashboardStats.fromJson(body),
          statusCode: 200,
        );
      }
      return ApiResult(
        ok: false,
        statusCode: res.statusCode,
        error: (body['error'] ?? 'HTTP ${res.statusCode}').toString(),
      );
    } catch (e) {
      return ApiResult(ok: false, error: _friendlyError(e, cfg.isArabic));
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
  PosApiConfig _config = const PosApiConfig();
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _loadPrefs();
  }

  Future<void> _loadPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _config = PosApiConfig(
        baseUrl: prefs.getString('server_url') ?? 'http://192.168.1.25:5000',
        apiKey: prefs.getString('api_key') ?? '',
        isArabic: prefs.getBool('is_arabic') ?? false,
        autoSend: prefs.getBool('auto_send') ?? true,
      );
      _loaded = true;
    });
  }

  Future<void> _updateConfig(PosApiConfig newCfg) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('server_url', newCfg.normalizedUrl.isEmpty ? newCfg.baseUrl : newCfg.normalizedUrl);
    await prefs.setString('api_key', newCfg.apiKey.trim());
    await prefs.setBool('is_arabic', newCfg.isArabic);
    await prefs.setBool('auto_send', newCfg.autoSend);
    setState(() {
      _config = newCfg;
    });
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
              textDirection:
                  _config.isArabic ? TextDirection.rtl : TextDirection.ltr,
              child: HomeShell(config: _config, onSaveConfig: _updateConfig),
            )
          : const Scaffold(body: Center(child: CircularProgressIndicator())),
    );
  }
}

class HomeShell extends StatefulWidget {
  final PosApiConfig config;
  final Future<void> Function(PosApiConfig) onSaveConfig;

  const HomeShell({
    super.key,
    required this.config,
    required this.onSaveConfig,
  });

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tabIndex = 0;

  @override
  Widget build(BuildContext context) {
    final ar = widget.config.isArabic;

    Widget body;
    switch (_tabIndex) {
      case 0:
        body = ScannerTab(
          config: widget.config,
          onToggleAutoSend: (val) => widget.onSaveConfig(PosApiConfig(
            baseUrl: widget.config.baseUrl,
            apiKey: widget.config.apiKey,
            isArabic: widget.config.isArabic,
            autoSend: val,
          )),
        );
        break;
      case 1:
        body = StockTab(config: widget.config);
        break;
      case 2:
        body = ClientsDashboardTab(config: widget.config);
        break;
      default:
        body = SettingsTab(
          config: widget.config,
          onSaveConfig: widget.onSaveConfig,
        );
    }

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF0F172A),
        foregroundColor: Colors.white,
        title: const Text(
          'HiroPOS DZ Mobile',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          TextButton.icon(
            onPressed: () => widget.onSaveConfig(PosApiConfig(
              baseUrl: widget.config.baseUrl,
              apiKey: widget.config.apiKey,
              isArabic: !ar,
              autoSend: widget.config.autoSend,
            )),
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
            label: ar ? 'المخزون' : 'Stock',
          ),
          NavigationDestination(
            icon: const Icon(Icons.bar_chart_rounded),
            label: ar ? 'الديون/اليوم' : 'Bilan/Clients',
          ),
          NavigationDestination(
            icon: const Icon(Icons.settings_outlined),
            label: ar ? 'الربط PC' : 'PC / Config',
          ),
        ],
      ),
    );
  }
}

// ============================================================
// Tab 1: Barcode Scanner -> PC POS Cart
// ============================================================

class ScannerTab extends StatefulWidget {
  final PosApiConfig config;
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
  String _statusMsg = '';
  bool _statusError = false;

  @override
  void reassemble() {
    super.reassemble();
    if (Platform.isAndroid) {
      _controller?.pauseCamera();
    }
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
      // Cooldown prevents duplicate spam from holding barcode in front of camera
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
    if (widget.config.apiKey.trim().isEmpty) {
      setState(() {
        _statusError = true;
        _statusMsg = ar
            ? 'أدخل رمز API أولاً في تبويب (الربط PC).'
            : 'Configurez d\'abord l\'IP et la cle API dans l\'onglet PC / Config.';
      });
      return;
    }

    setState(() {
      _busy = true;
      _statusError = false;
      _statusMsg = ar ? 'جاري البحث: $barcode ...' : 'Recherche : $barcode ...';
    });

    if (widget.config.autoSend) {
      final res =
          await PosApiClient.sendScanToCart(widget.config, barcode, _qty);
      if (!mounted) return;
      if (res.ok && res.data != null) {
        final artJson = res.data!['article'] as Map<String, dynamic>?;
        final addedQty = (res.data!['addedQty'] as num?)?.toInt() ?? _qty;
        setState(() {
          _busy = false;
          _lastArticle = artJson != null ? PosArticle.fromJson(artJson) : null;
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
      final res = await PosApiClient.findByBarcode(widget.config, barcode);
      if (!mounted) return;
      if (res.ok && res.data != null) {
        setState(() {
          _busy = false;
          _lastArticle = res.data;
          _statusError = false;
          _statusMsg = ar ? 'تم العثور على المنتج.' : 'Article trouve sur le PC.';
        });
      } else {
        setState(() {
          _busy = false;
          _lastArticle = null;
          _statusError = true;
          _statusMsg = res.error;
        });
      }
    }
  }

  Future<void> _sendCurrentManually() async {
    final art = _lastArticle;
    if (art == null || _busy) return;
    final ar = widget.config.isArabic;

    setState(() => _busy = true);
    final res = await PosApiClient.sendScanToCart(widget.config, art.barcode, _qty);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _statusError = !res.ok;
      _statusMsg = res.ok
          ? (ar ? 'تم الإرسال إلى الكاشير (×$_qty)' : 'Envoye a la caisse PC (×$_qty) !')
          : res.error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final ar = widget.config.isArabic;
    final cur = ar ? 'دج' : 'DA';

    return SingleChildScrollView(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Camera viewport
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: SizedBox(
              height: 230,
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
                      cutOutHeight: 140,
                    ),
                    onPermissionSet: (ctrl, granted) {
                      if (!granted && mounted) {
                        setState(() {
                          _statusError = true;
                          _statusMsg = ar
                              ? 'يجب منح صلاحية الكاميرا لمسح الباركود.'
                              : 'Permission camera requise pour scanner.';
                        });
                      }
                    },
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
                            final status = await _controller?.getFlashStatus();
                            if (mounted) {
                              setState(() => _flashOn = status ?? false);
                            }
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
                            if (mounted) {
                              setState(() => _cameraPaused = !_cameraPaused);
                            }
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

          // Manual entry + Qty + Auto-send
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
              Switch(
                value: widget.config.autoSend,
                onChanged: widget.onToggleAutoSend,
              ),
            ],
          ),

          if (_statusMsg.isNotEmpty)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: _statusError ? const Color(0xFFFEE2E2) : const Color(0xFFDCFCE7),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  Icon(
                    _statusError ? Icons.error_outline : Icons.check_circle_outline,
                    color: _statusError ? const Color(0xFFB91C1C) : const Color(0xFF166534),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _statusMsg,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: _statusError ? const Color(0xFFB91C1C) : const Color(0xFF166534),
                      ),
                    ),
                  ),
                ],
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
                    Text(
                      '${ar ? "الباركود" : "Code"} : ${_lastArticle!.barcode}',
                      style: const TextStyle(color: Colors.black54),
                    ),
                    const Divider(),
                    Wrap(
                      spacing: 10,
                      runSpacing: 6,
                      children: [
                        Chip(
                          label: Text(
                            '${ar ? "تجزئة" : "Detail"} : ${_lastArticle!.sellPrice.toStringAsFixed(2)} $cur',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                        if (_lastArticle!.wholesalePrice > 0)
                          Chip(
                            label: Text(
                              '${ar ? "جملة" : "Gros"} : ${_lastArticle!.wholesalePrice.toStringAsFixed(2)} $cur',
                            ),
                          ),
                        Chip(
                          backgroundColor: _lastArticle!.isLowStock
                              ? const Color(0xFFFEE2E2)
                              : const Color(0xFFDBEAFE),
                          label: Text(
                            '${ar ? "المخزون" : "Stock"} : ${_lastArticle!.qty}',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: _lastArticle!.isLowStock
                                  ? const Color(0xFFB91C1C)
                                  : const Color(0xFF1D4ED8),
                            ),
                          ),
                        ),
                        if (_lastArticle!.expiryDate.isNotEmpty)
                          Chip(
                            backgroundColor: const Color(0xFFFEF3C7),
                            label: Text('EXP : ${_lastArticle!.expiryDate}'),
                          ),
                      ],
                    ),
                    if (!widget.config.autoSend) ...[
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: _busy ? null : _sendCurrentManually,
                          icon: const Icon(Icons.add_shopping_cart),
                          label: Text(
                            ar ? 'إرسال إلى الكاشير (×$_qty)' : 'Envoyer vers la caisse PC (×$_qty)',
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF16A34A),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                        ),
                      ),
                    ],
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
// Tab 2: Stock & Price Lookup + 1-Tap Send to Cart
// ============================================================

class StockTab extends StatefulWidget {
  final PosApiConfig config;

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
    _loadArticles();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadArticles() async {
    setState(() {
      _loading = true;
      _error = '';
    });
    final res = await PosApiClient.getArticles(
      widget.config,
      _searchCtrl.text.trim(),
      _filter,
    );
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

  Future<void> _addToCart(PosArticle a) async {
    final ar = widget.config.isArabic;
    final res = await PosApiClient.sendScanToCart(widget.config, a.barcode, 1);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: res.ok ? const Color(0xFF166534) : const Color(0xFFB91C1C),
        content: Text(
          res.ok
              ? (ar ? 'تمت الإضافة إلى الكاشير: ${a.name}' : 'Ajoute a la caisse : ${a.name}')
              : res.error,
        ),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ar = widget.config.isArabic;
    final cur = ar ? 'دج' : 'DA';

    return Column(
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
                  onSubmitted: (_) => _loadArticles(),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                onPressed: _loadArticles,
                icon: const Icon(Icons.refresh),
              ),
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
                    _loadArticles();
                  },
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: Text(ar ? 'مخزون منخفض' : 'Stock faible'),
                  selected: _filter == 'low',
                  onSelected: (_) {
                    _filter = 'low';
                    _loadArticles();
                  },
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: Text(ar ? 'صلاحية قريبة (30 يوم)' : 'Peremption 30j'),
                  selected: _filter == 'exp',
                  onSelected: (_) {
                    _filter = 'exp';
                    _loadArticles();
                  },
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 4),
        if (_loading) const LinearProgressIndicator(),
        if (_error.isNotEmpty)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(_error, style: const TextStyle(color: Color(0xFFB91C1C), fontWeight: FontWeight.bold)),
          ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _loadArticles,
            child: _items.isEmpty && !_loading && _error.isEmpty
                ? ListView(
                    children: [
                      const SizedBox(height: 80),
                      Center(
                        child: Text(ar ? 'لا توجد منتجات.' : 'Aucun article trouve.'),
                      ),
                    ],
                  )
                : ListView.builder(
                    itemCount: _items.length,
                    itemBuilder: (ctx, idx) {
                      final a = _items[idx];
                      return Card(
                        margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                        child: ListTile(
                          title: Text(
                            a.name,
                            style: const TextStyle(fontWeight: FontWeight.bold),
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
                          trailing: IconButton(
                            tooltip: ar ? 'إضافة للكاشير' : 'Envoyer en caisse',
                            icon: const Icon(Icons.add_shopping_cart, color: Color(0xFF0F766E)),
                            onPressed: a.qty > 0 ? () => _addToCart(a) : null,
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ),
      ],
    );
  }
}

// ============================================================
// Tab 3: Dashboard KPIs + Client Debts
// ============================================================

class ClientsDashboardTab extends StatefulWidget {
  final PosApiConfig config;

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
    _loadAll();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    setState(() {
      _loading = true;
      _error = '';
    });
    final dashRes = await PosApiClient.getDashboard(widget.config);
    final cliRes =
        await PosApiClient.getClients(widget.config, _searchCtrl.text.trim());
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (dashRes.ok) _stats = dashRes.data;
      if (cliRes.ok && cliRes.data != null) _clients = cliRes.data!;
      if (!dashRes.ok) _error = dashRes.error;
      else if (!cliRes.ok) _error = cliRes.error;
    });
  }

  Widget _kpiTile(String title, String value, Color accent) {
    return Expanded(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontSize: 11.5, color: Colors.black54)),
              const SizedBox(height: 4),
              Text(
                value,
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: accent),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ar = widget.config.isArabic;
    final cur = ar ? 'دج' : 'DA';

    return RefreshIndicator(
      onRefresh: _loadAll,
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
            Row(
              children: [
                _kpiTile(
                  ar ? 'مبيعات اليوم' : 'CA Aujourd\'hui',
                  '${_stats!.caToday.toStringAsFixed(0)} $cur',
                  const Color(0xFF1D4ED8),
                ),
                _kpiTile(
                  ar ? 'صافي الربح' : 'Benefice Net',
                  '${_stats!.profitToday.toStringAsFixed(0)} $cur',
                  const Color(0xFF16A34A),
                ),
              ],
            ),
            Row(
              children: [
                _kpiTile(
                  ar ? 'ديون الزبائن' : 'Credits Clients',
                  '${_stats!.clientDebt.toStringAsFixed(0)} $cur',
                  const Color(0xFFDC2626),
                ),
                _kpiTile(
                  ar ? 'نقص المخزون / صلاحية' : 'Alertes Stock / EXP',
                  '${_stats!.lowStockCount} / ${_stats!.expiringCount}',
                  const Color(0xFFD97706),
                ),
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
                  onSubmitted: (_) => _loadAll(),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(onPressed: _loadAll, icon: const Icon(Icons.refresh)),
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
// Tab 4: PC Connection Settings & Diagnostics
// ============================================================

class SettingsTab extends StatefulWidget {
  final PosApiConfig config;
  final Future<void> Function(PosApiConfig) onSaveConfig;

  const SettingsTab({
    super.key,
    required this.config,
    required this.onSaveConfig,
  });

  @override
  State<SettingsTab> createState() => _SettingsTabState();
}

class _SettingsTabState extends State<SettingsTab> {
  late TextEditingController _urlCtrl;
  late TextEditingController _keyCtrl;
  bool _testing = false;
  String _diagMsg = '';
  bool _diagOk = false;

  @override
  void initState() {
    super.initState();
    _urlCtrl = TextEditingController(text: widget.config.baseUrl);
    _keyCtrl = TextEditingController(text: widget.config.apiKey);
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    _keyCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveAndTest() async {
    final ar = widget.config.isArabic;
    final newCfg = PosApiConfig(
      baseUrl: _urlCtrl.text.trim(),
      apiKey: _keyCtrl.text.trim(),
      isArabic: widget.config.isArabic,
      autoSend: widget.config.autoSend,
    );
    await widget.onSaveConfig(newCfg);
    _urlCtrl.text = newCfg.normalizedUrl.isEmpty ? newCfg.baseUrl : newCfg.normalizedUrl;

    setState(() {
      _testing = true;
      _diagMsg = '';
    });

    final res = await PosApiClient.testConnection(newCfg);
    if (!mounted) return;
    setState(() {
      _testing = false;
      _diagOk = res.ok;
      if (res.ok && res.data != null) {
        final shop = res.data!['shop'] ?? '';
        final count = res.data!['articlesCount'] ?? 0;
        _diagMsg = ar
            ? 'متصل بنجاح ✅\nالمحل: $shop\nعدد الأصناف: $count'
            : 'Connecte avec succes ✅\nMagasin : $shop\nArticles : $count';
      } else {
        _diagMsg = res.error;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final ar = widget.config.isArabic;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  ar ? 'إعدادات الاتصال بالكمبيوتر (HiroPOS DZ)' : 'Connexion au PC (HiroPOS DZ)',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _urlCtrl,
                  textDirection: TextDirection.ltr,
                  decoration: InputDecoration(
                    labelText: ar ? 'عنوان الكمبيوتر (IP + Port)' : 'URL / IP du PC',
                    hintText: 'http://192.168.1.25:5000',
                    border: const OutlineInputBorder(),
                    prefixIcon: const Icon(Icons.computer),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _keyCtrl,
                  textDirection: TextDirection.ltr,
                  textCapitalization: TextCapitalization.characters,
                  decoration: InputDecoration(
                    labelText: ar ? 'رمز الربط (X-Api-Key)' : 'Cle API (X-Api-Key)',
                    hintText: 'HP-XXXXXXXX',
                    border: const OutlineInputBorder(),
                    prefixIcon: const Icon(Icons.vpn_key),
                  ),
                ),
                const SizedBox(height: 14),
                ElevatedButton.icon(
                  onPressed: _testing ? null : _saveAndTest,
                  icon: _testing
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.wifi_find),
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
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Text(
              ar
                  ? 'افتح برنامج HiroPOS DZ على الكمبيوتر، واضغط على الزر الأخضر (📱 Android :5000) أعلى الشاشة للحصول على عنوان IP ورمز الربط.'
                  : 'Sur le PC, ouvrez HiroPOS DZ et cliquez sur le bouton vert (📱 Android :5000) en haut pour afficher l\'URL IP et la cle API a copier ici.',
              style: const TextStyle(fontSize: 13.5, color: Colors.black87),
            ),
          ),
        ),
      ],
    );
  }
}

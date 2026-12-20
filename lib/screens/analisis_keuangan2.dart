import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../database_helper.dart';
import '../services/financial_analysis.dart';
import '../services/gemini_services.dart';
import '../services/connection_checker.dart';

import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

class AnalysisPage extends StatefulWidget {
  const AnalysisPage({super.key});

  @override
  State<AnalysisPage> createState() => _AnalysisPageState();
}

class _AnalysisPageState extends State<AnalysisPage> {
  static const _good = Color(0xFF2E7D32);
  static const _warning = Color(0xFFEF6C00);
  static const _info = Color(0xFF1565C0);
  static const _aiColor = Color(0xFF635BDB);

  // late final: Firebase baru dipakai saat tombol AI ditekan.
  late final _geminiService = GeminiService();

  Map<String, dynamic>? _data; // ringkasan yang dikirim ke AI
  String? _aiResult;
  bool _aiConsent = false; // persetujuan selama halaman ini terbuka

  bool _loading = true;
  bool _analyzing = false;

  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  FinancialAnalysis? _analysis;

  final _rupiah = NumberFormat.currency(
    locale: 'id_ID',
    symbol: 'Rp ',
    decimalDigits: 0,
  );
  String _cacheKey(Map<String, dynamic> data) {
    final bulan = data['tanggal_mulai'].toString().substring(0, 7);
    return 'gemini_analysis_$bulan';
  }

  Future<String?> _getCachedAnalysis(Map<String, dynamic> data) async {
    final prefs = await SharedPreferences.getInstance();

    final cached = prefs.getString(_cacheKey(data));

    if (cached == null) return null;

    try {
      final decoded = jsonDecode(cached);

      final payload = GeminiService.buildPayload(data);

      // Pastikan data keuangan masih sama.
      if (decoded['payload'] != payload) {
        return null;
      }

      return decoded['result'] as String?;
    } catch (_) {
      return null;
    }
  }

  Future<void> _saveCachedAnalysis(
    Map<String, dynamic> data,
    String result,
  ) async {
    final prefs = await SharedPreferences.getInstance();

    await prefs.setString(
      _cacheKey(data),
      jsonEncode({
        'payload': GeminiService.buildPayload(data),
        'result': result,
      }),
    );
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_analyzing) return; // jangan ganti data saat AI sedang bekerja

    setState(() {
      _loading = true;
      _aiResult = null; // hasil AI milik bulan sebelumnya tidak berlaku lagi
    });

    final pengeluaran = await DatabaseHelper.instance.getTransaksiPengeluaran();
    final pemasukan = await DatabaseHelper.instance.getTransaksiPemasukan();

    final analysis = FinancialAnalyzer.analyze(
      month: _month,
      expenses: [
        for (final e in pengeluaran)
          Txn(kategori: e.kategori, jumlah: e.jumlah, tanggal: e.tanggal),
      ],
      incomes: [
        for (final i in pemasukan)
          Txn(kategori: i.kategori, jumlah: i.jumlah, tanggal: i.tanggal),
      ],
    );

    // ---- Ringkasan untuk AI (hanya agregat, tanpa transaksi individual) ----
    final kategoriPemasukan = <String, double>{};
    for (final i in pemasukan) {
      if (i.tanggal.year == _month.year && i.tanggal.month == _month.month) {
        kategoriPemasukan[i.kategori] =
            (kategoriPemasukan[i.kategori] ?? 0) + i.jumlah;
      }
    }
    final kategoriPengeluaran = <String, double>{
      for (final c in analysis.categories) c.kategori: c.jumlah,
    };

    final totalMasuk = analysis.totalPemasukan;
    final totalKeluar = analysis.totalPengeluaran;
    final persenTabungan = analysis.savingsRate ?? 0.0;
    final persenKeluar = totalMasuk > 0 ? totalKeluar / totalMasuk * 100 : 0.0;

    String status;
    if (totalMasuk == 0 && totalKeluar == 0) {
      status = 'Belum ada data';
    } else if (totalMasuk == 0) {
      status = 'Belum ada pemasukan tercatat';
    } else if (persenTabungan >= 20) {
      status = 'Sehat';
    } else if (persenTabungan >= 0) {
      status = 'Perlu diperhatikan';
    } else {
      status = 'Defisit';
    }

    final fmt = DateFormat('yyyy-MM-dd');
    final data = <String, dynamic>{
      'tanggal_mulai': fmt.format(DateTime(_month.year, _month.month, 1)),
      'tanggal_akhir': fmt.format(DateTime(_month.year, _month.month + 1, 0)),
      'total_pemasukan': totalMasuk,
      'total_pengeluaran': totalKeluar,
      'saldo_bersih': totalMasuk - totalKeluar,
      'persentase_pengeluaran': persenKeluar,
      'persentase_tabungan': persenTabungan,
      'status_keuangan': status,
      'kategori_pemasukan': kategoriPemasukan,
      'kategori_pengeluaran': kategoriPengeluaran,
    };

    // Ambil hasil analisis dari cache jika tersedia.
    final cachedResult = await _getCachedAnalysis(data);

    if (!mounted) return;

    setState(() {
      _analysis = analysis;
      _data = data;
      _aiResult = cachedResult;
      _loading = false;
    });
  }

  /// Dialog persetujuan: menjelaskan data apa yang dikirim dan ke siapa.
  Future<bool> _confirmConsent(Map<String, dynamic> data) async {
    if (_aiConsent) return true;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Kirim data ke layanan AI?'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Untuk membuat analisis, ringkasan keuangan bulan ini akan '
                'dikirim lewat internet ke layanan Gemini (Google). Yang '
                'dikirim hanya total dan kategori, bukan daftar transaksi, '
                'tanggal tiap transaksi, atau identitas Anda.',
              ),
              const SizedBox(height: 12),
              const Text(
                'Data yang akan dikirim:',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.grey.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  GeminiService.buildPayload(data),
                  style: const TextStyle(fontSize: 12),
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Hasil analisis AI hanya informasi umum dan dapat keliru. '
                'Anda bisa membatalkan kapan saja.',
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Tidak'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Setuju & Kirim'),
          ),
        ],
      ),
    );

    if (ok == true) _aiConsent = true;
    return ok == true;
  }

  Future<void> _analyzeWithAI({bool forceRefresh = false}) async {
    final data = _data;
    if (data == null || _analyzing) return;
    //Gunakan cache jika tidak meminta analisis ulang.
    if (!forceRefresh) {
      final cached = await _getCachedAnalysis(data);

      if (cached != null && mounted) {
        setState(() => _aiResult = cached);
        return;
      }
    }
    // 1. Cek internet lebih dulu, sebelum meminta persetujuan pengguna.
    final online = await ConnectionChecker.hasInternet();
    if (!mounted) return;
    if (!online) {
      await _showOfflineInfo();
      return;
    }

    // 2. Persetujuan pengguna.
    final setuju = await _confirmConsent(data);
    if (!setuju || !mounted) return;

    setState(() {
      _analyzing = true;
      _aiResult = '';
    });

    try {
      await for (final chunk in _geminiService.analyzeFinancialDataStream(
        data,
      )) {
        if (!mounted) return;
        setState(() => _aiResult = (_aiResult ?? '') + chunk);
      }

      if (!mounted) return;
      if (_aiResult == null || _aiResult!.trim().isEmpty) {
        throw Exception('AI tidak memberikan hasil analisis.');
      }
      // Simpan hasil Gemini ke cache lokal.
      await _saveCachedAnalysis(data, _aiResult!);
    } catch (e) {
      debugPrint('Gemini error: $e');
      if (!mounted) return;
      setState(() => _aiResult = null);

      // Koneksi bisa putus di tengah proses.
      final masihOnline = await ConnectionChecker.hasInternet();
      if (!mounted) return;

      if (!masihOnline) {
        await _showOfflineInfo(terputus: true);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Analisis AI gagal. Layanan sedang bermasalah atau kuota '
              'habis. Coba lagi beberapa saat lagi.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _analyzing = false);
    }
  }

  Future<void> _showOfflineInfo({bool terputus = false}) {
    return showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.wifi_off, size: 36),
        title: const Text('Tidak ada koneksi internet'),
        content: Text(
          '${terputus ? 'Koneksi terputus saat analisis berlangsung. ' : ''}'
          'Analisis AI membutuhkan internet karena diproses di layanan '
          'Gemini. Hubungkan perangkat ke Wi-Fi atau data seluler, lalu '
          'coba lagi.\n\n'
          'Insight, rincian kategori, dan proyeksi di halaman ini tetap '
          'tersedia tanpa internet.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Mengerti'),
          ),
        ],
      ),
    );
  }

  void _changeMonth(int delta) {
    _month = DateTime(_month.year, _month.month + delta);
    _load();
  }

  Color _typeColor(InsightType t) => switch (t) {
    InsightType.good => _good,
    InsightType.warning => _warning,
    InsightType.info => _info,
  };

  IconData _typeIcon(InsightType t) => switch (t) {
    InsightType.good => Icons.check_circle,
    InsightType.warning => Icons.warning_amber_rounded,
    InsightType.info => Icons.info,
  };

  @override
  Widget build(BuildContext context) {
    final a = _analysis;

    return Scaffold(
      appBar: AppBar(title: const Text('Analisis Keuangan')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _monthSelector(),
            const SizedBox(height: 8),
            if (_loading || a == null)
              const Padding(
                padding: EdgeInsets.only(top: 80),
                child: Center(child: CircularProgressIndicator()),
              )
            else ...[
              _summaryCard(a),
              const SizedBox(height: 16),
              _buildAISection(a),
              const SizedBox(height: 24),
              _sectionTitle('Insight'),
              ...a.insights.map(_insightCard),
              if (a.categories.isNotEmpty) ...[
                const SizedBox(height: 16),
                _sectionTitle('Rincian Kategori Pengeluaran'),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    child: Column(
                      children: a.categories.map(_kategoriRow).toList(),
                    ),
                  ),
                ),
              ],
              if (a.unusualTransactions.isNotEmpty) ...[
                const SizedBox(height: 16),
                _sectionTitle('Transaksi Tidak Biasa'),
                Card(
                  child: Column(
                    children: a.unusualTransactions
                        .map(
                          (t) => ListTile(
                            leading: const CircleAvatar(
                              child: Icon(Icons.priority_high),
                            ),
                            title: Text(t.kategori),
                            subtitle: Text(
                              DateFormat(
                                'd MMM yyyy',
                                'id_ID',
                              ).format(t.tanggal),
                            ),
                            trailing: Text(
                              _rupiah.format(t.jumlah),
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        )
                        .toList(),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              const Center(
                child: Text(
                  'Insight dihitung di perangkat Anda. Analisis AI '
                  'membutuhkan internet.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _monthSelector() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        IconButton(
          icon: const Icon(Icons.chevron_left),
          onPressed: _analyzing ? null : () => _changeMonth(-1),
        ),
        Text(
          DateFormat('MMMM yyyy', 'id_ID').format(_month),
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
        IconButton(
          icon: const Icon(Icons.chevron_right),
          onPressed: _analyzing ? null : () => _changeMonth(1),
        ),
      ],
    );
  }

  Widget _sectionTitle(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
      ),
    );
  }

  Widget _summaryCard(FinancialAnalysis a) {
    final rate = a.savingsRate;
    final rateColor = rate == null
        ? Colors.grey
        : rate >= 20
        ? _good
        : rate >= 0
        ? _warning
        : Colors.red.shade700;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            const Text('Rasio Tabungan'),
            const SizedBox(height: 4),
            Text(
              rate == null ? '-' : '${rate.toStringAsFixed(0)}%',
              style: TextStyle(
                fontSize: 32,
                fontWeight: FontWeight.bold,
                color: rateColor,
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                _stat('Pemasukan', _rupiah.format(a.totalPemasukan)),
                _stat('Pengeluaran', _rupiah.format(a.totalPengeluaran)),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                _stat('Rata-rata/hari', _rupiah.format(a.dailyAverage)),
                _stat(
                  'Proyeksi akhir bulan',
                  a.projectedPengeluaran == null
                      ? '-'
                      : _rupiah.format(a.projectedPengeluaran),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _stat(String label, String value) {
    return Expanded(
      child: Column(
        children: [
          Text(label, style: const TextStyle(fontSize: 12)),
          const SizedBox(height: 2),
          Text(
            value,
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }

  Widget _buildAISection(FinancialAnalysis a) {
    final hasData = a.totalPemasukan > 0 || a.totalPengeluaran > 0;
    final hasil = _aiResult;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'AI Financial Advisor',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: hasil == null
                // ---- Belum ada hasil: tombol mulai ----
                ? Column(
                    children: [
                      const Icon(Icons.auto_awesome, size: 42, color: _aiColor),
                      const SizedBox(height: 12),
                      const Text(
                        'Dapatkan analisis keuangan menggunakan AI',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        hasData
                            ? 'AI akan mengevaluasi pemasukan, pengeluaran, '
                                  'dan memberikan rekomendasi pengelolaan uang.'
                            : 'Belum ada transaksi pada bulan ini, jadi '
                                  'belum ada yang bisa dianalisis.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.grey),
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: (_analyzing || !hasData)
                              ? null
                              : _analyzeWithAI,
                          icon: const Icon(Icons.auto_awesome),
                          label: const Text('Analisis dengan AI'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _aiColor,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.all(15),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Membutuhkan koneksi internet',
                        style: TextStyle(fontSize: 12, color: Colors.grey),
                      ),
                    ],
                  )
                // ---- Ada hasil (atau sedang streaming) ----
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (_analyzing) ...[
                        const LinearProgressIndicator(color: _aiColor),
                        const SizedBox(height: 8),
                        const Text(
                          'AI sedang menyusun analisis...',
                          style: TextStyle(color: Colors.grey, fontSize: 12),
                        ),
                        const SizedBox(height: 8),
                      ],
                      if (hasil.isNotEmpty) _AiResultText(hasil),
                      if (!_analyzing && hasil.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        if (GeminiService.mengandungKlaimBerisiko(hasil))
                          _notice(
                            Icons.warning_amber_rounded,
                            _warning,
                            'Jawaban AI memuat klaim yang terlalu pasti. '
                            'Abaikan klaim tersebut dan jangan jadikan dasar '
                            'keputusan keuangan.',
                          ),
                        _notice(
                          Icons.info_outline,
                          _info,
                          GeminiService.disclaimer,
                        ),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton.icon(
                            onPressed: () => _analyzeWithAI(forceRefresh: true),
                            icon: const Icon(Icons.refresh),
                            label: const Text('Analisis ulang'),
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

  Widget _notice(IconData icon, Color color, String text) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 12))),
        ],
      ),
    );
  }

  Widget _insightCard(Insight i) {
    final color = _typeColor(i.type);
    return Card(
      color: color.withOpacity(0.08),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(_typeIcon(i.type), color: color),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    i.title,
                    style: TextStyle(fontWeight: FontWeight.bold, color: color),
                  ),
                  const SizedBox(height: 2),
                  Text(i.message),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _kategoriRow(CategoryStat c) {
    final change = c.changePercent;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  c.kategori,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              Text(_rupiah.format(c.jumlah)),
            ],
          ),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: (c.percent / 100).clamp(0.0, 1.0),
              minHeight: 8,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Text(
                '${c.percent.toStringAsFixed(1)}% dari pengeluaran',
                style: const TextStyle(fontSize: 12),
              ),
              const Spacer(),
              if (change != null)
                Text(
                  '${change >= 0 ? '▲' : '▼'} ${change.abs().toStringAsFixed(0)}% vs bulan lalu',
                  style: TextStyle(
                    fontSize: 12,
                    color: change > 0 ? Colors.red.shade700 : _good,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Menampilkan teks hasil AI (heading "##", poin "-", dan **tebal**)
/// tanpa package tambahan.
class _AiResultText extends StatelessWidget {
  final String text;
  const _AiResultText(this.text);

  static final _bullet = RegExp(r'^\s*[-*•]\s+');

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[];

    for (final raw in text.split('\n')) {
      final line = raw.trimRight();

      if (line.trim().isEmpty) {
        children.add(const SizedBox(height: 6));
      } else if (line.startsWith('#')) {
        final title = line.replaceFirst(RegExp(r'^#+\s*'), '');
        children.add(
          Padding(
            padding: const EdgeInsets.only(top: 10, bottom: 4),
            child: Text(
              title.replaceAll('**', ''),
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
            ),
          ),
        );
      } else if (_bullet.hasMatch(line)) {
        children.add(
          Padding(
            padding: const EdgeInsets.only(left: 8, bottom: 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('•  '),
                Expanded(child: _rich(line.replaceFirst(_bullet, ''))),
              ],
            ),
          ),
        );
      } else {
        children.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: _rich(line),
          ),
        );
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: children,
    );
  }

  static Widget _rich(String s) {
    final spans = <InlineSpan>[];
    var idx = 0;
    for (final m in RegExp(r'\*\*(.+?)\*\*').allMatches(s)) {
      if (m.start > idx) spans.add(TextSpan(text: s.substring(idx, m.start)));
      spans.add(
        TextSpan(
          text: m.group(1),
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
      );
      idx = m.end;
    }
    if (idx < s.length) spans.add(TextSpan(text: s.substring(idx)));
    return Text.rich(TextSpan(children: spans));
  }
}

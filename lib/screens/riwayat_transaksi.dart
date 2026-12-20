import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../database_helper.dart';
import '../models/transaksi.dart';

enum _Periode { semua, tahun, bulan, tanggal }

class RiwayatTransaksiPage extends StatefulWidget {
  const RiwayatTransaksiPage({super.key});

  @override
  State<RiwayatTransaksiPage> createState() => RiwayatTransaksiPageState();
}

class RiwayatTransaksiPageState extends State<RiwayatTransaksiPage> {
  static const _semuaJenis = 'Semua';
  static const _pemasukan = 'Pemasukan';
  static const _pengeluaran = 'Pengeluaran';
  static const _masukColor = Color(0xFF2E7D32);
  static const _keluarColor = Color(0xFFC62828);

  List<Transaksi> _data = [];
  bool _loading = true;

  // ---- State filter ----
  String _jenis = _semuaJenis;
  String? _kategori; // null = semua kategori
  _Periode _periode = _Periode.semua;
  late int _tahun;
  late DateTime _bulan;
  late DateTime _tanggal;

  final _rupiah = NumberFormat.currency(
    locale: 'id_ID',
    symbol: 'Rp ',
    decimalDigits: 0,
  );

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _tahun = now.year;
    _bulan = DateTime(now.year, now.month);
    _tanggal = DateUtils.dateOnly(now);
    _loadData();
  }

  Future<void> _loadData() async {
    final data = await DatabaseHelper.instance.getTransaksi();
    if (!mounted) return;
    setState(() {
      _data = data;
      _loading = false;
    });
  }

  /// Kategori yang tersedia mengikuti jenis terpilih, diambil dari data nyata.
  List<String> get _kategoriTersedia {
    final set = <String>{};
    for (final t in _data) {
      if (_jenis == _semuaJenis || t.jenis == _jenis) set.add(t.kategori);
    }
    return set.toList()..sort();
  }

  /// Semua filter digabung (AND).
  List<Transaksi> get _terfilter {
    return _data.where((t) {
      if (_jenis != _semuaJenis && t.jenis != _jenis) return false;
      if (_kategori != null && t.kategori != _kategori) return false;

      switch (_periode) {
        case _Periode.semua:
          return true;
        case _Periode.tahun:
          return t.tanggal.year == _tahun;
        case _Periode.bulan:
          return t.tanggal.year == _bulan.year &&
              t.tanggal.month == _bulan.month;
        case _Periode.tanggal:
          return DateUtils.isSameDay(t.tanggal, _tanggal);
      }
    }).toList();
  }

  bool get _filterAktif =>
      _jenis != _semuaJenis || _kategori != null || _periode != _Periode.semua;

  void _resetFilter() {
    setState(() {
      _jenis = _semuaJenis;
      _kategori = null;
      _periode = _Periode.semua;
    });
  }

  Future<void> _pilihTanggal() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _tanggal,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (!mounted || picked == null) return;
    setState(() => _tanggal = DateUtils.dateOnly(picked));
  }

  @override
  Widget build(BuildContext context) {
    final list = _terfilter;

    double masuk = 0;
    double keluar = 0;
    for (final t in list) {
      if (t.jenis == _pemasukan) {
        masuk += t.jumlah;
      } else {
        keluar += t.jumlah;
      }
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Riwayat Transaksi')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadData,
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children: [
                          _ringkasan(masuk, keluar, list.length),
                          const SizedBox(height: 12),
                          _filterCard(),
                        ],
                      ),
                    ),
                  ),
                  if (list.isEmpty)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _data.isEmpty
                                  ? 'Belum ada transaksi'
                                  : 'Tidak ada transaksi untuk filter ini',
                            ),
                            if (_filterAktif) ...[
                              const SizedBox(height: 8),
                              TextButton(
                                onPressed: _resetFilter,
                                child: const Text('Reset filter'),
                              ),
                            ],
                          ],
                        ),
                      ),
                    )
                  else
                    SliverList.builder(
                      itemCount: list.length,
                      itemBuilder: (context, i) => _transaksiTile(list[i]),
                    ),
                  const SliverToBoxAdapter(child: SizedBox(height: 24)),
                ],
              ),
            ),
    );
  }

  // ---------------------------------------------------------------------
  // Ringkasan (mengikuti hasil filter)
  // ---------------------------------------------------------------------
  Widget _ringkasan(double masuk, double keluar, int jumlahTransaksi) {
    final saldo = masuk - keluar;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.primaryContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Text(_filterAktif ? 'Saldo (sesuai filter)' : 'Saldo'),
          const SizedBox(height: 4),
          Text(
            _rupiah.format(saldo),
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: saldo >= 0 ? _masukColor : _keluarColor,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _summaryItem('Pemasukan', masuk, _masukColor),
              _summaryItem('Pengeluaran', keluar, _keluarColor),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '$jumlahTransaksi transaksi',
            style: const TextStyle(fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _summaryItem(String label, double value, Color color) {
    return Expanded(
      child: Column(
        children: [
          Text(label, style: const TextStyle(fontSize: 12)),
          const SizedBox(height: 2),
          Text(
            _rupiah.format(value),
            style: TextStyle(fontWeight: FontWeight.w600, color: color),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------
  // Filter
  // ---------------------------------------------------------------------
  Widget _filterCard() {
    final kategori = _kategoriTersedia;

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.filter_list, size: 20),
                const SizedBox(width: 8),
                const Text(
                  'Filter',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const Spacer(),
                if (_filterAktif)
                  TextButton(
                    onPressed: _resetFilter,
                    child: const Text('Reset'),
                  ),
              ],
            ),

            // Jenis
            const SizedBox(height: 4),
            const Text('Jenis', style: TextStyle(fontSize: 12)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              children: [
                for (final j in [_semuaJenis, _pemasukan, _pengeluaran])
                  ChoiceChip(
                    label: Text(j),
                    selected: _jenis == j,
                    onSelected: (_) => setState(() {
                      _jenis = j;
                      // Kategori terpilih harus ikut valid untuk jenis baru.
                      if (_kategori != null &&
                          !_kategoriTersedia.contains(_kategori)) {
                        _kategori = null;
                      }
                    }),
                  ),
              ],
            ),

            // Kategori
            const SizedBox(height: 12),
            DropdownButtonFormField<String?>(
              key: ValueKey('kategori_${_jenis}_$_kategori'),
              initialValue: _kategori,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Kategori',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              items: [
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('Semua kategori'),
                ),
                for (final k in kategori)
                  DropdownMenuItem<String?>(value: k, child: Text(k)),
              ],
              onChanged: (v) => setState(() => _kategori = v),
            ),

            // Periode
            const SizedBox(height: 12),
            const Text('Periode', style: TextStyle(fontSize: 12)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              children: [
                _periodeChip(_Periode.semua, 'Semua waktu'),
                _periodeChip(_Periode.tahun, 'Per tahun'),
                _periodeChip(_Periode.bulan, 'Per bulan'),
                _periodeChip(_Periode.tanggal, 'Per tanggal'),
              ],
            ),
            _periodeKontrol(),
          ],
        ),
      ),
    );
  }

  Widget _periodeChip(_Periode p, String label) {
    return ChoiceChip(
      label: Text(label),
      selected: _periode == p,
      onSelected: (_) => setState(() => _periode = p),
    );
  }

  /// Kontrol pemilih sesuai mode periode.
  Widget _periodeKontrol() {
    switch (_periode) {
      case _Periode.semua:
        return const SizedBox.shrink();

      case _Periode.tahun:
        return _stepper(
          '$_tahun',
          onPrev: () => setState(() => _tahun--),
          onNext: () => setState(() => _tahun++),
        );

      case _Periode.bulan:
        return _stepper(
          DateFormat('MMMM yyyy', 'id_ID').format(_bulan),
          onPrev: () =>
              setState(() => _bulan = DateTime(_bulan.year, _bulan.month - 1)),
          onNext: () =>
              setState(() => _bulan = DateTime(_bulan.year, _bulan.month + 1)),
        );

      case _Periode.tanggal:
        return Padding(
          padding: const EdgeInsets.only(top: 8),
          child: SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _pilihTanggal,
              icon: const Icon(Icons.calendar_today, size: 18),
              label: Text(
                DateFormat('EEEE, d MMMM yyyy', 'id_ID').format(_tanggal),
              ),
            ),
          ),
        );
    }
  }

  Widget _stepper(
    String label, {
    required VoidCallback onPrev,
    required VoidCallback onNext,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        IconButton(icon: const Icon(Icons.chevron_left), onPressed: onPrev),
        Text(
          label,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
        IconButton(icon: const Icon(Icons.chevron_right), onPressed: onNext),
      ],
    );
  }

  // ---------------------------------------------------------------------
  // Item riwayat (read-only)
  // ---------------------------------------------------------------------
  Widget _transaksiTile(Transaksi t) {
    final masuk = t.jenis == _pemasukan;
    final color = masuk ? _masukColor : _keluarColor;

    return ListTile(
      leading: CircleAvatar(
        backgroundColor: color.withOpacity(0.12),
        child: Icon(
          masuk ? Icons.arrow_downward : Icons.arrow_upward,
          color: color,
        ),
      ),
      title: Text(t.kategori),
      subtitle: Text(DateFormat('d MMM yyyy', 'id_ID').format(t.tanggal)),
      trailing: Text(
        '${masuk ? '+' : '-'} ${_rupiah.format(t.jumlah)}',
        style: TextStyle(fontWeight: FontWeight.w600, color: color),
      ),
    );
  }
}

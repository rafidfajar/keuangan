import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../database_helper.dart';
import '../models/transaksi.dart';

class TransaksiListPage extends StatefulWidget {
  const TransaksiListPage({super.key});

  @override
  State<TransaksiListPage> createState() => TransaksiListPageState();
}

class TransaksiListPageState extends State<TransaksiListPage> {
  static const _pemasukan = 'Pemasukan';
  static const _pengeluaran = 'Pengeluaran';
  static const _masukColor = Color(0xFF2E7D32);
  static const _keluarColor = Color(0xFFC62828);

  List<Transaksi> _transaksi = [];
  double _totalPemasukan = 0;
  double _totalPengeluaran = 0;
  bool _loading = true;

  final _rupiah = NumberFormat.currency(
    locale: 'id_ID',
    symbol: 'Rp ',
    decimalDigits: 0,
  );

  final List<String> _jenis = [_pemasukan, _pengeluaran];

  final List<String> _categories_pemasukan = [
    'Gaji',
    'Bonus',
    'Pendapatan lainnya',
  ];
  final List<String> _categories_pengeluaran = [
    'Makanan',
    'Transportasi',
    'Belanja',
    'Tagihan',
    'Hiburan',
    'Kesehatan',
    'Pendidikan',
    'Lainnya',
  ];

  /// Daftar kategori mengikuti jenis yang dipilih.
  List<String> _kategoriUntuk(String jenis) =>
      jenis == _pemasukan ? _categories_pemasukan : _categories_pengeluaran;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  /// Menetapkan daftar transaksi dan menghitung total (sinkron).
  void _setData(List<Transaksi> data) {
    double masuk = 0;
    double keluar = 0;
    for (final t in data) {
      if (t.jenis == _pemasukan) {
        masuk += t.jumlah;
      } else {
        keluar += t.jumlah;
      }
    }
    setState(() {
      _transaksi = data;
      _totalPemasukan = masuk;
      _totalPengeluaran = keluar;
      _loading = false;
    });
  }

  Future<void> _loadData() async {
    final data = await DatabaseHelper.instance.getTransaksi();
    if (!mounted) return;
    _setData(data);
  }

  Future<void> _delete(Transaksi t) async {
    // Item harus langsung dibuang dari daftar (sinkron), kalau tidak
    // Dismissible akan error "still part of the tree".
    _setData(_transaksi.where((x) => x.id != t.id).toList());

    try {
      await DatabaseHelper.instance.deleteTransaksi(t.id!);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Gagal menghapus transaksi: $e')));
    }

    if (!mounted) return;
    await _loadData(); // sinkronkan ulang dengan database
  }

  /// Menampilkan dialog form (tambah / edit). Dialog hanya mengembalikan data;
  /// penyimpanan ke database dilakukan di sini setelah dialog tertutup.
  Future<void> _showTransaksiDialog([Transaksi? transaksi]) async {
    final result = await showDialog<Transaksi>(
      context: context,
      builder: (_) => _TransaksiFormDialog(
        transaksi: transaksi,
        jenisList: _jenis,
        kategoriUntuk: _kategoriUntuk,
        defaultJenis: _pengeluaran,
      ),
    );

    if (result == null) return; // dibatalkan
    final isEdit = transaksi != null;

    try {
      if (isEdit) {
        await DatabaseHelper.instance.updateTransaksi(result);
      } else {
        await DatabaseHelper.instance.insertTransaksi(result);
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Gagal menyimpan transaksi: $e')));
      return;
    }

    if (!mounted) return;
    await _loadData();

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          isEdit
              ? 'Transaksi berhasil diperbarui'
              : 'Transaksi berhasil disimpan',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final saldo = _totalPemasukan - _totalPengeluaran;

    return Scaffold(
      appBar: AppBar(title: const Text('Catatan Transaksi')),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _showTransaksiDialog(),
        child: const Icon(Icons.add),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.all(16),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    children: [
                      const Text('Saldo'),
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
                          _summaryItem(
                            'Pemasukan',
                            _totalPemasukan,
                            _masukColor,
                          ),
                          _summaryItem(
                            'Pengeluaran',
                            _totalPengeluaran,
                            _keluarColor,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: _transaksi.isEmpty
                      ? const Center(child: Text('Belum ada transaksi'))
                      : ListView.builder(
                          itemCount: _transaksi.length,
                          itemBuilder: (context, i) {
                            final t = _transaksi[i];
                            final masuk = t.jenis == _pemasukan;
                            final color = masuk ? _masukColor : _keluarColor;
                            return Dismissible(
                              key: ValueKey(t.id),
                              direction: DismissDirection.endToStart,
                              background: Container(
                                color: Colors.red,
                                alignment: Alignment.centerRight,
                                padding: const EdgeInsets.only(right: 20),
                                child: const Icon(
                                  Icons.delete,
                                  color: Colors.white,
                                ),
                              ),
                              onDismissed: (_) => _delete(t),
                              child: ListTile(
                                leading: CircleAvatar(
                                  backgroundColor: color.withOpacity(0.12),
                                  child: Icon(
                                    masuk
                                        ? Icons.arrow_downward
                                        : Icons.arrow_upward,
                                    color: color,
                                  ),
                                ),
                                title: Text(t.kategori),
                                subtitle: Text(
                                  DateFormat(
                                    'd MMM yyyy',
                                    'id_ID',
                                  ).format(t.tanggal),
                                ),
                                trailing: Text(
                                  '${masuk ? '+' : '-'} ${_rupiah.format(t.jumlah)}',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w600,
                                    color: color,
                                  ),
                                ),
                                onTap: () => _showTransaksiDialog(t),
                              ),
                            );
                          },
                        ),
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
}

/// Dialog form sebagai widget tersendiri supaya TextEditingController
/// dibuat & di-dispose oleh State-nya sendiri (aman dari animasi penutupan).
class _TransaksiFormDialog extends StatefulWidget {
  final Transaksi? transaksi;
  final List<String> jenisList;
  final List<String> Function(String jenis) kategoriUntuk;
  final String defaultJenis;

  const _TransaksiFormDialog({
    required this.transaksi,
    required this.jenisList,
    required this.kategoriUntuk,
    required this.defaultJenis,
  });

  @override
  State<_TransaksiFormDialog> createState() => _TransaksiFormDialogState();
}

class _TransaksiFormDialogState extends State<_TransaksiFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _amountController;
  late String _selectedJenis;
  String? _selectedCategory;
  late DateTime _selectedDate;

  bool get _isEdit => widget.transaksi != null;

  @override
  void initState() {
    super.initState();
    final t = widget.transaksi;
    _amountController = TextEditingController(
      text: t != null ? t.jumlah.toStringAsFixed(0) : '',
    );
    _selectedJenis = t?.jenis ?? widget.defaultJenis;
    _selectedCategory = t?.kategori;
    _selectedDate = t?.tanggal ?? DateTime.now();
  }

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (!mounted) return;
    if (picked != null) {
      setState(() => _selectedDate = picked);
    }
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;

    Navigator.of(context).pop(
      Transaksi(
        id: widget.transaksi?.id,
        jenis: _selectedJenis,
        kategori: _selectedCategory!,
        jumlah: double.parse(_amountController.text),
        tanggal: _selectedDate,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Kategori mengikuti jenis. Kategori lama yang tidak ada di daftar
    // tetap ditampilkan supaya mode edit tidak error.
    final options = [...widget.kategoriUntuk(_selectedJenis)];
    final awal = widget.transaksi;
    if (awal != null &&
        _selectedJenis == awal.jenis &&
        !options.contains(awal.kategori)) {
      options.add(awal.kategori);
    }

    return AlertDialog(
      title: Text(_isEdit ? 'Edit Transaksi' : 'Tambah Transaksi'),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Jenis
              DropdownButtonFormField<String>(
                initialValue: _selectedJenis,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Jenis',
                  border: OutlineInputBorder(),
                ),
                items: widget.jenisList
                    .map((j) => DropdownMenuItem(value: j, child: Text(j)))
                    .toList(),
                onChanged: (v) {
                  if (v == null) return;
                  setState(() {
                    _selectedJenis = v;
                    _selectedCategory = null; // reset, kategori beda
                  });
                },
              ),
              const SizedBox(height: 16),

              // Kategori (isi berubah sesuai jenis)
              DropdownButtonFormField<String>(
                key: ValueKey('kategori_$_selectedJenis'),
                initialValue: _selectedCategory,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Kategori',
                  border: OutlineInputBorder(),
                ),
                items: options
                    .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                    .toList(),
                onChanged: (v) => setState(() => _selectedCategory = v),
                validator: (v) => v == null ? 'Pilih kategori' : null,
              ),
              const SizedBox(height: 16),

              // Jumlah
              TextFormField(
                controller: _amountController,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                  labelText: 'Jumlah',
                  prefixText: 'Rp ',
                  border: OutlineInputBorder(),
                ),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) {
                    return 'Jumlah wajib diisi';
                  }
                  final value = double.tryParse(v);
                  if (value == null || value <= 0) {
                    return 'Jumlah harus lebih dari 0';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),

              // Tanggal
              InkWell(
                onTap: _pickDate,
                child: InputDecorator(
                  decoration: const InputDecoration(
                    labelText: 'Tanggal',
                    border: OutlineInputBorder(),
                    suffixIcon: Icon(Icons.calendar_today),
                  ),
                  child: Text(
                    DateFormat('d MMMM yyyy', 'id_ID').format(_selectedDate),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        ElevatedButton(
          onPressed: _submit,
          child: Text(_isEdit ? 'Perbarui' : 'Simpan'),
        ),
      ],
    );
  }
}

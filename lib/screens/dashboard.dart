import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../database_helper.dart';
import 'analisis_keuangan2.dart';
import 'transaksi_list.dart';
import 'riwayat_transaksi.dart';

class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key});

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  static const _pemasukanColor = Color(0xFF2E7D32);
  static const _pengeluaranColor = Color(0xFFC62828);

  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  bool _loading = true;

  List<double> _dailyPemasukan = [];
  List<double> _dailyPengeluaran = [];
  double _totalPemasukan = 0;
  double _totalPengeluaran = 0;

  final _rupiah = NumberFormat.currency(
    locale: 'id_ID',
    symbol: 'Rp ',
    decimalDigits: 0,
  );
  final _compact = NumberFormat.compact(locale: 'id_ID');

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    final pengeluaran = await DatabaseHelper.instance.getTransaksiPengeluaran();
    // SESUAIKAN: nama fungsi ambil data pemasukan di DatabaseHelper Anda.
    // Item pemasukan harus punya properti `amount` (num) dan `date` (DateTime).
    final pemasukan = await DatabaseHelper.instance.getTransaksiPemasukan();

    final days = DateUtils.getDaysInMonth(_month.year, _month.month);
    final dailyPengeluaran = List<double>.filled(days, 0);
    final dailyPemasukan = List<double>.filled(days, 0);

    for (final e in pengeluaran) {
      if (e.tanggal.year == _month.year && e.tanggal.month == _month.month) {
        dailyPengeluaran[e.tanggal.day - 1] += e.jumlah;
      }
    }
    for (final i in pemasukan) {
      if (i.tanggal.year == _month.year && i.tanggal.month == _month.month) {
        dailyPemasukan[i.tanggal.day - 1] += (i.jumlah as num).toDouble();
      }
    }

    if (!mounted) return;
    setState(() {
      _dailyPengeluaran = dailyPengeluaran;
      _dailyPemasukan = dailyPemasukan;
      _totalPengeluaran = dailyPengeluaran.fold(0, (a, b) => a + b);
      _totalPemasukan = dailyPemasukan.fold(0, (a, b) => a + b);
      _loading = false;
    });
  }

  void _changeMonth(int delta) {
    setState(() {
      _month = DateTime(_month.year, _month.month + delta);
      _loading = true;
    });
    _loadData();
  }

  Future<void> _open(Widget page) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => page));
    _loadData(); // refresh grafik setelah kembali dari halaman list
  }

  List<FlSpot> _spots(List<double> data) => [
    for (var i = 0; i < data.length; i++) FlSpot((i + 1).toDouble(), data[i]),
  ];

  @override
  Widget build(BuildContext context) {
    final balance = _totalPemasukan - _totalPengeluaran;

    return Scaffold(
      appBar: AppBar(title: const Text('Dashboard Keuangan')),
      body: RefreshIndicator(
        onRefresh: _loadData,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // Ringkasan bulan ini
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    const Text('Saldo Bulan Ini'),
                    const SizedBox(height: 4),
                    Text(
                      _rupiah.format(balance),
                      style: TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.bold,
                        color: balance >= 0
                            ? _pemasukanColor
                            : _pengeluaranColor,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        _summaryItem(
                          'Pemasukan',
                          _totalPemasukan,
                          _pemasukanColor,
                        ),
                        _summaryItem(
                          'Pengeluaran',
                          _totalPengeluaran,
                          _pengeluaranColor,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Grafik
            Card(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 12, 16, 16),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.chevron_left),
                          onPressed: () => _changeMonth(-1),
                        ),
                        Text(
                          DateFormat('MMMM yyyy', 'id_ID').format(_month),
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.chevron_right),
                          onPressed: () => _changeMonth(1),
                        ),
                      ],
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _legend('Pemasukan', _pemasukanColor),
                        const SizedBox(width: 16),
                        _legend('Pengeluaran', _pengeluaranColor),
                      ],
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      height: 240,
                      child: _loading
                          ? const Center(child: CircularProgressIndicator())
                          : _buildChart(),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Card analisis
            Card(
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                leading: const CircleAvatar(child: Icon(Icons.insights)),
                title: const Text(
                  'Analisis Keuangan',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: const Text(
                  'Insight, proyeksi, dan kategori terbesar',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _open(const AnalysisPage()),
              ),
            ),
            const SizedBox(height: 12),
            Card(
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                leading: const CircleAvatar(child: Icon(Icons.payment)),
                title: const Text(
                  'Transaksi',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: const Text('Lihat Daftar'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _open(const TransaksiListPage()),
              ),
            ),
            const SizedBox(height: 12),
            Card(
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                leading: const CircleAvatar(child: Icon(Icons.receipt_long)),
                title: const Text(
                  'Riwayat Transaksi',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: const Text('Lihat Daftar Riwayat'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _open(const RiwayatTransaksiPage()),
              ),
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }

  Widget _buildChart() {
    final days = _dailyPengeluaran.length;
    final maxValue = [
      ..._dailyPengeluaran,
      ..._dailyPemasukan,
    ].fold<double>(0, (a, b) => b > a ? b : a);
    final maxY = maxValue == 0 ? 100000.0 : maxValue * 1.2;

    LineChartBarData line(List<double> data, Color color) {
      return LineChartBarData(
        spots: _spots(data),
        isCurved: true,
        curveSmoothness: 0.2,
        preventCurveOverShooting: true,
        color: color,
        barWidth: 2.5,
        dotData: const FlDotData(show: false),
        belowBarData: BarAreaData(show: true, color: color.withOpacity(0.08)),
      );
    }

    return LineChart(
      LineChartData(
        minX: 1,
        maxX: days.toDouble(),
        minY: 0,
        maxY: maxY,
        gridData: FlGridData(
          drawVerticalLine: false,
          horizontalInterval: maxY / 4,
        ),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 44,
              interval: maxY / 4,
              getTitlesWidget: (value, meta) => Text(
                _compact.format(value),
                style: const TextStyle(fontSize: 10),
              ),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              interval: 5,
              getTitlesWidget: (value, meta) => Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  value.toInt().toString(),
                  style: const TextStyle(fontSize: 10),
                ),
              ),
            ),
          ),
        ),
        lineTouchData: LineTouchData(
          touchTooltipData: LineTouchTooltipData(
            getTooltipItems: (spots) => spots.map((s) {
              final isPemasukan = s.barIndex == 0;
              return LineTooltipItem(
                '${isPemasukan ? 'Masuk' : 'Keluar'} tgl ${s.x.toInt()}\n${_rupiah.format(s.y)}',
                TextStyle(
                  color: isPemasukan ? Colors.greenAccent : Colors.redAccent,
                  fontSize: 12,
                ),
              );
            }).toList(),
          ),
        ),
        lineBarsData: [
          line(_dailyPemasukan, _pemasukanColor), // barIndex 0
          line(_dailyPengeluaran, _pengeluaranColor), // barIndex 1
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

  Widget _legend(String label, Color color) {
    return Row(
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(label, style: const TextStyle(fontSize: 12)),
      ],
    );
  }

  Widget _menuCard({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 12),
          child: Column(
            children: [
              CircleAvatar(
                backgroundColor: color.withOpacity(0.12),
                child: Icon(icon, color: color),
              ),
              const SizedBox(height: 10),
              Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 2),
              const Text('Lihat daftar', style: TextStyle(fontSize: 12)),
            ],
          ),
        ),
      ),
    );
  }
}

import 'dart:math';

import 'package:intl/intl.dart';

/// Transaksi generik (dipakai untuk pemasukan maupun pengeluaran).
class Txn {
  final String kategori;
  final double jumlah;
  final DateTime tanggal;

  const Txn({
    required this.kategori,
    required this.jumlah,
    required this.tanggal,
  });
}

enum InsightType { good, warning, info }

class Insight {
  final InsightType type;
  final String title;
  final String message;

  const Insight(this.type, this.title, this.message);
}

class CategoryStat {
  final String kategori;
  final double jumlah;
  final double percent; // persen dari total pengeluaran (0..100)
  final double previousJumlah;

  const CategoryStat({
    required this.kategori,
    required this.jumlah,
    required this.percent,
    required this.previousJumlah,
  });

  /// Perubahan dibanding periode bulan lalu. null jika bulan lalu 0.
  double? get changePercent => previousJumlah == 0
      ? null
      : (jumlah - previousJumlah) / previousJumlah * 100;
}

class FinancialAnalysis {
  final DateTime month;
  final bool isCurrentMonth;
  final bool hasData;

  final double totalPemasukan;
  final double totalPengeluaran;
  final double balance;
  final double? savingsRate; // persen, null jika pemasukan 0

  final double previousPengeluaran; // periode yang sebanding di bulan lalu
  final double? expenseChangePercent;

  final double dailyAverage;
  final double? projectedPengeluaran; // hanya untuk bulan berjalan

  final List<CategoryStat> categories;
  final List<Txn> unusualTransactions;
  final List<Insight> insights;

  const FinancialAnalysis({
    required this.month,
    required this.isCurrentMonth,
    required this.hasData,
    required this.totalPemasukan,
    required this.totalPengeluaran,
    required this.balance,
    required this.savingsRate,
    required this.previousPengeluaran,
    required this.expenseChangePercent,
    required this.dailyAverage,
    required this.projectedPengeluaran,
    required this.categories,
    required this.unusualTransactions,
    required this.insights,
  });
}

/// Analisis keuangan 100% offline berbasis statistik sederhana.
class FinancialAnalyzer {
  static final _rupiah = NumberFormat.currency(
    locale: 'id_ID',
    symbol: 'Rp ',
    decimalDigits: 0,
  );

  static String _rp(double v) => _rupiah.format(v);
  static String _pct(double v) => v.abs().toStringAsFixed(0);

  static FinancialAnalysis analyze({
    required List<Txn> incomes,
    required List<Txn> expenses,
    required DateTime month,
    DateTime? now,
  }) {
    now ??= DateTime.now();
    final prevMonth = DateTime(month.year, month.month - 1);
    final isCurrent = month.year == now.year && month.month == now.month;
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;

    bool inMonth(Txn t, DateTime m) =>
        t.tanggal.year == m.year && t.tanggal.month == m.month;

    // Untuk bulan berjalan, bandingkan dengan bulan lalu pada rentang tanggal
    // yang sama supaya perbandingannya adil.
    bool inPrevPeriod(Txn t) =>
        inMonth(t, prevMonth) && (!isCurrent || t.tanggal.day <= now!.day);

    double sum(Iterable<Txn> l) => l.fold(0.0, (a, t) => a + t.jumlah);

    final curExp = expenses.where((t) => inMonth(t, month)).toList();
    final curInc = incomes.where((t) => inMonth(t, month)).toList();
    final prevExp = expenses.where(inPrevPeriod).toList();

    final totalPengeluaran = sum(curExp);
    final totalPemasukan = sum(curInc);
    final balance = totalPemasukan - totalPengeluaran;
    final savingsRate = totalPemasukan > 0
        ? balance / totalPemasukan * 100
        : null;
    final previousPengeluaran = sum(prevExp);
    final expenseChange = previousPengeluaran > 0
        ? (totalPengeluaran - previousPengeluaran) / previousPengeluaran * 100
        : null;

    // ---- Rata-rata harian & proyeksi ----
    final elapsedDays = isCurrent ? max(now.day, 1) : daysInMonth;
    final dailyAverage = totalPengeluaran / elapsedDays;
    final projected = isCurrent ? dailyAverage * daysInMonth : null;

    // ---- Rincian kategori ----
    final curByCat = <String, double>{};
    for (final t in curExp) {
      curByCat[t.kategori] = (curByCat[t.kategori] ?? 0) + t.jumlah;
    }
    final prevByCat = <String, double>{};
    for (final t in prevExp) {
      prevByCat[t.kategori] = (prevByCat[t.kategori] ?? 0) + t.jumlah;
    }
    final categories =
        curByCat.entries
            .map(
              (e) => CategoryStat(
                kategori: e.key,
                jumlah: e.value,
                percent: totalPengeluaran == 0
                    ? 0
                    : e.value / totalPengeluaran * 100,
                previousJumlah: prevByCat[e.key] ?? 0,
              ),
            )
            .toList()
          ..sort((a, b) => b.jumlah.compareTo(a.jumlah));

    // ---- Transaksi tidak biasa ----
    // Transaksi dianggap tidak biasa jika jauh di atas rata-rata kategorinya
    // (mean + 2 simpangan baku, dihitung dari transaksi lain di kategori sama).
    final unusual = <Txn>[];
    for (final t in curExp) {
      final others = expenses
          .where((o) => o.kategori == t.kategori && !identical(o, t))
          .map((o) => o.jumlah)
          .toList();
      if (others.length < 4) continue;
      final mean = others.reduce((a, b) => a + b) / others.length;
      final variance =
          others.fold(0.0, (a, x) => a + pow(x - mean, 2)) / others.length;
      final std = sqrt(variance);
      if (t.jumlah > mean + 2 * std && t.jumlah > 1.5 * mean) {
        unusual.add(t);
      }
    }
    unusual.sort((a, b) => b.jumlah.compareTo(a.jumlah));
    final unusualTop = unusual.take(5).toList();

    // ---- Insight ----
    final insights = <Insight>[];
    final hasData = curExp.isNotEmpty || curInc.isNotEmpty;
    final periodLabel = isCurrent
        ? 'periode yang sama bulan lalu'
        : 'bulan sebelumnya';

    if (!hasData) {
      insights.add(
        const Insight(
          InsightType.info,
          'Belum ada data',
          'Catat pemasukan dan pengeluaran pada bulan ini untuk melihat analisis.',
        ),
      );
    } else {
      // Tabungan / defisit
      if (savingsRate != null) {
        if (savingsRate >= 20) {
          insights.add(
            Insight(
              InsightType.good,
              'Tabungan sehat',
              'Anda menyisihkan ${_pct(savingsRate)}% dari pemasukan (${_rp(balance)}). '
                  'Rasio di atas 20% tergolong baik.',
            ),
          );
        } else if (savingsRate >= 0) {
          insights.add(
            Insight(
              InsightType.warning,
              'Ruang menabung masih kecil',
              'Hanya ${_pct(savingsRate)}% pemasukan yang tersisa. '
                  'Cobalah menargetkan minimal 20%.',
            ),
          );
        } else {
          insights.add(
            Insight(
              InsightType.warning,
              'Pengeluaran melebihi pemasukan',
              'Terjadi defisit sebesar ${_rp(-balance)} pada bulan ini.',
            ),
          );
        }
      } else if (totalPengeluaran > 0) {
        insights.add(
          const Insight(
            InsightType.warning,
            'Belum ada pemasukan tercatat',
            'Ada pengeluaran bulan ini, tetapi belum ada pemasukan yang dicatat.',
          ),
        );
      }

      // Perbandingan dengan bulan lalu
      if (expenseChange != null) {
        if (expenseChange >= 20) {
          insights.add(
            Insight(
              InsightType.warning,
              'Pengeluaran naik',
              'Naik ${_pct(expenseChange)}% dibanding $periodLabel '
                  '(${_rp(previousPengeluaran)} → ${_rp(totalPengeluaran)}).',
            ),
          );
        } else if (expenseChange <= -10) {
          insights.add(
            Insight(
              InsightType.good,
              'Pengeluaran turun',
              'Turun ${_pct(expenseChange)}% dibanding $periodLabel '
                  '(${_rp(previousPengeluaran)} → ${_rp(totalPengeluaran)}).',
            ),
          );
        }
      }

      // Kategori terbesar
      if (categories.isNotEmpty) {
        final top = categories.first;
        insights.add(
          Insight(
            top.percent >= 40 ? InsightType.warning : InsightType.info,
            top.percent >= 40
                ? 'Pengeluaran didominasi satu kategori'
                : 'Kategori terbesar',
            '${top.kategori} menyedot ${_pct(top.percent)}% dari total '
            'pengeluaran (${_rp(top.jumlah)}).',
          ),
        );
      }

      // Lonjakan per kategori
      final jumps = categories
          .where(
            (c) =>
                c.changePercent != null &&
                c.changePercent! >= 50 &&
                c.percent >= 10,
          )
          .take(2);
      for (final c in jumps) {
        insights.add(
          Insight(
            InsightType.warning,
            'Lonjakan di ${c.kategori}',
            '${c.kategori} naik ${_pct(c.changePercent!)}% dibanding $periodLabel '
                '(${_rp(c.previousJumlah)} → ${_rp(c.jumlah)}).',
          ),
        );
      }

      // Proyeksi akhir bulan
      if (projected != null && totalPengeluaran > 0) {
        if (totalPemasukan > 0 && projected > totalPemasukan) {
          insights.add(
            Insight(
              InsightType.warning,
              'Proyeksi melebihi pemasukan',
              'Dengan laju ${_rp(dailyAverage)}/hari, pengeluaran akhir bulan '
                  'diperkirakan ${_rp(projected)}, melampaui pemasukan yang '
                  'tercatat (${_rp(totalPemasukan)}).',
            ),
          );
        } else {
          insights.add(
            Insight(
              InsightType.info,
              'Proyeksi akhir bulan',
              'Dengan laju ${_rp(dailyAverage)}/hari, pengeluaran akhir bulan '
                  'diperkirakan ${_rp(projected)}.',
            ),
          );
        }
      }

      // Hari paling boros
      if (curExp.isNotEmpty) {
        final byDay = <int, double>{};
        for (final t in curExp) {
          byDay[t.tanggal.day] = (byDay[t.tanggal.day] ?? 0) + t.jumlah;
        }
        final maxDay = byDay.entries.reduce(
          (a, b) => a.value >= b.value ? a : b,
        );
        insights.add(
          Insight(
            InsightType.info,
            'Hari paling boros',
            'Tanggal ${maxDay.key} dengan total pengeluaran ${_rp(maxDay.value)}.',
          ),
        );
      }

      if (unusualTop.isNotEmpty) {
        insights.add(
          Insight(
            InsightType.info,
            '${unusualTop.length} transaksi tidak biasa',
            'Ada transaksi yang jauh di atas kebiasaan pada kategorinya. '
                'Lihat rinciannya di bawah.',
          ),
        );
      }
    }

    return FinancialAnalysis(
      month: month,
      isCurrentMonth: isCurrent,
      hasData: hasData,
      totalPemasukan: totalPemasukan,
      totalPengeluaran: totalPengeluaran,
      balance: balance,
      savingsRate: savingsRate,
      previousPengeluaran: previousPengeluaran,
      expenseChangePercent: expenseChange,
      dailyAverage: dailyAverage,
      projectedPengeluaran: projected,
      categories: categories,
      unusualTransactions: unusualTop,
      insights: insights,
    );
  }
}

class Transaksi {
  final int? id;
  final String jenis;
  final String kategori;
  final double jumlah;
  final DateTime tanggal;

  Transaksi({
    this.id,
    required this.jenis,
    required this.kategori,
    required this.jumlah,
    required this.tanggal,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'jenis': jenis,
      'kategori': kategori,
      'jumlah': jumlah,
      'tanggal': tanggal.toIso8601String(),
    };
  }

  factory Transaksi.fromMap(Map<String, dynamic> map) {
    return Transaksi(
      id: map['id'] as int?,
      jenis: map['jenis'] as String,
      kategori: map['kategori'] as String,
      jumlah: (map['jumlah'] as num).toDouble(),
      tanggal: DateTime.parse(map['tanggal'] as String),
    );
  }

  Transaksi copyWith({
    int? id,
    String? jenis,
    String? kategori,
    double? jumlah,
    DateTime? tanggal,
  }) {
    return Transaksi(
      id: id ?? this.id,
      jenis: jenis ?? this.jenis,
      kategori: kategori ?? this.kategori,
      jumlah: jumlah ?? this.jumlah,
      tanggal: tanggal ?? this.tanggal,
    );
  }
}

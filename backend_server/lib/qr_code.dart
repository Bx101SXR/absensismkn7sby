import 'dart:convert';

/// Generator QR Code mandiri (Model 2, mode byte, koreksi tingkat L, versi 1-4)
/// untuk endpoint `/qr.svg` tanpa dependensi paket eksternal.
///
/// Hasilnya adalah berkas SVG yang berisi modul kode QR yang dapat dipindai.
/// Data yang dienkode adalah teks token QR (mis. `SIHADIR-xxxx`).
class QrCode {
  static final List<int> _exp = List.filled(512, 0);
  static final List<int> _log = List.filled(256, -1);
  static bool _ready = false;

  static void _init() {
    if (_ready) return;
    var x = 1;
    for (var i = 0; i < 255; i++) {
      _exp[i] = x;
      _log[x] = i;
      x <<= 1;
      if (x & 0x100 != 0) x ^= 0x11D;
    }
    for (var i = 255; i < 512; i++) {
      _exp[i] = _exp[i - 255];
    }
    _ready = true;
  }

  static const Map<int, int> _size = {1: 21, 2: 25, 3: 29, 4: 33};
  static const Map<int, int> _dataCap = {1: 17, 2: 34, 3: 55, 4: 80};
  static const Map<int, int> _ecCap = {1: 7, 2: 10, 3: 15, 4: 20};
  static const Map<int, List<int>> _align = {
    1: <int>[],
    2: [6, 18],
    3: [6, 22],
    4: [6, 26],
  };

  /// Enkode `[data]` ke dalam daftar byte kode kata (data + ECC) untuk versi
  /// dan panjang data yang diberikan, satu blok.
  static List<int> _encodeCodewords(int ver, List<int> data) {
    final ecLen = _ecCap[ver]!;
    final dataCap = _dataCap[ver]!;

    final msg = <int>[];
    // Mode indicator: byte mode = 0100 (4 bit)
    msg.addAll(_bits([0, 1, 0, 0]));
    // Character count indicator: 8 bit untuk versi 1-9 mode byte
    msg.addAll(_bitsOf(data.length, 8));
    for (final b in data) {
      msg.addAll(_bitsOf(b, 8));
    }
    // Terminator (maks 4 bit nol)
    var room = dataCap * 8 - msg.length;
    var term = 4;
    if (room < term) term = room;
    for (var i = 0; i < term; i++) msg.add(0);
    // Pad ke batas byte
    while (msg.length % 8 != 0) msg.add(0);
    // Konversi bit ke byte kode kata
    final codewords = <int>[];
    for (var i = 0; i < msg.length; i += 8) {
      var v = 0;
      for (var j = 0; j < 8; j++) v = (v << 1) | msg[i + j];
      codewords.add(v);
    }
    // Pad dengan kode kata padanan sampai tercapai kapasitas data
    const pad1 = 0xEC;
    const pad2 = 0x11;
    while (codewords.length < dataCap) {
      codewords.add(pad1);
      if (codewords.length < dataCap) codewords.add(pad2);
    }

    // Reed-Solomon ECC (satu blok)
    final gen = _generatorPoly(ecLen);
    const int msgLen = 0; // placeholder
    final msgLenVar = codewords.length;
    final mm = List<int>.from(codewords)..addAll(List.filled(ecLen, 0));
    for (var i = 0; i < msgLenVar; i++) {
      final coef = mm[i];
      if (coef != 0) {
        final logCoef = _log[coef];
        for (var j = 1; j < gen.length; j++) {
          mm[i + j] ^= _exp[logCoef + _log[gen[j]]];
        }
      }
    }
    final ecc = mm.sublist(msgLenVar);
    return [...codewords, ...ecc];
  }

  static List<int> _generatorPoly(int ecLen) {
    var g = <int>[1];
    for (var i = 0; i < ecLen; i++) {
      final root = _exp[i];
      final newG = List<int>.filled(g.length + 1, 0);
      for (var j = 0; j < g.length; j++) {
        newG[j] ^= g[j];
        if (g[j] != 0) {
          newG[j + 1] ^= _exp[_log[g[j]] + i];
        }
      }
      g = newG;
    }
    return g;
  }

  static List<int> _bits(List<int> bits) => bits;

  static List<int> _bitsOf(int value, int width) {
    final out = <int>[];
    for (var i = width - 1; i >= 0; i--) {
      out.add((value >> i) & 1);
    }
    return out;
  }

  static const List<int> _formatBits = [1, 1, 1, 1, 1, 1, 1, 0, 0, 0, 1, 0, 0, 1, 0]; // 0x5412

  /// Format info untuk level L (01) dan mask `mask` (3 bit), 15 bit setelah XOR
  /// dengan konstanta 0x5412.
  static List<int> _formatInfo(int mask) {
    final dataBits = [0, 1]; // level L
    dataBits.addAll(_bitsOf(mask, 3));
    final ec = _rsRemainder(dataBits, 10);
    final all = <int>[];
    all.addAll(dataBits);
    all.addAll(ec);
    // XOR dengan 0x5412 (15 bit, MSB first)
    final maskBits = _bitsOf(0x5412, 15);
    return [for (var i = 0; i < 15; i++) all[i] ^ maskBits[i]];
  }

  static List<int> _rsRemainder(List<int> dataBits, int ecLen) {
    final gen = _generatorPoly(ecLen);
    final mm = List<int>.from(dataBits)..addAll(List.filled(ecLen, 0));
    for (var i = 0; i < dataBits.length; i++) {
      if (mm[i] == 1) {
        for (var j = 1; j < gen.length; j++) {
          mm[i + j] ^= gen[j] == 1 ? 1 : 0;
        }
      }
    }
    return mm.sublist(dataBits.length);
  }

  static int _sizeOf(int ver) => _size[ver]!;

  static String svg(String text, {int size = 320}) {
    _init();
    final data = utf8.encode(text);
    int ver = 1;
    for (final v in [1, 2, 3, 4]) {
      if (data.length <= _dataCap[v]!) { ver = v; break; }
    }
    final cap = _dataCap[ver]!;
    final payload = data.length > cap ? data.sublist(0, cap) : data;
    final codewords = _encodeCodewords(ver, payload);
    final n = _sizeOf(ver);

    // Coba semua 8 mask, pilih dengan penalti terendah.
    int bestMask = 0;
    int bestPenalty = 1 << 30;
    List<List<bool>> bestModules = List.generate(n, (_) => List.filled(n, false));
    for (var mask = 0; mask < 8; mask++) {
      final modules = _buildModules(ver, n, codewords, mask);
      final pen = _penalty(modules, n);
      if (pen < bestPenalty) {
        bestPenalty = pen;
        bestMask = mask;
        bestModules = modules;
      }
    }

    final sb = StringBuffer();
    sb.write('<svg xmlns="http://www.w3.org/2000/svg" ');
    sb.write('viewBox="0 0 $n $n" width="$size" height="$size" shape-rendering="crispEdges">');
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        if (bestModules[y][x]) {
          sb.write('<rect x="$x" y="$y" width="1" height="1" fill="#000000"/>');
        }
      }
    }
    sb.write('</svg>');
    return sb.toString();
  }

  static List<List<bool>> _buildModules(int ver, int n, List<int> codewords, int mask) {
    final m = List.generate(n, (_) => List.filled(n, false));
    final isFunc = List.generate(n, (_) => List.filled(n, false));

    // Finder patterns (7x7) di empat sudut
    final finderOffsets = <(int, int)>[(3, 3), (3, n - 4), (n - 4, 3)];
    for (final (dx, dy) in finderOffsets) {
      _placeFinder(m, isFunc, dx, dy, n);
    }

    // Alignment patterns (versi >= 2)
    for (final ay in _align[ver]!) {
      for (final ax in _align[ver]!) {
        // Hindari overlap dengan finder
        bool overlap = false;
        for (final (fx, fy) in finderOffsets) {
          if ((ax - fx).abs() <= 2 && (ay - fy).abs() <= 2) overlap = true;
        }
        if (overlap) continue;
        _placeAlignment(m, isFunc, ax, ay, n);
      }
    }

    // Timing patterns (baris 6 dan kolom 6)
    for (var i = 8; i < n - 8; i++) {
      if (!isFunc[6][i]) { m[6][i] = (i % 2 == 0); isFunc[6][i] = true; }
      if (!isFunc[i][6]) { m[i][6] = (i % 2 == 0); isFunc[i][6] = true; }
    }

    // Format info (disimpan sementara, ditulis setelah dipilih mask)
    final fmt = _formatInfo(mask);
    _placeFormat(m, isFunc, fmt, n, mask, temporary: true);

    // Tempelkan kode kata secara zigzag mulai kanan-bawah
    _placeCodewords(m, isFunc, codewords, n);

    // Terapkan mask
    _applyMask(m, isFunc, mask, n);

    // Tulis format info secara final (sesudah mask agar tidak tertimpa)
    _placeFormat(m, isFunc, fmt, n, mask, temporary: false);

    return m;
  }

  static void _placeFinder(List<List<bool>> m, List<List<bool>> isFunc, int x, int y, int n) {
    // 7x7 finder: 1111111 / 1000001 / 1011101 / 1010101 / 1011101 / 1000001 / 1111111
    final pat = <int>[127, 65, 93, 85, 93, 65, 127];
    for (var dy = 0; dy < 7; dy++) {
      for (var dx = 0; dx < 7; dx++) {
        final nx = x + dx, ny = y + dy;
        if (nx < 0 || nx >= n || ny < 0 || ny >= n) continue;
        m[ny][nx] = (pat[dy] >> (6 - dx)) & 1 == 1;
        isFunc[ny][nx] = true;
      }
    }
    // Separator (1 baris/kolom nol di sekitar finder)
    for (var i = -1; i <= 7; i++) {
      final cx = x + i, cy = y + i;
      if (cx >= 0 && cx < n && y + 7 >= 0 && y + 7 < n) {
        if (cy >= 0 && cy < n) { m[cy][cx] = false; isFunc[cy][cx] = true; }
      }
      if (cx >= 0 && cx < n) {
        if (y + 7 >= 0 && y + 7 < n) { m[y + 7][cx] = false; isFunc[y + 7][cx] = true; }
      }
      if (cy >= 0 && cy < n) { m[cy][x + 7] = false; isFunc[cy][x + 7] = true; }
      if (x + 7 >= 0 && x + 7 < n) { m[cy][x + 7] = false; isFunc[cy][x + 7] = true; }
    }
  }

  static void _placeAlignment(List<List<bool>> m, List<List<bool>> isFunc, int x, int y, int n) {
    final pat = <int>[31, 17, 21, 17, 31];
    for (var dy = 0; dy < 5; dy++) {
      for (var dx = 0; dx < 5; dx++) {
        final nx = x - 2 + dx, ny = y - 2 + dy;
        if (nx < 0 || nx >= n || ny < 0 || ny >= n) continue;
        m[ny][nx] = (pat[dy] >> (4 - dx)) & 1 == 1;
        isFunc[ny][nx] = true;
      }
    }
  }

  static void _placeFormat(List<List<bool>> m, List<List<bool>> isFunc, List<int> fmt, int n, int mask, {required bool temporary}) {
    // 15 bit format info ditempatkan di sekitar finder kiri-bawah (dua lokasi)
    final positions = <(int, int)>[];
    for (var i = 0; i < 8; i++) positions.add((8, i));
    positions.add((8, 8));
    positions.add((8, 7));
    positions.add((8, 6));
    positions.add((8, 5));
    positions.add((8, 4));
    positions.add((7, 8));
    positions.add((5, 8));
    positions.add((4, 8));
    positions.add((3, 8));
    positions.add((2, 8));
    positions.add((1, 8));
    positions.add((0, 8));
    // Posisi mirror di sisi kanan-bawah (untuk finder kanan atas & kiri bawah)
    for (var i = 0; i < 7; i++) positions.add((n - 1 - i, 8));
    positions.add((8, n - 1 - 7));

    var bit = 0;
    for (final (x, y) in positions) {
      if (x < 0 || x >= n || y < 0 || y >= n) continue;
      if (isFunc[y][x] && !temporary) continue;
      if (temporary && bit < 15) {
        m[y][x] = fmt[bit] == 1;
      } else if (!temporary && bit < 15) {
        m[y][x] = fmt[bit] == 1;
        isFunc[y][x] = true;
      }
      bit++;
      if (bit >= 15) break;
    }
  }

  static void _placeCodewords(List<List<bool>> m, List<List<bool>> isFunc, List<int> codewords, int n) {
    var bitIndex = 0;
    var totalBits = codewords.length * 8;
    var x = n - 1;
    var y = n - 1;
    var up = true;
    while (x >= 0) {
      if (x == 6) x -= 1; // lewati kolom timing
      while (y >= 0 && y < n) {
        if (!isFunc[y][x] && bitIndex < totalBits) {
          final bit = (codewords[bitIndex ~/ 8] >> (7 - (bitIndex % 8))) & 1;
          m[y][x] = bit == 1;
          bitIndex++;
        }
        y += up ? -1 : 1;
      }
      up = !up;
      x -= 1;
      y += up ? 1 : -1;
      if (y < 0) y = 0;
      if (y >= n) y = n - 1;
    }
  }

  static void _applyMask(List<List<bool>> m, List<List<bool>> isFunc, int mask, int n) {
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        if (isFunc[y][x]) continue;
        bool cond;
        switch (mask) {
          case 0: cond = ((x + y) % 2 == 0); break;
          case 1: cond = (y % 2 == 0); break;
          case 2: cond = (x % 3 == 0); break;
          case 3: cond = ((x + y) % 3 == 0); break;
          case 4: cond = (((x ~/ 3) + (y ~/ 2)) % 2 == 0); break;
          case 5: cond = ((x * y) % 2 + (x * y) % 3 == 0); break;
          case 6: cond = (((x * y) % 2 + (x * y) % 3) % 2 == 0); break;
          case 7: cond = (((x + y) % 2 + (x * y) % 3) % 2 == 0); break;
          default: cond = false;
        }
        if (cond) m[y][x] = !m[y][x];
      }
    }
  }

  static int _penalty(List<List<bool>> m, int n) {
    var p = 0;
    // Penalty 1: 5 modul sama berjejak
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        var cnt = 1;
        var cx = x;
        while (cx + 1 < n && m[y][cx + 1] == m[y][x]) { cnt++; cx++; }
        if (cnt >= 5) p += 3 + (cnt - 5);
        cnt = 1;
        var cy = y;
        while (cy + 1 < n && m[cy + 1][x] == m[y][x]) { cnt++; cy++; }
        if (cnt >= 5) p += 3 + (cnt - 5);
      }
    }
    // Penalty 2: blok 2x2 sama
    for (var y = 0; y < n - 1; y++) {
      for (var x = 0; x < n - 1; x++) {
        final v = m[y][x];
        if (v == m[y][x + 1] && v == m[y + 1][x] && v == m[y + 1][x + 1]) p += 3;
      }
    }
    // Penalty 3: pola 1:1:3:1:1 (4 baris/kolom) dengan posisi sebelum & sesudahnya hitam
    for (var y = 0; y < n; y++) {
      for (var x = 0; x <= n - 6; x++) {
        final bits = List.generate(6, (i) => m[y][x + i] ? 1 : 0);
        if (bits == [1, 0, 1, 1, 1, 0] || bits == [0, 1, 1, 1, 0, 1]) {
          // cek 4 modul sebelum & setelah
          bool ok = false;
          if (x - 4 >= 0) {
            ok = m[y][x - 4] == 1 && m[y][x - 3] == 1 && m[y][x - 2] == 1 && m[y][x - 1] == 1;
          }
          if (!ok && x + 6 < n) {
            ok = m[y][x + 6] == 1 && m[y][x + 7] == 1 && m[y][x + 8] == 1 && m[y][x + 9] == 1;
          }
          if (ok) p += 40;
        }
      }
    }
    for (var x = 0; x < n; x++) {
      for (var y = 0; y <= n - 6; y++) {
        final bits = List.generate(6, (i) => m[y + i][x] ? 1 : 0);
        if (bits == [1, 0, 1, 1, 1, 0] || bits == [0, 1, 1, 1, 0, 1]) {
          bool ok = false;
          if (y - 4 >= 0) {
            ok = m[y - 4][x] == 1 && m[y - 3][x] == 1 && m[y - 2][x] == 1 && m[y - 1][x] == 1;
          }
          if (!ok && y + 6 < n) {
            ok = m[y + 6][x] == 1 && m[y + 7][x] == 1 && m[y + 8][x] == 1 && m[y + 9][x] == 1;
          }
          if (ok) p += 40;
        }
      }
    }
    // Penalty 4: persentase modul hitam
    var dark = 0;
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        if (m[y][x]) dark++;
      }
    }
    final pct = (dark * 100) / (n * n);
    var prev = ((pct / 5).round() - 10).abs();
    p += prev * 10;
    return p;
  }
}

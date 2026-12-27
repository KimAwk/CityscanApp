import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/services.dart' show rootBundle;
import 'package:image/image.dart' as img;
import 'package:flutter_litert/flutter_litert.dart';

import '../app_constants.dart';

// [PHIÊN 22] AI CHẠY NGAY TRÊN ĐIỆN THOẠI (không gửi ảnh lên server để nhận diện nữa)
//
// Model: assets/models/cityscan_model.tflite (YOLO26l v9, 4 lớp, ảnh vào 1024 x 1024, trọng số INT8)
//        assets/models/cityscan_model.json   (tên lớp, ngưỡng) - tạo bằng ai-service/chuyen_tflite.py
//
// Các bước cho 1 ảnh (chạy trong 1 isolate riêng nên giao diện không bị đứng):
//   1. Đọc ảnh, xoay đúng chiều theo EXIF. Ảnh JPEG lớn được giải mã thu nhỏ 2/4/8 lần ngay lúc
//      giải mã (nhanh hơn nhiều), vẫn giữ cạnh dài >= 960 px.
//   2. Đo chất lượng ảnh: độ sáng, độ nét (phương sai Laplacian), kích thước (giống ai-service cũ).
//   3. Letterbox: thu ảnh vào khung 1024 x 1024 giữ tỉ lệ, phần thừa tô xám 114, chia 255.
//   4. Chạy model (flutter_litert = TensorFlow Lite / LiteRT, CPU 4 luồng).
//   5. Hậu xử lý: mỗi cột của đầu ra [4 + số lớp, 21504] là 1 khung (cx, cy, w, h) và điểm từng lớp.
//      Giữ khung có điểm >= 0,25, NMS theo từng lớp (IoU > 0,7 thì bỏ khung điểm thấp hơn),
//      đổi tọa độ về ảnh gốc.
// Kết quả cùng dạng với ai-service/app.py cũ, app gửi nguyên kết quả này lên server (trường ai_result).

class AiTrenMay {
  AiTrenMay._();

  static const String _fileModel = 'assets/models/cityscan_model.tflite';
  static const String _fileThongTin = 'assets/models/cityscan_model.json';

  static SendPort? _guiViec; // cổng gửi ảnh cho isolate AI
  static Future<bool>? _dangKhoiDong;
  static final Map<int, Completer<Map<String, dynamic>>> _choKetQua = {};
  static int _soViec = 0;

  /// Lỗi lúc nạp model (để hiện cho người dùng / ghi log), null nếu chưa lỗi
  static String? loiKhoiDong;

  /// Nạp model sẵn (gọi khi mở màn chụp ảnh để lần nhận diện đầu nhanh hơn). Gọi nhiều lần không sao.
  static Future<bool> khoiDong() => _dangKhoiDong ??= _khoiDong();

  static Future<bool> _khoiDong() async {
    try {
      final model = await rootBundle.load(_fileModel);
      final thongTin = jsonDecode(await rootBundle.loadString(_fileThongTin)) as Map<String, dynamic>;
      final nhanTin = ReceivePort();
      final sanSang = Completer<bool>();
      nhanTin.listen((tin) {
        if (tin == null || tin is List) {
          // Isolate AI dừng hẳn (null) hoặc gặp lỗi không bắt được (List): báo lỗi các ảnh đang chờ,
          // lần nhận diện sau tự nạp lại model
          if (tin is List && tin.isNotEmpty) {
            loiKhoiDong = '${tin.first}';
          } else {
            loiKhoiDong ??= 'Isolate AI đã dừng';
          }
          for (final cho in _choKetQua.values) {
            cho.complete({'loi': loiKhoiDong});
          }
          _choKetQua.clear();
          _guiViec = null;
          _dangKhoiDong = null;
          if (!sanSang.isCompleted) sanSang.complete(false);
          nhanTin.close();
        } else if (tin is SendPort) {
          _guiViec = tin;
          if (!sanSang.isCompleted) sanSang.complete(true);
        } else if (tin is Map) {
          if (tin['loi_khoi_dong'] != null) {
            loiKhoiDong = '${tin['loi_khoi_dong']}';
            if (!sanSang.isCompleted) sanSang.complete(false);
            return;
          }
          _choKetQua.remove(tin['id'])?.complete(Map<String, dynamic>.from(tin));
        }
      });
      await Isolate.spawn(
        _isolateAI,
        _KhoiTao(
          nhanTin.sendPort,
          TransferableTypedData.fromList([
            model.buffer.asUint8List(model.offsetInBytes, model.lengthInBytes),
          ]),
          thongTin,
        ),
        debugName: 'AiTrenMay',
        onError: nhanTin.sendPort,
        onExit: nhanTin.sendPort,
      );
      final ok = await sanSang.future.timeout(const Duration(seconds: 30), onTimeout: () => false);
      if (!ok) {
        loiKhoiDong ??= 'Nạp model quá lâu';
        _dangKhoiDong = null; // lần sau thử lại
        nhanTin.close();
      }
      return ok;
    } catch (e) {
      loiKhoiDong = '$e';
      _dangKhoiDong = null;
      debugPrint('AI trên máy: không nạp được model: $e');
      return false;
    }
  }

  /// Nhận diện 1 ảnh. Trả về kết quả (dạng giống ai-service cũ, gửi được thẳng lên server)
  /// hoặc null nếu máy không chạy được model.
  static Future<Map<String, dynamic>?> phanTich(String duongDanAnh) async {
    if (!await khoiDong() || _guiViec == null) return null;
    final id = ++_soViec;
    final cho = Completer<Map<String, dynamic>>();
    _choKetQua[id] = cho;
    _guiViec!.send({'id': id, 'path': duongDanAnh});
    final tin = await cho.future.timeout(
      const Duration(seconds: 90),
      onTimeout: () {
        _choKetQua.remove(id);
        return {'loi': 'Nhận diện quá lâu'};
      },
    );
    if (tin['loi'] != null) {
      debugPrint('AI trên máy: lỗi khi nhận diện: ${tin['loi']}');
      return null;
    }
    final kq = Map<String, dynamic>.from(tin['ket_qua'] as Map);
    capNhatLoaiAI(kq['classes']); // các loại model trên máy nhận diện được
    return kq;
  }

  // ---------- Lời báo cho người dùng (trước đây server tạo ở POST /reports/ai-preview) ----------

  // Lý do dễ hiểu khi AI không nhận ra sự cố, theo kết quả đo chất lượng ảnh
  static const Map<String, String> _lyDoAnh = {
    'too_dark': 'Ảnh quá tối: hãy chụp ở nơi đủ sáng hoặc bật đèn flash',
    'too_bright': 'Ảnh bị lóa / quá sáng: tránh chụp ngược sáng',
    'blurry': 'Ảnh bị mờ hoặc rung: giữ máy chắc tay, chạm vào sự cố trên màn hình để lấy nét',
    'too_small': 'Ảnh quá nhỏ (độ phân giải thấp): hãy chụp trực tiếp bằng camera',
  };

  static const double _doNetMoRo = 60; // [DF_06] mờ rõ rệt: mức dùng khi AI vẫn nhận ra sự cố

  /// Kết quả nhận diện -> trạng thái và lời báo cho màn gửi báo cáo.
  /// { status: 'detected' | 'no_detection' | 'error', label, confidence, count, blurry, reasons, message }
  static Map<String, dynamic> xemTruoc(Map<String, dynamic>? kq) {
    if (kq == null || kq['detections'] is! List) {
      return {
        'status': 'error',
        'message': 'AI trên máy chưa xem được ảnh này. Bạn vẫn gửi phản ánh bình thường',
      };
    }
    // Đã xếp tin cậy cao nhất lên đầu
    final hopLe = (kq['detections'] as List)
        .whereType<Map>()
        .where((d) => kAiCategories.contains('${d['label']}'))
        .toList();
    final chatLuong = kq['quality'] as Map?;
    final vanDe = [...((chatLuong?['issues'] as List?) ?? const [])];
    // [DF_06] AI đã nhận ra sự cố thì chỉ báo mờ khi ảnh mờ rõ rệt, để ảnh chỉ hơi mềm nét không bị nhắc
    final doNet = (chatLuong?['sharpness'] as num?) ?? 0;
    if (hopLe.isNotEmpty && doNet >= _doNetMoRo) vanDe.remove('blurry');
    final loiAnh = [
      for (final v in vanDe)
        if (_lyDoAnh.containsKey('$v')) _lyDoAnh['$v']!,
    ];
    if (hopLe.isEmpty) {
      final tenAI = [for (final l in kAiCategories) kCategoryNames[l]!.toLowerCase()];
      final chuaHoc = kCategoryNames.keys.where((l) => !kAiCategories.contains(l));
      final dsTen = tenAI.length > 1
          ? '${tenAI.sublist(0, tenAI.length - 1).join(', ')} hay ${tenAI.last}'
          : tenAI.join();
      return {
        'status': 'no_detection',
        'count': 0,
        'reasons': [
          ...loiAnh,
          'Không thấy $dsTen trong ảnh: có thể chụp quá xa, sự cố bị che khuất, '
              'hoặc ảnh không phải hiện trường',
          for (final l in chuaHoc)
            'Nếu là ${kCategoryNames[l]!.toLowerCase()}: AI chưa được huấn luyện nhận diện loại này, '
                'bạn chọn loại "${kCategoryNames[l]}" và gửi bình thường, kiểm duyệt viên sẽ duyệt',
        ],
        'message': loiAnh.isNotEmpty
            ? 'AI chưa nhận ra sự cố, có thể do chất lượng ảnh. Hãy chụp lại'
            : 'AI chưa thấy sự cố rõ ràng trong ảnh. Hãy chụp lại gần hơn',
      };
    }
    final dau = hopLe.first;
    final loai = '${dau['label']}';
    final tinCay = (dau['confidence'] as num).toDouble();
    final soVatThe = hopLe.where((d) => '${d['label']}' == loai).length;
    return {
      'status': 'detected',
      'label': loai,
      'confidence': tinCay,
      'count': soVatThe,
      // [DF_06] Vẫn báo chất lượng ảnh khi AI nhận ra sự cố (trước đây chỉ báo khi AI không thấy gì)
      'blurry': vanDe.contains('blurry'),
      'reasons': loiAnh,
      'message': 'AI nhận diện: ${kCategoryNames[loai]} (độ tin cậy ${(tinCay * 100).round()}%'
          '${soVatThe > 1 ? ', $soVatThe vị trí' : ''})',
    };
  }
}

// ======================= PHẦN CHẠY TRONG ISOLATE AI =======================

class _KhoiTao {
  final SendPort traVe;
  final TransferableTypedData model;
  final Map<String, dynamic> thongTin;
  _KhoiTao(this.traVe, this.model, this.thongTin);
}

Future<void> _isolateAI(_KhoiTao kt) async {
  final _BoNhanDien bo;
  try {
    bo = _BoNhanDien(kt.model.materialize().asUint8List(), kt.thongTin);
  } catch (e) {
    kt.traVe.send({'loi_khoi_dong': '$e'});
    return;
  }
  final nhanViec = ReceivePort();
  kt.traVe.send(nhanViec.sendPort);
  await for (final tin in nhanViec) {
    if (tin is! Map) continue;
    final id = tin['id'];
    try {
      kt.traVe.send({'id': id, 'ket_qua': bo.chay('${tin['path']}')});
    } catch (e) {
      kt.traVe.send({'id': id, 'loi': '$e'});
    }
  }
}

// Ảnh đã đọc: điểm ảnh RGB liền nhau (3 byte / điểm), đã xoay đúng chiều
class _Anh {
  final Uint8List rgb;
  final int rong, cao; // kích thước ảnh đang có (có thể đã thu nhỏ lúc giải mã)
  final int rongGoc, caoGoc; // kích thước ảnh gốc (đã xoay đúng chiều)
  _Anh(this.rgb, this.rong, this.cao, this.rongGoc, this.caoGoc);
}

class _Khung {
  final double x1, y1, x2, y2, diem;
  final int lop;
  _Khung(this.x1, this.y1, this.x2, this.y2, this.diem, this.lop);
  double get dienTich => math.max(0, x2 - x1) * math.max(0, y2 - y1);
}

class _BoNhanDien {
  // Ngưỡng đánh giá chất lượng ảnh (giống ai-service/app.py, hiệu chỉnh trên dataset)
  static const double _doSangToi = 50; // độ sáng trung bình (0 - 255) dưới mức này: quá tối
  static const double _doSangLoa = 215; // trên mức này: lóa / cháy sáng
  static const double _doNetMo = 100; // phương sai ảnh biên Laplacian dưới mức này: mờ / rung
  static const int _canhNhoNhat = 300; // cạnh ngắn của ảnh gốc dưới mức này (pixel): quá nhỏ
  static const int _canhDoChatLuong = 800; // thu ảnh xám về cạnh dài 800 px rồi mới đo
  static const int _canhGiaiMaToiThieu = 960; // giải mã thu nhỏ nhưng giữ cạnh dài >= 960 px

  final Interpreter _may;
  final String tenModel;
  final List<String> nhan; // mã loại theo thứ tự lớp của model
  final List<String> nhanGoc; // nhãn gốc lúc train
  final double nguongDiem;
  final double nguongIou;
  final int soKhungToiDa;
  late final int imgsz;
  late final bool _nchw; // đầu vào [1, 3, S, S] (true) hay [1, S, S, 3]
  late final int _soHang, _soCot; // đầu ra đã quy về [4 + số lớp, số khung]
  late final bool _raChuyenVi; // đầu ra dạng [1, số khung, 4 + số lớp]
  late final Float32List _vao;
  late final Float32List _ra;

  _BoNhanDien(Uint8List model, Map<String, dynamic> tt)
      : _may = Interpreter.fromBuffer(
          model,
          options: InterpreterOptions()..threads = math.max(1, math.min(4, Platform.numberOfProcessors)),
        ),
        tenModel = '${tt['model'] ?? 'cityscan_model.tflite'}',
        nhan = List<String>.from(tt['labels'] as List),
        nhanGoc = List<String>.from((tt['labels_goc'] ?? tt['labels']) as List),
        nguongDiem = (tt['conf'] as num?)?.toDouble() ?? 0.25,
        nguongIou = (tt['iou'] as num?)?.toDouble() ?? 0.7,
        soKhungToiDa = (tt['max_det'] as num?)?.toInt() ?? 300 {
    final vao = _may.getInputTensor(0).shape;
    _nchw = vao[1] == 3;
    imgsz = _nchw ? vao[2] : vao[1];
    final ra = _may.getOutputTensor(0).shape;
    _raChuyenVi = ra[1] > ra[2];
    _soHang = _raChuyenVi ? ra[2] : ra[1];
    _soCot = _raChuyenVi ? ra[1] : ra[2];
    if (_soHang - 4 != nhan.length) {
      throw StateError('Model có ${_soHang - 4} lớp nhưng file .json ghi ${nhan.length} lớp');
    }
    _vao = Float32List(imgsz * imgsz * 3);
    _ra = Float32List(_soHang * _soCot);
  }

  Map<String, dynamic> chay(String duongDan) {
    final dongHo = Stopwatch()..start();
    final anh = _docAnh(File(duongDan).readAsBytesSync());
    final chatLuong = _danhGiaChatLuong(anh);
    final lb = _letterbox(anh);

    final dongHoModel = Stopwatch()..start();
    _may.run(_vao.buffer.asUint8List(), _ra.buffer);
    final msModel = dongHoModel.elapsedMilliseconds;

    final khung = _hauXuLy();
    // Tọa độ trên khung 1024 -> ảnh đang có -> ảnh gốc
    final heSoX = anh.rongGoc / anh.rong;
    final heSoY = anh.caoGoc / anh.cao;
    final dienTichAnh = anh.rongGoc * anh.caoGoc.toDouble();
    final detections = <Map<String, dynamic>>[];
    for (final k in khung) {
      final x1 = _kep((k.x1 - lb.trai) / lb.r, 0, anh.rong.toDouble()) * heSoX;
      final y1 = _kep((k.y1 - lb.tren) / lb.r, 0, anh.cao.toDouble()) * heSoY;
      final x2 = _kep((k.x2 - lb.trai) / lb.r, 0, anh.rong.toDouble()) * heSoX;
      final y2 = _kep((k.y2 - lb.tren) / lb.r, 0, anh.cao.toDouble()) * heSoY;
      if (x2 <= x1 || y2 <= y1) continue;
      detections.add({
        'label': nhan[k.lop],
        'label_goc': nhanGoc[k.lop],
        'confidence': _tron(k.diem, 3),
        'bbox': [_tron(x1, 1), _tron(y1, 1), _tron(x2, 1), _tron(y2, 1)],
        'area_ratio': _tron((x2 - x1) * (y2 - y1) / dienTichAnh, 4),
      });
    }

    // Tổng hợp theo loại: số vật thể, tổng diện tích (chặn trần 1), tin cậy cao nhất
    final summary = <String, Map<String, dynamic>>{};
    for (final d in detections) {
      final s = summary.putIfAbsent(
        d['label'] as String,
        () => {'count': 0, 'area_ratio': 0.0, 'max_confidence': 0.0},
      );
      s['count'] = (s['count'] as int) + 1;
      s['area_ratio'] = _tron(math.min(1.0, (s['area_ratio'] as double) + (d['area_ratio'] as double)), 4);
      s['max_confidence'] = math.max(s['max_confidence'] as double, d['confidence'] as double);
    }

    return {
      'detections': detections,
      'count': detections.length,
      'summary': summary,
      'image_size': {'width': anh.rongGoc, 'height': anh.caoGoc},
      'quality': chatLuong,
      'classes': nhan,
      'model': tenModel,
      'imgsz': imgsz,
      'ms': dongHo.elapsedMilliseconds, // cả quá trình (đọc ảnh + model + hậu xử lý)
      'ms_model': msModel,
    };
  }

  // 1. Đọc ảnh, xoay đúng chiều. JPEG lớn: giải mã thu nhỏ (nhanh hơn nhiều)
  _Anh _docAnh(Uint8List bytes) {
    img.Image? anh;
    var rongGoc = 0;
    var caoGoc = 0;
    final laJpeg = bytes.length > 3 && bytes[0] == 0xFF && bytes[1] == 0xD8;
    if (laJpeg) {
      final info = img.JpegDecoder().startDecode(bytes);
      final w = info?.width ?? 0;
      final h = info?.height ?? 0;
      final canhDai = math.max(w, h);
      var tiLe = 1;
      for (final s in const [8, 4, 2]) {
        if (canhDai / s >= _canhGiaiMaToiThieu) {
          tiLe = s;
          break;
        }
      }
      // Thư viện image tự xoay ảnh JPEG theo EXIF ngay khi giải mã
      anh = img.decodeJpg(bytes, scale: tiLe);
      if (anh != null && w > 0 && h > 0) {
        final daXoay90 = (anh.width > anh.height) != (w > h);
        rongGoc = daXoay90 ? h : w;
        caoGoc = daXoay90 ? w : h;
      }
    } else {
      anh = img.decodeImage(bytes);
      if (anh != null &&
          anh.exif.imageIfd.hasOrientation &&
          anh.exif.imageIfd.orientation != 1) {
        anh = img.bakeOrientation(anh);
      }
    }
    if (anh == null) throw const FormatException('File không phải ảnh hợp lệ');
    if (rongGoc <= 0 || caoGoc <= 0) {
      rongGoc = anh.width;
      caoGoc = anh.height;
    }
    if (anh.format != img.Format.uint8 || anh.hasPalette) {
      anh = anh.convert(format: img.Format.uint8, numChannels: 3);
    }
    var rgb = anh.getBytes(order: img.ChannelOrder.rgb);
    if (rgb.length != anh.width * anh.height * 3) {
      // Phòng hờ dữ liệu có đệm cuối hàng: chép lại từng điểm ảnh
      rgb = Uint8List(anh.width * anh.height * 3);
      var i = 0;
      for (final p in anh) {
        rgb[i++] = p.r.toInt();
        rgb[i++] = p.g.toInt();
        rgb[i++] = p.b.toInt();
      }
    }
    return _Anh(rgb, anh.width, anh.height, rongGoc, caoGoc);
  }

  // 2. Độ sáng, độ nét, kích thước (cùng cách đo và ngưỡng với ai-service/app.py cũ)
  Map<String, dynamic> _danhGiaChatLuong(_Anh a) {
    // Ảnh xám thu nhỏ về cạnh dài 800 px (lấy trung bình từng ô)
    final heSo = math.min(1.0, _canhDoChatLuong / math.max(a.rong, a.cao));
    final tw = math.max(1, (a.rong * heSo).round());
    final th = math.max(1, (a.cao * heSo).round());
    final tong = Float64List(tw * th);
    final dem = Int32List(tw * th);
    final cotDich = Int32List(a.rong);
    for (var x = 0; x < a.rong; x++) {
      cotDich[x] = math.min(tw - 1, x * tw ~/ a.rong);
    }
    var i = 0;
    for (var y = 0; y < a.cao; y++) {
      final hangDich = math.min(th - 1, y * th ~/ a.cao) * tw;
      for (var x = 0; x < a.rong; x++) {
        final o = hangDich + cotDich[x];
        tong[o] += a.rgb[i] * 0.299 + a.rgb[i + 1] * 0.587 + a.rgb[i + 2] * 0.114;
        dem[o]++;
        i += 3;
      }
    }
    final xam = Uint8List(tw * th);
    var tongSang = 0.0;
    for (var k = 0; k < xam.length; k++) {
      final v = dem[k] == 0 ? 0 : math.min(255, math.max(0, (tong[k] / dem[k]).round()));
      xam[k] = v;
      tongSang += v;
    }
    final doSang = tongSang / xam.length;

    // Độ nét: lọc Laplacian [0 1 0; 1 -4 1; 0 1 0] + 128 (chặn 0..255), lấy phương sai.
    // Viền ngoài cùng giữ nguyên giá trị xám (như bộ lọc của thư viện PIL)
    var s1 = 0.0;
    var s2 = 0.0;
    for (var y = 0; y < th; y++) {
      for (var x = 0; x < tw; x++) {
        final o = y * tw + x;
        int v;
        if (x == 0 || y == 0 || x == tw - 1 || y == th - 1) {
          v = xam[o];
        } else {
          v = math.min(255, math.max(0, 128 + xam[o - tw] + xam[o + tw] + xam[o - 1] + xam[o + 1] - 4 * xam[o]));
        }
        s1 += v;
        s2 += v * v;
      }
    }
    final n = (tw * th).toDouble();
    final doNet = s2 / n - (s1 / n) * (s1 / n);

    final vanDe = <String>[];
    if (doSang < _doSangToi) {
      vanDe.add('too_dark');
    } else if (doSang > _doSangLoa) {
      vanDe.add('too_bright');
    }
    // Ảnh tối thì ít biên sẵn rồi, không kết luận mờ để tránh báo sai 2 lỗi
    if (!vanDe.contains('too_dark') && doNet < _doNetMo) vanDe.add('blurry');
    if (math.min(a.rongGoc, a.caoGoc) < _canhNhoNhat) vanDe.add('too_small');
    return {'brightness': _tron(doSang, 1), 'sharpness': _tron(doNet, 1), 'issues': vanDe};
  }

  // 3. Letterbox vào khung S x S (nội suy song tuyến như cv2.INTER_LINEAR), ghi thẳng vào đầu vào model
  ({double r, int trai, int tren}) _letterbox(_Anh a) {
    final s = imgsz;
    final w = a.rong;
    final h = a.cao;
    final r = math.min(s / h, s / w);
    final nw = math.max(1, (w * r).round());
    final nh = math.max(1, (h * r).round());
    final trai = ((s - nw) / 2 - 0.1).round();
    final tren = ((s - nh) / 2 - 0.1).round();
    _vao.fillRange(0, _vao.length, 114 / 255);

    final x0 = Int32List(nw);
    final x1 = Int32List(nw);
    final fx = Float32List(nw);
    final buocX = w / nw;
    for (var x = 0; x < nw; x++) {
      final sx = _kep((x + 0.5) * buocX - 0.5, 0, (w - 1).toDouble());
      final i = sx.floor();
      x0[x] = i * 3;
      x1[x] = math.min(i + 1, w - 1) * 3;
      fx[x] = sx - i;
    }
    final kenh = s * s;
    final buocY = h / nh;
    final rgb = a.rgb;
    for (var y = 0; y < nh; y++) {
      final sy = _kep((y + 0.5) * buocY - 0.5, 0, (h - 1).toDouble());
      final j = sy.floor();
      final fy = sy - j;
      final hang0 = j * w * 3;
      final hang1 = math.min(j + 1, h - 1) * w * 3;
      final dong = (tren + y) * s + trai;
      for (var x = 0; x < nw; x++) {
        final f = fx[x];
        for (var c = 0; c < 3; c++) {
          final a0 = rgb[hang0 + x0[x] + c];
          final b0 = rgb[hang0 + x1[x] + c];
          final c0 = rgb[hang1 + x0[x] + c];
          final d0 = rgb[hang1 + x1[x] + c];
          final tren0 = a0 + (b0 - a0) * f;
          final duoi0 = c0 + (d0 - c0) * f;
          final v = (tren0 + (duoi0 - tren0) * fy) / 255;
          if (_nchw) {
            _vao[c * kenh + dong + x] = v;
          } else {
            _vao[(dong + x) * 3 + c] = v;
          }
        }
      }
    }
    return (r: r, trai: trai, tren: tren);
  }

  double _o(int hang, int cot) => _raChuyenVi ? _ra[cot * _soHang + hang] : _ra[hang * _soCot + cot];

  // 5. Lọc theo điểm + NMS theo từng lớp. Tọa độ trả về theo khung S x S
  List<_Khung> _hauXuLy() {
    final soLop = _soHang - 4;
    // Model xuất tọa độ chuẩn hóa 0..1 (nhân với S) hay theo pixel: xem giá trị lớn nhất
    var lonNhat = 0.0;
    for (var i = 0; i < _soCot; i++) {
      final v = _o(0, i);
      if (v > lonNhat) lonNhat = v;
    }
    final heSo = lonNhat <= 2 ? imgsz.toDouble() : 1.0;

    final ungVien = <_Khung>[];
    for (var i = 0; i < _soCot; i++) {
      var diem = -1.0;
      var lop = 0;
      for (var c = 0; c < soLop; c++) {
        final p = _o(4 + c, i);
        if (p > diem) {
          diem = p;
          lop = c;
        }
      }
      if (diem < nguongDiem) continue;
      final cx = _o(0, i) * heSo;
      final cy = _o(1, i) * heSo;
      final bw = _o(2, i) * heSo;
      final bh = _o(3, i) * heSo;
      ungVien.add(_Khung(cx - bw / 2, cy - bh / 2, cx + bw / 2, cy + bh / 2, diem, lop));
    }
    ungVien.sort((a, b) => b.diem.compareTo(a.diem));
    if (ungVien.length > 3000) ungVien.removeRange(3000, ungVien.length);

    final giu = <_Khung>[];
    for (final k in ungVien) {
      if (giu.length >= soKhungToiDa) break;
      if (giu.any((g) => g.lop == k.lop && _iou(g, k) > nguongIou)) continue;
      giu.add(k);
    }
    return giu;
  }

  static double _iou(_Khung a, _Khung b) {
    final rong = math.min(a.x2, b.x2) - math.max(a.x1, b.x1);
    final cao = math.min(a.y2, b.y2) - math.max(a.y1, b.y1);
    if (rong <= 0 || cao <= 0) return 0;
    final giao = rong * cao;
    final hop = a.dienTich + b.dienTich - giao;
    return hop > 0 ? giao / hop : 0;
  }

  static double _kep(double v, double thap, double cao) => v < thap ? thap : (v > cao ? cao : v);

  static double _tron(num v, int so) {
    final m = math.pow(10, so);
    return (v * m).round() / m;
  }
}

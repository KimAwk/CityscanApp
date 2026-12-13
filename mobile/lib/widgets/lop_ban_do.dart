import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';

// [PHIÊN 23] LỚP NỀN BẢN ĐỒ DÙNG CHUNG
// - Máy chủ OSM Pháp (tile.openstreetmap.fr/hot) cũ: máy chủ tình nguyện, hay lỗi trên mạng di động
//   nên bản đồ chỉ hiện màu xám
// - CARTO (basemaps.cartocdn.com) nay bắt buộc khóa API, không có khóa thì ô bản đồ in chữ
//   "API KEY REQUIRED" nên cũng không dùng
// Nay dùng máy chủ OpenStreetMap chính (không cần khóa, phải gửi tên app qua userAgentPackageName),
// lỗi thì lấy bản đồ đường phố của Esri. Ghi nguồn: © OpenStreetMap, Esri
TileLayer lopNenBanDo() => TileLayer(
      urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
      fallbackUrl:
          'https://server.arcgisonline.com/ArcGIS/rest/services/World_Street_Map/MapServer/tile/{z}/{y}/{x}',
      userAgentPackageName: 'vn.edu.vlu.cityscan',
      maxNativeZoom: 19,
      errorTileCallback: (tile, loi, _) => debugPrint('Lỗi tải ô bản đồ ${tile.coordinates}: $loi'),
    );

// Dòng ghi nguồn nhỏ ở góc bản đồ
Widget ghiNguonBanDo() =>
    SimpleAttributionWidget(source: const Text('© OpenStreetMap contributors, Esri'));

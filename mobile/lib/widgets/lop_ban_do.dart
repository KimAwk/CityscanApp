import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';

// [PHIÊN 23] LỚP NỀN BẢN ĐỒ DÙNG CHUNG
// Trước đây dùng máy chủ OSM Pháp (tile.openstreetmap.fr/hot): máy chủ tình nguyện, hay chậm / lỗi,
// điện thoại dùng mạng di động ở Việt Nam có lúc tải không được nên bản đồ chỉ hiện màu xám.
// Nay dùng nền CARTO Voyager (dữ liệu OpenStreetMap, máy chủ CDN toàn cầu, không cần khóa),
// lỗi thì lấy từ máy chủ OSM chính. Theo điều khoản phải ghi nguồn: © OpenStreetMap, © CARTO
// (xem widget GhiNguonBanDo bên dưới).
TileLayer lopNenBanDo() => TileLayer(
      urlTemplate: 'https://basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}.png',
      fallbackUrl: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
      userAgentPackageName: 'vn.edu.vlu.cityscan',
      maxNativeZoom: 19,
      errorTileCallback: (tile, loi, _) => debugPrint('Lỗi tải ô bản đồ ${tile.coordinates}: $loi'),
    );

// Dòng ghi nguồn nhỏ ở góc bản đồ
Widget ghiNguonBanDo() => SimpleAttributionWidget(source: const Text('© OpenStreetMap, © CARTO'));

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

// Ghi nguồn bản đồ: điều khoản của OpenStreetMap và Esri bắt buộc ghi nguồn khi dùng bản đồ của họ,
// nên không bỏ hẳn mà thu thành 1 dòng chữ rất nhỏ, không nền, giữa đáy bản đồ
// (bỏ chữ "flutter_map |" và khung trắng của SimpleAttributionWidget)
Widget ghiNguonBanDo() => const Align(
      alignment: Alignment.bottomCenter,
      child: Padding(
        padding: EdgeInsets.only(bottom: 3),
        child: Text(
          '© OpenStreetMap · Esri',
          style: TextStyle(
            fontSize: 9,
            color: Color(0x995A6774),
            shadows: [Shadow(color: Color(0xCCFFFFFF), blurRadius: 3)],
          ),
        ),
      ),
    );

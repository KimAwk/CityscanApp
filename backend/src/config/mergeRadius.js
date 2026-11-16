// Bán kính gộp (mét) theo từng loại sự cố
// Report mới nằm trong bán kính này so với 1 sự cố cùng loại đang mở thì gộp chung
const BAN_KINH_GOP = {
  pothole: 30,      // ổ gà: nhỏ, cố định, mỗi cái cách nhau vài chục mét là cái khác
  fallen_tree: 30,  // cây đổ: 1 cây 1 chỗ
  land_subsidence: 50,    // sụt lún: vùng rộng hơn
  road_crack: 40         // [PHIÊN 14D] nứt đường: vết nứt kéo dài vài chục mét
};

const MAC_DINH = 30; // loại chưa khai báo

module.exports = (category_code) => BAN_KINH_GOP[category_code] || MAC_DINH;
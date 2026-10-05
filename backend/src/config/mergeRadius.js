// Bán kính gộp (mét) theo từng loại sự cố
// Report mới nằm trong bán kính này so với 1 sự cố cùng loại đang mở thì gộp chung
const BAN_KINH_GOP = {
  pothole: 30,      // ổ gà: nhỏ, cố định, mỗi cái cách nhau vài chục mét là cái khác
  fallen_tree: 30,  // cây đổ: 1 cây 1 chỗ
  landslide: 50,    // sụt lở: vùng rộng hơn
  flood: 150        // ngập: cả đoạn đường, người báo đứng rải rác
};

const MAC_DINH = 30; // loại khác chưa khai báo

module.exports = (category_code) => BAN_KINH_GOP[category_code] || MAC_DINH;
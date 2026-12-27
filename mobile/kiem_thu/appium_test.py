"""Kiểm thử giao diện app CityScan trên Android bằng Appium (chạy lần lượt từ trên xuống)."""
import os
import time

import pytest
from appium import webdriver
from appium.options.android import UiAutomator2Options
from appium.webdriver.common.appiumby import AppiumBy

TAI_KHOAN, MAT_KHAU = "nguoidan_test", "Test@123"
ANH = os.path.join(os.environ.get("KQ", "."), "anh_appium")


class App:
    def __init__(self):
        o = UiAutomator2Options()
        o.app_package = "com.example.mobile"
        o.app_activity = ".MainActivity"
        o.no_reset = True
        o.new_command_timeout = 300
        # Không hiện bàn phím ảo: ẩn bàn phím bằng nút Back sẽ thoát luôn khỏi app
        o.set_capability("appium:hideKeyboard", True)
        o.set_capability("appium:uiautomator2ServerInstallTimeout", 120000)
        o.set_capability("appium:adbExecTimeout", 120000)
        self.d = webdriver.Remote("http://127.0.0.1:4723", options=o)
        # App có hiệu ứng chạy liên tục nên không chờ màn hình đứng yên
        self.d.update_settings({"waitForIdleTimeout": 0})

    def tim(self, chu, loai="*", dung=False):
        """Tìm phần tử theo chữ hiển thị (Flutter đưa chữ ra content-desc hoặc text)."""
        dk = (f'@content-desc="{chu}" or @text="{chu}"' if dung
              else f'contains(@content-desc,"{chu}") or contains(@text,"{chu}")')
        return self.d.find_elements(AppiumBy.XPATH, f"//{loai}[{dk}]")

    def cho(self, chu, giay=30, loai="*", dung=False):
        het = time.time() + giay
        while time.time() < het:
            ds = self.tim(chu, loai, dung)
            if ds:
                return ds[0]
            # Hộp "... isn't responding" của máy ảo che app thì bấm Wait
            for nut in self.d.find_elements(AppiumBy.ID, "android:id/aerr_wait"):
                nut.click()
            time.sleep(0.3)
        raise AssertionError(f'Không thấy "{chu}" sau {giay} giây')

    def bam(self, chu, giay=30, loai="*", dung=False):
        self.cho(chu, giay, loai, dung).click()

    def nhap(self, thu_tu, chu):
        self.cho("Chào bạn quay lại với CityScan")
        o = self.d.find_elements(AppiumBy.CLASS_NAME, "android.widget.EditText")[thu_tu]
        o.click()
        time.sleep(0.5)
        o = self.d.find_elements(AppiumBy.CLASS_NAME, "android.widget.EditText")[thu_tu]
        o.clear()
        o.send_keys(chu)
        time.sleep(0.3)

    def dang_nhap(self, ten, mat_khau):
        self.nhap(0, ten)
        self.nhap(1, mat_khau)
        self.bam("Đăng nhập", loai="android.widget.Button", dung=True)

    def tab(self, ten):
        """Thanh tab nằm dưới cùng: chọn phần tử có chữ đó ở thấp nhất."""
        self.cho(ten)
        ds = [(e.rect["y"], e) for e in self.tim(ten)]
        max(ds, key=lambda x: x[0])[1].click()
        time.sleep(1)

    def lam_moi(self):
        """Đôi khi nút đã hiện trên máy ảo nhưng Appium vẫn đọc danh sách phần tử cũ:
        đưa app ra nền rồi mở lại để Android gửi danh sách mới."""
        self.d.background_app(1)
        self.d.activate_app("com.example.mobile")
        time.sleep(1.5)

    def cuon_toi(self, chu, lan=10):
        kt = self.d.get_window_size()
        for i in range(lan):
            if i == lan // 2:
                self.lam_moi()
            ds = self.tim(chu)
            if ds and ds[0].rect["y"] + ds[0].rect["height"] < kt["height"] * 0.9:
                return ds[0]
            self.d.swipe(kt["width"] // 2, int(kt["height"] * 0.72), kt["width"] // 2, int(kt["height"] * 0.36), 500)
            time.sleep(0.6)
        raise AssertionError(f'Cuộn hết màn hình vẫn không thấy "{chu}"')


@pytest.fixture(scope="module")
def app():
    a = App()
    yield a
    a.d.quit()


@pytest.fixture(autouse=True)
def chup_man_hinh(app, request):
    app.d.activate_app("com.example.mobile")  # ca trước lỡ thoát app thì mở lại, không kéo hỏng ca sau
    yield
    os.makedirs(ANH, exist_ok=True)
    app.d.save_screenshot(os.path.join(ANH, request.node.name + ".png"))
    with open(os.path.join(ANH, request.node.name + ".xml"), "w", encoding="utf-8") as f:
        f.write(app.d.page_source)


def test_01_de_trong_dang_nhap(app):
    app.cho("Chào bạn quay lại với CityScan", 90)
    app.bam("Đăng nhập", loai="android.widget.Button", dung=True)
    app.cho("Vui lòng nhập tên đăng nhập và mật khẩu", 5)


def test_02_sai_mat_khau(app):
    app.dang_nhap(TAI_KHOAN, "saimatkhau")
    app.cho("Sai tên đăng nhập hoặc mật khẩu", 20)


def test_03_dang_nhap_dung_va_huong_dan_lan_dau(app):
    app.dang_nhap(TAI_KHOAN, MAT_KHAU)
    app.cho("Chào mừng đến với CityScan", 90)
    app.bam("Đã hiểu")
    app.bam("Bỏ qua")
    app.cho("Bản đồ sự cố")


def test_04_chuyen_du_5_tab(app):
    for tab, tieu_de in [("Báo cáo", "Gửi báo cáo"), ("Thông báo", "Thông báo"),
                         ("Lịch sử", "Báo cáo của tôi"), ("Tài khoản", "Đăng xuất"),
                         ("Bản đồ", "Bản đồ sự cố")]:
        app.tab(tab)
        app.cuon_toi(tieu_de) if tab == "Tài khoản" else app.cho(tieu_de)


def test_05_gui_bao_cao_thieu_anh(app):
    app.tab("Báo cáo")
    app.cho("Gửi báo cáo")
    app.cuon_toi("Gửi phản ánh").click()
    app.cho("Thêm ảnh hiện trường để gửi báo cáo", 8)


def test_06_dang_xuat(app):
    app.tab("Tài khoản")
    app.cuon_toi("Đăng xuất").click()
    app.cho("Đăng xuất khỏi CityScan?")
    app.bam("Đăng xuất", loai="android.widget.Button", dung=True)
    app.cho("Chào bạn quay lại với CityScan")

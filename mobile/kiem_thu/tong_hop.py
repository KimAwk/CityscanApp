"""Gom kết quả integration_test và Appium thành 1 bảng Pass/Fail."""
import json
import os
import sys
import xml.etree.ElementTree as ET

KQ = sys.argv[1]
TEN_APPIUM = {
    "test_01_de_trong_dang_nhap": "Đăng nhập khi để trống thông tin",
    "test_02_sai_mat_khau": "Đăng nhập sai mật khẩu",
    "test_03_dang_nhap_dung_va_huong_dan_lan_dau": "Đăng nhập đúng, hiện hướng dẫn lần đầu",
    "test_04_chuyen_du_5_tab": "Chuyển đủ 5 tab",
    "test_05_gui_bao_cao_thieu_anh": "Gửi báo cáo khi thiếu ảnh",
    "test_06_dang_xuat": "Đăng xuất",
}
dong = []


def doc_integration():
    ten, bat_dau, loi, xong = {}, {}, {}, set()
    with open(os.path.join(KQ, "integration_test.json"), encoding="utf-8") as f:
        for s in f:
            try:
                e = json.loads(s)
            except ValueError:
                continue
            if not isinstance(e, dict):
                continue
            if e.get("type") == "testStart":
                ten[e["test"]["id"]] = e["test"]["name"]
                bat_dau[e["test"]["id"]] = e["time"]
            elif e.get("type") == "error":
                loi.setdefault(e["testID"], e["error"])
            elif e.get("type") == "testDone" and e.get("hidden") and e["result"] == "success":
                xong.add(e["testID"])
            elif e.get("type") == "testDone" and (not e.get("hidden") or e["result"] != "success"):
                i = e["testID"]
                xong.add(i)
                dat = e["result"] == "success" and not e.get("skipped")
                dong.append(("integration_test", ten[i], dat, (e["time"] - bat_dau[i]) / 1000, loi.get(i, "")))

    for i in ten:
        if i not in xong:
            dong.append(("integration_test", ten[i], False, 0, "Bị treo, không chạy xong"))


def doc_appium():
    for c in ET.parse(os.path.join(KQ, "appium.xml")).iter("testcase"):
        l = next((x for x in c if x.tag in ("failure", "error", "skipped")), None)
        dong.append(("Appium", TEN_APPIUM.get(c.get("name"), c.get("name")), l is None,
                     float(c.get("time")), "" if l is None else l.get("message", "")))


for ham, cong_cu in ((doc_integration, "integration_test"), (doc_appium, "Appium")):
    truoc = len(dong)
    try:
        ham()
    except (OSError, ET.ParseError):
        pass
    if len(dong) == truoc:
        dong.append((cong_cu, "Không chạy được, xem log", False, 0, ""))

ra = ["## KẾT QUẢ KIỂM THỬ TỰ ĐỘNG GIAO DIỆN CITYSCAN", "",
      "| STT | Công cụ | Ca kiểm thử | Kết quả | Thời gian (giây) |", "|---|---|---|---|---|"]
for i, (cc, ten, dat, giay, _) in enumerate(dong, 1):
    ra.append(f"| {i} | {cc} | {ten} | {'✅ Pass' if dat else '❌ Fail'} | {giay:.1f} |")
so_dat = sum(d[2] for d in dong)
ra += ["", f"**Tổng: {len(dong)} ca, {so_dat} Pass, {len(dong) - so_dat} Fail**"]
for cc, ten, dat, _, l in dong:
    if not dat and l:
        ra += ["", f"**{cc}: {ten}**", "```", l.strip()[:700], "```"]
bang = "\n".join(ra) + "\n"
print(bang)
with open(os.path.join(KQ, "bang_ket_qua.md"), "w", encoding="utf-8") as f:
    f.write(bang)
if os.environ.get("GITHUB_STEP_SUMMARY"):
    with open(os.environ["GITHUB_STEP_SUMMARY"], "a", encoding="utf-8") as f:
        f.write(bang)

"""integration_test gọi http://10.0.2.2:3999/<tên> thì chụp màn hình máy ảo."""
import os
import re
import subprocess
from http.server import BaseHTTPRequestHandler, HTTPServer

THU_MUC = os.path.join(os.environ["KQ"], "anh_integration_test")


class Chup(BaseHTTPRequestHandler):
    def do_GET(self):
        ten = re.sub(r"[^A-Za-z0-9_]", "", self.path) or "anh"
        anh = subprocess.run(["adb", "exec-out", "screencap", "-p"], capture_output=True, timeout=30).stdout
        with open(os.path.join(THU_MUC, ten + ".png"), "wb") as f:
            f.write(anh)
        self.send_response(200)
        self.end_headers()


HTTPServer(("0.0.0.0", 3999), Chup).serve_forever()

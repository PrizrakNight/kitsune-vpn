#!/usr/bin/env python3
"""Checks the VPN client on an Android emulator the way a user would see it.

Two Xray servers run on this machine. Each of them answers for http://kitsune.test/ with its own name,
and that address exists nowhere else, so an answer proves that the traffic went through the VPN and
tells through which server.

Usage: e2e_android.py <apk> <xray binary> <fetch binary built from core/cmd/fetch for the emulator>
Needs adb with one running emulator whose image allows `adb root`.
"""

import http.server
import json
import re
import subprocess
import sys
import tempfile
import threading
import time
import xml.etree.ElementTree as ElementTree
from pathlib import Path

PACKAGE = "io.github.prizraknight.kitsune"
HOST = "10.0.2.2"
USER = "11111111-1111-4111-8111-111111111111"
SITE = "kitsune.test"
# The name is in no DNS, so requests go to a public address where nothing listens on this port.
# The servers go by the name in the request.
SITE_ADDRESS = "8.8.4.4:80"
FETCH = "/data/local/tmp/fetch"
PAYLOAD = b"\0" * (32 << 20)


def adb(*args, check=True, timeout=120):
    result = subprocess.run(["adb", *args], capture_output=True, text=True, timeout=timeout)
    if check and result.returncode != 0:
        raise RuntimeError(f"adb {' '.join(args)}: {result.stdout}{result.stderr}")
    return result.stdout


def shell(command, **kwargs):
    return adb("shell", command, **kwargs)


def log(text):
    print(f"[{time.strftime('%H:%M:%S')}] {text}", flush=True)


class Server:
    """An Xray server together with the site that only its clients can open."""

    running = []

    def __init__(self, xray, name, port):
        self.xray, self.name, self.port = xray, name, port
        self.site = http.server.ThreadingHTTPServer(("127.0.0.1", 0), self._handler())
        threading.Thread(target=self.site.serve_forever, daemon=True).start()
        self.process = None
        self.start()

    def _handler(self):
        name = self.name.encode()

        class Handler(http.server.BaseHTTPRequestHandler):
            def do_GET(self):
                body = PAYLOAD if self.path == "/big" else name
                self.send_response(200)
                self.send_header("Content-Length", str(len(body)))
                self.end_headers()
                self.wfile.write(body)

            def log_message(self, *args):
                pass

        return Handler

    def start(self):
        address = f"127.0.0.1:{self.site.server_address[1]}"
        config = {
            "log": {"loglevel": "warning"},
            "inbounds": [{
                "listen": "0.0.0.0", "port": self.port, "protocol": "vless",
                "settings": {"clients": [{"id": USER}], "decryption": "none"},
                "sniffing": {"enabled": True, "destOverride": ["http"]},
            }],
            "outbounds": [
                {"tag": "direct", "protocol": "freedom"},
                {"tag": "site", "protocol": "freedom", "settings": {"redirect": address,
                                                                      "firewall": [{"action": "allow"}]}},
            ],
            "routing": {"rules": [{"domain": [f"full:{SITE}"], "outboundTag": "site"}]},
        }
        path = Path(tempfile.mkdtemp()) / "server.json"
        path.write_text(json.dumps(config))
        self.process = subprocess.Popen([self.xray, "run", "-c", path])
        self.running.append(self)

    def stop(self):
        self.process.kill()
        self.process.wait()
        self.running.remove(self)

    @property
    def link(self):
        return f"vless://{USER}@{HOST}:{self.port}?encryption=none&security=none&type=tcp#{self.name}"


def nodes():
    """Elements of the current screen as (text, center) pairs."""
    for _ in range(5):
        shell("uiautomator dump /sdcard/ui.xml", check=False)
        text = shell("cat /sdcard/ui.xml", check=False)
        try:
            tree = ElementTree.fromstring(text)
            break
        except ElementTree.ParseError:
            time.sleep(1)
    else:
        raise RuntimeError("the screen could not be read")
    found = []
    for node in tree.iter("node"):
        label = node.get("content-desc") or node.get("text") or node.get("hint") or ""
        left, top, right, bottom = map(int, re.findall(r"-?\d+", node.get("bounds")))
        if label and bottom > top:
            found.append((label, ((left + right) // 2, (top + bottom) // 2)))
    return found


def tap(label, scrolls=6):
    """Taps the first element whose text contains the label, scrolling down to it if needed."""
    for attempt in range(scrolls * 2):
        screen = nodes()
        if any("isn't responding" in text for text, _ in screen):
            label_now = "Wait"
        else:
            label_now = label
        for text, (x, y) in screen:
            if label_now in text:
                shell(f"input tap {x} {y}")
                time.sleep(1)
                if label_now == label:
                    return
                break
        if attempt % 2:
            shell("input swipe 540 1500 540 900 300")
        time.sleep(1)
    raise RuntimeError(f"no {label!r} on the screen: {[text for text, _ in screen]}")


def fetch(url, timeout=4, to=""):
    """Opens a URL on the phone; returns the status, the size and the start of the body, or an error."""
    options = f"-timeout {timeout}s" + (f" -to {to}" if to else "")
    return shell(f"su 2000 {FETCH} {options} {url}", check=False, timeout=timeout + 30).strip("\r\n\0")


def request():
    """Returns the name of the server the traffic goes through, or an error."""
    return fetch(f"http://{SITE}/", to=SITE_ADDRESS).split(" ", 2)[-1]


def wait_for(server, limit, what):
    """Waits until the traffic goes through the server; returns the time it took."""
    started = time.time()
    while time.time() - started < limit:
        if request() == server.name:
            took = time.time() - started
            log(f"{what}: {took:.1f} s")
            return took
        time.sleep(0.5)
    raise RuntimeError(f"{what}: no traffic through {server.name} in {limit} s")


def pid(process):
    return shell(f"pidof {process}", check=False).strip()


def open_link(link):
    shell(f"am start -W -a android.intent.action.VIEW -d '{link}' {PACKAGE}/.MainActivity")
    time.sleep(3)


def memory():
    match = re.search(r"TOTAL(?: PSS)?:?\s+(\d+)", shell(f"dumpsys meminfo {PACKAGE}:vpn", check=False))
    return int(match[1]) // 1024 if match else 0


def network(on):
    state = "enable" if on else "disable"
    shell(f"svc wifi {state}; svc data {state}")


def screenshot(name):
    data = subprocess.run(["adb", "exec-out", "screencap", "-p"], capture_output=True, timeout=60).stdout
    Path("e2e-screens").mkdir(exist_ok=True)
    Path(f"e2e-screens/{name}.png").write_bytes(data)


def follow_log():
    """Appends the log of the phone to a file until the phone restarts."""
    subprocess.Popen(["adb", "logcat"], stdout=open("e2e-logcat.txt", "a"), stderr=subprocess.DEVNULL)


def main(apk, xray, fetcher):
    first, second = Server(xray, "First", 18443), Server(xray, "Second", 18444)
    adb("root", check=False)
    adb("wait-for-device")
    adb("install", "-r", "-g", apk, timeout=300)
    shell(f"appops set {PACKAGE} ACTIVATE_VPN allow")
    adb("push", fetcher, FETCH)
    shell(f"chmod 755 {FETCH}")
    follow_log()
    assert request() != first.name, "the test site is reachable without the VPN"

    log("adding a config from a link and connecting")
    open_link(first.link)
    tap("Add and connect")
    wait_for(first, 40, "connected")
    answer = fetch("http://www.gstatic.com/generate_204", timeout=15)
    assert answer.startswith("204"), f"a real site does not open through the VPN: {answer}"
    screenshot("connected")

    log("the VPN outlives the app")
    shell("input keyevent HOME")
    shell(f"kill -9 {pid(PACKAGE)}")
    assert request() == first.name, "the VPN stopped together with the app"

    log("the VPN comes back after its own crash")
    shell(f"kill -9 {pid(PACKAGE + ':vpn')}")
    wait_for(first, 90, "back after the crash")

    log("the network goes away and returns")
    network(False)
    time.sleep(5)
    network(True)
    wait_for(first, 60, "recovered with the network")

    log("moving to a reserve")
    open_link(second.link)
    tap("Only add")
    shell(f"am start -W -a {PACKAGE}.SERVERS {PACKAGE}/.MainActivity")
    tap("Second in the Swap list")
    wait_for(first, 30, "running with a reserve")
    time.sleep(10)
    first.stop()
    took = wait_for(second, 60, "moved to the reserve")
    assert took < 30, "the move took too long"
    screenshot("reserve")
    first.start()

    log("moving a lot of data")
    used_before = memory()
    started = time.time()
    rounds = 15
    for _ in range(rounds):
        answer = fetch(f"http://{SITE}/big", timeout=60, to=SITE_ADDRESS)
        assert answer.startswith(f"200 {len(PAYLOAD)} "), f"a large download failed: {answer[:200]}"
    speed = rounds * len(PAYLOAD) * 8 / 1e6 / (time.time() - started)
    log(f"{speed:.0f} Mbit/s, memory of the VPN process: {used_before} MB before, {memory()} MB after")

    log("connecting after a reboot")
    tap("Settings")
    tap("Connect when the phone starts")
    time.sleep(3)
    shell("appops write-settings; sync")
    adb("reboot")
    adb("wait-for-device", timeout=300)
    follow_log()
    while shell("getprop sys.boot_completed", check=False).strip() != "1":
        time.sleep(2)
    log(f"permission after the reboot: {shell(f'appops get {PACKAGE} ACTIVATE_VPN').strip()}")
    wait_for(first, 120, "connected after the reboot")

    log("disconnecting")
    shell(f"am start -W {PACKAGE}/.MainActivity")
    time.sleep(3)
    tap("DISCONNECT")
    time.sleep(3)
    assert request() != first.name, "the traffic still goes through the VPN"
    log("all checks passed")


if __name__ == "__main__":
    try:
        main(*sys.argv[1:])
    except Exception as error:
        print(f"::error::{error}", flush=True)
        screenshot("failure")
        print("on the screen:", [text for text, _ in nodes()])
        print("answer:", request())
        print("processes:", shell("ps -A | grep kitsune", check=False))
        print(shell("ip addr show tun0", check=False))
        print(shell(f"dumpsys activity services {PACKAGE}", check=False)[:6000])
        print(shell(f"dumpsys activity exit-info {PACKAGE}", check=False)[:3000])
        lines = Path("e2e-logcat.txt").read_text(errors="replace").splitlines()
        print(*[line for line in lines if re.search("kitsune|GoLog", line, re.IGNORECASE)][-80:], sep="\n")
        sys.exit(1)
    finally:
        for server in [*Server.running]:
            server.stop()

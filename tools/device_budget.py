"""Read the test device's Flutter semantics and exercise its budget dashboard."""
import re
import subprocess
import sys
import time
import xml.etree.ElementTree as ET
from pathlib import Path


def shell(*args):
    return subprocess.check_output(["adb", "shell", *args], text=True, timeout=25)


def screen():
    for attempt in range(2):
        try:
            shell("uiautomator", "dump", "/sdcard/salary-window.xml")
            break
        except subprocess.TimeoutExpired:
            if attempt:
                raise
            time.sleep(3)
    raw = shell("cat", "/sdcard/salary-window.xml")
    return list(ET.fromstring(raw).iter("node"))


def find(label, scroll=False):
    for _ in range(9 if scroll else 3):
        for item in screen():
            text = item.get("text", "") + item.get("content-desc", "")
            if label in text:
                return item
        if scroll:
            shell("input", "swipe", "450", "1780", "450", "730", "340")
        time.sleep(0.3)
    print([(n.get("text"),n.get("content-desc"),n.get("package"),n.get("bounds")) for n in screen() if n.get("text") or n.get("content-desc")][:40])
    raise AssertionError(f"Missing on device: {label}")


def tap(label, scroll=False):
    match = find(label, scroll)
    x1, y1, x2, y2 = map(int, re.findall(r"\d+", match.attrib["bounds"]))
    shell("input", "tap", str((x1+x2)//2), str((y1+y2)//2))
    time.sleep(0.7)


tap("Aylık bütçem", scroll=True)
for label in ["Toplam gelir", "Ödendi", "Şu an kalan", "Bekleyen"]:
    find(label)
if sys.argv[1] == "upgrade":
    find("₺36.500,00")
    find("₺1.500,00")
    find("₺2.500,00")
tap("Ek gelirler", scroll=True)
find("Prim", scroll=True)
tap("Gider dağılımı", scroll=True)
if sys.argv[1] == "upgrade":
    find("Elektrik", scroll=True)
    find("Kredi", scroll=True)
tap("Birikim hedefleri", scroll=True)
find("Hedef ekle", scroll=True)
if sys.argv[1] == "upgrade":
    find("Demo tatil", scroll=True)
tap("Hatırlatmalar ve yerel yedek", scroll=True)
for label in ["Ödeme bildirimi", "Şifreli yedek oluştur", "Yedekten geri yükle"]:
    find(label, scroll=True)
tap("Şifreli yedek oluştur", scroll=True)
find("Parola")
tap("Vazgeç")
Path(f"evidence/{sys.argv[1]}-budget.xml").write_text(shell("cat", "/sdcard/salary-window.xml"))
if sys.argv[1] == "upgrade":
    print("CHECK seeded payroll, paid and outstanding amounts, income category and savings goal on device")
print("CHECK budget screen", sys.argv[1])

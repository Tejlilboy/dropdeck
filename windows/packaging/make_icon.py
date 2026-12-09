"""Draws the app icon (dark rounded square with a clock) and writes a multi-size .ico.
Usage: python make_icon.py <out.ico>"""
import struct
import sys

from PySide6.QtCore import QBuffer, QByteArray, QIODevice, QPointF, QRectF, Qt
from PySide6.QtGui import QColor, QGuiApplication, QImage, QPainter, QPen

SIZES = [16, 20, 24, 32, 40, 48, 64, 128, 256]


def render(size: int) -> bytes:
    img = QImage(size, size, QImage.Format_ARGB32)
    img.fill(Qt.transparent)
    p = QPainter(img)
    p.setRenderHint(QPainter.Antialiasing)
    s = size / 256
    p.setPen(QPen(QColor("#404040"), max(1.0, 6 * s)))
    p.setBrush(QColor("#1c1c1c"))
    p.drawRoundedRect(QRectF(8 * s, 8 * s, 240 * s, 240 * s), 56 * s, 56 * s)
    pen = QPen(QColor("#dcdcdc"), max(1.5, 18 * s), Qt.SolidLine, Qt.RoundCap, Qt.RoundJoin)
    p.setPen(pen)
    p.setBrush(Qt.NoBrush)
    c = QPointF(128 * s, 128 * s)
    p.drawEllipse(c, 74 * s, 74 * s)
    p.drawLine(c, QPointF(128 * s, 82 * s))   # 12 o'clock hand
    p.drawLine(c, QPointF(160 * s, 146 * s))  # ~4 o'clock hand
    p.end()
    buf = QByteArray()
    dev = QBuffer(buf)
    dev.open(QIODevice.WriteOnly)
    img.save(dev, "PNG")
    return bytes(buf)


def main() -> None:
    QGuiApplication(sys.argv[:1])
    images = [render(n) for n in SIZES]
    header = struct.pack("<HHH", 0, 1, len(images))
    offset = 6 + 16 * len(images)
    entries, data = b"", b""
    for n, png in zip(SIZES, images):
        entries += struct.pack("<BBBBHHII", n % 256, n % 256, 0, 0, 1, 32, len(png), offset + len(data))
        data += png
    with open(sys.argv[1], "wb") as f:
        f.write(header + entries + data)


if __name__ == "__main__":
    main()

import io
for p, drop in [
    (r"R:\apps\client\test\ui_snapshot_test.dart", ["import 'dart:typed_data';\n"]),
    (r"R:\apps\client\test\support\test_fonts.dart", ["import 'dart:typed_data';\n"]),
]:
    raw = open(p, "rb").read()
    nl = b"\r\n" if b"\r\n" in raw else b"\n"
    t = raw.decode("utf-8")
    for d in drop:
        t = t.replace(d, "")
    open(p, "wb").write(t.encode("utf-8"))
    print("cleaned", p)

import plistlib, sys
p = sys.argv[1]
d = plistlib.load(open(p, "rb"))
d["CFBundleDisplayName"] = "\u5c0f\u72d7\u6253\u5361"
d["CFBundleIdentifier"] = "com.xiaogou.ios"
plistlib.dump(d, open(p, "wb"), fmt=plistlib.FMT_BINARY)

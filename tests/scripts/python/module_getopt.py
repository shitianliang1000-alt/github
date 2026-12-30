import colorsys
import getopt
import random

r = random.Random(5)
for i in range(200):
    a, b, c = [r.choice([0.0, 1.0, 0.5, r.random(), r.random(), r.random()]) for _ in range(3)]
    print(i, colorsys.rgb_to_hsv(a, b, c), colorsys.hsv_to_rgb(a, b, c), colorsys.rgb_to_hls(a, b, c), colorsys.hls_to_rgb(a, b, c), colorsys.rgb_to_yiq(a, b, c), colorsys.yiq_to_rgb(a, b, c))
for f in (getopt.getopt, getopt.gnu_getopt):
    for args in (["-a", "-b", "x", "file"], ["-ab"], ["-abc"], ["-b"], ["--long", "x"], ["--lo"], ["--value=5", "a"], ["--value", "5"], ["--val", "7"], ["--long=3"], ["--v"], ["--ver"], ["a", "-a", "b"], ["-a", "--", "-b", "c"], ["-", "-a"], ["--nope"], ["-x"], ["--value"], [], ["--verbose", "-b=5"], ["-a", "x", "-bfoo", "--value=1=2"], ["-:"], ["--"], ["a", "--", "b"]):
        for s, l in (("ab:", ["long", "value=", "verbose", "version"]), ("+ab:", ["long"]), ("", []), ("a", "value=")):
            try:
                print(args, s, l, f(args, s, l))
            except getopt.GetoptError as e:
                print(args, s, l, type(e).__name__, e, repr(e), e.opt, e.msg)

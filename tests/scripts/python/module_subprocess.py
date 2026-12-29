import os
import subprocess
from subprocess import DEVNULL, PIPE, STDOUT, Popen, run


def t(f, *args, **named):
    try:
        r = f(*args, **named)
    except Exception as e:
        print(type(e).__name__ + ":", e, "|", getattr(e, "filename", None))
        return None
    print(repr(r))
    return r


t(run, ["echo", "hello"], capture_output=True, text=True)
t(run, ["echo", "hello"], capture_output=True)
t(run, "echo hello; echo error >&2; exit 3", shell=True, capture_output=True, text=True)
t(run, ["true"])
t(run, ["false"], check=True)
t(run, "kill -9 $$", shell=True, check=True)
t(run, ["nosuchprogram"])
t(run, ["./nosuchprogram"])
t(run, ["/etc"])
t(run, ["ls"], cwd="/nosuchfolder")
t(run, ["echo", 5])
t(run, [])
t(run, ["cat"], input="some text\nmore ä€😀\n", capture_output=True, text=True)
t(run, ["cat"], input=b"some \xff bytes", capture_output=True)
t(run, ["cat"], input="some text", capture_output=True)
t(run, ["cat"], input=b"some text", capture_output=True, text=True)
t(run, ["cat"], input="some text", stdout=DEVNULL)
t(run, ["cat"], input="some text", stdin=PIPE)
t(run, ["cat"], capture_output=True, stdout=PIPE)
t(run, ["printf", "a\\r\\nb\\rc\\n"], capture_output=True, text=True)
t(run, ["printf", "\\344\\366"], capture_output=True, encoding="latin-1")
t(run, ["printf", "\\344\\366"], capture_output=True, encoding="utf-8")
t(run, ["pwd"], cwd="/usr", capture_output=True, text=True)
t(run, 'echo "$NAME"', shell=True, env={"NAME": "value of it"}, capture_output=True, text=True)
t(run, ["env"], env={"B": "2", "A": "1"}, capture_output=True, text=True)
t(run, ["env"], env={"B": 2}, capture_output=True, text=True)
t(run, ["sleep", "5"], timeout=0.05)
try:
    run("echo first; echo second >&2; sleep 5", shell=True, timeout=0.5, capture_output=True, text=True)
except subprocess.TimeoutExpired as e:
    print(e.cmd, e.timeout, e.stdout, e.stderr, e.args)
t(run, "echo a; echo b >&2; echo c", shell=True, stdout=PIPE, stderr=STDOUT, text=True)
t(run, "echo a; echo b >&2", shell=True, stderr=PIPE, text=True, stdout=DEVNULL)
t(subprocess.call, "exit 7", shell=True)
t(subprocess.check_call, "exit 7", shell=True)
t(subprocess.check_output, ["echo", "hello"], text=True)
t(subprocess.check_output, "echo out; echo err >&2; exit 2", shell=True, stderr=STDOUT)
t(subprocess.check_output, ["cat"], input=None, text=True)
t(subprocess.check_output, ["cat"], stdout=PIPE)
t(subprocess.getoutput, "echo a; echo b")
t(subprocess.getstatusoutput, "echo a; exit 3")
try:
    subprocess.check_output("echo out; echo err >&2; exit 2", shell=True, stderr=PIPE, text=True)
except subprocess.CalledProcessError as e:
    print(repr(e), e.returncode, e.cmd, repr(e.output), repr(e.stdout), repr(e.stderr))

p = Popen(["cat"], stdin=PIPE, stdout=PIPE, text=True)
print(p.args, p.returncode, p)
print(p.stdin.write("one\ntwo\n"))
p.stdin.close()
print([line for line in p.stdout], p.wait(), p.returncode, p.poll(), p)
p.stdout.close()
p = Popen(["cat"], stdin=PIPE, stdout=PIPE, stderr=PIPE, text=True)
print(p.communicate("text"), p.returncode)
with Popen(["cat"], stdin=PIPE, stdout=PIPE) as p:
    p.stdin.write(b"abc")
    p.stdin.close()
    print(p.stdout.read())
print(p.returncode)
p = Popen(["sleep", "10"])
print(p.poll())
p.terminate()
print(p.wait(), p.poll())
p = Popen(["sleep", "10"])
p.kill()
print(p.wait())
a = Popen(["printf", "b\\na\\nc\\n"], stdout=PIPE)
b = Popen(["sort"], stdin=a.stdout, stdout=PIPE, text=True)
a.stdout.close()
print(b.communicate(), a.wait(), b.returncode)

# Files of this program, and where it is in them.
with open("out.txt", "w") as f:
    f.write("first\n")
    f.flush()
    t(run, "echo inside; echo error >&2; echo last", shell=True, stdout=f, stderr=STDOUT)
print(open("out.txt").read())
with open("out.txt") as f:
    t(run, ["wc", "-l"], stdin=f, capture_output=True, text=True)
with open("out.txt", "a") as f:
    t(run, "echo more >&2", shell=True, stderr=f)
print(open("out.txt").read().split("\n"))

big = "x" * 300000
r = run(["cat"], input=big, capture_output=True, text=True)
print(len(r.stdout), r.stdout == big, r.returncode)
r = run("head -c 200000 /dev/zero >&2; head -c 200000 /dev/zero", shell=True, capture_output=True)
print(len(r.stdout), len(r.stderr))
print(run(["head", "-c", "5"], input=big, capture_output=True, text=True))
print(subprocess.list2cmdline(["a b", 'c"d', "e\\", "f g\\", "", "h\ti", 'j\\"k', "plain"]))
t(subprocess.CompletedProcess(["x"], 3, "out").check_returncode)
print(subprocess.TimeoutExpired("x", 5), subprocess.CalledProcessError(-11, ["x", "y"]))

f = os.popen("echo a; echo b")
print(f.read(), f.close())
print(os.popen("echo a; echo b").readlines(), [x.strip() for x in os.popen("echo 1; echo 2")])
f = os.popen("echo x; exit 3")
print(repr(f.read()), f.close())
f = os.popen("cat > popen.txt", "w")
print(f.write("some text\n"), f.close(), open("popen.txt").read())
t(os.popen, 5)
t(os.popen, "ls", "x")

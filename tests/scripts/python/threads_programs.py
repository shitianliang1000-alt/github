# not as a module: other programs and input() while other threads work
import os, subprocess, sys, threading, time

begin = time.monotonic()
out = []
def run(n):
    r = subprocess.run(["sh", "-c", f"sleep 0.2; echo {n}"], capture_output=True, text=True)
    out.append(r.stdout.strip())
ts = [threading.Thread(target=run, args=(i,)) for i in range(5)]
for t in ts: t.start()
for t in ts: t.join()
print(sorted(out), time.monotonic() - begin < 0.7)

begin = time.monotonic()
ts = [threading.Thread(target=os.system, args=("sleep 0.2",)) for i in range(3)]
for t in ts: t.start()
p = subprocess.Popen(["sleep", "0.2"])
print(p.wait())
for t in ts: t.join()
print(time.monotonic() - begin < 0.5)

# While one thread waits for what another program writes, others go on.
p = subprocess.Popen(["sh", "-c", "echo first; sleep 0.1; echo second"], stdout=subprocess.PIPE, text=True)
lines = []
def read():
    for line in p.stdout:
        lines.append((line.strip(), len(ticks) > 2))
ticks = []
t = threading.Thread(target=read)
t.start()
while t.is_alive():
    ticks.append(1)
    time.sleep(0.01)
print([a for a, b in lines], lines[1][1], p.wait())

p = subprocess.Popen(["cat"], stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True)
threading.Thread(target=lambda: (p.stdin.write("a line\n"), p.stdin.close())).start()
print(p.stdout.read(), end="")

asked = threading.Thread(target=lambda: print("typed:", input()))
asked.start()
asked.join()
print(repr(sys.stdin.read()))

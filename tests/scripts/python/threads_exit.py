# needs threads: sys.exit waits for the others, os._exit does not
import os, sys, threading, time

def count():
    for i in range(3):
        time.sleep(0.01)
        print("thread", i)
    if len(sys.argv) > 5:
        os._exit(1)

threading.Thread(target=count).start()
print("main")
sys.exit(3)

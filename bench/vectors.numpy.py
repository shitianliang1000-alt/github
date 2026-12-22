import numpy as np

x = np.arange(1, 1000001) / 1000000

total = 0
for i in range(1, 21):
    y = np.exp(-x * i) * np.sin(x * 10) + np.sqrt(x)
    z = np.tanh(y) / (1 + x * x)
    total += y @ z / len(x) + z.max() - y.sum() / len(x)
print(round(float(total), 6))

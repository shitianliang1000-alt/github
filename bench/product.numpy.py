import numpy as np

size = 1000

row = np.arange(1, size + 1)
column = row[:, None]
a = np.sin(column * 0.7 + row * row * 0.001)
x = np.cos(column * row * 0.013)

for i in range(20):
    x = a @ x / 25
print(list(x.shape), round(float(np.abs(x).sum()), 3))

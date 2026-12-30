import numpy as np

texts = 20
words = 256
size = 256
layers = 6

def numbers(rows, columns, seed):
    row = np.arange(1, columns + 1)
    return np.sin(np.arange(1, rows + 1)[:, None] * (row * 0.37 + seed) + seed * row)

def even(x):
    x = x - x.sum(axis=1, keepdims=True) / size
    return x / np.sqrt((x * x).sum(axis=1, keepdims=True) / size + 0.00001)

def softmax(x):
    e = np.exp(x - x.max(axis=1, keepdims=True))
    return e / e.sum(axis=1, keepdims=True)

model = [(
    numbers(size, size, i + 0.1) / 16,
    numbers(size, size, i + 0.2) / 16,
    numbers(size, size, i + 0.3) / 16,
    numbers(size, 4 * size, i + 0.4) / 16,
    numbers(4 * size, size, i + 0.5) / 32,
) for i in range(1, layers + 1)]

def read(x):
    for ask, have, give, wide, back in model:
        looks = softmax(x @ ask @ (x @ have).T / np.sqrt(size))
        x = even(x + looks @ (x @ give))
        x = even(x + np.maximum(x @ wide, 0) @ back)
    return x

total = 0
for i in range(1, texts + 1):
    x = read(even(numbers(words, size, i / 7)))
    total += x[-1, 0] + np.abs(x).mean()
print(round(float(total), 6))

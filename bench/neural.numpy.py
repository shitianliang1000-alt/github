import numpy as np

points = 400
hidden = 16
rate = 0.5

i = np.arange(points)
x = np.stack([(i % 20) / 10 - 0.95, (i // 20) / 10 - 0.95], axis=1)
y = (x[:, :1] ** 2 + x[:, 1:] ** 2 < 0.5).astype(float)

j = np.arange(1, hidden + 1)
w1 = np.sin(7 * np.array([[1], [2]]) + 3 * j)
b1 = np.cos(j)
w2 = np.sin(5 * j)[:, None]
b2 = 0

for step in range(1000):
    h = np.tanh(x @ w1 + b1)
    p = 1 / (1 + np.exp(-(h @ w2 + b2)))

    wrong = (p - y) / points
    back = wrong @ w2.T * (1 - h * h)
    w2 = w2 - rate * (h.T @ wrong)
    b2 = b2 - rate * wrong.sum()
    w1 = w1 - rate * (x.T @ back)
    b1 = b1 - rate * back.sum(axis=0)

loss = -(y * np.log(p) + (1 - y) * np.log(1 - p)).mean()
right = ((p > 0.5) == (y == 1)).sum()
print(f"loss {loss:.6f}, {right} of {points} points right")

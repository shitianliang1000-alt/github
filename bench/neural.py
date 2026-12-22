from math import cos, exp, log, sin, tanh

points = 400
hidden = 16
rate = 0.5

x = [[(i % 20) / 10 - 0.95, (i // 20) / 10 - 0.95] for i in range(points)]
y = [1.0 if a * a + b * b < 0.5 else 0.0 for a, b in x]

w1 = [[sin(7 * i + 3 * j) for j in range(1, hidden + 1)] for i in (1, 2)]
b1 = [cos(j) for j in range(1, hidden + 1)]
w2 = [sin(5 * j) for j in range(1, hidden + 1)]
b2 = 0.0

for step in range(1000):
    columns = list(zip(w1[0], w1[1], b1))
    h = [[tanh(a * u + b * v + c) for u, v, c in columns] for a, b in x]
    p = [1 / (1 + exp(-(sum(s * w for s, w in zip(row, w2)) + b2))) for row in h]

    wrong = [(a - b) / points for a, b in zip(p, y)]
    back = [[e * w * (1 - s * s) for s, w in zip(row, w2)] for e, row in zip(wrong, h)]
    w2 = [w - rate * sum(s * e for s, e in zip(column, wrong)) for w, column in zip(w2, zip(*h))]
    b2 -= rate * sum(wrong)
    turned = list(zip(*back))
    w1 = [[w - rate * sum(row[k] * e for row, e in zip(x, column)) for w, column in zip(w1[k], turned)] for k in (0, 1)]
    b1 = [b - rate * sum(column) for b, column in zip(b1, turned)]

loss = -sum(b * log(a) + (1 - b) * log(1 - a) for a, b in zip(p, y)) / points
right = sum((a > 0.5) == (b == 1) for a, b in zip(p, y))
print(f"loss {loss:.6f}, {right} of {points} points right")

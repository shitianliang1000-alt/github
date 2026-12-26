from math import exp, sin, sqrt, tanh

x = [i / 1000000 for i in range(1, 1000001)]

total = 0
for i in range(1, 21):
    y = [exp(-a * i) * sin(a * 10) + sqrt(a) for a in x]
    z = [tanh(b) / (1 + a * a) for a, b in zip(x, y)]
    total += sum(b * c for b, c in zip(y, z)) / len(x) + max(z) - sum(y) / len(x)
print(round(total, 6))

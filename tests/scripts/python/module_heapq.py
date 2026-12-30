import heapq
def t(f):
    try: print(repr(f()))
    except Exception as e: print(type(e).__name__, e)
h = []
for x in (5, 2, 8, 1, 9, 3): heapq.heappush(h, x)
print(h, [heapq.heappop(h) for _ in range(6)], h); h = [9, 8, 7, 6, 5, 4, 3, 2, 1]; heapq.heapify(h); print(h, heapq.heapreplace(h, 10), heapq.heappushpop(h, 0), heapq.heappushpop(h, 5), h)
print(heapq.nlargest(3, [1, 5, 2, 9, 7]), heapq.nsmallest(2, ["ccc", "a", "bb"], key=len), heapq.nlargest(0, [1]), heapq.nsmallest(9, [3, 1]), list(heapq.merge([1, 4], [2, 3], [0, 9])), list(heapq.merge([9, 3], [8, 5], reverse=True)), list(heapq.merge(["a", "ccc"], ["bb"], key=len)))
t(lambda: heapq.heappop([])); t(lambda: heapq.heappush((), 1)); t(lambda: heapq.heapify([1, "a"])); h = []; heapq.heappush(h, (2, "b")); heapq.heappush(h, (1, "z")); heapq.heappush(h, (1, "a")); print(h)

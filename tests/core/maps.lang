m = {name: "Ana", age: 30, "two words": true}
print(m, len(m), m.name, m["age"], m["two words"])
m.age += 1
m["city"] = "Kyoto"
m.zip = nil
print(m)
print(keys(m), has(m, "city"), has(m, "x"), get(m, "x"), get(m, "x", 0))
print(remove(m, "zip"), m)
for k in m {
  print(k)
}
for k, v in {a: 1, b: [2]} {
  print(k, v)
}
print({a: 1, b: 2} == {b: 2, a: 1}, {} == {}, "a" in {a: 1})
nested = {list: [1, {x: 2}], empty: {}}
print(nested, nested.list[2].x)
print(m.len, len(m))

s = "héllo, wörld"
print(s, len(s), s[1], s[-1], s[2..4], s[8..100])
print("a" + "b", "n=" + 5, 5 + "!", "ab" * 3)
name = "Osumium"
print("hi {name}, {1 + 2} {{braces}} \{too\}")
print(upper("abc"), lower("ABC"), trim("  x  "), reverse("abc"))
print(split("a,b,,c", ","), split("  a b  c "), join(["x", 1, nil], "-"))
print(chars("あい"), code_point("A"), from_code_point(12354))
print(starts_with("osumium.os", "osumium"), ends_with("a.txt", ".png"))
print(contains("hello", "ell"), index_of("hello", "l"), index_of("hello", "z"))
print(replace("a-b-c", "-", "+"), "b" < "a", "abc" < "abd", "Z" < "a")
print(["quote\"d", "line\nbreak", "tab\there", "\{x\}"])
for c in "xyz" {
  print(c)
}

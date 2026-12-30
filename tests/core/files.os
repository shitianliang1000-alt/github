# Reading and writing files. It writes in the folder it is run in.

needs files.read "."
needs files.write "."

write_text("builtins-test.txt", "line one\nline two\n")
print(file_exists("builtins-test.txt"), read_text("builtins-test.txt"))
print(read_lines("builtins-test.txt"), len(read_bytes("builtins-test.txt")))
write_bytes("builtins-test.txt", [104, 105, 10])
print(read_text("builtins-test.txt"), read_bytes("builtins-test.txt"))
print(file_exists("no-such-file.txt"), type(args()))

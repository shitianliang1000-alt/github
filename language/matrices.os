# The functions for matrices and vectors, which compiled programs have (see
# docs/matrices.en.md), in the form of the table in words.os. They have
# English names only.

let FUNCTIONS = [
  {
    name: "vector", sig: "vector(list)",
    ja: "数を1列に並べたベクトルを、リストや範囲から作ります",
    en: "a vector: a row of numbers, from a list or a range",
    example: "vector([1, 2, 3]) * 2", result: "[2, 4, 6]"
  },
  {
    name: "matrix", sig: "matrix(rows)",
    ja: "数の表（行列）を、行のリストから作ります",
    en: "a matrix: a table of numbers, from a list of its rows",
    example: "matrix([[1, 2], [3, 4]]) + 1", result: "[[2, 3], [4, 5]]"
  },
  {
    name: "zeros", sig: "zeros(n) / zeros(rows, columns)",
    ja: "0だけのベクトルか行列",
    en: "a vector or a matrix of zeros",
    example: "zeros(2, 3)", result: "[[0, 0, 0], [0, 0, 0]]"
  },
  {
    name: "ones", sig: "ones(n) / ones(rows, columns)",
    ja: "1だけのベクトルか行列",
    en: "a vector or a matrix of ones",
    example: "ones(3)", result: "[1, 1, 1]"
  },
  {
    name: "identity", sig: "identity(n)",
    ja: "左上から右下までが1で、ほかは0の n×n の行列（単位行列）",
    en: "n × n numbers: ones from the top left to the bottom right, zeros elsewhere",
    example: "identity(2)", result: "[[1, 0], [0, 1]]"
  },
  {
    name: "random_matrix", sig: "random_matrix(rows, columns, start?)",
    ja: "0以上1未満の乱数の行列。何度実行しても同じ数です。start を変えると違う数になります",
    en: "chance numbers from 0 up to 1, the same in every run; another start gives others",
    example: "shape(random_matrix(2, 3))", result: "[2, 3]"
  },
  {
    name: "normal_matrix", sig: "normal_matrix(rows, columns, start?)",
    ja: "0を中心とする正規分布の乱数の行列。何度実行しても同じ数です",
    en: "normally distributed chance numbers around 0, the same in every run",
    example: "shape(normal_matrix(2, 3))", result: "[2, 3]"
  },
  {
    name: "reshape", sig: "reshape(m, rows, columns)",
    ja: "同じ数を、別の行数と列数に並べなおします",
    en: "the same numbers in other rows and columns",
    example: "reshape(vector(1..6), 2, 3)", result: "[[1, 2, 3], [4, 5, 6]]"
  },
  {
    name: "transpose", sig: "transpose(m)",
    ja: "行と列を入れかえます。ベクトルなら1列の行列になります",
    en: "rows and columns swapped; of a vector, a matrix with one column",
    example: "transpose(matrix([[1, 2], [3, 4]]))", result: "[[1, 3], [2, 4]]"
  },
  {
    name: "column", sig: "column(m, i)",
    ja: "左から i 番目の列をベクトルで返します",
    en: "column i as a vector",
    example: "column(matrix([[1, 2], [3, 4]]), 2)", result: "[2, 4]"
  },
  {
    name: "shape", sig: "shape(m)",
    ja: "行の数と列の数",
    en: "how many rows and columns",
    example: "shape(zeros(2, 3))", result: "[2, 3]"
  },
  {
    name: "dot", sig: "dot(a, b)",
    ja: "ベクトルの内積。a @ b と同じです",
    en: "the product of two vectors, like a @ b",
    example: "dot(vector([1, 2]), vector([3, 4]))", result: "11"
  },
  {
    name: "tanh", sig: "tanh(x)",
    ja: "双曲線正接。行列なら、それぞれの数に使います",
    en: "the hyperbolic tangent, of every number of a matrix",
    example: "tanh(vector([0, 1]))", result: "[0, 0.761594155956]"
  },
  {
    name: "sigmoid", sig: "sigmoid(x)",
    ja: "1 / (1 + e^-x)。どんな数も0と1の間に直します",
    en: "1 / (1 + e^-x): turns any number into one between 0 and 1",
    example: "sigmoid(vector([0, 2]))", result: "[0.5, 0.880797077978]"
  },
  {
    name: "relu", sig: "relu(x)",
    ja: "負の数を0に直します",
    en: "the number itself, or 0 when it is negative",
    example: "relu(vector([-1, 2]))", result: "[0, 2]"
  },
  {
    name: "softmax", sig: "softmax(m)",
    ja: "各行を、合計が1になる割合に直します",
    en: "every row turned into shares that add up to 1",
    example: "softmax(vector([1, 1]))", result: "[0.5, 0.5]"
  },
  {
    name: "row_sums", sig: "row_sums(m)",
    ja: "行ごとの合計のベクトル",
    en: "a vector with the sum of every row",
    example: "row_sums(matrix([[1, 2], [3, 4]]))", result: "[3, 7]"
  },
  {
    name: "column_sums", sig: "column_sums(m)",
    ja: "列ごとの合計のベクトル",
    en: "a vector with the sum of every column",
    example: "column_sums(matrix([[1, 2], [3, 4]]))", result: "[4, 6]"
  },
  {
    name: "index_of_max", sig: "index_of_max(m)",
    ja: "各行で一番大きい数の位置（1から数えます）",
    en: "where the largest number of every row is, counted from 1",
    example: "index_of_max(matrix([[1, 9], [8, 2]]))", result: "[2, 1]"
  }
]

for about in FUNCTIONS {
  about.names = [about.name, "", "", "", "", "", ""]
  about.permission = ""
  about.others = []
}

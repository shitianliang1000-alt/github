# raw
# What kind of letters and digits characters are, and their capital and
# small forms, for programs written in Python: Unicode 15.1, as Python 3.13
# has it.
#
# The tables are written as texts and made when a program needs them for the
# first time. Each number is written with 5 bits in a character, the lowest
# first: "0" to "O" for the last ones and "P" to "o" for the others.

import "../core"

var PRINTABLE = 0
var ALPHA = 0
var DECIMAL = 0
var DIGIT = 0
var NUMERIC = 0
var LOWER = 0
var UPPER = 0
var TITLED = 0
var TO_UPPER = 0
var TO_LOWER = 0
var TO_TITLE = 0
var TO_FOLDED = 0
var LONG_UPPER = 0
var LONG_TITLE = 0
var LONG_FOLDED = 0

# The table that is being made: how many numbers it has (4 bytes), and the
# numbers (4 bytes each).
var TABLE = 0
var COUNT = 0
var PART = 0
var BITS = 0

fn start(n) {
  TABLE = core.alloc(4 * n + 4)
  COUNT = 0
  PART = 0
  BITS = 0
}

fn more(t) {
  p = t + 12
  end = p + 4 * load32(t + 4)
  while p < end {
    c = load32(p) - 48
    PART += shift_left(bit_and(c, 31), BITS)
    if c >= 32 {
      BITS += 5
    } else {
      COUNT += 1
      store32(TABLE + 4 * COUNT, PART)
      PART = 0
      BITS = 0
    }
    p += 4
  }
}

# A table of runs: where one starts, where it has ended, where the next one
# starts and so on. Each number is written as how much it is more than the
# one before it.
fn borders() {
  x = 0
  for i in 1..COUNT {
    x += load32(TABLE + 4 * i)
    store32(TABLE + 4 * i, x)
  }
  store32(TABLE, COUNT)
  return TABLE
}

# How many of the first numbers of each group of `size` are not above c.
fn places(table, size, c) {
  low = 0
  high = load32(table) / size
  while low < high {
    middle = (low + high) / 2
    if load32(table + 4 + 4 * size * middle) <= c {
      low = middle + 1
    } else {
      high = middle
    }
  }
  return low
}

fn is_in(table, c) {
  return bit_and(places(table, 1, c), 1) == 1
}

# A table of runs of characters that become others: the first one, the last
# one, the steps between them (1 or 2) and how much is added.
fn changes() {
  x = 0
  i = 1
  while i <= COUNT {
    p = TABLE + 4 * i
    x += load32(p)
    store32(p, x)
    x += load32(p + 4)
    store32(p + 4, x)
    d = load32(p + 12)
    if bit_and(d, 1) == 1 {
      d = 0 - (d + 1) / 2
    } else {
      d = d / 2
    }
    store32(p + 12, d)
    i += 4
  }
  store32(TABLE, COUNT)
  return TABLE
}

fn changed(table, c) {
  i = places(table, 4, c)
  if i == 0 {
    return c
  }
  p = table + 4 + 16 * (i - 1)
  if c > load32(p + 4) or (c - load32(p)) mod load32(p + 8) != 0 {
    return c
  }
  return c + load32_s(p + 12)
}

# A table of characters that become more than one: each, how many, and
# these.
fn longer() {
  x = 0
  i = 1
  while i <= COUNT {
    x += load32(TABLE + 4 * i)
    store32(TABLE + 4 * i, x)
    i += 2 + load32(TABLE + 4 * i + 4)
  }
  store32(TABLE, COUNT)
  return TABLE
}

# Adds what c becomes to a text that is being built, if it is in the table.
fn add_long(sb, table, c) {
  p = table + 4
  end = p + 4 * load32(table)
  while p < end {
    n = load32(p + 4)
    if load32(p) == c {
      core.sb_chars(sb, p + 8, n)
      return true
    }
    p += 8 + 4 * n
  }
  return false
}

# Whether c may be a character that becomes more than one.
fn may_be_long(c) {
  return c >= 223 and c < 8192 or c >= 64256 and c < 64280
}

# ---------------------------------------------------------------- questions

fn is_printable(c) {
  if c < 127 {
    return c >= 32
  }
  if c >= 12352 and c < 12439 or c >= 19968 and c < 40960 {
    return true
  }
  if PRINTABLE == 0 {
    PRINTABLE = table_of_printable()
  }
  return is_in(PRINTABLE, c)
}

fn is_alpha(c) {
  if c < 128 {
    return below(bit_or(c, 32) - 97, 26)
  }
  if ALPHA == 0 {
    ALPHA = table_of_alpha()
  }
  return is_in(ALPHA, c)
}

fn is_decimal(c) {
  if c < 128 {
    return below(c - 48, 10)
  }
  if DECIMAL == 0 {
    DECIMAL = table_of_decimal()
  }
  return is_in(DECIMAL, c)
}

# 0 to 9 for a decimal digit of any script, or -1.
fn decimal_value(c) {
  if c < 128 {
    if below(c - 48, 10) {
      return c - 48
    }
    return -1
  }
  if not is_decimal(c) {
    return -1
  }
  # Each script has its ten together.
  return (c - load32(DECIMAL + 4 * places(DECIMAL, 1, c))) mod 10
}

fn is_digit(c) {
  if c < 128 {
    return below(c - 48, 10)
  }
  if DIGIT == 0 {
    DIGIT = table_of_digit()
  }
  return is_in(DIGIT, c)
}

fn is_numeric(c) {
  if c < 128 {
    return below(c - 48, 10)
  }
  if NUMERIC == 0 {
    NUMERIC = table_of_numeric()
  }
  return is_in(NUMERIC, c)
}

fn is_lower(c) {
  if c < 128 {
    return below(c - 97, 26)
  }
  if LOWER == 0 {
    LOWER = table_of_lower()
  }
  return is_in(LOWER, c)
}

fn is_upper(c) {
  if c < 128 {
    return below(c - 65, 26)
  }
  if UPPER == 0 {
    UPPER = table_of_upper()
  }
  return is_in(UPPER, c)
}

fn is_title(c) {
  if c < 128 {
    return false
  }
  if TITLED == 0 {
    TITLED = table_of_titled()
  }
  return is_in(TITLED, c)
}

fn is_space(c) {
  if c < 128 {
    return c == 32 or c >= 9 and c <= 13 or c >= 28 and c <= 31
  }
  return core.is_space(c)
}

# Whether a character takes the room of two in a terminal.
fn is_wide(c) {
  if c < 4352 {
    return false
  }
  return c <= 4447 or c >= 11904 and c <= 42191 and c != 12351 or c >= 44032 and c <= 55203 or c >= 63744 and c <= 64255 or c >= 65040 and c <= 65049 or c >= 65072 and c <= 65131 or c >= 65281 and c <= 65376 or c >= 65504 and c <= 65510 or c >= 127744 and c <= 129791 and (c <= 128591 or c >= 128640 and c <= 128767 or c >= 129280) or c >= 131072 and c <= 262141
}

# ---------------------------------------------------------------- other forms

fn upper_of(c) {
  if c < 128 {
    if below(c - 97, 26) {
      return c - 32
    }
    return c
  }
  if TO_UPPER == 0 {
    TO_UPPER = table_of_to_upper()
  }
  return changed(TO_UPPER, c)
}

fn lower_of(c) {
  if c < 128 {
    if below(c - 65, 26) {
      return c + 32
    }
    return c
  }
  if TO_LOWER == 0 {
    TO_LOWER = table_of_to_lower()
  }
  return changed(TO_LOWER, c)
}

fn add_upper(sb, c) {
  if may_be_long(c) {
    if LONG_UPPER == 0 {
      LONG_UPPER = table_of_long_upper()
    }
    if add_long(sb, LONG_UPPER, c) {
      return 0
    }
  }
  core.sb_char(sb, upper_of(c))
}

fn add_lower(sb, c) {
  if c == 304 {
    core.sb_char(sb, 105)
    core.sb_char(sb, 775)
    return 0
  }
  core.sb_char(sb, lower_of(c))
}

fn add_title(sb, c) {
  if c >= 128 {
    if TO_TITLE == 0 {
      TO_TITLE = table_of_to_title()
      LONG_TITLE = table_of_long_title()
    }
    if may_be_long(c) {
      if add_long(sb, LONG_TITLE, c) {
        return 0
      }
    }
    x = changed(TO_TITLE, c)
    if x != c {
      core.sb_char(sb, x)
      return 0
    }
    if is_title(c) or c >= 4304 and c <= 4351 {
      core.sb_char(sb, c)
      return 0
    }
  }
  add_upper(sb, c)
}

fn add_folded(sb, c) {
  if c >= 128 {
    if TO_FOLDED == 0 {
      TO_FOLDED = table_of_to_folded()
      LONG_FOLDED = table_of_long_folded()
    }
    if may_be_long(c) {
      if add_long(sb, LONG_FOLDED, c) {
        return 0
      }
    }
    x = changed(TO_FOLDED, c)
    if x != c {
      core.sb_char(sb, x)
      return 0
    }
  }
  add_lower(sb, c)
}

# ---------------------------------------------------------------- the tables

fn table_of_printable() {
  start(1424)
  more("P1o2R1<1ZF2647111D1]<1V12b1231g18K46AF1P61`12k12U3>k12a12?1L211;5O9Z21")
  more("Q518222F1711342922248142152I2316422F17121212211542233174117A:319131F17")
  more("12152:131321?42<771318222F1712152922237342152B:216331432111232333<4533")
  more("142161>E5=131G1@291314721321242:7F131G1:152913147262142:13<=131c113164")
  more("@2J131B3H191127314611186:23<j14MU1211151H111G2511171:24P1X21T14W11T11?")
  more("1=U1V611512i;142711142Y1142Q1142711142?1i1142S22P13J6f2262PD1L3i27F9H9")
  more("D<=1312<n22:6:6>1;6i27[15V2:O1<4<413Z125;\\14J6;3n12Q21M2;6:6>2Oa1]23_1")
  more("1d38l13?3l17[12;8[15f@262V126281111111O2e11?1>261C2319AH8_1A22K1=3Q1?Q")
  more("1?\\44gDI;Edh12P11m:5]111512h172>H97171717171717171n3R1J1i2<f6J@1o11f22")
  more("W35[11n21d2;`11]cL3g19l:Dh58[6521115Hk13:6h18V28<6d3;N3^21;4Q11g19>2:2")
  more("W3HL:6262697171l14n32:6Tm:<G4a1TX8^;2Z3V17<55J151112121m3@m=2f171P1Z16")
  more("c11C14451W44n5362626233717=22<1J1C121?2>R1k3534]13h21=31_1^1R4M3a1?L4T")
  more("19N5[15N1U14>Z1n42:6T14T14X18d1;<1?17121;1?1712S2g99F:8H61Z119U26211\\1")
  more("12312G1X289`1C125Q13K51P2h14D2b11258131M234:797P2P1W14<9f13M2K5J74<7`2")
  more("Y2g1c1=c17^18:V9O1Z11322[2[18Z1FJV1LDG9^24T19n115=I7:6e11B8W19P31D;B1_")
  more("1n1711141?1;6k15:6418222F1712151:22232161572735[4l215NX28:V5f12V1R1U2;")
  more(":6=Cj16:f1K2?4Gi5l1T3c2<82128121N122<9:V282^12;KX28c2=Y27:f791]11>:M3P")
  more("12F1>Y27121\\13112198:66121U112167:f9I7A1Y13Lf21?b1=kLV3_315;T6\\b2S3=`Q")
  more("1@FZm3WBi]8iA7O1:4a21:6N26:V2::171E5C`Ek2U3[24i17AP25;2>ho58fV1Z19Wg84")
  more("17121S9?1M321>48\\<TX2[35=397:24Pc4^12G9d3l1f7:W12Z28`3EV2j3D<D<g29IW4e")
  more("21W2122122241<11171Q21428171L141511371d:2T92nE?51?`R1O66e671A2712155n1")
  more("Q11`3]13>2:42P:OAj151`>Z1VG714121?1U62@Y1\\24:42aHT2\\2m1R641K1211211:14")
  more("1111614111111312112111111111121124171414111:1A53151Ad12^8\\14T3<?2?1?1U")
  more("1:^5h1M=\\14972>6j4hN4A3=3g34o26<41?<4h18:6X18N22^2d:<>2=397^1178>49797")
  more("c41g1U1:VP1PgY1P1jQ46n62Rd5>aY7?^CR]2n@R_1[j45PS4`ZgE`7")
  return borders()
}

fn table_of_alpha() {
  start(1320)
  more("Q2J6J_11:1415G1O1Z>4<>57111Q451224116113111D1c21[48V51V1216Y1W2K44]1[1")
  more("S121S311?272:321@11NMi2;1HQ192415F419131GI7;5H16AZ1j1f131B17:?@48222F1")
  more("7113431@1=213>2:186422F17121212O411C3@9131F17121531B1?2G1;8222F1712153")
  more("1N213?1A116331432111232333<F1d18131G1@31J32122N148131G1:1531O212?2A913")
  more("1Y121@15383H65B3H191127j1`112<7j1211151H111:12912511E4P11o181T1K5c3[1D")
  more("1@6443132734=<1AV111512[11]:142711142Y1142Q1142711142?1i1142S2U1@@f226")
  more("3\\C2A1J5[2687B=C>B>=13?d1S1141S2i2752R1115V2:Oa1N25;\\14Jf1G9e1b21m2_1A")
  more("8f1N=2:\\1JT1Y13:T1297[123Y141612315P6P2f8262V126281111111O2e1171133173")
  more("4264=5317d31=1@=U31412:1135611111141;245541d12kc2U76432<V111512h171@G9")
  more("717171717171717`21e>2Z15524f2631j2145[11n2AP1`1@P@P^6P2]dES2^12]83@:2D")
  more("_1@O2V2a192W32P2521115H@13141GMd1>b1n163112;L:GIM7_1L1@51::51Y1G318DG3")
  more("13b11132252111H32;73<6262697171[11>6c3MTm:<G4a1TX8^;2Z3V17<5511:1=1511")
  more("12121\\3Q1[;BP22f1X1<d351W4T1J6J;i236262623S1<1J1C121?2>R1k3U<M3a1_1P1=")
  more("D186V1:N2T148`1n4BT14T14X18d1<;1?17121;1?1712S2g99F:8H61Z119U26211\\112")
  more("312G:G9OQ2C12:F:JV2h162P21?4131MZ1M3MS181LKf1:F:C=B^3Y2g1c1=c1=T1l:Z16")
  more("2^2M:18FZ1B^1EKG<e1i1221=]1P1IJT1M1218S131<`1>4E111S1B1IC2o1711141?1:7")
  more("_1V18222F17121531B1<5n4e1B4D3N`1D211h5_1Y14T1`1D1k1[1=1W2KU17i5\\1d3P2O")
  more("82128121H?111n282W1@111L1:X171E1;^1C1BY2W891U1A1a1N`37121V1E1I6121P1>1")
  more("W:C?11=1R1l31_2jLV7T6\\b2Q3?`Q1A6im3WBi]8iA7OA_2ANB`1@4OE5C`EP2P4[251R2")
  more("=P2211Lho58fV1Z19Wg8417121S9?1M321>48\\<TX2[35=397:Vk5e21W2122122241<11")
  more("171Q21428171L141511371d:2I1I1O1I1O1I1O1I1O1I18di1O66U8n1b4]1:7@1Q:NB\\1")
  more("T?LdG714121?1U6k1T271dU141K1211211:14111161411111131211211111111112112")
  more("4171414111:1A53151ATZ4PgY1P1jQ46n62Rd5>aY7?^CR]2n@R_1[j45PS4")
  return borders()
}

fn table_of_decimal() {
  start(128)
  more("`1:Va1:V4:V6:l<:f3:f3:f3:f3:f3:f3:f3:f3:f3:P3:f3:V2:f8:V2:Vj1:V1:\\9:P4")
  more(":V5:6:f5:f2:V4:6:V^R1:VE:V1:V6:F:f2:f<:fhD:V\\1:VT2:\\I:P4:l1:`4:f8:f::f")
  more("3:f;:V3:V3:V=:V3:fG:f7:V2:V=:VhB:f2:V4:dSKb1PZ2:V=:f?:fR1:fd4:")
  return borders()
}

fn table_of_digit() {
  start(166)
  more("`1:h3251V]1:V4:V6:l<:f3:f3:f3:f3:f3:f3:f3:f3:f3:P3:f3:V2:f8:V2:_F9^S1:")
  more("V1:\\9:P4;U5:6:f5:f2:V4:6:fP11366:fN9;9;9i21:911fC91919]dO:VE:V1:V6:F:f")
  more("2:f<:fhD:V\\1:f\\14\\G:V99Y?9;:P4:l1:`4:f8:f::f3:f;:V3:V3:V=:V3:fG:f7:V2:")
  more("V=:VhB:f2:V4:dSKb1PZ2:V=:f?:fR1:Vm1;Ug2:")
  return borders()
}

fn table_of_numeric() {
  start(438)
  more("`1:h325123Q]1:V4:V6:l<:f3:46\\3:f3:f3:26^3=c3:87W3:X377C]3:P3:f3:V2D\\8:")
  more("V2:_FDaK3_7:6:F:\\9:P4;U5:6:f5:f2:V4:6:fP11366:V6c125fFl1^2FfCNY[11YH1I")
  more("9>3g:4Z4:N81?P1:W1?U:1m31VM1RI1be41213111J1h11^117111E1B2N181T11R31h31")
  more("L1m71Q21R111111c>11361d34fH1e@171P\\11S42<311oM1]11]21UT11[Z11W?1_T11WG")
  more("1F1gJ1hd11UM1QT2141l31mV11jD1g;1T1151[11m31Yi3:l5:P:6j4:V1:V6:F:f2:f<:")
  more("a[C17141i11N111Y11bX1:]?]1<i1A2e:KT14M181V45Z6:^M8I7W19[25F6P522@2^1P2")
  more("9d12N3[25X38H8Y17Z:6`1:V9On4:Z14`37V4NP4:l1:`4:7Dk7:f::f3:f;:V3:V3<T=C")
  more("m2:fGMS7:V2:V=:V3E[Q1_3a_A:f2:V4:17nHGYQID<D\\3IeR1b1PZ2:V=:f?:]N9P4:gH")
  more("k11314\\2]11?RN=Sg2:WP11R31m31n11XP21h2181?1]:1B1K1fS61W`11R\\41aj91RaU1")
  more("1")
  return borders()
}

fn table_of_lower() {
  start(1342)
  more("Q3J_11:141T1H181111111111111111111111111111111111111111111111111111111")
  more("2111111111111111211111111111111111111111111111111111111111111112111132")
  more("1112132412133212111112112112131112223612121111111111111111211111111111")
  more("1111112211131111111111111111111111111111111111111111111111111111111111")
  more("7212211411111111U21T172N5P31[11113124B1KS11233111111111111111111111115")
  more("112122c1`1111111111111111111111111111111111191111111111111111111111111")
  more("1111111111111111111111111111211111111111121111111111111111111111111111")
  more("11111111111111111111111111111111111111111111111111111111111111111111`1")
  more("Y1Wj2[114hG6RT29g3P6Q2111111111111111111111111111111111111111111111111")
  more("1111111111111111111111111111111111111111111111111111111111111111111111")
  more("1111111111111111111111111111119111111111111111111111111111111111111111")
  more("1111111111111111111111111111111111111111111111111111111111986:88886:88")
  more("88>2888888512613312842288:312i31=1@=]313231K14141228441Q1@41[JJVj1`111")
  more("3211111141121831111111111111111111111111111111111111111111111111111111")
  more("11111111111111111111111111111111111111111112711141<V11151cXN1111111111")
  more("11111111111111111111111111111111111C111111111111111111111111113U411111")
  more("111111131111111111111111111111111111111111111111111111111111111111111:")
  more("1111211111111141112113111111111111111111115151111111111111114111611111")
  more("1111H31113eI[11>6`2PjC7<5YQ1J]V1X1X4T1k4;1?1712S>1231Z119UX1c1]n2P1P\\E")
  more("P1j\\IJJ71BJJJ411171;JJJJJJJJJJJJJJJJJLLI16JI16JI16JI16JI1611di1:1D66U8")
  more("n1dU2R1")
  return borders()
}

fn table_of_upper() {
  start(1302)
  more("Q2JU3G17Q1111111111111111111111111111111111111111111111111111111121111")
  more("1111111111121111111111111111111111111111111111111111111111211113211121")
  more("3241213321211111211211213111231712121211111111111111121111111111111111")
  more("1212113111111111111111111111111111111111111111111111111111111111172122")
  more("11411111111Q91113181611311121A19S11233111111111111111111111115121122c1")
  more("`111111111111111111111111111111111191111111111111111111111111111111111")
  more("1111111111111111111121111111111112111111111111111111111111111111111111")
  more("111111111111111111111111111111111111111111111111111111111112V1Yj2V1115")
  more("1bFf2jT2[123P:11111111111111111111111111111111111111111111111111111111")
  more("1111111111111111111111111111111111111111111111111111111111111111111111")
  more("1111111111111111111111191111111111111111111111111111111111111111111111")
  more("1111111111111111111111111111111111111111111111111119886:88886;11111118")
  more("8X24<4<4<5;4V8141332321356111111424:251J@C1bIJ`i1`1`111321111114112183")
  more("1111111111111111111111111111111111111111111111111111111111111111111111")
  more("1111111111111111111111111111811141]ZN111111111111111111111111111111111")
  more("111111111111C111111111111111111111111111W41111111111111311111111111111")
  more("11111111111111111111111111111111111111111111111:1111211111111411121113")
  more("11111111111111111111515111111111111111411615111L1[iEJUV1X1X4T1l4;1?171")
  more("2Zg1c1]o2P1P\\EP1P]IJJJJJJ11221222418JJJ2142817K214151137KJJJJJJJJJJJNI")
  more("Q1IQ1IQ1IQ1IQ11eY4R1^P2J6J6J")
  return borders()
}

fn table_of_titled() {
  start(20)
  more("U>12121V11e\\788888<1?1_11")
  return borders()
}

fn table_of_to_upper() {
  start(776)
  more("Q3I1o1k101^^1[1F1o1261o1101b72^121201_>24213>213\\1213421101gB101V<3221")
  more("301140116011301R64011101V:401T83421301150113011422130114011201`3601110")
  more("1320111013201110132>21101m42@213011101320114V1214@219011311nSE20115821")
  more("101nQE101hQE101lQE101S=101k<211i<201c<201e<101ndb2401i<101fdb2201m<201")
  more("`bb2101Xdb2201Q=101U=101Xdb2101^oD101Rdb2301U=201joD101Y=301[=801^nD30")
  more("1c=201Vdb2101c=401dbb2101c=101Y4111a=101]4601e=;01Zab2101Tab2W501X5\\12")
  more("214011421T8_101[2121Y22@1o1101m1181o1101o3111m3201k3101a3401m2101[3101")
  more("?2F21101[5101o4101>101W7201o530113011e1O1o11?1o42P121:d1213<21101M2n22")
  more("1b1U11o2Zj2Z11Pl5321Pl5iG51?ST201kV<101iV<101WV<111SV<101UV<101gU<101Y")
  more("R<101TlT2a701XPU2401\\^7A01`SU2c3d421601e36n221171@951@;71@971@951@<62@")
  more("971@911d4131\\5111X6111P8111P7111l7c111@=01YR>B11@?11@401>Y;01g1R1?1O50")
  more("11\\JI1c1Wj1_11o22011401eRE101_RE242170113011;R32192215011=U11oU>201oU>")
  more("601oU>dXN\\121DJ21X4<214l121;221382150115221101P33B21<>21522170116221M0")
  more("11mJ01oi1M_21ol[2RlDI1o1^V1W11_2Y4S11_2l4:1]22>1]2261]2211]2Th1b11o3^n")
  more("2O1o1Q\\EO1o1SeNQ11S2")
  return changes()
}

fn table_of_to_lower() {
  start(724)
  more("Q2I1P2V3F1P2261P2R1^12244223>223\\122201a71422401T=1222201l<1012211j<10")
  more("12301n4101d<101f<1012201j<101n<201V=101R=1012401V=101Z=201\\=1422201d=1")
  more("012201d=3012201d=1012211b=1222201f=10124012801410122014101220141@223@2")
  more("230141222201Q6101_31V122201S82@22801fRE1012201U:101`RE3012201U<101Z410")
  more("1^41822R92224012901X7701\\2221Z2201P4211n32@1P2281P2T101@9F22601g330122")
  more("01=1012321S81?1P51O1P2a1P122:d122201N1<223n2223U11P3Zj2U11PV>201PV>601")
  more("PV>cF_21Pm[2151@kT2Z11ok5321ok5Q:d422:01mk>2n222:71?951?;71?971?951?<6")
  more("2?971?I71?971?971?911?111c4101A<31[5101A<11?111W6=11?111o6101=<11o7111")
  more("k7101AZ901ie>401m[@101[T@701h1^1?1P1D012cII1d1ai1_11P3a1012201]oD101[^")
  more("7101]nD3422201gQE101ioD101mQE101kQE20123012911mSE1R32292225012^ZN\\122D")
  more("J22X4<224l122;222201WPU218225012201_bb232224B22201Wdb2101mdb2101edb210")
  more("1Qdb2101Wdb2201Sab2101cbb2101Yab2101Pj11>22201o2101Udb2101_SU212227012")
  more("6222M012\\iEI1P2VV1W11`2Y4S11`2m4:1^22>1^2261^2211^2[g1b11P4^o2O1P2Q\\EO")
  more("1P2QeNQ11T2")
  return changes()
}

fn table_of_to_title() {
  start(104)
  more("T>01210101011101210101011101210101011U101210101011mf3Z1103210Qd371@171")
  more("0171@1710171@1710401B9010701B9010W101B9010")
  return changes()
}

fn table_of_to_folded() {
  start(96)
  more("e501^`1Z601g@V>01X7m3012>01k1101a1401M101[1J01[3101o2401o3[m3e210351?S")
  more("T201kT<101iT<101WT<111ST<101UT<101gS<101WR<101VlT2c@01c3S901YP>bmR1_21")
  more("ol[2")
  return changes()
}

fn table_of_long_upper() {
  start(424)
  more("o62c2c2Z32lE^2W52Z2\\HP=3iLXHQHP13UMXHQHg>2eY1bZ1_X62X2aI12d2XH12g2ZH12")
  more("i2ZH12Q2nEf52UMcH23UMcHPH23UMcHQH23UMcHRJZ12Xh7iL12Yh7iL12Zh7iL12[h7iL")
  more("12\\h7iL12]h7iL12^h7iL12_h7iL12Xh7iL12Yh7iL12Zh7iL12[h7iL12\\h7iL12]h7iL")
  more("12^h7iL12_h7iL12Xi7iL12Yi7iL12Zi7iL12[i7iL12\\i7iL12]i7iL12^i7iL12_i7iL")
  more("12Xi7iL12Yi7iL12Zi7iL12[i7iL12\\i7iL12]i7iL12^i7iL12_i7iL12Xk7iL12Yk7iL")
  more("12Zk7iL12[k7iL12\\k7iL12]k7iL12^k7iL12_k7iL12Xk7iL12Yk7iL12Zk7iL12[k7iL")
  more("12\\k7iL12]k7iL12^k7iL12_k7iL32jm7iL12aLiL12VLiL22aLRJ13aLRJiL52aLiL62Z")
  more("n7iL12gLiL12YLiL22gLRJ13gLRJiL52gLiL63iLXHPH13iLXHQH32iLRJ13iLXHRJ;3UM")
  more("XHPH13UMXHQH12QMcH22UMRJ13UMXHRJ;2jo7iL12YMiL12_LiL22YMRJ13YMRJiL52YMi")
  more("LThf12V2V212V2Y212V2\\213V2V2Y213V2V2\\212c2d212c2d2=2TZ1VZ112TZ1eY112TZ")
  more("1kY112^Z1VZ112TZ1mY1")
  return longer()
}

fn table_of_long_title() {
  start(97)
  more("o62c2c3XU12eY1R\\1[a62jm7UJ22VLUJ33aLRJUJ;2Zn7UJ22YLUJ33gLRJUJ[12jo7UJ2")
  more("2_LUJ33YMRJUJYhf12V2V312V2Y312V2\\313V2V3Y313V2V3\\312c2d312c2d3=2TZ1f[1")
  more("12TZ1U[112TZ1[[112^Z1f[112TZ1][1")
  return longer()
}

fn table_of_long_folded() {
  start(428)
  more("o62c3c3Z32lE^3W52Z3\\HP=3iMXHQHP13UNXHQHg>2U[1R\\1_X62X3aI12d3XH12g3ZH12")
  more("i3ZH12Q3nE42c3c3b52UNcH23UNcHPH23UNcHQH23UNcHRJZ12Ph7iM12Qh7iM12Rh7iM1")
  more("2Sh7iM12Th7iM12Uh7iM12Vh7iM12Wh7iM12Ph7iM12Qh7iM12Rh7iM12Sh7iM12Th7iM1")
  more("2Uh7iM12Vh7iM12Wh7iM12Pi7iM12Qi7iM12Ri7iM12Si7iM12Ti7iM12Ui7iM12Vi7iM1")
  more("2Wi7iM12Pi7iM12Qi7iM12Ri7iM12Si7iM12Ti7iM12Ui7iM12Vi7iM12Wi7iM12Pk7iM1")
  more("2Qk7iM12Rk7iM12Sk7iM12Tk7iM12Uk7iM12Vk7iM12Wk7iM12Pk7iM12Qk7iM12Rk7iM1")
  more("2Sk7iM12Tk7iM12Uk7iM12Vk7iM12Wk7iM32`k7iM12aMiM12\\MiM22aMRJ13aMRJiM52a")
  more("MiM62dk7iM12gMiM12^MiM22gMRJ13gMRJiM52gMiM63iMXHPH13iMXHQH32iMRJ13iMXH")
  more("RJ;3UNXHPH13UNXHQH12QNcH22UNRJ13UNXHRJ;2lk7iM12YNiM12^NiM22YNRJ13YNRJi")
  more("M52YNiMThf12V3V312V3Y312V3\\313V3V3Y313V3V3\\312c3d312c3d3=2d[1f[112d[1U")
  more("[112d[1[[112n[1f[112d[1][1")
  return longer()
}

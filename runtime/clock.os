# now() and today(). The parts of what now() gives have the English names in
# every program; in the map they are also found under their names in the other
# languages: t.year, t.年 and t["año"].

import "calendar"
import "core"
import "world"

# Each part in English, Japanese, Chinese, Korean, Spanish, French and
# Portuguese.
let PARTS = [
  ["year", "年", "年", "년", "año", "année", "ano"],
  ["month", "月", "月", "월", "mes", "mois", "mês"],
  ["day", "日", "日", "일", "día", "jour", "dia"],
  ["hour", "時", "时", "시", "hora", "heure", "hora"],
  ["minute", "分", "分", "분", "minuto", "minute", "minuto"],
  ["second", "秒", "秒", "초", "segundo", "seconde", "segundo"],
  ["weekday", "曜日", "星期", "요일", "día_semana", "jour_semaine", "dia_semana"],
  ["text", "文字列", "文本", "문자열", "texto", "texte", "texto"]
]
let WEEKDAY = 7

# The days of the week in the same languages. The name that asks for the day
# tells the language of the answer.
let DAYS = [
  ["Sunday", "日", "日", "일", "domingo", "dimanche", "domingo"],
  ["Monday", "月", "一", "월", "lunes", "lundi", "segunda-feira"],
  ["Tuesday", "火", "二", "화", "martes", "mardi", "terça-feira"],
  ["Wednesday", "水", "三", "수", "miércoles", "mercredi", "quarta-feira"],
  ["Thursday", "木", "四", "목", "jueves", "jeudi", "quinta-feira"],
  ["Friday", "金", "五", "금", "viernes", "vendredi", "sexta-feira"],
  ["Saturday", "土", "六", "토", "sábado", "samedi", "sábado"]
]

fn now() {
  t = world.rt_now()
  day = DAYS[t[7]]
  clock = join(map(t[4..6], n => in_digits(n, 2)), ":")
  answers = t[1..6] + [day[1], date_text(t) + " " + clock]
  parts = {}
  others = {}
  for i, names in PARTS {
    parts[names[1]] = answers[i]
    for k in 2..len(names) {
      others[names[k]] = answers[i]
      if i == WEEKDAY {
        others[names[k]] = day[k]
      }
    }
  }
  return core.rt_more_names(parts, others)
}

fn today() {
  t = world.rt_now()
  return core.rt_date(calendar.rt_day(t[1], t[2], t[3]))
}

fn date_text(t) {
  return in_digits(t[1], 4) + "-" + in_digits(t[2], 2) + "-" + in_digits(t[3], 2)
}

fn in_digits(n, size) {
  text = str(n)
  while len(text) < size {
    text = "0" + text
  }
  return text
}

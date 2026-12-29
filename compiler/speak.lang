# Talking to the reader of a message: in which language.

let LANGUAGES = ["en", "ja", "zh", "ko", "es", "fr", "pt"]
# For no explanations at all.
let NONE = "none"
# What people call them, besides their codes.
let NAMES = {
  en: ["english", "英語"],
  ja: ["jp", "japanese", "日本語", "nihongo"],
  zh: ["cn", "chinese", "中文", "中国語", "汉语", "漢語"],
  ko: ["kr", "korean", "한국어", "韓国語"],
  es: ["spanish", "español", "espanol", "スペイン語"],
  fr: ["french", "français", "francais", "フランス語"],
  pt: ["portuguese", "português", "portugues", "ポルトガル語"]
}
# Common letters that Chinese has and Japanese does not write (any more).
let CHINESE = [
  "东丝丢两严个为么乐书买亚产亲亿仅从们优伟传伤你侧值做储兰关军农冲况净减创删别剧务动劳",
  "势华单卖卫历压发变吗吧启员呢响哪园围图圆圣场坏块坚墙壳处备复头夹奖她妈宁它实审宽宾对",
  "寻导尔层岁岛币师帐带帮并库应废开张弹归录彻很忆怀态怎总戏战户执护报择损换摆无时显术构",
  "标树样检欢汇沟测满滤热爱环现电码础确离积筛签简类红级纪纸线组细终绍经结给统继绩续网罗",
  "联节获虑虽补规视览觉计订认讨让训议讯记讲许论设访证评识诉词译试话详语误说请读课谁调谢",
  "负账货质购贵费资赋赛车转软轻载较辑输边达迁过运还进远连适选递邮释钟钱错键镜长闭问间阅",
  "队阶际险页项顺须顾预领频题颜额风飞饭馆驱验骤鱼鲜齐龙來們價兩單國圖學實寫對廣從您應數",
  "會樣檔檢權沒發總與號說讀變錢點",
]

# The language that a name means, a code or a setting of the system: 日本語,
# ja, ja_JP.UTF-8. nil when it is none of the seven.
fn called(name) {
  name = lower(name)
  if name == "c" or name == "posix" or starts_with(name, "c.") {
    return "en"
  }
  found = with_name(name)
  if found == nil and len(name) > 2 {
    found = with_name(name[1..2])
  }
  return found
}

fn with_name(name) {
  for language, names in NAMES {
    if name == language or name in names {
      return language
    }
  }
  return nil
}

# The language for messages about a script: `asked` is what the user said
# with --lang (or nil), `text` the script, and `system` the language of the
# system. People write comments and texts in their own language, so letters
# that only one language has decide.
fn language_for(asked, text, system) {
  if asked != nil {
    return asked
  }
  han = false
  hangul = false
  chinese = false
  for ch in text {
    c = code_point(ch)
    if c >= 0x3041 {
      if c <= 0x30FF {
        return "ja"
      }
      if c >= 0x4E00 and c <= 0x9FFF {
        han = true
        if not chinese {
          chinese = any(CHINESE, line => contains(line, ch))
        }
      } else if c >= 0xAC00 and c <= 0xD7A3 {
        hangul = true
      }
    }
  }
  if hangul {
    return "ko"
  }
  if system != "en" or not han {
    return system
  }
  if chinese {
    return "zh"
  }
  # Japanese comments may well be without kana: 合計, 消費税.
  return "ja"
}

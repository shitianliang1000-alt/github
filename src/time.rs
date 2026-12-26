//! Local date and time without dependencies.
//!
//! The local UTC offset comes from `TZ` or `/etc/localtime` (TZif files,
//! including the POSIX rule in their footer, so daylight saving time is
//! handled). When neither is available, UTC is used. In a web page the
//! page tells the offset (see `host`).

use std::path::Path;

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct DateTime {
    pub year: i64,
    pub month: u32,
    pub day: u32,
    pub hour: u32,
    pub minute: u32,
    pub second: u32,
    /// 0 = Sunday … 6 = Saturday
    pub weekday: u32,
    /// Seconds east of UTC.
    pub offset: i64,
}

/// The parts of a date and time in each language, in the order of
/// `keywords::LANGS`. The English ones are the keys of `now()` in every
/// program, and the others find the same things.
pub const PARTS: [[&str; 7]; 8] = [
    ["year", "年", "年", "년", "año", "année", "ano"],
    ["month", "月", "月", "월", "mes", "mois", "mês"],
    ["day", "日", "日", "일", "día", "jour", "dia"],
    ["hour", "時", "时", "시", "hora", "heure", "hora"],
    ["minute", "分", "分", "분", "minuto", "minute", "minuto"],
    ["second", "秒", "秒", "초", "segundo", "seconde", "segundo"],
    [
        "weekday",
        "曜日",
        "星期",
        "요일",
        "día_semana",
        "jour_semaine",
        "dia_semana",
    ],
    [
        "text",
        "文字列",
        "文本",
        "문자열",
        "texto",
        "texte",
        "texto",
    ],
];

/// The days of the week from Sunday on, in the same languages: the name
/// that asks for the day tells the language of the answer.
pub const WEEKDAYS: [[&str; 7]; 7] = [
    ["Sunday", "日", "日", "일", "domingo", "dimanche", "domingo"],
    [
        "Monday",
        "月",
        "一",
        "월",
        "lunes",
        "lundi",
        "segunda-feira",
    ],
    [
        "Tuesday",
        "火",
        "二",
        "화",
        "martes",
        "mardi",
        "terça-feira",
    ],
    [
        "Wednesday",
        "水",
        "三",
        "수",
        "miércoles",
        "mercredi",
        "quarta-feira",
    ],
    [
        "Thursday",
        "木",
        "四",
        "목",
        "jueves",
        "jeudi",
        "quinta-feira",
    ],
    [
        "Friday",
        "金",
        "五",
        "금",
        "viernes",
        "vendredi",
        "sexta-feira",
    ],
    ["Saturday", "土", "六", "토", "sábado", "samedi", "sábado"],
];

impl DateTime {
    pub fn date_text(&self) -> String {
        format!("{:04}-{:02}-{:02}", self.year, self.month, self.day)
    }

    pub fn text(&self) -> String {
        format!(
            "{} {:02}:{:02}:{:02}",
            self.date_text(),
            self.hour,
            self.minute,
            self.second
        )
    }
}

pub fn days_from_civil(y: i64, m: u32, d: u32) -> i64 {
    let y = if m <= 2 { y - 1 } else { y };
    let era = if y >= 0 { y } else { y - 399 } / 400;
    let yoe = y - era * 400;
    let mp = (m as i64 + 9) % 12;
    let doy = (153 * mp + 2) / 5 + d as i64 - 1;
    let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy;
    era * 146_097 + doe - 719_468
}

pub fn civil_from_days(z: i64) -> (i64, u32, u32) {
    let z = z + 719_468;
    let era = if z >= 0 { z } else { z - 146_096 } / 146_097;
    let doe = z - era * 146_097;
    let yoe = (doe - doe / 1460 + doe / 36_524 - doe / 146_096) / 365;
    let y = yoe + era * 400;
    let doy = doe - (365 * yoe + yoe / 4 - yoe / 100);
    let mp = (5 * doy + 2) / 153;
    let d = (doy - (153 * mp + 2) / 5 + 1) as u32;
    let m = if mp < 10 { mp + 3 } else { mp - 9 } as u32;
    (if m <= 2 { y + 1 } else { y }, m, d)
}

pub fn weekday_of_days(days: i64) -> u32 {
    (days + 4).rem_euclid(7) as u32
}

fn is_leap(y: i64) -> bool {
    (y % 4 == 0 && y % 100 != 0) || y % 400 == 0
}

fn month_len(y: i64, m: u32) -> u32 {
    match m {
        1 | 3 | 5 | 7 | 8 | 10 | 12 => 31,
        4 | 6 | 9 | 11 => 30,
        _ => {
            if is_leap(y) {
                29
            } else {
                28
            }
        }
    }
}

/// Break a UTC timestamp into local fields using `offset` seconds.
pub fn from_timestamp(utc: i64, offset: i64) -> DateTime {
    let t = utc + offset;
    let days = t.div_euclid(86_400);
    let secs = t.rem_euclid(86_400);
    let (year, month, day) = civil_from_days(days);
    DateTime {
        year,
        month,
        day,
        hour: (secs / 3600) as u32,
        minute: (secs % 3600 / 60) as u32,
        second: (secs % 60) as u32,
        weekday: weekday_of_days(days),
        offset,
    }
}

pub fn now_utc_seconds() -> i64 {
    crate::host::now_seconds()
}

pub fn now_local() -> DateTime {
    let t = now_utc_seconds();
    from_timestamp(t, local_offset(t).unwrap_or(0))
}

/// Local UTC offset (seconds east) at the given instant.
pub fn local_offset(t: i64) -> Option<i64> {
    if let Some(o) = crate::host::page_utc_offset(t) {
        return Some(o);
    }
    if let Ok(tz) = std::env::var("TZ") {
        let tz = tz.trim().trim_start_matches(':');
        if tz.is_empty() || tz == "UTC" || tz == "UTC0" || tz == "GMT" {
            return Some(0);
        }
        let candidates = [
            Path::new(tz).to_path_buf(),
            Path::new("/usr/share/zoneinfo").join(tz),
            Path::new("/usr/lib/zoneinfo").join(tz),
            Path::new("/usr/share/lib/zoneinfo").join(tz),
        ];
        for p in candidates.iter() {
            if p.is_file() {
                if let Ok(data) = std::fs::read(p) {
                    if let Some(o) = tzif_offset(&data, t) {
                        return Some(o);
                    }
                }
            }
        }
        if let Some(rule) = PosixTz::parse(tz) {
            return Some(rule.offset_at(t));
        }
    }
    let data = std::fs::read("/etc/localtime").ok()?;
    tzif_offset(&data, t)
}

fn be_u32(b: &[u8], at: usize) -> Option<u32> {
    Some(u32::from_be_bytes(b.get(at..at + 4)?.try_into().ok()?))
}

fn be_i32(b: &[u8], at: usize) -> Option<i64> {
    Some(i32::from_be_bytes(b.get(at..at + 4)?.try_into().ok()?) as i64)
}

fn be_i64(b: &[u8], at: usize) -> Option<i64> {
    Some(i64::from_be_bytes(b.get(at..at + 8)?.try_into().ok()?))
}

/// Read the UTC offset for instant `t` from a TZif file.
pub fn tzif_offset(data: &[u8], t: i64) -> Option<i64> {
    if data.get(0..4)? != b"TZif" {
        return None;
    }
    let version = *data.get(4)?;
    let counts = |off: usize| -> Option<[usize; 6]> {
        let mut c = [0usize; 6];
        for (i, slot) in c.iter_mut().enumerate() {
            *slot = be_u32(data, off + 20 + 4 * i)? as usize;
        }
        Some(c)
    };
    let c1 = counts(0)?;
    let v1_len = c1[3] * 5 + c1[4] * 6 + c1[5] + c1[2] * 8 + c1[1] + c1[0];
    let (base, tsize, c) = if version >= b'2' {
        let off = 44 + v1_len;
        (off + 44, 8usize, counts(off)?)
    } else {
        (44, 4usize, c1)
    };
    let [isut, isstd, leap, timecnt, typecnt, charcnt] = c;
    if typecnt == 0 {
        return None;
    }
    let idx_off = base + timecnt * tsize;
    let types_off = idx_off + timecnt;
    let footer_off = types_off + typecnt * 6 + charcnt + leap * (tsize + 4) + isstd + isut;
    let time_at = |i: usize| -> Option<i64> {
        if tsize == 8 {
            be_i64(data, base + i * 8)
        } else {
            be_i32(data, base + i * 4)
        }
    };
    let utoff = |k: usize| be_i32(data, types_off + 6 * k);
    let footer = || -> Option<PosixTz> {
        if version < b'2' {
            return None;
        }
        let rest = data.get(footer_off..)?;
        let text = std::str::from_utf8(rest).ok()?;
        let line = text.trim_start_matches('\n').lines().next()?;
        PosixTz::parse(line)
    };
    if timecnt == 0 {
        return match footer() {
            Some(r) => Some(r.offset_at(t)),
            None => utoff(0),
        };
    }
    if t < time_at(0)? {
        return utoff(0);
    }
    // Last transition at or before t.
    let (mut lo, mut hi) = (0usize, timecnt - 1);
    while lo < hi {
        let mid = (lo + hi).div_ceil(2);
        if time_at(mid)? <= t {
            lo = mid;
        } else {
            hi = mid - 1;
        }
    }
    if lo == timecnt - 1 {
        if let Some(r) = footer() {
            return Some(r.offset_at(t));
        }
    }
    let k = *data.get(idx_off + lo)? as usize;
    utoff(k)
}

#[derive(Clone, Copy, Debug)]
enum RuleDate {
    /// Mm.w.d
    Month(u32, u32, u32),
    /// Jn: 1..365, February 29 never counted
    Julian(u32),
    /// n: 0..365
    Zero(u32),
}

/// A POSIX TZ rule such as `JST-9` or `EST5EDT,M3.2.0,M11.1.0`.
#[derive(Clone, Debug)]
pub struct PosixTz {
    std_off: i64,
    dst: Option<(i64, RuleDate, i64, RuleDate, i64)>,
}

struct Cursor<'a> {
    s: &'a [u8],
    i: usize,
}

impl<'a> Cursor<'a> {
    fn peek(&self) -> Option<u8> {
        self.s.get(self.i).copied()
    }

    fn name(&mut self) -> Option<()> {
        if self.peek() == Some(b'<') {
            while self.peek()? != b'>' {
                self.i += 1;
            }
            self.i += 1;
            return Some(());
        }
        let start = self.i;
        while self.peek().is_some_and(|c| c.is_ascii_alphabetic()) {
            self.i += 1;
        }
        if self.i - start >= 3 {
            Some(())
        } else {
            None
        }
    }

    fn number(&mut self) -> Option<i64> {
        let start = self.i;
        while self.peek().is_some_and(|c| c.is_ascii_digit()) {
            self.i += 1;
        }
        std::str::from_utf8(&self.s[start..self.i])
            .ok()?
            .parse()
            .ok()
    }

    /// [+-]hh[:mm[:ss]] in seconds.
    fn hms(&mut self) -> Option<i64> {
        let sign = match self.peek() {
            Some(b'-') => {
                self.i += 1;
                -1
            }
            Some(b'+') => {
                self.i += 1;
                1
            }
            _ => 1,
        };
        let mut secs = self.number()? * 3600;
        if self.peek() == Some(b':') {
            self.i += 1;
            secs += self.number()? * 60;
            if self.peek() == Some(b':') {
                self.i += 1;
                secs += self.number()?;
            }
        }
        Some(sign * secs)
    }

    fn date(&mut self) -> Option<(RuleDate, i64)> {
        let d = match self.peek()? {
            b'M' => {
                self.i += 1;
                let m = self.number()? as u32;
                self.i += 1;
                let w = self.number()? as u32;
                self.i += 1;
                let d = self.number()? as u32;
                RuleDate::Month(m, w, d)
            }
            b'J' => {
                self.i += 1;
                RuleDate::Julian(self.number()? as u32)
            }
            _ => RuleDate::Zero(self.number()? as u32),
        };
        let time = if self.peek() == Some(b'/') {
            self.i += 1;
            self.hms()?
        } else {
            7200
        };
        Some((d, time))
    }
}

impl PosixTz {
    pub fn parse(s: &str) -> Option<PosixTz> {
        let mut c = Cursor {
            s: s.as_bytes(),
            i: 0,
        };
        c.name()?;
        // POSIX offsets are west-positive.
        let std_off = -c.hms()?;
        if c.peek().is_none() {
            return Some(PosixTz { std_off, dst: None });
        }
        c.name()?;
        let dst_off = match c.peek() {
            Some(b',') | None => std_off + 3600,
            _ => -c.hms()?,
        };
        if c.peek() != Some(b',') {
            // No rule: assume the US rule (POSIX default).
            return Some(PosixTz {
                std_off,
                dst: Some((
                    dst_off,
                    RuleDate::Month(3, 2, 0),
                    7200,
                    RuleDate::Month(11, 1, 0),
                    7200,
                )),
            });
        }
        c.i += 1;
        let (start, st) = c.date()?;
        if c.peek() != Some(b',') {
            return None;
        }
        c.i += 1;
        let (end, et) = c.date()?;
        Some(PosixTz {
            std_off,
            dst: Some((dst_off, start, st, end, et)),
        })
    }

    fn day_of(year: i64, d: RuleDate) -> i64 {
        match d {
            RuleDate::Month(m, w, wd) => {
                let first = days_from_civil(year, m, 1);
                let first_wd = weekday_of_days(first);
                let mut day = 1 + (wd + 7 - first_wd) % 7 + 7 * (w.max(1) - 1);
                while day > month_len(year, m) {
                    day -= 7;
                }
                first + day as i64 - 1
            }
            RuleDate::Julian(n) => {
                let mut n = n as i64;
                if is_leap(year) && n >= 60 {
                    n += 1;
                }
                days_from_civil(year, 1, 1) + n - 1
            }
            RuleDate::Zero(n) => days_from_civil(year, 1, 1) + n as i64,
        }
    }

    pub fn offset_at(&self, t: i64) -> i64 {
        let (dst_off, start, st, end, et) = match self.dst {
            None => return self.std_off,
            Some(x) => x,
        };
        let (year, _, _) = civil_from_days((t + self.std_off).div_euclid(86_400));
        let begin = PosixTz::day_of(year, start) * 86_400 + st - self.std_off;
        let finish = PosixTz::day_of(year, end) * 86_400 + et - dst_off;
        let in_dst = if begin < finish {
            t >= begin && t < finish
        } else {
            !(t >= finish && t < begin)
        };
        if in_dst {
            dst_off
        } else {
            self.std_off
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn civil_roundtrip() {
        assert_eq!(days_from_civil(1970, 1, 1), 0);
        assert_eq!(civil_from_days(0), (1970, 1, 1));
        assert_eq!(
            civil_from_days(days_from_civil(2026, 12, 14)),
            (2026, 12, 14)
        );
        assert_eq!(weekday_of_days(days_from_civil(2026, 12, 14)), 1); // Monday
        assert_eq!(from_timestamp(0, 9 * 3600).text(), "1970-01-01 09:00:00");
    }

    #[test]
    fn posix_rules() {
        let jst = PosixTz::parse("JST-9").unwrap();
        assert_eq!(jst.offset_at(0), 9 * 3600);
        let ny = PosixTz::parse("EST5EDT,M3.2.0,M11.1.0").unwrap();
        let july = days_from_civil(2026, 7, 1) * 86_400;
        let jan = days_from_civil(2026, 1, 15) * 86_400;
        assert_eq!(ny.offset_at(july), -4 * 3600);
        assert_eq!(ny.offset_at(jan), -5 * 3600);
        let syd = PosixTz::parse("AEST-10AEDT,M10.1.0,M4.1.0/3").unwrap();
        assert_eq!(syd.offset_at(jan), 11 * 3600);
        assert_eq!(syd.offset_at(july), 10 * 3600);
    }
}

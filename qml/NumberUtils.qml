pragma Singleton
import QtQuick

QtObject {
    // Cleans up a user-typed number string before parseInt/parseFloat:
    // - converts Persian/Arabic-Indic digits to ASCII digits
    // - strips thousands separators (plain commas, and Persian/Arabic
    //   digit-grouping separators) so "480,000" or "480٬000" parses as
    //   480000, not 480 (JS parseFloat/parseInt stop at the first comma,
    //   which silently truncated any price typed with separators - this
    //   is what corrupted dashboard stock-value totals).
    // - converts a Persian decimal separator (٫) to a plain dot
    function cleanNumber(text) {
        if (text === undefined || text === null) return ""
        let s = String(text)
        const persianDigits = "۰۱۲۳۴۵۶۷۸۹"
        const arabicDigits = "٠١٢٣٤٥٦٧٨٩"
        let result = ""
        for (let i = 0; i < s.length; i++) {
            let ch = s[i]
            let pIdx = persianDigits.indexOf(ch)
            let aIdx = arabicDigits.indexOf(ch)
            if (pIdx !== -1) result += String(pIdx)
            else if (aIdx !== -1) result += String(aIdx)
            else result += ch
        }
        result = result.replace(/,/g, "")       // plain thousands separator
        result = result.replace(/\u066C/g, "")  // Arabic thousands separator (٬)
        result = result.replace(/\u066B/g, ".") // Arabic decimal separator (٫)
        result = result.trim()
        return result
    }

    function toInt(text, fallback) {
        let cleaned = cleanNumber(text)
        let value = parseInt(cleaned, 10)
        return isNaN(value) ? (fallback !== undefined ? fallback : 0) : value
    }

    function toFloat(text, fallback) {
        let cleaned = cleanNumber(text)
        let value = parseFloat(cleaned)
        return isNaN(value) ? (fallback !== undefined ? fallback : 0) : value
    }

    function formatNumber(value) {
        let n = Math.round(Number(value || 0))
        return n.toString().replace(/\B(?=(\d{3})+(?!\d))/g, ",")
    }

    // Short human form for chart axes: 1250000 -> "1.3M", 48000 -> "48K"
    function compactNumber(value) {
        let n = Number(value || 0)
        let abs = Math.abs(n)
        if (abs >= 1e9) return trimZero((n / 1e9).toFixed(1)) + "B"
        if (abs >= 1e6) return trimZero((n / 1e6).toFixed(1)) + "M"
        if (abs >= 1e3) return trimZero((n / 1e3).toFixed(1)) + "K"
        return String(Math.round(n))
    }

    function trimZero(s) {
        return s.endsWith(".0") ? s.slice(0, -2) : s
    }

    function toPersianDigits(value) {
        const persianDigits = "۰۱۲۳۴۵۶۷۸۹"
        return String(value).replace(/[0-9]/g, (d) => persianDigits[Number(d)])
    }

    // Gregorian -> Jalali (Solar Hijri) conversion. Returns [jy, jm, jd].
    function gregorianToJalali(gy, gm, gd) {
        const gDaysBeforeMonth = [0, 31, 59, 90, 120, 151, 181, 212, 243, 273, 304, 334]
        let gy2 = gm > 2 ? gy + 1 : gy
        let days = 355666 + 365 * gy + Math.floor((gy2 + 3) / 4)
                   - Math.floor((gy2 + 99) / 100) + Math.floor((gy2 + 399) / 400)
                   + gd + gDaysBeforeMonth[gm - 1]
        let jy = -1595 + 33 * Math.floor(days / 12053)
        days %= 12053
        jy += 4 * Math.floor(days / 1461)
        days %= 1461
        if (days > 365) {
            jy += Math.floor((days - 1) / 365)
            days = (days - 1) % 365
        }
        let jm
        let jd
        if (days < 186) {
            jm = 1 + Math.floor(days / 31)
            jd = 1 + (days % 31)
        } else {
            jm = 7 + Math.floor((days - 186) / 30)
            jd = 1 + ((days - 186) % 30)
        }
        return [jy, jm, jd]
    }

    readonly property var jalaliMonthNames: [
        "فروردین", "اردیبهشت", "خرداد", "تیر", "مرداد", "شهریور",
        "مهر", "آبان", "آذر", "دی", "بهمن", "اسفند"
    ]
    readonly property var weekdayNames: [
        "یکشنبه", "دوشنبه", "سه‌شنبه", "چهارشنبه", "پنجشنبه", "جمعه", "شنبه"
    ]

    function pad2(n) {
        return n < 10 ? "0" + n : String(n)
    }

    // "2026-12-06" -> "1405/09/15"; returns the input unchanged if unparsable.
    function isoToJalali(isoDate) {
        if (!isoDate) return ""
        let parts = String(isoDate).split("-")
        if (parts.length < 3) return String(isoDate)
        let j = gregorianToJalali(parseInt(parts[0], 10), parseInt(parts[1], 10), parseInt(parts[2], 10))
        return j[0] + "/" + pad2(j[1]) + "/" + pad2(j[2])
    }

    // "2026-12-06" -> "09/15" (compact chart label)
    function isoToJalaliShort(isoDate) {
        let full = isoToJalali(isoDate)
        return full.length > 5 ? full.slice(5) : full
    }

    // Date object -> "شنبه ۱۵ آذر ۱۴۰۵"
    function longJalali(date) {
        let j = gregorianToJalali(date.getFullYear(), date.getMonth() + 1, date.getDate())
        return weekdayNames[date.getDay()] + " " + toPersianDigits(j[2]) + " "
               + jalaliMonthNames[j[1] - 1] + " " + toPersianDigits(j[0])
    }
}

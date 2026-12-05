local TR = {
    ["BookOrbit auto-download"] = "BookOrbit otomatik indirme",
    ["Enabled"] = "Açık",
    ["Check now"] = "Şimdi denetle",
    ["Last check: %s"] = "Son denetim: %s",
    ["Last check: never"] = "Son denetim: henüz yok",
    ["%H:%M"] = "%H.%M",
    ["%b %d, %H:%M"] = "%d.%m %H.%M",
    ["BookOrbit plugin missing or unsupported"] = "BookOrbit eklentisi yok ya da desteklenmiyor",
    ["BookOrbit plugin missing or unsupported."] = "BookOrbit eklentisi yok ya da desteklenmiyor.",
    ["A check is already running."] = "Denetim zaten sürüyor.",
    ["Not signed in to BookOrbit."] = "BookOrbit'e giriş yapılmamış.",
    ["No network connection."] = "Ağ bağlantısı yok.",
    ["Check failed, see the log."] = "Denetim başarısız oldu, ayrıntı günlükte.",
    ["New book downloaded: %s"] = "Yeni kitap indirildi: %s",
    ["%d new books downloaded."] = "%d yeni kitap indirildi.",
    ["%d failed, see the log."] = "%d kitap indirilemedi, ayrıntı günlükte.",
    ["No new books."] = "Yeni kitap yok.",
    ["Could not reach the server, see the log."] = "Sunucuya ulaşılamadı, ayrıntı günlükte.",
    ["Could not read the book folder, see the log."] = "Kitap klasörü okunamadı, ayrıntı günlükte.",
}

local M = {}

-- KOReader's own catalogs do not cover plugin strings, so the plugin carries its few translations itself.
function M.forLang(lang)
    local tr = type(lang) == "string" and lang:match("^tr") ~= nil
    return function(s) return tr and TR[s] or s end
end

M.TR = TR

return M

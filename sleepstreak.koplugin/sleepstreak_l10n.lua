local TR = {
    ["Sleep streak"] = "Uyku ekranı serisi",
    ["Daily goal: %d min"] = "Günlük hedef: %d dk",
    ["Daily reading goal"] = "Günlük okuma hedefi",
    ["min"] = "dk",
    ["Update now"] = "Şimdi güncelle",
    ["Where is the image?"] = "Görsel nerede?",
    ["Use as KOReader sleep screen"] = "KOReader uyku ekranı olarak kullan",
    ["Set this file as your device's sleep or lock screen image."] = "Bu dosyayı cihazın uyku ya da kilit ekranı görseli olarak seç.",
    ["Page %d / %d"] = "Sayfa %d / %d",
    ["%d%%"] = "%%%d",
    ["%d-day streak"] = "%d gün seri",
    ["Today %d min, goal reached"] = "Bugün %d dk, hedef tamam",
    ["Today %d / %d min"] = "Bugün %d / %d dk",
    ["Mo"] = "Pt",
    ["Tu"] = "Sa",
    ["We"] = "Ça",
    ["Th"] = "Pe",
    ["Fr"] = "Cu",
    ["Sa"] = "Ct",
    ["Su"] = "Pz",
}

local M = {}

-- KOReader's own catalogs do not cover plugin strings, so the plugin carries its few translations itself.
function M.forLang(lang)
    local tr = type(lang) == "string" and lang:match("^tr") ~= nil
    return function(s) return tr and TR[s] or s end
end

M.TR = TR

return M

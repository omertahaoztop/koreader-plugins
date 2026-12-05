package.path = "bookorbit_autodownload.koplugin/?.lua;" .. package.path

local S = require("autodl_select")
local L = require("autodl_l10n")

local function never() return false end

-- pickFile
assert(S.pickFile({ files = { { format = "pdf" }, { format = "epub" } } }).format == "epub")
assert(S.pickFile({ files = { { format = "m4b" }, { format = "mp3" } } }) == nil)
assert(S.pickFile({ files = { { format = "PDF" } } }).format == "PDF")
assert(S.pickFile({ files = { { format = "epub" }, { format = "pdf", fileHash = "p" } } }).format == "pdf")
assert(S.pickFile({ files = { { format = "epub", fileHash = "e" }, { format = "pdf", fileHash = "p" } } }).format == "epub")
assert(S.pickFile({}) == nil)

-- safeRelPath
assert(S.safeRelPath("Standalone/A - B.epub") == "Standalone/A - B.epub")
assert(S.safeRelPath("../x.epub") == nil)
assert(S.safeRelPath("a/../../x") == nil)
assert(S.safeRelPath("/etc/x") == nil)
assert(S.safeRelPath("") == nil)
assert(S.safeRelPath(nil) == nil)
assert(S.safeRelPath("Series.sdr/x.epub") == nil)
assert(S.safeRelPath("Series/.hack/01.epub") == "Series/.hack/01.epub")
assert(S.safeRelPath("Standalone/.NET in Action.epub") == "Standalone/.NET in Action.epub")
assert(S.safeRelPath("S/" .. string.rep("a", 230) .. ".epub") == "S/" .. string.rep("a", 230) .. ".epub")
assert(S.safeRelPath("S/..") == nil)
assert(S.safeRelPath("S/" .. string.rep("a", 236) .. ".epub") ~= nil)
assert(S.safeRelPath("S/" .. string.rep("a", 245) .. ".epub") == nil)

-- skipDir
assert(S.skipDir("Book.sdr") == true)
assert(S.skipDir(".hack") == false)
assert(S.skipDir("Standalone") == false)

-- uniqueDest
assert(S.uniqueDest("/r/A.epub", function(p) return p == "/r/A.epub" end) == "/r/A (2).epub")
local taken = { ["/r/A.epub"] = true, ["/r/A (2).epub"] = true }
assert(S.uniqueDest("/r/.hidden", function(p) return p == "/r/.hidden" end) == "/r/.hidden (2)")

-- isBookFile
assert(S.isBookFile("A.epub") and S.isBookFile("B.PDF") and S.isBookFile("c.kepub.epub"))
assert(not S.isBookFile("cover.jpg") and not S.isBookFile("notes.txt.autodl.part") and not S.isBookFile("README"))

-- isContentFailure
assert(S.isContentFailure(404) and S.isContentFailure("size_mismatch") and S.isContentFailure("hash_mismatch"))
assert(not S.isContentFailure("timeout") and not S.isContentFailure("closed") and not S.isContentFailure(nil))
assert(not S.isContentFailure("background_request_interrupted") and not S.isContentFailure("network_error"))
assert(S.uniqueDest("/r/A.epub", function(p) return taken[p] == true end) == "/r/A (3).epub")
assert(S.uniqueDest("/r/A", function(p) return p == "/r/A" end) == "/r/A (2)")
assert(S.uniqueDest("/r/A.epub", never) == "/r/A.epub")

-- planDownloads
local function book(id, path, hash, format)
    return {
        id = id,
        title = "Book " .. id,
        files = { { id = id * 10, format = format or "epub", fileHash = hash, devicePath = path, sizeBytes = 100 } },
    }
end

local root = "/sd/Books"
local plan = S.planDownloads({ book(1, "Standalone/One.pdf", "h1", "pdf"), book(2, "Standalone/Two.epub", "h2") },
    { h1 = true }, root, never)
assert(#plan == 1)
assert(plan[1].book_id == 2 and plan[1].title == "Book 2" and plan[1].file.id == 20)
assert(plan[1].dest == root .. "/Standalone/Two.epub")

local multi = {
    id = 5,
    title = "Two formats",
    files = {
        { id = 51, format = "pdf", fileHash = "p5", devicePath = "S/C.pdf" },
        { id = 52, format = "epub", fileHash = "e5", devicePath = "S/C.epub" },
    },
}
assert(#S.planDownloads({ multi }, { p5 = true }, root, never) == 0)

local three = { book(1, "a.epub", "x1"), book(2, "b.epub", "x2"), book(3, "c.epub", "x3") }
assert(#S.planDownloads(three, {}, root, never, { limit = 1 }) == 1)
assert(#S.planDownloads(three, {}, root, never) == 3)
local later = S.planDownloads(three, { x1 = true, x2 = true }, root, never, { limit = 1 })
assert(#later == 1 and later[1].book_id == 3)

local unsafe = { book(1, "../escape.epub", "u1"), book(2, "/etc/x.epub", "u2"), book(3, "fine.epub", "u3") }
local safe_plan = S.planDownloads(unsafe, {}, root, never)
assert(#safe_plan == 1 and safe_plan[1].book_id == 3)

local same = S.planDownloads({ book(1, "S/Same.epub", "s1"), book(2, "S/Same.epub", "s2") }, {}, root, never)
assert(same[1].dest == root .. "/S/Same.epub" and same[2].dest == root .. "/S/Same (2).epub")

local on_disk = { [root .. "/S/There.epub"] = true }
assert(S.planDownloads({ book(1, "S/There.epub", "n1") }, {}, root, function(p) return on_disk[p] == true end)[1].dest
    == root .. "/S/There (2).epub")

local hashless = S.planDownloads({ book(1, "S/NoHash.epub", nil), book(2, "S/Hash.epub", "hh") }, {}, root, never)
assert(#hashless == 1 and hashless[1].book_id == 2)

local twins = S.planDownloads({ book(1, "S/Twin A.epub", "tw"), book(2, "S/Twin B.epub", "tw") }, {}, root, never)
assert(#twins == 1 and twins[1].book_id == 1)

local failed = { ["10"] = { hash = "f1", count = 3 }, ["20"] = { hash = "f2", count = 2 }, ["30"] = { hash = "old", count = 5 } }
local retry = S.planDownloads({ book(1, "a.epub", "f1"), book(2, "b.epub", "f2"), book(3, "c.epub", "f3") },
    {}, root, never, { failed = failed })
assert(#retry == 2 and retry[1].book_id == 2 and retry[2].book_id == 3)

-- shouldAutoRun
assert(S.shouldAutoRun(1000, nil, 600) == true)
assert(S.shouldAutoRun(1000, 500, 600) == false)
assert(S.shouldAutoRun(1100, 500, 600) == true)
assert(S.shouldAutoRun(1000, 5000, 600) == true)

-- isOwnTempFile
assert(S.tempName(42) == ".autodl-42.part")
assert(S.isOwnTempFile(".autodl-42.part") == true)
assert(S.isOwnTempFile("A.epub.autodl.part") == false)
assert(S.isOwnTempFile(".autodl-.part") == false)
assert(S.isOwnTempFile("x.autodl-42.part") == false)

local _, why = S.planDownloads({ book(1, "x.epub", nil), book(2, "../y.epub", "y"), book(3, "z.epub", "f1") }, {}, root, never,
    { failed = { ["30"] = { hash = "f1", count = 3 } } })
assert(#why == 3 and why[1].reason == "no_hash" and why[2].reason == "unusable_path" and why[3].reason == "failed_before")

-- compatible
assert(S.compatible("2.5.0") == true)
assert(S.compatible("2.6.1") == true)
assert(S.compatible("2.10.0") == true)
assert(S.compatible("2.4.9") == false)
assert(S.compatible("3.0.0") == false)
assert(S.compatible("1.9") == false)
assert(S.compatible(nil) == false)

-- summary
local en = L.forLang("en")
assert(S.summary(en, { "One" }, 0, false) == "New book downloaded: One")
assert(S.summary(en, { "One", "Two" }, 0, false) == "2 new books downloaded.")
assert(S.summary(en, {}, 0, false) == nil)
assert(S.summary(en, {}, 2, false, "server") == nil)
assert(S.summary(en, { "One" }, 1, false) == "New book downloaded: One")
assert(S.summary(en, { "One" }, 1, true) == "New book downloaded: One. 1 failed, see the log.")
assert(S.summary(en, { "One", "Two" }, 1, true) == "2 new books downloaded. 1 failed, see the log.")
assert(S.summary(en, {}, 0, true) == "No new books.")
assert(S.summary(en, {}, 1, true) == "1 failed, see the log.")
assert(S.summary(en, {}, 0, true, "server") == "Could not reach the server, see the log.")
assert(S.summary(en, {}, 0, true, "storage") == "Could not read the book folder, see the log.")

-- l10n
local tr = L.forLang("tr")
assert(tr("Check now") == "Şimdi denetle")
assert(S.summary(tr, { "Bir" }, 0, false) == "Yeni kitap indirildi: Bir")
assert(S.summary(tr, {}, 0, true) == "Yeni kitap yok.")
assert(L.forLang("tr_TR")("Check now") == "Şimdi denetle")
assert(L.forLang("en_US")("Check now") == "Check now")
assert(L.forLang(nil)("Check now") == "Check now")
assert(L.forLang("C")("Check now") == "Check now")

print("ok")

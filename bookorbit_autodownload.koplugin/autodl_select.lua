local M = {}

local PRIORITY = { "epub", "pdf", "fb2", "mobi", "azw3", "djvu", "cbz" }
local BOOK_EXT = {}
for _, fmt in ipairs(PRIORITY) do BOOK_EXT[fmt] = true end
-- Most e-reader filesystems cap a name at 255 bytes; leave room for a " (n)" rename.
local MAX_NAME = 255 - 6
-- A book that fails this many times with the same file content waits for a manual check.
local MAX_FAILURES = 3
-- Errors that say the file itself is wrong, as opposed to the network dropping mid-transfer.
local CONTENT_ERRORS = {
    size_mismatch = true, response_too_large = true, empty_response = true,
    unexpected_content_type = true, hash_mismatch = true, rename_failed = true,
}

-- Short and independent of the book's name, so long titles still fit the filesystem's name limit.
function M.tempName(file_id)
    return ".autodl-" .. tostring(file_id) .. ".part"
end

function M.isOwnTempFile(name)
    return type(name) == "string" and name:match("^%.autodl%-%d+%.part$") ~= nil
end

function M.isBookFile(name)
    local ext = name:match("%.([^.]+)$")
    return ext ~= nil and BOOK_EXT[ext:lower()] == true
end

function M.isContentFailure(err)
    return type(err) == "number" or CONTENT_ERRORS[err] == true
end

local function formatIs(file, fmt)
    return type(file.format) == "string" and file.format:lower() == fmt
end

-- A file without a hash cannot be verified, so a hashed format wins over a preferred but unhashed one.
function M.pickFile(item)
    local files = item and item.files
    if type(files) ~= "table" then return nil end
    for _, want_hash in ipairs({ true, false }) do
        for _, fmt in ipairs(PRIORITY) do
            for _, file in ipairs(files) do
                if formatIs(file, fmt) and (not want_hash or file.fileHash) then return file end
            end
        end
    end
    return nil
end

-- The local scan skips these folders, so a book placed inside one would never be recognised and would download again every run.
function M.skipDir(name)
    return name:match("%.sdr$") ~= nil
end

function M.safeRelPath(device_path)
    if type(device_path) ~= "string" or device_path == "" then return nil end
    if device_path:sub(1, 1) == "/" then return nil end
    for part in device_path:gmatch("[^/]+/") do
        part = part:sub(1, -2)
        if part == ".." or M.skipDir(part) then return nil end
    end
    local last = device_path:match("[^/]+$")
    if last == nil or last == ".." or #last > MAX_NAME then return nil end
    return device_path
end

function M.uniqueDest(path, exists)
    if not exists(path) then return path end
    local dir_end = path:match("^.*()/") or 0
    local dot = path:match("^.*()%.")
    local base, ext = path, ""
    if dot and dot > dir_end + 1 then
        base, ext = path:sub(1, dot - 1), path:sub(dot)
    end
    local n = 2
    while true do
        local candidate = base .. " (" .. n .. ")" .. ext
        if not exists(candidate) then return candidate end
        n = n + 1
    end
end

local function hasLocalCopy(item, local_hashes)
    for _, file in ipairs(item.files or {}) do
        if file.fileHash and local_hashes[file.fileHash] then return true end
    end
    return false
end

local function givenUp(failed, file)
    local entry = failed and failed[tostring(file.id)]
    return entry ~= nil and entry.hash == file.fileHash and (entry.count or 0) >= MAX_FAILURES
end

-- opts.limit caps the number of planned downloads, opts.failed holds per-file failure counts.
-- The second result lists books left out for a reason worth logging.
function M.planDownloads(items, local_hashes, root, exists, opts)
    opts = opts or {}
    local plan, skipped, planned_paths, planned_hashes = {}, {}, {}, {}
    local function taken(path) return planned_paths[path] or exists(path) end
    for _, item in ipairs(items or {}) do
        if opts.limit and #plan >= opts.limit then break end
        local file = not hasLocalCopy(item, local_hashes) and M.pickFile(item)
        if file then
            -- Without a hash the copy can neither be verified nor recognised later, so it would download on every run.
            local rel = file.fileHash and M.safeRelPath(file.devicePath)
            local reason = (not file.fileHash and "no_hash") or (not rel and "unusable_path")
                or (givenUp(opts.failed, file) and "failed_before")
            if reason then
                skipped[#skipped + 1] = { book_id = item.id, title = item.title, reason = reason }
            elseif not planned_hashes[file.fileHash] then
                local dest = M.uniqueDest(root .. "/" .. rel, taken)
                planned_paths[dest] = true
                planned_hashes[file.fileHash] = true
                plan[#plan + 1] = { book_id = item.id, title = item.title, file = file, dest = dest }
            end
        end
    end
    return plan, skipped
end

function M.shouldAutoRun(now, last_check, interval)
    return last_check == nil or now < last_check or now - last_check >= interval
end

-- The plugin calls into BookOrbit's API layer, which this was built against from 2.5.0 on.
function M.compatible(version)
    local major, minor = tostring(version or ""):match("^(%d+)%.(%d+)")
    major, minor = tonumber(major), tonumber(minor)
    return major == 2 and minor ~= nil and minor >= 5
end

-- problem is nil, "server" or "storage"; automatic runs only speak up when something arrived.
function M.summary(T, titles, failed, manual, problem)
    local text
    if #titles == 1 then
        text = string.format(T("New book downloaded: %s"), titles[1])
    elseif #titles > 1 then
        text = string.format(T("%d new books downloaded."), #titles)
    end
    if not manual then return text end
    if problem == "server" then return T("Could not reach the server, see the log.") end
    if problem == "storage" then return T("Could not read the book folder, see the log.") end
    local failure = failed > 0 and string.format(T("%d failed, see the log."), failed) or nil
    if text and failure then return (text:match("%.$") and text or text .. ".") .. " " .. failure end
    return text or failure or T("No new books.")
end

return M

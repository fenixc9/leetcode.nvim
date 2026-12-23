local config = require("leetcode.config")
local log = require("leetcode.logger")
local utils = require("leetcode.utils")
local t = require("leetcode.translator")

---@class lc.Playlist
---@field name string
---@field questions lc.cache.Question[]
---@field index integer

---@class lc.Playlist.Info
---@field name string
---@field index integer
---@field total integer
---@field solved integer

---@class lc.Playlist.SetOpts
---@field name? string
---@field index? integer
---@field title_slug? string

---@class lc.Playlist.OpenOpts
---@field replace_tab? boolean

---@class lc.Playlist.StepOpts
---@field status? string[]
---@field replace_tab? boolean

---@class lc.PlaylistManager
local Playlist = {}

local loaded_from_cache = false

---@return Path|nil
local function cache_file()
    if not config.storage.cache then
        return nil
    end
    local suffix = config.is_cn and "_cn" or ""
    return config.storage.cache:joinpath("playlist" .. suffix)
end

---@param pl lc.Playlist
local function save(pl)
    local file = cache_file()
    if not file then
        return
    end

    local slugs = vim.tbl_map(function(q)
        return q.title_slug
    end, pl.questions)

    local payload = {
        version = config.version,
        username = config.auth.name,
        name = pl.name,
        index = pl.index,
        slugs = slugs,
    }

    pcall(function()
        file:write(vim.json.encode(payload), "w")
    end)
end

local function delete_cache()
    local file = cache_file()
    if not file then
        return
    end
    pcall(function()
        if file:exists() then
            file:rm()
        end
    end)
end

---@return table<string, lc.cache.Question>
local function problem_map()
    local ok, problems = pcall(function()
        return require("leetcode.cache.problemlist").get()
    end)
    if not ok or type(problems) ~= "table" then
        return {}
    end

    local map = {}
    for _, q in ipairs(problems) do
        if q.title_slug then
            map[q.title_slug] = q
        end
    end
    return map
end

---@param pl lc.Playlist
local function sync_statuses(pl)
    local by_slug = problem_map()
    if vim.tbl_isempty(by_slug) then
        return
    end

    for i, q in ipairs(pl.questions) do
        local fresh = by_slug[q.title_slug]
        if fresh then
            pl.questions[i] = fresh
        end
    end
end

local function load_cache()
    loaded_from_cache = true

    local file = cache_file()
    if not file or not file:exists() then
        return nil
    end

    local ok, contents = pcall(function()
        return file:read()
    end)
    if not ok or type(contents) ~= "string" then
        return nil
    end

    local dec_ok, payload = pcall(vim.json.decode, contents)
    if
        not dec_ok
        or type(payload) ~= "table"
        or payload.version ~= config.version
        or type(payload.slugs) ~= "table"
    then
        return nil
    end

    if config.auth.name and payload.username and payload.username ~= config.auth.name then
        return nil
    end

    local by_slug = problem_map()
    if vim.tbl_isempty(by_slug) then
        return nil
    end

    local questions = {}
    for _, slug in ipairs(payload.slugs) do
        local q = by_slug[slug]
        if q then
            questions[#questions + 1] = q
        end
    end

    if vim.tbl_isempty(questions) then
        return nil
    end

    local idx = tonumber(payload.index) or 1
    idx = math.max(1, math.min(idx, #questions))

    _Lc_state.playlist = {
        name = payload.name or t("Playlist"),
        questions = questions,
        index = idx,
    }
    return _Lc_state.playlist
end

local function refresh_open_descriptions()
    for _, tab in ipairs(utils.question_tabs()) do
        local desc = tab.question and tab.question.description
        if desc and desc.visible and desc.refresh then
            desc:refresh()
        end
    end
end

---@param base string
---@param opts? table<string, string[]>
---@return string
function Playlist.format_name(base, opts)
    if not opts or vim.tbl_isempty(opts) then
        return base
    end

    local parts = {}
    if opts.difficulty and not vim.tbl_isempty(opts.difficulty) then
        parts[#parts + 1] = table.concat(opts.difficulty, ",")
    end
    if opts.status and not vim.tbl_isempty(opts.status) then
        parts[#parts + 1] = table.concat(opts.status, ",")
    end

    if vim.tbl_isempty(parts) then
        return base
    end

    return ("%s (%s)"):format(base, table.concat(parts, " · "))
end

---@return lc.Playlist|nil
function Playlist.get()
    if _Lc_state.playlist then
        return _Lc_state.playlist
    end
    if not loaded_from_cache then
        return load_cache()
    end
    return nil
end

---@return boolean
function Playlist.is_active()
    local pl = Playlist.get()
    return pl ~= nil and #pl.questions > 0
end

---@param questions lc.cache.Question[]
---@param opts? lc.Playlist.SetOpts
---@return lc.Playlist|nil
function Playlist.set(questions, opts)
    if not questions or vim.tbl_isempty(questions) then
        return nil
    end

    opts = opts or {}

    local list = {}
    for i, q in ipairs(questions) do
        list[i] = q
    end

    local idx = opts.index or 1
    if opts.title_slug then
        for i, q in ipairs(list) do
            if q.title_slug == opts.title_slug then
                idx = i
                break
            end
        end
    end
    idx = math.max(1, math.min(idx, #list))

    local pl = {
        name = opts.name or t("Playlist"),
        questions = list,
        index = idx,
    }

    loaded_from_cache = true
    _Lc_state.playlist = pl
    save(pl)
    return pl
end

function Playlist.clear()
    _Lc_state.playlist = nil
    loaded_from_cache = true
    delete_cache()
    refresh_open_descriptions()
    log.info(t("Exited playlist mode"))
end

---@param title_slug string
---@return integer|nil
function Playlist.find_index(title_slug)
    local pl = Playlist.get()
    if not pl or not title_slug then
        return nil
    end

    for i, q in ipairs(pl.questions) do
        if q.title_slug == title_slug then
            return i
        end
    end
    return nil
end

---@return integer|nil
function Playlist.current_index()
    local pl = Playlist.get()
    if not pl or vim.tbl_isempty(pl.questions) then
        return nil
    end

    local curr_q = utils.curr_question(true)
    if curr_q and curr_q.q and curr_q.q.title_slug then
        local idx = Playlist.find_index(curr_q.q.title_slug)
        if idx then
            if pl.index ~= idx then
                pl.index = idx
                save(pl)
            end
            return idx
        end
    end

    pl.index = math.max(1, math.min(pl.index or 1, #pl.questions))
    return pl.index
end

---@param pl lc.Playlist
---@return integer
local function count_solved(pl)
    local by_slug = problem_map()
    local solved = 0
    for _, q in ipairs(pl.questions) do
        local fresh = by_slug[q.title_slug] or q
        if fresh.status == "ac" then
            solved = solved + 1
        end
    end
    return solved
end

---@param title_slug string
---@return lc.Playlist.Info|nil
function Playlist.info_for(title_slug)
    local pl = Playlist.get()
    if not pl or vim.tbl_isempty(pl.questions) then
        return nil
    end

    local idx = Playlist.find_index(title_slug)
    if not idx then
        return nil
    end

    return {
        name = pl.name,
        index = idx,
        total = #pl.questions,
        solved = count_solved(pl),
    }
end

function Playlist.status()
    local pl = Playlist.get()
    if not pl or vim.tbl_isempty(pl.questions) then
        return log.warn(t("No active playlist"))
    end

    local idx = Playlist.current_index() or pl.index
    local q = pl.questions[idx]
    local solved = count_solved(pl)
    local title = q and ("%s. %s"):format(q.frontend_id, utils.translate(q.title, q.title_cn)) or ""

    log.info(
        ("[%s %d/%d] %s %d/%d — %s"):format(
            pl.name,
            idx,
            #pl.questions,
            config.icons.status.ac,
            solved,
            #pl.questions,
            title
        )
    )
end

---@param q lc.ui.Question
local function prepare_leave_question(q)
    if q.console then
        pcall(function()
            q.console:hide()
        end)
    end
    if q.info then
        pcall(function()
            q.info:hide()
        end)
    end
    if q.winid and vim.api.nvim_win_is_valid(q.winid) then
        pcall(vim.api.nvim_set_current_win, q.winid)
    end
end

---@param q lc.ui.Question
local function save_question_buffer(q)
    if q.bufnr and vim.api.nvim_buf_is_valid(q.bufnr) and vim.bo[q.bufnr].modified then
        pcall(vim.api.nvim_buf_call, q.bufnr, function()
            pcall(vim.cmd, "silent! update")
        end)
    end
end

---@param idx integer
---@param opts? lc.Playlist.OpenOpts
---@return boolean
function Playlist.open_index(idx, opts)
    local pl = Playlist.get()
    if not pl or vim.tbl_isempty(pl.questions) then
        log.warn(t("No active playlist"))
        return false
    end

    local target = pl.questions[idx]
    if not target then
        return false
    end

    if target.paid_only and not config.auth.is_premium then
        log.warn("Question is for premium users only")
        return false
    end

    opts = opts or {}
    local replace_tab = opts.replace_tab
    if replace_tab == nil then
        replace_tab = config.user.playlist.replace_tab
    end

    local curr_q = utils.curr_question(true)
    if curr_q and curr_q.q and curr_q.q.title_slug == target.title_slug then
        pl.index = idx
        save(pl)
        if curr_q.description and curr_q.description.visible and curr_q.description.refresh then
            curr_q.description:refresh()
        end
        return true
    end

    if curr_q then
        prepare_leave_question(curr_q)
    end

    local prev_index = pl.index
    pl.index = idx

    local Question = require("leetcode-ui.question")
    local mounted = Question(target):mount(function(mounted_q)
        save(pl)

        if replace_tab and curr_q and curr_q ~= mounted_q then
            save_question_buffer(curr_q)
            curr_q:unmount()
        end

        log.info(
            ("[%s %d/%d] %s. %s"):format(
                pl.name,
                idx,
                #pl.questions,
                target.frontend_id,
                utils.translate(target.title, target.title_cn)
            )
        )
    end)

    if not mounted then
        pl.index = prev_index
        return false
    end

    return true
end

---@param delta integer
---@param opts? lc.Playlist.StepOpts
function Playlist.step(delta, opts)
    local pl = Playlist.get()
    if not pl or vim.tbl_isempty(pl.questions) then
        return log.warn(t("No active playlist"))
    end

    opts = opts or {}
    if opts.status and not vim.tbl_isempty(opts.status) then
        sync_statuses(pl)
    end

    local total = #pl.questions
    local start_idx = Playlist.current_index() or 1
    local wrap = config.user.playlist.wrap
    local skip_paid = config.user.playlist.skip_paid ~= false

    local skipped_paid = 0
    local candidate = start_idx

    for _ = 1, total do
        candidate = candidate + delta
        if candidate < 1 or candidate > total then
            if wrap then
                candidate = candidate < 1 and total or 1
            else
                if skipped_paid > 0 or (opts.status and not vim.tbl_isempty(opts.status)) then
                    log.warn(t("No matching question found in playlist"))
                else
                    log.info(
                        ("%s (%s)"):format(
                            delta > 0 and t("Already at the last question")
                                or t("Already at the first question"),
                            pl.name
                        )
                    )
                end
                return
            end
        end

        if candidate == start_idx then
            break
        end

        local q = pl.questions[candidate]
        local paid_blocked = q.paid_only and not config.auth.is_premium
        if paid_blocked and skip_paid then
            skipped_paid = skipped_paid + 1
        elseif
            opts.status
            and not vim.tbl_isempty(opts.status)
            and not vim.tbl_contains(opts.status, q.status)
        then
            -- skip questions not matching requested status filter
        else
            return Playlist.open_index(candidate, { replace_tab = opts.replace_tab })
        end
    end

    log.warn(t("No matching question found in playlist"))
end

---@param opts? lc.Playlist.StepOpts
function Playlist.next(opts)
    return Playlist.step(1, opts)
end

---@param opts? lc.Playlist.StepOpts
function Playlist.prev(opts)
    return Playlist.step(-1, opts)
end

function Playlist.resume()
    local pl = Playlist.get()
    if not pl or vim.tbl_isempty(pl.questions) then
        return log.warn(t("No active playlist"))
    end

    local idx = Playlist.current_index() or pl.index
    return Playlist.open_index(idx)
end

function Playlist.open_picker()
    local pl = Playlist.get()
    if not pl or vim.tbl_isempty(pl.questions) then
        return log.warn(t("No active playlist"))
    end

    sync_statuses(pl)

    local picker = require("leetcode.picker")
    picker.question(pl.questions, {}, {
        name = pl.name,
        replace_tab = config.user.playlist.replace_tab,
    })
end

---Reset internal cache flag (primarily for tests).
function Playlist._reset()
    _Lc_state.playlist = nil
    loaded_from_cache = false
end

return Playlist

local config = require("leetcode.config")
local log = require("leetcode.logger")
local ui_utils = require("leetcode-ui.utils")
local utils = require("leetcode.utils")
local t = require("leetcode.translator")
local Question = require("leetcode-ui.question")
local Picker = require("leetcode.picker")

---@class leet.Picker.Question: leet.Picker
local P = {}

P.width = 100
P.height = 0.6

---@param items lc.cache.Question[]
---@param opts table<string, string[]>
---
---@return lc.cache.Question[]
function P.filter(items, opts)
    if vim.tbl_isempty(opts or {}) then
        return items
    end

    ---@param q lc.cache.Question
    return vim.tbl_filter(function(q)
        local diff_flag = true
        if opts.difficulty and not vim.tbl_contains(opts.difficulty, q.difficulty:lower()) then
            diff_flag = false
        end

        local status_flag = true
        if opts.status and not vim.tbl_contains(opts.status, q.status) then
            status_flag = false
        end

        return diff_flag and status_flag
    end, items)
end

---@param content lc.cache.Question[]
---@param opts table<string, string[]>
---
---@return { entry: any, value: lc.cache.Question }[]
function P.items(content, opts)
    local filtered = P.filter(content, opts)
    return vim.tbl_map(function(item)
        return { entry = P.entry(item), value = item }
    end, filtered)
end

---@param question lc.cache.Question
local function display_user_status(question)
    if question.paid_only then
        return config.auth.is_premium and config.icons.hl.unlock or config.icons.hl.lock
    end

    return config.icons.hl.status[question.status] or { " " }
end

---@param question lc.cache.Question
local function display_difficulty(question)
    local hl = ui_utils.diff_to_hl(question.difficulty)
    return { config.icons.square, hl }
end

---@param question lc.cache.Question
local function display_question(question)
    local index = { question.frontend_id .. ".", "leetcode_normal" }
    local title = { utils.translate(question.title, question.title_cn) }
    local ac_rate = { ("(%.1f%%)"):format(question.ac_rate), "leetcode_ref" }

    return unpack({ index, title, ac_rate })
end

function P.entry(item)
    return {
        display_user_status(item),
        display_difficulty(item),
        display_question(item),
    }
end

---@param item lc.cache.Question
function P.ordinal(item)
    return ("%s. %s %s %s"):format(
        tostring(item.frontend_id),
        item.title,
        item.title_cn,
        item.title_slug
    )
end

---@param ctx? { name?: string, replace_tab?: boolean }
---@return string
function P.title(ctx)
    if ctx and ctx.name and ctx.name ~= "" then
        return ("%s (%s)"):format(t("Select a Question"), ctx.name)
    end
    return t("Select a Question")
end

---@param questions lc.cache.Question[]
---@param ctx? { name?: string, replace_tab?: boolean }
---@return { questions: lc.cache.Question[], name?: string, replace_tab?: boolean }
function P.playlist_ctx(questions, ctx)
    return {
        questions = questions,
        name = ctx and ctx.name or nil,
        replace_tab = ctx and ctx.replace_tab or false,
    }
end

---@param selection lc.cache.Question
---@param close? function
---@param playlist_ctx? { questions?: lc.cache.Question[], name?: string, replace_tab?: boolean }
function P.select(selection, close, playlist_ctx)
    if selection.paid_only and not config.auth.is_premium then
        return log.warn("Question is for premium users only")
    end
    if close then
        close()
    end

    if playlist_ctx and playlist_ctx.questions and not vim.tbl_isempty(playlist_ctx.questions) then
        local playlist = require("leetcode.playlist")
        local pl = playlist.set(playlist_ctx.questions, {
            name = playlist_ctx.name,
            title_slug = selection.title_slug,
        })
        if pl and playlist_ctx.replace_tab then
            return playlist.open_index(pl.index, { replace_tab = true })
        end
    end

    Question(selection):mount()
end

return P

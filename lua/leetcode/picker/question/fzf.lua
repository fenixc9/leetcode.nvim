local fzf = require("fzf-lua")
local problemlist = require("leetcode.cache.problemlist")
local t = require("leetcode.translator")
local question_picker = require("leetcode.picker.question")
local Picker = require("leetcode.picker")

local deli = " "

return function(questions, opts, ctx)
    local items = question_picker.items(questions, opts)
    local playlist_questions = vim.tbl_map(function(item)
        return item.value
    end, items)

    for i, item in ipairs(items) do
        items[i] = Picker.normalize({ item })[1]
            .. deli
            .. Picker.apply_hl(item.value.title_slug, "leetcode_alt")
    end

    fzf.fzf_exec(items, {
        prompt = question_picker.title(ctx) .. "> ",
        winopts = {
            height = question_picker.height,
            width = question_picker.width,
        },
        fzf_opts = {
            ["--delimiter"] = deli,
            ["--nth"] = "3..-3",
        },
        actions = {
            ["default"] = function(selected)
                if not selected or not selected[1] then
                    return
                end
                local slug = Picker.hidden_field(selected[1], deli)
                local question = problemlist.get_by_title_slug(slug)
                question_picker.select(
                    question,
                    nil,
                    question_picker.playlist_ctx(playlist_questions, ctx)
                )
            end,
        },
    })
end

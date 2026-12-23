local cmd = require("leetcode.command")

local Title = require("leetcode-ui.lines.title")
local Button = require("leetcode-ui.lines.button.menu")
local BackButton = require("leetcode-ui.lines.button.menu.back")
local Buttons = require("leetcode-ui.group.buttons.menu")
local Page = require("leetcode-ui.group.page")

local footer = require("leetcode-ui.lines.footer")
local header = require("leetcode-ui.lines.menu-header")

local page = Page()

page:insert(header)

page:insert(Title({ "Menu" }, "Problems"))

local list = Button("List", {
    icon = "",
    sc = "p",
    on_press = cmd.problems,
})

local tags = Button("Tags", {
    icon = "",
    sc = "t",
    on_press = cmd.tags,
})

local random = Button("Random", {
    icon = "",
    sc = "r",
    on_press = cmd.random_question,
})

local daily = Button("Daily", {
    icon = "󰃭",
    sc = "d",
    on_press = cmd.qot,
})

local hot100 = Button("Hot 100", {
    icon = "󱐋",
    sc = "h",
    on_press = cmd.hot100,
})

local company = Button("Company", {
    icon = "",
    sc = "c",
    on_press = cmd.company,
})

local playlist = Button("Playlist", {
    icon = "󰲸",
    sc = "l",
    on_press = cmd.playlist,
})

local back = BackButton("menu")

page:insert(Buttons({
    list,
    tags,
    random,
    daily,
    hot100,
    company,
    playlist,
    back,
}))

page:insert(footer)

return page

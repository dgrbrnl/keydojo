-- The README's demo (assets/demo/demo.tape): Neovim with only keydojo, a
-- throwaway progress file, and :Demo — a text object lesson seen for the
-- first time, then a word move with a hint.
vim.opt.rtp:prepend(vim.fn.getcwd())
vim.g.mapleader = " "
vim.o.termguicolors = true
vim.o.background = "dark"
vim.cmd.colorscheme("default")
vim.o.cmdheight = 0
vim.o.laststatus = 0
vim.o.showmode = false
vim.o.ruler = false
vim.o.shortmess = vim.o.shortmess .. "IF"
vim.g.keydojo_file = vim.fn.tempname()
vim.cmd("runtime plugin/keydojo.lua")
local store = require("keydojo.store")
-- (a calmer clock for the recording)
require("keydojo.engine").time_limit = function()
  return 12
end
-- the word move done before: no "watch first" for it
store.load().intro.words = true
store.record("words.forward", "good", 3, 2)
vim.api.nvim_create_user_command("Demo", function()
  local session = require("keydojo.session")
  local t1, e1 = session.find("objects.ciw")
  local t2, e2 = session.find("words.forward")
  require("keydojo.engine").run({
    items = { { topic = t1, ex = e1 }, { topic = t2, ex = e2, review = true } },
    kind = "topic",
  })
end, {})

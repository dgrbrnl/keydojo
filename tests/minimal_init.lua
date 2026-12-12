-- Neovim with only keydojo: tests/run.sh
vim.opt.rtp:prepend(vim.fn.getcwd())
vim.opt.swapfile = false
vim.o.shada = ""
vim.cmd("runtime plugin/keydojo.lua")

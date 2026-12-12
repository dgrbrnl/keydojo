if vim.g.loaded_keydojo then
  return
end
vim.g.loaded_keydojo = true

vim.api.nvim_create_user_command("KeyDojo", function(o)
  require("keydojo").daily(o.args ~= "" and o.args or nil)
end, {
  nargs = "?",
  desc = "Practise Neovim keys: today's session (5, 10 or 15 minutes)",
  complete = function()
    return { "5", "10", "15" }
  end,
})

vim.api.nvim_create_user_command("KeyDojoPlace", function()
  require("keydojo").placement()
end, { desc = "Placement test: start where you are" })

vim.api.nvim_create_user_command("KeyDojoSprint", function()
  require("keydojo").sprint()
end, { desc = "60 seconds of fresh exercises" })

vim.api.nvim_create_user_command("KeyDojoTopic", function(o)
  require("keydojo").topic(o.args)
end, {
  nargs = "?",
  desc = "Practise one topic",
  complete = function()
    local s = require("keydojo.session")
    return vim.tbl_map(function(t)
      return t.id
    end, vim.list_extend(vim.list_slice(s.topics()), s.plugin_topics()))
  end,
})

vim.api.nvim_create_user_command("KeyDojoReview", function()
  require("keydojo").review()
end, { desc = "Practise everything due for review" })

vim.api.nvim_create_user_command("KeyDojoDrill", function(o)
  require("keydojo").drill(o.args)
end, {
  nargs = "?",
  desc = "More practice: what you know least (code: the code topics)",
  complete = function()
    return { "code", "keys" }
  end,
})

vim.api.nvim_create_user_command("KeyDojoHere", function()
  require("keydojo").here()
end, { desc = "Practise on this file: marked spots and edits around the cursor" })

vim.api.nvim_create_user_command("KeyDojoMaps", function()
  require("keydojo.maps").quiz()
end, { desc = "Quiz on your own leader mappings" })

vim.api.nvim_create_user_command("KeyDojoLab", function()
  require("keydojo.lab").start()
end, { desc = "Windows, files and quickfix, in a real tab" })

vim.api.nvim_create_user_command("KeyDojoMerge", function(o)
  local ok = require("keydojo.store").merge_file(o.args)
  vim.notify(ok and "keydojo: progress merged" or ("keydojo: can't read " .. o.args), vim.log.levels.INFO)
end, { nargs = 1, complete = "file", desc = "Merge another machine's progress file into this one" })

vim.api.nvim_create_user_command("KeyDojoStats", function()
  require("keydojo").stats()
end, { desc = "Your progress" })

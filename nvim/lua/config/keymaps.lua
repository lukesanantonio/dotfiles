-- Keymaps are automatically loaded on the VeryLazy event
-- Default keymaps that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/keymaps.lua
-- Add any additional keymaps here

-- Copy context as JSON (file path + line numbers + text) to system clipboard
local cc = require("copy_context")
vim.keymap.set("n", "<leader>yc", cc.start_operator, { expr = true, desc = "Copy context [motion]" })
vim.keymap.set("n", "<leader>ycc", ":CopyContext<CR>", { desc = "Copy context: current line" })
vim.keymap.set("v", "<leader>yc", ":CopyContext<CR>", { desc = "Copy context: visual selection" })
vim.keymap.set("n", "<leader>yf", cc.copy_filepath, { desc = "Copy relative file path" })

vim.keymap.set("n", "<leader>dd", ':r! date "+\\%Y-\\%m-\\%d" <CR>', { noremap = true })
vim.keymap.set("n", "<leader>dt", ':r! date "+\\%H:\\%M" <CR>', { noremap = true })

vim.keymap.set("n", "<leader>fl", LazyVim.pick("files", { cwd = "~/ledgers/" }), {
  desc = "Find ledger files",
})

-- Background agents: copy context, then launch a session with a prompt
require("agents").setup()
vim.keymap.set("v", "<leader>ak", ":AgentKick<CR>", { desc = "Kick off agent: selection" })
vim.keymap.set("n", "<leader>ak", ":AgentKick<CR>", { desc = "Kick off agent: current line" })
vim.keymap.set("n", "<leader>al", "<cmd>AgentSessions<CR>", { desc = "Agent sessions" })

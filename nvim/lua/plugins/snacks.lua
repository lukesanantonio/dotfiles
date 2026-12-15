return {
  {
    "folke/snacks.nvim",
    opts = {
      picker = {
        sources = {
          explorer = {
            hidden = true,
            ignored = false,
          },
          files = {
            hidden = true,
            ignored = false,
          },
        },
      },
    },
    keys = {
      {
        "<leader>sg",
        LazyVim.pick("live_grep", {
          cwd = LazyVim.root.git(),
          glob = { "*.ts", "*.tsx", "!*.test.ts", "!*.test.tsx", "!*.d.ts", "!generated.types.ts" },
        }),
        desc = "Grep (.ts/.tsx, no tests)",
      },
      { "<leader>sG", LazyVim.pick("live_grep"), desc = "Grep (Root Dir)" },
      {
        "<leader>e",
        function()
          if Snacks.picker.get({ source = "explorer" })[1] == nil then
            Snacks.picker.explorer()
          elseif Snacks.picker.get({ source = "explorer" })[1]:is_focused() == true then
            Snacks.picker.explorer()
          elseif Snacks.picker.get({ source = "explorer" })[1]:is_focused() == false then
            Snacks.picker.get({ source = "explorer" })[1]:focus()
          end
        end,
      },
    },
  },
}

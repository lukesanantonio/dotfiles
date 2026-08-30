return {
  {
    "folke/snacks.nvim",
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
    },
  },
}

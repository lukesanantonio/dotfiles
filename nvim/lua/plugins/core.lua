local symbol_kinds = {
  "Class",
  "Constant",
  "Constructor",
  "Enum",
  "Field",
  "Function",
  "Interface",
  "Method",
  "Module",
  "Namespace",
  "Package",
  "Property",
  "Struct",
  "Trait",
  "Variable",
}
return {
  {
    "LazyVim/LazyVim",
    opts = {
      colorscheme = "catppuccin",
      kind_filter = {
        default = symbol_kinds,
      },
    },
  },
  { "sindrets/diffview.nvim" },
  {
    "f-person/git-blame.nvim",
    lazy = false,
    opts = {
      enabled = true, -- if you want to enable the plugin
      message_template = " <summary> • <date> • <author> • <<sha>>", -- template for the blame message, check the Message template section for more options
      date_format = "%Y-%m-%d %H:%M:%S", -- template for the date, check Date format section for more options
      virtual_text_column = 80, -- virtual text start column, check Start virtual text at column section for more options
    },
  },
  {
    "folke/trouble.nvim",
    opts = {
      modes = {
        symbols = {
          filter = {
            any = {
              kind = symbol_kinds,
            },
          },
        },
      },
    },
  },
  {
    "AntonVanAssche/date-time-inserter.nvim",
    version = "*",
    lazy = false,
    opts = {},
  },
  {
    "neovim/nvim-lspconfig",
    opts = {
      inlay_hints = { enabled = false },
    },
  },
}

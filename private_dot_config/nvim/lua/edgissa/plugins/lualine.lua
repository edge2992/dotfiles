return {
  "nvim-lualine/lualine.nvim",
  dependencies = {
    "nvim-tree/nvim-web-devicons",
  },
  config = function()
    local lualine = require("lualine")
    local lazy_status = require("lazy.status")
    local ime = require("edgissa.core.ime")

    lualine.setup({
      options = {
        icons_enabled = true,
        theme = "auto",
      },
      sections = {
        lualine_x = {
          {
            lazy_status.updates,
            cond = lazy_status.has_updates,
            color = { fg = "#ff9e64" },
          },
        },
        lualine_y = {
          {
            ime.lualine_component,
            color = { fg = "#f38ba8" },
          },
        },
      },
    })
  end,
}

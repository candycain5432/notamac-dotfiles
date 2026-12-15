-- TypeScript/JavaScript syntax highlighting with treesitter.
-- nvim-treesitter is on its "main" branch, which ignores NvChad's
-- ensure_installed and doesn't turn highlighting on by itself, so this does both.
local langs = { "typescript", "tsx", "javascript", "jsdoc", "json" }

return {
  {
    "nvim-treesitter/nvim-treesitter",
    build = ":TSUpdate",
    init = function()
      vim.treesitter.language.register("tsx", "typescriptreact")
      vim.treesitter.language.register("javascript", "javascriptreact")
      vim.treesitter.language.register("json", "jsonc")
      vim.api.nvim_create_autocmd("FileType", {
        pattern = { "typescript", "typescriptreact", "javascript", "javascriptreact", "json", "jsonc" },
        callback = function(args)
          pcall(vim.treesitter.start, args.buf)
        end,
      })
    end,
    config = function(_, opts)
      require("nvim-treesitter").setup { install_dir = vim.fn.stdpath "data" .. "/site" }
      require("nvim-treesitter").install(langs) -- does nothing if already installed
    end,
  },
}

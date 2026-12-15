-- Filetypes Prettier formats every time the file is saved (by you or by autosave).
-- JSON is left out so config files keep their own layout; format those by hand
-- with <leader>fm.
local format_on_save_fts = {
  javascript = true,
  javascriptreact = true,
  typescript = true,
  typescriptreact = true,
}

local options = {
  formatters_by_ft = {
    lua = { "stylua" },
    -- TypeScript/JavaScript: prettierd (uses the project's own Prettier settings)
    javascript = { "prettierd", "prettier", stop_after_first = true },
    javascriptreact = { "prettierd", "prettier", stop_after_first = true },
    typescript = { "prettierd", "prettier", stop_after_first = true },
    typescriptreact = { "prettierd", "prettier", stop_after_first = true },
    json = { "prettierd", "prettier", stop_after_first = true },
    jsonc = { "prettierd", "prettier", stop_after_first = true },
    -- css = { "prettier" },
    -- html = { "prettier" },
  },

  format_on_save = function(bufnr)
    -- autosave after normal-mode edits (dd, p, u, ...) skips formatting; see lua/autosave.lua
    if vim.g.autosave_skip_format or not format_on_save_fts[vim.bo[bufnr].filetype] then
      return
    end
    return { timeout_ms = 1500, lsp_format = "never", quiet = true }
  end,
}

return options

require("nvchad.configs.lspconfig").defaults()

-- vtsls: TypeScript/JavaScript (types, errors, go-to-definition, rename, imports).
-- eslint: lint errors, only in projects that have an ESLint config.
local servers = { "html", "cssls", "vtsls", "eslint" }
vim.lsp.enable(servers)

-- read :h vim.lsp.config for changing options of lsp servers 

-- Autosave. A file is written:
--   * when you leave insert mode (formatted, e.g. by Prettier for TS/JS)
--   * 1 second after a normal-mode edit such as dd, p or u (not formatted, so
--     undoing a format isn't immediately redone)
--   * when you switch to another buffer/window or another app (formatted)
-- It skips special buffers, read-only files, unnamed buffers, and files that
-- changed on disk since you opened them (save those yourself with :w).
-- :AutosaveToggle turns it off/on for this Neovim session.

vim.g.autosave = vim.g.autosave ~= false

local DELAY_MS = 1000
local timer = vim.uv.new_timer()
local group = vim.api.nvim_create_augroup("autosave", { clear = true })

local function stat(name)
  local st = vim.uv.fs_stat(name)
  return st and { st.mtime.sec, st.mtime.nsec } or nil
end

-- remember the file's modification time whenever Neovim reads or writes it
-- (not on FileChangedShellPost: after that warning Neovim still refuses a plain write)
vim.api.nvim_create_autocmd({ "BufReadPost", "BufWritePost" }, {
  group = group,
  callback = function(args)
    vim.b[args.buf].autosave_mtime = stat(vim.api.nvim_buf_get_name(args.buf))
  end,
})

local function can_save(buf)
  if not vim.g.autosave or not vim.api.nvim_buf_is_valid(buf) then
    return false
  end
  local bo = vim.bo[buf]
  if bo.buftype ~= "" or not bo.modified or not bo.modifiable or bo.readonly then
    return false
  end
  local name = vim.api.nvim_buf_get_name(buf)
  if name == "" then
    return false
  end
  local now = stat(name)
  if not now then -- new file: only if its folder exists
    return vim.fn.isdirectory(vim.fn.fnamemodify(name, ":h")) == 1
  end
  local seen = vim.b[buf].autosave_mtime
  if seen and (seen[1] ~= now[1] or seen[2] ~= now[2]) then
    return false -- changed on disk by something else
  end
  return vim.fn.filewritable(name) == 1
end

local function save(buf, format)
  timer:stop()
  if not can_save(buf) then
    return
  end
  vim.g.autosave_skip_format = not format
  vim.api.nvim_buf_call(buf, function()
    pcall(vim.cmd, "silent lockmarks update")
  end)
  vim.g.autosave_skip_format = false
end

vim.api.nvim_create_autocmd("InsertLeave", {
  group = group,
  nested = true, -- so the write runs save hooks (Prettier, gitsigns, LSP)
  callback = function(args)
    save(args.buf, true)
  end,
})

vim.api.nvim_create_autocmd({ "BufLeave", "FocusLost" }, {
  group = group,
  nested = true, -- so the write runs save hooks (Prettier, gitsigns, LSP)
  callback = function(args)
    save(args.buf, true)
  end,
})

vim.api.nvim_create_autocmd("TextChanged", {
  group = group,
  callback = function(args)
    local buf = args.buf
    timer:stop()
    timer:start(
      DELAY_MS,
      0,
      vim.schedule_wrap(function()
        -- typing again in the meantime: leaving insert mode will save
        local mode = vim.api.nvim_get_mode().mode
        if mode:match "^[iR]" then
          return
        end
        save(buf, false)
      end)
    )
  end,
})

vim.api.nvim_create_user_command("AutosaveToggle", function()
  vim.g.autosave = not vim.g.autosave
  vim.notify("Autosave " .. (vim.g.autosave and "on" or "off"))
end, { desc = "Turn autosave on or off" })

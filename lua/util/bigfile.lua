-- Shared "is this buffer too big for expensive features?" check, used to skip
-- treesitter (and therefore treesitter text objects) on huge files.
local M = {}

M.max_bytes = 256 * 1024
M.max_lines = 10000

function M.is_big(buf)
  buf = buf or 0
  if vim.b[buf].bigfile ~= nil then
    return vim.b[buf].bigfile
  end
  local name = vim.api.nvim_buf_get_name(buf)
  local size = name ~= '' and vim.fn.getfsize(name) or -1
  local big = size > M.max_bytes or vim.api.nvim_buf_line_count(buf) > M.max_lines
  vim.b[buf].bigfile = big
  return big
end

return M

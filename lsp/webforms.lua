-- webforms-tools ASPX language server (`webforms lsp`, ~/projects/webforms-tools).
-- Definition/references from .aspx/.ascx/.master markup into the code-behind,
-- designer, master pages and user controls. Attached to VB buffers too so the
-- server sees unsaved code-behind edits; it only answers requests for markup.
-- Enabled from lua/config/lsp.lua when `webforms` is on PATH (Windows).
return {
  cmd = { 'webforms', 'lsp' },
  filetypes = { 'aspx', 'vbnet' },
  root_dir = function(bufnr, on_dir)
    on_dir(vim.fs.root(bufnr, function(name)
      return name:match('%.vbproj$') ~= nil
    end) or vim.fs.root(bufnr, { 'web.config', '.git' }))
  end,
}

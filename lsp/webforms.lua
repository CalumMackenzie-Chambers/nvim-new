-- webforms-tools ASPX language server (`webforms lsp`, ~/projects/webforms-tools).
-- Markup (.aspx/.ascx/.master): completion, definition/references into the
-- code-behind, designer and controls, diagnostics, "Generate designer" (gra).
-- VB buffers: formatting (lua/plugins/conform.lua), and the server sees
-- unsaved code-behind edits for the page's diagnostics.
-- Enabled from lua/config/lsp.lua when `webforms` is on PATH (Windows).
return {
  cmd = { 'webforms', 'lsp' },
  -- Regenerate Foo.aspx.designer.vb on every save of the markup, as Visual
  -- Studio does (lua/util/webforms.lua covers code-behind saves).
  init_options = { generateDesignerOnSave = true },
  filetypes = { 'aspx', 'vbnet' },
  root_dir = function(bufnr, on_dir)
    on_dir(vim.fs.root(bufnr, function(name)
      return name:match('%.vbproj$') ~= nil
    end) or vim.fs.root(bufnr, { 'web.config', '.git' }))
  end,
}

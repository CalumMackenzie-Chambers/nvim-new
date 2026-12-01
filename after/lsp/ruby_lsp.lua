-- RubyInstaller installs gem executables as .bat shims (ruby-lsp.bat), and Neovim
-- can't spawn a .bat by its bare name on Windows (ENOENT), so name it explicitly.
if vim.fn.has('win32') == 1 then
  return { cmd = { 'ruby-lsp.bat' } }
end
return {}

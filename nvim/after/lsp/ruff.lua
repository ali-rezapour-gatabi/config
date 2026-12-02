---@type vim.lsp.Config
return {
	on_attach = function(client)
		-- Pyright already provides hover; keep Ruff for diagnostics/code actions only.
		client.server_capabilities.hoverProvider = false
	end,
}

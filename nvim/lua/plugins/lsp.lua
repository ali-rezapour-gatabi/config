require("mason").setup()
require("mason-tool-installer").setup({
	ensure_installed = {
		"tree-sitter-cli",
		"lua-language-server",
		"prettier",
		"prettierd",
		"selene",
		"shellcheck",
		"shfmt",
		"stylua",
		"eslint-lsp",
		"oxlint",
		"oxfmt",
		"biome",
		"tailwindcss-language-server",
		"vtsls",
		"pyright",
		"ruff",
		"black",
		"rust-analyzer",
		"jdtls",
	},
	auto_update = false,
	run_on_start = true,
})

local capabilities = {
	workspace = {
		fileOperations = {
			didRename = true,
			willRename = true,
		},
	},
}
vim.lsp.config("*", {
	capabilities = require("blink.cmp").get_lsp_capabilities(capabilities),
})

-- Same as old LazyVim tailwind extra: don't attach in markdown/mdx.
local tailwind = vim.lsp.config["tailwindcss"]
if tailwind and tailwind.filetypes then
	local excluded = { markdown = true, mdx = true }
	vim.lsp.config("tailwindcss", {
		filetypes = vim.tbl_filter(function(ft)
			return not excluded[ft]
		end, tailwind.filetypes),
	})
end

vim.lsp.enable({
	-- Web / JS / TS / Tailwind / Biome
	"eslint",
	"oxlint",
	"biome",
	"cssls",
	"vtsls",
	"tailwindcss",
	-- Python
	"pyright",
	"ruff",
	-- Misc
	"lua_ls",
	"glsl_analyzer",
	"rust_analyzer",
})

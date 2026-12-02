-- Completion
---@module 'blink.cmp'
---@type blink.cmp.Config
require("blink.cmp").setup({
	snippets = {
		preset = "default",
	},
	completion = {
		accept = {
			-- experimental auto-brackets support
			auto_brackets = {
				enabled = true,
			},
		},
		menu = {
			border = "none",
			draw = {
				treesitter = { "lsp" },
			},
		},
		documentation = {
			auto_show = true,
			auto_show_delay_ms = 200,
		},
		ghost_text = {
			-- TODO: Specify AI completion
			enabled = vim.g.ai_cmp,
		},
	},

	-- sources = {
	--   -- adding any nvim-cmp sources here will enable them
	--   -- with blink.compat
	--   compat = {},
	--   default = { "lsp", "path", "snippets", "buffer" },
	-- },

	cmdline = {
		enabled = true,
		keymap = {
			preset = "cmdline",
			["<Right>"] = false,
			["<Left>"] = false,
		},
		completion = {
			list = { selection = { preselect = false } },
			menu = {
				auto_show = function(ctx)
					return vim.fn.getcmdtype() == ":"
				end,
			},
			ghost_text = { enabled = true },
		},
	},

	keymap = {
		preset = "enter",
		["c-y"] = { "select_and_accept" },
	},

	appearance = {
		kind_icons = Alirg.icons.kinds,
	},
})

require("mini.pairs").setup({
	modes = { insert = true, command = true, terminal = false },
})

require("mini.diff").setup({
	view = {
		-- show whole reference part above whole buffer part, as in `git diff`
		overlay_style = "hunk",
	},
	mappings = {
		-- same keymaps as codediff.nvim
		goto_next = "]c",
		goto_prev = "[c",
	},
})
-- Comments
require("todo-comments").setup()

-- Git integration
require("gitsigns").setup()
require("gitlinker").setup()

-- Formatting
-- biome first (only when the project has a biome config), then oxfmt/prettier.
-- Markdown/YAML/HTML are not supported by biome, so they skip straight to oxfmt/prettier.
local biomeFormatter = { "biome-check", "oxfmt", "prettierd", "prettier", stop_after_first = true }
local webFormatter = { "oxfmt", "prettierd", "prettier", stop_after_first = true }
require("conform").setup({
	default_format_opts = {
		timeout_ms = 3000,
		async = false,
		quiet = false,
		lsp_format = "fallback",
	},
	formatters_by_ft = {
		javascript = biomeFormatter,
		typescript = biomeFormatter,
		javascriptreact = biomeFormatter,
		typescriptreact = biomeFormatter,
		json = biomeFormatter,
		jsonc = biomeFormatter,
		css = biomeFormatter,
		scss = biomeFormatter,
		astro = biomeFormatter,
		svelte = biomeFormatter,
		graphql = biomeFormatter,
		html = webFormatter,
		less = webFormatter,
		markdown = webFormatter,
		yaml = webFormatter,
		["markdown.mdx"] = webFormatter,
		python = { "black" },
		lua = { "stylua" },
		sh = { "shfmt" },
		fish = { "fish_indent" },
	},
	formatters = {
		-- Treat biome as available only when the project has a biome config
		-- (biome.json / biome.jsonc / .biome.json / .biome.jsonc).
		["biome-check"] = {
			require_cwd = true,
		},
		oxfmt = {
			-- Treat oxfmt as available only when the project has an oxfmt config
			-- (.oxfmtrc.json / .oxfmtrc.jsonc). Without it, oxfmt is skipped and the
			-- formatter list falls back to prettier.
			require_cwd = true,
		},
	},
	format_on_save = function(bufnr)
		if vim.b[bufnr].disable_autoformat then
			return
		end
		-- Java is formatted on demand only (<C-A-l>).
		if vim.bo[bufnr].filetype == "java" then
			return
		end
		return {
			timeout_ms = 500,
			lsp_fallback = true,
		}
	end,
})

-- Colors
vim.lsp.document_color.enable(false)
require("nvim-highlight-colors").setup({
	render = "background",
	enable_hex = true,
	enable_short_hex = true,
	enable_rgb = true,
	enable_hsl = true,
	enable_hsl_without_function = true,
	enable_ansi = true,
	enable_var_usage = true,
	enable_tailwind = false,
})

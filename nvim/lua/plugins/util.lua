require("supermaven-nvim").setup({
	keymaps = {
		accept_suggestion = "<C-l>",
		accept_word = "<M-l>",
		clear_suggestion = "<C-]>",
	},
	ignore_filetypes = {
		"TelescopePrompt",
		"oil",
	},
	color = {
		suggestion_color = "#6c6c6c",
		cterm = 244,
	},
	log_level = "info",
})

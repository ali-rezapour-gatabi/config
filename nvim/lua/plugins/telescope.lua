local telescope = require("telescope")
local actions = require("telescope.actions")
local action_state = require("telescope.actions.state")
local fb_actions = require("telescope").extensions.file_browser.actions

-- Open selections in a new tab instead of replacing the current buffer.
-- Non-file pickers (commands, keymaps, ...) keep their default behavior.
local function select_in_tab(prompt_bufnr)
	local entry = action_state.get_selected_entry()
	if entry and (entry.path or entry.filename or entry.bufnr) then
		actions.select_tab(prompt_bufnr)
	else
		actions.select_default(prompt_bufnr)
	end
end

telescope.setup({
	defaults = {
		wrap_results = true,
		layout_strategy = "horizontal",
		layout_config = {
			prompt_position = "top",
		},
		sorting_strategy = "ascending",
		winblend = 0,
		mappings = {
			i = {
				["<CR>"] = select_in_tab,
			},
			n = {
				["<CR>"] = select_in_tab,
			},
		},
	},
	pickers = {
		diagnostics = {
			theme = "ivy",
			initial_mode = "normal",
			layout_config = {
				preview_cutoff = 9999,
			},
		},
	},
	extensions = {
		file_browser = {
			theme = "dropdown",
			hijack_netrw = true,
			mappings = {
				-- Directories still descend (telescope-file-browser maps select on
				-- dirs to open_dir); files open in a new tab.
				["i"] = {
					["<CR>"] = actions.select_tab,
				},
				["n"] = {
					["<CR>"] = actions.select_tab,
					["N"] = fb_actions.create,
					["h"] = fb_actions.goto_parent_dir,
					["/"] = function()
						vim.cmd("startinsert")
					end,
					["<C-u>"] = function(prompt_bufnr)
						for _ = 1, 10 do
							actions.move_selection_previous(prompt_bufnr)
						end
					end,
					["<C-d>"] = function(prompt_bufnr)
						for _ = 1, 10 do
							actions.move_selection_next(prompt_bufnr)
						end
					end,
					["<PageUp>"] = actions.preview_scrolling_up,
					["<PageDown>"] = actions.preview_scrolling_down,
				},
			},
		},
	},
})

telescope.load_extension("file_browser")

-- fzf-native is optional; fall back to the Lua sorter if the build failed
pcall(telescope.load_extension, "fzf")

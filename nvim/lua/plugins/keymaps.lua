local keymap = vim.keymap

local map = function(keymaps)
	for _, keymap_entry in ipairs(keymaps) do
		local lhs = keymap_entry[1]
		local rhs = keymap_entry[2]
		local mode = keymap_entry.mode or "n"
		local opts = {
			desc = keymap_entry.desc,
			silent = keymap_entry.silent ~= false,
			noremap = keymap_entry.noremap ~= false,
			expr = keymap_entry.expr,
			nowait = keymap_entry.nowait,
			buffer = keymap_entry.buffer,
		}
		keymap.set(mode, lhs, rhs, opts)
	end
end

-- Telescope helpers
local function pick(builtin, picker_opts)
	require("telescope.builtin")[builtin](picker_opts)
end

local function pick_file_browser()
	require("telescope").extensions.file_browser.file_browser({
		path = "%:p:h",
		cwd = vim.fn.expand("%:p:h"),
		respect_gitignore = true,
		hidden = true,
		grouped = true,
		initial_mode = "normal",
		layout_config = { height = 50, width = 100 },
	})
end

-- Telescope pickers
map({
	{ "ff", function() pick("find_files") end, desc = "Find files by name" },
	{ "fs", function() pick("live_grep") end, desc = "Live grep" },
	{ "fb", function() pick("oldfiles") end, desc = "Recently opened files" },
	{ "nn", pick_file_browser, desc = "File browser (current buffer dir)" },
	{ ";f", function() pick("find_files") end, desc = "Find files" },
	{ ";r", function() pick("live_grep") end, desc = "Live grep" },
	{ ";;", function() pick("resume") end, desc = "Resume picker" },
	{ "\\\\", function() require("utils.tabs").pick() end, desc = "List tabs" },
	{ ";e", function() pick("diagnostics") end, desc = "Diagnostics" },
	{ ";c", function() pick("lsp_incoming_calls") end, desc = "LSP incoming calls" },
	{ ";h", function() pick("git_status") end, desc = "Git status" },
})

-- LSP
local Snacks = require("snacks")
map({
	{
		"gI",
		function()
			local clients = vim.lsp.get_clients({ bufnr = 0, name = "vtsls" })
			if #clients > 0 then
				local params = vim.lsp.util.make_position_params(0, "utf-16")
				clients[1]:request("workspace/executeCommand", {
					command = "typescript.goToSourceDefinition",
					arguments = { params.textDocument.uri, params.position },
				}, function(err, result)
					if err then
						vim.notify("goToSourceDefinition: " .. err.message, vim.log.levels.ERROR)
						return
					end
					if result and #result > 0 then
						require("utils.tabs").open_location(result[1], "utf-16")
					else
						vim.notify("No source definition found", vim.log.levels.INFO)
					end
				end, 0)
			else
				vim.lsp.buf.implementation()
			end
		end,
		desc = "Goto Source Definition / Implementation",
	},
	{ "gd", function() pick("lsp_definitions", { jump_type = "tab" }) end, desc = "LSP Goto Definition" },
	{
		"gD",
		function()
			vim.lsp.buf.declaration(nil, {
				on_list = function(list)
					local items = list.items or {}
					if #items == 0 then
						vim.notify("No declaration found", vim.log.levels.INFO)
						return
					end
					require("utils.tabs").open_location(items[1], "utf-16")
				end,
			})
		end,
		desc = "Goto Declaration",
	},
	{ "gy", function() pick("lsp_type_definitions", { jump_type = "tab" }) end, desc = "LSP Goto T[y]pe Definition" },
	{ "gr", function() pick("lsp_references", { jump_type = "tab" }) end, desc = "LSP References" },
	{ "K", vim.lsp.buf.hover, desc = "Hover" },
	{ "gK", vim.lsp.buf.signature_help, desc = "Signature Help" },
	{
		"<c-k>",
		vim.lsp.buf.signature_help,
		desc = "Signature Help",
		mode = "i",
	},
	{
		"<c-j>",
		function()
			vim.diagnostic.jump({ count = 1, float = true })
		end,
		desc = "Jump to next diagnostic",
		mode = "n",
	},
	{
		"<c-k>",
		function()
			vim.diagnostic.jump({ count = -1, float = true })
		end,
		desc = "Jump to previous diagnostic",
		mode = "n",
	},
	{
		"<leader>ca",
		vim.lsp.buf.code_action,
		desc = "Code Action",
		mode = { "n", "x" },
	},
	{ "<leader>cr", vim.lsp.buf.rename, desc = "Rename" },
	{ "<leader>cl", "<cmd>checkhealth lsp<cr>", desc = "Lsp Info" },
	{ "<leader>cL", "<cmd>LspRestart<cr>", desc = "Restart LSP" },
	{
		"<leader>ci",
		function()
			local clients = vim.lsp.get_clients({ bufnr = 0, method = "textDocument/implementation" })
			if #clients == 0 then
				vim.notify("No LSP implementation support in this buffer", vim.log.levels.WARN)
				return
			end
			pick("lsp_implementations", { jump_type = "tab" })
		end,
		desc = "Goto Implementation",
	},
	{
		"<C-n>",
		function()
			local clients = vim.lsp.get_clients({ bufnr = 0, method = "textDocument/definition" })
			if #clients == 0 then
				vim.cmd("normal! j")
				return
			end

			local encoding = clients[1].offset_encoding
			vim.lsp.buf.definition({
				on_list = function(list)
					local items = list.items or {}
					if #items == 0 then
						vim.cmd("normal! j")
					elseif #items == 1 then
						require("utils.tabs").open_location_tab(items[1].user_data, encoding)
					else
						require("utils.tabs").pick_locations(items, encoding, "LSP Definitions", { in_tab = true })
					end
				end,
			})
		end,
		desc = "Goto Definition",
	},
	{
		"<C-m>",
		function()
			local clients = vim.lsp.get_clients({ bufnr = 0, method = "textDocument/references" })
			if #clients == 0 then
				vim.cmd("normal! +")
				return
			end

			local encoding = clients[1].offset_encoding

			local function show_list(items)
				local pickers = require("telescope.pickers")
				local finders = require("telescope.finders")
				local conf = require("telescope.config").values
				local make_entry = require("telescope.make_entry")

				pickers.new({}, {
					prompt_title = "LSP References",
					finder = finders.new_table({
						results = items,
						entry_maker = make_entry.gen_from_quickfix({}),
					}),
					previewer = conf.qflist_previewer({}),
					sorter = conf.generic_sorter({}),
					push_cursor_on_edit = true,
					push_tagstack_on_edit = true,
				}):find()
			end

			vim.lsp.buf.references({ includeDeclaration = false }, {
				on_list = function(list)
					local items = list.items
					if #items == 1 then
						require("utils.tabs").open_location(items[1].user_data, encoding)
					else
						show_list(items)
					end
				end,
			})
		end,
		desc = "Find references",
	},
	{
		"<leader>f",
		function()
			require("utils.editor").format_manual()
		end,
		desc = "Format code",
		mode = { "n", "x" },
	},
	{
		"<C-A-l>",
		function()
			require("utils.editor").format_manual()
		end,
		desc = "Format manually",
		mode = { "n", "v" },
	},
	{
		"<C-M-l>",
		function()
			require("utils.editor").format_manual()
		end,
		desc = "Format manually",
		mode = { "n", "v" },
	},
})

-- Lazygit
map({
	{
		"gl",
		function()
			require("utils.lazygit").open()
		end,
		desc = "Open Lazygit",
	},
	{
		";g",
		function()
			require("utils.lazygit").open()
		end,
		desc = "Lazygit",
	},
})

-- Snacks
map({
	{ "<leader>cR", Snacks.rename.rename_file, desc = "Rename File" },
	{
		"]]",
		function()
			Snacks.words.jump(vim.v.count1)
		end,
		desc = "Next Reference",
		mode = { "n", "t" },
	},
	{
		"[[",
		function()
			Snacks.words.jump(-vim.v.count1)
		end,
		desc = "Prev Reference",
		mode = { "n", "t" },
	},
})

-- Gitsigns
map({
	{
		"<leader>gb",
		function()
			require("gitsigns").blame_line()
		end,
		desc = "Blame current line",
	},
	{
		"<leader>gB",
		function()
			require("gitsigns").blame()
		end,
		desc = "Blame buffer",
	},
	{
		"<leader>go",
		function()
			local async = require("gitsigns.async")
			local cache = require("gitsigns.cache").cache

			async.run(function()
				local bufnr = vim.api.nvim_get_current_buf()
				local lnum = vim.api.nvim_win_get_cursor(0)[1]
				local bcache = cache[bufnr]
				if not bcache then
					return
				end

				bcache:get_blame(lnum)
				local blame = bcache.blame
				if not blame or not blame.entries or not blame.entries[lnum] then
					return
				end

				local info = blame.entries[lnum]
				local sha = info.commit.sha

				-- Check if uncommitted (sha is all zeros)
				if tonumber("0x" .. sha:sub(1, 8)) == 0 then
					vim.notify("Line not committed yet", vim.log.levels.WARN)
					return
				end

				vim.cmd.tabnew()
				require("gitsigns.actions.diffthis").show(bufnr, sha, info.filename)
				async.schedule()
				pcall(vim.api.nvim_win_set_cursor, 0, { info.orig_lnum or lnum, 0 })
			end)
		end,
		desc = "Open file from blamed commit",
	},
	{
		"<leader>gs",
		function()
			local gs = require("gitsigns")
			if #(gs.get_hunks() or {}) > 0 then
				gs.stage_buffer()
			else
				gs.reset_buffer_index()
			end
		end,
		desc = "Toggle stage buffer",
	},
	{
		"<leader>gh",
		function()
			require("gitsigns").stage_hunk()
		end,
		desc = "Toggle stage hunk",
	},
})

-- MiniDiff
map({
	{
		"<leader>gd",
		function()
			local MiniDiff = require("mini.diff")
			MiniDiff.toggle_overlay()
		end,
		desc = "Toggle MiniDiff overlay",
	},
})

-- CodeDiff
map({
	{ "<leader>dv", "<cmd>CodeDiff<cr>", desc = "Toggle CodeDiff" },
	-- File history
	{ "<leader>dh", "<cmd>CodeDiff history %<cr>", desc = "File history (current file)" },
	{ "<leader>dH", "<cmd>CodeDiff history<cr>", desc = "File history (repo)" },
})

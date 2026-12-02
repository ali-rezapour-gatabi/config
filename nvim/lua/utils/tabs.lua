---@class utils.tabs
local M = {}

--- Close the current tab. Falls back to closing the buffer when it is the last tab.
function M.close()
	if vim.fn.tabpagenr("$") > 1 then
		local ok = pcall(vim.cmd, "tabclose")
		if not ok then
			vim.notify("Tab has unsaved changes", vim.log.levels.WARN)
		end
		return
	end

	if vim.bo.modified then
		vim.notify("Buffer has unsaved changes", vim.log.levels.WARN)
		return
	end

	local ok = pcall(vim.cmd, "bdelete")
	if not ok then
		vim.notify("Could not close the last buffer", vim.log.levels.WARN)
	end
end

--- Close every tab except the current one.
function M.close_others()
	local ok = pcall(vim.cmd, "tabonly")
	if not ok then
		vim.notify("Could not close other tabs (unsaved changes)", vim.log.levels.WARN)
	end
end

--- Telescope picker that lists tabs instead of buffers.
function M.pick()
	local pickers = require("telescope.pickers")
	local finders = require("telescope.finders")
	local conf = require("telescope.config").values
	local actions = require("telescope.actions")
	local action_state = require("telescope.actions.state")

	local current = vim.api.nvim_get_current_tabpage()
	local results = {}

	for _, tab in ipairs(vim.api.nvim_list_tabpages()) do
		local nr = vim.api.nvim_tabpage_get_number(tab)
		local win = vim.api.nvim_tabpage_get_win(tab)
		local buf = vim.api.nvim_win_get_buf(win)
		local name = vim.api.nvim_buf_get_name(buf)
		local display = name ~= "" and vim.fn.fnamemodify(name, ":~:.") or "[No Name]"
		if vim.bo[buf].modified then
			display = display .. " [+]"
		end
		results[#results + 1] = {
			tab = tab,
			nr = nr,
			buf = buf,
			display = string.format("%s%d: %s", tab == current and "* " or "  ", nr, display),
		}
	end

	table.sort(results, function(a, b)
		return a.nr < b.nr
	end)

	pickers.new({}, {
		prompt_title = "Tabs",
		finder = finders.new_table({
			results = results,
			entry_maker = function(entry)
				return {
					value = entry,
					display = entry.display,
					ordinal = entry.display,
				}
			end,
		}),
		sorter = conf.generic_sorter({}),
		previewer = false,
		attach_mappings = function(prompt_bufnr, map)
			local function select()
				local selection = action_state.get_selected_entry()
				actions.close(prompt_bufnr)
				if selection then
					vim.api.nvim_set_current_tabpage(selection.value.tab)
				end
			end
			map("i", "<CR>", select)
			map("n", "<CR>", select)
			return true
		end,
	}):find()
end

--- Jump to an LSP location without opening a new tab.
--- If the file is already visible (even in another tab) its window is reused,
--- otherwise the file is opened in the current window.
---@param loc table LSP Location or LocationLink
---@param encoding? string offset encoding (default: "utf-16")
function M.open_location(loc, encoding)
	local uri = loc and (loc.uri or loc.targetUri)
	if not uri then
		return
	end

	vim.lsp.util.show_document(loc, encoding or "utf-16", { focus = true, reuse_win = true })
	vim.cmd("normal! zz")
end

--- Return the tabpage that currently shows `bufnr`, if any.
---@param bufnr integer
---@return integer|nil
function M.find_tab_by_buf(bufnr)
	for _, tab in ipairs(vim.api.nvim_list_tabpages()) do
		for _, win in ipairs(vim.api.nvim_tabpage_list_wins(tab)) do
			if vim.api.nvim_win_get_buf(win) == bufnr then
				return tab
			end
		end
	end
end

--- Jump to an LSP location in a dedicated tab.
--- If a tab already shows the target buffer, that tab is focused instead of
--- creating a new one.
---@param loc table LSP Location or LocationLink
---@param encoding? string offset encoding (default: "utf-16")
function M.open_location_tab(loc, encoding)
	local uri = loc and (loc.uri or loc.targetUri)
	if not uri then
		return
	end

	local buf = vim.uri_to_bufnr(uri)
	vim.fn.bufload(buf)

	local existing = M.find_tab_by_buf(buf)
	if existing then
		vim.api.nvim_set_current_tabpage(existing)
	else
		vim.cmd("tab sbuffer " .. buf)
	end

	vim.lsp.util.show_document(loc, encoding or "utf-16", { focus = true, reuse_win = true })
	vim.cmd("normal! zz")
end


--- Show several LSP locations in a picker and jump to the chosen one.
---@param items vim.quickfix.entry[] items produced by vim.lsp.util.locations_to_items
---@param encoding? string offset encoding (default: "utf-16")
---@param title? string picker title
---@param opts? { in_tab?: boolean } open the selection in a dedicated tab
function M.pick_locations(items, encoding, title, opts)
	local pickers = require("telescope.pickers")
	local finders = require("telescope.finders")
	local conf = require("telescope.config").values
	local make_entry = require("telescope.make_entry")
	local actions = require("telescope.actions")
	local action_state = require("telescope.actions.state")

	local open = (opts and opts.in_tab) and M.open_location_tab or M.open_location

	pickers.new({}, {
		prompt_title = title or "LSP Locations",
		finder = finders.new_table({
			results = items,
			entry_maker = make_entry.gen_from_quickfix({}),
		}),
		previewer = conf.qflist_previewer({}),
		sorter = conf.generic_sorter({}),
		attach_mappings = function(prompt_bufnr, map)
			local function select()
				local selection = action_state.get_selected_entry()
				actions.close(prompt_bufnr)
				if not selection then
					return
				end
				local item = selection.value
				open(item.user_data or item, encoding)
			end
			map("i", "<CR>", select)
			map("n", "<CR>", select)
			return true
		end,
	}):find()
end

return M

--- Java / eclipse.jdt.ls integration.
---
--- The language server is started with `nvim-jdtls` so that Java specific
--- code actions (generate constructors, getters/setters, toString, extract,
--- organize imports, ...) work. Debugging is intentionally not configured.
local M = {}

local group = vim.api.nvim_create_augroup("AlirgJava", { clear = true })

---@param bufnr integer
---@return string
local function project_root(bufnr)
	local build = vim.fs.root(bufnr, {
		"mvnw",
		"gradlew",
		"settings.gradle",
		"settings.gradle.kts",
		"pom.xml",
		"build.gradle",
		"build.gradle.kts",
		"build.xml",
		".project",
		".classpath",
	})
	if build then
		return build
	end

	local git = vim.fs.root(bufnr, { ".git" })
	if git then
		return git
	end

	local name = vim.api.nvim_buf_get_name(bufnr)
	if name ~= "" then
		return vim.fs.dirname(name)
	end

	return vim.fn.getcwd()
end

---@param root string
---@return string
local function workspace_dir(root)
	local name = vim.fn.fnamemodify(root, ":p:h:t")
	if name == "" then
		name = "workspace"
	end
	-- Different projects can share a directory name, so keep a stable hash of
	-- the full path to give each project its own jdtls data directory.
	local hash = vim.fn.sha256(vim.fs.normalize(root)):sub(1, 12)
	return vim.fs.joinpath(vim.fn.stdpath("cache"), "jdtls", name .. "-" .. hash)
end

--- Settings that make jdtls behave like a full Java IDE and support projects
--- targeting any Java version (8 through the newest JDK).
---@param root string
---@return table
local function jdtls_settings(root)
	local runtimes = require("utils.java").runtimes(root)

	return {
		java = {
			configuration = {
				runtimes = runtimes,
				updateBuildConfiguration = "automatic",
			},
			import = {
				maven = { enabled = true },
				gradle = {
					enabled = true,
					wrapper = { enabled = true },
					annotationProcessing = { enabled = true },
				},
				exclusions = { "**/node_modules/**", "**/.git/**" },
			},
			autobuild = { enabled = true },
			maxConcurrentBuilds = 1,
			-- Formatting is manual only (<C-A-l>): never format while typing and
			-- never organize imports on save.
			format = { enabled = true, onType = { enabled = false } },
			saveActions = { organizeImports = false },
			signatureHelp = { enabled = true },
			selectionRange = { enabled = true },
			completion = {
				enabled = true,
				guessMethodArguments = true,
				postfix = { enabled = true },
				importOrder = { "java", "javax", "org", "com" },
				filteredTypes = { "com.sun.*", "java.awt.*", "sun.*", "jdk.*" },
				favoriteStaticMembers = {
					"org.junit.jupiter.api.Assertions.*",
					"org.junit.jupiter.api.Assumptions.*",
					"org.junit.Assert.*",
					"org.mockito.Mockito.*",
					"org.mockito.ArgumentMatchers.*",
					"org.assertj.core.api.Assertions.*",
					"org.hamcrest.MatcherAssert.*",
					"org.hamcrest.Matchers.*",
				},
			},
			referencesCodeLens = { enabled = true },
			implementationsCodeLens = { enabled = true },
			inlayHints = {
				parameterNames = { enabled = "literals" },
			},
			sources = {
				organizeImports = {
					starThreshold = 99,
					staticStarThreshold = 99,
				},
			},
			codeGeneration = {
				generateComments = false,
				useBlocks = false,
				insertOnNewLine = true,
				hashCodeEquals = { useJava7Objects = true },
			},
			errors = {
				incompleteClasspath = { severity = "warning" },
			},
			project = {
				resourceFilters = { "**/node_modules", "**/.git" },
			},
			trace = { server = "off" },
		},
	}
end

---@param _ vim.lsp.Client
---@param bufnr integer
local function on_attach(_, bufnr)
	local function map(lhs, rhs, desc, mode)
		vim.keymap.set(mode or "n", lhs, rhs, {
			buffer = bufnr,
			desc = desc,
			silent = true,
		})
	end

	map("<leader>co", function()
		require("jdtls").organize_imports()
	end, "Java: organize imports")

	map("<leader>cg", function()
		vim.lsp.buf.code_action({ context = { only = { "source" } } })
	end, "Java: generate / source actions")

	map("<leader>ce", function()
		vim.lsp.buf.code_action({ context = { only = { "refactor.extract" } } })
	end, "Java: extract")

	map("<leader>cC", function()
		require("jdtls").compile("full")
	end, "Java: compile workspace")

	map("<leader>cU", function()
		require("jdtls").update_project_config()
	end, "Java: update project configuration")

	map("<leader>cS", function()
		require("jdtls").extended_symbols()
	end, "Java: symbols (including inherited)")

	map("<leader>cs", function()
		require("jdtls").super_implementation()
	end, "Java: super implementation")

	map("<leader>ch", function()
		if vim.lsp.inlay_hint then
			local enabled = vim.lsp.inlay_hint.is_enabled({ bufnr = bufnr })
			vim.lsp.inlay_hint.enable(not enabled, { bufnr = bufnr })
		end
	end, "Java: toggle inlay hints")

	if vim.lsp.inlay_hint then
		vim.lsp.inlay_hint.enable(true, { bufnr = bufnr })
	end
end

---@param bufnr integer
local function start(bufnr)
	if vim.fn.executable("jdtls") == 0 then
		vim.notify("jdtls is not installed. Run :MasonInstall jdtls", vim.log.levels.WARN)
		return
	end

	local ok, jdtls = pcall(require, "jdtls")
	if not ok then
		vim.notify("nvim-jdtls is not available", vim.log.levels.WARN)
		return
	end

	local java = require("utils.java")
	local root = project_root(bufnr)
	local home = java.jdtls_home()
	local lombok = java.lombok_jar(root)

	local cmd = { "jdtls", "-data", workspace_dir(root) }
	if lombok then
		cmd[#cmd + 1] = "--jvm-arg=-javaagent:" .. lombok
	end

	local config = vim.deepcopy(vim.lsp.config["jdtls"] or {})
	config.cmd = cmd
	config.root_dir = root
	if home then
		config.cmd_env = vim.tbl_extend("force", config.cmd_env or {}, { JAVA_HOME = home })
	end
	config.settings = vim.tbl_deep_extend("force", config.settings or {}, jdtls_settings(root))
	config.init_options = vim.tbl_deep_extend("force", config.init_options or {}, {
		bundles = {},
		extendedClientCapabilities = jdtls.extendedClientCapabilities,
	})

	local user_on_attach = config.on_attach
	config.on_attach = function(client, buf)
		if user_on_attach then
			user_on_attach(client, buf)
		end
		on_attach(client, buf)
	end

	jdtls.start_or_attach(config, nil, { bufnr = bufnr })
end

function M.setup()
	vim.api.nvim_create_autocmd("FileType", {
		group = group,
		pattern = "java",
		callback = function(ev)
			-- jdtls only works with real files.
			if vim.bo[ev.buf].buftype ~= "" then
				return
			end

			-- Java uses 4 spaces regardless of the global 2-space defaults.
			vim.bo[ev.buf].expandtab = true
			vim.bo[ev.buf].tabstop = 4
			vim.bo[ev.buf].shiftwidth = 4
			vim.bo[ev.buf].softtabstop = 4
			vim.bo[ev.buf].textwidth = 120
			vim.bo[ev.buf].commentstring = "// %s"

			start(ev.buf)
		end,
		desc = "Start eclipse.jdt.ls for Java buffers",
	})
end

M.setup()

return M

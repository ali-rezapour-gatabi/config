---@class utils.java
--- Helpers to discover installed JDKs, detect the Java version a project
--- targets, and find the Lombok agent.
---
--- Everything here is best-effort: a missing JDK or unreadable project file
--- never raises, it just yields `nil`.
local M = {}

local sep = package.config:sub(1, 1)

local cache = {
	jdks = nil, ---@type table[]|nil
	versions = {}, ---@type table<string, table|false>
}

---@param home string
---@return string
local function java_executable(home)
	return home .. sep .. "bin" .. sep .. "java" .. (sep == "\\" and ".exe" or "")
end

---@param path string
---@return boolean
local function executable(path)
	return vim.fn.executable(path) == 1
end

---@param path string|nil
---@return string|nil
local function normalize(path)
	if type(path) ~= "string" or path == "" then
		return nil
	end
	path = vim.fs.normalize(path)
	if vim.fn.isdirectory(path) == 0 then
		return nil
	end
	return path
end

---@param path string
---@return string|nil
local function read_file(path)
	local file = io.open(path, "r")
	if not file then
		return nil
	end
	local content = file:read("*a")
	file:close()
	return content
end

---@param version string
---@return integer[]
local function version_parts(version)
	local parts = {}
	for number in tostring(version):gmatch("%d+") do
		parts[#parts + 1] = tonumber(number)
	end
	return parts
end

---@param a string
---@param b string
---@return boolean
local function version_lt(a, b)
	local pa, pb = version_parts(a), version_parts(b)
	for i = 1, math.max(#pa, #pb) do
		local x, y = pa[i] or 0, pb[i] or 0
		if x ~= y then
			return x < y
		end
	end
	return false
end

--- Parse a Java version string (e.g. "17", "1.8", "21.0.5", "1_8")
--- into a major version number.
---@param value string|nil
---@return integer|nil
local function major_from(value)
	if not value then
		return nil
	end
	value = vim.trim(value:gsub("_", "."))
	if value == "" or value:find("%$", 1, true) then
		return nil
	end
	local major = tonumber(value:match("^1%.(%d+)")) or tonumber(value:match("^(%d+)"))
	if major and major >= 8 and major <= 99 then
		return major
	end
	return nil
end

--- Detect the version of the JDK located at `home`.
---@param home string
---@return { major: integer, version: string }|nil
local function detect(home)
	if cache.versions[home] ~= nil then
		return cache.versions[home] or nil
	end

	local exe = java_executable(home)
	if not executable(exe) then
		cache.versions[home] = false
		return nil
	end

	local ok, out = pcall(function()
		return vim.system({ exe, "-XshowSettings:properties", "-version" }, { text = true, timeout = 5000 }):wait()
	end)
	if not ok or not out then
		cache.versions[home] = false
		return nil
	end

	local text = (out.stdout or "") .. "\n" .. (out.stderr or "")
	local spec = text:match("java%.specification%.version%s*=%s*([%d%.]+)")
	local full = text:match("java%.version%s*=%s*([%w%._%+%-]+)")
	local major = spec and (tonumber(spec:match("^1%.(%d+)")) or tonumber(spec:match("^(%d+)")))
	if not major and full then
		major = tonumber(full:match("^1%.(%d+)")) or tonumber(full:match("^(%d+)"))
	end
	if not major then
		cache.versions[home] = false
		return nil
	end

	local info = { major = major, version = full or tostring(major) }
	cache.versions[home] = info
	return info
end

---@param pattern string
---@return string[]
local function expand(pattern)
	return vim.fn.glob(pattern, false, true)
end

---@return string[]
local function candidate_homes()
	local homes = {}

	local function add(home)
		if home then
			homes[#homes + 1] = home
		end
	end

	add(os.getenv("JAVA_HOME"))

	local home = os.getenv("HOME") or os.getenv("USERPROFILE")

	local patterns = {
		-- Linux / BSD
		"/usr/lib/jvm/*",
		"/usr/lib64/jvm/*",
		"/usr/java/*",
		"/usr/local/java/*",
		"/opt/java/*",
		"/opt/jdk*",
		"/opt/openjdk*",
		-- macOS
		"/Library/Java/JavaVirtualMachines/*/Contents/Home",
		"/usr/local/opt/openjdk*/libexec/openjdk.jdk/Contents/Home",
		"/opt/homebrew/opt/openjdk*/libexec/openjdk.jdk/Contents/Home",
	}

	if home then
		vim.list_extend(patterns, {
			home .. "/Library/Java/JavaVirtualMachines/*/Contents/Home",
			home .. "/.sdkman/candidates/java/*",
			home .. "/.jdks/*",
			home .. "/.gradle/jdks/*",
			home .. "/.local/share/mise/installs/java/*",
			home .. "/.local/share/mise/installs/java/*/Contents/Home",
			home .. "/.asdf/installs/java/*",
			home .. "/.asdf/installs/java/*/Contents/Home",
		})
	end

	if sep == "\\" then
		vim.list_extend(patterns, {
			"C:/Program Files/Java/*",
			"C:/Program Files/Eclipse Adoptium/*",
			"C:/Program Files/Microsoft/jdk*",
			"C:/Program Files/Amazon Corretto/*",
			"C:/Program Files/Zulu/*",
			"C:/Program Files/BellSoft/*",
			"C:/Program Files/RedHat/*",
		})
		if home then
			vim.list_extend(patterns, {
				home .. "/.jdks/*",
				home .. "/scoop/apps/openjdk*/current",
				home .. "/scoop/apps/temurin*/current",
			})
		end
	end

	for _, pattern in ipairs(patterns) do
		for _, match in ipairs(expand(pattern)) do
			add(match)
		end
	end

	return homes
end

---@param major integer
---@return string
local function runtime_name(major)
	if major <= 8 then
		return "JavaSE-1.8"
	end
	return "JavaSE-" .. major
end

--- Discover every usable JDK (>= 8) installed on the machine.
---@return { home: string, major: integer, version: string }[]
function M.discover()
	if cache.jdks then
		return cache.jdks
	end

	local by_major = {}
	local seen = {}

	for _, raw in ipairs(candidate_homes()) do
		local home = normalize(raw)
		if home then
			local real = vim.uv.fs_realpath(home) or home
			if not seen[real] then
				seen[real] = true
				local info = detect(home)
				if info and info.major >= 8 then
					local current = by_major[info.major]
					if not current or version_lt(current.version, info.version) then
						by_major[info.major] = { home = home, major = info.major, version = info.version }
					end
				end
			end
		end
	end

	local jdks = {}
	for _, jdk in pairs(by_major) do
		jdks[#jdks + 1] = jdk
	end
	table.sort(jdks, function(a, b)
		return a.major < b.major
	end)

	cache.jdks = jdks
	return jdks
end

--- Clear the discovery cache (e.g. after installing a new JDK).
function M.reset()
	cache.jdks = nil
	cache.versions = {}
end

---@param dir string
---@return integer|nil
local function from_maven(dir)
	local pom = read_file(vim.fs.joinpath(dir, "pom.xml"))
	if not pom then
		return nil
	end

	local patterns = {
		"maven%.compiler%.release%s*>%s*([^<]+)%s*<",
		"maven%.compiler%.source%s*>%s*([^<]+)%s*<",
		"maven%.compiler%.target%s*>%s*([^<]+)%s*<",
		"java%.version%s*>%s*([^<]+)%s*<",
		"<release%s*>%s*([^<]+)%s*<",
		"<source%s*>%s*([^<]+)%s*<",
		"<target%s*>%s*([^<]+)%s*<",
	}
	for _, pattern in ipairs(patterns) do
		local major = major_from(pom:match(pattern))
		if major then
			return major
		end
	end
end

---@param dir string
---@return integer|nil
local function from_gradle(dir)
	local files = {
		"build.gradle",
		"build.gradle.kts",
		"settings.gradle",
		"settings.gradle.kts",
		"gradle.properties",
	}

	local patterns = {
		"JavaLanguageVersion%.of%s*%(%s*(%d+)%s*%)",
		"jvmToolchain%s*%(%s*(%d+)%s*%)",
		"VERSION_1_(%d+)",
		"VERSION_(%d+)",
		"sourceCompatibility%s*=?%s*['\"]?([%d%.]+)",
		"targetCompatibility%s*=?%s*['\"]?([%d%.]+)",
	}

	for _, name in ipairs(files) do
		local content = read_file(vim.fs.joinpath(dir, name))
		if content then
			for _, pattern in ipairs(patterns) do
				local major = major_from(content:match(pattern))
				if major then
					return major
				end
			end
		end
	end
end

---@param dir string
---@return integer|nil
local function from_version_files(dir)
	local java_version = read_file(vim.fs.joinpath(dir, ".java-version"))
	if java_version then
		local major = major_from(java_version:match("([%d][%w%._%-]*)"))
		if major then
			return major
		end
	end

	local sdkman = read_file(vim.fs.joinpath(dir, ".sdkmanrc"))
	if sdkman then
		local major = major_from(sdkman:match("java%s*=%s*([%w%._%+%-]+)"))
		if major then
			return major
		end
	end

	local tool_versions = read_file(vim.fs.joinpath(dir, ".tool-versions"))
	if tool_versions then
		local major = major_from(tool_versions:match("java%s+([%w%._%+%-]+)"))
		if major then
			return major
		end
	end

	local mise = read_file(vim.fs.joinpath(dir, "mise.toml"))
	if mise then
		local major = major_from(mise:match('java%s*=%s*"([^"]+)"'))
		if major then
			return major
		end
	end
end

---@param dir string
---@return integer|nil
local function from_eclipse(dir)
	local classpath = read_file(vim.fs.joinpath(dir, ".classpath"))
	if classpath then
		local major = major_from(classpath:match("JavaSE%-1%.(%d+)"))
			or major_from(classpath:match("JavaSE%-(%d+)"))
		if major then
			return major
		end
	end

	local manifest = read_file(vim.fs.joinpath(dir, "META-INF", "MANIFEST.MF"))
	if manifest then
		local major = major_from(manifest:match("Bundle%-RequiredExecutionEnvironment:%s*JavaSE%-([%w%.]+)"))
		if major then
			return major
		end
	end
end

---@param dir string
---@return integer|nil
local function from_idea(dir)
	local misc = read_file(vim.fs.joinpath(dir, ".idea", "misc.xml"))
	if not misc then
		return nil
	end
	return major_from(misc:match('project%-jdk%-name="([^"]+)"'))
		or major_from(misc:match('languageLevel="JDK_([%w_%.]+)"'))
end

--- Detect the Java version targeted by the project rooted at `root`.
--- Walks a few parent directories so multi-module Maven/Gradle projects work.
---@param root string|nil
---@return integer|nil
function M.project_version(root)
	root = normalize(root)
	if not root then
		return nil
	end

	local dir = root
	for _ = 1, 8 do
		local major = from_maven(dir)
			or from_gradle(dir)
			or from_version_files(dir)
			or from_eclipse(dir)
			or from_idea(dir)
		if major then
			return major
		end

		local parent = vim.fs.dirname(dir)
		if not parent or parent == dir then
			break
		end
		dir = parent
	end
end

--- Build the `java.configuration.runtimes` list for a project.
--- The project's own Java version becomes the default when its JDK is
--- installed; otherwise a common LTS (or the newest JDK) is used.
---@param root string|nil
---@return table[] runtimes, integer|nil default_major
function M.runtimes(root)
	local jdks = M.discover()
	local preferred = M.project_version(root)

	local default_major
	if preferred then
		for _, jdk in ipairs(jdks) do
			if jdk.major == preferred then
				default_major = preferred
				break
			end
		end
	end

	if not default_major and #jdks > 0 then
		for _, lts in ipairs({ 21, 17, 11, 8 }) do
			for _, jdk in ipairs(jdks) do
				if jdk.major == lts then
					default_major = lts
					break
				end
			end
			if default_major then
				break
			end
		end
		default_major = default_major or jdks[#jdks].major
	end

	local runtimes = {}
	for _, jdk in ipairs(jdks) do
		runtimes[#runtimes + 1] = {
			name = runtime_name(jdk.major),
			path = jdk.home,
			default = jdk.major == default_major or nil,
		}
	end

	return runtimes, default_major
end

--- JDK used to run eclipse.jdt.ls itself.
--- Recent jdtls releases need a very new JDK (1.63 requires Java 25+), so pick
--- the newest JDK available. An explicit `vim.g.java_jdtls_home` wins.
---@return string|nil
function M.jdtls_home()
	if type(vim.g.java_jdtls_home) == "string" and vim.fn.isdirectory(vim.g.java_jdtls_home) == 1 then
		return vim.g.java_jdtls_home
	end

	local jdks = M.discover()
	if #jdks == 0 then
		return nil
	end

	return jdks[#jdks].home
end

--- Locate a Lombok agent jar when the project actually uses Lombok.
---@param root string|nil
---@return string|nil
function M.lombok_jar(root)
	if vim.g.java_lombok == false then
		return nil
	end

	local function project_uses_lombok()
		local dir = normalize(root)
		if not dir then
			return false
		end
		for _ = 1, 8 do
			for _, name in ipairs({ "pom.xml", "build.gradle", "build.gradle.kts", "libs.versions.toml" }) do
				local content = read_file(vim.fs.joinpath(dir, name))
				if content and content:lower():find("lombok", 1, true) then
					return true
				end
			end
			local parent = vim.fs.dirname(dir)
			if not parent or parent == dir then
				break
			end
			dir = parent
		end
		return false
	end

	if not project_uses_lombok() then
		return nil
	end

	-- Prefer the Lombok shipped with mason's jdtls (always a recent release),
	-- then fall back to the version the project already downloaded.
	local mason = vim.fn.stdpath("data") .. "/mason/packages/jdtls/lombok.jar"
	if vim.fn.filereadable(mason) == 1 then
		return mason
	end

	local home = os.getenv("HOME") or os.getenv("USERPROFILE") or ""
	local candidates = {}
	vim.list_extend(candidates, expand(home .. "/.m2/repository/org/projectlombok/lombok/*/lombok-*.jar"))
	vim.list_extend(candidates, expand(home .. "/.gradle/caches/modules-2/files-2.1/org.projectlombok/lombok/*/*/lombok-*.jar"))

	for i = #candidates, 1, -1 do
		local jar = candidates[i]
		if not jar:find("%-sources%.jar$") and not jar:find("%-javadoc%.jar$") then
			return jar
		end
	end
end

return M

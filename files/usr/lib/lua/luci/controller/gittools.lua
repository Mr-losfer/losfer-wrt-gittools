-- ---------------------------------------------------------------------------
-- losfer-wrt-gittools - LuCI 入口与 JSON API
--
-- 路由都挂在 /cgi-bin/luci/... 下，因此直接复用 LuCI 自己的登录态与 ACL，
-- 不再需要自定义鉴权（浏览器只会把 sysauth cookie 发给 /cgi-bin/luci/ 前缀）。
--   /cgi-bin/luci/admin/services/gittools       -> 单页管理界面
--   /cgi-bin/luci/admin/services/gittools/api   -> JSON API
-- ---------------------------------------------------------------------------
module("luci.controller.gittools", package.seeall)

local http = require "luci.http"
local sys  = require "luci.sys"

local SCRIPT     = "/usr/sbin/gittools"
local PAGE       = "/www/gittools/index.html"

function index()
	entry({ "admin", "services", "gittools" }, call("action_page"), _("Git 工具"), 55)
	entry({ "admin", "services", "gittools", "api" }, call("action_api"))
end

local function readfile(path)
	local fp = io.open(path, "r")
	if not fp then return nil end
	local data = fp:read("*a")
	fp:close()
	return data
end

local function exec(cmd)
	local ok, out = pcall(function() return sys.exec(cmd) end)
	if ok then return out or "" end
	return ""
end

local function jesc(s)
	s = tostring(s or "")
	s = s:gsub("\\", "\\\\")
	s = s:gsub('"', '\\"')
	s = s:gsub("\r", "")
	s = s:gsub("\n", "\\n")
	s = s:gsub("%c", " ")
	return s
end

local function shq(v)
	v = tostring(v or "")
	v = v:gsub("'", "")
	v = v:gsub("[\\%c]", " ")
	return "'" .. v .. "'"
end

-- 管理页：整页输出，不套 LuCI 模板（保持单文件自包含）
function action_page()
	local body = readfile(PAGE)
	if not body then
		http.prepare_content("text/plain; charset=utf-8")
		http.write("管理页文件缺失：" .. PAGE)
		return
	end
	http.prepare_content("text/html; charset=utf-8")
	http.write(body)
end

function action_api()
	local a = http.formvalue("a") or ""

	http.prepare_content("application/json; charset=utf-8")
	http.header("Cache-Control", "no-store")

	local function out(s)
		http.write(s or "")
	end
	local function ok(msg)
		out('{"ok":true,"msg":"' .. jesc(msg) .. '"}')
	end

	if a == "status" then
		out(exec(SCRIPT .. " json"))
	elseif a == "log" then
		out(exec(SCRIPT .. " log 150"))
	elseif a == "target" then
		out('{"ok":true,"msg":"' .. jesc(exec(SCRIPT .. " test")) .. '"}')
	elseif a == "apply" then
		local rc = sys.call(SCRIPT .. " apply >/dev/null 2>&1")
		if rc == 0 then
			ok("已按当前记录重写 hosts")
		else
			out('{"ok":false,"msg":"还没有可用记录，请先执行一次检测"}')
		end
	elseif a == "restore" then
		exec(SCRIPT .. " restore")
		ok("已移除托管块，hosts 恢复原样")
	elseif a == "check" then
		if sys.call("[ -d /var/run/gittools/lock ]") == 0 then
			ok("已有检测在进行中")
		else
			os.execute("setsid " .. SCRIPT .. " check >/dev/null 2>&1 &")
			out('{"ok":true,"started":true,"msg":"检测已开始"}')
		end
	elseif a == "repair" then
		local dom = http.formvalue("domain") or ""
		if dom ~= "" and not dom:match("^[%w%.%-]+$") then
			out('{"ok":false,"msg":"域名不合法"}')
			return
		end
		if sys.call("[ -d /var/run/gittools/lock ]") == 0 then
			ok("已有任务在进行中")
		else
			os.execute("setsid " .. SCRIPT .. " repair " .. shq(dom) .. " >/dev/null 2>&1 &")
			if dom ~= "" then
				out('{"ok":true,"started":true,"msg":"正在为 ' .. jesc(dom) .. ' 重新优选 IP"}')
			else
				out('{"ok":true,"started":true,"msg":"正在进行全部重新优选"}')
			end
		end
	elseif a == "save" then
		local function flag(k, def)
			local v = http.formvalue(k)
			if v == nil then return nil end
			return (v == "1" or v == "true" or v == "on") and "1" or "0"
		end
		local env = {}
		local function put(k, v)
			if v ~= nil and v ~= "" then env[#env + 1] = k .. "=" .. shq(v) end
		end

		put("GT_ENABLED", flag("enabled"))
		local iv = http.formvalue("interval")
		if iv and iv:match("^%d+$") then put("GT_INTERVAL", iv) end
		local tg = http.formvalue("target")
		if tg and tg:match("^https?://") then put("GT_TARGET", tg) end
		local dm = http.formvalue("domains")
		if dm then put("GT_DOMAINS", dm) end
		local sc = http.formvalue("sources")
		if sc then put("GT_SOURCES", sc) end
		put("GT_HIJACK", flag("hijack"))
		put("GT_ICMP", flag("icmp"))
		put("GT_AUTOREPAIR", flag("autorepair"))

		local cmd = table.concat(env, " ") .. " " .. SCRIPT .. " config-import"
		local r = exec(cmd)
		out('{"ok":true,"msg":"配置已保存","detail":"' .. jesc(r) .. '"}')
	else
		out('{"ok":false,"msg":"未知操作"}')
	end
end

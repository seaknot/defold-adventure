-- Text shown to the player, looked up by key so it can be translated.
-- To add a language, add a file like text/en.lua and list it here.
-- What people say in dialogs is in story/dialogs.csv instead, with its
-- translations beside it.

local M = {}

M.LANGUAGES = {
	en = require "text.en",
	ja = require "text.ja",
}
M.language = "en"

-- Switches to a language code like "ja" or "ja-JP"; one we don't have
-- means English. Returns the language chosen.
function M.set_language(code)
	local language = tostring(code or ""):lower():match("^(%a+)")
	M.language = M.LANGUAGES[language] and language or "en"
	return M.language
end

-- Chooses the language at startup: the page's ?lang= in web builds, then
-- the system's.
function M.detect()
	local code
	if html5 then
		code = html5.run("new URLSearchParams(location.search).get('lang') || ''")
	end
	if code == nil or code == "" then
		code = sys.get_sys_info().language
	end
	return M.set_language(code)
end

-- The text for the current language from a table by language, or English.
function M.pick(texts)
	return texts[M.language] or texts.en
end

-- The text for a key, with {placeholders} replaced from `vars`. Falls back
-- to English, then to the key itself, so missing text is easy to spot.
-- Speakers' names are keys too: their English name from the dialog sheet.
function M.get(key, vars)
	local s = M.LANGUAGES[M.language][key] or M.LANGUAGES.en[key] or key
	return (s:gsub("{([%w_]+)}", vars or {}))
end

return M

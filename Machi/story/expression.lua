-- The small language of the `when` and `set` columns in story/dialogs.csv.
--
-- when: a condition on parameters.
--     met            !met            met & !offended        (a | b) & c
--     coins >= 5     mood = 'happy'  (also != < <= >)
--   & binds tighter than |. Texts go in single or double quotes.
--
-- set: changes to parameters, separated by ";", done in order.
--     met            (true)          !met                   (false)
--     coins = 5      coins + 10      coins - price
--
-- Types are checked against the parameters' current values. All errors are
-- raised as plain strings, without a source position.

local State = require "playlogic.state"

local M = {}

local function fail(...)
	error(string.format(...), 0)
end

local function tokenize(source)
	local tokens = {}
	local i = 1
	while true do
		i = source:find("%S", i)
		if not i then
			return tokens
		end
		local rest = source:sub(i)
		local text = rest:match("^[%a_][%w_%.]*")
		if text then
			if text == "true" or text == "false" then
				tokens[#tokens + 1] = { kind = "value", text = text, value = text == "true" }
			else
				tokens[#tokens + 1] = { kind = "name", text = text }
			end
		else
			text = rest:match("^%d+%.?%d*")
			if text then
				tokens[#tokens + 1] = { kind = "value", text = text, value = tonumber(text) }
			else
				local quote = rest:match("^['\"]")
				if quote then
					local close = rest:find(quote, 2, true) or fail("missing %s in: %s", quote, source)
					text = rest:sub(1, close)
					tokens[#tokens + 1] = { kind = "value", text = text, value = text:sub(2, -2) }
				else
					text = rest:match("^[!<>=]=") or rest:match("^[!<>=&|()+;%-]") or fail("unexpected '%s' in: %s", rest:sub(1, 1), source)
					tokens[#tokens + 1] = { kind = text == "==" and "=" or text, text = text }
				end
			end
		end
		i = i + #text
	end
end

-- A parser over tokens. lookup(name) returns a parameter or nil.
-- Parsed expressions are { type, get, params }.
local Parser = {}
Parser.__index = Parser

local function new_parser(source, lookup)
	return setmetatable({ source = source, tokens = tokenize(source), pos = 1, lookup = lookup, params = {} }, Parser)
end

function Parser:peek()
	local token = self.tokens[self.pos]
	return token and token.kind
end

function Parser:take(kind)
	local token = self.tokens[self.pos]
	if token and token.kind == kind then
		self.pos = self.pos + 1
		return token
	end
	return nil
end

function Parser:fail_here(expected)
	local token = self.tokens[self.pos]
	fail("expected %s but found %s in: %s", expected, token and "'" .. token.text .. "'" or "the end", self.source)
end

function Parser:param()
	local token = self:take("name") or self:fail_here("a parameter name")
	local param = self.lookup(token.text) or fail("unknown parameter: %s", token.text)
	self.params[#self.params + 1] = param
	return param, token.text
end

-- A value or a parameter.
function Parser:operand()
	local token = self:take("value")
	if token then
		return { type = type(token.value), text = token.text, get = function() return token.value end }
	end
	if self:peek() ~= "name" then
		self:fail_here("a parameter or value")
	end
	local param, name = self:param()
	return { type = type(param:get()), text = name, get = function() return param:get() end }
end

local COMPARE = {
	["="] = function(a, b) return a == b end,
	["!="] = function(a, b) return a ~= b end,
	["<"] = function(a, b) return a < b end,
	["<="] = function(a, b) return a <= b end,
	[">"] = function(a, b) return a > b end,
	[">="] = function(a, b) return a >= b end,
}

-- The functions below return a function giving true or false.

function Parser:comparison()
	if self:take("(") then
		local inner = self:any()
		if not self:take(")") then
			self:fail_here("')'")
		end
		return inner
	end
	local a = self:operand()
	local op = self:peek()
	local compare = COMPARE[op]
	if not compare then
		if a.type ~= "boolean" then
			fail("%s is a %s, so compare it with something in: %s", a.text, a.type, self.source)
		end
		return a.get
	end
	self:take(op)
	local b = self:operand()
	if a.type ~= b.type then
		fail("can't compare %s (%s) with %s (%s)", a.text, a.type, b.text, b.type)
	end
	if op ~= "=" and op ~= "!=" and a.type ~= "number" then
		fail("%s only works on numbers in: %s", op, self.source)
	end
	return function() return compare(a.get(), b.get()) end
end

function Parser:negation()
	if self:take("!") then
		local inner = self:negation()
		return function() return not inner() end
	end
	return self:comparison()
end

function Parser:all()
	local left = self:negation()
	while self:take("&") do
		local a, b = left, self:negation()
		left = function() return a() and b() end
	end
	return left
end

function Parser:any()
	local left = self:all()
	while self:take("|") do
		local a, b = left, self:all()
		left = function() return a() or b() end
	end
	return left
end

-- Compiles a condition to a playlogic state whose value is true or false.
function M.condition(source, lookup)
	local parser = new_parser(source, lookup)
	local evaluate = parser:any()
	if parser:peek() then
		parser:fail_here("the end")
	end
	local state = State:new()
	for _, param in ipairs(parser.params) do
		state:link_param(param)
	end
	state:on_update(evaluate)
	return state
end

function Parser:assignment()
	if self:take("!") then
		local param, name = self:param()
		if type(param:get()) ~= "boolean" then
			fail("%s is a %s, so it can't be set with !", name, type(param:get()))
		end
		return function() param:set(false) end
	end
	local param, name = self:param()
	local param_type = type(param:get())
	if self:take("=") then
		local value = self:operand()
		if value.type ~= param_type then
			fail("can't set %s (%s) to %s (%s)", name, param_type, value.text, value.type)
		end
		return function() param:set(value.get()) end
	end
	local sign = self:take("+") and 1 or self:take("-") and -1
	if sign then
		local value = self:operand()
		if param_type ~= "number" or value.type ~= "number" then
			fail("+ and - only work on numbers in: %s", self.source)
		end
		return function() param:set(param:get() + sign * value.get()) end
	end
	if param_type ~= "boolean" then
		fail("%s is a %s, so write what to set it to, like: %s = ...", name, param_type, name)
	end
	return function() param:set(true) end
end

-- Compiles a list of changes to a function that makes them.
function M.assignments(source, lookup)
	local parser = new_parser(source, lookup)
	local changes = {}
	repeat
		if parser:peek() then -- allows a ";" at the end
			changes[#changes + 1] = parser:assignment()
		end
	until not parser:take(";")
	if parser:peek() then
		parser:fail_here("';'")
	end
	return function()
		for _, change in ipairs(changes) do
			change()
		end
	end
end

return M

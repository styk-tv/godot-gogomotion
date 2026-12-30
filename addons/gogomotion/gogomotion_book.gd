class_name GogomotionBook
extends RefCounted
## Reads .gogomotion text into sentences for GogomotionPlayer. Files are data: a line is made
## of known words or it is refused. If any line is wrong, the old book stays.

const KERNEL_ARGS := {
	"in": ["", "ms"], "out": ["", "ms"], "both": ["", "ms"], "follow": ["ms"], "spring": ["hz", ""],
	"decay": ["ms"], "kick": ["hz", ""], "shake": ["hz", "ms?"], "hold": ["ms"], "fall": ["u/s2"],
}

const AT_ONCE := 1.0e-5 # seconds; stands for 0ms, because the formulas divide by it

var sentences := {} # id -> Array of parts
var errors: PackedStringArray = []

var _from := {} # id -> path of the file it was read from
var _words := {} # class -> {word: unit}
var _lets := {} # name -> [value, unit]
var _tokens: Array = []
var _at := 0
var _fault := ""
var _token_pattern := RegEx.create_from_string(
	"\\s*(?:(-?\\d+(?:\\.\\d+)?)(u/s2|u/s|u|ms|deg|hz)?(?![\\w/])|(\\.\\.)|([a-z][a-z0-9_]*)|([=+*(),;:.]))")


func _init() -> void:
	add_words(FileAccess.get_file_as_string((get_script() as Script).resource_path.get_base_dir() + "/words.txt"))


## A project adds its own events, states, places and things this way.
func add_words(text: String) -> void:
	for line in text.split("\n"):
		var words := line.get_slice("#", 0).split(" ", false)
		for i in range(1, words.size()):
			if not _words.has(words[0]):
				_words[words[0]] = {}
			_words[words[0]][words[i].get_slice(":", 0)] = words[i].get_slice(":", 1) if ":" in words[i] else ""


## Later files win over earlier ones.
func load_files(paths: Array) -> bool:
	var found := {}
	errors = []
	_lets = {}
	for path: String in paths:
		if not FileAccess.file_exists(path):
			errors.append("%s: no such file" % path)
			continue
		_read(FileAccess.get_file_as_string(path), path, found)
	if errors.is_empty():
		sentences = found
	return errors.is_empty()


## What was read last from these files, by the paths that `load_files` was given.
func from_files(paths: Array) -> Array:
	return sentences.keys().filter(func(id: String) -> bool: return _from[id] in paths)


## The named sentences and everything they `use`.
func with_used(ids: Array) -> Array:
	var found := []
	var todo := ids.duplicate()
	while todo:
		var id: String = todo.pop_front()
		if id in found or not sentences.has(id):
			continue
		found.append(id)
		for part: Dictionary in sentences[id]:
			todo.append_array(part.get("ids", []))
	return found


func _read(text: String, source: String, found: Dictionary) -> void:
	var mine := {}
	var n := 0
	for raw in text.split("\n"):
		n += 1
		var line := raw.get_slice("#", 0).strip_edges()
		if line.is_empty():
			continue
		_fault = ""
		_tokenize(line)
		if _fault.is_empty():
			if _peek()[1] == "let":
				_take()
				var name: String = _take()[1]
				_expect("=")
				var value := _take()
				_lets[name] = [float(value[1]), value[2]]
			else:
				var id := _id()
				_expect(":")
				var parts := []
				while _fault.is_empty():
					parts.append(_part())
					if _peek()[0] == "end":
						break
					_expect(";")
				if mine.has(id):
					_refuse("%s is already defined" % id)
				mine[id] = parts
		if not _fault.is_empty():
			errors.append("%s:%d: %s" % [source.get_file(), n, _fault])
	found.merge(mine, true)
	for id: String in mine:
		_from[id] = source


func _tokenize(line: String) -> void:
	_tokens = []
	_at = 0
	var i := 0
	while i < line.length():
		var m := _token_pattern.search(line, i)
		if m == null or m.get_start() != i:
			_refuse("cannot read '%s'" % line.substr(i, 20))
			return
		i = m.get_end()
		if m.get_string(1): _tokens.append(["number", m.get_string(1), m.get_string(2)])
		elif m.get_string(3): _tokens.append(["range", "..", ""])
		elif m.get_string(4): _tokens.append(["word", m.get_string(4), ""])
		else: _tokens.append(["sign", m.get_string(5), ""])


func _peek() -> Array:
	return _tokens[_at] if _at < _tokens.size() else ["end", "", ""]


func _take() -> Array:
	var token := _peek()
	_at += 1
	return token


func _expect(text: String) -> void:
	var token := _take()
	if token[1] != text:
		_refuse("expected '%s', found '%s'" % [text, token[1]])


func _refuse(why: String) -> void:
	if _fault.is_empty():
		_fault = why


func _knows(kind: String, word: String) -> bool:
	return _words.get(kind, {}).has(word)


func _word(kind: String) -> String:
	var token := _take()
	if token[0] != "word" or not _knows(kind, token[1]):
		_refuse("'%s' is not a known %s" % [token[1], kind])
	return token[1]


## Times come back in seconds, everything else in its own unit.
func _number(unit: String) -> float:
	var token := _take()
	var value := float(token[1]) if token[0] == "number" else 0.0
	var found: String = token[2]
	if token[0] == "word" and _lets.has(token[1]):
		value = _lets[token[1]][0]
		found = _lets[token[1]][1]
	elif token[0] != "number":
		_refuse("expected a number, found '%s'" % token[1])
	if found != unit:
		_refuse("%s%s should be %s" % [token[1], found, "in " + unit if unit else "a plain number"])
	return value / 1000.0 if unit == "ms" else value


func _id() -> String:
	var group: String = _take()[1]
	_expect(".")
	return "%s.%s" % [group, _take()[1]]


## word or word(word, ...) as [word, argument, ...]
func _named(kind: String) -> Array:
	var words := [_word(kind)]
	if _peek()[1] == "(":
		_take()
		while _fault.is_empty():
			var token := _take()
			if token[0] not in ["word", "number"]:
				_refuse("bad argument '%s'" % token[1])
			words.append(token[1])
			if _peek()[1] != ",":
				break
			_take()
		_expect(")")
	return words


func _part() -> Dictionary:
	var part := {lead = _word("lead")}
	match part.lead:
		"score":
			part.steps = []
			while _fault.is_empty():
				part.steps.append([_named("event"), _number("ms")])
				if _peek()[1] != ",":
					break
				_take()
			return part
		"use":
			part.ids = []
			while _fault.is_empty():
				part.ids.append(_id())
				if _peek()[1] != ",":
					break
				_take()
			return part
		"many":
			part.count = _number("")
			_expect("of")
			part.id = _id()
			_expect("vary")
			part.low = _number("")
			_expect("..")
			part.high = _number("")
			_expect("seed")
			part.dice = _number("")
			return part
		"on": part.event = _named("event")
		"with": part.signal = _word("signal")
		"while": part.state = "/".join(_named("state"))
	part.clauses = []
	while _fault.is_empty():
		part.clauses.append(_clause())
		if _peek()[1] != ",":
			break
		_take()
	return part


func _clause() -> Dictionary:
	var c := {
		kind = "set", subject = "actor", channel = "", key = "", op = "=", lo = 1.0, hi = 1.0, place = [], named = "", guide = "",
		thing = "", count = 0, kernel = GogomotionKernel.NONE, a = 0.0, b = 0.0, at = [], along = [], inside = [], outside = 0.0,
		after = 0.0, every = 0.0, every_u = 0.0, cond = "", by = "", keep = 0.0, then = [], size = [], spread = 0.0,
	}
	if _peek()[1] == "emit":
		_take()
		c.kind = "emit"
		c.thing = _word("thing")
		if _peek()[0] == "number":
			c.count = int(_number(""))
	else:
		c.subject = _word("subject")
		if _peek()[1] == "go":
			_take()
			c.kind = "go"
			c.lo = INF # no distance given
			if not _knows("guide", _peek()[1]):
				_amount(c, "u")
			c.guide = _word("guide")
			c.place = _named("place")
		else:
			_expect(".")
			c.channel = _word("channel")
			c.key = "%s.%s" % [c.subject, c.channel]
			c.op = _take()[1]
			if c.op not in ["=", "+", "*"]:
				_refuse("'%s' is not one of = + *" % c.op)
			_amount(c, "" if c.op == "*" else _words.channel.get(c.channel, ""))
	if _knows("kernel", _peek()[1]):
		_kernel(c)
	while _fault.is_empty() and _peek()[0] == "word":
		_tail(c)
	return c


func _amount(c: Dictionary, unit: String) -> void:
	var token := _peek()
	if token[0] == "word" and not _lets.has(token[1]):
		if _knows("name", token[1]): c.named = _take()[1]
		else: c.place = _named("place")
		return
	c.lo = _number(unit)
	c.hi = c.lo
	if _peek()[0] == "range":
		_take()
		c.hi = _number(unit)


func _kernel(c: Dictionary) -> void:
	var name := _word("kernel")
	c.kernel = GogomotionKernel.NAMES.find(name)
	_expect("(")
	var units: Array = KERNEL_ARGS[name]
	for i in units.size():
		if i > 0:
			if units[i].ends_with("?") and _peek()[1] == ")":
				break
			_expect(",")
		var unit: String = units[i].trim_suffix("?")
		var value := _number(unit)
		if value < 0.0 or value == 0.0 and unit == "hz":
			_refuse("%s cannot have %s" % [name, "0hz" if value == 0.0 else "a negative number"])
		c["ab"[i]] = maxf(value, AT_ONCE) if unit == "ms" and name != "hold" else value
	_expect(")")


func _tail(c: Dictionary) -> void:
	var tail := _word("tail")
	match tail:
		"at", "along", "inside": c[tail] = _named("place")
		"after": c.after = _number("ms")
		"every":
			if _peek()[2] == "u": c.every_u = _number("u")
			else: c.every = _number("ms")
		"if": c.cond = "/".join(_named("state"))
		"by": c.by = _word("signal")
		"keep": c.keep = _number("")
		"then": c.then = _named("event")
		"outside": c.outside = _number("u")
		"spread": c.spread = _number("deg")
		"size":
			c.size = [_number("u")]
			if _peek()[0] == "range":
				_take()
				c.size.append(_number("u"))

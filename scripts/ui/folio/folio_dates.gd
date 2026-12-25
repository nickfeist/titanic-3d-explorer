class_name FolioDates
extends RefCounted

## How the words of the data files are set in type. Dates are written "14 April 1912", though
## some files hold "April 14, 1912". Words inside quotation marks stay as they were said or
## printed. Typewriter quotation marks become printer's ones.

const MONTHS := "January|February|March|April|May|June|July|August|September|October|November|December"

static var _quoted: RegEx
static var _american: RegEx


static func written(text: String) -> String:
	if _american == null:
		_quoted = RegEx.create_from_string("\"[^\"]*\"|“[^”]*”")
		_american = RegEx.create_from_string("\\b(%s) (\\d{1,2})(?!\\d)(?:, (\\d{4}))?" % MONTHS)
	var out := ""
	var at := 0
	for quote in _quoted.search_all(text):
		out += _turn(text.substr(at, quote.get_start() - at)) + quote.get_string()
		at = quote.get_end()
	return _quotes(out + _turn(text.substr(at)))


## A question, in quotation marks. Any inside it become single ones.
static func asked(text: String) -> String:
	return "“%s”" % written(text).replace("“", "‘").replace("”", "’")


static func _quotes(text: String) -> String:
	var out := ""
	for i in text.length():
		var opens := i == 0 or text[i - 1] in " \n(—[“‘\""
		match text[i]:
			"\"":
				out += "“" if opens else "”"
			"'":
				out += "‘" if opens else "’"
			_:
				out += text[i]
	return out


static func _turn(text: String) -> String:
	var out := ""
	var at := 0
	for date in _american.search_all(text):
		out += text.substr(at, date.get_start() - at) + "%s %s" % [date.get_string(2), date.get_string(1)]
		if date.get_string(3) != "":
			out += " " + date.get_string(3)
		at = date.get_end()
	return out + text.substr(at)

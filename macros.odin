package slider

import "core:strings"

// 宏名只能包含英文字母、数字和下划线，首字符不能是数字。
// 这样坐标和字号就不会被当成宏名，例如 72 始终表示数值。
valid_macro_name :: proc(s: string) -> bool {
	if s == "" {return false}
	for c, i in s {
		if c == '_' || 'a' <= c && c <= 'z' || 'A' <= c && c <= 'Z' {continue}
		if i == 0 || c < '0' || c > '9' {return false}
	}
	return true
}

// 这里只判断参数之间的分隔符。后面按字节扫描，中文正文会按原字节复制。
is_space :: proc(c: byte) -> bool {
	return c == ' ' || c == '\t' || c == '\r' || c == '\n'
}

// 去掉行首、行尾的空白和引号外的注释。第二个返回值表示双引号是否配对。
// 例如 text 10 20 32 ink "A # B" # 备注，只去掉最后的注释。
remove_comment :: proc(raw: string) -> (string, bool) {
	s := strings.trim_space(raw)
	quoted := false
	for i := 0; i < len(s); i += 1 {
		if s[i] == '"' {quoted = !quoted; continue}
		// 引号内的 # 和 // 属于正文。引号外只在行首或空白后识别注释，
		// 这样路径中间的 // 也不会截断后面的内容。
		if quoted || (i > 0 && !is_space(s[i-1])) {continue}
		if strings.has_prefix(s[i:], "//") {return strings.trim_space(s[:i]), true}
		if s[i] != '#' {continue}
		// 行首的 # 总是注释，参数里的 #RRGGBB 是颜色。
		if i > 0 && i+7 <= len(s) && (i+7 == len(s) || is_space(s[i+7])) {
			if _, ok := parse_color(s[i:i+7]); ok {continue}
		}
		return strings.trim_space(s[:i]), true
	}
	return s, !quoted
}

// 正文必须是一个完整的双引号字符串。先检查边界再切片，避免空输入越界。
// 不再对内容调用 trim_space，用户写在引号内的首尾空格也要保留。
read_quoted_text :: proc(s: string) -> (string, bool) {
	if len(s) < 2 || s[0] != '"' || s[len(s)-1] != '"' {return "", false}
	body := s[1:len(s)-1]
	for ch in body {
		if ch == '"' {return "", false}
	}
	return body, true
}

// 宏表里存的是已经展开的值，每个参数只查一次。
// take_word 会保留双引号，所以 "ink" 不会匹配宏名 ink
// 我这里只会展开一次, 写的时候请注意不要嵌套多了
expand :: proc(text: string, defines: map[string]string) -> string {
	if len(defines) == 0 {return text}

	result := strings.builder_make(context.temp_allocator)
	rest := text
	for rest != "" {
		word := take_word(&rest)
		if value, found := defines[word]; found {
			word = value
		}
		strings.write_string(&result, word)
		if rest != "" {strings.write_byte(&result, ' ')}
	}
	return strings.to_string(result)
}

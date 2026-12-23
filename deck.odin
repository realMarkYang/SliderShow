package slider

import "core:strconv"
import "core:strings"
import rl "vendor:raylib"

Kind :: enum {
	Text, // 文本
	Box, // 实心矩形
	Disc, // 实心圆
	Link, // 超链接区域
	Image, // 图片
	Tile, // 平铺图片
}
Item :: struct {
	kind:       Kind,
	rect:       rl.Rectangle,
	font_size:  f32,
	color:      rl.Color,
	value:      string,
	step, line: int,
}
Slide :: struct {
	id:    string,
	extra: bool, //是否为补充页
	bg:    rl.Color,
	steps: int,
	items: [dynamic]Item,
}

//一组幻灯片
Deck :: struct {
	source: []byte,
	slides: [dynamic]Slide,
	images: map[string]rl.Texture2D,
	font:   rl.Font,
	debug:  bool,
	grid:   bool,	//是否显示辅助线
	fonts:  map[i32]rl.Font,
	scale:  f32,
}

Problem :: struct {
	line:   int,
	reason: string,
}

free_deck_data :: proc(d: ^Deck) {
	for &slide in d.slides {
		delete(slide.id)
		for item in slide.items {delete(item.value)}
		delete(slide.items)
	}
	delete(d.slides)
	delete(d.source)
}

// 只有放映程序加载图形资源，纯解析测试只需释放文稿数据。
free_deck :: proc(d: ^Deck) {
	for _, tex in d.images {rl.UnloadTexture(tex)}
	delete(d.images)
	if d.font.texture.id != 0 {rl.UnloadFont(d.font)}
	clear_font_cache(d)
	free_deck_data(d)
	d^ = {}
}

find_slide_index :: proc(d: ^Deck, id: string) -> int {
	for s, i in d.slides {if s.id == id {return i}}
	return -1
}

// 取走第一个参数。引号里的空格属于正文，不能在这里拆开。
take_word :: proc(rest: ^string) -> string {
	text := rest^
	in_quotes := false
	for ch, i in text {
		if ch == '"' {in_quotes = !in_quotes}
		if !in_quotes && (ch == ' ' || ch == '\t') {
			rest^ = strings.trim_space(text[i:])
			return text[:i]
		}
	}
	rest^ = ""
	return text
}

// 解析六位 RGB 色值，开头的 # 可以省略。
parse_color :: proc(input: string) -> (rl.Color, bool) {
	token := strings.trim_prefix(input, "#")
	if len(token) != 6 {return {}, false}
	n: u32
	for c in token {
		n *= 16
		switch {
		case c >= '0' && c <= '9':
			n += u32(c - '0')
		case c >= 'a' && c <= 'f':
			n += u32(c - 'a' + 10)
		case c >= 'A' && c <= 'F':
			n += u32(c - 'A' + 10)
		case:
			return {}, false
		}
	}
	return {u8(n >> 16), u8(n >> 8), u8(n), 255}, true
}

parse_deck :: proc(d: ^Deck) -> Problem {
	src := strings.trim_prefix(string(d.source), "\uFEFF")

	line := 0
	s: ^Slide
	// 展开结果使用临时内存，页面 ID、正文、路径和链接目标需要复制到文稿中。
	// 每次加载都重新建立宏表，避免热更新后已删除的宏仍然生效。
	defines := make(map[string]string)
	defer delete(defines)
	for raw in strings.split_lines_iterator(&src) {
		line += 1
		rest, balanced := remove_comment(raw)
		if !balanced {return {line, "Unclosed double quote"}}
		if rest == "" {continue}
		// 先取出命令名，只展开后面的参数，避免同名宏改变命令本身。
		cmd := take_word(&rest)
		if cmd == "define" {
			name := take_word(&rest)
			if !valid_macro_name(name) || rest == "" {return {line, "Expected define NAME value"}}
			// 先替换已定义的宏，再保存结果。之后修改 ink 不会改变已有的 title。
			// 宏展开
			defines[name] = expand(rest, defines)
			continue
		}
		//全局展开
		rest = expand(rest, defines)
		if cmd == "--grid" {
			if rest != "" {return {line, "Unexpected argument"}}
			d.grid = true
			continue
		}
		if cmd == "--debug" {
			if rest != "" {return {line, "Unexpected argument"}}
			d.debug = true
			continue
		}
		if cmd == "slide" || cmd == "ref" {
			id := take_word(&rest)
			bg, ok := parse_color(rest)
			if !ok || id == "" {return {line, "Expected slide/ref ID COLOR"}}
			if find_slide_index(d, id) >= 0 {return {line, "Duplicate slide ID"}}
			if cmd == "ref" && len(d.slides) == 0 {return {line, "Start with a slide"}}
			append(&d.slides, Slide{id = strings.clone(id), extra = cmd == "ref", bg = bg})
			s = &d.slides[len(d.slides) - 1]
			continue
		}
		if s == nil {return {line, "Expected slide ID RRGGBB"}}
		it := Item {
			step = s.steps,
			line = line,
		}
		count := 4
		switch cmd {
		case "pause":
			if rest != "" {return {line, "Unexpected argument"}}
			s.steps += 1
			continue
		case "text":
			it.kind = .Text; count = 3
		case "disc":
			it.kind = .Disc; count = 3
		case "box":
			it.kind = .Box
		case "link":
			it.kind = .Link
		case "image":
			it.kind = .Image
		case "tile":
			it.kind = .Tile
		case:
			return {line, "Unknown command"}
		}
		a: [4]f32
		for i in 0 ..< count {
			v, ok := strconv.parse_int(take_word(&rest))
			if !ok || v < -10000 || v > 10000 || (i >= 2 && v <= 0) {
				return {line, "Check coordinates and positive sizes"}
			}
			a[i] = f32(v)
		}
		it.rect = {a[0], a[1], a[2], a[3]}
		it.font_size = a[2]

		if it.kind == .Text || it.kind == .Disc || it.kind == .Box {
			color, ok := parse_color(take_word(&rest))
			if !ok {return {line, "Expected RGB hex or defined color name"}}
			it.color = color
		}
		// 颜色之后，形状没有参数，链接读目标页，文字和图片读字符串。
		switch it.kind {
		case .Disc, .Box:
			if rest != "" {return {line, "Unexpected argument"}}
		case .Link:
			if rest == "" {return {line, "Missing link target"}}
			it.value = strings.clone(rest)
		case .Text, .Image, .Tile:
			body, valid := read_quoted_text(rest)
			if !valid {return {line, "Expected one double-quoted string"}}
			if body == "" && it.kind != .Text {return {line, "Empty image path"}}
			it.value = strings.clone(body)
		}
		append(&s.items, it)
	}
	if s == nil {return {1, "Empty deck"}}
	for slide in d.slides {
		for it in slide.items {
			if it.kind == .Link && find_slide_index(d, it.value) < 0 {
				return {it.line, "Unknown link target"}
			}
		}
	}
	return {}
}

Position :: struct {
	index: int, //幻灯片的索引
	step:  int, //幻灯片播放的步骤, pause表示插入一个暂停，用来表示同一个幻灯片的播放不同阶段
}

// 先在当前页内前进或后退一步，走到边界才翻页。
move_one_step :: proc(deck: ^Deck, pos: ^Position, direction: int) {
	page := deck.slides[pos.index]
	next_step := pos.step + direction
	if next_step >= 0 && next_step <= page.steps {
		pos.step = next_step
		return
	}

	// 资料页不参与正常翻页。
	if page.extra {return}
	for i := pos.index + direction; i >= 0 && i < len(deck.slides); i += direction {
		if deck.slides[i].extra {continue}
		pos.index = i
		pos.step = 0
		if direction < 0 {pos.step = deck.slides[i].steps}
		return
	}
}

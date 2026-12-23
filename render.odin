package slider

import "core:fmt"
import "core:os"
import "core:path/filepath"
import "core:strings"
import rl "vendor:raylib"

FONT_DATA :: #load("assets/SourceHanSansSC-Regular.ttf")

load_embedded_font :: proc(px: i32, chars: []rune) -> rl.Font {
	return rl.LoadFontFromMemory(".ttf", raw_data(FONT_DATA), i32(len(FONT_DATA)), px, raw_data(chars), i32(len(chars)),)
}

to_cstring :: proc(t: string) -> cstring {
	return strings.clone_to_cstring(t, context.temp_allocator)
}

load_images_and_fonts :: proc(d: ^Deck, path: string) -> Problem {
	for s in d.slides {
		for it in s.items {
			if it.kind != .Image && it.kind != .Tile {
				continue
			}
			if it.value in d.images {
				continue
			}
			file, _ := filepath.join({filepath.dir(path), it.value}, context.temp_allocator)
			data, err := os.read_entire_file(file, context.temp_allocator)
			if err != nil || len(data) == 0 {
				return {it.line, "Cannot read image"}
			}
			img := rl.LoadImageFromMemory(to_cstring(filepath.ext(file)), raw_data(data), i32(len(data)))
			if img.data == nil {
				return {it.line, "Cannot decode image"}
			}
			tex := rl.LoadTextureFromImage(img)
			rl.UnloadImage(img)
			if !rl.IsTextureValid(tex) {
				return {it.line, "Cannot upload image"}
			}
			rl.SetTextureFilter(tex, .BILINEAR)
			rl.SetTextureWrap(tex, .REPEAT)
			d.images[it.value] = tex
		}
	}
	seen := make(map[rune]bool, context.temp_allocator)
	chars := make([dynamic]rune, context.temp_allocator)
	for i in 32 ..= 126 {
		append(&chars, rune(i))
	}
	for c in string(d.source) {
		if c > 126 && !(c in seen) {
			seen[c] = true
			append(&chars, c)
		}
	}
	px := len(chars) > 1000 ? i32(40) : i32(80)
	d.font = load_embedded_font(px, chars[:])
	if !rl.IsFontValid(d.font) || d.font.texture.id == rl.GetFontDefault().texture.id {
		d.font = {}
		return {0, "Cannot load font"}
	}
	rl.GenTextureMipmaps(&d.font.texture)
	rl.SetTextureFilter(d.font.texture, .TRILINEAR)
	return {}
}

clear_font_cache :: proc(d: ^Deck) {
	for _, f in d.fonts {rl.UnloadFont(f)}
	delete(d.fonts)
	d.fonts = nil
}

// 只生成当前屏幕字号用到的字形，缩略图继续使用共享字体贴图。
get_font_for_size :: proc(d: ^Deck, px: i32) -> rl.Font {
	if px < 8 || px > 512 {
		return d.font
	}

	if f, ok := d.fonts[px]; ok {
		return f
	}
	//只存储用到的字符
	seen := make(map[rune]bool, context.temp_allocator)
	chars := make([dynamic]rune, context.temp_allocator)
	// 坐标标签与正文共用字号缓存，正文未用到的数字也要加载。
	if d.debug && px <= 18 {
		for ch in "0123456789(),-" {
			seen[ch] = true
			append(&chars, ch)
		}
	}
	for slide in d.slides {
		for item in slide.items {
			if item.kind != .Text || i32(item.font_size * d.scale + 0.5) != px {continue}
			for ch in item.value {
				if !(ch in seen) {
					seen[ch] = true
					append(&chars, ch)
				}
			}
		}
	}
	if (len(chars) + 2) * int(px) * int(px) > 4 * 1024 * 1024 {
		return d.font
	}
	if !('?' in seen) {
		append(&chars, '?')
	}
	if !(' ' in seen) {
		append(&chars, ' ')
	}
	f := load_embedded_font(px, chars[:])
	if !rl.IsFontValid(f) || f.texture.id == rl.GetFontDefault().texture.id {
		return d.font
	}
	rl.SetTextureFilter(f.texture, .POINT)
	d.fonts[px] = f
	return f
}

View :: struct {
	x, y, k: f32,
}
to_screen_rect :: proc(v: View, r: rl.Rectangle) -> rl.Rectangle {
	return {v.x + v.k * r.x, v.y + v.k * r.y, v.k * r.width, v.k * r.height}
}

draw_slide :: proc(d: ^Deck, p: Position, v: View, interactive: bool, thumbnail := false) -> int {
	s := d.slides[p.index]
	area := to_screen_rect(v, {0, 0, 1280, 720})
	rl.BeginScissorMode(i32(v.x), i32(v.y), i32(area.width + 0.5), i32(area.height + 0.5))
	defer rl.EndScissorMode()
	rl.DrawRectangleRec(area, s.bg)
	if !thumbnail && d.scale != v.k {
		clear_font_cache(d)
		d.scale = v.k
	}
	DebugBox :: struct {
		rect: rl.Rectangle,
		label: cstring,
	}
	bounds := make([dynamic]DebugBox, context.temp_allocator)
	target := -1
	for it in s.items {
		if it.step > p.step {continue}
		r := to_screen_rect(v, it.rect)
		switch it.kind {
		case .Text:
			size := it.font_size * v.k
			f := d.font
			if !thumbnail {
				size = max(1, f32(i32(size + 0.5)))
				f = get_font_for_size(d, i32(size))
				r.x = f32(i32(r.x + 0.5))
				r.y = f32(i32(r.y + 0.5))
			}
			label := to_cstring(it.value)
			rl.DrawTextEx(f, label, {r.x, r.y}, size, 0, it.color)
			if d.debug {
				extent := rl.MeasureTextEx(f, label, size, 0)
				r.width, r.height = extent.x, extent.y
			}
		case .Disc:
			rl.DrawCircleV({r.x, r.y}, r.width, it.color)
		case .Box:
			rl.DrawRectangleRec(r, it.color)
		case .Link:
			if interactive && rl.CheckCollisionPointRec(rl.GetMousePosition(), r) {
				rl.DrawRectangleLinesEx(r, 2, rl.WHITE)
				target = find_slide_index(d, it.value)
			}
		case .Image, .Tile:
			t := d.images[it.value]
			src := rl.Rectangle{0, 0, f32(t.width), f32(t.height)}
			if it.kind == .Tile {
				src.width = it.rect.width
				src.height = it.rect.height
			} else {
				k := min(r.width / src.width, r.height / src.height)
				r.x += (r.width - k * src.width) / 2
				r.y += (r.height - k * src.height) / 2
				r.width = k * src.width
				r.height = k * src.height
			}
			rl.DrawTexturePro(t, src, r, {}, 0, rl.WHITE)
		}
		if d.debug {
			if it.kind == .Disc {r = {r.x - r.width, r.y - r.width, 2 * r.width, 2 * r.width}}
			// 显示文稿中填写的坐标，避免缩放和图片居中改变读数。
			label := to_cstring(fmt.tprintf("(%d, %d)", int(it.rect.x), int(it.rect.y)))
			append(&bounds, DebugBox{r, label})
		}
	}
	for b in bounds {
		rl.DrawRectangleLinesEx(b.rect, 1, {255, 0, 145, 255})
	}
	// 最后绘制坐标，避免被其他控件或边框盖住。
	for b in bounds {
		if !rl.CheckCollisionRecs(area, b.rect) {continue}
		px := clamp(i32(16 * v.k + 0.5), 8, 18)
		font := get_font_for_size(d, px)
		size := f32(px)
		width := rl.MeasureTextEx(font, b.label, size, 1).x + 6
		height := size + 4
		x := clamp(b.rect.x, area.x, max(area.x, area.x + area.width - width))
		y := b.rect.y - height
		if y < area.y {y = max(area.y, b.rect.y + 1)}
		x = f32(i32(x + 0.5))
		y = f32(i32(y + 0.5))
		rl.DrawRectangleRec({x, y, width, height}, {156, 0, 86, 235})
		rl.DrawTextEx(font, b.label, {x+3, y+2}, size, 1, rl.WHITE)
	}
	return target
}

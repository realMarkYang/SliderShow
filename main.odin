package slider

import "core:fmt"
import "core:os"
import rl "vendor:raylib"

SLIDER_WIDTH :: 1280
SLIDER_HEIGHT :: 720


Player :: struct {
	deck:     Deck,
	pos:      Position,
	history:  [dynamic]Position,
	overview: bool,
	cursor:   int,
	issue:    Problem,
	rejected: []byte,
}

reload_deck :: proc(a: ^Player, path: string, force: bool) {
	data, err := os.read_entire_file(path, context.allocator)
	if err != nil {
		a.issue = {0, "Cannot open deck"}
		return
	}
	load_deck_from_bytes(a, path, data, force)
}

// 文件没变就跳过。按 R 时即使文稿没改，也要重新读取图片。
load_deck_from_bytes :: proc(player: ^Player, path: string, data: []byte, force: bool) {
	if !force && len(data) > 0 {
		if string(data) == string(player.deck.source) {
			player.issue = {}
			delete(player.rejected)
			player.rejected = nil
			delete(data)
			return
		}
		if player.issue.line > 0 && string(data) == string(player.rejected) {
			delete(data)
			return
		}
	}

	delete(player.rejected)
	player.rejected = nil
	next := Deck{source = data}
	player.issue = parse_deck(&next)
	if player.issue.reason != "" {
		// 保留出错的文件内容，避免每次轮询都重复解析。
		player.rejected = data
		next.source = nil
		free_deck(&next)
		fmt.eprintln(path, player.issue.line, player.issue.reason)
		return
	}

	player.issue = load_images_and_fonts(&next, path)
	restore_positions(player, &next)
	free_deck(&player.deck)
	player.deck = next
	player.cursor = player.pos.index
}

// 编辑后页码可能变化，按页面 ID 找回原来的位置。
restore_positions :: proc(player: ^Player, next: ^Deck) {
	if len(player.deck.slides) == 0 {return}

	current_id := player.deck.slides[player.pos.index].id
	index := find_slide_index(next, current_id)
	if index < 0 {
		player.pos = {}
	} else {
		player.pos.index = index
		player.pos.step = min(player.pos.step, next.slides[index].steps)
	}

	// 跳过已删除的页面，按原顺序保留其余记录。
	kept := 0
	for pos in player.history {
		id := player.deck.slides[pos.index].id
		new_index := find_slide_index(next, id)
		if new_index < 0 {continue}
		step := min(pos.step, next.slides[new_index].steps)
		player.history[kept] = {new_index, step}
		kept += 1
	}
	resize(&player.history, kept)
}

go_to_slide :: proc(a: ^Player, i: int) {
	if i != a.pos.index {
		append(&a.history, a.pos)
		a.pos = {i, 0}
	}
	a.overview = false
}

go_back :: proc(a: ^Player) {
	if len(a.history) > 0 {
        a.pos = pop(&a.history)
    } else {
        move_one_step(&a.deck, &a.pos, -1)
    }
}

key_pressed :: rl.IsKeyPressed

show_overview :: proc(a: ^Player, v: View) {
	n := len(a.deck.slides)
	if key_pressed(.RIGHT) {a.cursor += 1}
	if key_pressed(.LEFT) {a.cursor -= 1}
	if key_pressed(.DOWN) {a.cursor += 3}
	if key_pressed(.UP) {a.cursor -= 3}
	a.cursor -= 9 * int(rl.GetMouseWheelMove())
	a.cursor = clamp(a.cursor, 0, n - 1)
	first := a.cursor / 9 * 9
	chosen := -1
	for i in first ..< min(first + 9, n) {
		s := a.deck.slides[i]
		r := to_screen_rect(v, {52 + f32(i % 3) * 398, 45 + f32(i % 9 / 3) * 222, 364, 204.75})
		draw_slide(&a.deck, {i, s.steps}, {r.x, r.y, r.width / SLIDER_WIDTH}, false, true)
		hover := rl.CheckCollisionPointRec(rl.GetMousePosition(), r)
		if hover || i == a.cursor {
			rl.DrawRectangleLinesEx(r, 3, hover ? rl.WHITE : rl.ORANGE)
		}
		if hover && rl.IsMouseButtonPressed(.LEFT) {chosen = i}
	}
	label := fmt.tprintf(
		"INDEX    %d / %d    %s    %s",
		a.cursor + 1,
		n,
		a.deck.slides[a.cursor].extra ? "REF" : "",
		a.deck.slides[a.cursor].id,
	)
	rl.DrawTextEx(a.deck.font, to_cstring(label), {v.x + 52 * v.k, v.y + 9 * v.k}, 23 * v.k, 0, rl.WHITE)
	if key_pressed(.ENTER) {chosen = a.cursor}
	if chosen >= 0 {go_to_slide(a, chosen)}
}

main :: proc() {
	path := "demo.slide"
	if len(os.args) > 1 {path = os.args[1]}
	rl.SetTraceLogLevel(.WARNING)
	rl.SetConfigFlags({.WINDOW_RESIZABLE, .WINDOW_ALWAYS_RUN, .MSAA_4X_HINT})
	rl.InitWindow(1152, 648, "Slider") //16:9
	defer rl.CloseWindow()
	rl.SetExitKey(.KEY_NULL)
	rl.SetTargetFPS(60)
	pointer := Arrow {
		scale   = 1,
		texture = load_arrow(),
	}
	defer rl.UnloadTexture(pointer.texture)
	a: Player
	defer free_deck(&a.deck)
	defer delete(a.history)
	defer delete(a.rejected)
	poll: f64 = -1
	frame := 0
	for !rl.WindowShouldClose() {
		defer free_all(context.temp_allocator)
		force := key_pressed(.R)
		if force || rl.GetTime() >= poll {
			reload_deck(&a, path, force)
			poll = rl.GetTime() + 0.5 //0.5f更新一次
		}
		if key_pressed(.F11) || key_pressed(.F) {rl.ToggleBorderlessWindowed()}
		if key_pressed(.ESCAPE) {
			if a.overview {
				a.overview = false
			} else if pointer.active {
				pointer.active = false
			} else {
				break
			}
		}
		w, h := f32(rl.GetScreenWidth()), f32(rl.GetScreenHeight())
		k := min(w / SLIDER_WIDTH, h / SLIDER_HEIGHT) //16:9
		v := View{(w - SLIDER_WIDTH * k) / 2, (h - SLIDER_HEIGHT * k) / 2, k}
		hide_cursor := false
		rl.BeginDrawing()
		rl.ClearBackground({13, 16, 22, 255})
		if len(a.deck.slides) > 0 {
			if key_pressed(.TAB) {
				a.overview = !a.overview
				a.cursor = a.pos.index
			}
			if a.overview {
				pointer.turning = false
				show_overview(&a, v)
			} else {
				hide_cursor = show_current_slide(&a, &pointer, v)
			}
		}
		if !hide_cursor && rl.IsCursorHidden() {rl.ShowCursor()}
		if a.issue.reason != "" {
			rl.DrawRectangle(0, 0, i32(w), 36, rl.MAROON)
			rl.DrawText(
				to_cstring(fmt.tprintf("Line %d  %s    [R] retry", a.issue.line, a.issue.reason)),
				10,
				8,
				20,
				rl.WHITE,
			)
		}
		rl.EndDrawing()
	}
}

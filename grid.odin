package slider

import "core:fmt"
import rl "vendor:raylib"

// 网格间距使用文稿坐标，线宽和刻度文字使用屏幕像素。
draw_grid :: proc(canvas: rl.Rectangle, scale: f32) {
	left := i32(canvas.x + 0.5)
	top := i32(canvas.y + 0.5)
	right := i32(canvas.x + canvas.width + 0.5)
	bottom := i32(canvas.y + canvas.height + 0.5)
	rl.BeginScissorMode(left, top, right-left, bottom-top)
	defer rl.EndScissorMode()

	text_color := rl.PINK

	//格线间隔步长
	stride:=50	

	for x := 0; x < SLIDER_WIDTH; x += stride {
		screen_x := left + i32(f32(x)*scale + 0.5)
		rl.DrawLine(screen_x, top, screen_x, bottom, rl.PINK)
		if x%stride == 0 && scale >= 0.4 {
			rl.DrawText(to_cstring(fmt.tprintf("%d", x)), screen_x+4, top+4, 10, text_color)
		}
	}
	for y := stride; y < SLIDER_HEIGHT; y += stride {
		screen_y := top + i32(f32(y)*scale + 0.5)
		rl.DrawLine(left, screen_y, right, screen_y, rl.PINK)
		if y%stride == 0 && scale >= 0.4 {
			rl.DrawText(to_cstring(fmt.tprintf("%d", y)), left+4, screen_y+3, 10, text_color)
		}
	}
}

draw_crosshair :: proc(canvas: rl.Rectangle, scale: f32, mouse: rl.Vector2) {
	right := canvas.x + canvas.width
	bottom := canvas.y + canvas.height
	color := rl.Color{255, 85, 34, 255}
	rl.DrawLineV({canvas.x, mouse.y}, {right, mouse.y}, color)
	rl.DrawLineV({mouse.x, canvas.y}, {mouse.x, bottom}, color)

	// 减去窗口留白，再换算到 1280 × 720 画布。
	x := int((mouse.x - canvas.x)/scale + 0.5)
	y := int((mouse.y - canvas.y)/scale + 0.5)
	label := to_cstring(fmt.tprintf("X %d   Y %d", x, y))
	width := rl.MeasureText(label, 20) + 16
	height :: 32
	if canvas.width < f32(width) || canvas.height < height {return}

	// 靠近右边或下边时，把读数移到鼠标另一侧。
	left := i32(mouse.x) + 16
	top := i32(mouse.y) + 18
	if left + width > i32(right) {left = max(i32(canvas.x), i32(mouse.x)-width-12)}
	if top + height > i32(bottom) {top = max(i32(canvas.y), i32(mouse.y)-height-12)}
	rl.DrawRectangle(left, top, width, height, {15, 26, 38, 235})
	rl.DrawText(label, left+8, top+6, 20, rl.WHITE)
}

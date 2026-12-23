package slider

import "core:math"
import rl "vendor:raylib"

// 轴心在三角形尖头处
Arrow :: struct {
    texture: rl.Texture2D,
    active, turning: bool,
    pivot: rl.Vector2,
    angle, scale: f32,
}

update_arrow :: proc(arrow: ^Arrow, mouse: rl.Vector2, pressed, down: bool, wheel: f32, dt: f32) {
	arrow.scale = clamp(arrow.scale + wheel * 0.1, 0.4, 3)

	// 按下时固定尖端，松开后继续跟随鼠标。
	if pressed {arrow.turning = true}
	if !down {arrow.turning = false}
	if pressed || !arrow.turning {
		arrow.pivot = mouse
		return
	}

	// 鼠标靠近尖端时方向不稳定，忽略小范围抖动。
	delta := arrow.pivot - mouse
	if delta.x * delta.x + delta.y * delta.y < 18 * 18 {return}

	// 取最短旋转方向，同时限制每帧的转角。
	target := math.atan2(delta.y, delta.x)
	diff := target - arrow.angle
	turn := math.atan2(math.sin(diff), math.cos(diff))
	limit := 5 * dt
	arrow.angle += clamp(turn * (1 - math.exp(-12 * dt)), -limit, limit)
}

load_arrow :: proc() -> rl.Texture2D {
    png :: #load("assets/arrow.png", []u8)
    image := rl.LoadImageFromMemory(".png", raw_data(png), i32(len(png)))
    defer rl.UnloadImage(image)
    texture := rl.LoadTextureFromImage(image)
    if !rl.IsTextureValid(texture) do panic("Failed to load arrow.png")  
    //生成不同尺寸的多级纹理
    rl.GenTextureMipmaps(&texture)
    // 避免纹理过滤时从对侧采样，导致箭头尖端出现杂线。
    rl.SetTextureWrap(texture, .CLAMP)
    rl.SetTextureFilter(texture, .TRILINEAR)
    return texture
}

draw_arrow :: proc(a: Arrow, v: View) {
    tip := rl.Vector2{v.x,v.y} + a.pivot*v.k
    // 四倍分辨率的 PNG 在箭头尖端外预留了 64 个透明像素。
    w := 184*a.scale*v.k
    h := w*f32(a.texture.height)/f32(a.texture.width)
    src := rl.Rectangle{0,0,f32(a.texture.width),f32(a.texture.height)}
    rl.DrawTexturePro(a.texture, src, {tip.x,tip.y,w,h}, {w-16*a.scale*v.k,h/2}, a.angle*180/math.PI, rl.WHITE)
}

show_current_slide :: proc(a: ^Player,p: ^Arrow,v: View) -> bool {
    if key_pressed(.A) || rl.IsMouseButtonPressed(.MIDDLE) {
        p.active = !p.active
        p.turning = false
    }
    right := rl.IsMouseButtonPressed(.RIGHT)
    if key_pressed(.BACKSPACE) || (!p.active && right) {
        go_back(a)
    } else if key_pressed(.HOME) {
        a.pos = {}
        clear(&a.history)
    } else if key_pressed(.RIGHT) || key_pressed(.SPACE) || key_pressed(.PAGE_DOWN) {
        move_one_step(&a.deck,&a.pos,1)
    } else if key_pressed(.LEFT) || key_pressed(.PAGE_UP) {
        move_one_step(&a.deck,&a.pos,-1)
    }
    mouse := rl.GetMousePosition()
    canvas := to_screen_rect(v, {0, 0, SLIDER_WIDTH, 720})
    focused := v.k > 0 && rl.IsWindowFocused()
    inside := focused && rl.CheckCollisionPointRec(mouse, canvas)
    link := draw_slide(&a.deck, a.pos, v, inside && !p.active)
    if a.deck.grid && v.k > 0 {
        draw_grid(canvas, v.k)
        if inside {
            draw_crosshair(canvas, v.k, mouse)
        }
    }
    clicked := rl.IsMouseButtonPressed(.LEFT)

    if !p.active {
        if !inside || !clicked {return false}
        if link >= 0 {
            go_to_slide(a, link)
        } else {
            move_one_step(&a.deck, &a.pos, 1)
        }
        return false
    }

    // 拖动时允许鼠标离开画布，直到松开左键。
    down := rl.IsMouseButtonDown(.LEFT)
    dragging := focused && p.turning && down
    if !inside && !dragging {
        p.turning = false
        return false
    }

    point := (mouse - rl.Vector2{v.x, v.y}) / v.k
    update_arrow(p, point, clicked, down, rl.GetMouseWheelMove(), rl.GetFrameTime())
    draw_arrow(p^, v)
    if inside && !rl.IsCursorHidden() {rl.HideCursor()}
    return inside
}

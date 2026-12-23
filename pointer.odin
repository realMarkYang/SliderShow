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

aim :: proc(a: ^Arrow, at: rl.Vector2, press, down: bool, wheel: f32, dt: f32) {
    if press { a.turning = true }
    if !down { a.turning = false }
    if press || !a.turning { a.pivot = at }
    if a.turning {
        // Only the direction changes while the button holds the tip in place.
        delta := a.pivot-at
        if delta.x*delta.x+delta.y*delta.y >= 18*18 {
            diff := math.atan2(delta.y,delta.x) - a.angle
            turn := math.atan2(math.sin(diff),math.cos(diff))
            limit := 5*dt
            a.angle += clamp(turn*(1-math.exp(-12*dt)),-limit,limit)
        }
    }
    a.scale = clamp(a.scale+wheel*0.1,0.4,3)
}

//加载箭头Texture
load_arrow :: proc() -> rl.Texture2D {
    png :: #load("assets/arrow.png", []u8)
    image := rl.LoadImageFromMemory(".png", raw_data(png), i32(len(png)))
    defer rl.UnloadImage(image)
    texture := rl.LoadTextureFromImage(image)
    if !rl.IsTextureValid(texture) do panic("Failed to load arrow.png")  
    //生成不同尺寸的多级纹理
    rl.GenTextureMipmaps(&texture)
    // Keep filtering at the transparent tip from sampling the opaque tail.
    rl.SetTextureWrap(texture, .CLAMP)
    rl.SetTextureFilter(texture, .TRILINEAR)
    return texture
}

draw_arrow :: proc(a: Arrow, v: View) {
    tip := rl.Vector2{v.x,v.y} + a.pivot*v.k
    // The 4x PNG includes 64 transparent pixels beyond the tip.
    w := 184*a.scale*v.k
    h := w*f32(a.texture.height)/f32(a.texture.width)
    src := rl.Rectangle{0,0,f32(a.texture.width),f32(a.texture.height)}
    rl.DrawTexturePro(a.texture, src, {tip.x,tip.y,w,h}, {w-16*a.scale*v.k,h/2}, a.angle*180/math.PI, rl.WHITE)
}

present :: proc(a: ^Player,p: ^Arrow,v: View) -> bool {
    if key(.A) || rl.IsMouseButtonPressed(.MIDDLE) {
        p.active = !p.active
        p.turning = false
    }
    right := rl.IsMouseButtonPressed(.RIGHT)
    if key(.BACKSPACE) || (!p.active && right) {
        back(a)
    } else if key(.HOME) {
        a.pos = {}
        clear(&a.history)
    } else if key(.RIGHT) || key(.SPACE) || key(.PAGE_DOWN) {
        advance(&a.deck,&a.pos,1)
    } else if key(.LEFT) || key(.PAGE_UP) {
        advance(&a.deck,&a.pos,-1)
    }
    mouse := rl.GetMousePosition()
    inside := v.k>0 && rl.IsWindowFocused() && rl.CheckCollisionPointRec(mouse,rect(v,{0,0,1280,720}))
    dest := draw_slide(&a.deck,a.pos,v,inside && !p.active)
    click := rl.IsMouseButtonPressed(.LEFT)
    if !p.active {
        if inside && click {
            if dest>=0 { jump(a,dest) } else { advance(&a.deck,&a.pos,1) }
        }
        return false
    }
    dragging := p.turning && rl.IsMouseButtonDown(.LEFT) && rl.IsWindowFocused() && v.k>0
    if inside || dragging {
        at := (mouse-rl.Vector2{v.x,v.y})/v.k
        aim(p,at,click,rl.IsMouseButtonDown(.LEFT),rl.GetMouseWheelMove(),rl.GetFrameTime())
        draw_arrow(p^,v)
    } else {
        p.turning = false
    }
    if inside {
        if !rl.IsCursorHidden() { rl.HideCursor() }
    }
    return inside
}

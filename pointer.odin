package slider

import "core:math"
import "core:strconv"
import "core:strings"
import rl "vendor:raylib"

// The pivot is the tip, in slide coordinates.
Arrow :: struct {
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

Arrow_Shape :: struct {
    points: [256]rl.Vector2,
    count: int,
    fill: rl.Color,
}

// One clockwise path with absolute, space-separated M/L/Q/Z commands.
// The SVG origin is the tip. Flatten curves once, without a raster texture.
load_arrow :: proc() -> Arrow_Shape {
    svg :: #load("assets/arrow.svg", string)
    attr :: proc(src, key: string) -> string {
        i := strings.index(src,key)
        assert(i >= 0)
        tail := src[i+len(key):]
        return tail[:strings.index(tail,"\"")]
    }
    point :: proc(s: ^string) -> rl.Vector2 {
        x,ok_x := strconv.parse_int(word(s))
        y,ok_y := strconv.parse_int(word(s))
        assert(ok_x && ok_y)
        return {f32(x),f32(y)}
    }
    shape: Arrow_Shape
    color,ok := rgb(attr(svg," fill=\""))
    assert(ok)
    shape.fill = color
    path := attr(svg," d=\"")
    for path != "" {
        cmd := word(&path)
        switch cmd {
        case "M","L":
            shape.points[shape.count] = point(&path)
            shape.count += 1
        case "Q":
            start := shape.points[shape.count-1]
            control := point(&path)
            finish := point(&path)
            for j in 1..=16 {
                t := f32(j)/16
                u := 1-t
                shape.points[shape.count] = start*(u*u)+control*(2*u*t)+finish*(t*t)
                shape.count += 1
            }
        case "Z": return shape
        case: panic("Unsupported arrow SVG path command")
        }
    }
    panic("Expected closed arrow SVG path")
}

Arrow_Frame :: struct {tip,along,across: rl.Vector2}

arrow_frame :: proc(a: Arrow,v: View) -> Arrow_Frame {
    along := rl.Vector2{math.cos(a.angle),math.sin(a.angle)}*a.scale*v.k
    return {rl.Vector2{v.x,v.y}+a.pivot*v.k,along,{-along.y,along.x}}
}

arrow_point :: proc(f: Arrow_Frame,p: rl.Vector2) -> rl.Vector2 {
    return f.tip+f.along*p.x+f.across*p.y
}

draw_arrow :: proc(a: Arrow,v: View) {
    rl.BeginScissorMode(i32(v.x),i32(v.y),i32(1280*v.k+0.5),i32(720*v.k+0.5))
    defer rl.EndScissorMode()
    @(static) shape: Arrow_Shape
    if shape.count == 0 { shape = load_arrow() }
    f := arrow_frame(a,v)
    centre := arrow_point(f,{-60,0})
    last := arrow_point(f,shape.points[shape.count-1])
    for p in shape.points[:shape.count] {
        next := arrow_point(f,p)
        rl.DrawTriangle(centre,next,last,shape.fill)
        last = next
    }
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

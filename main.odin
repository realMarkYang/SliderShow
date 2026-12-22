package slider

import "core:fmt"
import "core:os"
import rl "vendor:raylib"

Player :: struct {
    deck: Deck,
    pos: Position,
    history: [dynamic]Position,
    overview: bool,
    cursor: int,
    issue: Problem,
    rejected: []byte,
}

reload :: proc(a: ^Player,path: string,force: bool) {
    data,err := os.read_entire_file(path,context.allocator)
    if err != nil { a.issue = {0,"Cannot open deck"}; return }
    install(a,path,data,force)
}

// Takes ownership of data, including failed edits.
install :: proc(a: ^Player,path: string,data: []byte,force: bool) {
    if !force && len(data)>0 {
        if string(data)==string(a.deck.source) {
            a.issue = {}
            delete(a.rejected)
            a.rejected = nil
            delete(data)
            return
        }
        if string(data)==string(a.rejected) && a.issue.line>0 { delete(data); return }
    }
    delete(a.rejected)
    a.rejected = nil
    next := Deck{source=data}
    a.issue = parse(&next)
    if a.issue.reason == "" { a.issue = prepare(&next,path) }
    if a.issue.reason != "" {
        a.rejected = data
        next.source = nil
        dispose(&next)
        fmt.eprintln(path,a.issue.line,a.issue.reason)
        return
    }
    // Rebind bookmarks by identifier before releasing the old source buffer.
    if len(a.deck.slides)>0 {
        kept := 0
        for p in a.history {
            i := lookup(&next,a.deck.slides[p.index].id)
            if i>=0 {
                a.history[kept] = {i,min(p.step,next.slides[i].steps)}
                kept += 1
            }
        }
        resize(&a.history,kept)
        i := lookup(&next,a.deck.slides[a.pos.index].id)
        if i<0 { a.pos = {} } else { a.pos = {i,min(a.pos.step,next.slides[i].steps)} }
    }
    dispose(&a.deck)
    a.deck = next
    a.cursor = a.pos.index
}

jump :: proc(a: ^Player,i: int) {
    if i != a.pos.index {
        append(&a.history,a.pos)
        a.pos = {i,0}
    }
    a.overview = false
}

back :: proc(a: ^Player) {
    if len(a.history)>0 { a.pos = pop(&a.history) } else { advance(&a.deck,&a.pos,-1) }
}

key :: rl.IsKeyPressed

grid :: proc(a: ^Player,v: View) {
    n := len(a.deck.slides)
    if key(.RIGHT) { a.cursor += 1 }
    if key(.LEFT) { a.cursor -= 1 }
    if key(.DOWN) { a.cursor += 3 }
    if key(.UP) { a.cursor -= 3 }
    a.cursor -= 9*int(rl.GetMouseWheelMove())
    a.cursor = clamp(a.cursor,0,n-1)
    first := a.cursor/9*9
    chosen := -1
    for i in first..<min(first+9,n) {
        s := a.deck.slides[i]
        r := rect(v,{52+f32(i%3)*398,45+f32(i%9/3)*222,364,204.75})
        draw_slide(&a.deck,{i,s.steps},{r.x,r.y,r.width/1280},false,true)
        hover := rl.CheckCollisionPointRec(rl.GetMousePosition(),r)
        if hover || i==a.cursor {
            rl.DrawRectangleLinesEx(r,3,hover ? rl.WHITE : rl.ORANGE)
        }
        if hover && rl.IsMouseButtonPressed(.LEFT) { chosen = i }
    }
    label := fmt.tprintf("INDEX    %d / %d    %s    %s",a.cursor+1,n,a.deck.slides[a.cursor].extra ? "REF" : "",a.deck.slides[a.cursor].id)
    rl.DrawTextEx(a.deck.font,cs(label),{v.x+52*v.k,v.y+9*v.k},23*v.k,0,rl.WHITE)
    if key(.ENTER) { chosen = a.cursor }
    if chosen>=0 { jump(a,chosen) }
}

main :: proc() {
    path := "demo.slide"
    if len(os.args)>1 { path = os.args[1] }
    preview := len(os.args)>2 && os.args[2]=="--preview"
    rl.SetTraceLogLevel(.WARNING)
    rl.SetConfigFlags({.WINDOW_RESIZABLE,.WINDOW_ALWAYS_RUN,.MSAA_4X_HINT})
    if preview { rl.SetConfigFlags({.WINDOW_HIDDEN}) }
    rl.InitWindow(1152,648,"Slider")
    defer rl.CloseWindow()
    rl.SetExitKey(.KEY_NULL)
    rl.SetTargetFPS(60)
    pointer := Arrow{scale=1}
    a: Player
    defer dispose(&a.deck)
    defer delete(a.history)
    defer delete(a.rejected)
    poll: f64 = -1
    frame := 0
    for !rl.WindowShouldClose() {
        defer free_all(context.temp_allocator)
        force := key(.R)
        if force || rl.GetTime()>=poll {
            reload(&a,path,force)
            poll = rl.GetTime()+0.35
        }
        if key(.F11) || key(.F) { rl.ToggleBorderlessWindowed() }
        if key(.ESCAPE) {
            if a.overview { a.overview=false } else if pointer.active { pointer.active=false } else { break }
        }
        w,h := f32(rl.GetScreenWidth()),f32(rl.GetScreenHeight())
        k := min(w/1280,h/720)
        v := View{(w-1280*k)/2,(h-720*k)/2,k}
        hiding := false
        rl.BeginDrawing()
        rl.ClearBackground({13,16,22,255})
        if len(a.deck.slides)>0 {
            if key(.TAB) { a.overview = !a.overview; a.cursor = a.pos.index }
            if a.overview {
                pointer.turning=false
                grid(&a,v)
            } else {
                hiding = present(&a,&pointer,v)
            }
        }
        if !hiding && rl.IsCursorHidden() { rl.ShowCursor() }
        if a.issue.reason!="" {
            rl.DrawRectangle(0,0,i32(w),36,rl.MAROON)
            rl.DrawText(cs(fmt.tprintf("Line %d  %s    [R] retry",a.issue.line,a.issue.reason)),10,8,20,rl.WHITE)
        }
        rl.EndDrawing()
        if preview {
            if a.issue.reason!="" { os.exit(1) }
            if frame==1 { rl.TakeScreenshot("cover.png"); a.overview=true }
            if frame==3 { rl.TakeScreenshot("index.png"); break }
            frame+=1
        }
    }
}

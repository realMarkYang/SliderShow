package slider

import "core:os"
import "core:strings"
import "core:path/filepath"
import rl "vendor:raylib"

cs :: proc(t: string) -> cstring {
    return strings.clone_to_cstring(t,context.temp_allocator)
}

prepare :: proc(d: ^Deck, path: string) -> Problem {
    for s in d.slides {
        for it in s.items {
            if it.kind != .Image && it.kind != .Tile { continue }
            if it.value in d.images { continue }
            file, _ := filepath.join({filepath.dir(path),it.value},context.temp_allocator)
            data,err := os.read_entire_file(file,context.temp_allocator)
            if err != nil || len(data)==0 { return {it.line,"Cannot read image"} }
            img := rl.LoadImageFromMemory(cs(filepath.ext(file)),raw_data(data),i32(len(data)))
            if img.data == nil { return {it.line,"Cannot decode image"} }
            tex := rl.LoadTextureFromImage(img)
            rl.UnloadImage(img)
            if !rl.IsTextureValid(tex) { return {it.line,"Cannot upload image"} }
            rl.SetTextureFilter(tex,.BILINEAR)
            rl.SetTextureWrap(tex,.REPEAT)
            d.images[it.value] = tex
        }
    }
    seen := make(map[rune]bool,context.temp_allocator)
    chars := make([dynamic]rune,context.temp_allocator)
    for i in 32..=126 { append(&chars,rune(i)) }
    for c in string(d.source) {
        if c > 126 && !(c in seen) {
            seen[c] = true
            append(&chars,c)
        }
    }
    font: cstring = "C:/Windows/Fonts/simhei.ttf"
    if rl.FileExists("font.ttf") { font = "font.ttf" }
    if !rl.FileExists(font) { return {0,"Provide font.ttf in working directory"} }
    d.font_path = font
    px := len(chars)>1000 ? i32(40) : i32(80)
    d.font = rl.LoadFontEx(font,px,raw_data(chars),i32(len(chars)))
    if !rl.IsFontValid(d.font) || d.font.texture.id == rl.GetFontDefault().texture.id {
        d.font = {}
        return {0,"Cannot load font"}
    }
    rl.GenTextureMipmaps(&d.font.texture)
    rl.SetTextureFilter(d.font.texture,.TRILINEAR)
    return {}
}

clear_fonts :: proc(d: ^Deck) {
    for _,f in d.fonts { rl.UnloadFont(f) }
    delete(d.fonts)
    d.fonts = nil
}

// Build only the glyphs used at this screen size. Keep the shared atlas for thumbnails.
screen_font :: proc(d: ^Deck, px: i32) -> rl.Font {
    if px < 8 || px > 512 { return d.font }
    if f,ok := d.fonts[px]; ok { return f }
    seen := make(map[rune]bool,context.temp_allocator)
    chars := make([dynamic]rune,context.temp_allocator)
    for slide in d.slides {
        for item in slide.items {
            if item.kind != .Text || i32(item.size*d.scale+0.5) != px { continue }
            for ch in item.value {
                if !(ch in seen) {
                    seen[ch] = true
                    append(&chars,ch)
                }
            }
        }
    }
    if (len(chars)+2)*int(px)*int(px) > 4*1024*1024 { return d.font }
    if !('?' in seen) { append(&chars,'?') }
    if !(' ' in seen) { append(&chars,' ') }
    f := rl.LoadFontEx(d.font_path,px,raw_data(chars),i32(len(chars)))
    if !rl.IsFontValid(f) || f.texture.id == rl.GetFontDefault().texture.id { return d.font }
    rl.SetTextureFilter(f.texture,.POINT)
    d.fonts[px] = f
    return f
}

View :: struct {x,y,k: f32}
rect :: proc(v: View,r: rl.Rectangle) -> rl.Rectangle {
    return {v.x+v.k*r.x,v.y+v.k*r.y,v.k*r.width,v.k*r.height}
}

draw_slide :: proc(d: ^Deck,p: Position,v: View,interactive: bool, thumbnail := false) -> int {
    s := d.slides[p.index]
    area := rect(v,{0,0,1280,720})
    rl.BeginScissorMode(i32(v.x),i32(v.y),i32(area.width+0.5),i32(area.height+0.5))
    defer rl.EndScissorMode()
    rl.DrawRectangleRec(area,s.bg)
    if !thumbnail && d.scale != v.k {
        clear_fonts(d)
        d.scale = v.k
    }
    bounds := make([dynamic]rl.Rectangle,context.temp_allocator)
    target := -1
    for it in s.items {
        if it.step>p.step { continue }
        r := rect(v,it.rect)
        switch it.kind {
        case .Text:
            size := it.size*v.k
            f := d.font
            if !thumbnail {
                size = max(1,f32(i32(size+0.5)))
                f = screen_font(d,i32(size))
                r.x = f32(i32(r.x+0.5))
                r.y = f32(i32(r.y+0.5))
            }
            label := cs(it.value)
            rl.DrawTextEx(f,label,{r.x,r.y},size,0,it.color)
            if d.debug {
                extent := rl.MeasureTextEx(f,label,size,0)
                r.width,r.height = extent.x,extent.y
            }
        case .Disc: rl.DrawCircleV({r.x,r.y},r.width,it.color)
        case .Box: rl.DrawRectangleRec(r,it.color)
        case .Link:
            if interactive && rl.CheckCollisionPointRec(rl.GetMousePosition(),r) {
                rl.DrawRectangleLinesEx(r,2,rl.WHITE)
                target = lookup(d,it.value)
            }
        case .Image,.Tile:
            t := d.images[it.value]
            src := rl.Rectangle{0,0,f32(t.width),f32(t.height)}
            if it.kind == .Tile {
                src.width = it.rect.width
                src.height = it.rect.height
            } else {
                k := min(r.width/src.width,r.height/src.height)
                r.x += (r.width-k*src.width)/2
                r.y += (r.height-k*src.height)/2
                r.width = k*src.width
                r.height = k*src.height
            }
            rl.DrawTexturePro(t,src,r,{},0,rl.WHITE)
        }
        if d.debug {
            if it.kind == .Disc { r = {r.x-r.width,r.y-r.width,2*r.width,2*r.width} }
            append(&bounds,r)
        }
    }
    for b in bounds {
        rl.DrawRectangleLinesEx(b,1,{255,0,145,255})
    }
    return target
}



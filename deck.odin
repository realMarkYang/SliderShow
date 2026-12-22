package slider

import "core:strings"
import "core:strconv"
import rl "vendor:raylib"

Kind :: enum {Text, Box, Disc, Link, Image, Tile}
Item :: struct {
    kind: Kind,
    rect: rl.Rectangle,
    size: f32,
    color: rl.Color,
    value: string,
    step, line: int,
}
Slide :: struct {
    id: string,
    extra: bool,
    bg: rl.Color,
    steps: int,
    items: [dynamic]Item,
}
Deck :: struct {
    source: []byte,
    slides: [dynamic]Slide,
    images: map[string]rl.Texture2D,
    font: rl.Font,
    debug: bool,
    fonts: map[i32]rl.Font,
    scale: f32,
    font_path: cstring,
}
Problem :: struct {line: int, reason: string}

dispose :: proc(d: ^Deck) {
    for &s in d.slides { delete(s.items) }
    for _, tex in d.images { rl.UnloadTexture(tex) }
    delete(d.images)
    if d.font.texture.id != 0 { rl.UnloadFont(d.font) }
    clear_fonts(d)
    delete(d.slides)
    delete(d.source)
    d^ = {}
}

lookup :: proc(d: ^Deck, id: string) -> int {
    for s,i in d.slides { if s.id == id { return i } }
    return -1
}

word :: proc(rest: ^string) -> string {
    for ch,i in rest^ {
        if ch == ' ' || ch == '\t' || ch == '\r' || ch == '\n' {
            part := rest^[:i]
            rest^ = strings.trim_space(rest^[i:])
            return part
        }
    }
    part := rest^
    rest^ = ""
    return part
}

rgb :: proc(input: string) -> (rl.Color, bool) {
    token := strings.trim_prefix(input,"#")
    if len(token) != 6 { return {}, false }
    n: u32
    for c in token {
        n *= 16
        switch {
        case c >= '0' && c <= '9': n += u32(c-'0')
        case c >= 'a' && c <= 'f': n += u32(c-'a'+10)
        case c >= 'A' && c <= 'F': n += u32(c-'A'+10)
        case: return {}, false
        }
    }
    return {u8(n>>16),u8(n>>8),u8(n),255}, true
}

// A separated # introduces a comment. Keep embedded hashes and #RRGGBB.
uncomment :: proc(raw: string) -> string {
    s := strings.trim_space(raw)
    for c,i in s {
        if c != '#' { continue }
        if i==0 { return "" }
        if s[i-1]!=' ' && s[i-1]!='\t' { continue }
        if i+7<=len(s) && (i+7==len(s) || s[i+7]==' ' || s[i+7]=='\t') {
            if _,ok := rgb(s[i+1:i+7]); ok { continue }
        }
        return strings.trim_space(s[:i])
    }
    return s
}

parse :: proc(d: ^Deck) -> Problem {
    src := strings.trim_prefix(string(d.source), "\uFEFF")
    colors := make(map[string]rl.Color,context.temp_allocator)
    resolve :: proc(token: string, palette: map[string]rl.Color) -> (rl.Color,bool) {
        if c,ok := palette[token]; ok { return c,true }
        return rgb(token)
    }
    line := 0
    s: ^Slide
    for raw in strings.split_lines_iterator(&src) {
        line += 1
        rest := uncomment(raw)
        if rest == "" || strings.has_prefix(rest,"//") { continue }
        cmd := word(&rest)
        if cmd == "--debug" {
            if rest != "" { return {line,"Unexpected argument"} }
            d.debug = true
            continue
        }
        if cmd == "color" {
            name := word(&rest)
            c,ok := rgb(rest)
            _,literal := rgb(name)
            if !ok || name=="" || literal || name in colors {
                return {line,"Expected color UNIQUE_NAME RRGGBB"}
            }
            colors[name] = c
            continue
        }
        if cmd == "slide" || cmd == "ref" {
            id := word(&rest)
            bg, ok := resolve(rest,colors)
            if !ok || id == "" { return {line,"Expected slide/ref ID COLOR"} }
            if lookup(d,id) >= 0 { return {line,"Duplicate slide ID"} }
            if cmd == "ref" && len(d.slides)==0 { return {line,"Start with a slide"} }
            append(&d.slides, Slide{id=id,extra=cmd=="ref",bg=bg})
            s = &d.slides[len(d.slides)-1]
            continue
        }
        if s == nil { return {line,"Expected slide ID RRGGBB"} }
        it := Item{step=s.steps,line=line}
        count := 4
        switch cmd {
        case "pause":
            if rest != "" { return {line,"Unexpected argument"} }
            s.steps += 1
            continue
        case "text": it.kind = .Text; count = 3
        case "disc": it.kind = .Disc; count = 3
        case "box": it.kind = .Box
        case "link": it.kind = .Link
        case "image": it.kind = .Image
        case "tile": it.kind = .Tile
        case: return {line,"Unknown command"}
        }
        a: [4]f32
        for i in 0..<count {
            v,ok := strconv.parse_int(word(&rest))
            if !ok || v < -10000 || v > 10000 || (i>=2 && v<=0) {
                return {line,"Check coordinates and positive sizes"}
            }
            a[i] = f32(v)
        }
        it.rect = {a[0],a[1],a[2],a[3]}
        it.size = a[2]
        if it.kind == .Text || it.kind == .Disc || it.kind == .Box {
            color,ok := resolve(word(&rest),colors)
            if !ok { return {line,"Expected RGB hex or defined color name"} }
            it.color = color
        }
        if it.kind == .Disc || it.kind == .Box {
            if rest != "" { return {line,"Unexpected argument"} }
        } else if rest == "" { return {line,"Missing text, path or target"} }
        it.value = rest
        append(&s.items,it)
    }
    if s == nil { return {1,"Empty deck"} }
    for slide in d.slides {
        for it in slide.items {
            if it.kind == .Link && lookup(d,it.value)<0 { return {it.line,"Unknown link target"} }
        }
    }
    return {}
}

Position :: struct {index,step: int}
advance :: proc(d: ^Deck, p: ^Position, dir: int) {
    s := d.slides[p.index]
    if 0 <= p.step+dir && p.step+dir <= s.steps {
        p.step += dir
        return
    }
    if s.extra { return }
    for i := p.index+dir; i>=0 && i<len(d.slides); i+=dir {
        if !d.slides[i].extra {
            p^ = {i,dir>0 ? 0 : d.slides[i].steps}
            return
        }
    }
}






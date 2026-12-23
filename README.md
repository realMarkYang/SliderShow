# Slider

在项目目录双击 slider.exe，或在 PowerShell 运行 `.\slider.exe demo.slide`。复制 demo.slide 后可以用自己的路径启动。字体使用编译时嵌入的思源黑体。

第三张主线页可以点橙色区域进入资料页。按 Backspace 回去。直接按空格会跳过资料页。

## 宽箭头演示

箭头使用透明 PNG `assets/arrow.png`，编译时嵌入可执行文件。替换时请让箭头朝右，使用 736 × 472 的画布，尖端垂直居中，右侧留 64 像素透明空间，然后重新编译。

放映时按 A，深青色圆角箭头会替代画布内的系统光标，箭尖跟随鼠标。按住左键时，箭尖固定在按下的位置，拖动鼠标只能绕该点旋转。松开左键，箭尖立即回到当前鼠标位置，保留方向并继续跟随。滚轮向上放大，向下缩小，范围为原始大小的 40% 到 300%。再按 A 隐藏箭头，恢复系统光标和鼠标翻页、链接操作。中键也能切换箭头模式，Esc 可退出箭头模式。键盘翻页始终可用。

## 操作

- 空格、→、Page Down、左键空白处前进。←、Page Up 后退。Home 回开头并清空跳转历史。
- Tab 切换总览。方向键选择，滚轮每次移动九页，回车或点击跳转。缩略图显示所有步骤。
- 鼠标右键或 Backspace 返回上一个跳转点，历史为空时后退一步。
- F 或 F11 切换无边框全屏。Esc 关闭总览或退出。
- 每 350 毫秒检查文本改动。解析失败会标出错误行，继续显示原稿。只修改图片或字体时按 R 重载。

## .slide 文稿语法

Slider 使用自定义的纯文本格式。用文本编辑器打开 `demo.slide`，以 UTF-8 保存。每行写一条指令，指令名用小写，参数用空格或 Tab 隔开。空行只用于排版，**遇到下一条 `slide` 或 `ref` 才换页**。

### 先写一页

把下面两行保存为 `hello.slide`，在项目目录运行 `.\slider.exe hello.slide`。

```text
slide intro F5F2E9
text 80 120 64 00533C "你好，Slider"
```

第一行创建名为 `intro` 的主线页，背景色是 `F5F2E9`。第二行从左往右这样读：

| 内容 | 作用 |
| --- | --- |
| `text` | 画一行文字 |
| `80 120` | 文字左上角距画布左边 80、上边 120 |
| `64` | 字号 |
| `00533C` | 墨绿色文字 |
| `"你好，Slider"` | 颜色之后的整段正文，可以包含空格，必须加双引号 |

试着把 `120` 改成 `240` 并保存，文字会下移 120 个单位。保持页面 ID 不变，热更新后就能留在同一页。

### 全部指令

下表中的中文参数和 ID 都要换成实际值。第一页必须用 `slide`，之前可写 `define`、`--debug` 和 `--grid`。

| 写法 | 示例 | 效果 |
| --- | --- | --- |
| `slide ID 背景色` | `slide intro F5F2E9` | 新建正常翻页时会经过的主线页 |
| `ref ID 背景色` | `ref detail 172421` | 新建资料页，正常翻页时跳过，可从链接或总览进入 |
| `text X Y 字号 颜色 正文` | `text 80 90 56 182421 "第一章"` | 显示一行文字，换行需另写一条并调整 Y |
| `pause` | `pause` | 暂停显示后面的内容，下一次前进时揭示下一组，已有内容保留 |
| `box X Y 宽 高 颜色` | `box 80 300 340 86 F9B950` | 绘制实心矩形 |
| `disc 圆心X 圆心Y 半径 颜色` | `disc 640 360 100 00533C` | 在画布中心画半径为 100 的实心圆 |
| `image X Y 宽 高 路径` | `image 80 120 640 360 "cover.png"` | 等比缩放，完整居中放入指定区域 |
| `tile X Y 宽 高 路径` | `tile 0 0 1280 720 "cover.png"` | 按原图尺寸重复铺满区域，边缘裁剪 |
| `link X Y 宽 高 目标ID` | `link 80 300 340 86 detail` | 创建透明点击区域，指向已定义或稍后定义的页面 |

### 调试边框和命名颜色

```text
--debug
define paper #F5F2E9
define ink #181E1C
slide intro paper
text 80 90 56 ink "你好，Slider"
```

单独写一行 `--debug`，所有页和缩略图都会用粉色标出可见元素的边界，包括链接热区、圆的外接矩形和图片实际显示区域。边框上方显示文稿中的 (X, Y)，圆形显示圆心坐标。改为 `# --debug` 并保存即可关闭。

单独写一行 `--grid` 开启坐标网格，可与 `--debug` 同时使用。每 20 个逻辑单位画一条细线，每 100 个单位加深线条并标注坐标。鼠标进入画布时，十字线旁显示可直接写进文稿的 X、Y 坐标。总览不显示网格。

用 `define 名称 色值` 定义颜色，后面的背景、文字、矩形和圆都可引用。

放映时按窗口比例取整字号并对齐像素。缩略图、超出 8–512 像素的字号和字形过多的字号使用共享字体贴图。

### 坐标、颜色和路径

- 画布固定为 **1280 × 720**，窗口变化时等比缩放。左上角是 `0 0`，X 向右增加，Y 向下增加。除 `disc` 使用圆心外，其余绘制指令都用左上角定位。
- 用整数填写坐标和尺寸。坐标范围是 -10000 到 10000，宽、高、半径和字号范围是 1 到 10000。画布外的内容会被裁掉。后写的图形会盖住先写的内容。
- 颜色用六位十六进制 RGB，例如 `00533C` 和 `#00533C` 等效。
- 页面 ID 区分大小写，不能包含空格或 Tab。`slide` 和 `ref` 共用一套 ID，全文不能重名。
- 图片路径从文稿所在目录算起。表中的 `cover.png` 是示例文件名，请替换成实际图片路径。路径必须加双引号，例如 `image 0 0 640 360 "photos/first day.png"`。只替换图片文件时按 `R` 重新加载。

### 注释

```text
# 这一整行会被忽略
// 也可以这样写整行注释
slide code #F5F2E9  # 浅色背景
text 80 100 48 #00533C "C# 入门"
# pause
```

在引号外，行首或空白后的 `#` 和 `//` 表示注释。参数中的 `#RRGGBB` 保留为颜色。

### 分步显示和临时跳转的完整示例

把以下内容单独保存为 `talk.slide`，运行 `.\slider.exe talk.slide`。示例不需要外部图片。

```text
slide intro 152421
text 80 90 68 FFFFFF "从一个问题开始"
pause
box 80 300 340 86 F9B950
text 100 320 36 152421 "点击查看细节"
link 80 300 340 86 details

ref details F9B950
disc 640 300 150 152421
text 80 600 36 152421 "按 Backspace 返回"

slide end F5F2E9
text 80 120 64 00533C "回到主线"
```

1. 第一次按空格，出现按钮。底色由 `box` 绘制，文字由 `text` 绘制，`link` 的坐标和尺寸与底色相同。
2. 关闭宽箭头后点击按钮，进入 `details`。按 Backspace 回到刚才那一步，按钮仍然可见。
3. 再按空格，跳过资料页，直接进入 `end`。

### 保存后没有更新怎么办

先看窗口顶部的错误行号。重复 ID、找不到链接目标、颜色位数不对或图片路径错误都会让播放器保留上一次成功加载的文稿。修正并保存后会自动重试，也可以按 `R` 手动重载。

## Windows 构建

使用 Odin dev-2026-12 和随附的 vendor:raylib。正式构建无需单独的 DLL。测试使用动态链接以避开本机测试运行库的链接冲突。

```powershell
odin build . -out:slider.exe -o:speed -linker:lld
.\slider.exe demo.slide --preview
Copy-Item (Join-Path (odin root) 'vendor\raylib\windows\raylib.dll') .
odin test . -out:tests.exe -define:RAYLIB_SHARED=true
```

--preview 在工作目录覆盖 cover.png 和 index.png，分别为第一页初始状态和总览第一页。测试里的 Unknown command 是故意传入错误行来验证恢复逻辑。

## 设计参考

- [Jonathan Blow，Slideshow Program 1](https://www.youtube.com/watch?v=t2nkimbPphY)
- [第 2 集，文件格式、输入及配色](https://www.youtube.com/watch?v=H-QUTUyje1k)
- [第 5 集，图片平铺与窗口比例](https://www.youtube.com/watch?v=b1E3opNGmfY)
- [Rene Schallner 对直播中非线性演讲设计的记录](https://renerocks.ai/blog/why-bullets/)

本项目独立设计了文稿语法与快捷键，未验证与原版格式兼容。

## 宏与文本

用 `define 名称 参数` 定义颜色、字号或一组参数。宏名区分大小写，只能由英文字母、数字和下划线组成，首字符不能是数字。旧的 `color` 命令已停用。

```text
define paper #F5F2E9
define ink #181E1C
define title 72 ink
define heading 60 100 title

slide intro paper
text heading "Hello World"
text 60 220 32 ink "paper  # 标记 // 注释符号"
```

解析器按完整参数展开宏。例如，第一行标题等价于 `text 60 100 72 #181E1C "Hello World"`。双引号内的宏名、连续空格、`#` 和 `//` 都原样保留。请用一对英文双引号包围整段正文。

宏在定义时展开。先定义 ink，再定义 title，最后定义 heading。之后重新定义 ink，已有的 title 和 heading 仍保留原来的颜色。未定义的名称按原文保留，后续不会补做替换。

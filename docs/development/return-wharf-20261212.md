# 第一章邮运码头

这组六件民用模型给灯塔旁的信件、邮袋和小艇提供同一个可见去处。只在第一章港务场景展示，不写剧情进度，没有碰撞、寻路、资源或任务效果。灯塔、原拖船、工人和车辆继续沿用旧场景的行为。

## 使用与尺寸

[工厂](../../godot/scripts/harbor/wharf_props.gd) 暴露 `populate(stage, chapter, apply_finishes)` 与 `place(parent, kind, at, yaw)`。前者只在第一章生成一套码头，重复调用复用已生成的节点。缺少任一可选模型则整组跳过，保留原始港口。后者放置单件，失败返回 `null`，角度以弧度计。每个模型一张网格，法线朝外，使用原有港口的木材、涂层、陶瓦等材质处理。无外部贴图、骨骼或动画，使用 Godot 的导入 LOD。

| 模型 ID | 内容 | 原点 | 三角形 | 材质表面 |
| --- | --- | --- | ---: | ---: |
| `post_shelter` | 条纹雨棚、邮件台与暖灯 | 铺装面 | 1724 | 11 |
| `mail_box` | 有信封标志的投信箱 | 铺装面 | 404 | 6 |
| `mail_sacks` | 托盘与封签邮袋 | 铺装面 | 912 | 7 |
| `floating_pier` | 木板、灯塔色救生圈、手梯与盘绳 | 水线 | 2596 | 8 |
| `tide_gauge` | 红白水尺 | 水线 | 224 | 5 |
| `post_skiff` | 双桨邮艇与邮包 | 水线 | 734 | 8 |

合计 6594 个三角形、45 个材质表面，六份 GLB 合计 356316 字节。材质表面数量不代表实际绘制调用数。第一章地面高 0.65 米，水线为 0，模型正面朝 Godot 的 -Z。落点在灯塔一侧，栈桥中心为 (6.56, 0, -2.32)，小艇在其外侧，邮亭靠岸。复用时避开原工人在 Z = 1.16、X = -8.8 至 -4.06 的步道和 Z = 7.1 的货车路线。水尺置于栏杆外侧，邮袋与前柱留空。整组位置以工厂中的 `LAYOUT` 为准。

## 重建与验收

[Blender 构建脚本](../../scripts/build-return-wharf.py) 使用原创建模和灯塔既有色板，沿用项目许可。运行时仅重建 `godot/assets/world3d/return_wharf/` 下同名 GLB，另在 `output/return-wharf-20261212/` 保存单件模型、`manifest.json`、可编辑的 `return-wharf.blend` 和等距渲染 `wharf.png`。渲染用的底座、水面和灯光不装进游戏。

```powershell
& 'E:\blender\blender.exe' -b --factory-startup --python-exit-code 1 -P scripts/build-return-wharf.py
$Godot = 'D:\downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe'
& $Godot --headless --path godot --editor --import --quit
& $Godot --path godot --audio-driver Dummy --resolution 960x540 --script res://tests/wharf_props_review.gd
```

本机 Blender 5.2.0 LTS 导出，Godot 4.7.2 的 [GPU 验收](../../godot/tests/wharf_props_review.gd) 通过 77 项检查，覆盖加载、比例、原点、材质、场景切换等。在同一交付目录保存 `chapter-1.png` 原镜头和 `detail.png` 特写。现阶段属于可试玩的原创美术候选，未经过作者最终审美验收。

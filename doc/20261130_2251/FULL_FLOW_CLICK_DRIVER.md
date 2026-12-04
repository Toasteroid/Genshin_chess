# 真实像素点击全流程驱动（非 headless）

## 入口

- 驱动：game/scripts/testing/full_flow_click_driver.gd
- 演示场景：game/scenes/tests/full_flow_click_demo.tscn
- 流程数据：game/data/tests/full_flow_fairy_tutorial.json

启动：project_run(mode="custom", scene="res://scenes/tests/full_flow_click_demo.tscn")

## 点击等同性

驱动不调用 Input.warp_mouse()，不移动系统鼠标。
它在指定像素投递 InputEventMouseButton 的按下/抬起和 InputEventKey。
当前项目点击链使用 event.position，因此对 StoryView、Button、棋盘格点击是等效的。
不等效边界：如果未来代码读取 get_global_mouse_position() 或依赖真实系统鼠标 hover，需要单独处理。
AGENTS.md 与 CONVENTIONS.md 已固化：点击输入禁止读取 get_global_mouse_position()。

## 镜头/窗口坐标

画布坐标先经 Viewport.get_canvas_transform() 转换，再按窗口/视口比例换算为窗口像素。
技能按钮按 Control.get_global_rect() 中心换算，并跳过被底部 HUD 覆盖的靶子。

## 当前真实运行结果

真实运行妖精村：tutorial_1、tutorial_2、跟随沃雅妮莎、教学三第一/第二发、换弹、最后一发全部通过。
已到达 wave_1（愚人众入场后第一个目标“寻找一个合适位置的掩体”），
流程驱动显示 PASS，steps=51，targets=0。

截图：doc/20261130_2251/renders/full_flow_click_pass.png

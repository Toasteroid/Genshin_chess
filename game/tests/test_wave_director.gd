extends SceneTree
## 波次状态机守卫：开局只放第一波、清空后放下一波、重复上报幂等、非法触发被拒。
const WaveClass = preload("res://scripts/systems/campaign/wave_director.gd")
const ContractClass = preload("res://scripts/systems/campaign/level_contract.gd")
var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 波次状态机 ===")
	var contract = ContractClass.new()
	_check("关卡契约可加载", contract.load_from_file("res://data/battles/fairy_village_01.json"))
	var director = WaveClass.new()
	_check("从关卡契约建立波次（无错误：%s）" % "; ".join(director.errors), director.setup_from_contract(contract))
	_check("读到 3 个波次", director.waves.size() == 3)
	_check("开局剩余 3 波", director.remaining_wave_count() == 3)

	var events: Array = []
	director.wave_spawn_requested.connect(func(wave_id: int, units: Array) -> void: events.append([wave_id, units.size()]))
	var started: Array = director.start()
	_check("开局不刷第一波（flow_start：等战斗流程开始）", started.is_empty())
	_check("开局信号也没发", events.is_empty())
	director.mark_flow_started()
	var flow_started: Array = director.drain_ready()
	_check("进入战斗流程后放第一波", flow_started.size() == 1 and int(flow_started[0]["id"]) == 1)
	_check("第一波带 6 个单位", (flow_started[0]["units"] as Array).size() == 6)
	_check("信号也发了第一波", events.size() == 1 and int(events[0][0]) == 1)
	director.mark_spawned(1)
	_check("登记刷出后再次 drain 不会重复放第一波", director.drain_ready().is_empty())
	_check("第一波已登记刷出", director.spawned.has(1))
	_check("第二波在第一波清空前不可放", director.drain_ready().is_empty())

	director.notify_wave_cleared(1)
	director.notify_wave_cleared(1)
	var second: Array = director.drain_ready()
	_check("清空第一波后放第二波", second.size() == 1 and int(second[0]["id"]) == 2)
	director.mark_spawned(2)
	_check("登记刷出后 drain 不会重复放第二波", director.drain_ready().is_empty())
	director.notify_wave_cleared(2)
	var third: Array = director.drain_ready()
	_check("清空第二波后放第三波", third.size() == 1 and int(third[0]["id"]) == 3)
	_check("第三波标了脚本演出", str(third[0]["scripted"]) == "vodyanitsa_finale")
	director.mark_spawned(3)
	_check("第三波刷出但未清空时未结束", not director.is_finished())
	director.notify_wave_cleared(3)
	_check("全部清空后结束", director.is_finished())
	_check("结束时剩余 0 波", director.remaining_wave_count() == 0)
	_check("next_wave_id 返回 -1", director.next_wave_id() == -1)

	# turn 触发
	var turn_director = WaveClass.new()
	turn_director.setup_from_waves([{"id": 1, "trigger": {"type": "start"}, "units": [{}]}, {"id": 2, "trigger": {"type": "turn", "at": 3}, "units": [{}]}])
	_check("turn 波次建立成功", turn_director.errors.is_empty())
	turn_director.start()
	turn_director.mark_spawned(1)
	_check("第 1 回合不放 turn 波", turn_director.drain_ready(1).is_empty())
	turn_director.notify_wave_cleared(1)
	_check("第 3 回合放 turn 波", turn_director.drain_ready(3).size() == 1)

	# flow_start 触发（合成数据，不依赖关卡文件）
	var flow = WaveClass.new()
	flow.setup_from_waves([{"id": 1, "trigger": {"type": "flow_start"}, "units": [{}]}])
	_check("flow_start 波次建立成功", flow.errors.is_empty())
	flow.start()
	_check("未进入战斗流程时不放 flow_start 波", flow.drain_ready().is_empty())
	flow.mark_flow_started()
	_check("进入战斗流程后放 flow_start 波", flow.drain_ready().size() == 1)
	flow.mark_spawned(1)
	_check("flow_start 只放一次（mark_spawned 后 drain 不重复）", flow.drain_ready().is_empty())

	# 反例
	var broken = WaveClass.new()
	broken.setup_from_waves([{"id": 1, "trigger": {"type": "nope"}, "units": []}])
	_check("非法触发类型被拒", not broken.errors.is_empty())
	var forward = WaveClass.new()
	forward.setup_from_waves([{"id": 1, "trigger": {"type": "wave_cleared", "wave": 2}, "units": [{}]}, {"id": 2, "trigger": {"type": "start"}, "units": [{}]}])
	_check("前置波次未先定义被拒", not forward.errors.is_empty())

	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)

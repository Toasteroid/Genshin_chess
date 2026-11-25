class_name CellKind
extends RefCounted
## 数据层：格子类型定义。叶子模块，不依赖任何其他脚本。
##
## 依据 P0-4（已确认）：
##   所有掩体都是「格子」，不是格子的边。
##   不可通过掩体：阻挡视线 + 阻挡移动 + 探身相邻时给 40% 闪避。
##   可通过掩体：  不阻挡视线 + 可通行 + 相邻且位于射线上时给 20% 闪避。
##
## BLOCKER 是「不可通行且挡视线，但不提供掩体加成」的纯障碍，为后续地形扩展预留。
##
## 约定：本模块所有函数接受/返回 int（enum 的底层类型），避免 Callable 返回值与 enum 的强转问题。


enum Type {
	OPEN,              ## 空地：可通行，不挡视线，无掩体
	PASSABLE_COVER,    ## 可通过掩体：可通行，不挡视线，+20% 闪避
	IMPASSABLE_COVER,  ## 不可通过掩体：不可通行，挡视线，探身 +40% 闪避
	BLOCKER,           ## 纯障碍：不可通行，挡视线，无掩体加成
	DEEP_WATER,        ## 深水/海洋：不可通行，**不挡视线**，无掩体加成（用户 2026-11-24 确认）
}


## 是否阻断视线。
static func blocks_los(kind: int) -> bool:
	# 深水不挡视线：可以隔着河开枪（用户口径：只有「不可通行」，没说挡视线）
	return kind == Type.IMPASSABLE_COVER or kind == Type.BLOCKER


## 是否阻断移动。
static func blocks_movement(kind: int) -> bool:
	return kind == Type.IMPASSABLE_COVER or kind == Type.BLOCKER or kind == Type.DEEP_WATER


## 是否属于「掩体」（可提供闪避加成）。
static func is_cover(kind: int) -> bool:
	return kind == Type.PASSABLE_COVER or kind == Type.IMPASSABLE_COVER


## 全部合法取值，供存档校验使用。
static func is_valid(kind: int) -> bool:
	return kind >= Type.OPEN and kind <= Type.DEEP_WATER


## 由声明表里的 kind 名字（字符串）转成枚举值。
## 未知名字返回 -1 —— 调用方**必须**报错，不得静默当成 OPEN（否则声明表写错会变成静默错误）。
static func from_name(kind_name: String) -> int:
	return int(Type.get(kind_name, -1))

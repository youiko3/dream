extends Node
## 全局信号总线：玩法模块只发信号，UI 与机关各自订阅，互不直接引用。

## 一张作业碎页被收集
signal page_collected(page: Node3D)
## 玩家掉出地图
signal player_fell(player: Node3D)
## 玩家已重置到出生点
signal player_respawned(player: Node3D)
## 玩家生命值变化
signal health_changed(current: int, max_value: int)
## 玩家死亡
signal player_died
## 玩家到达了一个存档点
signal checkpoint_reached(checkpoint: Node3D)
## 玩家拾取了一个收集物
signal item_collected(item: Node3D)
## 挑战完成
signal challenge_completed

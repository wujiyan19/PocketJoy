# 游戏音效

当前 60 个公开入口含 65 个玩法，共享 **9 类音色家族**（每类 action + reward 共 18 个 WAV）以及错误、胜利、结束、平局 4 个公共提示，总计 **22 个 WAV（255434 bytes）**。旋律记忆另外使用 4 个音符。

资源由本项目脚本原创合成，无外部音频下载。WAV 为 22.05 kHz / 16 bit / 单声道，带短淡入淡出并限制峰值；随 HAP 打包，离线可用。运行时在 API 26+ 上按玩法哈希音高偏移（`0.90–1.10`）与连击阶梯动态调整 `PlayParameters.pitch`，同族切换直接复用已加载的 `SoundPool`。

生成：

```powershell
node scripts/generate-game-sounds.cjs
```

| 音色家族 | 说明 | 操作音 | 得分音 |
| --- | --- | --- | --- |
| wood | 木质落子 | sounds/family_wood_action.wav | sounds/family_wood_reward.wav |
| tile | 方块滑动 | sounds/family_tile_action.wav | sounds/family_tile_reward.wav |
| pop | 轻快弹消 | sounds/family_pop_action.wav | sounds/family_pop_reward.wav |
| paper | 纸牌翻动 | sounds/family_paper_action.wav | sounds/family_paper_reward.wav |
| water | 流水气泡 | sounds/family_water_action.wav | sounds/family_water_reward.wav |
| jump | 起跳滑行 | sounds/family_jump_action.wav | sounds/family_jump_reward.wav |
| hit | 柔和击打 | sounds/family_hit_action.wav | sounds/family_hit_reward.wav |
| laser | 街机射击 | sounds/family_laser_action.wav | sounds/family_laser_reward.wav |
| bell | 清脆提示 | sounds/family_bell_action.wav | sounds/family_bell_reward.wav |

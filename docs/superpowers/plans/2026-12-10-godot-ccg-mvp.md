# Godot 原创集换式卡牌游戏首版开发计划

2026 年 12 月 10 日

**首版目标**　玩家能在手机上离线开包、收集卡牌、调整牌组，并用调整后的牌组完成一场 PvE。参考 PTCGP 的短局节奏、实体卡质感和开包反馈，采用原创卡牌、战斗规则、包装和界面。

**技术路线**　Godot 4.7.2 Standard + GDScript。界面和战场使用 2D `Control`。M0 用 `canvas_item` Shader 先验证整卡图的倾斜和闪光，分层视差留到后续阶段。Windows 用于开发预览，Android 竖屏 APK 作为首版试玩交付。Godot 版本依据见[官方发行页](https://godotengine.org/download/archive/4.7.2-stable/)。

**开发顺序**　M0 复用竖屏入口，验证卡面预览并写下可复现的纸面战斗样例。M1 在规则核心实跑样例，M2 用预置牌组完成 PvE，接着打通开包、图鉴和构筑，最后用开到的卡完成第二场对局。

## 1. 五项功能的交付边界

| 功能 | 首版交付 | 试玩验收 |
| --- | --- | --- |
| 卡牌 | 同一份卡牌定义服务战斗、开包、卡册和构筑。支持单位、战术两类，普通卡面、卡背、静态缩略图和一张可拖动倾斜的闪卡。 | 同一张牌在四处显示一致的名称和数值。详情页能转动闪卡，退回列表后恢复滚动位置。 |
| PvE | 一张战场、两个 AI 对手配置、一套起始牌组。包含出牌、选择目标、攻击、结束回合、胜负结算和再战。 | 用起始牌组完成一场，再用自构牌组开战。AI 走同一套合法行动校验。 |
| 开包 | 一种免费测试卡包。点进撕包页，可拖动把玩。撕包或按钮触发同一个确认动作，提交成功后自动入库。 | 连点、跳过和重启都能读到同一笔开包结果，图鉴库存只增加这笔回执对应的数量。 |
| 卡册收藏 | 「全部」和「已拥有」两个视图，显示未拥有卡位、持有数量和收集进度。支持按名称、类型、稀有度筛选及查看详情。 | 初次获得更新收集种类，重复获得更新持有量。同卡异画计作同一收集种类。 |
| 构筑 | 在卡册进入编辑，支持增减卡、命名、保存草稿和选择出战牌组。显示当前牌数、持有上限和出战失败原因。 | 新卡入库后可立即加入牌组。草稿可保存，合法牌组可进入 PvE。重启后可继续编辑。 |

首版入口为「卡包」「图鉴」「对战」，构筑从图鉴或对战的选牌组入口进入。五项功能共用一个本地档案，离线运行。新档发起始牌组、该牌组所需的持有库存和 3 个开包额度。每结算一场正常打完且有胜负的 PvE 返 1 个额度。和局奖励待确认。主题图鉴、每日任务和回放延期。

### 建议的试玩规则和内容量

- 一组 **24 个原创卡牌定义**，包含 16 张单位和 8 张战术，其中一个定义另有闪卡外观。构筑于 2026 年 12 月 11 日确认采用 **20 张满组、同名最多 2 张**，手选和自动构筑都按外观版本验证持有量。两名 AI 从同一卡池配置，分别偏向进攻空路和保护己方单位。
- 对战双方各有两条并列战线，每条每方最多站一个单位。初始基地耐久 16，起手 4 张。随机决定先手，先手首回合跳过回合抽牌，此后每个回合开头抽 1 张，并重置为 3 点行动点。
- 单位和战术消耗 1 至 3 点行动点。单位从下个己方回合起可攻击，每个己方回合至多攻击一次。同路有敌方单位时攻击单位，空路可以直击基地。攻击为单向伤害。首批战术限于抽牌、伤害和治疗三个效果，费用、目标和顺序写入规则样例。
- 基地耐久归零、尝试从空牌库抽牌时判负。如果双方各完成 12 个回合仍未分出胜负，按基地耐久判定，相同则和局。单局暂以 5 至 8 分钟为内测目标。
- 每包 4 张。前三个槽位抽常规池，末槽抽进阶池。按正整数权重抽外观 ID，允许重复。所有可收藏卡均至少出现在一个槽位的候选池。测试专用卡包与种子让验收稳定拿到新卡和闪卡。

上述数量和数值用于估工与灰盒测试。规则和数据契约待制作人确认后进入 M1，M5 用对局记录调平衡。计划建议 `card_id` 表示规则定义，`printing_id` 表示独立外观和库存，`art_id` 查找素材，`instance_id` 表示单局卡实例。字段缺省、磨损、阵营、文本键和效果字段以[项目数据结构](../../项目数据结构.md#3-实现前需要确认的事项)的确认结果为准。正式卡牌配置以工作区 `./config_tables/` 的 Excel 为源，由工具导出 Godot 产物。

### M0 纸面战斗样例（待确认）

样牌采用 6 个测试定义，部署、守备、快攻三种单位，以及抽牌、伤害、治疗三种战术。先手 4 张起手，首回合跳过抽牌并获得 3 行动点。给定一张费用 2 的部署单位，出牌后移动到指定空战线，剩 1 行动点。再尝试打出费用 2 的牌，预期拒绝且保留行动点、手牌与牌区。M1 用固定牌序复现，并增加空牌库触发终局时余项是否执行、末回合致命伤害与超时判定的优先级、治疗上限和和局返包用例，待确认后写明预期。

## 2. GitHub 与已有项目怎么用

| 参考 | 已核对的内容 | 在本项目中的用途 |
| --- | --- | --- |
| PTCGP-Private-Server | README 和 NOTICE 显示它是依赖官方客户端的本地兼容项目，设备端配置和本地档案是其主要前提。项目原创代码使用 MIT，官方卡图、名称和游戏数据归各自权利方。 | 只参考本地档案中的库存管理和开包结果查询思路。首版用 Godot 本地存档满足这些需求。 [项目说明](https://github.com/Layen-lang/PTCGP-Private-Server) · [第三方素材声明](https://github.com/Layen-lang/PTCGP-Private-Server/blob/main/NOTICE.md) |
| poke-pocket-sim | MIT 的 Python 对战库。`examples/demo_single_player.py` 把牌组和玩家交给同一个 `Match`，用配置切换玩家对 AI 或 AI 对 AI。 | 借鉴「同一规则核心换输入方」的结构。把原创牌组和测试用例放到 Godot，给开发版增加无界面对局批跑入口。 [仓库](https://github.com/apmnt/poke-pocket-sim) · [单人及双 AI 示例](https://github.com/apmnt/poke-pocket-sim/blob/main/examples/demo_single_player.py) · [MIT 许可](https://github.com/apmnt/poke-pocket-sim/blob/main/LICENSE) |
| DeckGym | 公开页面展示 Card Database、My Decks 和按属性查卡等工具。 | 参考「筛选已有卡 → 增减数量 → 查看牌组」的操作路径，用原创布局实现。该来源按产品参考使用。 [DeckGym](https://www.deckgym.com/) |
| twdoor/simple-cards-v-2 | MIT 的 Godot UI 卡牌插件，当前 README 标注 Godot 4.7.2+，提供 `CardLayout`、`CardHand`、`CardPile` 和转移动画。 | 优先评估其 2D 手牌与拖放示例。用取消拖拽、触屏点选、非法拖放后归位三种操作验证状态接口，通过后可引入所需组件。 [插件与示例](https://github.com/twdoor/simple-cards-v-2) · [MIT 许可](https://github.com/twdoor/simple-cards-v-2/blob/main/LICENSE) |
| chun92/card-framework | MIT 的 Godot 4.6+ 2D 框架，提供拖放校验、扇形手牌、牌堆以及 JSON 工厂，附 FreeCell 样例。 | 备选参考。重点看 `Hand` 的布局与 `check_card_can_be_dropped()` 的交互反馈。实际牌区成员关系由本项目规则引擎维护。 [框架与示例](https://github.com/chun92/card-framework) · [MIT 许可](https://github.com/chun92/card-framework/blob/main/LICENSE.md) |

M0 样卡使用原生 `Control`。M2 接入手牌时再用半天比较 `Control` 和 Simple Cards 的拖动与归位。选能最快接上「界面发请求、规则提交、界面播放结果」的做法。依赖保留在表现层，并记录采用的版本及许可证。

## 3. 视差闪卡参考和落地

### CodePen 与 Pokémon Cards CSS

| 参考 | 核对到的实现 | 落到 Godot 的任务 |
| --- | --- | --- |
| Lin Xiang 的 CodePen 完整卡面 | 示例注明源自 Simey 的作品。JavaScript 分别维护卡片转动、背景移动和指针反光的状态，通过弹簧动画平滑更新。 | M0 以同一个局部触点驱动整卡倾斜和高光，拖动结束后回正。 [完整示例](https://codepen.io/linxiang-webcraft/pen/JobXpLO) |
| Lin Xiang 的 CodePen 分解页 | 页面按彩虹渐变、亮暗纹理、纹理合成、指针高光、镭射纹理和最终亮度逐步展示。 | 开发时照这个顺序比较中间效果。用固定角度和图层开关分别检查彩虹反光、局部射线纹理和指针高光。 [效果分解](https://codepen.io/linxiang-webcraft/pen/raWeJKy) |
| simeydotme/pokemon-cards-css | `Card.svelte` 把坐标、倾角和光效强度传给 `card__shine`、`card__glare` 等表现层。仓库许可证为 GPL-3.0。 | 借鉴输入与光层的分工，用原创纹理和 Godot Shader 编写自己的材质配方。项目中使用自己制作或获授权的卡图。 [仓库](https://github.com/simeydotme/pokemon-cards-css) · [交互组件](https://github.com/simeydotme/pokemon-cards-css/blob/main/src/lib/components/Card.svelte) · [GPL-3.0 许可](https://github.com/simeydotme/pokemon-cards-css/blob/main/LICENSE) |

### B 站视频与分层素材

| 参考 | 核对到的做法 | 首版如何落地 |
| --- | --- | --- |
| 乌托邦的香蕉 | 先做风格化卡通画面，再用 Blender 做视差和闪卡。演示中能看到卡图和材质节点。 | 参考轮廓清晰、色块干净的三渲二质感。挑一张原创角色卡，导出尺寸和位置对齐的背景、主体和前景，主体与前景带透明通道。已有 Blender 资源时可离线烘焙。 [三渲二视差闪卡](https://www.bilibili.com/video/BV1mWaA6KEWx/) |
| 冯兄化吉-MKII | 公开演示从一张图生成卡片，简介明确可调纵深和轮廓光强度。 | 把深度和镭射强度做成两个独立参数，适合从一张原创图快速试样。视频提到的 Skill 对应仓库仍待核实。 [单图视差镭射卡](https://www.bilibili.com/video/BV1jdhv66EVy/) |
| LerSent001/holo-card | MIT 的分层卡面工作流，支持图层组装、前景视差及轮廓光。作者说明图层提取、修补和 Alpha 边缘需要检查。 | 可参考其图层交付和透明边缘检查。Godot 读取加工后的贴图，预览和运行均在游戏内完成。 [工作流](https://github.com/LerSent001/holo-card) · [MIT 许可](https://github.com/LerSent001/holo-card/blob/main/LICENSE) |
| Godot Shaders 2D-perspective | MIT 的 `canvas_item` 透视 Shader，提供矩形图像做伪 3D 倾斜的示例。 | 用作整卡小角度倾斜的候选。在独立样卡里测试文字清晰度和触控边界。 [Shader 示例及许可证](https://godotshaders.com/shader/2d-perspective/) |

### Godot 实现和验收

1. **卡面组件。** `./godot/game/cards/card_preview.tscn` 以原比例读取一张整卡贴图，卡面原有文字随透视一起变化。一个 `canvas_item` Shader 合成圆角、透视和反光。图鉴列表、构筑、战场和整包结果使用静态缩略图，图鉴详情使用动态预览。[工程规范](../../工程结构和资产管理.md#卡面与分层立绘)
2. **触控与桌面。** 鼠标悬停和单指拖动分别驱动卡面倾斜、指针高光与闪膜移动，整卡最大倾角约为 ±14°。松手、取消、离开或窗口失焦时，高光淡出，整卡平滑回正。活动页始终只渲染当前一张卡的动态效果。
3. **效果目录。** 本地预览采用 [Poke Holo 演示](https://poke-holo.simey.me/)的 18 个展示分组，每组取网页顺序的前三张实体卡图，共 54 张。进入分组默认应用对应闪光预设，也可在同一张卡上独立切换 18 种效果。测试卡号和素材来源见[样卡资产清单](../../M0样卡资产清单.md)。
4. **局部闪光。** 普通卡图窗、支持者卡图窗、V 卡、全图和金卡使用各自的插画范围，特殊样卡可以覆盖范围。整卡正面只有一张贴图；悬停高光与各组闪膜叠加到插画范围内，卡框和窗外文字保留原始像素。以 Morpeko `SWSHP SWSH012` 为星空闪对照样卡。[Poke Holo 的星空闪裁剪](https://github.com/simeydotme/pokemon-cards-css/blob/main/public/css/cards/cosmos-holo.css)
5. **验收。** 核对正面和四向倾斜时整卡边缘、原图文字、反光范围和回正。Windows 渲染测试检查两个指针位置的局部亮度变化，以及 Morpeko 卡图窗外取样点的像素一致性。后续有可导出的测试素材和 Android 环境后，在真机预热后拖动当前样卡 30 秒，目标 P95 帧耗时不超过 33.3 ms。图鉴滚动、筛选恢复和长列表在 M4/M5 实测。

## 4. 工程和数据

工作区根包含 `./docs/`、`./tools/` 和 `./config_tables/`。Godot 工程在 `./godot/`。下表中 `./` 从工作区根解析，`res://` 从 Godot 工程根解析。[相对路径规范](../../工程结构和资产管理.md#相对路径)

```mermaid
flowchart LR
    D["卡牌定义与外观"] --> B["对局规则"]
    D --> P["卡包抽取"]
    D --> C["卡册与构筑"]
    P --> S["本地档案"]
    S --> C
    C -->|"出战牌组"| B
    B -->|"对局结算"| S
```

| 建议文件或目录 | 职责与接口 |
| --- | --- |
| `./godot/project.godot`、`./godot/game/main.tscn` | 启动和导航，分别对应 `godot/project.godot` 和 `res://game/main.tscn`。使用工程规范的竖屏设置，`Control` 的锚点和容器负责拉伸与滚动，按钮遵守手机安全区。 [分辨率适配](https://docs.godotengine.org/en/4.7/tutorials/rendering/multiple_resolutions.html) |
| `res://game/cards/card_def.gd`、`res://game/cards/card_printing.gd`、`res://data/cards/` | 原创卡定义和外观采用自定义 `Resource`，用显式索引打包。`card_id` 对应规则和文本键。`printing_id` 引用 `card_id` 和外观资源，区分普通与闪卡。每局生成独立的 `instance_id`，对局伤害只写在对局状态。 [Godot Resources](https://docs.godotengine.org/en/4.7/tutorials/scripting/resources.html) |
| `res://game/core/battle_engine.gd`、`res://game/core/battle_state.gd`、`res://game/battle/battle_ai.gd` | 规则核心用 `RefCounted`。`legal_actions(actor_id)` 枚举合法行动，`apply_action(action)` 校验并返回结果与有序事件。同一状态和随机种子可供玩家、AI 与测试驱动。AI 用可见战场及自己的手牌评分，优先可获胜行动、击破及保场，再考虑展开和结束回合。 |
| `res://data/rules/`、`res://data/decks/` | 保存一套基准规则、一套玩家起始牌组和两套 AI 配置。规则存牌数限制、每回合行动点及胜负参数。预置牌组和玩家牌组共用牌数与格式校验，玩家牌组额外校验本地库存。 |
| `res://game/packs/pack_service.gd`、`res://data/packs/` | `open_pack(pack_id, request_id)` 解析槽位，并在本地档案写入成功后返回有序回执。抽包、对战和演出随机数各自独立。 |
| `res://game/profile/save_store.gd`、`res://game/decks/deck_validator.gd` | 档案保存格式版本、可开次数、按 `printing_id` 的持有量、牌组和已处理回执。牌组保存所选印刷版本与数量。编辑及开战共用校验器，检查 20 张、跨印刷版本同名最多 2 张及持有量。当前本机编辑器使用 [构筑校验](../../../godot/game/cards/collection_deck_rules.gd)。 |
| `res://game/ui/screens/`、`res://game/ui/components/`、`res://game/cards/`、`res://game/battle/` | 完整页面放在 `screens/`，共用组件放在 `components/`，卡面和战场逻辑各在功能目录。界面发出动作请求、显示错误，并按规则事件播放动画。 |
| `res://tests/run_all.gd`、`res://tests/fixtures/` | 规则、抽包、存档、构筑的无界面测试入口，包含可重现的种子和测试牌组。存档用例写入测试专用目录。 |

### 对局和存档的关键约定

- 对局状态为开局抽牌 → 回合开始 → 玩家行动 → 回合结束或终局。规则先验证回合、牌区、费用和目标，合法动作才扣费并移动卡牌。随后按列表顺序结算效果，再清除血量归零的单位并检查胜负。每个卡实例在任一时刻归属一个牌区。演出更新后继续接受动作。
- 首版用配置化的小范围效果执行器，直接支持抽牌、伤害、治疗。对局规则只执行效果数据，描述文字供人阅读。AI 和玩家都提交同一格式的行动。
- 确认开包时先算出结果，再把额度扣减、库存增量、有序回执和待揭示标记同批写入 `user://`。使用临时文件、写后校验和两份轮替快照保留上一份有效档案。启动时读取最新的有效快照。领包结果仅在写入成功后进入演出，重复请求返回已写入回执。退出后可继续展示待揭示结果，跳过仅标记已看过。 [Godot 持久化路径](https://docs.godotengine.org/en/4.7/tutorials/io/data_paths.html)
- 打完对局后用唯一 `match_id` 写一次返包额度，结算界面遇到写入失败保留重试入口。牌组编辑使用草稿，保存成功后再替换已写入的版本。开战复制牌组到该局，和后续牌组编辑独立。
- 各功能通过同一数据索引读取卡定义。加载时检查 ID 重复、外观引用缺失、卡包空池和预置牌组。构筑遇到缺卡或无效 ID 时显示对应条目的原因，修正后方可出战。

## 5. 实施里程碑

| 里程碑 | 工作项 | 通过条件 | 单人估时 |
| --- | --- | --- | --- |
| M0 · 工程和样卡 | 复用 Godot 竖屏入口，验证 18 组各 3 张整卡图的倾斜和闪光。核对现有 Excel 导表、Android SDK、导出模板和设备。写一页待确认的规则与纸面样例。 | Windows 可离线预览 54 张样卡，并可独立切换 18 种闪光预设。Android 测试 APK 使用适合打包的样卡后另行验收。纸面样例具有明确初始条件、动作及期望，规则获批后进入 M1。 | 2–3 工作日，视设备和素材就绪情况复核 |
| M1 · 卡数据与规则 | 建卡牌索引、牌区、行动验证、效果和明确的胜负结算。先用 6–8 张测试卡及小型测试牌组做固定种子对局，再扩展正式卡池。 | 相同种子和动作序列产生相同事件与终局。固定用例覆盖非法目标、费用不足、单位击破、空牌库、回合上限及卡实例归属。 | 3–4 工作日 |
| M2 · 一场可玩的 PvE | 先比较原生 `Control` 与候选手牌组件的拖动、归位和触屏表现。串接手牌、目标选择、AI、回合指示和结算。 | 界面能从选对手打到结算。取消后卡片归位。100 场双 AI 批跑记录种子，断言每步合法、能够终局，超步骤上限判失败。 | 4–6 工作日 |
| M3 · 开包与入库 | 实现卡包槽位、抽取、持久化回执、揭卡和跳过。 | 用固定种子开出 4 张且符合槽位配置。双击及写盘前后强退，各次恢复的额度变化和持有增量与回执一致。 | 2–3 工作日 |
| M4 · 收藏与构筑 | 处理图鉴卡位、持有数量、筛选、动态详情、增减数量、草稿保存和出战验证。 | 卡册正确区分新增品种和重复卡。可加入刚获得的卡，超持有量、同名超过 2 张和未满 20 张都有明确反馈。重启后牌组可用。 | 3–4 工作日 |
| M5 · 闭环与试玩包 | 接好战斗返包额度，实测闭环、常用屏幕比例、样机性能和重启场景。核对素材来源，导出 Windows 试玩包和 Android APK。 | 通过下列首版验收场景。每个包可独立离线打开，界面显示相同的存档规则和卡牌数据。 [Godot Android 导出](https://docs.godotengine.org/en/4.7/tutorials/export/exporting_for_android.html) | 2–3 工作日 |

合计 **16–23 个工作日**，假设单人开发、Android 工具链可用、包含占位卡面和一张精做闪卡。24 张正式立绘、音频和包装的批量制作单独估工。优先保证闭环，单张闪卡的制作工时和手机表现作为后续增加动态卡面的依据。

## 6. 首版验收顺序

- [ ] 用新存档和预置牌组打完 PvE 后确认开包额度 `3 → 4`。重复打开结算或重试同一 `match_id` 后核对原回执、额度和库存。补测写盘失败强退后是否仍按确认的规则恢复待发奖励。
- [ ] 打开一包后确认额度 `4 → 3`。固定验收种子产出一张初始未拥有的新卡和一张已有卡定义的闪卡。新卡增加种类，闪卡只增加该外观库存。核对卡背、揭示顺序及包结果。
- [ ] 分别模拟确认前退出、写盘失败、写盘后揭卡前被系统终止。重启后核准剩余额度和入库计数，检查待揭示结果是否可读取。
- [ ] 打开新卡详情，再退回保留原筛选和列表位置的图鉴。把刚开出的卡替换进 20 张牌组，保存后重启，选择这副牌。用固定第二局牌序和合法行动抽到并打出新卡。
- [ ] 在测试中放入超库存、超上限、失效 ID、损坏快照等输入。核对前台提示和数据恢复，确认错误命令无法污染已保存档案或对局状态。
- [ ] 在 Android 飞行模式下完成整条流程。用 16:9 和 20:9 两种竖屏比例复查触控区域和文字，实测闪卡拖动和卡册滑动。试玩统计 10 场的实际局长，按结果修正节奏目标。

实现后可通过固定种子的 Godot 无界面脚本反复运行规则和存档用例，再做真机测试。命令中的测试脚本是计划中的文件。

```powershell
godot --headless --path godot --script res://tests/run_all.gd
```

[Godot 命令行参数](https://docs.godotengine.org/en/4.7/tutorials/editor/command_line_tutorial.html)

## M0 验证记录

- Windows 使用 Godot 4.7.2 Standard 的 Mobile/Vulkan 渲染。测试检查主入口、54 张 734 × 1024 整卡的素材映射、同一张卡的 18 种闪光画面、鼠标离开回正和触屏事件派发、越界拖动及取消回正。桌面大窗口按贴图原像素限制静置卡面的尺寸。
- M0 冒烟入口为 `godot --headless --path ./godot --script res://tests/card_preview_smoke.gd`。Windows GPU 测试运行时去掉 `--headless` 并追加 `-- --capture`，截图写入工作区的 `./tmp/`。
- Android SDK、4.7.2 导出模板和可用真机尚未就绪。离线安装、系统安全区、触屏录制与 P95 帧耗时待测。Excel 源表和导表工具未在当前工作区找到，正式导表与牌面接入留待数据约定确认后验证。

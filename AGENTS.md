# AGENTS.md —— moon-acceptance 协作指南

> 本文件是本仓的工作区指令。**读它的人就是执行者**——按这里写的做，别按你以为的做。

## 这是什么项目

**moon-acceptance** —— MoonBit 实现的交付验收契约与证据判定引擎。
2027 年 1 月 MoonBit 黑客松卫星项目，同时作为 fist-mbt 的「资粮」接回去。

一句话：把「这件事算不算做完」从人工看 diff 后口头确认，变成可执行契约 + 可回查判定。

## 角色边界

- **你亲自做**：理解意图、改代码、跑验证、写文档。
- **不可逆操作**（发布、删分支、改他人仓的已跟踪文件）→ 只给方案，等用户确认。
- **不碰 fist-mbt 主仓的已跟踪文件**：主仓有他人在途改动。真要改，先在 `fist-mbt/.worktrees/`
  下 `git worktree add` 一个工作树，在里面改，最后回报工作树路径与分支名。

## 分流决策

| 任务性质 | 做法 |
| --- | --- |
| 单文件修改 / 格式转换 | 直接做 |
| 多文件、需验证循环 | 做完跑 `moon check` + `moon test` 双后端 |
| 跨包设计决策（DSL 字段增删、判定规则变更） | **先改 `docs/contract-dsl-spec.md`，再改代码** |

## 三条不可协商的设计纪律

这三条是本项目的立身之本，改动它们等于改项目定位，必须先跟用户确认：

1. **判定与执行分离** —— `core` 包零 IO、零网络、零全局态。
   *怎么验*：`core/moon.pkg` 不 import 任何子包；`core/*.mbt` 无 import 语句。
2. **证据优先** —— 无证据不判通过。判据满足但证据缺失 ⇒ 判红。
   *怎么验*：`core/acceptance_core_test.mbt` 的 `judge_fail_when_evidence_missing` 用例。
3. **只声明式** —— 契约里没有脚本字段。判据只能是四类枚举之一。
   *怎么验*：`docs/contract-dsl-spec.md` §1 与 §4 的 spec 形状表。

## 工具面

| 命令 | 用途 |
| --- | --- |
| `moon check --target js` | 类型检查（js 后端） |
| `moon check --target native` | 类型检查（native 后端） |
| `moon test --target js` | 单元测试（js 后端） |
| `moon test --target native` | 单元测试（native 后端） |
| `moon fmt` | 格式化（**提交前必跑**） |
| `moon info && moon fmt` | 同步 `.mbti` 接口文件 |
| `python scripts/check_meta_goals.py` | 校验 `plans/meta/*.yaml` 合 fist-mbt schema |

**判绿看测试汇总行，不看退出码** —— `moon test` 返回 exit 0 但测试实际未完成的情况，
fist-mbt 已实测过（BUG-142）。本仓沿用同一口径。

## 提交纪律

1. `moon fmt` → `moon info && moon fmt` → `moon test --target js` 与 `--target native` 双绿 → 提交。
2. 提交必须带**明确路径**：`git commit -F msg.txt -- <paths>`。
   **禁止** `git add -A` 或 `git add <目录>`——目录会把同目录下别人刚写的东西一起带走。
3. README 里的测试数、命令读数**必须当次实跑**。抄一个数就是下一颗漂移雷。
4. **不写会漂的计数**：能动态取数的就不写死数字；必须写的就标明取数口径。

## 目录约定

| 路径 | 内容 |
| --- | --- |
| `core/` | 判定内核。**零第三方依赖、零 IO** |
| `contract/` | DSL 解析层（适配层） |
| `exec/` | 四类执行器。**唯一允许 IO 的地方** |
| `evidence/` | 证据模型。只写不删 |
| `report/` | 三格式报告。同一份判定结果渲染 |
| `cli/` | 命令行入口 |
| `examples/` | 可运行示例契约 |
| `tests/` | 跨包集成测试 |
| `docs/` | 文档面（规格、申报材料） |
| `plans/meta/` | 元计划目标注册表 |
| `memory/` | 当日日志与缺陷账本 |
| `reports/` | 轮次汇报 |
| `.fist-mbt/` | FIST 运行态（**不入库**，已在 `.gitignore`） |

## 记忆与汇报纪律

每轮收口时：

1. 追加当日日志 `memory/YYYY-MM-DD.md`；
2. 写汇报 `reports/YYYY-MM-DD-<任务>-report.md`，必填：结果摘要 / 资源消耗 /
   遗留风险 / 后续建议 / 来源；
3. 发现的缺陷入 `memory/bugs.md` 账本（`## BUG-N [时间]` + `### FIXED/NOT-FIXED` 状态段）。

## 元计划的读写权

`plans/meta/*.yaml` 是本仓的目标注册表，**schema 与 fist-mbt 主仓同源**。

- **写入权**：人 / 管家显式写。执行 agent 可以在本仓新增目标，但**不得代写 fist-mbt 主仓的
  `plans/meta/`**（该目录写权归人 / 管家，且主仓有他人在途改动）。
- 校验：`python scripts/check_meta_goals.py` 借用 fist-mbt 的 `load_meta()` 实现，
  **不建第二份解析器**——两份解析必然漂移。
- `acceptance` 每条必须**可判定**且带**可观测证据措辞**，否则视为非法。

## 范围纪律（本月硬约束）

**饱和度模块（候选饱和判定）不进本月核心功能表。** 它列第二阶段 roadmap。

理由：它最容易做成黑箱、被评审质疑；写进核心功能表就是承诺，承诺了没做好是净负债
（章程第六章基础激励限制：「维护类项目未完成申报 Proposal 中的主要目标」与
「项目与申报内容明显不符」不视为有效贡献）。

若实现推进中发现核心功能表与实现不一致，**先改申报书，再改实现**——不是反过来。

## 已知边界

- 契约只支持声明式，无脚本字段。
- 不做证据签名 / Merkle 根 / 审计哈希链（该层已有项目覆盖）。
- 判定内核不读时钟，因此「到期豁免自动判红」不在本月实现范围
  （见 `docs/contract-dsl-spec.md` §3.2）。
- YAML 走 `moonbit-community/yaml` 的子集，不支持锚点、多文档。
